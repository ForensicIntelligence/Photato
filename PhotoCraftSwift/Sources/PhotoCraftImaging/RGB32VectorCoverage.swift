import CoreGraphics
import PhotoCraftCore

/// Regenerates Float32 coverage from the editable path using the sample grid
/// measured in Photoshop's saved vector masks.
struct RGB32VectorCoverage {
  private struct Edge {
    let first: CGPoint
    let last: CGPoint

    func crossing(at y: Double) -> Double {
      first.x + (y - first.y) * ((last.x - first.x) / (last.y - first.y))
    }
  }

  private static let horizontalSamples = 17
  private static let verticalSamples = 15
  private static let horizontalPhase = 0.49
  private static let verticalPhase = 0.47
  private static let byteToFloat = Float(1) / 255
  private let edges: [Edge]
  private let bounds: CGRect
  private let isRectangle: Bool
  private let outside: Float

  init(region: VectorPathGeometry.FilledRegion, outside: Float) {
    bounds = region.path.boundingBoxOfPath
    isRectangle = region.path.isRect(nil)
    self.outside = outside
    var edges: [Edge] = []
    var first: CGPoint?
    var previous: CGPoint?
    func connect(_ point: CGPoint) {
      if let previous, previous.y != point.y {
        let ascending = previous.y < point.y
        edges.append(Edge(first: ascending ? previous : point, last: ascending ? point : previous))
      }
      previous = point
    }
    func close() {
      if let first { connect(first) }
      first = nil
      previous = nil
    }
    region.path.flattened(threshold: 1.0 / 1024).applyWithBlock { pointer in
      let element = pointer.pointee
      switch element.type {
      case .moveToPoint:
        close()
        first = element.points[0]
        previous = first
      case .addLineToPoint:
        connect(element.points[0])
      case .closeSubpath:
        close()
      default:
        break
      }
    }
    close()
    self.edges = edges.sorted { $0.first.y < $1.first.y }
  }

  /// Prove coverage for a uniform vector or disprove opacity from a whole
  /// corner pixel outside the geometry. Neither test needs the coverage map.
  func unitCoverageInCanvas(width: Int, height: Int, density: Float) -> Bool? {
    func adjusted(_ value: Float) -> Float { MaskSampler.rgb32MaskDensity(value, density: density) }
    if adjusted(0) == 1 { return true }
    let canvas = CGRect(x: 0, y: 0, width: width, height: height)
    if edges.isEmpty || !bounds.intersects(canvas) { return adjusted(outside) == 1 }
    if isRectangle && bounds.contains(canvas) { return adjusted(1 - outside) == 1 }
    if outside == 0 {
      for y in [0, height - 1] {
        for x in [0, width - 1] where !bounds.intersects(CGRect(x: x, y: y, width: 1, height: 1)) {
          return false
        }
      }
    }
    return nil
  }

  /// Use a tile-row stripe so covering a viewport allocates only the affected
  /// strip and output tiles. The rest of the document is an implicit value.
  func surface(width: Int, height: Int, origin: PathPoint = .init(0, 0),
    window: IntRect? = nil) throws -> Surface
  {
    let fill = Pixel(outside, outside, outside)
    let template = try Surface(width: width, height: height, depth: .f32, fill: fill)
    guard !edges.isEmpty else { return template }
    if isRectangle && bounds.contains(CGRect(x: origin.x, y: origin.y, width: Double(width), height: Double(height))) {
      let value = 1 - outside
      return try Surface(width: width, height: height, depth: .f32, fill: Pixel(value, value, value))
    }
    let footprint = IntRect(
      x: Int(floor(bounds.minX - origin.x)), y: Int(floor(bounds.minY - origin.y)),
      width: Int(ceil(bounds.maxX - origin.x) - floor(bounds.minX - origin.x)),
      height: Int(ceil(bounds.maxY - origin.y) - floor(bounds.minY - origin.y))
    ).clipped(toWidth: width, height: height)
    let requested = window?.clipped(toWidth: width, height: height)
      ?? IntRect(x: 0, y: 0, width: width, height: height)
    let left = max(footprint.x, requested.x)
    let top = max(footprint.y, requested.y)
    let right = min(footprint.x + footprint.width, requested.x + requested.width)
    let bottom = min(footprint.y + footprint.height, requested.y + requested.height)
    guard left < right, top < bottom else { return template }

    let side = Surface.tileSide
    let startX = left / side * side
    let builder = try Surface.PagedBuilder(template: template)
    var solid: [Int: Surface.PagedBuilder.PreparedTile] = [:]
    var active: [Edge] = []
    var crossings: [Double] = []
    var nextEdge = 0
    let stripeWidth = right - startX
    var difference = [Int16](repeating: 0, count: stripeWidth + 1)
    var stripe = [UInt8](repeating: 0, count: stripeWidth * side)

    for tileY in stride(from: top / side * side, to: bottom, by: side) {
      try Task.checkCancellation()
      let h = min(side, height - tileY)
      for row in 0..<h {
        let y = tileY + row
        let base = row * stripeWidth
        guard y >= top, y < bottom else {
          stripe.replaceSubrange(base..<(base + stripeWidth), with: repeatElement(0, count: stripeWidth))
          continue
        }
        difference.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        for phase in 0..<Self.verticalSamples {
          let scan = origin.y + Double(y) + (Double(phase) + Self.verticalPhase) / Double(Self.verticalSamples)
          while nextEdge < edges.count && edges[nextEdge].first.y <= scan {
            let edge = edges[nextEdge]
            if edge.last.y > scan { active.append(edge) }
            nextEdge += 1
          }
          active.removeAll { $0.last.y <= scan }
          crossings.removeAll(keepingCapacity: true)
          for edge in active { crossings.append(edge.crossing(at: scan)) }
          crossings.sort()
          for i in stride(from: 0, to: crossings.count - crossings.count % 2, by: 2) {
            Self.addSpan(crossings[i] - origin.x - Double(startX),
              crossings[i + 1] - origin.x - Double(startX), to: &difference, left: left - startX)
          }
        }
        var total: Int16 = 0
        for x in 0..<stripeWidth {
          total += difference[x]
          stripe[base + x] = UInt8(clamping: total)
        }
      }

      for tileX in stride(from: startX, to: right, by: side) {
        let w = min(side, width - tileX)
        let offset = tileX - startX
        // Treat the part of an edge tile outside the clipped stripe as zero.
        let wInStripe = min(w, stripeWidth - offset)
        let first = stripe[offset]
        let uniform = (first == 0 || first == 255) && (first == 0 || wInStripe == w)
          && (0..<h).allSatisfy { row in
            let start = row * stripeWidth + offset
            return stripe[start..<(start + wInStripe)].allSatisfy { $0 == first }
          }
        if uniform {
          if first == 0 { continue }
          let key = w * (side + 1) + h
          let tile: Surface.PagedBuilder.PreparedTile
          if let existing = solid[key] {
            tile = existing
          } else {
            let value = 1 - outside
            tile = try builder.prepareTile(Surface(width: w, height: h, depth: .f32, fill: Pixel(value, value, value)))
            solid[key] = tile
          }
          try builder.append(tile, row: tileY / side, columns: (tileX / side)..<(tileX / side + 1))
          continue
        }

        var patch = try Surface(width: w, height: h, depth: .f32, fill: fill)
        for row in 0..<h {
          for x in 0..<wInStripe {
            let n = stripe[row * stripeWidth + offset + x]
            if n != 0 {
              let value = Float(outside == 0 ? n : 255 - n) * Self.byteToFloat
              patch.setPixel(x: x, y: row, Pixel(value, value, value))
            }
          }
        }
        try builder.append(patch, atX: tileX, atY: tileY)
      }
    }
    return try builder.finish()
  }

  private static func addSpan(_ leftEdge: Double, _ rightEdge: Double, to difference: inout [Int16], left: Int) {
    let width = difference.count - 1
    let count = horizontalSamples
    let first = max(left * count, min(width * count, Int(ceil(Double(count) * leftEdge - horizontalPhase))))
    let end = max(left * count, min(width * count, Int(ceil(Double(count) * rightEdge - horizontalPhase))))
    guard first < end else { return }
    let leftPixel = first / count
    let rightPixel = (end - 1) / count
    if leftPixel == rightPixel {
      let amount = Int16(end - first)
      difference[leftPixel] += amount
      difference[leftPixel + 1] -= amount
    } else {
      difference[leftPixel] += Int16(count - first % count)
      difference[leftPixel + 1] += Int16(first % count)
      difference[rightPixel] -= Int16(count - ((end - 1) % count + 1))
      difference[rightPixel + 1] -= Int16((end - 1) % count + 1)
    }
  }
}
