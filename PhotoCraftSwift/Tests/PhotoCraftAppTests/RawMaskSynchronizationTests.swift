import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class RawMaskSynchronizationTests: XCTestCase {
  private actor Detector: ForegroundDetecting {
    private(set) var sizes: [CGSize] = []
    let rejectSecond: Bool
    init(rejectSecond: Bool = false) { self.rejectSecond = rejectSecond }

    func mask(for image: Surface) async throws -> SelectionMask {
      sizes.append(CGSize(width: image.width, height: image.height))
      if rejectSecond && sizes.count == 2 { throw CraftError.invalid("No subject in the second recipient.") }
      let startsLeft = sizes.count == 1
      let row = (0..<image.width).map { ( $0 < image.width / 2 ) == startsLeft ? UInt8.max : 0 }
      return try SelectionMask(width: image.width, height: image.height,
        bytes: (0..<image.height).flatMap { _ in row })
    }
  }

  private func fixture() throws -> Data {
    let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    return try Data(contentsOf: folder.appendingPathComponent("Fixtures/Raw/synthetic-bayer.dng"))
  }

  private func donor() throws -> RawDevelopment {
    let fixture = try SelectionMask(width: 3, height: 2, bytes: [0, 0, 255, 0, 0, 255])
    let alpha = try RawAutomaticMask(region: .subject, coverage: fixture)
    let background = alpha.selecting(.background)
    let (start, end) = (PathPoint(0.2, 0.35), PathPoint(0.85, 0.75))
    var result = RawDevelopment()
    result.orientation = .right
    let component = RawMaskComponent(name: "Background", full: start, zero: end, operation: .subtract, automatic: background)
    result.localMasks = [.init(name: "Subject light", gradientName: "Subject", full: start, zero: end,
      adjustments: ["exposure": -1], additionalComponents: [component], automatic: alpha)]
    return result
  }

  private func recipient(_ orientation: RawOrientation) -> RawDevelopment {
    var result = RawDevelopment()
    result.orientation = orientation
    result.adjustments.saturation = 18
    result.localMasks = [.init(name: "Existing gradient", full: .init(0.1, 0.7), zero: .init(0.9, 0.7),
      adjustments: ["exposure": 0.25])]
    return result
  }

  @MainActor func testRenderedSettingsPasteRecalculatesCoverageAndMergesOrReplacesInOneUndo() async throws {
    let sourceMask = try XCTUnwrap(donor().localMasks?.first)
    var sourceSettings = CameraRawSettings()
    sourceSettings.renderedMasks = [sourceMask]
    var destination = CameraRawSettings()
    destination.saturation = 18
    destination.renderedMasks = recipient(.up).localMasks
    let oldGroup = try XCTUnwrap(destination.renderedMasks?.first)
    var image = try CraftDocument(width: 64, height: 48)
    let id = try XCTUnwrap(image.activeLayerID)
    let actualLayer = try Surface(width: 50, height: 48, fill: Pixel(0.4, 0.6, 0.25))
    image.layers[0].content = .raster(actualLayer)
    image.layers[0].x = 14
    let source = CameraRawWorkspace()
    let target = CameraRawWorkspace()
    defer { source.close(); target.close() }
    var filter = RasterFilter(.cameraRaw)
    filter.cameraRaw = sourceSettings
    await source.prepare(document: image, draft: FilterDraft(id: id, filter: filter))
    let copied = try XCTUnwrap(source.copySettings([.masking]))
    let recipe = try RawSettingsRecipe.decode(JSONEncoder().encode(copied))
    XCTAssertEqual(recipe.sourceSize?.width, 50)
    XCTAssertEqual(recipe.settings.localMasks, [sourceMask])
    filter.cameraRaw = destination
    await target.prepare(document: image, draft: FilterDraft(id: id, filter: filter))
    XCTAssertTrue(target.hasMaskPasteConflict(recipe))
    let detector = Detector()

    try target.pasteSettings(recipe, maskMode: .merge, detector: detector)
    try await waitForRenderedPaste(target)
    let masks = try XCTUnwrap(target.settings.renderedMasks)
    XCTAssertEqual(masks.map(\.id), [oldGroup.id, sourceMask.id])
    XCTAssertEqual(masks[0], oldGroup)
    XCTAssertEqual(masks[1].adjustments, sourceMask.adjustments)
    XCTAssertEqual(masks[1].automatic?.sampler().coverage(at: PathPoint(0.25, 0.5)), 1)
    XCTAssertEqual(masks[1].automatic?.sampler().coverage(at: PathPoint(0.75, 0.5)), 0)
    XCTAssertEqual(target.settings.saturation, 18)
    XCTAssertEqual(target.undoStates.count, 1)
    let sizes = await detector.sizes
    XCTAssertEqual(sizes, [CGSize(width: 50, height: 48)])
    target.undo()
    await target.task?.value
    XCTAssertEqual(target.settings, destination)

    try target.pasteSettings(recipe, maskMode: .replace, detector: detector)
    try await waitForRenderedPaste(target)
    XCTAssertEqual(target.settings.renderedMasks?.map(\.id), [sourceMask.id])
    XCTAssertEqual(target.settings.renderedMasks?.first?.automatic?.sampler().coverage(at: PathPoint(0.75, 0.5)), 1)
    target.undo()
    await target.task?.value
    XCTAssertEqual(target.settings, destination)
  }

  private struct NoSubject: OptionalForegroundDetecting {
    func mask(for image: Surface) async throws -> SelectionMask {
      throw CraftError.invalid("No subject.")
    }

    func maskIfPresent(for image: Surface) async throws -> SelectionMask? { nil }
  }

  @MainActor func testAuthenticatedRenderedClipboardRetainsUnavailableCoverageThroughSmartFilterArchive() async throws {
    var original = try CraftDocument(width: 64, height: 48)
    let id = try XCTUnwrap(original.activeLayerID)
    let layerPixels = try Surface(width: 64, height: 48, fill: Pixel(0.45, 0.63, 0.3))
    original.layers[0].content = .raster(layerPixels)
    let sourceMask = try XCTUnwrap(donor().localMasks?.first)
    var originalSettings = CameraRawSettings()
    originalSettings.renderedMasks = [sourceMask]
    let supplied = try JSONSerialization.jsonObject(with: JSONEncoder().encode(originalSettings))
    let tester = AutomationTests()
    try await tester.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      shared.store.foregroundDetector = NoSubject()
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.first?.id)
      let revision = service.revision(shared.store)
      let path = "/v1/documents/\(share)/commands"
      let copy = try await tester.request(service, path: path, body: [
        "command": CameraRawClipboardAPI.copy, "revision": revision,
        "parameters": ["layerID": id.uuidString, "settings": supplied, "groups": ["Masking"]],
      ])
      XCTAssertEqual(copy.0.statusCode, 200, String(decoding: copy.1, as: UTF8.self))
      let copied = try XCTUnwrap(JSONSerialization.jsonObject(with: copy.1) as? [String: Any])
      let recipe = try XCTUnwrap(copied["recipe"])
      let paste = try await tester.request(service, path: path, body: [
        "command": CameraRawClipboardAPI.paste, "revision": revision,
        "parameters": ["layerID": id.uuidString, "recipe": recipe, "maskMode": "merge"],
      ])
      XCTAssertEqual(paste.0.statusCode, 200, String(decoding: paste.1, as: UTF8.self))
      let prepared = try XCTUnwrap(JSONSerialization.jsonObject(with: paste.1) as? [String: Any])
      let settings = try CameraRawSettings.decodeJSON(JSONSerialization.data(
        withJSONObject: try XCTUnwrap(prepared["settings"])))
      let group = try XCTUnwrap(settings.renderedMasks?.first)
      XCTAssertEqual(group.id, sourceMask.id)
      XCTAssertEqual(group.adjustments, sourceMask.adjustments)
      XCTAssertEqual(group.orderedComponents.map(\.id), sourceMask.orderedComponents.map(\.id))
      let background = try XCTUnwrap(group.additionalComponents?.first?.automatic)
      XCTAssertEqual(background.region, .background)
      XCTAssertEqual(background.unavailableCoverage, true)
      XCTAssertEqual(background.sampler().coverage(at: PathPoint(0.5, 0.5)), 0)
      let coverage = try RawMaskCoverage(mask: group, size: CGSize(width: 64, height: 48))
      XCTAssertEqual(coverage.coverage(at: PathPoint(0.5, 0.5)), 0)
      XCTAssertEqual(try CameraRawEngine.develop(layerPixels, settings: settings), layerPixels)
      XCTAssertEqual(service.revision(shared.store), revision)
      XCTAssertEqual(shared.store.document, original)

      var smart = original
      try SmartObjectIO.convert(in: smart, selected: [id]).apply(to: &smart)
      var filter = RasterFilter(.cameraRaw)
      filter.cameraRaw = settings
      try Command.applyFilter(try XCTUnwrap(smart.activeLayerID), filter).apply(to: &smart)
      XCTAssertEqual(smart.minimumArchiveVersion, RawDevelopment.automaticMaskFallbackArchiveVersion)
      XCTAssertEqual(try NativeArchive.decode(NativeArchive.encodeChunked(smart)), smart)
    }
  }

  private func detectorXMP(_ corrections: [(name: String, subtype: Int, category: Int?, gesture: String)],
    maskMerge: Int? = nil) -> String {
    let groups = corrections.enumerated().map { index, correction in
      let groupID = String(format: "%032X", index + 1)
      let componentID = String(format: "%032X", index + 32)
      let category = correction.category.map { " crs:MaskSubCategoryID=\"\($0)\"" } ?? ""
      return """
        <rdf:li rdf:parseType="Resource" crs:What="Correction" crs:CorrectionSyncID="\(groupID)"
          crs:CorrectionName="\(correction.name)" crs:LocalExposure2012="0.25">
          <crs:CorrectionMasks><rdf:Seq>
            <rdf:li rdf:parseType="Resource" crs:What="Mask/Image" crs:MaskVersion="1"
              crs:MaskSubType="\(correction.subtype)"\(category) crs:MaskSyncID="\(componentID)">\(correction.gesture)</rdf:li>
          </rdf:Seq></crs:CorrectionMasks>
        </rdf:li>
        """
    }.joined()
    let mergeAttribute = maskMerge.map { " crs:MaskMergeOption=\"\($0)\"" } ?? ""
    return """
      <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
        <rdf:Description rdf:about="" xmlns:crs="http://ns.adobe.com/camera-raw-settings/1.0/"\(mergeAttribute)>
          <crs:MaskGroupBasedCorrections><rdf:Seq>\(groups)</rdf:Seq></crs:MaskGroupBasedCorrections>
        </rdf:Description>
      </rdf:RDF></x:xmpmeta>
      """
  }

  func testRenderedXMPRecognizesBoundDetectorRecipesAndSkipsUnknownCategories() throws {
    let rectangle = """
      <crs:Gesture><rdf:Seq><rdf:li><rdf:Description crs:What="Mask/Polygon">
        <crs:Points><rdf:Seq>
          <rdf:li crs:X="0.1" crs:Y="0.2"/><rdf:li crs:X="0.4" crs:Y="0.2"/>
          <rdf:li crs:X="0.1" crs:Y="0.7"/><rdf:li crs:X="0.4" crs:Y="0.7"/>
        </rdf:Seq></crs:Points>
      </rdf:Description></rdf:li></rdf:Seq></crs:Gesture>
      """
    let packet = Data(detectorXMP([
      ("Subject", 1, nil, ""), ("Sky", 2, nil, ""), ("Background", 0, 22, ""),
      ("Architecture", 0, 50001, ""), ("Mountains", 0, 50002, ""),
      ("Natural Ground", 0, 50004, ""), ("Vegetation", 0, 50005, ""),
      ("Landscape Sky", 0, 50006, ""), ("Water", 0, 50007, ""), ("Snow", 0, 50008, ""),
      ("Objects", 0, nil, rectangle), ("Unknown", 0, 50003, ""), ("Incomplete Object", 0, nil, ""),
    ]).utf8)
    XCTAssertTrue(try CameraRawXMP.read(packet).renderedMasks?.isEmpty == true)
    let recipe = try CameraRawXMP.renderedRecipe(packet, into: .init())
    let groups = try XCTUnwrap(recipe.settings.renderedMasks)
    XCTAssertTrue(recipe.requiresDetection)
    XCTAssertEqual(groups.map(\.name), ["Subject", "Sky", "Background", "Architecture", "Mountains",
      "Natural Ground", "Vegetation", "Landscape Sky", "Water", "Snow", "Objects"])
    XCTAssertEqual(groups.prefix(3).map { $0.automatic?.region }, [.subject, .sky, .background])
    XCTAssertEqual(groups.dropFirst(3).dropLast().compactMap { $0.automatic?.landscapeFeatures?.first },
      [.architecture, .mountains, .naturalGround, .vegetation, .sky, .water, .snow])
    XCTAssertTrue(groups.allSatisfy { $0.automatic?.unavailableCoverage == true && $0[.exposure] == 1 })
    let object = try XCTUnwrap(groups.last?.automatic?.objectGuide)
    XCTAssertEqual(object.kind, .rectangle)
    XCTAssertEqual(object.points, [.init(0.1, 0.2), .init(0.4, 0.2), .init(0.4, 0.7), .init(0.1, 0.7)])

    var base = CameraRawSettings()
    base.renderedMasks = recipient(.up).localMasks
    let unknown = Data(detectorXMP([("Unknown", 0, 50003, "")]).utf8)
    XCTAssertEqual(try CameraRawXMP.renderedRecipe(unknown, into: base).settings, base)

    base.renderedMasks = try donor().localMasks
    let native = try CameraRawXMP.renderedRecipe(CameraRawXMP.write(base), into: .init())
    XCTAssertFalse(native.requiresDetection)
    XCTAssertEqual(native.settings.renderedMasks, base.renderedMasks)
  }

  @MainActor func testRenderedXMPLoadHonorsMaskFlagsAndUpdatesMatchingGroups() async throws {
    let corrections: [(String, Int, Int?, String)] = [("Subject", 1, nil, "")]
    let merge = Data(detectorXMP(corrections, maskMerge: 1).utf8)
    let imported = try XCTUnwrap(CameraRawXMP.renderedRecipe(merge, into: .init()).settings.renderedMasks?.first)
    var edited = imported
    edited[.exposure] = 3
    var base = CameraRawSettings()
    let gradient = try XCTUnwrap(recipient(.up).localMasks?.first)
    base.renderedMasks = [gradient, edited]
    let ignored = Data(detectorXMP(corrections, maskMerge: 0).utf8)
    let invalid = Data(detectorXMP(corrections, maskMerge: 2).utf8)

    let preserve = try CameraRawXMP.renderedRecipe(ignored, into: base)
    XCTAssertFalse(preserve.requiresDetection)
    XCTAssertEqual(preserve.settings, base)
    XCTAssertThrowsError(try CameraRawXMP.renderedRecipe(invalid, into: base))
    let explicit = try CameraRawXMP.renderedRecipe(ignored, into: base, maskMode: .replace)
    XCTAssertTrue(explicit.requiresDetection)
    XCTAssertEqual(explicit.settings.renderedMasks, [imported])
    let withoutFlag = Data(detectorXMP(corrections).utf8)
    for packet in [merge, withoutFlag] {
      let prepared = try CameraRawXMP.renderedRecipe(packet, into: base)
      XCTAssertTrue(prepared.requiresDetection)
      XCTAssertEqual(prepared.settings.renderedMasks, [gradient, imported])
    }

    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/Raw")
    let delete = try Data(contentsOf: fixtures.appendingPathComponent("camera-raw-last-component-deleted.xmp"))
    let clear = try CameraRawXMP.renderedRecipe(delete, into: base)
    XCTAssertFalse(clear.requiresDetection)
    XCTAssertEqual(clear.settings.renderedMasks, [])
    XCTAssertEqual(try CameraRawXMP.renderedRecipe(delete, into: base, maskMode: .merge).settings, clear.settings)
    var native = CameraRawSettings()
    native.renderedMasks = [gradient.removingAllComponents()]
    let nativeEmpty = try CameraRawXMP.renderedRecipe(CameraRawXMP.write(native), into: base)
    XCTAssertFalse(nativeEmpty.requiresDetection)
    XCTAssertEqual(nativeEmpty.settings.renderedMasks, native.renderedMasks)

    let original = try CraftDocument(width: 64, height: 48)
    let id = try XCTUnwrap(original.activeLayerID)
    var filter = RasterFilter(.cameraRaw)
    filter.cameraRaw = base
    let workspace = CameraRawWorkspace()
    defer { workspace.close() }
    await workspace.prepare(document: original, draft: FilterDraft(id: id, filter: filter))
    let detector = Detector()
    try workspace.loadSettings(ignored, xmp: true, detector: detector)
    XCTAssertEqual(workspace.settings, base)
    XCTAssertTrue(workspace.undoStates.isEmpty)
    let ignoredCalls = await detector.sizes
    XCTAssertTrue(ignoredCalls.isEmpty)
    try workspace.loadSettings(merge, xmp: true, detector: detector)
    try await waitForRenderedPaste(workspace)
    XCTAssertEqual(workspace.settings.renderedMasks?.map(\.id), [gradient.id, imported.id])
    XCTAssertEqual(workspace.settings.renderedMasks?.last?[.exposure], 1)
    XCTAssertEqual(workspace.undoStates.count, 1)
    try workspace.loadSettings(delete, xmp: true, detector: detector)
    await workspace.task?.value
    XCTAssertEqual(workspace.settings.renderedMasks, [])
    XCTAssertEqual(workspace.undoStates.count, 2)
    workspace.undo()
    await workspace.task?.value
    XCTAssertEqual(workspace.settings.renderedMasks?.map(\.id), [gradient.id, imported.id])
    workspace.undo()
    await workspace.task?.value
    XCTAssertEqual(workspace.settings, base)
  }

  @MainActor func testRenderedXMPWorkspaceAndAuthenticatedImportResolveTheSameMasks() async throws {
    let xmp = detectorXMP([("Subject", 1, nil, ""), ("Background", 0, 22, "")])
    var original = try CraftDocument(width: 64, height: 48)
    let id = try XCTUnwrap(original.activeLayerID)
    original.layers[0].content = .raster(try Surface(width: 64, height: 48, fill: Pixel(0.4, 0.6, 0.25)))
    var base = CameraRawSettings()
    base.renderedMasks = recipient(.up).localMasks
    var filter = RasterFilter(.cameraRaw)
    filter.cameraRaw = base
    let workspace = CameraRawWorkspace()
    defer { workspace.close() }
    await workspace.prepare(document: original, draft: FilterDraft(id: id, filter: filter))
    let nativeDetector = Detector()
    workspace.slider(true)
    XCTAssertThrowsError(try workspace.loadSettings(Data(xmp.utf8), xmp: true, detector: nativeDetector))
    XCTAssertEqual(workspace.settings, base)
    workspace.slider(false)
    try workspace.loadSettings(Data(xmp.utf8), xmp: true, detector: nativeDetector)
    try await waitForRenderedPaste(workspace)
    let expected = workspace.settings
    let masks = try XCTUnwrap(expected.renderedMasks)
    XCTAssertEqual(masks.map(\.name), ["Existing gradient", "Subject", "Background"])
    XCTAssertEqual(masks[1].automatic?.sampler().coverage(at: .init(0.25, 0.5)), 1)
    XCTAssertEqual(masks.last?.automatic?.sampler().coverage(at: .init(0.25, 0.5)), 0)
    let nativeSizes = await nativeDetector.sizes
    XCTAssertEqual(nativeSizes.count, 1)
    XCTAssertEqual(workspace.undoStates.count, 1)
    workspace.undo()
    await workspace.task?.value
    XCTAssertEqual(workspace.settings, base)

    let supplied = try JSONSerialization.jsonObject(with: JSONEncoder().encode(base))
    let tester = AutomationTests()
    try await tester.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      shared.store.foregroundDetector = Detector()
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.first?.id)
      let revision = service.revision(shared.store)
      let path = "/v1/documents/\(share)/commands"
      let response = try await tester.request(service, path: path, body: [
        "command": CameraRawClipboardAPI.paste, "revision": revision,
        "parameters": ["layerID": id.uuidString, "settings": supplied, "xmp": xmp, "maskMode": "replace"],
      ])
      XCTAssertEqual(response.0.statusCode, 200, String(decoding: response.1, as: UTF8.self))
      let prepared = try XCTUnwrap(JSONSerialization.jsonObject(with: response.1) as? [String: Any])
      let actual = try CameraRawSettings.decodeJSON(JSONSerialization.data(
        withJSONObject: try XCTUnwrap(prepared["settings"])))
      XCTAssertEqual(actual.renderedMasks, Array(masks.dropFirst()))
      shared.store.foregroundDetector = Detector()
      let merge = try await tester.request(service, path: path, body: [
        "command": CameraRawClipboardAPI.paste, "revision": revision,
        "parameters": ["layerID": id.uuidString, "settings": supplied, "xmp": xmp],
      ])
      XCTAssertEqual(merge.0.statusCode, 200, String(decoding: merge.1, as: UTF8.self))
      let merged = try XCTUnwrap(JSONSerialization.jsonObject(with: merge.1) as? [String: Any])
      let mergedSettings = try CameraRawSettings.decodeJSON(JSONSerialization.data(
        withJSONObject: try XCTUnwrap(merged["settings"])))
      XCTAssertEqual(mergedSettings, expected)
      let ignored = detectorXMP([("Subject", 1, nil, "")], maskMerge: 0)
      let ignoredResponse = try await tester.request(service, path: path, body: [
        "command": CameraRawClipboardAPI.paste, "revision": revision,
        "parameters": ["layerID": id.uuidString, "settings": supplied, "xmp": ignored],
      ])
      XCTAssertEqual(ignoredResponse.0.statusCode, 200)
      let ignoredResult = try XCTUnwrap(JSONSerialization.jsonObject(with: ignoredResponse.1) as? [String: Any])
      XCTAssertEqual(try CameraRawSettings.decodeJSON(JSONSerialization.data(
        withJSONObject: try XCTUnwrap(ignoredResult["settings"]))), base)
      let ambiguous = try await tester.request(service, path: path, body: [
        "command": CameraRawClipboardAPI.paste, "revision": revision,
        "parameters": ["layerID": id.uuidString, "xmp": xmp, "recipe": [:] as [String: Any]],
      ])
      XCTAssertEqual(ambiguous.0.statusCode, 400)
      XCTAssertEqual(service.revision(shared.store), revision)
      XCTAssertEqual(shared.store.document, original)
    }
  }

  @MainActor func testPortableRenderedDetectorExportPreservesRecipesAcrossDesktopAndAPI() async throws {
    let source = try donor()
    var groups = try XCTUnwrap(source.localMasks)
    let coverage = try SelectionMask(width: 3, height: 2, bytes: [0, 0, 255, 0, 0, 255])
    let rectangle = try RawObjectMaskGuide(kind: .rectangle, points: [
      .init(0.2, 0.3), .init(0.7, 0.3), .init(0.7, 0.8), .init(0.2, 0.8),
    ])
    let object = try RawAutomaticMask(region: .object, coverage: coverage, objectGuide: rectangle)
    let mountains = try RawAutomaticMask(region: .landscape, coverage: coverage, landscapeFeatures: [.mountains])
    let sky = try RawAutomaticMask(region: .sky, coverage: coverage)
    for detector in [object, mountains, sky] {
      groups.append(.init(name: detector.componentTitle, gradientName: detector.componentTitle,
        full: .init(0, 0), zero: .init(1, 1), adjustments: ["exposure": 0.5], automatic: detector))
    }
    var settings = CameraRawSettings()
    settings.renderedMasks = groups
    let original = try CraftDocument(width: 32, height: 32)
    let layer = try XCTUnwrap(original.activeLayerID)
    var filter = RasterFilter(.cameraRaw)
    filter.cameraRaw = settings
    let workspace = CameraRawWorkspace()
    defer { workspace.close() }
    await workspace.prepare(document: original, draft: FilterDraft(id: layer, filter: filter))
    let packet = try workspace.settingsData(xmp: true, portableDetectorRecipes: true)
    let xml = String(decoding: packet, as: UTF8.self)
    XCTAssertTrue(xml.contains("Mask/Polygon"))
    XCTAssertFalse(xml.contains("ColorRangeGroups"))
    XCTAssertFalse(xml.contains("deflatedCoverage"))
    let imported = try CameraRawXMP.renderedRecipe(packet, into: .init())
    XCTAssertTrue(imported.requiresDetection)
    let recipes = try XCTUnwrap(imported.settings.renderedMasks)
    XCTAssertEqual(recipes.map(\.id), groups.map(\.id))
    XCTAssertEqual(recipes.map(\.name), groups.map(\.name))
    XCTAssertEqual(recipes.map(\.adjustments), groups.map(\.adjustments))
    XCTAssertEqual(recipes.map { $0.orderedComponents.map(\.id) }, groups.map { $0.orderedComponents.map(\.id) })
    XCTAssertEqual(recipes.map { $0.orderedComponents.map(\.operation) }, groups.map { $0.orderedComponents.map(\.operation) })
    XCTAssertEqual(recipes.map { $0.automatic?.region }, [.subject, .object, .landscape, .sky])
    XCTAssertEqual(recipes[1].automatic?.objectGuide, rectangle)
    XCTAssertEqual(recipes[2].automatic?.landscapeFeatures, [.mountains])
    XCTAssertTrue(recipes.flatMap(\.orderedComponents).allSatisfy { $0.automatic?.unavailableCoverage == true })
    XCTAssertEqual(try CameraRawXMP.read(workspace.settingsData(xmp: true)).renderedMasks, groups)

    let helper = AutomationTests()
    let payload = try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings))
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.first)
      let revision = service.revision(shared.store)
      let route = "/v1/documents/\(share.id)/commands"
      let response = try await helper.request(service, path: route, body: [
        "command": CameraRawXMPAPI.name, "revision": revision,
        "parameters": ["mode": "rendered", "settings": payload, "portableDetectorRecipes": true],
      ])
      XCTAssertEqual(response.0.statusCode, 200, String(decoding: response.1, as: UTF8.self))
      let output = try XCTUnwrap(JSONSerialization.jsonObject(with: response.1) as? [String: Any])
      XCTAssertEqual(output["xmp"] as? String, xml)
      let inappropriate = try await helper.request(service, path: route, body: [
        "command": CameraRawXMPAPI.name, "revision": revision,
        "parameters": ["mode": "rendered", "xmp": xml, "portableDetectorRecipes": true],
      ])
      XCTAssertEqual(inappropriate.0.statusCode, 400)
      XCTAssertEqual(service.revision(shared.store), revision)
      XCTAssertEqual(shared.store.document, original)
    }
  }

  func testPortableRenderedDetectorExportRejectsUnsupportedComponentsAndKeepsNativeExport() throws {
    let coverage = try SelectionMask(width: 2, height: 2, bytes: [255, 0, 255, 0])
    let automatic = try RawAutomaticMask(region: .landscape, coverage: coverage, landscapeFeatures: [.sky, .architecture])
    let mask = RawLocalMask(name: "Combined landscape", full: .init(0, 0), zero: .init(1, 1), automatic: automatic)
    var settings = CameraRawSettings()
    settings.renderedMasks = [mask]
    XCTAssertThrowsError(try CameraRawXMP.writeRenderedPreset(settings))
    XCTAssertEqual(try CameraRawXMP.read(CameraRawXMP.write(settings)).renderedMasks, [mask])
  }

  @MainActor private func waitForRenderedPaste(_ workspace: CameraRawWorkspace) async throws {
    let deadline = ContinuousClock.now + .seconds(5)
    while workspace.pastingMasks && ContinuousClock.now < deadline {
      try await Task.sleep(for: .milliseconds(10))
    }
    XCTAssertFalse(workspace.pastingMasks)
    await workspace.task?.value
    XCTAssertNil(workspace.automaticMaskError)
  }

  @MainActor func testFilmstripMaskSynchronizationMergeReplaceAndUndo() async throws {
    _ = NSApplication.shared
    let name = "Photato.SynchronizedMaskTests.\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let controller = CraftDocumentController(workspaces: WorkspaceLibrary(),
      cameraRawPreferences: CameraRawPreferences(defaults: defaults))
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let raw = try fixture()
    let intended = try [donor(), recipient(.up), recipient(.upMirrored)]
    let urls = try intended.enumerated().map { index, settings -> URL in
      let url = folder.appendingPathComponent("Photo-\(index).dng")
      try RawSourceIO.dngWithSettings(raw, settings: settings).write(to: url)
      return url
    }
    let originals = try urls.map { try Data(contentsOf: $0) }
    let workspace = RawFilmstripWorkspace(controller: controller)
    defer { workspace.close() }
    workspace.start(urls)
    await workspace.waitUntilIdle()
    XCTAssertNil(workspace.error)
    let before = workspace.photos.map(\.settings)
    guard before.count == 3, let source = workspace.photos.first else { return XCTFail("Expected three photos.") }
    XCTAssertFalse(RawSettingsGroup.filmstripDefaults.contains(.masking))
    let clipboard = try XCTUnwrap(workspace.copySettings([.masking]))
    let recipe = try RawSettingsRecipe.decode(JSONEncoder().encode(clipboard))
    XCTAssertEqual(recipe.settings.localMasks, before[0].localMasks)
    XCTAssertNotNil(recipe.sourceSize)
    workspace.selectAll()
    XCTAssertEqual(workspace.activeID, source.id)
    let detector = Detector()
    workspace.maskDetector = detector
    workspace.synchronize([.masking])
    XCTAssertEqual(workspace.pendingMaskSynchronization, [.masking])
    XCTAssertEqual(workspace.photos.map(\.settings), before)
    workspace.pendingMaskSynchronization = nil
    workspace.synchronize([.masking], maskMode: .merge)
    await workspace.waitUntilIdle()
    XCTAssertNil(workspace.error)
    let merged = workspace.photos.map(\.settings)
    XCTAssertEqual(merged[0], before[0])
    for index in 1...2 {
      let masks = try XCTUnwrap(merged[index].localMasks)
      XCTAssertEqual(masks.count, 2)
      XCTAssertEqual(masks.first, before[index].localMasks?.first)
      XCTAssertEqual(masks.last?.id, before[0].localMasks?.first?.id)
      XCTAssertEqual(masks.last?[.exposure], -1)
      XCTAssertEqual(masks.last?.additionalComponents?.first?.operation, .subtract)
      XCTAssertNotEqual(masks.last?.automatic, before[0].localMasks?.first?.automatic)
      XCTAssertEqual(merged[index].orientation, before[index].orientation)
      XCTAssertEqual(merged[index].adjustments.saturation, 18)
    }
    let sizes = await detector.sizes
    XCTAssertEqual(sizes.count, 2, "One detection per recipient serves both components.")
    workspace.undoEdit()
    XCTAssertEqual(workspace.photos.map(\.settings), before)
    workspace.redoEdit()
    XCTAssertEqual(workspace.photos.map(\.settings), merged)
    workspace.select(workspace.photos[1].id)
    workspace.maskDetector = Detector()
    try workspace.pasteSettings(recipe, maskMode: .replace)
    await workspace.waitUntilIdle()
    XCTAssertNil(workspace.error)
    XCTAssertEqual(workspace.photos[1].settings.localMasks?.map(\.name), ["Subject light"])
    XCTAssertEqual(workspace.photos[2].settings, merged[2])
    workspace.undoEdit()
    XCTAssertEqual(workspace.photos.map(\.settings), merged)
    XCTAssertEqual(try urls.map { try Data(contentsOf: $0) }, originals)
  }

  @MainActor func testAuthenticatedMaskSynchronizationRollsBackWhenARecipientCannotBeAnalyzed() async throws {
    let raw = try fixture()
    let donor = try donor()
    var original = try RawSourceIO.open(raw, fileName: "Donor.dng", settings: donor)
    let source = try XCTUnwrap(original.layers.first?.id)
    for orientation: RawOrientation in [.up, .upMirrored] {
      let imported = try RawSourceIO.open(raw, fileName: "Recipient.dng", settings: recipient(orientation))
      original.layers.append(try XCTUnwrap(imported.layers.first))
    }
    let ids = original.layers.dropFirst().map { $0.id.uuidString }
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let parameters: [String: Any] = ["sourceLayerID": source.uuidString,
        "targetLayerIDs": ids, "groups": ["Masking"], "maskMode": "replace"]
      shared.store.foregroundDetector = Detector(rejectSecond: true)
      let rejected = try await helper.edit(service, shared, "raw.synchronize", parameters, timeout: 30)
      XCTAssertEqual(rejected, 422)
      XCTAssertEqual(shared.store.document, original)
      XCTAssertTrue(shared.store.session.undoStack.isEmpty)
      shared.store.foregroundDetector = Detector()
      let applied = try await helper.edit(service, shared, "raw.synchronize", parameters, timeout: 30)
      XCTAssertEqual(applied, 200)
      let edited = shared.store.document
      XCTAssertEqual(edited.layers[0], original.layers[0])
      XCTAssertEqual(shared.store.session.undoStack.count, 1)
      for layer in edited.layers.dropFirst() {
        XCTAssertEqual(layer.smartObject?.rawDevelopment?.localMasks?.map(\.name), ["Subject light"])
        XCTAssertEqual(layer.smartObject?.data, raw)
      }
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }
}
