import Foundation
import ImageIO
import PhotoCraftCore
import PhotoCraftImaging

/// Prepares an immutable lens recipe without modifying a document or touching history.
enum CameraRawDepthAPI {
  static let name = "cameraRaw.lensDepth.prepare"
  static let maximumBytes = 5 * 1024 * 1024
  static let maximumBase64Characters = (maximumBytes + 2) / 3 * 4
  static let definition = AutomationCommand.Definition(name: name,
    parameters: ["mode":"Embedded depth, on-device depth estimation, or focus adjustment",
      "image":"Base64 encoded image file", "settings":"Existing Camera Raw Lens Blur recipe",
      "region":"Normalized source rectangle [left, top, width, height]"],
    description: "Prepare or refocus an editable Camera Raw Lens Blur recipe.",
    optionalParameters: ["image", "settings", "region"])

  static func schema(_ key: String) -> [String: Any] {
    switch key {
    case "mode": return ["type":"string", "enum":["embedded","estimate","focus"]]
    case "settings": return CameraRawSettings.lensBlurAPISchema
    case "region":
      return ["type":"array", "minItems":4, "maxItems":4,
        "items":["type":"number", "minimum":0, "maximum":1]]
    default:
      return ["type":"string", "contentEncoding":"base64", "minLength":4, "maxLength":maximumBase64Characters]
    }
  }

  static var configuredModel: URL? {
    guard CameraRawDepthIO.supportsLocalEstimation else { return nil }
    let name = "DepthAnythingV2SmallF16P6"
    if let bundled = Bundle.main.url(forResource: name, withExtension: "mlmodelc") { return bundled }
    guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
    let folder = support.appendingPathComponent("Photato/DepthModels", isDirectory: true)
    return ["mlmodelc","mlpackage"].map { folder.appendingPathComponent("\(name).\($0)") }.first {
      (try? $0.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]).isDirectory) == true
        && (try? $0.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false
    }
  }

  static func prepare(_ command: AutomationCommand) throws -> CameraRawLensBlurSettings {
    let mode = try command.string("mode")
    if mode == "focus" {
      guard command.parameters["image"] == nil,
        let recipe = command.parameters["settings"], case .array(let region) = command.parameters["region"],
        region.count == 4 else {
        throw AutomationFailure(status: 400, message: "Provide Lens Blur settings and a focus region.")
      }
      let bounds = try region.map { coordinate -> Double in
        guard case .number(let value) = coordinate, (0...1).contains(value) else {
          throw AutomationFailure(status: 400, message: "Focus region coordinates must be between zero and one.")
        }
        return value
      }
      let settings = try CameraRawLensBlurSettings.decodeJSON(recipe.jsonValue)
      return try settings.focused(in: CGRect(x: bounds[0], y: bounds[1], width: bounds[2], height: bounds[3]))
    }
    guard command.parameters["settings"] == nil, command.parameters["region"] == nil,
          case .string(let encoded) = command.parameters["image"],
          encoded.utf8.count <= maximumBase64Characters,
          let image = Data(base64Encoded: encoded), !image.isEmpty, image.count <= maximumBytes else {
      throw AutomationFailure(status: 400, message: "Supply an encoded image up to 5 MiB.")
    }
    let map: CameraRawDepthMap
    switch mode {
    case "embedded": map = try CameraRawDepthIO.embedded(in: image).map
    case "estimate":
      guard let model = configuredModel else {
        throw AutomationFailure(status: 422, message: "Install the local Apple Depth Anything model to estimate depth.")
      }
      guard let source = CGImageSourceCreateWithData(image as CFData, nil),
            let input = CGImageSourceCreateThumbnailAtIndex(source, 0, [
              kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
              kCGImageSourceThumbnailMaxPixelSize: 640] as CFDictionary) else {
        throw AutomationFailure(status: 400, message: "The input cannot be decoded for depth estimation.")
      }
      map = try CameraRawDepthIO.estimate(input, using: model)
    default: throw AutomationFailure(status: 400, message: "Choose embedded or estimate depth.")
    }
    try map.validate()
    var settings = CameraRawLensBlurSettings(depth: map)
    let center = PathPoint(0.5, 0.5)
    if map.depth(at: center) != nil { settings = try settings.focused(at: center) }
    return settings
  }
}
