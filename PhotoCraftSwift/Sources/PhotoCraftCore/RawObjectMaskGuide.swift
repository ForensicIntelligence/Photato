import Foundation

/// A point path or a quadrilateral in the RAW frame before crop and geometry.
public struct RawObjectMaskGuide: Codable, Equatable, Sendable {
  public enum Kind: String, CaseIterable, Codable, Sendable { case brush, rectangle }

  public static let maximumPoints = 4096
  public let kind: Kind
  public let points: [PathPoint]
  /// The size of a Brush cue, expressed as a fraction of RAW frame width.
  public let radius: Double?

  public init(kind: Kind, points: [PathPoint], radius: Double? = nil) throws {
    guard !points.isEmpty, points.count <= Self.maximumPoints,
      points.allSatisfy({ (-2...3).contains($0.x) && (-2...3).contains($0.y) }) else {
      throw CraftError.invalid("The object guide falls outside the supported RAW frame.")
    }
    switch kind {
    case .brush:
      guard let radius, radius.isFinite, radius > 0, radius <= 4 else {
        throw CraftError.invalid("The Objects brush requires a valid radius.")
      }
    case .rectangle:
      guard radius == nil, points.count == 4, Self.isConvex(points) else {
        throw CraftError.invalid("Draw a rectangle with four distinct corners.")
      }
    }
    self.kind = kind
    self.points = points
    self.radius = radius
  }

  private static func isConvex(_ points: [PathPoint]) -> Bool {
    let cross = points.indices.map { i in
      let a = points[i], b = points[(i + 1) % 4], c = points[(i + 2) % 4]
      return (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
    }
    return cross.allSatisfy { $0 > 1e-12 } || cross.allSatisfy { $0 < -1e-12 }
  }

  package func transformed(_ transform: Transform2D, widthScale: Double) throws -> Self {
    try Self(kind: kind, points: points.map { $0.transformed(transform) }, radius: radius.map { $0 * widthScale })
  }

  private enum CodingKeys: String, CodingKey { case kind, points, radius }

  public init(from decoder: Decoder) throws {
    let fields = try decoder.container(keyedBy: CodingKeys.self)
    try self.init(kind: fields.decode(Kind.self, forKey: .kind),
      points: fields.decode([PathPoint].self, forKey: .points),
      radius: fields.decodeIfPresent(Double.self, forKey: .radius))
  }
}
