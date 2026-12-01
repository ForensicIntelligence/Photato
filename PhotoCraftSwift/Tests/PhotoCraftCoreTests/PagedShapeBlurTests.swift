import XCTest
@testable import PhotoCraftCore

final class PagedShapeBlurTests: XCTestCase {
  func testShapeBlurPatchesMatchDenseAtDocumentAndTileEdges() throws {
    let vertices = [PathPoint(0, 0), .init(1, 0), .init(1, 1), .init(0, 1)]
    let kernel = try ShapeBlurKernel(name: "Owned square",
      path: .init(components: [.init(knots: vertices.map { PathKnot($0) }, closed: true)]))
    let area = IntRect(x: 0, y: 27, width: 129, height: 91)
    for depth in PixelDepth.allCases {
      let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
      var source = try Surface(width: 143, height: 135, depth: depth,
        fill: Pixel(0.125, 0.3125, 0.75, 0.75), colorEncoding: encoding)
      for (i, point) in [(0, 36), (63, 63), (64, 64), (127, 88), (142, 70)].enumerated() {
        let value = Pixel(Float(i) / 8, 0.625, 0.0625, Float(i) / 4)
        if depth == .f32 { source.setLinearPixel(x: point.0, y: point.1, value) }
        else { source.setPixel(x: point.0, y: point.1, value) }
      }
      for custom in [false, true] {
        var settings = ClassicDetailSettings(kind: .shapeBlur)
        settings.radius = 9
        settings.kernel = custom ? kernel : nil
        let normal = try ClassicDetailEngine.render(source, kind: .shapeBlur, settings: settings, area: area)
        let paged = try PagedShapeBlur.render(source, settings: settings, area: area)
        XCTAssertEqual(try paged.rgbaData(depth: depth, colorEncoding: encoding),
          try normal.rgbaData(depth: depth, colorEncoding: encoding), "(depth), custom (custom)")
      }
    }
  }

  func testMaximumShapeBlurUsesCrossTileHaloAndSoftSelection() throws {
    let size = Surface.maxDimension
    var source = try Surface(width: size, height: size, depth: .u16, fill: .white)
    source.setPixel(x: 63, y: 62, .black)
    source.setPixel(x: 124, y: 60, Pixel(0.25, 0.5, 0.125, 0.75))
    let kernel = try ShapeBlurKernel(name: "Owned square",
      path: .init(components: [.init(knots: [PathPoint(0, 0), .init(1, 0), .init(1, 1), .init(0, 1)]
        .map { PathKnot($0) }, closed: true)]))
    var settings = ClassicDetailSettings(kind: .shapeBlur)
    settings.radius = 69
    settings.kernel = kernel
    let sample = IntRect(x: 67, y: 59, width: 12, height: 9)
    let reference = try ClassicDetailEngine.render(
      source.cropped(to: .init(x: 0, y: 0, width: 160, height: 146)),
      kind: .shapeBlur, settings: settings, area: sample)
    var document = try CraftDocument(width: size, height: size, depth: .u16)
    document.layers[0].content = .raster(source)
    var coverage = try Surface.rectangularCoverage(width: size, height: size, rectangle: sample)
    coverage.setPixel(x: 68, y: 60, Pixel(0.5, 0.5, 0.5))
    let mask = try SelectionMask(coverage: coverage)
    document.setCoverageSelection(mask)
    var filter = RasterFilter(.shapeBlur)
    filter.classicDetail = settings
    try RasterFilterEngine.apply(filter, to: document.layers[0].id, in: &document)
    XCTAssertEqual(document.selectionMask, mask)
    guard case .raster(let result) = document.layers[0].content else { return XCTFail("Expected raster") }
    XCTAssertEqual(result.width, size)
    XCTAssertEqual(result.height, size)
    XCTAssertLessThan(result.tileCount, 12)
    for y in 57..<70 {
      for x in 65..<82 {
        let before = source.pixel(x: x, y: y)
        let weight = mask.coverage(x: x, y: y)
        let expected = weight > 0
          ? before.mixing(reference.pixel(x: x, y: y), coverage: weight).quantized(.u16) : before
        XCTAssertEqual(result.pixel(x: x, y: y), expected)
      }
    }
    XCTAssertEqual(result.pixel(x: size - 1, y: size - 1), .white)
  }

  func testFullCoverageShapeBlurKeepsProtectedAlphaAndHiddenColor() throws {
    let size = Surface.maxDimension
    let mid = size / 2
    let hidden = Pixel(0.125, 0.25, 0.75, 0).quantized(.u16)
    let square = [PathPoint(0, 0), .init(1, 0), .init(1, 1), .init(0, 1)]
    var settings = ClassicDetailSettings(kind: .shapeBlur)
    settings.radius = 5
    settings.kernel = try ShapeBlurKernel(name: "Owned square",
      path: .init(components: [.init(knots: square.map { PathKnot($0) }, closed: true)]))
    let area = IntRect(x: 0, y: 0, width: size, height: size)

    for opaque in [true, false] {
      var source = try Surface(width: size, height: size, depth: .u16, fill: .white)
      source.setPixel(x: mid, y: mid, opaque ? .black : hidden)
      let filtered = try PagedShapeBlur.render(source, settings: settings, area: area)
      var document = try CraftDocument(width: size, height: size, depth: .u16)
      document.layers[0].content = .raster(source)
      document.layers[0].protectionFlags = [.transparency]
      var filter = RasterFilter(.shapeBlur)
      filter.classicDetail = settings
      try RasterFilterEngine.apply(filter, to: document.layers[0].id, in: &document)
      guard case let .raster(result) = document.layers[0].content else { return XCTFail("Expected raster") }
      XCTAssertEqual(try result.isOpaque(), opaque)
      if opaque {
        XCTAssertEqual(result, filtered)
      } else {
        XCTAssertEqual(result.pixel(x: mid, y: mid), hidden)
        for y in (mid - 8)...(mid + 8) {
          for x in (mid - 8)...(mid + 8) where x != mid || y != mid {
            let blurred = filtered.pixel(x: x, y: y)
            XCTAssertEqual(result.pixel(x: x, y: y), Pixel(blurred.r, blurred.g, blurred.b))
          }
        }
      }
      XCTAssertEqual(result.pixel(x: size - 1, y: size - 1), .white)
    }
  }

  func testVisibleShapeBlurMatchesCanonicalCommitPatchesAcrossDepths() throws {
    let width = 4101, height = 2053
    let full = IntRect(x: 0, y: 0, width: width, height: height)
    let regions = [IntRect(x: 0, y: 0, width: 69, height: 68),
      IntRect(x: 2017, y: 57, width: 110, height: 134),
      IntRect(x: 4013, y: 1966, width: 88, height: 87)]
    let shape = [PathPoint(0, 0), .init(0.7, 0), .init(0.7, 0.37), .init(1, 0.37), .init(1, 1), .init(0, 1)]
    for depth in PixelDepth.allCases {
      let linear = depth == .f32
      let encoding: SurfaceColorEncoding = linear ? .linearRGB : .sRGB
      var source = try Surface(width: width, height: height, depth: depth, fill: Pixel(0.92, 0.61, 0.17),
        colorEncoding: encoding)
      for (x, y) in [(0, 0), (63, 64), (2047, 62), (2049, 66), (2087, 128), (4100, 2052)] {
        let value = Pixel(0.13, 0.81, 0.33, 0.4)
        if linear { source.setLinearPixel(x: x, y: y, value) }
        else { source.setPixel(x: x, y: y, value) }
      }
      var settings = ClassicDetailSettings(kind: .shapeBlur)
      settings.radius = 9
      if depth != .u8 {
        settings.kernel = try ShapeBlurKernel(name: "Owned concave L",
          path: VectorPath(components: [.init(knots: shape.map { PathKnot($0) }, closed: true)]))
      }
      let committed = try PagedShapeBlur.render(source, settings: settings, area: full)
      for region in regions {
        let early = try PagedShapeBlur.preview(source, settings: settings, region: region)
        let expected = try committed.cropped(to: region)
        let samples = try early.rgbaData(depth: depth, colorEncoding: encoding)
        XCTAssertEqual(samples, try expected.rgbaData(depth: depth, colorEncoding: encoding),
          "Sample bytes at \(depth), region \(region)")
      }
    }
  }

  func testVisibleShapeBlurMatchesSelectionCommitAndKeepsAlphaLockedSamples() throws {
    let size = Surface.maxDimension
    let selected = IntRect(x: 65, y: 56, width: 99, height: 26)
    let views = [IntRect(x: 48, y: 48, width: 85, height: 43),
      IntRect(x: 183, y: 52, width: 25, height: 34)]
    let shape = [PathPoint(0, 0), .init(1, 0), .init(1, 1), .init(0, 1)]
    var settings = ClassicDetailSettings(kind: .shapeBlur)
    settings.radius = 9
    settings.kernel = try ShapeBlurKernel(name: "Owned square",
      path: .init(components: [.init(knots: shape.map { PathKnot($0) }, closed: true)]))
    var filter = RasterFilter(.shapeBlur)
    filter.classicDetail = settings
    let graded = try SelectionMask.sampledCoverage(width: size, height: size, regions: [selected]) { x, y in
      if x == 66, y == 62 { return 128 }
      if x == 67, y == 62 { return 0 }
      return 255
    }
    for depth in PixelDepth.allCases {
      let linear = depth == .f32
      let encoding: SurfaceColorEncoding = linear ? .linearRGB : .sRGB
      var source = try Surface(width: size, height: size, depth: depth,
        fill: Pixel(0.25, 0.5, 0.75), colorEncoding: encoding)
      for (x, y, value) in [(63, 62, Pixel(0.8, 0.3, 0.2)),
        (66, 62, Pixel(0.85, 0.5, 0.1, 0.75)),
        (68, 62, Pixel(0.9, 0.3, 0.75, 0))] {
        if linear { source.setLinearPixel(x: x, y: y, value) }
        else { source.setPixel(x: x, y: y, value) }
      }
      for mask: SelectionMask? in [nil, graded] {
        var document = try CraftDocument(width: size, height: size, depth: depth)
        document.layers[0].content = .raster(source)
        document.selection = selected
        if let mask {
          document.setCoverageSelection(mask)
          document.layers[0].protectionFlags = [.transparency]
        }
        try RasterFilterEngine.apply(filter, to: document.layers[0].id, in: &document)
        guard case let .raster(result) = document.layers[0].content else { return XCTFail("Expected raster") }
        for region in views {
          let preview = try PagedShapeBlur.preview(source, settings: settings, region: region,
            selection: selected, selectionMask: mask, preserveTransparency: mask != nil)
          let expected = try result.cropped(to: region)
          XCTAssertEqual(try preview.rgbaData(depth: depth, colorEncoding: encoding),
            try expected.rgbaData(depth: depth, colorEncoding: encoding),
            "Output at \(depth), \(region), graded: \(mask != nil)")
        }
        XCTAssertNotEqual(source.pixel(x: 65, y: 62), result.pixel(x: 65, y: 62),
          "Source outside the selection contributes to the filter halo")
        XCTAssertEqual(source.pixel(x: 63, y: 62), result.pixel(x: 63, y: 62))
        if mask != nil {
          XCTAssertEqual(source.pixel(x: 67, y: 62), result.pixel(x: 67, y: 62))
          XCTAssertEqual(source.pixel(x: 68, y: 62), result.pixel(x: 68, y: 62))
          XCTAssertEqual(source.pixel(x: 66, y: 62).a, result.pixel(x: 66, y: 62).a)
        }
      }
    }
  }

  func testShapeBlurViewportPreservesHaloAndImplicitCoverageAcrossIndexedRows() throws {
    let region = IntRect(x: 1915, y: 2561, width: 202, height: 68)
    let selected = IntRect(x: 1960, y: 32, width: 188, height: 2739)
    var pixels = try Surface(width: 4097, height: 3073, depth: .u16,
      fill: Pixel(1.0 / 65535, 0.4, 0.7))
    pixels.setPixel(x: 2033, y: 2531, .white)
    pixels.setPixel(x: 2052, y: 2690, .black)
    pixels.setPixel(x: 100, y: 100, .white)
    let square = [PathPoint(0, 0), .init(1, 0), .init(1, 1), .init(0, 1)]
    var settings = ClassicDetailSettings(kind: .shapeBlur)
    settings.radius = 69
    settings.kernel = try ShapeBlurKernel(name: "Owned square",
      path: .init(components: [.init(knots: square.map { PathKnot($0) }, closed: true)]))

    let expected = try PagedShapeBlur.render(pixels, settings: settings, area: selected).cropped(to: region)
    let actual = try PagedShapeBlur.preview(pixels, settings: settings, region: region, selection: selected)
    XCTAssertEqual(try actual.rgbaData(depth: .u16), try expected.rgbaData(depth: .u16))
    XCTAssertNotEqual(actual.pixel(x: 118, y: 0), actual.pixel(x: 118, y: 50),
      "The sample above the viewport contributes through the halo")
    XCTAssertNotEqual(actual.pixel(x: 137, y: 67), actual.pixel(x: 137, y: 20),
      "The sample below the indexed viewport rows also contributes")
    XCTAssertEqual(actual.pixel(x: 0, y: 26), pixels.pixel(x: region.x, y: region.y + 26))
    XCTAssertNotEqual(actual.pixel(x: 45, y: 26), pixels.pixel(x: region.x + 45, y: region.y + 26),
      "The selected portion of the implicit sample changes away from both stored impulses")
  }
}
