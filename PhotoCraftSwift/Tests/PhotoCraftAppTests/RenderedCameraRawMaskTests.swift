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

  private func localEffectsReference(_ file: String) throws -> Data {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    return try Data(contentsOf: root.appendingPathComponent("docs/reference/camera-raw-local-effects-878")
      .appendingPathComponent(file))
  }

  private func sharpnessReference(_ file: String, directory: String = "camera-raw-local-sharpness-881") throws -> Data {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    return try Data(contentsOf: root.appendingPathComponent("docs/reference").appendingPathComponent(directory)
      .appendingPathComponent(file))
  }

  @MainActor func testLocalSharpnessUsesSignedDetailInWorkspaceAndHTTP() async throws {
    let original = try RasterIO.read(sharpnessReference("Owned-Masked-Detail.png"))
    let source = try raster(original)
    let positive = try CameraRawXMP.read(sharpnessReference("Proposed-Local-Sharpness-Plus50.xmp"))
    let neutral = try CameraRawXMP.read(sharpnessReference("Adobe-Local-Sharpness-Minus50.xmp"))
    let negative = try CameraRawXMP.read(sharpnessReference("Proposed-Local-Sharpness-Minus75.xmp"))
    let positiveMask = try XCTUnwrap(positive.renderedMasks?.first)
    let negativeMask = try XCTUnwrap(negative.renderedMasks?.first)
    XCTAssertEqual(positiveMask[.sharpness], 50)
    XCTAssertEqual(try XCTUnwrap(neutral.renderedMasks?.first)[.sharpness], -50)
    XCTAssertEqual(negativeMask[.sharpness], -75)
    XCTAssertEqual(try CameraRawXMP.read(CameraRawXMP.writeRenderedPreset(negative)).renderedMasks, [negativeMask])

    let sharpened = try CameraRawEngine.develop(source, settings: positive)
    let softened = try CameraRawEngine.develop(source, settings: negative)
    func edge(_ image: Surface) -> Float { image.pixel(x: 56, y: 80).r - image.pixel(x: 54, y: 80).r }
    XCTAssertGreaterThan(edge(sharpened), edge(source))
    XCTAssertLessThan(edge(softened), edge(source))
    XCTAssertEqual(try CameraRawEngine.develop(source, settings: neutral), source)
    let uncovered = IntRect(x: 0, y: 278, width: source.width, height: source.height - 278)
    XCTAssertEqual(try sharpened.cropped(to: uncovered), try source.cropped(to: uncovered))
    XCTAssertEqual(try softened.cropped(to: uncovered), try source.cropped(to: uncovered))

    var detail = positive
    detail.sharpenRadius = 2.5
    let wider = try CameraRawEngine.develop(source, settings: detail)
    XCTAssertNotEqual(wider, sharpened)
    detail.sharpenDetail = 100
    let moreDetail = try CameraRawEngine.develop(source, settings: detail)
    XCTAssertNotEqual(moreDetail, wider)
    detail.sharpenMasking = 90
    XCTAssertNotEqual(try CameraRawEngine.develop(source, settings: detail), moreDetail)
    detail.renderedMasks = nil
    let floatSource = try source.converted(to: .f32)
    for image in [floatSource, try floatSource.interpretingSamples(as: .linearRGB)] {
      for mask in [positiveMask, negativeMask] {
        let field = try CameraRawLocalSharpness(masks: [mask], width: image.width, height: image.height,
          globalAmount: detail.sharpenAmount, luminance: nil, color: nil)
        var masked = detail
        masked.renderedMasks = [mask]
        let dense = try CameraRawEngine.develop(image, settings: masked)
        let paged = try CameraRawEngine.developPaged(image, settings: detail, localSharpness: field)
        XCTAssertEqual(try paged.rgbaData(depth: .f32, colorEncoding: image.colorEncoding),
          try dense.rgbaData(depth: .f32, colorEncoding: image.colorEncoding))
        XCTAssertEqual(try paged.cropped(to: uncovered), try image.cropped(to: uncovered))
      }
    }

    var combined = positive
    var mixed = positiveMask
    mixed[.exposure] = 0.25
    combined.renderedMasks = [mixed]
    mixed[.sharpness] = 0
    var exposureOnly = combined
    exposureOnly.renderedMasks = [mixed]
    XCTAssertNotEqual(try CameraRawEngine.develop(source, settings: combined),
      try CameraRawEngine.develop(source, settings: exposureOnly))

    let id = original.layers[0].id
    let workspace = CameraRawWorkspace()
    defer { workspace.close() }
    var filter = RasterFilter(.cameraRaw)
    await workspace.prepare(document: original, draft: FilterDraft(id: id, filter: filter))
    workspace.change(negative)
    await workspace.task?.value
    XCTAssertTrue(workspace.ready)
    XCTAssertEqual(workspace.settings, negative)
    filter.cameraRaw = workspace.settings
    var expected = original
    try Command.applyFilter(id, filter).apply(to: &expected)

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(negative))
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
    XCTAssertEqual(smart.minimumArchiveVersion, RawLocalMask.localSharpnessArchiveVersion)
    XCTAssertEqual(try NativeArchive.decode(NativeArchive.encode(smart)), smart)
  }

  func testGlobalSharpeningApproachesAdobeAmountReferences() throws {
    let source = try raster(RasterIO.read(sharpnessReference("Owned-Masked-Detail.png")))
    let cases: [(amount: Float, meanLimit: Double, peakLimit: Int)] = [
      (30, 0.55, 11), (60, 0.75, 12), (100, 1.15, 16)
    ]
    for test in cases {
      let label = "Global\(Int(test.amount))"
      let adobe = try raster(RasterIO.read(sharpnessReference("Adobe-Local-Sharpness-\(label).png")))
      var settings = CameraRawSettings()
      settings.sharpenAmount = test.amount
      let actual = try CameraRawEngine.develop(source, settings: settings)
      let error = codeError(actual, versus: adobe, scale: 255, rows: 0..<source.height)
      let mean = Double(error.total) / Double(source.width * source.height * 3)
      XCTAssertLessThanOrEqual(mean, test.meanLimit, label)
      XCTAssertLessThanOrEqual(error.maximum, test.peakLimit, label)
      let paged = try CameraRawEngine.developPaged(source, settings: settings)
      XCTAssertEqual(try paged.rgbaData(depth: .u8), try actual.rgbaData(depth: .u8), label)
    }
  }

  func testSharpenMaskingMatchesIndependentAdobeReferences() throws {
    let source = try raster(RasterIO.read(sharpnessReference("Owned-Masked-Detail.png")))
    let cases: [(masking: Float, meanLimit: Double, peakLimit: Int)] = [
      (40, 1.10, 28), (75, 0.92, 22)
    ]
    for test in cases {
      let label = "Masking\(Int(test.masking))"
      let reference = "Owned-Masked-Detail-Adobe-Detail25-Radius10-\(label).png"
      let adobe = try raster(RasterIO.read(sharpnessReference(reference, directory: "camera-raw-sharpen-masking-883")))
      var settings = CameraRawSettings()
      settings.sharpenAmount = 60
      settings.sharpenMasking = test.masking
      let actual = try CameraRawEngine.develop(source, settings: settings)
      let error = codeError(actual, versus: adobe, scale: 255, rows: 0..<source.height)
      let mean = Double(error.total) / Double(source.width * source.height * 3)
      XCTAssertLessThanOrEqual(mean, test.meanLimit, label)
      XCTAssertLessThanOrEqual(error.maximum, test.peakLimit, label)
      let paged = try CameraRawEngine.developPaged(source, settings: settings)
      XCTAssertEqual(try paged.rgbaData(depth: .u8), try actual.rgbaData(depth: .u8), label)
    }
  }

  func testSharpenRadiusMatchesMeasuredAdobeEdgeWidth() throws {
    let source = try raster(RasterIO.read(sharpnessReference("Owned-Global-Detail-Holdout.png",
      directory: "camera-raw-global-sharpness-882")))
    let cases: [(detail: Float, masking: Float, meanLimit: Double, peakLimit: Int)] = [
      (25, 0, 1.06, 22), (60, 0, 1.27, 25), (60, 20, 1.25, 32), (60, 40, 1.04, 43)
    ]
    for test in cases {
      let label = "Detail\(Int(test.detail))-Radius14-Masking\(Int(test.masking))"
      let fixture = "Owned-Global-Detail-Holdout-Adobe-\(label).png"
      let directory = test.masking == 40 ? "camera-raw-global-sharpness-882" : "camera-raw-sharpen-masking-883"
      let adobe = try raster(RasterIO.read(sharpnessReference(fixture, directory: directory)))
      var settings = CameraRawSettings()
      settings.sharpenAmount = 60
      settings.sharpenRadius = 1.4
      settings.sharpenDetail = test.detail
      settings.sharpenMasking = test.masking
      let actual = try CameraRawEngine.develop(source, settings: settings)
      let error = codeError(actual, versus: adobe, scale: 255, rows: 0..<source.height)
      let mean = Double(error.total) / Double(source.width * source.height * 3)
      XCTAssertLessThanOrEqual(mean, test.meanLimit, label)
      XCTAssertLessThanOrEqual(error.maximum, test.peakLimit, label)
      let paged = try CameraRawEngine.developPaged(source, settings: settings)
      XCTAssertEqual(try paged.rgbaData(depth: .u8), try actual.rgbaData(depth: .u8), label)

      let highDepth = try source.converted(to: .u16)
      XCTAssertEqual(try CameraRawEngine.developPaged(highDepth, settings: settings).rgbaData(depth: .u16),
        try CameraRawEngine.develop(highDepth, settings: settings).rgbaData(depth: .u16), label)
    }
  }

  func testSharpenRadiusMatchesIndependentMinimumAndMaximumReferences() throws {
    let source = try raster(RasterIO.read(sharpnessReference("Owned-Masked-Detail.png")))
    let cases: [(radius: Float, name: String, meanLimit: Double, peakLimit: Int)] = [
      (0.5, "Radius05-Detail25-Masking0-Original", 0.60, 17),
      (2.5, "Radius25-Detail25-Masking0-Original", 1.46, 21),
      (3, "Radius30-Detail25-Masking0-Original", 2.05, 25)
    ]
    for test in cases {
      let directory = "camera-raw-sharpen-radius-884"
      let settings = try CameraRawXMP.read(sharpnessReference("\(test.name).xmp", directory: directory))
      let adobe = try raster(RasterIO.read(sharpnessReference("Owned-Masked-Detail-Adobe-\(test.name).png",
        directory: directory)))
      XCTAssertEqual(settings.sharpenRadius, test.radius)
      let actual = try CameraRawEngine.develop(source, settings: settings)
      let error = codeError(actual, versus: adobe, scale: 255, rows: 0..<source.height)
      let mean = Double(error.total) / Double(source.width * source.height * 3)
      XCTAssertLessThanOrEqual(mean, test.meanLimit, test.name)
      XCTAssertLessThanOrEqual(error.maximum, test.peakLimit, test.name)
      let paged = try CameraRawEngine.developPaged(source, settings: settings)
      XCTAssertEqual(try paged.rgbaData(depth: .u8), try actual.rgbaData(depth: .u8), test.name)
    }
  }

  func testPositiveLocalSharpeningRetainsItsCalibratedWideRadius() throws {
    let source = try raster(RasterIO.read(sharpnessReference("Owned-Masked-Detail.png")))
    var settings = try CameraRawXMP.read(sharpnessReference("Local-Positive50-Radius25.xmp",
      directory: "camera-raw-sharpen-radius-884"))
    let adobe = try raster(RasterIO.read(sharpnessReference("Adobe-Local-Sharpness-Plus50-Radius25.png")))
    let actual = try CameraRawEngine.develop(source, settings: settings)
    let covered = 0..<195
    let error = codeError(actual, versus: adobe, scale: 255, rows: covered)
    XCTAssertLessThanOrEqual(Double(error.total) / Double(source.width * covered.count * 3), 0.62)
    XCTAssertLessThanOrEqual(error.maximum, 12)

    let masks = try XCTUnwrap(settings.renderedMasks)
    settings.renderedMasks = nil
    settings.sharpenAmount = 60
    let local = try XCTUnwrap(CameraRawLocalSharpness(masks: masks, width: source.width, height: source.height,
      globalAmount: settings.sharpenAmount, luminance: nil, color: nil))
    let mixed = try CameraRawEngine.develop(source, settings: settings, localSharpness: local,
      maximumPixels: RasterFilterEngine.maximumPixels)
    let paged = try CameraRawEngine.developPaged(source, settings: settings, localSharpness: local)
    XCTAssertEqual(try paged.rgbaData(depth: .u8), try mixed.rgbaData(depth: .u8))
    let global = try CameraRawEngine.develop(source, settings: settings)
    let outside = IntRect(x: 0, y: 278, width: source.width, height: source.height - 278)
    XCTAssertEqual(try mixed.cropped(to: outside), try global.cropped(to: outside))
    XCTAssertNotEqual(try mixed.rgbaData(depth: .u8), try global.rgbaData(depth: .u8))
  }

  func testLocalSharpnessSuppressesGlobalGainAdditively() throws {
    let source = try raster(RasterIO.read(sharpnessReference("Owned-Masked-Detail.png"))).converted(to: .u16)
    func render(_ suffix: String) throws -> Surface {
      let settings = try CameraRawXMP.read(sharpnessReference("Proposed-Local-Sharpness-\(suffix).xmp"))
      return try CameraRawEngine.develop(source, settings: settings)
    }
    let global = try render("Global60")
    let initial = try render("Minus10-Global60")
    let half = try render("Minus25-Global60")
    let removed = try render("Minus50-Global60")
    let doubled = try render("Minus10Twin-Global60")
    func edge(_ image: Surface) -> Float { image.pixel(x: 56, y: 80).r - image.pixel(x: 54, y: 80).r }
    let base = edge(source)
    let increment = edge(global) - base
    XCTAssertGreaterThan(increment, 0.01)
    XCTAssertEqual((edge(initial) - base) / increment, 0.8, accuracy: 0.002)
    XCTAssertEqual((edge(doubled) - base) / increment, 0.6, accuracy: 0.002)
    XCTAssertEqual((edge(half) - base) / increment, 0.5, accuracy: 0.002)
    XCTAssertEqual(edge(removed), base)
    let whollyCovered = IntRect(x: 0, y: 0, width: source.width, height: 195)
    let whollyOutside = IntRect(x: 0, y: 278, width: source.width, height: source.height - 278)
    XCTAssertEqual(try removed.cropped(to: whollyCovered), try source.cropped(to: whollyCovered))
    XCTAssertEqual(try removed.cropped(to: whollyOutside), try global.cropped(to: whollyOutside))
  }

  func testPagedLocalSharpnessKeepsUnchangedTilesImplicit() throws {
    var original = try Surface(width: 512, height: 256, depth: .u16, fill: Pixel(0.32, 0.32, 0.32, 0.72))
    original.setPixel(x: 447, y: 96, Pixel(0.64, 0.64, 0.64, 0.72))
    let mask = RawLocalMask(name: "Soften right edge", full: PathPoint(0.85, 0.5), zero: PathPoint(0.8, 0.5),
      adjustments: ["sharpness": -75])
    let field = try CameraRawLocalSharpness(masks: [mask], width: original.width,
      height: original.height, globalAmount: 0, luminance: nil, color: nil)
    let result = try CameraRawEngine.developPaged(original, settings: .init(), localSharpness: field)
    XCTAssertLessThan(result.tileCount, 6)
    XCTAssertLessThan(result.pixel(x: 447, y: 96).r, original.pixel(x: 447, y: 96).r)
    let outside = IntRect(x: 0, y: 0, width: 384, height: original.height)
    XCTAssertEqual(try result.cropped(to: outside), try original.cropped(to: outside))
  }

  @MainActor func testRawLocalSharpnessKeepsOriginalAndNegotiatesArchive() async throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/Raw/synthetic-bayer.dng")
    let input = try Data(contentsOf: fixture)
    let original = try RawSourceIO.open(input, fileName: "Owned sensor.dng")
    let id = try XCTUnwrap(original.activeLayerID)
    let base = try XCTUnwrap(original.layers[0].smartObject?.rawDevelopment)
    let settings = try CameraRawXMP.read(sharpnessReference("Proposed-Local-Sharpness-Minus50-Global60.xmp"), into: base)
    let masks = try XCTUnwrap(settings.localMasks)
    XCTAssertEqual(try XCTUnwrap(masks.first)[.sharpness], -50)
    XCTAssertEqual(settings.adjustments.sharpenAmount, 60)
    XCTAssertEqual(try CameraRawXMP.read(CameraRawXMP.write(settings), into: base).localMasks, masks)
    var expected = original
    try RawSourceIO.command(in: original, layerID: id, settings: settings).apply(to: &expected)
    XCTAssertNotEqual(expected.layers[0].content, original.layers[0].content)
    var globalOnlySettings = settings
    globalOnlySettings.localMasks = nil
    var globalOnly = original
    try RawSourceIO.command(in: original, layerID: id, settings: globalOnlySettings).apply(to: &globalOnly)
    XCTAssertNotEqual(expected.layers[0].content, globalOnly.layers[0].content)
    XCTAssertEqual(expected.layers[0].smartObject?.data, input)
    XCTAssertEqual(expected.minimumArchiveVersion, RawLocalMask.localSharpnessArchiveVersion)

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      service.setDocumentTransfersEnabled(true)
      try service.share(shared)
      let shareID = try XCTUnwrap(service.shares.first?.id)
      let path = "/v1/documents/\(shareID)/file.photato"
      let settingsJSON = try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings))
      let applied = try await helper.edit(service, shared, "raw.develop",
        ["layerID": id.uuidString, "settings": settingsJSON], timeout: 20)
      XCTAssertEqual(applied, 200)
      XCTAssertEqual(shared.store.document, expected)
      let old = try await helper.request(service, path: path,
        headers: ["X-Photato-Archive-Version": String(RawLocalMask.spatialEffectsArchiveVersion)])
      XCTAssertEqual(old.0.statusCode, 422)
      let saved = try await helper.request(service, path: path,
        headers: ["X-Photato-Archive-Version": String(RawLocalMask.localSharpnessArchiveVersion)])
      XCTAssertEqual(saved.0.statusCode, 200)
      XCTAssertEqual(try NativeArchive.decode(saved.1), expected)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }

  @MainActor func testAdobeLocalSpatialEffectsRenderInWorkspaceAndHTTP() async throws {
    let input = try RasterIO.read(localEffectsReference("Owned-Local-Effects.png"))
    let source = try raster(input)
    let adobe = try raster(RasterIO.read(localEffectsReference("Adobe-Local-Effects.png")))
    let adobeIdentity = try raster(RasterIO.read(localEffectsReference("Adobe-Local-Effects-Identity.png")))
    let xmp = try localEffectsReference("Adobe-Local-Effects.xmp")
    let settings = try CameraRawXMP.read(xmp)
    let mask = try XCTUnwrap(settings.renderedMasks?.first)
    XCTAssertEqual(settings.renderedMasks?.count, 1)
    XCTAssertEqual(mask[.texture], 24, accuracy: 0.0001)
    XCTAssertEqual(mask[.clarity], -31, accuracy: 0.0001)
    XCTAssertEqual(mask[.dehaze], 47, accuracy: 0.0001)
    XCTAssertEqual(mask.full, PathPoint(0.492877, 0.333333))
    XCTAssertEqual(mask.zero, PathPoint(0.492877, 0.707265))
    let opaque = String(decoding: xmp, as: UTF8.self)
      .replacingOccurrences(of: "LocalGrain=\"0\"", with: "LocalGrain=\"0.5\"")
    XCTAssertTrue(try CameraRawXMP.read(Data(opaque.utf8)).renderedMasks?.isEmpty ?? true)

    let id = input.layers[0].id
    let workspace = CameraRawWorkspace()
    defer { workspace.close() }
    await workspace.prepare(document: input, draft: FilterDraft(id: id, filter: RasterFilter(.cameraRaw)))
    var recipe = workspace.maskRecipe
    recipe.localMasks = [mask]
    workspace.changeMaskRecipe(recipe)
    await workspace.task?.value
    XCTAssertTrue(workspace.ready)
    XCTAssertEqual(workspace.settings.renderedMasks, [mask])
    let preset = try CameraRawXMP.writeRenderedPreset(workspace.settings)
    let reimported = try XCTUnwrap(CameraRawXMP.read(preset).renderedMasks?.first)
    XCTAssertEqual(reimported.adjustments, mask.adjustments)
    XCTAssertEqual(reimported.full, mask.full)
    XCTAssertEqual(reimported.zero, mask.zero)

    var filter = RasterFilter(.cameraRaw)
    filter.cameraRaw = workspace.settings
    var expected = input
    try Command.applyFilter(id, filter).apply(to: &expected)
    let edited = try raster(expected)
    let untouched = IntRect(x: 0, y: 184, width: source.width, height: source.height - 184)
    XCTAssertEqual(try edited.cropped(to: untouched), try source.cropped(to: untouched))
    for rows in [0..<85, 86..<181, 184..<source.height] {
      let nativeChange = codeError(edited, versus: source, scale: 255, rows: rows)
      let adobeChange = codeError(adobe, versus: adobeIdentity, scale: 255, rows: rows)
      let residual = codeError(edited, versus: adobe, scale: 255, rows: rows)
      let count = Double(rows.count * source.width * 3)
      print("Local effects rows \(rows): native ΔMAE \(Double(nativeChange.total) / count), Adobe ΔMAE \(Double(adobeChange.total) / count), difference MAE \(Double(residual.total) / count), peak \(residual.maximum), different \(residual.different)")
      if rows.upperBound <= 181 {
        XCTAssertGreaterThan(nativeChange.different, 0)
        XCTAssertGreaterThan(adobeChange.different, 0)
      } else {
        XCTAssertEqual(nativeChange.different, 0)
      }
    }
    for field in [RawLocalMask.Adjustment.texture, .clarity, .dehaze] {
      var isolated = mask
      isolated.adjustments = [field.rawValue: mask[field]]
      var isolatedSettings = CameraRawSettings()
      isolatedSettings.renderedMasks = [isolated]
      let result = try CameraRawEngine.develop(source, settings: isolatedSettings)
      XCTAssertGreaterThan(codeError(result, versus: source, scale: 255, rows: 0..<85).different, 0, field.title)
    }

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: input)
      try service.share(shared)
      let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(workspace.settings))
      let params: [String: Any] = ["layerID": id.uuidString, "filter": ["kind": "cameraRaw", "cameraRaw": json]]
      let applied = try await helper.edit(service, shared, "filter.apply", params)
      XCTAssertEqual(applied, 200)
      XCTAssertEqual(shared.store.document, expected)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, input)
    }

    var smart = input
    try SmartObjectIO.convert(in: smart, selected: [id]).apply(to: &smart)
    try Command.applyFilter(try XCTUnwrap(smart.activeLayerID), filter).apply(to: &smart)
    XCTAssertEqual(smart.layers.first?.smartFilters?.filters.first?.filter.cameraRaw?.renderedMasks, [mask])
    XCTAssertEqual(smart.minimumArchiveVersion, RawLocalMask.spatialEffectsArchiveVersion)
    XCTAssertEqual(try NativeArchive.decode(NativeArchive.encode(smart)), smart)
  }

  @MainActor func testRawLocalSpatialEffectsPreserveSensorAndNegotiateNativeArchive() async throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/Raw/synthetic-bayer.dng")
    let originalData = try Data(contentsOf: fixture)
    let original = try RawSourceIO.open(originalData, fileName: "Owned sensor.dng")
    let id = try XCTUnwrap(original.activeLayerID)
    let base = try XCTUnwrap(original.layers.first?.smartObject?.rawDevelopment)
    let settings = try CameraRawXMP.read(localEffectsReference("Adobe-Local-Effects.xmp"), into: base)
    let masks = try XCTUnwrap(settings.localMasks)
    XCTAssertEqual(masks.count, 1)
    XCTAssertTrue(try XCTUnwrap(masks.first).adjustments.keys.contains("dehaze"))
    XCTAssertEqual(try CameraRawXMP.read(CameraRawXMP.write(settings), into: base).localMasks, masks)

    var expected = original
    try RawSourceIO.command(in: original, layerID: id, settings: settings).apply(to: &expected)
    XCTAssertNotEqual(expected.layers[0].content, original.layers[0].content)
    XCTAssertEqual(expected.layers[0].smartObject?.data, originalData)
    XCTAssertEqual(expected.minimumArchiveVersion, RawLocalMask.spatialEffectsArchiveVersion)
    XCTAssertEqual(try NativeArchive.decode(NativeArchive.encode(expected)), expected)
    let encodedMasks = try JSONSerialization.jsonObject(with: JSONEncoder().encode(masks))
    var invalidMasks = try XCTUnwrap(encodedMasks as? [[String: Any]])
    invalidMasks[0]["adjustments"] = ["dehaze": 101]
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      service.setDocumentTransfersEnabled(true)
      try service.share(shared)
      let shareID = try XCTUnwrap(service.shares.first?.id)
      let filePath = "/v1/documents/\(shareID)/file.photato"
      let rejected = try await helper.edit(service, shared, "raw.develop",
        ["layerID": id.uuidString, "settings": ["localMasks": invalidMasks]])
      XCTAssertEqual(rejected, 400)
      XCTAssertEqual(shared.store.document, original)
      let applied = try await helper.edit(service, shared, "raw.develop",
        ["layerID": id.uuidString, "settings": ["localMasks": encodedMasks]], timeout: 20)
      XCTAssertEqual(applied, 200)
      XCTAssertEqual(shared.store.document, expected)
      let oldVersion = try await helper.request(service, path: filePath,
        headers: ["X-Photato-Archive-Version": String(RawDevelopment.automaticMaskFallbackArchiveVersion)])
      XCTAssertEqual(oldVersion.0.statusCode, 422)
      let supported = try await helper.request(service, path: filePath,
        headers: ["X-Photato-Archive-Version": String(RawLocalMask.spatialEffectsArchiveVersion)])
      XCTAssertEqual(supported.0.statusCode, 200)
      XCTAssertEqual(try NativeArchive.decode(supported.1), expected)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
      let redo = try await helper.edit(service, shared, "history.redo")
      XCTAssertEqual(redo, 200)
      XCTAssertEqual(shared.store.document, expected)
    }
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

  func testRenderedNegativeDehazeImprovesModerateAndStrongAdobeReferences() throws {
    try assertDehazeReferences([
      ("Owned-Dehaze-baseline.png", "Adobe-Dehaze-minus35.png", -35, 2.3, 11),
      ("Owned-Dehaze-baseline.png", "Adobe-Dehaze-minus80.png", -80, 3.0, 24),
      ("Owned-Dehaze-heldout-input.png", "Adobe-Dehaze-heldout-minus20.png", -20, 2.2, 8),
      ("Owned-Dehaze-heldout-input.png", "Adobe-Dehaze-heldout-minus60.png", -60, 3.9, 20),
      ("Owned-Dehaze-warm-heldout-input.png", "Adobe-Dehaze-warm-heldout-minus50.png", -50, 9.2, 21),
    ], checkpoint: 873)
  }

  func testRenderedPositiveDehazeImprovesPairedAndIndependentAdobeReferences() throws {
    try assertDehazeReferences([
      ("Owned-Dehaze-baseline.png", "Adobe-Dehaze-plus35.png", 35, 2.7, 14),
      ("Owned-Dehaze-baseline.png", "Adobe-Dehaze-plus80.png", 80, 7.1, 36),
      ("Owned-Dehaze-heldout-input.png", "Adobe-Dehaze-heldout-plus20.png", 20, 2.1, 12),
      ("Owned-Dehaze-heldout-input.png", "Adobe-Dehaze-heldout-plus60.png", 60, 7.8, 51),
      ("Owned-Dehaze-warm-heldout-input.png", "Adobe-Dehaze-warm-heldout-plus50.png", 50, 7.8, 36),
    ], checkpoint: 873)
    try assertDehazeReferences([
      ("Owned-Dehaze-context-cool.png", "Adobe-Dehaze-context-cool-plus50.png", 50, 6.2, 31),
      ("Owned-Dehaze-context-warm.png", "Adobe-Dehaze-context-warm-plus50.png", 50, 8.1, 27),
      ("Owned-Dehaze-daybreak-validation.png", "Adobe-Dehaze-daybreak-validation-plus45.png", 45, 6.1, 27),
      ("Owned-Dehaze-daybreak-validation.png", "Adobe-Dehaze-daybreak-validation-plus70.png", 70, 11.1, 72),
      ("Owned-Dehaze-lagoon-holdout.png", "Adobe-Dehaze-lagoon-holdout-plus65.png", 65, 8.9, 85),
    ], checkpoint: 877)
  }

  private func assertDehazeReferences(
    _ cases: [(source: String, reference: String, amount: Float, meanLimit: Double, peakLimit: Int)],
    checkpoint: Int
  ) throws {
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("docs/reference/camera-raw-dehaze-\(checkpoint)", isDirectory: true)
    for test in cases {
      var document = try RasterIO.read(Data(contentsOf: fixtures.appendingPathComponent(test.source)))
      let photoshop = try raster(RasterIO.read(Data(contentsOf: fixtures.appendingPathComponent(test.reference))))
      let layer = try XCTUnwrap(document.activeLayerID)
      let source = try raster(document)
      XCTAssertEqual(source.depth, .u8)
      XCTAssertEqual(photoshop.depth, .u8)
      XCTAssertEqual(source.width, photoshop.width)
      XCTAssertEqual(source.height, photoshop.height)

      var settings = CameraRawSettings()
      settings.dehaze = test.amount
      var filter = RasterFilter(.cameraRaw)
      filter.cameraRaw = settings
      try RasterFilterEngine.apply(filter, to: layer, in: &document)
      let edited = try raster(document)
      let error = codeError(edited, versus: photoshop, scale: 255, rows: 0..<source.height)
      let mean = Double(error.total) / Double(source.width * source.height * 3)
      XCTAssertLessThanOrEqual(mean, test.meanLimit, test.reference)
      XCTAssertLessThanOrEqual(error.maximum, test.peakLimit, test.reference)
    }
  }

  func testRenderedExposureKeepsSixteenBitRoundingAcrossArchitectures() {
    let cases: [(SIMD3<UInt16>, Float, Float, SIMD3<UInt16>)] = [
      (SIMD3(26586, 11796, 41287), -1, 230, SIMD3(17529, 6938, 28893)),
      (SIMD3(37412, 11796, 41287), 1, 142, SIMD3(45452, 17331, 49043)),
      (SIMD3(55413, 11796, 41287), 0.25, 166, SIMD3(57280, 14469, 43522)),
      (SIMD3(3331, 11796, 41287), 4, 124, SIMD3(27221, 34933, 63877)),
      (SIMD3(12300, 11796, 41287), -2, 11, SIMD3(11729, 11293, 40050)),
      (SIMD3(15054, 11796, 41287), 8, 50, SIMD3(34489, 29692, 60261)),
      (SIMD3(61000, 22000, 2000), 1, 256, SIMD3(65535, 37095, 10685)),
      (SIMD3(58000, 16000, 1200), 2, 256, SIMD3(65535, 45527, 19405))
    ]
    for (input, exposure, weight, expected) in cases {
      let pixel = Pixel(Float(input.x) / 65_535, Float(input.y) / 65_535, Float(input.z) / 65_535)
      let result = RenderedCameraRawExposure.apply(pixel, stops: exposure * weight / 256).rgb
      let codes = SIMD3(UInt16((result.x * 65_535).rounded()), UInt16((result.y * 65_535).rounded()),
        UInt16((result.z * 65_535).rounded()))
      XCTAssertEqual(codes, expected)
    }
  }

  func testRenderedPositiveExposureKeepsIndependentColorChartsCloserToAdobe() throws {
    let cases: [(String, String, Float, Int, Int, Int)] = [
      ("held-out-color-input-16.png", "held-out-color-adobe-plus-1-16.png", 1, 1_310, 10_200, 110),
      ("held-out-hue-input-16.png", "held-out-hue-adobe-plus-2-16.png", 2, 1_800, 18_400, 190),
    ]
    for (sourceFile, adobeFile, stops, meanLimit, peakLimit, neutralLimit) in cases {
      let source = try raster(RasterIO.read(reference(sourceFile)))
      let adobe = try raster(RasterIO.read(reference(adobeFile)))
      XCTAssertEqual(source.depth, .u16)
      XCTAssertEqual(adobe.depth, .u16)
      var settings = try CameraRawXMP.read(reference("calibration-16-full.xmp"))
      var mask = try XCTUnwrap(settings.renderedMasks?.first)
      mask[.exposure] = stops
      settings.renderedMasks = [mask]
      let result = try CameraRawEngine.develop(source, settings: settings)
      let colors = codeError(result, versus: adobe, scale: 65_535, rows: 0..<256)
      let neutral = codeError(result, versus: adobe, scale: 65_535, rows: 256..<512)
      print("Independent Adobe Exposure \(stops): color \(colors), neutral \(neutral)")
      XCTAssertLessThan(colors.total, meanLimit * 256 * source.width * 3)
      XCTAssertLessThanOrEqual(colors.maximum, peakLimit)
      XCTAssertLessThanOrEqual(neutral.maximum, neutralLimit)
    }
  }

  @MainActor func testMaximumRenderedCameraRawOverviewAndHTTPApplyRetainFullLayer() async throws {
    let originalSize = CGSize(width: 32_768, height: 16_384)
    var original = try CraftDocument(width: Int(originalSize.width), height: Int(originalSize.height))
    let id = try XCTUnwrap(original.activeLayerID)
    let fill = Pixel(0.31, 0.49, 0.62)
    let pixels = try Surface(width: original.width, height: original.height, fill: fill)
    original.layers[0].content = .raster(pixels)
    XCTAssertEqual(CameraRawEngine.maximumRenderedPixels, 536_870_912)
    XCTAssertEqual(original.width * original.height, CameraRawEngine.maximumRenderedPixels)
    let workspace = CameraRawWorkspace()
    let editor = EditorStore(document: original)
    defer { workspace.close(); editor.renderTask?.cancel(); editor.geometryTask?.cancel() }
    editor.updateViewport(size: CGSize(width: 600, height: 400), backingScale: 1)
    XCTAssertTrue(editor.canBeginFilterKind(.cameraRaw))
    editor.beginFilter(.cameraRaw)
    var draft = try XCTUnwrap(editor.filterDraft)
    XCTAssertFalse(draft.preview)
    var settings = CameraRawSettings()
    settings.exposure = 0.75
    draft.filter.cameraRaw = settings
    await workspace.prepare(document: original, draft: draft)
    XCTAssertTrue(workspace.ready, workspace.error ?? "Camera Raw preview unavailable.")
    XCTAssertTrue(workspace.usesReducedPreview)
    XCTAssertEqual(workspace.image?.width, 1280)
    XCTAssertEqual(workspace.image?.height, 640)
    XCTAssertEqual(workspace.guideLayout?.width, original.width)
    XCTAssertEqual(workspace.guideLayout?.height, original.height)
    XCTAssertEqual(editor.document, original)
    let before = try XCTUnwrap(workspace.originalImage)
    XCTAssertEqual(before.width, 1280)
    let copy = try XCTUnwrap(workspace.copySettings([.masking]))
    XCTAssertEqual(copy.sourceSize?.width, original.width)
    editor.filterDraft = draft
    editor.commitFilter()
    await editor.geometryTask?.value
    XCTAssertNil(editor.error)
    let applied = editor.document
    let result = try raster(applied)
    XCTAssertEqual(result.width * result.height, CameraRawEngine.maximumRenderedPixels)
    XCTAssertEqual(result.tileCount, 0)
    let reference = try CameraRawEngine.develop(Surface(width: 1, height: 1, fill: fill), settings: settings)
    XCTAssertEqual(result.pixel(x: result.width - 1, y: result.height - 1), reference.pixel(x: 0, y: 0))
    XCTAssertEqual(editor.session.undoStack.count, 1)
    await editor.undo()
    XCTAssertEqual(editor.document, original)

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      shared.store.updateViewport(size: CGSize(width: 600, height: 400), backingScale: 1)
      try service.share(shared)
      let payload = try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings))
      let status = try await helper.edit(service, shared, "filter.apply",
        ["layerID": id.uuidString, "filter": ["kind": "cameraRaw", "cameraRaw": payload]])
      XCTAssertEqual(status, 200)
      XCTAssertEqual(shared.store.document, applied)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }

  @MainActor func testLargeCameraRawSmartFiltersAndOutOfBoundsGuards() async throws {
    var original = try CraftDocument(width: 32_768, height: 16_384)
    let id = try XCTUnwrap(original.activeLayerID)
    let fill = Pixel(0.25, 0.46, 0.72)
    original.layers[0].content = .raster(try Surface(width: original.width, height: original.height, fill: fill))
    try SmartObjectIO.convert(in: original, selected: [id]).apply(to: &original)
    let layer = try XCTUnwrap(original.layers.first)
    XCTAssertNotNil(layer.smartObject)
    var settings = CameraRawSettings()
    settings.exposure = 0.75
    var filter = RasterFilter(.cameraRaw)
    filter.cameraRaw = settings
    var native = original
    try Command.applyFilter(layer.id, filter).apply(to: &native)
    let filtered = try XCTUnwrap(native.layers.first)
    XCTAssertEqual(filtered.smartObject, layer.smartObject)
    XCTAssertEqual(filtered.content, layer.content)
    let rendered = try SmartObjectIO.renderedLayer(filtered, in: native)
    guard case .raster(let output) = rendered.content else {
      XCTFail("Expected an RGB Smart Filter result."); return
    }
    let reference = try CameraRawEngine.develop(Surface(width: 1, height: 1, fill: fill), settings: settings)
    XCTAssertEqual(output.pixel(x: output.width - 1, y: output.height - 1), reference.pixel(x: 0, y: 0))
    XCTAssertEqual(try NativeArchive.decodePaged(NativeArchive.encodeChunked(native)), native)
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      shared.store.updateViewport(size: CGSize(width: 600, height: 400), backingScale: 1)
      try service.share(shared)
      let stack = try XCTUnwrap(filtered.smartFilters)
      var payload = stack.apiState
      payload.removeValue(forKey: "hasMask")
      payload.removeValue(forKey: "maskTransform")
      let status = try await helper.edit(service, shared, "smartFilter.set",
        ["layerID": layer.id.uuidString, "stack": payload])
      XCTAssertEqual(status, 200)
      let api = try XCTUnwrap(shared.store.document.layers.first)
      XCTAssertEqual(api.smartObject, layer.smartObject)
      XCTAssertEqual(api.smartFilters?.filters.first?.filter, filter)
      XCTAssertEqual(try SmartObjectIO.renderedLayer(api, in: shared.store.document).content, rendered.content)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }

    for (width, height) in [(65_001, 130), (32_768, 16_385)] {
      var oversized = try CraftDocument(width: width, height: height)
      let before = oversized
      let target = try XCTUnwrap(oversized.activeLayerID)
      let store = EditorStore(document: oversized)
      defer { store.renderTask?.cancel() }
      XCTAssertFalse(store.canBeginFilterKind(.cameraRaw))
      XCTAssertThrowsError(try Command.applyFilter(target, filter).apply(to: &oversized))
      XCTAssertEqual(oversized, before)
    }
  }

  func testPagedCameraRawMaskExposureKeepsSamplesAcrossPatchEdges() throws {
    let width = 63_500, height = 568
    let fill = Pixel(0.31, 0.49, 0.62)
    let source = try Surface(width: width, height: height, depth: .u16, fill: fill)
    XCTAssertGreaterThan(width * height, Surface.maximumDensePixels)
    var mask = RawLinearMask(name: "Right edge coverage",
      full: PathPoint(63_490.0 / Double(width), 0.5), zero: PathPoint(63_485.0 / Double(width), 0.5))
    mask[.exposure] = 0.75
    var settings = CameraRawSettings()
    settings.renderedMasks = [mask]
    let result = try CameraRawEngine.develop(source, settings: settings,
      maximumPixels: CameraRawEngine.maximumRenderedPixels)
    XCTAssertEqual(result.depth, source.depth)
    XCTAssertEqual(result.colorEncoding, source.colorEncoding)
    XCTAssertEqual(result.width, width)
    XCTAssertEqual(result.height, height)
    XCTAssertGreaterThan(result.tileCount, 0)
    XCTAssertLessThan(result.tileCount, 20)
    let coverage = try RawMaskCoverage(mask: mask, size: CGSize(width: width, height: height),
      includesLuminance: false, colorPlane: nil)
    let base = source.pixel(x: 0, y: 0)
    for y in [0, 63, 64, 511, 512, height - 1] {
      XCTAssertEqual(result.pixel(x: 0, y: y), base)
      for x in [63_484, 63_487, 63_488, 63_490, width - 1] {
        let position = PathPoint((Double(x) + 0.5) / Double(width), (Double(y) + 0.5) / Double(height))
        let weight = coverage.coverage(at: position, luminance: nil, color: nil)
        let expected = weight == 0 ? base : RenderedCameraRawExposure.apply(base, stops: 0.75 * weight)
        let packed = try Surface(width: 1, height: 1, depth: .u16, fill: expected)
        XCTAssertEqual(result.pixel(x: x, y: y), packed.pixel(x: 0, y: 0), "Sample at \(x), \(y)")
      }
      XCTAssertGreaterThan(result.pixel(x: width - 1, y: y).r, base.r)
    }
  }

  func testPagedCameraRawMaskBlendRetainsImplicitPixelsAndExactPatchEdges() throws {
    let width = 65_000, height = 556
    var source = try Surface(width: width, height: height, depth: .u16,
      fill: Pixel(0.31, 0.49, 0.62, 0.82))
    let preserved = Pixel(0.65, 0.2, 0.37, 0.74)
    source.setPixel(x: 2049, y: 69, preserved)
    XCTAssertGreaterThan(width * height, Surface.maximumDensePixels)

    var mask = RawLocalMask(name: "Right edge color", full: PathPoint(64_990.0 / Double(width), 0.5),
      zero: PathPoint(64_935.0 / Double(width), 0.5), adjustments: ["saturation": 65])
    var settings = CameraRawSettings()
    settings.renderedMasks = [mask]
    let result = try CameraRawEngine.develop(source, settings: settings,
      maximumPixels: CameraRawEngine.maximumRenderedPixels)
    XCTAssertEqual(result.defaultPixel, source.defaultPixel)
    XCTAssertLessThanOrEqual(result.tileCount, 19)
    XCTAssertEqual(result.pixel(x: 2049, y: 69), source.pixel(x: 2049, y: 69))

    let size = CGSize(width: width, height: height)
    let coverage = try RawMaskCoverage(mask: mask, size: size)
    let base = try source.cropped(to: IntRect(x: 0, y: 0, width: 1, height: 1))
    let adjusted = try CameraRawEngine.develop(base, settings: mask.colorSettings)
    let original = base.linearPixel(x: 0, y: 0), corrected = adjusted.linearPixel(x: 0, y: 0)
    for y in [0, 63, 64, height - 1] {
      for x in [0, 2047, 2048, 64_934, 64_935, 64_959, 64_960, 64_989, 64_990, width - 1] {
        let point = PathPoint((Double(x) + 0.5) / size.width, (Double(y) + 0.5) / size.height)
        let weight = coverage.coverage(at: point)
        var expected = base
        if weight == 1 {
          expected.setPixel(x: 0, y: 0, adjusted.pixel(x: 0, y: 0))
        } else if weight > 0 {
          expected.setLinearPixel(x: 0, y: 0, Pixel(original.r + (corrected.r - original.r) * weight,
            original.g + (corrected.g - original.g) * weight, original.b + (corrected.b - original.b) * weight,
            original.a))
        }
        XCTAssertEqual(result.pixel(x: x, y: y), expected.pixel(x: 0, y: 0), "Sample at \(x), \(y)")
      }
    }

    // Both axes run backwards here. Inverting the gradient puts its coverage outside the document.
    mask.full = PathPoint(-0.2, -0.2)
    mask.zero = PathPoint(-0.4, -0.4)
    mask.inverted = true
    mask.adjustments = ["dehaze": 65]
    settings.renderedMasks = [mask]
    let outside = try CameraRawEngine.develop(source, settings: settings,
      maximumPixels: CameraRawEngine.maximumRenderedPixels)
    XCTAssertEqual(outside, source)
    XCTAssertEqual(outside.tileCount, source.tileCount)
  }

  @MainActor func testMaximumCameraRawFeatheredSelectionPreservesSparseSamplesAndUndo() async throws {
    let width = 32_768, height = 16_384
    var original = try CraftDocument(width: width, height: height, depth: .u16)
    let fill = Pixel(0.27, 0.48, 0.63)
    let hidden = Pixel(0.91, 0.15, 0.82, 0)
    var pixels = try Surface(width: width, height: height, depth: .u16, fill: fill)
    pixels.setPixel(x: 2050, y: 64, hidden)
    var layer = Layer(name: "RGB", content: .raster(pixels))
    layer.x = 10
    layer.y = 3
    layer.affine = Transform2D(c: 0.5)
    layer.protection = [.transparency]
    original.layers = [layer]
    original.activeLayerID = layer.id
    let coverage = try SelectionMask.sampledCoverage(width: width, height: height,
      regions: [IntRect(x: 2090, y: 66, width: 4, height: 2)]) { x, y in
        guard (2090..<2094).contains(x), (66..<68).contains(y) else { return 0 }
        return x < 2092 ? 255 : 128
      }
    original.setCoverageSelection(coverage)
    try original.validate()
    XCTAssertTrue(coverage.isPaged)
    XCTAssertEqual(width * height, CameraRawEngine.maximumRenderedPixels)
    var settings = CameraRawSettings()
    settings.exposure = 0.75
    settings.temperature = 12
    var filter = RasterFilter(.cameraRaw)
    filter.cameraRaw = settings
    let pool = try Surface(width: 1, height: 1, depth: .u16, fill: fill)
    let reference = try CameraRawEngine.develop(pool, settings: settings).pixel(x: 0, y: 0)
    let base = pool.pixel(x: 0, y: 0)
    let feathered = try Surface(width: 1, height: 1, depth: .u16,
      fill: base.mixing(reference, coverage: Float(128) / 255)).pixel(x: 0, y: 0)

    var expected = original
    try Command.applyFilter(layer.id, filter).apply(to: &expected)
    let output = try raster(expected)
    XCTAssertEqual(output.width, width)
    XCTAssertEqual(output.height, height)
    XCTAssertEqual(output.depth, .u16)
    XCTAssertLessThanOrEqual(output.tileCount, 4)
    for (x, y, sample) in [(2047, 63, base), (2048, 63, reference), (2051, 63, feathered),
      (2052, 63, base), (2048, 64, reference), (2050, 64, pixels.pixel(x: 2050, y: 64)),
      (width - 1, height - 1, base)] {
      XCTAssertEqual(output.pixel(x: x, y: y), sample, "Sample at \(x), \(y)")
    }
    XCTAssertTrue(expected.selectionMask?.sharesCoverageStorage(with: coverage) == true)
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      shared.store.updateViewport(size: CGSize(width: 600, height: 400), backingScale: 1)
      try service.share(shared)
      let payload = try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings))
      let status = try await helper.edit(service, shared, "filter.apply", ["layerID": layer.id.uuidString,
        "filter": ["kind": "cameraRaw", "cameraRaw": payload]])
      XCTAssertEqual(status, 200)
      XCTAssertEqual(shared.store.document, expected)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }

  @MainActor func testMaximumSmartCameraRawOverviewKeepsFilterOrderMaskAndExactApply() async throws {
    var original = try CraftDocument(width: 32_768, height: 16_384)
    let sourceID = try XCTUnwrap(original.activeLayerID)
    original.layers[0].content = .raster(try Surface(width: original.width, height: original.height,
      fill: Pixel(0.29, 0.53, 0.71)))
    try SmartObjectIO.convert(in: original, selected: [sourceID]).apply(to: &original)
    let id = try XCTUnwrap(original.activeLayerID)
    func exposure(_ value: Float) -> RasterFilter {
      var filter = RasterFilter(.cameraRaw)
      filter.cameraRaw?.exposure = value
      return filter
    }
    let target = SmartFilter(filter: exposure(0), opacity: 0.65, blendMode: .screen)
    var stack = SmartFilterStack()
    stack.filters = [SmartFilter(filter: exposure(-0.35)), target, SmartFilter(filter: exposure(0.25))]
    try stack.createMask(in: original, value: 0.5)
    try Command.smartFilters(id, stack).apply(to: &original)
    let snapshot = original
    let requested = exposure(0.8)
    let draft = FilterDraft(id: id, filter: requested, filterID: target.id, opacity: target.opacity, blendMode: target.blendMode)
    let plan = try XCTUnwrap(CameraRawSmartOverview.prepare(draft, in: original))
    XCTAssertEqual(plan.bounds.width, original.width)
    let preview = try plan.applying(requested)
    XCTAssertEqual(preview.width, 1280)
    XCTAssertEqual(preview.height, 640)
    XCTAssertEqual(preview.tileCount, 0)
    XCTAssertEqual(plan.original.tileCount, 0)
    let pending = try draft.command(in: original)
    var applied = original
    try pending.apply(to: &applied)
    let fullLayer = try SmartObjectIO.renderedLayer(XCTUnwrap(applied.layers.first), in: applied)
    guard case .raster(let output) = fullLayer.content else { return XCTFail("Missing Smart Filter output") }
    XCTAssertEqual(output.width * output.height, CameraRawEngine.maximumRenderedPixels)
    XCTAssertEqual(preview.pixel(x: 320, y: 240), output.pixel(x: 8192, y: 6144))
    XCTAssertNotEqual(preview.pixel(x: 320, y: 240), plan.original.pixel(x: 320, y: 240))
    XCTAssertEqual(applied.layers[0].smartObject, original.layers[0].smartObject)
    XCTAssertEqual(applied.layers[0].content, original.layers[0].content)
    XCTAssertEqual(applied.layers[0].smartFilters?.filters.map(\.id), stack.filters.map(\.id))
    XCTAssertEqual(applied.layers[0].smartFilters?.mask, stack.mask)

    let workspace = CameraRawWorkspace()
    defer { workspace.close() }
    await workspace.prepare(document: original, draft: draft)
    XCTAssertTrue(workspace.ready, workspace.error ?? "Missing overview")
    XCTAssertTrue(workspace.usesReducedPreview)
    XCTAssertEqual(workspace.guideLayout?.width, original.width)
    XCTAssertEqual(workspace.image?.width, 1280)
    let before = try XCTUnwrap(workspace.originalImage)
    workspace.change(try XCTUnwrap(exposure(-0.4).cameraRaw))
    await workspace.task?.value
    XCTAssertTrue(workspace.ready)
    XCTAssertTrue(workspace.originalImage === before)
    XCTAssertEqual(workspace.image?.height, 640)
    XCTAssertEqual(original, snapshot)
  }

  private struct PlacedOverviewDetector: ForegroundDetecting {
    let size: RawSettingsRecipe.SourceSize

    func mask(for image: Surface) async throws -> SelectionMask {
      let width = RawAutomaticMask.maximumSide
      guard image.width == width, image.height == size.height * width / size.width else {
        throw CraftError.invalid("Unexpected placed detector frame \(image.width) × \(image.height).")
      }
      let region = IntRect(x: 0, y: 0, width: image.width / 2, height: image.height)
      return try SelectionMask.make(.rectangle(region), width: image.width, height: image.height, antiAlias: false)
    }
  }

  @MainActor func testLargeSmartCameraRawClipboardUsesPlacedDimensionsInDesktopAndHTTP() async throws {
    var small = try CraftDocument(width: 96, height: 48)
    let smallID = try XCTUnwrap(small.activeLayerID)
    var sample = try Surface(width: 96, height: 48)
    sample.setPixel(x: 48, y: 24, Pixel(0.7, 0.5, 0.35))
    small.layers[0].content = .raster(sample)
    try SmartObjectIO.convert(in: small, selected: [smallID]).apply(to: &small)
    var placed = try XCTUnwrap(small.layers.first)
    placed.x = -32
    placed.y = 50
    var original = try CraftDocument(width: 4096, height: 3072)
    original.layers = [placed]
    original.activeLayerID = placed.id
    try original.validate()
    let workspace = CameraRawWorkspace()
    defer { workspace.close() }
    let draft = FilterDraft(id: placed.id, filter: RasterFilter(.cameraRaw))
    await workspace.prepare(document: original, draft: draft)
    XCTAssertTrue(workspace.ready, workspace.error ?? "Missing overview")
    XCTAssertTrue(workspace.usesReducedPreview)
    let desktop = try XCTUnwrap(workspace.copySettings([.masking]))
    XCTAssertEqual(desktop.sourceSize?.width, 4128)
    XCTAssertEqual(desktop.sourceSize?.height, 3072)
    let exactInput = try draft.inputLayer(in: original)
    guard case .raster(let pixels) = exactInput.content else { return XCTFail("Missing exact mask input") }
    XCTAssertEqual(pixels.width, desktop.sourceSize?.width)
    XCTAssertEqual(pixels.height, desktop.sourceSize?.height)
    let finished = expectation(description: "Mask uses original placed frame")
    let size = try XCTUnwrap(desktop.sourceSize)
    workspace.addAutomaticMask(.init(region: .subject), detector: PlacedOverviewDetector(size: size)) { _, _ in
      finished.fulfill()
    }
    let completion = await XCTWaiter.fulfillment(of: [finished], timeout: 20)
    XCTAssertEqual(completion, .completed, workspace.automaticMaskError ?? "The mask did not complete")
    await workspace.task?.value
    XCTAssertEqual(workspace.settings.renderedMasks?.first?.automatic?.height,
      size.height * RawAutomaticMask.maximumSide / size.width)
    let tester = AutomationTests()
    try await tester.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.first?.id)
      let copy = try await tester.request(service, path: "/v1/documents/\(share)/commands", body: [
        "command": CameraRawClipboardAPI.copy, "revision": service.revision(shared.store),
        "parameters": ["layerID": placed.id.uuidString, "groups": ["Masking"]],
      ])
      XCTAssertEqual(copy.0.statusCode, 200, String(decoding: copy.1, as: UTF8.self))
      let object = try XCTUnwrap(JSONSerialization.jsonObject(with: copy.1) as? [String: Any])
      let recipe = try XCTUnwrap(object["recipe"])
      let received = try JSONDecoder().decode(RawSettingsRecipe.self, from: JSONSerialization.data(withJSONObject: recipe))
      XCTAssertEqual(received.sourceSize?.width, desktop.sourceSize?.width)
      XCTAssertEqual(received.sourceSize?.height, desktop.sourceSize?.height)
      XCTAssertEqual(shared.store.document, original)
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
