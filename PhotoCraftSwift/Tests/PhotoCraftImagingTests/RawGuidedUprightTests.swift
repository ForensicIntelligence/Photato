import Foundation
import ImageIO
import PhotoCraftCore
import XCTest
@testable import PhotoCraftImaging

final class RawGuidedUprightTests: XCTestCase {
  func testGuideFamiliesAlignAndRoundTripThroughTheCroppedPreview() throws {
    let width = 360, height = 352
    func point(_ x: Double, _ y: Double) -> PathPoint { .init(x / Double(width), y / Double(height)) }
    let a = point(88, 35), b = point(288, 64), c = point(330, 306), d = point(38, 293)
    let guides = [RawUprightGuide(axis: .vertical, start: a, end: d),
      .init(axis: .vertical, start: b, end: c),
      .init(axis: .horizontal, start: a, end: b),
      .init(axis: .horizontal, start: d, end: c)]
    for count in 1...4 {
      let choice = RawGuidedUpright(guides: Array(guides.prefix(count)))
      let matrix = try RawUprightProjection.normalized(choice, width: width, height: height)
      if count == 1 { XCTAssertEqual(matrix, .identity); continue }
      for guide in choice.guides {
        let start = try matrix.point(guide.start.x, guide.start.y)
        let end = try matrix.point(guide.end.x, guide.end.y)
        if guide.axis == .vertical { XCTAssertEqual(start.x, end.x, accuracy: 1e-10) }
        else { XCTAssertEqual(start.y, end.y, accuracy: 1e-10) }
      }
    }
    var options = RawGeometrySettings()
    options.guided = .init(guides: guides)
    options.constrainCrop = true
    let layout = try RawGeometryRenderer.layout(width: width, height: height, geometry: options, crop: nil)
    let restored = try layout.source(layout.output(point(151, 165)))
    XCTAssertEqual(restored.x, point(151, 165).x, accuracy: 1e-10)
    XCTAssertEqual(restored.y, point(151, 165).y, accuracy: 1e-10)
    XCTAssertThrowsError(try RawUprightProjection.normalized(.init(guides: [guides[0], guides[0]]), width: width, height: height))
    let affine = try RawUprightProjection.normalized(.init(guides: [guides[0], guides[2]]), width: width, height: height)
    XCTAssertNotNil(try affine.affineValue())
  }

  func testAdobeGuidedXMPPreservesTheSavedNormalizedProjection() throws {
    let data = Data("""
      <x:xmpmeta xmlns:x="adobe:ns:meta/">
      <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
      <rdf:Description rdf:about="" xmlns:crs="http://ns.adobe.com/camera-raw-settings/1.0/"
      crs:PerspectiveUpright="5" crs:UprightTransformCount="6" crs:UprightFourSegmentsCount="4"
      crs:UprightTransform_5="0.929070537,0.407343262,-0.070319773,-0.292670585,1.827347475,0.037145955,-0.266681363,0.838504208,1"
      crs:UprightFourSegments_0="0.295584473,0.180180180,0.184006228,0.765765766"
      crs:UprightFourSegments_1="0.739939940,0.245245245,0.832921811,0.795795796"
      crs:UprightFourSegments_2="0.248187717,0.098912744,0.800861524,0.181308312"
      crs:UprightFourSegments_3="0.104456929,0.832464557,0.918238744,0.869860290" />
      </rdf:RDF></x:xmpmeta>
      """.utf8)
    let imported = try CameraRawXMP.read(data, into: RawDevelopment())
    let guided = try XCTUnwrap(imported.geometry?.guided)
    XCTAssertEqual(guided.guides.map(\.axis), [.vertical, .vertical, .horizontal, .horizontal])
    let matrix = try RawUprightProjection.normalized(guided, width: 360, height: 352)
    for guide in guided.guides {
      let a = try matrix.point(guide.start.x, guide.start.y), b = try matrix.point(guide.end.x, guide.end.y)
      if guide.axis == .vertical { XCTAssertEqual(a.x, b.x, accuracy: 1e-8) }
      else { XCTAssertEqual(a.y, b.y, accuracy: 1e-8) }
    }
    XCTAssertEqual(try CameraRawXMP.read(CameraRawXMP.write(imported), into: RawDevelopment()), imported)
    let next = try RawDevelopment.decodeJSON(Data(#"{"geometry":{"guided":null,"vertical":10}}"#.utf8), base: imported)
    let cleared = try CameraRawXMP.read(CameraRawXMP.write(next, replacing: data), into: RawDevelopment())
    XCTAssertNil(cleared.geometry?.guided)
    XCTAssertEqual(cleared.geometry?.vertical, 10)
  }

  func testGuidedProjectionContextIsWrittenAndRepairsOlderXMP() throws {
    let guides = [
      RawUprightGuide(axis: .vertical, start: .init(0.25, 0.2), end: .init(0.18, 0.8)),
      RawUprightGuide(axis: .vertical, start: .init(0.70, 0.2), end: .init(0.79, 0.8)),
    ]
    var guided = RawGuidedUpright(guides: guides)
    guided.projection = try RawUprightProjection.normalized(guided, width: 360, height: 352)
    var settings = RawDevelopment()
    settings.geometry = RawGeometrySettings()
    settings.geometry?.guided = guided

    let packet = try CameraRawXMP.write(settings)
    let metadata = try XCTUnwrap(CGImageMetadataCreateFromXMPData(packet as CFData))
    let expected = [
      "UprightVersion": "151388160", "UprightCenterMode": "0",
      "UprightCenterNormX": "0.5", "UprightCenterNormY": "0.5",
      "UprightFocalMode": "0", "UprightFocalLength35mm": "35", "UprightPreview": "False",
    ]
    let older = try XCTUnwrap(CGImageMetadataCreateMutableCopy(metadata))
    for (name, value) in expected {
      let path = "crs:\(name)" as CFString
      XCTAssertEqual(CGImageMetadataCopyStringValueWithPath(metadata, nil, path) as String?, value)
      XCTAssertTrue(CGImageMetadataRemoveTagWithPath(older, nil, path))
    }
    let legacyPacket = try XCTUnwrap(CGImageMetadataCreateXMPData(older, nil) as Data?)
    XCTAssertEqual(try CameraRawXMP.read(legacyPacket, into: RawDevelopment()), settings)
    let repaired = try CameraRawXMP.write(settings, replacing: legacyPacket)
    let healedMetadata = try XCTUnwrap(CGImageMetadataCreateFromXMPData(repaired as CFData))
    for (name, value) in expected {
      XCTAssertEqual(CGImageMetadataCopyStringValueWithPath(healedMetadata, nil, "crs:\(name)" as CFString) as String?, value)
    }
    XCTAssertNil(CGImageMetadataCopyStringValueWithPath(healedMetadata, nil, "crs:UprightGuidedDependentDigest" as CFString))
    XCTAssertEqual(try CameraRawXMP.read(repaired, into: RawDevelopment()), settings)

    let focalPath = "crs:UprightFocalLength35mm" as CFString
    XCTAssertTrue(CGImageMetadataSetValueWithPath(older, nil, focalPath, "55" as CFString))
    let preset = try XCTUnwrap(CGImageMetadataCreateXMPData(older, nil) as Data?)
    let updated = try CameraRawXMP.write(settings, replacing: preset)
    let updatedMetadata = try XCTUnwrap(CGImageMetadataCreateFromXMPData(updated as CFData))
    XCTAssertEqual(CGImageMetadataCopyStringValueWithPath(updatedMetadata, nil, focalPath) as String?, "55")
  }

  func testAutomaticUprightLevelsLongEdgesAndLeavesUniformImagesUntouched() throws {
    let width = 380, height = 300
    let skew = tan(7.0 * .pi / 180)
    let raster = try Surface.linearPatch(width: width, height: height) { x, y in
      let phase = (Double(y) - skew * Double(x)).truncatingRemainder(dividingBy: 40)
      return phase >= 0 && phase < 5 ? Pixel(0.12,0.12,0.12,1) : Pixel(0.82,0.82,0.82,1)
    }
    let level = try RawAutomaticUprightSolver.projection(.level, source: raster)
    let a = try level.point(0.1, 0.3)
    let b = try level.point(0.9, 0.3 + 0.8 * Double(width) * skew / Double(height))
    XCTAssertEqual(a.y, b.y, accuracy: 0.018)
    XCTAssertNotEqual(level, .identity)

    let blank = try Surface.linearPatch(width: 136, height: 144) { _, _ in Pixel(0.32,0.32,0.32,1) }
    for mode in RawAutomaticUpright.Mode.allCases {
      let noCorrection = try RawAutomaticUprightSolver.projection(mode, source: blank)
      XCTAssertEqual(noCorrection, .identity)
      var geometry = RawGeometrySettings()
      geometry.upright = .init(mode: mode, projection: noCorrection)
      geometry.constrainCrop = true
      XCTAssertEqual(try RawGeometryRenderer.develop(blank, geometry: geometry, crop: nil), blank)
    }
  }

  func testAutomaticUprightReadsStoredModesAndSwitchesBetweenSettings() throws {
    let matrix = "1.063823482,-0.052107501,-0.005857990,0.071624579,1.063823481,-0.067724030,0,0,1"
    let packet = Data("""
      <x:xmpmeta xmlns:x="adobe:ns:meta/">
      <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
      <rdf:Description rdf:about="" xmlns:crs="http://ns.adobe.com/camera-raw-settings/1.0/"
        crs:PerspectiveUpright="3" crs:UprightTransformCount="6" crs:UprightTransform_3="\(matrix)" />
      </rdf:RDF></x:xmpmeta>
      """.utf8)
    let imported = try CameraRawXMP.read(packet, into: RawDevelopment())
    XCTAssertEqual(imported.geometry?.upright?.mode, .level)
    XCTAssertEqual(imported.geometry?.upright?.projection?.values, matrix.split(separator: ",").compactMap { Double($0) })
    let source = try Surface.linearPatch(width: 68,height: 58) { x,y in Pixel(Float(x)/68,Float(y)/58,0.4,1) }
    for mode in RawAutomaticUpright.Mode.allCases {
      var settings = imported
      settings.geometry?.upright?.mode = mode
      let portable = try CameraRawXMP.write(settings)
      XCTAssertEqual(try CameraRawXMP.read(portable, into: RawDevelopment()), settings)
      let rendered = try RawGeometryRenderer.develop(source, geometry: settings.geometry, crop: nil)
      XCTAssertNotEqual(rendered, source)
    }

    let guideJSON = Data(#"{"geometry":{"guided":{"guides":[{"axis":"vertical","start":{"x":0.25,"y":0.1},"end":{"x":0.2,"y":0.8}}]}}}"#.utf8)
    let guided = try RawDevelopment.decodeJSON(guideJSON, base: imported)
    XCTAssertNil(guided.geometry?.upright)
    XCTAssertNotNil(guided.geometry?.guided)
    let switched = try RawDevelopment.decodeJSON(Data(#"{"geometry":{"upright":{"mode":"full"}}}"#.utf8), base: guided)
    XCTAssertNil(switched.geometry?.guided)
    XCTAssertEqual(switched.geometry?.upright?.mode, .full)
    XCTAssertNil(switched.geometry?.upright?.projection)
  }

  func testFullAutomaticUprightCorrectsBothPerspectiveFamilies() throws {
    let width = 446, height = 352
    let skew = try ProjectiveTransform([1, 0.035, 0.04, -0.06, 1, 0.06, 0.12, -0.14, 1])
    let inverse = try skew.inverted().values
    let raster = try Surface.linearPatch(width: width, height: height) { x, y in
      let a = (Double(x) + 0.5) / Double(width)
      let b = (Double(y) + 0.5) / Double(height)
      let z = inverse[6] * a + inverse[7] * b + inverse[8]
      let u = (inverse[0] * a + inverse[1] * b + inverse[2]) / z
      let v = (inverse[3] * a + inverse[4] * b + inverse[5]) / z
      let vertical = abs((u / 0.16).rounded() * 0.16 - u) < 0.005
      let horizontal = abs((v / 0.16).rounded() * 0.16 - v) < 0.005
      let inside = (0.15...0.81).contains(u) && (0.15...0.81).contains(v)
      return inside && (vertical || horizontal) ? Pixel(0.08,0.08,0.08,1) : Pixel(0.9,0.9,0.9,1)
    }
    let correction = try RawAutomaticUprightSolver.projection(.full, source: raster)
    let placement = try skew.followed(by: correction)
    let a = try placement.point(0.16, 0.16)
    let b = try placement.point(0.80, 0.16)
    let c = try placement.point(0.80, 0.80)
    let d = try placement.point(0.16, 0.80)
    XCTAssertEqual(a.y, b.y, accuracy: 0.025)
    XCTAssertEqual(c.y, d.y, accuracy: 0.025)
    XCTAssertEqual(a.x, d.x, accuracy: 0.025)
    XCTAssertEqual(b.x, c.x, accuracy: 0.025)
    XCTAssertNotEqual(correction, try RawAutomaticUprightSolver.projection(.vertical, source: raster))
  }
}
