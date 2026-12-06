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

  private struct CombinedReference: Decodable {
    let file: String
    let sha256: String
    let depth: Int
    let knockout: Int
    let ranges: String
    let fill: Int
    let opaque: Bool
    let samples: String?
    let samplesSHA256: String?
  }

  func testPhotoshopNormalKnockoutWithBlendIfAtBothIntegerDepths() throws {
    try verifyCombinedReferences(in: "OwnedKnockoutBlendIf", count: 48)
  }

  func testPhotoshopNormalKnockoutWithBlendIfInRGB32() throws {
    try verifyCombinedReferences(in: "OwnedKnockoutBlendIfRGB32", count: 24)
  }

  private func verifyCombinedReferences(in folder: String, count: Int) throws {
    let manifest = try Data(contentsOf: fixture("references.json", folder: folder))
    let references = try JSONDecoder().decode([CombinedReference].self, from: manifest)
    XCTAssertEqual(references.count, count)
    for item in references {
      let input = try Data(contentsOf: fixture(item.file, folder: folder))
      XCTAssertEqual(SHA256.hash(data: input).map { String(format: "%02x", $0) }.joined(), item.sha256)
      let document = try PSDCodec.read(input)
      let source = try XCTUnwrap(document.layers.first { $0.name == "Paint" })
      XCTAssertEqual(source.style?.knockout, item.knockout == 1 ? .shallow : .deep)
      let band = source.style?.blendIf?[.red] ?? .full
      XCTAssertEqual(band.thisLayer != .full, item.ranges == "this" || item.ranges == "both")
      XCTAssertEqual(band.underlyingLayer != .full, item.ranges == "underlying" || item.ranges == "both")
      let full = try Renderer.composite(document)
      let encoding: SurfaceColorEncoding = item.depth == 32 ? .linearRGB : .sRGB
      let measured: Data
      let expected: Data
      if item.opaque {
        let reference = try merged(input)
        XCTAssertEqual(reference.channels, 3, item.file)
        measured = Data(renderedPlanes(full, depth: item.depth, channels: 3, matte: false))
        expected = Data(reference.bytes)
      } else {
        let sampleFile = try XCTUnwrap(item.samples)
        expected = try Data(contentsOf: fixture(sampleFile, folder: folder))
        XCTAssertEqual(SHA256.hash(data: expected).map { String(format: "%02x", $0) }.joined(),
          try XCTUnwrap(item.samplesSHA256))
        measured = try full.rgbaData(depth: document.depth, colorEncoding: encoding)
      }
      XCTAssertEqual(measured.count, expected.count, item.file)
      XCTAssertEqual(zip(measured, expected).count(where: { $0 != $1 }), 0, item.file)

      let region = IntRect(x: 7, y: 14, width: 33, height: 21)
      let partial = try Renderer.composite(document, region: region)
      XCTAssertEqual(try partial.cropped(to: region).rgbaData(depth: document.depth, colorEncoding: encoding),
        try full.cropped(to: region).rgbaData(depth: document.depth, colorEncoding: encoding), item.file)
      if item.ranges == "both", item.fill == 123, item.knockout == 1 {
        let native = try NativeArchive.decode(NativeArchive.encodeChunked(document))
        XCTAssertEqual(native.layers.first { $0.id == source.id }?.style, source.style, item.file)
        for format in PSDFileFormat.allCases {
          let file = try PSDCodec.writeRasterLayers(document, format: format)
          let restored = try PSDCodec.read(file)
          let style = try XCTUnwrap(restored.layers.first { $0.name == source.name }?.style)
          XCTAssertEqual(style.knockout, source.style?.knockout)
          XCTAssertEqual(style.blendIf, source.style?.blendIf)
          XCTAssertEqual(try Renderer.composite(restored).rgbaData(depth: document.depth, colorEncoding: encoding),
            try full.rgbaData(depth: document.depth, colorEncoding: encoding), "\(item.file) \(format)")
        }
      }
    }
  }

  private struct ClippingReference: Decodable {
    let name: String
    let depth: Int
    let visible: Int
    let channel: BlendIfChannel
    let knockout: LayerKnockout
    let clipIsTarget: Bool
    let passThrough: Bool
    let background: Bool?
    let fill: Int?
    let opacity: Int?
    let maskVariant: String?
    let layeredSHA256: String
    let stampedRGBA_SHA256: String
  }

  func testPhotoshopKnockoutAndBlendIfOnClippingBaseAndClip() throws {
    try verifyClippingReferences(in: "OwnedKnockoutBlendIfClipping", count: 36)
  }

  func testPhotoshopKnockoutAndBlendIfAcrossGroupAndBackgroundBoundaries() throws {
    try verifyClippingReferences(in: "OwnedKnockoutBlendIfBoundaries", count: 48)
  }

  func testPhotoshopMaskedKnockoutAndBlendIfOnClippingBaseAndClip() throws {
    try verifyClippingReferences(in: "OwnedKnockoutBlendIfMasks", count: 36)
  }

  private func verifyClippingReferences(in folder: String, count: Int) throws {
    let manifest = try Data(contentsOf: fixture("references.json", folder: folder))
    let references = try JSONDecoder().decode([ClippingReference].self, from: manifest)
    XCTAssertEqual(references.count, count)
    let band = BlendIfBand(thisLayer: .init(blackStart: 19, blackEnd: 84, whiteStart: 149, whiteEnd: 213),
      underlyingLayer: .init(blackStart: 34, blackEnd: 103, whiteStart: 170, whiteEnd: 233))
    let region = IntRect(x: 15, y: 13, width: 39, height: 28)
    for item in references {
      let input = try Data(contentsOf: fixture(item.name, folder: folder))
      XCTAssertEqual(SHA256.hash(data: input).map { String(format: "%02x", $0) }.joined(), item.layeredSHA256)
      let document = try PSDCodec.read(input)
      let scope = try XCTUnwrap(document.layers.first { $0.name == "Scope" })
      let members = document.children(of: scope.id)
      XCTAssertEqual(members.map(\.name), ["Clipping base", "Clipped raster"])
      XCTAssertEqual(scope.group?.passThrough, item.passThrough)
      XCTAssertEqual(document.layers.contains(where: \.isBackground), item.background ?? false)
      let base = try XCTUnwrap(members.first), clip = try XCTUnwrap(members.last)
      XCTAssertTrue(base.clipsBlendAsGroup)
      XCTAssertTrue(clip.isClipped)
      let target = item.clipIsTarget ? clip : base
      XCTAssertEqual(target.style?.knockout, item.knockout)
      XCTAssertEqual(target.style?.blendIf?[item.channel], band)
      XCTAssertEqual(target.opacity, Float(item.opacity ?? 181) / 255)
      XCTAssertEqual(target.style?.fillOpacity, Float(item.fill ?? 123) / 255)
      if let mask = item.maskVariant {
        XCTAssertNotNil(target.mask, item.name)
        let properties = target.effectiveMaskProperties
        XCTAssertTrue(properties.enabled, item.name)
        XCTAssertEqual(properties.density, mask == "density" ? Float(171) / 255 : 1, item.name)
        XCTAssertEqual(properties.feather, mask == "feather" ? 2.5 : 0, item.name)
        if mask == "offset" {
          // Photoshop's saved record pads the original (3, -2) mask on
          // the left and bottom. Its pixels retain the authored offset.
          let savedMask = try XCTUnwrap(target.mask)
          XCTAssertEqual(target.maskCoordinateTransform, .translation(0, -2), item.name)
          XCTAssertEqual(savedMask.width, 67, item.name)
          XCTAssertEqual(savedMask.height, 66, item.name)
        } else {
          XCTAssertEqual(target.maskCoordinateTransform, .identity, item.name)
        }
      }
      let expected = try Data(contentsOf: fixture(item.name + ".rgba", folder: folder))
      XCTAssertEqual(SHA256.hash(data: expected).map { String(format: "%02x", $0) }.joined(), item.stampedRGBA_SHA256)
      let encoding: SurfaceColorEncoding = item.depth == 32 ? .linearRGB : .sRGB
      let full = try Renderer.composite(document)
      let actual = try full.rgbaData(depth: document.depth, colorEncoding: encoding)
      XCTAssertEqual(expected.count, document.width * document.height * 4 * (item.depth / 8))
      assertClippingSamples(actual, expected, depth: item.depth, visibleCount: item.visible, name: item.name)
      let crop = try Renderer.composite(document, region: region).cropped(to: region)
      XCTAssertEqual(try crop.rgbaData(depth: document.depth, colorEncoding: encoding),
        try full.cropped(to: region).rgbaData(depth: document.depth, colorEncoding: encoding), item.name)
      if item.channel == .blue, item.knockout == .deep {
        let reopened = try NativeArchive.decode(NativeArchive.encodeChunked(document))
        XCTAssertEqual(reopened, document)
        for format in PSDFileFormat.allCases {
          let data = try PSDCodec.writeRasterLayers(document, format: format)
          let restored = try PSDCodec.read(data)
          XCTAssertEqual(restored.layers.first { $0.name == target.name }?.style, target.style)
          XCTAssertEqual(try Renderer.composite(restored).rgbaData(depth: document.depth, colorEncoding: encoding),
            actual, "\(item.name) \(format)")
        }
      }
    }
  }

  func testHiddenKnockoutClipPreservesNormalRGB32GroupOutput() throws {
    struct VisibilityReference: Decodable {
      let name: String
      let visible: Int
      let channel: BlendIfChannel
    }
    let folder = "OwnedKnockoutBlendIfClipping"
    let manifest = try Data(contentsOf: fixture("visibility.json", folder: folder))
    let items = try JSONDecoder().decode([VisibilityReference].self, from: manifest)
    XCTAssertEqual(items.count, 2)
    for item in items {
      let document = try PSDCodec.read(Data(contentsOf: fixture(item.name, folder: folder)))
      let clip = try XCTUnwrap(document.layers.first { $0.name == "Clipped raster" })
      XCTAssertFalse(clip.visible)
      XCTAssertTrue(clip.isClipped)
      XCTAssertEqual(RGB32NormalRenderer.Arithmetic.observed(in: document), .fused)
      XCTAssertEqual(clip.style?.knockout, .deep)
      let band = try XCTUnwrap(clip.style?.blendIf?[item.channel])
      XCTAssertNotEqual(band, .full)
      let reference = try Data(contentsOf: fixture(item.name + ".rgba", folder: folder))
      let surface = try Renderer.composite(document)
      let actual = try surface.rgbaData(depth: .f32, colorEncoding: .linearRGB)
      assertClippingSamples(actual, reference, depth: 32, visibleCount: item.visible, name: item.name)
    }
  }

  private func assertClippingSamples(_ actual: Data, _ expected: Data, depth: Int, visibleCount: Int,
    name: String, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(actual.count, expected.count, name, file: file, line: line)
    guard actual.count == expected.count else { return }
    let bytesPerSample = depth / 8
    let bytesPerPixel = 4 * bytesPerSample
    var visible = 0
    var differences = 0
    for offset in stride(from: 0, to: expected.count, by: bytesPerPixel) {
      let alpha = (offset + 3 * bytesPerSample)..<(offset + bytesPerPixel)
      let hasColor = expected[alpha].contains(where: { $0 != 0 })
      if hasColor { visible += 1 }
      let comparable = hasColor ? offset..<(offset + bytesPerPixel) : alpha
      if actual[comparable] != expected[comparable] { differences += 1 }
    }
    XCTAssertEqual(visible, visibleCount, name, file: file, line: line)
    XCTAssertEqual(differences, 0, name, file: file, line: line)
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
