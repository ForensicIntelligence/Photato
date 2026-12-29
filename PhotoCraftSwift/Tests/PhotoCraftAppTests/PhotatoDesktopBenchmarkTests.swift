import Foundation
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class PhotatoDesktopBenchmarkTests: XCTestCase {
  func testDesktopPhotoshooBenchmark12Live() throws {
    let jsxPath = "/Users/johnczlonka/Desktop/psb/Photoshoo_Benchmark_1.2.jsx"
    guard FileManager.default.fileExists(atPath: jsxPath),
      ProcessInfo.processInfo.environment["PHOTATO_RUN_PSB_BENCHMARK"] == "1"
    else {
      throw XCTSkip("Set PHOTATO_RUN_PSB_BENCHMARK=1 with ~/Desktop/psb present to run the live 196 MP benchmark.")
    }
    let raw = try String(contentsOfFile: jsxPath, encoding: .utf8)
    let origHex = "\\x7E\\x2F\\x44\\x65\\x73\\x6B\\x74\\x6F\\x70\\x2F\\x50\\x68\\x6F\\x74\\x6F\\x73\\x68\\x6F\\x70\\x5F\\x53\\x70\\x65\\x65\\x64\\x5F\\x42\\x65\\x6E\\x63\\x68\\x6D\\x61\\x72\\x6B\\x2F"
    let psbHex = "\\x7E\\x2F\\x44\\x65\\x73\\x6B\\x74\\x6F\\x70\\x2F\\x70\\x73\\x62\\x2F"
    let patched = raw.replacingOccurrences(of: origHex, with: psbHex)
    XCTAssertNotEqual(patched, raw)

    let probePatched = patched.replacingOccurrences(
      of: "while(app[_0xa20f[15]][_0xa20f[14]]> 0)",
      with: "$.writeln('FINAL_DOC=' + app.activeDocument.width.value + 'x' + app.activeDocument.height.value + ' layers=' + app.activeDocument.layers.length + ' top=' + app.activeDocument.layers[0].name); while(app[_0xa20f[15]][_0xa20f[14]]> 0)"
    )

    // Use real DocumentIO.read + real Apple Vision Select Subject (headless alert capture)
    var bridge = PhotatoScriptHost.makeDesktopBridge()
    bridge.onAlert = { _ in }

    let t0 = CFAbsoluteTimeGetCurrent()
    var docs: [PhotoshopScriptDocumentEntry] = []
    var active = 0
    let rep = PhotoshopScriptingEngine.run(
      script: probePatched,
      scriptURL: URL(fileURLWithPath: jsxPath),
      documents: &docs,
      activeIndex: &active,
      bridge: bridge
    )
    let wall = CFAbsoluteTimeGetCurrent() - t0
    print("=== PHOTATO Photoshoo_Benchmark_1.2.jsx RESULT (wall: \(String(format: "%.3f", wall))s) ===")
    print("ok: \(rep.ok), error: \(rep.error ?? "nil"), actionsExecuted: \(rep.actionsExecuted)")
    print("stdout: \(rep.stdout)")
    for a in rep.alerts { print(a) }
    XCTAssertTrue(rep.ok, "Photato benchmark error: \(rep.error ?? "")")
    XCTAssertFalse(rep.alerts.isEmpty, "Expected alert timing summary")
    XCTAssertFalse(rep.alerts.contains { $0.contains("ERROR") || $0.contains("needs a selection") })
    XCTAssertTrue(rep.stdout.contains { $0.contains("FINAL_DOC=14000x14000") && $0.contains("Content-Aware Fill") })
  }
}
