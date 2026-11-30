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

  func testPagedSparseScaleKeepsEditsAndHiddenColors() throws {
    let extent = 300_000
    let localWidth = 256
    let scaledWidth = 225_000
    let scaledLocalWidth = 192
    let fill = Pixel(0.25, 0.5, 0.75, Float(167) / 255)

    // The first patch crosses two tile edges. The second meets the actual
    // raster boundary, including the partial right and bottom tiles.
    func addEdits(to source: inout Surface, offset: Int, range: Range<Int>) {
      let start = range.lowerBound
      for y in range {
        for x in range {
          let transparent = x >= start + 4 && y >= start + 3 && (x + y) % 17 != 0
          source.setPixel(x: x + offset, y: y + offset, Pixel(
            Float((x * 43 + y * 31) % 256) / 255, Float((x * 73 + y * 11) % 256) / 255,
            Float((x * 29 + y * 53) % 256) / 255,
            transparent ? 0 : Float((x * 17 + y * 7) % 254 + 1) / 255))
        }
      }
    }

    var sparse = try Surface(width: extent, height: extent, fill: fill)
    addEdits(to: &sparse, offset: 0, range: 111..<144)
    addEdits(to: &sparse, offset: extent - localWidth, range: 225..<256)
    let layer = Layer(name: "Sparse source", content: .raster(sparse))
    var document = try CraftDocument(width: extent, height: extent)
    document.layers = [layer]
    document.activeLayerID = layer.id
    var session = EditorSession(document: document)
    try session.execute(.transform(layer.id, .scale(0.75, 0.75), .bicubic))
    let transformed = session.document.layers[0]
    XCTAssertNil(transformed.affine)
    guard case .raster(let output) = transformed.content else { return XCTFail("Missing scaled raster.") }
    XCTAssertEqual(output.width, scaledWidth)
    XCTAssertEqual(output.height, scaledWidth)
    XCTAssertGreaterThan(output.mappedTileIndexBytes, 0)
    XCTAssertLessThan(output.tileCount, 20_100)
    XCTAssertEqual(output.pixel(x: 112_500, y: 112_500), sparse.defaultPixel)

    for (sourceRange, roi, shift) in [
      (111..<144, 0..<135, 0), (225..<256, 142..<scaledLocalWidth, scaledWidth - scaledLocalWidth),
    ] {
      // Cropping by a multiple of four source pixels preserves phase for 75%.
      // Keep enough context that the crop edges cannot influence the comparison.
      var dense = try Surface(width: localWidth, height: localWidth, fill: fill)
      addEdits(to: &dense, offset: 0, range: sourceRange)
      let expected = try BicubicLayerScale.render(dense, width: scaledLocalWidth, height: scaledLocalWidth)
      let actual = try output.cropped(to: .init(
        x: roi.lowerBound + shift, y: roi.lowerBound + shift, width: roi.count, height: roi.count))
      let reference = try expected.cropped(to: .init(
        x: roi.lowerBound, y: roi.lowerBound, width: roi.count, height: roi.count))
      XCTAssertEqual(try actual.rgbaData(depth: .u8), try reference.rgbaData(depth: .u8))
    }
    try session.undo()
    XCTAssertEqual(session.document, document)
    try session.redo()
    XCTAssertEqual(session.document.layers[0], transformed)
  }

  func testExtremeReductionOfASparseLayerUsesTheQuantizedCentralSample() throws {
    let extent = 300_000
    var sparse = try Surface(width: extent, height: extent, fill: Pixel(0.25, 0.5, 0.75, 0.6))
    sparse.setPixel(x: 149_999, y: 149_999, Pixel(0.95, 0.2, 0.6, 0.4))
    sparse.setPixel(x: 150_000, y: 150_000, .white)
    // All ordinary taps quantize to zero at this extreme reduction. The
    // normalized coefficient is assigned to the nearer lower sample on a tie.
    let result = try BicubicLayerScale.render(sparse, width: 1, height: 1)
    XCTAssertEqual(result.pixel(x: 0, y: 0), sparse.pixel(x: 149_999, y: 149_999))
  }

  func testViewportBicubicUsesFullLayerPhaseAndTransparentEdge() throws {
    let source = try raster("Transparent-rgb8", width: 88, height: 71)
    var layer = Layer(name: "Owned window scale", content: .raster(source))
    layer.x = 24; layer.y = 17
    var document = try CraftDocument(width: 300_000, height: 300_000)
    document.layers = [layer]; document.activeLayerID = layer.id
    let scale = Transform2D.translation(24, 17) * .scale(1.25, 0.75) * .translation(-24, -17)
    let region = IntRect(x: 107, y: 50, width: 35, height: 28)
    let clipped = try DocumentGeometry.transformedLayerViewport(layer, by: .init(scale),
      in: document, region: region, method: .bicubic)
    try Command.transform(layer.id, scale, .bicubic).apply(to: &document)
    let full = document.layers[0]
    guard case let .raster(patch) = clipped.content, case let .raster(rendered) = full.content else {
      return XCTFail("Expected transformed RGBA layers.")
    }
    let local = IntRect(x: clipped.x - full.x, y: clipped.y - full.y, width: patch.width, height: patch.height)
    let reference = try rendered.cropped(to: local)
    XCTAssertEqual(try patch.rgbaData(depth: .u8), try reference.rgbaData(depth: .u8))
    XCTAssertEqual(clipped.x, 107)
    XCTAssertEqual(clipped.y, 50)
    XCTAssertEqual(patch.width, 27)
    XCTAssertEqual(patch.height, 20)
  }

  func testBicubicViewportUsesVisibleTapsAndPreservesDistantHiddenColor() throws {
    let sourceWidth = 256, sourceHeight = 192
    var source = try Surface(width: sourceWidth, height: sourceHeight, fill: Pixel(0.80, 0.29, 0.51))
    try source.mapPixels(in: .init(x: 17, y: 31, width: 76, height: 105)) { x, y, _ in
      Pixel(Float((x * 3 + y * 7) % 61) / 60, 0.38, 0.72, 0.81)
    }
    try source.mapPixels(in: .init(x: 129, y: 44, width: 102, height: 115)) { _, _, _ in
      Pixel(0.16, 0.19, 0.21, 0)
    }
    for (width, height) in [(315, 155), (173, 248)] {
      let rendered = try BicubicLayerScale.render(source, width: width, height: height)
      let projections = [
        IntRect(x: 21, y: 27, width: 42, height: 40),
        IntRect(x: 0, y: height - 29, width: 29, height: 29),
        IntRect(x: width * 7 / 10, y: height / 2, width: 14, height: 15)
      ]
      for region in projections {
        let viewport = try BicubicLayerScale.renderRegion(source, width: width, height: height, region: region)
        let reference = try rendered.cropped(to: region)
        XCTAssertEqual(try viewport.rgbaData(depth: .u8), try reference.rgbaData(depth: .u8))
      }
      let hidden = rendered.pixel(x: projections[2].x, y: projections[2].y)
      XCTAssertEqual(hidden.a, 0)
      XCTAssertEqual(hidden.r, source.defaultPixel.r)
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

extension BicubicLayerScaleTests {
  func testLinkedMaskScalesSparseMaximumExtentWithTheDenseSamplingPhase() throws {
    let extent = Surface.maxDimension
    let window = 256
    let scaled = 225_000
    let scaledWindow = 192
    let original = try Surface(width: 160, height: 128, fill: Pixel(0.2, 0.5, 0.7))
    for whiteExterior in [false, true] {
      let outside: Float = whiteExterior ? 1 : 0
      let initial: Float = whiteExterior ? 0.65 : 0.35
      let implicit = Pixel(initial, initial, initial)
      var large = try Surface(width: extent, height: extent, fill: implicit)
      var small = try Surface(width: window, height: window, fill: implicit)
      for anchor in [59, 189] {
        for y in anchor..<(anchor + 12) {
          for x in (anchor + 1)..<(anchor + 11) {
            let gray = Float((x * 17 + y * 23) % 251) / 255
            let cell = Pixel(gray, gray, gray)
            small.setPixel(x: x, y: y, cell)
            large.setPixel(x: x, y: y, cell)
            large.setPixel(x: x + extent - window, y: y + extent - window, cell)
          }
        }
      }
      let offset: (Double, Double) = whiteExterior ? (3, -11) : (-4, -8)
      var maskProperties = MaskProperties()
      maskProperties.transform = .translation(offset.0, offset.1)
      maskProperties.outside = outside
      maskProperties.feather = 3.5
      var layer = Layer(name: "Owned maximum mask", content: .raster(original))
      layer.x = 20
      layer.y = 16
      layer.maskProperties = maskProperties
      layer.mask = large
      let frame = IntRect(x: 15, y: 12, width: 120, height: 96)
      let (result, placement) = try XCTUnwrap(BicubicLayerScale.linkedMask(layer, scaledRaster: frame, visible: nil))
      XCTAssertEqual(result.width, scaled)
      XCTAssertEqual(result.height, scaled)
      XCTAssertEqual(result.defaultPixel, large.defaultPixel)
      XCTAssertGreaterThan(result.mappedTileCount, 0)
      XCTAssertLessThan(result.tileCount, 16_000)

      layer.mask = small
      let (dense, densePlacement) = try XCTUnwrap(
        BicubicLayerScale.linkedMask(layer, scaledRaster: frame, visible: nil))
      XCTAssertEqual(placement, densePlacement)
      XCTAssertEqual(dense.width, scaledWindow)
      XCTAssertEqual(dense.height, scaledWindow)
      for (smallOrigin, largeOrigin) in [(0, 0), (scaledWindow - 112, scaled - 112)] {
        let left = Int(placement.tx) + largeOrigin + 24
        let top = Int(placement.ty) + largeOrigin + 24
        let viewport = IntRect(x: left, y: top, width: 46, height: 46)
        layer.mask = large
        let (partial, partialPlacement) = try XCTUnwrap(
          BicubicLayerScale.linkedMask(layer, scaledRaster: frame, visible: viewport))
        XCTAssertEqual(partialPlacement, placement)
        XCTAssertEqual(partial.width, scaled)
        XCTAssertLessThan(partial.tileCount, 36)

        for y in 0..<112 {
          for x in 0..<112 {
            let full = result.pixel(x: x + largeOrigin, y: y + largeOrigin)
            XCTAssertEqual(full, dense.pixel(x: x + smallOrigin, y: y + smallOrigin))
            if (24..<70).contains(x) && (24..<70).contains(y) {
              XCTAssertEqual(full, partial.pixel(x: x + largeOrigin, y: y + largeOrigin))
            }
          }
        }
      }
    }
  }
  func testPagedLinkedMaskReductionMatchesDenseAccumulationAcrossStoredTileRows() throws {
    let extent = 8_192
    let crop = 256
    let source = try Surface(width: 128, height: 128, fill: .white)
    let implicit = Pixel(0.4, 0.4, 0.4)
    var large = try Surface(width: extent, height: extent, fill: implicit)
    var small = try Surface(width: crop, height: crop, fill: implicit)
    for y in 123..<143 {
      for x in 121..<141 {
        let value = Float((x * 19 + y * 31) % 256) / 255
        let pixel = Pixel(value, value, value)
        small.setPixel(x: x, y: y, pixel)
        large.setPixel(x: x + 4_096, y: y + 4_096, pixel)
      }
    }
    var layer = Layer(name: "Owned strongly reduced mask", content: .raster(source))
    layer.mask = large
    var properties = MaskProperties()
    properties.transform = .translation(20, -9)
    layer.maskProperties = properties
    let frame = IntRect(x: 0, y: 0, width: 16, height: 32)
    let (output, placement) = try XCTUnwrap(BicubicLayerScale.linkedMask(layer, scaledRaster: frame, visible: nil))
    let viewport = IntRect(x: Int(placement.tx) + 522, y: Int(placement.ty) + 1_048, width: 12, height: 16)
    let (partial, _) = try XCTUnwrap(BicubicLayerScale.linkedMask(layer, scaledRaster: frame, visible: viewport))
    layer.mask = small
    let (dense, _) = try XCTUnwrap(BicubicLayerScale.linkedMask(layer, scaledRaster: frame, visible: nil))
    XCTAssertEqual(output.width, 1_024)
    XCTAssertEqual(output.height, 2_048)
    XCTAssertNotEqual(output.pixel(x: 528, y: 1_056), implicit)
    for y in 24..<40 {
      for x in 10..<22 {
        let pixel = output.pixel(x: 512 + x, y: 1_024 + y)
        XCTAssertEqual(pixel, dense.pixel(x: x, y: y))
        XCTAssertEqual(pixel, partial.pixel(x: 512 + x, y: 1_024 + y))
      }
    }
  }

}
