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

  @MainActor func testRenderedSettingsPasteRecalculatesCoverageAndMergesOrReplacesInOneUndo() async throws {
    let sourceMask = try XCTUnwrap(donor().localMasks?.first)
    var sourceSettings = CameraRawSettings()
    sourceSettings.renderedMasks = [sourceMask]
    var destination = CameraRawSettings()
    destination.saturation = 18
    destination.renderedMasks = recipient(.up).localMasks
    let oldGroup = try XCTUnwrap(destination.renderedMasks?.first)
    var image = try CraftDocument(width: 64, height: 48)
    let id = try XCTUnwrap(image.activeLayerID)
    let actualLayer = try Surface(width: 50, height: 48, fill: Pixel(0.4, 0.6, 0.25))
    image.layers[0].content = .raster(actualLayer)
    image.layers[0].x = 14
    let source = CameraRawWorkspace()
    let target = CameraRawWorkspace()
    defer { source.close(); target.close() }
    var filter = RasterFilter(.cameraRaw)
    filter.cameraRaw = sourceSettings
    await source.prepare(document: image, draft: FilterDraft(id: id, filter: filter))
    let copied = try XCTUnwrap(source.copySettings([.masking]))
    let recipe = try RawSettingsRecipe.decode(JSONEncoder().encode(copied))
    XCTAssertEqual(recipe.sourceSize?.width, 50)
    XCTAssertEqual(recipe.settings.localMasks, [sourceMask])
    filter.cameraRaw = destination
    await target.prepare(document: image, draft: FilterDraft(id: id, filter: filter))
    XCTAssertTrue(target.hasMaskPasteConflict(recipe))
    let detector = Detector()

    try target.pasteSettings(recipe, maskMode: .merge, detector: detector)
    try await waitForRenderedPaste(target)
    let masks = try XCTUnwrap(target.settings.renderedMasks)
    XCTAssertEqual(masks.map(\.id), [oldGroup.id, sourceMask.id])
    XCTAssertEqual(masks[0], oldGroup)
    XCTAssertEqual(masks[1].adjustments, sourceMask.adjustments)
    XCTAssertEqual(masks[1].automatic?.sampler().coverage(at: PathPoint(0.25, 0.5)), 1)
    XCTAssertEqual(masks[1].automatic?.sampler().coverage(at: PathPoint(0.75, 0.5)), 0)
    XCTAssertEqual(target.settings.saturation, 18)
    XCTAssertEqual(target.undoStates.count, 1)
    let sizes = await detector.sizes
    XCTAssertEqual(sizes, [CGSize(width: 50, height: 48)])
    target.undo()
    await target.task?.value
    XCTAssertEqual(target.settings, destination)

    try target.pasteSettings(recipe, maskMode: .replace, detector: detector)
    try await waitForRenderedPaste(target)
    XCTAssertEqual(target.settings.renderedMasks?.map(\.id), [sourceMask.id])
    XCTAssertEqual(target.settings.renderedMasks?.first?.automatic?.sampler().coverage(at: PathPoint(0.75, 0.5)), 1)
    target.undo()
    await target.task?.value
    XCTAssertEqual(target.settings, destination)
  }

  private struct NoSubject: OptionalForegroundDetecting {
    func mask(for image: Surface) async throws -> SelectionMask {
      throw CraftError.invalid("No subject.")
    }

    func maskIfPresent(for image: Surface) async throws -> SelectionMask? { nil }
  }

  @MainActor func testAuthenticatedRenderedClipboardRetainsUnavailableCoverageThroughSmartFilterArchive() async throws {
    var original = try CraftDocument(width: 64, height: 48)
    let id = try XCTUnwrap(original.activeLayerID)
    let layerPixels = try Surface(width: 64, height: 48, fill: Pixel(0.45, 0.63, 0.3))
    original.layers[0].content = .raster(layerPixels)
    let sourceMask = try XCTUnwrap(donor().localMasks?.first)
    var originalSettings = CameraRawSettings()
    originalSettings.renderedMasks = [sourceMask]
    let supplied = try JSONSerialization.jsonObject(with: JSONEncoder().encode(originalSettings))
    let tester = AutomationTests()
    try await tester.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      shared.store.foregroundDetector = NoSubject()
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.first?.id)
      let revision = service.revision(shared.store)
      let path = "/v1/documents/\(share)/commands"
      let copy = try await tester.request(service, path: path, body: [
        "command": CameraRawClipboardAPI.copy, "revision": revision,
        "parameters": ["layerID": id.uuidString, "settings": supplied, "groups": ["Masking"]],
      ])
      XCTAssertEqual(copy.0.statusCode, 200, String(decoding: copy.1, as: UTF8.self))
      let copied = try XCTUnwrap(JSONSerialization.jsonObject(with: copy.1) as? [String: Any])
      let recipe = try XCTUnwrap(copied["recipe"])
      let paste = try await tester.request(service, path: path, body: [
        "command": CameraRawClipboardAPI.paste, "revision": revision,
        "parameters": ["layerID": id.uuidString, "recipe": recipe, "maskMode": "merge"],
      ])
      XCTAssertEqual(paste.0.statusCode, 200, String(decoding: paste.1, as: UTF8.self))
      let prepared = try XCTUnwrap(JSONSerialization.jsonObject(with: paste.1) as? [String: Any])
      let settings = try CameraRawSettings.decodeJSON(JSONSerialization.data(
        withJSONObject: try XCTUnwrap(prepared["settings"])))
      let group = try XCTUnwrap(settings.renderedMasks?.first)
      XCTAssertEqual(group.id, sourceMask.id)
      XCTAssertEqual(group.adjustments, sourceMask.adjustments)
      XCTAssertEqual(group.orderedComponents.map(\.id), sourceMask.orderedComponents.map(\.id))
      let background = try XCTUnwrap(group.additionalComponents?.first?.automatic)
      XCTAssertEqual(background.region, .background)
      XCTAssertEqual(background.unavailableCoverage, true)
      XCTAssertEqual(background.sampler().coverage(at: PathPoint(0.5, 0.5)), 0)
      let coverage = try RawMaskCoverage(mask: group, size: CGSize(width: 64, height: 48))
      XCTAssertEqual(coverage.coverage(at: PathPoint(0.5, 0.5)), 0)
      XCTAssertEqual(try CameraRawEngine.develop(layerPixels, settings: settings), layerPixels)
      XCTAssertEqual(service.revision(shared.store), revision)
      XCTAssertEqual(shared.store.document, original)

      var smart = original
      try SmartObjectIO.convert(in: smart, selected: [id]).apply(to: &smart)
      var filter = RasterFilter(.cameraRaw)
      filter.cameraRaw = settings
      try Command.applyFilter(try XCTUnwrap(smart.activeLayerID), filter).apply(to: &smart)
      XCTAssertEqual(smart.minimumArchiveVersion, RawDevelopment.automaticMaskFallbackArchiveVersion)
      XCTAssertEqual(try NativeArchive.decode(NativeArchive.encodeChunked(smart)), smart)
    }
  }

  @MainActor private func waitForRenderedPaste(_ workspace: CameraRawWorkspace) async throws {
    let deadline = ContinuousClock.now + .seconds(5)
    while workspace.pastingMasks && ContinuousClock.now < deadline {
      try await Task.sleep(for: .milliseconds(10))
    }
    XCTAssertFalse(workspace.pastingMasks)
    await workspace.task?.value
    XCTAssertNil(workspace.automaticMaskError)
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
