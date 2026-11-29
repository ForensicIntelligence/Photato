import Foundation
import PhotoCraftCore
@testable import PhotoCraft
import XCTest

final class CameraRawLensBlurAutomationTests: XCTestCase {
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
