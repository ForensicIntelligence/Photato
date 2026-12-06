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

  /// Orthogonal folder masks count 17 horizontal and 15 vertical samples per pixel.
  /// The thresholds use integer 1/256-pixel coordinates. These positions were
  /// checked against independently exported edges and corners.
  static func folderRectangleCoverage(_ path: VectorPath, in document: CraftDocument) throws
    -> ImportedVectorMaskCoverage?
  {
    guard document.colorMode == .rgb, !path.inverted,
      let first = path.components.first
    else { return nil }
    try path.validate()
    // The stored rectangle includes all authored components, even when the
    // resolved mask only fills their intersection or has no filled samples.
    var rectangle = CGRect.null
    for component in path.components {
      guard let bounds = orthogonalContourBounds(component) else { return nil }
      rectangle = rectangle.union(bounds)
    }
    // The serialized path can move an integer edge fractionally across a pixel
    // boundary. RGB32 rectangles use their sampling grid for the channel bounds.
    let isSingleRectangle = path.components.count == 1 && axisAlignedRectangle(first) != nil
    func storedEdge(_ value: Double) -> Double {
      document.depth == .f32 && isSingleRectangle ? (value * 256).rounded() / 256 : value
    }
    let x = Int(floor(storedEdge(rectangle.minX))) - 1
    let y = Int(floor(storedEdge(rectangle.minY))) - 1
    let width = Int(ceil(storedEdge(rectangle.maxX))) + 1 - x
    let height = Int(ceil(storedEdge(rectangle.maxY))) + 1 - y
    guard width <= Surface.maxDimension, height <= Surface.maxDimension,
      width <= Surface.maximumDensePixels / height
    else { return nil }

    let horizontal = RectangleMaskSamples(
      thresholds: [8, 23, 38, 53, 68, 83, 98, 113, 128, 143, 158, 173, 188, 204, 219, 234, 249])
    let vertical = RectangleMaskSamples(
      thresholds: [9, 26, 43, 60, 77, 94, 111, 128, 145, 162, 179, 196, 214, 231, 248])

    let mask: Surface
    let outside: Float
    if isSingleRectangle {
      outside = first.operation == .subtract ? 1 : 0
      let columns = horizontal.coverage(from: rectangle.minX, to: rectangle.maxX, origin: x, count: width)
      let rows = vertical.coverage(from: rectangle.minY, to: rectangle.maxY, origin: y, count: height)
      let fill = 1 - outside
      var samples = try Surface(width: width, height: height, depth: .u8, fill: Pixel(fill, fill, fill))
      let allColumns = Array(columns.indices)
      let edgeColumns = allColumns.filter { columns[$0] != horizontal.thresholds.count }
      for row in rows.indices {
        try Task.checkCancellation()
        let touched = rows[row] == vertical.thresholds.count ? edgeColumns : allColumns
        for column in touched {
          let value = Float(rows[row] * columns[column]) / 255
          let sample = outside == 0 ? value : 1 - value
          samples.setPixel(x: column, y: row, Pixel(sample, sample, sample))
        }
      }
      mask = samples
    } else {
      let region = try VectorPathGeometry.componentMergeRegion(path)
      let bounds = IntRect(x: x, y: y, width: width, height: height)
      guard let samples = try orthogonalMaskCoverage(region, bounds: bounds,
        horizontal: horizontal, vertical: vertical) else { return nil }
      outside = region.inverted ? 1 : 0
      mask = samples
    }
    let samples: Surface
    switch document.depth {
    case .u8:
      samples = mask
    case .u16:
      samples = try mask.promotingMaskBytesToRGB16()
    case .f32:
      // Photoshop promotes the coverage byte using a rounded Float32 reciprocal.
      samples = try mask.mappedStoredSamples { sample in
        let value = (sample.r * 255).rounded() * (Float(1) / 255)
        return Pixel(value, value, value)
      }
    }
    return ImportedVectorMaskCoverage(samples: samples, x: x, y: y, outside: outside,
      canvasWidth: document.width, canvasHeight: document.height)
  }

  private static func orthogonalContourBounds(_ contour: PathComponent) -> CGRect? {
    let knots = contour.knots
    guard contour.closed, knots.count >= 4,
      knots.allSatisfy({ $0.incoming == $0.anchor && $0.outgoing == $0.anchor })
    else { return nil }
    let anchors = knots.map(\.anchor)
    var left = anchors[0].x, right = left
    var top = anchors[0].y, bottom = top
    for index in anchors.indices {
      let current = anchors[index]
      let next = anchors[(index + 1) % anchors.count]
      guard current.x == next.x || current.y == next.y else { return nil }
      left = min(left, current.x)
      right = max(right, current.x)
      top = min(top, current.y)
      bottom = max(bottom, current.y)
    }
    guard right > left, bottom > top else { return nil }
    return CGRect(x: left, y: top, width: right - left, height: bottom - top)
  }

  private static func orthogonalMaskCoverage(_ region: VectorPathGeometry.FilledRegion,
    bounds: IntRect, horizontal: RectangleMaskSamples, vertical: RectangleMaskSamples
  ) throws -> Surface? {
    // Core Graphics resolves the ordered path operations. Work from its
    // straight boundary spans so its antialiasing does not quantize the mask.
    let contours = try VectorPathGeometry.editableContours(region.path).components
    var edges: [(x: Int, top: Int, bottom: Int)] = []
    for contour in contours {
      guard contour.closed,
        contour.knots.allSatisfy({ $0.incoming == $0.anchor && $0.outgoing == $0.anchor })
      else { return nil }
      let points = contour.knots.map { knot in
        (x: Int((knot.anchor.x * 256).rounded()), y: Int((knot.anchor.y * 256).rounded()))
      }
      for i in points.indices {
        let a = points[i], b = points[(i + 1) % points.count]
        if a.y == b.y { continue }
        guard a.x == b.x else { return nil }
        edges.append((a.x, min(a.y, b.y), max(a.y, b.y)))
      }
    }
    let exterior: Float = region.inverted ? 1 : 0
    let sign = region.inverted ? -1 : 1
    var mask = try Surface(width: bounds.width, height: bounds.height, depth: .u8,
      fill: Pixel(exterior, exterior, exterior))
    let stops = Set(edges.flatMap { [$0.top, $0.bottom] }).sorted()
    for (top, bottom) in zip(stops, stops.dropFirst()) {
      try Task.checkCancellation()
      let crossings = edges.filter { $0.top < bottom && $0.bottom >= bottom }.map(\.x).sorted()
      guard crossings.count % 2 == 0 else { return nil }
      let minY = Double(top) / 256, maxY = Double(bottom) / 256
      let y = Int(floor(minY))
      let rows = vertical.coverage(from: minY, to: maxY, origin: y, count: Int(ceil(maxY)) - y)
      for index in stride(from: 0, to: crossings.count, by: 2) {
        let minX = Double(crossings[index]) / 256, maxX = Double(crossings[index + 1]) / 256
        let x = Int(floor(minX))
        let columns = horizontal.coverage(from: minX, to: maxX, origin: x, count: Int(ceil(maxX)) - x)
        for row in rows.indices where rows[row] != 0 {
          try Task.checkCancellation()
          let dy = y - bounds.y + row
          for column in columns.indices where columns[column] != 0 {
            let dx = x - bounds.x + column
            let base = Int((mask.pixel(x: dx, y: dy).r * 255).rounded())
            let value = Float(base + sign * rows[row] * columns[column]) / 255
            mask.setPixel(x: dx, y: dy, Pixel(value, value, value))
          }
        }
      }
    }
    return mask
  }

  private struct RectangleMaskSamples {
    let thresholds: [Int]

    func coverage(from minimum: Double, to maximum: Double, origin: Int, count: Int) -> [Int] {
      let edge0 = Int((minimum * 256).rounded())
      let edge1 = Int((maximum * 256).rounded())
      return (0..<count).map { offset in
        let pixel = (origin + offset) * 256
        let lower = edge0 - pixel, upper = edge1 - pixel
        if upper <= 0 || lower >= 256 { return 0 }
        if lower <= 0 && upper >= 256 { return thresholds.count }
        return thresholds.reduce(0) { $0 + ($1 > lower && $1 <= upper ? 1 : 0) }
      }
    }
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

extension ImportedVectorMaskCoverage {
  func overlap(with destination: IntRect) -> IntRect {
    IntRect(x: x - destination.x, y: y - destination.y, width: samples.width, height: samples.height)
      .clipped(toWidth: destination.width, height: destination.height)
  }

  struct ResolvedSelection: Sendable {
    let samples: Surface
    let x: Int
    let y: Int
    let coversWholeMask: Bool
    let containsIntervals: Bool

    func sample(x positionX: Double, y positionY: Double, fallback: () -> Float) -> Float {
      let localX = positionX - Double(x), localY = positionY - Double(y)
      guard localX >= 0.5, localY >= 0.5,
        localX <= Double(samples.width) - 0.5, localY <= Double(samples.height) - 0.5
      else { return fallback() }
      guard containsIntervals else { return MaskSampler.sample(samples, x: localX, y: localY, outside: 0) }
      let column = Int(localX), row = Int(localY)
      guard localX == Double(column) + 0.5, localY == Double(row) + 0.5 else { return fallback() }
      let limits = samples.pixel(x: column, y: row)
      guard limits.r <= limits.g else { return fallback() }
      return limits.r == limits.g ? limits.r : min(limits.g, max(limits.r, fallback()))
    }
  }

  /// Edits to the mask controls or to the editable selection invalidate the
  /// saved result. An integral move of both masks can keep it.
  func resolvedSelection(on layer: Layer, vector: VectorMask) -> ResolvedSelection? {
    let properties = layer.effectiveMaskProperties
    guard let mergedSelection, vector.enabled, vector.linked,
      vector.density == mergedSelection.density, vector.feather == mergedSelection.feather,
      properties.enabled, properties.linked, !properties.inverted,
      properties.density == 1, properties.feather == 0, let user = layer.mask,
      user.depth == .u8, user.tileCount == 0
    else { return nil }

    let raster = mergedSelection.opaqueRaster
    let userBounds = raster?.userMaskBounds ?? IntRect(x: 0, y: 0, width: samples.width, height: samples.height)
    let outside: Float = raster == nil ? 0 : 1
    guard user.width == userBounds.width, user.height == userBounds.height,
      properties.outside == outside, user.defaultPixel.r == 1 - outside,
      layer.maskCoordinateTransform == .translation(Double(x + userBounds.x), Double(y + userBounds.y))
    else { return nil }
    let containsIntervals = mergedSelection.containsIntervals == true
    return .init(samples: mergedSelection.samples, x: x + (raster?.bounds.x ?? 0),
      y: y + (raster?.bounds.y ?? 0), coversWholeMask: raster == nil && !containsIntervals,
      containsIntervals: containsIntervals)
  }

  /// Replace only samples the PSD actually preserved before feather and density.
  func overlay(on source: Surface, atX originX: Int, y originY: Int, preparation: IntRect? = nil) throws -> Surface {
    let generated = try hasPartialRGB32Samples ? source.quantizedStoredDepth(.f32) : source
    let window = IntRect(x: originX, y: originY, width: generated.width, height: generated.height)
    var region = overlap(with: window)
    if let preparation {
      let left = max(region.x, preparation.x), top = max(region.y, preparation.y)
      let right = min(region.x + region.width, preparation.x + preparation.width)
      let bottom = min(region.y + region.height, preparation.y + preparation.height)
      region = IntRect(x: left, y: top, width: right - left, height: bottom - top)
    }
    guard region.width > 0, region.height > 0 else { return generated }

    let offsetX = originX - x, offsetY = originY - y
    let excluded: IntRect?
    if case .excluding(let hole) = extent { excluded = hole } else { excluded = nil }
    if region.width == generated.width && region.height == generated.height && excluded == nil && !hasPartialRGB32Samples {
      return try samples.cropped(to: IntRect(x: offsetX, y: offsetY,
        width: region.width, height: region.height))
    }
    return try generated.compositingPixels(in: region) { x, y, fallback in
      let sourceX = x + offsetX, sourceY = y + offsetY
      if excluded?.contains(sourceX, sourceY) == true { return nil }
      let saved = samples.pixel(x: sourceX, y: sourceY)
      if hasPartialRGB32Samples && saved.a == 0 { return nil }
      return saved.r.bitPattern == fallback.r.bitPattern ? nil : Pixel(saved.r, saved.r, saved.r)
    }
  }
}

/// Pixel and vector masks retain independent density/feather controls and multiply coverage.
public struct LayerMaskSampler: Sendable {
  private var pixel: MaskSampler?
  private let roundsRGB8PixelMaskDensity: Bool
  private let linkedPreviewMaskDepth: PixelDepth?
  private let roundsRGB8VectorDensity: Bool
  private var vector: MaskSampler?
  private var featheredVector: VectorFeatherCoverage?
  private var partialSelection: ImportedVectorMaskCoverage.ResolvedSelection?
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
  /// All exceptions to the constant coverage of an aligned pixel mask on the canvas.
  func featheredPixelMaskRegions(in bounds: IntRect) throws -> [IntRect]? {
    guard partialSelection == nil, let support = try pixel?.pagedFeatherSupport(in: bounds),
      support.aligned else { return nil }
    return support.rectangles
  }

  func unitCoverageOfFeatheredPixelMask(in bounds: IntRect) throws -> Bool? {
    guard vector == nil, featheredVector == nil, partialSelection == nil else { return nil }
    return try pixel?.unitCoverageOfFeatheredMask(in: bounds)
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

  static func make(layer: Layer, document: CraftDocument, pixelRegion: IntRect?, vectorViewport: IntRect?,
    usesRGB16RasterMath: Bool = false
  ) throws -> Self? {
    guard layer.mask != nil || layer.vectorMask != nil else { return nil }
    let sampler = try Self(layer: layer, document: document, vectorViewport: vectorViewport,
      usesRGB16RasterMath: usesRGB16RasterMath)
    if let region = pixelRegion, sampler.partialSelection == nil,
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

  private init(layer: Layer, document: CraftDocument, vectorViewport: IntRect?,
    usesRGB16RasterMath: Bool = false
  ) throws {
    let usesRGB32FolderMath = layer.vectorMask.map {
      VectorRasterizer.usesRGB32FolderMath($0, on: layer, in: document)
    } ?? VectorRasterizer.usesRGB32FolderPixelMath(layer, in: document)
    pixel = try layer.mask.map { _ in
      try MaskSampler(layer: layer, canvasSize: (document.width, document.height),
        usesRGB16Density: usesRGB16RasterMath, usesRGB32FolderMath: usesRGB32FolderMath)
    }
    let t = layer.maskCoordinateTransform
    if let mask = layer.mask, mask.depth == document.depth,
      t.a != 1 || t.b != 0 || t.c != 0 || t.d != 1 || t.tx != t.tx.rounded() || t.ty != t.ty.rounded() {
      linkedPreviewMaskDepth = LinkedSmartObjectIO.integerPreviewDepth(layer, in: document)
    } else {
      linkedPreviewMaskDepth = nil
    }
    // For aligned RGB8 shape and Pass Through folder masks, Photoshop rounds
    // the density-adjusted sample before combining it with downstream coverage.
    let feather = layer.effectiveMaskProperties.feather
    let alignedFolderMask = layer.group?.passThrough == true && AreaMaskFeather.supportsRGB8FolderRadius(feather)
    roundsRGB8PixelMaskDensity = document.colorMode == .rgb
      && ((layer.shape != nil && feather == 0) || alignedFolderMask)
      && document.depth == .u8 && layer.mask?.depth == .u8
      && t.a == 1 && t.b == 0 && t.c == 0 && t.d == 1 && t.tx == t.tx.rounded() && t.ty == t.ty.rounded()
    let rgb8 = document.colorMode == .rgb && document.depth == .u8
    roundsRGB8VectorDensity = rgb8 && (layer.vectorMask?.feather == 2.5
      || layer.group?.passThrough == true)
    guard let mask = layer.vectorMask, mask.enabled else { return }
    try mask.validate()
    let usesFolderCoverage = layer.group?.passThrough == true && (rgb8 || layer.mask == nil || usesRGB32FolderMath)
    let imported = try mask.savedCoverage(in: document)
      ?? (usesFolderCoverage ? VectorRasterizer.folderRectangleCoverage(mask.path, in: document) : nil)
    if let resolved = imported?.resolvedSelection(on: layer, vector: mask) {
      if resolved.coversWholeMask {
        pixel = nil
        vector = MaskSampler(vectorCoverage: resolved.samples, mask: VectorMask(), x: resolved.x,
          y: resolved.y, outside: 0, rgb8: rgb8)
        return
      }
      partialSelection = resolved
    }
    let completed = try imported.flatMap {
      try VectorRasterizer.completePartialRGB32Mask($0, vector: mask, document: document, viewport: vectorViewport)
    }
    if let prepared = completed ?? imported, prepared.extent == nil {
      vector = MaskSampler(vectorCoverage: prepared.samples, mask: mask, x: prepared.x, y: prepared.y,
        outside: prepared.outside, rgb8: rgb8,
        usesRGB32FolderMath: usesRGB32FolderMath)
      return
    }
    if imported == nil, VectorRasterizer.usesRGB32RasterVectorMath(layer, in: document) {
      if mask.feather > 0 {
        if let plane = try VectorRasterizer.makeRGB32FeatherSource(mask, in: document, viewport: vectorViewport) {
          vector = MaskSampler(vectorCoverage: plane.samples, mask: mask, x: plane.x, y: plane.y,
            outside: plane.outside, rgb8: false)
          return
        }
      } else {
        let rasterizer = try VectorRasterizer.makeRGB32RasterVectorCoverage(mask.path)
        // Bilinear reads at viewport boundaries can sample one neighboring pixel.
        let window = vectorViewport.map {
          IntRect(x: $0.x - 1, y: $0.y - 1, width: $0.width + 2, height: $0.height + 2)
        }
        let source = try rasterizer.surface(width: document.width, height: document.height, window: window)
        vectorTileSource = source
        vector = MaskSampler(vectorCoverage: source, mask: mask, x: 0, y: 0,
          outside: source.defaultPixel.r, rgb8: false)
        return
      }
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
          height: document.height, outside: outside, viewport: vectorViewport, rgb8: rgb8, captured: imported)
      } else {
        let generated = try VectorRasterizer.pagedCoverage(mask.path, width: document.width,
          height: document.height, emptyRevealsAll: true)
        let surface = try imported?.overlay(on: generated, atX: 0, y: 0) ?? generated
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
    let merged = try imported?.overlay(on: surface, atX: -pad, y: -pad) ?? surface
    vector = MaskSampler(vectorCoverage: merged, mask: mask, x: -pad, y: -pad, outside: outside, rgb8: rgb8)
  }
  public func coverage(x: Double, y: Double) -> Float {
    partialSelection?.sample(x: x, y: y, fallback: { calculatedCoverage(x: x, y: y) })
      ?? calculatedCoverage(x: x, y: y)
  }

  private func calculatedCoverage(x: Double, y: Double) -> Float {
    let samples = componentCoverage(x: x, y: y)
    return samples.pixel * samples.vector
  }

  private func componentCoverage(x: Double, y: Double) -> (pixel: Float, vector: Float) {
    let atCenter = (roundsRGB8PixelMaskDensity || linkedPreviewMaskDepth != nil || roundsRGB8VectorDensity)
      && x - floor(x) == 0.5 && y - floor(y) == 0.5
    let vectorCoverage = featheredVector?.coverage(x: x, y: y)
      ?? vector?.coverage(x: x, y: y, roundingDensityAsByte: roundsRGB8VectorDensity && atCenter) ?? 1
    let pixelCoverage = pixel?.coverage(x: x, y: y, roundingDensityAsByte: roundsRGB8PixelMaskDensity && atCenter,
      sampleDepth: atCenter ? linkedPreviewMaskDepth : nil) ?? 1
    return (pixelCoverage, vectorCoverage)
  }

  func folderWeight(x: Double, y: Double, opacity: Int, separateVectorOpacity: Bool) -> Int {
    if separateVectorOpacity {
      let samples = componentCoverage(x: x, y: y)
      let vectorWeight = NormalLayerComposite.clippingAlpha(samples.vector, opacity: opacity, depth: .u8)
      return NormalLayerComposite.clippingAlpha(samples.pixel, opacity: vectorWeight, depth: .u8)
    }
    return NormalLayerComposite.clippingAlpha(coverage(x: x, y: y), opacity: opacity, depth: .u8)
  }
}

extension VectorRasterizer {
  /// Render editable mask coverage before committing the layer change. The mask
  /// rectangle and its outside value are independent, as in a Photoshop file.
  package static func rasterizeMasks(in document: CraftDocument, layerIDs: Set<UUID>) throws -> Command {
    guard !layerIDs.isEmpty else { throw CraftError.invalid("Select a layer with a vector mask.") }
    var edits: [RasterizedVectorMask] = []
    for layer in document.layers where layerIDs.contains(layer.id) {
      guard let vector = layer.vectorMask, !document.isLocked(layer.id) else {
        throw CraftError.invalid("Choose an unlocked layer with a vector mask.")
      }
      try Task.checkCancellation()
      let usesFolderCoverage = layer.group?.passThrough == true
        && (document.depth == .u8 || layer.mask == nil || usesRGB32FolderMath(vector, on: layer, in: document))
      let folderCoverage = try usesFolderCoverage && vector.enabled
        ? vector.rawCoverage(in: document) ?? folderRectangleCoverage(vector.path, in: document) : nil
      let cropsFolderMask = folderCoverage != nil && document.depth != .u16
      let userProperties = layer.effectiveMaskProperties
      let retainsUserSettings = cropsFolderMask && layer.mask != nil && userProperties.enabled
        && (userProperties.density != 1 || userProperties.feather != 0)
      var input = layer
      if let folderCoverage { input.vectorMask?.importedCoverage = folderCoverage }
      if retainsUserSettings {
        // Apply the vector mask to the original raster samples. The existing live
        // raster settings apply to the new samples after rasterization.
        var raw = userProperties
        raw.density = 1
        raw.feather = 0
        input.maskProperties = raw
      }
      var (samples, properties) = try rasterizedMask(input.vectorMask ?? vector, on: input, in: document)
      if retainsUserSettings {
        properties.density = userProperties.density
        properties.feather = userProperties.feather
      }
      if cropsFolderMask {
        let outside = properties.outside
        if let content = try samples.matchingBounds({ $0.r != outside }) {
          if content != IntRect(x: 0, y: 0, width: samples.width, height: samples.height) {
            samples = try samples.cropped(to: content)
            properties.transform = properties.transform * .translation(Double(content.x), Double(content.y))
          }
        } else {
          // PSD and PSB retain a real mask with no sampled rectangle when all
          // stored samples equal the exterior value.
          samples = try Surface(width: 1, height: 1, depth: document.depth,
            fill: Pixel(outside, outside, outside))
          properties.transform = try layer.coordinateTransform.inverted()
          properties.psdEmptyUserMask = true
        }
      }
      edits.append(.init(layerID: layer.id, samples: samples, properties: properties))
    }
    guard edits.count == layerIDs.count else { throw CraftError.invalid("A mask layer is no longer available.") }
    return .rasterizeVectorMasks(edits)
  }

  static func usesRGB32RasterVectorMath(_ layer: Layer, in document: CraftDocument) -> Bool {
    guard document.colorMode == .rgb, document.depth == .f32,
      case .raster = layer.content, let vector = layer.vectorMask,
      vector.feather == 0 || AreaMaskFeather.rgb32VectorSquareWindows(at: vector.feather) != nil,
      vector.savedCoverage(in: document) == nil else { return false }
    return vector.path.components.allSatisfy { component in
      component.knots.allSatisfy { $0.anchor == $0.incoming && $0.anchor == $0.outgoing }
    }
  }

  static func makeRGB32RasterVectorCoverage(_ path: VectorPath) throws -> RGB32VectorCoverage {
    let region = try VectorPathGeometry.componentMergeRegion(path)
    let outside: Float = path.isEmpty ? (path.inverted ? 0 : 1) : (region.inverted ? 1 : 0)
    return RGB32VectorCoverage(region: region, outside: outside)
  }

  /// Generate the same padded source footprint as the saved PSD channel.
  /// A viewport only needs samples within its feather and interpolation halo.
  fileprivate static func makeRGB32FeatherSource(_ mask: VectorMask, in document: CraftDocument,
    viewport: IntRect? = nil) throws -> ImportedVectorMaskCoverage?
  {
    guard let stages = AreaMaskFeather.rgb32VectorSquareWindows(at: mask.feather) else { return nil }
    let region = try VectorPathGeometry.componentMergeRegion(mask.path)
    let outline = region.path.boundingBoxOfPath
    guard !outline.isNull, !outline.isEmpty else { return nil }
    let left = Int(floor(outline.minX)) - 1, top = Int(floor(outline.minY)) - 1
    let right = Int(ceil(outline.maxX)) + 1, bottom = Int(ceil(outline.maxY)) + 1
    let bounds = IntRect(x: left, y: top, width: right - left, height: bottom - top)
    let pad = stages.reduce(1) { $0 + $1 / 2 }
    let window = viewport.map {
      IntRect(x: $0.x - bounds.x - pad, y: $0.y - bounds.y - pad,
        width: $0.width + 2 * pad, height: $0.height + 2 * pad)
    }
    guard bounds.width <= Surface.maxDimension, bounds.height <= Surface.maxDimension,
      window != nil || bounds.width <= Surface.maximumDensePixels / bounds.height
    else { return nil }
    let outside: Float = region.inverted ? 1 : 0
    let source = try RGB32VectorCoverage(region: region, outside: outside).surface(
      width: bounds.width, height: bounds.height, origin: .init(Double(left), Double(top)), window: window)
    return ImportedVectorMaskCoverage(samples: source, x: left, y: top, outside: outside,
      canvasWidth: document.width, canvasHeight: document.height)
  }

  static func usesRGB32FolderMath(_ vector: VectorMask, on layer: Layer, in document: CraftDocument) -> Bool {
    usesRGB32FolderPixelMath(layer, in: document)
      && (vector.feather == 0 || AreaMaskFeather.rgb32FolderSupport(at: vector.feather) != nil)
  }

  fileprivate static func usesRGB32FolderPixelMath(_ layer: Layer, in document: CraftDocument) -> Bool {
    guard document.colorMode == .rgb, document.depth == .f32, layer.group?.passThrough == true else {
      return false
    }
    guard let mask = layer.mask else { return true }
    let transform = layer.maskCoordinateTransform
    let feather = layer.effectiveMaskProperties.feather
    return mask.depth == .f32 && transform == .translation(transform.tx, transform.ty)
      && transform.tx.rounded() == transform.tx && transform.ty.rounded() == transform.ty
      && (feather == 0 || feather == 0.25)
  }

  private static func hasWhiteMaskBorder(_ mask: Surface) throws -> Bool {
    for x in 0..<mask.width {
      try Task.checkCancellation()
      if mask.pixel(x: x, y: 0).r != 1 || mask.pixel(x: x, y: mask.height - 1).r != 1 { return false }
    }
    for y in 1..<(mask.height - 1) {
      try Task.checkCancellation()
      if mask.pixel(x: 0, y: y).r != 1 || mask.pixel(x: mask.width - 1, y: y).r != 1 { return false }
    }
    return true
  }

  /// Fill unobserved RGB32 samples from the editable path. The stored mask
  /// keeps its original coverage and can be reused after Density or Feather edits.
  static func completePartialRGB32Mask(_ captured: ImportedVectorMaskCoverage, vector: VectorMask,
    document: CraftDocument, viewport: IntRect? = nil
  ) throws -> ImportedVectorMaskCoverage? {
    guard captured.hasPartialRGB32Samples else { return nil }
    let region = try VectorPathGeometry.filledRegion(vector.path)
    let outline = region.path.boundingBoxOfPath
    guard !outline.isNull, !outline.isEmpty else { return nil }
    let x = Int(floor(outline.minX)), y = Int(floor(outline.minY))
    let path = IntRect(x: x, y: y, width: Int(ceil(outline.maxX)) - x, height: Int(ceil(outline.maxY)) - y)
    let observed = IntRect(x: captured.x, y: captured.y, width: captured.samples.width, height: captured.samples.height)
    guard let bounds = try LayerLayout.union([path, observed]),
      bounds.width <= Surface.maxDimension, bounds.height <= Surface.maxDimension
    else { return nil }
    let outside = captured.outside
    let template = try Surface(width: bounds.width, height: bounds.height, fill: Pixel(outside, outside, outside))
    let origin = PathPoint(Double(bounds.x), Double(bounds.y))
    let margin = Int(MaskSampler.featherDamageRadius(vector.feather)) + 2
    let work = viewport.map {
      IntRect(x: $0.x - bounds.x - margin, y: $0.y - bounds.y - margin,
        width: $0.width + 2 * margin, height: $0.height + 2 * margin)
        .clipped(toWidth: bounds.width, height: bounds.height)
    }
    let pathSamples = try pagedCoverage(region, template: template, origin: origin, window: work)
    let samples = try captured.overlay(on: pathSamples, atX: bounds.x, y: bounds.y, preparation: work)
    return ImportedVectorMaskCoverage(samples: samples, x: bounds.x, y: bounds.y, outside: outside,
      canvasWidth: document.width, canvasHeight: document.height)
  }

  private static func rasterizedMask(_ vector: VectorMask, on layer: Layer,
    in document: CraftDocument) throws -> (Surface, MaskProperties)
  {
    let pixelProperties = layer.effectiveMaskProperties
    if let pixel = layer.mask, !vector.enabled {
      return (pixel, pixelProperties)
    }
    let rgb8 = document.colorMode == .rgb && document.depth == .u8
    let usesRGB32FolderMath = Self.usesRGB32FolderMath(vector, on: layer, in: document)
    let regeneratesRGB32 = usesRGB32RasterVectorMath(layer, in: document)
    let captured = vector.savedCoverage(in: document)
    let imported = try captured.flatMap { try completePartialRGB32Mask($0, vector: vector, document: document) }
      ?? captured ?? (usesRGB32FolderMath ? folderRectangleCoverage(vector.path, in: document) : nil)
      ?? (regeneratesRGB32 && vector.feather > 0 ? makeRGB32FeatherSource(vector, in: document) : nil)
    let region = try regeneratesRGB32
      ? VectorPathGeometry.componentMergeRegion(vector.path) : VectorPathGeometry.filledRegion(vector.path)
    let outside: Float = imported?.outside ?? (vector.path.isEmpty
      ? (vector.path.inverted ? 0 : 1) : (region.inverted ? 1 : 0))
    let outline = region.path.boundingBoxOfPath
    let floatVectorSamples = imported?.samples.depth == .f32 || (regeneratesRGB32 && vector.feather == 0)
    let measuredFloatSupport = floatVectorSamples
      ? AreaMaskFeather.rgb32VectorSquareWindows(at: vector.feather)?.reduce(0) { $0 + $1 / 2 }
      : nil
    let rawBounds: IntRect?
    if let imported, imported.extent == nil {
      rawBounds = IntRect(x: imported.x, y: imported.y,
        width: imported.samples.width, height: imported.samples.height)
    } else if outline.isNull || outline.isEmpty {
      rawBounds = nil
    } else {
      let left = Int(floor(outline.minX)), top = Int(floor(outline.minY))
      rawBounds = IntRect(x: left, y: top,
        width: Int(ceil(outline.maxX)) - left, height: Int(ceil(outline.maxY)) - top)
    }
    let margin: Int
    if let measuredFloatSupport {
      margin = measuredFloatSupport
    } else if usesRGB32FolderMath, let support = AreaMaskFeather.rgb32FolderSupport(at: vector.feather) {
      margin = support
    } else {
      margin = vector.feather == 0 ? 0 : rgb8 && vector.feather == 2.5
        ? 7 : Int(MaskSampler.featherDamageRadius(vector.feather))
    }
    func padded(_ rect: IntRect, by amount: Int) -> IntRect {
      IntRect(x: rect.x - amount, y: rect.y - amount,
        width: rect.width + 2 * amount, height: rect.height + 2 * amount)
    }
    let pixel = pixelProperties.enabled ? layer.mask : nil
    let pixelBounds = try pixel.map { samples in
      let amount = Int(MaskSampler.featherDamageRadius(pixelProperties.feather))
      let pad = pixelProperties.feather > 0 ? amount : 0
      let origin = layer.maskCoordinateTransform * .translation(-Double(pad), -Double(pad))
      return try origin.bounds(width: samples.width + 2 * pad, height: samples.height + 2 * pad)
    }
    let rgb32Raster: Surface? = if document.colorMode == .rgb, document.depth == .f32,
      pixel == nil, case .raster(let samples) = layer.content { samples } else { nil }
    var vectorBounds = rawBounds.map { padded($0, by: margin) }
    // Adobe crops an unfeathered white-outside mask to the painted footprint.
    // Keep any nondefault samples that happen to lie on the saved outer ring.
    if rgb32Raster != nil, vector.feather == 0, outside == 1, let imported,
      imported.extent == nil, let rawBounds, rawBounds.width > 2, rawBounds.height > 2,
      let rectangle = axisAlignedRectangle(vector.path),
      abs(rectangle.minX - Double(rawBounds.x + 1)) < 1,
      abs(rectangle.minY - Double(rawBounds.y + 1)) < 1,
      abs(rectangle.maxX - Double(rawBounds.x + rawBounds.width - 1)) < 1,
      abs(rectangle.maxY - Double(rawBounds.y + rawBounds.height - 1)) < 1,
      try hasWhiteMaskBorder(imported.samples) {
      vectorBounds = padded(rawBounds, by: -1)
    }
    let pixelOutside = pixel == nil ? 1 : (pixelProperties.inverted ? 1 - pixelProperties.outside : pixelProperties.outside)
    // When the existing pixel mask has a transparent exterior, the vector mask
    // cannot make that exterior visible. Retain the existing mask's footprint.
    let pixelConfinesCoverage = pixelBounds != nil && pixelOutside == 0 && pixelProperties.density == 1
    let geometry = try (pixelConfinesCoverage ? pixelBounds : LayerLayout.union([vectorBounds, pixelBounds].compactMap { $0 }))
    let resolved = imported?.resolvedSelection(on: layer, vector: vector)
    // Photoshop stores a canvas-sized mask when the effective exterior sample
    // is fractional and the pixel mask does not confine it to a rectangle.
    let canvasMask = !pixelConfinesCoverage && outside == 0 && vector.density > 0 && vector.density < 1
      ? imported?.mergedSelection?.opaqueRaster : nil
    let byteOrFloat = rgb8 || usesRGB32FolderMath
      || (document.colorMode == .rgb && document.depth == .f32 && pixel == nil)
    let folderNeedsCanvasMask = !pixelConfinesCoverage && byteOrFloat && layer.group?.passThrough == true
      && imported?.extent == nil && imported != nil && outside == 0 && vector.density > 0 && vector.density < 1
    var canvasBounds = canvasMask.map { IntRect(x: $0.canvasX, y: $0.canvasY,
      width: document.width, height: document.height) }
    let deepFolderCanvas = document.colorMode == .rgb && document.depth == .u16
      && layer.group?.passThrough == true && pixel == nil && imported?.samples.depth == .u16
    if folderNeedsCanvasMask || deepFolderCanvas {
      canvasBounds = IntRect(x: 0, y: 0, width: document.width, height: document.height)
    }
    if let canvas = canvasBounds, let imported, layer.affine == nil, layer.warp == nil,
      case .raster(let pixels) = layer.content {
      let layerBounds = IntRect(x: layer.x, y: layer.y, width: pixels.width, height: pixels.height)
      let savedBounds = IntRect(x: imported.x, y: imported.y,
        width: imported.samples.width, height: imported.samples.height)
      if let union = try LayerLayout.union([canvas, layerBounds, savedBounds]),
        union.width <= Surface.maxDimension, union.height <= Surface.maxDimension,
        union.width <= Surface.maxPixels / union.height {
        canvasBounds = union
      }
    }
    // Density may make the vector exterior visible. Photoshop retains the
    // raster's entire extent, including any part placed outside the canvas.
    let expandedRasterMask = try rgb32Raster.flatMap { raster -> IntRect? in
      guard vector.enabled, outside == 0, vector.density < 1 else { return nil }
      let extent = try layer.coordinateTransform.bounds(width: raster.width, height: raster.height)
      return try LayerLayout.union([extent, geometry].compactMap { $0 })
    }
    let emptyWhiteMask = rgb32Raster != nil && vector.enabled && outside == 1 && vector.density == 0
    let bounds = emptyWhiteMask ? IntRect(x: 0, y: 0, width: 1, height: 1)
      : (expandedRasterMask ?? canvasBounds ?? geometry ?? IntRect(x: 0, y: 0, width: 1, height: 1))
    var properties = MaskProperties()
    properties.enabled = vector.enabled
    properties.linked = layer.mask == nil ? vector.linked : pixelProperties.linked
    properties.transform = try layer.coordinateTransform.inverted() * .translation(Double(bounds.x), Double(bounds.y))
    if layer.smartObject != nil && layer.warp != nil { properties.storedAfterWarp = true }
    properties.outside = pixelOutside * outside
    if emptyWhiteMask {
      properties.psdEmptyUserMask = true
      return (try Surface(width: 1, height: 1, depth: .f32, fill: .white), properties)
    }

    if let resolved, resolved.coversWholeMask {
      return (resolved.samples, properties)
    }
    let raw = try rawBounds.map { rect in
      if let imported, imported.extent == nil { return imported.samples }
      if regeneratesRGB32 && vector.feather == 0 {
        return try RGB32VectorCoverage(region: region, outside: outside).surface(width: rect.width,
          height: rect.height, origin: .init(Double(rect.x), Double(rect.y)))
      }
      let generated = try pagedCoverage(vector.path, width: rect.width, height: rect.height,
        origin: PathPoint(Double(rect.x), Double(rect.y)), emptyRevealsAll: true)
      return try imported?.overlay(on: generated, atX: rect.x, y: rect.y) ?? generated
    }
    if let raw, pixel == nil, vector.feather == 0, vector.density == 1, bounds == rawBounds {
      return (try raw.quantizedStoredDepth(document.depth), properties)
    }
    let vectorSampler = raw.flatMap { source in
      rawBounds.map {
        MaskSampler(vectorCoverage: source, mask: vector, x: $0.x, y: $0.y, outside: outside,
          rgb8: rgb8, usesRGB32FolderMath: usesRGB32FolderMath)
      }
    }
    let pixelSampler = try pixel.map { _ in
      try MaskSampler(layer: layer, canvasSize: (document.width, document.height),
        usesRGB32FolderMath: usesRGB32FolderMath)
    }
    let effectiveOutside: Float = if deepFolderCanvas {
      MaskSampler.rgb16MaskDensity(outside, density: vector.density)
    } else if floatVectorSamples
      && MaskSampler.usesRGB32VectorDensity(feather: vector.feather, folderMath: usesRGB32FolderMath) {
      MaskSampler.rgb32MaskDensity(outside, density: vector.density)
    } else {
      1 - vector.density * (1 - outside)
    }
    let placement = layer.maskCoordinateTransform
    let aligned = placement.a == 1 && placement.b == 0 && placement.c == 0 && placement.d == 1
      && placement.tx.rounded() == placement.tx && placement.ty.rounded() == placement.ty
    let constantPixelPlane = pixel?.tileCount == 0 && pixelBounds == bounds && aligned
      && pixelProperties.feather == 0
    let pixelDefault = constantPixelPlane
      ? pixelSampler?.coverage(x: Double(bounds.x) + 0.5, y: Double(bounds.y) + 0.5) ?? pixelOutside
      : pixelOutside
    let fill = document.depth.quantize(pixelDefault * effectiveOutside)
    let background = Pixel(fill, fill, fill)
    let template = try Surface(width: bounds.width, height: bounds.height, depth: document.depth, fill: background)
    let spread = expandedRasterMask != nil || canvasBounds != nil
      ? geometry : (constantPixelPlane ? vectorBounds : bounds)
    guard let spread else { return (template, properties) }
    let affected = IntRect(x: spread.x - bounds.x, y: spread.y - bounds.y, width: spread.width, height: spread.height)
      .clipped(toWidth: bounds.width, height: bounds.height)
    guard affected.width > 0, affected.height > 0 else { return (template, properties) }
    let builder = try Surface.PagedBuilder(template: template)
    let block = Surface.tileSide
    let x0 = affected.x / block * block
    let y0 = affected.y / block * block
    let x1 = affected.x + affected.width
    let y1 = affected.y + affected.height
    for y in stride(from: y0, to: y1, by: block) {
      for x in stride(from: x0, to: x1, by: block) {
        try Task.checkCancellation()
        let width = min(block, bounds.width - x), height = min(block, bounds.height - y)
        var patch = try Surface(width: width, height: height, depth: document.depth, fill: background)
        for row in 0..<height {
          for column in 0..<width {
            let dx = Double(bounds.x + x + column) + 0.5
            let dy = Double(bounds.y + y + row) + 0.5
            func calculatedCoverage() -> Float {
              let vectorValue = vectorSampler?.coverage(x: dx, y: dy,
                roundingDensityAsByte: rgb8 && vector.feather == 2.5) ?? effectiveOutside
              return document.depth.quantize(vectorValue * (pixelSampler?.coverage(x: dx, y: dy) ?? 1))
            }
            let value = resolved?.sample(x: dx, y: dy, fallback: calculatedCoverage) ?? calculatedCoverage()
            if value != fill { patch.setPixel(x: column, y: row, Pixel(value, value, value)) }
          }
        }
        try builder.append(patch, atX: x, atY: y)
      }
    }
    return (try builder.finish(), properties)
  }
}
