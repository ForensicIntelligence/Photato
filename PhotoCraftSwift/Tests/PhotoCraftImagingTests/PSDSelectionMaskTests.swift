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
    XCTAssertEqual(reopened.minimumArchiveVersion, 122)
    XCTAssertNil(reopened.layers.last?.vectorMask?.importedCoverage?.mergedSelection)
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

  private func mergedRGB8(_ bytes: Data, format: PSDFileFormat, width: Int, height: Int) throws -> [UInt8] {
    let start = try mergedImageStart(bytes, format: format)
    return try PSDChannelCodec.decode(Data(bytes.dropFirst(start)), width: width, height: height,
      depth: 8, channels: 4, format: format)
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
