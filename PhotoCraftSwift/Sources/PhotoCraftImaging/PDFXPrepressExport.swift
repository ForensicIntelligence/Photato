@preconcurrency import ColorSync
import Compression
import CoreGraphics
import Foundation
import PhotoCraftCore

public enum PDFXStandard: String, Codable, CaseIterable, Sendable {
  case pdf14 = "PDF 1.4"
  case pdfX1a2001 = "PDF/X-1a:2001"
  case pdfX4 = "PDF/X-4"

  public var versionHeader: String {
    switch self {
    case .pdf14, .pdfX1a2001: return "%PDF-1.4"
    case .pdfX4: return "%PDF-1.6"
    }
  }

  public var gtsVersionString: String? {
    switch self {
    case .pdf14: return nil
    case .pdfX1a2001: return "PDF/X-1a:2001"
    case .pdfX4: return "PDF/X-4"
    }
  }
}

public struct PDFXExportOptions: Equatable, Sendable {
  public var standard: PDFXStandard
  public var dpi: Double
  public var bleedMillimeters: Double
  public var outputConditionIdentifier: String
  public var outputConditionInfo: String
  public var destinationProfile: Data?
  public var renderingIntent: ModeRenderingIntent
  public var blackPointCompensation: Bool
  public var documentTitle: String

  public init(
    standard: PDFXStandard = .pdfX1a2001,
    dpi: Double = 300.0,
    bleedMillimeters: Double = 3.0,
    outputConditionIdentifier: String = "CGATS TR 001",
    outputConditionInfo: String = "U.S. Web Coated (SWOP) v2",
    destinationProfile: Data? = nil,
    renderingIntent: ModeRenderingIntent = .relativeColorimetric,
    blackPointCompensation: Bool = true,
    documentTitle: String = "Photato Prepress Output"
  ) {
    self.standard = standard
    self.dpi = dpi
    self.bleedMillimeters = bleedMillimeters
    self.outputConditionIdentifier = outputConditionIdentifier
    self.outputConditionInfo = outputConditionInfo
    self.destinationProfile = destinationProfile
    self.renderingIntent = renderingIntent
    self.blackPointCompensation = blackPointCompensation
    self.documentTitle = documentTitle
  }
}

/// Press-ready PDF/X-1a:2001 & PDF/X-4 exporter using Apple ColorSync 3D CLUT transforms.
public enum PDFXPrepressExport {
  public static func export(surface: Surface, sourceProfile: Data? = nil, options: PDFXExportOptions = .init()) throws -> Data {
    let w = surface.width
    let h = surface.height
    guard w > 0, h > 0 else {
      throw CraftError.invalid("PDF/X export requires a non-empty surface.")
    }

    let rgba8 = try surface.rgbaData(depth: .u8)
    let srcICC = try sourceProfile ?? NativeModeProfile.standard(.rgb, depth: .u8)
    let dstICC: Data
    if let custom = options.destinationProfile {
      dstICC = custom
    } else if options.standard == .pdfX1a2001 {
      dstICC = try NativeModeProfile.standard(.cmyk, depth: .u8)
    } else {
      dstICC = srcICC
    }

    let isCMYK = options.standard == .pdfX1a2001 || (dstICC.count >= 20 && String(decoding: dstICC[16..<20], as: UTF8.self) == "CMYK")
    let rawPixels: Data
    if isCMYK {
      rawPixels = try convertRGBA8ToCMYK8(
        rgba8: rgba8,
        pixelCount: w * h,
        sourceProfile: srcICC,
        destinationCMYKProfile: dstICC,
        intent: options.renderingIntent,
        bpc: options.blackPointCompensation
      )
    } else {
      var rgb = Data(capacity: w * h * 3)
      rgba8.withUnsafeBytes { ptr in
        let b = ptr.bindMemory(to: UInt8.self)
        for i in 0..<(w * h) {
          let base = i * 4
          let a = Int(b[base + 3])
          let inv = 255 - a
          rgb.append(UInt8((Int(b[base]) * a + 255 * inv + 127) / 255))
          rgb.append(UInt8((Int(b[base + 1]) * a + 255 * inv + 127) / 255))
          rgb.append(UInt8((Int(b[base + 2]) * a + 255 * inv + 127) / 255))
        }
      }
      rawPixels = rgb
    }

    let compressedImg = try zlibDeflate(rawPixels)
    let compressedICC = try zlibDeflate(dstICC)

    let dpi = max(1.0, options.dpi)
    let trimW = Double(w) * 72.0 / dpi
    let trimH = Double(h) * 72.0 / dpi
    let bleedPt = max(0.0, options.bleedMillimeters) * 72.0 / 25.4
    let mediaW = trimW + bleedPt * 2.0
    let mediaH = trimH + bleedPt * 2.0

    let content = String(
      format: "q %.4f 0 0 %.4f %.4f %.4f cm /Im0 Do Q\n",
      trimW, trimH, bleedPt, bleedPt
    )

    let colorSpaceDecl = isCMYK ? "/DeviceCMYK" : "[/ICCBased 6 0 R]"
    let iccN = isCMYK ? 4 : 3
    let safeTitle = escapePDFString(options.documentTitle)
    let safeCondID = escapePDFString(options.outputConditionIdentifier)
    let safeCondInfo = escapePDFString(options.outputConditionInfo)

    var pdf = Data()
    var offsets = Array(repeating: 0, count: 9)

    func appendStr(_ s: String) { pdf.append(contentsOf: s.utf8) }
    appendStr("\(options.standard.versionHeader)\n")
    pdf.append(contentsOf: [0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A])

    // 1: Catalog
    offsets[1] = pdf.count
    if options.standard == .pdf14 {
      appendStr("1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n")
    } else {
      appendStr("1 0 obj\n<< /Type /Catalog /Pages 2 0 R /OutputIntents [7 0 R] >>\nendobj\n")
    }

    // 2: Pages
    offsets[2] = pdf.count
    appendStr("2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n")

    // 3: Page with MediaBox, BleedBox, TrimBox
    offsets[3] = pdf.count
    appendStr(String(
      format: "3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %.4f %.4f] /BleedBox [0 0 %.4f %.4f] /TrimBox [%.4f %.4f %.4f %.4f] /Resources << /XObject << /Im0 4 0 R >> >> /Contents 5 0 R >>\nendobj\n",
      mediaW, mediaH, mediaW, mediaH, bleedPt, bleedPt, bleedPt + trimW, bleedPt + trimH
    ))

    // 4: Image XObject
    offsets[4] = pdf.count
    appendStr("4 0 obj\n<< /Type /XObject /Subtype /Image /Width \(w) /Height \(h) /ColorSpace \(colorSpaceDecl) /BitsPerComponent 8 /Filter /FlateDecode /Length \(compressedImg.count) >>\nstream\n")
    pdf.append(compressedImg)
    appendStr("\nendstream\nendobj\n")

    // 5: Page Content Stream
    offsets[5] = pdf.count
    appendStr("5 0 obj\n<< /Length \(content.utf8.count) >>\nstream\n\(content)endstream\nendobj\n")

    // 6: DestOutputProfile ICC Stream
    offsets[6] = pdf.count
    appendStr("6 0 obj\n<< /N \(iccN) /Filter /FlateDecode /Length \(compressedICC.count) >>\nstream\n")
    pdf.append(compressedICC)
    appendStr("\nendstream\nendobj\n")

    // 7: OutputIntent (GTS_PDFX)
    offsets[7] = pdf.count
    appendStr("7 0 obj\n<< /Type /OutputIntent /S /GTS_PDFX /OutputConditionIdentifier (\(safeCondID)) /Info (\(safeCondInfo)) /RegistryName (http://www.color.org) /DestOutputProfile 6 0 R >>\nendobj\n")

    // 8: Info dictionary (PDF/X required keys: Title, Trapped, GTS_PDFXVersion)
    offsets[8] = pdf.count
    let gtsEntry = options.standard.gtsVersionString.map { " /GTS_PDFXVersion (\($0))" } ?? ""
    appendStr("8 0 obj\n<< /Title (\(safeTitle)) /Creator (Photato Prepress Engine) /Producer (Photato ColorSync PDF/X) /Trapped /False\(gtsEntry) >>\nendobj\n")

    let xrefPos = pdf.count
    appendStr("xref\n0 9\n0000000000 65535 f \n")
    for i in 1...8 {
      appendStr(String(format: "%010d 00000 n \n", offsets[i]))
    }
    appendStr("trailer\n<< /Size 9 /Root 1 0 R /Info 8 0 R >>\nstartxref\n\(xrefPos)\n%%EOF\n")
    return pdf
  }

  private static func convertRGBA8ToCMYK8(
    rgba8: Data,
    pixelCount: Int,
    sourceProfile: Data,
    destinationCMYKProfile: Data,
    intent: ModeRenderingIntent,
    bpc: Bool
  ) throws -> Data {
    // Flatten alpha onto white first
    var rgb = [UInt8](repeating: 0, count: pixelCount * 3)
    rgba8.withUnsafeBytes { ptr in
      let b = ptr.bindMemory(to: UInt8.self)
      for i in 0..<pixelCount {
        let base = i * 4
        let a = Int(b[base + 3])
        let inv = 255 - a
        rgb[i * 3] = UInt8((Int(b[base]) * a + 255 * inv + 127) / 255)
        rgb[i * 3 + 1] = UInt8((Int(b[base + 1]) * a + 255 * inv + 127) / 255)
        rgb[i * 3 + 2] = UInt8((Int(b[base + 2]) * a + 255 * inv + 127) / 255)
      }
    }

    let proof = try ProofTransform(sourceProfile, destinationCMYKProfile, intent: intent, bpc: bpc)
    var cmyk = [UInt8](repeating: 0, count: pixelCount * 4)
    let ok = rgb.withUnsafeMutableBytes { srcPtr in
      cmyk.withUnsafeMutableBytes { dstPtr in
        ColorSyncTransformConvert(
          proof.transform,
          pixelCount,
          1,
          dstPtr.baseAddress!,
          kColorSync8BitInteger,
          0,
          pixelCount * 4,
          srcPtr.baseAddress!,
          kColorSync8BitInteger,
          0,
          pixelCount * 3,
          nil
        )
      }
    }
    guard ok else {
      throw CraftError.unsupported("ColorSync RGB-to-CMYK transform failed during PDF/X export.")
    }
    return Data(cmyk)
  }

  private static func escapePDFString(_ raw: String) -> String {
    raw.replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "(", with: "\\(")
      .replacingOccurrences(of: ")", with: "\\)")
  }

  private static func zlibDeflate(_ input: Data) throws -> Data {
    // Standard RFC 1950 zlib stream (2-byte header + raw deflate + Adler-32 checksum)
    let rawDeflate: Data = try input.withUnsafeBytes { srcBuf in
      let cap = max(64, input.count + input.count / 10 + 64)
      var dst = [UInt8](repeating: 0, count: cap)
      let written = compression_encode_buffer(
        &dst, cap,
        srcBuf.bindMemory(to: UInt8.self).baseAddress!, input.count,
        nil, COMPRESSION_ZLIB
      )
      guard written > 0 else {
        throw CraftError.invalid("FlateDecode compression failed.")
      }
      return Data(dst.prefix(written))
    }
    // Adler-32 checksum
    var s1: UInt32 = 1
    var s2: UInt32 = 0
    for byte in input {
      s1 = (s1 + UInt32(byte)) % 65521
      s2 = (s2 + s1) % 65521
    }
    let adler = (s2 << 16) | s1
    var out = Data([0x78, 0x9C])
    out.append(rawDeflate)
    var be = adler.bigEndian
    withUnsafeBytes(of: &be) { out.append(contentsOf: $0) }
    return out
  }
}
