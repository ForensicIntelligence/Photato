import Foundation
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class BlendIfWorkflowTests: XCTestCase {
  @MainActor func testNativePreviewCancelUndoFilterAndRecordedAction() async throws {
    let original = try CraftDocument(width: 8, height: 6)
    let store = EditorStore(document: original)
    defer { store.renderTask?.cancel() }
    let gray = BlendIfBand(thisLayer: BlendIfRange(blackStart: 20, blackEnd: 60))
    store.beginBlendingOptions()
    XCTAssertTrue(store.canEditBlendIf)
    store.setBlendIf(.gray, band: gray)
    await store.renderTask?.value
    XCTAssertNil(store.error)
    XCTAssertEqual(store.document, original)
    XCTAssertEqual(store.layerStyleDraft?.style.blendIf?[.gray], gray)
    store.cancelLayerStyle()
    XCTAssertEqual(store.document, original)

    store.beginBlendingOptions()
    store.setBlendIf(.gray, band: gray)
    store.commitLayerStyle()
    XCTAssertEqual(store.document.layers.first?.style?.blendIf?[.gray], gray)
    var filter = LayerPanelFilter()
    filter.mode = .attribute
    filter.attribute = .advancedBlending
    try store.setLayerFilter(filter)
    XCTAssertEqual(store.layersInPanel().map(\.id), [original.layers[0].id])
    let committed = store.document
    await store.undo()
    XCTAssertEqual(store.document, original)
    await store.redo()
    XCTAssertEqual(store.document, committed)

    var recorder = EditorSession(document: original)
    try recorder.startActionRecording(name: "Tone blend")
    let edit = LayerStyleEdit(layerIDs: [original.layers[0].id], style: committed.layers[0].style)
    try recorder.execute(.layerStyles(edit))
    let action = try XCTUnwrap(recorder.actionRecording?.snapshot)
    var library = ActionLibraryFile()
    library.actions = [action]
    library.version = 83
    XCTAssertEqual(library.requiredVersion, 83)
    XCTAssertNoThrow(try ActionLibraryFile.decode(library.encoded()))
    library.version = 82
    XCTAssertThrowsError(try ActionLibraryFile.decode(JSONEncoder().encode(library)))
    var replay = EditorSession(document: original)
    try replay.execute(.action(action))
    XCTAssertEqual(replay.document, committed)
  }

  @MainActor func testNativeAndHTTPApplyBlendIfToAnEditableAdjustment() async throws {
    var original = try CraftDocument(width: 8, height: 6)
    let adjustment = Layer(name: "Posterize", content: .adjustment(.tonalSteps(.init(kind: .posterize))))
    original.layers.append(adjustment)
    original.activeLayerID = adjustment.id
    let band = BlendIfBand(thisLayer: BlendIfRange(blackStart: 40, blackEnd: 100))
    let store = EditorStore(document: original)
    defer { store.renderTask?.cancel() }
    store.beginBlendingOptions()
    XCTAssertTrue(store.canEditBlendIf)
    store.setBlendIf(.gray, band: band)
    await store.renderTask?.value
    XCTAssertNil(store.error)
    XCTAssertEqual(store.document, original)
    store.commitLayerStyle()
    XCTAssertEqual(store.document.layers.last?.style?.blendIf?[.gray], band)
    XCTAssertTrue(store.canBeginBlendingOptions)
    let client = AutomationTests()
    try await client.withService(pressedMouseButtons: { 0 }) { service, file in
      file.store.session = EditorSession(document: original)
      try service.share(file)
      let status = try await client.edit(service, file, "layer.style.patch", ["layerIDs": [adjustment.id.uuidString],
        "patch": ["blendIf": ["gray": ["thisLayer": ["blackStart": 40, "blackEnd": 100]]]]])
      XCTAssertEqual(status, 200)
      XCTAssertEqual(file.store.document.layers.last?.style?.blendIf, store.document.layers.last?.style?.blendIf)
      XCTAssertEqual(try Renderer.composite(file.store.document).rgbaData(depth: .u8),
        try Renderer.composite(store.document).rgbaData(depth: .u8))
    }
  }

  @MainActor func testHTTPPatchPreservesChannelsRejectsInvalidAndTransfersVersion127() async throws {
    let client = AutomationTests()
    try await client.withService(pressedMouseButtons: { 0 }) { service, file in
      let original = try CraftDocument(width: 8, height: 6)
      file.store.session = EditorSession(document: original)
      try service.share(file)
      let layerID = original.layers[0].id.uuidString
      @MainActor func patch(_ value: Any) async throws -> Int {
        try await AutomationTests().edit(service, file, "layer.style.patch", ["layerIDs": [layerID], "patch": ["blendIf": value]])
      }
      var status = try await patch(["gray": ["thisLayer": ["blackStart": 10, "blackEnd": 80]]])
      XCTAssertEqual(status, 200)
      status = try await patch(["blue": ["underlyingLayer": ["whiteStart": 140, "whiteEnd": 190]]])
      XCTAssertEqual(status, 200)
      let changed = file.store.document
      let settings = try XCTUnwrap(changed.layers[0].style?.blendIf)
      XCTAssertEqual(settings[.gray].thisLayer.blackEnd, 80)
      XCTAssertEqual(settings[.blue].underlyingLayer.whiteEnd, 190)
      for invalid: [String: Any] in [
        ["orange": ["thisLayer": ["blackEnd": 90]]],
        ["gray": ["thisLayer": ["blackStart": 90]]],
        ["gray": ["thisLayer": ["blackEnd": true]]],
        ["gray": ["underlyingLayer": ["whiteEnd": 256]]],
      ] {
        status = try await patch(invalid)
        XCTAssertEqual(status, 400)
        XCTAssertEqual(file.store.document, changed)
      }
      let share = try XCTUnwrap(service.shares.first?.id)
      let state = try await client.request(service, path: "/v1/documents/\(share)")
      let content = try XCTUnwrap(JSONSerialization.jsonObject(with: state.1) as? [String: Any])
      let layers = try XCTUnwrap(content["layers"] as? [[String: Any]])
      let style = try XCTUnwrap(layers[0]["style"] as? [String: Any])
      XCTAssertEqual(try LayerStyle.decodeJSON(JSONSerialization.data(withJSONObject: style)).blendIf, settings)
      service.setDocumentTransfersEnabled(true)
      let route = "/v1/documents/\(share)/file.photato"
      let old = try await client.request(service, path: route, headers: ["X-Photato-Archive-Version": "126"])
      XCTAssertEqual(old.0.statusCode, 422)
      let download = try await client.request(service, path: route, headers: ["X-Photato-Archive-Version": "127"])
      XCTAssertEqual(download.0.statusCode, 200)
      XCTAssertEqual(try NativeArchive.decode(download.1), changed)
      status = try await patch(["gray": NSNull()])
      XCTAssertEqual(status, 200)
      XCTAssertEqual(file.store.document.layers[0].style?.blendIf?[.gray], .full)
      XCTAssertEqual(file.store.document.layers[0].style?.blendIf?[.blue], settings[.blue])
      status = try await patch(NSNull())
      XCTAssertEqual(status, 200)
      XCTAssertNil(file.store.document.layers[0].style?.blendIf)
    }
  }
}
