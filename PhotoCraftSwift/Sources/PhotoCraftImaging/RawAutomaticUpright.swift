import Foundation
import PhotoCraftCore

/// Detects long near-axis edges in a bounded sensor overview. The selected
/// families use the same normalized projective coordinates as manual guides.
enum RawAutomaticUprightSolver {
  private static let overviewSide = 448
  private static let angleLimit = 34
  private static let angleCount = 2 * angleLimit + 1

  private struct Edge {
    let x: Double
    let y: Double
    let angle: Int
    let strength: Double
  }

  private struct Line {
    let guide: RawUprightGuide
    let angle: Double
    let offset: Double
    let score: Double
  }

  static func projection(_ mode: RawAutomaticUpright.Mode, source: Surface) throws -> ProjectiveTransform {
    guard min(source.width, source.height) >= 16 else { return .identity }
    let scale = min(1.0, Double(overviewSide) / Double(max(source.width, source.height)))
    let width = max(3, Int((Double(source.width) * scale).rounded()))
    let height = max(3, Int((Double(source.height) * scale).rounded()))
    let (horizontal, vertical) = try edges(source, width: width, height: height)
    let across = try dominant(horizontal, axis: .horizontal, width: width, height: height)
    let down = try dominant(vertical, axis: .vertical, width: width, height: height)
    let level = try levelTransform(across.first?.angle ?? down.first?.angle, width: source.width, height: source.height)
    guard mode != .level else { return level }
    let verticalGuides = pair(down, separation: Double(width) * 0.14)
    let horizontalGuides = pair(across, separation: Double(height) * 0.14)
    let verticalCorrection = project(verticalGuides + Array(horizontalGuides.prefix(1)), source: source)
    if mode == .vertical { return verticalCorrection ?? level }
    let fullCorrection = project(verticalGuides + horizontalGuides, source: source)
    if mode == .full { return fullCorrection ?? verticalCorrection ?? level }
    if let fullCorrection, displacement(fullCorrection) < 0.27 { return fullCorrection }
    if let verticalCorrection, displacement(verticalCorrection) < 0.30 { return verticalCorrection }
    return level
  }

  private static func edges(_ source: Surface, width: Int, height: Int) throws -> ([Edge], [Edge]) {
    var values = [Double](repeating: -1, count: width * height)
    for y in 0..<height {
      try Task.checkCancellation()
      let sourceY = (2 * y + 1) * source.height / (2 * height)
      for x in 0..<width {
        let sourceX = (2 * x + 1) * source.width / (2 * width)
        let pixel = source.linearPixel(x: sourceX, y: sourceY)
        guard pixel.a > 0.9 else { continue }
        let light = Double(max(0, pixel.r * 0.2126 + pixel.g * 0.7152 + pixel.b * 0.0722))
        values[y * width + x] = light / (0.5 + light)
      }
    }
    var horizontal: [Edge] = [], vertical: [Edge] = []
    for y in 1..<(height - 1) {
      try Task.checkCancellation()
      for x in 1..<(width - 1) {
        let id = y * width + x
        let a = values[id-width-1], b = values[id-width], c = values[id-width+1]
        let d = values[id-1], f = values[id+1]
        let g = values[id+width-1], h = values[id+width], i = values[id+width+1]
        guard min(a, b, c, d, f, g, h, i) >= 0 else { continue }
        let gx = (c + 2*f + i) - (a + 2*d + g)
        let gy = (g + 2*h + i) - (a + 2*b + c)
        let strength = hypot(gx, gy) / 4
        guard strength > 0.018 else { continue }
        let degrees = atan2(gx, -gy) * 180 / .pi
        let angle = degrees - 180 * (degrees / 180).rounded()
        let horizontalAxis = abs(angle) <= 45
        let offset = horizontalAxis ? angle : angle - (angle >= 0 ? 90 : -90)
        guard abs(offset) <= Double(angleLimit) else { continue }
        let edge = Edge(x: Double(x) + 0.5 - Double(width) / 2,
          y: Double(y) + 0.5 - Double(height) / 2, angle: Int(offset.rounded()),
          strength: min(0.18, strength))
        if horizontalAxis { horizontal.append(edge) } else { vertical.append(edge) }
      }
    }
    return (horizontal, vertical)
  }

  private static func dominant(_ edges: [Edge], axis: RawUprightGuide.Axis, width: Int, height: Int) throws -> [Line] {
    guard edges.count >= 12 else { return [] }
    let base: Double = axis == .horizontal ? 0 : 90
    let angles = (-angleLimit...angleLimit).map { (base + Double($0)) * .pi / 180 }
    let directions = angles.map { (cos($0), sin($0)) }
    let radius = Int(hypot(Double(width), Double(height)) / 2) + 3
    let bins = 2 * radius + 1
    var votes = [Double](repeating: 0, count: angleCount * bins)
    for (index, edge) in edges.enumerated() {
      if index.isMultiple(of: 4096) { try Task.checkCancellation() }
      for offset in max(-angleLimit, edge.angle - 9)...min(angleLimit, edge.angle + 9) {
        let angle = offset + angleLimit
        let (cosine, sine) = directions[angle]
        let bin = Int((-edge.x * sine + edge.y * cosine).rounded()) + radius
        votes[angle * bins + bin] += edge.strength
      }
    }
    let peaks = votes.indices.filter { index in
      let bin = index % bins
      return bin > 0 && bin < bins-1 && votes[index] >= 1.1
        && votes[index] >= votes[index-1] && votes[index] >= votes[index+1]
    }.sorted { lhs, rhs in
      if votes[lhs] == votes[rhs] { return lhs < rhs }
      return votes[lhs] > votes[rhs]
    }
    var accepted: [Line] = []
    for index in peaks.prefix(96) {
      try Task.checkCancellation()
      let angle = index / bins
      let offset = Double(index % bins - radius)
      let degrees = Double(angle - angleLimit)
      guard !accepted.contains(where: { abs($0.angle-degrees) <= 4 && abs($0.offset-offset) <= 7 }) else { continue }
      let (cosine, sine) = directions[angle]
      var lower = Double.infinity, upper = -Double.infinity
      var covered = Set<Int>()
      for edge in edges where abs(edge.angle + angleLimit - angle) <= 11 {
        let distance = -edge.x * sine + edge.y * cosine
        guard abs(distance - offset) <= 1.4 else { continue }
        let position = edge.x * cosine + edge.y * sine
        lower = min(lower, position); upper = max(upper, position)
        covered.insert(Int(floor(position / 5)))
      }
      let longest = axis == .horizontal ? width : height
      guard upper - lower >= Double(longest) * 0.18,
        Double(5 * covered.count) >= (upper - lower) * 0.50 else { continue }
      func point(_ position: Double) -> PathPoint {
        let x = (position * cosine - offset * sine) / Double(width) + 0.5
        let y = (position * sine + offset * cosine) / Double(height) + 0.5
        return PathPoint(min(1, max(0, x)), min(1, max(0, y)))
      }
      let guide = RawUprightGuide(axis: axis, start: point(lower), end: point(upper))
      accepted.append(Line(guide: guide, angle: degrees, offset: offset, score: votes[index]))
      if accepted.count == 10 { break }
    }
    return accepted
  }

  private static func pair(_ lines: [Line], separation: Double) -> [RawUprightGuide] {
    guard let first = lines.first else { return [] }
    let second = lines.dropFirst().filter { abs($0.offset - first.offset) >= separation }.max {
      let a = $0.score * abs($0.offset - first.offset)
      let b = $1.score * abs($1.offset - first.offset)
      return a < b
    }
    return [first.guide] + [second?.guide].compactMap { $0 }
  }

  private static func levelTransform(_ angle: Double?, width: Int, height: Int) throws -> ProjectiveTransform {
    guard let angle, angle != 0 else { return .identity }
    let longest = Double(max(width,height))
    let frame = Transform2D.scale(Double(width)/longest, Double(height)/longest) * .translation(-0.5, -0.5)
    return ProjectiveTransform(try frame.inverted() * .rotation(-angle) * frame)
  }

  private static func project(_ lines: [RawUprightGuide], source: Surface) -> ProjectiveTransform? {
    guard lines.count >= 2, let transform = try? RawUprightProjection.normalized(.init(guides: lines),
      width: source.width, height: source.height), displacement(transform) < 0.65 else { return nil }
    return transform
  }

  private static func displacement(_ transform: ProjectiveTransform) -> Double {
    var limit = 0.0
    for point in [PathPoint(0,0), .init(1,0), .init(0,1), .init(1,1)] {
      guard let mapped = try? transform.point(point.x, point.y) else { return .infinity }
      limit = max(limit, hypot(mapped.x-point.x, mapped.y-point.y))
    }
    return limit
  }
}
