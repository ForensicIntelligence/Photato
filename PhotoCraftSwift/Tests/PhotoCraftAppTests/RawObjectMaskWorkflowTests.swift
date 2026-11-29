import AppKit
import CoreVideo
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class RawObjectMaskWorkflowTests: XCTestCase {
  private struct GuidedDetector: RegionObjectsDetecting {
    func mask(for image: Surface, guidedBy region: SelectionMask) async throws -> SelectionMask {
      // Read the provided guide to prove it is resolved in detector coordinates.
      let point = PathPoint(0.75, 0.25)
      guard region.coverage(x: Int(point.x * Double(image.width)), y: Int(point.y * Double(image.height))) > 0.9 else {
        throw CraftError.invalid("The rectangle was not transformed into the oriented frame.")
      }
      return region
    }
  }

  func testVisionObjectGuideChoosesEachOverlappingInstanceAndRejectsDistractors() throws {
    let w = 12, h = 4
    var storage: CVPixelBuffer?
    XCTAssertEqual(CVPixelBufferCreate(kCFAllocatorDefault, w, h, kCVPixelFormatType_OneComponent8,
      nil, &storage), kCVReturnSuccess)
    let labels = try XCTUnwrap(storage)
    XCTAssertEqual(CVPixelBufferLockBaseAddress(labels, []), kCVReturnSuccess)
    let bytes = try XCTUnwrap(CVPixelBufferGetBaseAddress(labels)).assumingMemoryBound(to: UInt8.self)
    let stride = CVPixelBufferGetBytesPerRow(labels)
    for y in 0..<h {
      for x in 0..<w {
        bytes[y * stride + x] = switch x { case 1...3: 1; case 6...8: 2; case 10...11: 3; default: 0 }
      }
    }
    CVPixelBufferUnlockBaseAddress(labels, [])
    let valid = IndexSet([1, 2, 3])
    func guide(_ x: Int, _ width: Int) throws -> SelectionMask {
      try SelectionMask.make(.rectangle(.init(x: x, y: 1, width: width, height: 2)), width: w, height: h, antiAlias: false)
    }
    XCTAssertEqual(try VisionForegroundDetector.instances(overlapping: guide(2, 6), labels: labels, valid: valid),
      IndexSet([1, 2]))
    XCTAssertEqual(try VisionForegroundDetector.instances(overlapping: guide(7, 1), labels: labels, valid: valid),
      IndexSet(integer: 2))
    XCTAssertThrowsError(try VisionForegroundDetector.instances(overlapping: guide(9, 1), labels: labels, valid: valid))
  }

  @MainActor func testOrientedObjectMaskStoresARecalculableGuideAndOriginalData() async throws {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/Raw/synthetic-bayer.dng")
    let source = try Data(contentsOf: file)
    var settings = RawDevelopment()
    settings.orientation = .right
    let initial = try RawSourceIO.open(source, fileName: "Object.dng", settings: settings)
    let layer = try XCTUnwrap(initial.activeLayerID)
    let points = [PathPoint(0.12, 0.12), PathPoint(0.38, 0.12), PathPoint(0.38, 0.38), PathPoint(0.12, 0.38)]
    XCTAssertThrowsError(try RawObjectMaskGuide(kind: .rectangle, points: [points[0], points[2], points[1], points[3]]))
    let guide = try RawObjectMaskGuide(kind: .rectangle, points: points)
    let request = RawAutomaticMaskEdit(region: .object, objectGuide: guide)
    let command = try await RawSourceIO.automaticMaskCommand(request, in: initial, layerID: layer,
      allInstances: false, detector: VisionForegroundDetector(), objectDetector: GuidedDetector())
    var edited = initial
    try command.apply(to: &edited)
    var merged = try XCTUnwrap(edited.layers.first?.smartObject?.rawDevelopment)
    let mask = try XCTUnwrap(merged.localMasks?.first?.automatic)
    XCTAssertEqual(mask.objectGuide, guide)
    XCTAssertEqual(mask.orientation, .left)
    XCTAssertEqual(mask.sampler().coverage(at: PathPoint(0.25, 0.25)), 1)
    XCTAssertEqual(mask.sampler().coverage(at: PathPoint(0.75, 0.25)), 0)
    XCTAssertEqual(edited.minimumArchiveVersion, RawDevelopment.objectMaskArchiveVersion)
    merged.localMasks?[0][.exposure] = -1
    let packet = try CameraRawXMP.write(merged)
    XCTAssertEqual(try CameraRawXMP.read(packet, into: RawDevelopment()).localMasks, merged.localMasks)
    XCTAssertEqual(try RawDevelopment.decodeJSON(JSONEncoder().encode(merged)), merged)
    XCTAssertEqual(edited.layers.first?.smartObject?.data, source)
    let archive = try NativeArchive.encodeChunked(edited)
    XCTAssertEqual(try NativeArchive.decode(archive), edited)

    var recipient = RawDevelopment()
    recipient.orientation = .up
    recipient.adjustments.saturation = 12
    let synchronized = try await RawSourceIO.synchronizingMasks(from: merged, sourceSize: nil,
      into: recipient, data: source, depth: .u16, mode: .merge, objectDetector: GuidedDetector())
    let recalculated = try XCTUnwrap(synchronized.localMasks?.first?.automatic)
    XCTAssertEqual(recalculated.objectGuide, try guide.transformed(RawOrientation.right.transform(width: 1, height: 1), widthScale: 1))
    XCTAssertEqual(recalculated.orientation, .up)
    XCTAssertEqual(recalculated.sampler().coverage(at: PathPoint(0.75, 0.25)), 1)
    XCTAssertEqual(recalculated.sampler().coverage(at: PathPoint(0.25, 0.25)), 0)
    XCTAssertEqual(synchronized.localMasks?.first?[.exposure], -1)
    XCTAssertEqual(synchronized.adjustments.saturation, 12)
  }

  @MainActor func testAuthenticatedBrushObjectGuideCommitsAndUndoes() async throws {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/Raw/synthetic-bayer.dng")
    let original = try RawSourceIO.open(Data(contentsOf: file), fileName: "Brush.dng")
    let layer = try XCTUnwrap(original.activeLayerID)
    let api = AutomationTests()
    try await api.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let bad = try await api.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "automaticMask": ["region": "object"]])
      XCTAssertEqual(bad, 400)
      XCTAssertEqual(shared.store.document, original)
      let guide: [String: Any] = ["kind": "brush", "points": [["x": 0.4, "y": 0.4], ["x": 0.6, "y": 0.6]], "radius": 0.05]
      let good = try await api.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "automaticMask": ["region": "object", "objectGuide": guide]], timeout: 30)
      XCTAssertEqual(good, 200)
      let saved = try XCTUnwrap(shared.store.document.layers[0].smartObject?.rawDevelopment?.localMasks?.first?.automatic)
      XCTAssertEqual(saved.objectGuide?.kind, .brush)
      XCTAssertEqual(saved.objectGuide?.radius, 0.05)
      XCTAssertEqual(shared.store.session.undoStack.count, 1)
      let undo = try await api.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }
}
