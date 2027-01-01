import Foundation
import PhotoCraftCore
import Testing
@testable import PhotoCraft

@Suite("Roadmap Section 3 & 4 Strategic Features")
struct StrategicFeaturesTests {
  @Test("What's New defaults to auto-show on new build and honors don't-show-again")
  func whatsNewDefaultAndSuppression() {
    let suiteName = "photato.test.whatsnew.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    #expect(defaults.bool(forKey: PhotatoWhatsNew.suppressKey) == false)
    #expect(PhotatoWhatsNew.shouldShowAutomatically(defaults: defaults) == true)

    PhotatoWhatsNew.markSeen(defaults: defaults)
    #expect(PhotatoWhatsNew.shouldShowAutomatically(defaults: defaults) == false)

    // Simulating an update to a newer build re-triggers What's New when not suppressed
    defaults.set("1.0.0-1107", forKey: PhotatoWhatsNew.lastSeenBuildKey)
    #expect(PhotatoWhatsNew.shouldShowAutomatically(defaults: defaults) == true)

    // Checking "Don't show this again" suppresses future auto-presentation
    PhotatoWhatsNew.setSuppressed(true, defaults: defaults)
    #expect(PhotatoWhatsNew.shouldShowAutomatically(defaults: defaults) == false)
  }

  @Test("Diagnostics bundle reports system metadata with zero pixel data")
  @MainActor func diagnosticsBundleHasNoPixels() {
    let bundle = PhotatoDiagnostics.buildBundle(store: nil)
    #expect(bundle.contains("Zero Pixel Data"))
    #expect(bundle.contains("Metal GPU:"))
  }

  @Test("WorkflowMacroRecorder exports valid ExtendScript, Python, and curl scripts")
  func workflowMacroExportAllFormats() {
    var rec = WorkflowMacroRecorder()
    rec.record(command: "filter.gaussian_blur", label: "Gaussian Blur", params: ["radius": "3.5"])
    rec.record(command: "adj.levels", label: "Levels", params: ["black": "10", "gamma": "1.1", "white": "245"])

    let jsx = rec.exportExtendScript(appName: "Photato")
    #expect(jsx.contains("applyGaussianBlur(3.5)"))
    #expect(jsx.contains("adjustLevels(10, 245, 1.1, 0, 255)"))

    let py = rec.exportPython()
    #expect(py.contains("requests.post"))
    #expect(py.contains("filter.gaussian_blur"))

    let sh = rec.exportCurl()
    #expect(sh.contains("curl -fsS -X POST"))
    #expect(sh.contains("adj.levels"))
  }

  @Test("Non-destructive RAW and AI Mask Smart Layer recipes preserve source surface")
  func rawAndAiSmartLayersNonDestructive() throws {
    let src = try Surface(width: 8, height: 8, depth: .u8, fill: Pixel(0.4, 0.4, 0.4, 1.0))
    let brighter = try SmartLayerRecipeEngine.developRaw(
      source: src,
      params: RawSmartParameters(exposure: 1.0, contrast: 10.0)
    )
    #expect(brighter.pixel(x: 4, y: 4).r > src.pixel(x: 4, y: 4).r)
    #expect(abs(src.pixel(x: 4, y: 4).r - 0.4) < 0.01)

    let rawMask = try Surface(width: 8, height: 8, depth: .u8, fill: Pixel(0.75, 0.75, 0.75, 1.0))
    let normalMask = try SmartLayerRecipeEngine.refineAiMask(
      rawMask: rawMask,
      params: AiMaskSmartParameters(modelKind: "BiRefNet", threshold: 0.5, invert: false)
    )
    let invertedMask = try SmartLayerRecipeEngine.refineAiMask(
      rawMask: rawMask,
      params: AiMaskSmartParameters(modelKind: "BiRefNet", threshold: 0.5, invert: true)
    )
    #expect(normalMask.pixel(x: 2, y: 2).r > 0.9)
    #expect(invertedMask.pixel(x: 2, y: 2).r < 0.1)
  }

  @Test("Portable .photato-kit round-trips cross-app JSON payloads from Russet")
  func photatoKitCrossAppRoundTrip() throws {
    let russetJSON = """
    {
      "format": "photato-kit",
      "version": 1,
      "sourceApp": "Russet",
      "sourceVersion": "1.0.1",
      "exportedAt": "2027-01-01T00:00:00Z",
      "workspace": { "openAsTabs": false, "dockWidth": 310.0, "showRulers": true, "theme": "spectrum-dark" },
      "shortcuts": { "tool.move": "V", "tool.crop": "C" },
      "brushes": [{ "name": "Ink Pen", "size": 18.0, "hardness": 0.95, "opacity": 1.0, "flow": 0.9 }],
      "actions": [],
      "luts": [{ "name": "Kodak 2383", "path": "/luts/kodak2383.cube" }]
    }
    """.data(using: .utf8)!
    let decoded = try PhotatoKitPackage.decodeJSON(russetJSON)
    #expect(decoded.sourceApp == "Russet")
    #expect(decoded.workspace.openAsTabs == false)
    #expect(decoded.brushes.first?.name == "Ink Pen")

    let reencoded = try decoded.encodeJSON()
    let again = try PhotatoKitPackage.decodeJSON(reencoded)
    #expect(again == decoded)
  }
}
