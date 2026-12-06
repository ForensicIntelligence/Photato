import PhotoCraftCore
import XCTest

@testable import PhotoCraftImaging

final class RegionalRenderTests: XCTestCase {
  func testParallelFlatToneBandsMatchSequentialUnalignedRegion() throws {
    var document = try CraftDocument(width: 1287, height: 951, depth: .u16)
    let bounds = IntRect(x: 11, y: 21, width: 1220, height: 889)
    var source = try Surface(width: document.width, height: document.height, depth: .u16,
      fill: Pixel(0.11, 0.57, 0.82, 0.63))
    for y in stride(from: 31, to: document.height, by: 40) {
      for x in stride(from: 10, to: document.width, by: 72) {
        source.setPixel(x: x, y: y, Pixel(0.71, Float(y) / 951, Float(x) / 1287, (x + y) % 3 == 0 ? 0 : 1))
      }
    }
    document.layers[0].content = .raster(try source.spillingTiles(to: RasterTileStore()))
    document.layers.append(Layer(name: "Exposure", content: .adjustment(.exposure(-0.63))))
    var invert = Layer(name: "Invert", content: .adjustment(.invert))
    invert.opacity = 0.39
    document.layers.append(invert)

    let expected = try Renderer.compositeFlat(document.layers, in: document,
      over: Renderer.emptyCanvas(document), region: bounds)
    let actual = try XCTUnwrap(FlatToneRenderer.composite(document, region: bounds))
    try equalBits(actual, expected)
    XCTAssertEqual(actual.pixel(x: 10, y: 41), .clear)
    XCTAssertEqual(actual.pixel(x: 51, y: 20), .clear)
  }

  func testFlatToneStackMatchesSequentialFullRegionAndRetainedDamage() throws {
    let bounds = IntRect(x: 7, y: 13, width: 281, height: 269)
    for depth in [PixelDepth.u8, .u16] {
      var document = try CraftDocument(width: 321, height: 299, depth: depth)
      let maximum: Float = depth == .u8 ? 255 : 65_535
      var source = try Surface(width: document.width, height: document.height, depth: depth)
      source.mapPixels { x, y, _ in
        let index = y * 321 + x
        return Pixel(Float(index % (Int(maximum) + 1)) / maximum,
          Float((index * 17) % (Int(maximum) + 1)) / maximum,
          Float((index * 13) % (Int(maximum) + 1)) / maximum,
          index % 13 == 0 ? 0 : index % 23 == 0 ? 0.61 : 1)
      }
      document.layers[0].content = .raster(try source.spillingTiles(to: RasterTileStore()))
      document.layers.append(Layer(name: "Brightness and contrast", content: .adjustment(.brightnessContrast(-0.12, 1.6))))
      var exposure = Layer(name: "Exposure", content: .adjustment(.exposure(-0.63)))
      exposure.opacity = 0.73
      document.layers.append(exposure)
      var invert = Layer(name: "Invert", content: .adjustment(.invert))
      invert.opacity = 0.34
      document.layers.append(invert)
      let backdrop = try Renderer.emptyCanvas(document)
      XCTAssertNotNil(try FlatToneRenderer.composite(document, region: bounds))
      try equalBits(Renderer.composite(document, region: bounds),
        Renderer.compositeFlat(document.layers, in: document, over: backdrop, region: bounds))

      let before = try Renderer.render(document)
      try equalBits(before.surface, Renderer.compositeFlat(document.layers, in: document, over: backdrop))
      try paint(&document, x: 12, y: 9)
      try paint(&document, x: 300, y: 281)
      let after = try Renderer.render(document, reusing: before)
      guard case .region(let damage) = after.update else { return XCTFail("Expected retained regional damage") }
      XCTAssertGreaterThanOrEqual(damage.width * damage.height, 65_536)
      try equalBits(after.surface, Renderer.compositeFlat(document.layers, in: document, over: backdrop))
    }
  }

  func testFlatToneStackRetainsOffGridAndSignedZeroAndDefersMaskedLayers() throws {
    struct LegacyRaster: Encodable {
      let width = 277
      let height = 269
      let depth = PixelDepth.u8
      let defaultPixel = Pixel(-0.0, 0.0142, 1.03)
      var tiles: [String: [Pixel]] {
        let samples = (0..<4096).map { index -> Pixel in
          if index % 31 == 0 { return Pixel(Float.greatestFiniteMagnitude, 0.03123, -0.0) }
          if index % 23 == 0 { return Pixel(0.39, 0.61, -0.25, 0) }
          let red = Float(index % 133) / 133
          let alpha = Float(index % 7) / 7
          return Pixel(red, -0.0, 0.51807, alpha)
        }
        return ["0": samples]
      }
      func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: Keys.self)
        try values.encode(width, forKey: .width)
        try values.encode(height, forKey: .height)
        try values.encode(depth, forKey: .depth)
        try values.encode(defaultPixel, forKey: .defaultPixel)
        try values.encode(tiles, forKey: .tiles)
      }
      enum Keys: String, CodingKey { case width, height, depth, defaultPixel, tiles }
    }
    let source = try JSONDecoder().decode(Surface.self, from: JSONEncoder().encode(LegacyRaster()))
    var document = try CraftDocument(width: source.width, height: source.height)
    document.layers[0].content = .raster(source)
    document.layers.append(Layer(name: "Exposure", content: .adjustment(.exposure(2))))
    document.layers.append(Layer(name: "Invert", content: .adjustment(.invert)))
    let bounds = IntRect(x: 3, y: 6, width: 268, height: 258)
    let backdrop = try Renderer.emptyCanvas(document)
    XCTAssertNotNil(try FlatToneRenderer.composite(document, region: bounds))
    try equalBits(Renderer.composite(document, region: bounds),
      Renderer.compositeFlat(document.layers, in: document, over: backdrop, region: bounds))
    document.layers[1].mask = try Surface(width: source.width, height: source.height, fill: Pixel(0.44, 0.44, 0.44))
    XCTAssertNil(try FlatToneRenderer.composite(document, region: bounds))
    try equalBits(Renderer.composite(document, region: bounds),
      Renderer.compositeFlat(document.layers, in: document, over: backdrop, region: bounds))
  }

  func equalBits(_ a: Surface, _ b: Surface, file: StaticString = #filePath, line: UInt = #line)
    throws
  {
    XCTAssertEqual(a.width, b.width, file: file, line: line)
    XCTAssertEqual(a.height, b.height, file: file, line: line)
    XCTAssertEqual(try a.rgbaData(depth: .f32), try b.rgbaData(depth: .f32), file: file, line: line)
  }

  func paint(_ d: inout CraftDocument, at index: Int = 0, x: Int, y: Int, mask: Bool = false)
    throws
  {
    if mask {
      d.layers[index].mask?.setPixel(x: x, y: y, .black)
    } else if case .raster(var s) = d.layers[index].content {
      s.setPixel(x: x, y: y, Pixel(0.9, 0.08, 0.27, 0.7))
      d.layers[index].content = .raster(s)
    } else {
      XCTFail("Expected a raster layer")
    }
  }

  func testRegionalFlatRenderEveryBlendAndDepthKeepsDissolveCoordinates() throws {
    for depth in PixelDepth.allCases {
      for mode in BlendMode.allCases {
        var d = try CraftDocument(width: 71, height: 67, depth: depth)
        d.layers[0].content = .fill(Pixel(0.21, 0.43, 0.79, 0.73))
        var top = Layer(
          name: "Source",
          content: .raster(
            try Surface(
              width: 71, height: 67, depth: depth,
              fill: Pixel(0.72, 0.16, 0.53, 0.63))))
        top.blendMode = mode
        top.opacity = 0.67
        d.layers.append(top)
        let full = try Renderer.composite(d)
        let region = IntRect(x: 61, y: 62, width: 8, height: 4)
        let partial = try Renderer.composite(d, region: region)
        var expected = try Surface(width: 71, height: 67, depth: .f32)
        try expected.mapPixels(in: region) { x, y, _ in full.pixel(x: x, y: y) }
        try equalBits(partial, expected)
        XCTAssertEqual(partial.tileCount, 4)
      }
    }
  }

  func testNestedGroupsClippedPassThroughAndAdjustmentBasesMatchFullBits() throws {
    for depth in PixelDepth.allCases {
      for passThrough in [false, true] {
        for grouped in [false, true] {
          var d = try GroupRenderTests().fixture(depth: depth)
          d.layers[5].content = .group(GroupContent(passThrough: passThrough))
          d.layers[5].blendClippedAsGroup = grouped
          var clip = Layer(name: "Clip onto outer group", content: .fill(Pixel(0.8, 0.1, 0.3, 0.6)))
          clip.clipped = true
          clip.blendMode = .dissolve
          d.layers.append(clip)
          var adjustment = Layer(name: "Adjustment base", content: .adjustment(.invert))
          adjustment.opacity = 0.45
          adjustment.mask = try Surface(width: 96, height: 64, fill: Pixel(0.4, 0.4, 0.4))
          d.layers.append(adjustment)
          clip.id = UUID()
          clip.blendMode = .overlay
          d.layers.append(clip)
          let before = try Renderer.render(d)
          try paint(&d, at: 1, x: 20, y: 14)
          let after = try Renderer.render(d, reusing: before)
          guard case .region = after.update else { return XCTFail("Expected a regional render") }
          try equalBits(after.surface, Renderer.composite(d))
          let undone = try Renderer.render(before.document, reusing: after)
          try equalBits(undone.surface, before.surface)
          let redone = try Renderer.render(d, reusing: undone)
          try equalBits(redone.surface, after.surface)
        }
      }
    }
  }

  func testAffinePixelsPixelAndVectorFeatherKeepOriginalCanvasBounds() throws {
    for depth in PixelDepth.allCases {
      var d = try CraftDocument(width: 180, height: 140, depth: depth)
      var mask = try Surface(width: 180, height: 140, depth: depth, fill: .white)
      mask.setPixel(x: 63, y: 64, .black)
      d.layers[0].mask = mask
      var properties = MaskProperties()
      properties.feather = 2.3
      properties.density = 0.77
      d.layers[0].maskProperties = properties
      var v = VectorMask(path: VectorPath(components: [VectorRenderTests().rect(0, 0, 175, 135)]))
      v.feather = 1.7
      d.layers[0].vectorMask = v
      let before = try Renderer.render(d)
      try paint(&d, x: 0, y: 0, mask: true)
      try paint(&d, x: 179, y: 139, mask: true)
      let masked = try Renderer.render(d, reusing: before)
      try equalBits(masked.surface, Renderer.composite(d))

      d.layers[0].x = -35
      d.layers[0].y = -12
      d.layers[0].affine = .rotation(17) * .scale(1.1, 0.83)
      d.layers[0].maskProperties?.transform = .translation(12.2, -3.7) * .scale(0.9, 1.2)
      let transformed = try Renderer.render(d)
      try paint(&d, x: 65, y: 70)
      try paint(&d, x: 64, y: 63, mask: true)
      let edited = try Renderer.render(d, reusing: transformed)
      guard case .region(let r) = edited.update else { return XCTFail("Expected regional damage") }
      XCTAssertLessThan(r.width * r.height, d.width * d.height)
      try equalBits(edited.surface, Renderer.composite(d))
    }
  }

  func testMaximumFeatheredPixelMaskRendersThroughBothRegionalPaths() throws {
    for depth in PixelDepth.allCases {
      let extent = Surface.maxDimension
      var document = try CraftDocument(width: extent, height: extent, depth: depth)
      var layer = Layer(name: "Sparse feather", content: .raster(
        try Surface(width: extent, height: extent, depth: depth, fill: .black)))
      var mask = try Surface(width: extent, height: extent, depth: depth, fill: .black)
      for y in 149_995..<150_004 {
        for x in 149_995..<150_004 { mask.setPixel(x: x, y: y, .white) }
      }
      layer.mask = mask
      var properties = MaskProperties()
      properties.feather = 3.75
      layer.maskProperties = properties
      document.layers.append(layer)
      let region = IntRect(x: 149_986, y: 149_986, width: 31, height: 31)
      let direct = try Renderer.composite(document, region: region)
      var visited = 0
      let paged = try PagedCanvasRenderer.composite(document, region: region) { visited = $0 }
      XCTAssertGreaterThan(visited, 0)
      XCTAssertLessThanOrEqual(paged.tileCount, 4)
      XCTAssertLessThan(direct.pixel(x: 149_999, y: 149_999).r,
        direct.pixel(x: 149_986, y: 149_986).r)
      for y in region.y..<(region.y + region.height) {
        for x in region.x..<(region.x + region.width) {
          XCTAssertTrue(paged.pixel(x: x, y: y).hasSameBits(as: direct.pixel(x: x, y: y)))
        }
      }
      XCTAssertEqual(paged.pixel(x: 1, y: 1), .clear)
      XCTAssertEqual(document.layers.last?.mask?.tileCount, 1)
    }
  }

  func testEveryCurrentAdjustmentPropagatesLocalDamage() throws {
    let adjustments: [Adjustment] = [
      .levels(.init()), .curves(.init()), .hueSaturation(.init()), .colorBalance(.init()),
      .tonalSteps(.init(kind: .posterize)), .exposure(0.3), .brightnessContrast(0.1, 1.2),
      .saturation(0.4), .invert, .grayscale,
    ]
    for depth in PixelDepth.allCases {
      for adjustment in adjustments {
        var d = try CraftDocument(width: 130, height: 71, depth: depth)
        d.layers.append(Layer(name: "Adjustment", content: .adjustment(adjustment)))
        let before = try Renderer.render(d)
        try paint(&d, x: 64, y: 65)
        let after = try Renderer.render(d, reusing: before)
        XCTAssertEqual(after.update, .region(IntRect(x: 64, y: 64, width: 64, height: 7)))
        try equalBits(after.surface, Renderer.composite(d))
      }
    }
  }

  func testPlainCorrectionOnTopRecompositesOnlyItsCoverage() throws {
    for depth in PixelDepth.allCases {
      var source = try CraftDocument(width: 130, height: 71, depth: depth)
      var pixels = try Surface(width: source.width, height: source.height, depth: depth, fill: Pixel(0.13, 0.49, 0.77, 0.61))
      pixels.setPixel(x: 64, y: 63, Pixel(0.2, 0.7, 0.1, 0.48))
      source.layers[0].content = .raster(pixels)
      let baseline = try Renderer.render(source)

      var correction = try Surface(width: source.width, height: source.height, depth: depth)
      correction.setPixel(x: 63, y: 63, Pixel(0.8, 0.1, 0.4, 0.67))
      correction.setPixel(x: 64, y: 64, Pixel(0.2, 0.3, 0.6, 0.37))
      var edited = source
      edited.layers.append(Layer(name: "Correction", content: .raster(correction)))
      edited.activeLayerID = edited.layers.last?.id
      let preview = try Renderer.render(edited, reusing: baseline)
      XCTAssertEqual(preview.update, .region(IntRect(x: 63, y: 63, width: 2, height: 2)))
      try equalBits(preview.surface, Renderer.composite(edited))
      XCTAssertNotEqual(preview.surface, baseline.surface)
    }
  }

  func testCorrectionInsertedBelowClippedLayerRebuildsComposite() throws {
    var source = try CraftDocument(width: 130, height: 71)
    let pixels = try Surface(width: source.width, height: source.height, fill: Pixel(0.3, 0.4, 0.7))
    source.layers[0].content = .raster(pixels)
    var clipped = Layer(name: "Clipped red", content: .fill(Pixel(1, 0, 0)))
    clipped.clipped = true
    source.layers.append(clipped)
    let baseline = try Renderer.render(source)

    var correction = try Surface(width: source.width, height: source.height)
    correction.setPixel(x: 64, y: 36, Pixel(0, 1, 0))
    var edited = source
    edited.layers.insert(Layer(name: "Correction", content: .raster(correction)), at: 1)
    let preview = try Renderer.render(edited, reusing: baseline)
    XCTAssertEqual(preview.update, .full)
    try equalBits(preview.surface, Renderer.composite(edited))
    XCTAssertNotEqual(preview.surface.pixel(x: 5, y: 5), baseline.surface.pixel(x: 5, y: 5))
  }

  func testUnchangedSelectionOffCanvasEditsAndFullFallbacks() throws {
    var d = try CraftDocument(width: 140, height: 100)
    let before = try Renderer.render(d)
    d.name = "Renamed"
    d.selection = IntRect(x: 10, y: 10, width: 30, height: 20)
    let selected = try Renderer.render(d, reusing: before)
    XCTAssertEqual(selected.update, .unchanged)
    XCTAssertEqual(selected.document.selection, d.selection)
    try equalBits(selected.surface, before.surface)
    for variant in 0..<7 {
      var changed = d
      switch variant {
      case 0: changed.layers[0].opacity = 0.5
      case 1: changed.layers[0].visible = false
      case 2: changed.layers[0].x = 2
      case 3: changed.layers[0].content = .fill(.black)
      case 4: changed.depth = .f32
      case 5: changed.id = UUID()
      default: changed.layers[0].mask = try Surface(width: 140, height: 100, fill: .black)
      }
      let result = try Renderer.render(changed, reusing: selected)
      XCTAssertEqual(result.update, .full)
      try equalBits(result.surface, Renderer.composite(changed))
    }
    d.layers[0].x = 200
    let outside = try Renderer.render(d)
    try paint(&d, x: 1, y: 1)
    let edited = try Renderer.render(d, reusing: outside)
    XCTAssertEqual(edited.update, .unchanged)
    try equalBits(edited.surface, Renderer.composite(d))
  }

  func testVisibilityDamageMatchesFullCompositionAcrossRGBDepths() throws {
    let canvas = IntRect(x: 0, y: 0, width: 19, height: 11)
    let inset = IntRect(x: 6, y: 4, width: 6, height: 3)
    let outside = IntRect(x: 25, y: 4, width: 6, height: 3)

    for depth in PixelDepth.allCases {
      let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
      func raster(_ rect: IntRect, seed: Int) throws -> Layer {
        let pixels = try Surface(width: rect.width, height: rect.height, depth: depth, colorEncoding: encoding)
          .compositingPixels(in: IntRect(x: 0, y: 0, width: rect.width, height: rect.height),
            sampleEncoding: encoding) { x, y, _ in
              let i = seed + x + rect.width * y
              func channel(_ value: Int) -> Float { Float(value % 256) / 255 }
              return Pixel(channel(i * 43 + 39), channel(i * 59 + 111),
                channel(i * 17 + 7), channel(i * 39 + 133))
            }
        var layer = Layer(name: "Raster", content: .raster(pixels))
        layer.x = rect.x
        layer.y = rect.y
        return layer
      }
      let first = try raster(canvas, seed: 3)
      var second = try raster(canvas, seed: 15)
      second.opacity = 137 / 255

      func verify(_ changes: [Layer], expected: RenderSnapshot.Update, _ label: String) throws {
        var document = try CraftDocument(width: canvas.width, height: canvas.height, depth: depth)
        document.layers = [first, second] + changes
        document.activeLayerID = document.layers.last?.id
        let visible = try Renderer.render(document)
        for visibility in [false, true] {
          let previous = try Renderer.render(document)
          for index in 2..<document.layers.count { document.layers[index].visible = visibility }
          let update = try Renderer.renderVisibility(document, reusing: previous, alternate: nil)
          XCTAssertEqual(update.update, expected, "\(depth), \(label), visible=\(visibility)")
          XCTAssertEqual(try update.surface.rgbaData(depth: .f32, colorEncoding: encoding),
            try Renderer.composite(document).rgbaData(depth: .f32, colorEncoding: encoding),
            "\(depth), \(label), visible=\(visibility)")
        }
        let cached = try Renderer.renderVisibility(document, reusing: nil, alternate: visible)
        XCTAssertEqual(cached.surface, visible.surface)
      }

      try verify([raster(canvas, seed: 9)], expected: .full, "canvas")
      try verify([raster(inset, seed: 9)], expected: .region(inset), "partial")
      try verify([raster(outside, seed: 11)], expected: .unchanged, "off-canvas")
      let left = IntRect(x: 0, y: 0, width: 9, height: canvas.height)
      let right = IntRect(x: 9, y: 0, width: 10, height: canvas.height)
      try verify([raster(left, seed: 5), raster(right, seed: 9)], expected: .full, "combined footprint")
      var multiply = try raster(outside, seed: 5)
      multiply.blendMode = .multiply
      try verify([multiply], expected: .full, "off-canvas change of compositor")
    }
  }

  func testOffCanvasRGB32BaseVisibilityRecomputesRetainedHiddenColor() throws {
    var document = try CraftDocument(width: 11, height: 7, depth: .f32)
    var outside = Layer(name: "Off canvas", content: .raster(
      try Surface(width: 4, height: 4, depth: .f32, fill: .white, colorEncoding: .linearRGB)))
    outside.x = document.width + 1
    let hiddenColor = Pixel(0.37, 0.5, 0.25, 0)
    var pixels = try Surface(width: 4, height: 4, depth: .f32, colorEncoding: .linearRGB)
    pixels.setLinearPixel(x: 0, y: 0, hiddenColor)
    let retained = Layer(name: "Hidden color", content: .raster(pixels))
    document.layers = [outside, retained]
    document.activeLayerID = retained.id
    let before = try Renderer.render(document)
    XCTAssertTrue(before.surface.linearPixel(x: 0, y: 0).hasSameBits(as: .clear))
    document.layers[0].visible = false
    let after = try Renderer.renderVisibility(document, reusing: before, alternate: nil)
    XCTAssertEqual(after.update, .full)
    XCTAssertTrue(after.surface.linearPixel(x: 0, y: 0).hasSameBits(as: hiddenColor))
    XCTAssertEqual(try after.surface.rgbaData(depth: .f32, colorEncoding: .linearRGB),
      try Renderer.composite(document).rgbaData(depth: .f32, colorEncoding: .linearRGB))
  }

  func testSignedZeroMetadataInvalidatesEvenThoughSwiftEqualityMatches() throws {
    var d = try CraftDocument(width: 3, height: 3, depth: .f32)
    d.layers[0].content = .fill(Pixel(0, 0.4, 1))
    let before = try Renderer.render(d)
    d.layers[0].content = .fill(Pixel(-0.0, 0.4, 1))
    XCTAssertEqual(d, before.document)
    let after = try Renderer.render(d, reusing: before)
    XCTAssertEqual(after.update, .full)
    try equalBits(after.surface, Renderer.composite(d))
  }

  func testRegionalAllocationBoundsAndInvalidDocumentsStillReject() throws {
    var d = try CraftDocument(width: 32768, height: 1)
    let base = d.layers[0]
    d.layers = []
    var child = base
    for _ in 0..<24 {
      let group = Layer(name: "Nested", content: .group(GroupContent()))
      child.parentID = group.id
      d.layers.append(child)
      child = group
    }
    d.layers.append(child)
    d.activeLayerID = child.id
    let canvas = IntRect(x: 0, y: 0, width: d.width, height: d.height)
    XCTAssertTrue(Renderer.groupCompositionExceedsBudget(d, region: canvas))
    XCTAssertThrowsError(try Renderer.compositePrepared(d, region: canvas))
    let bounded = try Renderer.composite(d)
    for x in 0..<d.width { XCTAssertTrue(bounded.pixel(x: x, y: 0).hasSameBits(as: .white)) }
    let tiny = try Renderer.composite(d, region: IntRect(x: 63, y: 0, width: 2, height: 1))
    XCTAssertEqual(tiny.tileCount, 2)
    XCTAssertEqual(tiny.pixel(x: 63, y: 0), .white)
    XCTAssertEqual(tiny.pixel(x: 62, y: 0), .clear)
    let empty = try Renderer.composite(
      d, region: IntRect(x: Int.max, y: 0, width: Int.max, height: 1))
    XCTAssertEqual(empty.tileCount, 0)
    var invalid = d
    invalid.layers[0].opacity = .nan
    XCTAssertThrowsError(
      try Renderer.composite(invalid, region: IntRect(x: 0, y: 0, width: 0, height: 0)))
    XCTAssertThrowsError(try Renderer.render(invalid))
  }
}
