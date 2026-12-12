import Foundation

/// Affine mapping in image coordinates (positive Y points down). Multiplication applies the RHS first.
public struct Transform2D: Codable, Equatable, Sendable {
  public var a: Double
  public var b: Double
  public var c: Double
  public var d: Double
  public var tx: Double
  public var ty: Double
  public init(
    a: Double = 1, b: Double = 0, c: Double = 0, d: Double = 1, tx: Double = 0, ty: Double = 0
  ) {
    self.a = a
    self.b = b
    self.c = c
    self.d = d
    self.tx = tx
    self.ty = ty
  }
  public static let identity = Transform2D()
  public static func translation(_ x: Double, _ y: Double) -> Self { Self(tx: x, ty: y) }
  public static func scale(_ x: Double, _ y: Double) -> Self { Self(a: x, d: y) }
  public static func rotation(_ degrees: Double) -> Self {
    let radians = degrees * .pi / 180
    func snap(_ n: Double) -> Double {
      abs(n) < 1e-12 ? 0 : abs(n - 1) < 1e-12 ? 1 : abs(n + 1) < 1e-12 ? -1 : n
    }
    return Self(
      a: snap(cos(radians)), b: snap(sin(radians)), c: -snap(sin(radians)), d: snap(cos(radians)))
  }
  public static func * (l: Self, r: Self) -> Self {
    Self(
      a: l.a * r.a + l.c * r.b, b: l.b * r.a + l.d * r.b,
      c: l.a * r.c + l.c * r.d, d: l.b * r.c + l.d * r.d,
      tx: l.a * r.tx + l.c * r.ty + l.tx, ty: l.b * r.tx + l.d * r.ty + l.ty)
  }
  public func point(_ x: Double, _ y: Double) -> (x: Double, y: Double) {
    (a * x + c * y + tx, b * x + d * y + ty)
  }
  package var integralTranslation: (x: Int, y: Int)? {
    guard a == 1, b == 0, c == 0, d == 1,
      let x = Int(exactly: tx), let y = Int(exactly: ty) else { return nil }
    return (x, y)
  }
  /// An integer translation, quarter turn or reflection preserves the
  /// one-to-one correspondence between source and destination pixel centers.
  package var mapsPixelGrid: Bool {
    let axes = [a, b, c, d]
    guard axes.allSatisfy({ $0 == -1 || $0 == 0 || $0 == 1 }),
      abs(a) + abs(c) == 1, abs(b) + abs(d) == 1,
      abs(a) + abs(b) == 1, abs(c) + abs(d) == 1
    else { return false }
    return Int(exactly: tx) != nil && Int(exactly: ty) != nil
  }
  /// Admits a one-pixel result from the maximum document, with rounding headroom.
  public static let minimumDeterminant = 0.5 / Double(Surface.maxPixels)
  public func validated() throws {
    guard [a, b, c, d, tx, ty].allSatisfy({ $0.isFinite && abs($0) <= 1_000_000 }),
      abs(a * d - b * c) >= Self.minimumDeterminant
    else { throw CraftError.invalid("Transform is invalid or too small.") }
  }
  public func inverted() throws -> Self {
    try validated()
    let det = a * d - b * c
    return Self(
      a: d / det, b: -b / det, c: -c / det, d: a / det,
      tx: (c * ty - d * tx) / det, ty: (b * tx - a * ty) / det)
  }
  public func bounds(width: Int, height: Int) throws -> IntRect {
    let frame = try enclosingFrame(width: width, height: height)
    guard frame.width <= Surface.maxDimension, frame.height <= Surface.maxDimension,
      frame.width * frame.height <= Surface.maxPixels else {
      throw CraftError.invalid("Transformed image exceeds the supported dimensions.")
    }
    return frame
  }
  /// A viewport only needs the pixels inside its own raster bounds.
  package func viewportBounds(width: Int, height: Int, in viewport: IntRect) throws -> IntRect {
    let frame = try enclosingFrame(width: width, height: height)
    let x = max(frame.x, viewport.x), y = max(frame.y, viewport.y)
    let right = min(frame.x + frame.width, viewport.x + viewport.width)
    let bottom = min(frame.y + frame.height, viewport.y + viewport.height)
    return IntRect(x: x, y: y, width: max(0, right - x), height: max(0, bottom - y))
  }
  private func enclosingFrame(width: Int, height: Int) throws -> IntRect {
    try validated()
    let corners = [
      point(0, 0), point(Double(width), 0), point(0, Double(height)),
      point(Double(width), Double(height)),
    ]
    let xs = corners.map(\.x)
    let ys = corners.map(\.y)
    let x0 = floor((xs.min() ?? 0) + 1e-9)
    let y0 = floor((ys.min() ?? 0) + 1e-9)
    let x1 = ceil((xs.max() ?? 0) - 1e-9)
    let y1 = ceil((ys.max() ?? 0) - 1e-9)
    guard [x0, y0, x1, y1].allSatisfy({ $0.isFinite && abs($0) <= 1_000_000 }), x1 > x0, y1 > y0
    else { throw CraftError.invalid("Transformed image exceeds the supported dimensions.") }
    return IntRect(x: Int(x0), y: Int(y0), width: Int(x1 - x0), height: Int(y1 - y0))
  }
}

public enum Resampling: String, CaseIterable, Codable, Sendable {
  case nearest = "Nearest Neighbor"
  case bilinear = "Bilinear"
  case bicubic = "Bicubic"
}
public enum CanvasAnchor: String, CaseIterable, Sendable, Codable {
  case topLeft, top, topRight, left, center, right, bottomLeft, bottom, bottomRight
  public var fractions: (Double, Double) {
    switch self {
    case .topLeft: (0, 0)
    case .top: (0.5, 0)
    case .topRight: (1, 0)
    case .left: (0, 0.5)
    case .center: (0.5, 0.5)
    case .right: (1, 0.5)
    case .bottomLeft: (0, 1)
    case .bottom: (0.5, 1)
    case .bottomRight: (1, 1)
    }
  }
}
public enum CanvasTurn: String, CaseIterable, Sendable, Codable {
  case clockwise = "90° Clockwise"
  case counterclockwise = "90° Counter Clockwise"
  case half = "180°"
  case horizontal = "Flip Canvas Horizontal"
  case vertical = "Flip Canvas Vertical"
  public func transform(width: Int, height: Int) -> Transform2D {
    switch self {
    case .clockwise: Transform2D(a: 0, b: 1, c: -1, d: 0, tx: Double(height))
    case .counterclockwise: Transform2D(a: 0, b: -1, c: 1, d: 0, ty: Double(width))
    case .half: Transform2D(a: -1, d: -1, tx: Double(width), ty: Double(height))
    case .horizontal: Transform2D(a: -1, tx: Double(width))
    case .vertical: Transform2D(d: -1, ty: Double(height))
    }
  }
}

public enum RasterGeometry {
  public static let maximumPatchPixels = 2048*64
  public static let sparseGridSourceTileLimit = 1024
  /// Samples at pixel centers, interpolating premultiplied alpha to avoid color fringes.
  public static func sample(
    _ s: Surface, x: Double, y: Double, method: Resampling, clampEdges: Bool = false
  ) -> Pixel {
    sample(s,x:x,y:y,method:method,clampEdges:clampEdges,encoding:.sRGB)
  }
  private static func sample(_ s:Surface,x:Double,y:Double,method:Resampling,
    clampEdges:Bool,encoding:SurfaceColorEncoding) -> Pixel {
    sampleValues(width:s.width,height:s.height,x:x,y:y,method:method,clampEdges:clampEdges) { x,y in
      encoding == .linearRGB ? s.linearPixel(x:x,y:y):s.pixel(x:x,y:y)
    }
  }
  /// The same premultiplied kernel also samples authoritative numerical planes.
  /// Callers supply checked logical pixels, including transparent outside samples.
  package static func sampleValues(width:Int,height:Int,x:Double,y:Double,method:Resampling,
    clampEdges:Bool,pixelAt:(Int,Int)->Pixel)->Pixel {
    guard x.isFinite, y.isFinite, abs(x) < 10_000_000, abs(y) < 10_000_000 else { return .clear }
    func pixel(_ ix:Int,_ iy:Int)->Pixel {
      let px=clampEdges ? min(width-1,max(0,ix)):ix,py=clampEdges ? min(height-1,max(0,iy)):iy
      return pixelAt(px,py)
    }
    if method == .nearest { return pixel(Int(floor(x)), Int(floor(y))) }
    let sx = x - 0.5
    let sy = y - 0.5
    let ix = Int(floor(sx))
    let iy = Int(floor(sy))
    func pm(_ p: Pixel) -> SIMD4<Float> { SIMD4(p.r * p.a, p.g * p.a, p.b * p.a, p.a) }
    let fx = Float(sx - Double(ix))
    let fy = Float(sy - Double(iy))
    let value: SIMD4<Float>
    if method == .bilinear {
      value =
        (pm(pixel(ix, iy)) * (1 - fx) + pm(pixel(ix + 1, iy)) * fx) * (1 - fy)
        + (pm(pixel(ix, iy + 1)) * (1 - fx) + pm(pixel(ix + 1, iy + 1)) * fx) * fy
    } else {
      func weight(_ n: Float) -> Float {
        let v = abs(n)
        if v <= 1 { return 1.5 * v * v * v - 2.5 * v * v + 1 }
        if v < 2 { return -0.5 * v * v * v + 2.5 * v * v - 4 * v + 2 }
        return 0
      }
      var sum = SIMD4<Float>.zero
      for j in -1...2 {
        for i in -1...2 {
          sum += pm(pixel(ix + i, iy + j)) * weight(Float(i) - fx) * weight(Float(j) - fy)
        }
      }
      value = sum
    }
    guard value.w > 1e-8 else { return .clear }
    return Pixel(value.x / value.w, value.y / value.w, value.z / value.w, unit(value.w))
  }
  public static func render(
    _ surface: Surface, transform: Transform2D, bounds: IntRect, method: Resampling,
    clampEdges: Bool = false
  ) throws -> Surface {
    try render(surface,transform:transform,bounds:bounds,method:method,clampEdges:clampEdges,channel:false)
  }
  static func renderChannel(_ surface:Surface,transform:Transform2D,bounds:IntRect,method:Resampling) throws -> Surface {
    try render(surface,transform:transform,bounds:bounds,method:method,clampEdges:false,channel:true)
  }
  private static func render(_ surface:Surface,transform:Transform2D,bounds:IntRect,method:Resampling,
    clampEdges:Bool,channel:Bool) throws -> Surface {
    try Task.checkCancellation()
    try surface.validated()
    if PhotoshopCalibrationRuntime.isCalibrated, !channel, method == .bicubic,
      surface.colorEncoding == .sRGB, (surface.depth == .u8 || surface.depth == .u16),
      bounds.width > 0, bounds.height > 0,
      bounds.width * bounds.height <= Surface.maximumDensePixels,
      surface.width * surface.height <= Surface.maximumDensePixels,
      surface.mappedBytes == 0 {
      return try PhotoshopCalibratedEngine.transformAffine(
        surface, transform: transform, bounds: bounds, clampEdges: clampEdges)
    }
    let inverse = try transform.inverted()
    let encoding:SurfaceColorEncoding=channel ? .sRGB:surface.colorEncoding
    var output=try Surface(width:bounds.width,height:bounds.height,depth:surface.depth,
      fill:channel ? .black:.clear,colorEncoding:encoding)
    if method == .nearest,let grid=RasterGridMap(transform,inverse:inverse,width:surface.width,height:surface.height,bounds:bounds) {
      return try surface.permutingGrid(grid,width:bounds.width,height:bounds.height)
    }
    if channel, method == .nearest, surface.colorEncoding == .sRGB,
      bounds.width * bounds.height > Surface.maximumDensePixels || surface.width * surface.height > Surface.maximumDensePixels,
      transform.a == 1, transform.b == 0, transform.c == 0, transform.d == 1,
      transform.tx == transform.tx.rounded(), transform.ty == transform.ty.rounded() {
      return try surface.reframedExactly(bounds: .init(x: bounds.x - Int(transform.tx), y: bounds.y - Int(transform.ty),
        width: bounds.width, height: bounds.height), fill: .black, channel: true)
    }
    if channel,surface.tileCount==0,surface.defaultPixel.r==0 {return output}
    let corners=[inverse.point(Double(bounds.x)+0.5,Double(bounds.y)+0.5),
        inverse.point(Double(bounds.x)+Double(bounds.width)-0.5,Double(bounds.y)+0.5),
        inverse.point(Double(bounds.x)+0.5,Double(bounds.y)+Double(bounds.height)-0.5),
        inverse.point(Double(bounds.x)+Double(bounds.width)-0.5,Double(bounds.y)+Double(bounds.height)-0.5)]
    let complete=corners.allSatisfy({$0.x>=0 && $0.y>=0 && $0.x<Double(surface.width) && $0.y<Double(surface.height)})
    let usesSourceDefault=method == .nearest && complete
    if usesSourceDefault {output=try surface.reframedImplicitValue(width:bounds.width,height:bounds.height)}
    if surface.tileCount==0,usesSourceDefault {return output}
    let sparse=surface.tileCount<=sparseGridSourceTileLimit && (usesSourceDefault || (channel ? surface.defaultPixel.r==0:surface.defaultPixel.hasSameBits(as:.clear)))
    let supports:[IntRect]
    if sparse {
      supports=try surface.projectedGeometrySupport(transform,bounds:bounds,halo:method == .nearest ? 0:method == .bilinear ? 1:2)
    } else {
      let halo=channel ? (method == .nearest ? 0:method == .bilinear ? 1:2):0
      let corners=[transform.point(Double(-halo),Double(-halo)),transform.point(Double(surface.width+halo),Double(-halo)),
        transform.point(Double(-halo),Double(surface.height+halo)),transform.point(Double(surface.width+halo),Double(surface.height+halo))]
      let x0=max(0,min(Double(bounds.width),floor(corners.map(\.x).min()!)-Double(bounds.x)-1))
      let y0=max(0,min(Double(bounds.height),floor(corners.map(\.y).min()!)-Double(bounds.y)-1))
      let x1=max(0,min(Double(bounds.width),ceil(corners.map(\.x).max()!)-Double(bounds.x)+1))
      let y1=max(0,min(Double(bounds.height),ceil(corners.map(\.y).max()!)-Double(bounds.y)+1))
      supports=[IntRect(x:Int(x0),y:Int(y0),width:Int(x1-x0),height:Int(y1-y0))]
    }
    let paged = bounds.width*bounds.height > Surface.maximumDensePixels || surface.mappedBytes > 0
    let builder = paged ? try Surface.PagedBuilder(template:output):nil
    let implicit=encoding == .linearRGB ? output.linearPixel(x:0,y:0):output.defaultPixel
    for region in GeometryPatchRegions(width:bounds.width,height:bounds.height,rectangles:supports) {
      let px=region.x,py=region.y
      var patch=try output.reframedImplicitValue(width:region.width,height:region.height)
      for dy in 0..<patch.height {
        try Task.checkCancellation()
        for dx in 0..<patch.width {
        let x=px+dx,y=py+dy
        let p = inverse.point(
          Double(x) + Double(bounds.x) + 0.5, Double(y) + Double(bounds.y) + 0.5)
        // Never stretch edge pixels outside the transformed source rectangle.
        guard channel || (p.x >= 0 && p.y >= 0 && p.x < Double(surface.width) && p.y < Double(surface.height)) else {
          continue
        }
        var pixel = sample(surface,x:p.x,y:p.y,method:method,clampEdges:clampEdges,encoding:encoding)
        if channel {let v=unit(pixel.r);pixel=Pixel(v,v,v)}
        if encoding == .linearRGB {
          if !pixel.hasSameBits(as:implicit) {patch.setLinearPixel(x:dx,y:dy,pixel)}
        } else if !pixel.hasSameBits(as:implicit) {patch.setPixel(x:dx,y:dy,pixel)}
        }
      }
      if let builder {try builder.append(patch,atX:px,atY:py)}
      else {try output.importOwnedPatch(patch,atX:px,atY:py)}
    }
    if let builder {return try builder.finish()}
    return output
  }
}

extension Layer {
  public var coordinateTransform: Transform2D {
    .translation(Double(x), Double(y)) * (affine ?? .identity)
  }
  public var canTransform: Bool {
    switch content {
    case .raster, .shape, .text, .group: !locked
    default: false
    }
  }
}

public enum DocumentGeometry {
  static func freezeTextLayout(_ layer: inout Layer, document: CraftDocument) {
    if case .text(var t) = layer.content {
      t.layoutWidth = t.layoutWidth ?? document.width
      t.layoutHeight = t.layoutHeight ?? document.height
      layer.content = .text(t)
    }
  }
  /// Derived file previews may sample transparent source boundaries. Ordinary
  /// document transforms retain their historical clamped-raster default. Pixel
  /// mask projection is a separate numerical-gray operation, not RGBA filtering.
  public static func transformLayer(
    _ layer: Layer, by delta: Transform2D, in document: CraftDocument,
    method: Resampling = .bicubic,
    includingUnlinkedMasks: Bool = false,
    clampRasterEdges: Bool = true,
    committingRasterScale: Bool = false
  ) throws -> Layer {
    try delta.validated()
    var result = layer
    if case .patternFill(var fill) = result.content, fill.linked || includingUnlinkedMasks {
      try fill.transform(by: delta)
      result.content = .patternFill(fill)
    }
    if case .gradientFill(var fill) = result.content {
      try fill.transform(by: delta)
      result.content = .gradientFill(fill)
    }
    result.smartFilters?.transformPuppetPins(delta)
    result.smartFilters?.transformPerspectivePlanes(delta)
    if let stack = layer.smartFilters, stack.mask != nil, stack.maskProperties.linked || includingUnlinkedMasks {
      result.smartFilters?.maskProperties.transform = delta * stack.maskProperties.transform
    }
    freezeTextLayout(&result, document: document)
    let full = delta * layer.coordinateTransform
    try full.validated()
    var rasterScale: IntRect?
    if var group = layer.group, var board = group.artboard {
      guard abs(delta.a * delta.c) < 1e-9, abs(delta.b * delta.d) < 1e-9 else { throw CraftError.unsupported("Artboards support axis-aligned resizing and canvas quarter turns.") }
      let bounds = try full.bounds(width: board.width, height: board.height)
      board.width = bounds.width; board.height = bounds.height; board.preset = ""
      board.guides = board.guides.map { guide in
        var guide = guide
        let horizontal = guide.axis == .horizontal
        let p = full.point(horizontal ? 0 : guide.position, horizontal ? guide.position : 0)
        let swapped = abs(delta.a) < 1e-9 && abs(delta.d) < 1e-9
        if swapped { guide.axis = horizontal ? .vertical : .horizontal }
        guide.position = guide.axis == .horizontal ? p.y - Double(bounds.y) : p.x - Double(bounds.x)
        return guide
      }
      group.artboard = board; result.content = .group(group)
      result.x = bounds.x; result.y = bounds.y; result.affine = nil
    } else if case .raster(let surface) = layer.content, layer.smartObject == nil, layer.video == nil, !layer.hasGeometryKeyframes {
      let scalesLinkedMask = BicubicLayerScale.linkedMaskOrigin(layer) != nil
      if committingRasterScale, document.colorMode == .rgb, method == .bicubic, clampRasterEdges, layer.nativeMode == nil, !layer.isBackground {
        rasterScale = try BicubicLayerScale.bounds(for: full, source: surface, allowsFractionalPlacement: scalesLinkedMask)
      }
      let bounds = try rasterScale ?? full.bounds(width: surface.width, height: surface.height)
      try Task.checkCancellation()
      let sampling: Resampling = committingRasterScale && full.mapsPixelGrid ? .nearest : method
      if full.integralTranslation == nil {
        if let native = layer.nativeMode {
          let transformed = try native.transformed(by: full, bounds: bounds, method: sampling, clampEdges: clampRasterEdges)
          result.nativeMode = transformed
          result.content = .raster(try transformed.surface())
        } else if let rasterScale {
          result.content = .raster(try BicubicLayerScale.render(surface, width: rasterScale.width, height: rasterScale.height,
            filtersVerticalBorderColor: scalesLinkedMask))
        } else {
          result.content = .raster(try RasterGeometry.render(surface, transform: full, bounds: bounds,
            method: sampling, clampEdges: clampRasterEdges))
        }
        if let mask = layer.mask, layer.maskProperties == nil {
          result.mask = try RasterGeometry.render(
            mask, transform: full, bounds: bounds, method: sampling, clampEdges: true)
        }
      }
      result.x = bounds.x
      result.y = bounds.y
      result.affine = nil
    } else {
      // Keep text and vector geometry editable. Masks use the same local coordinate transform.
      result.x = Int(floor(full.tx))
      result.y = Int(floor(full.ty))
      result.affine = Transform2D.translation(-Double(result.x), -Double(result.y)) * full
    }
    try transformMaskPlacement(from: layer, on: &result, by: delta,
      includingUnlinked: includingUnlinkedMasks, rasterScale: rasterScale,
      commitsRasterGrid: committingRasterScale)
    return result
  }

  private static func transformMaskPlacement(from layer: Layer, on result: inout Layer, by delta: Transform2D,
    includingUnlinked: Bool = false, rasterScale: IntRect? = nil, viewport: IntRect? = nil,
    commitsRasterGrid: Bool = false) throws {
    if let source = layer.mask, layer.maskProperties != nil {
      var properties = layer.effectiveMaskProperties
      let followsLayer = properties.linked || includingUnlinked
      var target = followsLayer ? delta * layer.maskCoordinateTransform : layer.maskCoordinateTransform
      if let rasterScale, let (mask, placement) = try BicubicLayerScale.linkedMask(layer,
        scaledRaster: rasterScale, visible: viewport) {
        result.mask = mask
        target = placement
      } else if commitsRasterGrid, followsLayer, case .raster = layer.content,
        layer.smartObject == nil, layer.video == nil, !layer.hasGeometryKeyframes,
        let grid = try rasterMaskOnPixelGrid(source, worldTransform: target, properties: properties, viewport: viewport) {
        result.mask = grid.mask
        target = grid.placement
      }
      properties.transform = try result.coordinateTransform.inverted() * target
      result.maskProperties = properties
    }
    if let mask = layer.vectorMask, mask.linked || includingUnlinked {
      result.vectorMask?.path = mask.path.transformed(delta)
    }
  }

  /// Materialize a grid-aligned rotation or reflection without filtering
  /// the stored mask channel. Feather remains a property of the new grid.
  package static func rasterMaskOnPixelGrid(_ mask: Surface, worldTransform: Transform2D,
    properties: MaskProperties, viewport: IntRect? = nil) throws -> (mask: Surface, placement: Transform2D)? {
    guard worldTransform.mapsPixelGrid, worldTransform.integralTranslation == nil else { return nil }
    let bounds = try worldTransform.bounds(width: mask.width, height: mask.height)
    let support = Int(ceil(MaskSampler.featherDamageRadius(properties.feather))) + 1
    let halo = viewport.map { IntRect(x: $0.x - support, y: $0.y - support,
      width: $0.width + 2 * support, height: $0.height + 2 * support) }
    let outside = properties.outside
    let oriented = try viewportRaster(in: bounds, visible: halo, like: mask,
      fill: Pixel(outside, outside, outside)) { clip in
      try RasterGeometry.render(mask, transform: worldTransform, bounds: clip, method: .nearest, clampEdges: false)
    }
    return (oriented, .translation(Double(bounds.x), Double(bounds.y)))
  }

  /// A regional sample with the real raster bounds. Keeping the transparent
  /// envelope preserves mask-feather edge policy, clipping and layer placement.
  static func viewportRaster(in bounds: IntRect, visible: IntRect?, like source: Surface, fill: Pixel = .clear,
    render: (IntRect) throws -> Surface) throws -> Surface {
    guard let visible else { return try render(bounds) }
    let local = localViewport(visible, in: bounds)
    guard local.width > 0, local.height > 0 else {
      return try Surface(width: bounds.width, height: bounds.height, depth: source.depth,
                         fill: fill, colorEncoding: source.colorEncoding)
    }
    let clip = IntRect(x: bounds.x + local.x, y: bounds.y + local.y, width: local.width, height: local.height)
    return try render(clip).reframedExactly(bounds: .init(x: -local.x, y: -local.y,
                                                          width: bounds.width, height: bounds.height), fill: fill)
  }

  static func localViewport(_ visible: IntRect, in bounds: IntRect) -> IntRect {
    IntRect(x: visible.x - bounds.x, y: visible.y - bounds.y,
            width: visible.width, height: visible.height).clipped(toWidth: bounds.width, height: bounds.height)
  }

  /// Presentation using the same geometry, sampling and mask placement as
  /// commit. The layer copy can contain only the sample data needed on screen.
  package static func transformedLayerViewport(_ layer: Layer, by projection: ProjectiveTransform,
    in document: CraftDocument, region: IntRect, method: Resampling) throws -> Layer {
    guard let delta = try projection.affineValue() else {
      return try ProjectiveLayerTransform.transformedLayer(layer, matrix: projection,
                                                            interpolation: method, viewport: region)
    }
    if layer.isGroup || layer.smartObject != nil {
      let transformed = try transformLayer(layer, by: delta, in: document, method: method, committingRasterScale: true)
      guard transformed.sourceProjection != nil || transformed.warp != nil else { return transformed }
      var prepared = try WarpRaster.baked(transformed, viewport: region)
      prepared.smartObject = nil
      return prepared
    }
    guard case let .raster(source) = layer.content else {
      throw CraftError.invalid("The transform viewport requires raster content.")
    }
    let full = delta * layer.coordinateTransform
    let scalesLinkedMask = BicubicLayerScale.linkedMaskOrigin(layer) != nil
    let axisScale = document.colorMode == .rgb && method == .bicubic && !layer.isBackground
      ? try BicubicLayerScale.bounds(for: full, source: source, allowsFractionalPlacement: scalesLinkedMask) : nil
    let bounds = try axisScale ?? full.bounds(width: source.width, height: source.height)
    let sampling: Resampling = full.mapsPixelGrid ? .nearest : method
    var result = layer
    result.affine = nil
    result.x = bounds.x
    result.y = bounds.y
    func raster(_ clip: IntRect) throws -> Surface {
      let local = IntRect(x: clip.x - bounds.x, y: clip.y - bounds.y, width: clip.width, height: clip.height)
      if full.integralTranslation != nil { return try source.cropped(to: local) }
      if let axisScale {
        return try BicubicLayerScale.renderRegion(source, width: axisScale.width, height: axisScale.height,
          region: local, filtersVerticalBorderColor: scalesLinkedMask)
      }
      return try RasterGeometry.render(source, transform: full, bounds: clip, method: sampling, clampEdges: true)
    }
    if layer.mask != nil {
      result.content = .raster(try viewportRaster(in: bounds, visible: region, like: source, render: raster))
    } else {
      let local = localViewport(region, in: bounds)
      let clip = IntRect(x: bounds.x + local.x, y: bounds.y + local.y, width: local.width, height: local.height)
      result.x = clip.x; result.y = clip.y
      result.content = .raster(try clip.width == 0 || clip.height == 0
        ? Surface(width: 1, height: 1, depth: source.depth, colorEncoding: source.colorEncoding)
        : raster(clip))
    }
    if let mask = layer.mask, layer.maskProperties == nil, full.integralTranslation == nil {
      result.mask = try viewportRaster(in: bounds, visible: region, like: mask) { clip in
        try RasterGeometry.render(mask, transform: full, bounds: clip, method: sampling, clampEdges: true)
      }
    }
    try transformMaskPlacement(from: layer, on: &result, by: delta,
      rasterScale: axisScale, viewport: region, commitsRasterGrid: true)
    return result
  }

  public static func mapSelection(_ selection: IntRect?, by t: Transform2D, width: Int, height: Int)
    throws -> IntRect?
  {
    guard let s = selection else { return nil }
    let b = try (t * .translation(Double(s.x), Double(s.y))).bounds(
      width: s.width, height: s.height)
    let x = max(0, b.x)
    let y = max(0, b.y)
    let right = min(width, b.x + b.width)
    let bottom = min(height, b.y + b.height)
    return right > x && bottom > y ? IntRect(x: x, y: y, width: right - x, height: bottom - y) : nil
  }
}
