import Foundation
import PhotoCraftCore
@testable import PhotoCraftImaging
import XCTest

final class RawPortraitDetailCoverageTests: XCTestCase {
  func testTeethFollowConnectedEnamelBeyondLandmarksAndExcludeLipHighlights() throws {
    let width = 32, height = 20
    var image = try Surface(width: width, height: height)
    for y in 5..<15 {
      for x in 4..<28 { image.setPixel(x: x, y: y, Pixel(0.65, 0.22, 0.26, 1)) }
    }
    for y in 8..<12 {
      for x in 8..<25 { image.setPixel(x: x, y: y, Pixel(0.87, 0.85, 0.76, 1)) }
    }
    image.setPixel(x: 26, y: 6, Pixel(1, 1, 1, 1))
    let outer = polygon(x: 4, y: 5, width: 24, height: 10, frame: (width, height))
    let inner = polygon(x: 12, y: 8, width: 8, height: 4, frame: (width, height))
    let face = RawPeopleLandmarks(personIndex: 1, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
      eyes: [], outerLips: outer, innerLips: inner)
    let person = try SelectionMask.make(.rectangle(IntRect(x: 0, y: 0, width: width, height: height)),
      width: width, height: height)
    let teeth = try XCTUnwrap(RawPortraitDetail.teeth.coverage(face, in: image, person: person))
    let lips = try XCTUnwrap(RawPortraitDetail.lips.coverage(face, in: image, person: person))
    XCTAssertGreaterThan(teeth.coverage(x: 9, y: 9), 0.9)
    XCTAssertGreaterThan(teeth.coverage(x: 23, y: 9), 0.9)
    XCTAssertEqual(teeth.coverage(x: 26, y: 6), 0)
    XCTAssertEqual(lips.coverage(x: 9, y: 9), 0)
    XCTAssertGreaterThan(lips.coverage(x: 26, y: 6), 0.9)
    let closedMouth = RawPeopleLandmarks(personIndex: 1, bounds: face.bounds,
      eyes: [], outerLips: outer, innerLips: [])
    XCTAssertNil(try RawPortraitDetail.teeth.coverage(closedMouth, in: image, person: person))
  }

  private func polygon(x: Int, y: Int, width: Int, height: Int, frame: (Int, Int)) -> [SelectionPoint] {
    [(x, y), (x + width, y), (x + width, y + height), (x, y + height)].map {
      SelectionPoint(Double($0.0) / Double(frame.0), Double($0.1) / Double(frame.1))
    }
  }
}
