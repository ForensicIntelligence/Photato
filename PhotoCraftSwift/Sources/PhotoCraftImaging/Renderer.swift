import CoreGraphics
import CoreText
import Foundation
import PhotoCraftCore

public enum Renderer {
  public static var maximumCompositionPatchPixels: Int {PagedCanvasRenderer.patchWidth*PagedCanvasRenderer.patchHeight}
  public static var maximumCompositionMaskCacheBytes: Int {CompositionFacts.maximumDerivedMaskCacheBytes}
  public static func layerSurface(_ layer: Layer, in document: CraftDocument) throws -> Surface {
    try layerSurface(layer, in: document, historicalSource13: false)
  }
  static func layerSurface(_ layer: Layer, in document: CraftDocument, historicalSource13: Bool) throws -> Surface {
    switch layer.content {
    case .raster(let s): return s
    case .gradientFill(let fill): return try gradientSurface(fill, layer: layer, in: document)
    case .patternFill(let fill): return try patternSurface(fill, in: document)
    case .fill(let p):
      // Photoshop evaluates RGB/16 solid fills on its 0...32768 working grid,
      // then expands to the full-range 16-bit channel representation used here.
      // Descriptor color remains continuous and editable.
      let color: Pixel
      if document.depth == .u16 {
        func channel(_ value: Float) -> Float { (unit(value) * 32768).rounded() / 32768 }
        color = Pixel(channel(p.r), channel(p.g), channel(p.b), p.a)
      } else {
        color = p
      }
      return try Surface(
        width: document.width, height: document.height, depth: document.depth, fill: color)
    case .shape(let shape):
      if let definition=shape.definition { return try ShapeRenderer.surface(definition,layer:layer,document:document) }
      var s = try Surface(width: shape.width, height: shape.height, depth: document.depth)
      if shape.kind == .rectangle {
        return try Surface(
          width: shape.width, height: shape.height, depth: document.depth, fill: shape.color)
      }
      guard shape.width <= Surface.maximumDensePixels / shape.height else {
        throw CraftError.unsupported("Large ellipse rasterization needs bounded shape coverage.")
      }
      for y in 0..<shape.height {
        for x in 0..<shape.width {
          let nx = (Double(x) + 0.5) / Double(shape.width) * 2 - 1
          let ny = (Double(y) + 0.5) / Double(shape.height) * 2 - 1
          let coverage = unit(
            Float((1 - sqrt(nx * nx + ny * ny)) * Double(min(shape.width, shape.height)) / 2 + 0.5))
          var p = shape.color
          p.a *= coverage
          s.setPixel(x: x, y: y, p)
        }
      }
      return s
    case .text(let text):
      return try text.typography == nil && text.pristineSourceAppearance?.pixels == nil
        ? renderText(text, document: document) : NativeTextLayout.render(text, document: document)
    case .group:
      return try compositeStack(
        document.children(of: layer.id), in: document, over: emptyCanvas(document))
    case .adjustment:
      throw CraftError.unsupported("An adjustment layer needs the layers below it to render.")
    }
  }
  private static func renderText(_ text: TextContent, document: CraftDocument) throws -> Surface {
    let font = CTFontCreateWithName(text.fontName as CFString, text.size, nil)
    let p = document.depth == .f32 ? SRGBTransfer.linear(text.color) : text.color
    let color =
      CGColor(
        colorSpace: try ColorManagement.space(for: document),
        components: [CGFloat(p.r), CGFloat(p.g), CGFloat(p.b), CGFloat(p.a)])
      ?? CGColor(gray: 0, alpha: 1)
    let attrs =
      [kCTFontAttributeName: font, kCTForegroundColorAttributeName: color] as [CFString: Any]
    let string = NSAttributedString(
      string: text.text,
      attributes: Dictionary(
        uniqueKeysWithValues: attrs.map { (NSAttributedString.Key($0 as String), $1) }))
    let setter = CTFramesetterCreateWithAttributedString(string)
    let layoutWidth = text.layoutWidth ?? document.width
    let layoutHeight = text.layoutHeight ?? document.height
    let size = CTFramesetterSuggestFrameSizeWithConstraints(
      setter, CFRange(location: 0, length: 0), nil,
      CGSize(width: layoutWidth, height: layoutHeight), nil)
    let width = max(1, min(layoutWidth, Int(ceil(size.width)) + 4))
    let height = max(1, min(layoutHeight, Int(ceil(size.height)) + 8))
    guard width <= Surface.maximumDensePixels / height else {
      throw CraftError.unsupported("This text raster exceeds the current native layout buffer budget.")
    }
    guard
      let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: try ColorManagement.space(for: document),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw CraftError.invalid("Could not render type.") }
    let path = CGPath(rect: CGRect(x: 0, y: 0, width: width, height: height), transform: nil)
    CTFrameDraw(
      CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0), path, nil), context)
    guard let image = context.makeImage() else {
      throw CraftError.invalid("Could not render type.")
    }
    return try RasterIO.surface(
      image, depth: document.depth, space: ColorManagement.space(for: document),
      colorEncoding: document.depth == .f32 ? .linearRGB : .sRGB)
  }
  static func compositePixel(
    _ blend: BlendMode, backdrop: Pixel, source: Pixel,
    opacity: Float, depth: PixelDepth, x: Int, y: Int,
    historicalSource13: Bool = false
  ) -> Pixel {
    if historicalSource13 {
      if depth == .f32 {
        return SRGBTransfer.legacyRetouchEncoded(
          blend.legacySource13Composite(
            backdrop: SRGBTransfer.legacyRetouchLinear(backdrop),
            source: SRGBTransfer.legacyRetouchLinear(source), opacity: opacity, x: x, y: y))
      }
      return blend.legacySource13Composite(backdrop: backdrop, source: source, opacity: opacity, x: x, y: y)
    }
    if depth == .f32 {
      if PhotoshopCalibrationRuntime.isCalibrated && blend != .normal && blend != .dissolve {
        return SRGBTransfer.encoded(
          Phase2CompositingEngine.blendPixel(
            backdrop: SRGBTransfer.linear(backdrop),
            source: SRGBTransfer.linear(source),
            opacity: opacity, mode: blend, linearHDR: true))
      }
      return SRGBTransfer.encoded(
        blend.composite(
          backdrop: SRGBTransfer.linear(backdrop),
          source: SRGBTransfer.linear(source), opacity: opacity, x: x, y: y))
    }
    return blend.composite(backdrop: backdrop, source: source, opacity: opacity, x: x, y: y)
  }

  /// These aligned raster stacks use the measured integer Normal kernel.
  static func usesIntegerNormalRasterComposite(
    _ document: CraftDocument, includingRGB16PixelMasks: Bool = false
  ) -> Bool {
    document.depth != .f32 && document.colorMode == .rgb && document.restrictedMode == nil
      && document.inkMode == nil && document.videoTimeline == nil && document.layers.allSatisfy { layer in
        guard !layer.isGroup, layer.parentID == nil, !layer.isClipped else { return false }
        guard layer.visible, layer.opacity > 0 else { return true }
        guard case .raster(let source) = layer.content else { return false }
        guard source.depth == document.depth, layer.blendMode == .normal, layer.affine == nil,
          layer.style == nil, layer.shape == nil,
          layer.smartObject.map({ $0.rawDevelopment == nil && $0.pdfSource == nil && $0.linkedSource == nil }) ?? true,
          layer.importedSmartAppearance == nil,
          layer.warp == nil, layer.smartFilters == nil, layer.sourceProjection == nil
        else { return false }
        // Normal RGB8 raster layers combine their mask coverage with raw
        // alpha before the same byte-domain blend used by unmasked layers.
        if document.depth == .u8 {
          return layer.mask.map { $0.depth == .u8 && layer.maskCoordinateTransform.mapsPixelGrid } ?? true
        }
        guard layer.vectorMask == nil else { return false }
        if layer.mask != nil {
          return includingRGB16PixelMasks && MaskSampler.usesRGB16RasterWorkingGrid(on: layer)
        }
        return layer.effectiveMaskProperties == MaskProperties()
      }
  }

  /// Flat RGB16 stacks with aligned Normal rasters plus non-source adjustments or
  /// plain solid fills keep those raster layers on the same 0...32768 working grid,
  /// so adding a masked adjustment or background fill never alters untouched pixels.
  static func usesIntegerNormalRasterForFlatStack(_ document: CraftDocument) -> Bool {
    if usesIntegerNormalRasterComposite(document, includingRGB16PixelMasks: true) { return true }
    guard document.depth == .u16, document.colorMode == .rgb, document.restrictedMode == nil,
      document.inkMode == nil, document.videoTimeline == nil
    else { return false }
    var hasRaster = false
    for layer in document.layers {
      guard !layer.isGroup, layer.parentID == nil, !layer.isClipped else { return false }
      guard layer.visible, layer.opacity > 0 else { continue }
      switch layer.content {
      case .raster(let source):
        guard source.depth == .u16, layer.blendMode == .normal, layer.affine == nil,
          layer.style == nil, layer.shape == nil,
          layer.smartObject.map({ $0.rawDevelopment == nil && $0.pdfSource == nil && $0.linkedSource == nil }) ?? true,
          layer.importedSmartAppearance == nil,
          layer.warp == nil, layer.smartFilters == nil, layer.sourceProjection == nil,
          layer.vectorMask == nil
        else { return false }
        if layer.mask != nil {
          guard MaskSampler.usesRGB16RasterWorkingGrid(on: layer) else { return false }
        } else {
          guard layer.effectiveMaskProperties == MaskProperties() else { return false }
        }
        hasRaster = true
      case .adjustment(.source):
        return false
      case .adjustment:
        guard layer.style == nil else { return false }
      case .fill:
        guard layer.blendMode == .normal, layer.style == nil, layer.affine == nil,
          layer.vectorMask == nil, layer.mask == nil
        else { return false }
      default:
        return false
      }
    }
    return hasRaster
  }

  struct RGB8PassThroughStack {
    struct Attenuation {
      let opacity: Int
      let maskedGroup: Layer?
      let separateVectorOpacity: Bool

      func mask(in document: CraftDocument, region: IntRect, facts: CompositionFacts? = nil) throws -> LayerMaskSampler? {
        guard let maskedGroup else { return nil }
        if let facts { return try facts.mask(maskedGroup, region: region) }
        return try LayerMaskSampler.make(layer: maskedGroup, document: document, pixelRegion: region)
      }

      func weight(atX x: Int, y: Int, mask: LayerMaskSampler?) -> Int {
        guard let mask else { return opacity }
        return mask.folderWeight(x: Double(x) + 0.5, y: Double(y) + 0.5,
          opacity: opacity, separateVectorOpacity: separateVectorOpacity)
      }

      static func apply(before: Pixel, after: Pixel, opacity: Int) -> Pixel {
        NormalLayerComposite.attenuatePassThrough(before: before, after: after, opacity: opacity, depth: .u8)
      }
    }

    enum Operation {
      case rasters(Range<Int>)
      case beginGroup
      case endGroup(Attenuation)
    }

    let document: CraftDocument
    let indices: [Int]
    let operations: [Operation]

    var hasGroupOpacity: Bool {
      operations.contains { if case .beginGroup = $0 { return true }; return false }
    }

    func hasOpaqueBackdrop() throws -> Bool {
      guard hasGroupOpacity, case .rasters = operations.first, let first = document.layers.first else { return false }
      return try RGB32NormalRenderer.hasOpaqueBase(first, document: document)
    }
  }

  /// Keep each attenuated Pass Through group's entrance and exit in the same
  /// order as its projected RGB8 raster layers.
  static func passThroughRGB8RasterStack(_ document: CraftDocument) -> RGB8PassThroughStack? {
    guard document.depth == .u8, document.colorMode == .rgb,
      document.restrictedMode == nil, document.inkMode == nil, document.videoTimeline == nil,
      document.layers.contains(where: \.isGroup)
    else { return nil }
    let children = Dictionary(grouping: document.layers.indices) { document.layers[$0].parentID }
    var indices: [Int] = []
    var operations: [RGB8PassThroughStack.Operation] = []
    func collect(_ parent: UUID?) -> Bool {
      for index in children[parent] ?? [] {
        let layer = document.layers[index]
        guard layer.visible, layer.opacity > 0 else { continue }
        guard !layer.isClipped, layer.video == nil else { return false }
        if let group = layer.group {
          guard group.passThrough, group.artboard == nil, group.frame == nil,
            layer.style == nil, layer.affine == nil, layer.warp == nil,
            layer.smartFilters == nil, layer.smartObject == nil
          else { return false }
          if let mask = layer.mask {
            let properties = layer.effectiveMaskProperties
            let transform = layer.maskCoordinateTransform
            guard mask.depth == .u8, transform.mapsPixelGrid,
              AreaMaskFeather.supportsRGB8FolderRadius(properties.feather),
              properties.feather == 0 || transform.integralTranslation != nil else { return false }
          }
          let hasMask = layer.mask != nil || layer.vectorMask?.enabled == true
          let hasAttenuation = layer.opacity != 1 || hasMask
          if hasAttenuation { operations.append(.beginGroup) }
          let start = indices.count
          guard collect(layer.id) else { return false }
          if hasAttenuation {
            let opacity = NormalLayerComposite.clippingOpacity(layer.opacity, depth: .u8)
            let separateVectorOpacity = self.hasUniformVectorExterior(layer, rasterIndices: indices[start...],
              document: document)
            operations.append(.endGroup(.init(opacity: opacity, maskedGroup: hasMask ? layer : nil,
              separateVectorOpacity: separateVectorOpacity)))
          }
        } else {
          let position = indices.count
          indices.append(index)
          if case .rasters(let range) = operations.last {
            operations[operations.count - 1] = .rasters(range.lowerBound..<(position + 1))
          } else {
            operations.append(.rasters(position..<(position + 1)))
          }
        }
      }
      return true
    }
    guard collect(nil) else { return nil }
    var projected = document
    projected.layers = indices.map { index in
      var layer = document.layers[index]
      layer.parentID = nil
      return layer
    }
    projected.activeLayerID = projected.layers.last?.id
    guard usesIntegerNormalRasterComposite(projected) else { return nil }
    return .init(document: projected, indices: indices, operations: operations)
  }

  /// When the folder's raster content falls completely outside an enabled vector
  /// mask and its feather, Photoshop applies the uniform vector density to folder
  /// opacity first. A real pixel mask then attenuates that rounded weight.
  private static func hasUniformVectorExterior(_ folder: Layer, rasterIndices: ArraySlice<Int>,
    document: CraftDocument
  ) -> Bool {
    guard folder.mask != nil, folder.effectiveMaskProperties.enabled, !folder.hasEmptyPSDUserMask,
      let vector = folder.vectorMask, vector.enabled, vector.density > 0, vector.density < 1,
      !vector.path.isEmpty, !vector.path.inverted, vector.path.components.first?.operation != .subtract,
      let path = try? VectorRasterizer.outline(vector.path)
    else { return false }
    let padding = 1 + MaskSampler.featherDamageRadius(vector.feather)
    let support = path.boundingBoxOfPath.insetBy(dx: -padding, dy: -padding)
    return rasterIndices.allSatisfy { index in
      let layer = document.layers[index]
      guard case .raster(let pixels) = layer.content,
        let bounds = try? layer.coordinateTransform.bounds(width: pixels.width, height: pixels.height)
      else { return false }
      return !support.intersects(CGRect(x: bounds.x, y: bounds.y, width: bounds.width, height: bounds.height))
    }
  }

  static func compositeIntegerNormalRaster(backdrop: Pixel, source: Pixel, opacity: Float, depth: PixelDepth) -> Pixel {
    if depth == .u8, source.a == 1, opacity == 1 { return source }
    if depth == .u16 {
      let weight = NormalLayerComposite.clippingOpacity(opacity, depth: .u16)
      return NormalLayerComposite.compositeWithRGB16Opacity(backdrop: backdrop, source: source, opacity: weight)
    }
    return NormalLayerComposite.composite(backdrop: backdrop, source: source, opacity: opacity, depth: depth)
  }

  private static func compositeRGB8NormalShape(backdrop b: Pixel, source s: Pixel, opacity: Int) -> Pixel {
    func byte(_ value: Float) -> Int { Int((unit(value) * 255).rounded()) }
    let sourceAlpha = (byte(s.a) * opacity + 127) / 255
    guard sourceAlpha > 0 else { return b }
    let backdropAlpha = byte(b.a)
    if sourceAlpha == 255 || backdropAlpha == 0 {
      var paint = s.quantized(.u8)
      paint.a = Float(sourceAlpha) / 255
      return paint
    }
    let sourceWeight = sourceAlpha * 255
    let backdropWeight = backdropAlpha * (255 - sourceAlpha)
    let weight = sourceWeight + backdropWeight
    // Stage alpha in byte units at each layer boundary. Normalize straight
    // color with the unrounded combined weight before storing its RGB8 sample.
    func mix(_ background: Float, _ foreground: Float) -> Float {
      Float((byte(background) * backdropWeight + byte(foreground) * sourceWeight + weight / 2) / weight) / 255
    }
    return Pixel(mix(b.r, s.r), mix(b.g, s.g), mix(b.b, s.b), Float((weight + 127) / 255) / 255)
  }
  /// Linear storage avoids an encoded Float32 round trip between layers.
  static func compositeLinearPixel(
    _ blend: BlendMode, backdrop: Pixel, source: Pixel,
    opacity: Float, x: Int, y: Int,
    historicalSource13: Bool = false
  ) -> Pixel {
    let alpha = unit(source.a * opacity)
    if alpha == 0 { return backdrop }
    if blend == .normal && (alpha == 1 || backdrop.a == 0) {
      return Pixel(source.r, source.g, source.b, alpha)
    }
    if historicalSource13 {
      return blend.legacySource13Composite(backdrop: backdrop, source: source, opacity: opacity, x: x, y: y)
    }
    if PhotoshopCalibrationRuntime.isCalibrated && blend != .normal && blend != .dissolve {
      return Phase2CompositingEngine.blendPixel(
        backdrop: backdrop, source: source, opacity: opacity, mode: blend, linearHDR: true)
    }
    return blend.composite(backdrop: backdrop, source: source, opacity: opacity, x: x, y: y)
  }
  public static func composite(_ d: CraftDocument) throws -> Surface {
    try composite(d, inputTarget: nil)
  }
  public static func composite(_ d: CraftDocument, videoTime: Double) throws -> Surface {
    try d.validate()
    return try compositeValidated(d, videoTime: videoTime)
  }
  /// The returned surface retains document coordinates and is transparent outside the region.
  public static func composite(_ d: CraftDocument, region: IntRect) throws -> Surface {
    try d.validate()
    return try compositeValidated(d, region: region)
  }
  static func composite(_ d: CraftDocument, inputTarget: UUID?) throws -> Surface {
    try d.validate()
    return try compositeValidated(d, inputTarget: inputTarget)
  }
  /// Large embedded RGB source caches share normal preparation and composition,
  /// but retain output pages even below the ordinary36MP dense threshold.
  static func compositePaged(_ d: CraftDocument, forLayerOutput: Bool = false) throws -> Surface {
    try d.validate()
    guard d.colorMode == .rgb,d.inkMode==nil,d.restrictedMode==nil else {throw CraftError.unsupported("Paged source composition requires RGB.")}
    return try compositeValidated(d, preferPaged: true, forLayerOutput: forLayerOutput)
  }
  static func compositeValidated(
    _ d: CraftDocument, region: IntRect? = nil, inputTarget: UUID? = nil, videoTime: Double? = nil,
    preferPaged: Bool = false, forLayerOutput: Bool = false
  ) throws -> Surface {
    try Task.checkCancellation()
    if d.isChannelOnly,let channel=d.alphaChannels?.first {
      let gray=try channel.pixels.mappedStoredSamples {p in let v=p.r;return Pixel(v,v,v)}
      guard let region,region != IntRect(x:0,y:0,width:d.width,height:d.height) else{return gray}
      let area=region.clipped(toWidth:d.width,height:d.height)
      let builder=try Surface.PagedBuilder(width:d.width,height:d.height,depth:d.depth,fill:.clear,colorEncoding:gray.colorEncoding)
      if area.width>0,area.height>0 {try builder.append(gray.cropped(to:area),atX:area.x,atY:area.y)}
      return try builder.finish()
    }
    // Ink documents supply their own bounded numerical projection. The
    // layered RGB compositor's mode limits do not apply to printing plates.
    if inputTarget == nil, let ink = d.inkMode { return try ink.surface(region: region) }
    let requested = (region ?? IntRect(x: 0, y: 0, width: d.width, height: d.height)).clipped(toWidth: d.width, height: d.height)
    if inputTarget == nil, videoTime == nil, !forLayerOutput,
      requested == IntRect(x: 0, y: 0, width: d.width, height: d.height) {
      if !preferPaged, let background = RGB32NormalRenderer.fullCanvasBackground(in: d) {
        return background
      }
      if let pixels = singleBakedRGB16Background(in: d), let exact = try pixels.opaqueFloatComposite() {
        return exact
      }
    }
    if (requiresFullComposition(d)
      || (PhotoshopCalibrationRuntime.isCalibrated && !forLayerOutput && inputTarget == nil
        && videoTime == nil && !preferPaged && PhotoshopCalibratedRenderer.canComposite(d))),
      requested != IntRect(x:0,y:0,width:d.width,height:d.height) {
      let full=try compositeValidated(d,inputTarget:inputTarget,videoTime:videoTime)
      var projection=try emptyCanvas(d)
      try projection.mapPixels(in:requested) {x,y,_ in full.pixel(x:x,y:y)}
      return projection
    }
    let needsPaged=preferPaged || requested.width * requested.height > Surface.maximumDensePixels
      || (d.colorMode == .rgb && groupCompositionExceedsBudget(d,region:requested,video:videoTime != nil))
      || (LayerStyle.requiresRegionalEffects(in: d)
        && d.layers.contains { layer in
          guard layer.visible, let style = layer.style, !style.isChannelBlendingOnly else { return false }
          return (style.supportsRegionalEffects
            && requested.width * requested.height > LayerStyleRenderer.maximumDirectRegionPixels)
            || (style.supportsRegionalDropShadow && max(requested.width, requested.height) > PagedCanvasRenderer.patchWidth)
        })
    if needsPaged {
      if !forLayerOutput, (!preferPaged || requested.width*requested.height>Surface.maximumDensePixels),inputTarget == nil, videoTime == nil,
        let sparse = try SparseCanvasRenderer.composite(d) { return sparse }
      try PagedCanvasRenderer.validateResources(d)
    }
    let (d,videoTransitions) = try preparedSources(d,videoTime:videoTime)
    if needsPaged {
      // Checked source preparation can turn a retained Warp/Smart Filter into
      // an ordinary sparse raster. Reuse the exact pointwise compositor rather
      // than visiting every patch of a mostly implicit maximum-size canvas.
      if !forLayerOutput, requested == IntRect(x:0,y:0,width:d.width,height:d.height),
        requested.width*requested.height>Surface.maximumDensePixels,
        inputTarget==nil,videoTransitions==nil,
        let sparse=try SparseCanvasRenderer.composite(d){return sparse}
      return try PagedCanvasRenderer.composite(d, region: requested, inputTarget: inputTarget,
        video: videoTransitions, forLayerOutput: forLayerOutput)
    }
    if !forLayerOutput, inputTarget == nil, videoTransitions == nil,
      requested == IntRect(x: 0, y: 0, width: d.width, height: d.height),
      let opaque = try opaqueRawComposite(d) {
      return opaque
    }
    if PhotoshopCalibrationRuntime.isCalibrated,
      !forLayerOutput, inputTarget == nil, videoTransitions == nil, !preferPaged,
      requested == IntRect(x: 0, y: 0, width: d.width, height: d.height),
      PhotoshopCalibratedRenderer.canComposite(d) {
      return try PhotoshopCalibratedRenderer.composite(d).converted(to: .f32)
    }
    return try compositePrepared(d, region: requested, inputTarget: inputTarget, video: videoTransitions,
      facts:d.width>Surface.maximumDensePixels/d.height ? CompositionFacts(d, vectorViewport: requested):nil,
      forLayerOutput: forLayerOutput)
  }

  /// A validated, baked Background is already the final RGB16 pixel grid.
  /// Entering Normal blend arithmetic here would round it to RGB16 working values again.
  static func singleBakedRGB16Background(in document: CraftDocument) -> Surface? {
    guard document.depth == .u16, document.colorMode == .rgb, document.modeDescriptor == nil,
      document.videoTimeline == nil, document.layers.count == 1, let layer = document.layers.first,
      layer.isBackground, layer.visible, layer.importedSmartAppearance == nil,
      FlattenPreparation.preservesBakedRGB16Samples(layer),
      case .raster(let pixels) = layer.content, pixels.depth == .u16
    else { return nil }
    return pixels
  }

  private static func opaqueRawComposite(_ document: CraftDocument) throws -> Surface? {
    // RAW open and development already supply the correctly developed raster.
    // At identity this Normal, opaque layer over a clear canvas has the same samples.
    guard document.colorMode == .rgb, document.depth != .f32, document.videoTimeline == nil,
      document.inkMode == nil, document.restrictedMode == nil, document.layers.count == 1,
      let layer = document.layers.first, layer.visible, layer.opacity == 1, layer.blendMode == .normal,
      layer.parentID == nil, !layer.isClipped, layer.coordinateTransform == .identity,
      layer.style == nil, layer.mask == nil, layer.vectorMask == nil, layer.smartFilters == nil,
      layer.warp == nil, layer.sourceProjection == nil, layer.importedSmartAppearance == nil,
      (layer.smartObject == nil && document.depth == .u8)
        || (layer.smartObject?.rawDevelopment != nil && layer.smartObject?.linkedSource == nil),
      case .raster(let pixels) = layer.content, pixels.depth == document.depth,
      layer.smartObject != nil || pixels.defaultPixel == .clear,
      pixels.width == document.width, pixels.height == document.height else { return nil }
    return try pixels.opaqueFloatComposite()
  }

  static func requiresFullComposition(_ document: CraftDocument) -> Bool {
    document.layers.contains { layer in
      if case .adjustment(.modern(let settings)) = layer.content { return settings.needsNeighborhood }
      return false
    }
  }
  /// Prepare immutable sources once for a composition or streamed export snapshot.
  /// Callers validate the original document before entering this shared preparation.
  static func preparedSources(_ original:CraftDocument,videoTime:Double? = nil) throws
    -> (CraftDocument,VideoTransitionRenderContext?) {
    let (timed,videoTransitions) = try VideoTransitionRenderContext.prepare(original, at:videoTime)
    var d = try preparingShapeRasters(in: timed)
    for i in d.layers.indices where d.layers[i].smartObject?.pdfSource != nil {
      d.layers[i] = try PDFSmartObjectIO.renderedLayer(d.layers[i],in:d)
    }
    for i in d.layers.indices {
      let layer = d.layers[i]
      let derivedLinkedPreview: Bool
      if layer.sourceTags?["PhLC"] != nil, let preview = try layer.linkedSmartObjectPreview() {
        derivedLinkedPreview = preview.projectiveSourceToCache != nil || preview.warp != nil
      } else {
        derivedLinkedPreview = false
      }
      guard layer.smartFilters != nil || layer.warp != nil || layer.sourceProjection != nil
        || layer.importedSmartAppearance != nil || derivedLinkedPreview
      else { continue }
      // Keep the Smart Object on the same composition path as the unfiltered
      // source. This copy can still prepare its placement, warp, or PDF source.
      if let stack = d.layers[i].smartFilters, d.layers[i].importedSmartAppearance == nil,
        d.layers[i].smartObject?.linkedSource == nil, try stack.hasNoVisibleEffect() {
        d.layers[i].smartFilters = nil
        if d.layers[i].warp == nil && d.layers[i].sourceProjection == nil && !derivedLinkedPreview { continue }
      }
      d.layers[i] = try SmartFilterEngine.renderedLayer(d.layers[i], in: d)
    }
    return (d,videoTransitions)
  }
  static func preparingShapeRasters(in document: CraftDocument) throws -> CraftDocument {
    var prepared = document
    for i in document.layers.indices {
      let layer = document.layers[i]
      if let shape = layer.shape, shape.definition?.exteriorFrame != nil
          || shape.importedAppearance?.documentPatternPlacement != nil {
        prepared.layers[i] = try ShapeRenderer.rasterInput(layer, in: document)
      }
    }
    return prepared
  }
  /// Count whole touched tiles and retained parent backdrops, including boundary
  /// tiles. A thin canvas can exceed the dense working budget below 36 MP.
  static func groupCompositionExceedsBudget(_ d:CraftDocument,region:IntRect,video:Bool=false)->Bool {
    guard region.width>0,region.height>0,
      video || d.layers.contains(where:{$0.isGroup || $0.isClipped}) else {return false}
    let hierarchy=LayerHierarchyIndex(d)
    let nesting=d.layers.map{hierarchy.ancestors(of:$0.id).count}.max() ?? 0
    let buffers=max(5,nesting*2+5)+(video ? 6:0),side=Surface.tileSide
    let tiles=((region.x+region.width-1)/side-region.x/side+1)
      * ((region.y+region.height-1)/side-region.y/side+1)
    return tiles*side*side*16*buffers>1_610_612_736
  }
  /// Sources/transitions are prepared once before bounded patch composition.
  static func compositePrepared(_ d: CraftDocument, region: IntRect, inputTarget: UUID? = nil,
    video videoTransitions: VideoTransitionRenderContext? = nil, facts: CompositionFacts? = nil,
    forLayerOutput: Bool = false, historicalSource13: Bool = false
  ) throws -> Surface {
    let activeKnockout = d.layers.contains { $0.visible && $0.opacity > 0 && $0.style?.knockout != nil }
    // A zero-fill raster without an active effect contributes no pixels. In a
    // flat Normal stack, keep its style from changing neighboring layer math.
    func zeroFill(_ layer: Layer) -> Bool {
      guard let style = layer.style else { return false }
      return style.fillOpacity == 0 && !style.hasEffects && style.knockout == nil
        && style.restrictedChannels == nil && style.blendIf == nil
    }
    let skipZeroFill = !activeKnockout && inputTarget == nil && videoTransitions == nil
      && d.colorMode == .rgb && d.layers.contains(where: zeroFill) && d.layers.allSatisfy { layer in
        guard case .raster = layer.content, layer.parentID == nil, !layer.isClipped,
          layer.blendMode == .normal, layer.nativeMode == nil else { return false }
        return layer.style == nil || zeroFill(layer)
      }
    let useNormalStack = activeKnockout || skipZeroFill
    let emptySample = forLayerOutput || useNormalStack ? RGB32NormalRenderer.transparentWhite : .clear
    var output = try emptyCanvas(d, fill: emptySample)
    guard region.width > 0, region.height > 0 else { return output }
    if !forLayerOutput, inputTarget == nil, videoTransitions == nil,
      let pixels = singleBakedRGB16Background(in: d) {
      return try output.compositingPixels(in: region) { x, y, _ in pixels.pixel(x: x, y: y) }
    }
    if useNormalStack {
      let cache = GroupRenderCache(inputTarget: inputTarget, region: region, video: videoTransitions,
        facts: facts, knockoutActive: activeKnockout)
      let roots = skipZeroFill ? d.layers.filter { !zeroFill($0) } : d.children(of: nil)
      return try compositeStack(roots, in: d, over: output, cache: cache, knockoutScope: .root(d))
    }
    if forLayerOutput, d.depth != .f32, d.layers.allSatisfy({ layer in
      !layer.isGroup && layer.parentID == nil && !layer.isClipped && layer.affine == nil && layer.style == nil
    }), let patch = try LayerMerge.integerModeComposite(d, region: region, emptySample: emptySample) {
      try output.mapPixels(in: region) { x, y, _ in patch.pixel(x: x - region.x, y: y - region.y) }
      return output
    }
    if inputTarget == nil, videoTransitions == nil,
      let linear = try RGB32NormalRenderer.composite(d, over: output, region: region, facts: facts,
        forLayerOutput: forLayerOutput)
    {
      return linear
    }
    if videoTransitions != nil || d.layers.contains(where: { $0.isGroup || $0.isClipped }) {
      guard !groupCompositionExceedsBudget(d,region:region,video:videoTransitions != nil) else {
        throw CraftError.unsupported(
          "This grouped document exceeds the current CPU compositing memory budget.")
      }
      if inputTarget == nil, videoTransitions == nil, let stack = passThroughRGB8RasterStack(d) {
        guard stack.hasGroupOpacity else {
          return try compositePrepared(stack.document, region: region, facts: facts, forLayerOutput: forLayerOutput)
        }
        var backdrops: [Surface] = []
        for operation in stack.operations {
          switch operation {
          case .rasters(let indices):
            output = try compositeFlat(Array(stack.document.layers[indices]), in: stack.document,
              over: output, region: region, facts: facts)
          case .beginGroup:
            backdrops.append(output)
          case .endGroup(let attenuation):
            let before = backdrops.removeLast()
            let after = output
            let mask = try attenuation.mask(in: d, region: region, facts: facts)
            output = try before.compositingPixels(in: region) { x, y, lower in
              RGB8PassThroughStack.Attenuation.apply(before: lower, after: after.pixel(x: x, y: y),
                opacity: attenuation.weight(atX: x, y: y, mask: mask))
            }
          }
        }
        return output
      }
      if !historicalSource13, inputTarget == nil, videoTransitions == nil,
        let linear = try RGB32HierarchyRenderer.composite(d, region: region, facts: facts, emptySample: emptySample)
      {
        return linear
      }
      return try compositeStack(
        d.children(of: nil), in: d, over: output,
        cache: GroupRenderCache(inputTarget: inputTarget, region: region, video:videoTransitions, facts:facts,
          historicalSource13: historicalSource13))
    }
    if !historicalSource13, !forLayerOutput, inputTarget == nil, let toned = try FlatToneRenderer.composite(d, region: region) {
      return toned
    }
    return try compositeFlat(
      d.layers, in: d, over: output, inputTarget: inputTarget, region: region, facts: facts,
      allowIntegerNormalRaster: !historicalSource13, historicalSource13: historicalSource13)
  }
  static func emptyCanvas(_ d: CraftDocument, fill: Pixel = .clear) throws -> Surface {
    try Surface(
      width: d.width, height: d.height, depth: .f32, fill: fill,
      colorEncoding: d.depth == .f32 ? .linearRGB : .sRGB)
  }
  static func compositeFlat(
    _ layers: [Layer], in d: CraftDocument, over backdrop: Surface,
    inputTarget: UUID? = nil, region: IntRect? = nil, facts: CompositionFacts? = nil,
    promotesRGB16Opacity: Bool = false, allowIntegerNormalRaster: Bool = true,
    historicalSource13: Bool = false
  ) throws
    -> Surface
  {
    let region = (region ?? IntRect(x: 0, y: 0, width: d.width, height: d.height))
      .clipped(toWidth: d.width, height: d.height)
    let hasOriginalTone = d.sourceMetadata?["pcraft.manifest"] != nil && d.layers.contains { layer in
      guard case .adjustment(let adjustment) = layer.content else { return false }
      return SourceAdjustmentComposition.originalSettings(for: adjustment) != nil
    }
    let integerNormalRaster = allowIntegerNormalRaster && !historicalSource13 && !hasOriginalTone && usesIntegerNormalRasterForFlatStack(d)
    var output = backdrop
    for layer in layers where layer.visible && (layer.opacity > 0 || {if case .adjustment(.source)=layer.content{return true};return false}()) {
      try Task.checkCancellation()
      if layer.id == inputTarget { throw AdjustmentInputReached(surface: output) }
      if let channels=layer.style?.restrictedChannels {
        let rendered=try compositeFlat([ChannelBlending.unrestricted(layer)],in:d,over:output,inputTarget:inputTarget,region:region,facts:facts)
        output=try ChannelBlending.restore(rendered,over:output,channels:channels)
        continue
      }
      if layer.style != nil {
        output = try LayerStyleRenderer.composite(layer, in: d, over: output, region: region,
          cache: GroupRenderCache(inputTarget: inputTarget, region: region, facts: facts))
        continue
      }
      let rgb16Opacity: Int? = if promotesRGB16Opacity, !hasOriginalTone, d.depth == .u16, d.colorMode == .rgb,
        case .raster(let source) = layer.content, source.depth == .u16, layer.blendMode == .normal,
        layer.vectorMask == nil, layer.affine == nil, layer.warp == nil,
        layer.smartObject == nil, layer.smartFilters == nil, layer.sourceProjection == nil,
        supportsRGB16GroupPixelMask(layer)
      {
        NormalLayerComposite.clippingOpacity(layer.opacity, depth: .u16)
      } else { nil }
      output = try compositeFlatContent(layer, in: d, over: consume output, region: region,
        facts: facts, integerNormalRaster: integerNormalRaster, rgb16Opacity: rgb16Opacity,
        hasOriginalTone: hasOriginalTone, historicalSource13: historicalSource13)
    }
    return output
  }

  private static func supportsRGB16GroupPixelMask(_ layer: Layer) -> Bool {
    guard let mask = layer.mask else { return true }
    let t = layer.maskCoordinateTransform
    let feather = layer.effectiveMaskProperties.feather
    return mask.depth == .u16 && t == .translation(t.tx, t.ty)
      && t.tx == t.tx.rounded() && t.ty == t.ty.rounded() && (feather == 0 || feather == 2.5)
  }

  static func flatRasterMask(_ layer: Layer, in document: CraftDocument, region: IntRect,
    facts: CompositionFacts?, usesRGB16WorkingGrid: Bool) throws -> LayerMaskSampler? {
    guard layer.mask != nil || layer.vectorMask != nil else { return nil }
    if usesRGB16WorkingGrid, layer.mask?.depth == .u16 {
      return try LayerMaskSampler.make(layer: layer, document: document, pixelRegion: region,
        vectorViewport: nil, usesRGB16RasterMath: true)
    }
    return try facts.map { try $0.mask(layer, region: region) }
      ?? LayerMaskSampler.make(layer: layer, document: document, pixelRegion: region)
  }

  static func maskedRasterAlpha(_ alpha: Float, coverage: Float, usesRGB16WorkingGrid: Bool,
    quantizesRGB8Mask: Bool) -> Float {
    if usesRGB16WorkingGrid {
      return NormalLayerComposite.applyClippedPixelMask(coverage, to: alpha, depth: .u16)
    }
    // The aligned RGB8 path rounds its mask before multiplying raw transparency.
    return alpha * (quantizesRGB8Mask ? PixelDepth.u8.quantize(coverage) : coverage)
  }

  // A style composites isolated content through compositeFlat again. Keep the
  // stack frame for ordinary pixels off that recursive dispatch path.
  @inline(never)
  private static func compositeFlatContent(
    _ layer: Layer, in d: CraftDocument, over backdrop: consuming Surface,
    region: IntRect, facts: CompositionFacts?, integerNormalRaster: Bool, rgb16Opacity: Int?,
    hasOriginalTone: Bool = false, historicalSource13: Bool = false
  ) throws -> Surface {
    let mask = try flatRasterMask(layer, in: d, region: region, facts: facts,
      usesRGB16WorkingGrid: rgb16Opacity != nil || (integerNormalRaster && d.depth == .u16))
    return try compositeFlatPixels(layer, in: d, over: consume backdrop, region: region, mask: mask,
      patternPreparation: facts?.patternPreparation, integerNormalRaster: integerNormalRaster,
      rgb16Opacity: rgb16Opacity, hasOriginalTone: hasOriginalTone,
      historicalSource13: historicalSource13)
  }

  static func compositeBlendIfAdjustment(_ layer: Layer, in document: CraftDocument, over backdrop: Surface,
    region: IntRect, facts: CompositionFacts?) throws -> Surface {
    try compositeFlatContent(layer, in: document, over: backdrop, region: region,
      facts: facts, integerNormalRaster: false, rgb16Opacity: nil)
  }

  // Mask preparation can itself allocate sizeable render state. Keep its
  // call frame separate from sampling the pixels of an ordinary layer.
  @inline(never)
  private static func compositeFlatPixels(
    _ layer: Layer, in d: CraftDocument, over backdrop: consuming Surface,
    region: IntRect, mask: LayerMaskSampler?, patternPreparation: PatternFillSampler.PreparationCache?,
    integerNormalRaster: Bool, rgb16Opacity: Int?, hasOriginalTone: Bool,
    historicalSource13: Bool = false
  ) throws -> Surface {
    var output = backdrop
    if case .adjustment(let adjustment) = layer.content,
      let settings = SourceAdjustmentComposition.originalSettings(for: adjustment)
    {
      return try SourceAdjustmentComposition.composite(settings,layer:layer,document:d,over:output,region:region,mask:mask)
    }
    if case .adjustment(let adjustment) = layer.content {
      let blendIf: BlendIfRenderer? = if let style = layer.style, let settings = style.blendIf, !settings.isDefault {
        BlendIfRenderer(settings, depth: d.depth, opacity: layer.opacity, fill: style.fillOpacity)
      } else { nil }
      if let evaluateLinear = try adjustment.linearToneEvaluator(depth: d.depth) {
        for y in region.y..<region.y+region.height {
          try Task.checkCancellation()
          for x in region.x..<region.x+region.width {
            let amount=unit(layer.opacity*(mask?.coverage(x:Double(x)+0.5,y:Double(y)+0.5) ?? 1))
            if amount==0{continue}
            let before = output.linearPixel(x: x, y: y)
            let after = evaluateLinear(before, x, y)
            if let blendIf {
              if let mixed = blendIf.adjust(after, over: before, mode: layer.blendMode,
                mask: mask?.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) ?? 1) {
                guard mixed.isFinite else { throw CraftError.invalid("Adjustment result exceeds the floating-point range.") }
                output.setLinearPixel(x: x, y: y, mixed)
              }
              continue
            }
            let target=layer.blendMode == .normal ? after.rgb:layer.blendMode.rgb(before.rgb,after.rgb)
            let rgb=amount==1 ? target:before.rgb+(target-before.rgb)*amount
            let result=Pixel(rgb.x,rgb.y,rgb.z,before.a)
            guard result.isFinite else{throw CraftError.invalid("Adjustment result exceeds the floating-point range.")}
            output.setLinearPixel(x:x,y:y,result)
          }
        }
        return output
      }
      let evaluate: @Sendable (Pixel,Int,Int)->Pixel
      if case .modern(let settings)=adjustment,settings.needsNeighborhood {
        let developed=try settings.neighborhood(output)
        evaluate={_,x,y in developed.pixel(x:x,y:y)}
      } else if historicalSource13, case .gradientMap(let settings) = adjustment {
        let transfer = try GradientMapTransfer(settings, depth: d.depth, pixelCount: region.width * region.height)
        evaluate = { transfer.apply($0, x: $1, y: $2, legacyPower: true) }
      } else {evaluate=try adjustment.spatialEvaluator(in:d, pixelCount:region.width * region.height)}
      let documentTone = adjustment.usesDocumentToneSpace
      let exposureOpacity: Int? = if layer.blendMode == .normal, adjustment.integerExposure(in: d) != nil {
        NormalLayerComposite.clippingOpacity(layer.opacity, depth: d.depth)
      } else { nil }
      if historicalSource13, d.depth == .f32 {
        let legacyEvaluate: @Sendable (Pixel, Int, Int) -> Pixel
        if case .gradientMap(let settings) = adjustment {
          let transfer = try GradientMapTransfer(settings, depth: d.depth, pixelCount: region.width * region.height)
          legacyEvaluate = { transfer.apply($0, x: $1, y: $2, legacyPower: true) }
        } else {
          legacyEvaluate = evaluate
        }
        output = try (consume output).compositingPixels(in: region, sampleEncoding: .linearRGB) { x, y, raw in
          let m = mask?.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) ?? 1
          let amount = unit(layer.opacity * m)
          guard amount != 0 else { return nil }
          let b = SRGBTransfer.legacyRetouchEncoded(raw)
          let p = legacyEvaluate(b, x, y)
          if documentTone, layer.blendMode == .normal {
            if amount == 1 { return SRGBTransfer.legacyRetouchLinear(p) }
            let before = SRGBTransfer.legacyRetouchLinear(b)
            let after = SRGBTransfer.legacyRetouchLinear(p)
            let rgb = before.rgb + (after.rgb - before.rgb) * amount
            return Pixel(rgb.x, rgb.y, rgb.z, b.a)
          }
          let c = b.rgb + (layer.blendMode.rgb(b.rgb, p.rgb) - b.rgb) * amount
          return SRGBTransfer.legacyRetouchLinear(Pixel(c.x, c.y, c.z, b.a))
        }
        return output
      }
      output = try (consume output).compositingPixels(in: region) { x, y, b in
        let m = mask?.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) ?? 1
        let amount = unit(layer.opacity * m)
        guard amount != 0 else { return nil }
        let p = evaluate(b, x, y)
        if let blendIf {
          let linear = d.depth == .f32 && documentTone
          let before = linear ? SRGBTransfer.linear(b) : b
          let edited = linear ? SRGBTransfer.linear(p) : p
          guard let mixed = blendIf.adjust(edited, over: before, mode: layer.blendMode, mask: m) else { return nil }
          guard mixed.isFinite else { throw CraftError.invalid("Adjustment result exceeds the floating-point range.") }
          return linear ? SRGBTransfer.encoded(mixed) : mixed
        }
        if let exposureOpacity {
          // Combine the mask and opacity on the working grid before blending the tone change.
          let coverage = m == 1 ? exposureOpacity
            : NormalLayerComposite.clippingAlpha(m, opacity: exposureOpacity, depth: d.depth)
          return NormalLayerComposite.mixTone(before: b, after: p, weight: coverage,
            denominator: d.depth == .u8 ? 255 : 32_768, depth: d.depth)
        }
        if documentTone, layer.blendMode == .normal {
          let mixed = LevelsTransfer.mix(b, with: p, coverage: amount, depth: d.depth)
          guard mixed.isFinite else {
            throw CraftError.invalid("Adjustment result exceeds the floating-point range.")
          }
          return mixed
        }
        if documentTone, d.depth == .f32 {
          let before = SRGBTransfer.linear(b)
          let after = SRGBTransfer.linear(p)
          let rgb = before.rgb + (layer.blendMode.rgb(before.rgb, after.rgb) - before.rgb) * amount
          let mixed = SRGBTransfer.encoded(Pixel(rgb.x, rgb.y, rgb.z, b.a))
          guard mixed.isFinite else {
            throw CraftError.invalid("Adjustment result exceeds the floating-point range.")
          }
          return mixed
        }
        let c = b.rgb + (layer.blendMode.rgb(b.rgb, p.rgb) - b.rgb) * amount
        return Pixel(c.x, c.y, c.z, b.a)
      }
      return output
    }
    if case .gradientFill(let fill) = layer.content {
      let sample = try GradientFillSampler(fill, layer: layer, document: d)
        .batch(pixelCount: region.width * region.height)
      output = try (consume output).compositingPixels(in: region) { x, y, backdrop in
        var pixel = sample(x, y)
        pixel.a *= mask?.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) ?? 1
        guard pixel.a > 0 else { return nil }
        return compositePixel(layer.blendMode, backdrop: backdrop, source: pixel,
          opacity: layer.opacity, depth: d.depth, x: x, y: y)
      }
      return output
    }
    if case .patternFill(let fill) = layer.content {
      let sampler = try PatternFillSampler(fill, in: d, preparation: patternPreparation)
      for y in region.y..<region.y + region.height {
        try Task.checkCancellation()
        for x in region.x..<region.x + region.width {
          var pixel = sampler.sample(x: Double(x) + 0.5, y: Double(y) + 0.5)
          pixel.a *= mask?.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) ?? 1
          guard pixel.a > 0 else { continue }
          output.setPixel(
            x: x, y: y,
            compositePixel(
              layer.blendMode, backdrop: output.pixel(x: x, y: y), source: pixel,
              opacity: layer.opacity, depth: d.depth, x: x, y: y))
        }
      }
      return output
    }
    let surface: Surface
    let sourceX: Int
    let sourceY: Int
    let preplacedSourceText: Bool
    if ShapeRenderer.usesViewportRaster(layer) {
      guard let patch = try ShapeRenderer.viewportRaster(layer, in: d, region: region) else { return output }
      surface = patch.surface
      sourceX = patch.x
      sourceY = patch.y
      preplacedSourceText = false
    } else if !historicalSource13, let rendered = try OriginalTextRendering.render(layer, in: d) {
      surface = rendered.surface
      sourceX = rendered.x
      sourceY = rendered.y
      preplacedSourceText = true
    } else {
      surface = try layerSurface(layer, in: d, historicalSource13: historicalSource13)
      sourceX = 0
      sourceY = 0
      preplacedSourceText = false
    }
    // Fill layers cover the full canvas, independent of crop offsets.
    let isFill: Bool = {
      if case .fill = layer.content { return true }
      return false
    }()
    let alignedTypeOrigin: (x: Int, y: Int)?
    if preplacedSourceText {
      alignedTypeOrigin = (0, 0)
    } else if layer.affine != nil, case .text = layer.content {
      let transform = layer.coordinateTransform
      if transform == .translation(transform.tx, transform.ty),
        let x = Int(exactly: transform.tx), let y = Int(exactly: transform.ty),
        (-1_000_000...1_000_000).contains(x), (-1_000_000...1_000_000).contains(y) {
        // PSD type imports carry an affine transform even for integer placement.
        // Sample the glyph pixels directly to retain the linear RGB32 words.
        alignedTypeOrigin = (x, y)
      } else {
        alignedTypeOrigin = nil
      }
    } else {
      alignedTypeOrigin = nil
    }
    if layer.affine != nil, alignedTypeOrigin == nil {
      let inverse = try layer.coordinateTransform.inverted()
      let linkedPreviewDepth = LinkedSmartObjectIO.integerPreviewDepth(layer, in: d)
      let clampBackgroundEdges = SmartObjectIO.usesBackgroundEdgeSampling(layer)
      let bounds =
        isFill
        ? IntRect(x: 0, y: 0, width: d.width, height: d.height)
        : try (layer.coordinateTransform * .translation(Double(sourceX), Double(sourceY)))
            .viewportBounds(width: surface.width, height: surface.height, in: region)
      let x0 = max(region.x, bounds.x)
      let y0 = max(region.y, bounds.y)
      let x1 = min(region.x + region.width, bounds.x + bounds.width)
      let y1 = min(region.y + region.height, bounds.y + bounds.height)
      if x0 >= x1 || y0 >= y1 { return output }
      for y in y0..<y1 {
        try Task.checkCancellation()
        for x in x0..<x1 {
          let point = inverse.point(Double(x) + 0.5, Double(y) + 0.5)
          let local = (x: point.x - Double(sourceX), y: point.y - Double(sourceY))
          if clampBackgroundEdges || linkedPreviewDepth != nil {
            // The cache and background edge kernel are defined only inside the artwork.
            guard local.x >= 0, local.y >= 0,
              local.x < Double(surface.width), local.y < Double(surface.height) else { continue }
          }
          var p =
            isFill
            ? (historicalSource13 && surface.colorEncoding == .linearRGB
              ? SRGBTransfer.legacyRetouchEncoded(surface.linearPixel(x: x, y: y))
              : surface.pixel(x: x, y: y))
            : (historicalSource13 && surface.colorEncoding == .linearRGB
              ? RasterGeometry.sampleValues(width: surface.width, height: surface.height,
                  x: local.x, y: local.y, method: .bilinear, clampEdges: clampBackgroundEdges) { ix, iy in
                  (0..<surface.width).contains(ix) && (0..<surface.height).contains(iy)
                    ? SRGBTransfer.legacyRetouchEncoded(surface.linearPixel(x: ix, y: iy)) : .clear
                }
              : RasterGeometry.sample(surface, x: local.x, y: local.y, method: .bilinear,
                  clampEdges: clampBackgroundEdges))
          if let linkedPreviewDepth {
            p = p.quantized(linkedPreviewDepth)
          }
          p.a *= mask?.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) ?? 1
          guard p.a > 0 else { continue }
          if historicalSource13 && d.depth == .f32 {
            let mixed = compositePixel(
              layer.blendMode,
              backdrop: SRGBTransfer.legacyRetouchEncoded(output.linearPixel(x: x, y: y)),
              source: p, opacity: layer.opacity, depth: d.depth, x: x, y: y,
              historicalSource13: true)
            output.setLinearPixel(x: x, y: y, SRGBTransfer.legacyRetouchLinear(mixed))
          } else {
            output.setPixel(
              x: x, y: y,
              compositePixel(
                layer.blendMode,
                backdrop: output.pixel(x: x, y: y), source: p, opacity: layer.opacity,
                depth: d.depth, x: x, y: y, historicalSource13: historicalSource13))
          }
        }
      }
      return output
    }
    let ox = isFill ? 0 : (alignedTypeOrigin?.x ?? layer.x) + sourceX
    let oy = isFill ? 0 : (alignedTypeOrigin?.y ?? layer.y) + sourceY
    let x0 = max(region.x, ox)
    let y0 = max(region.y, oy)
    let x1 = min(region.x + region.width, ox + surface.width)
    let y1 = min(region.y + region.height, oy + surface.height)
    if x0 >= x1 || y0 >= y1 { return output }
    if hasOriginalTone, layer.blendMode == .normal, case .raster = layer.content,
      layer.smartObject == nil, layer.shape == nil
    {
      let area = IntRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
      let encoding: SurfaceColorEncoding = d.depth == .f32 ? .linearRGB : .sRGB
      return try (consume output).compositingPixels(in: area, sampleEncoding: encoding) { x, y, backdrop in
        var sample = encoding == .linearRGB
          ? surface.linearPixel(x: x - ox, y: y - oy)
          : surface.pixel(x: x - ox, y: y - oy)
        sample.a *= mask?.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) ?? 1
        guard sample.a > 0 else { return nil }
        return SourceAdjustmentComposition.normalComposite(backdrop: backdrop, source: sample, opacity: layer.opacity)
      }
    }
    if d.depth != .f32 {
      let area = IntRect(x: x0, y: y0, width: x1-x0, height: y1-y0)
      let quantizePixelMask = integerNormalRaster && d.depth == .u8 && layer.vectorMask?.enabled != true
      let usesRGB16WorkingGrid = rgb16Opacity != nil || (integerNormalRaster && d.depth == .u16)
      let shapeOpacity: Int? = if d.depth == .u8, d.colorMode == .rgb,
        layer.shape != nil, mask == nil, layer.clipped != true, layer.style == nil, layer.blendMode == .normal {
        Int((layer.opacity * 255).rounded())
      } else { nil }
      let usePhotoshopTextGamma: Bool = {
        guard PhotoshopCalibrationRuntime.isCalibrated, d.depth == .u8, d.colorMode == .rgb,
          layer.blendMode == .normal, case .text = layer.content else { return false }
        return true
      }()
      output = try (consume output).compositingPixels(in: area) { x, y, backdrop in
        var p = surface.pixel(x: x - ox, y: y - oy)
        if let mask {
          let coverage = mask.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5)
          p.a = maskedRasterAlpha(p.a, coverage: coverage, usesRGB16WorkingGrid: usesRGB16WorkingGrid,
            quantizesRGB8Mask: quantizePixelMask)
        }
        if p.a <= 0 {
          if preplacedSourceText, mask == nil, layer.blendMode == .normal, layer.opacity == 1,
            backdrop.hasSameBits(as: .clear), !p.hasSameBits(as: .clear) {
            return p
          }
          return nil
        }
        if let rgb16Opacity {
          return NormalLayerComposite.compositeWithRGB16Opacity(backdrop: backdrop, source: p, opacity: rgb16Opacity)
        }
        if integerNormalRaster, case .raster = layer.content {
          return compositeIntegerNormalRaster(backdrop: backdrop, source: p, opacity: layer.opacity, depth: d.depth)
        }
        if let shapeOpacity {
          return compositeRGB8NormalShape(backdrop: backdrop, source: p, opacity: shapeOpacity)
        }
        if usePhotoshopTextGamma {
          return compositePhotoshopTextGamma145(backdrop: backdrop, source: p, opacity: layer.opacity)
        }
        return compositePixel(layer.blendMode, backdrop: backdrop, source: p,
          opacity: layer.opacity, depth: d.depth, x: x, y: y, historicalSource13: historicalSource13)
      }
      return output
    }
    for y in y0..<y1 {
      if y % 64 == 0 { try Task.checkCancellation() }
      for x in x0..<x1 {
        var p = surface.linearPixel(x: x - ox, y: y - oy)
        p.a *= mask?.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) ?? 1
        guard p.a > 0 else { continue }
        output.setLinearPixel(
          x: x, y: y,
          compositeLinearPixel(layer.blendMode, backdrop: output.linearPixel(x: x, y: y),
            source: p, opacity: layer.opacity, x: x, y: y, historicalSource13: historicalSource13))
      }
    }
    return output
  }
  public static func gaussianBlur(_ surface: Surface, radius: Double) throws -> Surface {
    guard radius.isFinite, (0...100).contains(radius) else {
      throw CraftError.invalid("Blur radius must be 0–100 pixels.")
    }
    if radius == 0 { return surface }
    let extent = max(1, Int(ceil(radius * 3)))
    var kernel = (-extent...extent).map { exp(-Double($0 * $0) / (2 * radius * radius)) }
    let total = kernel.reduce(0, +)
    kernel = kernel.map { $0 / total }
    let w = surface.width
    let h = surface.height
    var intermediate = [SIMD4<Float>](repeating: .zero, count: w * h)
    func premul(_ p: Pixel) -> SIMD4<Float> { SIMD4(p.r * p.a, p.g * p.a, p.b * p.a, p.a) }
    for y in 0..<h {
      try Task.checkCancellation()
      for x in 0..<w {
        var sum = SIMD4<Float>.zero
        for k in -extent...extent {
          sum +=
            premul(surface.pixel(x: min(w - 1, max(0, x + k)), y: y)) * Float(kernel[k + extent])
        }
        intermediate[y * w + x] = sum
      }
    }
    var output = try Surface(width: w, height: h, depth: surface.depth)
    for y in 0..<h {
      try Task.checkCancellation()
      for x in 0..<w {
        var sum = SIMD4<Float>.zero
        for k in -extent...extent {
          sum += intermediate[min(h - 1, max(0, y + k)) * w + x] * Float(kernel[k + extent])
        }
        let a = unit(sum.w)
        let f = a > 0 ? 1 / a : 0
        output.setPixel(x: x, y: y, Pixel(sum.x * f, sum.y * f, sum.z * f, a))
      }
    }
    return output
  }
  public static func resize(_ surface: Surface, width: Int, height: Int) throws -> Surface {
    var output = try Surface(width: width, height: height, depth: surface.depth)
    func premul(_ p: Pixel) -> SIMD4<Float> { SIMD4(p.r * p.a, p.g * p.a, p.b * p.a, p.a) }
    for y in 0..<height {
      try Task.checkCancellation()
      for x in 0..<width {
        let sx = max(
          0,
          min(
            Double(surface.width - 1),
            (Double(x) + 0.5) * Double(surface.width) / Double(width) - 0.5))
        let sy = max(
          0,
          min(
            Double(surface.height - 1),
            (Double(y) + 0.5) * Double(surface.height) / Double(height) - 0.5))
        let ix = Int(sx)
        let iy = Int(sy)
        let fx = Float(sx - Double(ix))
        let fy = Float(sy - Double(iy))
        let a = premul(surface.pixel(x: ix, y: iy))
        let b = premul(surface.pixel(x: min(surface.width - 1, ix + 1), y: iy))
        let c = premul(surface.pixel(x: ix, y: min(surface.height - 1, iy + 1)))
        let d = premul(
          surface.pixel(x: min(surface.width - 1, ix + 1), y: min(surface.height - 1, iy + 1)))
        let p = (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy
        let f = p.w > 0 ? 1 / p.w : 0
        output.setPixel(x: x, y: y, Pixel(p.x * f, p.y * f, p.z * f, p.w))
      }
    }
    return output
  }

  /// Photoshop 2026 (`27.2.0`) default Color Settings: "Blend Text Colors Using Gamma: 1.45".
  /// Converts sRGB channel values to linear light, applies the 1/1.45 TRC blend space,
  /// alpha-composites in that space, and converts back to linear light and sRGB.
  static func compositePhotoshopTextGamma145(
    backdrop: Pixel,
    source: Pixel,
    opacity: Float
  ) -> Pixel {
    let sa = Double(max(0, min(1, source.a * opacity)))
    guard sa > 0 else { return backdrop }
    let ba = Double(max(0, min(1, backdrop.a)))
    let outA = sa + ba * (1.0 - sa)
    guard outA > 0 else { return .clear }
    if sa >= 1.0 {
      return Pixel(source.r, source.g, source.b, 1.0)
    }
    @inline(__always) func s2l(_ u: Double) -> Double {
      u <= 0.04045 ? u / 12.92 : pow((u + 0.055) / 1.055, 2.4)
    }
    @inline(__always) func l2s(_ u: Double) -> Double {
      u <= 0.0031308 ? u * 12.92 : 1.055 * pow(max(0.0, u), 1.0 / 2.4) - 0.055
    }
    @inline(__always) func blendChannel(_ bg: Float, _ fg: Float) -> Float {
      let cb = pow(s2l(Double(max(0, min(1, bg)))), 1.0 / 1.45)
      let cf = pow(s2l(Double(max(0, min(1, fg)))), 1.0 / 1.45)
      let mix = (cf * sa + cb * ba * (1.0 - sa)) / outA
      let out = l2s(pow(max(0.0, mix), 1.45))
      return Float(max(0.0, min(1.0, out)))
    }
    return Pixel(
      blendChannel(backdrop.r, source.r),
      blendChannel(backdrop.g, source.g),
      blendChannel(backdrop.b, source.b),
      Float(max(0.0, min(1.0, outA)))
    )
  }
}
