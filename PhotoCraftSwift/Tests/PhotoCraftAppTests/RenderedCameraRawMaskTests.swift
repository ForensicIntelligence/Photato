@testable import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class RenderedCameraRawMaskTests: XCTestCase {
  private func reference(_ name: String) throws -> Data {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/Raw/camera-raw-filter-mask-\(name)")
    return try Data(contentsOf: fixture)
  }

  private func raster(_ document: CraftDocument) throws -> Surface {
    let layer = try XCTUnwrap(document.layers.first)
    guard case .raster(let pixels) = layer.content else { throw CraftError.invalid("Raster layer required.") }
    return pixels
  }

  func testRenderedCameraRawReadsAdobeMasksAndPreservesPixelsOutsideCoverage() throws {
    let input = try RasterIO.read(reference("source.png"))
    let photoshop = try raster(RasterIO.read(reference("adobe.png")))
    let original = try raster(input)
    XCTAssertEqual(original.depth, .u8)
    let settings = try CameraRawXMP.read(reference("gradient.xmp"))
    let mask = try XCTUnwrap(settings.renderedMasks?.first)
    XCTAssertEqual(settings.renderedMasks?.count, 1)
    XCTAssertEqual(mask[.exposure], 1)
    XCTAssertEqual(mask.full, PathPoint(0.460826, 0.026591))
    XCTAssertEqual(mask.zero, PathPoint(0.460826, 0.290598))
    XCTAssertEqual(try CameraRawSettings.decodeJSON(JSONEncoder().encode(settings)), settings)
    XCTAssertEqual(try CameraRawXMP.read(CameraRawXMP.write(settings)).renderedMasks, settings.renderedMasks)

    let native = try CameraRawEngine.develop(original, settings: settings)
    XCTAssertGreaterThan(native.pixel(x: 112, y: 8).r, original.pixel(x: 112, y: 8).r)
    XCTAssertGreaterThan(photoshop.pixel(x: 112, y: 8).r, original.pixel(x: 112, y: 8).r)
    let unaffected = IntRect(x: 0, y: 128, width: original.width, height: original.height - 128)
    XCTAssertEqual(try native.cropped(to: unaffected), try original.cropped(to: unaffected))

    let baseline = try RawLinearMaskRenderer.develop(original, masks: [mask], maximumPixels: Surface.maxPixels)
    let oldError = codeError(baseline, versus: photoshop, scale: 255, rows: 0..<128)
    let newError = codeError(native, versus: photoshop, scale: 255, rows: 0..<128)
    print("Adobe RGB/8 gradient exposure: stock \(oldError), calibrated \(newError)")
    XCTAssertLessThan(newError.total, oldError.total / 3)
    XCTAssertLessThanOrEqual(newError.maximum, 6)
  }

  func testRenderedExposureImprovesSignedAndHeldOutRGB16Reference() throws {
    let original = try raster(RasterIO.read(reference("calibration-16-source.png")))
    XCTAssertEqual(original.depth, .u16)
    var settings = try CameraRawXMP.read(reference("calibration-16-full.xmp"))
    var mask = try XCTUnwrap(settings.renderedMasks?.first)

    for (name, exposure): (String, Float) in [("Minus-1", -1), ("Plus-1", 1), ("Plus-Quarter", 0.25)] {
      let adobe = try raster(RasterIO.read(reference("calibration-16-\(name).png")))
      XCTAssertEqual(adobe.depth, .u16)
      mask[.exposure] = exposure
      settings.renderedMasks = [mask]
      let baseline = try RawLinearMaskRenderer.develop(original, masks: [mask], maximumPixels: Surface.maxPixels)
      let native = try CameraRawEngine.develop(original, settings: settings)
      let gray = 0..<128
      let color = 128..<original.height
      let oldGray = codeError(baseline, versus: adobe, scale: 65_535, rows: gray)
      let newGray = codeError(native, versus: adobe, scale: 65_535, rows: gray)
      let oldColor = codeError(baseline, versus: adobe, scale: 65_535, rows: color)
      let newColor = codeError(native, versus: adobe, scale: 65_535, rows: color)
      print("Adobe RGB/16 \(name): stock gray \(oldGray), calibrated gray \(newGray), stock color \(oldColor), calibrated color \(newColor)")
      XCTAssertLessThan(newGray.total, oldGray.total / 3, name)
      XCTAssertLessThan(newColor.total, oldColor.total * 3 / 4, name)
    }
  }

  func testRenderedExposureKeepsSixteenBitRoundingAcrossArchitectures() {
    let cases: [(SIMD3<UInt16>, Float, Float, SIMD3<UInt16>)] = [
      (SIMD3(26586, 11796, 41287), -1, 230, SIMD3(17529, 6938, 28893)),
      (SIMD3(37412, 11796, 41287), 1, 142, SIMD3(46201, 16257, 48788)),
      (SIMD3(55413, 11796, 41287), 0.25, 166, SIMD3(57604, 13816, 43484)),
      (SIMD3(3331, 11796, 41287), 4, 124, SIMD3(24423, 30517, 63477)),
      (SIMD3(12300, 11796, 41287), -2, 11, SIMD3(11729, 11293, 40050)),
      (SIMD3(15054, 11796, 41287), 8, 50, SIMD3(34080, 26290, 59812))
    ]
    for (input, exposure, weight, expected) in cases {
      let pixel = Pixel(Float(input.x) / 65_535, Float(input.y) / 65_535, Float(input.z) / 65_535)
      let result = RenderedCameraRawExposure.apply(pixel, stops: exposure * weight / 256).rgb
      let codes = SIMD3(UInt16((result.x * 65_535).rounded()), UInt16((result.y * 65_535).rounded()),
        UInt16((result.z * 65_535).rounded()))
      XCTAssertEqual(codes, expected)
    }
  }

  private func codeError(_ actual: Surface, versus reference: Surface, scale: Float, rows: Range<Int>)
    -> (total: Int, maximum: Int, different: Int) {
    var total = 0, maximum = 0, differing = 0
    for y in rows {
      for x in 0..<actual.width {
        let a = actual.pixel(x: x, y: y).rgb
        let b = reference.pixel(x: x, y: y).rgb
        for channel in 0..<3 {
          let error = abs(Int((a[channel] * scale).rounded()) - Int((b[channel] * scale).rounded()))
          total += error
          maximum = max(maximum, error)
          if error != 0 { differing += 1 }
        }
      }
    }
    return (total, maximum, differing)
  }

  @MainActor func testRenderedMaskFilterKeepsLayerCoordinatesHistoryAndSmartFilterRecipe() async throws {
    var original = try RasterIO.read(reference("source.png"))
    let settings = try CameraRawXMP.read(reference("gradient.xmp"))
    original.width += 10
    original.layers[0].x = 10
    let id = original.layers[0].id
    var filter = RasterFilter(.cameraRaw)
    filter.cameraRaw = settings
    let workspace = CameraRawWorkspace()
    defer { workspace.close() }
    await workspace.prepare(document: original, draft: FilterDraft(id: id, filter: RasterFilter(.cameraRaw)))
    XCTAssertTrue(workspace.ready)
    XCTAssertEqual(workspace.guideLayout?.width, 512)
    XCTAssertEqual(workspace.image?.width, 512)
    var recipe = workspace.maskRecipe
    recipe.localMasks = settings.renderedMasks
    workspace.changeMaskRecipe(recipe)
    await workspace.task?.value
    XCTAssertTrue(workspace.ready)
    XCTAssertEqual(workspace.settings.renderedMasks, settings.renderedMasks)
    workspace.undo()
    await workspace.task?.value
    XCTAssertNil(workspace.settings.renderedMasks)
    workspace.redo()
    await workspace.task?.value
    XCTAssertEqual(workspace.settings.renderedMasks, settings.renderedMasks)

    var expected = original
    try Command.applyFilter(id, filter).apply(to: &expected)
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings))
      let params: [String: Any] = ["layerID": id.uuidString, "filter": ["kind": "cameraRaw", "cameraRaw": json]]
      let applied = try await helper.edit(service, shared, "filter.apply", params)
      XCTAssertEqual(applied, 200)
      XCTAssertEqual(shared.store.document, expected)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }

    var smart = original
    try SmartObjectIO.convert(in: smart, selected: [id]).apply(to: &smart)
    try Command.applyFilter(try XCTUnwrap(smart.activeLayerID), filter).apply(to: &smart)
    XCTAssertEqual(smart.layers.first?.smartFilters?.filters.first?.filter.cameraRaw?.renderedMasks, settings.renderedMasks)
    XCTAssertEqual(smart.minimumArchiveVersion, CameraRawSettings.localMaskArchiveVersion)
    XCTAssertEqual(try NativeArchive.decode(NativeArchive.encodeChunked(smart)), smart)
  }
}
