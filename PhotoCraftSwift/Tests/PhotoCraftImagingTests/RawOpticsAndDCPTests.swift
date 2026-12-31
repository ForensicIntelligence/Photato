import PhotoCraftCore
import PhotoCraftImaging
import XCTest

final class RawOpticsAndDCPTests: XCTestCase {
  func testRCDBayerAndXTransDemosaicRecoverLinearColor() {
    let target: (Float, Float, Float) = (0.62, 0.41, 0.28)
    for cfa in [RawCFAPattern.rggb, .bggr, .fujiXTransDefault] {
      var data = [Float](repeating: 0, count: 24 * 24)
      for y in 0..<24 {
        for x in 0..<24 {
          let ch = cfa.colorAt(x: x, y: y)
          let v = ch == 0 ? target.0 : (ch == 1 ? target.1 : target.2)
          data[y * 24 + x] = 512.0 + v * (16383.0 - 512.0)
        }
      }
      let plane = RawLinearSensorPlane(
        width: 24, height: 24, cfa: cfa,
        blackLevel: (512, 512, 512, 512), whiteLevel: (16383, 16383, 16383, 16383),
        wbMultipliers: (1, 1, 1), data: data
      )
      let out = RawLinearDemosaic.demosaicF32(plane)
      let px = out.linearPixel(x: 12, y: 12)
      XCTAssertEqual(px.r, target.0, accuracy: 1e-3)
      XCTAssertEqual(px.g, target.1, accuracy: 1e-3)
      XCTAssertEqual(px.b, target.2, accuracy: 1e-3)
    }
  }

  func testDCPAndLCPLensfunParsers() throws {
    var dcp = Data([0x49, 0x49, 0x52, 0x43, 0x08, 0x00, 0x00, 0x00, 0x01, 0x00])
    dcp.append(contentsOf: [0xF8, 0xC6, 0x02, 0x00, 0x04, 0x00, 0x00, 0x00, 0x54, 0x65, 0x73, 0x74])
    dcp.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
    let parsed = try DNGCameraProfile.parseDCP(dcp)
    XCTAssertEqual(parsed.name, "Test")

    let lcp = """
    <rdf:Description stCamera:LensPrettyName="Test 24-70mm" stCamera:RadialDistortParam1="-0.045" stCamera:VignetteModelParam1="-0.25">
      <stCamera:ChromaticRedGreenModel stCamera:ScaleFactor="1.0004" />
    </rdf:Description>
    """
    let lp = try XCTUnwrap(OpenLensOpticsProfile.parseLCP(lcp))
    XCTAssertEqual(lp.lensName, "Test 24-70mm")
    XCTAssertEqual(lp.k1, -0.045, accuracy: 1e-5)
    XCTAssertEqual(lp.caRedScale, 1.0004, accuracy: 1e-6)

    let lf = """
    <lens><model>Open 35mm</model><distortion model="poly3" focal="35" k1="-0.021" /><tca kr="1.0003" kb="0.9997" /></lens>
    """
    let lfp = try XCTUnwrap(OpenLensOpticsProfile.parseLensfun(lf))
    XCTAssertEqual(lfp.lensName, "Open 35mm")
    XCTAssertEqual(lfp.k1, -0.021, accuracy: 1e-5)
  }

  func testLinearRawDenoiseAnd2xSuperResolution() throws {
    var s = try Surface(width: 24, height: 24, depth: .f32, fill: .clear, colorEncoding: .sRGB)
    var beforeErr: Float = 0
    for y in 0..<24 {
      for x in 0..<24 {
        let n: Float = ((x + y) % 2 == 0) ? 0.04 : -0.04
        s.setPixel(x: x, y: y, Pixel(0.4 + n, 0.4 - n * 0.5, 0.4 + n, 1.0))
        beforeErr += abs(n)
      }
    }
    let lin = try s.interpretingSamples(as: .linearRGB)
    let opts = RawEnhanceOptions(denoiseAmount: 80, colorDenoise: 75, superResolution2x: false, detailPreservation: 40)
    let dn = RawEnhanceEngine.denoiseLinearF32(lin, options: opts)
    var afterErr: Float = 0
    for y in 2..<22 {
      for x in 2..<22 {
        afterErr += abs(dn.linearPixel(x: x, y: y).r - 0.4)
      }
    }
    XCTAssertLessThan(afterErr, beforeErr * 0.45)

    let sr = RawEnhanceEngine.enhanceLinearF32(lin, options: RawEnhanceOptions(denoiseAmount: 50, colorDenoise: 40, superResolution2x: true, detailPreservation: 60))
    XCTAssertEqual(sr.width, 48)
    XCTAssertEqual(sr.height, 48)
    XCTAssertEqual(sr.colorEncoding, .linearRGB)
  }

  func testCalibratedCameraRawMatchesRussetAndPhotoshop2720() throws {
    try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
      let gray = try Surface(width: 8, height: 8, depth: .u8, fill: Pixel(128.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0, 1.0))

      var expP1 = CameraRawSettings(); expP1.exposure = 1.0
      let outExp = try CameraRawEngine.develop(gray, settings: expP1)
      let gExp = Int((outExp.pixel(x: 4, y: 4).g * 255.0).rounded())
      XCTAssertLessThanOrEqual(abs(gExp - 181), 2, "Photato ACR +1 EV gray 128 should match Russet & PS 27.2.0 (181), got \(gExp)")

      var tempP30 = CameraRawSettings(); tempP30.temperature = 30.0
      let outTemp = try CameraRawEngine.develop(gray, settings: tempP30)
      let pTemp = outTemp.pixel(x: 4, y: 4)
      XCTAssertLessThanOrEqual(abs(Int((pTemp.r * 255).rounded()) - 178), 3)
      XCTAssertLessThanOrEqual(abs(Int((pTemp.g * 255).rounded()) - 156), 3)
      XCTAssertLessThanOrEqual(abs(Int((pTemp.b * 255).rounded()) - 123), 3)

      var conP50 = CameraRawSettings(); conP50.contrast = 50.0
      let outCon = try CameraRawEngine.develop(gray, settings: conP50)
      let gCon = Int((outCon.pixel(x: 4, y: 4).g * 255.0).rounded())
      XCTAssertLessThanOrEqual(abs(gCon - 122), 3, "Photato ACR Contrast +50 gray 128 should match Russet & PS 27.2.0 (122), got \(gCon)")
    }
  }
}
