import Foundation

/// An editable color selection defined by samples in original sensor coordinates.
public struct RawColorRange: Codable, Equatable, Sendable {
  public struct Sample: Codable, Equatable, Sendable {
    /// A single point, or the center and four corners of a sampled area.
    public let points: [PathPoint]
    /// Color model terms retained from a Camera Raw version 3 recipe.
    public let interchangeModel: [[Double]]?

    public init(points: [PathPoint], interchangeModel: [[Double]]? = nil) throws {
      guard [1, 5].contains(points.count),
        points.allSatisfy({ (0...1).contains($0.x) && (0...1).contains($0.y) }) else {
        throw CraftError.invalid("Choose a point or area inside the RAW photo.")
      }
      if let interchangeModel {
        let rows = points.count == 1 ? 1...1 : 1...64
        let terms = points.count == 1 ? 3 : 4
        guard rows.contains(interchangeModel.count), interchangeModel.allSatisfy({ row in
          row.count == terms && row.allSatisfy { $0.isFinite }
        }) else {
          throw CraftError.invalid("The Camera Raw color sample has an invalid model.")
        }
      }
      self.points = points
      self.interchangeModel = interchangeModel
    }

    private enum CodingKeys: String, CodingKey { case points, interchangeModel }

    public init(from decoder: any Decoder) throws {
      let values = try decoder.container(keyedBy: CodingKeys.self)
      try self.init(points: values.decode([PathPoint].self, forKey: .points),
        interchangeModel: values.decodeIfPresent([[Double]].self, forKey: .interchangeModel))
    }
  }

  public static let maximumSamples = 5
  public let refine: Double
  public let samples: [Sample]

  public init(refine: Double, samples: [Sample]) throws {
    guard (0...1).contains(refine), (1...Self.maximumSamples).contains(samples.count) else {
      throw CraftError.invalid("Choose one to five color samples and a Refine value from 0 to 100%.")
    }
    self.refine = refine
    self.samples = samples
  }

  package func transformed(_ transform: Transform2D) throws -> Self {
    let transformed = try samples.map { sample in
      try Sample(points: sample.points.map { $0.transformed(transform) },
        interchangeModel: sample.interchangeModel)
    }
    return try Self(refine: refine, samples: transformed)
  }

  private enum CodingKeys: String, CodingKey { case refine, samples }

  public init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    try self.init(refine: values.decode(Double.self, forKey: .refine),
      samples: values.decode([Sample].self, forKey: .samples))
  }
}
