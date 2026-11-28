import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class RawFilmstripTests: XCTestCase {
  private func fixture() throws -> Data {
    let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    return try Data(contentsOf: directory.appendingPathComponent("Fixtures/Raw/synthetic-bayer.dng"))
  }

  @MainActor func testFilmstripSelectionSynchronizationUndoAndOpenCopies() async throws {
    _ = NSApplication.shared
    let controller = CraftDocumentController(workspaces: WorkspaceLibrary())
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    let raw = try fixture()
    let urls = (1...3).map { folder.appendingPathComponent("Capture-\($0).dng") }
    defer {
      for doc in controller.documents { doc.close() }
      try? FileManager.default.removeItem(at: folder)
    }
    var sidecars: [URL: Data] = [:]
    for (index, url) in urls.enumerated() {
      try raw.write(to: url)
      var settings = RawDevelopment()
      settings.adjustments.exposure = Float(index) / 2
      settings.adjustments.saturation = Float(index) * 10
      let packet = try CameraRawXMP.write(settings)
      let sidecar = url.deletingPathExtension().appendingPathExtension("xmp")
      try packet.write(to: sidecar)
      sidecars[sidecar] = packet
    }

    let workspace = RawFilmstripWorkspace(controller: controller)
    workspace.start(urls)
    await workspace.waitUntilIdle()
    XCTAssertNil(workspace.error)
    XCTAssertTrue(controller.documents.isEmpty)
    XCTAssertEqual(workspace.photos.map(\.name), urls.map(\.lastPathComponent))
    let ids = workspace.photos.map(\.id)
    guard ids.count == 3 else { return XCTFail("Expected three RAW photographs.") }
    XCTAssertEqual(workspace.editor?.id, ids[0])
    workspace.select(ids[2], extending: true)
    XCTAssertEqual(workspace.selection, Set(ids))
    workspace.navigate(-1)
    XCTAssertEqual(workspace.selection, Set(ids))
    XCTAssertEqual(workspace.activeID, ids[1])
    workspace.select(ids[0], toggling: true)
    XCTAssertEqual(workspace.selection, Set(ids[1...]))
    XCTAssertEqual(workspace.activeID, ids[1])

    var delta = try XCTUnwrap(workspace.activeSettings)
    workspace.slider(true)
    delta.adjustments.exposure = 1.2
    workspace.apply(delta, to: ids[1])
    delta.adjustments.exposure = 1.75
    workspace.apply(delta, to: ids[1])
    workspace.slider(false)
    XCTAssertEqual(workspace.photos.map { $0.settings.adjustments.exposure }, [0, 1.75, 1.75])
    XCTAssertEqual(workspace.photos.map { $0.settings.adjustments.saturation }, [0, 10, 20])
    workspace.synchronize([.color])
    XCTAssertEqual(workspace.photos.map { $0.settings.adjustments.saturation }, [0, 10, 10])
    workspace.undoEdit()
    XCTAssertEqual(workspace.photos.map { $0.settings.adjustments.saturation }, [0, 10, 20])
    workspace.undoEdit()
    XCTAssertEqual(workspace.photos.map { $0.settings.adjustments.exposure }, [0, 0.5, 1])
    workspace.redoEdit()
    workspace.redoEdit()
    let drafts = workspace.photos
    workspace.finish(.copy)
    await workspace.waitUntilIdle()
    XCTAssertTrue(workspace.closed)
    let documents = controller.documents.compactMap { $0 as? CraftNSDocument }
    XCTAssertEqual(Set(documents.compactMap(\.importedSourceURL)), Set(urls[1...]))
    XCTAssertEqual(documents.count, 2)
    for document in documents {
      let photo = try XCTUnwrap(drafts.first { $0.original.url == document.importedSourceURL })
      let baseline = try RawOpenMode.copy.output(from: photo.original.document(settings: photo.settings))
      XCTAssertEqual(document.store.document.layers.first?.content, baseline.layers.first?.content)
      XCTAssertTrue(document.store.session.undoStack.isEmpty)
    }
    for url in urls { XCTAssertEqual(try Data(contentsOf: url), raw) }
    for (file, data) in sidecars { XCTAssertEqual(try Data(contentsOf: file), data) }
  }

  @MainActor func testAuthenticatedSynchronizationCommitsOnceAndRejectsPartialTargets() async throws {
    let raw = try fixture()
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, _ in
      var sourceSettings = RawDevelopment()
      sourceSettings.adjustments.exposure = 1.4
      sourceSettings.adjustments.saturation = 70
      sourceSettings.crop = try RawCropBounds(left: 0.25, top: 0.2, right: 0.75, bottom: 0.8)
      sourceSettings.orientation = .up
      var original = try RawSourceIO.open(raw, fileName: "Source.dng", settings: sourceSettings)
      let source = try XCTUnwrap(original.layers.first?.id)
      for saturation: Float in [12, -16] {
        var target = RawDevelopment()
        target.adjustments.saturation = saturation
        target.orientation = saturation > 0 ? .right : .upMirrored
        let document = try RawSourceIO.open(raw, fileName: "Target.dng", settings: target)
        original.layers.append(try XCTUnwrap(document.layers.first))
      }
      let document = CraftNSDocument(model: original)
      service.controller.addDocument(document)
      defer { document.close() }
      try service.share(document)
      let share = try XCTUnwrap(service.shares.last)
      let path = "/v1/documents/\(share.id)/commands"
      let ids = original.layers.dropFirst().map(\.id)
      @MainActor func execute(_ requested: [UUID]) async throws -> (HTTPURLResponse, Data) {
        try await helper.request(service, path: path, body: [
          "command": "raw.synchronize", "revision": service.revision(document.store),
          "parameters": ["sourceLayerID": source.uuidString, "targetLayerIDs": requested.map(\.uuidString), "groups": ["Light", "Crop & Geometry"]],
        ])
      }
      let rejection = try await execute([ids[0], UUID()])
      XCTAssertEqual(rejection.0.statusCode, 422, String(decoding: rejection.1, as: UTF8.self))
      XCTAssertEqual(document.store.document, original)
      XCTAssertTrue(document.store.session.undoStack.isEmpty)
      let applied = try await execute(ids)
      XCTAssertEqual(applied.0.statusCode, 200, String(decoding: applied.1, as: UTF8.self))
      XCTAssertEqual(document.store.session.undoStack.count, 1)
      for (index, layer) in document.store.document.layers.enumerated() {
        XCTAssertEqual(layer.smartObject?.rawDevelopment?.adjustments.exposure, 1.4)
        XCTAssertEqual(layer.smartObject?.rawDevelopment?.adjustments.saturation, [70, 12, -16][index])
        XCTAssertEqual(layer.smartObject?.rawDevelopment?.crop, sourceSettings.crop)
        XCTAssertEqual(layer.smartObject?.rawDevelopment?.orientation, [.up, .right, .upMirrored][index])
        XCTAssertEqual(layer.smartObject?.data, raw)
      }
    }
  }
}

extension RawFilmstripTests {
  @MainActor func testFilmstripBatchExportKeepsOriginalsAndNumbersCollidingNames() async throws {
    _ = NSApplication.shared
    let preferences = CameraRawPreferences()
    var workflow = RawWorkflowOutput()
    workflow.depth = .u8
    preferences.workflowOutput = workflow
    let controller = CraftDocumentController(workspaces: WorkspaceLibrary(), cameraRawPreferences: preferences)
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let output = folder.appendingPathComponent("Exports")
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let raw = try fixture()
    let urls = try ["A", "B"].map { name in
      let source = folder.appendingPathComponent(name)
      try FileManager.default.createDirectory(at: source, withIntermediateDirectories: false)
      let file = source.appendingPathComponent("Capture.dng")
      try raw.write(to: file)
      return file
    }
    let reserved = output.appendingPathComponent("Capture.png")
    let previous = Data("Existing file".utf8)
    try previous.write(to: reserved)
    let workspace = RawFilmstripWorkspace(controller: controller)
    defer { workspace.close() }
    workspace.start(urls)
    await workspace.waitUntilIdle()
    XCTAssertNil(workspace.error)
    workspace.selectAll()
    let active = try XCTUnwrap(workspace.activeID)
    var settings = try XCTUnwrap(workspace.activeSettings)
    settings.adjustments.exposure = 0.75
    workspace.apply(settings, to: active)
    let drafts = workspace.photos
    workspace.exportImages(to: output, format: .png)
    await workspace.waitUntilIdle()
    XCTAssertNil(workspace.error)
    XCTAssertEqual(workspace.exportStatus, "Saved 2 images.")
    XCTAssertEqual(try Data(contentsOf: reserved), previous)
    XCTAssertTrue(controller.documents.isEmpty)
    for (index, photo) in drafts.enumerated() {
      let photoURL = output.appendingPathComponent("Capture_\(index + 1).png")
      let expected = try RawOpenMode.copy.output(from: photo.original.document(settings: photo.settings), workflow: workflow)
      XCTAssertEqual(try Data(contentsOf: photoURL), try DocumentIO.encode(expected, format: .png))
      XCTAssertEqual(try Data(contentsOf: photo.original.url), raw)
    }
    let files = try FileManager.default.contentsOfDirectory(atPath: output.path)
    XCTAssertEqual(Set(files), ["Capture.png", "Capture_1.png", "Capture_2.png"])
    XCTAssertEqual(workspace.selection.count, 2)
  }

  @MainActor func testAuthenticatedBatchDownloadKeepsSourceAndMatchesSeparateExports() async throws {
    let raw = try fixture()
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, _ in
      var source = try RawSourceIO.open(raw, fileName: "Capture.dng")
      var other = RawDevelopment()
      other.adjustments.exposure = 0.5
      let second = try RawSourceIO.open(raw, fileName: "Capture.dng", settings: other)
      source.layers.append(try XCTUnwrap(second.layers.first))
      let document = CraftNSDocument(model: source)
      service.controller.addDocument(document)
      defer { document.close() }
      try service.share(document)
      let share = try XCTUnwrap(service.shares.last)
      let path = "/v1/documents/\(share.id)/commands"
      let command: [String: Any] = [
        "command": "raw.exportBatch", "revision": service.revision(document.store),
        "parameters": ["layerIDs": source.layers.map { $0.id.uuidString }, "format": "tiff",
                       "workflow": ["depth": PixelDepth.u8.rawValue], "options": ["tiffCompression": "none"]],
      ]
      let disabled = try await helper.request(service, path: path, body: command)
      XCTAssertEqual(disabled.0.statusCode, 403)
      service.setDocumentTransfersEnabled(true)
      let result = try await helper.request(service, path: path, body: command)
      XCTAssertEqual(result.0.statusCode, 200, String(decoding: result.1.prefix(400), as: UTF8.self))
      XCTAssertEqual(result.0.value(forHTTPHeaderField: "Content-Type"), "application/zip")
      let items = try rawArchiveItems(result.1)
      XCTAssertEqual(items.map(\.0), ["Capture.tiff", "Capture_1.tiff"])
      var workflow = RawWorkflowOutput()
      workflow.depth = .u8
      for (index, item) in items.enumerated() {
        let settings = try XCTUnwrap(source.layers[index].smartObject?.rawDevelopment)
        let existing = try RawSourceIO.open(raw, fileName: "Capture.dng", settings: settings)
        let expected = try RawOpenMode.copy.output(from: existing, workflow: workflow)
        let encoded = try DocumentIO.prepareOutput(expected, format: .tiff, persistence: false,
          options: RasterEncodingOptions(tiffCompression: .some(.none)))
        switch encoded {
        case .data(let bytes): XCTAssertEqual(item.1, bytes)
        case .file(let file): XCTAssertEqual(item.1, try Data(contentsOf: file.url))
        }
      }
      XCTAssertEqual(document.store.document, source)
      XCTAssertTrue(document.store.session.undoStack.isEmpty)
    }
  }

  private func rawArchiveItems(_ archive: Data) throws -> [(String, Data)] {
    func word<T: FixedWidthInteger>(at offset: Int, _ type: T.Type) -> Int {
      archive.withUnsafeBytes { Int(T(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: type))) }
    }
    var cursor = 0
    var files: [(String, Data)] = []
    while archive.count - cursor >= 30 && word(at: cursor, UInt32.self) == 0x04034b50 {
      let count = word(at: cursor + 18, UInt32.self)
      let nameCount = word(at: cursor + 26, UInt16.self)
      let extraCount = word(at: cursor + 28, UInt16.self)
      let start = cursor + 30 + nameCount + extraCount
      guard start + count <= archive.count else { throw CocoaError(.fileReadCorruptFile) }
      let name = String(decoding: archive[(cursor + 30)..<(cursor + 30 + nameCount)], as: UTF8.self)
      files.append((name, archive.subdata(in: start..<(start + count))))
      cursor = start + count
    }
    return files
  }
}

extension RawFilmstripTests {
  @MainActor func testFilmstripTurnsSelectedPhotosRelativelyAndSavesOnlyEditedSources() async throws {
    _ = NSApplication.shared
    let raw = try fixture()
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let name = "Photato.OrientationTests.\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let controller = CraftDocumentController(workspaces: WorkspaceLibrary(),
      cameraRawPreferences: CameraRawPreferences(defaults: defaults))
    let crop = try RawCropBounds(left: 0.2, top: 0.2, right: 0.8, bottom: 0.7, angle: 9)
    var mirrored = RawDevelopment()
    mirrored.orientation = .upMirrored
    mirrored.crop = crop
    mirrored.adjustments.saturation = 18
    var third = RawDevelopment()
    third.orientation = .right
    let originalBytes = [raw, try RawSourceIO.dngWithSettings(raw, settings: mirrored),
      try RawSourceIO.dngWithSettings(raw, settings: third)]
    let urls = try originalBytes.enumerated().map { index, bytes in
      let file = folder.appendingPathComponent("Source-\(index + 1).dng")
      try bytes.write(to: file)
      return file
    }
    let workspace = RawFilmstripWorkspace(controller: controller)
    defer { workspace.close() }
    workspace.start(urls)
    await workspace.waitUntilIdle()
    XCTAssertNil(workspace.error)
    let original = workspace.photos
    XCTAssertEqual(original.count, 3)
    guard original.count == 3 else { return }
    let ids = original.map(\.id)
    let image = try XCTUnwrap(CGContext(data: nil, width: 8, height: 6,
      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.makeImage())
    workspace.updateThumbnail(image, settings: original[0].settings, photoID: ids[0])
    workspace.select(ids[1], extending: true)
    await workspace.waitUntilIdle()
    let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .shift],
      timestamp: 0, windowNumber: 0, context: nil, characters: "\u{F703}", charactersIgnoringModifiers: "\u{F703}",
      isARepeat: false, keyCode: 124))
    XCTAssertTrue(workspace.handleOrientationKey(key))
    XCTAssertEqual(workspace.photos.map(\.settings.orientation), [.right, .rightMirrored, .right])
    XCTAssertEqual(workspace.photos[1].settings.crop, crop)
    XCTAssertEqual(workspace.photos[1].settings.adjustments.saturation, 18)
    XCTAssertEqual(workspace.photos[2].settings, original[2].settings)
    XCTAssertTrue(workspace.thumbnail(for: workspace.photos[0])?.image === image)
    XCTAssertEqual(workspace.thumbnail(for: workspace.photos[0])?.orientation, .right)
    XCTAssertEqual(workspace.selection, Set(ids.prefix(2)))
    let active = workspace.activeID

    XCTAssertTrue(workspace.turn(.horizontal, contextPhoto: ids[2]))
    XCTAssertEqual(workspace.photos.map(\.settings.orientation), [.right, .rightMirrored, .leftMirrored])
    XCTAssertEqual(workspace.activeID, active)
    XCTAssertEqual(workspace.selection, Set(ids.prefix(2)))
    workspace.undoEdit()
    workspace.undoEdit()
    XCTAssertEqual(workspace.photos.map(\.settings), original.map(\.settings))
    XCTAssertFalse(workspace.canUndo)
    workspace.redoEdit()
    XCTAssertEqual(workspace.photos.map(\.settings.orientation), [.right, .rightMirrored, .right])

    workspace.finish(nil)
    await workspace.waitUntilIdle()
    XCTAssertTrue(workspace.closed)
    for (index, url) in urls.enumerated() {
      let bytes = try Data(contentsOf: url)
      if index == 2 { XCTAssertEqual(bytes, originalBytes[index]); continue }
      XCTAssertEqual(bytes[8..<originalBytes[index].count], originalBytes[index][8...])
      let reopened = try RawSourceIO.open(bytes, fileName: url.lastPathComponent)
      XCTAssertEqual(reopened.layers.first?.smartObject?.rawDevelopment?.orientation, index == 0 ? .right : .rightMirrored)
      XCTAssertEqual(reopened.layers.first?.smartObject?.rawDevelopment?.crop, original[index].settings.crop)
    }
  }

  @MainActor func testAuthenticatedRelativeRAWOrientationValidatesTheWholeBatchAndUndoesOnce() async throws {
    let raw = try fixture()
    var settings = RawDevelopment()
    settings.orientation = .upMirrored
    settings.crop = try RawCropBounds(left: 0.2, top: 0.2, right: 0.8, bottom: 0.7, angle: 9)
    var model = try RawSourceIO.open(raw, fileName: "First.dng")
    let mirrored = try RawSourceIO.open(raw, fileName: "Mirror.dng", settings: settings)
    let second = try XCTUnwrap(mirrored.layers.first)
    model.layers.append(second)
    let untreated = try XCTUnwrap(RawSourceIO.open(raw, fileName: "Untreated.dng").layers.first)
    model.layers.append(untreated)
    try model.validate()
    let original = model
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let ids = original.layers.prefix(2).map { $0.id.uuidString }
      let bad = try await helper.edit(service, shared, "raw.orient", [
        "layerIDs": [ids[0], UUID().uuidString], "operation": "rotateRight",
      ])
      XCTAssertEqual(bad, 422)
      let duplicate = try await helper.edit(service, shared, "raw.orient", [
        "layerIDs": [ids[0], ids[0]], "operation": "rotateRight",
      ])
      XCTAssertEqual(duplicate, 400)
      XCTAssertEqual(shared.store.document, original)
      XCTAssertTrue(shared.store.session.undoStack.isEmpty)

      let status = try await helper.edit(service, shared, "raw.orient", ["layerIDs": ids, "operation": "rotateRight"])
      XCTAssertEqual(status, 200)
      let result = shared.store.document
      XCTAssertEqual(result.layers.map { $0.smartObject?.rawDevelopment?.orientation }, [.right, .rightMirrored, nil])
      XCTAssertEqual(result.layers[1].smartObject?.rawDevelopment?.crop, settings.crop)
      XCTAssertEqual(result.layers.last, untreated)
      for (index, layer) in result.layers.prefix(2).enumerated() {
        XCTAssertEqual(layer.smartObject?.data, raw)
        guard case .raster(let before) = original.layers[index].content else { return XCTFail("Expected RAW pixels.") }
        XCTAssertEqual(layer.content, .raster(try RawOrientation.right.applying(to: before)))
      }
      XCTAssertEqual(shared.store.session.undoStack.count, 1)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }
}

extension RawFilmstripTests {
  func testCropSynchronizationFitsMeasuredMixedSensorFrames() throws {
    let smaller = CGSize(width: 360, height: 352)
    let larger = CGSize(width: 512, height: 384)
    let cases: [(RawCropBounds, CGSize, CGSize, [Float])] = [
      (try .init(left: 0, top: 0.207792, right: 1, bottom: 0.792208, aspectRatio: .init(width: 7, height: 4)),
        smaller, larger, [0.053121, 0.159521, 0.946879, 0.840479]),
      (try .init(left: 0.557891, top: 0.337838, right: 1, bottom: 1),
        smaller, larger, [0.581376, 0.228451, 0.976515, 1]),
      (try .init(left: 0.507256, top: 0.504727, right: 0.988889, bottom: 0.818535, angle: 12.5,
        aspectRatio: .init(width: 1, height: 1)), smaller, larger, [0.532841, 0.478807, 0.963304, 0.844455]),
      (try .init(left: 0, top: 0.2, right: 1, bottom: 0.8, aspectRatio: .init(width: 20, height: 9)),
        larger, smaller, [0, 0.269886, 1, 0.730114]),
    ]
    for (crop, source, target, adobe) in cases {
      let actual = try crop.synchronized(from: source, to: target)
      XCTAssertEqual(try crop.synchronized(from: source, to: source), crop)
      for (value, expected) in zip([actual.left, actual.top, actual.right, actual.bottom], adobe) {
        XCTAssertEqual(value, expected, accuracy: 0.000001)
      }
      XCTAssertEqual(actual.angle, crop.angle)
      XCTAssertEqual(actual.aspectRatio, crop.aspectRatio)
    }
  }

  @MainActor func testFilmstripSynchronizesCropAndGeometryWithUndoAndDNGSave() async throws {
    let raw = try fixture()
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let suite = "Photato.CropSyncTests.\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let controller = CraftDocumentController(workspaces: WorkspaceLibrary(),
      cameraRawPreferences: CameraRawPreferences(defaults: defaults))
    let crop = try RawCropBounds(left: 0, top: 0.2, right: 1, bottom: 0.8,
      aspectRatio: .init(width: 20, height: 9))
    var source = RawDevelopment()
    source.orientation = .up
    source.crop = crop
    var portrait = RawDevelopment()
    portrait.orientation = .right
    portrait.adjustments.saturation = 19
    portrait.geometry = RawGeometrySettings()
    portrait.geometry?.rotation = 7
    let bytes = [try RawSourceIO.dngWithSettings(raw, settings: source),
      try RawSourceIO.dngWithSettings(raw, settings: portrait), raw]
    let urls = try bytes.enumerated().map { index, data in
      let url = folder.appendingPathComponent("Source-\(index).dng")
      try data.write(to: url)
      return url
    }
    let workspace = RawFilmstripWorkspace(controller: controller)
    defer { workspace.close() }
    workspace.start(urls)
    await workspace.waitUntilIdle()
    let original = workspace.photos.map(\.settings)
    let ids = workspace.photos.map(\.id)
    XCTAssertEqual(ids.count, 3)
    guard ids.count == 3 else { return }
    workspace.select(ids[1], extending: true)
    workspace.navigate(-1)
    XCTAssertEqual(workspace.activeID, ids[0])
    XCTAssertEqual(workspace.selection, Set(ids.prefix(2)))
    XCTAssertFalse(workspace.synchronizationGroups.contains(.cropAndGeometry))
    workspace.synchronize(workspace.synchronizationGroups)
    XCTAssertNil(workspace.photos[1].settings.crop)
    XCTAssertEqual(workspace.photos[1].settings.geometry, original[1].geometry)
    workspace.undoEdit()

    let show = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.option],
      timestamp: 0, windowNumber: 0, context: nil, characters: "ß", charactersIgnoringModifiers: "s",
      isARepeat: false, keyCode: 1))
    XCTAssertTrue(workspace.handleSynchronizationKey(show))
    XCTAssertTrue(workspace.showingSynchronization)
    workspace.showingSynchronization = false
    workspace.synchronizationGroups = [.cropAndGeometry]
    let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.option, .shift],
      timestamp: 0, windowNumber: 0, context: nil, characters: "S", charactersIgnoringModifiers: "S",
      isARepeat: false, keyCode: 1))
    XCTAssertTrue(workspace.handleSynchronizationKey(key))
    let synced = workspace.photos.map(\.settings)
    XCTAssertEqual(synced[0], original[0])
    XCTAssertEqual(synced[1].crop, crop)
    XCTAssertEqual(synced[1].orientation, .right)
    XCTAssertNil(synced[1].geometry)
    XCTAssertEqual(synced[1].adjustments, original[1].adjustments)
    XCTAssertEqual(synced[2], original[2])
    workspace.undoEdit()
    XCTAssertEqual(workspace.photos.map(\.settings), original)
    XCTAssertFalse(workspace.canUndo)
    workspace.redoEdit()

    workspace.resetRawCrop()
    XCTAssertNil(workspace.photos[0].settings.crop)
    XCTAssertNil(workspace.photos[1].settings.crop)
    workspace.undoEdit()
    XCTAssertEqual(workspace.photos.map(\.settings), synced)
    workspace.finish(nil)
    await workspace.waitUntilIdle()
    XCTAssertNil(workspace.error)
    XCTAssertTrue(workspace.closed)
    XCTAssertEqual(try Data(contentsOf: urls[0]), bytes[0])
    XCTAssertEqual(try Data(contentsOf: urls[2]), bytes[2])
    let saved = try Data(contentsOf: urls[1])
    XCTAssertEqual(saved[8..<bytes[1].count], bytes[1][8...])
    let reopened = try RawSourceIO.open(saved, fileName: urls[1].lastPathComponent)
    XCTAssertEqual(reopened.layers.first?.smartObject?.rawDevelopment?.crop, crop)
    XCTAssertEqual(reopened.layers.first?.smartObject?.rawDevelopment?.orientation, .right)
  }

  @MainActor func testAuthenticatedCropSyncScalesExplicitSettingsAndClearsInOneUndo() async throws {
    let raw = try fixture()
    var target = RawDevelopment()
    target.orientation = .right
    target.adjustments.saturation = 19
    target.geometry = RawGeometrySettings()
    target.geometry?.rotation = 7
    let document = try RawSourceIO.open(raw, fileName: "Portrait.dng", settings: target)
    let layer = try XCTUnwrap(document.layers.first)
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: document)
      try service.share(shared)
      let ids = [layer.id.uuidString]
      let group = ["Crop & Geometry"]
      let settings = ["crop": ["left": 0.0, "top": 0.207792, "right": 1.0, "bottom": 0.792208,
        "aspectRatio": ["width": 7, "height": 4]] as [String: Any]]
      let bad = try await helper.edit(service, shared, "raw.synchronize", [
        "settings": settings, "sourceSize": ["width": 360.5, "height": 352],
        "targetLayerIDs": ids, "groups": group,
      ])
      XCTAssertEqual(bad, 400)
      XCTAssertEqual(shared.store.document, document)
      XCTAssertTrue(shared.store.session.undoStack.isEmpty)
      let status = try await helper.edit(service, shared, "raw.synchronize", [
        "settings": settings, "sourceSize": ["width": 360, "height": 352],
        "targetLayerIDs": ids, "groups": group,
      ])
      XCTAssertEqual(status, 200)
      let developed = try XCTUnwrap(shared.store.document.layers.first?.smartObject)
      let crop = try XCTUnwrap(developed.rawDevelopment?.crop)
      XCTAssertEqual(crop.left, 0.053121, accuracy: 0.000001)
      XCTAssertEqual(crop.top, 0.159521, accuracy: 0.000001)
      XCTAssertEqual(crop.aspectRatio, try .init(width: 7, height: 4))
      XCTAssertEqual(developed.rawDevelopment?.orientation, .right)
      XCTAssertEqual(developed.rawDevelopment?.adjustments.saturation, 19)
      XCTAssertNil(developed.rawDevelopment?.geometry)
      XCTAssertEqual(developed.data, raw)
      XCTAssertEqual(shared.store.session.undoStack.count, 1)

      let clear = try await helper.edit(service, shared, "raw.synchronize", [
        "settings": [:] as [String: Any], "targetLayerIDs": ids, "groups": group,
      ])
      XCTAssertEqual(clear, 200)
      XCTAssertNil(shared.store.document.layers.first?.smartObject?.rawDevelopment?.crop)
      let undoClear = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undoClear, 200)
      XCTAssertEqual(shared.store.document.layers.first?.smartObject, developed)
      let undoSync = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undoSync, 200)
      XCTAssertEqual(shared.store.document, document)
    }
  }
}

extension RawFilmstripTests {
  @MainActor func testRawSettingsClipboardKeepsOnlySelectedGroupsAndHandlesRenderedTargets() throws {
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    pasteboard.clearContents()
    XCTAssertNil(try RawSettingsClipboard.read(from: pasteboard))
    var source = RawDevelopment()
    source.orientation = .right
    source.crop = try RawCropBounds(left: 0.2, top: 0.1, right: 0.8, bottom: 0.9)
    source.adjustments.exposure = 0.85
    source.adjustments.saturation = 35
    let recipe = try RawSettingsRecipe(from: source, groups: [.light], sensor: nil)
    try RawSettingsClipboard.write(recipe, to: pasteboard)
    let copied = try XCTUnwrap(RawSettingsClipboard.read(from: pasteboard))
    XCTAssertEqual(copied.groups, [.light])
    XCTAssertEqual(copied.settings.adjustments.exposure, 0.85)
    XCTAssertEqual(copied.settings.adjustments.saturation, 0)
    XCTAssertNil(copied.settings.crop)
    XCTAssertNil(copied.settings.orientation)
    XCTAssertNil(copied.sourceSize)
    let workspace = CameraRawWorkspace()
    var target = CameraRawSettings()
    target.exposure = -0.5
    target.saturation = -22
    workspace.change(target, remember: false)
    try workspace.pasteSettings(copied)
    XCTAssertEqual(workspace.settings.exposure, 0.85)
    XCTAssertEqual(workspace.settings.saturation, -22)
    workspace.undo()
    XCTAssertEqual(workspace.settings, target)

    pasteboard.clearContents()
    pasteboard.setData(Data(repeating: 32, count: RawSettingsRecipe.maximumBytes + 1), forType: RawSettingsClipboard.type)
    XCTAssertThrowsError(try RawSettingsClipboard.read(from: pasteboard))
    XCTAssertEqual(workspace.settings, target)
  }

  @MainActor func testFilmstripPastesSettingsAfterClosingTheDonorSession() async throws {
    let raw = try fixture()
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let name = "Photato.SettingsClipboardTests.\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let controller = CraftDocumentController(workspaces: WorkspaceLibrary(),
      cameraRawPreferences: CameraRawPreferences(defaults: defaults))
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    var donor = RawDevelopment()
    donor.orientation = .up
    donor.crop = try RawCropBounds(left: 0.1, top: 0.2, right: 0.75, bottom: 0.8, aspectRatio: .init(width: 13, height: 9))
    donor.adjustments.exposure = 0.85
    donor.adjustments.saturation = 19
    let donorFile = folder.appendingPathComponent("Donor.dng")
    try RawSourceIO.dngWithSettings(raw, settings: donor).write(to: donorFile)
    let sourceWorkspace = RawFilmstripWorkspace(controller: controller)
    sourceWorkspace.start([donorFile])
    await sourceWorkspace.waitUntilIdle()
    let recipe = try XCTUnwrap(sourceWorkspace.copySettings([.cropAndGeometry]))
    XCTAssertEqual(recipe.sourceSize?.width, 512)
    XCTAssertEqual(recipe.sourceSize?.height, 384)
    try RawSettingsClipboard.write(recipe, to: pasteboard)
    sourceWorkspace.close()

    let urls = try [RawOrientation.up, .right, .upMirrored].enumerated().map { index, orientation in
      let url = folder.appendingPathComponent("Target-\(index).dng")
      var settings = RawDevelopment()
      settings.orientation = orientation
      settings.adjustments.exposure = Float(index) * -0.5
      settings.adjustments.saturation = Float(index) * 10
      try RawSourceIO.dngWithSettings(raw, settings: settings).write(to: url)
      return url
    }
    let workspace = RawFilmstripWorkspace(controller: controller)
    defer { workspace.close() }
    workspace.start(urls)
    await workspace.waitUntilIdle()
    let original = workspace.photos.map(\.settings)
    let ids = workspace.photos.map(\.id)
    XCTAssertEqual(ids.count, 3)
    guard ids.count == 3 else { return }
    workspace.select(ids[1], extending: true)
    try workspace.pasteSettings(try XCTUnwrap(RawSettingsClipboard.read(from: pasteboard)))
    for index in 0..<2 {
      XCTAssertEqual(workspace.photos[index].settings.crop, donor.crop)
      XCTAssertEqual(workspace.photos[index].settings.orientation, original[index].orientation)
      XCTAssertEqual(workspace.photos[index].settings.adjustments, original[index].adjustments)
    }
    XCTAssertEqual(workspace.photos[2].settings, original[2])
    XCTAssertTrue(workspace.canUndo)
    workspace.undoEdit()
    XCTAssertEqual(workspace.photos.map(\.settings), original)
    XCTAssertFalse(workspace.canUndo)
    workspace.redoEdit()
    XCTAssertEqual(workspace.photos[1].settings.crop, donor.crop)
  }

  @MainActor func testAuthenticatedRawSettingsCopyIsReadOnlyAndRecipePastesThroughSync() async throws {
    let raw = try fixture()
    var source = RawDevelopment()
    source.orientation = .up
    source.adjustments.exposure = 0.85
    source.adjustments.saturation = 37
    source.crop = try RawCropBounds(left: 0.1, top: 0.2, right: 0.75, bottom: 0.8)
    var original = try RawSourceIO.open(raw, fileName: "Donor.dng", settings: source)
    let donor = try XCTUnwrap(original.layers.first?.id)
    var target = RawDevelopment()
    target.orientation = .right
    target.adjustments.exposure = -0.3
    let item = try XCTUnwrap(RawSourceIO.open(raw, fileName: "Target.dng", settings: target).layers.first)
    original.layers.append(item)
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.last)
      let path = "/v1/documents/\(share.id)/commands"
      let revision = service.revision(shared.store)
      let stale = try await helper.request(service, path: path, body: [
        "command": "raw.settings.copy", "revision": "stale",
        "parameters": ["layerID": donor.uuidString],
      ])
      XCTAssertEqual(stale.0.statusCode, 409)
      let invalid = try await helper.request(service, path: path, body: [
        "command": "raw.settings.copy", "revision": revision,
        "parameters": ["layerID": donor.uuidString, "groups": ["Light", "Light"]],
      ])
      XCTAssertEqual(invalid.0.statusCode, 400)
      let defaultCopy = try await helper.request(service, path: path, body: [
        "command": "raw.settings.copy", "revision": revision,
        "parameters": ["layerID": donor.uuidString],
      ])
      XCTAssertEqual(defaultCopy.0.statusCode, 200, String(decoding: defaultCopy.1, as: UTF8.self))
      let defaultResult = try XCTUnwrap(JSONSerialization.jsonObject(with: defaultCopy.1) as? [String: Any])
      let defaultRecipe = try XCTUnwrap(defaultResult["recipe"] as? [String: Any])
      XCTAssertFalse(try XCTUnwrap(defaultRecipe["groups"] as? [String]).contains("Crop & Geometry"))
      XCTAssertNil((defaultRecipe["settings"] as? [String: Any])?["crop"])
      let copied = try await helper.request(service, path: path, body: [
        "command": "raw.settings.copy", "revision": revision,
        "parameters": ["layerID": donor.uuidString, "groups": ["Crop & Geometry"]],
      ])
      XCTAssertEqual(copied.0.statusCode, 200, String(decoding: copied.1, as: UTF8.self))
      XCTAssertEqual(shared.store.document, original)
      XCTAssertEqual(service.revision(shared.store), revision)
      XCTAssertTrue(shared.store.session.undoStack.isEmpty)
      let response = try XCTUnwrap(JSONSerialization.jsonObject(with: copied.1) as? [String: Any])
      var parameters = try XCTUnwrap(response["recipe"] as? [String: Any])
      XCTAssertEqual(parameters["groups"] as? [String], ["Crop & Geometry"])
      XCTAssertEqual((parameters["sourceSize"] as? [String: Int])?["width"], 512)
      parameters["targetLayerIDs"] = [item.id.uuidString]
      let applied = try await helper.edit(service, shared, "raw.synchronize", parameters)
      XCTAssertEqual(applied, 200)
      let saved = try XCTUnwrap(shared.store.document.layers.last?.smartObject?.rawDevelopment)
      XCTAssertEqual(saved.crop, source.crop)
      XCTAssertEqual(saved.orientation, .right)
      XCTAssertEqual(saved.adjustments, target.adjustments)
      XCTAssertEqual(shared.store.session.undoStack.count, 1)
      let undone = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undone, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }
}

extension RawFilmstripTests {
  private func adobeGuidedSettings(angle: Float = 0, constrained: Bool = true) throws -> RawDevelopment {
    let guides = [
      RawUprightGuide(axis: .vertical, start: PathPoint(0.244444444, 0.099431818), end: PathPoint(0.105555556, 0.832386364)),
      RawUprightGuide(axis: .vertical, start: PathPoint(0.8, 0.181818182), end: PathPoint(0.916666667, 0.869318182)),
      RawUprightGuide(axis: .horizontal, start: PathPoint(0.244444444, 0.099431818), end: PathPoint(0.8, 0.181818182)),
      RawUprightGuide(axis: .horizontal, start: PathPoint(0.105555556, 0.832386364), end: PathPoint(0.916666667, 0.869318182)),
    ]
    let projection = try ProjectiveTransform([
      0.905802060, 0.276320943, -0.091061502, -0.192967232, 1.259089153, -0.033060961,
      -0.194148764, 0.520947683, 0.836600541,
    ])
    var geometry = RawGeometrySettings()
    geometry.guided = RawGuidedUpright(guides: guides, projection: projection)
    geometry.constrainCrop = constrained
    var settings = RawDevelopment()
    settings.orientation = .up
    settings.geometry = geometry
    settings.crop = try RawCropBounds(left: 0.352872, top: 0.180061, right: 0.95, bottom: 0.835227, angle: angle)
    return settings
  }

  func testGuidedCropTransferMatchesAdobeAcrossTurnsAndMirrors() throws {
    let size = CGSize(width: 360, height: 352)
    let scenarios: [(RawOrientation, [Double], [[Float]])] = [
      (.right, [1.259089153, 0.192967232, -0.226028193, 0.244626740, 1.099950824, -0.172288781,
        0.520947683, 0.194148764, 0.642451777],
        [[0.204449, 0.039159, 0.801577, 0.694325], [0.20908, 0.020981, 0.806208, 0.676147],
          [0.20908, 0.071476, 0.806208, 0.726643]]),
      (.left, [0.738141470, -0.001181532, 0.131520032, -0.276320943, 0.905802060, 0.185259441,
        -0.520947683, -0.194148764, 1.357548224],
        [[0.198423, 0.305675, 0.795551, 0.960841], [0.193792, 0.323853, 0.79092, 0.979019],
          [0.193792, 0.273357, 0.79092, 0.928524]]),
      (.down, [1.099950824, -0.244626740, 0.072337959, 0.001181532, 0.738141470, 0.130338500,
        0.194148764, -0.520947683, 1.163399460],
        [[0.05, 0.164773, 0.647128, 0.819939], [0.05, 0.164773, 0.647128, 0.819939],
          [0.05, 0.164773, 0.647128, 0.819939]]),
      (.upMirrored, [1.099950824, 0.244626740, -0.172288781, 0.192967232, 1.259089153, -0.226028193,
        0.194148764, 0.520947683, 0.642451777],
        [[0.05, 0.180061, 0.647128, 0.835227], [0.05, 0.180061, 0.647128, 0.835227],
          [0.149853, 0.108585, 0.547275, 0.906703]]),
    ]
    for (orientation, projected, expectedBounds) in scenarios {
      let mapping = orientation.inverse.transform(width: 1, height: 1)
      let angles: [Float] = [0, 0, 8]
      for (index, angle) in angles.enumerated() {
        let source = try adobeGuidedSettings(angle: angle, constrained: index == 0)
        var geometry = try XCTUnwrap(source.geometry)
        geometry.guided = try XCTUnwrap(geometry.guided).reoriented(by: mapping)
        let values = try XCTUnwrap(geometry.guided?.projection?.values)
        for (value, expected) in zip(values, projected) { XCTAssertEqual(value, expected, accuracy: 0.000000004) }
        let guides = try XCTUnwrap(geometry.guided?.guides)
        XCTAssertEqual(guides.map(\.axis), orientation.swapsAxes
          ? [.horizontal, .horizontal, .vertical, .vertical] : [.vertical, .vertical, .horizontal, .horizontal])
        let crop = try RawGeometryRenderer.synchronizeGuidedCrop(try XCTUnwrap(source.crop), from: size, to: size,
          mapping: mapping, geometry: geometry)
        let tolerance: Float = angle == 0 ? 0.000001 : 0.0000015
        for (actual, reference) in zip([crop.left, crop.top, crop.right, crop.bottom], expectedBounds[index]) {
          XCTAssertEqual(actual, reference, accuracy: tolerance)
        }
        XCTAssertEqual(crop.angleDegrees, orientation == .upMirrored ? -angle : angle)
      }
    }
  }

  @MainActor func testFilmstripGuidedPasteKeepsRotatedDonorPresentationAndOneUndo() async throws {
    let raw = try fixture()
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let name = "Photato.GuidedClipboardTests.\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let controller = CraftDocumentController(workspaces: WorkspaceLibrary(),
      cameraRawPreferences: CameraRawPreferences(defaults: defaults))
    var donor = try adobeGuidedSettings(constrained: false)
    donor.orientation = .right
    let donorFile = folder.appendingPathComponent("Donor.dng")
    try RawSourceIO.dngWithSettings(raw, settings: donor).write(to: donorFile)
    var source = RawDevelopment()
    source.orientation = .upMirrored
    source.adjustments.saturation = 16
    let targetFile = folder.appendingPathComponent("Target.dng")
    try RawSourceIO.dngWithSettings(raw, settings: source).write(to: targetFile)
    let workspace = RawFilmstripWorkspace(controller: controller)
    defer { workspace.close() }
    workspace.start([donorFile, targetFile])
    await workspace.waitUntilIdle()
    let original = workspace.photos.map(\.settings)
    let ids = workspace.photos.map(\.id)
    XCTAssertEqual(ids.count, 2)
    guard ids.count == 2 else { return }
    let recipe = try XCTUnwrap(workspace.copySettings([.cropAndGeometry]))
    XCTAssertEqual(recipe.settings.orientation, .right)
    workspace.select(ids[1])
    try workspace.pasteSettings(try RawSettingsRecipe.decode(JSONEncoder().encode(recipe)))
    let updated = workspace.photos[1].settings
    XCTAssertEqual(updated.orientation, .upMirrored)
    XCTAssertEqual(updated.adjustments.saturation, 16)
    let guide = try XCTUnwrap(updated.geometry?.guided?.guides.first)
    XCTAssertEqual(guide.axis, .horizontal)
    XCTAssertEqual(guide.start.x, 0.099431818, accuracy: 0.000000003)
    XCTAssertEqual(guide.start.y, 0.244444444, accuracy: 0.000000003)
    workspace.undoEdit()
    XCTAssertEqual(workspace.photos.map(\.settings), original)
    XCTAssertFalse(workspace.canUndo)
    workspace.redoEdit()
    XCTAssertEqual(workspace.photos[1].settings, updated)
  }

  @MainActor func testAuthenticatedGuidedCropTransferRetainsProjectionAndGeometryOnlyCropGuard() async throws {
    let raw = try fixture()
    let guideSettings = try adobeGuidedSettings(constrained: false)
    var original = try RawSourceIO.open(raw, fileName: "Guided.dng", settings: guideSettings)
    let donor = try XCTUnwrap(original.layers.first?.id)
    var target = RawDevelopment()
    target.orientation = .right
    target.crop = try RawCropBounds(left: 0.25, top: 0.25, right: 0.75, bottom: 0.75)
    let item = try XCTUnwrap(RawSourceIO.open(raw, fileName: "Portrait.dng", settings: target).layers.first)
    original.layers.append(item)
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let settings: [String: Any] = ["sourceLayerID": donor.uuidString, "targetLayerIDs": [item.id.uuidString]]
      var parameters = settings
      parameters["groups"] = ["Geometry"]
      let geometryOnly = try await helper.edit(service, shared, "raw.synchronize", parameters)
      XCTAssertEqual(geometryOnly, 200)
      XCTAssertEqual(shared.store.document.layers.last?.smartObject?.rawDevelopment?.crop, target.crop)
      let restored = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(restored, 200)
      parameters["groups"] = ["Crop & Geometry"]
      let synced = try await helper.edit(service, shared, "raw.synchronize", parameters)
      XCTAssertEqual(synced, 200)
      let object = try XCTUnwrap(shared.store.document.layers.last?.smartObject)
      let result = try XCTUnwrap(object.rawDevelopment)
      XCTAssertEqual(result.orientation, .right)
      let projection = try XCTUnwrap(result.geometry?.guided?.projection)
      XCTAssertEqual(projection.values[0], 1.259089153, accuracy: 0.000000004)
      let crop = try XCTUnwrap(result.crop)
      XCTAssertEqual(crop.left, 0.20908, accuracy: 0.000001)
      XCTAssertEqual(crop.top, 0.020981, accuracy: 0.000001)
      XCTAssertEqual(crop.right, 0.806208, accuracy: 0.000001)
      XCTAssertEqual(crop.bottom, 0.676147, accuracy: 0.000001)
      XCTAssertEqual(object.data, raw)
      XCTAssertEqual(shared.store.session.undoStack.count, 1)
    }
  }
}

extension RawFilmstripTests {
  @MainActor func testAuthenticatedLinearMaskDevelopInspectUndoAndDNG() async throws {
    let raw = try fixture()
    let original = try RawSourceIO.open(raw, fileName: "Linear-Gradient.dng", depth: .f32)
    let layer = try XCTUnwrap(original.layers.first)
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.last)
      let path = "/v1/documents/\(share.id)/commands"
      let mask = RawLinearMask(name: "Window light", full: PathPoint(0.25, 0.5), zero: PathPoint(0.75, 0.5),
        adjustments: ["exposure": -1.25, "saturation": -20])
      func params(_ mask: RawLinearMask) throws -> [String: Any] {
        ["layerID": layer.id.uuidString, "settings":
          ["localMasks": try JSONSerialization.jsonObject(with: JSONEncoder().encode([mask]))]]
      }
      var invalid = mask
      invalid.zero = invalid.full
      let rejected = try await helper.edit(service, shared, "raw.develop", params(invalid))
      XCTAssertEqual(rejected, 400)
      XCTAssertEqual(shared.store.document, original)
      let status = try await helper.edit(service, shared, "raw.develop", params(mask))
      XCTAssertEqual(status, 200)
      let updated = try XCTUnwrap(shared.store.document.layers.first)
      XCTAssertEqual(updated.smartObject?.rawDevelopment?.localMasks, [mask])
      guard case .raster(let source) = layer.content, case .raster(let output) = updated.content else {
        return XCTFail("Expected native RAW rasters.")
      }
      XCTAssertEqual(source.linearPixel(x: 511, y: 32), output.linearPixel(x: 511, y: 32))
      XCTAssertNotEqual(source.linearPixel(x: 0, y: 32), output.linearPixel(x: 0, y: 32))
      let inspected = try await helper.request(service, path: path, body: [
        "command": "raw.inspect", "revision": service.revision(shared.store),
        "parameters": ["layerID": layer.id.uuidString],
      ])
      XCTAssertEqual(inspected.0.statusCode, 200)
      let body = try XCTUnwrap(JSONSerialization.jsonObject(with: inspected.1) as? [String: Any])
      let settings = try XCTUnwrap(body["settings"] as? [String: Any])
      XCTAssertEqual((settings["localMasks"] as? [[String: Any]])?.first?["name"] as? String, mask.name)
      service.setDocumentTransfersEnabled(true)
      let downloaded = try await helper.request(service,
        path: "/v1/documents/\(share.id)/smart-objects/\(layer.id)/source.dng")
      XCTAssertEqual(downloaded.0.statusCode, 200)
      guard downloaded.0.statusCode == 200, downloaded.1.count >= raw.count else {
        return XCTFail(String(decoding: downloaded.1, as: UTF8.self))
      }
      XCTAssertEqual(downloaded.1[8..<raw.count], raw[8...])
      let reopened = try RawSourceIO.open(downloaded.1, fileName: "Edited.dng", depth: .f32)
      XCTAssertEqual(reopened.layers.first?.smartObject?.rawDevelopment?.localMasks, [mask])
      XCTAssertEqual(reopened.layers.first?.content, updated.content)
      XCTAssertEqual(shared.store.session.undoStack.count, 1)
      let undone = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undone, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }
}

extension RawFilmstripTests {
  @MainActor func testAuthenticatedRadialMaskSharesNativeRecipeAndPixelOutput() async throws {
    let raw = try fixture()
    let original = try RawSourceIO.open(raw, fileName: "Radial-Gradient.dng", depth: .f32)
    let layer = try XCTUnwrap(original.layers.first)
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.last)
      let mask = RawLocalMask(name: "Radial", gradientName: "Radial Gradient 1",
        full: PathPoint(0.2, 0.2), zero: PathPoint(0.8, 0.8),
        adjustments: ["exposure": -1], radial: RawRadialGradient(feather: 25))
      var settings = RawDevelopment()
      settings.localMasks = [mask]
      var expected = original
      try RawSourceIO.command(in: original, layerID: layer.id, settings: settings).apply(to: &expected)
      let parameters: [String: Any] = ["layerID": layer.id.uuidString,
        "settings": ["localMasks": try JSONSerialization.jsonObject(with: JSONEncoder().encode([mask]))]]
      let status = try await helper.edit(service, shared, "raw.develop", parameters)
      XCTAssertEqual(status, 200)
      XCTAssertEqual(shared.store.document.layers.first?.content, expected.layers.first?.content)
      XCTAssertEqual(shared.store.document.layers.first?.smartObject?.rawDevelopment?.localMasks, [mask])
      service.setDocumentTransfersEnabled(true)
      let downloaded = try await helper.request(service,
        path: "/v1/documents/\(share.id)/smart-objects/\(layer.id)/source.dng")
      XCTAssertEqual(downloaded.0.statusCode, 200)
      guard downloaded.0.statusCode == 200, downloaded.1.count >= raw.count else {
        return XCTFail("Expected a retained-sensor DNG.")
      }
      XCTAssertEqual(downloaded.1[8..<raw.count], raw[8...])
      let reopened = try RawSourceIO.open(downloaded.1, fileName: "Radial-Export.dng", depth: .f32)
      XCTAssertEqual(reopened.layers.first?.smartObject?.rawDevelopment?.localMasks, [mask])
      XCTAssertEqual(reopened.layers.first?.content, expected.layers.first?.content)
    }
  }
}

extension RawFilmstripTests {
  func testRadialCursorModifiersMatchTheCapturedDrag() {
    typealias Drag = ToolCursor.RawRadialDrag
    let modifiers: [NSEvent.ModifierFlags] = [.shift, .option, .control, .command]
    for combination in 0..<16 {
      let flags = NSEvent.ModifierFlags(rawValue: modifiers.enumerated().reduce(UInt(0)) { value, modifier in
        value | (combination & (1 << modifier.offset) != 0 ? modifier.element.rawValue : 0)
      })
      let shift = combination & 1 != 0
      let constrained = Drag.constrains(flags)
      let badge: ToolCursor.Badge? = shift ? .constrain : nil
      XCTAssertEqual(constrained, shift)
      XCTAssertEqual(Drag.create.cursor(constrained: constrained, active: false),
        shift ? .symbol("scope", badge) : .crosshair)
      XCTAssertEqual(Drag.move.cursor(constrained: constrained, active: true),
        shift ? .symbol("arrow.up.and.down.and.arrow.left.and.right", badge) : .closedHand)
      XCTAssertEqual(Drag.resizeX.cursor(constrained: constrained, active: true), .symbol("arrow.left.and.right", badge))
      XCTAssertEqual(Drag.resizeY.cursor(constrained: constrained, active: true), .symbol("arrow.up.and.down", badge))
      XCTAssertEqual(Drag.rotate.cursor(constrained: constrained, active: true), .symbol("arrow.clockwise", badge))
    }
  }
}
