import PhotoCraftCore
import XCTest
@testable import PhotoCraftImaging

final class RawLinearMaskTests: XCTestCase {
  func testLinearMaskPreservesUnmaskedWordsAndFollowsSensorCoordinates() throws {
    let source = try Surface(width: 12, height: 4, depth: .f32, fill: Pixel(0.2, 0.3, 0.4, 0.8),
      colorEncoding: .linearRGB)
    var mask = RawLinearMask(name: "Linear", full: PathPoint(0.25, 0.5), zero: PathPoint(0.75, 0.5),
      adjustments: ["exposure": -1])
    let developed = try RawLinearMaskRenderer.develop(source, masks: [mask], maximumPixels: 100)
    var exposure = CameraRawSettings()
    exposure.exposure = -1
    let full = try CameraRawEngine.develop(source, settings: exposure, maximumPixels: 100)
    XCTAssertEqual(developed.linearPixel(x: 0, y: 0), full.linearPixel(x: 0, y: 0))
    XCTAssertEqual(developed.linearPixel(x: 11, y: 0), source.linearPixel(x: 11, y: 0))
    XCTAssertEqual(developed.linearPixel(x: 6, y: 0).a.bitPattern, source.linearPixel(x: 6, y: 0).a.bitPattern)
    XCTAssertLessThan(developed.linearPixel(x: 6, y: 0).r, source.linearPixel(x: 6, y: 0).r)
    XCTAssertGreaterThan(developed.linearPixel(x: 6, y: 0).r, full.linearPixel(x: 6, y: 0).r)
    mask.inverted = true
    let inverse = try RawLinearMaskRenderer.develop(source, masks: [mask], maximumPixels: 100)
    XCTAssertEqual(inverse.linearPixel(x: 0, y: 0), source.linearPixel(x: 0, y: 0))
    XCTAssertEqual(inverse.linearPixel(x: 11, y: 0), full.linearPixel(x: 11, y: 0))
    mask.enabled = false
    XCTAssertEqual(try RawLinearMaskRenderer.develop(source, masks: [mask], maximumPixels: 100), source)
    let diagonal = RawLinearMask(name: "Diagonal", full: PathPoint(0, 0), zero: PathPoint(1, 1))
    XCTAssertEqual(diagonal.progress(at: PathPoint(0, 1), size: CGSize(width: 400, height: 200)), 0.2)
  }

  func testAdobeLinearMaskValuesSurviveEditsAndKeepOpaqueCorrections() throws {
    let packet = Data("""
      <x:xmpmeta xmlns:x="adobe:ns:meta/" xmlns:crs="http://ns.adobe.com/camera-raw-settings/1.0/">
        <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
          <rdf:Description rdf:about="">
            <crs:MaskGroupBasedCorrections><rdf:Seq>
              <rdf:li><rdf:Description crs:What="Correction" crs:CorrectionAmount="1" crs:CorrectionActive="true"
                crs:CorrectionName="Mask 1" crs:CorrectionSyncID="1C02B811037447EEBB342FB62CFFD126"
                crs:LocalExposure2012="-0.3125" crs:LocalContrast2012="0.15" crs:LocalSaturation="-0.2">
                <crs:CorrectionMasks><rdf:Seq><rdf:li crs:What="Mask/Gradient" crs:MaskActive="true"
                  crs:MaskName="Linear Gradient 1" crs:MaskBlendMode="0" crs:MaskInverted="false"
                  crs:MaskSyncID="620F68E4C4304479AAFDD463047AC8B7" crs:MaskValue="1"
                  crs:ZeroX="0.750706" crs:ZeroY="0.499499" crs:FullX="0.249583" crs:FullY="0.499499"/>
                </rdf:Seq></crs:CorrectionMasks>
              </rdf:Description></rdf:li>
              <rdf:li><rdf:Description crs:What="Correction" crs:CorrectionName="Retain this other mask"
                crs:CorrectionSyncID="B41A05370CF7474F81D3AD31156210E0" crs:LocalExposure2012="0.1">
                <crs:CorrectionMasks><rdf:Seq><rdf:li crs:What="Mask/Paint"
                  crs:MaskSyncID="AA4AA2DA07BE43428F7C52ECA5338958"/></rdf:Seq></crs:CorrectionMasks>
              </rdf:Description></rdf:li>
            </rdf:Seq></crs:MaskGroupBasedCorrections>
          </rdf:Description>
        </rdf:RDF>
      </x:xmpmeta>
      """.utf8)
    var settings = try CameraRawXMP.read(packet, into: RawDevelopment())
    XCTAssertEqual(settings.localMasks?.count, 1)
    var painted = try XCTUnwrap(settings.localMasks?.first)
    XCTAssertEqual(painted[.exposure], -1.25)
    XCTAssertEqual(painted[.contrast], 15, accuracy: 0.00001)
    XCTAssertEqual(painted[.saturation], -20)
    XCTAssertEqual(painted.full, PathPoint(0.249583, 0.499499))
    XCTAssertEqual(painted.zero, PathPoint(0.750706, 0.499499))
    painted.name = "Lens & window < test"
    painted.inverted = true
    painted.amount = 0.75
    settings.localMasks = [painted]
    let generated = try CameraRawXMP.write(settings, replacing: packet)
    XCTAssertTrue(String(decoding: generated, as: UTF8.self).contains("Retain this other mask"))
    let reopened = try XCTUnwrap(CameraRawXMP.read(generated, into: RawDevelopment()).localMasks?.first)
    XCTAssertEqual(reopened, painted)
    settings.localMasks = []
    let removed = try CameraRawXMP.write(settings, replacing: generated)
    XCTAssertTrue(String(decoding: removed, as: UTF8.self).contains("Retain this other mask"))
    XCTAssertEqual(try CameraRawXMP.read(removed, into: RawDevelopment()).localMasks, [])
  }
}

extension RawLinearMaskTests {
  func testAdobeRadialGradientRetainsRotatedCornersFeatherAndPolarity() throws {
    let packet = Data("""
      <x:xmpmeta xmlns:x="adobe:ns:meta/" xmlns:crs="http://ns.adobe.com/camera-raw-settings/1.0/">
        <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
          <rdf:Description rdf:about=""><crs:MaskGroupBasedCorrections><rdf:Seq>
            <rdf:li><rdf:Description crs:What="Correction" crs:CorrectionAmount="1" crs:CorrectionActive="true"
                crs:CorrectionName="Mask 1" crs:CorrectionSyncID="A51E9D8067E0404B8CC40F2F5B51B701"
                crs:LocalExposure2012="-0.25">
              <crs:CorrectionMasks><rdf:Seq><rdf:li crs:What="Mask/CircularGradient" crs:MaskActive="true"
                crs:MaskName="Radial Gradient 1" crs:MaskBlendMode="0" crs:MaskInverted="true"
                crs:MaskSyncID="721DE09EBFB440268465FEE8EBFEEC7C" crs:MaskValue="1"
                crs:Top="0.497449" crs:Left="0.069227" crs:Bottom="0.494608" crs:Right="0.923222"
                crs:Angle="-31.147252" crs:Midpoint="50" crs:Roundness="0" crs:Feather="25"
                crs:Flipped="false" crs:Version="2"/>
              </rdf:Seq></crs:CorrectionMasks>
            </rdf:Description></rdf:li>
          </rdf:Seq></crs:MaskGroupBasedCorrections></rdf:Description>
        </rdf:RDF>
      </x:xmpmeta>
      """.utf8)
    var settings = try CameraRawXMP.read(packet, into: RawDevelopment())
    var radial = try XCTUnwrap(settings.localMasks?.first)
    XCTAssertEqual(radial[.exposure], -1)
    XCTAssertEqual(radial.radial, RawRadialGradient(angleDegrees: -31.147252, feather: 25))
    XCTAssertTrue(radial.inverted)
    let shape = try XCTUnwrap(radial.radial)
    let size = CGSize(width: 360, height: 352)
    let geometry = try XCTUnwrap(shape.geometry(full: radial.full, zero: radial.zero, in: size))
    XCTAssertEqual(geometry.radii.width, 131.81771, accuracy: 0.001)
    XCTAssertEqual(geometry.radii.height, 79.08163, accuracy: 0.001)
    XCTAssertEqual(radial.coverage(at: geometry.center, size: size), 0)
    XCTAssertLessThan(radial.coverage(at: geometry.point(x: 1.1, y: 0), size: size), 1)
    XCTAssertEqual(radial.coverage(at: geometry.point(x: 1.5, y: 0), size: size), 1)
    radial.inverted = false
    radial.radial?.feather = 50
    let linear = RawLinearMask(name: "Window", full: PathPoint(0.2, 0.5), zero: PathPoint(0.8, 0.5))
    settings.localMasks = [radial, linear]
    let rewritten = try CameraRawXMP.write(settings, replacing: packet)
    let reopened = try CameraRawXMP.read(rewritten, into: RawDevelopment())
    XCTAssertEqual(reopened.localMasks, [radial, linear])
    let data = try JSONEncoder().encode(settings)
    XCTAssertEqual(try JSONDecoder().decode(RawDevelopment.self, from: data).localMasks, [radial, linear])
  }

  func testRadialFeatherFollowsIndependentAdobeCoverageSamples() throws {
    let size = CGSize(width: 360, height: 352)
    let coordinates = RawRadialGeometry(center: PathPoint(0.52, 0.47),
      radii: CGSize(width: 112, height: 52), size: size, angleDegrees: 41)
    var mask = RawLocalMask(name: "Rotated ellipse", full: coordinates.point(x: -1, y: -1),
      zero: coordinates.point(x: 1, y: 1), radial: RawRadialGradient(angleDegrees: 41))
    let cases: [(feather: Double, expected: [Float])] = [
      (37, [0.9283, 0.5513, 0.2030, 0.0868, 0.0304]),
      (63, [0.8007, 0.4227, 0.1747, 0.0952, 0.0435]),
      (94, [0.5742, 0.2862, 0.1315, 0.0757, 0.0354]),
    ]
    let sampleRadii = [0.5, 0.8, 1, 1.1, 1.2]
    for (feather, expected) in cases {
      mask.radial?.feather = feather
      let geometry = try XCTUnwrap(mask.radial?.geometry(full: mask.full, zero: mask.zero, in: size))
      for (radius, value) in zip(sampleRadii, expected) {
        let a = geometry.point(x: radius, y: 0)
        let b = geometry.point(x: 0, y: radius)
        let coverage = mask.coverage(at: a, size: size, radialGeometry: geometry)
        XCTAssertEqual(coverage, value, accuracy: 0.012, "Feather \(feather) at radius \(radius)")
        XCTAssertEqual(mask.coverage(at: b, size: size, radialGeometry: geometry), coverage, accuracy: 0.000_01)
        mask.inverted = true
        XCTAssertEqual(mask.coverage(at: a, size: size, radialGeometry: geometry), 1 - coverage)
        mask.inverted = false
      }
      XCTAssertEqual(mask.coverage(at: geometry.point(x: 1.5, y: 0), size: size), 0)
    }
    mask.radial?.feather = 0
    XCTAssertEqual(mask.coverage(at: coordinates.point(x: 0.999, y: 0), size: size), 1)
    XCTAssertEqual(mask.coverage(at: coordinates.point(x: 1.001, y: 0), size: size), 0)
    mask.radial?.feather = 0.5
    XCTAssertGreaterThan(mask.coverage(at: coordinates.point(x: 1, y: 0), size: size), 0)
    XCTAssertLessThan(mask.coverage(at: coordinates.point(x: 1, y: 0), size: size), 1)
  }

  func testRadialMaskDevelopsInsideAndKeepsOutsideSamples() throws {
    let source = try Surface(width: 40, height: 30, depth: .f32, fill: Pixel(0.2, 0.3, 0.4, 0.8),
      colorEncoding: .linearRGB)
    let mask = RawLocalMask(name: "Radial", full: PathPoint(0.2, 0.2), zero: PathPoint(0.8, 0.8),
      adjustments: ["exposure": -1], radial: RawRadialGradient(feather: 50))
    let result = try RawLinearMaskRenderer.develop(source, masks: [mask], maximumPixels: 1_200)
    XCTAssertEqual(result.linearPixel(x: 0, y: 0), source.linearPixel(x: 0, y: 0))
    XCTAssertLessThan(result.linearPixel(x: 20, y: 15).r, source.linearPixel(x: 20, y: 15).r)
    XCTAssertEqual(result.linearPixel(x: 20, y: 15).a, source.linearPixel(x: 20, y: 15).a)
    XCTAssertGreaterThan(result.linearPixel(x: 30, y: 15).r, result.linearPixel(x: 20, y: 15).r)
    XCTAssertLessThan(result.linearPixel(x: 30, y: 15).r, source.linearPixel(x: 30, y: 15).r)
    XCTAssertLessThan(result.linearPixel(x: 33, y: 15).r, source.linearPixel(x: 33, y: 15).r)
    XCTAssertEqual(result.linearPixel(x: 39, y: 15), source.linearPixel(x: 39, y: 15))
  }

  private func bayerSource() throws -> Data {
    let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    return try Data(contentsOf: tests.appendingPathComponent("PhotoCraftAppTests/Fixtures/Raw/synthetic-bayer.dng"))
  }

  func testSourceExposureUsesSensorGainAndPreservesUncoveredAndCancelledSamples() throws {
    let bytes = try bayerSource()
    let base = try RawSourceIO.render(bytes, settings: .init(), depth: .u16).0
    let ellipse = RawLocalMask(name: "Exposure", full: PathPoint(0.2, 0.2), zero: PathPoint(0.8, 0.8),
      adjustments: ["exposure": -1], radial: RawRadialGradient(feather: 0))
    var settings = RawDevelopment()
    settings.localMasks = [ellipse]
    let exposed = try RawSourceIO.render(bytes, settings: settings, depth: .u16).0
    var sensorExposure = RawDevelopment()
    sensorExposure.exposure = -1
    let full = try RawSourceIO.render(bytes, settings: sensorExposure, depth: .u16).0
    let rgbOnly = try RawLinearMaskRenderer.develop(base, masks: [ellipse], maximumPixels: 512 * 384)
    let cx = base.width / 2, cy = base.height / 2
    XCTAssertEqual(exposed.pixel(x: cx, y: cy).g, full.pixel(x: cx, y: cy).g, accuracy: 0.007)
    XCTAssertGreaterThan(abs(exposed.pixel(x: cx, y: cy).g - rgbOnly.pixel(x: cx, y: cy).g), 0.012)
    XCTAssertEqual(exposed.pixel(x: 5, y: 5), base.pixel(x: 5, y: 5))
    XCTAssertEqual(exposed.pixel(x: cx, y: cy).a.bitPattern, base.pixel(x: cx, y: cy).a.bitPattern)

    var opposite = RawLocalMask(name: "Compensation", full: ellipse.full, zero: ellipse.zero, radial: ellipse.radial)
    opposite[.exposure] = 1
    settings.localMasks = [ellipse, opposite]
    XCTAssertEqual(try RawSourceIO.render(bytes, settings: settings, depth: .u16).0, base)

    var mixed = ellipse
    mixed[.saturation] = 22
    settings.localMasks = [mixed]
    mixed[.exposure] = 0
    let expected = try RawLinearMaskRenderer.develop(exposed, masks: [mixed], maximumPixels: 512 * 384)
    XCTAssertEqual(try RawSourceIO.render(bytes, settings: settings, depth: .u16).0, expected)
  }

  func testSourceExposureRespectsCameraOrientationAndExplicitPresentation() throws {
    var bytes = try bayerSource()
    // The owned little-endian synthetic fixture stores TIFF Orientation inline.
    XCTAssertEqual(bytes.subdata(in: 126..<128), Data([1, 0]))
    bytes[126] = UInt8(RawOrientation.right.rawValue)
    XCTAssertEqual(try RawSourceIO.inspect(bytes).sourceOrientation, .right)
    var explicit = RawDevelopment()
    explicit.orientation = .right
    let mask = RawLocalMask(name: "Exposure", full: PathPoint(0.2, 0.3), zero: PathPoint(0.2, 0.55),
      adjustments: ["exposure": 0.5])
    explicit.localMasks = [mask]
    let explicitOutput = try RawSourceIO.render(bytes, settings: explicit, depth: .u16).0
    let rotate = RawOrientation.right.transform(width: 1, height: 1)
    let full = rotate.point(mask.full.x, mask.full.y)
    let zero = rotate.point(mask.zero.x, mask.zero.y)
    var implicit = RawDevelopment()
    implicit.localMasks = [RawLocalMask(name: "Exposure", full: PathPoint(full.x, full.y),
      zero: PathPoint(zero.x, zero.y), adjustments: mask.adjustments)]
    let implicitOutput = try RawSourceIO.render(bytes, settings: implicit, depth: .u16).0
    XCTAssertEqual(explicitOutput, implicitOutput)
  }

  func testCompoundGradientUsesOrderedAdobeCoverageOperations() throws {
    let size = CGSize(width: 360, height: 352)
    let point = PathPoint(0.5, 0.25)
    var mask = RawLocalMask(name: "Mask", full: PathPoint(0, 0.5), zero: PathPoint(1, 0.5))
    var part = RawMaskComponent(name: "Vertical", full: PathPoint(0.5, 0), zero: PathPoint(0.5, 1))
    mask.additionalComponents = [part]
    XCTAssertEqual(try RawMaskCoverage(mask: mask, size: size).coverage(at: point), 0.921875)
    part.operation = .subtract
    mask.additionalComponents = [part]
    XCTAssertEqual(try RawMaskCoverage(mask: mask, size: size).coverage(at: point), 0.078125)
    part.operation = .intersect
    mask.additionalComponents = [part]
    XCTAssertEqual(try RawMaskCoverage(mask: mask, size: size).coverage(at: point), 0.421875)
    part.enabled = false
    mask.additionalComponents = [part]
    XCTAssertEqual(try RawMaskCoverage(mask: mask, size: size).coverage(at: point), 0.5)
  }

  func testCompoundGradientXMPPreservesEditableOrderAndIntersection() throws {
    let add = RawMaskComponent(name: "Radial light", full: PathPoint(0.21, 0.18), zero: PathPoint(0.71, 0.75),
      radial: RawRadialGradient(feather: 35))
    let subtract = RawMaskComponent(name: "Subtract edge", full: PathPoint(0.35, 0.4), zero: PathPoint(0.6, 0.5),
      enabled: false, operation: .subtract)
    let intersect = RawMaskComponent(name: "Intersect edge", full: PathPoint(0.4, 0.4), zero: PathPoint(0.7, 0.55),
      operation: .intersect)
    var mask = RawLocalMask(name: "One editable correction", full: PathPoint(0.2, 0.5), zero: PathPoint(0.8, 0.5),
      adjustments: ["exposure": -1], primaryEnabled: false, additionalComponents: [add, subtract, intersect])
    var settings = RawDevelopment()
    settings.localMasks = [mask]
    try settings.validate()
    let encoded = try CameraRawXMP.write(settings, replacing: nil)
    let decoded = try CameraRawXMP.read(encoded, into: RawDevelopment())
    XCTAssertEqual(decoded.localMasks, settings.localMasks)
    let json = try JSONEncoder().encode(settings)
    XCTAssertEqual(try RawDevelopment.decodeJSON(json).localMasks, settings.localMasks)

    mask.additionalComponents = [intersect, add]
    settings.localMasks = [mask]
    let updated = try CameraRawXMP.write(settings, replacing: encoded)
    XCTAssertEqual(try CameraRawXMP.read(updated, into: RawDevelopment()).localMasks, settings.localMasks)
    mask.additionalComponents = [add, add]
    settings.localMasks = [mask]
    XCTAssertThrowsError(try settings.validate())
  }
}
