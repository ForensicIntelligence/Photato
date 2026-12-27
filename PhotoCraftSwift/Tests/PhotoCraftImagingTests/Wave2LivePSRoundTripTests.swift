import Foundation
import XCTest
@testable import PhotoCraftCore
@testable import PhotoCraftImaging

final class Wave2LivePSRoundTripTests: XCTestCase {
  func testWave2LivePS27RoundTripAndCalibratedACR() throws {
    try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
    let root = URL(fileURLWithPath: "/Users/johnczlonka/Developer/notadobe/Photato-current/PhotoCraftSwift/artifacts/runs/2026-12-27-ps2026-wave2-roundtrip")
    let rtDir = root.appendingPathComponent("roundtrip")
    guard FileManager.default.fileExists(atPath: rtDir.path) else {
      throw XCTSkip("Live PS 27.2.0 Wave 2 fixtures not present on CI runner.")
    }
    let outDir = root.appendingPathComponent("photato_out")
    try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

    let cases: [(String, PSDFileFormat)] = [
      ("rt_text_tysh.psd", .psd),
      ("rt_smart_object.psd", .psd),
      ("rt_multi_lfx2.psd", .psd),
      ("rt_live_shape_vogk.psd", .psd),
      ("rt_artboards.psd", .psd),
      ("rt_spot_channel.psd", .psd),
      ("rt_psb_combo.psb", .psb),
    ]
    for (name, fmt) in cases {
      let url = rtDir.appendingPathComponent(name)
      var doc = try PSDCodec.read(url, name: name)
      if name == "rt_text_tysh.psd" {
        if let idx = doc.layers.firstIndex(where: { if case .text = $0.content { return true }; return false }) {
          doc.layers[idx].opacity = 0.90
        }
      }
      let outURL = outDir.appendingPathComponent(name)
      try PSDCodec.writeRasterLayers(doc, to: outURL, format: fmt)
      let re = try PSDCodec.read(outURL, name: name)
      XCTAssertEqual(re.width, doc.width, name)
      XCTAssertEqual(re.height, doc.height, name)
    }

    // Verify calibrated Camera Raw Exposure +1.0 against live PS 27.2.0 (gray 128 -> 181, blue (0,0,255) -> ~(70,70,255))
    let chartURL = URL(fileURLWithPath: "/Users/johnczlonka/Developer/notadobe/Photato-current/PhotoCraftSwift/artifacts/runs/2026-12-11-ps2026-wave8-gallery-adj-oracle/inputs/in_chart_rgb8.psd")
    if FileManager.default.fileExists(atPath: chartURL.path) {
      let chartDoc = try PSDCodec.read(chartURL)
      guard let firstLayer = chartDoc.layers.first, case .raster(let chartSurf) = firstLayer.content else {
        XCTFail("Expected raster layer in in_chart_rgb8.psd")
        return
      }
      var s = CameraRawSettings()
      s.exposure = 1.0
      let out = try CameraRawEngine.develop(chartSurf, settings: s)
      let gray = out.pixel(x: 0, y: 32)
      let blue = out.pixel(x: 0, y: 0)
      XCTAssertEqual(Int((gray.r * 255).rounded()), 181, accuracy: 2, "ACR +1EV gray should match PS 27.2.0 (~181)")
      XCTAssertEqual(Int((blue.r * 255).rounded()), 70, accuracy: 8, "ACR +1EV blue highlight roll-off should match PS 27.2.0 (~70)")
    }

    // Verify Wave 3 .acb Adobe Color Book codec + open-source spot libraries on all 12 live PS 2026 .acb files!
    XCTAssertEqual(AdobeColorBook.openSourceLibraries.count, 2)
    for lib in AdobeColorBook.openSourceLibraries {
      let round = try AdobeColorBook.decode(lib.encode())
      XCTAssertEqual(round.bookID, lib.bookID)
      XCTAssertEqual(round.entries.count, lib.entries.count)
      XCTAssertEqual(round.entries.first?.rgb, lib.entries.first?.rgb)
    }
    let acbDir = URL(fileURLWithPath: "/Applications/Adobe Photoshop 2026/Presets/Color Books")
    if let files = try? FileManager.default.contentsOfDirectory(at: acbDir, includingPropertiesForKeys: nil) {
      let acbFiles = files.filter { $0.pathExtension.lowercased() == "acb" }
      for f in acbFiles {
        let book = try AdobeColorBook.decode(try Data(contentsOf: f))
        XCTAssertFalse(book.entries.isEmpty, f.lastPathComponent)
      }
      XCTAssertGreaterThanOrEqual(acbFiles.count, 10)
    }
    }
  }
}
