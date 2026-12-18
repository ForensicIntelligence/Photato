import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PhotoCraftCore
@testable import PhotoCraftImaging

final class AdobeATNTests: XCTestCase {
  private static let atnPath =
    "/Users/johnczlonka/Developer/notadobe/darkhaunted action/Lieveheersbeestje dark and haunted V9.atn"
  private static let oracleDir = "/tmp/darkhaunted_ps_oracle"

  private func loadPNG(_ path: String) throws -> Surface {
    let url = URL(fileURLWithPath: path)
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
      let cg = CGImageSourceCreateImageAtIndex(src, 0, nil)
    else {
      throw CraftError.invalid("Failed to load PNG at \(path)")
    }
    let w = cg.width, h = cg.height
    var raw = [UInt8](repeating: 0, count: w * h * 4)
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
      data: &raw,
      width: w,
      height: h,
      bitsPerComponent: 8,
      bytesPerRow: w * 4,
      space: cs,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    var surf = try Surface(width: w, height: h, depth: .u8, fill: .clear)
    for y in 0..<h {
      for x in 0..<w {
        let o = (y * w + x) * 4
        let a = raw[o + 3]
        if a == 255 {
          surf.setPixel(
            x: x, y: y,
            Pixel(Float(raw[o]) / 255.0, Float(raw[o + 1]) / 255.0, Float(raw[o + 2]) / 255.0, 1.0))
        } else if a == 0 {
          surf.setPixel(x: x, y: y, .clear)
        } else {
          let fa = Float(a) / 255.0
          surf.setPixel(
            x: x, y: y,
            Pixel(
              min(1, Float(raw[o]) / 255.0 / fa),
              min(1, Float(raw[o + 1]) / 255.0 / fa),
              min(1, Float(raw[o + 2]) / 255.0 / fa),
              fa))
        }
      }
    }
    return surf
  }

  private func savePNG(_ surface: Surface, to path: String) throws {
    let w = surface.width, h = surface.height
    var raw = [UInt8](repeating: 0, count: w * h * 4)
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        let o = (y * w + x) * 4
        let a = UInt8(min(255, max(0, Int((unit(p.a) * 255).rounded()))))
        let fa = Float(a) / 255.0
        raw[o] = UInt8(min(255, max(0, Int((unit(p.r) * fa * 255).rounded()))))
        raw[o + 1] = UInt8(min(255, max(0, Int((unit(p.g) * fa * 255).rounded()))))
        raw[o + 2] = UInt8(min(255, max(0, Int((unit(p.b) * fa * 255).rounded()))))
        raw[o + 3] = a
      }
    }
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
      data: &raw, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
      space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let cg = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(
      URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, cg, nil)
    CGImageDestinationFinalize(dest)
  }

  private struct DiffStats {
    let exactPct: Double
    let le1Pct: Double
    let le2Pct: Double
    let mae: Double
    let maxErr: Int
  }

  private func diffRGB(_ a: Surface, _ b: Surface) -> DiffStats {
    let w = a.width, h = a.height
    let n = w * h
    var exact = 0, le1 = 0, le2 = 0, sum = 0, maxE = 0
    for y in 0..<h {
      for x in 0..<w {
        let pa = a.pixel(x: x, y: y)
        let pb = b.pixel(x: x, y: y)
        let dr = abs(Int((unit(pa.r) * 255).rounded()) - Int((unit(pb.r) * 255).rounded()))
        let dg = abs(Int((unit(pa.g) * 255).rounded()) - Int((unit(pb.g) * 255).rounded()))
        let db = abs(Int((unit(pa.b) * 255).rounded()) - Int((unit(pb.b) * 255).rounded()))
        let m = max(dr, max(dg, db))
        if m == 0 { exact += 1 }
        if m <= 1 { le1 += 1 }
        if m <= 2 { le2 += 1 }
        sum += dr + dg + db
        if m > maxE { maxE = m }
      }
    }
    return DiffStats(
      exactPct: Double(exact) * 100.0 / Double(n),
      le1Pct: Double(le1) * 100.0 / Double(n),
      le2Pct: Double(le2) * 100.0 / Double(n),
      mae: Double(sum) / Double(n * 3),
      maxErr: maxE
    )
  }

  func testDarkHauntedV9ActionCompatibilityOracle() throws {
    let fm = FileManager.default
    let inputPath = "\(Self.oracleDir)/input_portrait_512.png"
    guard fm.fileExists(atPath: Self.atnPath), fm.fileExists(atPath: inputPath) else {
      return
    }
    let data = try Data(contentsOf: URL(fileURLWithPath: Self.atnPath))
    let set = try AdobeATNSet.parse(data)
    XCTAssertEqual(set.version, 16)
    XCTAssertEqual(set.actions.count, 10)

    let input = try loadPNG(inputPath)
    let cases: [(String, String)] = [
      ("Dark vintage action", "dark_vintage"),
      ("Dark night action", "dark_night"),
      ("Dark action", "dark_action"),
      ("Darker effect action", "darker_effect"),
      ("Ghost action", "ghost"),
      ("Mysterious dark action", "mysterious_dark"),
      ("Reduce noise [select original layer first]", "reduce_noise"),
      ("Sharpness [select original layer first]", "sharpness"),
    ]

    print("\n=== PHOTATO vs ADOBE PHOTOSHOP 27.2.0 (& RUSSET) — Dark & Haunted V9.atn ===")
    for (actionName, slug) in cases {
      guard let action = set.findAction(named: actionName) else {
        XCTFail("Missing action \(actionName)")
        continue
      }
      var doc = try CraftDocument(width: input.width, height: input.height, depth: .u8, name: slug)
      doc.layers[0].content = .raster(input)
      doc.layers[0].background = true

      let t0 = CFAbsoluteTimeGetCurrent()
      let report = PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
        AdobeATNPlayer.play(action, on: &doc)
      }
      try doc.validate()
      let rendered = try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
        try PhotoshopCalibratedRenderer.composite(doc)
      }
      let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0

      try savePNG(rendered, to: "\(Self.oracleDir)/photato_\(slug).png")

      let ps = try loadPNG("\(Self.oracleDir)/ps_\(slug).png")
      let mPS = diffRGB(rendered, ps)
      var russetStr = ""
      let russetPath = "\(Self.oracleDir)/russet_\(slug).png"
      if fm.fileExists(atPath: russetPath) {
        let ru = try loadPNG(russetPath)
        let mRu = diffRGB(rendered, ru)
        russetStr = String(
          format: " | vsRusset: Exact=%6.2f%% <=1=%6.2f%% MAE=%.3f",
          mRu.exactPct, mRu.le1Pct, mRu.mae)
      }
      let line = String(
        format: "%-42s | Lyrs=%2d | %5.1fms | vsPS: Exact=%6.2f%% <=1=%6.2f%% <=2=%6.2f%% MAE=%.3f Max=%2d%@",
        (actionName as NSString).utf8String!,
        doc.layers.count,
        elapsedMs,
        mPS.exactPct,
        mPS.le1Pct,
        mPS.le2Pct,
        mPS.mae,
        mPS.maxErr,
        russetStr
      )
      print(line)
      if !report.warnings.isEmpty {
        print("   warnings: \(report.warnings)")
      }
    }
  }
}
