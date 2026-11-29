import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class RawMaskSynchronizationTests: XCTestCase {
  private actor Detector: ForegroundDetecting {
    private(set) var sizes: [CGSize] = []
    let rejectSecond: Bool
    init(rejectSecond: Bool = false) { self.rejectSecond = rejectSecond }

    func mask(for image: Surface) async throws -> SelectionMask {
      sizes.append(CGSize(width: image.width, height: image.height))
      if rejectSecond && sizes.count == 2 { throw CraftError.invalid("No subject in the second recipient.") }
      let startsLeft = sizes.count == 1
      let row = (0..<image.width).map { ( $0 < image.width / 2 ) == startsLeft ? UInt8.max : 0 }
      return try SelectionMask(width: image.width, height: image.height,
        bytes: (0..<image.height).flatMap { _ in row })
    }
  }

  private func fixture() throws -> Data {
    let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    return try Data(contentsOf: folder.appendingPathComponent("Fixtures/Raw/synthetic-bayer.dng"))
  }

  private func donor() throws -> RawDevelopment {
    let fixture = try SelectionMask(width: 3, height: 2, bytes: [0, 0, 255, 0, 0, 255])
    let alpha = try RawAutomaticMask(region: .subject, coverage: fixture)
    let background = alpha.selecting(.background)
    let (start, end) = (PathPoint(0.2, 0.35), PathPoint(0.85, 0.75))
    var result = RawDevelopment()
    result.orientation = .right
    let component = RawMaskComponent(name: "Background", full: start, zero: end, operation: .subtract, automatic: background)
    result.localMasks = [.init(name: "Subject light", gradientName: "Subject", full: start, zero: end,
      adjustments: ["exposure": -1], additionalComponents: [component], automatic: alpha)]
    return result
  }

  private func recipient(_ orientation: RawOrientation) -> RawDevelopment {
    var result = RawDevelopment()
    result.orientation = orientation
    result.adjustments.saturation = 18
    result.localMasks = [.init(name: "Existing gradient", full: .init(0.1, 0.7), zero: .init(0.9, 0.7),
      adjustments: ["exposure": 0.25])]
    return result
  }

  @MainActor func testFilmstripMaskSynchronizationMergeReplaceAndUndo() async throws {
    _ = NSApplication.shared
    let name = "Photato.SynchronizedMaskTests.\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let controller = CraftDocumentController(workspaces: WorkspaceLibrary(),
      cameraRawPreferences: CameraRawPreferences(defaults: defaults))
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let raw = try fixture()
    let intended = try [donor(), recipient(.up), recipient(.upMirrored)]
    let urls = try intended.enumerated().map { index, settings -> URL in
      let url = folder.appendingPathComponent("Photo-\(index).dng")
      try RawSourceIO.dngWithSettings(raw, settings: settings).write(to: url)
      return url
    }
    let originals = try urls.map { try Data(contentsOf: $0) }
    let workspace = RawFilmstripWorkspace(controller: controller)
    defer { workspace.close() }
    workspace.start(urls)
    await workspace.waitUntilIdle()
    XCTAssertNil(workspace.error)
    let before = workspace.photos.map(\.settings)
    guard before.count == 3, let source = workspace.photos.first else { return XCTFail("Expected three photos.") }
    XCTAssertFalse(RawSettingsGroup.filmstripDefaults.contains(.masking))
    let clipboard = try XCTUnwrap(workspace.copySettings([.masking]))
    let recipe = try RawSettingsRecipe.decode(JSONEncoder().encode(clipboard))
    XCTAssertEqual(recipe.settings.localMasks, before[0].localMasks)
    XCTAssertNotNil(recipe.sourceSize)
    workspace.selectAll()
    XCTAssertEqual(workspace.activeID, source.id)
    let detector = Detector()
    workspace.maskDetector = detector
    workspace.synchronize([.masking])
    XCTAssertEqual(workspace.pendingMaskSynchronization, [.masking])
    XCTAssertEqual(workspace.photos.map(\.settings), before)
    workspace.pendingMaskSynchronization = nil
    workspace.synchronize([.masking], maskMode: .merge)
    await workspace.waitUntilIdle()
    XCTAssertNil(workspace.error)
    let merged = workspace.photos.map(\.settings)
    XCTAssertEqual(merged[0], before[0])
    for index in 1...2 {
      let masks = try XCTUnwrap(merged[index].localMasks)
      XCTAssertEqual(masks.count, 2)
      XCTAssertEqual(masks.first, before[index].localMasks?.first)
      XCTAssertEqual(masks.last?.id, before[0].localMasks?.first?.id)
      XCTAssertEqual(masks.last?[.exposure], -1)
      XCTAssertEqual(masks.last?.additionalComponents?.first?.operation, .subtract)
      XCTAssertNotEqual(masks.last?.automatic, before[0].localMasks?.first?.automatic)
      XCTAssertEqual(merged[index].orientation, before[index].orientation)
      XCTAssertEqual(merged[index].adjustments.saturation, 18)
    }
    let sizes = await detector.sizes
    XCTAssertEqual(sizes.count, 2, "One detection per recipient serves both components.")
    workspace.undoEdit()
    XCTAssertEqual(workspace.photos.map(\.settings), before)
    workspace.redoEdit()
    XCTAssertEqual(workspace.photos.map(\.settings), merged)
    workspace.select(workspace.photos[1].id)
    workspace.maskDetector = Detector()
    try workspace.pasteSettings(recipe, maskMode: .replace)
    await workspace.waitUntilIdle()
    XCTAssertNil(workspace.error)
    XCTAssertEqual(workspace.photos[1].settings.localMasks?.map(\.name), ["Subject light"])
    XCTAssertEqual(workspace.photos[2].settings, merged[2])
    workspace.undoEdit()
    XCTAssertEqual(workspace.photos.map(\.settings), merged)
    XCTAssertEqual(try urls.map { try Data(contentsOf: $0) }, originals)
  }

  @MainActor func testAuthenticatedMaskSynchronizationRollsBackWhenARecipientCannotBeAnalyzed() async throws {
    let raw = try fixture()
    let donor = try donor()
    var original = try RawSourceIO.open(raw, fileName: "Donor.dng", settings: donor)
    let source = try XCTUnwrap(original.layers.first?.id)
    for orientation: RawOrientation in [.up, .upMirrored] {
      let imported = try RawSourceIO.open(raw, fileName: "Recipient.dng", settings: recipient(orientation))
      original.layers.append(try XCTUnwrap(imported.layers.first))
    }
    let ids = original.layers.dropFirst().map { $0.id.uuidString }
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let parameters: [String: Any] = ["sourceLayerID": source.uuidString,
        "targetLayerIDs": ids, "groups": ["Masking"], "maskMode": "replace"]
      shared.store.foregroundDetector = Detector(rejectSecond: true)
      let rejected = try await helper.edit(service, shared, "raw.synchronize", parameters, timeout: 30)
      XCTAssertEqual(rejected, 422)
      XCTAssertEqual(shared.store.document, original)
      XCTAssertTrue(shared.store.session.undoStack.isEmpty)
      shared.store.foregroundDetector = Detector()
      let applied = try await helper.edit(service, shared, "raw.synchronize", parameters, timeout: 30)
      XCTAssertEqual(applied, 200)
      let edited = shared.store.document
      XCTAssertEqual(edited.layers[0], original.layers[0])
      XCTAssertEqual(shared.store.session.undoStack.count, 1)
      for layer in edited.layers.dropFirst() {
        XCTAssertEqual(layer.smartObject?.rawDevelopment?.localMasks?.map(\.name), ["Subject light"])
        XCTAssertEqual(layer.smartObject?.data, raw)
      }
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }
}
