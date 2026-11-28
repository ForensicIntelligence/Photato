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
}
