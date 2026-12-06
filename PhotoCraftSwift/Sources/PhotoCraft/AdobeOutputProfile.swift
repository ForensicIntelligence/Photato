import CoreGraphics
import Foundation
import PhotoCraftCore
import PhotoCraftImaging

/// Shared named profiles for Adobe-compatible document creation and export.
enum AdobeStandardProfile: String, CaseIterable, Sendable {
  case sRGB = "sRGB IEC61966-2.1"
  case adobeRGB = "Adobe RGB (1998)"
  case appleRGB = "Apple RGB"
  case grayGamma22 = "Gray Gamma 2.2"
  case dotGain20 = "Dot Gain 20%"

  static let names = allCases.map(\.rawValue)

  static func named(_ name: String) throws -> Self {
    if let profile = Self(rawValue: name) { return profile }
    if ["ColorMatch RGB", "Gray Gamma 1.8", "Dot Gain 10%", "Dot Gain 15%",
      "Dot Gain 25%", "Dot Gain 30%"].contains(name) {
      throw AdobeAPIError.unsupported("This named standard ICC profile is not implemented.")
    }
    throw AdobeAPIError.invalid("Unknown standard ICC profile.")
  }

  var mode: DocumentColorMode {
    switch self {
    case .grayGamma22, .dotGain20: .grayscale
    case .sRGB, .adobeRGB, .appleRGB: .rgb
    }
  }

  func data(depth: PixelDepth) throws -> Data {
    let colorSpace: CFString
    switch self {
    case .appleRGB: return try NativeModeProfile.appleRGB(depth: depth)
    case .dotGain20:
      return try NativeModeProfile.atDepth(WorkingGrayProfiles.dotGain20, mode: .grayscale, depth: depth)
    case .adobeRGB: colorSpace = CGColorSpace.adobeRGB1998
    case .grayGamma22: colorSpace = CGColorSpace.genericGrayGamma2_2
    case .sRGB: colorSpace = CGColorSpace.sRGB
    }
    guard let bytes = CGColorSpace(name: colorSpace)?.copyICCData() as Data? else {
      throw AdobeAPIError.unsupported("The system ICC profile is unavailable.")
    }
    return try NativeModeProfile.atDepth(bytes, mode: mode, depth: depth)
  }
}

/// Published PhotoshopOutput.iccProfile; uses the same conversion as the native dialog.
struct AdobeOutputProfile: Hashable, Sendable {
  let name: String
  let resource: URL?
  let imageMode: DocumentColorMode?
  init(_ raw: Any) throws {
    let value = try AdobeActionsRequest.Object(raw, at: "outputs.iccProfile", allowed: ["type", "name", "source", "imageMode"])
    let type = try value.fields["type"] == nil ? "standard" : value.string("type")
    guard ["standard", "custom"].contains(type) else { throw AdobeAPIError.invalid("iccProfile.type must be standard or custom.") }
    name = try value.fields["name"] == nil && type == "standard" ? "sRGB IEC61966-2.1" : value.string("name")
    guard name.unicodeScalars.count <= 255 else { throw AdobeAPIError.invalid("Profile name exceeds 255 characters.") }
    if value.fields["imageMode"] != nil {
      guard let mode = DocumentColorMode(rawValue: try value.string("imageMode")),
        (type == "custom" ? [.rgb, .grayscale, .cmyk] : [.rgb, .grayscale]).contains(mode) else { throw AdobeAPIError.invalid("Invalid output ICC imageMode.") }
      imageMode = mode
    } else { imageMode = nil }
    if type == "custom" {
      let source = try value.object("source", allowed: ["url"])
      resource = try AdobeActionsRequest.url(source.string("url"), path: "outputs.iccProfile.source.url", httpsOnly: false)
    } else {
      guard value.fields["source"] == nil else { throw AdobeAPIError.invalid("A standard profile cannot have a source.") }
      _ = try AdobeStandardProfile.named(name)
      resource = nil
    }
  }
  func data(resources: [URL: Data], depth: PixelDepth) throws -> Data {
    let bytes: Data
    if let resource {
      guard let data = resources[resource], data.count <= ICCProfile.maximumBytes else { throw AdobeAPIError.invalid("Custom output ICC is missing or exceeds 4 MiB.") }
      bytes = data
    } else {
      bytes = try AdobeStandardProfile.named(name).data(depth: depth)
    }
    let mode = try ProofSettings.mode(of: bytes)
    guard mode != .lab, imageMode == nil || imageMode == mode else { throw AdobeAPIError.invalid("Output ICC components do not match imageMode.") }
    try NativeModeProfile.validate(bytes, mode: mode, depth: depth)
    return bytes
  }
  func convert(_ document: CraftDocument, resources: [URL: Data], rasterOutput: Bool) throws -> CraftDocument {
    let profile = try data(resources: resources, depth: document.depth)
    var request = ColorProfileRequest(.convert, profile: profile)
    let destination = try ProofSettings.mode(of: profile)
    request.mergeVisible = rasterOutput && ColorProfileInput.needsRasterMerge(document, destination: destination)
    var result = document
    try ColorProfileInput.command(request, in: document).apply(to: &result)
    return result
  }
}

extension AdobeOutputProfile {
  static var schema: [String: Any] {
    ["oneOf": [
      BrushAPI.object(["type": ["type": "string", "const": "standard", "default": "standard"],
        "name": ["type": "string", "enum": AdobeStandardProfile.names, "default": "sRGB IEC61966-2.1"],
        "imageMode": BrushAPI.enumeration(["rgb", "grayscale"])], required: []),
      BrushAPI.object(["type": ["type": "string", "const": "custom"], "name": ["type": "string", "maxLength": 255],
        "imageMode": BrushAPI.enumeration(["rgb", "grayscale", "cmyk"]),
        "source": BrushAPI.object(["url": ["type": "string", "format": "uri"]], required: ["url"])], required: ["type", "name", "source"])
    ]]
  }
}
