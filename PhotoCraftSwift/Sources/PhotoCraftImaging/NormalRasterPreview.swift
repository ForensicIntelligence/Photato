import Foundation
import PhotoCraftCore

/// Compose a bounded preview in the same order and precision as a flat Normal stack.
package enum NormalRasterPreview {
  package static func supports(_ document: CraftDocument) -> Bool {
    document.layers.allSatisfy { layer in
      guard !layer.isGroup, layer.parentID == nil, !layer.isClipped else { return false }
      guard layer.visible, layer.opacity > 0 else { return true }
      guard case let .raster(source) = layer.content, source.depth == document.depth,
        source.colorEncoding == (document.depth == .f32 ? .linearRGB : .sRGB),
        layer.affine == nil, layer.blendMode == .normal,
        layer.vectorMask == nil, layer.style == nil, layer.smartObject == nil,
        layer.smartFilters == nil, layer.importedSmartAppearance == nil,
        layer.warp == nil, layer.sourceProjection == nil, layer.nativeMode == nil,
        layer.video == nil else { return false }
      if let mask = layer.mask {
        guard document.depth != .f32, mask.width == document.width, mask.height == document.height,
          layer.maskCoordinateTransform == .identity, layer.effectiveMaskProperties.feather == 0 else { return false }
      }
      // An aligned RGB32 stack can share the full-canvas alpha decisions.
      return document.depth != .f32 || (layer.x == 0 && layer.y == 0
        && source.width == document.width && source.height == document.height)
    }
  }

  package static func composite(_ document: CraftDocument, region: IntRect, replacing layerID: UUID,
    with edited: Surface?) throws -> Surface?
  {
    let layers = document.layers.filter { $0.visible && $0.opacity > 0 }
    let usesPagedMaskComposition = document.width > Surface.maximumDensePixels / document.height
      && layers.contains(where: { $0.mask != nil })
    var uniformAlpha: [UUID: Float] = [:]
    var mayHaveVariableTargetAlpha = false
    if document.depth == .f32 {
      for layer in layers {
        guard case let .raster(source) = layer.content else { return nil }
        let candidate = layer.id == layerID ? edited : nil
        if let alpha = try RGB32NormalRenderer.uniformRasterAlpha(candidate ?? source) {
          uniformAlpha[layer.id] = alpha
          if candidate != nil {
            // A uniform viewport does not prove uniform edited alpha outside it.
            mayHaveVariableTargetAlpha = try alpha != 1 || !source.isOpaque()
          }
        }
      }
    }
    var variableAlpha = uniformAlpha
    variableAlpha.removeValue(forKey: layerID)

    let local = IntRect(x: 0, y: 0, width: region.width, height: region.height)
    let builder = try Surface.PagedBuilder(width: local.width, height: local.height,
      depth: .f32, fill: .clear, colorEncoding: document.depth == .f32 ? .linearRGB : .sRGB)
    for rect in GeometryPatchRegions(width: local.width, height: local.height, rectangles: [local]) {
      try Task.checkCancellation()
      let bounds = IntRect(x: region.x + rect.x, y: region.y + rect.y, width: rect.width, height: rect.height)
      var patch = try CraftDocument(width: rect.width, height: rect.height, depth: document.depth)
      patch.layers = try layers.map { layer in
        guard case let .raster(source) = layer.content else {
          throw CraftError.invalid("The Normal preview requires raster layers.")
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
      let composite: Surface
      if document.depth == .f32 {
        let patchRegion = IntRect(x: 0, y: 0, width: patch.width, height: patch.height)
        let backdrop = try Renderer.emptyCanvas(patch)
        guard let primary = try RGB32NormalRenderer.composite(patch, over: backdrop, region: patchRegion,
          uniformCanvasAlpha: uniformAlpha) else { return nil }
        if mayHaveVariableTargetAlpha {
          let alternate = try RGB32NormalRenderer.composite(patch, over: backdrop, region: patchRegion,
            uniformCanvasAlpha: variableAlpha)
          guard primary == alternate else { return nil }
        }
        composite = primary
      } else if usesPagedMaskComposition {
        // This path applies the mask before composing the stored raster
        // samples. Keep the original document's depth and rounding order.
        guard let paged = try SparseCanvasRenderer.composite(patch) else { return nil }
        composite = paged
      } else {
        composite = try Renderer.composite(patch)
      }
      try builder.append(composite, atX: rect.x, atY: rect.y)
    }
    return try builder.finish()
  }
}
