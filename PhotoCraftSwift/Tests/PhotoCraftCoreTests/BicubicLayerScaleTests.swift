import Foundation
import XCTest
@testable import PhotoCraftCore

final class BicubicLayerScaleTests: XCTestCase {
  private func raster(_ name: String, width: Int, height: Int) throws -> Surface {
    let bytes = try samples(name)
    XCTAssertEqual(bytes.count, width * height * 4)
    let result = try Surface(width: width, height: height)
    return try bytes.withUnsafeBytes { raw in
      let cells = raw.bindMemory(to: SIMD4<UInt8>.self)
      return try result.compositingPixels(in: .init(x: 0, y: 0, width: width, height: height)) { x, y, _ in
        let p = cells[y * width + x]
        return Pixel(Float(p.x) / 255, Float(p.y) / 255, Float(p.z) / 255, Float(p.w) / 255)
      }
    }
  }

  private func samples(_ name: String) throws -> Data {
    let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "rgba",
                                            subdirectory: "Fixtures/BicubicLayerScale"))
    return try Data(contentsOf: url)
  }

  func testLayerScaleMatchesFivePhotoshopDesktopOutputs() throws {
    struct Fixture {
      let name: String
      let x: Int, y: Int, width: Int, height: Int
      let w: Int, h: Int
      let scaleX: Double, scaleY: Double
      var output: String { "\(name)-\(Int((scaleX*100).rounded()))-\(Int((scaleY*100).rounded()))" }
    }
    let refs = [
      Fixture(name: "Calibration", x: 37, y: 22, width: 131, height: 97, w: 164, h: 73, scaleX: 1.25, scaleY: 0.75),
      Fixture(name: "Impulse", x: 24, y: 17, width: 88, height: 71, w: 110, h: 53, scaleX: 1.25, scaleY: 0.75),
      Fixture(name: "Transparent", x: 24, y: 17, width: 88, height: 71, w: 110, h: 53, scaleX: 1.25, scaleY: 0.75),
      Fixture(name: "Wide", x: 19, y: 17, width: 53, height: 47, w: 27, h: 63, scaleX: 0.51, scaleY: 1.34),
      Fixture(name: "Wide", x: 19, y: 17, width: 53, height: 47, w: 76, h: 27, scaleX: 1.43, scaleY: 0.58),
    ]
    for item in refs {
      let source = try raster(item.name + "-rgb8", width: item.width, height: item.height)
      var layer = Layer(name: "Owned transform comparison", content: .raster(source))
      layer.x = item.x; layer.y = item.y
      var document = try CraftDocument(width: 218, height: 178)
      document.layers = [layer]; document.activeLayerID = layer.id
      var session = EditorSession(document: document)
      let delta = Transform2D.translation(Double(item.x), Double(item.y))
        * .scale(item.scaleX, item.scaleY) * .translation(-Double(item.x), -Double(item.y))
      try session.execute(.transform(layer.id, delta, .bicubic))
      let output = session.document.layers[0]
      XCTAssertEqual(output.x, item.x, item.output)
      XCTAssertEqual(output.y, item.y, item.output)
      XCTAssertNil(output.affine)
      guard case .raster(let samples) = output.content else { return XCTFail(item.output) }
      XCTAssertEqual(samples.width, item.w, item.output)
      XCTAssertEqual(samples.height, item.h, item.output)
      let actual = try samples.rgbaData(depth: .u8)
      XCTAssertEqual(actual, try self.samples(item.output), item.output)
      try session.undo()
      XCTAssertEqual(session.document, document)
      try session.redo()
      XCTAssertEqual(session.document.layers[0], output)
    }
  }

  func testPagedImplicitScaleAtTheMaximumCanvasExtent() throws {
    let large = try Surface(width: 300_000, height: 300_000, fill: Pixel(1, 0.5, 0.25))
    let bounds = try XCTUnwrap(BicubicLayerScale.bounds(for: .scale(0.75, 0.75), source: large))
    XCTAssertEqual(bounds, IntRect(x: 0, y: 0, width: 225_000, height: 225_000))
    let output = try BicubicLayerScale.render(large, width: bounds.width, height: bounds.height)
    XCTAssertGreaterThan(output.mappedBytes, 0)
    XCTAssertLessThan(output.tileCount, 20_000)
    XCTAssertEqual(output.pixel(x: 112_500, y: 112_500), large.defaultPixel)
    for (x, y) in [(0, 0), (224_999, 0), (0, 224_999), (224_999, 224_999)] {
      let corner = output.pixel(x: x, y: y)
      XCTAssertEqual(corner.r, large.defaultPixel.r)
      XCTAssertEqual(corner.g, large.defaultPixel.g)
      XCTAssertEqual(corner.b, large.defaultPixel.b)
      XCTAssertLessThan(corner.a, 1)
    }
    let small = try Surface(width: 40, height: 40, fill: large.defaultPixel)
    let smallResult = try BicubicLayerScale.render(small, width: 30, height: 30)
    for y in 0..<3 {
      for x in 0..<3 {
        XCTAssertEqual(output.pixel(x: x, y: y), smallResult.pixel(x: x, y: y))
      }
    }
  }

  func testCommittedLayerScalePreservesExistingNonBicubicModes() throws {
    let source = try raster("Wide-rgb8", width: 53, height: 47)
    let layer = Layer(name: "Legacy entry points", content: .raster(source))
    var document = try CraftDocument(width: 100, height: 100)
    document.layers = [layer]; document.activeLayerID = layer.id
    let delta = Transform2D.scale(0.51, 1.34)
    let old = try DocumentGeometry.transformLayer(layer, by: delta, in: document, method: .bilinear)
    try Command.transform(layer.id, delta, .bilinear).apply(to: &document)
    XCTAssertEqual(document.layers[0], old)
  }
}
