import Foundation
import CoreGraphics
import PhotoCraftCore
import PhotoCraftImaging

struct SelectedPixelTransformPreviewSource:Sendable {
  let document:CraftDocument
  let sx:Double,sy:Double
  static func prepare(_ original: CraftDocument, maximumDimension: Int = 1024) throws -> Self {
    let ratio=min(1,Double(maximumDimension)/Double(max(original.width,original.height))),width=max(1,Int((Double(original.width)*ratio).rounded())),height=max(1,Int((Double(original.height)*ratio).rounded()))
    var proxy=original
    if width != original.width || height != original.height {try Command.imageSize(width,height,original.pixelsPerInch,.bilinear).apply(to:&proxy)}
    return Self(document:proxy,sx:Double(width)/Double(original.width),sy:Double(height)/Double(original.height))
  }
  func pathImage(_ request: PathTransformGroupRequest) throws -> SelectedPixelTransformPreviewImage {
    var proxy = document
    let projection = try request.matrix.preceded(by: .scale(1 / sx, 1 / sy)).followed(by: .scale(sx, sy))
    try PathTransformGroupRequest(choices: request.choices, matrix: projection).nativeCommand.apply(to: &proxy)
    let surface = try Renderer.render(proxy).surface
    return SelectedPixelTransformPreviewImage(try ColorManagement.displayImage(surface, in: proxy))
  }
  func image(layerID:UUID,matrix:ProjectiveTransform,interpolation:Resampling,backgroundColor:Pixel? = nil,copy:Bool = false,pixelMask:Bool = false,maskViewMode:MaskViewMode? = nil,channelTarget:ChannelPlaneTarget? = nil,channelBackgroundValue:Float = 1,channelOverlay:Bool = false,collectionLayerIDs:[UUID]? = nil,collectionCopy:Bool=false)throws->SelectedPixelTransformPreviewImage {
    var proxy=document
    let projection=try matrix.preceded(by:.scale(1/sx,1/sy)).followed(by:.scale(sx,sy))
    if var ids=collectionLayerIDs{if collectionCopy{let before=Set(proxy.layers.map(\.id));try Command.duplicateLayers(Set(ids)).apply(to:&proxy);ids=proxy.layers.filter{!before.contains($0.id)}.map(\.id)};let request:LayerCollectionTransformRequest;if let affine=try projection.affineValue(){request = .init(layerIDs:ids,matrix:affine,interpolation:interpolation)}else{request = .init(layerIDs:ids,projection:projection,interpolation:interpolation)};try Command.transformLayers(request).apply(to:&proxy)}else if let target=channelTarget{try Command.transformChannel(.init(target:target,matrix:projection,interpolation:interpolation,backgroundValue:channelBackgroundValue)).apply(to:&proxy)}else if pixelMask{try Command.transformPixelMask(.init(layerID:layerID,matrix:projection,interpolation:interpolation)).apply(to:&proxy)}else{try Command.transformPixels(.init(layerID:layerID,matrix:projection,interpolation:interpolation,backgroundColor:backgroundColor,copy:copy)).apply(to:&proxy)}
    let surface=try Renderer.render(proxy).surface
    let maskImage=try maskViewMode.flatMap{mode in try proxy.layers.first(where:{$0.id==layerID}).map{try RasterIO.displayImage(Renderer.maskPresentation($0,mode:mode,width:proxy.width,height:proxy.height))}}
    let image=try channelTarget != nil ? ChannelPresentation.image(surface,document:proxy,target:channelTarget,overlay:channelOverlay):ColorManagement.displayImage(surface,in:proxy)
    return SelectedPixelTransformPreviewImage(image,maskImage:maskImage)
  }
}
/// The regional renderer is available for large, static RGB documents with
/// raster and resolved Smart Object targets. It retains hierarchy,
/// masks and untransformed layers in document coordinates during the preview.
struct LayerCollectionTransformViewport: Sendable {
  let document: CraftDocument
  let layerIDs: [UUID]
  private let members: Set<UUID>

  init?(_ document: CraftDocument, layerIDs: [UUID]) {
    guard document.width > Surface.maximumDensePixels / document.height,
          document.colorMode == .rgb,
          let members = try? LayerCollectionTransform.members(document, layerIDs: layerIDs),
          document.layers.filter({ members.contains($0.id) }).allSatisfy(Self.acceptsLayer)
    else { return nil }
    self.document = document
    self.layerIDs = layerIDs
    self.members = members
  }

  static func acceptsLayer(_ layer: Layer) -> Bool {
    guard !layer.isBackground, layer.style == nil, layer.smartFilters == nil, layer.nativeMode == nil,
          layer.video == nil, !layer.hasGeometryKeyframes, layer.importedSmartAppearance == nil else { return false }
    if let group = layer.group { return group.artboard == nil }
    guard case .raster = layer.content else { return false }
    guard let object = layer.smartObject else { return layer.sourceProjection == nil && layer.warp == nil }
    return object.pdfSource == nil
      && !(layer.sourceProjection != nil && layer.warp?.isIdentity == false && layer.warpsLinkedPixelMask)
      && (try? layer.linkedSmartObjectPreview() == nil) == true
  }

  func supports(_ request: RasterPreviewRequest) -> Bool {
    RasterViewportPreview.supports(document, request: request, preparedLayerIDs: members)
  }

  func image(_ request: RasterPreviewRequest, projection: ProjectiveTransform,
    method: Resampling, copy: Bool) throws -> SelectedPixelTransformPreviewImage {
    var preview = document
    let targets: Set<UUID>
    if copy {
      try Command.duplicateLayers(Set(layerIDs)).apply(to: &preview)
      targets = Set(preview.layers.map(\.id)).subtracting(document.layers.map(\.id))
    } else {
      targets = members
    }
    for index in preview.layers.indices where targets.contains(preview.layers[index].id) {
      try Task.checkCancellation()
      preview.layers[index] = try DocumentGeometry.transformedLayerViewport(preview.layers[index],
        by: projection, in: document, region: request.region, method: method)
    }
    let viewport = try RasterViewportPreview(preview, request: request)
    let samples = try viewport.imageSamples(request)
    let image = try ColorManagement.displayImage(samples, in: preview)
    return SelectedPixelTransformPreviewImage(image, documentRegion: request.region)
  }
}

/// Reuses prepared 3-plane display images (`below`, `moving`, optional `above`) during a
/// live Move drag or arrow-key nudge of ANY single layer (bottom, middle, or top) or
/// contiguous multi-layer selection, eliminating lower-layer flicker and post-drop springback.
/// The committed edit still runs through the native layer move transaction.
struct DirectLayerMovePreview: @unchecked Sendable {
  let below: CGImage
  let moving: CGImage
  let above: CGImage?
  let origin: CGPoint

  static func prepare(_ document: CraftDocument, layerIDs: [UUID]) throws -> Self? {
    guard !layerIDs.isEmpty,
      document.colorMode == .rgb, document.width <= 16_777_216 / document.height,
      document.animation == nil, document.videoTimeline == nil, document.variables == nil
    else { return nil }

    let movingSet = Set(layerIDs)
    // Expand to include descendants of any selected group.
    var expanded = Set<UUID>()
    for id in movingSet {
      for sub in document.subtreeIDs(id) { expanded.insert(sub) }
    }
    let indices = document.layers.enumerated().compactMap { expanded.contains($0.element.id) ? $0.offset : nil }
    guard let minIdx = indices.min(), let maxIdx = indices.max() else { return nil }
    // Ensure all layers in [minIdx...maxIdx] belong to the moving set (contiguous sandwich)
    // and none is a locked Background or clipped to a stationary base.
    guard indices.count == (maxIdx - minIdx + 1) else { return nil }
    for i in minIdx...maxIdx {
      let layer = document.layers[i]
      if layer.isBackground || layer.isClipped { return nil }
    }
    // If any layer strictly above maxIdx is clipped to maxIdx, fall back to full composite.
    if maxIdx + 1 < document.layers.count && document.layers[maxIdx + 1].isClipped { return nil }

    // Fast path: single plain normal raster layer (any position in stack!) — zero compositing for `moving`.
    if minIdx == maxIdx {
      let layer = document.layers[minIdx]
      if layer.visible, layer.parentID == nil, layer.opacity == 1, layer.blendMode == .normal,
        layer.style == nil, layer.affine == nil, layer.warp == nil, layer.sourceProjection == nil,
        layer.smartObject == nil, layer.smartFilters == nil, layer.mask == nil, layer.vectorMask == nil,
        case .raster(let pixels) = layer.content,
        pixels.width <= 16_777_216 / pixels.height
      {
        var belowDoc = document
        for i in minIdx..<belowDoc.layers.count { belowDoc.layers[i].visible = false }
        let below = try ColorManagement.displayImage(Renderer.composite(belowDoc), in: document)
        try Task.checkCancellation()

        let above: CGImage?
        if minIdx + 1 < document.layers.count {
          var aboveDoc = document
          for i in 0...minIdx { aboveDoc.layers[i].visible = false }
          above = try ColorManagement.displayImage(Renderer.composite(aboveDoc), in: document)
        } else {
          above = nil
        }
        try Task.checkCancellation()

        return Self(
          below: below,
          moving: try ColorManagement.displayImage(pixels, in: document),
          above: above,
          origin: CGPoint(x: layer.x, y: layer.y))
      }
    }

    // General contiguous 3-plane sandwich (supports styled/transformed layers and multi-layer groups
    // at any stack depth, as long as all moving layers use normal blending over the below plane).
    for i in minIdx...maxIdx {
      let layer = document.layers[i]
      if layer.visible && layer.blendMode != .normal && !layer.isGroup { return nil }
    }
    var belowDoc = document
    for i in minIdx..<belowDoc.layers.count { belowDoc.layers[i].visible = false }
    let below = try ColorManagement.displayImage(Renderer.composite(belowDoc), in: document)
    try Task.checkCancellation()

    var movingDoc = document
    for i in 0..<movingDoc.layers.count where i < minIdx || i > maxIdx {
      movingDoc.layers[i].visible = false
    }
    let moving = try ColorManagement.displayImage(Renderer.composite(movingDoc), in: document)
    try Task.checkCancellation()

    let above: CGImage?
    if maxIdx + 1 < document.layers.count {
      var aboveDoc = document
      for i in 0...maxIdx { aboveDoc.layers[i].visible = false }
      above = try ColorManagement.displayImage(Renderer.composite(aboveDoc), in: document)
    } else {
      above = nil
    }
    try Task.checkCancellation()

    return Self(below: below, moving: moving, above: above, origin: .zero)
  }

  func draw(in context: CGContext, imageRect: CGRect, scale: CGFloat, dx: Int, dy: Int) {
    func draw(_ image: CGImage, in rect: CGRect) {
      context.saveGState()
      context.translateBy(x: rect.minX, y: rect.maxY)
      context.scaleBy(x: 1, y: -1)
      context.draw(image, in: CGRect(origin: .zero, size: rect.size))
      context.restoreGState()
    }
    draw(below, in: imageRect)
    let frame = CGRect(
      x: imageRect.minX + (origin.x + CGFloat(dx)) * scale,
      y: imageRect.minY + (origin.y + CGFloat(dy)) * scale,
      width: CGFloat(moving.width) * scale,
      height: CGFloat(moving.height) * scale)
    draw(moving, in: frame)
    if let above {
      draw(above, in: imageRect)
    }
  }
}

struct SelectedPixelTransformPreviewImage: @unchecked Sendable {
  let image: CGImage
  let maskImage: CGImage?
  let documentRegion: IntRect?

  init(_ image: CGImage, maskImage: CGImage? = nil, documentRegion: IntRect? = nil) {
    self.image = image
    self.maskImage = maskImage
    self.documentRegion = documentRegion
  }
}
