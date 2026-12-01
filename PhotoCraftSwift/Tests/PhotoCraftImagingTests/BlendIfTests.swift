import Foundation
import PhotoCraftCore
@testable import PhotoCraftImaging
import XCTest

final class BlendIfTests: XCTestCase {
  private func fixture(_ name: String, extension ext: String) throws -> URL {
    try XCTUnwrap(Bundle.module.url(forResource: "Adobe-" + name, withExtension: ext,
      subdirectory: "Fixtures/OwnedBlendIf1009"))
  }

  private func savedSamples(_ surface: Surface, depth: PixelDepth) -> Data {
    var data = Data()
    for y in 0..<surface.height {
      for x in 0..<surface.width {
        let p = surface.pixel(x: x, y: y)
        if depth == .u16 {
          let rgb = NormalLayerComposite.whiteMattedRGB16(p)
          let alpha = UInt16((NormalLayerComposite.working(p.a, depth: .u16) * 65_535 + 16_384) / 32_768)
          for value in [rgb.x, rgb.y, rgb.z, alpha] {
            data.append(UInt8(value >> 8))
            data.append(UInt8(truncatingIfNeeded: value))
          }
        } else {
          let a = NormalLayerComposite.working(p.a, depth: .u8)
          for value in [p.r, p.g, p.b] {
            let v = NormalLayerComposite.working(value, depth: .u8)
            data.append(UInt8((v * a + 255 * (255 - a) + 127) / 255))
          }
          data.append(UInt8(a))
        }
      }
    }
    return data
  }

  func testPhotoshopSavedCompositeSamplesAndRegionalOutput() throws {
    for name in ["8-BothSplit-Gray-opaque-255", "8-BackdropSplit-Gray-partial-181", "8-Red-Color-opaque-255",
      "16-GrayAndRed-Color-opaque-255", "16-SourceSplit-Gray-partial-181"] {
      let d = try PSDCodec.read(fixture(name, extension: "psd"))
      XCTAssertEqual(d.layers.filter { $0.style?.blendIf != nil }.count, 1, name)
      let reference = try Data(contentsOf: fixture(name, extension: "rgba"))
      let full = try Renderer.composite(d)
      let rendered = savedSamples(full, depth: d.depth)
      XCTAssertEqual(rendered.count, reference.count, name)
      let stride = d.depth == .u8 ? 4 : 8
      let differing = zip(rendered, reference).enumerated().filter { $0.element.0 != $0.element.1 }
      let badPixels = Set(differing.map { $0.offset / stride }).count
      XCTAssertEqual(badPixels, 0, "\(name) differs at \(badPixels) pixels")
      let region = IntRect(x: 9, y: 13, width: 14, height: 12)
      let partial = try Renderer.composite(d, region: region)
      for y in region.y..<(region.y + region.height) {
        for x in region.x..<(region.x + region.width) {
          XCTAssertTrue(partial.pixel(x: x, y: y).hasSameBits(as: full.pixel(x: x, y: y)), name)
        }
      }
    }
  }

  func testFullOwnedIntegerAuditWhenSupplied() throws {
    guard let path = ProcessInfo.processInfo.environment["PHOTATO_BLEND_IF_INTEGER_AUDIT"] else { return }
    struct Reference: Decodable {
      let name: String
      let source: String
      let expected: Data
      let pixels: Int
    }
    let sources = try JSONDecoder().decode([Reference].self, from: Data(contentsOf: URL(fileURLWithPath: path)))
    XCTAssertEqual(sources.count, 49)
    var exactCases = 0, exactPixels = 0, testedPixels = 0
    for source in sources {
      let document = try PSDCodec.read(URL(fileURLWithPath: source.source))
      let output = savedSamples(try Renderer.composite(document), depth: document.depth)
      XCTAssertEqual(output.count, source.expected.count, source.name)
      let stride = document.depth == .u8 ? 4 : 8
      let differences = zip(output, source.expected).enumerated().filter { $0.element.0 != $0.element.1 }
      let count = source.pixels - Set(differences.map { $0.offset / stride }).count
      print("Blend If audit \(source.name) \(count)/\(source.pixels)")
      XCTAssertEqual(count, source.pixels, source.name)
      if count == source.pixels { exactCases += 1 }
      exactPixels += count
      testedPixels += source.pixels
    }
    print("Blend If integer audit \(exactCases)/\(sources.count) complete cases, \(exactPixels)/\(testedPixels) exact pixels")
  }

  func testPhotoshopRGB32CoverageAtSplitEndpointsAndAcrossColorSamples() throws {
    func alphaWords(_ surface: Surface) -> Data {
      var data = Data()
      for y in 0..<surface.height {
        for x in 0..<surface.width {
          var word = surface.linearPixel(x: x, y: y).a.bitPattern.bigEndian
          withUnsafeBytes(of: &word) { data.append(contentsOf: $0) }
        }
      }
      return data
    }
    for name in ["32-ColourGray", "32-EdgesGray", "32-EdgesRed", "32-WideColour"] {
      let doc = try PSDCodec.read(fixture(name, extension: "psd"))
      XCTAssertEqual(doc.depth, .f32)
      let target = try Data(contentsOf: fixture(name, extension: "alpha32"))
      let actual = alphaWords(try Renderer.composite(doc))
      XCTAssertEqual(actual.count, target.count, name)
      let errors = zip(actual, target).enumerated().filter { $0.element.0 != $0.element.1 }
      XCTAssertEqual(Set(errors.map { $0.offset / 4 }).count, 0, name)
      if name == "32-EdgesGray" {
        let reopened = try PSDCodec.read(PSDCodec.writeRasterLayers(doc, format: .psb))
        XCTAssertEqual(reopened.layers.last?.style?.blendIf, doc.layers.last?.style?.blendIf)
        XCTAssertEqual(alphaWords(try Renderer.composite(reopened)), target)
      }
    }
  }

  func testPosterizeReadsPhotoshopRangesAndKeepsBackdropAlpha() throws {
    let cases = ["Unrestricted-opaque", "Unrestricted-partial", "ThisRange-opaque", "ThisRange-partial",
      "UnderlyingRange-opaque", "BothRanges-opaque", "UnderlyingRange-partial", "BothRanges-partial"]
    for name in cases {
      let fixtureName = "8-Posterize-" + name
      let document = try PSDCodec.read(fixture(fixtureName, extension: "psd"))
      let top = try XCTUnwrap(document.layers.last)
      guard case .adjustment(.tonalSteps(let settings)) = top.content else { return XCTFail(name) }
      XCTAssertEqual(settings, TonalStepsAdjustment(kind: .posterize, level: 4), name)
      XCTAssertEqual(top.style?.blendIf != nil, !name.hasPrefix("Unrestricted"), name)
      let expected = try Data(contentsOf: fixture(fixtureName, extension: "rgba"))
      let merged = try Renderer.composite(document)
      let samples = savedSamples(merged, depth: .u8)
      XCTAssertEqual(samples.count, expected.count, name)
      let differing = zip(samples, expected).enumerated().filter { $0.element.0 != $0.element.1 }
      XCTAssertFalse(differing.contains { $0.offset % 4 == 3 }, "Backdrop alpha changed in \(name)")
      let exact = 4096 - Set(differing.map { $0.offset / 4 }).count
      print("Blend If adjustment audit \(name) \(exact)/4096")
      XCTAssertEqual(exact, 4096, name)
      let area = IntRect(x: 10, y: 6, width: 13, height: 19)
      let patch = try Renderer.composite(document, region: area)
      for y in area.y..<(area.y + area.height) {
        for x in area.x..<(area.x + area.width) {
          XCTAssertTrue(patch.pixel(x: x, y: y).hasSameBits(as: merged.pixel(x: x, y: y)), name)
        }
      }
      if name == "BothRanges-opaque" {
        for format in PSDFileFormat.allCases {
          let reopened = try PSDCodec.read(PSDCodec.writeRasterLayers(document, format: format))
          XCTAssertEqual(reopened.layers.last?.style?.blendIf, top.style?.blendIf)
          XCTAssertEqual(savedSamples(try Renderer.composite(reopened), depth: .u8), samples)
        }
      }
    }
  }

  func testAdjustmentHoldoutWhenSupplied() throws {
    guard let path = ProcessInfo.processInfo.environment["PHOTATO_BLEND_IF_ADJUSTMENT_HOLDOUT"] else { return }
    struct Reference: Decodable {
      let name: String
      let source: String
      let expected: Data
      let pixels: Int
    }
    let sources = try JSONDecoder().decode([Reference].self, from: Data(contentsOf: URL(fileURLWithPath: path)))
    XCTAssertEqual(sources.count, 8)
    for entry in sources {
      let d = try PSDCodec.read(URL(fileURLWithPath: entry.source))
      XCTAssertNotNil(d.layers.last?.style?.blendIf, entry.name)
      let rgb = savedSamples(try Renderer.composite(d), depth: d.depth)
      XCTAssertEqual(rgb.count, entry.expected.count, entry.name)
      let stride = d.depth == .u8 ? 4 : 8
      let differences = zip(rgb, entry.expected).enumerated().filter { $0.element.0 != $0.element.1 }
      let alphaDifferences = Set(differences.filter { $0.offset % stride >= stride * 3 / 4 }.map { $0.offset / stride }).count
      let count = entry.pixels - Set(differences.map { $0.offset / stride }).count
      print("Blend If adjustment holdout \(entry.name) \(count)/\(entry.pixels) alpha differences \(alphaDifferences)")
      XCTAssertEqual(alphaDifferences, 0, entry.name)
      XCTAssertEqual(count, entry.pixels, entry.name)
    }
  }

  func testBothRangesOnVariableTranslucencyAndLayerOpacityMatchPhotoshop() throws {
    for depth in [8, 16] {
      for name in ["Green-Full-255", "Gray-Partial-255", "Red-Full-137", "Green-Partial-137",
        "GrayRed-Full-255", "Red-Full-181"] {
        let fixtureName = "Translucent-\(depth)-" + name
        let d = try PSDCodec.read(fixture(fixtureName, extension: "psd"))
        let expected = try Data(contentsOf: fixture(fixtureName, extension: "rgba"))
        let merged = try Renderer.composite(d)
        let samples = savedSamples(merged, depth: d.depth)
        XCTAssertEqual(samples.count, expected.count, fixtureName)
        let stride = depth == 8 ? 4 : 8
        let differing = zip(samples, expected).enumerated().filter { $0.element.0 != $0.element.1 }
        let badPixels = Set(differing.map { $0.offset / stride }).count
        XCTAssertEqual(badPixels, 0, fixtureName)
        print("Blend If translucent audit \(fixtureName) \(4096 - badPixels)/4096")
        if name == "Green-Partial-137" {
          let patch = IntRect(x: 18, y: 11, width: 20, height: 21)
          let edited = try Renderer.composite(d, region: patch)
          for y in patch.y..<(patch.y + patch.height) {
            for x in patch.x..<(patch.x + patch.width) {
              XCTAssertTrue(edited.pixel(x: x, y: y).hasSameBits(as: merged.pixel(x: x, y: y)), fixtureName)
            }
          }
          let reopened = try PSDCodec.read(PSDCodec.writeRasterLayers(d, format: .psb))
          XCTAssertEqual(reopened.layers.last?.style?.blendIf, d.layers.last?.style?.blendIf)
          XCTAssertEqual(savedSamples(try Renderer.composite(reopened), depth: d.depth), expected)
        }
      }
    }
  }

  func testFloat32NormalRangesMatchPhotoshopInFullAndRegionalComposites() throws {
    let fixtureRoot = "Fixtures/OwnedFloat32BlendIf1010"
    struct Reference: Decodable {
      let name: String
      let operation: String
    }
    let provenance = try XCTUnwrap(Bundle.module.url(forResource: "provenance", withExtension: "json",
      subdirectory: fixtureRoot))
    let references = try JSONDecoder().decode([Reference].self, from: Data(contentsOf: provenance))
    XCTAssertEqual(references.count, 27)
    let region = IntRect(x: 12, y: 48, width: 17, height: 9)
    for reference in references {
      let name = reference.name
      let range = reference.operation
      let layered = try XCTUnwrap(Bundle.module.url(forResource: "Adobe-" + name, withExtension: "psd",
        subdirectory: fixtureRoot))
      let stamped = try XCTUnwrap(Bundle.module.url(forResource: "Stamp-" + name, withExtension: "rgba32",
        subdirectory: fixtureRoot))
      let expected = try Data(contentsOf: stamped)
      let document = try PSDCodec.read(layered)
      XCTAssertEqual(document.depth, .f32, name)
      XCTAssertEqual(document.layers.last?.style?.blendIf != nil, range != "NoRanges", name)
      XCTAssertEqual(expected.count, document.width * document.height * 16, name)
      let full = try Renderer.composite(document)
      let patch = try Renderer.composite(document, region: region)
      let sparse = try XCTUnwrap(SparseCanvasRenderer.composite(document))
      let reopened = range == "BothRanges"
        ? try PSDCodec.read(PSDCodec.writeRasterLayers(document, format: .psb)) : nil
      let resaved = try reopened.map { try Renderer.composite($0) }
      if let reopened {
        XCTAssertEqual(reopened.layers.last?.style?.blendIf, document.layers.last?.style?.blendIf, name)
      }
      func matches(_ actual: Pixel, at x: Int, _ y: Int) -> Bool {
        let offset = (y * document.width + x) * 16
        return expected.withUnsafeBytes { bytes in
          func word(_ band: Int) -> UInt32 {
            UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: offset + band * 4, as: UInt32.self))
          }
          guard actual.a.bitPattern == word(3) else { return false }
          return actual.a == 0 || (actual.r.bitPattern == word(0)
            && actual.g.bitPattern == word(1) && actual.b.bitPattern == word(2))
        }
      }
      var fullFailures = 0, patchFailures = 0, sparseFailures = 0, savedFailures = 0
      for y in 0..<document.height {
        for x in 0..<document.width {
          if !matches(full.linearPixel(x: x, y: y), at: x, y) { fullFailures += 1 }
          if region.contains(x, y), !matches(patch.linearPixel(x: x, y: y), at: x, y) { patchFailures += 1 }
          if !matches(sparse.linearPixel(x: x, y: y), at: x, y) { sparseFailures += 1 }
          if let resaved, !matches(resaved.linearPixel(x: x, y: y), at: x, y) { savedFailures += 1 }
        }
      }
      XCTAssertEqual(fullFailures, 0, "\(name) full")
      XCTAssertEqual(patchFailures, 0, "\(name) region")
      XCTAssertEqual(sparseFailures, 0, "\(name) sparse")
      XCTAssertEqual(savedFailures, 0, "\(name) PSB")
      if range == "BothRanges" {
        let originalPSD = try Data(contentsOf: layered)
        let savedPSD = try PSDCodec.writeRasterLayers(document)
        let originalWords = try rgb32MergedPlanes(originalPSD, width: document.width, height: document.height)
        let savedWords = try rgb32MergedPlanes(savedPSD, width: document.width, height: document.height)
        XCTAssertEqual(zip(originalWords, savedWords).filter { $0 != $1 }.count, 0, "\(name) PSD merged")
      }
    }
  }

  private func rgb32MergedPlanes(_ data: Data, width: Int, height: Int) throws -> [UInt8] {
    var reader = PSDReader(data: data)
    _ = try reader.bytes(12)
    let channels = try reader.u16()
    _ = try reader.bytes(12)
    for _ in 0..<3 { _ = try reader.section() }
    XCTAssertTrue(channels == 3 || channels == 4)
    var samples = try PSDChannelCodec.decode(reader.bytes(reader.remaining),
      width: width, height: height, depth: 32, channels: channels)
    if channels == 3 {
      for _ in 0..<(width * height) { samples.append(contentsOf: [0x3f, 0x80, 0, 0]) }
    }
    return samples
  }

  func testMaximumCanvasBlendIfSkipsImplicitTiles() throws {
    let side = 300_000
    let background = Pixel(0.2, 0.5, 0.7)
    let visible = Pixel(0.8, 0.3, 0.1)
    var document = try CraftDocument(width: side, height: side, depth: .u8)
    document.layers[0].content = .raster(try Surface(width: side, height: side, fill: background))
    var upper = try Surface(width: side, height: side, fill: Pixel(0.1, 0.5, 0.4))
    upper.setPixel(x: side - 1, y: side - 1, visible)
    var layer = Layer(name: "Large Blend If", content: .raster(upper))
    var style = LayerStyle(), settings = BlendIfSettings()
    settings[.red] = BlendIfBand(thisLayer: BlendIfRange(blackStart: 128, blackEnd: 128))
    style.blendIf = settings
    layer.style = style
    document.layers.append(layer)
    document.activeLayerID = layer.id
    let result = try Renderer.composite(document)
    XCTAssertEqual(result.width, side)
    XCTAssertEqual(result.height, side)
    XCTAssertEqual(result.tileCount, 1)
    XCTAssertTrue(result.pixel(x: 0, y: 0).hasSameBits(as: background.quantized(.u8)))
    XCTAssertTrue(result.pixel(x: side - 1, y: side - 1).hasSameBits(as: visible.quantized(.u8)))
    let patch = try Renderer.composite(document, region: IntRect(x: side - 2, y: side - 2, width: 2, height: 2))
    XCTAssertTrue(patch.pixel(x: side - 1, y: side - 1).hasSameBits(as: result.pixel(x: side - 1, y: side - 1)))
  }

  func testPSDPSBAndIndexedArchiveRetainEditableRanges() throws {
    let d = try PSDCodec.read(fixture("8-BothSplit-Gray-opaque-255", extension: "psd"))
    let style = try XCTUnwrap(d.layers.last?.style?.blendIf)
    XCTAssertNotEqual(style[.gray].thisLayer, .full)
    XCTAssertNotEqual(style[.gray].underlyingLayer, .full)
    XCTAssertEqual(d.minimumArchiveVersion, 127)
    let indexed = try NativeArchive.decode(NativeArchive.encode(d))
    XCTAssertEqual(indexed.layers.last?.style?.blendIf, style)
    let reference = try Renderer.composite(d).rgbaData(depth: d.depth)
    for format in PSDFileFormat.allCases {
      let reopened = try PSDCodec.read(PSDCodec.writeRasterLayers(d, format: format))
      XCTAssertEqual(reopened.layers.last?.style?.blendIf, style)
      XCTAssertEqual(try Renderer.composite(reopened).rgbaData(depth: d.depth), reference)
    }
  }

  func testMalformedAndUnsupportedBlendingRangesReject() throws {
    let neutral = Data([0, 0, 255, 255, 0, 0, 255, 255])
    XCTAssertNil(try PSDBlendIf.read(Data(), mode: .rgb))
    XCTAssertNil(try PSDBlendIf.read(neutral, mode: .rgb))
    XCTAssertThrowsError(try PSDBlendIf.read(neutral.dropLast(), mode: .rgb))
    let active = Data([20, 40, 180, 220, 30, 80, 200, 240])
    let settings = try XCTUnwrap(PSDBlendIf.read(active, mode: .rgb))
    XCTAssertEqual(PSDBlendIf.write(settings), active + neutral + neutral + neutral)
    XCTAssertThrowsError(try PSDBlendIf.read(active, mode: .grayscale))
    XCTAssertThrowsError(try PSDBlendIf.read(neutral + neutral + neutral + neutral + active, mode: .rgb))
    XCTAssertThrowsError(try PSDBlendIf.read(Data([20, 40, 18, 220, 30, 80, 200, 240]), mode: .rgb))
  }
}
