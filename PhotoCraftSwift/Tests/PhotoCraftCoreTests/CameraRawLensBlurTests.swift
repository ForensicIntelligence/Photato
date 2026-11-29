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

  func testDepthRecipeSurvivesJSONAndAnEditableNativeArchive() throws {
    let source = try chart()
    var settings = CameraRawSettings()
    let lens = try recipe()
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
  }
}
