import Foundation
import PhotoCraftCore
import PhotoCraftImaging
import XCTest

final class RawPeopleMaskTests: XCTestCase {
  func testPeoplePersistsSeparateCombinedAndIntersectionRecipes() throws {
    let recipe = try RawPeopleMaskRecipe(personIndex: 1, features: [.lips, .teeth])
    let combined = RawPeopleMaskEdit(recipe: recipe)
    let first = try SelectionMask(width: 4, height: 2, bytes: [0,255,255,0,0,255,255,0])
    let second = try SelectionMask(width: 4, height: 2, bytes: [0,0,0,0,0,0,255,0])
    let requested = try combined.componentRecipes()
    let masks = try zip([first, second], requested).map { coverage, part in
      try RawAutomaticMask(region: .people, coverage: coverage, orientation: .right, peopleRecipe: part)
    }
    let result = try combined.applying(masks, to: RawDevelopment())
    let group = try XCTUnwrap(result.settings.localMasks?.first)
    XCTAssertEqual(result.settings.localMasks?.count, 1)
    XCTAssertEqual(group.orderedComponents.compactMap { $0.automatic?.peopleRecipe }, requested)
    XCTAssertEqual(group.orderedComponents.map(\.name), ["Person 1 · Lips", "Person 1 · Teeth"])
    XCTAssertEqual(try CameraRawXMP.read(CameraRawXMP.write(result.settings), into: .init()).localMasks, [group])
    XCTAssertEqual(try RawDevelopment.decodeJSON(JSONEncoder().encode(result.settings)), result.settings)
    XCTAssertThrowsError(try combined.applying(masks.reversed(), to: .init()))

    let separate = try RawPeopleMaskEdit(recipe: recipe, separateMasks: true).applying(masks, to: .init())
    XCTAssertEqual(separate.settings.localMasks?.count, 2)
    XCTAssertTrue(separate.settings.localMasks?.allSatisfy { $0.orderedComponents.count == 1 } == true)
    XCTAssertEqual(separate.settings.localMasks?.map(\.name), ["Person 1 - Lips", "Person 1 - Teeth"])

    let intersection = RawPeopleMaskEdit(recipe: recipe, target: group.id, operation: .intersect)
    XCTAssertEqual(try intersection.componentRecipes(), [recipe])
    let coverage = try RawAutomaticMask(region: .people,
      coverage: first.combined(with: second, mode: .add), peopleRecipe: recipe)
    let refined = try intersection.applying([coverage], to: result.settings)
    let part = try XCTUnwrap(refined.settings.localMasks?.first?.orderedComponents.last)
    XCTAssertEqual(part.operation, .intersect)
    XCTAssertEqual(part.automatic?.peopleRecipe, recipe)
  }

  func testPeopleValidatesRegionAndMutuallyExclusiveFeatures() throws {
    let mask = try SelectionMask(width: 1, height: 1, bytes: [255])
    let recipe = try RawPeopleMaskRecipe(features: [.entirePerson])
    XCTAssertThrowsError(try RawPeopleMaskRecipe(personIndex: 0, features: [.lips]))
    XCTAssertThrowsError(try RawPeopleMaskRecipe(features: [.entirePerson, .lips]))
    XCTAssertThrowsError(try RawAutomaticMask(region: .people, coverage: mask))
    XCTAssertThrowsError(try RawAutomaticMask(region: .subject, coverage: mask, peopleRecipe: recipe))
  }

  func testPeopleRecipientKeepsTheRequestAndRecordsTheDetectedPerson() throws {
    let recipe = try RawPeopleMaskRecipe(personIndex: 7, features: [.facialSkin])
    for match in [1, 2, 6] {
      let recipient = try recipe.recipientRecipe(matching: match)
      XCTAssertEqual(recipient.personIndex, 7)
      XCTAssertEqual(recipient.matchedPersonIndex, match)
      XCTAssertEqual(try recipient.recipientRecipe(matching: 7), recipe)
    }
    XCTAssertEqual(try recipe.recipientRecipe(matching: nil), recipe)
    XCTAssertEqual(try recipe.recipientRecipe(matching: 7), recipe)
    let solo = try RawPeopleMaskRecipe(personIndex: 1, features: [.teeth], synchronizeAll: true)
    XCTAssertNil(try solo.recipientRecipe(matching: 2).personIndex)
    XCTAssertThrowsError(try RawPeopleMaskRecipe(personIndex: 3, features: [.teeth], matchedPersonIndex: 3))
  }

  func testUnavailablePeopleCoverageRetainsRecipeAndNeverInvertsToFullFrame() throws {
    let recipe = try RawPeopleMaskRecipe(personIndex: 7, features: [.facialSkin])
    let empty = try SelectionMask(width: 1, height: 1, bytes: [0])
    let automatic = try RawAutomaticMask(region: .people, coverage: empty, peopleRecipe: recipe, unavailableCoverage: true)
    let group = RawLocalMask(name: "Portrait", full: PathPoint(0, 0), zero: PathPoint(1, 1),
      inverted: true, adjustments: ["exposure": -1], automatic: automatic)
    let size = CGSize(width: 800, height: 600)
    XCTAssertEqual(group.coverage(at: PathPoint(0.5, 0.5), size: size), 0)
    XCTAssertEqual(try RawMaskCoverage(mask: group, size: size).coverage(at: PathPoint(0.5, 0.5)), 0)
    var settings = RawDevelopment()
    settings.localMasks = [group]
    XCTAssertEqual(try CameraRawXMP.read(CameraRawXMP.write(settings), into: .init()).localMasks, [group])
    XCTAssertEqual(try RawDevelopment.decodeJSON(JSONEncoder().encode(settings)), settings)
    let full = try SelectionMask(width: 1, height: 1, bytes: [255])
    XCTAssertThrowsError(try RawAutomaticMask(region: .people, coverage: full, peopleRecipe: recipe, unavailableCoverage: true))
  }
}
