import Foundation
import PhotoCraftCore

/// Immutable, matched document/composite pair. Only the renderer can create a valid snapshot.
public struct RenderSnapshot: Sendable {
  public enum Update: Equatable, Sendable {
    case full, unchanged
    case region(IntRect)
  }
  public let document: CraftDocument
  public let surface: Surface
  public let update: Update
}

extension Renderer {
  /// Reuses a matched alternate image after toggling back to an already rendered
  /// layer visibility state. Its damage is relative to the currently shown image.
  public static func renderVisibility(_ document: CraftDocument, reusing previous: RenderSnapshot?,
    alternate: RenderSnapshot?
  ) throws -> RenderSnapshot {
    try Task.checkCancellation()
    if let alternate, alternate.document == document {
      return RenderSnapshot(document: document, surface: alternate.surface, update: .full)
    }
    return try render(document, reusing: previous)
  }

  /// Reuses pixels only when every compositing input outside the damaged region is unchanged.
  /// Neighborhood adjustments opt out of local reuse because a changed input can affect
  /// pixels outside the damaged region.
  public static func render(_ d: CraftDocument, reusing previous: RenderSnapshot? = nil) throws
    -> RenderSnapshot
  {
    try Task.checkCancellation()
    try d.validate()
    return try renderValidated(d, reusing: previous)
  }
  // Only used by this module after validation, or by a sealed stroke session that
  // can change nothing except pixels produced by the bounded native brush engine.
  static func renderValidated(_ d: CraftDocument, reusing previous: RenderSnapshot?) throws -> RenderSnapshot {
    try Task.checkCancellation()
    let damage = try previous.map { try renderDamage(from: $0.document, to: d) } ?? .full
    let surface: Surface
    switch damage {
    case .full:
      surface = try compositeValidated(d)
    case .unchanged:
      surface = previous!.surface
    case .region(let region):
      if region.width * region.height > Surface.maximumDensePixels {
        return RenderSnapshot(document: d, surface: try compositeValidated(d), update: .full)
      }
      let patch = try compositeValidated(d, region: region)
      var result = previous!.surface
      if try result.replaceFloatCompositeRegion(region, from: patch) {
        surface = result
        break
      }
      if result.colorEncoding == .linearRGB {
        for y in region.y..<region.y + region.height {
          try Task.checkCancellation()
          for x in region.x..<region.x + region.width {
            result.setLinearPixel(x: x, y: y, patch.linearPixel(x: x, y: y))
          }
        }
      } else {
        try result.mapPixels(in: region) { x, y, _ in patch.pixel(x: x, y: y) }
      }
      surface = result
    }
    try Task.checkCancellation()
    return RenderSnapshot(document: d, surface: surface, update: damage)
  }

  private static func renderDamage(from old: CraftDocument, to d: CraftDocument) throws
    -> RenderSnapshot.Update
  {
    guard old.id == d.id, old.width == d.width, old.height == d.height, old.globalLight==d.globalLight,
      old.depth == d.depth, old.colorSpace == d.colorSpace, old.sourceICC == d.sourceICC,
      old.workingICC == d.workingICC
    else { return .full }
    // Ink projections and channel-only canvases have no raster layer to
    // invalidate. Their numerical planes are the inputs to the preview.
    if old.inkMode != d.inkMode || old.isChannelOnly != d.isChannelOnly { return .full }
    if d.isChannelOnly, old.alphaChannels?.first?.pixels != d.alphaChannels?.first?.pixels { return .full }
    // Entering or leaving the single RGB16 Background path changes whether the
    // canvas passes through Normal blend math. Reuse would keep mixed rules.
    if (singleBakedRGB16Background(in: old) != nil) != (singleBakedRGB16Background(in: d) != nil) { return .full }
    if d.depth == .u16,
      usesIntegerNormalRasterComposite(old, includingRGB16PixelMasks: true)
        != usesIntegerNormalRasterComposite(d, includingRGB16PixelMasks: true) { return .full }
    if old.layers.count != d.layers.count {
      return try addedMaskedAdjustmentDamage(from: old, to: d)
        ?? addedPlainRasterDamage(from: old, to: d) ?? .full
    }
    if old != d, (old.layers + d.layers).contains(where: { ($0.style != nil && $0.style?.isChannelBlendingOnly != true) || $0.smartFilters != nil }) { return .full }
    var localVisibility: Bool?
    let oldPatterns = old.patterns ?? []
    let newPatterns = d.patterns ?? []
    guard oldPatterns.count == newPatterns.count else { return .full }
    for (before, after) in zip(oldPatterns, newPatterns) {
      guard before.id == after.id, before.name == after.name,
        try before.surface.changedTileBounds(comparedTo: after.surface) == nil
      else { return .full }
    }
    var region: IntRect?
    func include(_ r: IntRect) {
      guard r.width > 0, r.height > 0 else { return }
      if let prior = region {
        let x = min(prior.x, r.x)
        let y = min(prior.y, r.y)
        region = IntRect(
          x: x, y: y, width: max(prior.x + prior.width, r.x + r.width) - x,
          height: max(prior.y + prior.height, r.y + r.height) - y)
      } else {
        region = r
      }
    }
    for (before, after) in zip(old.layers, d.layers) {
      try Task.checkCancellation()
      if case .adjustment(let a) = after.content {
        // Exhaustive switch deliberately makes any new adjustment reconsider locality.
        switch a {
        case .modern(let modern):
          if modern.needsNeighborhood, old != d { return .full }
        case .source, .levels, .curves, .hueSaturation, .colorBalance, .classic, .colorLookup, .tonalSteps, .gradientMap, .exposure,
          .brightnessContrast, .saturation, .invert, .grayscale:
          break
        }
      }
      if before.visible != after.visible,
        after.style == nil, after.smartFilters == nil, after.smartObject == nil, after.warp == nil,
        after.sourceProjection == nil, after.importedSmartAppearance == nil,
        case .raster(let pixels) = after.content {
        var aligned = before
        aligned.visible = after.visible
        if aligned == after {
          if localVisibility == nil { localVisibility = canLocalizeVisibility(from: old, to: d) }
          guard localVisibility == true else { return .full }
          include(footprint(IntRect(x: 0, y: 0, width: pixels.width, height: pixels.height),
            transform: after.coordinateTransform, padding: after.affine == nil ? 0 : 1, document: d))
          continue
        }
      }
      var lhs = before
      var rhs = after
      var rasters: [(Surface, Surface, Transform2D, Double)] = []
      var resizedRaster: (Surface, Surface)?
      if case .raster(let a) = before.content, case .raster(let b) = after.content {
        lhs.content = .fill(.clear)
        rhs.content = .fill(.clear)
        if a.width != b.width || a.height != b.height {
          guard a.depth == b.depth, a.colorEncoding == b.colorEncoding,
            old.modeDescriptor == nil, old.restrictedMode == nil, old.inkMode == nil, !old.isChannelOnly,
            d.modeDescriptor == nil, d.restrictedMode == nil, d.inkMode == nil, !d.isChannelOnly,
            old.animation == nil, old.videoTimeline == nil, old.variables == nil,
            d.animation == nil, d.videoTimeline == nil, d.variables == nil,
            !requiresFullComposition(d),
            plainTransparentRaster(before, a), plainTransparentRaster(after, b)
          else { return .full }
          // An expanding raster can change its storage origin without moving its contents.
          lhs.x = rhs.x
          lhs.y = rhs.y
          resizedRaster = (a, b)
        } else {
          rasters.append((a, b, after.coordinateTransform, after.affine == nil ? 0 : 1))
        }
      }
      if let a = before.mask, let b = after.mask {
        lhs.mask = nil
        rhs.mask = nil
        let properties = after.effectiveMaskProperties
        let feather =
          properties.enabled && properties.feather > 0
          ? MaskSampler.featherDamageRadius(properties.feather) : 0
        rasters.append((a, b, after.maskCoordinateTransform, feather + 1))
      }
      guard lhs == rhs else { return .full }
      // Equatable treats -0 and +0 as equal. Their signs can affect floating-point output;
      // compare exact scalar representations too. Raster buffers are already stripped and
      // non-rendering source tags need not be serialized. Sorted keys make this deterministic.
      lhs.sourceTags = nil
      rhs.sourceTags = nil
      // NativeModeRaster equality already compares exact logical sample words,
      // profiles and intent. Never serialize its raw buffers for scalar checks.
      lhs.nativeMode = nil
      rhs.nativeMode = nil
      let encoder = JSONEncoder()
      encoder.outputFormatting = .sortedKeys
      guard try encoder.encode(lhs) == encoder.encode(rhs) else { return .full }
      if let (a, b) = resizedRaster {
        // Outside both allocated extents, each integer-aligned raster is clear.
        for (pixels, layer) in [(a, before), (b, after)] {
          let clear = try Surface(width: pixels.width, height: pixels.height,
            depth: pixels.depth, colorEncoding: pixels.colorEncoding)
          if let occupied = try pixels.changedTileBounds(comparedTo: clear) {
            include(footprint(occupied, transform: layer.coordinateTransform, padding: 0, document: d))
          }
        }
      }
      for (a, b, transform, padding) in rasters {
        // Changed geometry can also change mask edge-extension rules. Fully invalidate it.
        guard a.width == b.width, a.height == b.height, a.depth == b.depth else { return .full }
        if let changed = try b.changedTileBounds(comparedTo: a) {
          if case .gradientFill(let fill) = after.content, fill.aligned,
            try fill.frame(for: before, width: d.width, height: d.height)
              != fill.frame(for: after, width: d.width, height: d.height)
          {
            return .full
          }

          include(footprint(changed, transform: transform, padding: padding, document: d))
        }
      }
    }
    guard let region else { return .unchanged }
    if localVisibility == true, region == IntRect(x: 0, y: 0, width: d.width, height: d.height) {
      return .full
    }
    return .region(region)
  }

  private static func canLocalizeVisibility(from old: CraftDocument, to new: CraftDocument) -> Bool {
    guard old.animation == nil, new.animation == nil, old.videoTimeline == nil, new.videoTimeline == nil,
      old.variables == nil, new.variables == nil, new.colorMode == .rgb, !new.isChannelOnly,
      !requiresFullComposition(new),
      (old.layers + new.layers).allSatisfy({ $0.parentID == nil && !$0.isClipped && $0.group == nil })
    else { return false }
    if new.depth == .f32 { return RGB32NormalRenderer.preservesOutsideVisibilityRegion(from: old, to: new) }
    // A hidden raster can change the integer compositor used by every layer.
    return usesIntegerNormalRasterComposite(old, includingRGB16PixelMasks: true)
      == usesIntegerNormalRasterComposite(new, includingRGB16PixelMasks: true)
  }

  private static func plainTransparentRaster(_ layer: Layer, _ pixels: Surface) -> Bool {
    pixels.defaultPixel.hasSameBits(as: .clear) && !layer.isBackground
      && layer.affine == nil && layer.warp == nil && layer.parentID == nil && layer.clipped != true
      && layer.mask == nil && layer.vectorMask == nil && layer.style == nil
      && layer.smartObject == nil && layer.smartFilters == nil && layer.nativeMode == nil
      && layer.sourceProjection == nil && layer.importedSmartAppearance == nil
      && layer.video == nil && layer.videoTiming == nil && layer.videoKeyframes == nil
  }

  /// A plain correction placed over a flat raster stack only contributes inside
  /// its alpha coverage. Inserting it lower can change a clipping base.
  private static func addedPlainRasterDamage(from old: CraftDocument, to d: CraftDocument) throws
    -> RenderSnapshot.Update? {
    guard d.layers.count == old.layers.count + 1, let layer = d.layers.last,
      d.animation == nil, d.videoTimeline == nil, d.variables == nil,
      d.modeDescriptor == nil, d.restrictedMode == nil, d.inkMode == nil, !d.isChannelOnly,
      case .raster(let pixels) = layer.content, plainTransparentRaster(layer, pixels),
      pixels.width == d.width, pixels.height == d.height, pixels.depth == d.depth,
      layer.x == 0, layer.y == 0
    else { return nil }
    var plain = Layer(name: layer.name, content: layer.content)
    plain.id = layer.id
    guard layer == plain, old.layers.allSatisfy({ existing in
      guard case .raster = existing.content else { return false }
      return existing.parentID == nil && !existing.isClipped && existing.style == nil
        && existing.smartObject == nil && existing.smartFilters == nil && existing.warp == nil
        && existing.sourceProjection == nil && existing.importedSmartAppearance == nil
    }) else { return nil }
    var remainder = d
    remainder.layers.removeLast()
    remainder.activeLayerID = old.activeLayerID
    remainder.vanishingPoint = old.vanishingPoint
    guard remainder == old, try renderDamage(from: old, to: remainder) == .unchanged else { return nil }
    return try pixels.contentBounds().map { .region($0) } ?? .unchanged
  }

  /// A newly painted plain top adjustment cannot affect pixels outside its black mask.
  /// Other insertions retain full rendering, including any change to the prior stack.
  private static func addedMaskedAdjustmentDamage(from old: CraftDocument, to d: CraftDocument) throws
    -> RenderSnapshot.Update? {
    guard d.layers.count == old.layers.count + 1, let layer = d.layers.last, layer.opacity > 0,
      d.animation == nil, d.videoTimeline == nil, d.variables == nil,
      d.modeDescriptor == nil, d.restrictedMode == nil, d.inkMode == nil,
      case .adjustment(let adjustment) = layer.content, let mask = layer.mask,
      mask.width == d.width, mask.height == d.height, mask.depth == d.depth,
      mask.defaultPixel.hasSameBits(as: Pixel.black) else { return nil }
    var plain = Layer(name: layer.name, content: layer.content)
    plain.id = layer.id; plain.opacity = layer.opacity; plain.blendMode = layer.blendMode; plain.mask = mask
    guard plain == layer else { return nil }
    switch adjustment {
    case .source: return nil
    case .modern(let value): if value.needsNeighborhood { return nil }
    case .levels, .curves, .hueSaturation, .colorBalance, .classic, .colorLookup,
      .tonalSteps, .gradientMap, .exposure, .brightnessContrast, .saturation, .invert, .grayscale: break
    }
    for existing in old.layers {
      guard existing.style == nil, existing.smartFilters == nil else { return nil }
      if case .adjustment(.modern(let value)) = existing.content, value.needsNeighborhood { return nil }
    }
    var remainder = d; remainder.layers.removeLast(); remainder.activeLayerID = old.activeLayerID
    guard remainder == old, try renderDamage(from: old, to: remainder) == .unchanged else { return nil }
    // Preserve semantic admission errors even when an entirely black mask changes no pixels.
    _ = try adjustment.spatialEvaluator(depth: d.depth)
    let black = try Surface(width: mask.width, height: mask.height, depth: mask.depth, fill: .black)
    guard let changed = try mask.changedTileBounds(comparedTo: black) else { return .unchanged }
    return .region(footprint(changed, transform: .identity, padding: 1, document: d))
  }

  private static func footprint(
    _ r: IntRect, transform: Transform2D, padding: Double, document d: CraftDocument
  ) -> IntRect {
    let left = Double(r.x) - padding
    let top = Double(r.y) - padding
    let right = Double(r.x + r.width) + padding
    let bottom = Double(r.y + r.height) + padding
    let corners = [
      transform.point(left, top), transform.point(right, top),
      transform.point(left, bottom), transform.point(right, bottom),
    ]
    // Clip floating-point bounds before converting to Int. Valid layer transforms may map
    // an off-canvas raster far beyond the supported document extent.
    let x0 = Int(max(0, min(Double(d.width), floor(corners.map(\.x).min()!))))
    let y0 = Int(max(0, min(Double(d.height), floor(corners.map(\.y).min()!))))
    let x1 = Int(max(0, min(Double(d.width), ceil(corners.map(\.x).max()!))))
    let y1 = Int(max(0, min(Double(d.height), ceil(corners.map(\.y).max()!))))
    return IntRect(x: x0, y: y0, width: max(0, x1 - x0), height: max(0, y1 - y0))
  }
}
