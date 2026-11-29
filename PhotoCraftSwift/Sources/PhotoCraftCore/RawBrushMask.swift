import Foundation
import simd

/// Ordered brush strokes in the RAW sensor coordinate system. Erasing paints toward zero.
public struct RawBrushMask: Codable, Equatable, Sendable {
  public struct Dab: Codable, Equatable, Sendable {
    public let point: PathPoint
    public let samplesColor: Bool

    public init(point: PathPoint, samplesColor: Bool = false) {
      self.point = point
      self.samplesColor = samplesColor
    }
  }

  public struct Stroke: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var enabled: Bool
    /// Outer radius as a fraction of the sensor width, regardless of the display zoom.
    public let radius: Double
    public let centerWeight: Double
    public let flow: Double
    public let density: Double
    public let dabs: [Dab]

    public init(id: UUID = UUID(), enabled: Bool = true, radius: Double,
      centerWeight: Double, flow: Double, density: Double, dabs: [Dab]) throws {
      guard (0.000_001...Double(Surface.maxDimension)).contains(radius),
        [centerWeight, flow, density].allSatisfy({ (0...1).contains($0) }),
        (1...RawBrushMask.maximumDabsPerStroke).contains(dabs.count),
        dabs.allSatisfy({ (-2...3).contains($0.point.x) && (-2...3).contains($0.point.y) }) else {
        throw CraftError.invalid("The RAW brush stroke has invalid settings or dab positions.")
      }
      self.id = id
      self.enabled = enabled
      self.radius = radius
      self.centerWeight = centerWeight
      self.flow = flow
      self.density = density
      self.dabs = dabs
    }

    private enum CodingKeys: String, CodingKey {
      case id, enabled, radius, centerWeight, flow, density, dabs
    }

    public init(from decoder: any Decoder) throws {
      let values = try decoder.container(keyedBy: CodingKeys.self)
      try self.init(id: values.decode(UUID.self, forKey: .id),
        enabled: values.decode(Bool.self, forKey: .enabled),
        radius: values.decode(Double.self, forKey: .radius),
        centerWeight: values.decode(Double.self, forKey: .centerWeight),
        flow: values.decode(Double.self, forKey: .flow),
        density: values.decode(Double.self, forKey: .density),
        dabs: values.decode([Dab].self, forKey: .dabs))
    }
  }

  public static let maximumStrokes = 512
  public static let maximumDabsPerStroke = 16_384
  public static let maximumDabs = 65_536
  public let strokes: [Stroke]

  public init(strokes: [Stroke]) throws {
    guard (1...Self.maximumStrokes).contains(strokes.count),
      Set(strokes.map(\.id)).count == strokes.count,
      strokes.reduce(0, { $0 + $1.dabs.count }) <= Self.maximumDabs else {
      throw CraftError.invalid("The RAW brush has too many strokes or duplicate stroke identifiers.")
    }
    self.strokes = strokes
  }

  private enum CodingKeys: String, CodingKey { case strokes }

  public init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    try self.init(strokes: values.decode([Stroke].self, forKey: .strokes))
  }

  package var requiresColorSamples: Bool {
    strokes.contains { $0.enabled && $0.flow > 0 && $0.dabs.contains(where: \.samplesColor) }
  }

  package func transformed(_ transform: Transform2D, radiusScale: Double) throws -> Self {
    let transformed = try strokes.map { stroke in
      try Stroke(id: stroke.id, enabled: stroke.enabled, radius: stroke.radius * radiusScale,
        centerWeight: stroke.centerWeight, flow: stroke.flow, density: stroke.density,
        dabs: stroke.dabs.map { Dab(point: $0.point.transformed(transform), samplesColor: $0.samplesColor) })
    }
    return try Self(strokes: transformed)
  }
}

/// Prepares square-pixel dab geometry once. Each dab contributes to at most nine
/// tiles, in stroke order, so coverage does not scan the whole path at each pixel.
package struct RawBrushCoverage {
  private struct Tile: Hashable {
    let x: Int
    let y: Int
  }

  private struct SampledDab {
    let x: Double
    let y: Double
    let color: SIMD3<Float>?
  }

  private struct PreparedStroke {
    let radius: Double
    let density: Float
    let profile: [Float]
    let tiles: [Tile: [SampledDab]]

    init(_ stroke: RawBrushMask.Stroke, size: CGSize, sampleColor: (PathPoint) -> SIMD3<Float>?) {
      radius = stroke.radius * size.width
      density = Float(stroke.density)
      let flow = Float(stroke.flow / (8 - 7 * stroke.flow))
      profile = Self.profile(centerWeight: Float(stroke.centerWeight)).map { $0 * flow }
      var tiles: [Tile: [SampledDab]] = [:]
      for dab in stroke.dabs {
        let x = dab.point.x * size.width / radius
        let y = dab.point.y * size.height / radius
        let point = PathPoint(min(max(dab.point.x, 0), 1), min(max(dab.point.y, 0), 1))
        let color = dab.samplesColor ? sampleColor(point) : nil
        let sample = SampledDab(x: x, y: y, color: color)
        for row in Int(floor(y - 1))...Int(floor(y + 1)) {
          for column in Int(floor(x - 1))...Int(floor(x + 1)) {
            tiles[Tile(x: column, y: row), default: []].append(sample)
          }
        }
      }
      self.tiles = tiles
    }

    func apply(to previous: Float, x: Double, y: Double, color: SIMD3<Float>?) -> Float {
      let u = x / radius, v = y / radius
      let tile = Tile(x: Int(floor(u)), y: Int(floor(v)))
      guard let dabs = tiles[tile] else { return previous }
      var coverage = previous
      for dab in dabs {
        let dx = dab.x - u, dy = dab.y - v
        let distanceSquared = dx * dx + dy * dy
        guard distanceSquared < 1 else { continue }
        let sample = sqrt(distanceSquared) * Double(Self.profileSteps)
        let index = min(Self.profileSteps - 1, Int(sample))
        let fraction = Float(sample - Double(index))
        var opacity = profile[index] + (profile[index + 1] - profile[index]) * fraction
        if let reference = dab.color, let color {
          // Fit to four independently sampled brush dabs in the exposure-neutral source.
          let difference = (color - reference) * SIMD3<Float>(6.80, 12.33, 3.89)
          let colorDistanceSquared = simd_length_squared(difference)
          opacity *= expf(-colorDistanceSquared * colorDistanceSquared)
        }
        coverage += (density - coverage) * opacity
        if coverage == density { break }
      }
      return coverage
    }

    private static let profileSteps = 100

    private static func profile(centerWeight: Float) -> [Float] {
      // Normalized 16-bit measurements of an isolated dab on a neutral DNG.
      // Blend between sampled feather settings while retaining exact compact support.
      let soft: [Float] = [1, 0.918, 0.707, 0.464, 0.254, 0.126, 0.064, 0.035, 0.015, 0.003, 0]
      let medium: [Float] = [1, 0.963, 0.861, 0.719, 0.555, 0.399, 0.263, 0.160, 0.090, 0.031, 0]
      let hard: [Float] = [1, 1, 1, 1, 1, 1, 1, 0.997]
      // The hard edge changes rapidly after 78% of the measured radius.
      let hardEdge: [Float] = [0.97918, 0.97307, 0.96670, 0.95986, 0.94768, 0.93679,
        0.91818, 0.90390, 0.88167, 0.85232, 0.81829, 0.77439, 0.73914, 0.67897,
        0.61833, 0.53733, 0.45502, 0.36894, 0.27693, 0.15127, 0.04925, 0, 0]
      let midpoint: Float = 0.16214
      let fraction = centerWeight <= midpoint ? centerWeight / midpoint : (centerWeight - midpoint) / (1 - midpoint)
      func coarse(_ values: [Float], at index: Int) -> Float {
        let interval = min(9, index / 10)
        let t = Float(index - interval * 10) / 10
        return values[interval] + (values[interval + 1] - values[interval]) * t
      }
      return (0...profileSteps).map { index in
        let mediumValue = coarse(medium, at: index)
        let lower = centerWeight <= midpoint ? coarse(soft, at: index) : mediumValue
        let hardValue: Float
        if index >= 78 { hardValue = hardEdge[index - 78] }
        else if index >= 70 {
          hardValue = hard[7] + (hardEdge[0] - hard[7]) * Float(index - 70) / 8
        } else { hardValue = coarse(hard, at: index) }
        let upper = centerWeight <= midpoint ? mediumValue : hardValue
        return lower + (upper - lower) * fraction
      }
    }
  }

  private let size: CGSize
  private let strokes: [PreparedStroke]

  package init(_ brush: RawBrushMask, size: CGSize, colors: RawColorSamplePlane? = nil) {
    self.size = size
    strokes = brush.strokes.filter { $0.enabled && $0.flow > 0 }.map {
      PreparedStroke($0, size: size) { colors?.sample(at: $0) }
    }
  }

  package init(stroke: RawBrushMask.Stroke, size: CGSize, sampleColor: (PathPoint) -> SIMD3<Float>?) {
    self.size = size
    strokes = [PreparedStroke(stroke, size: size, sampleColor: sampleColor)]
  }

  package func coverage(at point: PathPoint, color: SIMD3<Float>? = nil) -> Float {
    let x = point.x * size.width, y = point.y * size.height
    return strokes.reduce(0) { current, stroke in stroke.apply(to: current, x: x, y: y, color: color) }
  }
}
