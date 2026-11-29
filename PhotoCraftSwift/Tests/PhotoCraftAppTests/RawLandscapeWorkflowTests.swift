import Foundation
import ImageIO
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class RawLandscapeWorkflowTests: XCTestCase {
  private func hotelDNG() throws -> Data {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/Raw/landscape-hotel-nps.jpg")
    let source = try XCTUnwrap(CGImageSourceCreateWithURL(fixture as CFURL, nil))
    let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
    let surface = try RasterIO.surface(image, depth: .f32)
    var document = try CraftDocument(width: surface.width, height: surface.height, depth: .f32)
    document.layers[0].content = .raster(surface)
    let output = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".dng")
    defer { try? FileManager.default.removeItem(at: output) }
    try RawLinearDNG.write(document, to: output, settings: .init())
    return try Data(contentsOf: output)
  }

  func testRenderedLandscapeCreatesSeparateArchitectureAndMountainMasks() async throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/Raw/landscape-hotel-nps.jpg")
    let document = try RasterIO.read(Data(contentsOf: fixture))
    let layer = try XCTUnwrap(document.layers.first)
    guard case .raster(let pixels) = layer.content else { return XCTFail("The fixture must be a rendered photo.") }
    let request = CameraRawMaskDetection.landscape(.init(features: [.architecture, .mountains], separateMasks: true))
    let detected = try await request.settings(for: pixels, base: CameraRawSettings(), detector: VisionForegroundDetector())
    let masks = try XCTUnwrap(detected.settings.renderedMasks)
    XCTAssertEqual(Set(masks.map(\.name)), ["Architecture", "Mountains"])
    XCTAssertEqual(Set(masks.map(\.id)).count, 2)
    XCTAssertTrue(masks.allSatisfy { $0.automatic?.region == .landscape })
    XCTAssertEqual(Set(masks.compactMap { $0.automatic?.width }), [640])
    XCTAssertEqual(Set(masks.compactMap { $0.automatic?.height }), [480])
    XCTAssertNotEqual(masks[0].automatic, masks[1].automatic)
    let roundTrip = try CameraRawSettings.decodeJSON(JSONEncoder().encode(detected.settings))
    XCTAssertEqual(roundTrip.renderedMasks, masks)
  }

  @MainActor func testAuthenticatedLandscapeCreatesOneEditableGroupAndUndoRestoresSource() async throws {
    let bytes = try hotelDNG()
    let original = try RawSourceIO.open(bytes, fileName: "Mountain hotel.dng")
    let layer = try XCTUnwrap(original.activeLayerID)
    let api = AutomationTests()
    try await api.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let id = try XCTUnwrap(service.shares.first?.id)
      let revision = service.revision(shared.store)
      let (inspected, body) = try await api.request(service, path: "/v1/documents/\(id)/commands",
        body: ["command": "raw.inspect", "revision": revision,
          "parameters": ["layerID": layer.uuidString, "detectLandscape": true]], timeout: 35)
      XCTAssertEqual(inspected.statusCode, 200)
      let result = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
      let features = try XCTUnwrap(result["landscapeFeatures"] as? [String])
      XCTAssertTrue(Set(features).isSuperset(of: ["mountains", "architecture"]))
      XCTAssertEqual(result["revision"] as? String, revision)
      XCTAssertEqual(shared.store.document, original)
      XCTAssertTrue(shared.store.session.undoStack.isEmpty)
      let invalid = try await api.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "automaticMask": ["region": "landscape", "features": ["sky", "sky"]]])
      XCTAssertEqual(invalid, 400)
      XCTAssertEqual(shared.store.document, original)
      let ok = try await api.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "automaticMask": [
          "region": "landscape", "features": ["mountains", "architecture"], "separateMasks": false]], timeout: 35)
      XCTAssertEqual(ok, 200)
      let edited = shared.store.document
      let groups = try XCTUnwrap(edited.layers[0].smartObject?.rawDevelopment?.localMasks)
      XCTAssertEqual(groups.count, 1)
      XCTAssertEqual(groups[0].orderedComponents.map { $0.automatic?.landscapeFeatures },
        [[.architecture], [.mountains]])
      XCTAssertEqual(edited.minimumArchiveVersion, RawDevelopment.landscapeMaskArchiveVersion)
      XCTAssertEqual(try NativeArchive.decode(NativeArchive.encodeChunked(edited)), edited)
      XCTAssertEqual(edited.layers[0].smartObject?.data, bytes)
      XCTAssertEqual(shared.store.session.undoStack.count, 1)
      let undone = try await api.edit(service, shared, "history.undo")
      XCTAssertEqual(undone, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }
}
