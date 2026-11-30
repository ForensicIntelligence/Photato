import Foundation
@testable import PhotoCraftCore
import XCTest

final class ArbitraryCanvasRotationTests: XCTestCase {
  func testExpandedCanvasMatchesTheOwnedPhotoshopRotationAndKeepsItsCenter() throws {
    let frame = try ArbitraryCanvasRotation(degrees: 30).plan(width: 960, height: 640)
    XCTAssertEqual(frame.width, 1152)
    XCTAssertEqual(frame.height, 1035)
    let center = frame.transform.point(480, 320)
    XCTAssertEqual(center.x, 576, accuracy: 1e-10)
    XCTAssertEqual(center.y, 517.5, accuracy: 1e-10)
    let left = frame.transform.point(0, 320)
    let right = frame.transform.point(960, 320)
    XCTAssertLessThan(left.y, right.y)
    let reverse = try ArbitraryCanvasRotation(degrees: -30).plan(width: 960, height: 640)
    XCTAssertGreaterThan(reverse.transform.point(0, 320).y, reverse.transform.point(960, 320).y)
  }

  func testRightAnglesKeepExactPixelsAndEditableCoverage() throws {
    var original = try CraftDocument(width: 12, height: 8, depth: .u16)
    var raster = try Surface(width: 12, height: 8, depth: .u16)
    for y in 0..<8 {
      for x in 0..<12 {
        raster.setPixel(x: x, y: y, Pixel(Float(x) / 11, Float(y) / 7, Float((x+y)%5) / 4, 1))
      }
    }
    original.layers[0].content = .raster(raster)
    original.selection = IntRect(x: 3, y: 2, width: 4, height: 3)
    for (angle, turn) in [(90.0, CanvasTurn.clockwise), (-90.0, .counterclockwise), (180.0, .half), (270.0, .counterclockwise)] {
      var expected = original
      try Command.rotateCanvas(turn).apply(to: &expected)
      var actual = original
      try Command.rotateCanvasAngle(.init(degrees: angle)).apply(to: &actual)
      XCTAssertEqual(actual, expected)
    }
  }

  func testObliqueMarqueePreservesTheSelectedShapeAndUndo() throws {
    var original = try CraftDocument(width: 20, height: 16)
    original.layers[0].content = .raster(try Surface(width: 20, height: 16, fill: Pixel(0.4, 0.5, 0.6, 1)))
    original.selection = IntRect(x: 5, y: 4, width: 8, height: 7)
    var session = EditorSession(document: original)
    try session.execute(.rotateCanvasAngle(.init(degrees: 30)))
    let changed = session.document
    let mask = try XCTUnwrap(changed.coverageSelection())
    let frame = try XCTUnwrap(changed.selection)
    XCTAssertEqual(mask.byte(at: frame.y * mask.width + frame.x), 0)
    let center = try ArbitraryCanvasRotation(degrees: 30).plan(width: 20, height: 16).transform.point(9, 7.5)
    XCTAssertEqual(mask.byte(at: Int(center.y) * mask.width + Int(center.x)), 255)
    XCTAssertEqual(session.undoStack.map(\.label), ["Image Rotation"])
    try session.undo()
    XCTAssertEqual(session.document, original)
    try session.redo()
    XCTAssertEqual(session.document, changed)
  }

  func testInvalidAnglesOrAnOverLimitOutputLeaveTheDocumentUnchanged() throws {
    let original = try CraftDocument(width: 18, height: 12)
    for value in [Double.nan, .infinity, -360, 360] {
      var actual = original
      XCTAssertThrowsError(try Command.rotateCanvasAngle(.init(degrees: value)).apply(to: &actual))
      XCTAssertEqual(actual, original)
    }
    XCTAssertThrowsError(try ArbitraryCanvasRotation(degrees: 45).plan(width: 300_000, height: 300_000))
  }
}
