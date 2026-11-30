import Foundation
import PhotoCraftCore
import XCTest

@testable import PhotoCraft

final class BicubicScaleWorkflowTests: XCTestCase {
  @MainActor func testNativeAndHTTPCommitTheSameBicubicLayerScaleWithUndo() async throws {
    var source = try CraftDocument(width: 90, height: 80)
    var layer = Layer(name: "Owned layer scale", content: .raster(try Surface(
      width: 40, height: 40, fill: Pixel(1, 0.5, 0.25))))
    layer.x = 19
    layer.y = 17
    source.layers = [layer]
    source.activeLayerID = layer.id

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, document in
      let store = document.store
      defer { store.renderTask?.cancel() }
      store.session = EditorSession(document: source)
      try service.share(document)

      let originalRevision = service.revision(store)
      store.beginTransform()
      var draft = try XCTUnwrap(store.transformDraft)
      draft.referenceAnchor = .topLeft
      draft.proportional = false
      draft.interpolation = .bicubic
      draft = draft.transformNumeric(\.scaleX, 75).transformNumeric(\.scaleY, 75)
      let matrix = try XCTUnwrap(draft.selectionProjection.affineValue())
      store.updateTransform(draft)
      let workspace = try XCTUnwrap(store.selectionTransform)
      store.commitTransform()
      let commit = try XCTUnwrap(workspace.commitTask)
      await commit.value
      XCTAssertFalse(store.geometryBusy)
      XCTAssertNil(workspace.error)
      XCTAssertNil(store.transformDraft)

      XCTAssertNil(store.error)
      XCTAssertEqual(store.session.undoStack.count, 1)
      let native = store.document
      let transformed = native.layers[0]
      XCTAssertEqual(transformed.x, 19)
      XCTAssertEqual(transformed.y, 17)
      guard case .raster(let result) = transformed.content else { return XCTFail("Missing transformed raster.") }
      XCTAssertEqual(result.width, 30)
      XCTAssertEqual(result.height, 30)
      XCTAssertEqual(result.pixel(x: 0, y: 0).a, Float(236) / 255)
      XCTAssertEqual(result.pixel(x: 15, y: 15).a, 1)

      let undone = await store.undo()
      XCTAssertTrue(undone)
      XCTAssertEqual(store.document, source)
      let parameters: [String: Any] = [
        "layerID": layer.id.uuidString, "a": matrix.a, "b": matrix.b, "c": matrix.c,
        "d": matrix.d, "tx": matrix.tx, "ty": matrix.ty,
      ]
      let staleStatus = try await helper.edit(service, document, "layer.transform", parameters,
                                              revision: originalRevision)
      XCTAssertEqual(staleStatus, 409)
      XCTAssertEqual(store.document, source)
      let response = try await helper.edit(service, document, "layer.transform", parameters)
      XCTAssertEqual(response, 200)
      XCTAssertEqual(store.document, native)
      XCTAssertEqual(store.session.undoStack.count, 1)
      let httpUndo = try await helper.edit(service, document, "history.undo")
      XCTAssertEqual(httpUndo, 200)
      XCTAssertEqual(store.document, source)

      let catalogue = try await helper.request(service, path: "/v1/capabilities")
      XCTAssertEqual(catalogue.0.statusCode, 200)
      let message = try XCTUnwrap(JSONSerialization.jsonObject(with: catalogue.1) as? [String: Any])
      let entries = try XCTUnwrap(message["commands"] as? [[String: Any]])
      let transform = try XCTUnwrap(entries.first { ($0["command"] as? String) == "layer.transform" })
      let description = try XCTUnwrap(transform["description"] as? String)
      XCTAssertTrue(description.contains("Whole-pixel moves preserve raster samples."))
      XCTAssertTrue(description.contains("separable scaling for eligible RGB8 layers"))
    }
  }
}
