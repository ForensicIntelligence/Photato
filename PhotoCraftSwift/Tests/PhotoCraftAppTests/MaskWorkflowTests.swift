import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import XCTest

@testable import PhotoCraft

final class MaskWorkflowTests: XCTestCase {
  @MainActor func testApplyAndFromTransparencyRunInBackgroundWithUndoAndPaintTargetReset()
    async throws
  {
    var doc = try CraftDocument(width: 4, height: 2)
    doc.selection = IntRect(x: 0, y: 0, width: 2, height: 2)
    let store = EditorStore(document: doc)
    store.renderTask?.cancel()
    store.createMask(.hideSelection)
    store.renderTask?.cancel()
    XCTAssertTrue(store.editingMask)
    XCTAssertFalse(store.canCreateMask(.revealAll))
    let masked = store.document
    store.applyMask()
    await store.geometryTask?.value
    store.renderTask?.cancel()
    XCTAssertNil(store.error)
    XCTAssertFalse(store.geometryBusy)
    XCTAssertFalse(store.editingMask)
    XCTAssertNil(store.maskEditingLayerID)
    XCTAssertNil(store.activeLayer?.mask)
    XCTAssertEqual(store.session.undoStack.last?.label, "Apply Layer Mask")
    XCTAssertEqual(try Renderer.composite(store.document).pixel(x: 0, y: 0).a, 0)
    XCTAssertEqual(try Renderer.composite(store.document).pixel(x: 3, y: 0).a, 1)
    await store.undo()
    store.renderTask?.cancel()
    XCTAssertEqual(store.document, masked)
    await store.redo()
    store.renderTask?.cancel()
    let applied = store.document
    store.createMask(.fromTransparency)
    await store.geometryTask?.value
    store.renderTask?.cancel()
    XCTAssertTrue(store.editingMask)
    XCTAssertEqual(try Renderer.composite(store.document), try Renderer.composite(applied))
    await store.undo()
    store.renderTask?.cancel()
    XCTAssertEqual(store.document, applied)
  }

  @MainActor func testMaskCapabilitiesRejectWrongTargetsAndCancelledApplyDoesNotEdit() async throws
  {
    let store = EditorStore(document: try CraftDocument(width: 64, height: 64))
    store.renderTask?.cancel()
    XCTAssertFalse(store.canCreateMask(.hideSelection))
    XCTAssertTrue(store.canCreateMask(.fromTransparency))
    store.addMask(hiding: true)
    store.renderTask?.cancel()
    let original = store.document
    let history = store.session.undoStack.count
    store.applyMask()
    store.geometryTask?.cancel()
    await store.geometryTask?.value
    store.renderTask?.cancel()
    XCTAssertEqual(store.document, original)
    XCTAssertEqual(store.session.undoStack.count, history)
    XCTAssertTrue(store.editingMask)
    XCTAssertFalse(store.geometryBusy)
    store.deleteMask()
    store.renderTask?.cancel()
    store.perform(.lock(store.document.layers[0].id, true))
    store.renderTask?.cancel()
    XCTAssertFalse(store.canCreateMask(.revealAll))
    XCTAssertFalse(store.canEditActiveMask)
    var group = Layer(name: "Group", content: .group(GroupContent()))
    group.mask = try Surface(width: 2, height: 2, fill: .white)
    XCTAssertFalse(store.canApplyMask(group))
  }

  @MainActor func testNativeLayerMaskMenuHasSeparateCreationApplyAndDeleteCommands() {
    _ = NSApplication.shared
    let oldMenu = NSApp.mainMenu
    let oldWindowsMenu = NSApp.windowsMenu
    let oldHelpMenu = NSApp.helpMenu
    defer {
      NSApp.mainMenu = oldMenu
      NSApp.windowsMenu = oldWindowsMenu
      NSApp.helpMenu = oldHelpMenu
    }
    let app = AppDelegate()
    app.buildMenus()
    let layer = NSApp.mainMenu?.item(withTitle: "Layer")?.submenu
    let mask = layer?.item(withTitle: "Layer Mask")?.submenu
    XCTAssertEqual(
      mask?.items.filter { !$0.isSeparatorItem && $0.action != #selector(AppDelegate.showAllMenuItems(_:)) }.map(\.title),
      [
        "Reveal All", "Hide All", "Reveal Selection", "Hide Selection", "From Transparency",
        "Delete", "Apply", "Enable", "Unlink",
      ])
    XCTAssertEqual(mask?.item(withTitle: "Apply")?.action, #selector(AppDelegate.maskApply))
    XCTAssertEqual(mask?.item(withTitle: "Delete")?.action, #selector(AppDelegate.maskDelete))
    XCTAssertTrue(mask?.items.allSatisfy { $0.keyEquivalent.isEmpty } == true)
  }

  @MainActor func testPropertiesAndUnlinkedMaskMoveLeaveContentInPlace() async throws {
    var doc = try CraftDocument(width: 20, height: 20)
    var layer = Layer(
      name: "Mask", content: .raster(try Surface(width: 20, height: 20, fill: .white)))
    layer.mask = try Surface(width: 4, height: 4, fill: .white)
    doc.layers = [layer]
    doc.activeLayerID = layer.id
    let store = EditorStore(document: doc)
    store.renderTask?.cancel()
    store.selectMask(layer.id)
    store.updateMask(layer.id) {
      $0.linked = false
      $0.density = 0.7
    }
    store.renderTask?.cancel()
    store.chooseTool(WorkspaceCatalog.tool("move"))
    store.selectMask(layer.id)
    store.zoom = 1
    let canvas = CraftCanvas(store: store)
    canvas.frame = NSRect(x: 0, y: 0, width: 200, height: 200)
    func event(_ kind: NSEvent.EventType, _ p: CGPoint) throws -> NSEvent {
      try XCTUnwrap(
        NSEvent.mouseEvent(
          with: kind, location: p, modifierFlags: [], timestamp: 0,
          windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }
    let origin = canvas.imageRect.origin
    canvas.mouseDown(with: try event(.leftMouseDown, CGPoint(x: origin.x + 1, y: origin.y + 1)))
    canvas.mouseUp(with: try event(.leftMouseUp, CGPoint(x: origin.x + 6, y: origin.y + 3)))
    store.renderTask?.cancel()
    XCTAssertEqual(store.document.layers[0].x, 0)
    XCTAssertEqual(store.document.layers[0].maskCoordinateTransform.tx, 5, accuracy: 0.01)
    // AppKit event coordinates convert through the flipped canvas; vertical direction is checked as magnitude.
    XCTAssertEqual(abs(store.document.layers[0].maskCoordinateTransform.ty), 2, accuracy: 0.01)
    XCTAssertEqual(store.session.undoStack.count, 2)
    await store.undo()
    store.renderTask?.cancel()
    XCTAssertEqual(store.document.layers[0].maskCoordinateTransform, .identity)
  }
  @MainActor func testHitTestingAndTransformPreviewRespectDisabledAndUnlinkedMasks() throws {
    var d = try CraftDocument(width: 12, height: 12)
    let base = Layer(
      name: "Base", content: .raster(try Surface(width: 12, height: 12, fill: .white)))
    var l = Layer(name: "Top", content: .raster(try Surface(width: 8, height: 8, fill: .white)))
    l.mask = try Surface(width: 2, height: 2, fill: .white)
    var p = MaskProperties()
    p.transform = .translation(4, 4)
    p.linked = false
    l.maskProperties = p
    d.layers = [base, l]
    d.activeLayerID = l.id
    let s = EditorStore(document: d)
    s.renderTask?.cancel()
    s.autoSelectLayer(at: CGPoint(x: 0.5, y: 0.5))
    XCTAssertEqual(s.activeLayer?.id, base.id)
    s.autoSelectLayer(at: CGPoint(x: 4.5, y: 4.5))
    XCTAssertEqual(s.activeLayer?.id, l.id)
    s.updateMask(l.id) { $0.enabled = false }
    s.renderTask?.cancel()
    s.autoSelectLayer(at: CGPoint(x: 0.5, y: 0.5))
    XCTAssertEqual(s.activeLayer?.id, l.id)
    s.beginTransform()
    s.transformDraft?.centerX += 2
    s.transformDraft?.centerY += 3
    XCTAssertEqual(s.previewDocument.layers[1].maskCoordinateTransform, .translation(4, 4))
    s.cancelTransform()
    s.renderTask?.cancel()
  }
}

extension MaskWorkflowTests {
  @MainActor func testNativeAndHTTPPixelMaskCreationUseSameTargetAndOneUndo() async throws {
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      for operation in MaskManagementRequest.Operation.allCases {
        guard let kind = operation.creation else { continue }
        var source = try CraftDocument(width: 8, height: 6)
        source.layers[0].content = .raster(try Surface(width: 8, height: 6, fill: Pixel(0.3, 0.4, 0.5, 0.75)))
        if kind == .revealSelection || kind == .hideSelection {
          source.selection = IntRect(x: 3, y: 2, width: 2, height: 3)
        }
        let id = source.layers[0].id
        let native = EditorStore(document: source)
        defer { native.renderTask?.cancel() }
        native.createMask(kind)
        await native.geometryTask?.value
        XCTAssertTrue(native.editingMask)
        let mask = try XCTUnwrap(native.activeLayer?.mask)
        XCTAssertEqual(mask.width, source.selection?.width ?? 8)
        XCTAssertEqual(mask.height, source.selection?.height ?? 6)
        XCTAssertEqual(native.session.undoStack.count, 1)
        if let selection = source.selection {
          XCTAssertEqual(native.activeLayer?.maskCoordinateTransform, .translation(Double(selection.x), Double(selection.y)))
          XCTAssertNil(native.document.selection)
          XCTAssertEqual(mask.tileCount, 0)
        }

        shared.store.session = EditorSession(document: source)
        shared.store.maskEditingLayerID = nil
        if service.shares.isEmpty { try service.share(shared) }
        let parameters = ["layerID": id.uuidString, "operation": operation.rawValue]
        var invalid = parameters
        invalid["target"] = "vectorMask"
        let wrongTarget = try await helper.edit(service, shared, MaskManagementAPI.command, invalid)
        XCTAssertEqual(wrongTarget, 422)
        XCTAssertEqual(shared.store.document, source)
        let created = try await helper.edit(service, shared, MaskManagementAPI.command, parameters)
        XCTAssertEqual(created, 200)
        XCTAssertEqual(shared.store.document, native.document)
        XCTAssertEqual(shared.store.footerMaskTarget, .layerMask)
        let repeatCreation = try await helper.edit(service, shared, MaskManagementAPI.command, parameters)
        XCTAssertEqual(repeatCreation, 422)
        XCTAssertEqual(shared.store.session.undoStack.count, 1)
        let undone = try await helper.edit(service, shared, "history.undo")
        XCTAssertEqual(undone, 200)
        XCTAssertEqual(shared.store.document, source)
        await native.undo()
        XCTAssertEqual(native.document, source)
      }
    }
  }
}

extension MaskWorkflowTests {
  @MainActor func testOpenedMixedMaskCoverageSurvivesHTTPArchiveAndRasterizeUndo() async throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks/Adobe-Reveal-Selection.psd")
    var source = try PSDCodec.read(fixture)
    let id = try XCTUnwrap(source.layers.first?.id)
    source.activeLayerID = id
    let native = EditorStore(document: source)
    defer { native.renderTask?.cancel() }
    native.rasterizeVectorMask()
    await native.geometryTask?.value
    XCTAssertNil(native.error)
    XCTAssertNil(native.document.layers[0].vectorMask)

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: source)
      try service.share(shared)
      service.setDocumentTransfersEnabled(true)
      let share = try XCTUnwrap(service.shares.first)
      let path = "/v1/documents/\(share.id)/file.photato"
      let rejected = try await helper.request(service, path: path, headers: ["X-Photato-Archive-Version": "122"])
      XCTAssertEqual(rejected.0.statusCode, 422)
      let downloaded = try await helper.request(service, path: path, headers: ["X-Photato-Archive-Version": "123"])
      XCTAssertEqual(downloaded.0.statusCode, 200)
      XCTAssertEqual(try NativeArchive.decode(downloaded.1), source)
      let capabilities = try XCTUnwrap(AutomationService.documentTransferCapabilities["nativeArchives"] as? [String: Any])
      XCTAssertEqual(capabilities["partialVectorMaskCoverageVersion"] as? Int, 122)
      XCTAssertEqual(capabilities["mergedSelectionMaskCoverageVersion"] as? Int, 123)
      XCTAssertEqual(capabilities["opaqueRasterMaskCoverageVersion"] as? Int, 124)
      XCTAssertEqual(capabilities["overlappingMaskCoverageVersion"] as? Int, 125)

      let status = try await helper.edit(service, shared, MaskManagementAPI.command,
        ["layerID": id.uuidString, "target": "vectorMask", "operation": "rasterize"])
      XCTAssertEqual(status, 200)
      XCTAssertEqual(shared.store.document, native.document)
      let undone = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undone, 200)
      XCTAssertEqual(shared.store.document, source)
    }
  }
}

extension MaskWorkflowTests {
  @MainActor func testOpaqueRasterMaskUsesNativeArchive124AndSharedMaskTransaction() async throws {
    let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    let fixtures = [("Adobe-Hide-Selection", 124), ("Adobe-Disjoint-Masks", 124),
      ("Adobe-Overlap-Masks", 125), ("Adobe-Stacked-Masks", 125),
      ("Adobe-Translucent-Masks", 125), ("Adobe-Adjacent-Masks", 125),
      ("Adobe-Filtered-Siblings", 125)]
    for (name, version) in fixtures {
      var source = try PSDCodec.read(directory.appendingPathComponent(name + ".psd"))
      let index = try XCTUnwrap(source.layers.firstIndex { $0.vectorMask != nil })
      let id = source.layers[index].id
      source.activeLayerID = id
      let native = EditorStore(document: source)
      defer { native.renderTask?.cancel() }
      native.rasterizeVectorMask()
      await native.geometryTask?.value
      XCTAssertNil(native.error)
      XCTAssertNil(native.document.layers[index].vectorMask)

      let helper = AutomationTests()
      try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
        shared.store.session = EditorSession(document: source)
        try service.share(shared)
        service.setDocumentTransfersEnabled(true)
        let share = try XCTUnwrap(service.shares.first)
        let path = "/v1/documents/\(share.id)/file.photato"
        let rejected = try await helper.request(service, path: path, headers: ["X-Photato-Archive-Version": String(version - 1)])
        XCTAssertEqual(rejected.0.statusCode, 422)
        let downloaded = try await helper.request(service, path: path, headers: ["X-Photato-Archive-Version": String(version)])
        XCTAssertEqual(downloaded.0.statusCode, 200)
        XCTAssertEqual(try NativeArchive.decode(downloaded.1), source)

        let state = try await helper.edit(service, shared, MaskManagementAPI.command,
          ["layerID": id.uuidString, "target": "vectorMask", "operation": "rasterize"])
        XCTAssertEqual(state, 200)
        XCTAssertEqual(shared.store.document, native.document)
        let undone = try await helper.edit(service, shared, "history.undo")
        XCTAssertEqual(undone, 200)
        XCTAssertEqual(shared.store.document, source)
      }
    }
  }
}

extension MaskWorkflowTests {
  @MainActor func testAuthenticatedRasterizeOfEitherPairedMaskKeepsPreviewAndUndo() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for name in ["Overlap", "NoBackdrop", "Mixed"] {
      let source = try PSDCodec.read(fixtures.appendingPathComponent("Adobe-Paired-\(name).psd"))
      try await checkAuthenticatedMasks(source, expected: 2)
    }
  }

  @MainActor func testAuthenticatedRasterizeOfAnyStackedMaskKeepsTheRemainingMasks() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for (name, count) in [("Triple", 3), ("Four", 4)] {
      let source = try PSDCodec.read(fixtures.appendingPathComponent("Adobe-Stack-\(name).psd"))
      try await checkAuthenticatedMasks(source, expected: count)
    }
  }

  @MainActor func testAuthenticatedRasterizeInsidePassThroughGroupsKeepsFolderStructureAndUndo() async throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks/Adobe-Group-Translucent.psd")
    let source = try PSDCodec.read(fixture)
    XCTAssertEqual(source.layers.filter(\.isGroup).count, 2)
    try await checkAuthenticatedMasks(source, expected: 3)
  }

  @MainActor func testAuthenticatedRasterizeInsideReducedOpacityFolderRetainsCompositeAndUndo() async throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks/Adobe-Group-Opacity-33Percent.psd")
    let source = try PSDCodec.read(fixture)
    try await checkAuthenticatedMasks(source, expected: 3)
  }

  @MainActor func testAuthenticatedRasterizeInsideTranslucentReducedOpacityFolderPreservesAlpha() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for backdrop in ["Transparent33", "Translucent80"] {
      let source = try PSDCodec.read(fixtures.appendingPathComponent("Adobe-Group-Opacity-\(backdrop).psd"))
      try await checkAuthenticatedMasks(source, expected: 3)
    }
  }

  @MainActor func testAuthenticatedRasterizeInsideCoveredAndNestedFoldersKeepsCompositeAndUndo() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for label in ["CoveredTranslucent33", "Nested57", "Serial57"] {
      let source = try PSDCodec.read(fixtures.appendingPathComponent("Adobe-Group-Opacity-\(label).psd"))
      try await checkAuthenticatedMasks(source, expected: 3)
    }
  }

  @MainActor func testAuthenticatedRasterizeUnderMaskedPassThroughFoldersKeepsOutputAndUndo() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for label in ["Feather100", "Nested57"] {
      let source = try PSDCodec.read(fixtures.appendingPathComponent("Adobe-Group-PixelMask-\(label).psd"))
      try await checkAuthenticatedMasks(source, expected: 3)
    }
  }

  @MainActor func testAuthenticatedFeatherOnPassThroughFolderMatchesNativePreviewAndUndo() async throws {
    try await checkAuthenticatedFolderFeather(sourceLabel: "Feather57", referenceLabel: "LiveFeather2p5", radius: 2.5)
  }

  @MainActor func testAuthenticatedShortAndWideFeatherOnFoldersMatchesNativePreviewAndUndo() async throws {
    try await checkAuthenticatedFolderFeather(sourceLabel: "Density67", referenceLabel: "Short1p25", radius: 1.25)
    try await checkAuthenticatedFolderFeather(sourceLabel: "Density67", referenceLabel: "Wide80", radius: 80)
    try await checkAuthenticatedFolderFeather(sourceLabel: "Feather57", referenceLabel: "Wide120", radius: 120)
  }

  @MainActor func testAuthenticatedFolderVectorMaskRasterizationMatchesNativeAndUndo() async throws {
    let fixtures = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for label in ["Combined57", "VectorDensityFeather57"] {
      try await checkAuthenticatedFolderVectorRasterization(
        fixtures.appendingPathComponent("Adobe-Group-VectorMask-Rasterized-All-\(label).psd"),
        reference: fixtures.appendingPathComponent("Adobe-Group-VectorMask-Baked-\(label).psd"))
    }
  }

  @MainActor func testAuthenticatedRasterizeFolderVectorKeepsLivePixelSettings() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for label in ["PixelDensity67", "PixelFeather2p5"] {
      try await checkAuthenticatedFolderVectorRasterization(
        fixtures.appendingPathComponent("Adobe-Group-LiveCombinedMask-\(label).psd"),
        reference: fixtures.appendingPathComponent("Adobe-Group-LiveCombinedMask-Baked-\(label).psd"))
    }
  }

  @MainActor func testAuthenticatedFractionalFolderRectangleFromEditablePathMatchesPhotoshop() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    try await checkAuthenticatedFolderVectorRasterization(
      fixtures.appendingPathComponent("Adobe-RectFolder-FractionalRectBothLive.psd"),
      reference: fixtures.appendingPathComponent("Adobe-RectFolder-Baked-FractionalRectBothLive.psd"),
      regenerateCoverage: true)
  }

  @MainActor func testAuthenticatedDisjointFolderRasterizationPreservesMaskAndUndo() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for label in ["DisjointRight", "DisjointBothLive", "EmptyUserBothLive"] {
      try await checkAuthenticatedFolderVectorRasterization(
        fixtures.appendingPathComponent("Adobe-DisjointFolder-\(label).psd"),
        reference: fixtures.appendingPathComponent("Adobe-DisjointFolder-Baked-\(label).psd"),
        regenerateCoverage: true)
    }
  }

  @MainActor func testAuthenticatedCompoundFolderMaskRasterizationMatchesPhotoshopAndUndo() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for label in ["InvertRectangle", "InvertRectangleBothLive", "FramePaired", "TwoIslands"] {
      try await checkAuthenticatedFolderVectorRasterization(
        fixtures.appendingPathComponent("Adobe-BooleanFolder-\(label).psd"),
        reference: fixtures.appendingPathComponent("Adobe-BooleanFolder-Baked-\(label).psd"),
        regenerateCoverage: true)
    }
  }

  @MainActor func testAuthenticatedWhiteExteriorFolderMasksRasterizeAndUndo() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for label in ["BothWhiteDisjoint", "BothWhiteLive", "WhiteEmptyRasterInverted", "WhiteRasterPositiveLive"] {
      try await checkAuthenticatedFolderVectorRasterization(
        fixtures.appendingPathComponent("Adobe-WhiteExteriorFolder-\(label).psd"),
        reference: fixtures.appendingPathComponent("Adobe-WhiteExteriorFolder-Baked-\(label).psd"),
        regenerateCoverage: true)
    }
  }

  @MainActor func testAuthenticatedOverlappingRectangleMasksRasterizeAndUndo() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for label in ["ExcludeOverlap", "IntersectDisjoint", "IntersectPartial", "UnionOnePixel"] {
      try await checkAuthenticatedFolderVectorRasterization(
        fixtures.appendingPathComponent("Adobe-OverlapFolder-\(label).psd"),
        reference: fixtures.appendingPathComponent("Adobe-OverlapFolder-Baked-\(label).psd"),
        regenerateCoverage: true)
    }
  }

  @MainActor func testAuthenticatedOrthogonalFolderMasksMatchPhotoshopAndUndo() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for label in ["UPath", "InvertedPolygonLive", "XOROffCanvas"] {
      try await checkAuthenticatedFolderVectorRasterization(
        fixtures.appendingPathComponent("Adobe-OrthogonalFolder-\(label).psd"),
        reference: fixtures.appendingPathComponent("Adobe-OrthogonalFolder-Baked-\(label).psd"),
        regenerateCoverage: true)
    }
  }

  @MainActor func testAuthenticatedDeepRGBFolderMaskRasterizationMatchesNativeAndUndo() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for label in ["16-Fractional", "32-Inverted"] {
      try await checkAuthenticatedFolderVectorRasterization(
        fixtures.appendingPathComponent("Adobe-Depth-Editable-\(label).psd"),
        reference: fixtures.appendingPathComponent("Adobe-Depth-Baked-\(label).psd"),
        regenerateCoverage: true)
    }
  }

  @MainActor func testAuthenticatedRGB16FolderFeatherMatchesNativeAndUndo() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for label in ["L-Feather", "Hole-Live50"] {
      try await checkAuthenticatedFolderVectorRasterization(
        fixtures.appendingPathComponent("Adobe-Feather-Editable-16-\(label).psd"),
        reference: fixtures.appendingPathComponent("Adobe-Feather-Baked-16-\(label).psd"),
        regenerateCoverage: true)
    }
  }

  @MainActor func testAuthenticatedRGB16NestedFolderCompositeMatchesNativeAndUndo() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    try await checkAuthenticatedFolderVectorRasterization(
      fixtures.appendingPathComponent("Adobe-GroupBlend-Editable-16-Nested.psd"),
      reference: fixtures.appendingPathComponent("Adobe-GroupBlend-Baked-16-Nested.psd"),
      regenerateCoverage: true)
  }

  @MainActor func testAuthenticatedRGB32ShortFolderFeatherMatchesNativeAndUndo() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for radius in ["0p25", "0p5", "1", "1p25"] {
      try await checkAuthenticatedFolderVectorRasterization(
        fixtures.appendingPathComponent("Adobe-ShortFeather-Editable-32-LShort\(radius).psd"),
        reference: fixtures.appendingPathComponent("Adobe-ShortFeather-Baked-32-LShort\(radius).psd"),
        regenerateCoverage: true)
    }
  }

  @MainActor func testAuthenticatedRGB32AdditionalFolderFeatherMatchesNativeAndUndo() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for radius in ["0p125", "0p375", "0p75", "1p5", "1p75", "2"] {
      try await checkAuthenticatedFolderVectorRasterization(
        fixtures.appendingPathComponent("Adobe-AdditionalFeather-Editable-32-L-\(radius).psd"),
        reference: fixtures.appendingPathComponent("Adobe-AdditionalFeather-Baked-32-L-\(radius).psd"),
        regenerateCoverage: true)
    }
  }

  @MainActor func testAuthenticatedRGB32ComposedFolderMasksPreserveLiveSettingsAndUndo() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for label in ["VectorD84", "VectorD99", "RevealBothLive", "HideBothLive", "HideVectorD33"] {
      try await checkAuthenticatedFolderVectorRasterization(
        fixtures.appendingPathComponent("Adobe-Composition-Editable-32-\(label).psd"),
        reference: fixtures.appendingPathComponent("Adobe-Composition-Baked-32-\(label).psd"),
        regenerateCoverage: true)
    }
  }

  @MainActor private func checkAuthenticatedFolderVectorRasterization(_ input: URL, reference: URL,
    regenerateCoverage: Bool = false
  ) async throws {
    var source = try PSDCodec.read(input)
    let index = try XCTUnwrap(source.layers.firstIndex { $0.isGroup && $0.vectorMask != nil })
    let folder = source.layers[index]
    if regenerateCoverage {
      let saved = try XCTUnwrap(folder.vectorMask)
      var mask = VectorMask(path: saved.path)
      mask.density = saved.density
      mask.feather = saved.feather
      mask.enabled = saved.enabled
      mask.linked = saved.linked
      source.layers[index].vectorMask = mask
    }
    source.activeLayerID = folder.id
    let native = EditorStore(document: source)
    defer { native.renderTask?.cancel() }
    native.rasterizeVectorMask()
    await native.geometryTask?.value
    XCTAssertNil(native.error)
    XCTAssertNil(native.document.layers.first { $0.id == folder.id }?.vectorMask)
    let adobe = try PSDCodec.read(reference)
    let adobeFolder = try XCTUnwrap(adobe.layers.first { $0.name == folder.name })
    XCTAssertEqual(native.document.layers.first { $0.id == folder.id }?.maskProperties, adobeFolder.maskProperties)
    let result = try XCTUnwrap(native.document.layers.first { $0.id == folder.id })
    XCTAssertEqual(try result.mask?.rgbaData(depth: source.depth),
      try adobeFolder.mask?.rgbaData(depth: source.depth))
    let actualSamples = try Renderer.composite(native.document).rgbaData(depth: source.depth)
    let adobeSamples = try Renderer.composite(adobe).rgbaData(depth: source.depth)
    XCTAssertTrue(actualSamples == adobeSamples, input.lastPathComponent)

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: source)
      try service.share(shared)
      let edit = try await helper.edit(service, shared, MaskManagementAPI.command,
        ["layerID": folder.id.uuidString, "target": "vectorMask", "operation": "rasterize"])
      XCTAssertEqual(edit, 200)
      XCTAssertEqual(shared.store.document, native.document)
      let undone = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undone, 200)
      XCTAssertEqual(shared.store.document, source)
    }
  }

  @MainActor private func checkAuthenticatedFolderFeather(sourceLabel: String, referenceLabel: String,
    radius: Double
  ) async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    let source = try PSDCodec.read(fixtures.appendingPathComponent("Adobe-Group-PixelMask-Rasterized-All-\(sourceLabel).psd"))
    let adobe = try PSDCodec.read(fixtures.appendingPathComponent("Adobe-Group-PixelMask-Rasterized-All-\(referenceLabel).psd"))
    let folder = try XCTUnwrap(source.layers.first { $0.name == "Owned outer folder" })
    var native = source
    var properties = folder.effectiveMaskProperties
    properties.feather = radius
    try Command.maskProperties(folder.id, properties).apply(to: &native)
    XCTAssertEqual(try Renderer.composite(native), try Renderer.composite(adobe))
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: source)
      try service.share(shared)
      let applied = try await helper.edit(service, shared, MaskManagementAPI.featherCommand,
        ["layerID": folder.id.uuidString, "radius": radius])
      XCTAssertEqual(applied, 200)
      XCTAssertEqual(shared.store.document, native)
      let undone = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undone, 200)
      XCTAssertEqual(shared.store.document, source)
    }
  }

  @MainActor private func checkAuthenticatedMasks(_ source: CraftDocument, expected: Int) async throws {
    let masks = source.layers.filter { $0.vectorMask != nil && $0.mask != nil }
    XCTAssertEqual(masks.count, expected)
    guard masks.count == expected else { return }
    let originalPreview = try Renderer.composite(source)
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: source)
      try service.share(shared)
      service.setDocumentTransfersEnabled(true)
      let share = try XCTUnwrap(service.shares.first)
      let path = "/v1/documents/\(share.id)/file.photato"
      let rejected = try await helper.request(service, path: path, headers: ["X-Photato-Archive-Version": "124"])
      XCTAssertEqual(rejected.0.statusCode, 422)
      let downloaded = try await helper.request(service, path: path, headers: ["X-Photato-Archive-Version": "125"])
      XCTAssertEqual(downloaded.0.statusCode, 200)
      XCTAssertEqual(try NativeArchive.decode(downloaded.1), source)
      for chosen in masks {
        let status = try await helper.edit(service, shared, MaskManagementAPI.command,
          ["layerID": chosen.id.uuidString, "target": "vectorMask", "operation": "rasterize"])
        XCTAssertEqual(status, 200)
        let actual = shared.store.document
        XCTAssertEqual(actual.layers.map(\.parentID), source.layers.map(\.parentID))
        XCTAssertEqual(actual.layers.filter(\.isGroup), source.layers.filter(\.isGroup))
        XCTAssertNil(actual.layers.first { $0.id == chosen.id }?.vectorMask)
        for preserved in source.layers where preserved.id != chosen.id {
          XCTAssertEqual(actual.layers.first { $0.id == preserved.id }, preserved)
        }
        XCTAssertEqual(try Renderer.composite(actual), originalPreview)
        let undone = try await helper.edit(service, shared, "history.undo")
        XCTAssertEqual(undone, 200)
        XCTAssertEqual(shared.store.document, source)
      }
    }
  }

  private struct PartialVectorFixtureTransport: AdobeResourceTransport {
    let fixture: Data
    func fetch(_ url: URL) async throws -> Data { fixture }
    func upload(_ data: Data, output: AdobeActionsRequest.Output) async throws {
      throw AdobeAPIError.unsupported("The owned fixture uses a local result URL.")
    }
  }

  @MainActor func testPartialVectorCoverageSurvivesBothHTTPInterfacesAndArchiveNegotiation() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    try await checkStoredMaskSamplesThroughHTTP(
      fixtures.appendingPathComponent("Adobe-RGB32-Transparent-Curve-Edge.psd"), expectedMasks: 1, expectedPartial: 1)
    try await checkStoredMaskSamplesThroughHTTP(
      fixtures.appendingPathComponent("Adobe-RGB32-Disjoint-Clipped-Curves.psd"), expectedMasks: 2, expectedPartial: 2)
    try await checkStoredMaskSamplesThroughHTTP(
      fixtures.appendingPathComponent("Adobe-RGB32-Overlapping-Inverted-Curves.psd"), expectedMasks: 2, expectedPartial: 1)
  }

  @MainActor func testRGB32GroupPreviewRoundingMatchesDesktopThroughBothHTTPInterfaces() async throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks/Adobe-RGB32-Group-Normal63.psd")
    try await checkStoredMaskSamplesThroughHTTP(fixture, expectedMasks: 0, expectedPartial: 0)
  }

  @MainActor func testOpaqueRGB32GroupedPreviewAndSavedAlphaThroughBothHTTPInterfaces() async throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks/Adobe-RGB32-Group-OpaqueRootGroupWithSavedAlpha.psd")
    try await checkStoredMaskSamplesThroughHTTP(fixture, expectedMasks: 0, expectedPartial: 0)
  }

  @MainActor func testRGB32FlatStackPhotoshopPreviewsThroughBothHTTPInterfaces() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for name in ["OpaqueFive", "TranslucentFour"] {
      try await checkStoredMaskSamplesThroughHTTP(
        fixtures.appendingPathComponent("Adobe-RGB32-Flat-" + name + ".psd"), expectedMasks: 0, expectedPartial: 0)
    }
  }

  @MainActor func testIndependentRGB32ClippingMatchesDesktopThroughBothHTTPInterfaces() async throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("PhotoCraftImagingTests/Fixtures/PSDSelectionMasks")
    for name in ["OnlyShifted", "IsolatedFolder", "OpaqueBackdrop"] {
      try await checkStoredMaskSamplesThroughHTTP(
        fixtures.appendingPathComponent("Adobe-RGB32-Independent-" + name + ".psd"), expectedMasks: 0, expectedPartial: 0)
    }
    let storage = try XCTUnwrap(AutomationService.documentTransferCapabilities["float32Storage"] as? [String: Any])
    let hierarchy = try XCTUnwrap(storage["normalHierarchyComposition"] as? [String: Any])
    let independent = try XCTUnwrap(hierarchy["independentClipping"] as? [String: Bool])
    XCTAssertEqual(independent, ["transparentStackStart": true, "opaqueBackdrop": true, "partiallyTransparentBackdrop": false])
  }

  @MainActor private func checkStoredMaskSamplesThroughHTTP(_ source: URL, expectedMasks: Int, expectedPartial: Int) async throws {
    let fixture = try Data(contentsOf: source)
    let original = try DocumentIO.read(source)
    let reference = try Renderer.composite(original)
    let api = AutomationTests()
    func check(_ document: CraftDocument) throws {
      let coverages = document.layers.compactMap { $0.vectorMask?.importedCoverage }
      XCTAssertEqual(coverages.count, expectedMasks)
      XCTAssertEqual(coverages.filter(\.hasPartialRGB32Samples).count, expectedPartial)
      XCTAssertEqual(document.layers.map(\.isClipped), original.layers.map(\.isClipped))
      XCTAssertEqual(document.layers.map(\.clipsBlendAsGroup), original.layers.map(\.clipsBlendAsGroup))
      XCTAssertEqual(document.alphaChannels?.map(\.name) ?? [], original.alphaChannels?.map(\.name) ?? [])
      XCTAssertEqual(document.alphaChannels?.map(\.pixels) ?? [], original.alphaChannels?.map(\.pixels) ?? [])
      XCTAssertEqual(try Renderer.composite(document), reference)
    }
    try check(original)
    try await api.withService(pressedMouseButtons: { 0 }, resourceTransport: PartialVectorFixtureTransport(fixture: fixture)) {
      service, original in
      defer { for document in service.controller.documents where document !== original { document.close() } }
      service.setDocumentTransfersEnabled(true)
      service.setResourceJobsEnabled(true)
      let endpoint = try XCTUnwrap(service.endpoint)
      var upload = URLRequest(url: try XCTUnwrap(URL(string: endpoint + "/v1/documents/import")))
      upload.httpMethod = "POST"
      upload.httpBody = fixture
      upload.setValue("Bearer " + (try XCTUnwrap(service.token)), forHTTPHeaderField: "Authorization")
      upload.setValue("image/vnd.adobe.photoshop", forHTTPHeaderField: "Content-Type")
      upload.setValue("psd", forHTTPHeaderField: "X-Photato-Open-Format")
      let (uploadedData, uploadedResponse) = try await URLSession.shared.data(for: upload)
      XCTAssertEqual((uploadedResponse as? HTTPURLResponse)?.statusCode, 201, String(decoding: uploadedData, as: UTF8.self))
      let share = try XCTUnwrap(service.shares.last)
      let document = try XCTUnwrap(share.document?.store.document)
      try check(document)
      let archivePath = "/v1/documents/\(share.id)/file.photato"
      let older = try await api.request(service, path: archivePath, headers: ["X-Photato-Archive-Version": "125"])
      if expectedPartial == 0 {
        XCTAssertEqual(older.0.statusCode, 200)
        XCTAssertEqual(try NativeArchive.decode(older.1), document)
      } else {
        XCTAssertEqual(older.0.statusCode, 422)
      }
      let current = try await api.request(service, path: archivePath, headers: ["X-Photato-Archive-Version": "126"])
      XCTAssertEqual(current.0.statusCode, 200)
      XCTAssertEqual(try NativeArchive.decode(current.1), document)
      let body: [String: Any] = [
        "image": ["source": ["url": "https://example.test/owned.psd"]],
        "options": ["actions": [["source": ["content":
          #"[{"_obj":"select","_target":[{"_ref":"channel","_enum":"channel","_value":"RGB"}]}]"#,
          "contentType": "application/json"]]]],
        "outputs": [["mediaType": "image/vnd.adobe.photoshop", "destination": ["validityPeriod": 60]]],
      ]
      for route in ["/v1/action-jobs", "/v2/execute-actions"] {
        let (queued, data) = try await api.request(service, path: route, body: body)
        XCTAssertEqual(queued.statusCode, 202, String(decoding: data, as: UTF8.self))
        let posted = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let status = try XCTUnwrap(URL(string: try XCTUnwrap(posted["statusUrl"] as? String)))
        var download: URL?
        for _ in 0..<200 {
          let (response, payload) = try await api.request(service, path: status.path)
          XCTAssertEqual(response.statusCode, 200)
          let job = try XCTUnwrap(JSONSerialization.jsonObject(with: payload) as? [String: Any])
          if job["status"] as? String == "failed" {
            XCTFail(String(decoding: payload, as: UTF8.self))
            break
          }
          if job["status"] as? String == "succeeded" {
            let result = try XCTUnwrap(job["result"] as? [String: Any])
            let file = try XCTUnwrap((result["outputs"] as? [[String: Any]])?.first)
            let destination = try XCTUnwrap(file["destination"] as? [String: Any])
            download = URL(string: try XCTUnwrap(destination["url"] as? String))
            break
          }
          try await Task.sleep(for: .milliseconds(10))
        }
        let (response, file) = try await api.request(service, path: XCTUnwrap(download).path)
        XCTAssertEqual(response.statusCode, 200)
        try check(PSDCodec.read(file))
      }
    }
  }
}
