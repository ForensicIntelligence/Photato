import XCTest
@testable import PhotoCraftCore

final class PagedBlurMoreTests: XCTestCase {
  func testMaximumSparseLayerMatchesBoundedStencilAcrossTileEdgesAtEveryRGBDepth() throws {
    let maximum = Surface.maxDimension
    let points = [(62, 63), (63, 63), (64, 64), (65, 64), (127, 67)]
    let filter = RasterFilter(.blurMore)
    for depth: PixelDepth in [.u8, .u16, .f32] {
      let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
      let fill: Pixel = depth == .f32 ? .clear : Pixel(0.125, 0.5, 0.75)
      var source = try Surface(width: maximum, height: maximum, depth: depth, fill: fill, colorEncoding: encoding)
      for (index, point) in points.enumerated() {
        let pixel = Pixel(Float(index) * 0.42 - 0.13, 0.06, 0.73, Float(index + 1) / 5)
        if depth == .f32 { source.setLinearPixel(x: point.0, y: point.1, pixel) }
        else { source.setPixel(x: point.0, y: point.1, pixel) }
      }
      let local = IntRect(x: 0, y: 0, width: 141, height: 89)
      let reference = try BlurMoreEngine.render(source.cropped(to: local), area: local)
      func sample(_ pixels: Surface, x: Int, y: Int) -> Pixel {
        encoding == .linearRGB ? pixels.linearPixel(x: x, y: y) : pixels.pixel(x: x, y: y)
      }
      var document = try CraftDocument(width: maximum, height: maximum, depth: depth)
      document.layers[0].content = .raster(source)
      let layerID = document.layers[0].id
      let original = document
      try RasterFilterEngine.apply(filter, to: layerID, in: &document)
      let layer = document.layers[0]
      guard case .raster(let whole) = layer.content else { return XCTFail("Expected raster output") }
      XCTAssertLessThan(whole.tileCount, 16)
      for y in 0..<local.height {
        for x in 0..<local.width {
          XCTAssertTrue(sample(whole, x: x - layer.x, y: y - layer.y)
            .hasSameBits(as: sample(reference, x: x, y: y)), "\(depth) at \(x), \(y)")
        }
      }
      XCTAssertTrue(sample(whole, x: maximum - 1 - layer.x, y: maximum - 1 - layer.y)
        .hasSameBits(as: sample(reference, x: 0, y: 0)))

      for size in [(8, 7), (703, 251)] {
        document = original
        let selection = IntRect(x: 63, y: 61, width: size.0, height: size.1)
        document.selection = selection
        try RasterFilterEngine.apply(filter, to: layerID, in: &document)
        guard case .raster(let selected) = document.layers[0].content else { return XCTFail("Expected selected output") }
        XCTAssertEqual(document.selection, selection)
        XCTAssertEqual(selected.width, maximum)
        XCTAssertEqual(selected.height, maximum)
        XCTAssertLessThan(selected.tileCount, 16)
        for y in 58..<74 {
          for x in 57..<134 {
            let expected = selection.contains(x, y) ? reference : source
            XCTAssertTrue(sample(selected, x: x, y: y).hasSameBits(as: sample(expected, x: x, y: y)),
              "\(depth) selection \(size) at \(x), \(y)")
          }
        }
      }
      if depth == .u16 {
        // RGB16's Photoshop working grid can change an otherwise uniform fill.
        let shade = Pixel(0.31, 0.52, 0.77)
        let constant = try Surface(width: maximum, height: maximum, depth: .u16, fill: shade)
        document = original
        document.layers[0].content = .raster(constant)
        document.selection = IntRect(x: 63, y: 61, width: 703, height: 251)
        try RasterFilterEngine.apply(filter, to: layerID, in: &document)
        guard case .raster(let selected) = document.layers[0].content else { return XCTFail("Expected selected output") }
        let unit = IntRect(x: 0, y: 0, width: 1, height: 1)
        let expected = try BlurMoreEngine.render(constant.cropped(to: unit), area: unit).pixel(x: 0, y: 0)
        XCTAssertNotEqual(expected, constant.pixel(x: 0, y: 0))
        XCTAssertEqual(selected.pixel(x: 700, y: 200), expected)
        XCTAssertEqual(selected.pixel(x: 766, y: 200), constant.pixel(x: 0, y: 0))
      }
      if depth == .f32 {
        let area = IntRect(x: 63, y: 61, width: 703, height: 251)
        var coverage = try Surface.rectangularCoverage(width: maximum, height: maximum, rectangle: area)
        coverage.setPixel(x: 64, y: 64, Pixel(0.5, 0.5, 0.5))
        document = original
        let mask = try SelectionMask(coverage: coverage)
        document.setCoverageSelection(mask)
        try RasterFilterEngine.apply(filter, to: layerID, in: &document)
        guard case .raster(let selected) = document.layers[0].content else { return XCTFail("Expected masked output") }
        XCTAssertEqual(document.selectionMask, mask)
        let expected = source.linearPixel(x: 64, y: 64).mixing(reference.linearPixel(x: 64, y: 64),
          coverage: mask.coverage(x: 64, y: 64))
        XCTAssertTrue(selected.linearPixel(x: 64, y: 64).hasSameBits(as: expected))
        XCTAssertTrue(selected.linearPixel(x: 62, y: 63).hasSameBits(as: source.linearPixel(x: 62, y: 63)))
        XCTAssertLessThan(selected.tileCount, 16)
      }
    }
  }

  func testIntegerSmartObjectPlacementPreservesBicubicStoredSamplesAndClipping() throws {
    for depth: PixelDepth in [.u8, .u16, .f32] {
      let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
      var source = try Surface(width: 69, height: 73, depth: depth,
        fill: Pixel(0.35, 0.64, 0.23, 0.42), colorEncoding: encoding)
      let pixel = Pixel(0.13, 0.68, 0.91, 0.33)
      if depth == .f32 { source.setLinearPixel(x: 64, y: 63, pixel) }
      else { source.setPixel(x: 64, y: 63, pixel) }
      let transform = Transform2D.translation(-7, 11)
      let bounds = IntRect(x: -9, y: 4, width: 83, height: 86)
      let reference = try RasterGeometry.render(source, transform: transform, bounds: bounds,
        method: .bicubic, clampEdges: true)
      let actual = try PagedSmartFilterStorage.placed(source, transform: transform, bounds: bounds)
      XCTAssertEqual(try actual.rgbaData(depth: depth, colorEncoding: encoding),
        try reference.rgbaData(depth: depth, colorEncoding: encoding))
    }
  }
}
