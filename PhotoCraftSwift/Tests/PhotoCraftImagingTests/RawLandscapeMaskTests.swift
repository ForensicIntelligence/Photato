import PhotoCraftCore
import PhotoCraftImaging
import XCTest

final class RawLandscapeMaskTests: XCTestCase {
  func testLandscapeLabelFamiliesKeepNonLandscapeObjectsOutside() throws {
    let labels = try RawLandscapeLabels(width: 9, height: 1,
      values: [119, 105, 91, 116, 103, 126, 100, 124, 60])
    XCTAssertEqual(labels.features, Set(RawLandscapeFeature.allCases))
    let indoor = try RawLandscapeLabels(width: 4, height: 1, values: [41, 60, 122, 255])
    XCTAssertTrue(indoor.features.isEmpty)
  }

  func testSeparateAndCombinedLandscapeMasksPreserveEditableComponents() throws {
    let fullFrame = try SelectionMask(width: 4, height: 2, bytes: [255,255,255,255,0,0,0,0])
    let sky = try RawAutomaticMask(region: .sky, coverage: fullFrame)
    let water = try RawAutomaticMask(region: .landscape, coverage: fullFrame.inverted(), landscapeFeatures: [.water])
    let skyAndWater: Set<RawLandscapeFeature> = [.sky, .water]
    let separate = RawLandscapeMaskEdit(features: skyAndWater)
    let split = try separate.applying([sky, water], to: RawDevelopment())
    XCTAssertEqual(split.settings.localMasks?.map(\.name), ["Sky", "Water"])
    let combined = RawLandscapeMaskEdit(features: skyAndWater, separateMasks: false)
    let joined = try combined.applying([sky, water], to: RawDevelopment())
    let group = try XCTUnwrap(joined.settings.localMasks?.first)
    XCTAssertEqual(joined.settings.localMasks?.count, 1)
    XCTAssertEqual(group.name, "Mask 1")
    XCTAssertEqual(group.orderedComponents.map(\.name), ["Sky", "Water"])
    XCTAssertEqual(group.orderedComponents.compactMap { $0.automatic?.componentTitle }, ["Sky", "Water"])
    let packet = try CameraRawXMP.write(joined.settings)
    let replay = try CameraRawXMP.read(packet, into: RawDevelopment())
    XCTAssertEqual(replay.localMasks, joined.settings.localMasks)
    XCTAssertEqual(try RawDevelopment.decodeJSON(JSONEncoder().encode(joined.settings)), joined.settings)
    XCTAssertThrowsError(try combined.applying([sky], to: RawDevelopment()))

    let intersect = RawLandscapeMaskEdit(features: skyAndWater, separateMasks: false, target: group.id,
      operation: .intersect)
    XCTAssertEqual(intersect.componentFeatures, [[.sky, .water]])
    let both = try RawAutomaticMask(region: .landscape, coverage: fullFrame.combined(with: fullFrame.inverted(), mode: .add),
      landscapeFeatures: [.sky, .water])
    let refined = try intersect.applying([both], to: joined.settings)
    XCTAssertEqual(refined.settings.localMasks?.first?.orderedComponents.last?.operation, .intersect)
    XCTAssertEqual(refined.settings.localMasks?.first?.orderedComponents.last?.automatic?.landscapeFeatures, [.sky, .water])
  }
}
