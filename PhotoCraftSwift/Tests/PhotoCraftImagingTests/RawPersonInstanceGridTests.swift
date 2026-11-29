import Foundation
import PhotoCraftCore
@testable import PhotoCraftImaging
import XCTest

final class RawPersonInstanceGridTests: XCTestCase {
  func testDisplayOrderFollowsImagePositionAndKeepsTouchingPeopleSeparate() throws {
    let grid = try RawPersonInstanceGrid(width: 6, height: 2, values: [
      51, 51, 0, 0, 17, 17,
      51, 51, 51, 17, 17, 17,
    ])
    XCTAssertEqual(grid.people.map(\.index), [1, 2])
    XCTAssertEqual(grid.people.map(\.bounds), [IntRect(x: 0, y: 0, width: 3, height: 2),
      IntRect(x: 3, y: 0, width: 3, height: 2)])
    let left = try grid.preview(indices: [1]).denseBytes()
    let right = try grid.preview(indices: [2]).denseBytes()
    let combined = try grid.preview(indices: [2, 1]).denseBytes()
    XCTAssertEqual(left, [255, 255, 0, 0, 0, 0, 255, 255, 255, 0, 0, 0])
    XCTAssertEqual(right, [0, 0, 0, 0, 255, 255, 0, 0, 0, 255, 255, 255])
    XCTAssertEqual(combined, zip(left, right).map { max($0, $1) })
  }

  func testFaceAssociationRejectsBackgroundAndAmbiguousInstances() throws {
    let grid = try RawPersonInstanceGrid(width: 6, height: 2, values: [
      12, 12, 0, 0, 8, 8,
      12, 12, 12, 8, 8, 8,
    ])
    XCTAssertEqual(grid.person(containingFace: CGRect(x: 0.05, y: 0.1, width: 0.23, height: 0.4))?.index, 1)
    XCTAssertEqual(grid.person(containingFace: CGRect(x: 0.70, y: 0.2, width: 0.25, height: 0.4))?.index, 2)
    XCTAssertNil(grid.person(containingFace: CGRect(x: 0.43, y: 0.1, width: 0.15, height: 0.4)))
    XCTAssertNil(grid.person(containingFace: CGRect(x: 0.34, y: 0.51, width: 0.32, height: 0.42)))
    XCTAssertNil(grid.person(containingFace: CGRect(x: -2, y: -2, width: 1, height: 1)))
  }

  func testInvalidOrEmptyPersonSelectionThrowsWithoutIndexingTheGrid() throws {
    let empty = try RawPersonInstanceGrid(width: 2, height: 2, values: [0, 0, 0, 0])
    XCTAssertTrue(empty.people.isEmpty)
    XCTAssertThrowsError(try empty.preview(indices: [1]))
    let grid = try RawPersonInstanceGrid(width: 2, height: 2, values: [0, 7, 0, 7])
    XCTAssertThrowsError(try grid.preview(indices: []))
    XCTAssertThrowsError(try grid.preview(indices: [0]))
    XCTAssertThrowsError(try grid.preview(indices: [1, 2]))
  }
}
