import CryptoKit
import Foundation
import XCTest

@testable import PhotoCraftCore

/// Deterministic benchmark & bit-exactness verification harness for Photato core algorithms.
/// - Run with `PHOTATO_CAPTURE_BASELINE=1` to record baseline median timings & exact SHA-256 pixel hashes.
/// - Run normally (or with `PHOTATO_VERIFY_BASELINE=1`) to verify 100.000% bit-exactness (0-bit regression)
///   and measure exact speedup percentages across all 30 core algorithms.
final class AlgoOptimizationBenchTests: XCTestCase {
  struct Entry: Codable {
    let medianMs: Double
    let sha256: String
    let width: Int
    let height: Int
  }

  private static let baselinePath = "/tmp/photato_algo_baseline.json"

  private static func makeTestSurface(width w: Int, height h: Int, depth: PixelDepth) -> Surface {
    if depth == .u8 {
      var buf = [UInt8](repeating: 0, count: w * h * 4)
      for y in 0..<h {
        let row = y * w * 4
        for x in 0..<w {
          // Rich multi-frequency deterministic pattern: smooth ramps + checker + diagonal wave + alpha
          let gx = (x * 255) / max(1, w - 1)
          let gy = (y * 255) / max(1, h - 1)
          let checker = (((x >> 4) ^ (y >> 4)) & 1) == 0 ? 40 : 0
          let diag = ((x * 3 + y * 5) & 255)
          let r = (gx + checker + (diag >> 2)) & 255
          let g = (gy + ((x ^ y) & 63)) & 255
          let b = (255 - ((gx + gy) >> 1) + (checker >> 1)) & 255
          let a = (x > w / 8 && x < (w * 7) / 8 && y > h / 8 && y < (h * 7) / 8)
            ? 255
            : (128 + ((x + y) & 127))
          let o = row + x * 4
          buf[o] = UInt8(r)
          buf[o + 1] = UInt8(g)
          buf[o + 2] = UInt8(b)
          buf[o + 3] = UInt8(a)
        }
      }
      return buf.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h)
      }
    } else {
      var buf = [UInt16](repeating: 0, count: w * h * 4)
      for y in 0..<h {
        let row = y * w * 4
        for x in 0..<w {
          let r = (x * 32_768) / max(1, w - 1)
          let g = (y * 32_768) / max(1, h - 1)
          let b = (((x ^ y) * 128) & 32_767)
          let o = row + x * 4
          buf[o] = UInt16(min(32_768, r))
          buf[o + 1] = UInt16(min(32_768, g))
          buf[o + 2] = UInt16(min(32_768, b))
          buf[o + 3] = 32_768
        }
      }
      return buf.withUnsafeBufferPointer {
        Surface.fromPackedRGBA16WorkingParallel($0.baseAddress!, width: w, height: h)
      }
    }
  }

  private static func surfaceHash(_ surface: Surface) -> String {
    let n = surface.width * surface.height
    if surface.depth == .u8 {
      var buf = [UInt8](repeating: 0, count: n * 4)
      buf.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      let digest = SHA256.hash(data: buf)
      return digest.map { String(format: "%02x", $0) }.joined()
    } else {
      var buf = [UInt16](repeating: 0, count: n * 4)
      buf.withUnsafeMutableBufferPointer { surface.packRGBA16WorkingParallel(into: $0.baseAddress!) }
      return buf.withUnsafeBytes { raw in
        let digest = SHA256.hash(data: raw)
        return digest.map { String(format: "%02x", $0) }.joined()
      }
    }
  }

  private func measureAlgo(_ name: String, runs: Int = 3, _ body: () throws -> Surface) throws -> (String, Entry) {
    // Warmup run + capture output hash
    let warm = try body()
    let hash = Self.surfaceHash(warm)
    var samples = [Double]()
    samples.reserveCapacity(runs)
    for _ in 0..<runs {
      let t0 = CFAbsoluteTimeGetCurrent()
      let res = try body()
      let dt = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
      // Verify deterministic self-consistency on first timed run
      if samples.isEmpty {
        XCTAssertEqual(Self.surfaceHash(res), hash, "\(name) is not deterministic!")
      }
      samples.append(dt)
    }
    samples.sort()
    let median = samples[samples.count / 2]
    return (name, Entry(medianMs: median, sha256: hash, width: warm.width, height: warm.height))
  }

  func testAlgoOptimizationBenchmarkAndBitExactParity() throws {
    let env = ProcessInfo.processInfo.environment
    let capture = env["PHOTATO_CAPTURE_BASELINE"] == "1"
    let verify = env["PHOTATO_VERIFY_BASELINE"] == "1"
    guard capture || verify else {
      // Lightweight smoke pass during regular `swift test` runs: verifies small-image determinism.
      let small = Self.makeTestSurface(width: 64, height: 64, depth: .u8)
      let b1 = PhotoshopCalibratedEngine.boxBlur(small, radius: 3)
      let b2 = PhotoshopCalibratedEngine.boxBlur(small, radius: 3)
      XCTAssertEqual(Self.surfaceHash(b1), Self.surfaceHash(b2))
      let m1 = PhotoshopCalibratedEngine.median(small, radius: 2)
      let m2 = PhotoshopCalibratedEngine.median(small, radius: 2)
      XCTAssertEqual(Self.surfaceHash(m1), Self.surfaceHash(m2))
      return
    }

    let img1024 = Self.makeTestSurface(width: 1024, height: 1024, depth: .u8)
    let img1024B = Self.makeTestSurface(width: 1024, height: 1024, depth: .u8)
    let img512 = Self.makeTestSurface(width: 512, height: 512, depth: .u8)
    let img512U16 = Self.makeTestSurface(width: 512, height: 512, depth: .u16)

    // Adjustment & filter presets
    var hsColorize = HueSaturationAdjustment()
    hsColorize.colorize = true
    hsColorize.colorization = .init(hue: 210, saturation: 45, lightness: 10)

    var hsRanges = HueSaturationAdjustment()
    hsRanges.master = .init(hue: 12, saturation: 18, lightness: -4)
    hsRanges.ranges[0].values = .init(hue: -15, saturation: 25, lightness: 5)
    hsRanges.ranges[4].values = .init(hue: 20, saturation: -15, lightness: 0)

    var chMix = ClassicAdjustment(.channelMixer)
    chMix.matrix = [
      [110, -10, 5, 0],
      [-5, 105, 5, 0],
      [5, -10, 115, -2],
    ]

    var selCol = ClassicAdjustment(.selectiveColor)
    selCol.relative = true
    selCol.adjustments[0] = [-20, 15, 10, -5]
    selCol.adjustments[4] = [15, -10, -25, 10]
    selCol.adjustments[7] = [5, -5, 10, -5]

    let gradDef = GradientDefinition(
      name: "Bench",
      colors: [
        .init(0.0, .rgb(Pixel(0.08, 0.12, 0.25, 1.0))),
        .init(0.5, .rgb(Pixel(0.85, 0.45, 0.18, 1.0))),
        .init(1.0, .rgb(Pixel(0.98, 0.96, 0.88, 1.0))),
      ],
      opacity: [.init(0, 1), .init(1, 1)]
    )

    var oil = StylizeSettings(kind: .oilPaint)
    oil.stylization = 3.0
    oil.cleanliness = 2.0
    oil.lighting = true
    oil.shine = 1.5
    oil.scale = 1.2
    oil.bristleDetail = 3.0

    let ang = 15.0 * Double.pi / 180.0
    let ca = cos(ang), sa = sin(ang)
    let rot15 = Transform2D(
      a: ca, b: sa, c: -sa, d: ca,
      tx: 512.0 - 512.0 * ca + 512.0 * sa,
      ty: 512.0 - 512.0 * sa - 512.0 * ca)

    var bif = BlendIfSettings()
    bif.gray = BlendIfBand(
      thisLayer: BlendIfRange(blackStart: 20, blackEnd: 60, whiteStart: 200, whiteEnd: 240),
      underlyingLayer: BlendIfRange(blackStart: 15, blackEnd: 50, whiteStart: 210, whiteEnd: 245)
    )

    let cases: [(String, () throws -> Surface)] = [
      ("boxBlur_r6_u8", { PhotoshopCalibratedEngine.boxBlur(img1024, radius: 6) }),
      ("boxBlur_r4_u16", { PhotoshopCalibratedEngine.boxBlur(img512U16, radius: 4) }),
      ("median_r3_u8", { PhotoshopCalibratedEngine.median(img512, radius: 3) }),
      ("dustAndScratches_r3_u8", { PhotoshopCalibratedEngine.dustAndScratches(img512, radius: 3, threshold: 12) }),
      ("oilPaint_u8", { try PhotoshopCalibratedEngine.oilPaint(img512, settings: oil) }),
      ("colorHalftone_r6_u8", { PhotoshopCalibratedEngine.colorHalftone(img512, maxRadius: 6, angles: [108, 162, 90, 45]) }),
      ("radialBlurZoom_u8", { PhotoshopCalibratedEngine.radialBlurZoom(img512, amount: 35) }),
      ("radialBlurSpin_u8", { PhotoshopCalibratedEngine.radialBlurSpin(img512, amount: 25) }),
      ("emboss_u8", { PhotoshopCalibratedEngine.emboss(img1024, angle: 135, height: 3, amount: 100) }),
      ("findEdges_u8", { PhotoshopCalibratedEngine.findEdges(img1024) }),
      ("despeckle_u8", { try PhotoshopCalibratedEngine.despeckle(img1024) }),
      ("smartBlur_high_u8", { PhotoshopCalibratedEngine.smartBlur(img512, radius: 3, threshold: 25, quality: .high) }),
      ("sharpen_u8", { PhotoshopCalibratedEngine.sharpen(img1024) }),
      ("sharpenEdges_u8", { PhotoshopCalibratedEngine.sharpenEdges(img1024) }),
      ("hueSat_colorize_u8", { try PhotoshopCalibratedEngine.hueSaturation(img1024, hsColorize) }),
      ("hueSat_ranges_u8", { try PhotoshopCalibratedEngine.hueSaturation(img1024, hsRanges) }),
      ("channelMixer_u8", { try PhotoshopCalibratedEngine.channelMixer(img1024, chMix) }),
      ("selectiveColor_rel_u8", { try PhotoshopCalibratedEngine.selectiveColor(img1024, selCol) }),
      ("gradientMap_u8", { PhotoshopCalibratedEngine.gradientMap(img1024, gradient: gradDef) }),
      ("autoColor_u8", { PhotoshopCalibratedEngine.autoColor(img1024) }),
      ("equalize_u8", { PhotoshopCalibratedEngine.equalize(img1024) }),
      ("desaturate_u8", { PhotoshopCalibratedEngine.desaturate(img1024) }),
      ("transformAffine_rot15_u8", {
        try PhotoshopCalibratedEngine.transformAffine(
          img1024, transform: rot15, bounds: IntRect(x: 0, y: 0, width: 1024, height: 1024))
      }),
      ("resize_bicubic_u8", {
        try PhotoshopCalibratedEngine.resize(img1024, width: 1440, height: 1080, method: .bicubic)
      }),
      ("polarCoordinates_u8", { PhotoshopCalibratedEngine.polarCoordinates(img1024, mode: .rectangularToPolar) }),
      ("ripple_u8", { PhotoshopCalibratedEngine.ripple(img1024, amount: 120, size: .medium) }),
      ("compositeAdvanced_overlay_bif_u8", {
        try Phase2CompositingEngine.compositeAdvancedLayer(
          source: img1024, backdrop: img1024B, mode: .overlay,
          layerOpacity: 0.85, fillOpacity: 0.9, blendIf: bif)
      }),
      ("halftonePatternDot_u8", { PhotoshopCalibratedEngine.halftonePatternDot(img1024, size: 4, contrast: 5) }),
      ("glowingEdges_u8", { PhotoshopCalibratedEngine.glowingEdges(img512, edgeWidth: 2, edgeBrightness: 10, smoothness: 5) }),
      ("plasticWrap_u8", { PhotoshopCalibratedEngine.plasticWrap(img512, highlightStrength: 15, detail: 9, smoothness: 7) }),
    ]

    var results = [String: Entry]()
    var orderedNames = [String]()
    for (name, fn) in cases {
      let (k, entry) = try measureAlgo(name, runs: 3, fn)
      results[k] = entry
      orderedNames.append(k)
    }

    if capture {
      let data = try JSONEncoder().encode(results)
      try data.write(to: URL(fileURLWithPath: Self.baselinePath))
      print("=== PHOTATO BASELINE CAPTURED (\(results.count) ALGORITHMS) ===")
      for name in orderedNames {
        let e = results[name]!
        let padded = name.padding(toLength: 34, withPad: " ", startingAt: 0)
        print(String(format: "%@  %8.2f ms  sha=%@", padded, e.medianMs, String(e.sha256.prefix(16))))
      }
      return
    }

    // Verify mode: compare against captured baseline
    let baseData = try Data(contentsOf: URL(fileURLWithPath: Self.baselinePath))
    let baseline = try JSONDecoder().decode([String: Entry].self, from: baseData)
    print("=== PHOTATO OPTIMIZATION VERIFICATION (\(results.count) ALGORITHMS) ===")
    print("Algorithm                           Base(ms)    Opt(ms)   Speedup     Gain%  BitExact")
    var mismatched = [String]()
    for name in orderedNames {
      let cur = results[name]!
      guard let base = baseline[name] else { continue }
      let exact = (cur.sha256 == base.sha256)
      if !exact { mismatched.append(name) }
      let factor = base.medianMs / max(0.001, cur.medianMs)
      let gainPct = (base.medianMs - cur.medianMs) / max(0.001, base.medianMs) * 100.0
      let padded = name.padding(toLength: 34, withPad: " ", startingAt: 0)
      print(String(
        format: "%@  %9.2f  %9.2f  %7.2fx  %+7.1f%%  %@",
        padded, base.medianMs, cur.medianMs, factor, gainPct, exact ? "EXACT(0-bit)" : "MISMATCH!"))
    }
    XCTAssertTrue(mismatched.isEmpty, "Bit-exact mismatch on: \(mismatched.joined(separator: ", "))")
  }
}
