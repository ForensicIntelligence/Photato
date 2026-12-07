import Foundation
import XCTest
import PhotoCraftCore
@testable import PhotoCraftImaging

final class ExposureInterchangeTests: XCTestCase {
  func fixture(_ name:String)throws->Data {
    let url=try XCTUnwrap(Bundle.module.url(forResource:name,withExtension:nil,subdirectory:"Fixtures/Exposure"))
    return try Data(contentsOf:url)
  }
  func testSpecBinaryAndEditablePSDPSBAllDepths() throws {
    let value=ClassicAdjustment.exposure(.init(exposure:0.5,offset:0.01,gammaCorrection:1.2))
    let binary=try fixture("expA-controls.bin")
    XCTAssertEqual(try PSDClassicAdjustment.write(value),binary)
    XCTAssertEqual(try PSDClassicAdjustment.read(binary,key:"expA"),value)
    for n in [0,1,2,10,13] {XCTAssertThrowsError(try PSDClassicAdjustment.read(binary.prefix(n),key:"expA"))}
    var invalid=binary;invalid[1]=2;XCTAssertThrowsError(try PSDClassicAdjustment.read(invalid,key:"expA"))
    for depth in PixelDepth.allCases {
      var d=try CraftDocument(width:7,height:5,depth:depth)
      d.layers[0].content = .raster(try Surface(width:7,height:5,depth:depth,fill:Pixel(0.2,0.4,0.6)))
      d.selection = .init(x:1,y:1,width:4,height:3)
      d.layers.append(try value.layer(in:d));d.selection=nil
      for format in PSDFileFormat.allCases {
        let reopened=try PSDCodec.read(PSDCodec.writeRasterLayers(d,format:format))
        XCTAssertEqual(reopened.layers.last?.content,d.layers.last?.content)
        XCTAssertEqual(try Renderer.composite(reopened).rgbaData(depth:.u8),try Renderer.composite(d).rgbaData(depth:.u8))
      }
    }
  }
  func testOwnedOriginalRustSourceControlsSamplesAndAtomicValidation() throws {
    let helper=PcraftImportTests()
    for bits in ["u8","u16","f32"] {
      let bytes=try fixture("exposure-\(bits).pcraft"),d=try PcraftImport.read(bytes)
      XCTAssertEqual(d.layers.count,2)
      var settings = ExposureAdjustment(exposure: 0.5, offset: 0.01, gammaCorrection: 1.2)
      if bits != "f32" { settings.legacyPhotoCraftCurve = true }
      XCTAssertEqual(d.layers[1].content, .adjustment(.classic(.exposure(settings))))
      XCTAssertEqual(try NativeArchive.decode(NativeArchive.encode(d)),d)
      let reference=try XCTUnwrap(JSONSerialization.jsonObject(with:fixture("expected-\(bits).json"))as?[String:Any])
      let expected=Data(try XCTUnwrap(reference["rgba8"]as?[NSNumber]).map(\.uint8Value))
      let actual=try Renderer.composite(d)
      var rgba=Data()
      for y in 0..<d.height {for x in 0..<d.width {
        let p=d.depth == .f32 ? actual.linearPixel(x:x,y:y):actual.pixel(x:x,y:y)
        rgba.append(contentsOf:[p.r,p.g,p.b,p.a].map{UInt8((min(1,max(0,$0))*255).rounded())})
      }}
      XCTAssertEqual(rgba,expected,"Original Rust \(bits) output")
      for raw:[String:Any] in [["exposure":0,"offset":0,"gamma":0],["exposure":true,"offset":0,"gamma":1],["exposure":0,"offset":0,"gamma":1,"unknown":true]] {
        let project=try helper.source(bytes){doc in
          var layers=doc["layers"]as![[String:Any]];layers[1]["content"]=["kind":"adjustment","adjustment":["Exposure":raw]];doc["layers"]=layers
        }
        XCTAssertThrowsError(try helper.convert(project))
      }
    }
  }
  func testBakedEditableSelectionAndMaximumRegionalPreview() throws {
    for depth in PixelDepth.allCases {
      var d=try CraftDocument(width:13,height:7,depth:depth)
      d.layers[0].content = .raster(try Surface(width:13,height:7,depth:depth,fill:Pixel(0.2,0.4,0.6)))
      d.selection = .init(x:3,y:2,width:5,height:3)
      let value=ClassicAdjustment.exposure(.init(exposure:0.75,offset:0.01,gammaCorrection:1.2))
      var baked=d;try Command.applyAdjustment(d.layers[0].id,.classic(value)).apply(to:&baked)
      d.layers.append(try value.layer(in:d))
      XCTAssertEqual(try Renderer.composite(baked).rgbaData(depth:.u8),try Renderer.composite(d).rgbaData(depth:.u8))
    }
    var maximum=try CraftDocument(width:300_000,height:300_000)
    maximum.layers[0].content = .raster(try Surface(width:300_000,height:300_000,fill:Pixel(0.2,0.4,0.6)))
    maximum.layers.append(try ClassicAdjustment.exposure(.init(exposure:0.5)).layer(in:maximum))
    let preview=try Renderer.composite(maximum,region:.init(x:299_995,y:299_997,width:5,height:3))
    XCTAssertEqual(preview.width,300_000);XCTAssertEqual(preview.height,300_000)
    XCTAssertLessThanOrEqual(preview.tileCount,4);XCTAssertEqual(preview.pixel(x:0,y:0),.clear)
    XCTAssertGreaterThan(preview.pixel(x:299_997,y:299_998).r,0.2)
  }
  func testSignedFloat32ExposureMatchesBakedEditableAndRegionalOutput() throws {
    var source = try CraftDocument(width: 3, height: 2, depth: .f32)
    var raster = try Surface(width: 3, height: 2, depth: .f32, colorEncoding: .linearRGB)
    let original = Pixel(-2, 0, 2.5, 1)
    for x in 0..<3 { for y in 0..<2 { raster.setLinearPixel(x: x, y: y, original) } }
    source.layers[0].content = .raster(raster)
    source.selection = .init(x: 1, y: 0, width: 1, height: 2)
    let adjustment = ClassicAdjustment.exposure(.init(offset: -0.25, gammaCorrection: 2))
    let adjusted = Pixel(-1.5, -0.5, 1.5, 1)

    var baked = EditorSession(document: source)
    try baked.execute(.applyAdjustment(source.layers[0].id, .classic(adjustment)))
    var layered = source
    layered.layers.append(try adjustment.layer(in: source))
    let full = try Renderer.composite(layered)
    let paged = try Renderer.compositePaged(layered)
    let region = try Renderer.composite(layered, region: .init(x: 1, y: 0, width: 1, height: 2))
    let bakedOutput = try Renderer.composite(baked.document)
    for result in [full, paged, region, bakedOutput] {
      XCTAssertTrue(result.linearPixel(x: 1, y: 0).hasSameBits(as: adjusted))
    }
    for result in [full, paged, bakedOutput] {
      XCTAssertTrue(result.linearPixel(x: 0, y: 0).hasSameBits(as: original))
    }
    try baked.undo()
    XCTAssertEqual(baked.document, source)
    for format in PSDFileFormat.allCases {
      let reopened = try PSDCodec.read(PSDCodec.writeRasterLayers(layered, format: format))
      XCTAssertEqual(reopened.layers.last?.content, layered.layers.last?.content)
      XCTAssertTrue(try Renderer.composite(reopened).linearPixel(x: 1, y: 0).hasSameBits(as: adjusted))
    }
  }

  func testRGB8AndRGB16ExposureMatchesMeasuredShadowsAndICCExponent() throws {
    // The Photoshop 27.2.0 ramp was saved with no profile and with a
    // ProPhoto RGB profile. Photato's independent Apple RGB profile carries
    // the same 461/256 channel exponent without depending on a vendor profile.
    let profile = try NativeModeProfile.appleRGB()
    let settings = ClassicAdjustment.exposure(.init(exposure: 0.8, offset: -0.02, gammaCorrection: 1.2))
    let rgb8: [UInt16] = [0, 2, 34, 47, 64, 89, 128, 210, 255]
    let rgb16: [UInt16] = [0, 333, 8600, 9766, 12000, 18200, 32768, 59000, 65535]
    let cases: [(PixelDepth, Data?, [UInt16], [UInt16], [UInt16])] = [
      (.u8, nil, rgb8, [0, 0, 16, 60, 90, 125, 174, 255, 255], [0, 1, 25, 54, 77, 107, 151, 233, 255]),
      (.u8, profile, rgb8, [0, 0, 47, 71, 97, 132, 182, 255, 255], [0, 1, 41, 59, 81, 111, 155, 233, 255]),
      (.u16, nil, rgb16, [0, 0, 262, 9698, 15330, 25640, 44457, 65535, 65535],
        [0, 166, 4414, 9732, 13672, 21934, 38635, 62279, 65535]),
      (.u16, profile, rgb16, [0, 0, 11874, 14162, 18080, 27518, 46649, 65535, 65535],
        [0, 166, 10244, 11972, 15052, 22878, 39735, 62279, 65535]),
    ]
    for (depth, workingICC, input, expected, expectedHalfOpacity) in cases {
      let maximum: Float = depth == .u8 ? 255 : 65535
      var source = try CraftDocument(width: input.count, height: 1, depth: depth)
      source.workingICC = workingICC
      source.profileIsUntagged = workingICC == nil ? true : nil
      var raster = try Surface(width: input.count, height: 1, depth: depth)
      for (x, code) in input.enumerated() {
        let value = Float(code) / maximum
        raster.setPixel(x: x, y: 0, Pixel(value, value, value, 1))
      }
      source.layers[0].content = .raster(raster)

      var baked = EditorSession(document: source)
      try baked.execute(.applyAdjustment(source.layers[0].id, .classic(settings)))
      var layered = source
      layered.layers.append(try settings.layer(in: source))
      let region = IntRect(x: 2, y: 0, width: 3, height: 1)
      let full = try Renderer.composite(layered)
      let paged = try Renderer.compositePaged(layered)
      let bakedPixels = try Renderer.composite(baked.document)
      for pixels in [full, paged, bakedPixels] {
        XCTAssertEqual(expected.indices.map { UInt16((pixels.pixel(x: $0, y: 0).r * maximum).rounded()) },
          expected, "Depth \(depth), tagged \(workingICC != nil)")
      }
      let regional = try Renderer.composite(layered, region: region)
      XCTAssertEqual((2..<5).map { UInt16((regional.pixel(x: $0, y: 0).r * maximum).rounded()) },
        Array(expected[2..<5]))
      for format in PSDFileFormat.allCases {
        let saved = try PSDCodec.writeRasterLayers(layered, format: format)
        let reopened = try PSDCodec.read(saved)
        let pixels = try Renderer.composite(reopened)
        XCTAssertEqual(expected.indices.map { UInt16((pixels.pixel(x: $0, y: 0).r * maximum).rounded()) },
          expected)
        XCTAssertEqual(reopened.layers.last?.content, layered.layers.last?.content)
      }
      var halfOpacity = layered
      halfOpacity.layers[1].opacity = 0.5
      let blended = try Renderer.composite(halfOpacity)
      XCTAssertEqual(expected.indices.map { UInt16((blended.pixel(x: $0, y: 0).r * maximum).rounded()) },
        expectedHalfOpacity)
      for format in PSDFileFormat.allCases {
        let reopened = try PSDCodec.read(PSDCodec.writeRasterLayers(halfOpacity, format: format))
        let pixels = try Renderer.composite(reopened)
        XCTAssertEqual(expected.indices.map { UInt16((pixels.pixel(x: $0, y: 0).r * maximum).rounded()) },
          expectedHalfOpacity)
        XCTAssertEqual(reopened.workingICC, workingICC)
      }
      try baked.undo()
      XCTAssertEqual(baked.document, source)
    }
  }

  func testLargeFlatExposurePreviewMatchesSequentialRenderingAndPhotoshopSamples() throws {
    let profile = try NativeModeProfile.appleRGB()
    let settings = ClassicAdjustment.exposure(.init(exposure: 0.8, offset: -0.02, gammaCorrection: 1.2))
    let region = IntRect(x: 9, y: 13, width: 271, height: 253)
    for depth in [PixelDepth.u8, .u16] {
      let maximum: Float = depth == .u8 ? 255 : 65_535
      let input: [UInt16] = depth == .u8 ? [0, 2, 34, 47, 64, 89, 128, 210, 255]
        : [0, 333, 8600, 9766, 12000, 18200, 32768, 59000, 65535]
      let expected: [UInt16] = depth == .u8 ? [0, 1, 41, 59, 81, 111, 155, 233, 255]
        : [0, 166, 10244, 11972, 15052, 22878, 39735, 62279, 65535]
      var document = try CraftDocument(width: 373, height: 279, depth: depth)
      document.workingICC = profile
      let values = input.map { Float($0) / maximum }
      var raster = try Surface(width: document.width, height: document.height, depth: depth)
      raster.mapPixels { x, y, _ in
        let i = x % values.count
        let alpha: Float = y % 5 == 0 ? 1 : y % 5 == 1 ? 0 : 0.65
        return Pixel(values[i], values[(i + 2) % values.count], values[(i + 5) % values.count], alpha)
      }
      document.layers[0].content = .raster(raster)
      var exposure = try settings.layer(in: document)
      exposure.opacity = 0.5
      document.layers.append(exposure)

      let empty = try Renderer.emptyCanvas(document)
      let sequential = try Renderer.compositeFlat(document.layers, in: document, over: empty)
      let optimized = try XCTUnwrap(FlatToneRenderer.composite(document, region: region))
      let sequentialRegion = try Renderer.compositeFlat(document.layers, in: document, over: empty, region: region)
      let full = try Renderer.composite(document)
      XCTAssertTrue(try optimized.rgbaData(depth: .f32) == sequentialRegion.rgbaData(depth: .f32))
      XCTAssertTrue(try full.rgbaData(depth: .f32) == sequential.rgbaData(depth: .f32))
      XCTAssertEqual(input.indices.map { UInt16((full.pixel(x: $0, y: 0).r * maximum).rounded()) }, expected)

      var invert = Layer(name: "Invert", content: .adjustment(.invert))
      invert.opacity = 0.39
      document.layers.insert(invert, at: 1)
      let mixed = try Renderer.composite(document)
      let reference = try Renderer.compositeFlat(document.layers, in: document, over: empty)
      XCTAssertTrue(try mixed.rgbaData(depth: .f32) == reference.rgbaData(depth: .f32))

      document.layers[2].mask?.setPixel(x: 15, y: 27, .black)
      XCTAssertNil(try FlatToneRenderer.composite(document, region: region))
      let masked = try Renderer.composite(document, region: region)
      let maskedReference = try Renderer.compositeFlat(document.layers, in: document, over: empty, region: region)
      XCTAssertTrue(try masked.rgbaData(depth: .f32) == maskedReference.rgbaData(depth: .f32))
    }
  }

  func testMaskedExposureMatchesPhotoshopBeforeAndAfterPSDAndPSBRoundTrips() throws {
    // Each row uses a different mask word measured in the saved Photoshop ramp.
    let cases: [(depth: PixelDepth, input: [UInt16], mask: [UInt16],
      full: [[UInt16]], half: [[UInt16]])] = [
      (.u8, [0, 2, 34, 47, 64, 89, 128, 210, 255], [166, 102],
        [[0, 1, 22, 55, 81, 112, 158, 239, 255], [0, 1, 27, 52, 74, 103, 146, 228, 255]],
        [[0, 1, 28, 51, 72, 101, 143, 225, 255], [0, 2, 30, 50, 69, 96, 137, 219, 255]]),
      (.u16, [0, 333, 8600, 9766, 12000, 18200, 32768, 59000, 65535], [42597, 26214],
        [[0, 116, 3180, 9722, 14164, 23036, 40365, 63247, 65535],
          [0, 200, 5264, 9738, 13332, 21176, 37443, 61613, 65535]],
        [[0, 226, 5880, 9744, 13086, 20628, 36581, 61131, 65535],
          [0, 266, 6926, 9752, 12668, 19694, 35115, 60311, 65535]]),
    ]
    let adjustment = ClassicAdjustment.exposure(.init(exposure: 0.8, offset: -0.02, gammaCorrection: 1.2))
    for reference in cases {
      let width = reference.input.count, height = reference.mask.count, depth = reference.depth
      let maximum: Float = depth == .u8 ? 255 : 65535
      var document = try CraftDocument(width: width, height: height, depth: depth)
      document.profileIsUntagged = true
      var input = try Surface(width: width, height: height, depth: depth)
      var mask = try Surface(width: width, height: height, depth: depth)
      for (y, maskCode) in reference.mask.enumerated() {
        let coverage = Float(maskCode) / maximum
        for (x, code) in reference.input.enumerated() {
          let value = Float(code) / maximum
          input.setPixel(x: x, y: y, Pixel(value, value, value, 1))
          mask.setPixel(x: x, y: y, Pixel(coverage, coverage, coverage, 1))
        }
      }
      document.layers[0].content = .raster(input)
      var layer = try adjustment.layer(in: document)
      layer.mask = mask
      document.layers.append(layer)

      func sample(_ image: Surface, x: Int, y: Int) -> UInt16 {
        UInt16((image.pixel(x: x, y: y).r * maximum).rounded())
      }
      for (opacity, expected): (Float, [[UInt16]]) in [(1, reference.full), (0.5, reference.half)] {
        document.layers[1].opacity = opacity
        var fullSize = [try Renderer.composite(document), try Renderer.compositePaged(document)]
        for format in PSDFileFormat.allCases {
          let reopened = try PSDCodec.read(PSDCodec.writeRasterLayers(document, format: format))
          XCTAssertEqual(reopened.layers.last?.content, layer.content)
          fullSize.append(try Renderer.composite(reopened))
        }
        for image in fullSize {
          let words = reference.mask.indices.map { y in
            reference.input.indices.map { x in sample(image, x: x, y: y) }
          }
          XCTAssertEqual(words, expected, "Depth \(depth), opacity \(opacity)")
        }
        let region = IntRect(x: 2, y: 1, width: 3, height: 1)
        let regional = try Renderer.composite(document, region: region)
        XCTAssertEqual((2..<5).map { sample(regional, x: $0, y: 1) }, Array(expected[1][2..<5]))
      }
    }
  }

  func testTransparentAndDestructiveRGB16ExposureMatchPhotoshop() throws {
    let input: [UInt16] = [0, 333, 8600, 9766, 12000, 18200, 32768, 59000, 65535]
    let maximum: Float = 65535
    let value = ClassicAdjustment.exposure(.init(exposure: 0.8, offset: -0.02, gammaCorrection: 1.2))
    var source = try CraftDocument(width: input.count, height: 1, depth: .u16)
    source.profileIsUntagged = true
    var pixels = try Surface(width: input.count, height: 1, depth: .u16)
    for (x, code) in input.enumerated() {
      let value = Float(code) / maximum
      pixels.setPixel(x: x, y: 0, Pixel(value, value, value, 1))
    }
    source.layers[0].content = .raster(pixels)

    func assertStoredRGB(_ document: CraftDocument, words: [UInt16]) throws {
      let sample = words.flatMap { [UInt8($0 >> 8), UInt8(truncatingIfNeeded: $0)] }
      let expected = Data(Array(repeating: sample, count: 3).joined())
      XCTAssertEqual(try merged(PSDCodec.writeRasterLayers(document)), expected)
    }

    // The Photoshop capture preserved the backdrop alpha and saved white-matted RGB.
    var transparent = source
    transparent.layers[0].opacity = 0.65
    let backdrop = try Renderer.composite(transparent)
    XCTAssertEqual(UInt16((backdrop.pixel(x: 0, y: 0).a * maximum).rounded()), 42_661)
    var adjustment = try value.layer(in: transparent)
    let mask: Float = 42597 / maximum
    adjustment.mask = try Surface(width: input.count, height: 1, depth: .u16, fill: Pixel(mask, mask, mask, 1))
    adjustment.opacity = 0.5
    transparent.layers.append(adjustment)
    let canvas = try Renderer.composite(transparent)
    for x in input.indices {
      XCTAssertEqual(canvas.pixel(x: x, y: 0).a.bitPattern, backdrop.pixel(x: x, y: 0).a.bitPattern)
    }
    try assertStoredRGB(transparent, words: [22874, 23022, 26702, 29218, 31392, 36301, 46687, 62669, 65535])
    let reopened = try PSDCodec.read(PSDCodec.writeRasterLayers(transparent, format: .psb))
    try assertStoredRGB(reopened, words: [22874, 23022, 26702, 29218, 31392, 36301, 46687, 62669, 65535])

    source.selection = IntRect(x: 0, y: 0, width: input.count, height: 1)
    source.selectionMask = try SelectionMask(width: input.count, height: 1, bytes: Array(repeating: 166, count: input.count))
    var session = EditorSession(document: source)
    try session.execute(.applyAdjustment(source.layers[0].id, .classic(value)))
    try assertStoredRGB(session.document, words: [0, 116, 3172, 9722, 14168, 23044, 40377, 63253, 65535])
    try session.undo()
    XCTAssertEqual(session.document, source)
  }

  func merged(_ data:Data)throws->Data {
    var r=PSDReader(data:data,offset:12)
    let channels=try r.u16(),height=try r.u32(),width=try r.u32(),depth=try r.u16();_ = try r.u16()
    for _ in 0..<3 {_ = try r.section()}
    let samples=try PSDChannelCodec.decode(r.bytes(r.remaining),width:width,height:height,depth:depth,channels:channels)
    return Data(samples.prefix(width*height*(depth/8)*3))
  }
  func testIndependentPhotoshopMergedSampleEquality() throws {
    for mode in ["rgb8","rgb16","rgb32"] {
      let source=try fixture("photoshop-\(mode)-exposure.psd"),doc=try PSDCodec.read(source)
      XCTAssertTrue(doc.layers.contains{if case .adjustment(.classic(let value))=$0.content{return value.kind == .exposure};return false})
      let expected=try merged(source),actual=try merged(PSDCodec.writeRasterLayers(doc))
      let differences=zip(expected,actual).filter{$0 != $1}.count
      print("Independent Photoshop Exposure \(mode): \(differences) changed merged bytes of \(expected.count)")
      XCTAssertEqual(actual.count,expected.count);XCTAssertEqual(differences,0,"\(mode): strict Photoshop stored composite comparison remains a parity gate")
    }
  }
}
