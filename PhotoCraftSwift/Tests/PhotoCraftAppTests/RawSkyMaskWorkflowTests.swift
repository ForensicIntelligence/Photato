import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class RawSkyMaskWorkflowTests: XCTestCase {
  private func landscape(_ horizon: Double) throws -> Data {
    let width = 384, height = 256
    var surface = try Surface(width: width, height: height, depth: .f32, colorEncoding: .linearRGB)
    for y in 0..<height {
      let v = Double(y) / Double(height)
      for x in 0..<width {
        let u = Double(x) / Double(width)
        let ridge = horizon + 0.05 * sin(24 * u) + 0.025 * sin(91 * u)
        let color = v < ridge
          ? Pixel(Float(0.025 + 0.1 * v), Float(0.21 + 0.25 * v), Float(0.52 + 0.28 * v))
          : Pixel(0.04, 0.09, 0.03)
        surface.setLinearPixel(x: x, y: y, color)
      }
    }
    var document = try CraftDocument(width: width, height: height, depth: .f32)
    document.layers[0].content = .raster(surface)
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".dng")
    defer { try? FileManager.default.removeItem(at: url) }
    try RawLinearDNG.write(document, to: url, settings: .init())
    return try Data(contentsOf: url)
  }

  @MainActor func testSkyCoveragePersistsAndRecalculatesOnEachRecipient() async throws {
    let source = try landscape(0.66)
    let recipient = try landscape(0.31)
    let original = try RawSourceIO.open(source, fileName: "Ridge.dng")
    let layer = try XCTUnwrap(original.activeLayerID)
    let command = try await RawSourceIO.automaticMaskCommand(.init(region: .sky),
      in: original, layerID: layer, allInstances: false, detector: VisionForegroundDetector())
    var edited = original
    try command.apply(to: &edited)
    var settings = try XCTUnwrap(edited.layers.first?.smartObject?.rawDevelopment)
    let mask = try XCTUnwrap(settings.localMasks?.first?.automatic)
    let betweenHorizons = PathPoint(0.5, 0.49)
    XCTAssertGreaterThan(mask.sampler().coverage(at: betweenHorizons), 0.9)
    XCTAssertLessThan(mask.sampler().coverage(at: PathPoint(0.5, 0.86)), 0.1)
    XCTAssertEqual(edited.minimumArchiveVersion, RawDevelopment.skyMaskArchiveVersion)
    XCTAssertEqual(try NativeArchive.decode(NativeArchive.encodeChunked(edited)), edited)
    XCTAssertEqual(edited.layers.first?.smartObject?.data, source)

    settings.localMasks?[0][.exposure] = -1
    let packet = try CameraRawXMP.write(settings)
    XCTAssertEqual(try CameraRawXMP.read(packet, into: RawDevelopment()).localMasks, settings.localMasks)
    let synchronized = try await RawSourceIO.synchronizingMasks(from: settings, sourceSize: nil,
      into: RawDevelopment(), data: recipient, depth: .u16, mode: .merge)
    let recalculated = try XCTUnwrap(synchronized.localMasks?.first?.automatic)
    XCTAssertEqual(recalculated.region, .sky)
    XCTAssertGreaterThan(recalculated.sampler().coverage(at: PathPoint(0.5, 0.12)), 0.9)
    XCTAssertLessThan(recalculated.sampler().coverage(at: betweenHorizons), 0.1)
    XCTAssertEqual(synchronized.localMasks?.first?[.exposure], -1)
  }

  @MainActor func testAuthenticatedSkyMaskCommitsAndUndoes() async throws {
    let document = try RawSourceIO.open(landscape(0.65), fileName: "Ridge.dng")
    let layer = try XCTUnwrap(document.activeLayerID)
    let api = AutomationTests()
    try await api.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: document)
      try service.share(shared)
      let status = try await api.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "automaticMask": ["region": "sky"]], timeout: 30)
      XCTAssertEqual(status, 200)
      let mask = try XCTUnwrap(shared.store.document.layers[0].smartObject?.rawDevelopment?.localMasks?.first?.automatic)
      XCTAssertEqual(mask.region, .sky)
      XCTAssertEqual(shared.store.session.undoStack.count, 1)
      let undo = try await api.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, document)
    }
  }
}
