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
