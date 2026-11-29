import Foundation
import ImageIO
import PhotoCraftCore
import XCTest
@testable import PhotoCraftImaging

final class RawGeometryTests: XCTestCase {
  func testOffsetsAndAspectPreservingConstrainedFraming() throws {
    let width = 100, height = 80
    let source = try Surface.linearPatch(width: width, height: height) { x, y in
      Pixel(Float(x) / 32, Float(y) / 64, 0.375, 1)
    }
    XCTAssertEqual(try RawGeometryRenderer.develop(source, geometry: nil, crop: nil), source)
    var geometry = RawGeometrySettings()
    geometry.offsetX = 10
    geometry.offsetY = -5
    let shifted = try RawGeometryRenderer.develop(source, geometry: geometry, crop: nil)
    XCTAssertEqual([shifted.width, shifted.height], [width, height])
    XCTAssertEqual(shifted.linearPixel(x: 5, y: 20), .clear)
    XCTAssertEqual(shifted.linearPixel(x: 30, y: 1), .clear)
    let moved = shifted.linearPixel(x: 60, y: 30)
    XCTAssertEqual(moved.r, (60 - 6.44) / 32, accuracy: 0.000_01)
    XCTAssertEqual(moved.g, (30 - 2.72) / 64, accuracy: 0.000_01)

    geometry.constrainCrop = true
    let trimmed = try RawGeometryRenderer.develop(source, geometry: geometry, crop: nil)
    XCTAssertEqual([trimmed.width, trimmed.height], [93, 74])
    XCTAssertTrue(try trimmed.allStoredSamplesSatisfy { $0.a > 0.999_99 })

    let recorded = try RawCropBounds(left: 0, top: 0, right: 1, bottom: 1)
    let reopened = try RawGeometryRenderer.develop(source, geometry: geometry, crop: recorded)
    XCTAssertEqual([reopened.width, reopened.height], [width, height])
    XCTAssertTrue(try reopened.allStoredSamplesSatisfy { $0.a > 0.999_99 })
  }

  func testRepeatedProjectiveMappingKeepsTheHorizonAndCoordinateGuards() throws {
    let transform = try ProjectiveTransform([1, 0, 20, 0, 1, -4, -0.01, 0, 1])
    let prepared = try transform.pointMapping()
    let point = try prepared.point(25, 10)
    XCTAssertEqual(point.x, 60, accuracy: 1e-12)
    XCTAssertEqual(point.y, 8, accuracy: 1e-12)
    XCTAssertEqual(point, try transform.point(25, 10))
    XCTAssertThrowsError(try prepared.point(100, 10))
    XCTAssertThrowsError(try prepared.point(.nan, 2))
    XCTAssertThrowsError(try prepared.point(1, 10_000_000))
  }

  func testProjectiveControlsUseTheTransformedCropAndRetainLinearHighlights() throws {
    let width = 180, height = 176
    let source = try Surface.linearPatch(width: width, height: height) { _, _ in
      Pixel(1.5, 0.75, 0.25, 1)
    }
    var geometry = RawGeometrySettings()
    geometry.vertical = 30
    geometry.horizontal = -20
    geometry.rotation = 4.5
    geometry.aspect = 12
    geometry.scale = 105
    geometry.constrainCrop = true
    let cropped = try RawGeometryRenderer.develop(source, geometry: geometry, crop: nil)
    XCTAssertLessThan(cropped.width * cropped.height, width * height)
    XCTAssertTrue(try cropped.allStoredSamplesSatisfy { $0.a > 0.999_99 })
    XCTAssertEqual(cropped.linearPixel(x: cropped.width / 2, y: cropped.height / 2).r, 1.5, accuracy: 0.000_01)
    let bounds = try RawCropBounds(left: 0.25, top: 0.25, right: 0.75, bottom: 0.75)
    let explicitCrop = try RawGeometryRenderer.develop(source, geometry: geometry, crop: bounds)
    XCTAssertEqual([explicitCrop.width, explicitCrop.height], [90, 88])
  }

  func testManualGeometryXMPRoundTripAndPartialJSONUpdate() throws {
    let packet = Data("""
      <x:xmpmeta xmlns:x="adobe:ns:meta/">
      <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
      <rdf:Description rdf:about="" xmlns:crs="http://ns.adobe.com/camera-raw-settings/1.0/"
        crs:PerspectiveVertical="+30" crs:PerspectiveHorizontal="-20" crs:PerspectiveRotate="+4.5"
        crs:PerspectiveAspect="+12" crs:PerspectiveScale="105" crs:PerspectiveX="+7.50" crs:PerspectiveY="-4.50"
        crs:CropConstrainToWarp="1" crs:HasCrop="True" crs:CropTop="0.097292"
        crs:CropLeft="0.073798" crs:CropBottom="1" crs:CropRight="0.976506" crs:CropAngle="0" />
      </rdf:RDF></x:xmpmeta>
      """.utf8)
    let stored = try CameraRawXMP.read(packet, into: RawDevelopment())
    var expected = RawGeometrySettings()
    expected.vertical = 30
    expected.horizontal = -20
    expected.rotation = 4.5
    expected.aspect = 12
    expected.scale = 105
    expected.offsetX = 7.5
    expected.offsetY = -4.5
    expected.constrainCrop = true
    XCTAssertEqual(stored.geometry, expected)
    XCTAssertEqual(stored.crop, try RawCropBounds(left: 0.073798, top: 0.097292, right: 0.976506, bottom: 1))
    XCTAssertEqual(try CameraRawXMP.read(CameraRawXMP.write(stored), into: RawDevelopment()), stored)
    let updated = try RawDevelopment.decodeJSON(Data(#"{"geometry":{"offsetX":0}}"#.utf8), base: stored)
    expected.offsetX = 0
    XCTAssertEqual(updated.geometry, expected)
    XCTAssertEqual(updated.crop, stored.crop)
    XCTAssertThrowsError(try RawDevelopment.decodeJSON(Data(#"{"geometry":{"rotation":true}}"#.utf8), base: stored))
    let cleared = try RawDevelopment.decodeJSON(Data(#"{"geometry":null}"#.utf8), base: stored)
    let reset = try CameraRawXMP.write(cleared, replacing: packet)
    XCTAssertNil(try CameraRawXMP.read(reset, into: RawDevelopment()).geometry)
    XCTAssertEqual(try CameraRawXMP.read(reset, into: RawDevelopment()).crop, stored.crop)
  }

  func testPortableGeometryCropRemainsAutomaticUntilExternallyChanged() throws {
    var settings = RawDevelopment()
    var geometry = RawGeometrySettings()
    geometry.constrainCrop = true
    geometry.guided = RawGuidedUpright(guides: [
      .init(axis: .vertical, start: .init(0.25, 0.15), end: .init(0.13, 0.82)),
      .init(axis: .vertical, start: .init(0.70, 0.18), end: .init(0.87, 0.85)),
    ])
    settings.geometry = geometry
    let dimensions = (width: 360, height: 352)
    let packet = try CameraRawXMP.write(settings, sourceDimensions: dimensions)
    let reopened = try CameraRawXMP.read(packet, into: RawDevelopment())
    XCTAssertNil(reopened.crop)
    XCTAssertNotNil(reopened.geometry?.guided?.projection)

    let original = try XCTUnwrap(CGImageMetadataCreateFromXMPData(packet as CFData))
    let originalBounds = try RawGeometryRenderer.portableCrop(for: geometry, width: 360, height: 352)
    XCTAssertEqual(CGImageMetadataCopyStringValueWithPath(original, nil, "crs:HasCrop" as CFString) as String?, "True")
    let cropped = try XCTUnwrap(CGImageMetadataCreateMutableCopy(original))
    let marker = "photatoRaw:AutomaticGeometryCrop" as CFString
    XCTAssertNotNil(CGImageMetadataCopyStringValueWithPath(cropped, nil, marker))
    XCTAssertTrue(CGImageMetadataRemoveTagWithPath(cropped, nil, marker))
    let thirdParty = try XCTUnwrap(CGImageMetadataCreateXMPData(cropped, nil) as Data?)
    XCTAssertEqual(try CameraRawXMP.read(thirdParty, into: RawDevelopment()).crop, originalBounds)

    let edited = try XCTUnwrap(CGImageMetadataCreateMutableCopy(original))
    XCTAssertTrue(CGImageMetadataSetValueWithPath(edited, nil, "crs:CropLeft" as CFString, "0.25" as CFString))
    let changedCrop = try XCTUnwrap(CGImageMetadataCreateXMPData(edited, nil) as Data?)
    XCTAssertEqual(try CameraRawXMP.read(changedCrop, into: RawDevelopment()).crop?.left, 0.25)
    let tilted = try XCTUnwrap(CGImageMetadataCreateMutableCopy(original))
    XCTAssertTrue(CGImageMetadataSetValueWithPath(tilted, nil, "crs:PerspectiveRotate" as CFString, "7.5" as CFString))
    let changedGeometry = try XCTUnwrap(CGImageMetadataCreateXMPData(tilted, nil) as Data?)
    XCTAssertEqual(try CameraRawXMP.read(changedGeometry, into: RawDevelopment()).crop, originalBounds)

    var next = reopened
    var changedGuides = try XCTUnwrap(next.geometry?.guided)
    changedGuides.guides[0].end = .init(0.27, 0.82)
    changedGuides.projection = nil
    next.geometry?.guided = changedGuides
    let recalculated = try CameraRawXMP.write(next, replacing: packet, sourceDimensions: dimensions)
    let nextMetadata = try XCTUnwrap(CGImageMetadataCreateFromXMPData(recalculated as CFData))
    XCTAssertNotEqual(CGImageMetadataCopyStringValueWithPath(original, nil, "crs:CropLeft" as CFString) as String?,
      CGImageMetadataCopyStringValueWithPath(nextMetadata, nil, "crs:CropLeft" as CFString) as String?)
    XCTAssertNil(try CameraRawXMP.read(recalculated, into: RawDevelopment()).crop)

    next.geometry?.constrainCrop = false
    let cleared = try CameraRawXMP.write(next, replacing: recalculated, sourceDimensions: dimensions)
    let clearedMetadata = try XCTUnwrap(CGImageMetadataCreateFromXMPData(cleared as CFData))
    XCTAssertEqual(CGImageMetadataCopyStringValueWithPath(clearedMetadata, nil, "crs:HasCrop" as CFString) as String?, "False")
    XCTAssertNil(CGImageMetadataCopyStringValueWithPath(clearedMetadata, nil, marker))
  }

  func testAdobeCropAngleKeepsTheLevelFrameAndRendersTheCorrectSourceCoordinates() throws {
    let packet = Data("""
      <x:xmpmeta xmlns:x="adobe:ns:meta/">
      <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
      <rdf:Description rdf:about="" xmlns:crs="http://ns.adobe.com/camera-raw-settings/1.0/"
        crs:HasSettings="False" crs:HasCrop="True" crs:CropTop="0.504727" crs:CropLeft="0.507256"
        crs:CropBottom="0.818535" crs:CropRight="0.988889" crs:CropAngle="-12.5"
        crs:CropConstrainToWarp="0" crs:CropConstrainToUnitSquare="1" crs:CropWidth="1"
        crs:CropHeight="1" crs:CropUnit="3" />
      </rdf:RDF></x:xmpmeta>
      """.utf8)
    let settings = try CameraRawXMP.read(packet, into: RawDevelopment())
    let crop = try XCTUnwrap(settings.crop)
    XCTAssertNil(settings.geometry)
    XCTAssertEqual(crop.angleDegrees, 12.5)
    let frame = try crop.leveledFrame(width: 360, height: 352)
    XCTAssertEqual(frame.minX, 182.1901, accuracy: 0.0001)
    XCTAssertEqual(frame.minY, 178.1898, accuracy: 0.0001)
    XCTAssertEqual(frame.width, 145.3699, accuracy: 0.0001)
    XCTAssertEqual(frame.height, 145.3701, accuracy: 0.0001)

    let source = try Surface.linearPatch(width: 360, height: 352) { x, y in
      Pixel(Float(x) / 360, Float(y) / 352, 1.25, 1)
    }
    let result = try RawGeometryRenderer.develop(source, geometry: nil, crop: crop)
    XCTAssertEqual([result.width, result.height], [145, 145])
    XCTAssertTrue(try result.allStoredSamplesSatisfy { abs($0.a - 1) < 0.0001 })
    let center = result.linearPixel(x: 72, y: 72)
    // Inverse-rotate the center of output pixel (72, 72) and subtract
    // half a pixel to address the ramp's integer sample centers.
    let radians = 12.5 * Double.pi / 180
    let dx = 182.1901 + 72.5 - 180, dy = 178.1898 + 72.5 - 176
    let red = (180 + dx * cos(radians) + dy * sin(radians) - 0.5) / 360
    let green = (176 - dx * sin(radians) + dy * cos(radians) - 0.5) / 352
    XCTAssertEqual(center.r, Float(red), accuracy: 0.0002)
    XCTAssertEqual(center.g, Float(green), accuracy: 0.0002)
    XCTAssertEqual(center.b, 1.25, accuracy: 0.0001)

    let rewritten = try CameraRawXMP.write(settings)
    XCTAssertEqual(try CameraRawXMP.read(rewritten, into: RawDevelopment()).crop, crop)
    let metadata = try XCTUnwrap(CGImageMetadataCreateFromXMPData(rewritten as CFData))
    XCTAssertEqual(CGImageMetadataCopyStringValueWithPath(metadata, nil, "crs:CropAngle" as CFString) as String?, "-12.5")
    let old = try JSONDecoder().decode(RawCropBounds.self, from: Data(#"{"left":0,"top":0,"right":1,"bottom":1}"#.utf8))
    XCTAssertNil(old.angle)
    XCTAssertThrowsError(try RawDevelopment.decodeJSON(Data(#"{"crop":{"left":0,"top":0,"right":1,"bottom":1,"angle":true}}"#.utf8), base: settings))
    XCTAssertThrowsError(try RawCropBounds(left: 0, top: 0, right: 1, bottom: 1, angle: 46))
  }

  func testAllEightRawOrientationsPermuteLinearSamplesAndPreserveTheCropRecipe() throws {
    let source = try Surface.linearPatch(width: 7, height: 5) { x, y in
      Pixel(Float(x) / 3, Float(y) / 8, Float(x + y) / 128, Float(x + y + 1) / 16)
    }
    let placements: [(Int, Int) -> (Int, Int)] = [
      { ($0, $1) }, { (6 - $0, $1) }, { (6 - $0, 4 - $1) }, { ($0, 4 - $1) },
      { ($1, $0) }, { (4 - $1, $0) }, { (4 - $1, 6 - $0) }, { ($1, 6 - $0) },
    ]
    let dimensions = CGSize(width: 360, height: 352)
    let crop = try RawCropBounds(left: 0.507256, top: 0.504727, right: 0.988889, bottom: 0.818535, angle: 12.5)
    for (orientation, coordinate) in zip(RawOrientation.allCases, placements) {
      let image = try orientation.applying(to: source)
      XCTAssertEqual([image.width, image.height], orientation.rawValue < 5 ? [7, 5] : [5, 7])
      for y in 0..<source.height {
        for x in 0..<source.width {
          let (outX, outY) = coordinate(x, y)
          XCTAssertTrue(image.linearPixel(x: outX, y: outY).hasSameBits(as: source.linearPixel(x: x, y: y)))
        }
      }
      let display = try orientation.converting(crop, in: dimensions)
      let restored = try orientation.inverse.converting(display, in: orientation.size(dimensions))
      XCTAssertEqual(restored.angle, crop.angle)
      XCTAssertEqual(restored.left, crop.left, accuracy: 0.000_001)
      XCTAssertEqual(restored.top, crop.top, accuracy: 0.000_001)
      XCTAssertEqual(restored.right, crop.right, accuracy: 0.000_001)
      XCTAssertEqual(restored.bottom, crop.bottom, accuracy: 0.000_001)
      XCTAssertEqual(orientation.applying(.clockwise).applying(.counterclockwise), orientation)
      XCTAssertEqual(orientation.applying(.horizontal).applying(.horizontal), orientation)
      XCTAssertEqual(orientation.applying(.vertical).applying(.vertical), orientation)
    }
    XCTAssertEqual(RawOrientation.right.applying(.horizontal), .leftMirrored)
    XCTAssertEqual(RawOrientation.right.applying(.vertical), .rightMirrored)

    var requested = RawDevelopment()
    requested.crop = crop
    requested.orientation = .right
    let encoded = try CameraRawXMP.write(requested)
    let metadata = try XCTUnwrap(CGImageMetadataCreateFromXMPData(encoded as CFData))
    XCTAssertEqual(CGImageMetadataCopyStringValueWithPath(metadata, nil, "tiff:Orientation" as CFString) as String?, "6")
    XCTAssertEqual(try CameraRawXMP.read(encoded, into: RawDevelopment()), requested)
    XCTAssertEqual(try RawDevelopment.decodeJSON(Data(#"{"orientation":2}"#.utf8), base: requested).orientation, .upMirrored)
    XCTAssertNil(try RawDevelopment.decodeJSON(Data(#"{"orientation":null}"#.utf8), base: requested).orientation)
    for invalid in ["true", "9", "1.5", "\"6\""] {
      XCTAssertThrowsError(try RawDevelopment.decodeJSON(Data("{\"orientation\":\(invalid)}".utf8), base: requested))
    }
  }

  func testAdobeCustomCropRatioUsesSensorAxesAndUnlockRemovesThePortableTags() throws {
    let packet = Data("""
      <x:xmpmeta xmlns:x="adobe:ns:meta/">
      <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
      <rdf:Description rdf:about="" xmlns:crs="http://ns.adobe.com/camera-raw-settings/1.0/"
        xmlns:tiff="http://ns.adobe.com/tiff/1.0/" tiff:Orientation="6"
        crs:HasSettings="False" crs:HasCrop="True" crs:CropTop="0.207792" crs:CropLeft="0"
        crs:CropBottom="0.792208" crs:CropRight="1" crs:CropAngle="0" crs:CropConstrainToWarp="0"
        crs:CropConstrainToUnitSquare="1" crs:CropWidth="7" crs:CropHeight="4" crs:CropUnit="3" />
      </rdf:RDF></x:xmpmeta>
      """.utf8)
    let settings = try CameraRawXMP.read(packet, into: RawDevelopment())
    let ratio = try RawCropRatio(width: 7, height: 4)
    XCTAssertEqual(settings.orientation, .right)
    XCTAssertEqual(settings.crop?.aspectRatio, ratio)
    XCTAssertNil(settings.geometry)
    let source = CGSize(width: 360, height: 352)
    let crop = try XCTUnwrap(settings.crop)
    let displayed = try RawOrientation.right.converting(crop, in: source)
    XCTAssertEqual(displayed.aspectRatio, ratio.swapped)
    XCTAssertEqual(try RawOrientation.left.converting(displayed, in: .init(width: 352, height: 360)).aspectRatio, ratio)
    let rewritten = try CameraRawXMP.write(settings)
    XCTAssertEqual(try CameraRawXMP.read(rewritten, into: RawDevelopment()), settings)
    XCTAssertEqual(try RawDevelopment.decodeJSON(JSONEncoder().encode(settings)), settings)
    let native = try JSONDecoder().decode(RawDevelopment.self, from: JSONEncoder().encode(settings))
    XCTAssertEqual(native.crop?.aspectRatio, ratio)
    XCTAssertThrowsError(try RawDevelopment.decodeJSON(Data(#"{"crop":{"left":0,"top":0,"right":1,"bottom":1,"aspectRatio":{"width":true,"height":4}}}"#.utf8)))
    XCTAssertThrowsError(try RawDevelopment.decodeJSON(Data(#"{"crop":{"left":0,"top":0,"right":1,"bottom":1,"aspectRatio":{"width":7,"height":0}}}"#.utf8)))

    var unlocked = settings
    unlocked.crop?.aspectRatio = nil
    let cleared = try CameraRawXMP.write(unlocked, replacing: packet)
    let metadata = try XCTUnwrap(CGImageMetadataCreateFromXMPData(cleared as CFData))
    for tag in ["CropWidth", "CropHeight", "CropUnit"] {
      XCTAssertNil(CGImageMetadataCopyStringValueWithPath(metadata, nil, "crs:\(tag)" as CFString))
    }
    XCTAssertEqual(CGImageMetadataCopyStringValueWithPath(metadata, nil, "crs:CropConstrainToUnitSquare" as CFString) as String?, "1")
    XCTAssertEqual(try CameraRawXMP.read(cleared, into: RawDevelopment()), unlocked)

    let physicalSizePacket = Data(String(decoding: packet, as: UTF8.self)
      .replacingOccurrences(of: "CropUnit=\"3\"", with: "CropUnit=\"1\"").utf8)
    let physicalSize = try CameraRawXMP.read(physicalSizePacket, into: RawDevelopment())
    XCTAssertNil(physicalSize.crop?.aspectRatio)
    let retained = try CameraRawXMP.write(physicalSize, replacing: physicalSizePacket)
    let physical = try XCTUnwrap(CGImageMetadataCreateFromXMPData(retained as CFData))
    XCTAssertEqual(CGImageMetadataCopyStringValueWithPath(physical, nil, "crs:CropUnit" as CFString) as String?, "1")
  }
}
