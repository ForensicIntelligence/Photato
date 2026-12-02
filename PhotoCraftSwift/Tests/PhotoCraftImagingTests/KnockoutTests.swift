import CryptoKit
import Foundation
import PhotoCraftCore
@testable import PhotoCraftImaging
import XCTest

final class KnockoutTests: XCTestCase {
  private struct Reference: Decodable {
    let file: String
    let mode: String
    let depth: Int
    let background: Bool
    let scope: String
    let holdout: Bool
    let sha256: String
    let blendMode: String?
    let layer: String?
  }

  private func fixture(_ name: String, folder: String = "OwnedKnockout1011") throws -> URL {
    try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures/\(folder)"))
  }

  private func merged(_ data: Data, format: PSDFileFormat = .psd) throws -> (channels: Int, bytes: [UInt8]) {
    var reader = PSDReader(data: data)
    _ = try reader.bytes(12)
    let channels = try reader.u16(), height = try reader.u32(), width = try reader.u32()
    let depth = try reader.u16()
    _ = try reader.u16()
    _ = try reader.section()
    _ = try reader.section()
    _ = try reader.section(lengthBytes: format.sectionLengthBytes)
    let bytes = try PSDChannelCodec.decode(reader.bytes(reader.remaining), width: width, height: height,
      depth: depth, channels: channels)
    return (channels, bytes)
  }

  private func renderedPlanes(_ surface: Surface, depth: Int, channels: Int, matte: Bool) -> [UInt8] {
    var planes = [[UInt8]](repeating: [], count: channels)
    for y in 0..<surface.height {
      for x in 0..<surface.width {
        let sample = depth == 32 ? surface.linearPixel(x: x, y: y) : surface.pixel(x: x, y: y)
        if depth == 32 {
          let p = PSDMergedSample.encodeLinear(sample, transparency: matte)
          for (index, value) in [p.r, p.g, p.b, p.a].prefix(channels).enumerated() {
            var word = value.bitPattern.bigEndian
            withUnsafeBytes(of: &word) { planes[index].append(contentsOf: $0) }
          }
        } else if depth == 16 {
          let rgb = NormalLayerComposite.whiteMattedRGB16(sample)
          let alpha = UInt16((NormalLayerComposite.working(sample.a, depth: .u16) * 65_535 + 16_384) / 32_768)
          for (index, value) in [rgb.x, rgb.y, rgb.z, alpha].prefix(channels).enumerated() {
            planes[index].append(UInt8(value >> 8))
            planes[index].append(UInt8(truncatingIfNeeded: value))
          }
        } else {
          let p = PSDMergedSample.encode(sample, depth: 8).quantized(.u8)
          for (index, value) in [p.r, p.g, p.b, p.a].prefix(channels).enumerated() {
            planes[index].append(UInt8((value * 255).rounded()))
          }
        }
      }
    }
    return planes.flatMap { $0 }
  }

  func testPhotoshopSavedKnockoutPlanesAndRegionalOutput() throws {
    try verifySavedReferences(in: "OwnedKnockout1011", count: 51)
  }

  func testPhotoshopKnockoutBlendModesAcrossBoundaries() throws {
    try verifySavedReferences(in: "OwnedKnockoutBlendModes1012", count: 104)
  }

  func testPhotoshopKnockoutPaletteAndFillEndpoints() throws {
    try verifySavedReferences(in: "OwnedKnockoutPalette1013", count: 168)
  }

  func testPhotoshopKnockoutWholeColorOrderingAndTies() throws {
    try verifySavedReferences(in: "OwnedKnockoutColorOrder1014", count: 69)
  }

  private func verifySavedReferences(in folder: String, count: Int) throws {
    let references = try JSONDecoder().decode([Reference].self, from: Data(contentsOf: fixture("references.json", folder: folder)))
    XCTAssertEqual(references.count, count)
    for item in references {
      let input = try Data(contentsOf: fixture(item.file, folder: folder))
      XCTAssertEqual(SHA256.hash(data: input).map { String(format: "%02x", $0) }.joined(), item.sha256)
      let document: CraftDocument
      do { document = try PSDCodec.read(input) }
      catch { XCTFail("\(item.file) import: \(error)"); continue }
      let layerName = item.layer ?? "Top"
      let source = try XCTUnwrap(document.layers.first { $0.name == layerName })
      if let mode = item.blendMode { XCTAssertEqual(source.blendMode.rawValue, mode, item.file) }
      XCTAssertEqual(source.style?.knockout?.rawValue ?? "none", item.mode, item.file)
      XCTAssertEqual(document.layers.contains(where: \.isBackground), item.background, item.file)
      let expected = try merged(input)
      let full = try Renderer.composite(document)
      let samples = renderedPlanes(full, depth: item.depth, channels: expected.channels,
        matte: expected.channels == 4 || !item.background)
      XCTAssertEqual(samples.count, expected.bytes.count, item.file)
      XCTAssertEqual(zip(samples, expected.bytes).count(where: { $0 != $1 }), 0, item.file)
      let region = IntRect(x: 13, y: 15, width: 17, height: 23)
      let viewport = try Renderer.composite(document, region: region)
      for y in region.y..<(region.y + region.height) {
        for x in region.x..<(region.x + region.width) {
          XCTAssertTrue(viewport.linearPixel(x: x, y: y).hasSameBits(as: full.linearPixel(x: x, y: y)), item.file)
        }
      }
      if item.holdout {
        for format in PSDFileFormat.allCases {
          let saved = try PSDCodec.writeRasterLayers(document, format: format)
          let reopened = try PSDCodec.read(saved)
          let savedLayer = reopened.layers.first { $0.name == layerName }
          XCTAssertEqual(savedLayer?.style?.knockout, source.style?.knockout)
          XCTAssertEqual(savedLayer?.blendMode, source.blendMode)
          let actual = try merged(saved, format: format)
          let compared = min(expected.channels, actual.channels) * document.width * document.height * (item.depth / 8)
          XCTAssertEqual(zip(actual.bytes.prefix(compared), expected.bytes.prefix(compared)).count(where: { $0 != $1 }), 0,
            "\(item.file) \(format) merged")
        }
      }
    }
  }

  func testNativeArchiveAndStyleClearingPreserveEditableKnockout() throws {
    let source = try Data(contentsOf: fixture("Adobe-pass-bg1-ko2-op137-fill96-d32.psd"))
    var document = try PSDCodec.read(source)
    let layer = try XCTUnwrap(document.layers.first { $0.name == "Top" })
    let style = try XCTUnwrap(layer.style)
    XCTAssertEqual(style.knockout, .deep)
    XCTAssertEqual(document.minimumArchiveVersion, LayerKnockout.archiveVersion)
    let archive = try NativeArchive.encode(document)
    let reopened = try NativeArchive.decode(archive)
    XCTAssertEqual(reopened.layers.first { $0.id == layer.id }?.style, style)
    let disabled = try LayerStyle.decodeJSON(Data(#"{"knockout":"none"}"#.utf8))
    try LayerStyleEdit(layerIDs: [layer.id], style: disabled).apply(to: &document)
    XCTAssertNil(document.layers.first { $0.id == layer.id }?.sourceTags?["knko"])
    XCTAssertLessThan(document.minimumArchiveVersion, LayerKnockout.archiveVersion)
    XCTAssertThrowsError(try LayerStyle.decodeJSON(Data(#"{"knockout":"unknown"}"#.utf8)))
  }
}
