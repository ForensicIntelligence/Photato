import Foundation

public struct RawUprightGuide: Codable, Equatable, Sendable {
  public enum Axis: String, CaseIterable, Codable, Sendable {
    case horizontal, vertical
  }

  public var axis: Axis
  public var start: PathPoint
  public var end: PathPoint

  public init(axis: Axis, start: PathPoint, end: PathPoint) {
    self.axis = axis
    self.start = start
    self.end = end
  }
}

/// Guide endpoints use normalized, top-left coordinates in the original photo.
/// A saved normalized projection can be retained when opening an existing XMP.
public struct RawGuidedUpright: Codable, Equatable, Sendable {
  public var guides: [RawUprightGuide]
  public var projection: ProjectiveTransform?

  public init(guides: [RawUprightGuide], projection: ProjectiveTransform? = nil) {
    self.guides = guides
    self.projection = projection
  }

  package static let maximumGuides = 4

  package func validate() throws {
    guard (1...Self.maximumGuides).contains(guides.count),
      RawUprightGuide.Axis.allCases.allSatisfy({ axis in guides.count(where: { $0.axis == axis }) <= 2 }) else {
      throw CraftError.invalid("Use up to two horizontal and two vertical Guides.")
    }
    for guide in guides {
      guard [guide.start.x, guide.start.y, guide.end.x, guide.end.y].allSatisfy({ (0...1).contains($0) }),
        hypot(guide.start.x - guide.end.x, guide.start.y - guide.end.y) >= 0.005 else {
        throw CraftError.invalid("Draw each guide between two distinct points inside the photo.")
      }
    }
    if let projection {
      guard guides.count >= 2 else { throw CraftError.invalid("A saved Upright correction requires two guides.") }
      _ = try projection.bounds(width: 1, height: 1)
    }
  }

  /// Transfer the editable guides and their saved projection to the same
  /// coordinate system. The projection uses the same homogeneous scale at
  /// the frame center before and after the orientation change.
  package func reoriented(by mapping: Transform2D) throws -> Self {
    guard mapping != .identity else { return self }
    let resultGuides = guides.map { guide in
      let axis: RawUprightGuide.Axis = mapping.a != 0
        ? guide.axis : (guide.axis == .horizontal ? .vertical : .horizontal)
      return RawUprightGuide(axis: axis, start: guide.start.transformed(mapping),
        end: guide.end.transformed(mapping))
    }
    let resultProjection = try projection.map { projection in
      let transformed = try projection.preceded(by: mapping.inverted()).followed(by: mapping)
      func centerWeight(_ matrix: ProjectiveTransform) -> Double {
        (matrix.values[6] + matrix.values[7]) / 2 + matrix.values[8]
      }
      let scale = centerWeight(projection) / centerWeight(transformed)
      return try ProjectiveTransform(transformed.values.map { $0 * scale })
    }
    return Self(guides: resultGuides, projection: resultProjection)
  }

  static func decode(_ input: Any) throws -> Self {
    guard let fields = input as? [String: Any], Set(fields.keys).isSubset(of: ["guides", "projection"]),
      let list = fields["guides"] as? [[String: Any]], (1...maximumGuides).contains(list.count) else {
      throw CraftError.invalid("Invalid Guided Upright settings.")
    }
    for guide in list {
      guard Set(guide.keys) == ["axis", "start", "end"],
        let start = guide["start"] as? [String: Any], let end = guide["end"] as? [String: Any],
        Set(start.keys) == ["x", "y"], Set(end.keys) == ["x", "y"] else {
        throw CraftError.invalid("A guide requires an axis, start and end coordinates.")
      }
    }
    let result = try JSONDecoder().decode(Self.self, from: JSONSerialization.data(withJSONObject: fields))
    try result.validate()
    return result
  }
}
