import Foundation
import PhotoCraftCore

/// PSD and PSB share the same layer blending-ranges block. A neutral extra
/// slot, commonly present on Photoshop files with transparency, has no effect.
enum PSDBlendIf {
  static func read(_ data: Data, mode: DocumentColorMode) throws -> BlendIfSettings? {
    guard data.count.isMultiple(of: 8) else {
      throw CraftError.invalid("Incomplete PSD layer blending range.")
    }
    let neutral = data.enumerated().allSatisfy { $0.element == ($0.offset % 4 < 2 ? 0 : 255) }
    guard !neutral else { return nil }
    guard mode == .rgb else {
      throw CraftError.unsupported("Editable PSD Blend If ranges currently require RGB.")
    }
    let bytes = Array(data)
    let channels = BlendIfChannel.allCases
    var settings = BlendIfSettings()
    func range(at offset: Int) -> BlendIfRange {
      BlendIfRange(blackStart: bytes[offset], blackEnd: bytes[offset + 1],
        whiteStart: bytes[offset + 2], whiteEnd: bytes[offset + 3])
    }
    for (index, channel) in channels.enumerated() where index < bytes.count / 8 {
      settings[channel] = BlendIfBand(thisLayer: range(at: index * 8), underlyingLayer: range(at: index * 8 + 4))
    }
    guard bytes.dropFirst(channels.count * 8).enumerated().allSatisfy({
      $0.element == ($0.offset % 4 < 2 ? 0 : 255)
    }) else {
      throw CraftError.unsupported("PSD Blend If ranges on extra channels are not yet supported.")
    }
    try settings.validate()
    return settings.isDefault ? nil : settings
  }

  static func write(_ settings: BlendIfSettings?) -> Data {
    guard let settings, !settings.isDefault else { return Data() }
    var data = Data()
    for channel in BlendIfChannel.allCases {
      let band = settings[channel]
      for range in [band.thisLayer, band.underlyingLayer] {
        data.append(contentsOf: [range.blackStart, range.blackEnd, range.whiteStart, range.whiteEnd])
      }
    }
    return data
  }
}
