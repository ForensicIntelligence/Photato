import Foundation
import CoreGraphics
import PhotoCraftCore
import PhotoCraftImaging

struct SelectedPixelTransformPreviewSource:Sendable {
  let document:CraftDocument
  let sx:Double,sy:Double
  static func prepare(_ original:CraftDocument)throws->Self {
    let ratio=min(1,1024/Double(max(original.width,original.height))),width=max(1,Int((Double(original.width)*ratio).rounded())),height=max(1,Int((Double(original.height)*ratio).rounded()))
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
/// raster and resolved, undeformed Smart Object targets. It retains hierarchy,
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

  private static func acceptsLayer(_ layer: Layer) -> Bool {
    guard !layer.isBackground, layer.style == nil, layer.smartFilters == nil, layer.nativeMode == nil,
          layer.video == nil, !layer.hasGeometryKeyframes, layer.importedSmartAppearance == nil else { return false }
    if let group = layer.group { return group.artboard == nil }
    guard case .raster = layer.content else { return false }
    guard let object = layer.smartObject else { return layer.sourceProjection == nil && layer.warp == nil }
    return object.pdfSource == nil
      && (layer.warp == nil || (layer.warp?.isIdentity == true && layer.sourceProjection != nil))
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
