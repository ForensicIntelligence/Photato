import XCTest
@testable import PhotoCraftCore

final class PhotoDetailTests:XCTestCase {
  func noise(_ depth:PixelDepth = .f32)throws->Surface {
    var s=try Surface(width:64,height:48,depth:depth)
    for y in 0..<48 { for x in 0..<64 { let base:Float=x<32 ? 0.25:0.75,n=Float((x*17+y*31)%19-9)/180;s.setLinearPixel(x:x,y:y,Pixel(base+n,base+n*0.7,base-n*0.5,1)) } };return s
  }
  func testNoiseReductionPreservesEdgeAndChannelControls()throws {
    let source=try noise();var f=RasterFilter(.reduceNoise);f.denoise?.strength=10;f.denoise?.preserveDetails=0;f.denoise?.reduceColorNoise=80;f.denoise?.sharpenDetails=0
    let result=try PhotoDetailEngine.render(source,filter:f)
    func variance(_ s:Surface)->Double { var values=[Double]();for y in 6..<42 { for x in 6..<26 { values.append(Double(s.linearPixel(x:x,y:y).r)) } };let m=values.reduce(0,+)/Double(values.count);return values.map{pow($0-m,2)}.reduce(0,+)/Double(values.count) }
    XCTAssertLessThan(variance(result),variance(source)*0.6)
    XCTAssertGreaterThan(result.linearPixel(x:34,y:24).r-result.linearPixel(x:29,y:24).r,0.4)
    f.denoise?.strength=0;f.denoise?.reduceColorNoise=0;f.denoise?.perChannel=["red":.init(strength:10,preserveDetails:0)]
    let red=try PhotoDetailEngine.render(source,filter:f);XCTAssertLessThan(variance(red),variance(source)*0.6)
    XCTAssertEqual(red.linearPixel(x:17,y:12).g,source.linearPixel(x:17,y:12).g,accuracy:1e-6);XCTAssertEqual(red.linearPixel(x:17,y:12).b,source.linearPixel(x:17,y:12).b,accuracy:1e-6)
  }
  func testDeconvolutionDCModesAngleAndTileContinuity()throws {
    let w=273,h=37,constant=[Float](repeating:0.43,count:w*h);var settings=SmartSharpenSettings();settings.radius=3
    for mode in [SmartSharpenSettings.Removal.lens,.motion] { settings.remove=mode;let restored=try DetailDeconvolution.restore([constant],w,h,settings);for x in [0,1,250,255,256,257,272] { XCTAssertEqual(restored[0][15*w+x],0.43,accuracy:2e-5) } }
    let source=try noise();var filter=RasterFilter(.smartSharpen);filter.sharpen?.radius=3;filter.sharpen?.amount=80
    let gaussian=try PhotoDetailEngine.render(source,filter:filter);filter.sharpen?.remove = .lens;let lens=try PhotoDetailEngine.render(source,filter:filter);filter.sharpen?.remove = .motion
    let horizontal=try PhotoDetailEngine.render(source,filter:filter);filter.sharpen?.angle=90;let vertical=try PhotoDetailEngine.render(source,filter:filter)
    XCTAssertNotEqual(gaussian,lens);XCTAssertNotEqual(lens,horizontal);XCTAssertNotEqual(horizontal,vertical)
    // A blurred vertical edge gains contrast in the direction of horizontal blur.
    let input=(0..<64*32).map { i -> Float in let x=Float(i%64);return 0.2+0.6/(1+exp(-(x-32)/2)) }
    settings.remove = .motion;settings.radius=2;settings.angle=0;let restored=try DetailDeconvolution.restore([input],64,32,settings)[0]
    XCTAssertGreaterThan(restored[16*64+33]-restored[16*64+31],input[16*64+33]-input[16*64+31])
  }
  func testTonalFadeNoiseGuardIdentityDepthAndAlpha()throws {
    for depth in PixelDepth.allCases {
      var source=try noise(depth);source.setPixel(x:1,y:1,Pixel(0.9,0.2,0.3,0));source.setPixel(x:2,y:2,Pixel(0.3,0.4,0.5,0.5))
      for kind in [RasterFilter.Kind.smartSharpen,.reduceNoise] {
        var f=RasterFilter(kind);let result=try PhotoDetailEngine.render(source,filter:f);XCTAssertEqual(result.depth,depth);XCTAssertEqual(result.pixel(x:1,y:1),source.pixel(x:1,y:1));XCTAssertEqual(result.pixel(x:2,y:2).a,source.pixel(x:2,y:2).a)
        if kind == .smartSharpen { f.sharpen?.amount=0 } else { f.denoise?.strength=0;f.denoise?.reduceColorNoise=0;f.denoise?.sharpenDetails=0 };XCTAssertEqual(try PhotoDetailEngine.render(source,filter:f),source)
      }
    }
    let source=try noise();var f=RasterFilter(.smartSharpen);f.sharpen?.reduceNoise=0;let full=try PhotoDetailEngine.render(source,filter:f)
    f.sharpen?.shadows.fadeAmount=100;f.sharpen?.shadows.tonalWidth=100;let faded=try PhotoDetailEngine.render(source,filter:f)
    let p=source.linearPixel(x:17,y:12).r;XCTAssertLessThan(abs(faded.linearPixel(x:17,y:12).r-p),abs(full.linearPixel(x:17,y:12).r-p))
    f.sharpen?.shadows.fadeAmount=0;f.sharpen?.reduceNoise=100;let reduced=try PhotoDetailEngine.render(source,filter:f);XCTAssertLessThan(abs(reduced.linearPixel(x:17,y:12).r-p),abs(full.linearPixel(x:17,y:12).r-p))
  }
  func testJpegGridAndStrictSchemas()throws {
    let source=try noise();var f=RasterFilter(.reduceNoise);f.denoise?.strength=0;f.denoise?.reduceColorNoise=0;f.denoise?.sharpenDetails=0;f.denoise?.removeJpegArtifact=true
    let a=try PhotoDetailEngine.render(source,filter:f),b=try PhotoDetailEngine.render(source,filter:f,transform:.translation(3,2));XCTAssertNotEqual(a,b);XCTAssertEqual(a.linearPixel(x:4,y:4).r,source.linearPixel(x:4,y:4).r,accuracy:1e-6)
    for data in ["{\"kind\":\"smartSharpen\",\"sharpen\":{\"remove\":\"fake\"}}","{\"kind\":\"smartSharpen\",\"sharpen\":{\"radius\":true}}","{\"kind\":\"smartSharpen\",\"sharpen\":{\"shadows\":{\"tonalWidth\":0}}}","{\"kind\":\"reduceNoise\",\"denoise\":{\"perChannel\":{\"cyan\":{}}}}","{\"kind\":\"reduceNoise\",\"denoise\":{\"removeJpegArtifact\":1}}"] { XCTAssertThrowsError(try RasterFilter.decodeJSON(Data(data.utf8))) }
    for kind in [RasterFilter.Kind.smartSharpen,.reduceNoise] { let f=RasterFilter(kind);XCTAssertEqual(try RasterFilter.decodeJSON(Data("{\"kind\":\"\(kind.rawValue)\"}".utf8)),f);XCTAssertEqual(try JSONDecoder().decode(RasterFilter.self,from:JSONEncoder().encode(f)),f) }
    XCTAssertNoThrow(try JSONSerialization.data(withJSONObject:SmartSharpenSettings.apiCapabilities));XCTAssertNoThrow(try JSONSerialization.data(withJSONObject:ReduceNoiseSettings.apiCapabilities))
  }

  private func readRGB16Tiff(_ path: String) throws -> Surface? {
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)), data.count > 16 else { return nil }
    let b = [UInt8](data)
    guard b[0] == 0x49 && b[1] == 0x49 else { return nil }
    func u16(_ o: Int) -> Int { Int(b[o]) | (Int(b[o+1]) << 8) }
    func u32(_ o: Int) -> Int { Int(b[o]) | (Int(b[o+1]) << 8) | (Int(b[o+2]) << 16) | (Int(b[o+3]) << 24) }
    let ifd = u32(4), count = u16(ifd)
    var w = 0, h = 0, spp = 3, offCnt = 0, offVal = 0, bcCnt = 0, bcVal = 0
    for i in 0..<count {
      let e = ifd + 2 + i * 12
      let tag = u16(e), typ = u16(e + 2), cnt = u32(e + 4)
      let val = (typ == 3 && cnt == 1) ? u16(e + 8) : u32(e + 8)
      switch tag {
      case 256: w = val
      case 257: h = val
      case 277: spp = val
      case 273: offCnt = cnt; offVal = val
      case 279: bcCnt = cnt; bcVal = val
      default: break
      }
    }
    var raw = [UInt8]()
    if offCnt == 1 {
      raw.append(contentsOf: b[offVal..<(offVal + bcVal)])
    } else {
      for i in 0..<min(offCnt, bcCnt) {
        let o = u32(offVal + i * 4), c = u32(bcVal + i * 4)
        raw.append(contentsOf: b[o..<(o + c)])
      }
    }
    var surf = try Surface(width: w, height: h, depth: .u16)
    for y in 0..<h {
      for x in 0..<w {
        let i = y * w + x
        let r = Float(Int(raw[(i * spp) * 2]) | (Int(raw[(i * spp) * 2 + 1]) << 8)) / 65535.0
        let g = Float(Int(raw[(i * spp + 1) * 2]) | (Int(raw[(i * spp + 1) * 2 + 1]) << 8)) / 65535.0
        let bl = Float(Int(raw[(i * spp + 2) * 2]) | (Int(raw[(i * spp + 2) * 2 + 1]) << 8)) / 65535.0
        surf.setPixel(x: x, y: y, Pixel(r, g, bl, 1.0))
      }
    }
    return surf
  }

  func testReduceNoiseMatchesLivePhotoshop27Oracle() throws {
    guard let src = try readRGB16Tiff("/tmp/reduce_noise_probe/exp8/photo_noisy_16bit.tif") else { return }
    let cases: [(String, Double, Double, Double, Double, Double, Double)] = [
      ("photo_s10_p0_c0_sh0_j0",   10, 0,  0,  0,  0.08, 99.5),
      ("photo_s3_p15_c25_sh10_j0", 3,  15, 25, 10, 0.15, 99.5),
      ("photo_s6_p25_c40_sh20_j0", 6,  25, 40, 20, 0.20, 99.5),
    ]
    for (name, s, p, c, sh, maxMae, minW1) in cases {
      guard let ps = try readRGB16Tiff("/tmp/reduce_noise_probe/exp8/\(name).tif") else { continue }
      var f = RasterFilter(.reduceNoise)
      f.denoise?.strength = s; f.denoise?.preserveDetails = p; f.denoise?.reduceColorNoise = c; f.denoise?.sharpenDetails = sh
      let out = try PhotoDetailEngine.render(src, filter: f)
      var sumErr = 0.0, within1 = 0, cnt = 0
      for y in 8..<(src.height - 8) {
        for x in 8..<(src.width - 8) {
          let o = out.pixel(x: x, y: y), q = ps.pixel(x: x, y: y)
          for (ov, pv) in [(Double(o.r)*255, Double(q.r)*255), (Double(o.g)*255, Double(q.g)*255), (Double(o.b)*255, Double(q.b)*255)] {
            sumErr += abs(ov - pv)
            if abs(Int(ov.rounded()) - Int(pv.rounded())) <= 1 { within1 += 1 }
            cnt += 1
          }
        }
      }
      let mae = sumErr / Double(cnt), pct1 = 100.0 * Double(within1) / Double(cnt)
      print("Photato ReduceNoise \(name): MAE=\(String(format: "%.4f", mae)) LSB, <=1 LSB=\(String(format: "%.2f", pct1))%")
      XCTAssertLessThanOrEqual(mae, maxMae)
      XCTAssertGreaterThanOrEqual(pct1, minW1)
    }
  }
}
