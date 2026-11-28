import Foundation

public struct RawAutomaticUpright: Codable, Equatable, Sendable {
  public enum Mode: String, CaseIterable, Codable, Sendable {
    case auto, level, vertical, full

    package var xmpIndex: Int {
      switch self {
      case .auto: 1
      case .full: 2
      case .level: 3
      case .vertical: 4
      }
    }
  }

  public var mode: Mode
  public var projection: ProjectiveTransform?

  public init(mode: Mode, projection: ProjectiveTransform? = nil) {
    self.mode = mode
    self.projection = projection
  }

  package func validate() throws {
    if let projection { _ = try projection.bounds(width: 1, height: 1) }
  }

  static func decode(_ value: Any) throws -> Self {
    guard let fields = value as? [String: Any], Set(fields.keys).isSubset(of: ["mode", "projection"]),
      fields["mode"] != nil else { throw CraftError.invalid("Invalid automatic Upright settings.") }
    let result = try JSONDecoder().decode(Self.self, from: JSONSerialization.data(withJSONObject: fields))
    try result.validate()
    return result
  }
}

/// Camera Raw Geometry in the units used by the editor and XMP.
public struct RawGeometrySettings: Codable, Equatable, Sendable {
  public var vertical: Float = 0
  public var horizontal: Float = 0
  public var rotation: Float = 0
  public var aspect: Float = 0
  public var scale: Float = 100
  public var offsetX: Float = 0
  public var offsetY: Float = 0
  public var constrainCrop = false
  public var guided: RawGuidedUpright?
  public var upright: RawAutomaticUpright?

  public init() {}

  package struct Control: Identifiable, Sendable {
    package let id: String
    package let title: String
    package let xmp: String
    package let key: WritableKeyPath<RawGeometrySettings, Float> & Sendable
    package let range: ClosedRange<Float>
  }

  package static let controls: [Control] = [
    .init(id: "vertical", title: "Vertical", xmp: "PerspectiveVertical", key: \.vertical, range: -100...100),
    .init(id: "horizontal", title: "Horizontal", xmp: "PerspectiveHorizontal", key: \.horizontal, range: -100...100),
    .init(id: "rotation", title: "Rotate", xmp: "PerspectiveRotate", key: \.rotation, range: -10...10),
    .init(id: "aspect", title: "Aspect", xmp: "PerspectiveAspect", key: \.aspect, range: -100...100),
    .init(id: "scale", title: "Scale", xmp: "PerspectiveScale", key: \.scale, range: 50...150),
    .init(id: "offsetX", title: "Offset X", xmp: "PerspectiveX", key: \.offsetX, range: -100...100),
    .init(id: "offsetY", title: "Offset Y", xmp: "PerspectiveY", key: \.offsetY, range: -100...100),
  ]

  package var isIdentity: Bool { guided == nil && upright == nil && !hasManualTransform }

  package var hasManualTransform: Bool {
    let neutral = Self()
    return Self.controls.contains { self[keyPath: $0.key] != neutral[keyPath: $0.key] }
  }

  package func validate() throws {
    guard guided == nil || upright == nil else { throw CraftError.invalid("Choose one Upright mode.") }
    try guided?.validate()
    try upright?.validate()
    for control in Self.controls {
      let value = self[keyPath: control.key]
      guard value.isFinite, control.range.contains(value) else {
        throw CraftError.invalid("Camera Raw \(control.title) must be between \(control.range.lowerBound) and \(control.range.upperBound).")
      }
    }
  }

  static func decode(_ value: Any, base: Self) throws -> Self {
    guard let fields = value as? [String: Any],
      Set(fields.keys).isSubset(of: Set(controls.map(\.id) + ["constrainCrop", "guided", "upright"])) else {
      throw CraftError.invalid("Invalid Camera Raw Geometry settings.")
    }
    var result = base
    for control in controls {
      guard let field = fields[control.id] else { continue }
      guard let number = field as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else {
        throw CraftError.invalid("Camera Raw \(control.title) must be numeric.")
      }
      result[keyPath: control.key] = number.floatValue
    }
    if let field = fields["constrainCrop"] {
      guard let number = field as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else {
        throw CraftError.invalid("Camera Raw Constrain Crop must be a boolean.")
      }
      result.constrainCrop = number.boolValue
    }
    if let guided = fields["guided"], !(guided is NSNull),
      let upright = fields["upright"], !(upright is NSNull) { throw CraftError.invalid("Choose one Upright mode.") }
    if let field = fields["guided"] {
      result.guided = field is NSNull ? nil : try RawGuidedUpright.decode(field)
      if result.guided != nil { result.upright = nil }
    }
    if let field = fields["upright"] {
      result.upright = field is NSNull ? nil : try RawAutomaticUpright.decode(field)
      if result.upright != nil { result.guided = nil }
    }
    try result.validate()
    return result
  }
}
