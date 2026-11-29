import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class RawAutomaticMaskWorkflowTests: XCTestCase {
  private struct LeftHalfDetector: ForegroundDetecting {
    func mask(for image: Surface) async throws -> SelectionMask {
      let row = (0..<image.width).map { $0 < image.width / 2 ? UInt8.max : 0 }
      let samples = (0..<image.height).flatMap { _ in row }
      return try SelectionMask(width: image.width, height: image.height, bytes: samples)
    }
  }

  private actor PausedDetector: ForegroundDetecting {
    private var begin: CheckedContinuation<Void, Never>?
    private var resume: CheckedContinuation<Void, Never>?

    func waitForDetection() async {
      if resume != nil { return }
      await withCheckedContinuation { begin = $0 }
    }

    func allowResult() {
      resume?.resume()
      resume = nil
    }

    func mask(for image: Surface) async throws -> SelectionMask {
      await withCheckedContinuation { continuation in
        resume = continuation
        begin?.resume()
        begin = nil
      }
      return try await LeftHalfDetector().mask(for: image)
    }
  }

  @MainActor func testChangingTheRawDraftCancelsLateAutomaticDetection() async throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/Raw/synthetic-bayer.dng")
    let document = try RawSourceIO.open(Data(contentsOf: fixture), fileName: "Cancellation.dng")
    let layer = try XCTUnwrap(document.layers.first)
    let workspace = CameraRawWorkspace()
    await workspace.prepare(document: document,
      draft: FilterDraft(id: layer.id, filter: RasterFilter(.cameraRaw), rawDevelopment: layer.smartObject?.rawDevelopment))
    defer { workspace.close() }
    guard workspace.ready else { XCTFail("The RAW draft did not finish preparing."); return }
    let detector = PausedDetector()
    workspace.addAutomaticMask(.init(region: .subject), detector: detector) { _, _ in
      XCTFail("A superseded mask request changed the draft.")
    }
    await detector.waitForDetection()
    XCTAssertEqual(workspace.automaticMaskRegion, .subject)
    var updated = try XCTUnwrap(workspace.sensorSettings)
    updated.exposure = 0.5
    workspace.changeSensor(updated)
    await detector.allowResult()
    await workspace.task?.value
    XCTAssertTrue(workspace.ready)
    XCTAssertNil(workspace.automaticMaskRegion)
    XCTAssertNil(workspace.automaticMaskError)
    XCTAssertNil(workspace.sensorSettings?.localMasks)
    XCTAssertEqual(workspace.sensorSettings?.exposure, 0.5)
    XCTAssertEqual(workspace.undoStates.count, 1)
  }

  @MainActor func testRenderedMaskDetectionUsesLayerCoordinatesAndKeepsTheRecipeEditable() async throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/Raw/camera-raw-filter-mask-source.png")
    var original = try RasterIO.read(Data(contentsOf: fixture))
    original.width += 43
    original.layers[0].x = 43
    let layerID = original.layers[0].id
    let workspace = CameraRawWorkspace()
    defer { workspace.close() }
    await workspace.prepare(document: original, draft: FilterDraft(id: layerID, filter: RasterFilter(.cameraRaw)))
    XCTAssertTrue(workspace.ready)
    let completed = expectation(description: "RGB subject coverage")
    workspace.addAutomaticMask(.init(region: .subject), detector: LeftHalfDetector()) { _, _ in
      completed.fulfill()
    }
    await XCTWaiter.fulfillment(of: [completed], timeout: 5)
    await workspace.task?.value
    let initial = try XCTUnwrap(workspace.settings.renderedMasks?.first)
    let subject = try XCTUnwrap(initial.automatic)
    XCTAssertEqual(subject.region, .subject)
    XCTAssertEqual(subject.width, 512)
    XCTAssertEqual(subject.height, 384)
    XCTAssertEqual(subject.sampler().coverage(at: PathPoint(0.25, 0.5)), 1)
    XCTAssertEqual(subject.sampler().coverage(at: PathPoint(0.75, 0.5)), 0)
    workspace.undo()
    XCTAssertNil(workspace.settings.renderedMasks)

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      shared.store.foregroundDetector = LeftHalfDetector()
      try service.share(shared)
      let id = try XCTUnwrap(service.shares.first?.id)
      let revision = service.revision(shared.store)
      let path = "/v1/documents/\(id)/commands"
      let (status, catalogue) = try await helper.request(service, path: "/v1/capabilities")
      XCTAssertEqual(status.statusCode, 200)
      let capabilities = try XCTUnwrap(JSONSerialization.jsonObject(with: catalogue) as? [String: Any])
      let commands = try XCTUnwrap(capabilities["commands"] as? [[String: Any]])
      XCTAssertEqual(commands.count, AutomationTests.expectedCommandCount)
      XCTAssertTrue(commands.contains { $0["command"] as? String == CameraRawDetectorAPI.name })
      let response = try await helper.request(service, path: path, body: [
        "command": CameraRawDetectorAPI.name, "revision": revision,
        "parameters": ["layerID": layerID.uuidString, "automaticMask": ["region": "background"]],
      ])
      XCTAssertEqual(response.0.statusCode, 200, String(decoding: response.1, as: UTF8.self))
      let body = try XCTUnwrap(JSONSerialization.jsonObject(with: response.1) as? [String: Any])
      let settingsData = try JSONSerialization.data(withJSONObject: try XCTUnwrap(body["settings"]))
      var settings = try CameraRawSettings.decodeJSON(settingsData)
      var mask = try XCTUnwrap(settings.renderedMasks?.first)
      let background = try XCTUnwrap(mask.automatic)
      XCTAssertEqual(background.width, 512)
      XCTAssertEqual(background.region, .background)
      XCTAssertEqual(background.sampler().coverage(at: PathPoint(0.25, 0.5)), 0)
      XCTAssertEqual(background.sampler().coverage(at: PathPoint(0.75, 0.5)), 1)
      XCTAssertEqual(body["groupID"] as? String, mask.id.uuidString)
      XCTAssertEqual(body["revision"] as? String, revision)
      XCTAssertEqual(service.revision(shared.store), revision)
      XCTAssertEqual(shared.store.document, original)

      mask[.exposure] = 0.5
      settings.renderedMasks = [mask]
      let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings))
      let applied = try await helper.edit(service, shared, "filter.apply",
        ["layerID": layerID.uuidString, "filter": ["kind": "cameraRaw", "cameraRaw": json]])
      XCTAssertEqual(applied, 200)
      XCTAssertNotEqual(shared.store.document, original)
      let undone = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undone, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }

  func testSavedAutomaticCoverageComposesAndTransformsWithoutChangingSamples() throws {
    let mask = try SelectionMask(width: 3, height: 2, bytes: [0, 36, 255, 83, 169, 224])
    let subject = try RawAutomaticMask(region: .subject, coverage: mask)
    let background = try RawAutomaticMask(region: .background, coverage: mask)
    var settings = RawDevelopment()
    let initial = try RawAutomaticMaskEdit(region: .subject).applying(subject, to: settings)
    settings = initial.settings
    let addition = RawAutomaticMaskEdit(region: .background, target: initial.group, operation: .subtract)
    settings = try addition.applying(background, to: settings).settings
    let group = try XCTUnwrap(settings.localMasks?.first)
    let combined = try RawMaskCoverage(mask: group, size: CGSize(width: 3, height: 2))
    let original = subject.sampler()
    let complement = background.sampler()
    for y in 0..<2 {
      for x in 0..<3 {
        let point = PathPoint((Double(x) + 0.5) / 3, (Double(y) + 0.5) / 2)
        let sample = Float(try mask.bytes[y * 3 + x]) / 255
        XCTAssertEqual(original.coverage(at: point), sample, accuracy: 0.000_001)
        XCTAssertEqual(complement.coverage(at: point), 1 - sample, accuracy: 0.000_001)
        XCTAssertEqual(combined.coverage(at: point), sample * sample, accuracy: 0.000_001)
        for turn in RawOrientation.allCases {
          let transform = turn.transform(width: 1, height: 1)
          let moved = try subject.transformed(transform).sampler()
          XCTAssertEqual(moved.coverage(at: point.transformed(transform)), sample, accuracy: 0.000_001)
        }
      }
    }
    XCTAssertEqual(try RawDevelopment.decodeJSON(JSONEncoder().encode(settings)), settings)
    let packet = try CameraRawXMP.write(settings)
    XCTAssertEqual(try CameraRawXMP.read(packet, into: RawDevelopment()), settings)
    XCTAssertThrowsError(try RawAutomaticMaskEdit(region: .subject, operation: .intersect).applying(subject, to: settings))

    let encoded = try JSONEncoder().encode(subject)
    var payload = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    let compressed = try XCTUnwrap(payload["deflatedCoverage"] as? String)
    payload["deflatedCoverage"] = (try XCTUnwrap(Data(base64Encoded: compressed)) + Data([0])).base64EncodedString()
    XCTAssertThrowsError(try JSONDecoder().decode(RawAutomaticMask.self,
      from: JSONSerialization.data(withJSONObject: payload)))
  }

  @MainActor func testAutomaticRawAPIHistoryDNGAndArchiveRetainCoverage() async throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/Raw/synthetic-bayer.dng")
    let source = try Data(contentsOf: fixture)
    let original = try RawSourceIO.open(source, fileName: "Automatic masks.dng")
    let layer = try XCTUnwrap(original.activeLayerID)
    let display = PathPoint(0.2, 0.65)
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      shared.store.foregroundDetector = LeftHalfDetector()
      service.setDocumentTransfersEnabled(true)
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.first)
      let path = "/v1/documents/\(share.id)"
      let malformed = try await helper.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "automaticMask": ["region": "subject", "operation": "subtract"]])
      XCTAssertEqual(malformed, 400)
      XCTAssertEqual(shared.store.document, original)
      let added = try await helper.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "automaticMask": ["region": "subject"]], timeout: 30)
      XCTAssertEqual(added, 200)
      var current = try XCTUnwrap(shared.store.document.layers.first?.smartObject?.rawDevelopment)
      let mask = try XCTUnwrap(current.localMasks?.first)
      XCTAssertEqual(mask.automatic?.sampler().coverage(at: display), 1)
      XCTAssertEqual(mask.automatic?.sampler().coverage(at: PathPoint(0.8, 0.65)), 0)
      XCTAssertEqual(shared.store.document.minimumArchiveVersion, RawDevelopment.automaticMaskArchiveVersion)
      current.localMasks?[0][.exposure] = -1
      let data = try JSONEncoder().encode(current)
      let settings = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
      let adjusted = try await helper.edit(service, shared, "raw.develop", ["layerID": layer.uuidString, "settings": settings], timeout: 30)
      XCTAssertEqual(adjusted, 200)
      let edited = shared.store.document
      XCTAssertNotEqual(edited.layers[0].content, original.layers[0].content)
      let saved = try RawSourceIO.dngWithSettings(source, settings: current)
      let reopened = try RawSourceIO.open(saved, fileName: "Embedded automatic mask.dng")
      XCTAssertEqual(reopened.layers.first?.smartObject?.rawDevelopment?.localMasks, current.localMasks)
      XCTAssertEqual(reopened.layers[0].content, edited.layers[0].content)
      let archive = try await helper.request(service, path: path + "/file.photato",
        headers: ["X-Photato-Archive-Version": String(RawDevelopment.automaticMaskArchiveVersion)])
      XCTAssertEqual(archive.0.statusCode, 200)
      XCTAssertEqual(try NativeArchive.decode(archive.1), edited)
      let oldArchive = try await helper.request(service, path: path + "/file.photato",
        headers: ["X-Photato-Archive-Version": String(RawDevelopment.brushMaskArchiveVersion)])
      XCTAssertEqual(oldArchive.0.statusCode, 422)
      let untouched = try await helper.request(service, path: path + "/smart-objects/\(layer)/source")
      XCTAssertEqual(untouched.1, source)
      let undoAdjustment = try await helper.edit(service, shared, "history.undo")
      let undoCreation = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undoAdjustment, 200)
      XCTAssertEqual(undoCreation, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }
}
