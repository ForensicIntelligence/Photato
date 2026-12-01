import Foundation
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class LayerKnockoutWorkflowTests: XCTestCase {
  @MainActor func testNativePreviewHistoryActionAndAuthenticatedArchive() async throws {
    var original = try CraftDocument(width: 8, height: 6)
    let raster = try Surface(width: 8, height: 6, fill: Pixel(0.8, 0.3, 0.2))
    var top = Layer(name: "Knockout shape", content: .raster(raster))
    top.style = LayerStyle()
    top.style?.fillOpacity = 0
    original.layers.append(top)
    original.activeLayerID = top.id
    let store = EditorStore(document: original)
    defer { store.renderTask?.cancel() }
    store.beginBlendingOptions()
    XCTAssertTrue(store.canEditKnockout)
    store.setLayerKnockout(.shallow)
    await store.renderTask?.value
    XCTAssertNil(store.error)
    XCTAssertEqual(store.layerStyleDraft?.style.knockout, .shallow)
    XCTAssertEqual(store.document, original)
    store.cancelLayerStyle()
    XCTAssertEqual(store.document, original)

    store.beginBlendingOptions()
    store.setLayerKnockout(.deep)
    store.commitLayerStyle()
    let committed = store.document
    XCTAssertEqual(committed.layers.last?.style?.knockout, .deep)
    XCTAssertEqual(committed.minimumArchiveVersion, 128)
    let assigned = try AdobeLayerIdentifiers.assigning(in: committed)
    let manifest = try AdobeDocumentManifest.encode(assigned, title: "Knockout.psd", includeXmp: false)
    let adobe = try XCTUnwrap(JSONSerialization.jsonObject(with: manifest) as? [String: Any])
    let adobeLayers = try XCTUnwrap(adobe["layers"] as? [[String: Any]])
    let adobeOptions = try XCTUnwrap(adobeLayers.first { $0["name"] as? String == top.name }?["blendOptions"] as? [String: Any])
    XCTAssertEqual(adobeOptions["knockout"] as? String, "deep")
    let expected = try Renderer.composite(committed).rgbaData(depth: .u8)
    XCTAssertNotEqual(expected, try Renderer.composite(original).rgbaData(depth: .u8))
    var filter = LayerPanelFilter()
    filter.mode = .attribute
    filter.attribute = .advancedBlending
    try store.setLayerFilter(filter)
    XCTAssertEqual(store.layersInPanel().map(\.id), [top.id])
    await store.undo()
    XCTAssertEqual(store.document, original)
    await store.redo()
    XCTAssertEqual(store.document, committed)

    var recorder = EditorSession(document: original)
    try recorder.startActionRecording(name: "Reveal lower artwork")
    try recorder.execute(.layerStyles(LayerStyleEdit(layerIDs: [top.id], style: committed.layers.last?.style)))
    let action = try XCTUnwrap(recorder.actionRecording?.snapshot)
    var library = ActionLibraryFile()
    library.actions = [action]
    library.version = LayerKnockout.actionsVersion
    XCTAssertEqual(library.requiredVersion, 84)
    XCTAssertNoThrow(try ActionLibraryFile.decode(library.encoded()))
    library.version = 83
    XCTAssertThrowsError(try ActionLibraryFile.decode(JSONEncoder().encode(library)))
    var replay = EditorSession(document: original)
    try replay.execute(.action(action))
    XCTAssertEqual(replay.document, committed)

    let client = AutomationTests()
    try await client.withService(pressedMouseButtons: { 0 }) { service, file in
      file.store.session = EditorSession(document: original)
      try service.share(file)
      @MainActor func patch(_ value: Any) async throws -> Int {
        try await client.edit(service, file, "layer.style.patch", ["layerIDs": [top.id.uuidString],
          "patch": ["knockout": value]])
      }
      let accepted = try await patch("deep")
      XCTAssertEqual(accepted, 200)
      XCTAssertEqual(file.store.document, committed)
      XCTAssertEqual(try Renderer.composite(file.store.document).rgbaData(depth: .u8), expected)

      let share = try XCTUnwrap(service.shares.first?.id)
      let response = try await client.request(service, path: "/v1/documents/\(share)")
      let body = try XCTUnwrap(JSONSerialization.jsonObject(with: response.1) as? [String: Any])
      let layers = try XCTUnwrap(body["layers"] as? [[String: Any]])
      let style = try XCTUnwrap(layers.last?["style"] as? [String: Any])
      XCTAssertEqual(style["knockout"] as? String, "deep")
      service.setDocumentTransfersEnabled(true)
      let route = "/v1/documents/\(share)/file.photato"
      let downgrade = try await client.request(service, path: route, headers: ["X-Photato-Archive-Version": "127"])
      XCTAssertEqual(downgrade.0.statusCode, 422)
      let download = try await client.request(service, path: route, headers: ["X-Photato-Archive-Version": "128"])
      XCTAssertEqual(download.0.statusCode, 200)
      XCTAssertEqual(try NativeArchive.decode(download.1), committed)
      let rejected = try await patch("invalid")
      XCTAssertEqual(rejected, 400)
      XCTAssertEqual(file.store.document, committed)
      let cleared = try await patch("none")
      XCTAssertEqual(cleared, 200)
      XCTAssertNil(file.store.document.layers.last?.style?.knockout)
    }
  }
}
