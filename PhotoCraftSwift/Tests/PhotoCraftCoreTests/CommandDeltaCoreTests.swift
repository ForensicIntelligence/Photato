import Foundation
import XCTest
@testable import PhotoCraftCore

final class CommandDeltaCoreTests: XCTestCase {
  func testHiddenLayerDeletionRemovesHiddenLayersAndHiddenGroupDescendantsAndPreservesSurvivorAndLocks() throws {
    var doc = try CraftDocument(width: 16, height: 16, depth: .u8)
    let visible = Layer(name: "Visible", content: .raster(try Surface(width: 16, height: 16, fill: Pixel(1, 0, 0))))
    var hiddenLeaf = Layer(name: "Hidden Leaf", content: .raster(try Surface(width: 16, height: 16, fill: Pixel(0, 1, 0))))
    hiddenLeaf.visible = false
    var lockedHidden = Layer(name: "Locked Hidden", content: .raster(try Surface(width: 16, height: 16, fill: Pixel(0, 0, 1))))
    lockedHidden.visible = false
    lockedHidden.locked = true
    var hiddenGroup = Layer(name: "Hidden Group", content: .group(.init()))
    hiddenGroup.visible = false
    var childInHiddenGroup = Layer(name: "Child In Hidden Group", content: .raster(try Surface(width: 16, height: 16, fill: .white)))
    childInHiddenGroup.parentID = hiddenGroup.id

    doc.layers = [visible, hiddenLeaf, lockedHidden, childInHiddenGroup, hiddenGroup]
    doc.activeLayerID = visible.id

    var session = EditorSession(document: doc)
    try session.execute(try HiddenLayerDeletion.prepare(session.document))
    XCTAssertEqual(session.undoStack.count, 1)
    let remainingNames = session.document.layers.map(\.name)
    XCTAssertEqual(remainingNames, ["Visible", "Locked Hidden"])
    XCTAssertEqual(session.document.activeLayerID, visible.id)

    try session.undo()
    XCTAssertEqual(session.document, doc)

    // When all layers are hidden, at least one layer must survive.
    var allHidden = try CraftDocument(width: 8, height: 8, depth: .u8)
    var a = Layer(name: "A", content: .raster(try Surface(width: 8, height: 8)))
    var b = Layer(name: "B", content: .raster(try Surface(width: 8, height: 8)))
    a.visible = false; b.visible = false
    allHidden.layers = [a, b]; allHidden.activeLayerID = b.id
    var s2 = EditorSession(document: allHidden)
    try s2.execute(try HiddenLayerDeletion.prepare(s2.document))
    XCTAssertEqual(s2.document.layers.map(\.name), ["A"])
  }

  func testHideShowAllLayerEffectsAndScaleEffectsValidateAndClampAndUndoAtomically() throws {
    var doc = try CraftDocument(width: 32, height: 32, depth: .u8)
    var drop = LayerEffect(.dropShadow)
    drop.size = 10
    drop.distance = 6
    var bevel = LayerEffect(.bevelEmboss)
    bevel.size = 8
    bevel.soften = 4

    var styledA = Layer(name: "Styled A", content: .raster(try Surface(width: 32, height: 32, fill: .white)))
    styledA.style = LayerStyle(effects: [drop, bevel])

    var styledB = Layer(name: "Styled B", content: .raster(try Surface(width: 32, height: 32, fill: Pixel(0.5, 0.5, 0.5))))
    styledB.style = LayerStyle(effects: [LayerEffect(.stroke)])

    var lockedStyled = Layer(name: "Locked", content: .raster(try Surface(width: 32, height: 32, fill: .black)))
    lockedStyled.style = LayerStyle(effects: [LayerEffect(.outerGlow)])
    lockedStyled.locked = true

    doc.layers = [styledA, styledB, lockedStyled]
    doc.activeLayerID = styledA.id

    XCTAssertTrue(LayerStyleBatch.hasAnyStyledLayers(in: doc))
    XCTAssertFalse(LayerStyleBatch.areAllEffectsHidden(in: doc))
    XCTAssertEqual(LayerStyleBatch.toggleAllEffectsTitle(in: doc), "Hide All Effects")

    var session = EditorSession(document: doc)
    try session.execute(try LayerStyleBatch.prepareToggleAllEffects(session.document))
    XCTAssertTrue(LayerStyleBatch.areAllEffectsHidden(in: session.document))
    XCTAssertEqual(LayerStyleBatch.toggleAllEffectsTitle(in: session.document), "Show All Effects")
    XCTAssertEqual(session.document.layers[0].style?.enabled, false)
    XCTAssertEqual(session.document.layers[1].style?.enabled, false)
    XCTAssertEqual(session.document.layers[2].style?.enabled, true, "Locked layer must remain untouched")

    // Toggle back to Show All Effects.
    try session.execute(try LayerStyleBatch.prepareToggleAllEffects(session.document))
    XCTAssertFalse(LayerStyleBatch.areAllEffectsHidden(in: session.document))
    XCTAssertEqual(session.document.layers[0].style?.enabled, true)
    XCTAssertEqual(session.document.layers[1].style?.enabled, true)

    // Scale Effects by 200% on Styled A.
    try session.execute(try LayerStyleBatch.prepareScaleEffects(session.document, layerID: styledA.id, percent: 200))
    let scaledStyle = try XCTUnwrap(session.document.layers[0].style)
    XCTAssertEqual(scaledStyle.effects[0].size, 20, accuracy: 1e-9)
    XCTAssertEqual(scaledStyle.effects[0].distance, 12, accuracy: 1e-9)
    XCTAssertEqual(scaledStyle.effects[1].size, 16, accuracy: 1e-9)
    XCTAssertEqual(scaledStyle.effects[1].soften, 8, accuracy: 1e-9)

    // Scale Effects clamping at 1000% respects LayerEffect validation bounds (size <= 250, soften <= 16).
    try session.execute(try LayerStyleBatch.prepareScaleEffects(session.document, layerID: styledA.id, percent: 1000))
    let clamped = try XCTUnwrap(session.document.layers[0].style)
    XCTAssertEqual(clamped.effects[0].size, 200, accuracy: 1e-9)
    XCTAssertEqual(clamped.effects[1].soften, 16, accuracy: 1e-9)

    // Out-of-range percentages must reject cleanly.
    XCTAssertThrowsError(try LayerStyleBatch.prepareScaleEffects(session.document, layerID: styledA.id, percent: 0))
    XCTAssertThrowsError(try LayerStyleBatch.prepareScaleEffects(session.document, layerID: styledA.id, percent: 1001))

    // Undo all 4 steps cleanly back to original doc.
    for _ in 0..<4 { try session.undo() }
    XCTAssertEqual(session.document, doc)
  }

  func testFlattenAllMasksAppliesUnlockedRasterMasksAndSkipsLockedOnes() throws {
    var doc = try CraftDocument(width: 8, height: 8, depth: .u8)
    var masked = Layer(name: "Masked", content: .raster(try Surface(width: 8, height: 8, fill: Pixel(1, 0, 0, 1))))
    var maskSurface = try Surface(width: 8, height: 8, fill: .black)
    for y in 0..<4 { for x in 0..<4 { maskSurface.setPixel(x: x, y: y, .white) } }
    masked.mask = maskSurface

    var lockedMasked = Layer(name: "Locked Masked", content: .raster(try Surface(width: 8, height: 8, fill: Pixel(0, 1, 0, 1))))
    lockedMasked.mask = try Surface(width: 8, height: 8, fill: .white)
    lockedMasked.locked = true

    doc.layers = [masked, lockedMasked]
    doc.activeLayerID = masked.id
    XCTAssertTrue(LayerStyleBatch.hasFlattenableMasks(in: doc))

    var session = EditorSession(document: doc)
    try session.execute(try LayerStyleBatch.prepareFlattenAllMasks(session.document))
    XCTAssertEqual(session.undoStack.count, 1)
    XCTAssertNil(session.document.layers[0].mask)
    XCTAssertNotNil(session.document.layers[1].mask, "Locked layer mask must remain untouched")
    if case .raster(let baked) = session.document.layers[0].content {
      XCTAssertEqual(baked.width, 4)
      XCTAssertEqual(baked.height, 4)
      XCTAssertEqual(baked.pixel(x: 0, y: 0).a, 1, accuracy: 1e-4)
    } else {
      XCTFail("Expected raster content after Flatten All Masks")
    }
    try session.undo()
    XCTAssertEqual(session.document, doc)
  }

  func testSelectionGrowIsContiguousAndSimilarIsGlobalAcrossTolerance() throws {
    // 10x4 image:
    // cols 0..2: red (200, 20, 20)
    // cols 3..4: near-red (210, 25, 20)  -- within tolerance 16
    // col 5:     blue barrier (20, 20, 220)
    // cols 6..9: red (200, 20, 20)       -- disconnected from left!
    var surface = try Surface(width: 10, height: 4, fill: Pixel(20.0 / 255, 20.0 / 255, 220.0 / 255, 1))
    let red = Pixel(200.0 / 255, 20.0 / 255, 20.0 / 255, 1)
    let nearRed = Pixel(210.0 / 255, 25.0 / 255, 20.0 / 255, 1)
    for y in 0..<4 {
      for x in 0...2 { surface.setPixel(x: x, y: y, red) }
      for x in 3...4 { surface.setPixel(x: x, y: y, nearRed) }
      for x in 6...9 { surface.setPixel(x: x, y: y, red) }
    }
    var doc = try CraftDocument(width: 10, height: 4, depth: .u8)
    doc.layers = [Layer(name: "Art", content: .raster(surface))]
    doc.activeLayerID = doc.layers[0].id
    // Initial selection: single pixel at (0, 1).
    doc.selection = IntRect(x: 0, y: 1, width: 1, height: 1)

    let sample = CloneSample(surface: surface, transform: .identity, outside: .clear)
    var opts = ColorMatchOptions()
    opts.tolerance = 16
    opts.antiAlias = false

    // Grow: expands contiguously across cols 0..4, stops at blue barrier (col 5), does NOT select cols 6..9.
    var growSession = EditorSession(document: doc)
    try growSession.execute(try SelectionColorExpand.prepare(growSession.document, source: sample, mode: .grow, options: opts))
    let growMask = try XCTUnwrap(try growSession.document.coverageSelection())
    XCTAssertEqual(growMask.coverage(x: 4, y: 2), 1, accuracy: 1e-4)
    XCTAssertEqual(growMask.coverage(x: 5, y: 2), 0, accuracy: 1e-4)
    XCTAssertEqual(growMask.coverage(x: 7, y: 2), 0, accuracy: 1e-4)
    try growSession.undo()
    XCTAssertEqual(growSession.document, doc)

    // Similar: expands globally across cols 0..4 AND disconnected cols 6..9, skipping blue barrier col 5.
    var simSession = EditorSession(document: doc)
    try simSession.execute(try SelectionColorExpand.prepare(simSession.document, source: sample, mode: .similar, options: opts))
    let simMask = try XCTUnwrap(try simSession.document.coverageSelection())
    XCTAssertEqual(simMask.coverage(x: 4, y: 2), 1, accuracy: 1e-4)
    XCTAssertEqual(simMask.coverage(x: 5, y: 2), 0, accuracy: 1e-4)
    XCTAssertEqual(simMask.coverage(x: 7, y: 2), 1, accuracy: 1e-4)
    XCTAssertEqual(simMask.coverage(x: 9, y: 3), 1, accuracy: 1e-4)
    try simSession.undo()
    XCTAssertEqual(simSession.document, doc)
  }

  func testEditorSessionPurgeUndoAndPurgeHistoriesLeaveDocumentIntact() throws {
    let initial = try CraftDocument(width: 8, height: 8, depth: .u8)
    var session = EditorSession(document: initial)
    try session.execute(.addLayer(Layer(name: "One", content: .fill(.white))))
    try session.execute(.addLayer(Layer(name: "Two", content: .fill(.black))))
    try session.undo()
    XCTAssertEqual(session.undoStack.count, 1)
    XCTAssertEqual(session.redoStack.count, 1)
    let snapshot = session.document

    XCTAssertTrue(session.purgeUndo())
    XCTAssertEqual(session.undoStack.count, 0)
    XCTAssertEqual(session.redoStack.count, 1)
    XCTAssertEqual(session.document, snapshot)

    XCTAssertTrue(session.purgeHistories())
    XCTAssertEqual(session.undoStack.count, 0)
    XCTAssertEqual(session.redoStack.count, 0)
    XCTAssertEqual(session.document, snapshot)
    XCTAssertFalse(session.purgeHistories())
  }
}
