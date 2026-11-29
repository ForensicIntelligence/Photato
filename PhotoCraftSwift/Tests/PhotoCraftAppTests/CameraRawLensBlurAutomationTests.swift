import AppKit
import Foundation
import PhotoCraftCore
import PhotoCraftImaging
@testable import PhotoCraft
import XCTest

final class CameraRawLensBlurAutomationTests: XCTestCase {
  private struct NearSubject: ForegroundDetecting {
    func mask(for image: Surface) async throws -> SelectionMask {
      let pixels = (0..<(image.width * image.height)).map { index -> UInt8 in
        index / image.width < image.height / 2 ? 255 : 0
      }
      return try SelectionMask(width: image.width, height: image.height, bytes: pixels)
    }
  }

  private actor BatchSubjectDetector: ForegroundDetecting {
    private(set) var calls = 0
    let missingTarget: Int?

    init(missingTarget: Int? = nil) { self.missingTarget = missingTarget }

    func mask(for image: Surface) async throws -> SelectionMask {
      calls += 1
      if missingTarget == calls { throw CraftError.invalid("No subject in this recipient.") }
      return try await NearSubject().mask(for: image)
    }
  }

  @MainActor func testSubjectAndRefinementRecipesWorkThroughNativeAndAuthenticatedCommands() async throws {
    var source = try CraftDocument(width: 64, height: 64, depth: .u16)
    let raster = try Surface(width: 64, height: 64, depth: .u16, fill: Pixel(0.2, 0.4, 0.7, 1))
    source.layers[0].content = .raster(raster)
    let id = source.layers[0].id
    let depth = try CameraRawDepthMap(width: 2, height: 2, source: .embedded, depth: [0, 0, 1, 1])
    let seed = CameraRawLensBlurSettings(depth: depth)
    var settings = CameraRawSettings()
    settings.lensBlur = seed
    var filter = RasterFilter(.cameraRaw)
    filter.cameraRaw = settings
    let detector = NearSubject()
    let workspace = CameraRawWorkspace()
    await workspace.prepare(document: source, draft: FilterDraft(id: id, filter: filter))
    workspace.focusLensSubject(using: detector)
    for _ in 0..<100 where workspace.preparingLensDepth {
      try await Task.sleep(for: .milliseconds(20))
    }
    let native = try XCTUnwrap(workspace.lensBlur)
    XCTAssertEqual(native.nearFocus, 0)
    XCTAssertLessThan(native.farFocus, 0.3)
    let stroke = try RawBrushMask.Stroke(radius: 0.1, centerWeight: 1, flow: 1, density: 1,
      dabs: [.init(point: PathPoint(0.5, 0.25))])
    workspace.refineLens(stroke, mode: .blur)
    let expected = try XCTUnwrap(workspace.lensBlur)
    XCTAssertEqual(expected.refinements?.count, 1)
    workspace.clearLensRefinements()
    XCTAssertEqual(workspace.lensBlur, native)
    workspace.close()

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: source)
      shared.store.foregroundDetector = detector
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.first?.id)
      let path = "/v1/documents/\(share)/commands"
      @MainActor func recipe(_ parameters: [String: Any]) async throws -> CameraRawLensBlurSettings {
        let (response, data) = try await helper.request(service, path: path, body: [
          "command": CameraRawDepthAPI.name, "revision": service.revision(shared.store), "parameters": parameters
        ])
        XCTAssertEqual(response.statusCode, 200, String(decoding: data, as: UTF8.self))
        let result = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try CameraRawLensBlurSettings.decodeJSON(XCTUnwrap(result["lensBlur"]))
      }
      func json<T: Encodable>(_ value: T) throws -> Any {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
      }
      let subject = try await recipe(["mode":"subject","layerID":id.uuidString,"settings":try json(seed)])
      XCTAssertEqual(subject, native)
      let refined = try await recipe(["mode":"refine","settings":try json(subject),
        "refinement":try json(CameraRawLensRefinement(mode: .blur, stroke: stroke))])
      XCTAssertEqual(refined, expected)
      let reset = try await recipe(["mode":"resetRefinements","settings":try json(refined)])
      XCTAssertEqual(reset, native)
      XCTAssertEqual(shared.store.document, source)
    }
  }

  private func transferRecipes() throws -> (donor: CameraRawSettings, recipient: CameraRawSettings) {
    let donorMap = try CameraRawDepthMap(width: 2, height: 2, source: .embedded, depth: [0, 0.15, 0.9, 1])
    let recipientMap = try CameraRawDepthMap(width: 2, height: 2, source: .embedded, depth: [1, 0.9, 0.15, 0])
    let stroke = try RawBrushMask.Stroke(radius: 0.12, centerWeight: 1, flow: 1, density: 1,
      dabs: [.init(point: PathPoint(0.25, 0.3))])
    var incoming = CameraRawLensBlurSettings(depth: donorMap)
    incoming.amount = 76
    incoming.nearFocus = 0.15
    incoming.farFocus = 0.42
    incoming.bokeh = .ring
    incoming.catEye = 35
    incoming.highlightBoost = 19
    incoming.refinements = [.init(mode: .blur, stroke: stroke)]
    var retained = CameraRawLensBlurSettings(depth: recipientMap)
    retained.opticalModel = nil
    retained.refinements = [.init(mode: .focus, stroke: stroke)]
    var donor = CameraRawSettings()
    donor.lensBlur = incoming
    var recipient = CameraRawSettings()
    recipient.lensBlur = retained
    recipient.saturation = 18
    return (donor, recipient)
  }

  @MainActor func testLensBlurCopyPasteKeepsRecipientDepthAndRefinementsInWorkspaceAndHTTP() async throws {
    let settings = try transferRecipes()
    let donorLens = try XCTUnwrap(settings.donor.lensBlur)
    let recipientLens = try XCTUnwrap(settings.recipient.lensBlur)
    let optical = CameraRawLensBlurTransfer(donorLens)
    var expected = settings.recipient
    expected.lensBlur = try optical.applying(to: recipientLens) {
      throw CraftError.invalid("Unexpected analysis for an existing depth map.")
    }
    XCTAssertEqual(expected.lensBlur?.depth, recipientLens.depth)
    XCTAssertEqual(expected.lensBlur?.refinements, recipientLens.refinements)
    XCTAssertEqual(expected.lensBlur?.opticalModel, .nonlinearDefocus)
    XCTAssertEqual(expected.lensBlur.map(CameraRawLensBlurTransfer.init), optical)

    var document = try CraftDocument(width: 64, height: 48)
    document.layers[0].content = .raster(try Surface(width: 64, height: 48, fill: Pixel(0.2, 0.4, 0.7)))
    let id = document.layers[0].id
    let source = CameraRawWorkspace()
    let target = CameraRawWorkspace()
    defer { source.close(); target.close() }
    var filter = RasterFilter(.cameraRaw)
    filter.cameraRaw = settings.donor
    await source.prepare(document: document, draft: FilterDraft(id: id, filter: filter))
    let copied = try XCTUnwrap(source.copySettings([.lensBlur]))
    let recipe = try RawSettingsRecipe.decode(JSONEncoder().encode(copied))
    XCTAssertEqual(recipe.lensBlur, optical)
    XCTAssertNil(recipe.settings.adjustments.lensBlur)
    XCTAssertFalse(RawSettingsGroup.filmstripDefaults.contains(.lensBlur))
    filter.cameraRaw = settings.recipient
    await target.prepare(document: document, draft: FilterDraft(id: id, filter: filter))
    try target.pasteSettings(recipe)
    for _ in 0..<250 where target.pastingMasks { try await Task.sleep(for: .milliseconds(20)) }
    XCTAssertNil(target.automaticMaskError)
    await target.task?.value
    XCTAssertEqual(target.settings, expected)
    XCTAssertEqual(target.undoStates.count, 1)
    target.undo()
    await target.task?.value
    XCTAssertEqual(target.settings, settings.recipient)

    let adaptiveCopy = try XCTUnwrap(source.copySettings([.lensBlur], focusOnSubject: true))
    let adaptive = try RawSettingsRecipe.decode(JSONEncoder().encode(adaptiveCopy))
    XCTAssertEqual(adaptive.lensBlur?.focusOnSubject, true)
    try target.pasteSettings(adaptive, detector: NearSubject())
    for _ in 0..<250 where target.pastingMasks { try await Task.sleep(for: .milliseconds(20)) }
    XCTAssertNil(target.automaticMaskError)
    await target.task?.value
    let adaptiveSettings = target.settings
    let adaptiveLens = try XCTUnwrap(adaptiveSettings.lensBlur)
    XCTAssertGreaterThan(adaptiveLens.nearFocus, 0.5)
    XCTAssertEqual(adaptiveLens.depth, recipientLens.depth)
    XCTAssertEqual(adaptiveLens.refinements, recipientLens.refinements)
    XCTAssertEqual(adaptiveLens.amount, donorLens.amount)
    XCTAssertEqual(target.undoStates.count, 1)
    target.close()
    source.close()

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: document)
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.first?.id)
      let path = "/v1/documents/\(share)/commands"
      let revision = service.revision(shared.store)
      let copy = try await helper.request(service, path: path, body: [
        "command": CameraRawClipboardAPI.copy, "revision": revision,
        "parameters": ["layerID": id.uuidString, "groups": ["Lens Blur"], "settings": try self.json(settings.donor)]
      ])
      XCTAssertEqual(copy.0.statusCode, 200, String(decoding: copy.1, as: UTF8.self))
      let response = try XCTUnwrap(JSONSerialization.jsonObject(with: copy.1) as? [String: Any])
      let value = try XCTUnwrap(response["recipe"] as? [String: Any])
      XCTAssertEqual(try RawSettingsRecipe.decode(JSONSerialization.data(withJSONObject: value)).lensBlur, optical)
      let portable = try XCTUnwrap(value["lensBlur"] as? [String: Any])
      XCTAssertNil(portable["depth"])
      XCTAssertNil(portable["refinements"])
      let paste = try await helper.request(service, path: path, body: [
        "command": CameraRawClipboardAPI.paste, "revision": revision,
        "parameters": ["layerID": id.uuidString, "recipe": value, "settings": try self.json(settings.recipient)]
      ])
      XCTAssertEqual(paste.0.statusCode, 200, String(decoding: paste.1, as: UTF8.self))
      let prepared = try XCTUnwrap(JSONSerialization.jsonObject(with: paste.1) as? [String: Any])
      let result = try CameraRawSettings.decodeJSON(JSONSerialization.data(withJSONObject: XCTUnwrap(prepared["settings"])))
      XCTAssertEqual(result, expected)
      var malformed = value
      var extra = portable
      extra["depth"] = try self.json(donorLens.depth)
      malformed["lensBlur"] = extra
      let rejected = try await helper.request(service, path: path, body: [
        "command": CameraRawClipboardAPI.paste, "revision": revision,
        "parameters": ["layerID": id.uuidString, "recipe": malformed, "settings": try self.json(settings.recipient)]
      ])
      XCTAssertEqual(rejected.0.statusCode, 400)

      shared.store.foregroundDetector = NearSubject()
      let subjectCopy = try await helper.request(service, path: path, body: [
        "command": CameraRawClipboardAPI.copy, "revision": revision,
        "parameters": ["layerID": id.uuidString, "groups": ["Lens Blur"], "focusOnSubject": true,
          "settings": try self.json(settings.donor)]
      ])
      XCTAssertEqual(subjectCopy.0.statusCode, 200, String(decoding: subjectCopy.1, as: UTF8.self))
      let subjectResponse = try XCTUnwrap(JSONSerialization.jsonObject(with: subjectCopy.1) as? [String: Any])
      let subjectRecipe = try XCTUnwrap(subjectResponse["recipe"])
      let adaptivePaste = try await helper.request(service, path: path, body: [
        "command": CameraRawClipboardAPI.paste, "revision": revision,
        "parameters": ["layerID": id.uuidString, "recipe": subjectRecipe, "settings": try self.json(settings.recipient)]
      ])
      XCTAssertEqual(adaptivePaste.0.statusCode, 200, String(decoding: adaptivePaste.1, as: UTF8.self))
      let subjectPrepared = try XCTUnwrap(JSONSerialization.jsonObject(with: adaptivePaste.1) as? [String: Any])
      let subjectSettings = try CameraRawSettings.decodeJSON(JSONSerialization.data(
        withJSONObject: XCTUnwrap(subjectPrepared["settings"])))
      XCTAssertEqual(subjectSettings, adaptiveSettings)
      XCTAssertEqual(shared.store.document, document)
      XCTAssertTrue(shared.store.session.undoStack.isEmpty)
    }

    let input = try Surface(width: 64, height: 48, fill: .clear)
    do {
      _ = try await recipe.applying(toRendered: .init(), input: input, mode: .merge, depthModel: nil)
      XCTFail("A second photo without depth must not inherit the donor plane.")
    } catch let error as CraftError {
      XCTAssertTrue(error.localizedDescription.contains("needs its own depth map"))
    }
    let clear = try RawSettingsRecipe(rendered: .init(), groups: [.lensBlur], image: input)
    let cleared = try await clear.applying(toRendered: expected, input: input, mode: .merge, depthModel: nil)
    XCTAssertNil(cleared.lensBlur)
    XCTAssertEqual(cleared.saturation, 18)
  }

  @MainActor func testLensBlurSynchronizesRAWFilmstripAndAuthenticatedBatchInOneUndo() async throws {
    _ = NSApplication.shared
    let cameras = try transferRecipes()
    var donor = RawDevelopment()
    donor.adjustments = cameras.donor
    var recipient = RawDevelopment()
    recipient.adjustments = cameras.recipient
    recipient.orientation = .right
    let optical = try XCTUnwrap(cameras.donor.lensBlur.map(CameraRawLensBlurTransfer.init))
    var expected = recipient
    expected.adjustments.lensBlur = try optical.applying(to: recipient.adjustments.lensBlur) {
      throw CraftError.invalid("Unexpected analysis for an existing depth map.")
    }
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/Raw/synthetic-bayer.dng")
    let raw = try Data(contentsOf: fixture)
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let name = "Photato.LensBlurSyncTests.(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let controller = CraftDocumentController(workspaces: WorkspaceLibrary(),
      cameraRawPreferences: CameraRawPreferences(defaults: defaults))
    let urls = try [donor, recipient].enumerated().map { index, settings in
      let url = folder.appendingPathComponent("Photo-\(index).dng")
      try RawSourceIO.dngWithSettings(raw, settings: settings).write(to: url)
      return url
    }
    let originalFiles = try urls.map { try Data(contentsOf: $0) }
    let filmstrip = RawFilmstripWorkspace(controller: controller)
    defer { filmstrip.close() }
    filmstrip.start(urls)
    await filmstrip.waitUntilIdle()
    XCTAssertNil(filmstrip.error)
    let before = filmstrip.photos.map(\.settings)
    guard before.count == 2 else { return XCTFail("Expected a donor and one recipient.") }
    XCTAssertEqual(before[1].adjustments.lensBlur, recipient.adjustments.lensBlur)
    filmstrip.selectAll()
    filmstrip.synchronize([.lensBlur])
    await filmstrip.waitUntilIdle()
    XCTAssertNil(filmstrip.error)
    XCTAssertEqual(filmstrip.photos[0].settings, before[0])
    XCTAssertEqual(filmstrip.photos[1].settings.adjustments.lensBlur, expected.adjustments.lensBlur)
    XCTAssertEqual(filmstrip.photos[1].settings.orientation, before[1].orientation)
    filmstrip.undoEdit()
    XCTAssertEqual(filmstrip.photos.map(\.settings), before)
    filmstrip.synchronizationFocusOnSubject = true
    filmstrip.maskDetector = NearSubject()
    filmstrip.synchronize([.lensBlur])
    await filmstrip.waitUntilIdle()
    XCTAssertNil(filmstrip.error)
    let refocused = try XCTUnwrap(filmstrip.photos[1].settings.adjustments.lensBlur)
    XCTAssertNotEqual(refocused.nearFocus, expected.adjustments.lensBlur?.nearFocus)
    XCTAssertEqual(refocused.depth, recipient.adjustments.lensBlur?.depth)
    XCTAssertEqual(refocused.refinements, recipient.adjustments.lensBlur?.refinements)
    XCTAssertEqual(filmstrip.photos[1].settings.orientation, before[1].orientation)
    filmstrip.undoEdit()
    XCTAssertEqual(filmstrip.photos.map(\.settings), before)
    let copied = try XCTUnwrap(filmstrip.copySettings([.lensBlur]))
    filmstrip.select(filmstrip.photos[1].id)
    try filmstrip.pasteSettings(copied)
    await filmstrip.waitUntilIdle()
    XCTAssertEqual(filmstrip.photos[1].settings.adjustments.lensBlur, expected.adjustments.lensBlur)
    XCTAssertEqual(try urls.map { try Data(contentsOf: $0) }, originalFiles)
    filmstrip.close()

    var document = try RawSourceIO.open(raw, fileName: "Donor.dng", settings: donor)
    let target = try RawSourceIO.open(raw, fileName: "Target.dng", settings: recipient)
    document.layers.append(target.layers[0])
    let sourceID = document.layers[0].id
    let targetID = target.layers[0].id
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: document)
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.first?.id)
      let copy = try await helper.request(service, path: "/v1/documents/\(share)/commands", body: [
        "command": RawSettingsCopyAPI.name, "revision": service.revision(shared.store),
        "parameters": ["layerID": sourceID.uuidString, "groups": ["Lens Blur"]]
      ])
      XCTAssertEqual(copy.0.statusCode, 200, String(decoding: copy.1, as: UTF8.self))
      let response = try XCTUnwrap(JSONSerialization.jsonObject(with: copy.1) as? [String: Any])
      var parameters = try XCTUnwrap(response["recipe"] as? [String: Any])
      parameters["targetLayerIDs"] = [targetID.uuidString]
      let status = try await helper.edit(service, shared, RawSynchronizationAPI.name, parameters, timeout: 30)
      XCTAssertEqual(status, 200)
      XCTAssertEqual(shared.store.document.layers[0], document.layers[0])
      let raw = try XCTUnwrap(shared.store.document.layers[1].smartObject?.rawDevelopment)
      XCTAssertEqual(raw.adjustments.lensBlur, expected.adjustments.lensBlur)
      XCTAssertEqual(raw.orientation, expected.orientation)
      XCTAssertEqual(shared.store.session.undoStack.count, 1)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, document)
    }
  }

  @MainActor func testSubjectFocusSynchronizesEachRecipientAndRejectsPartialRAWBatches() async throws {
    let cameras = try transferRecipes()
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/Raw/synthetic-bayer.dng")
    let raw = try Data(contentsOf: fixture)
    var donor = RawDevelopment()
    donor.adjustments = cameras.donor
    var original = try RawSourceIO.open(raw, fileName: "Donor.dng", settings: donor)
    let sourceID = original.layers[0].id
    let saved = try XCTUnwrap(cameras.recipient.lensBlur)
    let maps = try [[0, 0, 1, 1], [1, 1, 0, 0]].map {
      try CameraRawDepthMap(width: 2, height: 2, source: .embedded, depth: $0)
    }
    for (index, map) in maps.enumerated() {
      var recipient = RawDevelopment()
      recipient.orientation = .up
      recipient.adjustments = cameras.recipient
      var lens = saved
      lens.depth = map
      recipient.adjustments.lensBlur = lens
      let target = try RawSourceIO.open(raw, fileName: "Recipient-\(index).dng", settings: recipient)
      original.layers.append(target.layers[0])
    }
    let ids = original.layers.dropFirst().map { $0.id.uuidString }
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.first?.id)
      let path = "/v1/documents/\(share)/commands"
      let direct: [String: Any] = ["sourceLayerID": sourceID.uuidString, "targetLayerIDs": ids,
        "groups": ["Lens Blur"], "focusOnSubject": true]
      let missing = BatchSubjectDetector(missingTarget: 2)
      shared.store.foregroundDetector = missing
      let rejected = try await helper.edit(service, shared, RawSynchronizationAPI.name, direct, timeout: 30)
      XCTAssertEqual(rejected, 422)
      let failedCalls = await missing.calls
      XCTAssertEqual(failedCalls, 2)
      XCTAssertTrue(shared.store.session.undoStack.isEmpty)
      XCTAssertEqual(shared.store.document, original)

      let detector = BatchSubjectDetector()
      shared.store.foregroundDetector = detector
      let copy = try await helper.request(service, path: path, body: [
        "command": RawSettingsCopyAPI.name, "revision": service.revision(shared.store),
        "parameters": ["layerID": sourceID.uuidString, "groups": ["Lens Blur"], "focusOnSubject": true]
      ])
      XCTAssertEqual(copy.0.statusCode, 200, String(decoding: copy.1, as: UTF8.self))
      let payload = try XCTUnwrap(JSONSerialization.jsonObject(with: copy.1) as? [String: Any])
      var recipe = try XCTUnwrap(payload["recipe"] as? [String: Any])
      let optics = try XCTUnwrap(recipe["lensBlur"] as? [String: Any])
      XCTAssertEqual(optics["focusOnSubject"] as? Bool, true)
      recipe["targetLayerIDs"] = ids
      let applied = try await helper.edit(service, shared, RawSynchronizationAPI.name, recipe, timeout: 30)
      XCTAssertEqual(applied, 200)
      let calls = await detector.calls
      XCTAssertEqual(calls, 2)
      XCTAssertEqual(shared.store.session.undoStack.count, 1)
      XCTAssertEqual(shared.store.document.layers[0], original.layers[0])
      let current = try shared.store.document.layers.dropFirst().map {
        try XCTUnwrap($0.smartObject?.rawDevelopment?.adjustments.lensBlur)
      }
      XCTAssertLessThan(current[0].farFocus, 0.28)
      XCTAssertGreaterThan(current[1].nearFocus, 0.72)
      for (lens, map) in zip(current, maps) {
        XCTAssertEqual(lens.depth, map)
        XCTAssertEqual(lens.refinements, saved.refinements)
        XCTAssertEqual(lens.amount, cameras.donor.lensBlur?.amount)
      }
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }

  private func json<T: Encodable>(_ value: T) throws -> Any {
    try JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
  }

  @MainActor func testDeviceDepthRecipePreviewAPICommitAndUndo() async throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/CameraRaw/two-plane-disparity.heic")
    let input = try Data(contentsOf: fixture)
    var original = try CraftDocument(width: 240, height: 320, depth: .u16)
    var source = try Surface(width: 240, height: 320, depth: .u16)
    for y in 0..<source.height {
      for x in 0..<source.width {
        let stripe: Float = x.isMultiple(of: 3) ? 0.9 : 0.3
        source.setPixel(x: x, y: y, Pixel(stripe, 0.5, 0.3, 1))
      }
    }
    original.layers[0].content = .raster(source)
    let layer = original.layers[0].id
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let id = try XCTUnwrap(service.shares.first?.id)
      let path = "/v1/documents/\(id)/commands"
      let (response, data) = try await helper.request(service, path: path, body: [
        "command":CameraRawDepthAPI.name, "revision":service.revision(shared.store),
        "parameters":["image":input.base64EncodedString(), "mode":"embedded"]
      ])
      XCTAssertEqual(response.statusCode, 200, String(decoding: data, as: UTF8.self))
      XCTAssertEqual(shared.store.document, original)
      let result = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
      let initial = try XCTUnwrap(result["lensBlur"])
      let fresh = try CameraRawLensBlurSettings.decodeJSON(initial)
      XCTAssertEqual(fresh.amount, 50)
      XCTAssertEqual(fresh.bokeh, .circle)
      XCTAssertEqual(fresh.catEye, 0)
      XCTAssertEqual(fresh.highlightBoost, 50)
      @MainActor func focus(_ region: [Double]) async throws -> CameraRawLensBlurSettings {
        let (response, data) = try await helper.request(service, path: path, body: [
          "command": CameraRawDepthAPI.name, "revision": service.revision(shared.store),
          "parameters": ["mode": "focus", "settings": initial, "region": region]
        ])
        XCTAssertEqual(response.statusCode, 200, String(decoding: data, as: UTF8.self))
        let focused = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try CameraRawLensBlurSettings.decodeJSON(XCTUnwrap(focused["lensBlur"]))
      }
      let whole = try await focus([0.1, 0.1, 0.8, 0.8])
      XCTAssertEqual(whole.nearFocus, 0)
      XCTAssertEqual(whole.farFocus, 1)
      let lens = try await focus([0.5, 0.2, 0, 0])
      XCTAssertEqual(lens.nearFocus, 0)
      XCTAssertLessThan(lens.farFocus, 0.3)
      XCTAssertEqual(shared.store.document, original)
      var global = CameraRawSettings()
      global.lensBlur = lens
      var filter = RasterFilter(.cameraRaw)
      filter.cameraRaw = global
      let workspace = CameraRawWorkspace()
      await workspace.prepare(document: original, draft: FilterDraft(id: layer, filter: filter))
      XCTAssertTrue(workspace.ready, workspace.error ?? "Lens preview missing")
      XCTAssertEqual(workspace.lensBlur, lens)
      workspace.close()

      var expected = original
      try Command.applyFilter(layer, filter).apply(to: &expected)
      XCTAssertNotEqual(expected, original)
      let applied = try await helper.edit(service, shared, "filter.apply", ["layerID":layer.uuidString,
        "filter":["kind":"cameraRaw", "cameraRaw":try JSONSerialization.jsonObject(with: JSONEncoder().encode(global))]])
      XCTAssertEqual(applied, 200)
      XCTAssertEqual(shared.store.document, expected)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }
}
