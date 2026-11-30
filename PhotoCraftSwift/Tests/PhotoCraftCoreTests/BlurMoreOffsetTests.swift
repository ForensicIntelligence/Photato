import Foundation
import XCTest
@testable import PhotoCraftCore

final class BlurMoreOffsetTests: XCTestCase {
  func testShiftedBlurMoreRetainsPhotoshopLayerBoundsAndStoredSamples() throws {
    struct Fixture: Decodable {
      let name: String
      let depth: Int
      let canvas: [Int]
      let bounds: [String: [Int]]
    }
    let manifest = try XCTUnwrap(Bundle.module.url(forResource: "provenance", withExtension: "json",
      subdirectory: "Fixtures/BlurMoreOffsetOwned"))
    let folder = manifest.deletingLastPathComponent()
    let cases = try JSONDecoder().decode([Fixture].self, from: Data(contentsOf: manifest))
    XCTAssertEqual(cases.map(\.depth).sorted(), [8, 8, 16, 32])
    for fixture in cases {
      let depth: PixelDepth = fixture.depth == 8 ? .u8 : fixture.depth == 16 ? .u16 : .f32
      let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
      let input = try XCTUnwrap(fixture.bounds["Unfiltered"])
      let source = try surface(Data(contentsOf: folder.appendingPathComponent("\(fixture.name)-Unfiltered.rgba")),
        bounds: input, depth: depth, encoding: encoding)
      var document = try CraftDocument(width: fixture.canvas[0], height: fixture.canvas[1], depth: depth)
      document.layers[0].content = .raster(source)
      document.layers[0].x = input[0]
      document.layers[0].y = input[1]
      document.layers[0].mask = try Surface(width: 11, height: 13, fill: .white)
      let referenceMask = document.layers[0].maskCoordinateTransform
      for state in ["Whole", "SelectAll"] {
        var result = document
        if state == "SelectAll" {
          result.selection = IntRect(x: 0, y: 0, width: result.width, height: result.height)
        }
        try RasterFilterEngine.apply(RasterFilter(.blurMore), to: result.layers[0].id, in: &result)
        let actual = result.layers[0]
        guard case .raster(let pixels) = actual.content else { return XCTFail("Expected raster storage") }
        XCTAssertEqual([actual.x, actual.y, actual.x + pixels.width, actual.y + pixels.height],
          fixture.bounds[state], "\(fixture.name) \(state)")
        XCTAssertEqual(actual.maskCoordinateTransform, referenceMask)
        XCTAssertEqual(try pixels.rgbaData(depth: depth, colorEncoding: encoding),
          try Data(contentsOf: folder.appendingPathComponent("\(fixture.name)-\(state).rgba")),
          "\(fixture.name) \(state)")
      }
    }
  }

  func testIntegralAffineBlurMoreMatchesOrdinaryOffsetsAtBothAxisLimits() throws {
    let limit = Surface.maxDimension
    let placements = [(limit, 9, 1, 0), (limit, 9, -1, 0), (9, limit, 0, 1), (9, limit, 0, -1)]
    for (width, height, dx, dy) in placements {
      for depth in [PixelDepth.u8, .u16, .f32] {
        let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
        var layer = try Surface(width: width, height: height, depth: depth, colorEncoding: encoding)
        let x = min(70, width / 2)
        let y = min(70, height / 2)
        if depth == .f32 {
          layer.setLinearPixel(x: x, y: y, Pixel(2.5, 0.5, 0.25, 1))
        } else {
          layer.setPixel(x: x, y: y, Pixel(0.8, 0.5, 0.25, 1))
        }
        var ordinary = try CraftDocument(width: width, height: height, depth: depth)
        ordinary.layers[0].content = .raster(layer)
        ordinary.layers[0].x = dx
        ordinary.layers[0].y = dy
        ordinary.layers[0].mask = try Surface(width: 5, height: 7, fill: .white)
        var mask = MaskProperties()
        mask.linked = false
        mask.transform = .translation(Double(x), Double(y))
        ordinary.layers[0].maskProperties = mask
        ordinary.selection = IntRect(x: x + dx - 2, y: y + dy - 2, width: 5, height: 5)
        var legacy = ordinary
        legacy.layers[0].x = 2
        legacy.layers[0].y = -4
        legacy.layers[0].affine = .translation(Double(dx - 2), Double(dy + 4))
        let expectedMask = legacy.layers[0].maskCoordinateTransform
        XCTAssertEqual(expectedMask, ordinary.layers[0].maskCoordinateTransform)
        let id = ordinary.layers[0].id
        let filter = RasterFilter(.blurMore)
        try RasterFilterEngine.apply(filter, to: id, in: &ordinary)
        try RasterFilterEngine.apply(filter, to: id, in: &legacy)
        XCTAssertEqual(legacy, ordinary, "\(width) × \(height) at \(dx), \(dy), \(depth)")
        XCTAssertEqual(legacy.layers[0].maskCoordinateTransform, expectedMask)
        XCTAssertNotEqual(legacy.layers[0].content, .raster(layer))
      }
    }
  }

  func testIdentityAffineBlurMoreUsesOrdinaryAlignedLayer() throws {
    var ordinary = try CraftDocument(width: 13, height: 11)
    var pixels = try Surface(width: 13, height: 11)
    pixels.setPixel(x: 5, y: 6, .white)
    ordinary.layers[0].content = .raster(pixels)
    ordinary.selection = IntRect(x: 3, y: 4, width: 5, height: 5)
    var legacy = ordinary
    legacy.layers[0].x = -2
    legacy.layers[0].y = 1
    legacy.layers[0].affine = .translation(2, -1)
    let id = ordinary.layers[0].id
    let filter = RasterFilter(.blurMore)
    try RasterFilterEngine.apply(filter, to: id, in: &ordinary)
    try RasterFilterEngine.apply(filter, to: id, in: &legacy)
    XCTAssertEqual(legacy, ordinary)
    XCTAssertNotEqual(legacy.layers[0].content, .raster(pixels))
  }

  func testFreeTransformWholePixelMoveRetainsStoredSamplesAndWorldMasks() throws {
    let delta = Transform2D.translation(-3, 4)
    for interpolation in Resampling.allCases {
      var document = try CraftDocument(width: 20, height: 16)
      var pixels = try Surface(width: 7, height: 9)
      pixels.setPixel(x: 1, y: 2, Pixel(0.5, 0.25, 0.75, 0))
      pixels.setPixel(x: 3, y: 4, Pixel(0.75, 0.5, 0.25, 0.5))
      var maskPixels = try Surface(width: 5, height: 4, fill: .white)
      maskPixels.setPixel(x: 1, y: 2, Pixel(0.5, 0.5, 0.5))
      let id = document.layers[0].id
      document.layers[0].content = .raster(pixels)
      document.layers[0].x = 4
      document.layers[0].y = 5
      document.layers[0].mask = maskPixels
      let old = document
      var session = EditorSession(document: document)
      try session.execute(.transform(id, delta, interpolation))
      let actual = session.document.layers[0]
      XCTAssertEqual([actual.x, actual.y], [1, 9])
      XCTAssertNil(actual.affine)
      XCTAssertEqual(actual.content, .raster(pixels))
      XCTAssertEqual(actual.mask, maskPixels)
      XCTAssertEqual(actual.maskCoordinateTransform, delta * old.layers[0].maskCoordinateTransform)
      try session.undo()
      XCTAssertEqual(session.document, old)
    }
  }

  func testShiftedSmartBlurMoreMatchesRenderedPhotoshopAppearance() throws {
    let manifest = try XCTUnwrap(Bundle.module.url(forResource: "provenance", withExtension: "json",
      subdirectory: "Fixtures/BlurMoreOffsetOwned"))
    let folder = manifest.deletingLastPathComponent()
    let x = 5, y = -3, width = 131, height = 97
    let input = try Data(contentsOf: folder.appendingPathComponent("SmartOpacity-Unfiltered.rgba"))
    let source = try surface(input, bounds: [x, y, x + width, y + height], depth: .u8, encoding: .sRGB)
    var document = try CraftDocument(width: width, height: height)
    var layer = document.layers[0]
    layer.content = .raster(source)
    layer.x = x
    layer.y = y
    var embedded = document
    embedded.layers[0].content = .raster(source)
    layer.smartObject = try SmartObject(fileName: "Owned.photato", mediaType: "application/vnd.photato.document",
      data: NativeArchive.encodeChunked(embedded), width: width, height: height)
    document.layers[0] = layer
    try SmartFilterEngine.append(RasterFilter(.blurMore), to: layer.id, in: &document)
    XCTAssertEqual(document.layers[0].content, layer.content)
    let rendered = try SmartFilterEngine.renderedLayer(document.layers[0], in: document)
    guard case .raster(let pixels) = rendered.content else { return XCTFail("Expected rendered Smart Object") }
    let expected = IntRect(x: 4, y: -3, width: 132, height: 98)
    XCTAssertEqual(try pixels.contentBounds(), IntRect(x: expected.x - rendered.x,
      y: expected.y - rendered.y, width: expected.width, height: expected.height))
    let actual = try pixels.cropped(to: IntRect(x: expected.x - rendered.x, y: expected.y - rendered.y,
      width: expected.width, height: expected.height)).rgbaData(depth: .u8)
    XCTAssertEqual(actual, try Data(contentsOf: folder.appendingPathComponent("SmartOpacity-Whole.rgba")))
  }

  func testShiftedMaximumWidthSelectionUsesVirtualSamplesAcrossWindowEdges() throws {
    let width = Surface.maxDimension, height = 9
    var original = try CraftDocument(width: width, height: height)
    var pixels = try Surface(width: width, height: height)
    for x in [64, width - 3] { pixels.setPixel(x: x, y: 4, .white) }
    original.layers[0].content = .raster(pixels)
    let filter = RasterFilter(.blurMore)
    for dx in [-1, 1] {
      for selection in [IntRect(x: 61, y: 2, width: 8, height: 5),
                        IntRect(x: 0, y: 0, width: width, height: height)] {
        var result = original
        result.layers[0].x = dx
        result.selection = selection
        try RasterFilterEngine.apply(filter, to: result.layers[0].id, in: &result)
        XCTAssertEqual(result.layers[0].x, dx)
        XCTAssertEqual(result.selection, selection)
        guard case .raster(let filtered) = result.layers[0].content else { return XCTFail("Expected raster storage") }
        XCTAssertEqual(filtered.width, width)
        XCTAssertLessThan(filtered.tileCount, 12)
        XCTAssertEqual(filtered.pixel(x: 64, y: 4), Pixel(1, 1, 1, Float(36) / 255))
        XCTAssertEqual(filtered.pixel(x: width - 3, y: 4), selection.width == width
          ? Pixel(1, 1, 1, Float(36) / 255) : .white)
      }
    }
  }

  func testShiftedBlurMoreClearsAnImpulseThatRoundsToZero() throws {
    for depth in [PixelDepth.u8, .u16] {
      var document = try CraftDocument(width: 11, height: 11, depth: depth)
      var pixels = try Surface(width: 9, height: 9, depth: depth)
      pixels.setPixel(x: 4, y: 4, Pixel(1, 1, 1, depth == .u8 ? 1.0 / 255 : 2.0 / 65535))
      document.layers[0].content = .raster(pixels)
      document.layers[0].x = 3
      document.layers[0].y = -2
      try RasterFilterEngine.apply(RasterFilter(.blurMore), to: document.layers[0].id, in: &document)
      let layer = document.layers[0]
      XCTAssertEqual(layer.x, 3)
      XCTAssertEqual(layer.y, -2)
      guard case .raster(let filtered) = layer.content else { return XCTFail("Expected raster storage") }
      XCTAssertNil(try filtered.contentBounds())
      XCTAssertEqual(filtered.pixel(x: 4, y: 4), .clear)
    }
  }

  func testShiftedMaximumHDRSelectionAcrossBothAxesPreservesHiddenSamples() throws {
    let edge = Surface.maxDimension
    let outside = [(edge - 1, 64), (64, edge - 1), (edge - 1, edge - 1)]
    let hdr = Pixel(2, 0.5, 0.25, 1)
    var document = try CraftDocument(width: edge, height: edge, depth: .f32)
    var source = try Surface(width: edge, height: edge, depth: .f32, colorEncoding: .linearRGB)
    for (x, y) in [(64, 64)] + outside { source.setLinearPixel(x: x, y: y, hdr) }
    document.layers[0].content = .raster(source)
    document.layers[0].x = 1
    document.layers[0].y = 1
    let selection = IntRect(x: 0, y: 0, width: edge, height: edge)
    document.selection = selection
    let layerID = document.layers[0].id
    try RasterFilterEngine.apply(RasterFilter(.blurMore), to: layerID, in: &document)
    let layer = document.layers[0]
    XCTAssertEqual(layer.x, 1)
    XCTAssertEqual(layer.y, 1)
    XCTAssertEqual(document.selection, selection)
    guard case .raster(let output) = layer.content else { return XCTFail("Expected raster storage") }
    XCTAssertEqual(output.width, edge)
    XCTAssertEqual(output.height, edge)
    let diagonalAlpha: Float = 1 / 14
    let adjacent = Pixel(hdr.r, hdr.g, hdr.b, 2 * diagonalAlpha)
    XCTAssertEqual(output.linearPixel(x: 64, y: 64), adjacent)
    XCTAssertEqual(output.linearPixel(x: edge - 2, y: 64), adjacent)
    XCTAssertEqual(output.linearPixel(x: 64, y: edge - 2), adjacent)
    XCTAssertEqual(output.linearPixel(x: edge - 2, y: edge - 2), Pixel(hdr.r, hdr.g, hdr.b, diagonalAlpha))
    for (x, y) in outside { XCTAssertEqual(output.linearPixel(x: x, y: y), hdr) }
    XCTAssertEqual(output.linearPixel(x: edge / 2, y: edge / 2), Pixel(1, 1, 1, 0))
    XCTAssertLessThan(output.tileCount, edge / Surface.tileSide * 5)
  }

  func testBlurMorePreservesLockedFloat32AlphaThroughSoftCoverage() throws {
    let placements = [(11, 13, 0, 0), (11, 13, 1, -1), (Surface.maxDimension, 65, 0, 0)]
    let original = Pixel(0.9, 0, 0.1, 0.8)
    for (width, height, dx, dy) in placements {
      var document = try CraftDocument(width: width, height: height, depth: .f32)
      var surface = try Surface(width: width, height: height, depth: .f32, colorEncoding: .linearRGB)
      surface.setLinearPixel(x: 4, y: 6, original)
      surface.setLinearPixel(x: 5, y: 6, Pixel(0.1, 1, 0.2, 0.8))
      document.layers[0].content = .raster(surface)
      document.layers[0].x = dx
      document.layers[0].y = dy
      document.layers[0].protection = .transparency
      let selected = IntRect(x: 4 + dx, y: 6 + dy, width: 1, height: 1)
      let coverage = try SelectionMask.sampledCoverage(width: width, height: height, regions: [selected]) { _, _ in 102 }
      document.setCoverageSelection(coverage)
      let layerID = document.layers[0].id
      try RasterFilterEngine.apply(RasterFilter(.blurMore), to: layerID, in: &document)
      let layer = document.layers[0]
      guard case .raster(let output) = layer.content else { return XCTFail("Expected raster storage") }
      let result = output.linearPixel(x: 4 + dx - layer.x, y: 6 + dy - layer.y)
      XCTAssertEqual(result.a.bitPattern, original.a.bitPattern)
      XCTAssertNotEqual(result.r, original.r)
      XCTAssertEqual(document.selectionMask, coverage)
    }
  }

  private func surface(_ data: Data, bounds: [Int], depth: PixelDepth,
    encoding: SurfaceColorEncoding) throws -> Surface {
    let width = bounds[2] - bounds[0], height = bounds[3] - bounds[1]
    let sampleBytes = depth == .u8 ? 1 : depth == .u16 ? 2 : 4
    XCTAssertEqual(data.count, width * height * 4 * sampleBytes)
    var pixels = try Surface(width: width, height: height, depth: depth, colorEncoding: encoding)
    data.withUnsafeBytes { buffer in
      func sample(_ index: Int) -> Float {
        switch depth {
        case .u8: return Float(buffer[index]) / 255
        case .u16:
          return Float(UInt16(littleEndian: buffer.loadUnaligned(fromByteOffset: index * 2, as: UInt16.self))) / 65535
        case .f32:
          return Float(bitPattern: UInt32(littleEndian: buffer.loadUnaligned(fromByteOffset: index * 4, as: UInt32.self)))
        }
      }
      for y in 0..<height {
        for x in 0..<width {
          let i = 4 * (y * width + x)
          let pixel = Pixel(sample(i), sample(i + 1), sample(i + 2), sample(i + 3))
          if depth == .f32 { pixels.setLinearPixel(x: x, y: y, pixel) }
          else { pixels.setPixel(x: x, y: y, pixel) }
        }
      }
    }
    return pixels
  }
}
