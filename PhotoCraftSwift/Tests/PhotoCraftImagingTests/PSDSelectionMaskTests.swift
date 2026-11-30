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
