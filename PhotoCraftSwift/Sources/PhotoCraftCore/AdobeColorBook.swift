import Foundation

/// Adobe Color Book (`.acb` `8BCB` v1) spot & process color library codec + built-in open-source
/// spot libraries (RAL Classic, Open Color, Freetone-style studio inks).
public struct AdobeColorBookEntry: Codable, Equatable, Sendable {
  public var name: String
  public var code: String
  public var rgb: SIMD3<UInt8>
  public var colorSpace: ColorSpace
  public var rawComponents: [UInt8]
  public var isSpot: Bool

  public enum ColorSpace: UInt16, Codable, Equatable, Sendable {
    case rgb = 0
    case cmyk = 2
    case lab = 7
  }

  public init(name: String, code: String, rgb: SIMD3<UInt8>, colorSpace: ColorSpace = .rgb,
    rawComponents: [UInt8]? = nil, isSpot: Bool = true) {
    self.name = name
    self.code = code
    self.rgb = rgb
    self.colorSpace = colorSpace
    self.rawComponents = rawComponents ?? [rgb.x, rgb.y, rgb.z]
    self.isSpot = isSpot
  }
}

public struct AdobeColorBook: Codable, Equatable, Sendable {
  public var bookID: UInt16
  public var title: String
  public var prefix: String
  public var postfix: String
  public var description: String
  public var pageSize: UInt16
  public var pageOffset: UInt16
  public var colorSpace: AdobeColorBookEntry.ColorSpace
  public var isSpotBook: Bool
  public var entries: [AdobeColorBookEntry]

  public init(bookID: UInt16, title: String, prefix: String = "", postfix: String = "",
    description: String = "", pageSize: UInt16 = 7, pageOffset: UInt16 = 3,
    colorSpace: AdobeColorBookEntry.ColorSpace = .rgb, isSpotBook: Bool = true,
    entries: [AdobeColorBookEntry]) {
    self.bookID = bookID
    self.title = title
    self.prefix = prefix
    self.postfix = postfix
    self.description = description
    self.pageSize = pageSize
    self.pageOffset = pageOffset
    self.colorSpace = colorSpace
    self.isSpotBook = isSpotBook
    self.entries = entries
  }

  private static func stripAdobeLocKey(_ raw: String) -> String {
    if raw.hasPrefix("$$$/"), let eq = raw.firstIndex(of: "=") {
      return String(raw[raw.index(after: eq)...])
    }
    return raw
  }

  private static func labByteToSRGB(_ lByte: UInt8, _ aByte: UInt8, _ bByte: UInt8) -> SIMD3<UInt8> {
    let L = Double(lByte) * 100.0 / 255.0
    let a = Double(aByte) - 128.0
    let b = Double(bByte) - 128.0
    let fy = (L + 16.0) / 116.0
    let fx = fy + a / 500.0
    let fz = fy - b / 200.0
    func finv(_ t: Double) -> Double {
      t > 6.0 / 29.0 ? t * t * t : 3.0 * (6.0 / 29.0) * (6.0 / 29.0) * (t - 4.0 / 29.0)
    }
    // D50 reference white -> Bradford D50-to-D65 -> linear sRGB
    let x50 = 0.96422 * finv(fx), y50 = finv(fy), z50 = 0.82521 * finv(fz)
    let rl = 3.1338561 * x50 - 1.6168667 * y50 - 0.4906146 * z50
    let gl = -0.9787684 * x50 + 1.9161415 * y50 + 0.0334540 * z50
    let bl = 0.0719453 * x50 - 0.2289914 * y50 + 1.4052427 * z50
    func toSRGB(_ u: Double) -> UInt8 {
      let c = min(max(u, 0.0), 1.0)
      let s = c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1.0 / 2.4) - 0.055
      return UInt8(min(max((s * 255.0 + 0.5).rounded(.down), 0.0), 255.0))
    }
    return SIMD3(toSRGB(rl), toSRGB(gl), toSRGB(bl))
  }

  /// Decodes an Adobe Photoshop `.acb` (`8BCB` v1) binary color book.
  public static func decode(_ data: Data) throws -> AdobeColorBook {
    let bytes = [UInt8](data)
    guard bytes.count >= 24,
      bytes[0] == 0x38, bytes[1] == 0x42, bytes[2] == 0x43, bytes[3] == 0x42 else {
      throw CraftError.invalid("Invalid Adobe Color Book (.acb): missing 8BCB signature.")
    }
    var pos = 4
    func readU16() throws -> UInt16 {
      guard pos + 2 <= bytes.count else { throw CraftError.invalid("Truncated .acb file.") }
      defer { pos += 2 }
      return (UInt16(bytes[pos]) << 8) | UInt16(bytes[pos + 1])
    }
    func readU32() throws -> UInt32 {
      guard pos + 4 <= bytes.count else { throw CraftError.invalid("Truncated .acb file.") }
      defer { pos += 4 }
      return (UInt32(bytes[pos]) << 24) | (UInt32(bytes[pos + 1]) << 16)
        | (UInt32(bytes[pos + 2]) << 8) | UInt32(bytes[pos + 3])
    }
    func readUTF16() throws -> String {
      let n = Int(try readU32())
      guard pos + n * 2 <= bytes.count else { throw CraftError.invalid("Truncated .acb string.") }
      var units: [UInt16] = []
      units.reserveCapacity(n)
      for _ in 0..<n { units.append(try readU16()) }
      while units.last == 0 { units.removeLast() }
      return String(decoding: units, as: UTF16.self)
    }

    let version = try readU16()
    guard version == 1 else {
      throw CraftError.unsupported("Unsupported .acb version \(version).")
    }
    let bookID = try readU16()
    let title = stripAdobeLocKey(try readUTF16())
    let prefix = stripAdobeLocKey(try readUTF16())
    let postfix = stripAdobeLocKey(try readUTF16())
    let desc = stripAdobeLocKey(try readUTF16())
    let count = Int(try readU16())
    let pageSize = try readU16()
    let pageOffset = try readU16()
    let csRaw = try readU16()
    let cs = AdobeColorBookEntry.ColorSpace(rawValue: csRaw) ?? .lab
    let nComp = cs == .cmyk ? 4 : 3

    // Check trailing spot identifier ('spfl' = spot, 'proc' = process)
    let isSpotBook: Bool
    if bytes.count >= 8, String(bytes: bytes[(bytes.count - 8)..<(bytes.count - 4)], encoding: .ascii) == "spfl"
      || String(bytes: bytes[(bytes.count - 4)...], encoding: .ascii) == "spfl" {
      isSpotBook = true
    } else {
      isSpotBook = cs == .lab
    }

    var entries: [AdobeColorBookEntry] = []
    entries.reserveCapacity(count)
    for _ in 0..<count {
      let cname = try readUTF16()
      guard pos + 6 + nComp <= bytes.count else { break }
      let code = String(bytes: bytes[pos..<(pos + 6)], encoding: .ascii)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      pos += 6
      let comps = Array(bytes[pos..<(pos + nComp)])
      pos += nComp
      let rgb: SIMD3<UInt8>
      switch cs {
      case .rgb:
        rgb = SIMD3(comps[0], comps[1], comps[2])
      case .cmyk:
        let c = 1.0 - Double(comps[0]) / 255.0
        let m = 1.0 - Double(comps[1]) / 255.0
        let y = 1.0 - Double(comps[2]) / 255.0
        let k = 1.0 - Double(comps[3]) / 255.0
        rgb = SIMD3(
          UInt8(((1.0 - c) * (1.0 - k) * 255.0).rounded()),
          UInt8(((1.0 - m) * (1.0 - k) * 255.0).rounded()),
          UInt8(((1.0 - y) * (1.0 - k) * 255.0).rounded())
        )
      case .lab:
        rgb = labByteToSRGB(comps[0], comps[1], comps[2])
      }
      let fullName = cname.isEmpty ? code : "\(prefix)\(cname)\(postfix)"
      entries.append(AdobeColorBookEntry(name: fullName, code: code, rgb: rgb, colorSpace: cs,
        rawComponents: comps, isSpot: isSpotBook))
    }
    return AdobeColorBook(bookID: bookID, title: title, prefix: prefix, postfix: postfix,
      description: desc, pageSize: pageSize, pageOffset: pageOffset, colorSpace: cs,
      isSpotBook: isSpotBook, entries: entries)
  }

  /// Encodes this color book into Adobe Photoshop `.acb` (`8BCB` v1) binary bytes.
  public func encode() -> Data {
    var out = Data()
    out.append(contentsOf: [0x38, 0x42, 0x43, 0x42]) // "8BCB"
    func putU16(_ v: UInt16) { out.append(UInt8(v >> 8)); out.append(UInt8(v & 0xFF)) }
    func putU32(_ v: UInt32) {
      out.append(UInt8((v >> 24) & 0xFF)); out.append(UInt8((v >> 16) & 0xFF))
      out.append(UInt8((v >> 8) & 0xFF)); out.append(UInt8(v & 0xFF))
    }
    func putUTF16(_ s: String) {
      let units = Array(s.utf16)
      putU32(UInt32(units.count))
      for u in units { putU16(u) }
    }
    putU16(1)
    putU16(bookID)
    putUTF16(title)
    putUTF16(prefix)
    putUTF16(postfix)
    putUTF16(description)
    putU16(UInt16(min(entries.count, 65535)))
    putU16(pageSize)
    putU16(pageOffset)
    putU16(colorSpace.rawValue)
    let nComp = colorSpace == .cmyk ? 4 : 3
    for e in entries.prefix(65535) {
      putUTF16(e.name)
      var codeBytes = Array(e.code.utf8.prefix(6))
      while codeBytes.count < 6 { codeBytes.append(0x20) }
      out.append(contentsOf: codeBytes)
      for i in 0..<nComp {
        out.append(i < e.rawComponents.count ? e.rawComponents[i] : 0)
      }
    }
    out.append(contentsOf: isSpotBook ? [0x73, 0x70, 0x66, 0x6C] : [0x70, 0x72, 0x6F, 0x63])
    return out
  }

  /// Built-in open-source spot color books (royalty-free RAL Classic & Open Studio Spot inks).
  public static let openSourceLibraries: [AdobeColorBook] = [
    AdobeColorBook(
      bookID: 9001, title: "RAL Classic Essentials (Open)", prefix: "RAL ", postfix: "",
      description: "Royalty-free industrial RAL Classic spot color reference book.",
      entries: [
        .init(name: "1003 Signal Yellow", code: "R1003", rgb: SIMD3(249, 168, 0)),
        .init(name: "2004 Pure Orange", code: "R2004", rgb: SIMD3(231, 91, 18)),
        .init(name: "3000 Flame Red", code: "R3000", rgb: SIMD3(175, 43, 30)),
        .init(name: "3020 Traffic Red", code: "R3020", rgb: SIMD3(204, 6, 5)),
        .init(name: "4005 Blue Lilac", code: "R4005", rgb: SIMD3(108, 70, 117)),
        .init(name: "5002 Ultramarine Blue", code: "R5002", rgb: SIMD3(32, 33, 79)),
        .init(name: "5015 Sky Blue", code: "R5015", rgb: SIMD3(34, 113, 179)),
        .init(name: "6005 Moss Green", code: "R6005", rgb: SIMD3(47, 69, 56)),
        .init(name: "6018 Yellow Green", code: "R6018", rgb: SIMD3(87, 166, 57)),
        .init(name: "7016 Anthracite Grey", code: "R7016", rgb: SIMD3(41, 49, 51)),
        .init(name: "9005 Jet Black", code: "R9005", rgb: SIMD3(10, 10, 10)),
        .init(name: "9010 Pure White", code: "R9010", rgb: SIMD3(247, 247, 244)),
      ]
    ),
    AdobeColorBook(
      bookID: 9002, title: "Open Studio Spot Inks (MIT)", prefix: "OPEN ", postfix: " C",
      description: "Open-source studio spot & metallic ink palette (zero proprietary licensing).",
      entries: [
        .init(name: "Crimson 01", code: "OP001", rgb: SIMD3(218, 41, 28)),
        .init(name: "Vermilion 02", code: "OP002", rgb: SIMD3(254, 80, 0)),
        .init(name: "Marigold 03", code: "OP003", rgb: SIMD3(255, 184, 28)),
        .init(name: "Emerald 04", code: "OP004", rgb: SIMD3(0, 150, 94)),
        .init(name: "Teal 05", code: "OP005", rgb: SIMD3(0, 133, 155)),
        .init(name: "Cobalt 06", code: "OP006", rgb: SIMD3(0, 71, 187)),
        .init(name: "Indigo 07", code: "OP007", rgb: SIMD3(75, 48, 106)),
        .init(name: "Magenta 08", code: "OP008", rgb: SIMD3(214, 0, 110)),
        .init(name: "Warm Gold", code: "OPG01", rgb: SIMD3(212, 175, 55)),
        .init(name: "Cool Silver", code: "OPS01", rgb: SIMD3(167, 172, 176)),
      ]
    ),
  ]
}
