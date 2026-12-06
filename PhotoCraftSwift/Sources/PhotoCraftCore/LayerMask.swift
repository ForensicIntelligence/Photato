import Foundation

/// Coordinates map the stored mask rectangle into the layer's local coordinate system.
/// The outside value is independent of the surface's in-bounds default pixel.
public struct MaskProperties: Codable, Equatable, Sendable {
  public static let layerFeatherRange: ClosedRange<Double> = 0...1000
  public static let filterFeatherRange: ClosedRange<Double> = 0...1000

  public var transform = Transform2D.identity
  public var outside: Float = 0
  public var enabled = true
  public var linked = true
  public var inverted = false
  public var density: Float = 1
  public var feather: Double = 0
  /// PSD layer masks on placed objects can already include the saved Warp.
  public var storedAfterWarp: Bool?
  /// PSD can store a present user mask that consists entirely of its outside value.
  package var psdEmptyUserMask: Bool?
  public init() {}
  public func validate() throws { try validate(featherRange: Self.layerFeatherRange) }

  func validate(featherRange: ClosedRange<Double>) throws {
    try transform.validated()
    guard outside.isFinite, (0...1).contains(outside), density.isFinite, (0...1).contains(density),
      feather.isFinite, featherRange.contains(feather)
    else {
      throw CraftError.invalid("Invalid mask properties. Feather must be between 0 and \(Int(featherRange.upperBound)) pixels.")
    }
  }
}

extension Layer {
  public var effectiveMaskProperties: MaskProperties { maskProperties ?? MaskProperties() }
  package var warpsLinkedPixelMask: Bool {
    mask != nil && effectiveMaskProperties.linked && effectiveMaskProperties.storedAfterWarp != true
  }
  public var maskCoordinateTransform: Transform2D {
    coordinateTransform * effectiveMaskProperties.transform
  }
  package var hasEmptyPSDUserMask: Bool {
    guard let mask, let maskProperties, maskProperties.psdEmptyUserMask == true,
      mask.width == 1, mask.height == 1 else { return false }
    return mask.pixel(x: 0, y: 0).r == maskProperties.outside
  }
  /// Keep an unlinked mask in document space when only its layer changes position/geometry.
  public mutating func preserveUnlinkedMask(from old: Layer) throws {
    guard mask != nil, !old.effectiveMaskProperties.linked else { return }
    var properties = old.effectiveMaskProperties
    properties.transform = try coordinateTransform.inverted() * old.maskCoordinateTransform
    maskProperties = properties
  }
}

/// Prepared once per rendered layer. Samples grayscale coverage, never mask alpha.
public struct MaskSampler: Sendable {
  private let mask: Surface
  private let feathered: FeatheredMask?
  private let sourceToDocument: Transform2D
  private let inverse: Transform2D
  private let properties: MaskProperties
  private let usesRGB16Density: Bool
  private let usesRGB32Density: Bool

  /// Vector coverage has an independent footprint in document coordinates.
  package init(vectorCoverage source: Surface, mask vector: VectorMask, x: Int, y: Int,
    outside: Float, rgb8: Bool, usesRGB32FolderMath: Bool = false
  ) {
    var properties = MaskProperties()
    properties.density = vector.density
    properties.outside = outside
    properties.feather = vector.feather
    self.properties = properties
    mask = source
    sourceToDocument = .translation(Double(x), Double(y))
    usesRGB16Density = source.depth == .u16
    usesRGB32Density = source.depth == .f32
      && Self.usesRGB32VectorDensity(feather: vector.feather, folderMath: usesRGB32FolderMath)
    let maskDepth: PixelDepth? = if usesRGB16Density { .u16 }
      else if rgb8 { .u8 }
      else if usesRGB32Density { .f32 }
      else { nil }
    let result = vector.feather > 0
      ? FeatheredMask(vectorPlane: FeatherSamplePlane(source), radius: vector.feather,
        outside: outside, maskDepth: maskDepth)
      : nil
    feathered = result
    inverse = .translation(-Double(x) - Double(result?.origin.x ?? 0), -Double(y) - Double(result?.origin.y ?? 0))
  }

  package static func usesRGB16RasterWorkingGrid(on layer: Layer) -> Bool {
    guard case .raster(let pixels) = layer.content, pixels.depth == .u16,
      let mask = layer.mask, mask.depth == .u8 || mask.depth == .u16,
      layer.coordinateTransform.integralTranslation != nil,
      layer.maskCoordinateTransform.integralTranslation != nil
    else { return false }
    let radius = layer.effectiveMaskProperties.feather
    return radius == 0 || radius == 1 || radius == 2.5
  }

  public init(
    layer: Layer, feather: Bool = true, canvasSize: (width: Int, height: Int)? = nil,
    usesLayerFeather: Bool = true, usesRGB16Density: Bool = false, usesRGB32FolderMath: Bool = false
  ) throws {
    try self.init(layer: layer, feather: feather, canvasSize: canvasSize,
      usesLayerFeather: usesLayerFeather, usesRGB16Density: usesRGB16Density,
      usesRGB32FolderMath: usesRGB32FolderMath, includesRasterInFeatherBounds: true)
  }

  init(
    layer: Layer, feather: Bool = true, canvasSize: (width: Int, height: Int)? = nil,
    usesLayerFeather: Bool = true, usesRGB16Density: Bool = false, usesRGB32FolderMath: Bool = false,
    includesRasterInFeatherBounds: Bool
  ) throws {
    guard let source = layer.mask else { throw CraftError.invalid("Layer has no mask.") }
    properties = layer.effectiveMaskProperties
    self.usesRGB16Density = usesRGB16Density
    usesRGB32Density = usesRGB32FolderMath && source.depth == .f32
    try properties.validate(featherRange: usesLayerFeather ? MaskProperties.layerFeatherRange : MaskProperties.filterFeatherRange)
    mask = source
    sourceToDocument = layer.maskCoordinateTransform
    var matrix = sourceToDocument
    if feather && properties.enabled && properties.feather > 0 {
      var edges = FeatheredMask.ClampedEdges()
      if let canvasSize,
        matrix.a == 1, matrix.b == 0, matrix.c == 0, matrix.d == 1
      {
        // Photoshop extends a coincident canvas edge only when the raster does
        // not continue beyond it. Otherwise the mask's outside coverage must
        // participate in feathering, even when its stored rectangle starts at 0.
        if matrix.tx == 0 { edges.insert(.left) }
        if matrix.ty == 0 { edges.insert(.top) }
        if matrix.tx + Double(source.width) == Double(canvasSize.width) { edges.insert(.right) }
        if matrix.ty + Double(source.height) == Double(canvasSize.height) { edges.insert(.bottom) }
        let pixelsToDocument = layer.coordinateTransform
        if includesRasterInFeatherBounds, case .raster(let pixels) = layer.content,
          pixelsToDocument.a == 1, pixelsToDocument.b == 0,
          pixelsToDocument.c == 0, pixelsToDocument.d == 1
        {
          if pixelsToDocument.tx < 0 { edges.remove(.left) }
          if pixelsToDocument.ty < 0 { edges.remove(.top) }
          if pixelsToDocument.tx + Double(pixels.width) > Double(canvasSize.width) {
            edges.remove(.right)
          }
          if pixelsToDocument.ty + Double(pixels.height) > Double(canvasSize.height) {
            edges.remove(.bottom)
          }
        }
      }
      try Task.checkCancellation()
      let radius = properties.feather
      // Existing Smart Filter values keep their original Gaussian kernel.
      // Wider values use the shared streamed area preparation.
      let area = usesLayerFeather || radius > 100
        ? AreaMaskFeather(layer: layer, source: source, radius: radius, canvas: canvasSize,
            roundsIntegerStages: usesLayerFeather, usesRGB16Density: usesRGB16Density,
            usesRGB32FolderMath: usesRGB32Density, includesRasterInBounds: includesRasterInFeatherBounds) : nil
      let result = FeatheredMask(source: source, radius: properties.feather,
        outside: properties.outside, edges: edges, area: area)
      feathered = result
      matrix = matrix * .translation(Double(result.origin.x), Double(result.origin.y))
    } else {
      feathered = nil
    }
    if let feathered, abs(matrix.tx) > 1_000_000 || abs(matrix.ty) > 1_000_000 {
      // The padded sampling origin is virtual and can extend beyond the
      // validated mask placement when the whole mask is scaled.
      inverse = .translation(-Double(feathered.origin.x), -Double(feathered.origin.y))
        * (try sourceToDocument.inverted())
    } else {
      inverse = try matrix.inverted()
    }
  }
  @inline(__always) public func coverage(x: Double, y: Double) -> Float {
    coverage(x: x, y: y, roundingDensityAsByte: false)
  }

  @inline(__always) package func coverage(x: Double, y: Double,
    roundingDensityAsByte: Bool, sampleDepth: PixelDepth? = nil
  ) -> Float {
    if !properties.enabled { return 1 }
    let p = inverse.point(x, y)
    let v: Float
    if let feathered {
      v = Self.sample(width: feathered.width, height: feathered.height,
        x: p.x, y: p.y, outside: properties.outside, value: feathered.value)
    } else {
      v = Self.sample(mask, x: p.x, y: p.y, outside: properties.outside)
    }
    let sample = roundingDensityAsByte ? v : (sampleDepth?.quantize(v) ?? v)
    return adjustedCoverage(sample, roundingDensityAsByte: roundingDensityAsByte)
  }

  @inline(__always) func adjustedCoverage(_ raw: Float, roundingDensityAsByte: Bool = false) -> Float {
    let v = properties.inverted ? 1 - raw : raw
    if roundingDensityAsByte {
      return NormalLayerComposite.clippedMaskCoverage(v, density: properties.density, depth: .u8)
    }
    // Full density is an identity operation. Subtracting twice from white
    // changes Float32 mask samples and therefore the resulting RGB32 composite.
    if properties.density == 1 { return v }
    if usesRGB16Density { return Self.rgb16MaskDensity(v, density: properties.density) }
    if usesRGB32Density { return Self.rgb32MaskDensity(v, density: properties.density) }
    return 1 - properties.density * (1 - v)
  }

  package static func usesRGB32VectorDensity(feather: Double, folderMath: Bool) -> Bool {
    folderMath || feather == 0 || AreaMaskFeather.rgb32VectorSquareWindows(at: feather) != nil
  }

  /// Convert the density byte to the same Float32 value used by the mask filter.
  @inline(__always) package static func rgb32MaskDensity(_ sample: Float, density: Float) -> Float {
    if density == 1 { return sample }
    let amount = (density * 255).rounded() * (Float(1) / 255)
    return 1 - amount * (1 - sample)
  }

  /// Interpolate between stored density values eight working units apart.
  /// Knot values round halfway down and interpolation rounds halfway up.
  @inline(__always) package static func rgb16MaskDensity(_ sample: Float, density: Float) -> Float {
    if density == 1 { return sample }
    let maximum = 32768
    let value = NormalLayerComposite.working(sample, depth: .u16)
    let opacity = NormalLayerComposite.clippingOpacity(density, depth: .u16)
    let lower = value & ~7
    let first = (lower * opacity + 16383) / maximum
    let next = ((lower + 8) * opacity + 16383) / maximum
    let covered = maximum - opacity + first + ((next - first) * (value - lower) + 4) / 8
    return NormalLayerComposite.normalized(covered, depth: .u16)
  }

  package struct FeatherRegion: Sendable {
    let bounds: IntRect
    let values: FeatheredMask.Values
    let outside: Float

    @inline(__always) package func sample(x: Int, y: Int) -> Float {
      guard bounds.contains(x, y) else { return outside }
      return unit(values.value(atX: x - bounds.x, y: y - bounds.y))
    }
  }

  /// Unmodulated mask values on the integer document grid. Clipping merges
  /// apply their own density and pixel-alpha rounding after this filter.
  package func featherRegion(in documentBounds: IntRect) throws -> FeatherRegion? {
    guard let feathered else { return nil }
    let position = inverse.point(Double(documentBounds.x), Double(documentBounds.y))
    guard inverse.a == 1, inverse.b == 0, inverse.c == 0, inverse.d == 1,
      let x = Int(exactly: position.x), let y = Int(exactly: position.y)
    else { throw CraftError.invalid("A feathered sample region requires an integer translation.") }
    let local = IntRect(x: x, y: y, width: documentBounds.width, height: documentBounds.height)
      .clipped(toWidth: feathered.width, height: feathered.height)
    let bounds = IntRect(x: documentBounds.x + local.x - x, y: documentBounds.y + local.y - y,
      width: local.width, height: local.height)
    let values = local.width > 0 && local.height > 0 ? try feathered.region(local) : .uniform(properties.outside)
    return FeatherRegion(bounds: bounds, values: values, outside: properties.outside)
  }

  package struct PagedFeatherSupport {
    let defaultCoverage: Float
    package let rectangles: [IntRect]
    package let aligned: Bool
  }

  /// Project the areas where a feathered mask can vary from a known coverage.
  /// Rectangles are local to the placed raster and include interpolation support.
  package func pagedFeatherSupport(in bounds: IntRect) throws -> PagedFeatherSupport? {
    guard let feathered else { return nil }
    let t = sourceToDocument
    let aligned = t.a == 1 && t.b == 0 && t.c == 0 && t.d == 1
      && t.tx.rounded() == t.tx && t.ty.rounded() == t.ty
    // Rounding a projected footprint is safe when forming the inverse does
    // not lose precision through an ill-conditioned basis.
    let crossProduct = max(abs(t.a * t.d), abs(t.b * t.c))
    guard aligned || (abs(t.a * t.d - t.b * t.c) > crossProduct * 0.00001
      && max(abs(inverse.a), abs(inverse.b), abs(inverse.c), abs(inverse.d)) <= 1_000_000) else {
      return nil
    }
    let left = t.tx - Double(bounds.x), top = t.ty - Double(bounds.y)
    let enclosesOutput = aligned && left <= 0 && top <= 0
      && left + Double(mask.width) >= Double(bounds.width)
      && top + Double(mask.height) >= Double(bounds.height)
    let rawDefault = enclosesOutput ? feathered.implicitInterior : properties.outside
    let support = feathered.support
    var rectangles: [IntRect] = []

    func append(_ rect: IntRect) {
      let clipped = rect.clipped(toWidth: bounds.width, height: bounds.height)
      if clipped.width > 0 && clipped.height > 0 { rectangles.append(clipped) }
    }

    func project(_ x: Int, _ y: Int, width: Int, height: Int) {
      if aligned {
        append(IntRect(x: Int(left) + x - support, y: Int(top) + y - support,
          width: width + 2 * support, height: height + 2 * support))
        return
      }
      // One source sample for bilinear interpolation and one destination
      // pixel for rounding of the inverse coordinate calculation.
      let halo = support + 1
      let x0 = Double(x - halo), y0 = Double(y - halo)
      let x1 = Double(x + width + halo), y1 = Double(y + height + halo)
      let corners = [t.point(x0, y0), t.point(x1, y0), t.point(x0, y1), t.point(x1, y1)]
      let firstX = Int(floor(corners.map(\.x).min()!)) - bounds.x - 1
      let firstY = Int(floor(corners.map(\.y).min()!)) - bounds.y - 1
      let lastX = Int(ceil(corners.map(\.x).max()!)) - bounds.x + 1
      let lastY = Int(ceil(corners.map(\.y).max()!)) - bounds.y + 1
      append(IntRect(x: firstX, y: firstY, width: lastX - firstX, height: lastY - firstY))
    }

    if enclosesOutput {
      if !feathered.implicitMatchesOutside {
        let local = IntRect(x: Int(left), y: Int(top), width: mask.width, height: mask.height)
        for edge in featherInteriorEdgeRegions(of: local) { append(edge) }
      }
    } else if !feathered.implicitMatchesOutside || (!aligned && rawDefault != 0 && rawDefault != 1) {
      // Bilinear mixing of a fractional constant can change a Float32 bit.
      project(0, 0, width: mask.width, height: mask.height)
      return PagedFeatherSupport(defaultCoverage: adjustedCoverage(rawDefault),
        rectangles: rectangles, aligned: aligned)
    }

    let side = Surface.tileSide
    let columns = (mask.width + side - 1) / side
    for key in mask.storedTileKeys {
      try Task.checkCancellation()
      let x = (key % columns) * side, y = (key / columns) * side
      project(x, y, width: min(side, mask.width - x), height: min(side, mask.height - y))
    }
    return PagedFeatherSupport(defaultCoverage: adjustedCoverage(rawDefault),
      rectangles: rectangles, aligned: aligned)
  }

  /// Check the affected tiles of an aligned feathered mask with unit exterior.
  /// Other masks still use the compositing caller's existing coverage check.
  package func unitCoverageOfFeatheredMask(in bounds: IntRect) throws -> Bool? {
    guard let support = try pagedFeatherSupport(in: bounds),
      support.aligned, support.defaultCoverage == 1 else { return nil }
    if support.rectangles.isEmpty { return true }
    for patch in GeometryPatchRegions(width: bounds.width, height: bounds.height, rectangles: support.rectangles) {
      try Task.checkCancellation()
      for y in patch.y..<(patch.y + patch.height) {
        for x in patch.x..<(patch.x + patch.width) {
          if coverage(x: Double(bounds.x + x) + 0.5, y: Double(bounds.y + y) + 0.5) != 1 { return false }
        }
      }
    }
    return true
  }

  package var featherSupport: Int { feathered?.support ?? 0 }
  package var implicitFeatherInterior: Float { feathered?.implicitInterior ?? unit(mask.defaultPixel.r) }

  /// Call only for an unfeathered mask sampled at its stored pixel centers.
  package func hasFullCoverageAtStoredCenters() throws -> Bool {
    if !properties.enabled || properties.density == 0 { return true }
    guard feathered == nil else { return false }
    return try mask.allStoredSamplesSatisfy { sample in
      let encoded = mask.colorEncoding == .linearRGB ? SRGBTransfer.encoded(sample) : sample
      return adjustedCoverage(unit(encoded.r)) == 1
    }
  }

  /// Where an implicit mask differs from its exterior, only unclamped edges
  /// can change the feathered interior default.
  package func featherInteriorEdgeRegions(of bounds: IntRect) -> [IntRect] {
    guard let feathered else { return [] }
    let support = feathered.support
    let edges = feathered.clampedSourceEdges
    var regions: [IntRect] = []
    if !edges.contains(.left) {
      regions.append(IntRect(x: bounds.x, y: bounds.y, width: support, height: bounds.height))
    }
    if !edges.contains(.right) {
      regions.append(IntRect(x: bounds.x + bounds.width - support, y: bounds.y,
        width: support, height: bounds.height))
    }
    if !edges.contains(.top) {
      regions.append(IntRect(x: bounds.x, y: bounds.y, width: bounds.width, height: support))
    }
    if !edges.contains(.bottom) {
      regions.append(IntRect(x: bounds.x, y: bounds.y + bounds.height - support,
        width: bounds.width, height: support))
    }
    return regions
  }
  /// Proves unit coverage at every pixel center in this rectangle. Fractional
  /// constant masks are deliberately excluded: bilinear evaluation can round
  /// their samples by one Float ULP, so folding them would change stored pixels.
  public func isIdentity(over region: IntRect) -> Bool {
    if !properties.enabled || properties.density == 0 { return true }
    let value: Float = properties.inverted ? 0 : 1
    guard mask.tileCount == 0 else { return false }
    if let feathered { return feathered.isConstantOutside && properties.outside == value }
    guard mask.defaultPixel.r == value else { return false }
    if properties.outside == value { return true }
    guard region.width > 0, region.height > 0 else { return true }
    let x0 = Double(region.x) + 0.5
    let y0 = Double(region.y) + 0.5
    let x1 = Double(region.x) + Double(region.width) - 0.5
    let y1 = Double(region.y) + Double(region.height) - 0.5
    // Affine maps preserve convexity. All sample centers, including fractional
    // transformed positions, are inside if the four corners are inside.
    return [
      inverse.point(x0, y0), inverse.point(x1, y0),
      inverse.point(x0, y1), inverse.point(x1, y1),
    ].allSatisfy {
      $0.x >= 0.5 && $0.y >= 0.5
        && $0.x <= Double(mask.width) - 0.5 && $0.y <= Double(mask.height) - 0.5
    }
  }
  public static func sample(_ surface: Surface, x: Double, y: Double, outside: Float) -> Float {
    sample(width: surface.width, height: surface.height, x: x, y: y, outside: outside) {
      unit(surface.pixel(x: $0, y: $1).r)
    }
  }

  @inline(__always) static func sample(
    width: Int, height: Int, x: Double, y: Double, outside: Float, value: (Int, Int) -> Float
  ) -> Float {
    guard x.isFinite, y.isFinite else { return outside }
    let px = x - 0.5
    let py = y - 0.5
    guard px >= -1, py >= -1, px <= Double(width), py <= Double(height) else { return outside }
    let ix = Int(floor(px))
    let iy = Int(floor(py))
    let fx = Float(px - floor(px))
    let fy = Float(py - floor(py))
    func sampleAt(_ x: Int, _ y: Int) -> Float {
      if x < 0 || y < 0 || x >= width || y >= height { return outside }
      return value(x, y)
    }
    let a = sampleAt(ix, iy) * (1 - fx) + sampleAt(ix + 1, iy) * fx
    let b = sampleAt(ix, iy + 1) * (1 - fx) + sampleAt(ix + 1, iy + 1) * fx
    return unit(a * (1 - fy) + b * fy)
  }

  /// Includes both the legacy Gaussian footprint and any staged box windows.
  public static func featherDamageRadius(_ radius: Double) -> Double {
    let gaussian = ceil(3 * max(0.05, radius))
    let area = AreaMaskFeather.squareSupport(at: radius)
    return max(gaussian, Double(area))
  }

  /// Upper bound for retained derived Float32 samples in one feather sampler.
  public static let maximumFeatherCacheBytes = FeatheredMask.maximumCacheBytes
}

extension Layer {
  /// A PSD mask may be tightly cropped. Painting beyond that stored rectangle must create
  /// samples there, filled with the mask's outside value, without shifting existing coverage.
  mutating func expandMask(toDocumentBounds rect: IntRect) throws {
    guard let source = mask else { throw CraftError.invalid("Layer has no mask.") }
    let local = try
      (maskCoordinateTransform.inverted() * .translation(Double(rect.x), Double(rect.y)))
      .bounds(width: rect.width, height: rect.height)
    if hasEmptyPSDUserMask {
      var properties = effectiveMaskProperties
      let outside = properties.outside
      mask = try Surface(width: local.width, height: local.height, depth: source.depth,
        fill: Pixel(outside, outside, outside))
      properties.transform = properties.transform * .translation(Double(local.x), Double(local.y))
      properties.psdEmptyUserMask = nil
      maskProperties = properties
      return
    }
    let x = min(0, local.x)
    let y = min(0, local.y)
    let right = max(source.width, local.x + local.width)
    let bottom = max(source.height, local.y + local.height)
    guard x != 0 || y != 0 || right != source.width || bottom != source.height else { return }
    var p = effectiveMaskProperties
    var expanded = try Surface(
      width: right - x, height: bottom - y, depth: source.depth,
      fill: Pixel(p.outside, p.outside, p.outside))
    for sy in 0..<source.height {
      try Task.checkCancellation()
      for sx in 0..<source.width {
        expanded.setPixel(x: sx - x, y: sy - y, source.pixel(x: sx, y: sy))
      }
    }
    p.transform = p.transform * .translation(Double(x), Double(y))
    p.psdEmptyUserMask = nil
    mask = expanded
    maskProperties = p
  }
  mutating func expandMask(for points: [StrokePoint], brush: Brush, clipping: IntRect? = nil) throws
  {
    guard brush.size.isFinite, brush.supportedDiameterRange.contains(brush.size), points.count <= 100_000,
      points.allSatisfy({
        $0.x.isFinite && $0.y.isFinite && abs($0.x) <= 1_000_000 && abs($0.y) <= 1_000_000
          && $0.pressure.isFinite && (0...1).contains($0.pressure)
      })
    else {
      throw CraftError.invalid("Invalid mask stroke bounds.")
    }
    if brush.settings != nil {
      if var bounds=try BrushPainter.strokeBounds(points:points,brush:brush) {
        if let clipping {
          let x=max(bounds.x,clipping.x),y=max(bounds.y,clipping.y),r=min(bounds.x+bounds.width,clipping.x+clipping.width),b=min(bounds.y+bounds.height,clipping.y+clipping.height)
          guard r>x,b>y else { return };bounds = .init(x:x,y:y,width:r-x,height:b-y)
        }
        try expandMask(toDocumentBounds:bounds)
      };return
    }
    let points = points.filter { $0.pressure > 0 }
    guard !points.isEmpty else { return }
    let radius = brush.size / 2
    var x = Int(floor(points.map(\.x).min()! - radius))
    var y = Int(floor(points.map(\.y).min()! - radius))
    var right = Int(ceil(points.map(\.x).max()! + radius))
    var bottom = Int(ceil(points.map(\.y).max()! + radius))
    if let clipping {
      x = max(x, clipping.x)
      y = max(y, clipping.y)
      right = min(right, clipping.x + clipping.width)
      bottom = min(bottom, clipping.y + clipping.height)
      guard right > x, bottom > y else { return }
    }
    try expandMask(
      toDocumentBounds: IntRect(x: x, y: y, width: max(1, right - x), height: max(1, bottom - y)))
  }
}

/// Mask paint normalization shared with the retained owner; keep legacy color/erase semantics.
enum MaskStrokePreparation {
  static func normalized(_ input: Brush) throws -> Brush {
    var brush = input
    let value = brush.erase ? Float(1) : unit(0.2126 * brush.color.r + 0.7152 * brush.color.g + 0.0722 * brush.color.b)
    guard brush.color.isFinite else { throw CraftError.invalid("Invalid mask brush color.") }
    brush.color = Pixel(value, value, value, brush.color.a)
    brush.erase = false
    return brush
  }
}
