import Foundation
import PhotoCraftCore

/// Normal raster groups retain straight linear samples throughout evaluation.
/// Non-Normal, rich and affine layers use the general renderer. Independent
/// Normal clipping has a measured path over a clear start or an opaque backdrop.
enum RGB32HierarchyRenderer {
  private enum Backdrop {
    case empty, opaque, variable
  }

  private struct Node {
    let layer: Layer
    let pixels: Surface?
    let mask: LayerMaskSampler?
    var children: [Node]
    var clips: [Node] = []
    let opaque: Bool
    var copiesSource: Bool
    let rasterAlpha: Float?
  }

  static func composite(_ document: CraftDocument, region: IntRect, facts: CompositionFacts? = nil,
    emptySample: Pixel = .clear) throws -> Surface?
  {
    guard !document.hasArtboards && !document.hasFrames, !document.layers.contains(where: { $0.style != nil && $0.style?.isChannelBlendingOnly != true }), document.depth == .f32,
      var nodes = try nodes(document.children(of: nil), document: document, region: region,
        facts: facts, initialBackdrop: .empty)
    else { return nil }
    var result = try Renderer.emptyCanvas(document, fill: emptySample)
    let opaque = nodes.first?.opaque ?? false
    let arithmetic = RGB32NormalRenderer.Arithmetic.observed(in: document) ?? .platform
    _ = prepareCopyRules(&nodes, over: 0, seeded: false, opaque: opaque, arithmetic: arithmetic)
    for y in region.y..<region.y + region.height {
      try Task.checkCancellation()
      for x in region.x..<region.x + region.width {
        let pixel = try stack(nodes, over: emptySample, seeded: false, opaque: opaque, x: x, y: y,
          emptySample: emptySample, arithmetic: arithmetic)
        guard pixel.isFinite else {
          throw CraftError.invalid("Group composition exceeds the floating-point range.")
        }
        result.setLinearPixel(x: x, y: y, pixel)
      }
    }
    return result
  }

  /// A full-strength unmasked chain at the bottom guarantees that compatible
  /// Normal layers above it can keep a three-channel merged preview.
  static func hasOpaqueRasterBackdrop(_ document: CraftDocument) throws -> Bool {
    let children = Dictionary(grouping: document.layers, by: \.parentID)
    var parent: UUID?
    while let first = children[parent]?.first(where: { $0.visible && !$0.isClipped && $0.opacity > 0 }) {
      guard first.opacity == 1 else { return false }
      if !first.isGroup { return try RGB32NormalRenderer.hasOpaqueBase(first, document: document) }
      guard first.mask == nil || !first.effectiveMaskProperties.enabled else { return false }
      parent = first.id
    }
    return false
  }

  private static func nodes(
    _ layers: [Layer], document: CraftDocument, region: IntRect, facts: CompositionFacts?,
    initialBackdrop: Backdrop
  ) throws -> [Node]? {
    var result: [Node] = []
    var backdrop = initialBackdrop
    var index = 0
    while index < layers.count {
      let layer = layers[index]
      index += 1
      if layer.isClipped { continue }
      let firstClip = index
      while index < layers.count && layers[index].isClipped { index += 1 }
      guard layer.visible && layer.opacity > 0 && layer.style?.restrictedChannels?.count != 3 else { continue }
      let node = try layer.isGroup
        ? groupNode(layer, document: document, region: region, facts: facts, backdrop: backdrop)
        : rasterNode(layer, document: document, region: region, facts: facts)
      guard var built = node else { return nil }
      if built.pixels == nil && built.children.isEmpty { continue }
      let clips = layers[firstClip..<index].filter { $0.visible && $0.opacity > 0 }
      if !clips.isEmpty {
        // A Normal clipping base over a clear start or a provably opaque
        // backdrop matches the grouped arithmetic with either clipping setting.
        // A partially transparent backdrop can take a different rounding path.
        guard !layer.isGroup && (layer.clipsBlendAsGroup || backdrop != .variable) else { return nil }
        for clip in clips {
          guard !clip.isGroup,
            let child = try rasterNode(clip, document: document, region: region, facts: facts)
          else { return nil }
          built.clips.append(child)
        }
      }
      if backdrop == .empty { backdrop = built.opaque ? .opaque : .variable }
      result.append(built)
    }
    return result
  }

  private static func groupNode(
    _ layer: Layer, document: CraftDocument, region: IntRect, facts: CompositionFacts?, backdrop: Backdrop
  ) throws -> Node? {
    guard layer.affine == nil && layer.blendMode == .normal else { return nil }
    let mask = try preparedMask(layer, document: document, region: region, facts: facts)
    let initialBackdrop = layer.group?.passThrough == true ? backdrop : .empty
    guard let children = try nodes(document.children(of: layer.id), document: document, region: region,
      facts: facts, initialBackdrop: initialBackdrop) else { return nil }
    let opaque = try opaqueGroup(layer, firstChildOpaque: children.first?.opaque == true, document: document, facts: facts)
    return Node(layer: layer, pixels: nil, mask: mask, children: children, opaque: opaque,
                copiesSource: false, rasterAlpha: nil)
  }

  private static func opaqueGroup(_ layer: Layer, firstChildOpaque: Bool, document: CraftDocument,
                                  facts: CompositionFacts?) throws -> Bool {
    if let facts { return try facts.opaqueGroup(layer, firstChildOpaque: firstChildOpaque) }
    guard layer.opacity == 1, firstChildOpaque else { return false }
    guard let mask = try LayerMaskSampler.make(layer: layer, document: document) else { return true }
    for y in 0..<document.height {
      try Task.checkCancellation()
      for x in 0..<document.width {
        if mask.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) != 1 { return false }
      }
    }
    return true
  }

  private static func rasterNode(
    _ layer: Layer, document: CraftDocument, region: IntRect, facts: CompositionFacts?
  ) throws -> Node? {
    guard layer.affine == nil && layer.blendMode == .normal else { return nil }
    let mask = try preparedMask(layer, document: document, region: region, facts: facts)
    guard case .raster(let surface) = layer.content else { return nil }
    let opaque = try facts.map { try $0.opaqueBase(layer) } ?? RGB32NormalRenderer.hasOpaqueBase(layer, document: document)
    let copiesSource = opaque && mask == nil && RGB32NormalRenderer.canCopyOpaqueRaster(layer, source: surface, in: document)
    let rasterAlpha: Float?
    if opaque {
      rasterAlpha = 1
    } else if mask == nil {
      rasterAlpha = try RGB32NormalRenderer.uniformAlpha(layer, source: surface, in: document, facts: facts)
    } else {
      rasterAlpha = nil
    }
    return Node(layer: layer, pixels: surface, mask: mask, children: [], opaque: opaque,
                copiesSource: copiesSource, rasterAlpha: rasterAlpha)
  }

  private static func preparedMask(_ layer: Layer, document: CraftDocument, region: IntRect,
                                   facts: CompositionFacts?) throws -> LayerMaskSampler? {
    try facts.map { try $0.mask(layer, region: region) }
      ?? LayerMaskSampler.make(layer: layer, document: document, pixelRegion: region)
  }

  // Decide once per stack, using whole-canvas coverage even for regional output.
  private static func prepareCopyRules(_ nodes: inout [Node], over backdrop: Float?,
    seeded: Bool, opaque: Bool, arithmetic: RGB32NormalRenderer.Arithmetic) -> Float? {
    var alpha = backdrop
    var seeded = seeded
    for i in nodes.indices {
      let opacity = RGB32NormalRenderer.expandedOpacity(nodes[i].layer.opacity, opaque: opaque)
      if let group = nodes[i].layer.group {
        let after: Float?
        if group.passThrough {
          after = prepareCopyRules(&nodes[i].children, over: alpha, seeded: seeded, opaque: opaque, arithmetic: arithmetic)
        } else {
          let childOpaque = nodes[i].children.first?.opaque ?? false
          let isolated = prepareCopyRules(&nodes[i].children, over: 0, seeded: false, opaque: childOpaque, arithmetic: arithmetic)
          after = RGB32NormalRenderer.compositeUniformAlpha(backdrop: alpha, source: isolated,
            seeded: seeded, opaque: opaque && seeded, copiesSource: false, arithmetic: arithmetic)
        }
        if nodes[i].mask != nil {
          alpha = nil
        } else if opacity == 1 {
          alpha = after
        } else if let before = alpha, let after {
          alpha = unit(RGB32NormalRenderer.multiplyAdd(before, 1 - opacity, to: after * opacity, arithmetic: arithmetic))
        } else {
          alpha = nil
        }
      } else {
        // Clips retain the base's alpha. Their copy eligibility is local to the clip.
        nodes[i].copiesSource = nodes[i].copiesSource && alpha != nil
        alpha = RGB32NormalRenderer.compositeUniformAlpha(backdrop: alpha,
          source: nodes[i].rasterAlpha.map { unit($0 * opacity) }, seeded: seeded,
          opaque: opaque, copiesSource: nodes[i].copiesSource, arithmetic: arithmetic)
      }
      seeded = true
    }
    return alpha
  }

  private static func sample(_ node: Node, x: Int, y: Int, emptySample: Pixel = .clear) -> Pixel {
    guard let surface = node.pixels else { return .clear }
    let localX = x - node.layer.x, localY = y - node.layer.y
    guard localX >= 0, localY >= 0, localX < surface.width, localY < surface.height else { return emptySample }
    var value = surface.linearPixel(x: localX, y: localY)
    value.a *= node.mask?.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) ?? 1
    return value
  }

  private static func stack(
    _ nodes: [Node], over backdrop: Pixel, seeded: Bool, opaque: Bool, x: Int, y: Int,
    emptySample: Pixel, arithmetic: RGB32NormalRenderer.Arithmetic
  ) throws -> Pixel {
    var output = backdrop
    var seeded = seeded
    for node in nodes {
      let before = output
      if let group = node.layer.group {
        let after: Pixel
        if group.passThrough {
          after = try stack(
            node.children, over: output, seeded: seeded, opaque: opaque, x: x, y: y,
            emptySample: emptySample, arithmetic: arithmetic)
        } else {
          let isolated = try stack(
            node.children, over: emptySample, seeded: false,
            opaque: node.children.first?.opaque ?? false, x: x, y: y, emptySample: emptySample, arithmetic: arithmetic)
          after =
            seeded ? try RGB32NormalRenderer.blend(output, isolated, opaque: opaque, arithmetic: arithmetic) : isolated
        }
        let amount = unit(
          RGB32NormalRenderer.expandedOpacity(node.layer.opacity, opaque: opaque)
            * (node.mask?.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) ?? 1))
        output = try mix(before, after, amount: amount, opaque: opaque, arithmetic: arithmetic)
      } else {
        var source = sample(node, x: x, y: y, emptySample: seeded ? .clear : emptySample)
        if source.a > 0 {
          for clip in node.clips {
            var clipped = sample(clip, x: x, y: y)
            clipped.a = unit(clipped.a * clip.layer.opacity)
            let alpha = source.a
            let prior = source
            let blended = try RGB32NormalRenderer.blend(source, clipped, opaque: true,
              copiesSource: clip.copiesSource, arithmetic: arithmetic)
            source = BlendChannelRestrictions.applying(clip.layer.style?.restrictedChannels,
              after: blended, before: prior)
            source.a = alpha
          }
        }
        source.a = unit(
          source.a * RGB32NormalRenderer.expandedOpacity(node.layer.opacity, opaque: opaque))
        output = seeded ? try RGB32NormalRenderer.blend(output, source, opaque: opaque,
          copiesSource: node.copiesSource, arithmetic: arithmetic) : source
      }
      output=BlendChannelRestrictions.applying(node.layer.style?.restrictedChannels,after:output,before:before)
      seeded = true
    }
    return output
  }

  private static func mix(_ before: Pixel, _ after: Pixel, amount: Float, opaque: Bool,
    arithmetic: RGB32NormalRenderer.Arithmetic) throws
    -> Pixel
  {
    if amount == 0 { return before }
    if amount == 1 { return after }
    let remainder = 1 - amount
    let weightedAlpha = after.a * amount
    let alpha = RGB32NormalRenderer.multiplyAdd(before.a, remainder, to: weightedAlpha, arithmetic: arithmetic)
    guard alpha > 0 else { return .clear }
    let ratio = unit(weightedAlpha / alpha)
    func channel(_ b: Float, _ a: Float) -> Float {
      opaque ? RGB32NormalRenderer.multiplyAdd(a, amount, to: b * remainder, arithmetic: arithmetic)
        : RGB32NormalRenderer.multiplyAdd(a - b, ratio, to: b, arithmetic: arithmetic)
    }
    let result = Pixel(
      channel(before.r, after.r), channel(before.g, after.g), channel(before.b, after.b), alpha)
    guard result.isFinite else {
      throw CraftError.invalid("Group composition exceeds the floating-point range.")
    }
    return result
  }
}
