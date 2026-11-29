import Foundation
@testable import PhotoCraftCore
import XCTest

final class CameraRawLensBlurTests: XCTestCase {
  private func chart() throws -> Surface {
    var source = try Surface(width: 309, height: 211, depth: .u16)
    for y in 0..<source.height {
      for x in 0..<source.width {
        let stripe: Float = (x + y * 2).isMultiple(of: 3) ? 0.8 : 0.22
        source.setPixel(x: x, y: y, y < 105
          ? Pixel(stripe, 0.1, 0, 0.7) : Pixel(0, 0.1, stripe, 1))
      }
    }
    return source
  }

  private func recipe() throws -> CameraRawLensBlurSettings {
    let depth = try CameraRawDepthMap(width: 2, height: 2, source: .embedded, depth: [0, 0, 1, 1])
    var lens = CameraRawLensBlurSettings(depth: depth)
    lens.amount = 100
    lens.nearFocus = 0
    lens.farFocus = 0.15
    return lens
  }

  func testFocusAndForegroundSeparationSurviveTileBoundaries() throws {
    let source = try chart()
    var settings = CameraRawSettings()
    let lens = try recipe()
    settings.lensBlur = lens
    let near = try CameraRawEngine.develop(source, settings: settings)
    XCTAssertEqual(near.pixel(x: 100, y: 85), source.pixel(x: 100, y: 85))
    XCTAssertNotEqual(near.pixel(x: 243, y: 150), source.pixel(x: 243, y: 150))
    XCTAssertEqual(near.pixel(x: 252, y: 150), near.pixel(x: 258, y: 150))
    XCTAssertEqual(near.pixel(x: 180, y: 108).r, 0)
    XCTAssertEqual(near.pixel(x: 243, y: 150).a.bitPattern, source.pixel(x: 243, y: 150).a.bitPattern)
    XCTAssertEqual(try CameraRawEngine.developPaged(source, settings: settings).rgbaData(depth: .u16),
      try near.rgbaData(depth: .u16))

    settings.lensBlur = try lens.focused(at: PathPoint(0.5, 0.85))
    let far = try CameraRawEngine.develop(source, settings: settings)
    XCTAssertEqual(far.pixel(x: 243, y: 150), source.pixel(x: 243, y: 150))
    XCTAssertNotEqual(far.pixel(x: 100, y: 85), source.pixel(x: 100, y: 85))
    XCTAssertEqual(far.pixel(x: 100, y: 85).a.bitPattern, source.pixel(x: 100, y: 85).a.bitPattern)
  }

  func testPointAndAreaFocusUseTheSourceCoordinatesAndSkipUnknownDepth() throws {
    var lens = try recipe()
    lens.depth = try CameraRawDepthMap(width: 2, height: 2, source: .estimated, depth: [0, nil, 1, 1])
    let point = try lens.focused(in: CGRect(x: 0.25, y: 0.25, width: 0, height: 0)) {
      PathPoint($0.x, 1 - $0.y)
    }
    XCTAssertEqual(point.farFocus, 1)
    XCTAssertGreaterThan(point.nearFocus, 0.8)
    let area = try lens.focused(in: CGRect(x: 0, y: 0, width: 1, height: 1))
    XCTAssertEqual(area.nearFocus, 0)
    XCTAssertEqual(area.farFocus, 1)
    let near = try lens.focused(in: CGRect(x: 0, y: 0, width: 0.5, height: 0.4))
    XCTAssertEqual(near.nearFocus, 0)
    XCTAssertEqual(near.farFocus, 0.15, accuracy: 0.0001)
    XCTAssertThrowsError(try lens.focused(in: CGRect(x: 0.75, y: 0.1, width: 0.3, height: 0.2)))
    XCTAssertThrowsError(try lens.focused(in: CGRect(x: 0.75, y: 0.1, width: 0.1, height: 0.2)))
  }

  func testSubjectFocusUsesVisibleCoveredDepthAndRejectsAnEmptySubject() throws {
    let lens = try recipe()
    let nearMask = try SelectionMask(width: 2, height: 2, bytes: [255, 255, 0, 0])
    let subject = try RawAutomaticMask(region: .subject, coverage: nearMask)
    let focused = try lens.focused(on: subject)
    XCTAssertEqual(focused.nearFocus, 0)
    XCTAssertLessThan(focused.farFocus, 0.2)
    XCTAssertThrowsError(try lens.focused(on: subject) { $0.y > 0.65 })
    let rotated = try RawAutomaticMask(region: .subject, coverage: nearMask, orientation: .down)
    XCTAssertEqual(try lens.focused(on: rotated).farFocus, 1)
  }

  func testRefinementKeepsOtherPixelsExactAndCanRestoreLocalFocus() throws {
    let original = try chart()
    var lens = try recipe()
    lens.nearFocus = 0
    lens.farFocus = 1
    let point = PathPoint(0.5, 0.32)
    let dab = RawBrushMask.Dab(point: point)
    let blur = try RawBrushMask.Stroke(radius: 0.1, centerWeight: 1, flow: 1, density: 1, dabs: [dab])
    lens.refinements = [.init(mode: .blur, stroke: blur)]
    XCTAssertEqual(lens.archiveRequirement, CameraRawLensBlurSettings.opticalModelArchiveVersion)
    let blurred = try CameraRawLensBlur.render(original, settings: lens)
    XCTAssertNotEqual(blurred.pixel(x: 154, y: 67), original.pixel(x: 154, y: 67))
    XCTAssertEqual(blurred.pixel(x: 223, y: 67), original.pixel(x: 223, y: 67))
    XCTAssertEqual(blurred.pixel(x: 154, y: 67).a.bitPattern, original.pixel(x: 154, y: 67).a.bitPattern)
    let focusedStroke = try RawBrushMask.Stroke(radius: 0.06, centerWeight: 1, flow: 1, density: 1, dabs: [dab])
    lens.refinements?.append(.init(mode: .focus, stroke: focusedStroke))
    let restored = try CameraRawLensBlur.render(original, settings: lens)
    XCTAssertEqual(restored.pixel(x: 154, y: 67), original.pixel(x: 154, y: 67))
    let value = try JSONSerialization.jsonObject(with: JSONEncoder().encode(lens))
    XCTAssertEqual(try CameraRawLensBlurSettings.decodeJSON(value), lens)
  }

  func testDepthRecipeSurvivesJSONAndAnEditableNativeArchive() throws {
    let source = try chart()
    var settings = CameraRawSettings()
    var lens = try recipe()
    XCTAssertEqual(lens.highlightBoost, 50)
    // Recipes saved with zero boost must retain that value after a default change.
    lens.highlightBoost = 0
    lens.opticalModel = nil
    settings.lensBlur = lens
    let bytes = try JSONEncoder().encode(settings)
    XCTAssertEqual(try CameraRawSettings.decodeJSON(bytes), settings)
    XCTAssertNil(try CameraRawSettings.decodeJSON(Data("{\"sharpenAmount\":20}".utf8)).lensBlur)

    var filter = RasterFilter(.cameraRaw)
    filter.cameraRaw = settings
    var doc = try CraftDocument(width: source.width, height: source.height, depth: source.depth)
    doc.layers[0].content = .raster(source)
    let archivedSource = try NativeArchive.encodeChunked(doc)
    doc.layers[0].smartObject = try SmartObject(fileName: "Owned depth chart.photato", mediaType: "application/vnd.photato.document",
      data: archivedSource, width: source.width, height: source.height)
    var stack = SmartFilterStack()
    stack.filters = [SmartFilter(filter: filter)]
    doc.layers[0].smartFilters = stack
    XCTAssertEqual(doc.minimumArchiveVersion, CameraRawLensBlurSettings.archiveVersion)
    let revived = try NativeArchive.decode(NativeArchive.encodeChunked(doc))
    XCTAssertEqual(revived.layers[0].smartFilters?.filters.first?.filter.cameraRaw?.lensBlur, lens)
    XCTAssertEqual(try CameraRawEngine.develop(source, settings: settings),
      try CameraRawEngine.develop(source, settings: XCTUnwrap(revived.layers[0].smartFilters?.filters.first?.filter.cameraRaw)))

    let stroke = try RawBrushMask.Stroke(radius: 0.15, centerWeight: 0.5, flow: 0.8, density: 0.9,
      dabs: [.init(point: PathPoint(0.5, 0.75), samplesColor: true)])
    var refined = lens
    refined.refinements = [.init(mode: .focus, stroke: stroke)]
    settings.lensBlur = refined
    filter.cameraRaw = settings
    stack.filters = [SmartFilter(filter: filter)]
    doc.layers[0].smartFilters = stack
    XCTAssertEqual(doc.minimumArchiveVersion, CameraRawLensBlurSettings.refinementArchiveVersion)
    let reopened = try NativeArchive.decode(NativeArchive.encodeChunked(doc))
    let restored = try XCTUnwrap(reopened.layers[0].smartFilters?.filters.first?.filter.cameraRaw)
    XCTAssertEqual(restored.lensBlur, refined)
    let expected = try CameraRawEngine.develop(source, settings: settings)
    let result = try CameraRawEngine.developPaged(source, settings: restored)
    XCTAssertEqual(try result.rgbaData(depth: .u16), try expected.rgbaData(depth: .u16))

    refined.opticalModel = .nonlinearDefocus
    settings.lensBlur = refined
    filter.cameraRaw = settings
    stack.filters = [SmartFilter(filter: filter)]
    doc.layers[0].smartFilters = stack
    XCTAssertEqual(doc.minimumArchiveVersion, CameraRawLensBlurSettings.opticalModelArchiveVersion)
    let revised = try NativeArchive.decode(NativeArchive.encodeChunked(doc))
    XCTAssertEqual(revised.layers[0].smartFilters?.filters.first?.filter.cameraRaw?.lensBlur, refined)
  }

  func testNonlinearDefocusNarrowsTheApertureAndOldJSONRetainsItsAppearance() throws {
    let width = 960, height = 64
    let centerX = width / 2, centerY = height / 2
    var source = try Surface(width: width, height: height, depth: .u16, fill: Pixel(0, 0, 0, 1))
    source.setPixel(x: centerX, y: centerY, Pixel(1, 1, 1, 1))
    let depth = try CameraRawDepthMap(width: 1, height: 1, source: .embedded, depth: [1])
    var settings = CameraRawLensBlurSettings(depth: depth)
    settings.amount = 100
    settings.highlightBoost = 0
    XCTAssertEqual(settings.opticalModel, .nonlinearDefocus)
    let revised = try CameraRawLensBlur.render(source, settings: settings)

    let current = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(settings)) as? [String: Any])
    XCTAssertEqual(try CameraRawLensBlurSettings.decodeJSON(current), settings)
    var historical = current
    historical.removeValue(forKey: "opticalModel")
    let oldSettings = try CameraRawLensBlurSettings.decodeJSON(historical)
    XCTAssertNil(oldSettings.opticalModel)
    XCTAssertEqual(oldSettings.archiveRequirement, CameraRawLensBlurSettings.archiveVersion)
    let former = try CameraRawLensBlur.render(source, settings: oldSettings)

    func maximumReach(_ raster: Surface) -> Double {
      var reach = 0.0
      for y in 0..<height {
        for x in (centerX - 28)...(centerX + 28) where raster.pixel(x: x, y: y).r > 0 {
          reach = max(reach, hypot(Double(x - centerX), Double(y - centerY)))
        }
      }
      return reach
    }
    XCTAssertGreaterThan(maximumReach(former), 20)
    XCTAssertGreaterThan(maximumReach(revised), 10)
    XCTAssertLessThan(maximumReach(revised), 15)
    XCTAssertEqual(try CameraRawLensBlurTransfer(settings).applying(to: oldSettings) { depth }, settings)
  }
}
