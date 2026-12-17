import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class DesktopUXParityTests: XCTestCase {
  @MainActor func testSelectionAntsRespectViewExtrasAndSelectionEdges() async throws {
    _ = NSApplication.shared
    var doc = try CraftDocument(width: 24, height: 24)
    doc.selection = IntRect(x: 4, y: 4, width: 12, height: 12)
    let store = EditorStore(document: doc)
    defer { store.renderTask?.cancel() }
    let canvas = CraftCanvas(store: store)
    canvas.frame = NSRect(x: 0, y: 0, width: 200, height: 200)
    await store.renderTask?.value

    canvas.synchronizeSelectionAnts()
    XCTAssertNotNil(canvas.committedSelectionAnts)
    XCTAssertFalse(try XCTUnwrap(canvas.selectionAnts).committed.layer.isHidden)

    // Cmd+H (View > Extras) hides marching ants immediately.
    store.toggleExtras()
    XCTAssertFalse(store.viewOverlays.extrasVisible)
    canvas.synchronizeSelectionAnts()
    XCTAssertNil(canvas.committedSelectionAnts)
    XCTAssertTrue(try XCTUnwrap(canvas.selectionAnts).committed.layer.isHidden)

    // Re-enabling Extras restores marching ants.
    store.toggleExtras()
    canvas.synchronizeSelectionAnts()
    XCTAssertNotNil(canvas.committedSelectionAnts)
    XCTAssertFalse(try XCTUnwrap(canvas.selectionAnts).committed.layer.isHidden)

    // View > Show > Selection Edges toggles marching ants independently.
    store.setShowOverlay(\.selectionEdges, false)
    canvas.synchronizeSelectionAnts()
    XCTAssertNil(canvas.committedSelectionAnts)
    XCTAssertTrue(try XCTUnwrap(canvas.selectionAnts).committed.layer.isHidden)

    store.setShowOverlay(\.selectionEdges, true)
    canvas.synchronizeSelectionAnts()
    XCTAssertNotNil(canvas.committedSelectionAnts)
  }

  @MainActor func testTemporaryOptionEyedropperOnBrushPencilAndGradient() async throws {
    _ = NSApplication.shared
    var doc = try CraftDocument(width: 20, height: 20)
    let surface = try Surface(width: 20, height: 20, depth: .u8, fill: Pixel(0.2, 0.6, 0.9, 1))
    doc.layers[0].content = .raster(surface)
    let store = EditorStore(document: doc)
    defer { store.cancelEyedropper(); store.renderTask?.cancel() }
    await store.renderTask?.value

    for paintTool in [EditorTool.brush, .pencil, .gradient] {
      store.tool = paintTool
      store.brush.color = .black
      store.beginTemporaryEyedropper(at: CGPoint(x: 5, y: 5))
      XCTAssertEqual(store.eyedropperGesture?.temporary, true)
      await store.eyedropperTask?.value
      XCTAssertEqual(store.tool, paintTool, "Temporary eyedropper must not switch active tool")
      XCTAssertEqual(store.brush.color.r, 0.2, accuracy: 0.01)
      XCTAssertEqual(store.brush.color.g, 0.6, accuracy: 0.01)
      XCTAssertEqual(store.brush.color.b, 0.9, accuracy: 0.01)
      store.requestEyedropper(at: CGPoint(x: 5, y: 5), finishing: true)
      await store.eyedropperTask?.value
      XCTAssertNil(store.eyedropperGesture)
    }
  }

  @MainActor func testOptionDeleteAndCommandDeleteFillShortcutsWithPreserveTransparency() async throws {
    _ = NSApplication.shared
    var surface = try Surface(width: 12, height: 12, depth: .u8, fill: .clear)
    for y in 2..<6 {
      for x in 2..<6 {
        surface.setPixel(x: x, y: y, Pixel(0.1, 0.1, 0.1, 1))
      }
    }
    var doc = try CraftDocument(width: 12, height: 12)
    doc.layers[0].content = .raster(surface)
    let store = EditorStore(document: doc)
    defer { store.renderTask?.cancel() }
    store.brush.color = Pixel(1, 0, 0, 1)
    store.backgroundColor = Pixel(0, 0, 1, 1)
    let canvas = CraftCanvas(store: store)
    canvas.frame = NSRect(x: 0, y: 0, width: 120, height: 120)

    func deleteEvent(_ flags: NSEvent.ModifierFlags) throws -> NSEvent {
      try XCTUnwrap(NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 1,
        windowNumber: 0, context: nil, characters: "\u{7f}", charactersIgnoringModifiers: "\u{7f}",
        isARepeat: false, keyCode: 51))
    }

    // Shift+Option+Delete: Fill Foreground preserving transparency.
    canvas.keyDown(with: try deleteEvent([.option, .shift]))
    await store.geometryTask?.value
    if case .raster(let s1) = store.document.layers[0].content {
      XCTAssertEqual(s1.pixel(x: 3, y: 3).r, 1, accuracy: 0.01)
      XCTAssertEqual(s1.pixel(x: 3, y: 3).b, 0, accuracy: 0.01)
      XCTAssertEqual(s1.pixel(x: 0, y: 0).a, 0, accuracy: 0.01, "Transparent pixel must stay transparent")
    } else {
      XCTFail("Expected raster layer")
    }

    // Command+Delete: Fill Background across entire layer.
    canvas.keyDown(with: try deleteEvent([.command]))
    await store.geometryTask?.value
    if case .raster(let s2) = store.document.layers[0].content {
      XCTAssertEqual(s2.pixel(x: 0, y: 0).b, 1, accuracy: 0.01)
      XCTAssertEqual(s2.pixel(x: 0, y: 0).a, 1, accuracy: 0.01)
    } else {
      XCTFail("Expected raster layer")
    }
  }

  @MainActor func testNumberKeysSetLayerOpacityAndFillOpacityOnNonPaintingTools() throws {
    _ = NSApplication.shared
    let store = EditorStore(document: try CraftDocument(width: 24, height: 24))
    defer { store.renderTask?.cancel() }
    let canvas = CraftCanvas(store: store)
    store.tool = .move

    func digitKey(_ digit: Int, at time: TimeInterval, modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
      try XCTUnwrap(NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: time,
        windowNumber: 0, context: nil, characters: String(digit), charactersIgnoringModifiers: String(digit),
        isARepeat: false, keyCode: 0))
    }

    // Single digit 4 -> 40% layer opacity; quick 5 -> 45% layer opacity.
    canvas.keyDown(with: try digitKey(4, at: 1.0))
    XCTAssertEqual(try XCTUnwrap(store.activeLayer).opacity, 0.4, accuracy: 0.001)
    canvas.keyDown(with: try digitKey(5, at: 1.2))
    XCTAssertEqual(try XCTUnwrap(store.activeLayer).opacity, 0.45, accuracy: 0.001)

    // 0 -> 100%, quick 0 -> 0%.
    canvas.keyDown(with: try digitKey(0, at: 2.0))
    XCTAssertEqual(try XCTUnwrap(store.activeLayer).opacity, 1.0, accuracy: 0.001)
    canvas.keyDown(with: try digitKey(0, at: 2.2))
    XCTAssertEqual(try XCTUnwrap(store.activeLayer).opacity, 0.0, accuracy: 0.001)

    // Shift+3 -> 30% fill opacity; quick Shift+7 -> 37% fill opacity.
    canvas.keyDown(with: try digitKey(3, at: 3.0, modifiers: .shift))
    XCTAssertEqual(store.activeLayer?.style?.fillOpacity ?? 1, 0.3, accuracy: 0.001)
    canvas.keyDown(with: try digitKey(7, at: 3.2, modifiers: .shift))
    XCTAssertEqual(store.activeLayer?.style?.fillOpacity ?? 1, 0.37, accuracy: 0.001)

    // Shift+0 -> 100% fill opacity (normalizes default LayerStyle back to nil).
    canvas.keyDown(with: try digitKey(0, at: 4.0, modifiers: .shift))
    XCTAssertEqual(store.activeLayer?.style?.fillOpacity ?? 1, 1.0, accuracy: 0.001)
    XCTAssertNil(store.activeLayer?.style)
  }

  @MainActor func testCommandClickLayerContentThumbnailLoadsTransparencySelection() async throws {
    _ = NSApplication.shared
    var surface = try Surface(width: 16, height: 16, depth: .u8, fill: .clear)
    for y in 4..<10 {
      for x in 3..<9 {
        surface.setPixel(x: x, y: y, Pixel(1, 0.5, 0, 1))
      }
    }
    var doc = try CraftDocument(width: 16, height: 16)
    doc.layers[0].content = .raster(surface)
    let id = doc.layers[0].id
    let store = EditorStore(document: doc)
    defer { store.renderTask?.cancel() }

    store.useLayerContentThumbnail(id, modifiers: .command)
    await store.geometryTask?.value
    XCTAssertEqual(store.document.selection, IntRect(x: 3, y: 4, width: 6, height: 6))
    XCTAssertEqual(store.document.selectionCoverage(x: 5, y: 6), 1, accuracy: 0.01)
    XCTAssertEqual(store.document.selectionCoverage(x: 0, y: 0), 0, accuracy: 0.01)

    // Double-clicking a solid fill or adjustment layer opens Properties tab.
    store.addSolidColorLayer()
    let fillID = try XCTUnwrap(store.activeLayer?.id)
    store.propertiesTab = .adjustments
    store.useLayerContentThumbnail(fillID, modifiers: [], clickCount: 2)
    XCTAssertEqual(store.propertiesTab, .properties)
  }

  @MainActor func testOptionClickClippingBoundaryTogglesClippingMask() throws {
    var doc = try CraftDocument(width: 16, height: 16)
    let top = Layer(name: "Top", content: .raster(try Surface(width: 16, height: 16, depth: .u8, fill: .white)))
    doc.layers.append(top)
    doc.activeLayerID = top.id
    let baseID = doc.layers[0].id
    let store = EditorStore(document: doc)
    defer { store.renderTask?.cancel() }

    XCTAssertTrue(store.canToggleClippingBoundary(upperLayerID: top.id, lowerLayerID: baseID))
    XCTAssertFalse(try XCTUnwrap(store.document.layers.first { $0.id == top.id }).isClipped)
    XCTAssertTrue(store.toggleClippingBoundary(upperLayerID: top.id, lowerLayerID: baseID))
    XCTAssertTrue(try XCTUnwrap(store.document.layers.first { $0.id == top.id }).isClipped)
    XCTAssertTrue(store.toggleClippingBoundary(upperLayerID: top.id, lowerLayerID: baseID))
    XCTAssertFalse(try XCTUnwrap(store.document.layers.first { $0.id == top.id }).isClipped)
  }

  @MainActor func testInlineFillOpacityDraftPreviewCommitCancelAndPreservesEffects() async throws {
    var doc = try CraftDocument(width: 12, height: 8)
    let effect = LayerEffect(.dropShadow)
    doc.layers[0].style = LayerStyle(effects: [effect])
    let store = EditorStore(document: doc)
    defer { store.renderTask?.cancel() }

    store.beginLayerFillOpacity()
    let draft = try XCTUnwrap(store.layerFillOpacityDraft)
    store.previewLayerFillOpacity(40, draftID: draft.id)
    await store.renderTask?.value
    XCTAssertEqual(store.document, doc)
    XCTAssertEqual(store.previewDocument.layers[0].style?.fillOpacity, 0.4)
    XCTAssertEqual(store.previewDocument.layers[0].style?.effects.count, 1)

    // Cancel leaves document and history clean.
    store.finishLayerFillOpacity(draft.id, cancel: true)
    XCTAssertEqual(store.document, doc)
    XCTAssertTrue(store.session.undoStack.isEmpty)

    // Commit applies single undoable command and preserves existing effects.
    store.beginLayerFillOpacity()
    let draft2 = try XCTUnwrap(store.layerFillOpacityDraft)
    store.previewLayerFillOpacity(25, draftID: draft2.id)
    store.finishLayerFillOpacity(draft2.id)
    XCTAssertEqual(store.document.layers[0].style?.fillOpacity, 0.25)
    XCTAssertEqual(store.document.layers[0].style?.effects.count, 1)
    XCTAssertEqual(store.session.undoStack.count, 1)
    let undone = await store.undo()
    XCTAssertTrue(undone)
    XCTAssertEqual(store.document, doc)
  }

  @MainActor func testFreeTransformShiftDragConstrainsAllLayerTypesTo45DegreeAngles() throws {
    let doc = try CraftDocument(width: 100, height: 100)
    let draft = TransformDraft(layerID: doc.layers[0].id, bounds: IntRect(x: 20, y: 20, width: 40, height: 40))
    // Drag nearly horizontally (dx=40, dy=6) with Shift held -> snaps cleanly to horizontal (dy=0).
    let horizontal = draft.dragging(
      handle: -1, from: CGPoint(x: 40, y: 40), to: CGPoint(x: 80, y: 46), shift: true, option: false)
    XCTAssertEqual(horizontal.centerY, draft.centerY, accuracy: 1e-6)
    XCTAssertGreaterThan(horizontal.centerX, draft.centerX + 39)

    // Drag along diagonal (dx=30, dy=26) with Shift held -> snaps cleanly to 45° (|dx| == |dy|).
    let diagonal = draft.dragging(
      handle: -1, from: CGPoint(x: 40, y: 40), to: CGPoint(x: 70, y: 66), shift: true, option: false)
    XCTAssertEqual(diagonal.centerX - draft.centerX, diagonal.centerY - draft.centerY, accuracy: 1e-6)
  }

  @MainActor func testDragLayerToTrashAndPlusFooterTargets() throws {
    var doc = try CraftDocument(width: 16, height: 16)
    let top = Layer(name: "Top", content: .raster(try Surface(width: 16, height: 16, depth: .u8, fill: .white)))
    doc.layers.append(top)
    doc.activeLayerID = top.id
    let store = EditorStore(document: doc)
    defer { store.renderTask?.cancel() }

    XCTAssertEqual(store.document.layers.count, 2)
    XCTAssertTrue(store.duplicateDraggedLayer(top.id))
    XCTAssertEqual(store.document.layers.count, 3)
    let dupID = try XCTUnwrap(store.activeLayer?.id)
    XCTAssertNotEqual(dupID, top.id)

    XCTAssertTrue(store.deleteDraggedLayer(dupID))
    XCTAssertEqual(store.document.layers.count, 2)
    XCTAssertFalse(store.document.layers.contains(where: { $0.id == dupID }))
  }
}
