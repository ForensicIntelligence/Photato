import Foundation
import XCTest
@testable import PhotoCraftCore

final class Wave1CoreTests: XCTestCase {
  func testRemoveBlackAndWhiteMatteDefringeAndColorDecontaminatePreserveAlphaAndUndo() throws {
    // 4x4 image: left half solid red (1,0,0,1), col 2 semi-transparent red matted over black (0.5,0,0,0.5)
    var s = try Surface(width: 4, height: 4, fill: .clear)
    for y in 0..<4 {
      s.setPixel(x: 0, y: y, Pixel(1, 0, 0, 1))
      s.setPixel(x: 1, y: y, Pixel(1, 0, 0, 1))
      s.setPixel(x: 2, y: y, Pixel(0.5, 0, 0, 0.5))
    }
    var doc = try CraftDocument(width: 4, height: 4, depth: .u8)
    let layer = Layer(name: "Cutout", content: .raster(s))
    doc.layers = [layer]; doc.activeLayerID = layer.id

    // Remove Black Matte: (0.5, 0, 0, 0.5) -> (1.0, 0, 0, 0.5)
    var sess = EditorSession(document: doc)
    try sess.execute(try LayerMatting.prepareRemoveMatte(sess.document, layerID: layer.id, white: false))
    if case .raster(let out) = sess.document.layers[0].content {
      let p = out.pixel(x: 2, y: 1)
      XCTAssertEqual(p.r, 1.0, accuracy: 0.02)
      XCTAssertEqual(p.a, 0.5, accuracy: 0.02)
    } else { XCTFail() }
    try sess.undo()
    XCTAssertEqual(sess.document, doc)

    // Remove White Matte: pixel matted over white (0.5, 0.5, 0.5, 0.5) -> (0, 0, 0, 0.5)
    var ws = try Surface(width: 4, height: 4, fill: .clear)
    ws.setPixel(x: 1, y: 1, Pixel(0.5, 0.5, 0.5, 0.5))
    var wdoc = try CraftDocument(width: 4, height: 4, depth: .u8)
    let wlayer = Layer(name: "WhiteMatted", content: .raster(ws))
    wdoc.layers = [wlayer]; wdoc.activeLayerID = wlayer.id
    var wsess = EditorSession(document: wdoc)
    try wsess.execute(try LayerMatting.prepareRemoveMatte(wsess.document, layerID: wlayer.id, white: true))
    if case .raster(let out) = wsess.document.layers[0].content {
      let p = out.pixel(x: 1, y: 1)
      XCTAssertEqual(p.r, 0.0, accuracy: 0.02)
      XCTAssertEqual(p.a, 0.5, accuracy: 0.02)
    } else { XCTFail() }

    // Defringe pulls interior red (1,0,0) into green-fringed semi-transparent edge at x=2
    var ds = try Surface(width: 4, height: 4, fill: .clear)
    for y in 0..<4 {
      ds.setPixel(x: 1, y: y, Pixel(1, 0, 0, 1))
      ds.setPixel(x: 2, y: y, Pixel(0, 1, 0, 0.4))
    }
    var ddoc = try CraftDocument(width: 4, height: 4, depth: .u8)
    let dlayer = Layer(name: "Fringed", content: .raster(ds))
    ddoc.layers = [dlayer]; ddoc.activeLayerID = dlayer.id
    var dsess = EditorSession(document: ddoc)
    try dsess.execute(try LayerMatting.prepareDefringe(dsess.document, layerID: dlayer.id, width: 2))
    if case .raster(let out) = dsess.document.layers[0].content {
      let p = out.pixel(x: 2, y: 2)
      XCTAssertGreaterThan(p.r, 0.9)
      XCTAssertLessThan(p.g, 0.1)
      XCTAssertEqual(p.a, 0.4, accuracy: 0.02)
    } else { XCTFail() }

    // Color Decontaminate at 100% shifts fringe toward interior red while preserving alpha
    var csess = EditorSession(document: ddoc)
    try csess.execute(try LayerMatting.prepareColorDecontaminate(csess.document, layerID: dlayer.id, amount: 1.0))
    if case .raster(let out) = csess.document.layers[0].content {
      let p = out.pixel(x: 2, y: 2)
      XCTAssertGreaterThan(p.r, 0.5)
      XCTAssertEqual(p.a, 0.4, accuracy: 0.02)
    } else { XCTFail() }
  }

  func testFadeTrapAndDestructiveBrightnessContrast() throws {
    var beforeDoc = try CraftDocument(width: 4, height: 4, depth: .u8)
    let base = Layer(name: "Base", content: .raster(try Surface(width: 4, height: 4, fill: Pixel(0.2, 0.2, 0.2, 1))))
    beforeDoc.layers = [base]; beforeDoc.activeLayerID = base.id

    var afterDoc = beforeDoc
    afterDoc.layers[0].content = .raster(try Surface(width: 4, height: 4, fill: Pixel(0.8, 0.8, 0.8, 1)))

    // Fade 50% Normal -> midpoint ~0.5
    var fadeSession = EditorSession(document: afterDoc)
    try fadeSession.execute(try LayerMatting.prepareFade(previous: beforeDoc, current: afterDoc, opacity: 0.5, mode: .normal))
    if case .raster(let out) = fadeSession.document.layers[0].content {
      XCTAssertEqual(out.pixel(x: 1, y: 1).r, 0.5, accuracy: 0.02)
    } else { XCTFail() }

    // Trap on high-contrast boundary spreads lighter red into adjacent black pixel
    var trapSurf = try Surface(width: 4, height: 4, fill: Pixel(0, 0, 0, 1))
    for y in 0..<4 { trapSurf.setPixel(x: 0, y: y, Pixel(1, 0, 0, 1)) }
    var trapDoc = try CraftDocument(width: 4, height: 4, depth: .u8)
    let tLayer = Layer(name: "Flat", content: .raster(trapSurf))
    trapDoc.layers = [tLayer]; trapDoc.activeLayerID = tLayer.id
    var trapSess = EditorSession(document: trapDoc)
    try trapSess.execute(try LayerMatting.prepareTrap(trapSess.document, width: 1))
    if case .raster(let out) = trapSess.document.layers[0].content {
      XCTAssertGreaterThan(out.pixel(x: 1, y: 1).r, 0.4)
      XCTAssertEqual(out.pixel(x: 3, y: 1).r, 0, accuracy: 0.01)
    } else { XCTFail() }

    // Destructive Brightness/Contrast respecting selection
    var bcDoc = beforeDoc
    bcDoc.selection = IntRect(x: 0, y: 0, width: 2, height: 2)
    var bcSess = EditorSession(document: bcDoc)
    try bcSess.execute(try LayerMatting.prepareBrightnessContrast(bcSess.document, layerID: base.id, brightness: 0.3, contrast: 1.0))
    if case .raster(let out) = bcSess.document.layers[0].content {
      XCTAssertEqual(out.pixel(x: 0, y: 0).r, 0.5, accuracy: 0.02)
      XCTAssertEqual(out.pixel(x: 3, y: 3).r, 0.2, accuracy: 0.02)
    } else { XCTFail() }
  }

  func testCombineShapesAllOperationsAndConvertSelectionToShape() throws {
    var doc = try CraftDocument(width: 40, height: 40, depth: .u8)
    var s1 = Layer(name: "Rect1", content: .shape(ShapeContent(kind: .rectangle, width: 16, height: 16, color: Pixel(1, 0, 0))))
    s1.x = 2; s1.y = 2
    var s2 = Layer(name: "Rect2", content: .shape(ShapeContent(kind: .rectangle, width: 16, height: 16, color: Pixel(0, 0, 1))))
    s2.x = 10; s2.y = 10
    doc.layers = [s1, s2]; doc.activeLayerID = s2.id

    for op in ShapeCombine.Operation.allCases {
      var sess = EditorSession(document: doc)
      try sess.execute(try ShapeCombine.prepare(sess.document, layerIDs: [s1.id, s2.id], operation: op))
      XCTAssertEqual(sess.document.layers.count, 1, op.rawValue)
      let def = try XCTUnwrap(sess.document.layers[0].shape?.definition, op.rawValue)
      if op == .mergeComponents {
        XCTAssertEqual(def.components.count, 1)
      } else {
        XCTAssertEqual(def.components.count, 2)
        XCTAssertEqual(def.components[1].operation, op.pathOperation)
      }
      try sess.undo()
      XCTAssertEqual(sess.document, doc)
    }

    // Select > Convert to Shape
    var selDoc = try CraftDocument(width: 24, height: 24, depth: .u8)
    selDoc.selection = IntRect(x: 4, y: 6, width: 12, height: 10)
    var selSess = EditorSession(document: selDoc)
    try selSess.execute(try ShapeCombine.prepareConvertSelectionToShape(selSess.document, color: Pixel(0, 1, 0)))
    XCTAssertNil(selSess.document.selection)
    XCTAssertNotNil(selSess.document.layers.last?.shape?.definition)
    try selSess.undo()
    XCTAssertEqual(selSess.document, selDoc)
  }
}
