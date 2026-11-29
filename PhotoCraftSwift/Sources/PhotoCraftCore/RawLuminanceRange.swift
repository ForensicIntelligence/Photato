import Foundation

/// Four ordered handles define where a luminance mask rises, holds, and falls.
public struct RawLuminanceRange: Codable, Equatable, Sendable {
  public let lowerFeather: Float
  public let lowerFull: Float
  public let upperFull: Float
  public let upperFeather: Float
  public let samplePoints: [PathPoint]?

  public init(lowerFeather: Float, lowerFull: Float, upperFull: Float, upperFeather: Float,
    samplePoints: [PathPoint]? = nil) throws {
    self.lowerFeather = lowerFeather
    self.lowerFull = lowerFull
    self.upperFull = upperFull
    self.upperFeather = upperFeather
    self.samplePoints = samplePoints
    try validate()
  }

  func validate() throws {
    guard lowerFeather >= 0, lowerFeather <= lowerFull, lowerFull <= upperFull,
      upperFull <= upperFeather, upperFeather <= 1 else {
      throw CraftError.invalid("Choose four ordered luminance handles from 0 to 100%.")
    }
    if let samplePoints {
      guard [1, 5].contains(samplePoints.count),
        samplePoints.allSatisfy({ (0...1).contains($0.x) && (0...1).contains($0.y) }) else {
        throw CraftError.invalid("A luminance sample must be a point or an area inside the photo.")
      }
    }
  }

  package func coverage(at luminance: Float) -> Float {
    guard luminance.isFinite, (lowerFeather...upperFeather).contains(luminance) else { return 0 }
    if luminance < lowerFull {
      return Self.fade((luminance - lowerFeather) / (lowerFull - lowerFeather))
    }
    if luminance > upperFull {
      return Self.fade((upperFeather - luminance) / (upperFeather - upperFull))
    }
    return 1
  }

  private static func fade(_ value: Float) -> Float {
    value * value * (3 - 2 * value)
  }

  private enum CodingKeys: String, CodingKey {
    case lowerFeather, lowerFull, upperFull, upperFeather, samplePoints
  }

  public init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    try self.init(lowerFeather: values.decode(Float.self, forKey: .lowerFeather),
      lowerFull: values.decode(Float.self, forKey: .lowerFull),
      upperFull: values.decode(Float.self, forKey: .upperFull),
      upperFeather: values.decode(Float.self, forKey: .upperFeather),
      samplePoints: values.decodeIfPresent([PathPoint].self, forKey: .samplePoints))
  }
}
