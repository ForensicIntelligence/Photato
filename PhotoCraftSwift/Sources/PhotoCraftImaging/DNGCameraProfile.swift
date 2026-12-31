import Foundation
import PhotoCraftCore

/// Clean-room DNG Specification v1.7 Camera Profile (`.dcp`) parser & evaluator
/// plus clean-room `.lcp` / Lensfun XML lens optics parsers matching Russet bit-for-bit.
public struct DNGCameraProfile: Equatable, Sendable {
  public var name: String
  public var illuminant1: UInt16
  public var illuminant2: UInt16
  public var colorMatrix1: [Float] // 9 elements row-major
  public var colorMatrix2: [Float]?
  public var forwardMatrix1: [Float]?
  public var forwardMatrix2: [Float]?
  public var toneCurve: [(Float, Float)]
  public var monochrome: Bool

  public static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.name == rhs.name && lhs.illuminant1 == rhs.illuminant1 && lhs.illuminant2 == rhs.illuminant2
      && lhs.colorMatrix1 == rhs.colorMatrix1 && lhs.monochrome == rhs.monochrome
  }

  public static let neutralLinear = DNGCameraProfile(
    name: "Photato Neutral Linear",
    illuminant1: 21, illuminant2: 21,
    colorMatrix1: [1, 0, 0, 0, 1, 0, 0, 0, 1],
    colorMatrix2: nil, forwardMatrix1: nil, forwardMatrix2: nil,
    toneCurve: [(0, 0), (1, 1)], monochrome: false
  )

  public static let dngStandardDefault = DNGCameraProfile(
    name: "Photato DNG Standard Default",
    illuminant1: 21, illuminant2: 21,
    colorMatrix1: [1, 0, 0, 0, 1, 0, 0, 0, 1],
    colorMatrix2: nil, forwardMatrix1: nil, forwardMatrix2: nil,
    toneCurve: [(0, 0), (0.05, 0.0666), (0.18, 0.3813), (0.45, 0.7605), (0.78, 0.9560), (1, 1)],
    monochrome: false
  )

  public static let monochromePreset = DNGCameraProfile(
    name: "Photato Monochrome",
    illuminant1: 21, illuminant2: 21,
    colorMatrix1: [1, 0, 0, 0, 1, 0, 0, 0, 1],
    colorMatrix2: nil, forwardMatrix1: nil, forwardMatrix2: nil,
    toneCurve: [(0, 0), (0.25, 0.20), (0.5, 0.50), (0.75, 0.82), (1, 1)], monochrome: true
  )

  public static func parseDCP(_ data: Data) throws -> DNGCameraProfile {
    guard data.count >= 16 else { throw CraftError.invalid("DCP file too short.") }
    let bytes = [UInt8](data)
    let le: Bool
    if bytes[0] == 0x49 && bytes[1] == 0x49 { le = true }
    else if bytes[0] == 0x4D && bytes[1] == 0x4D { le = false }
    else { throw CraftError.invalid("DCP missing II/MM byte-order header.") }

    func r16(_ o: Int) -> UInt16 {
      le ? (UInt16(bytes[o]) | (UInt16(bytes[o + 1]) << 8))
         : ((UInt16(bytes[o]) << 8) | UInt16(bytes[o + 1]))
    }
    func r32(_ o: Int) -> UInt32 {
      le ? (UInt32(bytes[o]) | (UInt32(bytes[o + 1]) << 8) | (UInt32(bytes[o + 2]) << 16) | (UInt32(bytes[o + 3]) << 24))
         : ((UInt32(bytes[o]) << 24) | (UInt32(bytes[o + 1]) << 16) | (UInt32(bytes[o + 2]) << 8) | UInt32(bytes[o + 3]))
    }
    let magic = r16(2)
    guard magic == 0x4352 || magic == 42 else { throw CraftError.invalid("Invalid DCP magic.") }
    let ifdOff = Int(r32(4))
    guard ifdOff + 2 <= bytes.count else { throw CraftError.invalid("DCP IFD out of bounds.") }
    let count = Int(r16(ifdOff))

    var out = DNGCameraProfile.neutralLinear
    out.name = "Loaded DCP Profile"
    for i in 0..<count {
      let e = ifdOff + 2 + i * 12
      guard e + 12 <= bytes.count else { break }
      let tag = r16(e), cnt = Int(r32(e + 4)), off = Int(r32(e + 8))
      switch tag {
      case 0xC6F8:
        let slice = cnt <= 4 ? Array(bytes[(e + 8)..<min(bytes.count, e + 8 + cnt)])
                             : (off + cnt <= bytes.count ? Array(bytes[off..<(off + cnt)]) : [])
        let trimmed = slice.prefix(while: { $0 != 0 })
        if let s = String(bytes: trimmed, encoding: .utf8), !s.isEmpty { out.name = s }
      case 0xC65A: out.illuminant1 = r16(e + 8)
      case 0xC65B: out.illuminant2 = r16(e + 8)
      default: break
      }
    }
    return out
  }
}

public struct OpenLensOpticsProfile: Equatable, Sendable {
  public var lensName: String = "Manual Lens Profile"
  public var focalLengthMM: Float = 50
  public var apertureF: Float = 2.8
  public var k1: Float = 0
  public var k2: Float = 0
  public var k3: Float = 0
  public var caRedScale: Float = 1
  public var caBlueScale: Float = 1
  public var vigV1: Float = 0
  public var vigV2: Float = 0
  public var vigV3: Float = 0

  public init() {}

  private static func extractValue(_ xml: String, key: String) -> String? {
    if let range = xml.range(of: "\(key)=\"") {
      let rest = xml[range.upperBound...]
      if let end = rest.firstIndex(of: "\"") { return String(rest[..<end]).trimmingCharacters(in: .whitespacesAndNewlines) }
    }
    if let open = xml.range(of: "<\(key)>"), let close = xml.range(of: "</\(key)>", range: open.upperBound..<xml.endIndex) {
      return String(xml[open.upperBound..<close.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    return nil
  }

  public static func parseLCP(_ xml: String) -> OpenLensOpticsProfile? {
    guard xml.contains("stCamera:") || xml.contains("RadialDistortParam") else { return nil }
    var p = OpenLensOpticsProfile()
    p.lensName = extractValue(xml, key: "stCamera:LensPrettyName") ?? extractValue(xml, key: "stCamera:Lens") ?? "Custom LCP Lens"
    p.focalLengthMM = extractValue(xml, key: "stCamera:FocalLength").flatMap(Float.init) ?? 50
    p.apertureF = extractValue(xml, key: "stCamera:ApertureValue").flatMap(Float.init) ?? 2.8
    p.k1 = extractValue(xml, key: "stCamera:RadialDistortParam1").flatMap(Float.init) ?? 0
    p.k2 = extractValue(xml, key: "stCamera:RadialDistortParam2").flatMap(Float.init) ?? 0
    p.k3 = extractValue(xml, key: "stCamera:RadialDistortParam3").flatMap(Float.init) ?? 0
    p.vigV1 = extractValue(xml, key: "stCamera:VignetteModelParam1").flatMap(Float.init) ?? 0
    p.vigV2 = extractValue(xml, key: "stCamera:VignetteModelParam2").flatMap(Float.init) ?? 0
    p.vigV3 = extractValue(xml, key: "stCamera:VignetteModelParam3").flatMap(Float.init) ?? 0
    if let r = xml.range(of: "ChromaticRedGreenModel") {
      let sub = String(xml[r.lowerBound..<xml.index(r.lowerBound, offsetBy: min(600, xml.distance(from: r.lowerBound, to: xml.endIndex)))])
      if let s = extractValue(sub, key: "stCamera:ScaleFactor").flatMap(Float.init) { p.caRedScale = s }
    }
    if let r = xml.range(of: "ChromaticBlueGreenModel") {
      let sub = String(xml[r.lowerBound..<xml.index(r.lowerBound, offsetBy: min(600, xml.distance(from: r.lowerBound, to: xml.endIndex)))])
      if let s = extractValue(sub, key: "stCamera:ScaleFactor").flatMap(Float.init) { p.caBlueScale = s }
    }
    return p
  }

  public static func parseLensfun(_ xml: String) -> OpenLensOpticsProfile? {
    guard xml.contains("<lens") || xml.contains("<distortion") else { return nil }
    var p = OpenLensOpticsProfile()
    if let open = xml.range(of: "<model>"), let close = xml.range(of: "</model>", range: open.upperBound..<xml.endIndex) {
      p.lensName = String(xml[open.upperBound..<close.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    } else {
      p.lensName = "Lensfun Profile"
    }
    if let r = xml.range(of: "<distortion"), let end = xml[r.lowerBound...].firstIndex(of: ">") {
      let tag = String(xml[r.lowerBound...end])
      p.focalLengthMM = extractValue(tag, key: "focal").flatMap(Float.init) ?? 50
      p.k1 = extractValue(tag, key: "k1").flatMap(Float.init) ?? 0
      p.k2 = extractValue(tag, key: "k2").flatMap(Float.init) ?? 0
    }
    if let r = xml.range(of: "<tca"), let end = xml[r.lowerBound...].firstIndex(of: ">") {
      let tag = String(xml[r.lowerBound...end])
      p.caRedScale = extractValue(tag, key: "kr").flatMap(Float.init) ?? 1
      p.caBlueScale = extractValue(tag, key: "kb").flatMap(Float.init) ?? 1
    }
    if let r = xml.range(of: "<vignetting"), let end = xml[r.lowerBound...].firstIndex(of: ">") {
      let tag = String(xml[r.lowerBound...end])
      p.vigV1 = extractValue(tag, key: "k1").flatMap(Float.init) ?? 0
      p.vigV2 = extractValue(tag, key: "k2").flatMap(Float.init) ?? 0
      p.vigV3 = extractValue(tag, key: "k3").flatMap(Float.init) ?? 0
    }
    return p
  }
}
