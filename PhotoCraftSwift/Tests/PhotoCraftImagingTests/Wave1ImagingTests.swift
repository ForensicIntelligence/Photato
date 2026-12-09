import Foundation
import XCTest
import PhotoCraftCore
@testable import PhotoCraftImaging

final class Wave1ImagingTests: XCTestCase {
  func testFlattenAllLayerEffectsAndCreateStyleLayersPreserveVisualOutputAndUndo() throws {
    var doc = try CraftDocument(width: 24, height: 24, depth: .u8)
    var sq = try Surface(width: 24, height: 24, fill: .clear)
    for y in 6..<16 { for x in 6..<16 { sq.setPixel(x: x, y: y, Pixel(1, 0, 0, 1)) } }
    var styled = Layer(name: "Card", content: .raster(sq))
    var drop = LayerEffect(.dropShadow)
    drop.size = 2; drop.distance = 3; drop.opacity = 0.8
    var stroke = LayerEffect(.stroke)
    stroke.size = 1; stroke.color = Pixel(0, 0, 1, 1)
    styled.style = LayerStyle(effects: [drop, stroke])
    doc.layers = [styled]; doc.activeLayerID = styled.id

    let beforeComposite = try Renderer.composite(doc)
    XCTAssertTrue(LayerEffectsFlatten.hasFlattenableEffects(in: doc))

    // 1. Flatten All Layer Effects bakes style into pixels and removes style
    var flatSess = EditorSession(document: doc)
    try flatSess.execute(try LayerEffectsFlatten.prepareFlattenAllEffects(flatSess.document))
    XCTAssertEqual(flatSess.undoStack.count, 1)
    XCTAssertNil(flatSess.document.layers[0].style)
    XCTAssertEqual(try Renderer.composite(flatSess.document), beforeComposite)
    try flatSess.undo()
    XCTAssertEqual(flatSess.document, doc)

    // 2. Layer > Layer Style > Create Layer separates effects into standalone layers
    var splitSess = EditorSession(document: doc)
    try splitSess.execute(try LayerEffectsFlatten.prepareCreateStyleLayers(splitSess.document, layerID: styled.id))
    XCTAssertEqual(splitSess.undoStack.count, 1)
    XCTAssertEqual(splitSess.document.layers.count, 3)
    XCTAssertEqual(splitSess.document.layers.map(\.name), ["Card's Drop Shadow", "Card", "Card's Stroke"])
    XCTAssertNil(splitSess.document.layers[1].style)
    try splitSess.undo()
    XCTAssertEqual(splitSess.document, doc)
  }
}
