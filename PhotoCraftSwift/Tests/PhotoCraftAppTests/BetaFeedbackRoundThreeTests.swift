import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class BetaFeedbackRoundThreeTests: XCTestCase {
  @MainActor func testVersionAndUpdatesUseBuildNumberAndValidateTheFeed() throws {
    let installed = try XCTUnwrap(PhotatoBuildIdentity(information: build("0.3.0", "1015")))
    XCTAssertEqual(installed.displayName, "Version 0.3.0 (build 1015)")
    let equal = try PropertyListSerialization.data(fromPropertyList: build("0.3.1", "1015"), format: .xml, options: 0)
    XCTAssertNil(try PhotatoUpdates.latestBuild(from: equal, installed: installed))
    let newer = try PropertyListSerialization.data(fromPropertyList: build("0.3.0", "1016"), format: .xml, options: 0)
    XCTAssertEqual(try PhotatoUpdates.latestBuild(from: newer, installed: installed)?.build, 1016)
    XCTAssertThrowsError(try PhotatoUpdates.latestBuild(from: Data("<html>not a feed</html>".utf8), installed: installed))
    XCTAssertNil(PhotatoBuildIdentity(information: build("candidate", "1016")))
  }

  @MainActor func testGitHubReleasesSemVerAndPrereleaseFiltering() throws {
    XCTAssertLessThan(PhotatoUpdates.compareSemVer("1.0.0-rc4", "1.0.0-rc5"), 0)
    XCTAssertLessThan(PhotatoUpdates.compareSemVer("1.0.0-rc5", "1.0.0"), 0)
    XCTAssertLessThan(PhotatoUpdates.compareSemVer("1.0.0", "1.0.1"), 0)
    XCTAssertEqual(PhotatoUpdates.compareSemVer("v1.0.0-rc4", "1.0.0-rc4"), 0)

    let payload = """
    [
      {
        "tag_name": "v1.0.0-rc5",
        "name": "Photato v1.0.0-rc5",
        "body": "RC5 release notes",
        "draft": false,
        "prerelease": true,
        "html_url": "https://github.com/ForensicIntelligence/Photato/releases/tag/v1.0.0-rc5",
        "assets": [
          {"name": "Photato-1.0.0-rc5-macos-universal.dmg", "browser_download_url": "https://example.com/Photato.dmg"},
          {"name": "Photato-1.0.0-rc5-macos-universal.app.zip", "browser_download_url": "https://example.com/Photato-macos.zip"}
        ]
      },
      {
        "tag_name": "v0.9.9",
        "name": "Photato v0.9.9",
        "body": "Older stable",
        "draft": false,
        "prerelease": false,
        "html_url": "https://github.com/ForensicIntelligence/Photato/releases/tag/v0.9.9",
        "assets": []
      },
      {
        "tag_name": "v2.0.0",
        "name": "Draft",
        "body": "",
        "draft": true,
        "prerelease": false,
        "html_url": "https://github.com/ForensicIntelligence/Photato/releases/tag/v2.0.0",
        "assets": []
      }
    ]
    """.data(using: .utf8)!

    let withRC = try PhotatoUpdates.latestGitHubRelease(from: payload, installedVersion: "1.0.0-rc4", includePrereleases: true)
    XCTAssertEqual(withRC?.tagName, "v1.0.0-rc5")
    XCTAssertEqual(withRC?.zipAssetName, "Photato-1.0.0-rc5-macos-universal.app.zip")

    let stableOnly = try PhotatoUpdates.latestGitHubRelease(from: payload, installedVersion: "1.0.0-rc4", includePrereleases: false)
    XCTAssertNil(stableOnly)

    let alreadyCurrent = try PhotatoUpdates.latestGitHubRelease(from: payload, installedVersion: "1.0.0-rc5", includePrereleases: true)
    XCTAssertNil(alreadyCurrent)

    // Same SemVer with newer Build number (Build 1100 -> Build 1107) must be detected!
    let sameSemVer = Data("""
    [
      {
        "tag_name": "v1.0.0",
        "name": "Photato v1.0.0 (Build 1107)",
        "body": "GA release",
        "draft": false,
        "prerelease": false,
        "html_url": "https://github.com/ForensicIntelligence/Photato/releases/tag/v1.0.0",
        "assets": [
          { "name": "Photato-v1.0.0-macos-universal.app.zip", "browser_download_url": "https://example.com/u.zip" }
        ]
      }
    ]
    """.utf8)
    let newerBuild = try PhotatoUpdates.latestGitHubRelease(from: sameSemVer, installedVersion: "1.0.0", installedBuild: 1100, includePrereleases: true)
    XCTAssertEqual(newerBuild?.buildNumber, 1107)
    let sameBuild = try PhotatoUpdates.latestGitHubRelease(from: sameSemVer, installedVersion: "1.0.0", installedBuild: 1107, includePrereleases: true)
    XCTAssertNil(sameBuild)

    // Verify UserDefaults toggle persistence
    let suite = "Photato.UpdatesToggleTest." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let first = PhotatoUpdates(defaults: defaults, information: build("1.0.0-rc4", "1106"))
    XCTAssertTrue(first.automaticallyChecks)
    XCTAssertFalse(first.automaticallyInstalls)
    XCTAssertTrue(first.includePrereleases)
    first.automaticallyChecks = false
    first.automaticallyInstalls = true
    first.includePrereleases = false

    let reloaded = PhotatoUpdates(defaults: defaults, information: build("1.0.0-rc4", "1106"))
    XCTAssertFalse(reloaded.automaticallyChecks)
    XCTAssertTrue(reloaded.automaticallyInstalls)
    XCTAssertFalse(reloaded.includePrereleases)
  }

  private func build(_ version: String, _ number: String) -> [String: Any] {
    ["CFBundleShortVersionString": version, "CFBundleVersion": number]
  }

  @MainActor func testInchPreferencePersistsAndCreatesTheExpectedPixels() throws {
    let name = "Photato.MeasurementRegression." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let windows = DocumentWindows()
    windows.usePresentationDefaults(defaults)
    XCTAssertEqual(windows.dimensionUnit, .pixels)
    windows.dimensionUnit = .inches
    let restored = DocumentWindows()
    restored.usePresentationDefaults(defaults)
    XCTAssertEqual(restored.dimensionUnit, .inches)
    let options = NewDocumentOptions(dimensionUnit: restored.dimensionUnit)
    XCTAssertEqual(options.unitMenu.titleOfSelectedItem, "Inches")
    options.widthField.stringValue = "2.5"
    options.heightField.stringValue = "1.25"
    options.resolutionField.stringValue = "300"
    let document = try options.document(name: "Owned inch fixture")
    XCTAssertEqual(document.width, 750)
    XCTAssertEqual(document.height, 375)
    XCTAssertEqual(document.pixelsPerInch, 300)
    XCTAssertEqual(DimensionUnit.inches.rulerSpacing(at: 1, resolution: 300), 150)
  }

  @MainActor func testFloatingZoomScreenModeAndResizableLayerStyle() async throws {
    let app = PhotatoApp.makeDelegate(isolatedSession: true)
    _ = NSApplication.shared
    let controller = app.controller
    let windows = controller.documentWindows
    let previousTabPreference = windows.opensAsTabs
    defer { windows.opensAsTabs = previousTabPreference }
    windows.opensAsTabs = false
    let model = try rasterFixture(width: 640, height: 480)
    let document = CraftNSDocument(model: model)
    controller.addDocument(document)
    document.makeWindowControllers()
    let group = try XCTUnwrap(windows.group(for: document))
    let window = try XCTUnwrap(group.window)
    defer {
      document.store.cancelLayerStyle()
      group.setScreenMode(.standard, showing: document.store)
      document.close()
      if let frame = windows.applicationFrame { windows.closeGroup(frame) }
    }
    document.store.setZoom(0.5, center: true)
    let smaller = window.frame
    document.store.setZoom(1, center: true)
    XCTAssertGreaterThan(window.frame.width, smaller.width)
    let normal = window.frame
    let zoom = document.store.effectiveZoom
    let sharedFrame = try XCTUnwrap(windows.applicationFrame?.window)
    XCTAssertFalse(sharedFrame.canBecomeMain)
    XCTAssertTrue(window.canBecomeMain)
    func press(_ characters: String, keyCode: UInt16, modifiers: NSEvent.ModifierFlags = []) throws {
      let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
        modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber,
        context: nil, characters: characters, charactersIgnoringModifiers: characters,
        isARepeat: false, keyCode: keyCode))
      window.sendEvent(event)
    }
    try press("f", keyCode: 3)
    XCTAssertEqual(group.workspace.screenMode, .withMenuBar)
    XCTAssertTrue(window.canBecomeKey)
    try press("f", keyCode: 3)
    XCTAssertEqual(group.workspace.screenMode, .canvasOnly)
    XCTAssertEqual(window.frame, window.screen?.frame)
    try press("F", keyCode: 3, modifiers: .shift)
    XCTAssertEqual(group.workspace.screenMode, .withMenuBar)
    try press("\u{1B}", keyCode: 53)
    XCTAssertEqual(group.workspace.screenMode, .standard)
    XCTAssertEqual(window.frame, normal)
    XCTAssertEqual(document.store.effectiveZoom, zoom)
    XCTAssertEqual(DocumentScreenMode.canvasOnly.next(backwards: false), .standard)

    document.store.beginLayerStyle(.dropShadow)
    for _ in 0..<50 where !NSApp.windows.contains(where: { $0.title == "Layer Style" }) {
      window.contentView?.layoutSubtreeIfNeeded()
      try await Task.sleep(for: .milliseconds(20))
    }
    let panel = try XCTUnwrap(NSApp.windows.first { $0.title == "Layer Style" })
    let initial = panel.contentLayoutRect.size
    panel.setContentSize(CGSize(width: initial.width, height: initial.height + 80))
    panel.contentView?.layoutSubtreeIfNeeded()
    XCTAssertGreaterThanOrEqual(panel.contentLayoutRect.height, initial.height + 79)
    panel.performClose(nil)
    XCTAssertNil(document.store.layerStyleDraft)
    XCTAssertEqual(document.store.document, model)
  }

  @MainActor func testAuthenticatedCapabilitiesDescribeDesktopPresentation() async throws {
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, _ in
      let windows = service.controller.documentWindows
      let previousUnit = windows.dimensionUnit
      defer { windows.dimensionUnit = previousUnit }
      windows.dimensionUnit = .inches
      let (denied, _) = try await helper.request(service, path: "/v1/capabilities", authenticate: false)
      XCTAssertEqual(denied.statusCode, 401)
      let (response, body) = try await helper.request(service, path: "/v1/capabilities")
      XCTAssertEqual(response.statusCode, 200)
      let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
      let presentation = try XCTUnwrap(json["desktopPresentation"] as? [String: Any])
      XCTAssertEqual(presentation["dimensionUnit"] as? String, "Inches")
      XCTAssertEqual(presentation["documentGeometryUnit"] as? String, "Pixels")
      XCTAssertEqual(presentation["floatingFramesFollowZoom"] as? Bool, true)
      XCTAssertEqual(presentation["screenModes"] as? [String], ["standard", "withMenuBar", "canvasOnly"])
    }
  }

  func testVisibilityReusesExactAlternateAndFlattenReusesThePublishedShadowComposite() throws {
    var document = try rasterFixture(width: 640, height: 480)
    document.layers[1].style = LayerStyle(effects: [LayerEffect(.dropShadow)])
    let visible = try Renderer.render(document)
    let copy = try FlattenPreparation.prepare(document, using: visible).result
    let canonical = try FlattenPreparation.prepare(document).result
    XCTAssertEqual(try Renderer.composite(copy).rgbaData(depth: .u8),
      try Renderer.composite(canonical).rgbaData(depth: .u8))
    XCTAssertEqual(copy.layers.count, 1)
    document.layers[1].visible = false
    let hidden = try Renderer.renderVisibility(document, reusing: visible, alternate: nil)
    XCTAssertNotEqual(try hidden.surface.rgbaData(depth: .u8), try visible.surface.rgbaData(depth: .u8))
    let shown = try Renderer.renderVisibility(visible.document, reusing: hidden, alternate: visible)
    XCTAssertEqual(shown.update, .full)
    XCTAssertEqual(shown.surface, visible.surface)
    XCTAssertEqual(shown.document, visible.document)
  }

  func testPlainLayerVisibilityReusesPixelsOutsideItsFootprint() throws {
    var document = try rasterFixture(width: 640, height: 480)
    let before = try Renderer.render(document)
    document.layers[1].visible = false
    let after = try Renderer.renderVisibility(document, reusing: before, alternate: nil)
    XCTAssertEqual(after.update, .region(IntRect(x: 15, y: 10, width: 213, height: 160)))
    XCTAssertEqual(try after.surface.rgbaData(depth: .u8), try Renderer.composite(document).rgbaData(depth: .u8))
  }

  @MainActor func testNativeAndAuthenticatedVisibilityPresentFreshPixels() async throws {
    var document = try rasterFixture(width: 64, height: 48)
    document.layers[1].opacity = 137 / 255
    var outside = document.layers[1]
    outside.id = UUID()
    outside.x = document.width + 1
    outside.blendMode = .multiply
    document.layers.append(outside)
    let id = outside.id

    let client = AutomationTests()
    try await client.withService(pressedMouseButtons: { 0 }) { service, file in
      file.store.session = EditorSession(document: document)
      file.store.render()
      await file.store.renderTask?.value
      try service.share(file)

      @MainActor func verify(_ visible: Bool) async throws {
        await file.store.renderTask?.value
        XCTAssertNil(file.store.error)
        XCTAssertEqual(file.store.document.layers.last?.visible, visible)
        let snapshot = try XCTUnwrap(file.store.renderSnapshot)
        XCTAssertEqual(snapshot.document, file.store.document)
        XCTAssertEqual(snapshot.update, .full)
        XCTAssertEqual(try snapshot.surface.rgbaData(depth: .f32),
          try Renderer.composite(file.store.document).rgbaData(depth: .f32))
      }

      try file.store.executeEditorCommand(.visibility(id, false))
      try await verify(false)
      let response = try await client.edit(service, file, "layer.visibility",
        ["layerID": id.uuidString, "visible": true])
      XCTAssertEqual(response, 200)
      try await verify(true)
      await file.store.undo()
      try await verify(false)
    }
  }

  func testPreparedPlainRasterPreviewDrawsSuccessiveOffsetsWithoutRecompositing() throws {
    let document = try rasterFixture(width: 960, height: 640)
    let target = try XCTUnwrap(document.activeLayerID)
    let preview = try XCTUnwrap(DirectLayerMovePreview.prepare(document, layerIDs: [target]))
    let context = try XCTUnwrap(CGContext(data: nil, width: 960, height: 640, bitsPerComponent: 8,
      bytesPerRow: 3840, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let rect = CGRect(x: 0, y: 0, width: 960, height: 640)
    preview.draw(in: context, imageRect: rect, scale: 1, dx: 0, dy: 0)
    let before = try XCTUnwrap(context.makeImage()?.dataProvider?.data) as Data
    preview.draw(in: context, imageRect: rect, scale: 1, dx: 36, dy: 12)
    let after = try XCTUnwrap(context.makeImage()?.dataProvider?.data) as Data
    XCTAssertNotEqual(before, after)
    var moved = document
    try Command.moveLayers(.init(layerIDs: [target], dx: 36, dy: 12, copy: false)).apply(to: &moved)
    XCTAssertEqual(moved.layers.last?.x, document.layers.last!.x + 36)
    XCTAssertEqual(moved.layers.last?.y, document.layers.last!.y + 12)
    var samples: [Double] = []
    for offset in 0..<240 {
      let start = ProcessInfo.processInfo.systemUptime
      preview.draw(in: context, imageRect: rect, scale: 1, dx: offset % 48, dy: offset % 28)
      samples.append((ProcessInfo.processInfo.systemUptime - start) * 1_000)
    }
    print("960 × 640 prepared raster draw p50 ms \(samples.sorted()[120]), p95 ms \(samples.sorted()[228])")
  }

  private func rasterFixture(width: Int, height: Int) throws -> CraftDocument {
    var document = try CraftDocument(width: width, height: height)
    document.layers[0].background = true
    var raster = Layer(name: "Imported", content: .raster(try Surface(width: width / 3,
      height: height / 3, fill: Pixel(0.95, 0.3, 0.08))))
    raster.x = 15
    raster.y = 10
    document.layers.append(raster)
    document.activeLayerID = raster.id
    return document
  }
}
