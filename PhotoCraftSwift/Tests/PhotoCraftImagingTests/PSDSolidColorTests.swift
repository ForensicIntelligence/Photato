import CoreGraphics
import ImageIO
import PhotoCraftCore
import XCTest

@testable import PhotoCraftImaging

final class PSDSolidColorTests: XCTestCase {
  static var root: URL {
    URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent()
  }
  func fixture(_ depth: PixelDepth) throws -> CraftDocument {
    var d = try CraftDocument(width: 64, height: 48, depth: depth)
    var fill = Layer(name: "Editable blue", content: .fill(Pixel(0.2, 0.4, 0.8)))
    fill.vectorMask = VectorMask(
      path: VectorPath(components: [
        PathComponent(
          knots: [
            PathPoint(8, 8), PathPoint(48, 8), PathPoint(48, 36), PathPoint(8, 36),
          ].map { PathKnot($0) }, closed: true)
      ]))
    var top = Layer(name: "Editable red", content: .fill(Pixel(0.8, 0.2, 0.1)))
    top.mask = try Surface(width: 12, height: 16, depth: depth, fill: .white)
    top.maskProperties = MaskProperties()
    top.maskProperties?.transform = .translation(50, 10)
    top.maskProperties?.outside = 0
    d.layers = [
      Layer(
        name: "White",
        content: .raster(try Surface(width: 64, height: 48, depth: depth, fill: .white))), fill,
      top,
    ]
    d.activeLayerID = top.id
    return d
  }
  func testSolidFillPSDAtAllDepthsRetainsEditableColorAndMasks() throws {
    for depth in PixelDepth.allCases {
      let d = try fixture(depth)
      let data = try PSDCodec.writeRasterLayers(d)
      let imported = try PSDCodec.read(data)
      for i in [1, 2] {
        guard case .fill(let color) = d.layers[i].content else { return XCTFail("Expected fill") }
        // Float PSD stores linear color; the native encoded representation rounds on transfer.
        let expectedColor = depth == .f32 ? SRGBTransfer.encoded(SRGBTransfer.linear(color)) : color
        XCTAssertEqual(imported.layers[i].content, .fill(expectedColor))
      }
      XCTAssertEqual(imported.layers[2].maskCoordinateTransform, .translation(50, 10))
      XCTAssertNotNil(imported.layers[1].vectorMask)
      let expected = try Renderer.composite(d)
      let actual = try Renderer.composite(imported)
      for y in 0..<d.height {
        for x in 0..<d.width {
          XCTAssertEqual(actual.pixel(x: x, y: y), expected.pixel(x: x, y: y))
        }
      }
      let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
      let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
      XCTAssertEqual(image.width, d.width)
      let independent = try RasterIO.surface(image, depth: depth)
      XCTAssertEqual(
        independent.pixel(x: 15, y: 15).b, expected.pixel(x: 15, y: 15).b, accuracy: 0.005)
      try data.write(
        to: Self.root.appendingPathComponent("artifacts/native-solid-\(depth.rawValue).psd"))
    }
  }
  func testDescriptorPreservedUntilColorChangesAndRasterizationRemovesIt() throws {
    var d = try PSDCodec.read(PSDCodec.writeRasterLayers(fixture(.u8)))
    let original = try XCTUnwrap(d.layers[1].sourceTags?["SoCo"])
    XCTAssertEqual(
      try PSDCodec.read(PSDCodec.writeRasterLayers(d)).layers[1].sourceTags?["SoCo"], original)
    d.layers[1].content = .fill(Pixel(0.9, 0.7, 0.3))
    let changed = try PSDCodec.read(PSDCodec.writeRasterLayers(d))
    XCTAssertEqual(changed.layers[1].content, d.layers[1].content)
    XCTAssertNotEqual(changed.layers[1].sourceTags?["SoCo"], original)
    try Command.rasterize(d.layers[1].id, Renderer.layerSurface(d.layers[1], in: d)).apply(to: &d)
    let raster = try PSDCodec.read(PSDCodec.writeRasterLayers(d))
    XCTAssertNil(raster.layers[1].sourceTags?["SoCo"])
    guard case .raster = raster.layers[1].content else { return XCTFail("Fill was not rasterized") }
  }
  func testSolidColorValidationAndFloatKeys() throws {
    let color = PSDDescriptor(
      "RGBC",
      items: [
        .init("redFloat", .number(0.25)), .init("greenFloat", .number(0.5)),
        .init("blueFloat", .number(0.75)),
      ])
    let d = PSDDescriptor("null", items: [.init("Clr ", .object(color))])
    XCTAssertEqual(try PSDSolidColor.read(d.encoded()), Pixel(0.25, 0.5, 0.75))
    var duplicate = d
    duplicate.items.append(duplicate.items[0])
    XCTAssertThrowsError(try PSDSolidColor.read(duplicate.encoded()))
    XCTAssertThrowsError(try PSDSolidColor.write(Pixel(1, 0, 0, 0.5)))
    XCTAssertThrowsError(try PSDSolidColor.write(Pixel(2, 0, 0)))
    var malformed = color
    malformed.items[0].value = .number(.nan)
    XCTAssertThrowsError(
      try PSDSolidColor.read(
        PSDDescriptor("null", items: [.init("Clr ", .object(malformed))]).encoded()))
  }
}

extension PSDSolidColorTests {
  func compare(_ bytes: Data) throws -> (maximum: Float, changed: Int, document: CraftDocument) {
    let d = try PSDCodec.read(bytes)
    let source = try XCTUnwrap(CGImageSourceCreateWithData(bytes as CFData, nil))
    let reference = try RasterIO.surface(
      XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil)), depth: d.depth)
    let actual = try Renderer.composite(d)
    var maximum: Float = 0
    var changed = 0
    for y in 0..<d.height {
      for x in 0..<d.width {
        let p = actual.pixel(x: x, y: y)
        let q = reference.pixel(x: x, y: y)
        maximum = max(maximum, abs(p.r - q.r), abs(p.g - q.g), abs(p.b - q.b), abs(p.a - q.a))
        if p.quantized(d.depth) != q.quantized(d.depth) { changed += 1 }
      }
    }
    return (maximum, changed, d)
  }
  func testPhotoshopSavedSolidFillsRetainTypesAndMeasureExactness() throws {
    var report: [[String: Any]] = []
    for depth in [8, 16, 32] {
      let url = try XCTUnwrap(
        Bundle.module.url(
          forResource: "photoshop-solid-\(depth)", withExtension: "psd", subdirectory: "Fixtures"))
      let result = try compare(Data(contentsOf: url))
      for i in [1, 2] {
        guard case .fill = result.document.layers[i].content else {
          return XCTFail("Editable fill lost")
        }
      }
      XCTAssertNotNil(result.document.layers[1].vectorMask)
      XCTAssertNotNil(result.document.layers[2].mask)
      // Regression bounds are not the user's exact-parity acceptance gate.
      if depth != 32 {
        XCTAssertEqual(result.changed, 0)
        XCTAssertEqual(result.maximum, 0)
      } else {
        XCTAssertLessThanOrEqual(result.maximum, 0.0000002)
      }
      report.append([
        "depth": depth, "maximum_encoded_error": result.maximum,
        "differing_pixels": result.changed, "exact_at_document_depth": result.changed == 0,
      ])
    }
    try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
      .write(to: Self.root.appendingPathComponent("artifacts/solid-photoshop-comparison.json"))
  }
  func testPinnedOriginalCorpusReportsUnsupportedAndNonExactResults() throws {
    let cases: [(String, Float?, Bool)] = [
      ("mask", 0.002, true), ("mask-disabled", 0, true),
      ("clipping-mask", 0.069, false), ("layer_mask_data", 0.080, false),
      ("mask-parameters-no-real-channel", 0.0085, false),
      // ImageIO's RGB float conversion can shift values within the same 8-bit code.
      ("mask-density-layermask", 0.002, true), ("masks2", nil, false),
    ]
    var report: [[String: Any]] = []
    for (name, bound, exact) in cases {
      let url = try XCTUnwrap(
        Bundle.module.url(
          forResource: "psdtools-" + name, withExtension: "psd", subdirectory: "Fixtures"))
      let bytes = try Data(contentsOf: url)
      if let bound {
        let result = try compare(bytes)
        XCTAssertLessThanOrEqual(result.maximum, bound, name)
        if exact { XCTAssertEqual(result.changed, 0, name) }
        report.append([
          "file": name + ".psd", "imported": true,
          "maximum_encoded_error": result.maximum, "differing_pixels": result.changed,
          "exact_at_document_depth": result.changed == 0,
        ])
      } else {
        do {
          _ = try PSDCodec.read(bytes)
          XCTFail("Update the corpus qualification for \(name)")
        } catch CraftError.unsupported(let reason) {
          XCTAssertTrue(reason.contains("Txt2"))
          report.append([
            "file": name + ".psd", "imported": false, "reason": reason,
            "exact_at_document_depth": false,
          ])
        }
      }
    }
    try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
      .write(to: Self.root.appendingPathComponent("artifacts/solid-corpus-comparison.json"))
  }
  func testFeatheredCanvasMaskMatchesReferenceEdgeWithoutMutatingEditableData() throws {
    let url = try XCTUnwrap(
      Bundle.module.url(
        forResource: "psdtools-mask-parameters-no-real-channel", withExtension: "psd",
        subdirectory: "Fixtures"))
    let bytes = try Data(contentsOf: url)
    let document = try PSDCodec.read(bytes)
    let before = try NativeArchive.encode(document)
    let actual = try Renderer.composite(document)
    let source = try XCTUnwrap(CGImageSourceCreateWithData(bytes as CFData, nil))
    let reference = try RasterIO.surface(
      XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil)), depth: document.depth)
    // The previous outside-color padding produced a 0.01432 green error at this corner.
    XCTAssertEqual(actual.pixel(x: 255, y: 0).g, reference.pixel(x: 255, y: 0).g, accuracy: 0.001)
    XCTAssertEqual(try NativeArchive.encode(document), before)
    XCTAssertEqual(try NativeArchive.decode(before), document)
    let saved = try PSDCodec.read(PSDCodec.writeRasterLayers(document))
    XCTAssertEqual(saved.layers.count, document.layers.count)
    for (original, reloaded) in zip(document.layers, saved.layers) where original.mask != nil {
      XCTAssertEqual(reloaded.mask, original.mask)
      // Fill-layer export normalizes its layer origin; the mask must stay in document space.
      XCTAssertEqual(reloaded.maskCoordinateTransform, original.maskCoordinateTransform)
      var originalProperties = original.effectiveMaskProperties
      var reloadedProperties = reloaded.effectiveMaskProperties
      originalProperties.transform = .identity
      reloadedProperties.transform = .identity
      XCTAssertEqual(reloadedProperties, originalProperties)
      XCTAssertEqual(reloaded.vectorMask, original.vectorMask)
    }
    let savedComposite = try Renderer.composite(saved)
    for y in 0..<document.height {
      for x in 0..<document.width {
        XCTAssertEqual(savedComposite.pixel(x: x, y: y), actual.pixel(x: x, y: y))
      }
    }
  }
}

extension PSDSolidColorTests {
  func testExportFillQuantizationMatrix() throws {
    var d = try CraftDocument(width: 256, height: 24, depth: .u16)
    d.layers = []
    let boundaries: [Float] = [
      0, 1, 0.5, Float(0.5).nextDown, Float(0.5).nextUp,
      0.5 / 32768, 1.5 / 32768, 2.5 / 32768, 32767.5 / 32768,
    ]
    for i in 0..<64 {
      let red = i < boundaries.count ? boundaries[i] : Float(i) / 63
      let color = Pixel(red, Float((i * 17) % 64) / 63, Float((i * 31) % 64) / 63)
      var fill = Layer(name: "Sample \(i)", content: .fill(color))
      fill.mask = try Surface(width: 4, height: 24, depth: .u16, fill: .white)
      fill.maskProperties = MaskProperties()
      fill.maskProperties?.transform = .translation(Double(i * 4), 0)
      fill.maskProperties?.outside = 0
      d.layers.append(fill)
    }
    d.activeLayerID = d.layers.last?.id
    let bytes = try PSDCodec.writeRasterLayers(d)
    XCTAssertEqual(try PSDCodec.read(bytes).layers.count, 64)
    try bytes.write(to: Self.root.appendingPathComponent("artifacts/native-solid-matrix16.psd"))
  }
}

extension PSDSolidColorTests {
  func testPhotoshop16BitFillQuantizationMatrixIsExact() throws {
    let url = try XCTUnwrap(
      Bundle.module.url(
        forResource: "photoshop-solid-matrix16", withExtension: "psd", subdirectory: "Fixtures"))
    let result = try compare(Data(contentsOf: url))
    XCTAssertEqual(result.document.layers.count, 64)
    XCTAssertEqual(result.maximum, 0)
    XCTAssertEqual(result.changed, 0)
  }
}

extension PSDSolidColorTests {
  func testPhotoshopFillWithoutRasterPreviewImportsAndRasterizesWithItsVectorMask() throws {
    let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDFillRasterize", isDirectory: true)
    let input = directory.appendingPathComponent("Owned-Fill929-Before.psd")
    let reference = try Data(contentsOf: directory.appendingPathComponent("Adobe-Fill929-After.psd"))
    let expected = try PSDCodec.read(reference)
    let expectedMask = try fillMaskRecord(reference, format: .psd)
    XCTAssertEqual(expectedMask.channels, [-2: 2, -3: 2])
    var model = try PSDCodec.read(input)
    let fill = try XCTUnwrap(model.layers.first(where: { $0.name == "Color Fill 1" }))
    let mask = try XCTUnwrap(fill.vectorMask)
    XCTAssertTrue(fill.isCanvasFill)
    XCTAssertNotNil(fill.sourceTags?["SoCo"])
    let referenceLayer = try XCTUnwrap(expected.layers.first(where: { $0.name == fill.name }))
    XCTAssertEqual(referenceLayer.vectorMask?.path, mask.path)
    let command = try SmartObjectIO.rasterizationCommand(fill, in: model, fillContentOnly: true)
    XCTAssertEqual(command.label, "Rasterize Fill Content")
    try command.apply(to: &model)
    let result = try XCTUnwrap(model.layers.first(where: { $0.id == fill.id }))
    XCTAssertEqual(result.vectorMask, mask)
    XCTAssertNil(result.sourceTags?["SoCo"])
    for format in [PSDFileFormat.psd, .psb] {
      let bytes = try PSDCodec.writeRasterLayers(model, compression: .raw, format: format)
      let savedMask = try fillMaskRecord(bytes, format: format)
      XCTAssertEqual(savedMask.data, expectedMask.data)
      XCTAssertEqual(savedMask.channels, expectedMask.channels)
      let decoded = try PSDCodec.read(bytes)
      let layer = try XCTUnwrap(decoded.layers.first(where: { $0.name == fill.name }))
      XCTAssertTrue(layer.hasEmptyPSDUserMask)
      XCTAssertEqual(layer.vectorMask?.path, mask.path)
      let actual = try Renderer.layerSurface(layer, in: decoded)
      let wanted = try Renderer.layerSurface(referenceLayer, in: expected)
      XCTAssertNil(try actual.changedTileBounds(comparedTo: wanted))
      let merged = try Renderer.composite(decoded)
      XCTAssertNil(try merged.changedTileBounds(comparedTo: Renderer.composite(expected)))
    }
  }
}


extension PSDSolidColorTests {
  private func fillMaskRecord(_ bytes: Data, format: PSDFileFormat) throws -> (data: Data, channels: [Int: Int]) {
    var input = PSDReader(data: bytes, offset: 26)
    _ = try input.section()
    _ = try input.section()
    var payload = try input.section(lengthBytes: format.sectionLengthBytes)
    var records = try payload.section(lengthBytes: format.sectionLengthBytes)
    let count = abs(try records.i16())
    for _ in 0..<count {
      _ = try records.view(16)
      let channelCount = try records.u16()
      var channels = [Int: Int]()
      for _ in 0..<channelCount {
        let id = try records.i16()
        let dataLength = try records.length(format.sectionLengthBytes)
        if id == -2 || id == -3 { channels[id] = dataLength }
      }
      _ = try records.view(12)
      var extra = try records.section()
      let mask = try extra.section().data
      _ = try extra.section()
      let name = try extra.string(Int(try extra.u8()))
      if name == "Color Fill 1" { return (mask, channels) }
    }
    throw CraftError.invalid("The test document has no Color Fill 1 layer record.")
  }

  func testEmptyPhotoshopUserMaskRemainsEditableThroughNativeSaveAndFirstStroke() throws {
    let reference = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDFillRasterize/Adobe-Fill929-After.psd")
    let original = try PSDCodec.read(reference)
    var document = try NativeArchive.decode(NativeArchive.encodeChunked(original))
    let layer = try XCTUnwrap(document.layers.first(where: { $0.name == "Color Fill 1" }))
    XCTAssertTrue(layer.hasEmptyPSDUserMask)
    XCTAssertNotNil(layer.vectorMask)
    XCTAssertEqual(try MaskSampler(layer: layer).coverage(x: 128.5, y: 91.5), 1)

    var brush = Brush()
    brush.color = .black
    brush.size = 4
    brush.hardness = 1
    try Command.maskStroke(layer.id, [.init(x: 128.5, y: 91.5)], brush).apply(to: &document)
    let painted = try XCTUnwrap(document.layers.first(where: { $0.id == layer.id }))
    XCTAssertEqual(painted.vectorMask, layer.vectorMask)
    XCTAssertEqual(painted.content, layer.content)
    XCTAssertFalse(painted.hasEmptyPSDUserMask)
    XCTAssertLessThan(try XCTUnwrap(painted.mask?.width), 12)
    XCTAssertLessThan(try XCTUnwrap(painted.mask?.height), 12)
    XCTAssertGreaterThan(painted.maskCoordinateTransform.tx, 120)
    XCTAssertGreaterThan(painted.maskCoordinateTransform.ty, 85)
    let coverage = try MaskSampler(layer: painted)
    XCTAssertEqual(coverage.coverage(x: 128.5, y: 91.5), 0)
    XCTAssertEqual(coverage.coverage(x: 3.5, y: 7.5), 1)

    let editable = try PSDCodec.writeRasterLayers(document, compression: .raw)
    let record = try fillMaskRecord(editable, format: .psd)
    let generatedLength = try XCTUnwrap(record.channels[-2])
    XCTAssertGreaterThan(generatedLength, 2)
    XCTAssertEqual(record.channels[-3], generatedLength)
    let reopened = try PSDCodec.read(editable)
    let reopenedLayer = try XCTUnwrap(reopened.layers.first(where: { $0.name == layer.name }))
    XCTAssertEqual(reopenedLayer.mask, painted.mask)
    XCTAssertEqual(reopenedLayer.maskCoordinateTransform, painted.maskCoordinateTransform)
    XCTAssertEqual(reopenedLayer.vectorMask?.path, painted.vectorMask?.path)
  }
}

extension PSDSolidColorTests {
  func testPhotoshopPaintedUserMaskRetainsBothStoredPlanesAcrossPSDAndPSB() throws {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDFillRasterize/Adobe-Painted-User-Mask.psd")
    let source = try Data(contentsOf: file)
    let reference = try fillMaskRecord(source, format: .psd)
    XCTAssertEqual(reference.channels.count, 2)
    var document = try PSDCodec.read(source)
    let layer = try XCTUnwrap(document.layers.first(where: { $0.name == "Color Fill 1" }))
    XCTAssertFalse(layer.hasEmptyPSDUserMask)
    XCTAssertEqual(layer.maskCoordinateTransform, .translation(107, 69))
    XCTAssertEqual(layer.mask?.width, 53)
    XCTAssertEqual(layer.mask?.height, 42)
    for format in [PSDFileFormat.psd, .psb] {
      let saved = try PSDCodec.writeRasterLayers(document, compression: .raw, format: format)
      let record = try fillMaskRecord(saved, format: format)
      XCTAssertEqual(record.data, reference.data)
      XCTAssertEqual(record.channels, [-2: 2 + 53 * 42, -3: 2 + 53 * 42])
      let reopened = try PSDCodec.read(saved)
      let restored = try XCTUnwrap(reopened.layers.first(where: { $0.name == layer.name }))
      XCTAssertEqual(restored.mask, layer.mask)
      XCTAssertEqual(restored.vectorMask?.path, layer.vectorMask?.path)
    }

    // A real one-pixel mask with matching default color remains a stored plane.
    try Command.mask(layer.id, Surface(width: 1, height: 1, fill: .white)).apply(to: &document)
    var properties = MaskProperties()
    properties.outside = 1
    try Command.maskProperties(layer.id, properties).apply(to: &document)
    let onePixelMask = try PSDCodec.writeRasterLayers(document, compression: .raw)
    XCTAssertEqual(try fillMaskRecord(onePixelMask, format: .psd).channels, [-2: 3, -3: 3])
  }
}
