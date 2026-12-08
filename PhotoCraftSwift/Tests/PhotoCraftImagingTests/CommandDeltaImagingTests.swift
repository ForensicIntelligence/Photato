import Foundation
import XCTest
import PhotoCraftCore
@testable import PhotoCraftImaging

final class CommandDeltaImagingTests: XCTestCase {
  func testRasterizeAllLayersConvertsFillsShapesTextAndSmartObjectsInOneUndo() throws {
    var doc = try CraftDocument(width: 24, height: 24, depth: .u8)
    let fillLayer = Layer(name: "Color Fill", content: .fill(Pixel(0.2, 0.4, 0.8)))
    var shapeLayer = Layer(name: "Box", content: .shape(ShapeContent(
      kind: .rectangle, width: 10, height: 10, color: Pixel(1, 0, 0))))
    shapeLayer.x = 2; shapeLayer.y = 2
    let textLayer = Layer(name: "Label", content: .text(TextContent(text: "Hi", size: 12, color: .white)))
    let adjLayer = Layer(name: "Invert", content: .adjustment(.invert))
    var lockedFill = Layer(name: "Locked Fill", content: .fill(.black))
    lockedFill.locked = true

    doc.layers = [fillLayer, shapeLayer, textLayer, adjLayer, lockedFill]
    doc.activeLayerID = fillLayer.id
    XCTAssertTrue(LayerRasterizeAll.hasRasterizableLayers(in: doc))

    let beforeComposite = try Renderer.composite(doc)
    var session = EditorSession(document: doc)
    try session.execute(try LayerRasterizeAll.prepare(session.document))
    XCTAssertEqual(session.undoStack.count, 1)

    for idx in 0..<3 {
      if case .raster = session.document.layers[idx].content {
        // expected
      } else {
        XCTFail("Expected layer \(session.document.layers[idx].name) to be rasterized")
      }
    }
    if case .adjustment = session.document.layers[3].content {
      // adjustment layers stay editable
    } else {
      XCTFail("Adjustment layer must not be rasterized")
    }
    if case .fill = session.document.layers[4].content {
      // locked fill layer stays untouched
    } else {
      XCTFail("Locked layer must not be rasterized")
    }
    XCTAssertFalse(LayerRasterizeAll.hasRasterizableLayers(in: session.document))
    let afterComposite = try Renderer.composite(session.document)
    XCTAssertEqual(afterComposite, beforeComposite)

    try session.undo()
    XCTAssertEqual(session.document, doc)
  }

  func testSelectionColorExpandRequestMatchesRGB8RGB16AndRGB32WithSampleAllLayers() throws {
    for depth in [PixelDepth.u8, .u16, .f32] {
      var doc = try CraftDocument(width: 8, height: 4, depth: depth)
      var bg = try Surface(width: 8, height: 4, depth: depth, fill: Pixel(0, 0, 1, 1))
      for y in 0..<4 {
        for x in 0..<3 { bg.setPixel(x: x, y: y, Pixel(1, 0, 0, 1)) }
        for x in 5..<8 { bg.setPixel(x: x, y: y, Pixel(1, 0, 0, 1)) }
      }
      let baseLayer = Layer(name: "Base", content: .raster(bg))
      let topLayer = Layer(name: "Top Empty", content: .raster(try Surface(width: 8, height: 4, depth: depth)))
      doc.layers = [baseLayer, topLayer]
      doc.activeLayerID = topLayer.id
      doc.selection = IntRect(x: 0, y: 0, width: 1, height: 1)

      var opts = ColorMatchOptions()
      opts.tolerance = 8
      opts.antiAlias = false
      let request = SelectionColorExpandRequest(
        layerID: topLayer.id, mode: .similar, options: opts, sampleAllLayers: true)
      var session = EditorSession(document: doc)
      try session.execute(try request.command(in: session.document))
      let mask = try XCTUnwrap(try session.document.coverageSelection())
      XCTAssertEqual(mask.coverage(x: 2, y: 2), 1, accuracy: 1e-4, "\(depth)")
      XCTAssertEqual(mask.coverage(x: 3, y: 2), 0, accuracy: 1e-4, "\(depth)")
      XCTAssertEqual(mask.coverage(x: 6, y: 2), 1, accuracy: 1e-4, "\(depth)")
    }
  }
}
