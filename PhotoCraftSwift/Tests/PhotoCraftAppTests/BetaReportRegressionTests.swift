import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import UniformTypeIdentifiers
import XCTest
@testable import PhotoCraft

final class BetaReportRegressionTests: XCTestCase {

  /// Fix #2: Opaque flat RGB images open with a locked Photoshop `Background` layer;
  /// transparent PNGs remain unlocked regular layers.
  func testOpaqueRasterOpensAsBackgroundWhileTransparentStaysRegularLayer() throws {
    let tmpDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("photato-bg-test-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    // 1. Opaque JPEG
    var opaqueDoc = try CraftDocument(width: 16, height: 12)
    let opaqueLayer = Layer(name: "Base", content: .raster(try Surface(width: 16, height: 12, fill: Pixel(0.2, 0.5, 0.8, 1.0))))
    opaqueDoc.layers = [opaqueLayer]
    opaqueDoc.activeLayerID = opaqueLayer.id
    let jpgURL = tmpDir.appendingPathComponent("opaque.jpg")
    try RasterIO.write(opaqueDoc, to: jpgURL, type: .jpeg)
    let jpgDoc = try RasterIO.read(jpgURL)
    XCTAssertEqual(jpgDoc.layers.count, 1)
    XCTAssertEqual(jpgDoc.layers[0].name, "Background")
    XCTAssertTrue(jpgDoc.layers[0].isBackground)

    // 2. Transparent PNG (alpha channel present)
    var transDoc = try CraftDocument(width: 16, height: 12)
    let transLayer = Layer(name: "Alpha", content: .raster(try Surface(width: 16, height: 12, fill: Pixel(0.9, 0.2, 0.1, 0.5))))
    transDoc.layers = [transLayer]
    transDoc.activeLayerID = transLayer.id
    let pngURL = tmpDir.appendingPathComponent("transparent.png")
    try RasterIO.write(transDoc, to: pngURL, type: .png)
    let pngDoc = try RasterIO.read(pngURL)
    XCTAssertEqual(pngDoc.layers.count, 1)
    XCTAssertFalse(pngDoc.layers[0].isBackground)
  }

  /// Fix #3: 3-plane DirectLayerMovePreview supports bottom, middle, top, AND multi-layer moves.
  func testDirectLayerMovePreviewSupportsLowerMiddleTopAndMultiLayerMoves() throws {
    var doc = try CraftDocument(width: 32, height: 32)
    var bgLocked = Layer(name: "Background", content: .raster(try Surface(width: 32, height: 32, fill: .white)))
    bgLocked.background = true
    let l1 = Layer(name: "Lower", content: .raster(try Surface(width: 10, height: 10, fill: Pixel(1, 0, 0, 1))))
    let l2 = Layer(name: "Middle", content: .raster(try Surface(width: 10, height: 10, fill: Pixel(0, 1, 0, 1))))
    let l3 = Layer(name: "Top", content: .raster(try Surface(width: 10, height: 10, fill: Pixel(0, 0, 1, 1))))
    doc.layers = [bgLocked, l1, l2, l3]
    doc.activeLayerID = l1.id

    // Lower layer (has layers above it -> `above` MUST be non-nil!)
    let lowerPreview = try XCTUnwrap(DirectLayerMovePreview.prepare(doc, layerIDs: [l1.id]))
    XCTAssertNotNil(lowerPreview.above)

    // Middle layer (has layers above and below)
    let midPreview = try XCTUnwrap(DirectLayerMovePreview.prepare(doc, layerIDs: [l2.id]))
    XCTAssertNotNil(midPreview.above)

    // Top layer (nothing above)
    let topPreview = try XCTUnwrap(DirectLayerMovePreview.prepare(doc, layerIDs: [l3.id]))
    XCTAssertNil(topPreview.above)

    // Contiguous multi-layer selection (l1 + l2 together, below l3)
    let multiPreview = try XCTUnwrap(DirectLayerMovePreview.prepare(doc, layerIDs: [l1.id, l2.id]))
    XCTAssertNotNil(multiPreview.above)
  }

  /// Fix #4 & #6: Multi-layer selection is preserved by Move tool auto-select, and Canvas alignment centers in canvas.
  @MainActor func testMoveAutoSelectPreservesMultiSelectionAndCanvasAlignmentCenters() async throws {
    var doc = try CraftDocument(width: 100, height: 100)
    var a = Layer(name: "A", content: .raster(try Surface(width: 20, height: 20, fill: Pixel(1, 0, 0, 1))))
    a.x = 10; a.y = 10
    var b = Layer(name: "B", content: .raster(try Surface(width: 20, height: 20, fill: Pixel(0, 1, 0, 1))))
    b.x = 20; b.y = 40
    doc.layers = [a, b]
    doc.activeLayerID = b.id

    let store = EditorStore(document: doc)
    defer { store.renderTask?.cancel() }
    store.tool = .move
    store.selectedLayerIDs = [a.id, b.id]

    // Clicking on layer A while [A, B] are both selected must NOT collapse selectedLayerIDs!
    store.autoSelectLayer(at: CGPoint(x: 15, y: 15))
    XCTAssertEqual(store.selectedLayerIDs, [a.id, b.id])

    // Switching layoutTarget to .canvas and aligning horizontal centers puts layers in center of 100x100 canvas.
    store.layoutTarget = .canvas
    store.arrangeLayers(.align(.horizontalCenter))
    await store.geometryTask?.value
    let updatedA = try XCTUnwrap(store.document.layers.first { $0.id == a.id })
    let updatedB = try XCTUnwrap(store.document.layers.first { $0.id == b.id })
    XCTAssertEqual(updatedA.x, 40)
    XCTAssertEqual(updatedB.x, 40)
  }

  /// Fix #5: Live arrow-key nudging moves smoothly without blocking on geometryBusy, and commits cleanly on flush.
  @MainActor func testLiveArrowKeyNudgeAccumulatesAndCommitsOnFlush() async throws {
    var doc = try CraftDocument(width: 64, height: 64)
    var layer = Layer(name: "Box", content: .raster(try Surface(width: 12, height: 12, fill: .white)))
    layer.x = 10; layer.y = 10
    doc.layers = [layer]
    doc.activeLayerID = layer.id

    let store = EditorStore(document: doc)
    defer { store.renderTask?.cancel() }
    store.tool = .move

    XCTAssertTrue(store.nudgeWholeLayersLive(keyCode: 124, modifiers: []))
    XCTAssertTrue(store.nudgeWholeLayersLive(keyCode: 124, modifiers: .shift))
    XCTAssertEqual(store.transformDraft?.moveOffsetX, 11)
    XCTAssertEqual(store.transformDraft?.moveOffsetY, 0)
    XCTAssertFalse(store.geometryBusy)

    store.flushLiveLayerNudge()
    for _ in 0..<40 where store.selectionTransform != nil {
      try await Task.sleep(for: .milliseconds(15))
    }
    XCTAssertEqual(store.document.layers[0].x, 21)
    XCTAssertEqual(store.document.layers[0].y, 10)
  }

  /// Fix #7: Layer drag-reorder resolves above, below, into-group, and protects Background at index 0.
  func testLayerReorderDropTargetResolvesAboveBelowIntoGroupAndBackground() throws {
    var doc = try CraftDocument(width: 32, height: 32)
    var bg = Layer(name: "Background", content: .raster(try Surface(width: 32, height: 32, fill: .white)))
    bg.background = true
    let a = Layer(name: "A", content: .raster(try Surface(width: 8, height: 8, fill: .white)))
    let b = Layer(name: "B", content: .raster(try Surface(width: 8, height: 8, fill: .white)))
    let grp = Layer(name: "Group 1", content: .group(.init()))
    doc.layers = [bg, a, b, grp]
    doc.activeLayerID = a.id

    // Non-group split: top half -> above, bottom half -> below; Background -> always above!
    XCTAssertEqual(LayerReorderDropTarget.position(forY: 5, rowHeight: 30, target: b), .above)
    XCTAssertEqual(LayerReorderDropTarget.position(forY: 25, rowHeight: 30, target: b), .below)
    XCTAssertEqual(LayerReorderDropTarget.position(forY: 25, rowHeight: 30, target: bg), .above)

    // Group split: top -> above, middle -> intoGroup, bottom -> below
    XCTAssertEqual(LayerReorderDropTarget.position(forY: 3, rowHeight: 30, target: grp), .above)
    XCTAssertEqual(LayerReorderDropTarget.position(forY: 15, rowHeight: 30, target: grp), .intoGroup)
    XCTAssertEqual(LayerReorderDropTarget.position(forY: 27, rowHeight: 30, target: grp), .below)

    // Drop B below A -> B ends up immediately below A (index 1, above Background at 0)
    let belowA = try XCTUnwrap(LayerReorderDropTarget.resolve(source: b.id, target: a, position: .below, in: doc))
    var d1 = doc
    try Command.relocate(b.id, belowA.parent, belowA.index).apply(to: &d1)
    XCTAssertEqual(d1.layers.map(\.id), [bg.id, b.id, a.id, grp.id])

    // Drop A above B -> A ends up immediately above B
    let aboveB = try XCTUnwrap(LayerReorderDropTarget.resolve(source: a.id, target: b, position: .above, in: doc))
    var d2 = doc
    try Command.relocate(a.id, aboveB.parent, aboveB.index).apply(to: &d2)
    XCTAssertEqual(d2.layers.map(\.id), [bg.id, b.id, a.id, grp.id])

    // Cannot drop below Background
    XCTAssertNil(LayerReorderDropTarget.resolve(source: b.id, target: bg, position: .below, in: doc))

    // Drop A into Group 1
    let intoGrp = try XCTUnwrap(LayerReorderDropTarget.resolve(source: a.id, target: grp, position: .intoGroup, in: doc))
    var d3 = doc
    try Command.relocate(a.id, intoGrp.parent, intoGrp.index).apply(to: &d3)
    XCTAssertEqual(d3.layers.first { $0.id == a.id }?.parentID, grp.id)
  }
}
