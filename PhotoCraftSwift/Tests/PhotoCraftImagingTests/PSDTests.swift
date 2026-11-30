import CoreGraphics
import CryptoKit
import ImageIO
import PhotoCraftCore
import XCTest

@testable import PhotoCraftImaging

final class PSDTests: XCTestCase {
  func fixture() throws -> CraftDocument {
    var d = try CraftDocument(width: 8, height: 6)
    let base = Layer(
      name: "Base", content: .raster(try Surface(width: 8, height: 6, fill: Pixel(0.2, 0.3, 0.4))))
    var top = Layer(
      name: "日本語 Ink",
      content: .raster(try Surface(width: 3, height: 2, fill: Pixel(0.9, 0.1, 0.3, 0.7))))
    top.x = 2
    top.y = 1
    top.opacity = 0.6
    top.blendMode = .multiply
    d.layers = [base, top]
    d.activeLayerID = top.id
    return d
  }
  func testLayeredPSDRoundTrip() throws {
    let original = try fixture()
    let data = try PSDCodec.writeRasterLayers(original)
    let decoded = try PSDCodec.read(data)
    XCTAssertEqual(decoded.layers.map(\.name), original.layers.map(\.name))
    XCTAssertEqual(decoded.layers[1].x, 2)
    XCTAssertEqual(decoded.layers[1].blendMode, .multiply)
    let a = try Renderer.composite(original)
    let b = try Renderer.composite(decoded)
    for y in 0..<6 {
      for x in 0..<8 {
        let p = a.pixel(x: x, y: y)
        let q = b.pixel(x: x, y: y)
        XCTAssertEqual(p.r, q.r, accuracy: 0.006)
        XCTAssertEqual(p.g, q.g, accuracy: 0.006)
        XCTAssertEqual(p.b, q.b, accuracy: 0.006)
      }
    }
  }
  func testExportOpensInIndependentApplePSDDecoder() throws {
    let original = try fixture()
    let data = try PSDCodec.writeRasterLayers(original)
    let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
    let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
    XCTAssertEqual(image.width, 8)
    XCTAssertEqual(image.height, 6)
    let actual = try RasterIO.surface(image)
    let expected = try Renderer.composite(original)
    XCTAssertEqual(actual.pixel(x: 3, y: 2).r, expected.pixel(x: 3, y: 2).r, accuracy: 0.008)
  }
  func testPackBitsAndMalformedRuns() throws {
    XCTAssertEqual(
      try PSDCodec.decodePackBits(Data([2, 10, 20, 30, 254, 7]), expected: 6),
      [10, 20, 30, 7, 7, 7])
    XCTAssertEqual(try PSDCodec.decodePackBits(Data([128, 0, 9]), expected: 1), [9])
    for bytes: [UInt8] in [[], [3, 1, 2], [250, 1], [0], [0, 1, 99]] {
      XCTAssertThrowsError(try PSDCodec.decodePackBits(Data(bytes), expected: 1))
    }
  }
  func testTruncatedPSDAndUnsupportedLayersReject() throws {
    let data = try PSDCodec.writeRasterLayers(fixture())
    for n in [0, 4, 26, 60, data.count / 2, data.count - 1] {
      XCTAssertThrowsError(try PSDCodec.read(data.prefix(n)))
    }
    var bad = data
    bad[5] = 2
    XCTAssertThrowsError(try PSDCodec.read(bad))
    bad = data
    bad[23] = 16
    XCTAssertThrowsError(try PSDCodec.read(bad))
    var rich = try CraftDocument(width: 8, height: 6)
    rich.layers.append(Layer(name: "Type", content: .text(TextContent(text: "Rich"))))
    let reopened = try PSDCodec.read(PSDCodec.writeRasterLayers(rich))
    guard case .text(let type) = reopened.layers.last?.content else { return XCTFail("Type was flattened") }
    XCTAssertEqual(type.text, "Rich")
    rich.layers.append(Layer(name: "Ellipse", content: .shape(ShapeContent(kind: .ellipse, width: 4, height: 4, color: .black))))
    let shapes = try PSDCodec.read(PSDCodec.writeRasterLayers(rich))
    XCTAssertEqual(shapes.layers.last?.shape?.editableDefinition.components.first?.geometry.kind, .ellipse)
    let triangle = ShapeDefinition(geometry: .init(kind: .triangle, width: 4, height: 4))
    try Command.shape(.create("Unsupported triangle", triangle, .identity)).apply(to: &rich)
    XCTAssertThrowsError(try PSDCodec.writeRasterLayers(rich)) { error in
      guard case CraftError.unsupported = error else { return XCTFail("Expected unsupported shape export, received \(error)") }
    }
  }
}
extension PSDTests {
  func testDeterministicMutationCorpusDoesNotTrap() throws {
    let valid = try PSDCodec.writeRasterLayers(fixture())
    var seed: UInt64 = 0x504344
    for _ in 0..<200 {
      seed = seed &* 6_364_136_223_846_793_005 &+ 1
      var data = valid
      let position = Int(seed % UInt64(data.count))
      data[position] ^= UInt8(truncatingIfNeeded: seed >> 32)
      do {
        let doc = try PSDCodec.read(data)
        try doc.validate()
      } catch { /* Rejection is expected for corrupt fields. */  }
    }
  }
}

extension PSDTests {
  func testPhotoshop2026AuthoredMaskFixtureMatchesItsMergedImage() throws {
    let url = try XCTUnwrap(
      Bundle.module.url(
        forResource: "photoshop-mask-raster", withExtension: "psd", subdirectory: "Fixtures"))
    let data = try Data(contentsOf: url)
    let d = try PSDCodec.read(data)
    XCTAssertEqual(d.layers.map(\.name), ["Background", "Background copy", "Shape 1"])
    let mask = try XCTUnwrap(d.layers[1].mask)
    XCTAssertEqual(mask.width, 71)
    XCTAssertEqual(mask.height, 57)
    XCTAssertEqual(d.layers[1].maskCoordinateTransform, .translation(23, 10))
    let composite = try Renderer.composite(d)
    let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
    let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
    let expected = try RasterIO.surface(image)
    var maxError: Float = 0
    for y in 0..<d.height {
      for x in 0..<d.width {
        let p = composite.pixel(x: x, y: y)
        let q = expected.pixel(x: x, y: y)
        maxError = max(maxError, abs(p.r - q.r), abs(p.g - q.g), abs(p.b - q.b), abs(p.a - q.a))
      }
    }
    XCTAssertLessThanOrEqual(maxError, 2.0 / 255)
  }
  func testMaskExportRoundTripKeepsPropertiesAndEditableChannel() throws {
    var d = try fixture()
    d.layers[1].mask = try Surface(width: 2, height: 1, fill: .black)
    d.layers[1].mask?.setPixel(x: 0, y: 0, .white)
    var p = MaskProperties()
    p.transform = .translation(1, -1)
    p.density = 128.0 / 255
    p.feather = 1.5
    p.linked = false
    p.enabled = false
    p.outside = 1
    d.layers[1].maskProperties = p
    d.layers[1].sourceTags = ["lclr": Data(repeating: 0, count: 8)]
    let result = try PSDCodec.read(PSDCodec.writeRasterLayers(d))
    XCTAssertEqual(result.layers[1].maskProperties, p)
    XCTAssertEqual(result.layers[1].mask?.pixel(x: 0, y: 0), .white)
    XCTAssertEqual(result.layers[1].mask?.pixel(x: 1, y: 0), .black)
    XCTAssertEqual(result.layers[1].sourceTags?["lclr"], d.layers[1].sourceTags?["lclr"])
    d.layers[1].maskProperties?.enabled = true
    let data = try PSDCodec.writeRasterLayers(d)
    let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
    let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
    let actual = try RasterIO.surface(image)
    let expected = try Renderer.composite(d)
    XCTAssertEqual(actual.pixel(x: 3, y: 1).r, expected.pixel(x: 3, y: 1).r, accuracy: 0.008)
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    try data.write(to: root.appendingPathComponent("artifacts/native-mask-export.psd"))
  }
  func testMaskMetadataFromIndependentFilesBothParameterOrders() throws {
    func data(_ hex: String) -> Data {
      Data(
        stride(from: 0, to: hex.count, by: 2).map { i in
          UInt8(
            hex[
              hex.index(hex.startIndex, offsetBy: i)..<hex.index(hex.startIndex, offsetBy: i + 2)],
            radix: 16)!
        })
    }
    // Exact sections from pinned psd-tools mask-density-layermask and layer_mask_data.
    let density = try XCTUnwrap(
      PSDMaskRecord.read(data("0000001900000001000000210000001800100140")))
    XCTAssertEqual(density.density, 64)
    XCTAssertEqual(density.bounds.x, 1)
    XCTAssertEqual(density.bounds.height, 8)
    let complex = try XCTUnwrap(
      PSDMaskRecord.read(
        data(
          "0000008d0000000c000000bf000000bc001800ff0000009200000024000000ba000000aa0bbf400800000000000040000000000000000000"
        )))
    XCTAssertEqual(complex.density, 191)
    XCTAssertEqual(complex.feather, 3)
    XCTAssertEqual(complex.vectorFeather, 2)
    XCTAssertEqual(complex.real?.bounds.x, 36)
    // The published format puts parameters before the real-mask fields.
    let realFirst = data(
      "0000008d0000000c000000bf000000bc001800ff0000009200000024000000ba000000aa0bbf400800000000000040000000000000000000"
    )
    let reordered =
      Data(realFirst.prefix(18)) + realFirst.subdata(in: 36..<realFirst.count - 2)
      + realFirst.subdata(in: 18..<36) + realFirst.suffix(2)
    let parameterFirst = try XCTUnwrap(PSDMaskRecord.read(reordered))
    XCTAssertEqual(parameterFirst.feather, complex.feather)
    XCTAssertEqual(parameterFirst.density, complex.density)
    XCTAssertEqual(parameterFirst.real?.bounds.x, complex.real?.bounds.x)
    let noReal = try XCTUnwrap(
      PSDMaskRecord.read(
        data("00000000000000000000010000000100ff100e4008000000000000bf4018000000000000")))
    XCTAssertNil(noReal.real)
    XCTAssertEqual(noReal.feather, 3)
    XCTAssertEqual(noReal.vectorDensity, 191)
    XCTAssertEqual(noReal.vectorFeather, 6)
    XCTAssertThrowsError(try PSDMaskRecord.read(data("00000000000000000000010000000100ff100e4008")))
  }
}

extension PSDTests {
  func testPhotoshopResavedFeatherAndDensityComposite() throws {
    let url = try XCTUnwrap(
      Bundle.module.url(
        forResource: "photoshop-mask-feather", withExtension: "psd", subdirectory: "Fixtures"))
    let data = try Data(contentsOf: url)
    let d = try PSDCodec.read(data)
    XCTAssertEqual(d.layers.map(\.name), ["Base", "日本語 Ink"])
    XCTAssertEqual(d.layers[1].effectiveMaskProperties.feather, 1.5)
    XCTAssertEqual(d.layers[1].effectiveMaskProperties.density, 128.0 / 255, accuracy: 1.0 / 255)
    XCTAssertFalse(d.layers[1].effectiveMaskProperties.linked)
    let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
    let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
    let expected = try RasterIO.surface(image)
    let actual = try Renderer.composite(d)
    var maximum: Float = 0
    for y in 0..<d.height {
      for x in 0..<d.width {
        let p = actual.pixel(x: x, y: y)
        let q = expected.pixel(x: x, y: y)
        maximum = max(maximum, abs(p.r - q.r), abs(p.g - q.g), abs(p.b - q.b), abs(p.a - q.a))
      }
    }
    XCTAssertLessThanOrEqual(maximum, 2.0 / 255)
  }
}

extension PSDTests {
  func testLinkedFeatheredScaleStoresDesktopMaskSamplesInPSDAndPSB() throws {
    // Independent Photoshop 27.2.0 Free Transform captures used Bicubic, the
    // raster center, and 75% by 125% or 143% by 58% with an offset white mask.
    let cases: [(scale: (Double, Double), size: (Int, Int), offset: (Double, Double),
      outside: Float, raster: IntRect, mask: IntRect, maskHash: String, rasterHash: String)] = [
      ((0.75, 1.25), (89, 75), (-4, -4), 0,
        .init(x: 45, y: 33, width: 61, height: 84), .init(x: 42, y: 28, width: 67, height: 94),
        "e10800c1400de973d69e6bdbb7a4b33aa24ee559fa408b447a34a449f36dbc17",
        "9c029868e369cae8a6e98e0a1634e71a83390bbc3e84b3a735f36a0129c20e67"),
      ((1.43, 0.58), (64, 98), (14, -17), 1,
        .init(x: 18, y: 55, width: 116, height: 39), .init(x: 38, y: 45, width: 92, height: 57),
        "c13bb77ed67d69cc8c8c5fd71ad7cb7713ce61c997ed2a7e02ffc5d05e89ae63",
        "58ee3e69d506f0a9f31a48258706559e8b0d2ba71bf354cc24e17fc3012b847f"),
    ]
    for test in cases {
      let original = try ownedMaskedRaster(size: test.size, offset: test.offset, outside: test.outside)
      let layer = original.layers[0]
      var transformed = original
      let matrix = Transform2D.translation(75.5, 74.5)
        * .scale(test.scale.0, test.scale.1) * .translation(-75.5, -74.5)
      try Command.transformLayers(.init(layerIDs: [layer.id], matrix: matrix,
        interpolation: .bicubic)).apply(to: &transformed)

      let result = try XCTUnwrap(transformed.layers.first)
      XCTAssertEqual(result.x, test.raster.x)
      XCTAssertEqual(result.y, test.raster.y)
      XCTAssertEqual(result.maskCoordinateTransform, .translation(Double(test.mask.x), Double(test.mask.y)))
      let bounds = IntRect(x: 54, y: 61, width: 41, height: 29)
      let visibleLayer = try DocumentGeometry.transformedLayerViewport(layer, by: .init(matrix),
        in: original, region: bounds, method: .bicubic)
      var preview = original
      preview.layers = [visibleLayer]
      let rendered = try Renderer.composite(transformed, region: bounds).rgbaData(depth: .u8)
      XCTAssertEqual(try Renderer.composite(preview, region: bounds).rgbaData(depth: .u8), rendered)

      for format in [PSDFileFormat.psd, .psb] {
        let reopened = try PSDCodec.read(PSDCodec.writeRasterLayers(transformed, format: format))
        let output = try XCTUnwrap(reopened.layers.first)
        XCTAssertEqual(output.maskProperties, result.maskProperties)
        XCTAssertEqual(output.maskCoordinateTransform, result.maskCoordinateTransform)
        XCTAssertEqual(output.effectiveMaskProperties.feather, 3.5)
        XCTAssertEqual(output.effectiveMaskProperties.outside, test.outside)
        XCTAssertTrue(output.effectiveMaskProperties.linked)
        let channel = try XCTUnwrap(output.mask)
        XCTAssertEqual(channel.width, test.mask.width)
        XCTAssertEqual(channel.height, test.mask.height)
        let rgba = try channel.rgbaData(depth: .u8)
        let gray = Data(stride(from: 0, to: rgba.count, by: 4).map { rgba[$0] })
        func digest(_ data: Data) -> String {
          SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        }
        XCTAssertEqual(digest(gray), test.maskHash)
        guard case let .raster(raster) = output.content else {
          return XCTFail("Expected editable pixel layer")
        }
        XCTAssertEqual(raster.width, test.raster.width)
        XCTAssertEqual(raster.height, test.raster.height)
        XCTAssertEqual(try digest(raster.rgbaData(depth: .u8)), test.rasterHash)
        XCTAssertEqual(try Renderer.composite(reopened, region: bounds).rgbaData(depth: .u8), rendered)
      }
    }
  }
  func testLinkedFeatheredQuarterTurnKeepsTheDesktopSamplesAndEditableMask() throws {
    let original = try ownedMaskedRaster(size: (89, 75), offset: (-4, -4), outside: 0)
    let layer = original.layers[0]
    let rotation = Transform2D.translation(75.5, 74.5)
      * .rotation(90) * .translation(-75.5, -74.5)
    var result = original
    try Command.transformLayers(.init(layerIDs: [layer.id], matrix: rotation,
      interpolation: .bicubic)).apply(to: &result)
    let region = IntRect(x: 49, y: 42, width: 46, height: 51)
    var preview = original
    preview.layers = [try DocumentGeometry.transformedLayerViewport(layer, by: .init(rotation),
      in: original, region: region, method: .bicubic)]
    let committed = try Renderer.composite(result, region: region).rgbaData(depth: .u8)
    XCTAssertEqual(try Renderer.composite(preview, region: region).rgbaData(depth: .u8), committed)
    func sha(_ data: Data) -> String {
      SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    for format in [PSDFileFormat.psd, .psb] {
      let document = try PSDCodec.read(PSDCodec.writeRasterLayers(result, format: format))
      let stored = try XCTUnwrap(document.layers.first)
      XCTAssertEqual(stored.x, 42)
      XCTAssertEqual(stored.y, 34)
      XCTAssertEqual(stored.maskCoordinateTransform, .translation(38, 30))
      XCTAssertEqual(stored.effectiveMaskProperties.feather, 3.5)
      XCTAssertTrue(stored.effectiveMaskProperties.linked)
      let mask = try XCTUnwrap(stored.mask)
      XCTAssertEqual(mask.width, 75)
      XCTAssertEqual(mask.height, 89)
      let rgba = try mask.rgbaData(depth: .u8)
      let gray = Data(stride(from: 0, to: rgba.count, by: 4).map { rgba[$0] })
      XCTAssertEqual(sha(gray), "00f23c5621df593755562f7613411a1e0725bb33943db255175cfe9cd1bb2349")
      guard case let .raster(raster) = stored.content else {
        return XCTFail("Expected an editable raster layer")
      }
      XCTAssertEqual(raster.width, 67)
      XCTAssertEqual(raster.height, 81)
      XCTAssertEqual(try sha(raster.rgbaData(depth: .u8)),
        "0d34fec66d2ec9656c501aa67f6e620a3218e5e5c320959fb25c1fd4971d3db7")
      XCTAssertEqual(try Renderer.composite(document, region: region).rgbaData(depth: .u8), committed)
    }
  }

  func testLegacyFeatheredQuarterTurnExportsTheSameMaskAndCompositeAsACommittedTurn() throws {
    let original = try ownedMaskedRaster(size: (89, 75), offset: (-4, -4), outside: 0)
    let layer = original.layers[0]
    let rotation = Transform2D.translation(75.5, 74.5)
      * .rotation(90) * .translation(-75.5, -74.5)
    var expected = original
    try Command.transformLayers(.init(layerIDs: [layer.id], matrix: rotation,
      interpolation: .bicubic)).apply(to: &expected)

    var before = expected
    var properties = layer.effectiveMaskProperties
    properties.transform = try before.layers[0].coordinateTransform.inverted() * rotation * layer.maskCoordinateTransform
    before.layers[0].mask = layer.mask
    before.layers[0].maskProperties = properties
    let archive = try NativeArchive.encode(before)
    let legacy = try NativeArchive.decode(archive)
    XCTAssertEqual(legacy.layers[0].mask?.width, 89)
    XCTAssertEqual(legacy.layers[0].mask?.height, 75)
    XCTAssertEqual(legacy.layers[0].maskCoordinateTransform.a, 0)
    XCTAssertEqual(legacy.layers[0].maskCoordinateTransform.b, 1)

    for format in [PSDFileFormat.psd, .psb] {
      let reference = try PSDCodec.writeRasterLayers(expected, compression: .raw, format: format)
      let exported = try PSDCodec.writeRasterLayers(legacy, compression: .raw, format: format)
      XCTAssertEqual(exported, reference)
      let reopened = try PSDCodec.read(exported)
      let stored = reopened.layers[0]
      XCTAssertEqual(stored.mask, expected.layers[0].mask)
      XCTAssertEqual(stored.maskCoordinateTransform, .translation(38, 30))
      XCTAssertEqual(stored.effectiveMaskProperties.feather, 3.5)
      XCTAssertTrue(stored.effectiveMaskProperties.linked)
    }
    XCTAssertEqual(try PSDCodec.writeEmbeddedSmartObject(legacy), try PSDCodec.writeEmbeddedSmartObject(expected))
    XCTAssertEqual(try NativeArchive.decode(archive), legacy)
    XCTAssertEqual(legacy, before)
  }

  private func ownedMaskedRaster(size: (Int, Int), offset: (Double, Double), outside: Float) throws -> CraftDocument {
    let source = try Surface(width: 81, height: 67).compositingPixels(
      in: .init(x: 0, y: 0, width: 81, height: 67)
    ) { x, y, _ in
      Pixel(Float((x * 3 + y * 19) % 51) / 50, Float((x * 23 + y * 11) % 37) / 36,
        Float((x * 43 + y * 7) % 89) / 88, Float((x + y) % 13 + 7) / 19)
    }
    let mask = try Surface(width: size.0, height: size.1).compositingPixels(
      in: .init(x: 0, y: 0, width: size.0, height: size.1)
    ) { x, y, _ in
      let gray = Float((x * 11 + y * 19) % 47 + 4) / 51
      return Pixel(gray, gray, gray)
    }
    var layer = Layer(name: "Owned transform pattern", content: .raster(source))
    layer.x = 35
    layer.y = 41
    layer.mask = mask
    var properties = MaskProperties()
    properties.transform = .translation(offset.0, offset.1)
    properties.outside = outside
    properties.feather = 3.5
    layer.maskProperties = properties
    var original = try CraftDocument(width: 192, height: 174)
    original.layers = [layer]
    original.activeLayerID = layer.id
    return original
  }

}
