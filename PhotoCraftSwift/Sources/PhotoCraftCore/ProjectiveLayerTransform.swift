import Foundation

/// Common document-space placement; each selected subtree member is mapped once.
public enum ProjectiveLayerTransform {
  public static func members(_ document:CraftDocument,layerIDs:[UUID])throws->Set<UUID> {
    let ids=try LayerCollectionTransform.members(document,layerIDs:layerIDs)
    guard document.colorMode == .rgb else{throw CraftError.unsupported("Projective layer transforms in other color modes need their native component workflow.")}
    for layer in document.layers where ids.contains(layer.id) {
      guard !document.isImageLocked(layer.id),layer.nativeMode==nil,layer.video==nil,!layer.hasGeometryKeyframes,
        layer.group?.artboard==nil,!(layer.warp?.isIdentity == false && layer.mask != nil && layer.effectiveMaskProperties.linked) else{throw CraftError.unsupported("Unlock image content. Projective artboard, native-mode, temporal and Warp with linked pixel-mask targets are not implemented yet.")}
      if layer.isGroup{continue}
      guard case .raster=layer.content,!layer.isBackground,
        layer.smartObject != nil || !document.isTransparencyLocked(layer.id),try layer.linkedSmartObjectPreview()==nil else{throw CraftError.unsupported("Projective whole-layer editing currently supports ordinary RGB pixel layers, resolved Smart Objects and their groups. Editable type/shapes and unresolved linked caches require separate support; no content is flattened.")}
      if let stack=layer.smartFilters {
        guard !stack.filters.contains(where:{$0.filter.puppet != nil || $0.filter.perspective != nil}) else{throw CraftError.unsupported("Projective placement of spatial Puppet/Perspective Smart Filter controls is not implemented yet.")}
      }
    }
    return ids
  }
  public static func available(_ document:CraftDocument,layerIDs:[UUID])->Bool{(try? members(document,layerIDs:layerIDs)) != nil}
  public static func apply(layerIDs:[UUID],matrix:ProjectiveTransform,interpolation:Resampling,to document:inout CraftDocument)throws {
    try Task.checkCancellation();try matrix.validate()
    if let affine=try matrix.affineValue(){try LayerCollectionTransform.apply(.init(layerIDs:layerIDs,matrix:affine,interpolation:interpolation),to:&document);return}
    let ids=try members(document,layerIDs:layerIDs)
    // Collections also guard the gaps between members. For one projected Smart
    // Object its source quad supplies the horizon check in the loop below.
    let singleProjectedArtwork = ids.count == 1 && document.layers.contains {
      ids.contains($0.id) && $0.smartObject != nil && $0.sourceProjection != nil
    }
    let boxes=try document.layers.filter{ids.contains($0.id)}.compactMap{layer->IntRect? in
      guard case .raster(let source)=layer.content else{return nil}
      return try (layer.sourceProjection ?? .identity).followed(by:layer.coordinateTransform).bounds(width:source.width,height:source.height)
    }
    if !singleProjectedArtwork, let first=boxes.first {
      let left=boxes.reduce(first.x){min($0,$1.x)},top=boxes.reduce(first.y){min($0,$1.y)},right=boxes.reduce(first.x+first.width){max($0,$1.x+$1.width)},bottom=boxes.reduce(first.y+first.height){max($0,$1.y+$1.height)}
      try matrix.validateSharedHorizon(left: left, top: top, right: right, bottom: bottom)
    }
    var candidate = document
    for index in candidate.layers.indices where ids.contains(candidate.layers[index].id) {
      try Task.checkCancellation()
      candidate.layers[index] = try transformedLayer(document.layers[index], matrix: matrix, interpolation: interpolation)
    }
    try candidate.validate()
    try Task.checkCancellation()
    document = candidate
  }

  static func transformedLayer(_ original: Layer, matrix: ProjectiveTransform, interpolation: Resampling,
    viewport: IntRect? = nil) throws -> Layer {
    var layer = original
    if var mask = original.vectorMask, mask.linked {
      mask.path = try ProjectiveVectorPath.apply(mask.path, matrix: matrix)
      layer.vectorMask = mask
    }
    if case .raster(let source) = original.content {
      let placed = try (original.sourceProjection ?? .identity)
        .followed(by: original.coordinateTransform).followed(by: matrix)
      let bounds = try placed.bounds(width: source.width, height: source.height)
      if original.smartObject != nil {
        layer.x = 0; layer.y = 0; layer.affine = nil
        layer.sourceProjection = placed
        layer.importedSmartAppearance = nil
        layer.warp = original.warp ?? WarpDefinition()
        layer.warp?.interpolation = interpolation
      } else {
        layer.content = .raster(try DocumentGeometry.viewportRaster(in: bounds, visible: viewport, like: source) { clip in
          try ProjectiveRaster.renderPaged(source, placement: placed, bounds: clip, method: interpolation)
        })
        layer.x = bounds.x; layer.y = bounds.y; layer.affine = nil
      }
    } else {
      layer.x = 0; layer.y = 0; layer.affine = nil
    }
    if let source = original.mask {
      var properties = original.effectiveMaskProperties
      if properties.linked {
        let placement = try matrix.preceded(by: original.maskCoordinateTransform)
        let bounds = try placement.bounds(width: source.width, height: source.height)
        // The stored mask covers the original transformed bounds. Include the
        // feather input halo before filling non-visible samples with exterior.
        let radius = properties.feather
        let halo = (radius > 0 ? Int(MaskSampler.featherDamageRadius(radius).rounded(.up)) : 0) + 2
        let expanded = viewport.map { region in
          IntRect(x: region.x - halo, y: region.y - halo, width: region.width + 2 * halo, height: region.height + 2 * halo)
        }
        let outside = properties.outside
        layer.mask = try DocumentGeometry.viewportRaster(in: bounds, visible: expanded, like: source,
          fill: Pixel(outside, outside, outside)) { clip in
            try ScalarPlaneProjection.render(source, placement: placement, bounds: clip, exterior: outside,
                                              interpolation: interpolation)
          }
        properties.transform = try layer.coordinateTransform.inverted() * .translation(Double(bounds.x), Double(bounds.y))
      } else {
        properties.transform = try layer.coordinateTransform.inverted() * original.maskCoordinateTransform
      }
      layer.maskProperties = properties
    }
    if let stack = original.smartFilters, let source = stack.mask, stack.maskProperties.linked {
      let placement = try ProjectiveTransform(stack.maskProperties.transform).followed(by: matrix)
      let bounds = try placement.bounds(width: source.width, height: source.height)
      layer.smartFilters?.mask = try ScalarPlaneProjection.render(source, placement: placement, bounds: bounds,
                                                                    exterior: stack.maskProperties.outside, interpolation: interpolation)
      layer.smartFilters?.maskProperties.transform = .translation(Double(bounds.x), Double(bounds.y))
    }
    if let viewport, original.smartObject != nil {
      layer = try WarpRaster.baked(layer, viewport: viewport)
      layer.smartObject = nil
    }
    return layer
  }
}
