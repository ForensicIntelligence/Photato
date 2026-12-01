import Foundation
import PhotoCraftCore

/// Compose bounded raster previews in the original stacking order and precision.
package enum RasterStackPreview {
  private static func visible(_ layer: Layer) -> Bool {
    layer.visible && layer.opacity > 0
  }

  package static func hasHierarchy(_ document: CraftDocument) -> Bool {
    document.layers.contains { $0.isGroup || $0.parentID != nil || $0.isClipped }
  }

  private static func usesDocumentMaskGeometry(_ layer: Layer, in document: CraftDocument) -> Bool {
    guard let mask = layer.mask, layer.effectiveMaskProperties.enabled else { return false }
    return mask.width != document.width || mask.height != document.height
      || layer.maskCoordinateTransform != .identity || layer.effectiveMaskProperties.feather > 0
  }

  private static func requiresDocumentComposition(_ document: CraftDocument, layers: [Layer]) -> Bool {
    hasHierarchy(document) || layers.contains {
      $0.blendMode == .dissolve || $0.vectorMask != nil || usesDocumentMaskGeometry($0, in: document)
    }
  }

  package static func supports(_ document: CraftDocument) -> Bool {
    let layers = document.layers.filter(visible)
    let needsAlignedRGB32 = document.depth == .f32 && !requiresDocumentComposition(document, layers: layers)
      && layers.allSatisfy { $0.blendMode == .normal }
    return document.layers.allSatisfy { layer in
      // Legacy adjustments can quantize stored samples at zero opacity.
      if layer.visible, case .adjustment(.source) = layer.content { return false }
      guard visible(layer) else { return true }
      guard layer.affine == nil,
        layer.style == nil, layer.smartObject == nil,
        layer.smartFilters == nil, layer.importedSmartAppearance == nil,
        layer.warp == nil, layer.sourceProjection == nil, layer.nativeMode == nil,
        layer.video == nil else { return false }
      if layer.mask != nil, layer.effectiveMaskProperties.enabled {
        let transform = layer.maskCoordinateTransform
        guard transform.a == 1, transform.b == 0, transform.c == 0, transform.d == 1,
          Int(exactly: transform.tx) != nil, Int(exactly: transform.ty) != nil else { return false }
      }
      if let group = layer.group { return group.artboard == nil && group.frame == nil }
      guard case let .raster(source) = layer.content, source.depth == document.depth,
        source.colorEncoding == (document.depth == .f32 ? .linearRGB : .sRGB) else { return false }
      // The flat RGB32 shortcut needs aligned sources to reuse alpha facts.
      return !needsAlignedRGB32 || (layer.x == 0 && layer.y == 0
        && source.width == document.width && source.height == document.height)
    }
  }

  private enum SingleRasterCopy {
    case allowed, disabled, uncertain
  }

  private static func singleRasterCopy(_ layer: Layer, edited: Surface?) throws -> SingleRasterCopy {
    guard layer.opacity == 1, layer.blendMode == .normal,
      case let .raster(source) = layer.content else { return .disabled }
    if layer.mask != nil, layer.effectiveMaskProperties.enabled,
      try !MaskSampler(layer: layer).hasFullCoverageAtStoredCenters() { return .disabled }
    if try source.isOpaque() { return .allowed }
    return edited == nil ? .disabled : .uncertain
  }

  package static func composite(_ document: CraftDocument, region: IntRect, replacing layerID: UUID,
    with edited: Surface?) throws -> Surface?
  {
    let layers = document.layers.filter(visible)
    let paged = document.width > Surface.maximumDensePixels / document.height
    if requiresDocumentComposition(document, layers: layers) {
      return try compositeInDocument(document, region: region, replacing: layerID, with: edited, paged: paged)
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

    let profileKeys = [RGB32NormalRenderer.Arithmetic.metadataKey, RGB32NormalRenderer.whitePaddingKey]
    let profile = document.sourceMetadata?.filter { profileKeys.contains($0.key) }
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
        if let mask = layer.mask, layer.effectiveMaskProperties.enabled {
          local.mask = try mask.cropped(to: bounds)
          var properties = layer.effectiveMaskProperties
          properties.transform = .identity
          local.maskProperties = properties
        }
        return local
      }
      patch.activeLayerID = layerID
      // The patch changes storage and geometry while retaining the source rounding.
      patch.sourceMetadata = profile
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

  private static func compositeInDocument(_ document: CraftDocument, region: IntRect,
    replacing layerID: UUID, with edited: Surface?, paged: Bool) throws -> Surface?
  {
    func render(_ snapshot: CraftDocument) throws -> Surface {
      let preview = if paged {
        try PagedCanvasRenderer.composite(snapshot, region: region)
      } else {
        try Renderer.compositePrepared(snapshot, region: region, facts: CompositionFacts(snapshot))
      }
      return try preview.cropped(to: region)
    }
    guard let edited else { return try render(document) }
    guard edited.width == region.width, edited.height == region.height,
      let index = document.layers.firstIndex(where: { $0.id == layerID }),
      case let .raster(source) = document.layers[index].content,
      source.width == document.width, source.height == document.height,
      document.layers[index].coordinateTransform == .identity else { return nil }

    // Preserve the original layer's frame, mask and hierarchy. Only the
    // viewport samples are drawn; the implicit exterior supplies alpha facts.
    let extent = IntRect(x: -region.x, y: -region.y, width: source.width, height: source.height)
    var snapshot = document
    func renderWithExteriorAlpha(_ alpha: Float) throws -> Surface {
      snapshot.layers[index].content = .raster(try edited.expanded(to: extent, fill: Pixel(0, 0, 0, alpha)))
      return try render(snapshot)
    }
    guard document.depth == .f32,
      let alpha = try RGB32NormalRenderer.uniformRasterAlpha(edited) else {
      return try renderWithExteriorAlpha(0)
    }
    let primary = try renderWithExteriorAlpha(alpha)
    // A uniform viewport can belong to either a uniform or a variable entire
    // layer. Preserve exact samples whichever group opacity rules Apply uses.
    if region.width != source.width || region.height != source.height,
      try alpha != 1 || !source.isOpaque() {
      guard try primary == renderWithExteriorAlpha(alpha == 1 ? 0 : 1) else { return nil }
    }
    return primary
  }

  private static func alphaFacts(_ document: CraftDocument, layers: [Layer], target: UUID,
    edited: Surface?, paged: Bool) throws -> (primary: RGB32NormalRenderer.AlphaFacts, alternate: RGB32NormalRenderer.AlphaFacts?)
  {
    let canvas = IntRect(x: 0, y: 0, width: document.width, height: document.height)
    let base = layers.first
    let maskAllowsOpaqueBase: Bool
    if let base, base.opacity == 1, base.mask != nil, base.effectiveMaskProperties.enabled {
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
