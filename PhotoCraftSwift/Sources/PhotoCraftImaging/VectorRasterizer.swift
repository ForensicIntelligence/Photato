import CoreGraphics
import Foundation
import PhotoCraftCore

public enum VectorRasterizer {
  public static func outline(_ path:VectorPath)throws->CGPath {try VectorPathGeometry.outline(path)}
  public static func filledPath(_ path:VectorPath)throws->CGPath {try VectorPathGeometry.filledPath(path)}
  public static func coverage(
    _ path: VectorPath, width: Int, height: Int,
    origin: PathPoint = PathPoint(0, 0), antiAlias: Bool = true,
    emptyRevealsAll: Bool = false
  ) throws -> SelectionMask {
    _ = try Surface(width: width, height: height)
    try path.validate()
    if width > Surface.maximumDensePixels/height {
      return try SelectionMask(coverage:pagedCoverage(path,width:width,height:height,
        origin:origin,antiAlias:antiAlias,emptyRevealsAll:emptyRevealsAll))
    }
    if path.isEmpty {
      let value: UInt8 = (emptyRevealsAll != path.inverted) ? 255 : 0
      return try SelectionMask(
        width: width, height: height,
        bytes: [UInt8](repeating: value, count: width * height))
    }
    let region = try VectorPathGeometry.filledRegion(path)
    return try SelectionMask(width: width, height: height,
      bytes: coverageBytes(region, width: width, height: height, origin: origin, antiAlias: antiAlias))
  }

  static func coverageBytes(_ region: VectorPathGeometry.FilledRegion, width: Int, height: Int,
    origin: PathPoint, antiAlias: Bool = true
  ) throws -> [UInt8] {
    guard
      let context = CGContext(
        data: nil, width: width, height: height,
        bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
        bitmapInfo: CGImageAlphaInfo.none.rawValue), let data = context.data
    else {
      throw CraftError.invalid("Could not rasterize the path.")
    }
    context.setShouldAntialias(antiAlias)
    context.setAllowsAntialiasing(antiAlias)
    context.translateBy(x: 0, y: Double(height))
    context.scaleBy(x: 1, y: -1)
    context.translateBy(x: -origin.x, y: -origin.y)
    context.setFillColor(gray: 1, alpha: 1)
    context.addPath(region.path)
    context.fillPath()
    var bytes = Array(
      UnsafeBufferPointer(
        start: data.assumingMemoryBound(to: UInt8.self),
        count: width * height))
    if region.inverted { for i in bytes.indices { bytes[i] = 255 - bytes[i] } }
    return bytes
  }
}

/// Pixel and vector masks retain independent density/feather controls and multiply coverage.
public struct LayerMaskSampler: Sendable {
  private var pixel: MaskSampler?
  private let roundsShapeMaskDensity: Bool
  private let linkedPreviewMaskDepth: PixelDepth?
  private let roundsRGB8VectorDensity: Bool
  private var vector: MaskSampler?
  private var featheredVector: VectorFeatherCoverage?
  var vectorFeatherSupport: [IntRect]? { featheredVector?.support }
  var vectorFeatherBytes: Int? { featheredVector?.maximumResidentBytes }
  var vectorFeatherOutside: Float? { featheredVector?.adjustedOutside }
  var prefersUniformFeatherTiles: Bool { featheredVector?.prefersUniformTiles ?? false }
  func constantFeatheredVectorCoverage(in region: IntRect) -> Float? {
    featheredVector?.constantCoverage(in: region)
  }
  func featheredVectorTileSignature(in region: IntRect) -> FeatheredMask.VectorTileSignature? {
    featheredVector?.tileSignature(in: region)
  }
  func rectangleFeatherIsUnit(width: Int, height: Int) throws -> Bool? {
    try featheredVector?.rectangleIsUnit(width: width, height: height)
  }
  func featheredVectorCoverage(x: Int, y: Int) -> Float {
    featheredVector?.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) ?? 1
  }
  /// Available only for aligned, unfeathered paged vector coverage.
  var vectorTileSource: Surface?
  /// `pixelRegion` permits identity elision only for integer pixel-center renders.
  /// General callers (hit testing, for example) retain continuous edge coverage.
  public static func make(layer: Layer, document: CraftDocument, pixelRegion: IntRect? = nil) throws
    -> Self?
  {
    try make(layer: layer, document: document, pixelRegion: pixelRegion, vectorViewport: nil)
  }

  static func make(layer: Layer, document: CraftDocument, pixelRegion: IntRect?, vectorViewport: IntRect?) throws
    -> Self?
  {
    guard layer.mask != nil || layer.vectorMask != nil else { return nil }
    let sampler = try Self(layer: layer, document: document, vectorViewport: vectorViewport)
    if let region = pixelRegion,
      (sampler.pixel?.isIdentity(over: region) ?? true)
        && (sampler.vector?.isIdentity(over: region) ?? true)
        && (sampler.featheredVector?.isIdentity ?? true)
    {
      return nil
    }
    return sampler
  }
  public init(layer: Layer, document: CraftDocument) throws {
    try self.init(layer: layer, document: document, vectorViewport: nil)
  }

  private init(layer: Layer, document: CraftDocument, vectorViewport: IntRect?) throws {
    pixel = try layer.mask.map { _ in
      try MaskSampler(layer: layer, canvasSize: (document.width, document.height))
    }
    let t = layer.maskCoordinateTransform
    if let mask = layer.mask, mask.depth == document.depth,
      t.a != 1 || t.b != 0 || t.c != 0 || t.d != 1 || t.tx != t.tx.rounded() || t.ty != t.ty.rounded() {
      linkedPreviewMaskDepth = LinkedSmartObjectIO.integerPreviewDepth(layer, in: document)
    } else {
      linkedPreviewMaskDepth = nil
    }
    // Photoshop applies density on the stored mask byte before combining it
    // with shape alpha. The measured case is an aligned, unfeathered RGB8 mask.
    roundsShapeMaskDensity = document.colorMode == .rgb && layer.shape != nil
      && document.depth == .u8 && layer.mask?.depth == .u8 && layer.effectiveMaskProperties.feather == 0
      && t.a == 1 && t.b == 0 && t.c == 0 && t.d == 1 && t.tx == t.tx.rounded() && t.ty == t.ty.rounded()
    let rgb8 = document.colorMode == .rgb && document.depth == .u8
    roundsRGB8VectorDensity = rgb8 && layer.vectorMask?.feather == 2.5
    guard let mask = layer.vectorMask, mask.enabled else { return }
    try mask.validate()
    if let imported = mask.rawCoverage(in: document) {
      vector = MaskSampler(vectorCoverage: imported.samples, mask: mask, x: imported.x, y: imported.y,
        outside: imported.outside, rgb8: rgb8)
      return
    }
    let outside: Float = mask.path.isEmpty
      ? (mask.path.inverted ? 0 : 1)
      : (try VectorPathGeometry.filledRegion(mask.path).inverted ? 1 : 0)
    let pad = Int(ceil(mask.feather * 3))
    let width = document.width + 2 * pad
    let height = document.height + 2 * pad
    let useBounded = width > Surface.maxDimension || height > Surface.maxDimension
      || width > Surface.maximumDensePixels / height || mask.feather > 100
    if useBounded {
      if mask.feather > 0 {
        featheredVector = try VectorFeatherCoverage(mask: mask, width: document.width,
          height: document.height, outside: outside, viewport: vectorViewport, rgb8: rgb8)
      } else {
        let surface = try VectorRasterizer.pagedCoverage(mask.path, width: document.width,
          height: document.height, emptyRevealsAll: true)
        var prepared = Layer(name: "Paged vector coverage", content: .fill(.clear))
        var properties = MaskProperties()
        properties.density = mask.density
        properties.outside = outside
        prepared.mask = surface
        prepared.maskProperties = properties
        vectorTileSource = surface
        vector = try MaskSampler(layer: prepared)
      }
      return
    }
    let coverage = try VectorRasterizer.coverage(
      mask.path, width: width, height: height,
      origin: PathPoint(-Double(pad), -Double(pad)), emptyRevealsAll: true)
    var surface = try Surface(
      width: width, height: height, depth: .u8,
      fill: Pixel(outside, outside, outside))
    for y in 0..<height {
      try Task.checkCancellation()
      for x in 0..<width {
        let value = coverage.coverage(x: x, y: y)
        if value != outside { surface.setPixel(x: x, y: y, Pixel(value, value, value)) }
      }
    }
    vector = MaskSampler(vectorCoverage: surface, mask: mask, x: -pad, y: -pad, outside: outside, rgb8: rgb8)
  }
  public func coverage(x: Double, y: Double) -> Float {
    let atCenter = (roundsShapeMaskDensity || linkedPreviewMaskDepth != nil || roundsRGB8VectorDensity)
      && x - floor(x) == 0.5 && y - floor(y) == 0.5
    let coverage = featheredVector?.coverage(x: x, y: y)
      ?? vector?.coverage(x: x, y: y, roundingDensityAsByte: roundsRGB8VectorDensity && atCenter) ?? 1
    return (pixel?.coverage(x: x, y: y, roundingDensityAsByte: roundsShapeMaskDensity && atCenter,
      sampleDepth: atCenter ? linkedPreviewMaskDepth : nil) ?? 1) * coverage
  }
}
