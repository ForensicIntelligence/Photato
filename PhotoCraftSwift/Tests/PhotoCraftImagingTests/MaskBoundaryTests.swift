import CryptoKit
import Foundation
import PhotoCraftCore
import XCTest
@testable import PhotoCraftImaging

final class MaskBoundaryTests: XCTestCase {
  private struct Reference: Decodable {
    let file: String
    let label: String
    let depth: Int
    let layer: String
    let width: Int
    let height: Int
    let originX: Int
    let originY: Int
    let liveSHA256: String
    let rgbaSHA256: String
  }

  func testAlignedApplyMaskMatchesPhotoshopStoredAlphaAndVisibleColor() throws {
    let folder = "Fixtures/OwnedPixelMaskApply"
    let manifest = try XCTUnwrap(Bundle.module.url(forResource: "references", withExtension: "json",
      subdirectory: folder))
    let root = manifest.deletingLastPathComponent()
    let references = try JSONDecoder().decode([Reference].self, from: Data(contentsOf: manifest))
    XCTAssertEqual(references.count, 15)

    func verifyHash(_ bytes: Data, _ expected: String, file: String) {
      let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
      XCTAssertEqual(hash, expected, file)
    }

    for reference in references {
      let file = reference.file
      let input = try Data(contentsOf: root.appendingPathComponent("Live-" + file))
      let rgba = try Data(contentsOf: root.appendingPathComponent(file + ".rgba"))
      verifyHash(input, reference.liveSHA256, file: file)
      verifyHash(rgba, reference.rgbaSHA256, file: file)
      var document = try PSDCodec.read(input)
      let index = try XCTUnwrap(document.layers.firstIndex(where: { $0.name == reference.layer }), file)
      let layer = document.layers[index]
      XCTAssertNotNil(layer.mask, file)
      let before = try Renderer.composite(document)
      try Command.applyMask(layer.id).apply(to: &document)
      let baked = document.layers[index]
      XCTAssertNil(baked.mask, file)
      XCTAssertEqual(baked.opacity, layer.opacity, file)
      guard case .raster(let raster) = baked.content else { return XCTFail(file) }
      XCTAssertEqual(baked.x, reference.originX, file)
      XCTAssertEqual(baked.y, reference.originY, file)
      XCTAssertEqual(raster.width, reference.width, file)
      XCTAssertEqual(raster.height, reference.height, file)
      let encoding: SurfaceColorEncoding = reference.depth == 32 ? .linearRGB : .sRGB
      let applied = try raster.rgbaData(depth: document.depth, colorEncoding: encoding)
      let width = reference.depth / 8
      let pixelWidth = 4 * width
      guard applied.count == rgba.count else { return XCTFail(file) }
      let differences = stride(from: 0, to: rgba.count, by: pixelWidth).filter { start in
        let end = start + pixelWidth
        let alpha = (end - width)..<end
        let compared = rgba[alpha].contains(where: { $0 != 0 }) ? start..<end : alpha
        return applied[compared] != rgba[compared]
      }
      XCTAssertEqual(differences.count, 0, file)
      let after = try Renderer.composite(document)
      XCTAssertEqual(try before.rgbaData(depth: document.depth, colorEncoding: encoding),
        try after.rgbaData(depth: document.depth, colorEncoding: encoding), file)
      let expected = try Data(contentsOf: root.appendingPathComponent(file + ".live"))
      if reference.depth != 32 || reference.label == "legacy-offcanvas" {
        let composite = try after.rgbaData(depth: document.depth, colorEncoding: encoding)
        let rgb = stride(from: 0, to: composite.count, by: pixelWidth)
          .reduce(into: Data()) { $0.append(composite[$1..<($1 + 3 * width)]) }
        XCTAssertEqual(rgb, expected, file)
      }
      let planeSize = document.width * document.height * width
      for format in PSDFileFormat.allCases {
        let saved = try PSDCodec.writeRasterLayers(document, compression: .raw, format: format)
        var reader = PSDReader(data: saved, offset: 26)
        _ = try reader.section()
        _ = try reader.section()
        let layerBytes = try reader.length(format == .psd ? 4 : 8)
        _ = try reader.view(layerBytes)
        let start = reader.offset + 2
        let rgbPlanes = saved[start..<(start + 3 * planeSize)]
        // Stored rows are planar and big-endian. The independent reference
        // supplies interleaved little-endian RGB samples.
        var fileRGB = Data(capacity: expected.count)
        for offset in stride(from: 0, to: planeSize, by: width) {
          for channel in 0..<3 {
            let word = start + channel * planeSize + offset
            fileRGB.append(contentsOf: rgbPlanes[word..<(word + width)].reversed())
          }
        }
        XCTAssertEqual(fileRGB, expected, "\(file) \(format)")
      }
    }
  }
  private struct LayerBoundsReference: Decodable {
    let file: String
    let width: Int
    let height: Int
    let x: Int
    let y: Int
    let depth: Int
    let sourceSHA: String
    let rgbaSHA: String
  }

  func testApplyLayerMaskMatchesPhotoshopBoundsIncludingEmptyLayersAndUnlinkedEdges() throws {
    let manifest = try XCTUnwrap(Bundle.module.url(forResource: "references", withExtension: "json",
      subdirectory: "Fixtures/OwnedApplyMaskBounds"))
    let root = manifest.deletingLastPathComponent()
    let references = try JSONDecoder().decode([LayerBoundsReference].self, from: Data(contentsOf: manifest))
    XCTAssertEqual(references.count, 42)
    for reference in references {
      let file = reference.file
      let bytes = try Data(contentsOf: root.appendingPathComponent("Live-" + file))
      let expected = try Data(contentsOf: root.appendingPathComponent(file + ".rgba"))
      XCTAssertEqual(SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined(),
        reference.sourceSHA, file)
      XCTAssertEqual(SHA256.hash(data: expected).map { String(format: "%02x", $0) }.joined(),
        reference.rgbaSHA, file)
      let source = try PSDCodec.read(bytes)
      let target = try XCTUnwrap(source.layers.last)
      XCTAssertNotNil(target.mask, file)

      func verify(_ document: CraftDocument) throws {
        XCTAssertEqual(document.layers.count, 2, file)
        let layer = try XCTUnwrap(document.layers.last)
        XCTAssertEqual(layer.name, target.name, file)
        XCTAssertNil(layer.mask, file)
        XCTAssertEqual(layer.x, reference.x, file)
        XCTAssertEqual(layer.y, reference.y, file)
        guard case .raster(let pixels) = layer.content else { return XCTFail(file) }
        let empty = reference.width == 0
        XCTAssertEqual(layer.usesEmptyRasterRecord, empty, file)
        XCTAssertEqual(pixels.width, empty ? document.width : reference.width, file)
        XCTAssertEqual(pixels.height, empty ? document.height : reference.height, file)
        if empty {
          XCTAssertEqual(pixels.linearPixel(x: 0, y: 0), .clear, file)
          return
        }
        let encoding: SurfaceColorEncoding = reference.depth == 32 ? .linearRGB : .sRGB
        let actual = try pixels.rgbaData(depth: document.depth, colorEncoding: encoding)
        guard actual.count == expected.count else { return XCTFail(file) }
        let word = reference.depth / 8
        for start in stride(from: 0, to: expected.count, by: 4 * word) {
          let end = start + 4 * word
          let alpha = (end - word)..<end
          let compared = expected[alpha].contains(where: { $0 != 0 }) ? start..<end : alpha
          XCTAssertEqual(actual[compared], expected[compared], file)
        }
      }

      var session = EditorSession(document: source)
      try session.execute(.applyMask(target.id))
      let applied = session.document
      try verify(applied)
      XCTAssertEqual(try NativeArchive.decode(NativeArchive.encodeChunked(applied)), applied, file)
      for format in PSDFileFormat.allCases {
        try verify(PSDCodec.read(PSDCodec.writeRasterLayers(applied, format: format)))
      }
      if reference.width == 0 {
        var brush = Brush()
        brush.size = 1
        brush.hardness = 1
        var repainted = applied
        try Command.stroke(target.id, [.init(x: 9.5, y: 7.5)], brush).apply(to: &repainted)
        let painted = try XCTUnwrap(repainted.layers.last)
        XCTAssertFalse(painted.usesEmptyRasterRecord, file)
        guard case .raster(let pixels) = painted.content else { return XCTFail(file) }
        XCTAssertGreaterThan(pixels.linearPixel(x: 9, y: 7).a, 0, file)
      }
      try session.undo()
      XCTAssertEqual(session.document, source, file)
    }
  }

  func fixture(_ name: String) throws -> CraftDocument {
    let url = try XCTUnwrap(Bundle.module.url(forResource: name + "-photoshop", withExtension: "psd", subdirectory: "Fixtures/MaskBoundary"))
    return try PSDCodec.read(url)
  }
  func testIndependentPhotoshopOffCanvasBoundaryAndConstantControls() throws {
    let offcanvas = try fixture("offcanvas")
    let before = try NativeArchive.encode(offcanvas)
    let image = try Renderer.composite(offcanvas)
    // This checks the independently observed boundary behavior. The separate
    // Gaussian-kernel discrepancy remains open; it is not byte-equivalence proof.
    XCTAssertEqual(image.pixel(x: 0, y: 0).r, Float(120) / 255, accuracy: 6.0 / 255)
    XCTAssertEqual(try NativeArchive.encode(offcanvas), before)
    for (name, expected) in [("canvas", Float(1)), ("canvas-gray", Float(64) / 255)] {
      let control = try Renderer.composite(fixture(name))
      for y in 0..<12 { for x in 0..<12 {
        XCTAssertEqual(control.pixel(x: x, y: y).r, expected, accuracy: 0.000001)
      }}
    }
    let cropped = try Renderer.composite(fixture("cropped"))
    XCTAssertEqual(cropped.pixel(x: 0, y: 0).r, 1, accuracy: 0.000001)
  }
  func testApplyingAndSavingOffCanvasMaskPreservesNativeCompositeAtEveryDepth() throws {
    for depth in PixelDepth.allCases {
      var document = try fixture("offcanvas")
      document.depth = depth
      document.workingICC = try ColorManagement.importedProfile(document.workingICC, depth: depth)
      for index in document.layers.indices {
        if case .raster(let pixels) = document.layers[index].content {
          var converted = try Surface(width: pixels.width, height: pixels.height, depth: depth,
            colorEncoding: depth == .f32 ? .linearRGB : .sRGB)
          for y in 0..<pixels.height { for x in 0..<pixels.width {
            converted.setPixel(x: x, y: y, pixels.pixel(x: x, y: y))
          }}
          document.layers[index].content = .raster(converted)
        }
      }
      let original = document
      let before = try Renderer.composite(document)
      try Command.applyMask(document.layers.last!.id).apply(to: &document)
      let after = try Renderer.composite(document)
      let tolerance: Float = depth == .u8 ? 1 / 255 : depth == .u16 ? 1 / 65535 : 0.000001
      for y in 0..<12 { for x in 0..<12 {
        XCTAssertEqual(before.pixel(x: x, y: y).r, after.pixel(x: x, y: y).r, accuracy: tolerance)
      }}
      let reopened = try PSDCodec.read(PSDCodec.writeRasterLayers(original))
      XCTAssertEqual(try Renderer.composite(reopened), before)
    }
  }
}
