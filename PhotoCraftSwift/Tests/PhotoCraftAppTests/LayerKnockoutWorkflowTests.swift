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

  @MainActor func testWholeColorKnockoutSharesNativeAndAuthenticatedStyleControls() async throws {
    var original = try CraftDocument(width: 8, height: 6)
    let backdrop = try Surface(width: 8, height: 6, fill: Pixel(0.9, 0.65, 0.4, 0.75))
    let background = Layer(name: "Translucent entrance", content: .raster(backdrop))
    let folder = Layer(name: "Scope", content: .group(.init(passThrough: true)))
    let raster = try Surface(width: 8, height: 6, fill: Pixel(0.8, 0.3, 0.2))
    var top = Layer(name: "Multiply Knockout", content: .raster(raster))
    top.parentID = folder.id
    top.blendMode = .darkerColor
    top.style = LayerStyle()
    top.style?.fillOpacity = 0.5
    original.layers = [background, top, folder]
    original.activeLayerID = top.id
    let store = EditorStore(document: original)
    defer { store.renderTask?.cancel() }
    store.beginBlendingOptions()
    XCTAssertTrue(store.canEditKnockout)
    store.setLayerKnockout(.shallow)
    await store.renderTask?.value
    XCTAssertNil(store.error)
    store.commitLayerStyle()
    let committed = store.document
    let pixel = try Renderer.composite(committed).pixel(x: 2, y: 2)
    let unpainted = try Renderer.composite(original).pixel(x: 2, y: 2)
    XCTAssertNotEqual(pixel, unpainted)
    XCTAssertEqual(committed.layers.first { $0.id == top.id }?.style?.knockout, .shallow)
    let assigned = try AdobeLayerIdentifiers.assigning(in: committed)
    let manifest = try AdobeDocumentManifest.encode(assigned, title: "Blend mode.psd", includeXmp: false)
    let decoded = try XCTUnwrap(JSONSerialization.jsonObject(with: manifest) as? [String: Any])
    let layers = try XCTUnwrap(decoded["layers"] as? [[String: Any]])
    let group = try XCTUnwrap(layers.first { $0["name"] as? String == folder.name })
    let children = try XCTUnwrap(group["children"] as? [[String: Any]])
    let options = try XCTUnwrap(children.first { $0["name"] as? String == top.name }?["blendOptions"] as? [String: Any])
    XCTAssertEqual(options["knockout"] as? String, "shallow")
    XCTAssertEqual(options["blendMode"] as? String, "darker_color")
    let client = AutomationTests()
    try await client.withService(pressedMouseButtons: { 0 }) { service, file in
      file.store.session = EditorSession(document: original)
      try service.share(file)
      let capabilities = try await client.request(service, path: "/v1/capabilities")
      XCTAssertEqual(capabilities.0.statusCode, 200)
      let catalogue = try XCTUnwrap(JSONSerialization.jsonObject(with: capabilities.1) as? [String: Any])
      let styles = try XCTUnwrap(catalogue["layerStyles"] as? [String: Any])
      let knockout = try XCTUnwrap(styles["knockout"] as? [String: Any])
      let modes = try XCTUnwrap(knockout["blendModes"] as? [String: [String]])
      XCTAssertEqual(modes["rgb8"], ["Normal", "Darken", "Multiply", "Color Burn", "Linear Burn", "Darker Color",
        "Lighten", "Screen", "Color Dodge", "Linear Dodge", "Lighter Color", "Overlay", "Hard Light", "Difference", "Exclusion", "Subtract", "Divide"])
      XCTAssertEqual(modes["rgb16"], ["Normal", "Darken", "Multiply", "Color Burn", "Linear Burn", "Darker Color",
        "Lighten", "Screen", "Color Dodge", "Linear Dodge", "Lighter Color", "Overlay", "Hard Light", "Vivid Light", "Linear Light", "Pin Light",
        "Difference", "Subtract", "Divide"])
      XCTAssertEqual(modes["rgb32"], ["Normal", "Darken", "Multiply", "Darker Color", "Lighten",
        "Linear Dodge", "Lighter Color", "Difference", "Subtract"])
      let accepted = try await client.edit(service, file, "layer.style.patch", [
        "layerIDs": [top.id.uuidString], "patch": ["knockout": "shallow"],
      ])
      XCTAssertEqual(accepted, 200)
      XCTAssertEqual(file.store.document, committed)
      XCTAssertEqual(try Renderer.composite(file.store.document).pixel(x: 2, y: 2), pixel)
      await file.store.undo()
      XCTAssertEqual(file.store.document, original)
    }
  }

}
