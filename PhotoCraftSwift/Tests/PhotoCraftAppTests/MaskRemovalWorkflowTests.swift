import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class MaskRemovalWorkflowTests: XCTestCase {
  func fixture(_ depth: PixelDepth = .u16, smart: Bool = false) throws -> CraftDocument {
    var d = try CraftDocument(width: 8, height: 8, depth: depth)
    d.layers[0].background = nil
    d.layers[0].content = .raster(try Surface(width: 8, height: 8, depth: depth, fill: Pixel(0.8, 0.2, 0.1, 0.8)))
    var id = d.layers[0].id
    if smart {
      try SmartObjectIO.convert(in: d, selected: [id]).apply(to: &d)
      id = d.layers[0].id
      var filter = RasterFilter(.mosaic); filter.cellSize = 2
      try Command.applyFilter(id, filter).apply(to: &d)
    }
    d.layers[0].mask = try Surface(width: 8, height: 8, depth: depth, fill: Pixel(0.5, 0.5, 0.5))
    d.layers[0].maskProperties = MaskProperties()
    d.layers[0].vectorMask = VectorMask(path: VectorPath())
    d.activeLayerID = id
    try d.validate()
    return d
  }
  @MainActor func select(_ target: ManagedMaskTarget, in store: EditorStore) {
    let id = store.document.layers[0].id
    switch target {
    case .layerMask: store.selectMask(id)
    case .vectorMask: store.selectPath(.vectorMask(id), revealPanel: false)
    case .smartFilterMask: store.selectSmartFilterMask(id)
    }
  }

  @MainActor func testSelectedMaskFooterMatchesHTTPPreservesLayerOtherMasksAndUndo() async throws {
    let helper = AutomationTests()
    try await helper.withService(actions: ActionLibrary(), pressedMouseButtons: { 0 }) { service, shared in
      for depth in PixelDepth.allCases {
        for target in ManagedMaskTarget.allCases {
          for operation in target == .layerMask ? [MaskManagementRequest.Operation.delete, .apply] : [.delete] {
            let original = try fixture(depth, smart: target == .smartFilterMask), id = original.layers[0].id
            shared.store.session = EditorSession(document: original)
            shared.store.selectedLayerIDs = [id]
            select(target, in: shared.store)
            if service.shares.isEmpty { try service.share(shared) }
            let native = EditorStore(document: original, actions: ActionLibrary())
            defer { native.renderTask?.cancel() }
            if target != .vectorMask { try native.startRecordingAction(name: "Remove Mask", set: "Test") }
            select(target, in: native)
            XCTAssertEqual(native.footerMaskTarget, target)
            XCTAssertTrue(native.canDeleteFromLayerFooter)
            XCTAssertFalse(native.canRequestLayerDeletion(), "The sole layer must survive mask deletion.")
            native.layerDeletionConfirmation = { _ in XCTFail("Mask trash cannot delete its layer."); return .contents }
            native.maskRemovalConfirmation = { prompt in
              XCTAssertEqual(prompt.target, target)
              XCTAssertTrue(native.confirmingLayerDeletion)
              XCTAssertFalse(native.canBeginLayerCreation)
              return operation == .apply ? .apply : .delete
            }
            native.deleteLayersFromFooter(modifiers: [])
            await native.geometryTask?.value
            XCTAssertNil(native.error)
            let result = native.document
            XCTAssertEqual(result.layers.count, 1); XCTAssertEqual(result.layers[0].id, id)
            XCTAssertEqual(result.layers[0].smartObject, original.layers[0].smartObject)
            switch target {
            case .layerMask:
              XCTAssertNil(result.layers[0].mask)
              XCTAssertEqual(result.layers[0].vectorMask, original.layers[0].vectorMask)
              if operation == .delete { XCTAssertEqual(result.layers[0].content, original.layers[0].content) }
              else { XCTAssertNotEqual(result.layers[0].content, original.layers[0].content) }
            case .vectorMask:
              XCTAssertNil(result.layers[0].vectorMask)
              XCTAssertEqual(result.layers[0].mask, original.layers[0].mask)
              XCTAssertEqual(result.layers[0].content, original.layers[0].content)
            case .smartFilterMask:
              XCTAssertNil(result.layers[0].smartFilters?.mask)
              XCTAssertEqual(result.layers[0].smartFilters?.filters, original.layers[0].smartFilters?.filters)
              XCTAssertEqual(result.layers[0].mask, original.layers[0].mask)
            }
            XCTAssertEqual(native.session.undoStack.count, 1)
            XCTAssertNil(native.footerMaskTarget)
            if target != .vectorMask {
              let action = try native.stopRecordingAction()
              var replay = original; try action.apply(to: &replay)
              XCTAssertEqual(replay, result)
            }
            let parameters: [String: Any] = ["layerID": id.uuidString, "target": target.rawValue, "operation": operation.rawValue]
            var status = try await helper.edit(service, shared, MaskManagementAPI.command, parameters)
            XCTAssertEqual(status, 200); XCTAssertEqual(shared.store.document, result)
            XCTAssertNil(shared.store.footerMaskTarget)
            XCTAssertEqual(try NativeArchive.encodeChunked(shared.store.document), try NativeArchive.encodeChunked(result))
            XCTAssertEqual(try NativeArchive.decode(NativeArchive.encodeChunked(result)), result)
            XCTAssertEqual(shared.store.session.undoStack.count, 1)
            await native.undo(); status = try await helper.edit(service, shared, "history.undo")
            XCTAssertEqual(status, 200); XCTAssertEqual(native.document, original); XCTAssertEqual(shared.store.document, original)
            await native.redo(); status = try await helper.edit(service, shared, "history.redo")
            XCTAssertEqual(status, 200); XCTAssertEqual(native.document, result); XCTAssertEqual(shared.store.document, result)
          }
        }
      }
    }
  }

  @MainActor func testAllModifiersCancelBusyLockedAndStaleConfirmationCannotDeleteLayer() async throws {
    let original = try fixture(), id = original.layers[0].id
    let flags: [NSEvent.ModifierFlags] = [.control, .command, .option, .shift]
    for bits in 0..<16 {
      let store = EditorStore(document: original)
      defer { store.renderTask?.cancel() }
      select(.layerMask, in: store)
      var prompts = 0
      store.maskRemovalConfirmation = { _ in prompts += 1; return .cancel }
      let modifiers = flags.enumerated().reduce(NSEvent.ModifierFlags()) { bits & (1 << $1.offset) == 0 ? $0 : $0.union($1.element) }
      store.deleteLayersFromFooter(modifiers: modifiers); await store.geometryTask?.value
      XCTAssertEqual(prompts, modifiers.contains(.option) ? 0 : 1)
      XCTAssertEqual(store.document.layers.count, 1)
      XCTAssertEqual(store.document.layers[0].mask == nil, modifiers.contains(.option))
      XCTAssertEqual(store.session.undoStack.count, modifiers.contains(.option) ? 1 : 0)
    }
    for stale in ["content", "target", "session"] {
      let store = EditorStore(document: original)
      defer { store.renderTask?.cancel() }
      select(.layerMask, in: store)
      store.maskRemovalConfirmation = { _ in
        if stale == "content" { try! store.session.execute(.renameLayer(id, "Changed")) }
        if stale == "target" { store.maskEditingLayerID = nil }
        if stale == "session" { store.session = EditorSession(document: original) }
        return .delete
      }
      store.deleteLayersFromFooter(modifiers: [])
      XCTAssertNotNil(store.error); XCTAssertNotNil(store.document.layers[0].mask)
      XCTAssertEqual(store.document.layers.count, 1); XCTAssertFalse(store.confirmingLayerDeletion)
    }
    var locked = original; locked.layers[0].locked = true
    let store = EditorStore(document: locked)
    defer { store.renderTask?.cancel() }
    select(.layerMask, in: store)
    store.maskRemovalConfirmation = { _ in XCTFail("Locked mask cannot prompt."); return .delete }
    XCTAssertFalse(store.canDeleteFromLayerFooter)
    store.deleteLayersFromFooter(modifiers: [.option]); XCTAssertEqual(store.document, locked)
    store.session = EditorSession(document: original); select(.layerMask, in: store)
    store.geometryBusy = true
    XCTAssertFalse(store.canDeleteFromLayerFooter)
    store.deleteLayersFromFooter(modifiers: [.option]); XCTAssertEqual(store.document, original)
    store.geometryBusy = false
  }

  @MainActor func testAPIInvalidBusyStaleSchemasAndNativeAlertChoices() async throws {
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      let original = try fixture(), id = original.layers[0].id
      shared.store.session = EditorSession(document: original); shared.store.selectedLayerIDs = [id]
      select(.layerMask, in: shared.store); try service.share(shared)
      let parameters: [String: Any] = ["layerID": id.uuidString, "operation": "delete"]
      for invalid: [String: Any] in [["target": "unknown"], ["target": true], ["operation": "remove"], ["layerID": false]] {
        var request = parameters; for (k, v) in invalid { request[k] = v }
        let status = try await helper.edit(service, shared, MaskManagementAPI.command, request)
        XCTAssertEqual(status, 400); XCTAssertEqual(shared.store.document, original)
      }
      var status = try await helper.edit(service, shared, MaskManagementAPI.command, parameters, revision: "stale")
      XCTAssertEqual(status, 409)
      shared.store.confirmingLayerDeletion = true
      status = try await helper.edit(service, shared, MaskManagementAPI.command, parameters)
      XCTAssertEqual(status, 409); shared.store.confirmingLayerDeletion = false
      status = try await helper.edit(service, shared, MaskManagementAPI.command,
        ["layerID": id.uuidString, "target": "vectorMask", "operation": "apply"])
      XCTAssertEqual(status, 422); XCTAssertEqual(shared.store.document, original)
      let state = try JSONDecoder().decode(AutomationValue.self, from: JSONSerialization.data(withJSONObject: shared.store.maskManagementState))
      XCTAssertNoThrow(try BrushAPI.merge(state, schema: MaskManagementAPI.stateSchema))
      XCTAssertEqual(AutomationCommand.definitions.count, AutomationTests.expectedCommandCount)
      XCTAssertEqual(ActionLibraryFile.maximumVersion, AutomationTests.expectedActionVersion)
      XCTAssertNoThrow(try JSONSerialization.data(withJSONObject: MaskManagementAPI.capabilities))
      status = try await helper.edit(service, shared, MaskManagementAPI.command, parameters)
      XCTAssertEqual(status, 200); XCTAssertNil(shared.store.document.layers[0].mask)
    }
    for (target, apply) in [(ManagedMaskTarget.layerMask, true), (.layerMask, false), (.vectorMask, false), (.smartFilterMask, false)] {
      let alert = MaskRemovalAlert.make(.init(target: target, layerName: "Owned artwork", canApply: apply))
      XCTAssertEqual(alert.buttons.map(\.title), target == .layerMask ? ["Apply", "Delete", "Cancel"] : ["Delete", "Cancel"])
      if target == .layerMask { XCTAssertEqual(alert.buttons[0].isEnabled, apply) }
      XCTAssertEqual(alert.buttons.last?.keyEquivalent, "\u{1b}")
      alert.layout()
      let view = try XCTUnwrap(alert.window.contentView)
      for button in alert.buttons { XCTAssertTrue(view.bounds.contains(button.convert(button.bounds, to: view))) }
      if let path = ProcessInfo.processInfo.environment["PHOTATO_TEST_CAPTURE_DIR"],
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to:
          URL(fileURLWithPath: path).appendingPathComponent("mask-removal-\(target.rawValue)-\(apply).png"))
      }
    }
  }
}

extension MaskRemovalWorkflowTests {
  private func rasterizationFixture(depth: PixelDepth = .u8, existingPixelMask: Bool = false,
    side: Int = 80) throws -> CraftDocument
  {
    var document = try CraftDocument(width: side, height: side, depth: depth)
    document.layers[0].background = nil
    document.layers[0].x = 16
    document.layers[0].y = 19
    document.layers[0].content = .raster(try Surface(width: 33, height: 26, depth: depth, fill: .white))
    let path = VectorPath(components: [PathComponent(knots: [
      PathKnot(PathPoint(23, 27)), PathKnot(PathPoint(39, 27)),
      PathKnot(PathPoint(39, 37)), PathKnot(PathPoint(23, 37)),
    ], closed: true)])
    var mask = VectorMask(path: path)
    mask.density = 0.8
    mask.feather = 2.5
    mask.linked = false
    document.layers[0].vectorMask = mask
    if existingPixelMask { try Command.createMask(document.layers[0].id, .revealAll).apply(to: &document) }
    return document
  }

  @MainActor func testRasterizeVectorMaskSharesHTTPTransactionAndSelectsNewMask() async throws {
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      for existing in [false, true] {
        let source = try rasterizationFixture(existingPixelMask: existing)
        let id = source.layers[0].id
        shared.store.session = EditorSession(document: source)
        shared.store.selectedLayerIDs = [id]
        if service.shares.isEmpty { try service.share(shared) }
        let native = EditorStore(document: source)
        defer { native.renderTask?.cancel() }
        native.selectPath(.vectorMask(id), revealPanel: false)
        XCTAssertEqual(native.vectorMaskRasterizationTargets, [id])
        native.rasterizeVectorMask()
        await native.geometryTask?.value
        XCTAssertNil(native.error)
        XCTAssertEqual(native.footerMaskTarget, .layerMask)
        let converted = native.document.layers[0]
        XCTAssertEqual(converted.content, source.layers[0].content)
        XCTAssertNil(converted.vectorMask)
        let mask = try XCTUnwrap(converted.mask)
        let properties = converted.effectiveMaskProperties
        XCTAssertEqual(properties.density, 1)
        XCTAssertEqual(properties.feather, 0)
        XCTAssertEqual(properties.linked, existing)
        XCTAssertEqual(mask.width, existing ? 80 : 30)
        XCTAssertEqual(mask.height, existing ? 80 : 24)
        XCTAssertEqual(mask.pixel(x: 0, y: 0).r, 51.0 / 255.0)
        let vectorSamples = try LayerMaskSampler(layer: source.layers[0], document: source)
        XCTAssertEqual(try MaskSampler(layer: converted).coverage(x: 31.5, y: 32.5),
          vectorSamples.coverage(x: 31.5, y: 32.5))
        XCTAssertEqual(native.session.undoStack.count, 1)
        let status = try await helper.edit(service, shared, MaskManagementAPI.command,
          ["layerID": id.uuidString, "target": "vectorMask", "operation": "rasterize"])
        XCTAssertEqual(status, 200)
        XCTAssertEqual(shared.store.document, native.document)
        XCTAssertEqual(shared.store.footerMaskTarget, .layerMask)
        let archive = try NativeArchive.encodeChunked(native.document)
        XCTAssertEqual(try NativeArchive.decode(archive), native.document)
        await native.undo()
        XCTAssertEqual(native.document, source)
        let undoStatus = try await helper.edit(service, shared, "history.undo")
        XCTAssertEqual(undoStatus, 200)
        XCTAssertEqual(shared.store.document, source)
      }
    }
  }

  func testRasterizedVectorMaskKeepsMaximumCanvasPixelMaskSparse() throws {
    var document = try rasterizationFixture(existingPixelMask: true, side: Surface.maxDimension)
    let id = document.layers[0].id
    try VectorRasterizer.rasterizeMasks(in: document, layerIDs: [id]).apply(to: &document)
    let layer = document.layers[0]
    let mask = try XCTUnwrap(layer.mask)
    XCTAssertEqual(mask.width, Surface.maxDimension)
    XCTAssertEqual(mask.height, Surface.maxDimension)
    XCTAssertLessThanOrEqual(mask.tileCount, 1)
    let sampler = try MaskSampler(layer: layer)
    XCTAssertEqual(sampler.coverage(x: 299_999.5, y: 299_999.5), 51.0 / 255.0)
    XCTAssertGreaterThan(sampler.coverage(x: 31.5, y: 32.5), 0.9)
  }

  func testRasterizedVectorMaskForSparseLargeCanvasAndAllDepths() throws {
    for depth in PixelDepth.allCases {
      var document = try rasterizationFixture(depth: depth, side: Surface.maxDimension)
      let id = document.layers[0].id
      let original = document.layers[0].content
      try VectorRasterizer.rasterizeMasks(in: document, layerIDs: [id]).apply(to: &document)
      let layer = document.layers[0]
      let mask = try XCTUnwrap(layer.mask)
      XCTAssertEqual(layer.content, original)
      XCTAssertEqual(mask.depth, depth)
      XCTAssertLessThan(mask.width * mask.height, 1_000)
      XCTAssertLessThanOrEqual(mask.tileCount, 1)
      XCTAssertEqual(try MaskSampler(layer: layer).coverage(x: 299_999.5, y: 299_999.5), 0)
      XCTAssertNil(layer.vectorMask)
      try document.validate()
    }
  }
}

extension MaskRemovalWorkflowTests {
  func testRasterizeVectorMaskPreservesBlackExteriorMaskRectangle() throws {
    var source = try rasterizationFixture()
    let id = source.layers[0].id
    var properties = MaskProperties()
    properties.transform = try source.layers[0].coordinateTransform.inverted() * .translation(26, 31)
    source.layers[0].mask = try Surface(width: 9, height: 6, fill: .white)
    source.layers[0].maskProperties = properties
    let before = try LayerMaskSampler(layer: source.layers[0], document: source)
    try VectorRasterizer.rasterizeMasks(in: source, layerIDs: [id]).apply(to: &source)
    let layer = source.layers[0]
    let after = try MaskSampler(layer: layer)
    XCTAssertNil(layer.vectorMask)
    XCTAssertEqual(layer.maskCoordinateTransform, .translation(26, 31))
    XCTAssertEqual(layer.mask?.width, 9)
    XCTAssertEqual(layer.mask?.height, 6)
    XCTAssertEqual(layer.effectiveMaskProperties.outside, 0)
    for y in 25..<45 {
      for x in 20..<45 {
        let px = Double(x) + 0.5, py = Double(y) + 0.5
        XCTAssertEqual(after.coverage(x: px, y: py), before.coverage(x: px, y: py))
      }
    }
  }
}
