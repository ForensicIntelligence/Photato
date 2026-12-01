import Foundation
import XCTest
import PhotoCraftCore
@testable import PhotoCraftImaging

final class PSDSelectionMaskTests: XCTestCase {
  private func fixture(_ name: String) throws -> CraftDocument {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks/\(name).psd")
    return try PSDCodec.read(url)
  }

  func testHideAndRevealSelectionKeepBothEditableMaskChannels() throws {
    let original = try fixture("Vector-Before")
    let layer = try XCTUnwrap(original.layers.first)
    let sourcePlan = try PSDMaskExport.plan(for: layer, in: original)
    let raw = try XCTUnwrap(sourcePlan.channels.first?.samples)
    let sourceBounds = try XCTUnwrap(PSDMaskRecord.read(sourcePlan.data)).bounds
    let cases: [(String, LayerMaskCreation, IntRect, IntRect)] = [
      ("Adobe-Reveal-Selection", .revealSelection, .init(x: 52, y: 50, width: 56, height: 36),
        .init(x: 52, y: 50, width: 56, height: 36)),
      ("Adobe-Hide-Selection", .hideSelection, .init(x: 51, y: 49, width: 58, height: 38),
        .init(x: 34, y: 43, width: 79, height: 43)),
    ]
    for (name, operation, selection, expectedBounds) in cases {
      var edited = original
      edited.selection = selection
      try Command.createMask(layer.id, operation).apply(to: &edited)
      XCTAssertNil(edited.selection)
      let after = edited.layers[0]
      let reference = try XCTUnwrap(fixture(name).layers.first)
      let plan = try PSDMaskExport.plan(for: after, in: edited)
      XCTAssertEqual(plan.channels.map(\.id), [-2, -3])
      let metadata = try XCTUnwrap(PSDMaskRecord.read(plan.data))
      XCTAssertEqual(metadata.flags, 24)
      XCTAssertEqual(metadata.vectorDensity, 204)
      XCTAssertEqual(metadata.vectorFeather, 2.5)
      XCTAssertEqual([metadata.bounds.x, metadata.bounds.y, metadata.bounds.width, metadata.bounds.height],
        [expectedBounds.x, expectedBounds.y, expectedBounds.width, expectedBounds.height])
      let plane = try XCTUnwrap(plan.channels.first?.samples)
      for y in 0..<plane.height {
        for x in 0..<plane.width {
          let dx = x + expectedBounds.x, dy = y + expectedBounds.y
          let erased = operation == .hideSelection && selection.contains(dx, dy)
          XCTAssertEqual(plane.pixel(x: x, y: y).r,
            erased ? 0 : raw.pixel(x: dx - sourceBounds.x, y: dy - sourceBounds.y).r)
        }
      }

      for format in [PSDFileFormat.psd, .psb] {
        let file = try PSDCodec.writeRasterLayers(edited, compression: .raw, format: format)
        let reopened = try PSDCodec.read(file)
        let storedLayer = try XCTUnwrap(reopened.layers.first)
        XCTAssertEqual(storedLayer.maskCoordinateTransform, reference.maskCoordinateTransform)
        XCTAssertEqual(storedLayer.effectiveMaskProperties.outside, reference.effectiveMaskProperties.outside)
        XCTAssertEqual(storedLayer.mask?.width, reference.mask?.width)
        XCTAssertEqual(storedLayer.mask?.height, reference.mask?.height)
        let pixelMask = try XCTUnwrap(storedLayer.mask)
        let expected = try XCTUnwrap(reference.mask)
        for y in 0..<pixelMask.height {
          for x in 0..<pixelMask.width {
            XCTAssertEqual(pixelMask.pixel(x: x, y: y), expected.pixel(x: x, y: y))
          }
        }
        XCTAssertEqual(storedLayer.vectorMask?.path, reference.vectorMask?.path)
      }
    }
  }

  func testPartiallyPaintedPixelMaskDoesNotUseBinarySelectionEncoding() throws {
    var document = try fixture("Vector-Before")
    let id = document.layers[0].id
    document.selection = IntRect(x: 52, y: 50, width: 56, height: 36)
    try Command.createMask(id, .revealSelection).apply(to: &document)
    document.layers[0].mask?.setPixel(x: 10, y: 9, Pixel(0.5, 0.5, 0.5))
    let plan = try PSDMaskExport.plan(for: document.layers[0], in: document)
    XCTAssertEqual(plan.channels.map(\.id), [-2])
    let reopened = try PSDCodec.read(PSDCodec.writeRasterLayers(document))
    XCTAssertEqual(reopened.layers[0].mask?.pixel(x: 10, y: 9).r, Float(128) / 255)
  }
}

extension PSDSelectionMaskTests {
  func testReopenedPhotoshopSelectionMasksRetainBothPlanesInNativeAndAdobeFiles() throws {
    for name in ["Adobe-Reveal-Selection", "Adobe-Hide-Selection"] {
      let original = try fixture(name)
      let layer = try XCTUnwrap(original.layers.first)
      XCTAssertEqual(original.minimumArchiveVersion, name == "Adobe-Reveal-Selection" ? 123 : 124)
      let restored = try NativeArchive.decode(NativeArchive.encode(original))
      XCTAssertEqual(restored, original)
      let before = try PSDMaskExport.plan(for: layer, in: original)
      XCTAssertEqual(before.channels.map(\.id), [-2, -3])
      for format in [PSDFileFormat.psd, .psb] {
        let reopened = try PSDCodec.read(PSDCodec.writeRasterLayers(restored, compression: .raw, format: format))
        let after = try PSDMaskExport.plan(for: reopened.layers[0], in: reopened)
        XCTAssertEqual(after.data, before.data)
        XCTAssertEqual(after.channels.map(\.id), [-2, -3])
        for (source, target) in zip(before.channels, after.channels) {
          XCTAssertEqual(target.samples, source.samples)
        }
        XCTAssertEqual(try Renderer.composite(reopened), try Renderer.composite(original))
      }
    }
  }

  func testRasterizingAReopenedRevealSelectionUsesTheStoredVectorSamples() throws {
    var original = try fixture("Adobe-Reveal-Selection")
    let reference = try fixture("Adobe-Rasterized-Reveal-Selection")
    let id = original.layers[0].id
    let edit = try VectorRasterizer.rasterizeMasks(in: original, layerIDs: [id])
    try edit.apply(to: &original)
    let result = try XCTUnwrap(original.layers[0].mask)
    let expected = try XCTUnwrap(reference.layers[0].mask)
    XCTAssertEqual([result.width, result.height], [expected.width, expected.height])
    XCTAssertEqual(original.layers[0].maskCoordinateTransform, reference.layers[0].maskCoordinateTransform)
    XCTAssertNil(original.layers[0].vectorMask)
    var exact = 0
    for y in 0..<result.height {
      for x in 0..<result.width {
        let delta = abs(result.pixel(x: x, y: y).r - expected.pixel(x: x, y: y).r)
        XCTAssertLessThan(delta, 1.01 / 255)
        if delta == 0 { exact += 1 }
      }
    }
    XCTAssertEqual(exact, expected.width * expected.height)
  }

  func testMovingTheUserMaskDoesNotResaveUnknownCoverageAsTransparent() throws {
    var document = try fixture("Adobe-Hide-Selection")
    var properties = document.layers[0].effectiveMaskProperties
    properties.transform = .translation(20, 16) * properties.transform
    document.layers[0].maskProperties = properties
    let plan = try PSDMaskExport.plan(for: document.layers[0], in: document)
    XCTAssertEqual(plan.channels.map(\.id), [-2])
    XCTAssertEqual(document.minimumArchiveVersion, 124)

    var vector = try XCTUnwrap(document.layers[0].vectorMask)
    vector.path = vector.path.transformed(.translation(3, -1))
    document.layers[0].vectorMask = vector
    XCTAssertEqual(document.minimumArchiveVersion, 124)
    vector.path = vector.path.transformed(.translation(0.25, 0))
    document.layers[0].vectorMask = vector
    XCTAssertLessThan(document.minimumArchiveVersion, 122)
  }
}

extension PSDSelectionMaskTests {
  func testMergedSelectionAlphaIsUsedOnlyForItsEditableMaskAndAnIsolatedLayer() throws {
    let imported = try fixture("Adobe-Reveal-Selection")
    let id = imported.layers[0].id
    let result = try XCTUnwrap(imported.layers[0].vectorMask?.importedCoverage?.mergedSelection?.samples)
    XCTAssertEqual(imported.layers[0].mask?.tileCount, 0)

    var densityEdit = imported
    densityEdit.layers[0].vectorMask?.density = 1
    try VectorRasterizer.rasterizeMasks(in: densityEdit, layerIDs: [id]).apply(to: &densityEdit)
    XCTAssertNotEqual(densityEdit.layers[0].mask, result)
    let changedDensity = try XCTUnwrap(densityEdit.layers[0].mask)
    XCTAssertLessThan(changedDensity.pixel(x: 0, y: 35).r, result.pixel(x: 0, y: 35).r)

    var painted = imported
    painted.layers[0].mask?.setPixel(x: 5, y: 4, .black)
    try VectorRasterizer.rasterizeMasks(in: painted, layerIDs: [id]).apply(to: &painted)
    XCTAssertEqual(painted.layers[0].mask?.pixel(x: 5, y: 4).r, 0)

    var multipleLayers = imported
    let background = Layer(name: "Underlay", content: .raster(
      try Surface(width: imported.width, height: imported.height, fill: .white)))
    multipleLayers.layers.insert(background, at: 0)
    let psd = try PSDCodec.writeRasterLayers(multipleLayers, compression: .raw)
    let reopened = try PSDCodec.read(psd)
    XCTAssertEqual(reopened.layers.count, 2)
    XCTAssertEqual(reopened.minimumArchiveVersion, 125)
    XCTAssertNotNil(reopened.layers.last?.vectorMask?.importedCoverage?.mergedSelection)

    multipleLayers.layers[0].blendMode = .multiply
    let unsupported = try PSDCodec.read(PSDCodec.writeRasterLayers(multipleLayers, compression: .raw))
    XCTAssertEqual(unsupported.minimumArchiveVersion, 122)
    XCTAssertNil(unsupported.layers.last?.vectorMask?.importedCoverage?.mergedSelection)
  }
}

extension PSDSelectionMaskTests {
  func testRasterizedHideSelectionUsesACanvasSizedMaskAndExactOpaqueRasterCoverage() throws {
    let source = try fixture("Adobe-Hide-Selection")
    let reference = try fixture("Adobe-Rasterized-Hide-Selection")
    let expectedLayer = try XCTUnwrap(reference.layers.first)
    let expectedMask = try XCTUnwrap(expectedLayer.mask)
    var document = source
    let id = document.layers[0].id
    try VectorRasterizer.rasterizeMasks(in: document, layerIDs: [id]).apply(to: &document)
    let layer = document.layers[0]
    let mask = try XCTUnwrap(layer.mask)
    XCTAssertNil(layer.vectorMask)
    XCTAssertEqual(layer.maskCoordinateTransform, .identity)
    XCTAssertEqual(layer.effectiveMaskProperties, expectedLayer.effectiveMaskProperties)
    XCTAssertEqual([mask.width, mask.height], [document.width, document.height])
    XCTAssertEqual(mask.defaultPixel.r, Float(51) / 255)
    guard case .raster(let raster) = layer.content else { return XCTFail("Expected pixel layer.") }
    XCTAssertGreaterThan(raster.width * raster.height, 0)
    var matchingSamples = 0
    for y in 0..<mask.height {
      for x in 0..<mask.width where mask.pixel(x: x, y: y) == expectedMask.pixel(x: x, y: y) {
        matchingSamples += 1
      }
    }
    XCTAssertEqual(matchingSamples, document.width * document.height)
    XCTAssertEqual(try Renderer.composite(document), try Renderer.composite(source))
  }
}

extension PSDSelectionMaskTests {
  func testCanvasSizedRasterizedHideSelectionKeepsItsExteriorImplicit() throws {
    let source = try fixture("Adobe-Hide-Selection")
    let side = Surface.maxDimension
    var large = try CraftDocument(width: side, height: side)
    large.layers = source.layers
    let id = large.layers[0].id
    large.activeLayerID = id
    var vector = try XCTUnwrap(large.layers[0].vectorMask)
    let sourceCoverage = try XCTUnwrap(vector.importedCoverage)
    var coverage = ImportedVectorMaskCoverage(samples: sourceCoverage.samples, x: sourceCoverage.x,
      y: sourceCoverage.y, outside: 0, canvasWidth: side, canvasHeight: side, extent: sourceCoverage.extent)
    coverage.mergedSelection = sourceCoverage.mergedSelection
    vector.importedCoverage = coverage
    large.layers[0].vectorMask = vector

    try VectorRasterizer.rasterizeMasks(in: large, layerIDs: [id]).apply(to: &large)
    let mask = try XCTUnwrap(large.layers[0].mask)
    XCTAssertEqual([mask.width, mask.height], [side, side])
    XCTAssertEqual(mask.pixel(x: side-1, y: side-1).r, Float(51) / 255)
    XCTAssertLessThan(mask.tileCount, 10)
  }
}


extension PSDSelectionMaskTests {
  func testRasterizingSelectionWithDisjointAndHiddenSiblingsMatchesPhotoshop() throws {
    let source = try fixture("Adobe-Disjoint-Masks")
    let reference = try fixture("Adobe-Rasterized-Disjoint-Masks")
    let index = try XCTUnwrap(source.layers.firstIndex { $0.name == "Owned coordinate gradient" })
    let marker = try XCTUnwrap(source.layers.firstIndex { $0.name == "Owned disjoint marker" })
    let hidden = try XCTUnwrap(source.layers.firstIndex { $0.name == "Owned hidden underlay" })
    XCTAssertEqual(source.layers.count, 3)
    XCTAssertTrue(source.layers[marker].visible)
    XCTAssertFalse(source.layers[hidden].visible)
    XCTAssertNotNil(source.layers[index].vectorMask?.importedCoverage?.mergedSelection)
    XCTAssertEqual(source.minimumArchiveVersion, 124)

    for format in [PSDFileFormat.psd, .psb] {
      let exported = try PSDCodec.writeRasterLayers(source, compression: .raw, format: format)
      var document = try PSDCodec.readPaged(exported)
      let layer = document.layers[index]
      XCTAssertNotNil(layer.vectorMask?.importedCoverage?.mergedSelection)
      let compositeBefore = try Renderer.composite(document)
      try VectorRasterizer.rasterizeMasks(in: document, layerIDs: [layer.id]).apply(to: &document)
      let rasterized = document.layers[index]
      let expected = reference.layers[index]
      XCTAssertEqual(rasterized.mask, expected.mask)
      XCTAssertEqual(rasterized.effectiveMaskProperties, expected.effectiveMaskProperties)
      XCTAssertNil(rasterized.vectorMask)
      XCTAssertEqual(document.layers[marker].content, source.layers[marker].content)
      XCTAssertEqual(document.layers[hidden].content, source.layers[hidden].content)
      XCTAssertEqual(try Renderer.composite(document), compositeBefore)
    }

    var overlapped = source
    overlapped.layers[marker].x = source.layers[index].x
    overlapped.layers[marker].y = source.layers[index].y
    let reopened = try PSDCodec.read(PSDCodec.writeRasterLayers(overlapped, compression: .raw))
    XCTAssertEqual(reopened.layers[index].vectorMask?.importedCoverage?.mergedSelection?.containsIntervals, true)
  }
}

extension PSDSelectionMaskTests {
  func testOverlappingRasterMasksRetainAllRecoverableCoverageAndMergedAlpha() throws {
    let source = try fixture("Adobe-Overlap-Masks")
    let expected = try fixture("Adobe-Rasterized-Overlap-Masks")
    let index = try XCTUnwrap(source.layers.firstIndex { $0.name == "Owned coordinate gradient" })
    let expectedMask = try XCTUnwrap(expected.layers[index].mask)
    let target = source.layers[index]
    let vector = try XCTUnwrap(target.vectorMask?.importedCoverage?.mergedSelection)
    let bounds = try XCTUnwrap(vector.opaqueRaster?.bounds)
    XCTAssertEqual(vector.containsIntervals, true)
    XCTAssertEqual(source.minimumArchiveVersion, 125)
    XCTAssertEqual(try NativeArchive.decode(NativeArchive.encode(source)), source)

    var unique = 0, uncertain = 0
    for y in 0..<bounds.height {
      for x in 0..<bounds.width {
        let stored = vector.samples.pixel(x: x, y: y)
        let reference = expectedMask.pixel(x: x + target.x, y: y + target.y).r
        XCTAssertGreaterThanOrEqual(reference, stored.r)
        XCTAssertLessThanOrEqual(reference, stored.g)
        if stored.r == stored.g { unique += 1 } else { uncertain += 1 }
      }
    }
    XCTAssertEqual(unique, 3_558)
    XCTAssertEqual(uncertain, 343)

    for format in [PSDFileFormat.psd, .psb] {
      let written = try PSDCodec.writeRasterLayers(source, compression: .raw, format: format)
      var document = try PSDCodec.readPaged(written)
      let saved = try XCTUnwrap(document.layers[index].vectorMask?.importedCoverage?.mergedSelection?.samples)
      XCTAssertEqual(saved, vector.samples)
      let id = document.layers[index].id
      try VectorRasterizer.rasterizeMasks(in: document, layerIDs: [id]).apply(to: &document)
      let output = try XCTUnwrap(document.layers[index].mask)
      XCTAssertEqual([output.width, output.height], [source.width, source.height])
      XCTAssertEqual(document.layers[index].effectiveMaskProperties, expected.layers[index].effectiveMaskProperties)
      XCTAssertNil(document.layers[index].vectorMask)
      let recorded = try Renderer.composite(expected)
      let actual = try Renderer.composite(document)
      // Stored Photoshop RGB8 preview values from two translucent overlap
      // positions. A floating-point blend differs by one green sample here.
      let first = PSDMergedSample.encode(actual.pixel(x: 47, y: 43), depth: 8).quantized(.u8)
      let second = PSDMergedSample.encode(actual.pixel(x: 43, y: 48), depth: 8).quantized(.u8)
      XCTAssertEqual(first, Pixel(121.0 / 255, 198.0 / 255, 176.0 / 255, 153.0 / 255))
      XCTAssertEqual(second, Pixel(154.0 / 255, 195.0 / 255, 194.0 / 255, 113.0 / 255))
      for y in 0..<actual.height {
        for x in 0..<actual.width {
          XCTAssertEqual(PixelDepth.u8.quantize(actual.pixel(x: x, y: y).a),
            PixelDepth.u8.quantize(recorded.pixel(x: x, y: y).a))
          let actualMask = output.pixel(x: x, y: y).r
          let referenceMask = expectedMask.pixel(x: x, y: y).r
          let localX = x - target.x, localY = y - target.y
          if (0..<bounds.width).contains(localX), (0..<bounds.height).contains(localY) {
            let interval = saved.pixel(x: localX, y: localY)
            if interval.r == interval.g { XCTAssertEqual(actualMask, referenceMask) }
          }
          XCTAssertLessThanOrEqual(abs(actualMask - referenceMask), 1.01 / 255)
        }
      }
    }
  }
}

extension PSDSelectionMaskTests {
  private func mergedImageStart(_ bytes: Data, format: PSDFileFormat) throws -> Int {
    var reader = PSDReader(data: bytes, offset: 26)
    _ = try reader.section()
    _ = try reader.section()
    let length = try reader.length(format == .psd ? 4 : 8)
    _ = try reader.view(length)
    return reader.offset
  }

  private func mergedRGB8(_ bytes: Data, format: PSDFileFormat, width: Int, height: Int,
    channels: Int = 4
  ) throws -> [UInt8] {
    let start = try mergedImageStart(bytes, format: format)
    return try PSDChannelCodec.decode(Data(bytes.dropFirst(start)), width: width, height: height,
      depth: 8, channels: channels, format: format)
  }

  func testRGB8NormalMaskedRasterStackMatchesSavedPhotoshopPreview() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks/Adobe-Masked-Normal.psd")
    let source = try Data(contentsOf: url)
    let document = try PSDCodec.read(source)
    XCTAssertEqual(document.depth, .u8)
    XCTAssertEqual(document.layers.count, 2)
    let masked = try XCTUnwrap(document.layers.last)
    XCTAssertEqual(masked.opacity, Float(148) / 255)
    XCTAssertEqual(masked.effectiveMaskProperties.transform, .translation(4, 2))
    XCTAssertTrue(Renderer.usesIntegerNormalRasterComposite(document))

    let reference = try mergedRGB8(source, format: .psd, width: document.width, height: document.height)
    for format in [PSDFileFormat.psd, .psb] {
      let written = try PSDCodec.writeRasterLayers(document, compression: .raw, format: format)
      XCTAssertEqual(try mergedRGB8(written, format: format, width: document.width, height: document.height), reference)
      let reopened = try PSDCodec.read(written)
      XCTAssertEqual(reopened.layers.map(\.content), document.layers.map(\.content))
      XCTAssertEqual(reopened.layers.last?.mask, masked.mask)
    }
  }
}

extension PSDSelectionMaskTests {
  func testMergedZIPCheckpointsKeepAlphaAndAuxiliaryPlanesReadable() throws {
    let width = 769, height = 127, planeCount = 5
    let selectedRows = 37..<91
    var seed: UInt32 = 141
    let bytes = (0..<(width * height * planeCount)).map { _ -> UInt8 in
      seed = 1_664_525 &* seed &+ 1_013_904_223
      return UInt8(truncatingIfNeeded: seed >> 24)
    }
    func samples(_ row: Int) -> [UInt8] {
      Array(bytes[(row * width)..<((row + 1) * width)])
    }
    for compression in [PSDCompression.zip, .zipPrediction] {
      let output = PSDOutput()
      try PSDChannelWriter.write(width: width, height: height, depth: 8, compression: compression,
        channels: planeCount, format: .psb, to: output, row: samples)
      XCTAssertGreaterThan(output.data.count, 3 * PSDZIPReader.inputChunkBytes)
      let reader = try PSDChannelReader(PSDReader(data: output.data), width: width, height: height,
        depth: 8, channels: planeCount, format: .psb)
      let rgb = try reader.detachMergedRGBPlanes(height: height, rows: selectedRows)
      XCTAssertEqual(reader.remainingRows, 2 * height)
      // Read past the checkpoints on the main stream before replaying RGB.
      for row in (3 * height)..<(planeCount * height) {
        XCTAssertEqual(try reader.nextRow(), samples(row))
      }
      for row in selectedRows {
        for (channel, plane) in rgb.enumerated() {
          XCTAssertEqual(try plane.nextRow(), samples(channel * height + row))
        }
      }
      XCTAssertTrue(rgb.allSatisfy { $0.remainingRows == 0 })
    }
  }

  func testReopenedVectorMaskRecoversCoverageThroughOrderedTranslucentRasters() throws {
    let fixtures = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    let source = try PSDCodec.read(fixtures.appendingPathComponent("Adobe-Stacked-Masks.psd"))
    let reference = try PSDCodec.read(fixtures.appendingPathComponent("Adobe-Rasterized-Stacked-Masks.psd"))
    let targetIndex = 1
    XCTAssertEqual(source.layers.count, 4)
    XCTAssertEqual(source.layers.map(\.opacity), [186, 255, 148, 110].map { Float($0) / 255 })
    let target = source.layers[targetIndex]
    let cached = try XCTUnwrap(target.vectorMask?.importedCoverage?.mergedSelection)
    XCTAssertEqual(cached.containsIntervals, true)
    let raster = try XCTUnwrap(cached.opaqueRaster)
    let mask = try XCTUnwrap(reference.layers[targetIndex].mask)
    let expectedComposite = try Renderer.composite(reference)
    let before = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-Stacked-Masks.psd"))
    let after = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-Rasterized-Stacked-Masks.psd"))
    let beforePreview = try mergedRGB8(before, format: .psd, width: source.width, height: source.height)
    let afterPreview = try mergedRGB8(after, format: .psd, width: source.width, height: source.height)
    let witness = cached.samples.pixel(x: 56 - target.x, y: 43 - target.y)
    XCTAssertEqual(witness.r, Float(52) / 255)
    XCTAssertEqual(witness.g, Float(53) / 255)

    let encodings: [(PSDFileFormat, PSDCompression)] = [(.psd, .raw), (.psb, .raw), (.psb, .rle)]
    for (format, encoding) in encodings {
      let bytes = try PSDCodec.writeRasterLayers(source, compression: .raw, format: format,
        compositeCompression: encoding)
      XCTAssertEqual(try mergedRGB8(bytes, format: format, width: source.width, height: source.height), beforePreview)
      var reopened = try PSDCodec.readPaged(bytes)
      let limits = try XCTUnwrap(reopened.layers[targetIndex].vectorMask?.importedCoverage?.mergedSelection?.samples)
      XCTAssertEqual(limits, cached.samples)
      try VectorRasterizer.rasterizeMasks(in: reopened, layerIDs: [reopened.layers[targetIndex].id])
        .apply(to: &reopened)
      let result = try XCTUnwrap(reopened.layers[targetIndex].mask)
      let actualComposite = try Renderer.composite(reopened)
      let rasterized = try PSDCodec.writeRasterLayers(reopened, compression: .raw, format: format,
        compositeCompression: encoding)
      XCTAssertEqual(try mergedRGB8(rasterized, format: format, width: source.width, height: source.height), afterPreview)
      XCTAssertNil(reopened.layers[targetIndex].vectorMask)
      XCTAssertEqual(result.width, mask.width)
      XCTAssertEqual(result.height, mask.height)
      XCTAssertEqual(reopened.layers.map(\.content), reference.layers.map(\.content))

      var exactInOverlap = 0
      for y in 0..<raster.bounds.height {
        for x in 0..<raster.bounds.width {
          let canvasX = x + target.x, canvasY = y + target.y
          let expected = mask.pixel(x: canvasX, y: canvasY).r
          let range = limits.pixel(x: x, y: y)
          XCTAssertGreaterThanOrEqual(expected, range.r)
          XCTAssertLessThanOrEqual(expected, range.g)
          if range.r == range.g {
            XCTAssertEqual(result.pixel(x: canvasX, y: canvasY).r, expected)
            if (40..<83).contains(canvasX), (43..<79).contains(canvasY) {
              exactInOverlap += 1
            }
          }
          XCTAssertLessThanOrEqual(abs(result.pixel(x: canvasX, y: canvasY).r - expected), 1.01 / 255)
          XCTAssertEqual(PixelDepth.u8.quantize(actualComposite.pixel(x: canvasX, y: canvasY).a),
            PixelDepth.u8.quantize(expectedComposite.pixel(x: canvasX, y: canvasY).a))
        }
      }
      XCTAssertGreaterThan(exactInOverlap, 500)
    }

    let stablePSB = try PSDCodec.writeRasterLayers(source, compression: .raw, format: .psb)
    let files: [(Data, PSDFileFormat)] = [(before, .psd), (stablePSB, .psb)]
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    for (sourceBytes, format) in files {
      let start = try mergedImageStart(sourceBytes, format: format)
      for compression in [PSDCompression.zip, .zipPrediction] {
        let block = try PSDChannelCodec.encode(beforePreview, width: source.width, height: source.height * 4,
          depth: 8, compression: compression, format: format)
        let zipped = Data(sourceBytes.prefix(start)) + block
        XCTAssertEqual(try mergedRGB8(zipped, format: format, width: source.width, height: source.height), beforePreview)
        let fileExtension = format == .psd ? "psd" : "psb"
        let url = folder.appendingPathComponent("Photoshop-\(compression).\(fileExtension)")
        try zipped.write(to: url, options: .withoutOverwriting)
        var reopened = try PSDCodec.read(url)
        let retained = try XCTUnwrap(reopened.layers[targetIndex].vectorMask?.importedCoverage?.mergedSelection)
        XCTAssertEqual(retained.samples, cached.samples)
        let id = reopened.layers[targetIndex].id
        try VectorRasterizer.rasterizeMasks(in: reopened, layerIDs: [id]).apply(to: &reopened)
        let rasterized = try PSDCodec.writeRasterLayers(reopened, compression: .raw, format: format)
        XCTAssertEqual(try mergedRGB8(rasterized, format: format, width: source.width, height: source.height), afterPreview)
        var invalidChecksum = zipped
        invalidChecksum[invalidChecksum.count - 1] ^= 1
        XCTAssertThrowsError(try PSDCodec.readPaged(invalidChecksum))
        XCTAssertThrowsError(try PSDCodec.readPaged(zipped + Data([0])))
      }
    }
  }
}

extension PSDSelectionMaskTests {
  func testTranslucentTargetRecoversCoverageBeforeLayerOpacityAndPreservesItsPixels() throws {
    let directory = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    let original = try Data(contentsOf: directory.appendingPathComponent("Adobe-Translucent-Masks.psd"))
    let saved = try Data(contentsOf: directory.appendingPathComponent("Adobe-Rasterized-Translucent-Masks.psd"))
    let document = try PSDCodec.read(original)
    let expected = try PSDCodec.read(saved)
    let index = try XCTUnwrap(document.layers.firstIndex { $0.vectorMask != nil })
    let layer = document.layers[index]
    XCTAssertEqual(layer.opacity, Float(209) / 255)
    guard case .raster(let pixels) = layer.content else { return XCTFail("Missing reference raster.") }
    XCTAssertFalse(try pixels.isOpaque())
    let recovered = try XCTUnwrap(layer.vectorMask?.importedCoverage?.mergedSelection)
    XCTAssertEqual(recovered.containsIntervals, true)
    let mask = try XCTUnwrap(expected.layers[index].mask)
    let preview = try mergedRGB8(original, format: .psd, width: document.width, height: document.height)
    let rasterizedPreview = try mergedRGB8(saved, format: .psd, width: document.width, height: document.height)
    for format in [PSDFileFormat.psd, .psb] {
      let bytes = try PSDCodec.writeRasterLayers(document, compression: .raw, format: format)
      XCTAssertEqual(try mergedRGB8(bytes, format: format, width: document.width, height: document.height), preview)
      var reopened = try PSDCodec.readPaged(bytes)
      let selection = try XCTUnwrap(reopened.layers[index].vectorMask?.importedCoverage?.mergedSelection)
      XCTAssertEqual(selection.samples, recovered.samples)
      let id = reopened.layers[index].id
      try VectorRasterizer.rasterizeMasks(in: reopened, layerIDs: [id]).apply(to: &reopened)
      XCTAssertEqual(reopened.layers.map(\.content), expected.layers.map(\.content))
      XCTAssertEqual(reopened.layers[index].effectiveMaskProperties, expected.layers[index].effectiveMaskProperties)
      let rasterized = try XCTUnwrap(reopened.layers[index].mask)
      XCTAssertEqual([rasterized.width, rasterized.height], [mask.width, mask.height])
      let output = try PSDCodec.writeRasterLayers(reopened, compression: .raw, format: format)
      XCTAssertEqual(try mergedRGB8(output, format: format, width: document.width, height: document.height), rasterizedPreview)

      var unconstrained = 0
      for y in 0..<pixels.height {
        for x in 0..<pixels.width {
          let values = selection.samples.pixel(x: x, y: y)
          if pixels.pixel(x: x, y: y).a == 0 {
            XCTAssertEqual(values.r, 0)
            XCTAssertEqual(values.g, 1)
            unconstrained += 1
          }
          let canvasX = x + layer.x, canvasY = y + layer.y
          let reference = mask.pixel(x: canvasX, y: canvasY).r
          XCTAssertGreaterThanOrEqual(reference, values.r)
          XCTAssertLessThanOrEqual(reference, values.g)
          XCTAssertLessThanOrEqual(abs(rasterized.pixel(x: canvasX, y: canvasY).r - reference), 1.01 / 255)
        }
      }
      XCTAssertGreaterThan(unconstrained, 0)
    }
  }
}

extension PSDSelectionMaskTests {
  func testEditedNeighborMasksPreserveCompositeAndRemainEditableDuringRasterization() throws {
    let directory = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    let original = try Data(contentsOf: directory.appendingPathComponent("Adobe-Adjacent-Masks.psd"))
    let saved = try Data(contentsOf: directory.appendingPathComponent("Adobe-Rasterized-Adjacent-Masks.psd"))
    let document = try PSDCodec.read(original)
    let reference = try PSDCodec.read(saved)
    let target = try XCTUnwrap(document.layers.firstIndex { $0.vectorMask != nil })
    XCTAssertEqual(target, 1)
    let recovered = try XCTUnwrap(document.layers[target].vectorMask?.importedCoverage?.mergedSelection)
    XCTAssertEqual(recovered.containsIntervals, true)
    let lower = try XCTUnwrap(document.layers.first)
    let upper = try XCTUnwrap(document.layers.last)
    XCTAssertNotNil(lower.mask)
    XCTAssertNotNil(upper.mask)
    XCTAssertEqual(lower.effectiveMaskProperties.outside, 0)
    XCTAssertEqual(upper.effectiveMaskProperties.outside, 1)
    XCTAssertEqual(lower.effectiveMaskProperties.transform, .translation(7, 1))
    XCTAssertEqual(upper.effectiveMaskProperties.transform, .translation(3, 2))
    XCTAssertEqual(upper.opacity, Float(120) / 255)

    let w = document.width, h = document.height
    let preview = try mergedRGB8(original, format: .psd, width: w, height: h)
    let rasterizedPreview = try mergedRGB8(saved, format: .psd, width: w, height: h)
    for format in [PSDFileFormat.psd, .psb] {
      let reopened = try PSDCodec.writeRasterLayers(document, compression: .raw, format: format)
      XCTAssertEqual(try mergedRGB8(reopened, format: format, width: w, height: h), preview)
      var edited = try PSDCodec.readPaged(reopened)
      let imported = try XCTUnwrap(edited.layers[target].vectorMask?.importedCoverage?.mergedSelection)
      XCTAssertEqual(imported.samples, recovered.samples)
      let id = edited.layers[target].id
      try VectorRasterizer.rasterizeMasks(in: edited, layerIDs: [id]).apply(to: &edited)
      XCTAssertNil(edited.layers[target].vectorMask)
      XCTAssertEqual(edited.layers[target].effectiveMaskProperties, reference.layers[target].effectiveMaskProperties)
      XCTAssertEqual(edited.layers.map(\.content), reference.layers.map(\.content))
      for index in edited.layers.indices where index != target {
        XCTAssertEqual(edited.layers[index].mask, reference.layers[index].mask)
        XCTAssertEqual(edited.layers[index].effectiveMaskProperties, reference.layers[index].effectiveMaskProperties)
      }
      let rasterized = try PSDCodec.writeRasterLayers(edited, compression: .raw, format: format)
      XCTAssertEqual(try mergedRGB8(rasterized, format: format, width: w, height: h), rasterizedPreview)
    }
  }
}

extension PSDSelectionMaskTests {
  func testSiblingMaskDensityAndFeatherUseStoredCoverageBeforeRawAlpha() throws {
    let directory = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    let original = try Data(contentsOf: directory.appendingPathComponent("Adobe-Filtered-Siblings.psd"))
    let saved = try Data(contentsOf: directory.appendingPathComponent("Adobe-Rasterized-Filtered-Siblings.psd"))
    let document = try PSDCodec.read(original)
    let reference = try PSDCodec.read(saved)
    let target = try XCTUnwrap(document.layers.firstIndex { $0.vectorMask != nil })
    let lower = try XCTUnwrap(document.layers.first)
    let upper = try XCTUnwrap(document.layers.last)
    XCTAssertEqual(lower.effectiveMaskProperties.feather, 2.5)
    XCTAssertEqual(upper.effectiveMaskProperties.density, Float(186) / 255)
    let featherRecord = try PSDMaskExport.plan(for: lower, in: document).data
    let densityRecord = try PSDMaskExport.plan(for: upper, in: document).data
    XCTAssertEqual(featherRecord.count, 28)
    XCTAssertEqual(featherRecord[18], 2)
    XCTAssertEqual(featherRecord.last, 0)
    XCTAssertEqual(densityRecord.count, 20)
    XCTAssertEqual(Array(densityRecord.suffix(2)), [1, 186])
    let recovered = try XCTUnwrap(document.layers[target].vectorMask?.importedCoverage?.mergedSelection)
    XCTAssertEqual(recovered.containsIntervals, true)
    let w = document.width, h = document.height
    let preview = try mergedRGB8(original, format: .psd, width: w, height: h)
    let afterPreview = try mergedRGB8(saved, format: .psd, width: w, height: h)

    for format in [PSDFileFormat.psd, .psb] {
      let bytes = try PSDCodec.writeRasterLayers(document, compression: .raw, format: format)
      XCTAssertEqual(try mergedRGB8(bytes, format: format, width: w, height: h), preview)
      var edited = try PSDCodec.readPaged(bytes)
      let imported = try XCTUnwrap(edited.layers[target].vectorMask?.importedCoverage?.mergedSelection)
      XCTAssertEqual(imported.samples, recovered.samples)
      let targetID = edited.layers[target].id
      try VectorRasterizer.rasterizeMasks(in: edited, layerIDs: [targetID]).apply(to: &edited)
      let output = try PSDCodec.writeRasterLayers(edited, compression: .raw, format: format)
      XCTAssertEqual(try mergedRGB8(output, format: format, width: w, height: h), afterPreview)
      XCTAssertNil(edited.layers[target].vectorMask)
      XCTAssertEqual(edited.layers.map(\.content), reference.layers.map(\.content))
      XCTAssertEqual(edited.layers[target].effectiveMaskProperties, reference.layers[target].effectiveMaskProperties)
      for index in edited.layers.indices where index != target {
        XCTAssertEqual(edited.layers[index].mask, reference.layers[index].mask)
        XCTAssertEqual(edited.layers[index].effectiveMaskProperties, reference.layers[index].effectiveMaskProperties)
      }
    }
  }
}

extension PSDSelectionMaskTests {
  func testOpaqueBackdropUsesSavedRGBCoverageWithOrWithoutAnAlphaPlane() throws {
    let directory = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    for (variant, channels) in [("Partial", 4), ("Full", 3)] {
      let original = try Data(contentsOf: directory.appendingPathComponent("Adobe-Opaque-\(variant).psd"))
      let rasterized = try Data(contentsOf: directory.appendingPathComponent("Adobe-Rasterized-Opaque-\(variant).psd"))
      XCTAssertEqual(Int(original[12]) * 256 + Int(original[13]), channels)
      XCTAssertEqual(Int(rasterized[12]) * 256 + Int(rasterized[13]), channels)
      let source = try PSDCodec.read(original)
      let reference = try PSDCodec.read(rasterized)
      let width = source.width, height = source.height
      let expected = try mergedRGB8(original, format: .psd, width: width, height: height, channels: channels)
      let expectedRasterized = try mergedRGB8(rasterized, format: .psd, width: width, height: height, channels: channels)
      let index = try XCTUnwrap(source.layers.firstIndex { $0.vectorMask != nil })
      let cached = try XCTUnwrap(source.layers[index].vectorMask?.importedCoverage?.mergedSelection)
      XCTAssertEqual(cached.containsIntervals, true)
      XCTAssertEqual(try NativeArchive.decode(NativeArchive.encode(source)), source)
      for format in [PSDFileFormat.psd, .psb] {
        let reopened = try PSDCodec.writeRasterLayers(source, compression: .raw, format: format,
          compositeCompression: .raw)
        XCTAssertEqual(Int(reopened[12]) * 256 + Int(reopened[13]), channels)
        XCTAssertEqual(try mergedRGB8(reopened, format: format, width: width, height: height, channels: channels),
          expected, "\(variant) \(format) reopened")
        var checked = try PSDCodec.readPaged(reopened)
        let imported = try XCTUnwrap(checked.layers[index].vectorMask?.importedCoverage?.mergedSelection)
        XCTAssertEqual(imported.samples, cached.samples)
        let target = checked.layers[index].id
        try VectorRasterizer.rasterizeMasks(in: checked, layerIDs: [target]).apply(to: &checked)
        XCTAssertEqual(checked.layers.map(\.content), reference.layers.map(\.content))
        XCTAssertNil(checked.layers[index].vectorMask)
        XCTAssertEqual(checked.layers[index].effectiveMaskProperties, reference.layers[index].effectiveMaskProperties)
        let output = try PSDCodec.writeRasterLayers(checked, compression: .raw, format: format,
          compositeCompression: .raw)
        XCTAssertEqual(Int(output[12]) * 256 + Int(output[13]), channels)
        XCTAssertEqual(try mergedRGB8(output, format: format, width: width, height: height, channels: channels),
          expectedRasterized, "\(variant) \(format) rasterized")
      }
    }
  }

  func testRGBOnlyPreviewKeepsAuxiliaryChannelsAndRestoresTransparencyWhenNeeded() throws {
    let directory = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    var source = try PSDCodec.read(directory.appendingPathComponent("Adobe-Opaque-Full.psd"))
    let matte = Pixel(0.2, 0.2, 0.2)
    let surface = try Surface(width: source.width, height: source.height, fill: matte)
    source.alphaChannels = [AlphaChannel(name: "Saved selection", pixels: surface)]
    for format in [PSDFileFormat.psd, .psb] {
      let bytes = try PSDCodec.writeRasterLayers(source, format: format, compositeCompression: .zipPrediction)
      XCTAssertEqual(bytes[13], 4)
      var reopened = try PSDCodec.readPaged(bytes)
      let saved = try XCTUnwrap(reopened.alphaChannels?.first)
      XCTAssertEqual(saved.name, "Saved selection")
      XCTAssertEqual(saved.pixels.pixel(x: 7, y: 13), matte)
      XCTAssertNotNil(reopened.layers.first { $0.vectorMask != nil }?.vectorMask?.importedCoverage?.mergedSelection)

      reopened.layers[0].visible = false
      let changed = try PSDCodec.writeRasterLayers(reopened, format: format, compositeCompression: .zipPrediction)
      XCTAssertEqual(changed[13], 5)
      let transparent = try PSDCodec.readPaged(changed)
      XCTAssertEqual(transparent.alphaChannels?.first?.pixels.pixel(x: 7, y: 13), matte)
      XCTAssertEqual(try Renderer.composite(transparent).pixel(x: 0, y: 0).a, 0)
    }
  }
}

extension PSDSelectionMaskTests {
  func testPairedEditableMasksPreserveOpaquePreviewThroughIndependentRasterization() throws {
    try checkPairedMaskRasterization(variants: ["Overlap", "Offset", "Negative", "Bottom"], channels: 3)
  }

  func testPairedEditableMasksMatchColorAndAlphaOnTranslucentBackdrops() throws {
    try checkPairedMaskRasterization(variants: ["NoBackdrop", "Translucent", "Mixed"], channels: 4)
  }

  private func checkPairedMaskRasterization(variants: [String], channels: Int) throws {
    let fixtures = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    for variant in variants {
      let original = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-Paired-\(variant).psd"))
      let source = try PSDCodec.readPaged(original)
      let targetIndices = source.layers.indices.filter { source.layers[$0].vectorMask != nil }
      XCTAssertEqual(targetIndices.count, 2)
      guard targetIndices.count == 2 else { continue }
      for index in targetIndices {
        let coverage = try XCTUnwrap(source.layers[index].vectorMask?.importedCoverage?.mergedSelection)
        XCTAssertEqual(coverage.containsIntervals, true)
        XCTAssertGreaterThan(coverage.samples.tileCount, 0)
      }
      XCTAssertEqual(source.minimumArchiveVersion, 125)
      let restored = try NativeArchive.decode(NativeArchive.encode(source))
      XCTAssertEqual(restored, source)
      let selections: [(String, [Int])] = [
        ("Paired", []), ("Rasterized-Lower", [targetIndices[0]]),
        ("Rasterized-Upper", [targetIndices[1]]), ("Rasterized-Both", targetIndices),
      ]
      for (name, indices) in selections {
        let expected = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-\(name)-\(variant).psd"))
        let preview = try mergedRGB8(expected, format: .psd, width: source.width, height: source.height, channels: channels)
        let reference = try PSDCodec.read(expected)
        var actual = restored
        if !indices.isEmpty {
          let ids = Set(indices.map { actual.layers[$0].id })
          try VectorRasterizer.rasterizeMasks(in: actual, layerIDs: ids).apply(to: &actual)
        }
        XCTAssertEqual(actual.layers.map(\.content), source.layers.map(\.content))
        for index in targetIndices {
          let layer = actual.layers[index]
          if indices.contains(index) {
            XCTAssertNil(layer.vectorMask)
            let samples = try XCTUnwrap(layer.mask)
            let expectedSamples = try XCTUnwrap(reference.layers[index].mask)
            XCTAssertEqual(samples.width, expectedSamples.width, "\(variant) \(name)")
            XCTAssertEqual(samples.height, expectedSamples.height, "\(variant) \(name)")
            XCTAssertEqual(layer.effectiveMaskProperties, reference.layers[index].effectiveMaskProperties)
          } else {
            XCTAssertEqual(layer.vectorMask, source.layers[index].vectorMask)
            XCTAssertEqual(layer.mask, source.layers[index].mask)
          }
        }
        for format in [PSDFileFormat.psd, .psb] {
          let bytes = try PSDCodec.writeRasterLayers(actual, compression: .raw, format: format,
            compositeCompression: format == .psb ? .zipPrediction : .raw)
          XCTAssertEqual(Int(bytes[13]), channels)
          let merged = try mergedRGB8(bytes, format: format, width: source.width, height: source.height, channels: channels)
          XCTAssertTrue(merged == preview, "\(variant) \(name) \(format) merged process samples")
          if name == "Paired" {
            let reopened = try PSDCodec.readPaged(bytes)
            for index in targetIndices {
              let prior = source.layers[index].vectorMask?.importedCoverage?.mergedSelection?.samples
              let recovered = reopened.layers[index].vectorMask?.importedCoverage?.mergedSelection?.samples
              XCTAssertNotNil(recovered)
              XCTAssertEqual(recovered, prior)
            }
          }
        }
      }
    }
  }
}

extension PSDSelectionMaskTests {
  func testPairedTranslucentMaskRecoveryPreservesTheNamedAlphaFollowingThePreview() throws {
    let fixtures = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    let original = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-Paired-Translucent.psd"))
    var source = try PSDCodec.readPaged(original)
    let selection = Pixel(0.4, 0.4, 0.4)
    let saved = try Surface(width: source.width, height: source.height, fill: selection)
    source.alphaChannels = [AlphaChannel(name: "Retained selection", pixels: saved)]
    let targetIndices = source.layers.indices.filter { source.layers[$0].vectorMask != nil }
    XCTAssertEqual(targetIndices.count, 2)
    for format in [PSDFileFormat.psd, .psb] {
      for compression in [PSDCompression.rle, .zipPrediction] {
        let exported = try PSDCodec.writeRasterLayers(source, format: format, compositeCompression: compression)
        XCTAssertEqual(exported[13], 5)
        let reopened = try PSDCodec.readPaged(exported)
        XCTAssertEqual(reopened.alphaChannels?.count, 1)
        let retained = try XCTUnwrap(reopened.alphaChannels?.first)
        XCTAssertEqual(retained.name, "Retained selection")
        XCTAssertEqual(retained.pixels.pixel(x: 17, y: 25), selection)
        for index in targetIndices {
          let mask = reopened.layers[index].vectorMask?.importedCoverage?.mergedSelection
          XCTAssertNotNil(mask)
          XCTAssertEqual(mask?.samples, source.layers[index].vectorMask?.importedCoverage?.mergedSelection?.samples)
        }
        XCTAssertEqual(try Renderer.composite(reopened), try Renderer.composite(source))
      }
    }
  }
}

extension PSDSelectionMaskTests {
  func testThreeAndFourEditableMasksMatchPhotoshopBeforeAndAfterRasterization() throws {
    let fixtures = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    for (name, count, channels) in [("Triple", 3, 4), ("Four", 4, 3)] {
      let original = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-Stack-\(name).psd"))
      let imported = try PSDCodec.readPaged(original)
      let targets = imported.layers.indices.filter { imported.layers[$0].vectorMask != nil }
      XCTAssertEqual(targets.count, count)
      guard targets.count == count else { continue }
      for index in targets {
        let mask = try XCTUnwrap(imported.layers[index].vectorMask?.importedCoverage?.mergedSelection)
        XCTAssertTrue(mask.containsIntervals == true)
        XCTAssertGreaterThan(mask.samples.tileCount, 0)
      }
      XCTAssertEqual(imported.minimumArchiveVersion, 125)
      let source = try NativeArchive.decode(NativeArchive.encode(imported))
      XCTAssertEqual(source, imported)
      let phases: [(name: String, indices: [Int])] = [("Stack", [])]
        + targets.enumerated().map { ("Rasterized-\($0.offset + 1)", [$0.element]) }
        + [("Rasterized-All", targets)]
      for (phase, selection) in phases {
        let expected = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-\(phase)-\(name).psd"))
        let correct = try mergedRGB8(expected, format: .psd, width: source.width, height: source.height, channels: channels)
        let adobe = try PSDCodec.read(expected)
        var edited = source
        if !selection.isEmpty {
          let ids = Set(selection.map { edited.layers[$0].id })
          try VectorRasterizer.rasterizeMasks(in: edited, layerIDs: ids).apply(to: &edited)
        }
        XCTAssertEqual(edited.layers.map(\.content), source.layers.map(\.content))
        for target in targets {
          let layer = edited.layers[target]
          if selection.contains(target) {
            XCTAssertNil(layer.vectorMask)
            XCTAssertEqual(layer.mask?.width, adobe.layers[target].mask?.width)
            XCTAssertEqual(layer.mask?.height, adobe.layers[target].mask?.height)
            XCTAssertEqual(layer.effectiveMaskProperties, adobe.layers[target].effectiveMaskProperties)
          } else {
            XCTAssertEqual(layer.vectorMask, source.layers[target].vectorMask)
            XCTAssertEqual(layer.mask, source.layers[target].mask)
          }
        }
        for format in [PSDFileFormat.psd, .psb] {
          let output = try PSDCodec.writeRasterLayers(edited, compression: .raw, format: format,
            compositeCompression: format == .psb ? .zipPrediction : .raw)
          XCTAssertEqual(Int(output[13]), channels)
          XCTAssertTrue(try mergedRGB8(output, format: format, width: source.width, height: source.height,
            channels: channels) == correct, "\(name) \(phase) \(format) merged process samples")
          if selection.isEmpty {
            let reopened = try PSDCodec.readPaged(output)
            for target in targets {
              let original = source.layers[target].vectorMask?.importedCoverage?.mergedSelection?.samples
              XCTAssertEqual(reopened.layers[target].vectorMask?.importedCoverage?.mergedSelection?.samples, original)
            }
          }
        }
      }
    }
  }
}


extension PSDSelectionMaskTests {
  func testVectorOnlyNeighborSuppliesKnownCoverageForEachSelectionMaskStack() throws {
    let fixtures = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    for (name, count) in [("One", 1), ("Pair", 2), ("Triple", 3)] {
      let editable = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-Neighbor-\(name).psd"))
      let source = try PSDCodec.readPaged(editable)
      let targets = source.layers.filter { $0.vectorMask?.importedCoverage?.extent != nil }
      let neighbor = try XCTUnwrap(source.layers.first { $0.name == "Owned vector-only neighbor" })
      XCTAssertEqual(targets.count, count)
      XCTAssertNil(neighbor.mask)
      let stored = try XCTUnwrap(neighbor.vectorMask?.importedCoverage)
      XCTAssertNil(stored.extent)
      for layer in targets {
        let coverage = try XCTUnwrap(layer.vectorMask?.importedCoverage?.mergedSelection)
        XCTAssertGreaterThan(coverage.samples.tileCount, 0)
      }
      let all = targets.map(\.id)
      let phases: [(String, [UUID])] = [("", [])]
        + all.enumerated().map { ("-Rasterized-\($0.offset + 1)", [$0.element]) }
        + [("-Rasterized-All", all)]
      for (phase, ids) in phases {
        let bytes = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-Neighbor\(phase)-\(name).psd"))
        let expected = try mergedRGB8(bytes, format: .psd, width: source.width, height: source.height, channels: 3)
        var edited = source
        if !ids.isEmpty {
          try VectorRasterizer.rasterizeMasks(in: edited, layerIDs: Set(ids)).apply(to: &edited)
        }
        XCTAssertEqual(edited.layers.first { $0.id == neighbor.id }, neighbor)
        for format in [PSDFileFormat.psd, .psb] {
          let output = try PSDCodec.writeRasterLayers(edited, compression: .raw, format: format,
            compositeCompression: format == .psb ? .zipPrediction : .raw)
          XCTAssertEqual(output[13], 3)
          XCTAssertTrue(try mergedRGB8(output, format: format, width: source.width, height: source.height,
            channels: 3) == expected, "\(name) \(phase) \(format) merged process samples")
        }
      }
    }
  }
}


extension PSDSelectionMaskTests {
  func testEditableSelectionMasksInsideNestedPassThroughGroupsMatchPhotoshop() throws {
    let fixtures = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    for (name, planes) in [("Opaque", 3), ("Translucent", 4)] {
      let original = fixtures.appendingPathComponent("Adobe-Group-\(name).psd")
      let source = try PSDCodec.readPaged(Data(contentsOf: original))
      let groups = source.layers.filter(\.isGroup)
      let outer = try XCTUnwrap(groups.first { $0.name == "Owned outer folder" })
      let inner = try XCTUnwrap(groups.first { $0.name == "Owned nested folder" })
      XCTAssertEqual(inner.parentID, outer.id)
      XCTAssertTrue(try XCTUnwrap(outer.group).passThrough)
      let targetLayers = source.layers.filter { $0.vectorMask?.importedCoverage?.extent != nil }
      XCTAssertEqual(targetLayers.count, 3)
      for target in targetLayers {
        XCTAssertNotNil(target.parentID)
        XCTAssertNotNil(target.vectorMask?.importedCoverage?.mergedSelection)
      }
      let restored = try NativeArchive.decode(NativeArchive.encode(source))
      XCTAssertEqual(source, restored)
      let targets = targetLayers.map(\.id)
      let variants: [(String, [UUID])] = [("", [])]
        + targets.enumerated().map { ("-Rasterized-\($0.offset + 1)", [$0.element]) }
        + [("-Rasterized-All", targets)]
      for (suffix, selected) in variants {
        let name = "Adobe-Group\(suffix)-\(name).psd"
        let reference = try Data(contentsOf: fixtures.appendingPathComponent(name))
        let expected = try mergedRGB8(reference, format: .psd, width: source.width,
          height: source.height, channels: planes)
        var changed = restored
        if !selected.isEmpty {
          try VectorRasterizer.rasterizeMasks(in: changed, layerIDs: Set(selected)).apply(to: &changed)
        }
        XCTAssertEqual(changed.layers.filter(\.isGroup), groups)
        XCTAssertEqual(changed.layers.map(\.parentID), source.layers.map(\.parentID))
        for format in [PSDFileFormat.psd, .psb] {
          let data = try PSDCodec.writeRasterLayers(changed, compression: .raw, format: format,
            compositeCompression: format == .psb ? .zipPrediction : .raw)
          XCTAssertEqual(Int(data[13]), planes)
          XCTAssertTrue(try mergedRGB8(data, format: format, width: source.width, height: source.height,
            channels: planes) == expected, "\(name) \(format) merged process samples")
          if selected.isEmpty {
            let reopened = try PSDCodec.readPaged(data)
            let names = Dictionary(uniqueKeysWithValues: reopened.layers.map { ($0.id, $0.name) })
            let originalNames = Dictionary(uniqueKeysWithValues: source.layers.map { ($0.id, $0.name) })
            XCTAssertEqual(reopened.layers.map { $0.parentID.flatMap { names[$0] } },
              source.layers.map { $0.parentID.flatMap { originalNames[$0] } })
          }
        }
      }
    }
    var isolated = try fixture("Adobe-Group-ReducedOpacity")
    let outer = try XCTUnwrap(isolated.layers.firstIndex { $0.name == "Owned outer folder" })
    isolated.layers[outer].content = .group(GroupContent(passThrough: false))
    XCTAssertNil(Renderer.passThroughRGB8RasterStack(isolated))
  }
}


extension PSDSelectionMaskTests {
  func testAttenuatedPassThroughFolderRetainsEditableMaskOutputAtThreeOpacities() throws {
    let fixtures = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    for (label, opacity) in [("33Percent", 84), ("57Percent", 145), ("80Percent", 204)] {
      let editable = label == "57Percent" ? "Adobe-Group-ReducedOpacity" : "Adobe-Group-Opacity-\(label)"
      let source = try PSDCodec.readPaged(Data(contentsOf: fixtures.appendingPathComponent(editable + ".psd")))
      let stack = try XCTUnwrap(Renderer.passThroughRGB8RasterStack(source))
      let opacities = stack.operations.compactMap { operation -> Int? in
        if case .endGroup(let attenuation) = operation { return attenuation.opacity }
        return nil
      }
      XCTAssertEqual(opacities, [opacity])
      XCTAssertTrue(try stack.hasOpaqueBackdrop())
      let targets = source.layers.filter { $0.vectorMask?.importedCoverage?.extent != nil }
      XCTAssertEqual(targets.count, 3)
      XCTAssertTrue(targets.allSatisfy { $0.vectorMask?.importedCoverage?.mergedSelection != nil })
      let restored = try NativeArchive.decode(NativeArchive.encode(source))
      XCTAssertEqual(restored, source)

      let all = targets.map(\.id)
      let phases: [(String, [UUID])] = [(editable, [])]
        + all.enumerated().map { ("Adobe-Group-Opacity-Rasterized-\($0.offset + 1)-\(label)", [$0.element]) }
        + [("Adobe-Group-Opacity-Rasterized-All-\(label)", all)]
      for (name, selected) in phases {
        let expected = try Data(contentsOf: fixtures.appendingPathComponent(name + ".psd"))
        let rgb = try mergedRGB8(expected, format: .psd, width: source.width, height: source.height, channels: 3)
        var edited = restored
        if !selected.isEmpty {
          try VectorRasterizer.rasterizeMasks(in: edited, layerIDs: Set(selected)).apply(to: &edited)
        }
        XCTAssertEqual(edited.layers.filter(\.isGroup), source.layers.filter(\.isGroup))
        XCTAssertEqual(edited.layers.map(\.parentID), source.layers.map(\.parentID))
        for format in [PSDFileFormat.psd, .psb] {
          let output = try PSDCodec.writeRasterLayers(edited, compression: .raw, format: format,
            compositeCompression: format == .psb ? .zipPrediction : .raw)
          XCTAssertEqual(Int(output[13]), 3)
          XCTAssertTrue(try mergedRGB8(output, format: format, width: source.width, height: source.height,
            channels: 3) == rgb, "\(name) \(format) merged process samples")
        }
      }

      // Hiding the root invalidates the proof used to omit the merged alpha plane.
      var noBackdrop = restored
      let lower = try XCTUnwrap(noBackdrop.layers.firstIndex { $0.name == "Owned opaque coordinate grid" })
      noBackdrop.layers[lower].visible = false
      XCTAssertFalse(try Renderer.passThroughRGB8RasterStack(noBackdrop)?.hasOpaqueBackdrop() == true)
    }
  }

  func testReducedOpacityPassThroughRetainsMergedAlphaAndEditableMasks() throws {
    let fixtures = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    for backdrop in ["Transparent", "Translucent"] {
      for percent in [33, 57, 80] {
        let label = "\(backdrop)\(percent)"
        let input = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-Group-Opacity-\(label).psd"))
        let rasterized = try Data(contentsOf: fixtures.appendingPathComponent(
          "Adobe-Group-Opacity-Rasterized-All-\(label).psd"))
        let source = try PSDCodec.readPaged(input)
        let stack = try XCTUnwrap(Renderer.passThroughRGB8RasterStack(source))
        XCTAssertFalse(try stack.hasOpaqueBackdrop())
        XCTAssertTrue(stack.hasGroupOpacity)
        let ids = source.layers.compactMap { layer in
          layer.vectorMask?.importedCoverage?.extent != nil ? layer.id : nil
        }
        XCTAssertEqual(ids.count, 3)
        let restored = try NativeArchive.decode(NativeArchive.encode(source))
        XCTAssertEqual(restored, source)
        var flattenedMasks = restored
        try VectorRasterizer.rasterizeMasks(in: flattenedMasks, layerIDs: Set(ids)).apply(to: &flattenedMasks)
        XCTAssertEqual(flattenedMasks.layers.filter(\.isGroup), source.layers.filter(\.isGroup))
        XCTAssertEqual(flattenedMasks.layers.map(\.parentID), source.layers.map(\.parentID))
        for (document, adobe) in [(restored, input), (flattenedMasks, rasterized)] {
          let reference = try mergedRGB8(adobe, format: .psd, width: source.width, height: source.height, channels: 4)
          for format in [PSDFileFormat.psd, .psb] {
            let output = try PSDCodec.writeRasterLayers(document, compression: .raw, format: format,
              compositeCompression: format == .psb ? .zipPrediction : .raw)
            XCTAssertEqual(Int(output[13]), 4)
            XCTAssertTrue(try mergedRGB8(output, format: format, width: source.width, height: source.height,
              channels: 4) == reference, "\(label) \(format) merged RGBA")
          }
        }
      }
    }
  }

  func testCoveredNestedAndSerialPassThroughFoldersRetainMergedAlpha() throws {
    let fixtures = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    let cases = ["CoveredTranslucent33", "CoveredTranslucent57", "CoveredTranslucent80",
      "CoveredTransparent57", "Nested57", "Serial57"]
    for label in cases {
      let editable = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-Group-Opacity-\(label).psd"))
      let rasterized = try Data(contentsOf: fixtures.appendingPathComponent(
        "Adobe-Group-Opacity-Rasterized-All-\(label).psd"))
      let source = try PSDCodec.readPaged(editable)
      let restored = try NativeArchive.decode(NativeArchive.encode(source))
      let groupCount = label == "Serial57" ? 3 : 2
      XCTAssertEqual(restored, source)
      XCTAssertEqual(source.layers.filter(\.isGroup).count, groupCount)
      let ids = source.layers.compactMap { layer in
        layer.vectorMask?.importedCoverage?.extent != nil ? layer.id : nil
      }
      XCTAssertEqual(ids.count, 3)
      var edited = restored
      try VectorRasterizer.rasterizeMasks(in: edited, layerIDs: Set(ids)).apply(to: &edited)
      XCTAssertEqual(edited.layers.map(\.parentID), source.layers.map(\.parentID))
      XCTAssertEqual(edited.layers.filter(\.isGroup), source.layers.filter(\.isGroup))
      for (document, adobe) in [(restored, editable), (edited, rasterized)] {
        let reference = try mergedRGB8(adobe, format: .psd, width: source.width, height: source.height, channels: 4)
        for format in [PSDFileFormat.psd, .psb] {
          let output = try PSDCodec.writeRasterLayers(document, compression: .raw, format: format,
            compositeCompression: format == .psb ? .zipPrediction : .raw)
          XCTAssertEqual(Int(output[13]), 4)
          XCTAssertTrue(try mergedRGB8(output, format: format, width: source.width, height: source.height,
            channels: 4) == reference, "\(label) \(format) merged RGBA")
        }
      }
    }
  }

  func testPassThroughFolderPixelMasksMatchMergedColorAndAlpha() throws {
    try checkPassThroughFolderMasks(["Feather33", "Feather57", "Feather80", "Feather100",
      "Transparent57", "Nested57"])
  }

  func testPassThroughFolderDensityAndLiveFeatherMatchPhotoshop() throws {
    try checkPassThroughFolderMasks(["Density33", "Density67", "LiveFeather2p5", "Density67Feather2p5"])
  }

  func testPassThroughFolderFeatherRangeMatchesPhotoshop() throws {
    let settings: [String: (density: Int, feather: Double)] = [
      "Short0p5": (255, 0.5), "Short1p25": (171, 1.25), "Fractional3p5": (255, 3.5),
      "Whole3": (255, 3), "Whole7": (171, 7), "Whole11": (255, 11),
      "Wide80": (171, 80), "Wide120": (255, 120),
    ]
    try checkPassThroughFolderMasks(settings.keys.sorted(), settings: settings)
  }

  func testPassThroughFolderVectorMasksMatchPhotoshopBeforeAndAfterRasterization() throws {
    let fixtures = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    for label in ["Vector57", "Vector100", "Transparent57", "Combined57", "VectorDensityFeather57"] {
      func reference(_ prefix: String) throws -> Data {
        try Data(contentsOf: fixtures.appendingPathComponent("Adobe-Group-VectorMask-\(prefix)\(label).psd"))
      }
      let editable = try reference("")
      let allChildren = try reference("Rasterized-All-")
      let bakedFolder = try reference("Baked-")
      let source = try PSDCodec.readPaged(editable)
      let restored = try NativeArchive.decode(NativeArchive.encode(source))
      XCTAssertEqual(restored, source)
      let folder = try XCTUnwrap(source.layers.first { $0.isGroup && $0.vectorMask != nil })
      let vector = try XCTUnwrap(folder.vectorMask)
      let saved = try XCTUnwrap(vector.rawCoverage(in: source))
      XCTAssertEqual(saved.samples.width, 119)
      XCTAssertEqual(saved.samples.height, 88)
      XCTAssertEqual(folder.mask != nil, label == "Combined57")
      XCTAssertEqual(vector.feather, label == "VectorDensityFeather57" ? 2.5 : 0)
      XCTAssertEqual(Int((vector.density * 255).rounded()), label == "VectorDensityFeather57" ? 171 : 255)
      XCTAssertEqual(source.layers.filter(\.isGroup).count, 2)
      let children = source.layers.filter { !$0.isGroup && $0.vectorMask != nil && $0.mask != nil }
      XCTAssertEqual(children.count, 3)

      var bakedChildren = restored
      try VectorRasterizer.rasterizeMasks(in: bakedChildren, layerIDs: Set(children.map(\.id))).apply(to: &bakedChildren)
      XCTAssertEqual(bakedChildren.layers.filter(\.isGroup), restored.layers.filter(\.isGroup))
      var baked = bakedChildren
      try VectorRasterizer.rasterizeMasks(in: baked, layerIDs: [folder.id]).apply(to: &baked)
      let bakedGroup = try XCTUnwrap(baked.layers.first { $0.id == folder.id })
      XCTAssertNil(bakedGroup.vectorMask)
      XCTAssertEqual(baked.layers.map(\.parentID), restored.layers.map(\.parentID))

      for (index, pair) in [(restored, editable), (bakedChildren, allChildren), (baked, bakedFolder)].enumerated() {
        let (document, adobe) = pair
        let channels = Int(adobe[13])
        let expected = try mergedRGB8(adobe, format: .psd, width: source.width, height: source.height, channels: channels)
        let reference = try PSDCodec.readPaged(adobe)
        let referenceFolder = try XCTUnwrap(reference.layers.first { $0.name == folder.name })
        for format in [PSDFileFormat.psd, .psb] {
          let data = try PSDCodec.writeRasterLayers(document, compression: .raw, format: format)
          XCTAssertEqual(Int(data[13]), channels)
          XCTAssertTrue(try mergedRGB8(data, format: format, width: source.width, height: source.height,
            channels: channels) == expected, "\(label) phase \(index) \(format) merged samples")
          let reopened = try PSDCodec.readPaged(data)
          let result = try XCTUnwrap(reopened.layers.first { $0.name == folder.name })
          XCTAssertEqual(result.group, referenceFolder.group)
          XCTAssertEqual(result.maskProperties, referenceFolder.maskProperties)
          if let pixelMask = referenceFolder.mask {
            let actual = try XCTUnwrap(result.mask)
            XCTAssertEqual(actual.width, pixelMask.width)
            XCTAssertEqual(actual.height, pixelMask.height)
            XCTAssertEqual(try actual.rgbaData(depth: .u8), try pixelMask.rgbaData(depth: .u8))
          }
          if index < 2 {
            let reopenedVector = try XCTUnwrap(result.vectorMask)
            XCTAssertEqual(reopenedVector.path, vector.path)
            XCTAssertEqual(reopenedVector.density, vector.density)
            XCTAssertEqual(reopenedVector.feather, vector.feather)
          } else {
            XCTAssertNil(result.vectorMask)
          }
        }
      }
    }
  }

  func testCombinedPassThroughFolderMaskKeepsLivePixelSettingsWhenRasterizingVector() throws {
    let fixtures = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    for label in ["VectorDensity67", "VectorFeather2p5", "VectorDensityFeather",
      "PixelDensity67", "PixelFeather2p5", "BothDensityFeather"]
    {
      let input = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-Group-LiveCombinedMask-\(label).psd"))
      let adobe = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-Group-LiveCombinedMask-Baked-\(label).psd"))
      let source = try PSDCodec.readPaged(input)
      let restored = try NativeArchive.decode(NativeArchive.encode(source))
      XCTAssertEqual(restored, source)
      let layer = try XCTUnwrap(source.layers.first { $0.isGroup && $0.vectorMask != nil && $0.mask != nil })
      let rawMask = try XCTUnwrap(layer.mask)
      let vector = try XCTUnwrap(layer.vectorMask)
      XCTAssertNotNil(vector.rawCoverage(in: source))
      let reference = try PSDCodec.readPaged(adobe)
      let refLayer = try XCTUnwrap(reference.layers.first { $0.name == layer.name })
      let refMask = try XCTUnwrap(refLayer.mask)

      var baked = restored
      try VectorRasterizer.rasterizeMasks(in: baked, layerIDs: [layer.id]).apply(to: &baked)
      let bakedLayer = try XCTUnwrap(baked.layers.first { $0.id == layer.id })
      let bakedMask = try XCTUnwrap(bakedLayer.mask)
      XCTAssertNil(bakedLayer.vectorMask)
      XCTAssertEqual(bakedLayer.maskProperties, refLayer.maskProperties)
      XCTAssertEqual(bakedMask.width, refMask.width)
      XCTAssertEqual(bakedMask.height, refMask.height)
      if label.hasPrefix("Pixel") {
        XCTAssertTrue(try bakedMask.rgbaData(depth: .u8) == refMask.rgbaData(depth: .u8), label)
      }

      for format in [PSDFileFormat.psd, .psb] {
        let file = try PSDCodec.writeRasterLayers(restored, compression: .raw, format: format)
        let opened = try PSDCodec.readPaged(file)
        let saved = try XCTUnwrap(opened.layers.first { $0.name == layer.name })
        let savedVector = try XCTUnwrap(saved.vectorMask)
        let savedMask = try XCTUnwrap(saved.mask)
        XCTAssertEqual(saved.maskProperties, layer.maskProperties)
        XCTAssertEqual(savedVector.feather, vector.feather)
        XCTAssertEqual(savedVector.density, vector.density)
        XCTAssertEqual(savedVector.path, vector.path)
        XCTAssertTrue(try savedMask.rgbaData(depth: .u8) == rawMask.rgbaData(depth: .u8), label)
      }
    }
  }

  func testFractionalFolderRectanglesMatchPhotoshopFromEditablePathAndStoredMask() throws {
    let fixtures = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    for label in ["Pure", "FractionalRectCombined", "FractionalRectVectorLive", "FractionalRectBothLive"] {
      let input = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-RectFolder-\(label).psd"))
      let bakedInput = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-RectFolder-Baked-\(label).psd"))
      let captured = try PSDCodec.readPaged(input)
      let index = try XCTUnwrap(captured.layers.firstIndex { $0.isGroup && $0.vectorMask != nil })
      let vector = try XCTUnwrap(captured.layers[index].vectorMask)
      let exact = try XCTUnwrap(vector.rawCoverage(in: captured))
      let generated = try XCTUnwrap(VectorRasterizer.folderRectangleCoverage(vector.path, in: captured))
      XCTAssertEqual(exact.x, generated.x)
      XCTAssertEqual(exact.y, generated.y)
      XCTAssertEqual(exact.samples.width, generated.samples.width)
      XCTAssertEqual(exact.samples.height, generated.samples.height)
      XCTAssertTrue(try exact.samples.rgbaData(depth: .u8) == generated.samples.rgbaData(depth: .u8), label)

      var native = captured
      native.layers[index].vectorMask?.importedCoverage = nil
      for original in [native, captured] {
        let restored = try NativeArchive.decode(NativeArchive.encode(original))
        XCTAssertEqual(restored, original)
        var baked = restored
        try VectorRasterizer.rasterizeMasks(in: restored, layerIDs: [captured.layers[index].id]).apply(to: &baked)

        for (document, adobe) in [(restored, input), (baked, bakedInput)] {
          let channels = Int(adobe[13])
          let expected = try mergedRGB8(adobe, format: .psd, width: captured.width, height: captured.height,
            channels: channels)
          let reference = try PSDCodec.readPaged(adobe)
          let folder = try XCTUnwrap(reference.layers.first { $0.name == captured.layers[index].name })
          for format in [PSDFileFormat.psd, .psb] {
            let data = try PSDCodec.writeRasterLayers(document, compression: .raw, format: format)
            XCTAssertEqual(Int(data[13]), channels)
            XCTAssertTrue(try mergedRGB8(data, format: format, width: captured.width, height: captured.height,
              channels: channels) == expected, "\(label) \(format)")
            let reopened = try PSDCodec.readPaged(data)
            let result = try XCTUnwrap(reopened.layers.first { $0.name == folder.name })
            XCTAssertEqual(result.group, folder.group)
            XCTAssertEqual(result.maskProperties, folder.maskProperties)
            if let mask = folder.mask {
              let other = try XCTUnwrap(result.mask)
              XCTAssertTrue(try mask.rgbaData(depth: .u8) == other.rgbaData(depth: .u8), label)
            }
            if let recorded = folder.vectorMask {
              let actual = try XCTUnwrap(result.vectorMask)
              XCTAssertEqual(recorded.path, actual.path)
              XCTAssertEqual(recorded.density, actual.density)
              XCTAssertEqual(recorded.feather, actual.feather)
            } else { XCTAssertNil(result.vectorMask) }
          }
        }
      }
    }
  }

  func testDisjointFolderMasksRetainBothChannelsAndMatchPhotoshopRasterization() throws {
    try checkFolderMaskExports("Disjoint", ["DisjointRight", "DisjointLeft", "Touching", "SingleColumn",
      "DisjointBothLive", "SingleColumnLive", "PartialRightLive", "EmptyUserBothLive", "OffCanvas"])
  }

  func testCompoundFolderRectanglesMatchPhotoshopWhenRegeneratedAndRasterized() throws {
    try checkFolderMaskExports("Boolean", ["InvertRectangle", "InvertRectangleLive", "InvertRectanglePaired",
      "InvertRectangleBothLive", "InvertOffCanvas", "Frame", "FramePaired", "TwoIslands"], regenerate: true)
  }

  func testWhiteExteriorFolderMasksPreserveSeparateChannelsAndBounds() throws {
    try checkFolderMaskExports("WhiteExterior", ["BothWhiteDisjoint", "BothWhiteLive", "BothWhiteOffCanvas",
      "BothWhiteOverlap", "BothWhiteVectorLive", "WhiteEmptyRasterInverted", "WhiteEmptyRasterPositiveLive",
      "WhiteRasterFrame", "WhiteRasterLiveInverted", "WhiteRasterPositive", "WhiteRasterPositiveLive"], regenerate: true)
  }

  func testOverlappingRectangularFolderPathsMatchPhotoshopFileOutput() throws {
    try checkFolderMaskExports("Overlap", ["ExcludeOverlap", "IntersectDisjoint", "IntersectOffCanvas",
      "IntersectPartial", "InvertThenIntersect", "SubtractOverhang", "SubtractOversized", "UnionOnePixel",
      "UnionOverlap", "UnionThenSubtract"], regenerate: true)
  }

  func testOrthogonalFolderContoursMatchPhotoshopBeforeAndAfterRasterizing() throws {
    try checkFolderMaskExports("Orthogonal", ["LPath", "UPath", "InvertedLPath", "InvertedPolygonLive",
      "StepsWithNotch", "LAndUIntersect", "XOROffCanvas", "OffCanvasL"], regenerate: true)
  }

  func testDeepRGBFolderMasksPreserveEditableCoverageAndExactUnfeatheredRasterization() throws {
    for bits in [16, 32] {
      for label in ["Fractional", "Inverted", "Orthogonal"] {
        let source = try fixture("Adobe-Depth-Editable-\(bits)-\(label)")
        let folderIndex = try XCTUnwrap(source.layers.firstIndex { $0.name == "Owned outer folder" })
        let captured = source.layers[folderIndex]
        let capturedVector = try XCTUnwrap(captured.vectorMask)
        let expectedPlan = try PSDMaskExport.plan(for: captured, in: source)
        if label == "Orthogonal" {
          XCTAssertEqual(expectedPlan.channels.map(\.id), [-2])
          let record = try XCTUnwrap(PSDMaskRecord.read(expectedPlan.data))
          XCTAssertEqual(record.vectorDensity, 171)
          XCTAssertEqual(record.vectorFeather, 2.5)
          XCTAssertEqual(capturedVector.importedCoverage?.samples.depth, source.depth)
        } else {
          XCTAssertTrue(expectedPlan.data.isEmpty)
          XCTAssertTrue(expectedPlan.channels.isEmpty)
        }
        for suppliedCoverage in [true, false] {
          var editable = source
          if !suppliedCoverage { editable.layers[folderIndex].vectorMask?.importedCoverage = nil }
          let restored = try NativeArchive.decode(NativeArchive.encode(editable))
          XCTAssertEqual(restored, editable)
          let folder = restored.layers[folderIndex]
          let actualPlan = try PSDMaskExport.plan(for: folder, in: restored)
          XCTAssertEqual(actualPlan.data, expectedPlan.data)
          XCTAssertEqual(actualPlan.channels.map(\.id), expectedPlan.channels.map(\.id))
          XCTAssertEqual(try actualPlan.channels.first?.samples?.rgbaData(depth: source.depth),
            try capturedVector.importedCoverage?.samples.rgbaData(depth: source.depth))
          for format in [PSDFileFormat.psd, .psb] {
            let bytes = try PSDCodec.writeRasterLayers(restored, compression: .raw, format: format)
            let reopened = try PSDCodec.readPaged(bytes)
            let layer = try XCTUnwrap(reopened.layers.first { $0.name == folder.name })
            XCTAssertEqual(layer.vectorMask, capturedVector)
          }
          if label == "Orthogonal" { continue }
          let reference = try fixture("Adobe-Depth-Baked-\(bits)-\(label)")
          let referenceMask = try XCTUnwrap(reference.layers.first { $0.name == folder.name })
          var rasterized = restored
          try VectorRasterizer.rasterizeMasks(in: restored, layerIDs: [folder.id]).apply(to: &rasterized)
          for format in [PSDFileFormat.psd, .psb] {
            let bytes = try PSDCodec.writeRasterLayers(rasterized, compression: .raw, format: format)
            let reopened = try PSDCodec.readPaged(bytes)
            let layer = try XCTUnwrap(reopened.layers.first { $0.name == folder.name })
            XCTAssertNil(layer.vectorMask)
            XCTAssertEqual(layer.maskProperties, referenceMask.maskProperties)
            XCTAssertEqual(layer.mask?.width, referenceMask.mask?.width)
            XCTAssertEqual(layer.mask?.height, referenceMask.mask?.height)
            XCTAssertEqual(try layer.mask?.rgbaData(depth: source.depth),
              try referenceMask.mask?.rgbaData(depth: source.depth))
          }
        }
      }
    }
  }

  func testRGB16RasterRetainsGeneratedVectorChannelThroughPSDAndPSB() throws {
    try checkRasterVectorChannel(depth: .u16)
  }

  func testRGB32RasterRetainsGeneratedVectorChannelThroughPSDAndPSB() throws {
    try checkRasterVectorChannel(depth: .f32)
  }

  func testRGB32SavedVectorFeatherUsesFourSquareWindows() throws {
    var stored = try Surface(width: 3, height: 3, depth: .f32, fill: .black)
    stored.setPixel(x: 1, y: 1, .white)
    var mask = VectorMask()
    mask.feather = 2.5
    let sampler = MaskSampler(vectorCoverage: stored, mask: mask, x: 10, y: 10,
      outside: 0, rgb8: false)
    let probes: [(x: Double, y: Double, expected: UInt32)] = [
      (11.5, 11.5, 0x3cb03811), (12.5, 11.5, 0x3ca69b69), (11.5, 12.5, 0x3ca69b69),
      (13.5, 14.5, 0x3c1b4e46), (18.5, 11.5, 0x39cd0e0b), (18.5, 18.5, 0x36ee9bfb),
      (19.5, 11.5, 0),
    ]
    for probe in probes {
      XCTAssertEqual(sampler.coverage(x: probe.x, y: probe.y).bitPattern, probe.expected)
    }
  }

  func testRGB32SavedVectorFeatherKeepsMeasuredSupportAndSamples() throws {
    var stored = try Surface(width: 3, height: 3, depth: .f32, fill: .black)
    stored.setPixel(x: 1, y: 1, .white)
    // Alpha words from Photoshop RGB32 PSDs saved with a one-pixel vector mask.
    let references: [(radius: Double, reach: Int, center: UInt32, edge: UInt32, corner: UInt32)] = [
      (2.25, 6, 0x3cdd8721, 0x3a3f9776, 0x37a5b36e),
      (3.5, 10, 0x3c37d746, 0x38d7e2f7, 0x357d84a9),
      (12.25, 39, 0x3a753a8c, 0x334b130c, 0x2c282a95),
      (12.5, 38, 0x3a6a2bd9, 0x34cd6386, 0x2f3424dc),
      (13, 40, 0x3a5c2017, 0x3483b3c5, 0x2e9d98ab),
    ]
    for reference in references {
      var mask = VectorMask()
      mask.feather = reference.radius
      let sampler = MaskSampler(vectorCoverage: stored, mask: mask, x: 49, y: 49,
        outside: 0, rgb8: false)
      let center = 50.5
      let edge = center + Double(reference.reach)
      let label = "\(reference.radius) px vector feather"
      XCTAssertEqual(sampler.coverage(x: center, y: center).bitPattern, reference.center, label)
      XCTAssertEqual(sampler.coverage(x: edge, y: center).bitPattern, reference.edge, label)
      XCTAssertEqual(sampler.coverage(x: edge, y: edge).bitPattern, reference.corner, label)
      XCTAssertEqual(sampler.coverage(x: edge + 1, y: center), 0, label)
    }

    var attenuated = VectorMask()
    attenuated.density = Float(219) / 255
    attenuated.feather = 3.5
    let sampler = MaskSampler(vectorCoverage: stored, mask: attenuated, x: 49, y: 49,
      outside: 0, rgb8: false)
    XCTAssertEqual(sampler.coverage(x: 0.5, y: 0.5).bitPattern, 0x3e10908c)
  }

  func testRGB32EditableRectangleRendersAndRasterizesSavedPhotoshopEdgeSamples() throws {
    let points = [PathPoint(19.375, 13.125), .init(73.8125, 13.125),
      .init(73.8125, 83.875), .init(19.375, 83.875)]
    let path = VectorPath(components: [
      PathComponent(knots: points.map { PathKnot($0) }, closed: true),
    ])
    let pixels = try Surface(width: 100, height: 100, depth: .f32, fill: .white,
      colorEncoding: .linearRGB)
    var layer = Layer(name: "Editable rectangle", content: .raster(pixels))
    layer.vectorMask = VectorMask(path: path)
    var document = try CraftDocument(width: 100, height: 100, depth: .f32)
    document.layers = [layer]
    document.activeLayerID = layer.id
    let composite = try Renderer.composite(document)
    let references: [(x: Int, y: Int, alpha: UInt32)] = [
      (18, 13, 0), (19, 13, 0x3f0f8f90), (20, 13, 0x3f5ddddf),
      (19, 14, 0x3f25a5a6), (20, 14, 0x3f800000),
      (73, 83, 0x3f36b6b7), (74, 83, 0), (73, 82, 0x3f52d2d4),
    ]
    for reference in references {
      XCTAssertEqual(composite.linearPixel(x: reference.x, y: reference.y).a.bitPattern, reference.alpha)
    }
    let scope = IntRect(x: 17, y: 11, width: 55, height: 59)
    let crop = try Renderer.composite(document, region: scope)
    for y in scope.y..<(scope.y + scope.height) {
      for x in scope.x..<(scope.x + scope.width) {
        XCTAssertEqual(crop.linearPixel(x: x, y: y), composite.linearPixel(x: x, y: y))
      }
    }
    let rasterized = try VectorRasterizer.rasterizeMasks(in: document, layerIDs: [layer.id])
    try rasterized.apply(to: &document)
    XCTAssertNil(document.layers[0].vectorMask)
    XCTAssertEqual(document.layers[0].mask?.depth, .f32)
    XCTAssertEqual(try Renderer.composite(document).rgbaData(depth: .f32), try composite.rgbaData(depth: .f32))
  }

  func testRGB32PlacedTranslucentRasterRetainsItsObservableVectorMask() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    let bytes = try Data(contentsOf: root.appendingPathComponent("Adobe-RGB32-Placed-Translucent-Curve.psd"))
    var document = try PSDCodec.readPaged(bytes)
    XCTAssertEqual(document.width, 136)
    XCTAssertEqual(document.height, 132)
    let layer = try XCTUnwrap(document.layers.first)
    XCTAssertEqual(layer.x, 20)
    XCTAssertEqual(layer.y, 9)
    XCTAssertEqual(layer.opacity, Float(158) / 255)
    let vector = try XCTUnwrap(layer.vectorMask)
    let coverage = try XCTUnwrap(vector.importedCoverage)
    XCTAssertEqual(coverage.x, 44)
    XCTAssertEqual(coverage.y, 21)
    XCTAssertEqual(coverage.samples.width, 70)
    XCTAssertEqual(coverage.samples.height, 76)
    guard case .raster(let raster) = layer.content else { return XCTFail("Expected a raster layer.") }
    XCTAssertFalse(try raster.isOpaque())

    let open = try Renderer.composite(document)
    var encoded: [UInt8] = []
    let start = try mergedImageStart(bytes, format: .psd)
    let planeBytes = document.width * document.height * 4
    XCTAssertEqual(Data(bytes[start..<(start + 2)]), Data([0, 0]))
    for y in 0..<document.height {
      for x in 0..<document.width {
        try PSDChannelCodec.append(open.linearPixel(x: x, y: y).a, depth: 32, to: &encoded)
      }
    }
    XCTAssertEqual(Data(encoded), bytes[(start + 2 + 3 * planeBytes)...])
    for format in [PSDFileFormat.psd, .psb] {
      let reopened = try PSDCodec.readPaged(PSDCodec.writeRasterLayers(document, format: format))
      XCTAssertEqual(reopened.layers.first?.vectorMask, vector)
      XCTAssertEqual(try Renderer.composite(reopened), open)
    }
    let native = try NativeArchive.decode(NativeArchive.encode(document))
    XCTAssertEqual(native.layers.first?.vectorMask, vector)
    try VectorRasterizer.rasterizeMasks(in: document, layerIDs: [layer.id]).apply(to: &document)
    XCTAssertEqual(try Renderer.composite(document), open)
    XCTAssertNil(document.layers[0].vectorMask)
    XCTAssertEqual(document.layers[0].maskCoordinateTransform, .translation(44, 21))

  }

  func testRGB32IsolatedSiblingVectorMasksSurvivePSDAndPSB() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    let source = try Data(contentsOf: root.appendingPathComponent("Adobe-RGB32-Disjoint-Clipped-Curves.psd"))
    let document = try PSDCodec.readPaged(source)
    let masks = document.layers.compactMap(\.vectorMask)
    XCTAssertEqual(masks.count, 2)
    XCTAssertTrue(masks.allSatisfy { $0.importedCoverage?.hasPartialRGB32Samples == true })
    let opened = try Renderer.composite(document)
    try assertRGB32CompositeMatchesAdobe(opened, source: source, width: document.width, height: document.height)

    let layerIDs = Set(document.layers.map(\.id))
    var baked = document
    try VectorRasterizer.rasterizeMasks(in: document, layerIDs: layerIDs).apply(to: &baked)
    XCTAssertTrue(baked.layers.allSatisfy { $0.vectorMask == nil && $0.mask != nil })
    XCTAssertEqual(try Renderer.composite(baked), opened)
    XCTAssertEqual(try NativeArchive.decode(NativeArchive.encode(document)), document)
    for format in [PSDFileFormat.psd, .psb] {
      let reopened = try PSDCodec.readPaged(PSDCodec.writeRasterLayers(document, format: format))
      XCTAssertEqual(reopened.layers.compactMap(\.vectorMask), masks)
      XCTAssertEqual(try Renderer.composite(reopened), opened)
    }
  }

  func testRGB32OverlapRecoversBothMasksAndRejectsAContradictoryPreview() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    for name in ["Adobe-RGB32-Overlapping-Curves", "Adobe-RGB32-Overlapping-Inverted-Curves"] {
      let source = try Data(contentsOf: root.appendingPathComponent(name + ".psd"))
      let document = try PSDCodec.readPaged(source)
      let masks = document.layers.compactMap(\.vectorMask)
      XCTAssertEqual(masks.count, 2)
      XCTAssertTrue(masks.allSatisfy { $0.importedCoverage != nil })
      XCTAssertEqual(masks.filter { $0.importedCoverage?.hasPartialRGB32Samples == true }.count,
        name.contains("Inverted") ? 1 : 0)
      let opened = try Renderer.composite(document)
      try assertRGB32CompositeMatchesAdobe(opened, source: source, width: document.width, height: document.height)
      var rasterized = document
      try VectorRasterizer.rasterizeMasks(in: document, layerIDs: Set(document.layers.map(\.id)))
        .apply(to: &rasterized)
      XCTAssertEqual(try Renderer.composite(rasterized), opened)
      let archived = try NativeArchive.decode(NativeArchive.encode(document))
      XCTAssertEqual(try Renderer.composite(archived), opened)
      let area = IntRect(x: 40, y: 18, width: 85, height: 77)
      let viewport = try Renderer.composite(document, region: area)
      for y in area.y..<(area.y + area.height) {
        for x in area.x..<(area.x + area.width) {
          XCTAssertEqual(viewport.linearPixel(x: x, y: y), opened.linearPixel(x: x, y: y))
        }
      }
      for format in [PSDFileFormat.psd, .psb] {
        let reopened = try PSDCodec.readPaged(PSDCodec.writeRasterLayers(document, format: format))
        XCTAssertEqual(reopened.layers.compactMap(\.vectorMask), masks)
        XCTAssertEqual(try Renderer.composite(reopened), opened)
        let reopenedRaster = try PSDCodec.readPaged(PSDCodec.writeRasterLayers(rasterized, format: format))
        XCTAssertEqual(try Renderer.composite(reopenedRaster), opened)
      }
      if !name.contains("Inverted") {
        // The corner of the first raster lies in the canvas and outside both paths.
        var stale = source
        let merged = try mergedImageStart(stale, format: .psd) + 2
        let sample = merged + 4 * (3 * document.height * document.width + 8 * document.width + 6)
        XCTAssertEqual(stale[sample..<(sample + 4)], Data([0, 0, 0, 0]))
        stale.replaceSubrange(sample..<(sample + 4), with: [0x3f, 0x80, 0, 0])
        let reopened = try PSDCodec.readPaged(stale)
        XCTAssertTrue(reopened.layers.allSatisfy { $0.vectorMask?.importedCoverage == nil })
      }
    }
    let equal = try PSDCodec.read(root.appendingPathComponent("Adobe-RGB32-Overlapping-Same-Colour-Curves.psd"))
    let planes = equal.layers.compactMap { $0.vectorMask?.importedCoverage }
    XCTAssertEqual(planes.count, 2)
    for plane in planes {
      XCTAssertTrue(plane.hasPartialRGB32Samples)
      let unknown = (0..<plane.samples.height).reduce(0) { result, y in
        result + (0..<plane.samples.width).filter { plane.samples.pixel(x: $0, y: y).a == 0 }.count
      }
      XCTAssertEqual(unknown, 1)
    }
  }

  func testRGB32CurveOnOpaqueRasterKeepsThreeChannelMergedSamples() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    let source = try Data(contentsOf: root.appendingPathComponent("Adobe-RGB32-Curve-on-Opaque-Raster.psd"))
    let document = try PSDCodec.readPaged(source)
    XCTAssertEqual(source[13], 3)
    let vector = try XCTUnwrap(document.layers.last?.vectorMask)
    XCTAssertNotNil(vector.importedCoverage)
    let image = try Renderer.composite(document)
    try assertRGB32CompositeMatchesAdobe(image, source: source, width: document.width, height: document.height)
    var rasterized = document
    try VectorRasterizer.rasterizeMasks(in: document, layerIDs: [document.layers[1].id]).apply(to: &rasterized)
    let adobe = Data(source[(try mergedImageStart(source, format: .psd) + 2)...])
    for format in [PSDFileFormat.psd, .psb] {
      for model in [document, rasterized] {
        let saved = try PSDCodec.writeRasterLayers(model, compression: .raw, format: format)
        XCTAssertEqual(saved[13], 3)
        XCTAssertEqual(Data(saved[(try mergedImageStart(saved, format: format) + 2)...]), adobe)
        let reopened = try PSDCodec.readPaged(saved)
        XCTAssertEqual(try Renderer.composite(reopened), image)
        if model.layers[1].vectorMask != nil { XCTAssertEqual(reopened.layers[1].vectorMask, vector) }
      }
    }
  }

  func testRGB32GroupRetainsTheRoundingVerifiedByPhotoshopMergedSamples() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    for name in ["PassThrough", "PassThrough63", "Normal", "Normal63"] {
      let bytes = try Data(contentsOf: root.appendingPathComponent("Adobe-RGB32-Group-" + name + ".psd"))
      let document = try PSDCodec.readPaged(bytes)
      XCTAssertEqual(RGB32NormalRenderer.Arithmetic.observed(in: document), .fused, name)
      XCTAssertEqual(document.layers.first(where: \.isGroup)?.group?.passThrough,
        name.hasPrefix("PassThrough"), name)
      let rendered = try Renderer.composite(document)
      try assertRGB32CompositeMatchesAdobe(rendered, source: bytes, width: document.width, height: document.height)
      let native = try NativeArchive.decode(NativeArchive.encode(document))
      XCTAssertEqual(try Renderer.composite(native), rendered, name)
      let adobeStart = try mergedImageStart(bytes, format: .psd) + 2
      for format in [PSDFileFormat.psd, .psb] {
        let written = try PSDCodec.writeRasterLayers(document, compression: .raw, format: format)
        let start = try mergedImageStart(written, format: format) + 2
        XCTAssertEqual(Data(written[start...]), Data(bytes[adobeStart...]), name)
        let reopened = try PSDCodec.readPaged(written)
        XCTAssertEqual(RGB32NormalRenderer.Arithmetic.observed(in: reopened), .fused, name)
        XCTAssertEqual(try Renderer.composite(reopened), rendered, name)
      }
      var contradictory = bytes
      let firstAlpha = adobeStart + 12 * document.width * document.height
      XCTAssertEqual(Data(contradictory[firstAlpha..<(firstAlpha + 4)]), Data([0, 0, 0, 0]))
      contradictory.replaceSubrange(firstAlpha..<(firstAlpha + 4), with: [0x3f, 0x80, 0, 0])
      let unverified = try PSDCodec.readPaged(contradictory)
      XCTAssertNil(RGB32NormalRenderer.Arithmetic.observed(in: unverified), name)
      XCTAssertEqual(unverified.layers.count, document.layers.count, name)
    }
  }

  func testOpaqueRGB32GroupsKeepTheirThreeProcessPlanesAndNamedAlpha() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    let names = ["BackgroundPass", "BackgroundNormal63", "BackgroundNested", "OpaqueLayerWithSavedAlpha",
      "BackgroundWithSavedAlpha", "OpaqueRootGroup", "OpaqueRootGroupWithSavedAlpha"]
    for name in names {
      let input = try Data(contentsOf: root.appendingPathComponent("Adobe-RGB32-Group-" + name + ".psd"))
      let document = try PSDCodec.readPaged(input)
      let named = name.hasSuffix("WithSavedAlpha") ? ["Owned saved alpha"] : []
      XCTAssertEqual(Int(input[13]), 3 + named.count, name)
      XCTAssertEqual(PSDAuxiliaryChannels.all(document).map(\.name), named, name)
      XCTAssertEqual(RGB32NormalRenderer.Arithmetic.observed(in: document), .fused, name)
      let rendered = try Renderer.composite(document)
      let native = try NativeArchive.decode(NativeArchive.encode(document))
      XCTAssertEqual(try Renderer.composite(native), rendered, name)
      let start = try mergedImageStart(input, format: .psd) + 2
      for format in [PSDFileFormat.psd, .psb] {
        let written = try PSDCodec.writeRasterLayers(native, compression: .raw, format: format)
        let output = try mergedImageStart(written, format: format) + 2
        XCTAssertEqual(written[13], input[13], name)
        XCTAssertEqual(Data(written[output...]), Data(input[start...]), name)
        let reopened = try PSDCodec.readPaged(written)
        XCTAssertEqual(PSDAuxiliaryChannels.all(reopened).map(\.name), named, name)
        XCTAssertEqual(RGB32NormalRenderer.Arithmetic.observed(in: reopened), .fused, name)
        XCTAssertEqual(try Renderer.composite(reopened), rendered, name)
      }
      if name == "OpaqueRootGroupWithSavedAlpha" {
        let first = try XCTUnwrap(document.children(of: nil).first)
        var changed = document
        let index = try XCTUnwrap(changed.layers.firstIndex(where: { $0.id == first.id }))
        changed.layers[index].visible = false
        let output = try PSDCodec.writeRasterLayers(changed)
        XCTAssertEqual(output[13], 5, "The new transparency needs a plane separate from the saved alpha.")
        let transparent = try PSDCodec.readPaged(output)
        XCTAssertEqual(PSDAuxiliaryChannels.all(transparent).map(\.name), named)
        let corner = try Renderer.composite(transparent).linearPixel(x: 0, y: 0)
        XCTAssertEqual(corner.a, 0)
      }
      if name == "BackgroundNormal63" {
        var stale = input
        XCTAssertNotEqual(Data(stale[start..<(start + 4)]), Data([0, 0, 0, 0]))
        stale.replaceSubrange(start..<(start + 4), with: [0, 0, 0, 0])
        let unknown = try PSDCodec.readPaged(stale)
        XCTAssertNil(RGB32NormalRenderer.Arithmetic.observed(in: unknown))
        XCTAssertEqual(unknown.layers.count, document.layers.count)
      }
    }
  }

  func testRGB32FlatStacksUseThePhotoshopPreviewOnEitherArchitecture() throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    for name in ["OpaqueFive", "TranslucentFour"] {
      let input = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-RGB32-Flat-" + name + ".psd"))
      let document = try PSDCodec.readPaged(input)
      let translucent = name == "TranslucentFour"
      let savedSelection = translucent ? [] : ["Owned flat selection"]
      XCTAssertEqual(document.layers.count, translucent ? 4 : 5)
      XCTAssertEqual(PSDAuxiliaryChannels.all(document).map(\.name), savedSelection)
      XCTAssertEqual(RGB32NormalRenderer.Arithmetic.observed(in: document), .fused)
      XCTAssertEqual(RGB32NormalRenderer.usesWhitePadding(document), translucent)
      let rendered = try Renderer.composite(document)
      let archive = try NativeArchive.decode(NativeArchive.encode(document))
      XCTAssertEqual(try Renderer.composite(archive), rendered)

      let start = try mergedImageStart(input, format: .psd) + 2
      for format in [PSDFileFormat.psd, .psb] {
        let written = try PSDCodec.writeRasterLayers(archive, compression: .raw, format: format)
        let output = try mergedImageStart(written, format: format) + 2
        XCTAssertEqual(written[13], input[13])
        XCTAssertEqual(Data(written[output...]), Data(input[start...]), name)
        let reopened = try PSDCodec.readPaged(written)
        XCTAssertEqual(PSDAuxiliaryChannels.all(reopened).map(\.name), savedSelection)
        XCTAssertEqual(RGB32NormalRenderer.usesWhitePadding(reopened), translucent)
        XCTAssertEqual(try Renderer.composite(reopened), rendered)
      }

      var stale = input
      let firstPixel = start..<(start + 4)
      stale.replaceSubrange(firstPixel, with: [0x41, 0x80, 0, 0])
      let retainedLayers = try PSDCodec.readPaged(stale)
      XCTAssertEqual(retainedLayers.layers.count, document.layers.count)
      XCTAssertNil(RGB32NormalRenderer.Arithmetic.observed(in: retainedLayers))
      XCTAssertFalse(RGB32NormalRenderer.usesWhitePadding(retainedLayers))
    }
  }

  func testRGB32FlatStackWhitePaddingSurvivesRegionalAndSparseComposition() throws {
    let input = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks/Adobe-RGB32-Flat-TranslucentFour.psd")
    let document = try PSDCodec.readPaged(Data(contentsOf: input))
    let full = try Renderer.composite(document)
    let region = IntRect(x: 100, y: 30, width: 28, height: 90)
    let regional = try Renderer.composite(document, region: region)
    let paged = try PagedCanvasRenderer.composite(document, region: region)
    for y in region.y..<(region.y + region.height) {
      for x in region.x..<(region.x + region.width) {
        let expected = full.linearPixel(x: x, y: y)
        XCTAssertTrue(regional.linearPixel(x: x, y: y).hasSameBits(as: expected))
        XCTAssertTrue(paged.linearPixel(x: x, y: y).hasSameBits(as: expected))
      }
    }

    var unmasked = document
    for i in unmasked.layers.indices {
      unmasked.layers[i].mask = nil
      unmasked.layers[i].maskProperties = nil
    }
    let sparse = try XCTUnwrap(SparseCanvasRenderer.composite(unmasked))
    XCTAssertEqual(sparse, try Renderer.composite(unmasked))
  }

  func testIndependentRGB32ClippingKeepsPhotoshopSamplesAcrossClearAndOpaqueBackdrops() throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    let names = ["OnlyNominal", "OnlyStrong", "OnlyShifted", "OnlyMasked", "IsolatedFolder", "OpaqueBackdrop",
      "IsolatedOverTranslucent", "IsolatedHalfOpacity", "PassOverOpaque"]
    for name in names {
      let input = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-RGB32-Independent-" + name + ".psd"))
      let document = try PSDCodec.readPaged(input)
      let region = IntRect(x: 0, y: 0, width: document.width, height: document.height)
      let base = try XCTUnwrap(document.layers.first { $0.name == "Middle" })
      XCTAssertFalse(base.clipsBlendAsGroup, name)
      XCTAssertEqual(document.layers.filter(\.isClipped).count, 1, name)
      XCTAssertEqual(RGB32NormalRenderer.Arithmetic.observed(in: document), .fused, name)
      let rendered = try XCTUnwrap(RGB32HierarchyRenderer.composite(document, region: region))
      let patchBounds = IntRect(x: 9, y: 11, width: 39, height: 33)
      let patch = try Renderer.composite(document, region: patchBounds)
      XCTAssertEqual(try patch.cropped(to: patchBounds), try rendered.cropped(to: patchBounds), name)
      var edit = EditorSession(document: document)
      try edit.execute(.blendClippedAsGroup(base.id, true))
      XCTAssertTrue(try XCTUnwrap(edit.document.layers.first { $0.id == base.id }).clipsBlendAsGroup)
      XCTAssertEqual(try Renderer.composite(edit.document), rendered, name)
      try edit.undo()
      XCTAssertEqual(edit.document, document, name)
      let archived = try NativeArchive.decode(NativeArchive.encode(document))
      XCTAssertEqual(try Renderer.composite(archived), rendered, name)
      let inputStart = try mergedImageStart(input, format: .psd) + 2
      for format in [PSDFileFormat.psd, .psb] {
        let written = try PSDCodec.writeRasterLayers(archived, compression: .raw, format: format)
        let start = try mergedImageStart(written, format: format) + 2
        XCTAssertEqual(written[13], input[13], name)
        XCTAssertEqual(Data(written[start...]), Data(input[inputStart...]), name)
        let reopened = try PSDCodec.readPaged(written)
        XCTAssertEqual(reopened.layers.first { $0.name == "Middle" }?.clipsBlendAsGroup, false, name)
        XCTAssertEqual(try Renderer.composite(reopened), rendered, name)
      }
    }
  }

  func testIndependentRGB32ClippingWithVariableBackdropKeepsItsFallback() throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures")
    let references = ["rgb32-groups/06-clipping-independent.psd",
      "PSDSelectionMasks/Adobe-RGB32-Independent-PassOverTranslucent.psd"]
    for path in references {
      let reference = fixtures.appendingPathComponent(path)
      let document = try PSDCodec.readPaged(Data(contentsOf: reference))
      let region = IntRect(x: 0, y: 0, width: document.width, height: document.height)
      XCTAssertNil(try RGB32HierarchyRenderer.composite(document, region: region), path)
      XCTAssertNil(RGB32NormalRenderer.Arithmetic.observed(in: document), path)
      XCTAssertFalse(try XCTUnwrap(document.layers.first { $0.name == "Middle" }).clipsBlendAsGroup)
    }
  }

  private func assertRGB32CompositeMatchesAdobe(_ actual: Surface, source: Data, width: Int, height: Int) throws {
    let start = try mergedImageStart(source, format: .psd)
    let channels = Int(source[13]), planeSize = width * height
    precondition(channels == 3 || channels == 4)
    XCTAssertEqual(Data(source[start..<(start + 2)]), Data([0, 0]))
    let adobe = Data(source[(start + 2)...])
    XCTAssertEqual(adobe.count, channels * planeSize * MemoryLayout<UInt32>.size)
    let mismatches = adobe.withUnsafeBytes { samples in
      var count = 0
      for y in 0..<height {
        for x in 0..<width {
          let pixel = PSDMergedSample.encodeLinear(actual.linearPixel(x: x, y: y))
          let expected = (0..<4).map { channel -> UInt32 in
            if channel >= channels { return Float(1).bitPattern }
            return UInt32(bigEndian: samples.loadUnaligned(
              fromByteOffset: 4 * (channel * planeSize + y * width + x), as: UInt32.self))
          }
          if [pixel.r, pixel.g, pixel.b, pixel.a].map(\.bitPattern) != expected { count += 1 }
        }
      }
      return count
    }
    XCTAssertEqual(mismatches, 0)
  }

  func testRGB32PartialCurveCoverageSurvivesPreviewAndNativeRoundTrips() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    for name in ["Adobe-RGB32-Clipped-Curve", "Adobe-RGB32-Transparent-Curve-Edge"] {
      let bytes = try Data(contentsOf: root.appendingPathComponent(name + ".psd"))
      let document = try PSDCodec.readPaged(bytes)
      let source = try XCTUnwrap(document.layers.first)
      let saved = try XCTUnwrap(source.vectorMask?.importedCoverage)
      XCTAssertTrue(saved.hasPartialRGB32Samples)
      XCTAssertEqual(document.minimumArchiveVersion, ImportedVectorMaskCoverage.partialRGB32ArchiveVersion)
      if name.contains("Clipped") {
        XCTAssertEqual(saved.y, 0)
        XCTAssertEqual(saved.samples.height, 64)
      } else {
        XCTAssertGreaterThan(saved.samples.height, 64)
        XCTAssertGreaterThan((0..<saved.samples.height).reduce(0) { result, y in
          result + (0..<saved.samples.width).filter { saved.samples.pixel(x: $0, y: y).a == 0 }.count
        }, 0)
      }
      let composite = try Renderer.composite(document)
      let merged = try mergedImageStart(bytes, format: .psd)
      let size = document.width * document.height * 4
      XCTAssertEqual(Data(bytes[merged..<(merged + 2)]), Data([0, 0]))
      var alpha: [UInt8] = []
      for y in 0..<document.height {
        for x in 0..<document.width {
          try PSDChannelCodec.append(composite.linearPixel(x: x, y: y).a, depth: 32, to: &alpha)
        }
      }
      XCTAssertEqual(Data(alpha), bytes[(merged + 2 + 3 * size)...])
      let native = try NativeArchive.decode(NativeArchive.encode(document))
      XCTAssertEqual(native.layers.first?.vectorMask, source.vectorMask)
      for format in [PSDFileFormat.psd, .psb] {
        let output = try PSDCodec.writeRasterLayers(document, format: format)
        let reopened = try PSDCodec.readPaged(output)
        XCTAssertEqual(reopened.layers.first?.vectorMask, source.vectorMask)
        XCTAssertEqual(try Renderer.composite(reopened), composite)
      }
      var baked = document
      try VectorRasterizer.rasterizeMasks(in: baked, layerIDs: [source.id]).apply(to: &baked)
      XCTAssertNil(baked.layers.first?.vectorMask)
      XCTAssertEqual(try Renderer.composite(baked), composite)

      // Applying Feather still uses the exact samples in the observed area.
      var edited = document
      edited.layers[0].vectorMask?.feather = 2.5
      edited.layers[0].vectorMask?.density = Float(184) / 255
      let feathered = try Renderer.composite(edited)
      let reopened = try PSDCodec.readPaged(PSDCodec.writeRasterLayers(edited, format: .psb))
      XCTAssertNotNil(reopened.layers.first?.vectorMask)
      XCTAssertEqual(try Renderer.composite(reopened), feathered)
      try VectorRasterizer.rasterizeMasks(in: edited, layerIDs: [source.id]).apply(to: &edited)
      XCTAssertEqual(try Renderer.composite(edited), feathered)
    }
  }

  func testRGB32CurvedVectorMaskKeepsCoverageFromAnOpaqueMergedPreview() throws {
    let location = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks/Adobe-RGB32-Curved-Vector-Preview.psd")
    let bytes = try Data(contentsOf: location)
    let start = try mergedImageStart(bytes, format: .psd)
    let alphaStart = start + 2 + 3 * 100 * 100 * 4
    XCTAssertEqual(Data(bytes[start..<(start + 2)]), Data([0, 0]))
    let expected = bytes[alphaStart..<(alphaStart + 100 * 100 * 4)]
    var document = try PSDCodec.readPaged(bytes)
    let mask = try XCTUnwrap(document.layers[0].vectorMask)
    XCTAssertTrue(mask.path.components[0].knots.contains { $0.anchor != $0.outgoing })
    XCTAssertNotNil(mask.importedCoverage)
    XCTAssertNil(document.layers[0].mask)

    func alpha(_ document: CraftDocument) throws -> Data {
      let pixels = try Renderer.composite(document)
      var encoded: [UInt8] = []
      for y in 0..<100 {
        for x in 0..<100 {
          try PSDChannelCodec.append(pixels.pixel(x: x, y: y).a, depth: 32, to: &encoded)
        }
      }
      return Data(encoded)
    }
    XCTAssertEqual(try alpha(document), expected)
    for format in [PSDFileFormat.psd, .psb] {
      let reopened = try PSDCodec.readPaged(PSDCodec.writeRasterLayers(document, format: format))
      XCTAssertNotNil(reopened.layers[0].vectorMask?.importedCoverage)
      XCTAssertEqual(try alpha(reopened), expected)
    }
    var changedPath = mask
    changedPath.path.components[0].knots[0].outgoing.x += 3
    XCTAssertNil(changedPath.importedCoverage)

    let edit = try VectorRasterizer.rasterizeMasks(in: document, layerIDs: [document.layers[0].id])
    try edit.apply(to: &document)
    XCTAssertNil(document.layers[0].vectorMask)
    XCTAssertEqual(try alpha(document), expected)

    // A stale preview puts an impossible transparent sample inside the path.
    var stale = bytes
    let inside = alphaStart + (46 * 100 + 80) * 4
    XCTAssertEqual(Data(stale[inside..<(inside + 4)]), Data([0x3f, 0x80, 0, 0]))
    stale.replaceSubrange(inside..<(inside + 4), with: [0, 0, 0, 0])
    XCTAssertNil(try PSDCodec.readPaged(stale).layers[0].vectorMask?.importedCoverage)
    let unaffected = try Renderer.composite(PSDCodec.readPaged(stale))
    XCTAssertEqual(unaffected.pixel(x: 80, y: 46).a, 1)
  }

  func testRGB32VectorBakeKeepsReducedDensityOutsideAnOffsetMask() throws {
    let points = [PathPoint(-8.625, 24.125), .init(45.8125, 24.125),
      .init(45.8125, 94.875), .init(-8.625, 94.875)]
    let path = VectorPath(components: [.init(knots: points.map { PathKnot($0) }, closed: true)])
    let source = try Surface(width: 100, height: 100, depth: .f32, fill: .white,
      colorEncoding: .linearRGB)
    let rasterBounds = IntRect(x: -28, y: 11, width: 100, height: 100)
    let featheredBounds = IntRect(x: -49, y: -16, width: 135, height: 151)
    let cases = [(0.0, false, rasterBounds), (12.25, true, featheredBounds),
      (12.25, false, featheredBounds)]
    for (feather, usesSavedCoverage, expected) in cases {
      var vector = VectorMask(path: path)
      vector.density = Float(212) / 255
      vector.feather = feather
      if usesSavedCoverage {
        var stored = try Surface(width: 57, height: 73, depth: .f32, fill: .white)
        stored.setPixel(x: 0, y: 0, .black)
        vector.importedCoverage = .init(samples: stored, x: -10, y: 23, outside: 0,
          canvasWidth: 100, canvasHeight: 100)
      }
      var layer = Layer(name: "Offset vector", content: .raster(source))
      layer.x = -28
      layer.y = 11
      layer.vectorMask = vector
      var document = try CraftDocument(width: 100, height: 100, depth: .f32)
      document.layers = [layer]
      document.activeLayerID = layer.id

      let before = try Renderer.composite(document).rgbaData(depth: .f32)
      let edit = try VectorRasterizer.rasterizeMasks(in: document, layerIDs: [layer.id])
      try edit.apply(to: &document)

      let result = document.layers[0]
      let mask = try XCTUnwrap(result.mask)
      XCTAssertNil(result.vectorMask)
      XCTAssertEqual(result.maskCoordinateTransform, .translation(Double(expected.x), Double(expected.y)))
      XCTAssertEqual(mask.width, expected.width)
      XCTAssertEqual(mask.height, expected.height)
      XCTAssertEqual(mask.depth, .f32)
      XCTAssertEqual(result.effectiveMaskProperties.outside, 0)
      // Photoshop's saved Float32 exterior for the density byte 212.
      XCTAssertEqual(mask.pixel(x: 0, y: 0).r.bitPattern, 0x3e2caca8)
      XCTAssertEqual(try Renderer.composite(document).rgbaData(depth: .f32), before)
      for format in [PSDFileFormat.psd, .psb] {
        let bytes = try PSDCodec.writeRasterLayers(document, compression: .raw, format: format)
        XCTAssertEqual(try Renderer.composite(PSDCodec.readPaged(bytes)).rgbaData(depth: .f32), before)
      }
    }
  }

  private func checkRasterVectorChannel(depth: PixelDepth) throws {
    let width = 64, height = 64
    var captured = try Surface(width: 17, height: 13, depth: depth, fill: .white)
    captured.setPixel(x: 2, y: 5, Pixel(0.6381, 0.6381, 0.6381))
    captured.setPixel(x: 15, y: 10, Pixel(0.1917, 0.1917, 0.1917))
    let corners = [PathPoint(10.25, 15.5), .init(23.5, 15.5), .init(26.25, 27.5), .init(10.25, 27.5)]
    var vector = VectorMask(path: VectorPath(components: [
      PathComponent(knots: corners.map { PathKnot($0) }, closed: true),
    ]))
    vector.density = Float(184) / 255
    vector.feather = 2.5
    vector.importedCoverage = ImportedVectorMaskCoverage(samples: captured, x: 10, y: 15,
      outside: 0, canvasWidth: width, canvasHeight: height)
    let pixels = try Surface(width: width, height: height, depth: depth, fill: Pixel(0.29, 0.64, 0.81),
      colorEncoding: depth == .f32 ? .linearRGB : .sRGB)
    var layer = Layer(name: "Vector-only raster", content: .raster(pixels))
    layer.vectorMask = vector
    var document = try CraftDocument(width: width, height: height, depth: depth)
    document.layers = [layer]
    document.activeLayerID = layer.id
    let expected = try Renderer.composite(document)
    var pathOnly = document
    pathOnly.layers[0].vectorMask?.importedCoverage = nil
    XCTAssertNotEqual(expected, try Renderer.composite(pathOnly))

    for format in [PSDFileFormat.psd, .psb] {
      let encoded = try PSDCodec.writeRasterLayers(document, compression: .raw, format: format)
      let reopened = try PSDCodec.readPaged(encoded)
      XCTAssertEqual(reopened.layers[0].vectorMask, vector)
      XCTAssertNil(reopened.layers[0].mask)
      XCTAssertEqual(try Renderer.composite(reopened), expected)
      let archive = try NativeArchive.decode(NativeArchive.encode(reopened))
      XCTAssertEqual(archive.layers[0].vectorMask, vector)
      let plan = try PSDMaskExport.plan(for: archive.layers[0], in: archive)
      XCTAssertEqual(plan.channels.map(\.id), [-2])
      XCTAssertEqual(plan.channels.first?.samples, captured)
      var adjusted = reopened
      adjusted.layers[0].vectorMask?.feather = 0
      XCTAssertEqual(adjusted.layers[0].vectorMask?.importedCoverage?.samples, captured)
      XCTAssertNotEqual(try Renderer.composite(adjusted), expected)
    }
  }

  func testRGB16FolderVectorFeatherAndDensityMatchPhotoshop() throws {
    for label in ["L-Feather", "L-Feather2p25", "L-Feather3p5", "L-Density",
      "L-Live", "Hole-Live50", "Needle-Live17"] {
      let reference = try fixture("Adobe-Feather-Baked-16-\(label)")
      let referenceMask = try XCTUnwrap(reference.layers.first { $0.name == "Owned outer folder" })
      var source = try fixture("Adobe-Feather-Editable-16-\(label)")
      let index = try XCTUnwrap(source.layers.firstIndex { $0.name == referenceMask.name })
      let captured = try XCTUnwrap(source.layers[index].vectorMask)
      // Exercise generation from the native path rather than only reading
      // the unfiltered Photoshop mask channel.
      source.layers[index].vectorMask?.importedCoverage = nil
      let folder = source.layers[index]
      let parameters = try PSDMaskExport.plan(for: folder, in: source).data
      let expectedFlags = (captured.density == 1 ? 0 : 4) | (captured.feather == 0 ? 0 : 8)
      XCTAssertEqual(Int(parameters[18]), expectedFlags, label)
      XCTAssertEqual(parameters.count, expectedFlags == 4 ? 20 : 28, label)
      let settings = try XCTUnwrap(PSDMaskRecord.read(parameters))
      XCTAssertEqual(Int(settings.vectorDensity), Int((captured.density * 255).rounded()), label)
      XCTAssertEqual(settings.vectorFeather, captured.feather, label)
      let restored = try NativeArchive.decode(NativeArchive.encode(source))
      XCTAssertEqual(restored, source)
      var baked = restored
      try VectorRasterizer.rasterizeMasks(in: restored, layerIDs: [folder.id]).apply(to: &baked)
      for format in [PSDFileFormat.psd, .psb] {
        let file = try PSDCodec.writeRasterLayers(baked, compression: .raw, format: format)
        let reopened = try PSDCodec.readPaged(file)
        let mask = try XCTUnwrap(reopened.layers.first { $0.name == folder.name })
        XCTAssertNil(mask.vectorMask)
        XCTAssertEqual(mask.maskProperties, referenceMask.maskProperties, label)
        XCTAssertEqual(try mask.mask?.rgbaData(depth: .u16), try referenceMask.mask?.rgbaData(depth: .u16), label)
      }
    }
  }

  func testRGB32FolderWritesOnlyTheEditedVectorSettings() throws {
    for (label, flags) in [("L-Feather", 8), ("L-Density", 4)] {
      let source = try fixture("Adobe-Feather-Editable-32-\(label)")
      let folder = try XCTUnwrap(source.layers.first { $0.name == "Owned outer folder" })
      let plan = try PSDMaskExport.plan(for: folder, in: source)
      XCTAssertEqual(plan.channels.map(\.id), [-2])
      XCTAssertEqual(plan.data.count, flags == 8 ? 28 : 20)
      XCTAssertEqual(Int(plan.data[18]), flags)
      for format in [PSDFileFormat.psd, .psb] {
        let bytes = try PSDCodec.writeRasterLayers(source, compression: .raw, format: format)
        let reopened = try PSDCodec.readPaged(bytes)
        XCTAssertEqual(reopened.layers.first { $0.name == folder.name }?.vectorMask, folder.vectorMask)
      }
    }
  }

  func testRGB32ShortFolderFeatherMatchesPhotoshop() throws {
    let shapes = ["Pulse", "Needle", "LShort", "FractionalShort", "HoleShort", "NeedleY1Short"]
    let labels = ["0p25", "0p5", "1", "1p25"].flatMap { radius in shapes.map { $0 + radius } }
    try checkRGB32FolderFeather("ShortFeather", cases: labels)
  }

  func testRGB32AdditionalFolderFeatherRadiiMatchPhotoshop() throws {
    let shapes = ["Pulse", "Needle", "L", "Fractional", "Hole", "NeedleY1"]
    let labels = ["0p125", "0p375", "0p75", "1p5", "1p75", "2"].flatMap { radius in
      shapes.map { "\($0)-\(radius)" }
    }
    try checkRGB32FolderFeather("AdditionalFeather", cases: labels)
  }

  func testRGB32ComposedFolderMasksMatchPhotoshop() throws {
    let densities = [17, 33, 50, 67, 84, 99].map { "VectorD\($0)" }
    let paired = [
      "RevealPlain", "RevealVectorD67", "RevealVectorFeather", "RevealBothDensity", "RevealBothLive",
      "HidePlain", "HideVectorD33", "HideVectorFeather", "HideBothDensity", "HideBothLive",
    ]
    try checkRGB32FolderFeather("Composition", cases: densities + paired)
  }

  private func checkRGB32FolderFeather(_ group: String, cases: [String]) throws {
    let directory = URL(filePath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/PSDSelectionMasks")
    for label in cases {
      let editable = try Data(contentsOf: directory.appendingPathComponent("Adobe-\(group)-Editable-32-\(label).psd"))
      let baked = try Data(contentsOf: directory.appendingPathComponent("Adobe-\(group)-Baked-32-\(label).psd"))
      var document = try PSDCodec.readPaged(editable)
      let index = try XCTUnwrap(document.layers.firstIndex { $0.name == "Owned outer folder" })
      document.layers[index].vectorMask?.importedCoverage = nil
      let folderID = document.layers[index].id
      let reopened = try NativeArchive.decode(NativeArchive.encode(document))
      XCTAssertEqual(reopened, document, label)
      var rasterized = reopened
      try VectorRasterizer.rasterizeMasks(in: reopened, layerIDs: [folderID]).apply(to: &rasterized)
      let adobeBaked = try PSDCodec.readPaged(baked)
      let storage = try XCTUnwrap(adobeBaked.layers.first { $0.name == "Owned outer folder" })
      XCTAssertEqual(rasterized.layers[index].maskProperties, storage.maskProperties, label)
      XCTAssertEqual(try rasterized.layers[index].mask?.rgbaData(depth: .f32),
        try storage.mask?.rgbaData(depth: .f32), label)
      for (state, adobe) in [(reopened, editable), (rasterized, baked)] {
        let channels = Int(adobe[13])
        let expected = try PSDChannelCodec.decode(Data(adobe.dropFirst(mergedImageStart(adobe, format: .psd))),
          width: state.width, height: state.height, depth: 32, channels: channels, format: .psd)
        for format in [PSDFileFormat.psd, .psb] {
          let output = try PSDCodec.writeRasterLayers(state, compression: .raw, format: format)
          XCTAssertEqual(Int(output[13]), channels, label)
          let reference = try PSDCodec.readPaged(adobe)
          let actualFile = try PSDCodec.readPaged(output)
          let expectedFolder = try XCTUnwrap(reference.layers.first { $0.name == "Owned outer folder" })
          let actualFolder = try XCTUnwrap(actualFile.layers.first { $0.name == expectedFolder.name })
          XCTAssertEqual(actualFolder.vectorMask?.importedCoverage, expectedFolder.vectorMask?.importedCoverage, label)
          let actual = try PSDChannelCodec.decode(Data(output.dropFirst(mergedImageStart(output, format: format))),
            width: state.width, height: state.height, depth: 32, channels: channels, format: format)
          XCTAssertTrue(expected == actual, "\(label), \(format), vector: \(state.layers[index].vectorMask != nil)")
        }
      }
    }
  }

  func testRGB16PassThroughGroupCompositesMatchPhotoshop() throws {
    let cases = [
      ("GroupBlend", ["ChildOpacity", "TranslucentBackdrop", "Nested", "Inverted", "FullOpacity", "ZeroOpacity"]),
      ("Depth", ["Fractional", "Inverted", "Orthogonal"]),
    ]
    let directory = URL(filePath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/PSDSelectionMasks")
    for (family, labels) in cases {
      for label in labels {
        let original = try Data(contentsOf: directory.appendingPathComponent("Adobe-\(family)-Editable-16-\(label).psd"))
        let baked = try Data(contentsOf: directory.appendingPathComponent("Adobe-\(family)-Baked-16-\(label).psd"))
        var editable = try PSDCodec.readPaged(original)
        let index = try XCTUnwrap(editable.layers.firstIndex { $0.name == "Owned outer folder" })
        editable.layers[index].vectorMask?.importedCoverage = nil
        let folder = editable.layers[index]
        let reopened = try NativeArchive.decode(NativeArchive.encode(editable))
        XCTAssertEqual(reopened, editable)
        var rasterized = reopened
        try VectorRasterizer.rasterizeMasks(in: reopened, layerIDs: [folder.id]).apply(to: &rasterized)
        for (document, adobe) in [(reopened, original), (rasterized, baked)] {
          let channels = Int(adobe[13])
          let expected = try PSDChannelCodec.decode(Data(adobe.dropFirst(mergedImageStart(adobe, format: .psd))),
            width: document.width, height: document.height, depth: 16, channels: channels, format: .psd)
          for format in [PSDFileFormat.psd, .psb] {
            let bytes = try PSDCodec.writeRasterLayers(document, compression: .raw, format: format)
            XCTAssertEqual(Int(bytes[13]), channels, label)
            let actual = try PSDChannelCodec.decode(Data(bytes.dropFirst(mergedImageStart(bytes, format: format))),
              width: document.width, height: document.height, depth: 16, channels: channels, format: format)
            XCTAssertTrue(actual == expected, "\(family) \(label), \(format), vector: \(document.layers[index].vectorMask != nil)")
          }
        }
      }
    }
  }

  private func checkFolderMaskExports(_ family: String, _ cases: [String], regenerate: Bool = false) throws {
    let fixtures = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    for label in cases {
      let editable = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-\(family)Folder-\(label).psd"))
      let rasterized = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-\(family)Folder-Baked-\(label).psd"))
      var source = try PSDCodec.readPaged(editable)
      if regenerate, let index = source.layers.firstIndex(where: { $0.isGroup && $0.vectorMask != nil }) {
        source.layers[index].vectorMask?.importedCoverage = nil
      }
      let restored = try NativeArchive.decode(NativeArchive.encode(source))
      XCTAssertEqual(restored, source)
      let folder = try XCTUnwrap(restored.layers.first(where: { $0.isGroup && $0.vectorMask != nil }))
      var after = restored
      try VectorRasterizer.rasterizeMasks(in: restored, layerIDs: [folder.id]).apply(to: &after)

      for (document, adobe) in [(restored, editable), (after, rasterized)] {
        let channels = Int(adobe[13])
        let expected = try mergedRGB8(adobe, format: .psd, width: source.width, height: source.height, channels: channels)
        let adobeDocument = try PSDCodec.readPaged(adobe)
        let adobeFolder = try XCTUnwrap(adobeDocument.layers.first { $0.name == folder.name })
        for format in [PSDFileFormat.psd, .psb] {
          let data = try PSDCodec.writeRasterLayers(document, compression: .raw, format: format)
          XCTAssertEqual(Int(data[13]), channels)
          XCTAssertTrue(try mergedRGB8(data, format: format, width: source.width, height: source.height,
            channels: channels) == expected, "\(label) \(format)")
          let opened = try PSDCodec.readPaged(data)
          let result = try XCTUnwrap(opened.layers.first { $0.name == folder.name })
          XCTAssertEqual(result.group, adobeFolder.group)
          XCTAssertEqual(result.hasEmptyPSDUserMask, adobeFolder.hasEmptyPSDUserMask, label)
          XCTAssertEqual(result.maskProperties, adobeFolder.maskProperties, label)
          XCTAssertEqual(result.vectorMask?.path, adobeFolder.vectorMask?.path, label)
          XCTAssertEqual(result.vectorMask?.density, adobeFolder.vectorMask?.density, label)
          XCTAssertEqual(result.vectorMask?.feather, adobeFolder.vectorMask?.feather, label)
          let actual = try result.mask?.rgbaData(depth: .u8)
          let reference = try adobeFolder.mask?.rgbaData(depth: .u8)
          XCTAssertTrue(actual == reference, label)
        }
      }
    }
  }

  private func checkPassThroughFolderMasks(_ cases: [String],
    settings: [String: (density: Int, feather: Double)] = [:]
  ) throws {
    let fixtures = URL(filePath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/PSDSelectionMasks")
    for label in cases {
      let editable = try Data(contentsOf: fixtures.appendingPathComponent("Adobe-Group-PixelMask-\(label).psd"))
      let rasterized = try Data(contentsOf: fixtures.appendingPathComponent(
        "Adobe-Group-PixelMask-Rasterized-All-\(label).psd"))
      let source = try PSDCodec.readPaged(editable)
      let plan = try XCTUnwrap(Renderer.passThroughRGB8RasterStack(source))
      XCTAssertTrue(plan.hasGroupOpacity)
      let foldersWithMasks = source.layers.filter { $0.isGroup && $0.mask != nil }
      XCTAssertEqual(foldersWithMasks.count, label == "Nested57" ? 2 : 1)
      if let expected = settings[label] {
        let folder = try XCTUnwrap(foldersWithMasks.first { $0.name == "Owned outer folder" })
        XCTAssertEqual(folder.effectiveMaskProperties.density, Float(expected.density) / 255, accuracy: 0.00001)
        XCTAssertEqual(folder.effectiveMaskProperties.feather, expected.feather)
      } else if label.hasPrefix("Density") || label.hasPrefix("LiveFeather") {
        let folder = try XCTUnwrap(foldersWithMasks.first { $0.name == "Owned outer folder" })
        let properties = folder.effectiveMaskProperties
        let density: Float = label == "Density33" ? 84.0 / 255 : label.hasPrefix("Density67") ? 171.0 / 255 : 1
        XCTAssertEqual(properties.density, density, accuracy: 0.00001)
        XCTAssertEqual(properties.feather, label.contains("Feather2p5") ? 2.5 : 0)
      }
      let restored = try NativeArchive.decode(NativeArchive.encode(source))
      XCTAssertEqual(restored, source)
      let targets = restored.layers.filter { $0.vectorMask?.importedCoverage?.extent != nil }
      XCTAssertEqual(targets.count, 3)
      var after = restored
      try VectorRasterizer.rasterizeMasks(in: after, layerIDs: Set(targets.map(\.id))).apply(to: &after)
      XCTAssertEqual(after.layers.filter(\.isGroup), restored.layers.filter(\.isGroup))
      for (document, adobe) in [(restored, editable), (after, rasterized)] {
        let reference = try mergedRGB8(adobe, format: .psd, width: source.width, height: source.height, channels: 4)
        for format in [PSDFileFormat.psd, .psb] {
          let output = try PSDCodec.writeRasterLayers(document, compression: .raw, format: format,
            compositeCompression: format == .psb ? .zipPrediction : .raw)
          XCTAssertEqual(Int(output[13]), 4)
          XCTAssertTrue(try mergedRGB8(output, format: format, width: source.width, height: source.height,
            channels: 4) == reference, "\(label) \(format) merged RGBA")
        }
      }
    }
  }
}
