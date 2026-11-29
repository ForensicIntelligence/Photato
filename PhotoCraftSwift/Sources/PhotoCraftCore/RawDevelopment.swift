import Foundation

/// Ratio of the crop's width and height in the original sensor axes.
public struct RawCropRatio: Codable, Equatable, Sendable {
  public private(set) var width: Float
  public private(set) var height: Float

  public init(width: Float, height: Float) throws {
    self.width = width
    self.height = height
    try validate()
  }

  fileprivate func validate() throws {
    guard width.isFinite, height.isFinite, width > 0, height > 0 else {
      throw CraftError.invalid("A RAW crop aspect ratio needs positive width and height.")
    }
  }

  package var value: Double { Double(width) / Double(height) }

  package var swapped: Self {
    var result = self
    (result.width, result.height) = (height, width)
    return result
  }
}

/// Normalized source positions of the crop's two opposite corners. A
/// nonzero angle rotates those points into the final axis-aligned frame.
public struct RawCropBounds: Codable, Equatable, Sendable {
  public let left: Float
  public let top: Float
  public let right: Float
  public let bottom: Float
  public let angle: Float?
  public var aspectRatio: RawCropRatio?

  public init(left: Float, top: Float, right: Float, bottom: Float, angle: Float? = nil,
    aspectRatio: RawCropRatio? = nil) throws {
    self.left = left
    self.top = top
    self.right = right
    self.bottom = bottom
    self.angle = angle == 0 ? nil : angle
    self.aspectRatio = aspectRatio
    try validate()
  }

  package var angleDegrees: Float { angle ?? 0 }

  fileprivate func validate() throws {
    guard [left, top, right, bottom].allSatisfy({ (0...1).contains($0) }),
      (-45...45).contains(angleDegrees),
      angleDegrees == 0 ? left < right && top < bottom : left != right || top != bottom else {
      throw CraftError.invalid("Choose a nonempty RAW crop and an angle from −45° to 45°.")
    }
    try aspectRatio?.validate()
  }

  package static func rotation(_ angle: Float, width: Double, height: Double) -> Transform2D {
    .translation(width / 2, height / 2) * .rotation(Double(angle)) * .translation(-width / 2, -height / 2)
  }

  package func leveledFrame(width: Double, height: Double) throws -> CGRect {
    let rotation = Self.rotation(angleDegrees, width: width, height: height)
    let a = rotation.point(Double(left) * width, Double(top) * height)
    let b = rotation.point(Double(right) * width, Double(bottom) * height)
    guard b.x > a.x, b.y > a.y else { throw CraftError.invalid("The rotated RAW crop has no area.") }
    return CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y)
  }

  package static func fromLeveledFrame(_ frame: CGRect, width: Double, height: Double, angle: Float) throws -> Self {
    let inverse = try rotation(angle, width: width, height: height).inverted()
    let a = inverse.point(frame.minX, frame.minY)
    let b = inverse.point(frame.maxX, frame.maxY)
    func coordinate(_ value: Double) -> Float { Float(min(1, max(0, value))) }
    return try Self(left: coordinate(a.x / width), top: coordinate(a.y / height),
      right: coordinate(b.x / width), bottom: coordinate(b.y / height), angle: angle)
  }

  package func rectangle(width: Int, height: Int) -> IntRect {
    let x = min(width - 1, Int((left * Float(width)).rounded()))
    let y = min(height - 1, Int((top * Float(height)).rounded()))
    let endX = max(x + 1, Int((right * Float(width)).rounded()))
    let endY = max(y + 1, Int((bottom * Float(height)).rounded()))
    return IntRect(x: x, y: y, width: endX - x, height: endY - y)
  }
}

/// Sensor settings are separate from the RGB Camera Raw Filter. The original file
/// and selected Apple decoder remain attached to the embedded Smart Object.
public struct RawDevelopment: Codable, Equatable, Sendable {
  public static let compoundMaskArchiveVersion = 100
  public static let luminanceMaskArchiveVersion = 101
  public static let colorRangeMaskArchiveVersion = 102
  public static let brushMaskArchiveVersion = 103
  public static let automaticMaskArchiveVersion = 104
  public static let objectMaskArchiveVersion = 105
  public static let skyMaskArchiveVersion = 106
  public static let landscapeMaskArchiveVersion = 107

  public static let peopleMaskArchiveVersion = 108
  public static let peopleMaskFallbackArchiveVersion = 109
  public static let scopedMaskComponentArchiveVersion = 110
  public static let emptyMaskGroupArchiveVersion = 111

  package var requiresEmptyMaskGroupArchive: Bool { localMasks?.contains { $0.emptyGroup == true } == true }

  package var requiresScopedMaskComponentArchive: Bool {
    let ids = localMasks?.flatMap { $0.orderedComponents.map(\.id) } ?? []
    return Set(ids).count < ids.count
  }

  package var requiresPeopleMaskFallbackArchive: Bool {
    localMasks?.contains(where: \.hasPeopleFallback) == true
  }

  package var requiresPeopleMaskArchive: Bool {
    localMasks?.contains { mask in mask.orderedComponents.contains { $0.automatic?.region == .people } } == true
  }

  package var requiresLandscapeMaskArchive: Bool {
    localMasks?.contains { mask in mask.orderedComponents.contains { $0.automatic?.region == .landscape } } == true
  }

  package var requiresSkyMaskArchive: Bool {
    localMasks?.contains { mask in mask.orderedComponents.contains { $0.automatic?.region == .sky } } == true
  }

  package var requiresObjectMaskArchive: Bool {
    localMasks?.contains { mask in mask.orderedComponents.contains { $0.automatic?.region == .object } } == true
  }

  package var requiresAutomaticMaskArchive: Bool {
    localMasks?.contains { mask in mask.orderedComponents.contains { $0.automatic != nil } } == true
  }

  package var requiresBrushMaskArchive: Bool {
    localMasks?.contains { mask in mask.orderedComponents.contains { $0.brush != nil } } == true
  }

  package var requiresColorRangeMaskArchive: Bool {
    localMasks?.contains { mask in mask.orderedComponents.contains { $0.colorRange != nil } } == true
  }

  package var requiresLuminanceMaskArchive: Bool {
    localMasks?.contains { mask in mask.orderedComponents.contains { $0.luminance != nil } } == true
  }

  package var requiresCompoundMaskArchive: Bool {
    localMasks?.contains {
      $0.primaryOperation != nil || $0.primaryEnabled != nil || $0.additionalComponents?.isEmpty == false
    } == true
  }
  public var decoderVersion: String?
  public var temperature: Float?
  public var tint: Float?
  public var exposure: Float = 0
  public var boost: Float = 1
  public var shadowBoost: Float = 1
  public var extendedRange: Float = 0
  public var lensCorrection: Bool?
  public var highlightRecovery: Bool?
  public var orientation: RawOrientation?
  public var crop: RawCropBounds?
  public var geometry: RawGeometrySettings?
  public var localMasks: [RawLinearMask]?
  public var adjustments = CameraRawSettings()
  public init() {}
  public func validate() throws {
    for (value,range) in [(temperature,Float(2000)...50000),(tint,Float(-150)...150),(Optional(exposure),Float(-5)...5),(Optional(boost),Float(0)...1),(Optional(shadowBoost),Float(0)...2),(Optional(extendedRange),Float(0)...2)] {
      if let value { guard value.isFinite,range.contains(value) else { throw CraftError.invalid("Invalid RAW sensor setting.") } }
    }
    if let decoderVersion { guard !decoderVersion.isEmpty,decoderVersion.utf8.count <= 64,decoderVersion.utf8.allSatisfy({ (32...126).contains($0) }) else { throw CraftError.invalid("Invalid RAW decoder version.") } }
    try crop?.validate()
    try geometry?.validate()
    if let localMasks {
      guard localMasks.count <= RawLinearMask.maximumCount, Set(localMasks.map(\.id)).count == localMasks.count else {
        throw CraftError.invalid("Use unique identifiers for the RAW mask groups.")
      }
      for mask in localMasks { try mask.validate() }
    }
    try adjustments.validate()
  }
  public static let maximumSettingsJSONBytes = 8 * 1024 * 1024

  public static func decodeJSON(_ data: Data, base: Self = .init()) throws -> Self {
    guard data.count <= maximumSettingsJSONBytes, let values = try JSONSerialization.jsonObject(with:data) as? [String:Any],
      Set(values.keys).isSubset(of:["decoderVersion","temperature","tint","exposure","boost","shadowBoost","extendedRange","lensCorrection","highlightRecovery","orientation","crop","geometry","localMasks","adjustments"]) else { throw CraftError.invalid("Invalid RAW development settings.") }
    var result = base
    for (key,value) in values {
      switch key {
      case "adjustments": result.adjustments = try CameraRawSettings.decodeJSON(JSONSerialization.data(withJSONObject:value,options:.fragmentsAllowed))
      case "geometry":
        result.geometry = value is NSNull ? nil : try RawGeometrySettings.decode(value, base: result.geometry ?? .init())
      case "orientation":
        if value is NSNull { result.orientation = nil }
        else {
          guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
            let code = Int(exactly: number.doubleValue), let orientation = RawOrientation(rawValue: code)
          else { throw CraftError.invalid("RAW orientation must be a TIFF orientation from 1 to 8.") }
          result.orientation = orientation
        }
      case "localMasks":
        if value is NSNull { result.localMasks = nil }
        else {
          let required = Set(["id", "gradientID", "name", "gradientName", "full", "zero", "inverted", "enabled", "amount", "adjustments"])
          let componentFields = Set(["id", "name", "full", "zero", "inverted", "enabled", "operation"])
          func hasGeometry(_ fields: [String: Any]) -> Bool {
            guard let full = fields["full"] as? [String: Any], let zero = fields["zero"] as? [String: Any],
              Set(full.keys) == ["x", "y"], Set(zero.keys) == ["x", "y"] else { return false }
            let shapeKeys = ["radial", "luminance", "colorRange", "brush", "automatic"]
            guard shapeKeys.filter({ fields[$0] != nil }).count <= 1 else { return false }
            if let automatic = fields["automatic"] {
              guard let values = automatic as? [String: Any] else { return false }
              let required = Set(["region", "width", "height", "orientation", "deflatedCoverage"])
              let keys = Set(values.keys)
              guard required.isSubset(of: keys),
                    keys.isSubset(of: required.union(["objectGuide", "landscapeFeatures", "peopleRecipe", "unavailableCoverage"]))
              else { return false }
              if let recipe = values["peopleRecipe"] {
                guard let fields = recipe as? [String: Any], fields["features"] != nil,
                      Set(fields.keys).isSubset(of: ["personIndex", "features", "synchronizeAll", "matchedPersonIndex"]) else { return false }
              }
              return true
            }
            if let brush = fields["brush"] {
              guard let values = brush as? [String: Any], Set(values.keys) == ["strokes"],
                let strokes = values["strokes"] as? [[String: Any]],
                (1...RawBrushMask.maximumStrokes).contains(strokes.count) else { return false }
              return strokes.allSatisfy { stroke in
                guard Set(stroke.keys) == ["id", "enabled", "radius", "centerWeight", "flow", "density", "dabs"],
                  let dabs = stroke["dabs"] as? [[String: Any]],
                  (1...RawBrushMask.maximumDabsPerStroke).contains(dabs.count) else { return false }
                return dabs.allSatisfy { dab in
                  guard Set(dab.keys) == ["point", "samplesColor"], let point = dab["point"] as? [String: Any]
                  else { return false }
                  return Set(point.keys) == ["x", "y"]
                }
              }
            }
            if let colorRange = fields["colorRange"] {
              guard let values = colorRange as? [String: Any], Set(values.keys) == ["refine", "samples"],
                let samples = values["samples"] as? [[String: Any]] else { return false }
              return samples.allSatisfy { sample in
                guard Set(sample.keys).isSubset(of: ["points", "interchangeModel"]),
                  let points = sample["points"] as? [[String: Any]] else { return false }
                return points.allSatisfy { Set($0.keys) == ["x", "y"] }
              }
            }
            if let luminance = fields["luminance"] {
              let required = Set(["lowerFeather", "lowerFull", "upperFull", "upperFeather"])
              guard let values = luminance as? [String: Any],
                required.isSubset(of: Set(values.keys)), Set(values.keys).isSubset(of: required.union(["samplePoints"]))
              else { return false }
              guard let rawPoints = values["samplePoints"] else { return true }
              guard let points = rawPoints as? [[String: Any]] else { return false }
              return points.allSatisfy { Set($0.keys) == ["x", "y"] }
            }
            guard let radial = fields["radial"] else { return true }
            guard let values = radial as? [String: Any] else { return false }
            return Set(values.keys) == ["angleDegrees", "feather"]
          }
          guard let masks = value as? [[String: Any]], masks.count <= RawLinearMask.maximumCount,
            masks.allSatisfy({ mask in
              let fields = Set(mask.keys)
              guard required.isSubset(of: fields), fields.isSubset(of: required.union([
                "radial", "luminance", "colorRange", "brush", "automatic", "primaryOperation", "primaryEnabled",
                "additionalComponents", "emptyGroup"])), hasGeometry(mask) else { return false }
              guard let additions = mask["additionalComponents"] else { return true }
              guard let components = additions as? [[String: Any]] else { return false }
              return components.allSatisfy { component in
                let keys = Set(component.keys)
                return componentFields.isSubset(of: keys) && keys.isSubset(of: componentFields.union(["radial", "luminance", "colorRange", "brush", "automatic"]))
                  && hasGeometry(component)
              }
            }) else {
            throw CraftError.invalid("Invalid Camera Raw local masks.")
          }
          result.localMasks = try JSONDecoder().decode([RawLinearMask].self,
            from: JSONSerialization.data(withJSONObject: masks))
        }
      case "crop":
        if value is NSNull { result.crop = nil }
        else {
          guard let fields = value as? [String:Any],
            let left = fields["left"], let top = fields["top"], let right = fields["right"], let bottom = fields["bottom"],
            Set(fields.keys).isSubset(of: ["left", "top", "right", "bottom", "angle", "aspectRatio"]) else {
            throw CraftError.invalid("A RAW crop needs left, top, right and bottom coordinates.")
          }
          func number(_ value: Any) throws -> Float {
            guard let value = value as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID() else {
              throw CraftError.invalid("RAW crop coordinates and angle must be numeric.")
            }
            return value.floatValue
          }
          let aspectRatio: RawCropRatio?
          if let rawRatio = fields["aspectRatio"], !(rawRatio is NSNull) {
            guard let ratio = rawRatio as? [String: Any], Set(ratio.keys) == ["width", "height"],
              let width = ratio["width"], let height = ratio["height"] else {
              throw CraftError.invalid("A RAW crop aspect ratio needs width and height.")
            }
            aspectRatio = try RawCropRatio(width: number(width), height: number(height))
          } else { aspectRatio = nil }
          result.crop = try RawCropBounds(left: number(left), top: number(top), right: number(right),
            bottom: number(bottom), angle: fields["angle"].map(number), aspectRatio: aspectRatio)
        }
      case "decoderVersion":
        if value is NSNull { result.decoderVersion = nil }
        else { guard let text = value as? String else { throw CraftError.invalid("decoderVersion must be a string or null.") }; result.decoderVersion = text }
      case "lensCorrection", "highlightRecovery":
        let flag: Bool?
        if value is NSNull { flag = nil }
        else { guard let n = value as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { throw CraftError.invalid("\(key) must be boolean or null.") }; flag = n.boolValue }
        if key == "lensCorrection" { result.lensCorrection = flag } else { result.highlightRecovery = flag }
      default:
        let number: Float?
        if value is NSNull && ["temperature","tint"].contains(key) { number = nil }
        else { guard let n = value as? NSNumber,CFGetTypeID(n) != CFBooleanGetTypeID(),n.doubleValue.isFinite else { throw CraftError.invalid("\(key) must be numeric.") }; number = n.floatValue }
        switch key {
        case "temperature": result.temperature = number
        case "tint": result.tint = number
        case "exposure": result.exposure = number!
        case "boost": result.boost = number!
        case "shadowBoost": result.shadowBoost = number!
        case "extendedRange": result.extendedRange = number!
        default: break
        }
      }
    }
    try result.validate(); return result
  }
}


package enum RawMaskGroupAction: String, CaseIterable, Sendable {
  case invert, duplicate, duplicateAndInvert, delete

  package var duplicates: Bool { self == .duplicate || self == .duplicateAndInvert }
  package var inverts: Bool { self == .invert || self == .duplicateAndInvert }
}

extension RawDevelopment {
  package mutating func editMaskGroup(_ id: UUID, action: RawMaskGroupAction) throws -> UUID {
    guard var masks = localMasks, let index = masks.firstIndex(where: { $0.id == id }) else {
      throw CraftError.invalid("Select an existing RAW mask group.")
    }
    if action == .delete {
      masks.remove(at: index)
      localMasks = masks
      return id
    }
    if action.duplicates, masks.count >= RawLocalMask.maximumCount {
      throw CraftError.invalid("The RAW document already has the maximum number of masks.")
    }
    var result = try action.inverts ? masks[index].invertingGroup() : masks[index]
    if action.duplicates {
      let name = Self.maskCopyName(result.name, existing: Set(masks.map(\.name)))
      if let primary = result.orderedComponents.first {
        result = result.replacingComponents(primary, remaining: result.orderedComponents.dropFirst(),
          groupID: UUID(), groupName: name)
      } else {
        result = result.removingAllComponents(groupID: UUID(), groupName: name)
      }
      masks.insert(result, at: index + 1)
    } else {
      masks[index] = result
    }
    localMasks = masks
    return result.id
  }

  package mutating func duplicateMaskComponent(in maskID: UUID, componentID: UUID,
    offset: (RawMaskComponent) throws -> PathPoint) throws -> UUID {
    guard var masks = localMasks, let index = masks.firstIndex(where: { $0.id == maskID }) else {
      throw CraftError.invalid("Select an existing RAW mask group.")
    }
    var components = masks[index].orderedComponents
    guard let sourceIndex = components.firstIndex(where: { $0.id == componentID }) else {
      throw CraftError.invalid("Select an existing RAW mask component.")
    }
    let original = components[sourceIndex]
    let name = Self.maskCopyName(original.name, existing: Set(components.map(\.name)))
    let copy = try original.duplicated(name: name, offset: offset(original))
    components.insert(copy, at: sourceIndex + 1)
    masks[index] = masks[index].replacingComponents(components[0], remaining: components.dropFirst())
    localMasks = masks
    return copy.id
  }

  package mutating func deleteMaskComponent(in maskID: UUID, componentID: UUID) throws {
    guard var masks = localMasks, let index = masks.firstIndex(where: { $0.id == maskID }) else {
      throw CraftError.invalid("Select an existing RAW mask group.")
    }
    var components = masks[index].orderedComponents
    guard let removed = components.firstIndex(where: { $0.id == componentID }) else {
      throw CraftError.invalid("Select an existing RAW mask component.")
    }
    components.remove(at: removed)
    if let primary = components.first {
      masks[index] = masks[index].replacingComponents(primary, remaining: components.dropFirst())
    } else {
      masks[index] = masks[index].removingAllComponents()
    }
    localMasks = masks
  }

  private static func maskCopyName(_ name: String, existing: Set<String>) -> String {
    var copy = 1
    while true {
      let suffix = copy == 1 ? " Copy" : " Copy \(copy)"
      var stem = name
      while stem.utf8.count + suffix.utf8.count > RawLocalMask.maximumNameBytes { stem.removeLast() }
      let result = stem + suffix
      if !existing.contains(result) { return result }
      copy += 1
    }
  }
}
