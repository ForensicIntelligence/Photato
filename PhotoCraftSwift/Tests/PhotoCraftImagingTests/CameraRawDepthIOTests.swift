import Foundation
import PhotoCraftCore
@testable import PhotoCraftImaging
import XCTest

final class CameraRawDepthIOTests: XCTestCase {
  func testPointAndAreaFocusFollowRotatedCropAndPreserveNativeXMP() throws {
    let depth = try CameraRawDepthMap(width: 2, height: 2, source: .embedded, depth: [0, 0, 1, 1])
    let lens = CameraRawLensBlurSettings(depth: depth)
    let layout = try RawGeometryRenderer.layout(width: 320, height: 240, geometry: nil,
      crop: RawCropBounds(left: 0.1, top: 0.1, right: 0.9, bottom: 0.9)).oriented(.right)
    let location = try layout.output(PathPoint(0.25, 0.75))
    let focused = try lens.focused(in: CGRect(x: location.x, y: location.y, width: 0, height: 0)) {
      try? layout.source($0)
    }
    XCTAssertEqual(focused.farFocus, 1)
    XCTAssertGreaterThan(focused.nearFocus, 0.7)
    var development = RawDevelopment()
    development.adjustments.lensBlur = focused
    let stored = try CameraRawXMP.writeStored(development, replacing: nil, including: nil)
    XCTAssertEqual(try CameraRawXMP.readStored(stored).adjustments.lensBlur, focused)
    XCTAssertThrowsError(try CameraRawXMP.write(development.adjustments))
  }

  func testShiftedHEICOrientationKeepsDepthInPhotoCoordinates() throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/CameraRaw/two-plane-disparity.heic")
    let decoded = try CameraRawDepthIO.embedded(in: Data(contentsOf: fixture))
    XCTAssertEqual(decoded.width, 240)
    XCTAssertEqual(decoded.height, 320)
    XCTAssertEqual(decoded.map.width, 48)
    XCTAssertEqual(decoded.map.height, 64)
    XCTAssertEqual(decoded.map.depth(at: PathPoint(0.5, 0.2)), 0)
    XCTAssertEqual(decoded.map.depth(at: PathPoint(0.5, 0.8)), 1)
    XCTAssertThrowsError(try CameraRawDepthIO.embedded(in: Data([0, 1, 2])))
  }
}
