import CoreGraphics
import PhotoCraftCore

/// Rasterize only the regions occupied by resolved contours. The scalar
/// source keeps the padded coordinates even where no raster pages are needed.
struct VectorFeatherCoverage: Sendable {
  private let plane: FeatheredMask
  private let padding: Int
  private let density: Float
  private let isRegionLimited: Bool
  private let globalRectangle: IntRect?
  let support: [IntRect]
  let maximumResidentBytes: Int
  let transferredInputPixels: Int
  let prefersUniformTiles: Bool

  var isIdentity: Bool { density == 0 || (!isRegionLimited && plane.isConstantOutside && adjustedOutside == 1) }
  var adjustedOutside: Float { adjusted(plane.implicitInterior) }

  private let roundsRGB8Density: Bool

  init(mask: VectorMask, width: Int, height: Int, outside: Float, viewport: IntRect? = nil,
    rgb8: Bool = false, captured: ImportedVectorMaskCoverage? = nil
  ) throws {
    density = mask.density
    roundsRGB8Density = rgb8 && mask.feather == 2.5
    isRegionLimited = viewport != nil
    let radius = Int(MaskSampler.featherDamageRadius(mask.feather))
    // Bilinear sampling at a document edge can touch one additional position.
    let pad = radius + 1
    padding = pad
    let rawWidth = width + 2 * pad, rawHeight = height + 2 * pad
    let region = try VectorPathGeometry.filledRegion(mask.path)
    let contours = Self.contourBounds(region.path, padding: pad, width: rawWidth, height: rawHeight)
    let fill = Pixel(outside, outside, outside)
    // Retain the full source footprint of every cache tile touched by the
    // viewport. This also preserves the origin and order of both filter passes.
    let margin = radius + FeatheredMask.vectorTileSide(radius: mask.feather)
    let window = viewport.map {
      IntRect(x: $0.x + pad - margin, y: $0.y + pad - margin,
        width: $0.width + 2 * margin, height: $0.height + 2 * margin)
        .clipped(toWidth: rawWidth, height: rawHeight)
    }
    let source: FeatherSamplePlane
    let residentBytes: Int
    let hasSamples: Bool
    let rawSupport: [IntRect]?
    let integerRectangle = captured == nil ? VectorRasterizer.integerRectangle(mask.path) : nil
    globalRectangle = viewport == nil ? integerRectangle : nil
    if let rectangle = integerRectangle {
      let scope = window ?? IntRect(x: 0, y: 0, width: rawWidth, height: rawHeight)
      var local = IntRect(x: rectangle.x + pad - scope.x, y: rectangle.y + pad - scope.y,
        width: rectangle.width, height: rectangle.height).clipped(toWidth: scope.width, height: scope.height)
      local.x += scope.x
      local.y += scope.y
      source = FeatherSamplePlane(width: rawWidth, height: rawHeight, outside: outside, rectangle: local)
      residentBytes = 0
      transferredInputPixels = 0
      hasSamples = local.width > 0 && local.height > 0
      rawSupport = nil
      prefersUniformTiles = false
    } else {
      let pieces = try Self.preparePieces(contours, mask: mask, region: region, padding: pad,
        fill: fill, window: window, captured: captured)
      source = FeatherSamplePlane(width: rawWidth, height: rawHeight, outside: outside, pieces: pieces.samples)
      residentBytes = pieces.residentBytes
      transferredInputPixels = pieces.transferredPixels
      hasSamples = !pieces.samples.isEmpty
      rawSupport = pieces.rawSupport
      prefersUniformTiles = window == nil && pieces.solidTiles >= 256
    }
    plane = FeatheredMask(vectorPlane: source, radius: mask.feather, outside: outside,
      integerDepth: rgb8 ? .u8 : nil)
    maximumResidentBytes = residentBytes + plane.maximumResidentBytes
    if !hasSamples {
      support = []
    } else {
      let boundingSupport = contours.compactMap {
        let rect = IntRect(x: $0.x - pad - radius, y: $0.y - pad - radius,
          width: $0.width + 2 * radius, height: $0.height + 2 * radius)
          .clipped(toWidth: width, height: height)
        return rect.width > 0 && rect.height > 0 ? rect : nil
      }
      if let rawSupport, boundingSupport.count <= 32 {
        // Wide window sums can retain a tiny residual within their cache tile.
        // Admit the whole cache footprint, intersected with the original support.
        let margin = radius + (mask.feather > 100 ? FeatheredMask.vectorTileSide(radius: mask.feather) : 0)
        support = Self.refinedSupport(rawSupport, within: boundingSupport, padding: pad, margin: margin)
      } else {
        support = boundingSupport
      }
    }
  }

  func coverage(x: Double, y: Double) -> Float {
    if density == 0 { return 1 }
    return adjusted(plane.sampleInSource(x: x + Double(padding), y: y + Double(padding)),
      atPixelCenter: x - floor(x) == 0.5 && y - floor(y) == 0.5)
  }

  func constantCoverage(in region: IntRect) -> Float? {
    if density == 0 { return 1 }
    guard !isRegionLimited else { return nil }
    let padded = IntRect(x: region.x + padding, y: region.y + padding, width: region.width, height: region.height)
    return plane.constantVectorCoverage(in: padded).map { adjusted($0) }
  }

  func tileSignature(in region: IntRect) -> FeatheredMask.VectorTileSignature? {
    if let coverage = constantCoverage(in: region) { return .constant(coverage.bitPattern) }
    guard !isRegionLimited else { return nil }
    let padded = IntRect(x: region.x + padding, y: region.y + padding, width: region.width, height: region.height)
    return plane.vectorStripSignature(in: padded)
  }

  func rectangleIsUnit(width: Int, height: Int) throws -> Bool? {
    guard let rectangle = globalRectangle else { return nil }
    // Density is monotone over unit coverage, including when Float32 rounds
    // even the least possible coverage back to one.
    if adjusted(0) == 1 { return true }
    if adjustedOutside == 1 {
      let x = max(0, min(width - 1, rectangle.x + rectangle.width / 2))
      let y = max(0, min(height - 1, rectangle.y + rectangle.height / 2))
      if coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) != 1 { return false }
    } else {
      for y in [0, height - 1] {
        for x in [0, width - 1] {
          if coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) != 1 { return false }
        }
      }
    }
    return try plane.rectangleSamplesAreUnit(in: IntRect(x: padding, y: padding, width: width, height: height)) {
      adjusted($0)
    }
  }

  private func adjusted(_ raw: Float, atPixelCenter: Bool = true) -> Float {
    if roundsRGB8Density && atPixelCenter {
      return NormalLayerComposite.clippedMaskCoverage(raw, density: density, depth: .u8)
    }
    return density == 1 ? raw : 1 - density * (1 - raw)
  }

  private struct RawSupport {
    static let maximumRectangles = 4_096
    var rectangles: [IntRect] = []
    var remainingTiles = 65_536

    mutating func record(_ surface: Surface, at rect: IntRect, outside: Float) throws -> Bool {
      if surface.defaultPixel.r != outside {
        rectangles.append(rect)
        return rectangles.count <= Self.maximumRectangles
      }
      guard surface.tileCount <= remainingTiles else { return false }
      remainingTiles -= surface.tileCount
      let side = Surface.tileSide, columns = (surface.width + side - 1) / side
      let keys = surface.storedTileKeys.makeIterator()
      var next = keys.next()
      while let first = next {
        try Task.checkCancellation()
        let row = first / columns
        var end = first + 1
        next = keys.next()
        while let key = next, key == end, key / columns == row {
          end += 1
          next = keys.next()
        }
        let x = first % columns * side, y = row * side
        rectangles.append(IntRect(x: rect.x + x, y: rect.y + y,
          width: min(surface.width - x, (end - first) * side), height: min(side, surface.height - y)))
        if rectangles.count > Self.maximumRectangles { return false }
      }
      return true
    }
  }

  private static func refinedSupport(_ raw: [IntRect], within original: [IntRect],
    padding: Int, margin: Int
  ) -> [IntRect] {
    var result: [IntRect] = []
    for run in raw {
      for boundary in original {
        let x = max(boundary.x, run.x - padding - margin)
        let y = max(boundary.y, run.y - padding - margin)
        let endX = min(boundary.x + boundary.width, run.x + run.width - padding + margin)
        let endY = min(boundary.y + boundary.height, run.y + run.height - padding + margin)
        if endX > x && endY > y {
          result.append(IntRect(x: x, y: y, width: endX - x, height: endY - y))
          if result.count > RawSupport.maximumRectangles { return original }
        }
      }
    }
    return result
  }

  private static func contourBounds(_ path: CGPath, padding: Int, width: Int, height: Int) -> [IntRect] {
    var result: [IntRect] = []
    var contour = CGMutablePath()
    func append() {
      let bounds = contour.boundingBoxOfPath
      if bounds.isNull || bounds.isEmpty { return }
      let left = Int(floor(bounds.minX)) + padding - 1
      let top = Int(floor(bounds.minY)) + padding - 1
      let right = Int(ceil(bounds.maxX)) + padding + 1
      let bottom = Int(ceil(bounds.maxY)) + padding + 1
      let rect = IntRect(x: left, y: top, width: right - left, height: bottom - top)
        .clipped(toWidth: width, height: height)
      if rect.width > 0 && rect.height > 0 { result.append(rect) }
    }
    path.applyWithBlock { element in
      let points = element.pointee.points
      switch element.pointee.type {
      case .moveToPoint:
        append()
        contour = CGMutablePath()
        contour.move(to: points[0])
      case .addLineToPoint: contour.addLine(to: points[0])
      case .addQuadCurveToPoint: contour.addQuadCurve(to: points[1], control: points[0])
      case .addCurveToPoint: contour.addCurve(to: points[2], control1: points[0], control2: points[1])
      case .closeSubpath: contour.closeSubpath()
      @unknown default: break
      }
    }
    append()
    return result
  }

  private static func preparePieces(_ contours: [IntRect], mask: VectorMask,
    region: VectorPathGeometry.FilledRegion, padding: Int, fill: Pixel, window: IntRect?,
    captured: ImportedVectorMaskCoverage?
  ) throws -> (samples: [FeatherSamplePlane.Piece], residentBytes: Int, transferredPixels: Int,
    rawSupport: [IntRect]?, solidTiles: Int) {
    let block = FeatherSamplePlane.vectorPieceSide
    struct Cell: Hashable {
      let column: Int
      let row: Int
    }
    var cells: [Cell: IntRect] = [:]
    for rect in contours {
      let right = rect.x + rect.width, bottom = rect.y + rect.height
      for row in (rect.y / block)...((bottom - 1) / block) {
        try Task.checkCancellation()
        for column in (rect.x / block)...((right - 1) / block) {
          let left = max(rect.x, column * block), top = max(rect.y, row * block)
          let x1 = min(right, (column + 1) * block), y1 = min(bottom, (row + 1) * block)
          let key = Cell(column: column, row: row)
          if let previous = cells[key] {
            let x = min(left, previous.x), y = min(top, previous.y)
            cells[key] = IntRect(x: x, y: y, width: max(x1, previous.x + previous.width) - x,
              height: max(y1, previous.y + previous.height) - y)
          } else {
            cells[key] = IntRect(x: left, y: top, width: x1 - left, height: y1 - top)
          }
        }
      }
    }
    let rectangle = VectorRasterizer.axisAlignedRectangle(mask.path) != nil
    let outside: Float = region.inverted ? 1 : 0
    let constantCoverage = cells.count > 1 && !rectangle && fill.r == outside
      ? VectorPieceCoverage(region.path, blockSide: block) : nil
    var samples: [FeatherSamplePlane.Piece] = []
    var rawSupport = window == nil ? RawSupport() : nil
    var bytes = 0, transferredPixels = 0, solidTiles = 0
    for rect in cells.values.sorted(by: { ($0.y, $0.x) < ($1.y, $1.x) }) {
      try Task.checkCancellation()
      let entire = IntRect(x: 0, y: 0, width: rect.width, height: rect.height)
      let scope = window.map {
        IntRect(x: $0.x - rect.x, y: $0.y - rect.y, width: $0.width, height: $0.height)
          .clipped(toWidth: rect.width, height: rect.height)
      } ?? entire
      guard scope.width > 0, scope.height > 0 else { continue }
      let origin = PathPoint(Double(rect.x - padding), Double(rect.y - padding))
      // A viewport only needs the region containing its padded filter windows.
      // A distant edge in the same cell need not force a native draw there.
      let scopeBounds = CGRect(x: origin.x + Double(scope.x), y: origin.y + Double(scope.y),
        width: Double(scope.width), height: Double(scope.height))
      let inside = constantCoverage?.contains(scopeBounds)
      let scopeInDocument = IntRect(x: rect.x - padding + scope.x, y: rect.y - padding + scope.y,
        width: scope.width, height: scope.height)
      let overlap = captured?.overlap(with: scopeInDocument)
      let preservesSamples = (overlap?.width ?? 0) > 0 && (overlap?.height ?? 0) > 0
      if inside == false && !preservesSamples { continue }
      let sampleRect = inside != nil
        ? IntRect(x: rect.x + scope.x, y: rect.y + scope.y, width: scope.width, height: scope.height)
        : rect
      var surface = try Surface(width: sampleRect.width, height: sampleRect.height, fill: fill)
      var binaryTiles: FeatherBinaryTiles?
      if inside == true || (mask.path.components.first?.operation != .subtract &&
        VectorRasterizer.coversCanvasRectangle(mask.path, width: rect.width, height: rect.height, origin: origin)
      ) {
        let value = 1 - fill.r
        surface = try Surface(width: sampleRect.width, height: sampleRect.height, fill: Pixel(value, value, value))
      } else if inside == false {
        // The generated surface is already filled with the outside value.
      } else if rect.width * rect.height > 1_048_576 {
        surface = try VectorRasterizer.pagedCoverage(region, template: surface, origin: origin,
          window: scope == entire ? nil : scope, clipRectangle: rectangle, compactTransfer: window == nil,
          binaryTiles: window == nil ? { binaryTiles = $0 } : nil)
        transferredPixels += scope.width * scope.height
      } else {
        let raw = try VectorRasterizer.coverageBytes(region, width: rect.width, height: rect.height,
          origin: origin)
        if window == nil && fill.r == outside {
          binaryTiles = try VectorRasterizer.binaryCoverageTiles(raw, width: rect.width, height: rect.height)
        }
        for y in 0..<rect.height {
          try Task.checkCancellation()
          for x in 0..<rect.width {
            let value = Float(raw[y * rect.width + x]) / 255
            if value != fill.r { surface.setPixel(x: x, y: y, Pixel(value, value, value)) }
          }
        }
        transferredPixels += rect.width * rect.height
      }
      if preservesSamples, let captured {
        surface = try captured.overlay(on: surface, atX: sampleRect.x - padding, y: sampleRect.y - padding)
        binaryTiles = nil
      }
      if surface.tileCount != 0 || surface.defaultPixel.r != fill.r {
        samples.append(.init(x: sampleRect.x, y: sampleRect.y, samples: surface, binaryTiles: binaryTiles))
        bytes += surface.allocatedBytes
        if let binaryTiles {
          solidTiles += binaryTiles.tiles(with: 1 - outside)
          bytes += binaryTiles.residentBytes
        } else if surface.tileCount == 0 {
          solidTiles += (surface.width / Surface.tileSide) * (surface.height / Surface.tileSide)
        }
        if try rawSupport?.record(surface, at: sampleRect, outside: fill.r) == false { rawSupport = nil }
      }
    }
    return (samples, bytes, transferredPixels, rawSupport?.rectangles, solidTiles)
  }
}

/// Conservative Bézier control-point bounds for identifying rectangular areas of constant
/// coverage. Only a region separated from the resolved path can use a constant.
struct VectorPieceCoverage {
  private static let maxBoxes = 8_192
  // Leave a margin around the geometric outline for native antialiasing.
  private static let guardPixels = 8.0
  private let path: CGPath
  private let outlineBoxes: [CGRect]

  init?(_ path: CGPath, blockSide: Int) {
    var outline = Outline(maximumSpan: Double(blockSide))
    path.applyWithBlock { element in outline.append(element.pointee) }
    outline.close()
    guard outline.usable else { return nil }
    self.path = path
    outlineBoxes = outline.boxes
  }

  /// The resolved path uses the same winding rule as CGContext.fillPath.
  /// A piece near any segment still uses the original antialiased draw.
  func contains(_ area: CGRect) -> Bool? {
    guard !outlineBoxes.contains(where: { $0.intersects(area) }) else { return nil }
    return path.contains(CGPoint(x: area.midX, y: area.midY), using: .winding)
  }

  private struct Outline {
    let maximumSpan: Double
    var boxes: [CGRect] = []
    var usable = true
    private var start: CGPoint?
    private var current: CGPoint?

    init(maximumSpan: Double) {
      self.maximumSpan = maximumSpan
    }

    mutating func append(_ element: CGPathElement) {
      guard usable else { return }
      let p = element.points
      switch element.type {
      case .moveToPoint:
        close()
        start = p[0]
        current = p[0]
      case .addLineToPoint:
        guard let current else { usable = false; return }
        add(current, current, p[0], p[0])
        self.current = p[0]
      case .addQuadCurveToPoint:
        guard let current else { usable = false; return }
        add(current, point(toward: p[0], from: current), point(toward: p[0], from: p[1]), p[1])
        self.current = p[1]
      case .addCurveToPoint:
        guard let current else { usable = false; return }
        add(current, p[0], p[1], p[2])
        self.current = p[2]
      case .closeSubpath:
        close()
      @unknown default:
        usable = false
      }
    }

    mutating func close() {
      if let current, let start, current != start { add(current, current, start, start) }
      current = start
    }

    private func point(toward control: CGPoint, from end: CGPoint) -> CGPoint {
      CGPoint(x: (end.x + 2 * control.x) / 3, y: (end.y + 2 * control.y) / 3)
    }

    private func midpoint(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
      CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }

    // Split long segments before bounding their control-point hulls.
    private mutating func add(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint, depth: Int = 0) {
      guard usable && boxes.count < VectorPieceCoverage.maxBoxes else { usable = false; return }
      let x = min(a.x, b.x, c.x, d.x), right = max(a.x, b.x, c.x, d.x)
      let y = min(a.y, b.y, c.y, d.y), bottom = max(a.y, b.y, c.y, d.y)
      guard x.isFinite, right.isFinite, y.isFinite, bottom.isFinite else { usable = false; return }
      let width = right - x, height = bottom - y
      if depth == 12 || max(width, height) <= maximumSpan {
        let margin = VectorPieceCoverage.guardPixels
        boxes.append(CGRect(x: x - margin, y: y - margin, width: width + 2 * margin, height: height + 2 * margin))
        return
      }
      let ab = midpoint(a, b), bc = midpoint(b, c), cd = midpoint(c, d)
      let abc = midpoint(ab, bc), bcd = midpoint(bc, cd), center = midpoint(abc, bcd)
      add(a, ab, abc, center, depth: depth + 1)
      add(center, bcd, cd, d, depth: depth + 1)
    }
  }
}
