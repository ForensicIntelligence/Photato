import Foundation
import PhotoCraftCore

/// Compose a bounded preview in the same order and precision as a flat raster stack.
package enum RasterStackPreview {
  private static func visible(_ layer: Layer) -> Bool {
    layer.visible && layer.opacity > 0
  }

  package static func supports(_ document: CraftDocument) -> Bool {
    let needsRGB32AlphaFacts = document.depth == .f32 &&
      document.layers.filter(visible).allSatisfy { $0.blendMode == .normal }
    return document.layers.allSatisfy { layer in
      guard !layer.isGroup, layer.parentID == nil, !layer.isClipped else { return false }
      // Legacy adjustments can quantize stored samples at zero opacity.
      if layer.visible, case .adjustment(.source) = layer.content { return false }
      guard visible(layer) else { return true }
      guard case let .raster(source) = layer.content, source.depth == document.depth,
        source.colorEncoding == (document.depth == .f32 ? .linearRGB : .sRGB),
        layer.affine == nil,
        layer.vectorMask == nil, layer.style == nil, layer.smartObject == nil,
        layer.smartFilters == nil, layer.importedSmartAppearance == nil,
        layer.warp == nil, layer.sourceProjection == nil, layer.nativeMode == nil,
        layer.video == nil else { return false }
      if let mask = layer.mask {
        guard mask.width == document.width, mask.height == document.height,
          layer.maskCoordinateTransform == .identity, layer.effectiveMaskProperties.feather == 0 else { return false }
      }
      // Only the optimized RGB32 Normal path uses global alpha decisions.
      return !needsRGB32AlphaFacts || (layer.x == 0 && layer.y == 0
        && source.width == document.width && source.height == document.height)
    }
  }

  private enum SingleRasterCopy {
    case allowed, disabled, uncertain
  }

  private static func singleRasterCopy(_ layer: Layer, edited: Surface?) throws -> SingleRasterCopy {
    guard layer.opacity == 1, layer.blendMode == .normal,
      case let .raster(source) = layer.content else { return .disabled }
    if layer.mask != nil, try !MaskSampler(layer: layer).hasFullCoverageAtStoredCenters() { return .disabled }
    if try source.isOpaque() { return .allowed }
    return edited == nil ? .disabled : .uncertain
  }

  package static func composite(_ document: CraftDocument, region: IntRect, replacing layerID: UUID,
    with edited: Surface?) throws -> Surface?
  {
    let layers = document.layers.filter(visible)
    let paged = document.width > Surface.maximumDensePixels / document.height
    if layers.contains(where: { $0.blendMode == .dissolve }) {
      return try compositeDissolve(document, region: region, replacing: layerID, with: edited, paged: paged)
    }
    let normalStack = layers.allSatisfy { $0.blendMode == .normal }
    let usesSparseComposition = paged && (!normalStack || layers.contains { $0.mask != nil })
    let singleCopy: SingleRasterCopy
    if usesSparseComposition, layers.count == 1, let layer = layers.first {
      singleCopy = try singleRasterCopy(layer, edited: edited)
    } else {
      singleCopy = .allowed
    }
    let alpha = document.depth == .f32 && normalStack
      ? try alphaFacts(document, layers: layers, target: layerID, edited: edited, paged: paged) : nil

    let local = IntRect(x: 0, y: 0, width: region.width, height: region.height)
    let builder = try Surface.PagedBuilder(width: local.width, height: local.height,
      depth: .f32, fill: .clear, colorEncoding: document.depth == .f32 ? .linearRGB : .sRGB)
    for rect in GeometryPatchRegions(width: local.width, height: local.height, rectangles: [local]) {
      try Task.checkCancellation()
      let bounds = IntRect(x: region.x + rect.x, y: region.y + rect.y, width: rect.width, height: rect.height)
      var patch = try CraftDocument(width: rect.width, height: rect.height, depth: document.depth)
      patch.layers = try layers.map { layer in
        guard case let .raster(source) = layer.content else {
          throw CraftError.invalid("The preview requires raster layers.")
        }
        let samples: Surface
        if let edited, layer.id == layerID {
          samples = try edited.cropped(to: rect)
        } else {
          let translated = IntRect(x: bounds.x - layer.x, y: bounds.y - layer.y,
            width: bounds.width, height: bounds.height)
          if translated == translated.clipped(toWidth: source.width, height: source.height) {
            samples = try source.cropped(to: translated)
          } else {
            samples = try RasterGeometry.render(source, transform: layer.coordinateTransform,
              bounds: bounds, method: .nearest)
          }
        }
        var local = layer
        local.x = 0
        local.y = 0
        local.content = .raster(samples)
        if let mask = layer.mask {
          local.mask = try mask.cropped(to: bounds)
          var properties = layer.effectiveMaskProperties
          properties.transform = .identity
          local.maskProperties = properties
        }
        return local
      }
      patch.activeLayerID = layerID
      func sparse(_ facts: RGB32NormalRenderer.AlphaFacts? = nil) throws -> Surface? {
        let result = try SparseCanvasRenderer.composite(patch, alphaFacts: facts,
          permitsSingleOpaqueCopy: singleCopy != .disabled)
        if singleCopy == .uncertain {
          // A viewport with opaque samples can still have a translucent full
          // layer. Show it early only when both sparse paths give these bits.
          let blended = try SparseCanvasRenderer.composite(patch, alphaFacts: facts,
            permitsSingleOpaqueCopy: false)
          guard result == blended else { return nil }
        }
        return result
      }
      let composite: Surface
      if let alpha {
        func render(_ facts: RGB32NormalRenderer.AlphaFacts) throws -> Surface? {
          if paged { return try sparse(facts) }
          let patchRegion = IntRect(x: 0, y: 0, width: patch.width, height: patch.height)
          return try RGB32NormalRenderer.composite(patch, over: Renderer.emptyCanvas(patch),
            region: patchRegion, alphaFacts: facts)
        }
        guard let primary = try render(alpha.primary) else { return nil }
        if let alternate = alpha.alternate, try primary != render(alternate) { return nil }
        composite = primary
      } else if usesSparseComposition {
        // Keep the full sparse compositor's sample order for masks and non-Normal modes.
        guard let projected = try sparse() else { return nil }
        composite = projected
      } else {
        composite = try Renderer.composite(patch)
      }
      try builder.append(composite, atX: rect.x, atY: rect.y)
    }
    return try builder.finish()
  }

  private static func compositeDissolve(_ document: CraftDocument, region: IntRect,
    replacing layerID: UUID, with edited: Surface?, paged: Bool) throws -> Surface?
  {
    // Dissolve uses the document position when deciding which pixels to draw.
    // Replace only the edited raster samples in a private render snapshot.
    var snapshot = document
    if let edited {
      guard edited.width == region.width, edited.height == region.height,
        let index = snapshot.layers.firstIndex(where: { $0.id == layerID }) else { return nil }
      var layer = snapshot.layers[index]
      let maskPosition = layer.maskCoordinateTransform
      layer.x = region.x
      layer.y = region.y
      layer.content = .raster(edited)
      if layer.mask != nil {
        var properties = layer.effectiveMaskProperties
        properties.transform = try layer.coordinateTransform.inverted() * maskPosition
        layer.maskProperties = properties
      }
      snapshot.layers[index] = layer
    }
    let preview = if paged {
      try PagedCanvasRenderer.composite(snapshot, region: region)
    } else {
      try Renderer.compositePrepared(snapshot, region: region)
    }
    return try preview.cropped(to: region)
  }

  private static func alphaFacts(_ document: CraftDocument, layers: [Layer], target: UUID,
    edited: Surface?, paged: Bool) throws -> (primary: RGB32NormalRenderer.AlphaFacts, alternate: RGB32NormalRenderer.AlphaFacts?)
  {
    let canvas = IntRect(x: 0, y: 0, width: document.width, height: document.height)
    let base = layers.first
    let maskAllowsOpaqueBase: Bool
    if let base, base.opacity == 1, base.mask != nil {
      maskAllowsOpaqueBase = try MaskSampler(layer: base).hasFullCoverageAtStoredCenters()
    } else {
      maskAllowsOpaqueBase = base?.opacity == 1
    }

    var masked = Set<UUID>()
    var uniform: [UUID: Float] = [:]
    var mayHaveVariableTargetAlpha = false
    for layer in layers {
      guard case let .raster(source) = layer.content else {
        throw CraftError.invalid("The preview requires raster layers.")
      }
      if layer.mask != nil {
        let hasMask = paged ? layer.effectiveMaskProperties.enabled
          : try LayerMaskSampler.make(layer: layer, document: document, pixelRegion: canvas) != nil
        if hasMask {
          masked.insert(layer.id)
          guard layer.id == base?.id, maskAllowsOpaqueBase else { continue }
        }
      }
      let candidate = layer.id == target ? edited : nil
      if let alpha = try RGB32NormalRenderer.uniformRasterAlpha(candidate ?? source) {
        uniform[layer.id] = alpha
        if candidate != nil {
          // A uniform viewport does not prove uniform edited alpha outside it.
          mayHaveVariableTargetAlpha = try alpha != 1 || !source.isOpaque()
        }
      }
    }
    let opaque = base.map { maskAllowsOpaqueBase && uniform[$0.id] == 1 } ?? false
    let primary = RGB32NormalRenderer.AlphaFacts(opaqueBase: opaque, uniformAlpha: uniform, maskedLayers: masked)
    guard mayHaveVariableTargetAlpha else { return (primary, nil) }
    var alternate = primary
    alternate.uniformAlpha.removeValue(forKey: target)
    if base?.id == target { alternate.opaqueBase = false }
    return (primary, alternate)
  }

}
