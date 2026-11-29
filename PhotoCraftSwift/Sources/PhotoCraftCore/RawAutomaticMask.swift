import Foundation
import zlib

/// Saved detector coverage in the uncropped RAW frame, before geometry and crop.
public struct RawAutomaticMask: Codable, Equatable, Sendable {
  public enum Region: String, CaseIterable, Codable, Sendable {
    case subject, sky, background, landscape, object, people

    package var usesSubjectCoverage: Bool { self == .subject || self == .background }

    public var title: String { rawValue.capitalized }
  }

  public static let maximumSide = 2048
  public private(set) var region: Region
  public let width: Int
  public let height: Int
  /// Maps stored sample coordinates into the frame used by RAW local adjustments.
  public private(set) var orientation: RawOrientation
  public private(set) var objectGuide: RawObjectMaskGuide?
  public private(set) var landscapeFeatures: [RawLandscapeFeature]?
  public private(set) var peopleRecipe: RawPeopleMaskRecipe?
  public private(set) var unavailableCoverage: Bool?
  private let samples: Data

  public init(region: Region, coverage: SelectionMask, orientation: RawOrientation = .up,
    objectGuide: RawObjectMaskGuide? = nil, landscapeFeatures: [RawLandscapeFeature]? = nil,
    peopleRecipe: RawPeopleMaskRecipe? = nil, unavailableCoverage: Bool = false) throws {
    try Self.validate(region: region, objectGuide: objectGuide, landscapeFeatures: landscapeFeatures,
      peopleRecipe: peopleRecipe)
    self.objectGuide = objectGuide
    self.landscapeFeatures = landscapeFeatures
    self.peopleRecipe = peopleRecipe
    guard !unavailableCoverage || region == .people && coverage.bounds == nil else {
      throw CraftError.invalid("Only an empty People mask can have unavailable coverage.")
    }
    self.unavailableCoverage = unavailableCoverage ? true : nil
    let count = try Self.sampleCount(width: coverage.width, height: coverage.height)
    self.region = region
    width = coverage.width
    height = coverage.height
    self.orientation = orientation
    samples = try Data(coverage.denseBytes(maximumPixels: count))
  }

  package var componentTitle: String {
    peopleRecipe?.title ?? landscapeFeatures?.map(\.title).joined(separator: ", ") ?? region.title
  }

  fileprivate static func validate(region: Region, objectGuide: RawObjectMaskGuide?,
    landscapeFeatures: [RawLandscapeFeature]?, peopleRecipe: RawPeopleMaskRecipe?) throws {
    guard (region == .object) == (objectGuide != nil) else {
      throw CraftError.invalid("Objects requires a Brush or Rectangle Select guide.")
    }
    guard (region == .landscape) == (landscapeFeatures != nil) else {
      throw CraftError.invalid("Landscape masks require classified features.")
    }
    guard (region == .people) == (peopleRecipe != nil) else {
      throw CraftError.invalid("People masks require a person and feature selection.")
    }
    try peopleRecipe?.validate()
    if let landscapeFeatures {
      guard !landscapeFeatures.isEmpty,
            landscapeFeatures == RawLandscapeFeature.ordered(Set(landscapeFeatures))
      else { throw CraftError.invalid("Choose distinct Landscape features in their display order.") }
    }
  }

  private static func sampleCount(width: Int, height: Int) throws -> Int {
    guard (1...maximumSide).contains(width), (1...maximumSide).contains(height) else {
      throw CraftError.invalid("Invalid RAW automatic-mask dimensions.")
    }
    return width * height
  }

  package func transformed(_ transform: Transform2D, widthScale: Double = 1) throws -> Self {
    let composed = transform * orientation.transform(width: 1, height: 1)
    guard let mapped = RawOrientation.forTransform(composed) else {
      throw CraftError.invalid("The RAW automatic mask requires a right-angle orientation or reflection.")
    }
    var result = self
    result.orientation = mapped
    result.objectGuide = try objectGuide?.transformed(transform, widthScale: widthScale)
    return result
  }

  package func selecting(_ region: Region) -> Self {
    precondition(self.region.usesSubjectCoverage && region.usesSubjectCoverage)
    var result = self
    result.region = region
    return result
  }

  package func sampler() -> RawAutomaticMaskCoverage {
    RawAutomaticMaskCoverage(width: width, height: height, samples: samples,
      transform: orientation.inverse.transform(width: 1, height: 1), complement: region == .background)
  }

  private enum CodingKeys: String, CodingKey {
    case region, width, height, orientation, deflatedCoverage, objectGuide, landscapeFeatures, peopleRecipe, unavailableCoverage
  }

  public init(from decoder: Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    region = try values.decode(Region.self, forKey: .region)
    objectGuide = try values.decodeIfPresent(RawObjectMaskGuide.self, forKey: .objectGuide)
    landscapeFeatures = try values.decodeIfPresent([RawLandscapeFeature].self, forKey: .landscapeFeatures)
    peopleRecipe = try values.decodeIfPresent(RawPeopleMaskRecipe.self, forKey: .peopleRecipe)
    try Self.validate(region: region, objectGuide: objectGuide, landscapeFeatures: landscapeFeatures,
      peopleRecipe: peopleRecipe)
    width = try values.decode(Int.self, forKey: .width)
    height = try values.decode(Int.self, forKey: .height)
    orientation = try values.decode(RawOrientation.self, forKey: .orientation)
    let count = try Self.sampleCount(width: width, height: height)
    let encoded = try values.decode(Data.self, forKey: .deflatedCoverage)
    guard !encoded.isEmpty, encoded.count <= Int(compressBound(uLong(count))) else {
      throw CraftError.invalid("Invalid compressed RAW automatic mask.")
    }
    try Task.checkCancellation()
    var decoded = Data(count: count)
    var length = uLongf(count)
    var consumed = uLong(encoded.count)
    let status = decoded.withUnsafeMutableBytes { target in
      encoded.withUnsafeBytes { source in
        uncompress2(target.bindMemory(to: UInt8.self).baseAddress!, &length,
          source.bindMemory(to: UInt8.self).baseAddress!, &consumed)
      }
    }
    guard status == Z_OK, length == count, consumed == encoded.count else {
      throw CraftError.invalid("Corrupt RAW automatic-mask coverage.")
    }
    unavailableCoverage = try values.decodeIfPresent(Bool.self, forKey: .unavailableCoverage)
    guard unavailableCoverage == nil || unavailableCoverage == true && region == .people && decoded.allSatisfy({ $0 == 0 }) else {
      throw CraftError.invalid("Only an empty People mask can have unavailable coverage.")
    }
    samples = decoded
  }

  public func encode(to encoder: Encoder) throws {
    try Task.checkCancellation()
    var encoded = Data(count: Int(compressBound(uLong(samples.count))))
    var length = uLongf(encoded.count)
    let status = encoded.withUnsafeMutableBytes { target in
      samples.withUnsafeBytes { source in
        compress2(target.bindMemory(to: UInt8.self).baseAddress!, &length,
          source.bindMemory(to: UInt8.self).baseAddress!, uLong(samples.count), Z_DEFAULT_COMPRESSION)
      }
    }
    guard status == Z_OK else { throw CraftError.invalid("Could not compress RAW automatic-mask coverage.") }
    var values = encoder.container(keyedBy: CodingKeys.self)
    try values.encode(region, forKey: .region)
    try values.encode(width, forKey: .width)
    try values.encode(height, forKey: .height)
    try values.encode(orientation, forKey: .orientation)
    try values.encodeIfPresent(objectGuide, forKey: .objectGuide)
    try values.encodeIfPresent(landscapeFeatures, forKey: .landscapeFeatures)
    try values.encodeIfPresent(peopleRecipe, forKey: .peopleRecipe)
    try values.encodeIfPresent(unavailableCoverage, forKey: .unavailableCoverage)
    try values.encode(encoded.prefix(Int(length)), forKey: .deflatedCoverage)
  }
}

/// Pixel-center interpolation lets the same alpha drive previews and full-size adjustments.
package struct RawAutomaticMaskCoverage {
  let width: Int
  let height: Int
  let samples: Data
  let transform: Transform2D
  let complement: Bool

  package func coverage(at point: PathPoint) -> Float {
    let location = point.transformed(transform)
    guard location.x.isFinite, location.y.isFinite else { return 0 }
    let x = min(Double(width - 1), max(0, location.x * Double(width) - 0.5))
    let y = min(Double(height - 1), max(0, location.y * Double(height) - 0.5))
    let left = Int(x), right = min(width - 1, left + 1)
    let top = Int(y), bottom = min(height - 1, top + 1)
    let fractionX = Float(x - Double(left)), fractionY = Float(y - Double(top))
    func row(_ index: Int) -> Float {
      let a = Float(samples[index * width + left])
      let b = Float(samples[index * width + right])
      return a + (b - a) * fractionX
    }
    let a = row(top)
    let value = (a + (row(bottom) - a) * fractionY) / 255
    return complement ? 1 - value : value
  }
}

/// Both desktop and automation commit through the same mask graph.
package struct RawAutomaticMaskEdit: Sendable {
  package let region: RawAutomaticMask.Region
  package let target: UUID?
  package let operation: RawMaskOperation
  package let objectGuide: RawObjectMaskGuide?
  package let landscapeFeatures: [RawLandscapeFeature]?
  package let peopleRecipe: RawPeopleMaskRecipe?

  package init(region: RawAutomaticMask.Region, target: UUID? = nil, operation: RawMaskOperation = .add,
    objectGuide: RawObjectMaskGuide? = nil, landscapeFeatures: [RawLandscapeFeature]? = nil,
    peopleRecipe: RawPeopleMaskRecipe? = nil) {
    self.region = region
    self.target = target
    self.operation = operation
    self.objectGuide = objectGuide
    self.landscapeFeatures = landscapeFeatures
    self.peopleRecipe = peopleRecipe
  }

  package func validate(in settings: RawDevelopment) throws {
    try RawAutomaticMask.validate(region: region, objectGuide: objectGuide, landscapeFeatures: landscapeFeatures,
      peopleRecipe: peopleRecipe)
    let masks = settings.localMasks ?? []
    if let target {
      guard masks.contains(where: { $0.id == target }) else { throw CraftError.invalid("The RAW mask no longer exists.") }
    } else {
      guard operation == .add, masks.count < RawLocalMask.maximumCount else {
        throw CraftError.invalid("Choose an existing mask for a refinement, or remove a mask before creating another.")
      }
    }
  }

  package func applying(_ coverage: RawAutomaticMask, to settings: RawDevelopment)
    throws -> (settings: RawDevelopment, group: UUID, component: UUID) {
    try validate(in: settings)
    guard coverage.region == region, coverage.objectGuide == objectGuide,
          coverage.landscapeFeatures == landscapeFeatures, coverage.peopleRecipe == peopleRecipe else {
      throw CraftError.invalid("The prepared RAW mask does not match its request.")
    }
    var masks = settings.localMasks ?? []
    let origin = PathPoint(0, 0), end = PathPoint(1, 1)
    let group: UUID, component: UUID
    if let index = masks.firstIndex(where: { $0.id == target }) {
      let parts = masks[index].orderedComponents
      let part = RawMaskComponent(name: landscapeFeatures == nil && peopleRecipe == nil ? "\(coverage.componentTitle) \(parts.count + 1)" : coverage.componentTitle, full: origin, zero: end,
        operation: operation, automatic: coverage)
      let components = parts + [part]
      masks[index] = masks[index].replacingComponents(components[0], remaining: components.dropFirst())
      group = masks[index].id
      component = part.id
    } else {
      let existing = Set(masks.map(\.name))
      let number = (1...RawLocalMask.maximumCount).first { !existing.contains("Mask \($0)") } ?? masks.count + 1
      let mask = RawLocalMask(name: "Mask \(number)", gradientName: landscapeFeatures == nil && peopleRecipe == nil ? "\(coverage.componentTitle) 1" : coverage.componentTitle, full: origin,
        zero: end, automatic: coverage)
      masks.append(mask)
      group = mask.id
      component = mask.gradientID
    }
    var result = settings
    result.localMasks = masks
    try result.validate()
    return (result, group, component)
  }
}
