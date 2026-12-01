import Foundation

public enum BlendIfChannel: String, Codable, CaseIterable, Sendable {
  case gray, red, green, blue
}

/// The two halves of the black and white sliders, in the PSD 0–255 domain.
public struct BlendIfRange: Codable, Equatable, Sendable {
  public var blackStart: UInt8
  public var blackEnd: UInt8
  public var whiteStart: UInt8
  public var whiteEnd: UInt8

  public init(blackStart: UInt8 = 0, blackEnd: UInt8 = 0,
    whiteStart: UInt8 = 255, whiteEnd: UInt8 = 255) {
    self.blackStart = blackStart
    self.blackEnd = blackEnd
    self.whiteStart = whiteStart
    self.whiteEnd = whiteEnd
  }

  public static let full = Self()

  public func validate() throws {
    guard blackStart <= blackEnd, blackEnd <= whiteStart, whiteStart <= whiteEnd else {
      throw CraftError.invalid("Blend If range endpoints must be in ascending order.")
    }
  }
}

public struct BlendIfBand: Codable, Equatable, Sendable {
  public var thisLayer: BlendIfRange
  public var underlyingLayer: BlendIfRange

  public init(thisLayer: BlendIfRange = .full, underlyingLayer: BlendIfRange = .full) {
    self.thisLayer = thisLayer
    self.underlyingLayer = underlyingLayer
  }

  public static let full = Self()
}

public struct BlendIfSettings: Codable, Equatable, Sendable {
  package static let archiveVersion = 127
  public var gray: BlendIfBand?
  public var red: BlendIfBand?
  public var green: BlendIfBand?
  public var blue: BlendIfBand?

  public init() {}

  public subscript(_ channel: BlendIfChannel) -> BlendIfBand {
    get {
      switch channel {
      case .gray: gray ?? .full
      case .red: red ?? .full
      case .green: green ?? .full
      case .blue: blue ?? .full
      }
    }
    set {
      let band = newValue == .full ? nil : newValue
      switch channel {
      case .gray: gray = band
      case .red: red = band
      case .green: green = band
      case .blue: blue = band
      }
    }
  }

  public var isDefault: Bool { BlendIfChannel.allCases.allSatisfy { self[$0] == .full } }

  /// Normalize the public JSON shape while rejecting misspelled controls.
  static func normalizedJSON(_ value: Any) throws -> [String: Any] {
    guard let channels = value as? [String: Any] else {
      throw CraftError.invalid("Blend If must be a channel object.")
    }
    let rangeDefaults = ["blackStart": 0, "blackEnd": 0, "whiteStart": 255, "whiteEnd": 255]
    var output: [String: Any] = [:]
    for (key, entry) in channels {
      guard BlendIfChannel(rawValue: key) != nil else { throw CraftError.invalid("Unknown Blend If channel.") }
      if entry is NSNull { continue }
      guard let band = entry as? [String: Any], Set(band.keys).isSubset(of: ["thisLayer", "underlyingLayer"]) else {
        throw CraftError.invalid("Unknown Blend If range.")
      }
      var sides: [String: Any] = [:]
      for side in ["thisLayer", "underlyingLayer"] {
        var range: [String: Any] = rangeDefaults
        if let value = band[side] {
          guard let parameters = value as? [String: Any], Set(parameters.keys).isSubset(of: Set(rangeDefaults.keys)) else {
            throw CraftError.invalid("Unknown Blend If endpoint.")
          }
          range.merge(parameters) { _, new in new }
        }
        sides[side] = range
      }
      output[key] = sides
    }
    return output
  }

  public func validate(in document: CraftDocument? = nil) throws {
    for channel in BlendIfChannel.allCases {
      try self[channel].thisLayer.validate()
      try self[channel].underlyingLayer.validate()
    }
    if let document, !isDefault,
      document.colorMode != .rgb || document.inkMode != nil || document.restrictedMode != nil {
      throw CraftError.unsupported("Blend If ranges currently require an RGB document.")
    }
  }
}

extension CraftDocument {
  package var requiresBlendIfArchive: Bool {
    if layers.contains(where: { layer in
      layer.style?.blendIf != nil || layer.videoKeyframes?.contains(where: { $0.style?.blendIf != nil }) == true
    }) { return true }
    if animation?.frames.contains(where: { $0.layers.contains(where: { $0.style?.blendIf != nil }) }) == true {
      return true
    }
    return layerComps?.comps.contains(where: { $0.layers.contains(where: { $0.appearance?.style?.blendIf != nil }) }) == true
      || layerComps?.lastDocumentState?.contains(where: { $0.appearance?.style?.blendIf != nil }) == true
  }
}
