import AppKit
import PhotoCraftCore
@testable import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

private actor FilterTransport: AdobeResourceTransport {
  let data: Data
  init(_ data: Data) { self.data = data }
  func fetch(_ url: URL) async throws -> Data { data }
  func upload(_ data: Data, output: AdobeActionsRequest.Output) async throws { throw AdobeAPIError.unsupported("No uploads.") }
}

final class SmartFilterWorkflowTests: XCTestCase {
  func fixture() throws -> CraftDocument {
    var d = try FilterWorkflowTests().fixture()
    try SmartObjectIO.convert(in: d, selected: [d.layers[0].id]).apply(to: &d)
    return d
  }
  func testInactiveSmartFiltersPreserveExactCompositeAcrossPlacementAndStorage() throws {
    let region = IntRect(x: 4, y: 3, width: 27, height: 19)
    let bounds = IntRect(x: 0, y: 0, width: 40, height: 32)
    for depth in PixelDepth.allCases {
      let original = try BlurGalleryWorkflowTests().fixture(depth, smart: true)
      for placement in ["ordinary", "affine", "projective"] {
        var source = original
        if placement == "affine" {
          source.layers[0].affine = .translation(1.75, -0.5) * .scale(0.91, 0.86)
        } else if placement == "projective" {
          source.layers[0].sourceProjection = try SelectionTransform.projection(bounds: bounds,
            corners: [.init(1, 2), .init(38, 1), .init(37, 29), .init(4, 31)])
        }
        let base = try Renderer.composite(source)
        let baseRegion = try Renderer.composite(source, region: region)
        let basePaged = try Renderer.compositePaged(source)
        let id = source.layers[0].id
        var filtered = source
        try Command.applyFilter(id, RasterFilter(.blur)).apply(to: &filtered)
        try Command.applyFilter(id, RasterFilter(.shapeBlur)).apply(to: &filtered)
        let visible = try Renderer.composite(filtered)
        XCTAssertNotEqual(visible, base, "\(depth) \(placement) active filters")

        var disabled = filtered
        disabled.layers[0].smartFilters?.enabled = false
        var inactiveItems = filtered
        inactiveItems.layers[0].smartFilters?.filters[0].enabled = false
        inactiveItems.layers[0].smartFilters?.filters[1].opacity = 0
        var blackMask = filtered
        try Command.smartFilterMask(id, .maskFill(id, 0)).apply(to: &blackMask)
        var invertedMask = filtered
        invertedMask.layers[0].smartFilters?.maskProperties.inverted = true
        var translatedFeather = blackMask
        translatedFeather.layers[0].smartFilters?.maskProperties.transform = .translation(5.25, -3.5)
        translatedFeather.layers[0].smartFilters?.maskProperties.feather = 2

        for variant in [disabled, inactiveItems, blackMask, invertedMask, translatedFeather] {
          let message = "\(depth) \(placement)"
          XCTAssertEqual(try Renderer.composite(variant), base, message)
          XCTAssertEqual(try Renderer.composite(variant, region: region), baseRegion, message)
          XCTAssertEqual(try Renderer.compositePaged(variant), basePaged, message)
          XCTAssertEqual(variant.layers[0].smartObject, source.layers[0].smartObject, message)
          XCTAssertEqual(variant.layers[0].smartFilters?.filters.count, 2, message)
        }

        var blended = blackMask
        blended.layers[0].smartFilters?.maskProperties.density = 0.5
        XCTAssertNotEqual(try Renderer.composite(blended), base, "Partial density must reveal the filter")
        var disabledMask = blackMask
        disabledMask.layers[0].smartFilters?.maskProperties.enabled = false
        XCTAssertEqual(try Renderer.composite(disabledMask), visible)
        var visiblePixel = blackMask
        visiblePixel.layers[0].smartFilters?.mask?.setPixel(x: 20, y: 16, .white)
        XCTAssertNotEqual(try Renderer.composite(visiblePixel), base, "A single covered pixel must be rendered")
        var visibleOutside = blackMask
        visibleOutside.layers[0].smartFilters?.maskProperties.transform = .translation(200, 200)
        visibleOutside.layers[0].smartFilters?.maskProperties.outside = 1
        XCTAssertEqual(try Renderer.composite(visibleOutside), visible)
      }
    }
  }

  @MainActor func testDraftCancelEditBlendMaskAndUndo() async throws {
    let d = try fixture(), id = d.layers[0].id, store = EditorStore(document: d)
    defer { store.renderTask?.cancel() }
    XCTAssertTrue(store.canBeginFilter); XCTAssertFalse(store.canBeginLevels)
    store.beginFilter(.mosaic); await store.renderTask?.value
    XCTAssertNil(store.error); XCTAssertEqual(store.document, d)
    store.cancelFilter(); XCTAssertTrue(store.session.undoStack.isEmpty)
    store.beginFilter(.mosaic); store.commitFilter(); await store.geometryTask?.value
    XCTAssertNil(store.error)
    let first = store.document, filterID = try XCTUnwrap(first.layers[0].smartFilters?.filters.first?.id)
    store.beginSmartFilter(id, filterID: filterID)
    store.filterDraft?.filter.cellSize = 3; store.filterDraft?.opacity = 0.5; store.filterDraft?.blendMode = .screen
    await store.renderTask?.value; XCTAssertEqual(store.document, first)
    store.commitFilter(); await store.geometryTask?.value
    XCTAssertNil(store.error); XCTAssertEqual(store.document.layers[0].smartFilters?.filters.count, 1)
    XCTAssertEqual(store.document.layers[0].smartFilters?.filters[0].opacity, 0.5)
    let edited = store.document
    store.selectSmartFilterMask(id); XCTAssertTrue(store.editingMask)
    var brush = Brush(); brush.size = 4; brush.color = .black
    store.stroke([.init(x: 4, y: 4)], brush: brush)
    XCTAssertNil(store.error); XCTAssertNil(store.document.layers[0].mask)
    XCTAssertNotEqual(store.document.layers[0].smartFilters?.mask, edited.layers[0].smartFilters?.mask)
    await store.undo(); XCTAssertEqual(store.document, edited)
    await store.undo(); XCTAssertEqual(store.document, first)
    await store.undo(); XCTAssertEqual(store.document, d)
    store.select(id); XCTAssertFalse(store.smartFilterMaskEditing)
  }
  @MainActor func testHTTPStackMaskStateUndoAndInvalidBusyStale() async throws {
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      let d = try fixture(), id = d.layers[0].id
      shared.store.session = EditorSession(document: d); try service.share(shared)
      let apply = try await helper.edit(service, shared, "filter.apply", ["layerID": id.uuidString, "filter": ["kind": "mosaic"]])
      XCTAssertEqual(apply, 200)
      let first = shared.store.document
      service.setDocumentTransfersEnabled(true)
      let share = try XCTUnwrap(service.shares.first?.id)
      let old = try await helper.request(service, path: "/v1/documents/\(share)/file.photato", headers: ["X-Photato-Archive-Version": "14"])
      XCTAssertEqual(old.0.statusCode, 422)
      let native = try await helper.request(service, path: "/v1/documents/\(share)/file.photato", headers: ["X-Photato-Archive-Version": "15"])
      XCTAssertEqual(native.0.statusCode, 200); XCTAssertEqual(try NativeArchive.decode(native.1), first)
      var stack = try XCTUnwrap(first.layers[0].smartFilters)
      stack.filters[0].opacity = 0.25; stack.filters[0].blendMode = .multiply
      var payload = stack.apiState; payload.removeValue(forKey: "hasMask"); payload.removeValue(forKey: "maskTransform")
      let edited = try await helper.edit(service, shared, "smartFilter.set", ["layerID": id.uuidString, "stack": payload])
      XCTAssertEqual(edited, 200); XCTAssertEqual(shared.store.document.layers[0].smartFilters, stack)
      let before = shared.store.document
      let stroke: [String: Any] = ["layerID": id.uuidString, "size": 4, "hardness": 0.8, "opacity": 1,
        "value": 0, "points": [["x": 4, "y": 4]]]
      let painted = try await helper.edit(service, shared, "smartFilter.maskStroke", stroke)
      XCTAssertEqual(painted, 200)
      var expected = before; var brush = Brush(); brush.size = 4; brush.color = .black
      try Command.smartFilterMask(id, .maskStroke(id, [.init(x: 4, y: 4)], brush)).apply(to: &expected)
      XCTAssertEqual(shared.store.document, expected)
      let undo = try await helper.edit(service, shared, "history.undo"); XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, before)
      let stale = try await helper.edit(service, shared, "smartFilter.set", ["layerID": id.uuidString, "stack": payload], revision: "stale")
      XCTAssertEqual(stale, 409)
      shared.store.beginFilter(.boxBlur)
      let busy = try await helper.edit(service, shared, "smartFilter.maskFill", ["layerID": id.uuidString, "value": 0])
      XCTAssertEqual(busy, 409); shared.store.cancelFilter()
      let bad = try await helper.edit(service, shared, "smartFilter.set", ["layerID": id.uuidString, "stack": ["enabled": 1, "filters": []]])
      XCTAssertEqual(bad, 400); XCTAssertEqual(shared.store.document, before)
      let filled = try await helper.edit(service, shared, "smartFilter.maskFill", ["layerID": id.uuidString, "value": 0])
      XCTAssertEqual(filled, 200)
      XCTAssertEqual(try Renderer.composite(shared.store.document), try Renderer.composite(d))
      XCTAssertNotNil(shared.store.document.layers[0].smartFilters?.mask)
      let undone = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undone, 200)
      XCTAssertEqual(shared.store.document, before)
    }
  }
  @MainActor func testFeatherRangeThroughPropertiesHTTPNativeSaveAndUndo() async throws {
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      var initial = try fixture()
      let id = initial.layers[0].id
      try SmartFilterEngine.append(RasterFilter(.highPass), to: id, in: &initial)
      shared.store.session = EditorSession(document: initial)
      try service.share(shared)
      let native = EditorStore(document: initial)
      defer { native.renderTask?.cancel() }
      native.selectSmartFilterMask(id)
      native.updateMask(id) { $0.feather = 1_000 }
      XCTAssertNil(native.error)
      let edited = native.document
      XCTAssertEqual(edited.layers[0].smartFilters?.maskProperties.feather, 1_000)
      XCTAssertEqual(edited.layers[0].smartFilters?.mask, initial.layers[0].smartFilters?.mask)
      XCTAssertEqual(edited.layers[0].smartObject, initial.layers[0].smartObject)
      XCTAssertEqual(try NativeArchive.decodePaged(NativeArchive.encodeChunked(edited)), edited)
      let stack = try XCTUnwrap(edited.layers[0].smartFilters)
      var payload = stack.apiState
      payload.removeValue(forKey: "hasMask")
      payload.removeValue(forKey: "maskTransform")

      let applied = try await helper.edit(service, shared, "smartFilter.set",
        ["layerID": id.uuidString, "stack": payload])
      XCTAssertEqual(applied, 200)
      XCTAssertEqual(shared.store.document, edited)
      XCTAssertEqual(try Renderer.composite(shared.store.document).rgbaData(depth: .u8),
        try Renderer.composite(edited).rgbaData(depth: .u8))

      payload["mask"] = ["feather": 1_000.125]
      let rejected = try await helper.edit(service, shared, "smartFilter.set",
        ["layerID": id.uuidString, "stack": payload])
      XCTAssertEqual(rejected, 400)
      XCTAssertEqual(shared.store.document, edited)

      let undone = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undone, 200)
      await native.undo()
      XCTAssertEqual(shared.store.document, initial)
      XCTAssertEqual(native.document, initial)
    }
  }

  @MainActor func testPublishedExecuteActionsRetainsEditablePSDStack() async throws {
    var d = try fixture(); d.layers[0].name = "Artwork"
    let transport = FilterTransport(try PSDCodec.writeRasterLayers(d))
    try await AutomationTests().withService(pressedMouseButtons: { 0 }, resourceTransport: transport) { service, shared in
      let unchanged = shared.store.document; service.setResourceJobsEnabled(true)
      for filter in [RasterFilter(.gaussianBlur), RasterFilter(.blurMore)] {
        let action = filter.kind == .gaussianBlur
          ? #"[{"_obj":"select","_target":[{"_ref":"layer","_name":"Artwork"}]},{"_obj":"gaussianBlur","radius":{"_unit":"pixelsUnit","_value":12}}]"#
          : #"[{"_obj":"select","_target":[{"_ref":"layer","_name":"Artwork"}]},{"_obj":"blurMore"}]"#
        let payload: [String: Any] = [
          "image": ["source": ["url": "https://example.test/smart.psd"]],
          "options": ["actions": [["source": ["content": action, "contentType": "application/json"]]]],
          "outputs": [["mediaType": "image/vnd.adobe.photoshop", "destination": ["validityPeriod": 60]]]
        ]
        let result = try await AutomationActionJobsTests().output(service, submit: "/v2/execute-actions", payload: payload)
        let reopened = try PSDCodec.read(result.2)
        XCTAssertEqual(reopened.layers[0].smartFilters?.filters.first?.filter.kind, filter.kind)
        XCTAssertNotNil(reopened.layers[0].smartObject)
        var expectedFilter = filter
        if filter.kind == .gaussianBlur { expectedFilter.radius = 12 }
        var native = d
        try Command.applyFilter(d.layers[0].id,expectedFilter).apply(to:&native)
        XCTAssertEqual(reopened.layers[0].smartFilters?.filters.first?.filter, expectedFilter)
        XCTAssertEqual(try Renderer.composite(reopened).rgbaData(depth:.u8),try Renderer.composite(native).rgbaData(depth:.u8))
      }
      XCTAssertEqual(shared.store.document, unchanged)
    }
  }
  @MainActor func testFactoryMenusAndNativeVersionSchema() throws {
    try PhotoshopMenuTests().withMenus { _, menu in
      func find(_ menu: NSMenu, _ path: String) -> NSMenuItem? {
        for item in menu.items { if item.identifier?.rawValue == path { return item }; if let sub = item.submenu, let found = find(sub, path) { return found } }; return nil
      }
      for path in ["Filter > Convert for Smart Filters", "Layer > Smart Filter > Disable Smart Filters", "Layer > Smart Filter > Delete Filter Mask", "Layer > Smart Filter > Disable Filter Mask", "Layer > Smart Filter > Clear Smart Filters"] {
        XCTAssertNotNil(try XCTUnwrap(find(menu, path)).action)
      }
    }
    XCTAssertEqual(AutomationCommand.definitions.count, AutomationTests.expectedCommandCount)
    XCTAssertNoThrow(try JSONSerialization.data(withJSONObject: SmartFilterStack.apiCapabilities))
  }
}
