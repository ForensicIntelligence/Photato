import AppKit
import ImageIO
import PhotoCraftCore
import SwiftUI
@testable import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class RawGeometryWorkflowTests: XCTestCase {
  func testAutomaticRawMaskOverlayChangesAtAdjustmentBoundaries() throws {
    var mask = RawLocalMask(name: "Local light", full: PathPoint(0.2, 0.3), zero: PathPoint(0.7, 0.6))
    let neutral = RawMaskOverlaySelection(mask)
    XCTAssertTrue(neutral.showsCoverage)
    mask[.exposure] = 1
    let adjusted = RawMaskOverlaySelection(mask)
    XCTAssertFalse(adjusted.showsCoverage)
    XCTAssertNotEqual(adjusted, neutral)
    mask[.exposure] = 2
    XCTAssertEqual(RawMaskOverlaySelection(mask), adjusted)
    mask.amount = 0
    XCTAssertEqual(RawMaskOverlaySelection(mask), adjusted)
    mask[.contrast] = 10
    mask[.exposure] = 0
    XCTAssertEqual(RawMaskOverlaySelection(mask), adjusted)
    mask[.contrast] = 0
    XCTAssertEqual(RawMaskOverlaySelection(mask), neutral)
    let other = RawLocalMask(name: "Other mask", full: mask.full, zero: mask.zero)
    XCTAssertNotEqual(RawMaskOverlaySelection(other), neutral)
  }

  @MainActor func testRawMaskPreviewModesKeepTheSelectedAndUnselectedRegionsDistinct() throws {
    let colorSpace = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
    let pixelData = Data([0, 64, 255, 255])
    let provider = try XCTUnwrap(CGDataProvider(data: pixelData as CFData))
    let photo = try XCTUnwrap(CGImage(width: 1, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4,
      space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
      provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    let blue: [UInt8] = [0, 64, 255]

    func preview(_ mode: RawMaskOverlayMode, unaffected: Bool = false) throws -> [[UInt8]] {
      let appearance = RawMaskOverlayAppearance(mode: mode, rgb: 0xFF0000, opacity: 0.5, unaffected: unaffected)
      let image = try XCTUnwrap(ImageRenderer(content: Canvas { context, size in
        let bounds = CGRect(origin: .zero, size: size)
        context.draw(Image(decorative: photo, scale: 1), in: bounds)
        appearance.draw(in: context, size: size, photo: photo) { context, color, opacity, inverse in
          let half = size.width / 2
          let region = CGRect(x: inverse ? half : 0, y: 0, width: half, height: size.height)
          context.fill(Path(region), with: .color(color.opacity(opacity)))
        }
      }.frame(width: 12, height: 4)).cgImage)
      var rgba = [UInt8](repeating: 0, count: 12 * 4 * 4)
      try rgba.withUnsafeMutableBytes { bytes in
        let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: 12, height: 4, bitsPerComponent: 8,
          bytesPerRow: 12 * 4, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: 12, height: 4))
      }
      return [2, 9].map { x in
        let offset = (12 + x) * 4
        return Array(rgba[offset..<(offset + 3)])
      }
    }

    let color = try preview(.color)
    XCTAssertGreaterThan(color[0][0], 100)
    XCTAssertLessThan(color[0][2], 240)
    XCTAssertEqual(color[1], blue)
    XCTAssertEqual(try preview(.color, unaffected: true), [color[1], color[0]])
    let coloredOnGray = try preview(.colorOnMonochrome)
    XCTAssertGreaterThan(coloredOnGray[0][0], coloredOnGray[0][1])
    XCTAssertEqual(Set(coloredOnGray[1]).count, 1)
    let imageOnGray = try preview(.imageOnMonochrome)
    XCTAssertEqual(imageOnGray[0], blue)
    XCTAssertEqual(imageOnGray[1], coloredOnGray[1])
    XCTAssertEqual(try preview(.imageOnBlack), [blue, [0, 0, 0]])
    XCTAssertEqual(try preview(.imageOnWhite), [blue, [255, 255, 255]])
    XCTAssertEqual(try preview(.whiteOnBlack), [[255, 255, 255], [0, 0, 0]])
    XCTAssertEqual(try preview(.whiteOnBlack, unaffected: true), [[0, 0, 0], [255, 255, 255]])
    XCTAssertEqual(RawMaskOverlayAppearance.rgb(for: Color(red: 0.2, green: 0.4, blue: 0.6)), 0x336699)
    XCTAssertEqual((RawLinearMaskAPI.capabilities["desktopMaskPreview"] as? [String: Any])?["modes"] as? [String],
      RawMaskOverlayMode.allCases.map(\.rawValue))
  }

  @MainActor func testRawRadialPreviewMatchesSampledFeatherWithoutContourBands() throws {
    let size = CGSize(width: 256, height: 256)
    let layout = try RawGeometryRenderer.layout(width: 256, height: 256, geometry: nil, crop: nil)
    let radial = RawRadialGradient(feather: 50)
    let mask = RawLocalMask(name: "Radial", full: PathPoint(0.16, 0.16), zero: PathPoint(0.84, 0.84), radial: radial)
    let geometry = try XCTUnwrap(radial.geometry(full: mask.full, zero: mask.zero, in: size))
    let image = try XCTUnwrap(RawMaskPreviewRaster.alpha(layout: layout, size: size, maximumSide: 256,
      sample: { mask.coverage(at: $0, size: size, radialGeometry: geometry) }))
    let data = try XCTUnwrap(image.dataProvider?.data) as Data
    let values = (128..<256).map { data[128 * image.bytesPerRow + $0 * 4 + 3] }
    let expected = (128..<256).map { x in
      let source = PathPoint((Double(x) + 0.5) / 256, 128.5 / 256)
      return UInt8((mask.coverage(at: source, size: size, radialGeometry: geometry) * 255).rounded())
    }
    XCTAssertEqual(values, expected)
    XCTAssertGreaterThan(Set(values).count, 60)
    XCTAssertEqual(values.first, 255)
    XCTAssertEqual(values.last, 0)
  }

  @MainActor func testRawGeometryPreviewAndHTTPPreserveTheOriginalAndUndo() async throws {
    let url = try XCTUnwrap(Bundle.module.url(forResource: "synthetic-bayer", withExtension: "dng", subdirectory: "Fixtures/Raw"))
    let bytes = try Data(contentsOf: url)
    let original = try RawSourceIO.open(bytes, fileName: url.lastPathComponent)
    let source = try XCTUnwrap(original.layers.first)
    var settings = try XCTUnwrap(source.smartObject?.rawDevelopment)
    var geometry = RawGeometrySettings()
    geometry.offsetX = 10
    geometry.constrainCrop = true
    settings.geometry = geometry
    let raster = try RawSourceIO.render(bytes, settings: settings, depth: original.depth).0
    XCTAssertLessThan(raster.width, original.width)
    XCTAssertLessThan(raster.height, original.height)
    XCTAssertTrue(try raster.isOpaque())

    let workspace = CameraRawWorkspace()
    defer { workspace.close() }
    var filter = RasterFilter(.cameraRaw)
    filter.cameraRaw = settings.adjustments
    let draft = FilterDraft(id: source.id, filter: filter, rawDevelopment: source.smartObject?.rawDevelopment)
    await workspace.prepare(document: original, draft: draft, retainRawOutput: true)
    workspace.changeSensor(settings)
    await workspace.task?.value
    let preview = try XCTUnwrap(workspace.developedRawPreview)
    XCTAssertEqual([preview.width, preview.height], [raster.width, raster.height])
    XCTAssertEqual(preview.layers.first?.coordinateTransform, .identity)
    XCTAssertEqual(preview.layers.first?.smartObject?.data, bytes)
    let opened = try RawOpenMode.copy.output(from: preview)
    XCTAssertEqual([opened.width, opened.height], [raster.width, raster.height])
    XCTAssertNil(opened.layers.first?.smartObject)
    workspace.undo()
    await workspace.task?.value
    XCTAssertEqual(workspace.developedRawPreview?.width, original.width)
    XCTAssertNil(workspace.sensorSettings?.geometry)

    let api = AutomationTests()
    try await api.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      var expected = original
      try RawSourceIO.command(in: original, layerID: source.id, settings: settings).apply(to: &expected)
      let params: [String: Any] = ["layerID": source.id.uuidString,
        "settings": ["geometry": ["offsetX": 10, "constrainCrop": true]]]
      let status = try await api.edit(service, shared, "raw.develop", params)
      XCTAssertEqual(status, 200)
      XCTAssertEqual(shared.store.document, expected)
      XCTAssertEqual(shared.store.document.layers.first?.smartObject?.data, bytes)
      XCTAssertEqual(shared.store.document.layers.first?.smartObject?.rawDevelopment?.geometry, geometry)
      let invalid = try await api.edit(service, shared, "raw.develop",
        ["layerID": source.id.uuidString, "settings": ["geometry": ["constrainCrop": 1]]])
      XCTAssertEqual(invalid, 400)
      XCTAssertEqual(shared.store.document, expected)
      let undo = try await api.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }

  @MainActor func testGuidedUprightHTTPResolvesTheProjectionAndCanClearGuidesWithoutResettingGeometry() async throws {
    let url = try XCTUnwrap(Bundle.module.url(forResource: "synthetic-bayer", withExtension: "dng", subdirectory: "Fixtures/Raw"))
    let bytes = try Data(contentsOf: url)
    let original = try RawSourceIO.open(bytes, fileName: url.lastPathComponent)
    let initial = try XCTUnwrap(original.layers.first)
    let guides: [[String: Any]] = [
      ["axis": "vertical", "start": ["x": 0.25, "y": 0.2], "end": ["x": 0.18, "y": 0.8]],
      ["axis": "vertical", "start": ["x": 0.7, "y": 0.2], "end": ["x": 0.79, "y": 0.8]],
    ]
    let api = AutomationTests()
    try await api.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let parameters: [String: Any] = ["layerID": initial.id.uuidString,
        "settings": ["geometry": ["guided": ["guides": guides], "scale": 102]]]
      let status = try await api.edit(service, shared, "raw.develop", parameters)
      XCTAssertEqual(status, 200)
      let corrected = shared.store.document
      let settings = try XCTUnwrap(corrected.layers.first?.smartObject?.rawDevelopment)
      let guided = try XCTUnwrap(settings.geometry?.guided)
      XCTAssertEqual(guided.guides.count, 2)
      let projection = try XCTUnwrap(guided.projection)
      for guide in guided.guides {
        let start = try projection.point(guide.start.x, guide.start.y)
        let end = try projection.point(guide.end.x, guide.end.y)
        XCTAssertEqual(start.x, end.x, accuracy: 1e-10)
      }
      XCTAssertEqual(corrected.layers.first?.smartObject?.data, bytes)
      let saved = try CameraRawXMP.read(CameraRawXMP.write(settings), into: RawDevelopment())
      XCTAssertEqual(saved.geometry, settings.geometry)

      service.setDocumentTransfersEnabled(true)
      let share = try XCTUnwrap(service.shares.first(where: { $0.document === shared }))
      let destination = "/v1/documents/\(share.id.uuidString)/smart-objects/\(initial.id.uuidString)/source.dng"
      let download = try await api.request(service, path: destination)
      XCTAssertEqual(download.0.statusCode, 200)
      XCTAssertGreaterThan(download.1.count, bytes.count)
      XCTAssertEqual(Data(download.1.dropFirst(8).prefix(bytes.count - 8)), Data(bytes.dropFirst(8)))
      let packet = try XCTUnwrap(RawSourceIO.embeddedDNGXMP(download.1))
      let xmp = try XCTUnwrap(CGImageMetadataCreateFromXMPData(packet as CFData))
      XCTAssertEqual(CGImageMetadataCopyStringValueWithPath(xmp, nil, "crs:UprightCenterNormX" as CFString) as String?, "0.5")
      XCTAssertEqual(CGImageMetadataCopyStringValueWithPath(xmp, nil, "crs:UprightFocalLength35mm" as CFString) as String?, "35")
      let reopened = try RawSourceIO.open(download.1, fileName: "Guide Copy.dng")
      XCTAssertEqual(reopened.layers.first?.smartObject?.rawDevelopment?.geometry, settings.geometry)
      XCTAssertEqual(shared.store.document, corrected)

      let cleared = try await api.edit(service, shared, "raw.develop", ["layerID": initial.id.uuidString,
        "settings": ["geometry": ["guided": NSNull()]]])
      XCTAssertEqual(cleared, 200)
      XCTAssertEqual(shared.store.document.layers.first?.smartObject?.rawDevelopment?.geometry?.scale, 102)
      XCTAssertNil(shared.store.document.layers.first?.smartObject?.rawDevelopment?.geometry?.guided)
      let undo = try await api.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, corrected)
    }
  }

  @MainActor func testPortableConstrainCropMatchesNativeAndAuthenticatedDownloads() async throws {
    let url = try XCTUnwrap(Bundle.module.url(forResource: "synthetic-bayer", withExtension: "dng", subdirectory: "Fixtures/Raw"))
    let source = try Data(contentsOf: url)
    let document = try RawSourceIO.open(source, fileName: url.lastPathComponent)
    let layer = try XCTUnwrap(document.layers.first)
    var requested = try XCTUnwrap(layer.smartObject?.rawDevelopment)
    requested.geometry = RawGeometrySettings()
    requested.geometry?.offsetX = 15
    requested.geometry?.constrainCrop = true
    let (raster, settings, info) = try RawSourceIO.render(source, settings: requested, depth: document.depth)
    XCTAssertLessThan(raster.width, document.width)
    let workspace = CameraRawWorkspace()
    defer { workspace.close() }
    var filter = RasterFilter(.cameraRaw)
    filter.cameraRaw = settings.adjustments
    await workspace.prepare(document: document,
      draft: FilterDraft(id: layer.id, filter: filter, rawDevelopment: layer.smartObject?.rawDevelopment), retainRawOutput: true)
    workspace.changeSensor(settings)
    await workspace.task?.value
    let native = try workspace.settingsData(xmp: true)

    func cropFields(_ packet: Data) throws -> [String] {
      let meta = try XCTUnwrap(CGImageMetadataCreateFromXMPData(packet as CFData))
      return try ["HasCrop", "CropTop", "CropLeft", "CropBottom", "CropRight", "CropConstrainToWarp"].map { key in
        try XCTUnwrap(CGImageMetadataCopyStringValueWithPath(meta, nil, "crs:\(key)" as CFString) as String?)
      }
    }

    let fields = try cropFields(native)
    XCTAssertEqual(fields.first, "True")
    XCTAssertEqual(fields.last, "1")
    XCTAssertNil(try CameraRawXMP.read(native, into: RawDevelopment()).crop)
    XCTAssertEqual(workspace.developedRawPreview?.width, raster.width)
    let test = AutomationTests()
    try await test.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: document)
      try service.share(shared)
      service.setDocumentTransfersEnabled(true)
      let id = try XCTUnwrap(service.shares.first?.id)
      let documentPath = "/v1/documents/\(id.uuidString)"
      let develop = try await test.edit(service, shared, "raw.develop",
        ["layerID": layer.id.uuidString, "settings": ["geometry": ["offsetX": 15, "constrainCrop": true]]])
      XCTAssertEqual(develop, 200)
      let expected = shared.store.document
      let download = try await test.request(service, path: documentPath + "/smart-objects/\(layer.id.uuidString)/source.dng")
      XCTAssertEqual(download.0.statusCode, 200)
      let packet = try XCTUnwrap(RawSourceIO.embeddedDNGXMP(download.1))
      XCTAssertEqual(try cropFields(packet), fields)
      let reopened = try RawSourceIO.open(download.1, fileName: "Reopened.dng")
      XCTAssertEqual([reopened.width, reopened.height], [raster.width, raster.height])
      XCTAssertNil(reopened.layers.first?.smartObject?.rawDevelopment?.crop)

      let rawJSON = try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings))
      var parameters: [String: Any] = ["mode": "raw", "settings": rawJSON,
        "sourceDimensions": ["width": info.nativeWidth, "height": info.nativeHeight]]
      let response = try await test.request(service, path: documentPath + "/commands", body: [
        "command": "cameraRaw.settings.convert", "revision": service.revision(shared.store), "parameters": parameters
      ])
      XCTAssertEqual(response.0.statusCode, 200)
      let result = try XCTUnwrap(JSONSerialization.jsonObject(with: response.1) as? [String: Any])
      let xmp = try XCTUnwrap(result["xmp"] as? String)
      XCTAssertEqual(try cropFields(Data(xmp.utf8)), fields)
      parameters["sourceDimensions"] = ["width": 65_000, "height": 65_000]
      let invalid = try await test.edit(service, shared, "cameraRaw.settings.convert", parameters)
      XCTAssertEqual(invalid, 400)
      XCTAssertEqual(shared.store.document, expected)
    }
  }

  @MainActor func testAutomaticUprightResolvesSameProjectionForNativePreviewAndHTTP() async throws {
    let url = try XCTUnwrap(Bundle.module.url(forResource: "synthetic-bayer", withExtension: "dng", subdirectory: "Fixtures/Raw"))
    let bytes = try Data(contentsOf: url)
    let original = try RawSourceIO.open(bytes, fileName: url.lastPathComponent)
    let layer = try XCTUnwrap(original.layers.first)
    var requested = try XCTUnwrap(layer.smartObject?.rawDevelopment)
    requested.geometry = RawGeometrySettings()
    requested.geometry?.upright = .init(mode: .auto)
    requested.geometry?.constrainCrop = true
    let workspace = CameraRawWorkspace()
    defer { workspace.close() }
    var filter = RasterFilter(.cameraRaw)
    filter.cameraRaw = requested.adjustments
    await workspace.prepare(document: original,
      draft: FilterDraft(id: layer.id, filter: filter, rawDevelopment: layer.smartObject?.rawDevelopment), retainRawOutput: true)
    workspace.changeSensor(requested)
    await workspace.task?.value
    let correction = try XCTUnwrap(workspace.sensorSettings?.geometry?.upright)
    XCTAssertNotNil(correction.projection)
    let preview = try XCTUnwrap(workspace.developedRawPreview)
    XCTAssertEqual(preview.layers.first?.smartObject?.data, bytes)
    let xmp = try workspace.settingsData(xmp: true)
    XCTAssertEqual(try CameraRawXMP.read(xmp, into: RawDevelopment()).geometry?.upright, correction)

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      service.setDocumentTransfersEnabled(true)
      let status = try await helper.edit(service, shared, "raw.develop", [
        "layerID": layer.id.uuidString,
        "settings": ["geometry": ["upright": ["mode": "auto"], "constrainCrop": true]],
      ])
      XCTAssertEqual(status, 200)
      let corrected = shared.store.document
      XCTAssertEqual(corrected.layers.first?.smartObject?.rawDevelopment?.geometry?.upright, correction)
      XCTAssertEqual(corrected.layers.first?.smartObject?.data, bytes)
      let share = try XCTUnwrap(service.shares.first)
      let path = "/v1/documents/\(share.id.uuidString)/smart-objects/\(layer.id.uuidString)/source.dng"
      let download = try await helper.request(service, path: path)
      XCTAssertEqual(download.0.statusCode, 200)
      let reopened = try RawSourceIO.open(download.1, fileName: "Upright.dng")
      XCTAssertEqual(reopened.layers.first?.smartObject?.rawDevelopment?.geometry?.upright, correction)
      XCTAssertEqual([reopened.width,reopened.height], [preview.width,preview.height])
      let invalid = try await helper.edit(service, shared, "raw.develop", [
        "layerID": layer.id.uuidString, "settings": ["geometry": ["upright": ["mode": "diagonal"]]],
      ])
      XCTAssertEqual(invalid, 400)
      XCTAssertEqual(shared.store.document, corrected)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }

  @MainActor func testStraightenedCropUsesTheSameNativeWorkspaceAndHTTPRenderWithoutChangingOriginal() async throws {
    let url = try XCTUnwrap(Bundle.module.url(forResource: "synthetic-bayer", withExtension: "dng", subdirectory: "Fixtures/Raw"))
    let bytes = try Data(contentsOf: url)
    let original = try RawSourceIO.open(bytes, fileName: url.lastPathComponent)
    let layer = try XCTUnwrap(original.layers.first)
    let sensor = try XCTUnwrap(layer.smartObject?.rawDevelopment)
    let framing = RawCropFraming(size: CGSize(width: original.width, height: original.height), angle: 12.5)
    let oversized = CGRect(x: -60, y: -40, width: 500, height: 500)
    let fitted = try framing.fitting(oversized)
    let fittedFrame = framing.current(fitted)
    XCTAssertEqual(fittedFrame.width, fittedFrame.height, accuracy: 0.0001)
    let inverse = try RawCropBounds.rotation(12.5, width: framing.size.width, height: framing.size.height).inverted()
    for x in [fittedFrame.minX, fittedFrame.maxX] {
      for y in [fittedFrame.minY, fittedFrame.maxY] {
        let point = inverse.point(x, y)
        XCTAssertTrue((-0.0001...(framing.size.width + 0.0001)).contains(point.x))
        XCTAssertTrue((-0.0001...(framing.size.height + 0.0001)).contains(point.y))
      }
    }
    for mask in 0..<16 {
      let modifiers: [NSEvent.ModifierFlags] = [.shift, .option, .command, .control]
      let flags = modifiers.enumerated().reduce(into: NSEvent.ModifierFlags()) { flags, entry in
        if mask & (1 << entry.offset) != 0 { flags.insert(entry.element) }
      }
      let shift = mask & 1 != 0, option = mask & 2 != 0
      let badge: ToolCursor.Badge? = shift ? (option ? .constrainCenter : .constrain) : (option ? .center : nil)
      XCTAssertEqual(ToolCursor.rawCrop(flags, aspectLocked: false), .symbol("crop", badge))
      XCTAssertEqual(ToolCursor.rawCrop(flags, aspectLocked: true), .symbol("crop", option ? .constrainCenter : .constrain))
    }
    let target = CGRect(x: 90, y: 95, width: 150, height: 150)
    let crop = try framing.fitting(target)
    XCTAssertEqual(framing.current(crop).width, target.width, accuracy: 0.0001)
    XCTAssertEqual(try XCTUnwrap(RawCropFraming.straighten(.zero, CGPoint(x: 100, y: 20))), -11.30993, accuracy: 0.0001)

    let workspace = CameraRawWorkspace()
    defer { workspace.close() }
    var filter = RasterFilter(.cameraRaw)
    filter.cameraRaw = sensor.adjustments
    await workspace.prepare(document: original, draft: FilterDraft(id: layer.id, filter: filter, rawDevelopment: sensor),
      retainRawOutput: true)
    await workspace.task?.value
    workspace.showCropEditor(true)
    let uncropped = try XCTUnwrap(workspace.cropPreview)
    XCTAssertEqual(workspace.cropPreviewSize, framing.size)
    workspace.changeCrop(crop)
    await workspace.task?.value
    let preview = try XCTUnwrap(workspace.developedRawPreview)
    XCTAssertTrue(workspace.cropPreview === uncropped)
    XCTAssertEqual([preview.width, preview.height], [150, 150])
    XCTAssertEqual(preview.layers.first?.smartObject?.data, bytes)
    workspace.undo()
    XCTAssertNil(workspace.sensorSettings?.crop)
    workspace.redo()
    await workspace.task?.value
    XCTAssertEqual(workspace.sensorSettings?.crop, crop)
    let nativeXMP = try workspace.settingsData(xmp: true)
    XCTAssertEqual(try CameraRawXMP.read(nativeXMP, into: RawDevelopment()).crop, crop)

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      service.setDocumentTransfersEnabled(true)
      var fields: [String: Any] = ["left": crop.left, "top": crop.top, "right": crop.right,
        "bottom": crop.bottom, "angle": 12.5]
      let status = try await helper.edit(service, shared, "raw.develop", [
        "layerID": layer.id.uuidString, "settings": ["crop": fields],
      ])
      XCTAssertEqual(status, 200)
      let corrected = shared.store.document
      XCTAssertEqual(corrected.layers.first?.content, preview.layers.first?.content)
      XCTAssertEqual(corrected.layers.first?.smartObject?.data, bytes)
      let share = try XCTUnwrap(service.shares.first)
      let path = "/v1/documents/\(share.id.uuidString)/smart-objects/\(layer.id.uuidString)/source.dng"
      let (response, download) = try await helper.request(service, path: path)
      XCTAssertEqual(response.statusCode, 200)
      let reopened = try RawSourceIO.open(download, fileName: "Straightened.dng")
      XCTAssertEqual(reopened.layers.first?.smartObject?.rawDevelopment?.crop, crop)
      XCTAssertEqual(reopened.layers.first?.content, preview.layers.first?.content)
      XCTAssertEqual(download[8..<bytes.count], bytes[8..<bytes.count])
      fields["angle"] = true
      let invalid = try await helper.edit(service, shared, "raw.develop", [
        "layerID": layer.id.uuidString, "settings": ["crop": fields],
      ])
      XCTAssertEqual(invalid, 400)
      XCTAssertEqual(shared.store.document, corrected)
    }
    workspace.changeCrop(nil)
    await workspace.task?.value
    XCTAssertNil(workspace.sensorSettings?.crop)
    XCTAssertEqual(workspace.developedRawPreview?.width, original.width)
  }

  func testRenderedGradientShortcutsMatchTheInstalledFilter() {
    let modifiers: [NSEvent.ModifierFlags] = [.command, .shift, .option, .control]
    for combination in 0..<16 {
      let flags = modifiers.enumerated().reduce(into: NSEvent.ModifierFlags()) { result, item in
        if combination & (1 << item.offset) != 0 { result.insert(item.element) }
      }
      XCTAssertEqual(RawMaskingShortcut.action("g", flags: flags, renderedFilter: true),
        combination == 0 ? .linear : nil)
      XCTAssertEqual(RawMaskingShortcut.action("j", flags: flags, renderedFilter: true),
        combination == 0 ? .radial : nil)
      XCTAssertNil(RawMaskingShortcut.action("g", flags: flags))
      XCTAssertNil(RawMaskingShortcut.action("j", flags: flags))
    }
    XCTAssertNil(RawMaskingShortcut.action("l", flags: [], renderedFilter: true))
    XCTAssertNil(RawMaskingShortcut.action("r", flags: [], renderedFilter: true))
  }

  @MainActor func testRawOrientationAfterCropMatchesHTTPAndDNGWithoutRewritingSensorData() async throws {
    let url = try XCTUnwrap(Bundle.module.url(forResource: "synthetic-bayer", withExtension: "dng", subdirectory: "Fixtures/Raw"))
    let bytes = try Data(contentsOf: url)
    var requested = RawDevelopment()
    requested.crop = try RawCropBounds(left: 0.2, top: 0.2, right: 0.8, bottom: 0.7, angle: 9)
    let original = try RawSourceIO.open(bytes, fileName: url.lastPathComponent, settings: requested)
    let layer = try XCTUnwrap(original.layers.first)
    let filter = RasterFilter(.cameraRaw)
    let workspace = CameraRawWorkspace()
    defer { workspace.close() }
    await workspace.prepare(document: original,
      draft: FilterDraft(id: layer.id, filter: filter, rawDevelopment: layer.smartObject?.rawDevelopment), retainRawOutput: true)
    await workspace.task?.value
    XCTAssertEqual(RawOrientationShortcuts.turn("[", flags: .command), .counterclockwise)
    XCTAssertEqual(RawOrientationShortcuts.turn("]", flags: .command), .clockwise)
    XCTAssertNil(RawOrientationShortcuts.turn("]", flags: [.command, .option]))
    XCTAssertNil(RawOrientationShortcuts.turn("[", flags: []))
    XCTAssertNil(RawOrientationShortcuts.turn("l", flags: []))
    XCTAssertNil(RawOrientationShortcuts.turn("r", flags: []))
    XCTAssertEqual(RawMaskingShortcut.action("l", flags: []), .linear)
    XCTAssertEqual(RawMaskingShortcut.action("r", flags: []), .radial)
    XCTAssertEqual(RawMaskingShortcut.action("l", flags: .shift), .addLinear)
    XCTAssertEqual(RawMaskingShortcut.action("u", flags: .shift), .luminance)
    XCTAssertEqual(RawMaskingShortcut.action("w", flags: []), .autoMask)
    XCTAssertEqual(RawMaskingShortcut.action("n", flags: []), .repeatComponent)
    XCTAssertEqual(RawMaskingShortcut.action("y", flags: []), .toggleOverlay)
    XCTAssertEqual(RawMaskingShortcut.action("v", flags: []), .toggleGuides)
    XCTAssertEqual(RawMaskingShortcut.action("x", flags: .option), .invertGroup)
    XCTAssertEqual(RawMaskingShortcut.action("x", flags: []), .invertComponent)
    XCTAssertEqual(RawMaskingShortcut.action("\u{7f}", flags: []), .deleteSelection)
    let modifiers: [NSEvent.ModifierFlags] = [.command, .shift, .option, .control]
    for combination in 1..<16 {
      let flags = modifiers.enumerated().reduce(into: NSEvent.ModifierFlags()) { result, item in
        if combination & (1 << item.offset) != 0 { result.insert(item.element) }
      }
      if flags != .option { XCTAssertNil(RawMaskingShortcut.action("x", flags: flags)) }
      for key in ["n", "y", "v", "\u{7f}"] {
        XCTAssertNil(RawMaskingShortcut.action(key, flags: flags), "Unexpected shortcut for \(key) with \(flags).")
      }
    }
    XCTAssertNil(RawMaskingShortcut.action("r", flags: .command))
    workspace.turn(.clockwise)
    workspace.turn(.horizontal)
    await workspace.task?.value
    XCTAssertEqual(workspace.sensorSettings?.orientation, .leftMirrored)
    XCTAssertEqual(workspace.sensorSettings?.crop, requested.crop)
    let preview = try XCTUnwrap(workspace.developedRawPreview)
    XCTAssertEqual([preview.width, preview.height], [original.height, original.width])
    guard case .raster(let baseline) = layer.content else { return XCTFail("Expected developed RAW pixels.") }
    XCTAssertEqual(preview.layers.first?.content, .raster(try RawOrientation.leftMirrored.applying(to: baseline)))
    workspace.undo()
    XCTAssertEqual(workspace.sensorSettings?.orientation, .right)
    workspace.redo()
    await workspace.task?.value

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      service.setDocumentTransfersEnabled(true)
      let status = try await helper.edit(service, shared, "raw.develop", [
        "layerID": layer.id.uuidString, "settings": ["orientation": 5],
      ])
      XCTAssertEqual(status, 200)
      let corrected = shared.store.document
      XCTAssertEqual(corrected.layers.first?.smartObject?.rawDevelopment?.orientation, .leftMirrored)
      XCTAssertEqual(corrected.layers.first?.smartObject?.data, bytes)
      XCTAssertEqual(corrected.layers.first?.content, preview.layers.first?.content)
      let share = try XCTUnwrap(service.shares.first)
      let path = "/v1/documents/\(share.id.uuidString)/smart-objects/\(layer.id.uuidString)/source.dng"
      let (response, data) = try await helper.request(service, path: path)
      XCTAssertEqual(response.statusCode, 200)
      XCTAssertEqual(data[8..<bytes.count], bytes[8..<bytes.count])
      XCTAssertEqual(try RawSourceIO.inspect(data).sourceOrientation, .leftMirrored)
      let reopened = try RawSourceIO.open(data, fileName: "Turned.dng")
      XCTAssertEqual(reopened.layers.first?.smartObject?.rawDevelopment?.orientation, .leftMirrored)
      XCTAssertEqual(reopened.layers.first?.smartObject?.rawDevelopment?.crop, requested.crop)
      XCTAssertEqual(reopened.layers.first?.content, preview.layers.first?.content)
      let invalid = try await helper.edit(service, shared, "raw.develop", [
        "layerID": layer.id.uuidString, "settings": ["orientation": true],
      ])
      XCTAssertEqual(invalid, 400)
      XCTAssertEqual(shared.store.document, corrected)
      let reset = try await helper.edit(service, shared, "raw.develop", [
        "layerID": layer.id.uuidString, "settings": ["orientation": NSNull()],
      ])
      XCTAssertEqual(reset, 200)
      XCTAssertNil(shared.store.document.layers.first?.smartObject?.rawDevelopment?.orientation)
      XCTAssertEqual(shared.store.document.layers.first?.content, layer.content)
    }
  }

  @MainActor func testCropPresetSurvivesNativeHistoryAPIOrientationAndDNGDownload() async throws {
    let url = try XCTUnwrap(Bundle.module.url(forResource: "synthetic-bayer", withExtension: "dng", subdirectory: "Fixtures/Raw"))
    let bytes = try Data(contentsOf: url)
    let document = try RawSourceIO.open(bytes, fileName: url.lastPathComponent)
    let layer = try XCTUnwrap(document.layers.first)
    let sensor = try XCTUnwrap(layer.smartObject?.rawDevelopment)
    let ratio = try RawCropRatio(width: 7, height: 4)
    let cropHeight = Double(document.width) * 4 / 7
    let startY = (Double(document.height) - cropHeight) / 2
    let endY = startY + cropHeight
    let crop = try RawCropBounds(left: 0, top: Float(startY / Double(document.height)), right: 1,
      bottom: Float(endY / Double(document.height)), aspectRatio: ratio)
    let expectedExtent = [Int(endY.rounded()) - Int(startY.rounded()), document.width]
    let size = CGSize(width: document.width, height: document.height)
    XCTAssertEqual(RawCropAspect.matching(ratio, size: size), .custom)
    XCTAssertEqual(RawCropAspect.matching(try RawCropRatio(width: 9, height: 16), size: size), .sixteenNine)

    let workspace = CameraRawWorkspace()
    defer { workspace.close() }
    await workspace.prepare(document: document,
      draft: FilterDraft(id: layer.id, filter: RasterFilter(.cameraRaw), rawDevelopment: sensor), retainRawOutput: true)
    workspace.changeCrop(crop)
    workspace.turn(.clockwise)
    await workspace.task?.value
    XCTAssertEqual(workspace.sensorSettings?.crop, crop)
    XCTAssertEqual(workspace.sensorSettings?.orientation, .right)
    let preview = try XCTUnwrap(workspace.developedRawPreview)
    XCTAssertEqual([preview.width, preview.height], expectedExtent)
    workspace.undo()
    XCTAssertEqual(workspace.sensorSettings?.crop?.aspectRatio, ratio)
    XCTAssertNil(workspace.sensorSettings?.orientation)
    workspace.undo()
    XCTAssertNil(workspace.sensorSettings?.crop)
    workspace.redo()
    workspace.redo()
    await workspace.task?.value
    let xmp = try workspace.settingsData(xmp: true)
    XCTAssertEqual(try CameraRawXMP.read(xmp, into: RawDevelopment()).crop?.aspectRatio, ratio)

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: document)
      try service.share(shared)
      service.setDocumentTransfersEnabled(true)
      let fields: [String: Any] = ["left": crop.left, "right": crop.right, "top": crop.top, "bottom": crop.bottom,
        "aspectRatio": ["width": 7, "height": 4]]
      let status = try await helper.edit(service, shared, "raw.develop", [
        "layerID": layer.id.uuidString, "settings": ["crop": fields, "orientation": 6],
      ])
      XCTAssertEqual(status, 200)
      XCTAssertEqual(shared.store.document.layers.first?.content, preview.layers.first?.content)
      XCTAssertEqual(shared.store.document.layers.first?.smartObject?.rawDevelopment?.crop, crop)
      let share = try XCTUnwrap(service.shares.first)
      let path = "/v1/documents/\(share.id.uuidString)/smart-objects/\(layer.id.uuidString)/source.dng"
      let (response, data) = try await helper.request(service, path: path)
      XCTAssertEqual(response.statusCode, 200)
      XCTAssertEqual(data[8..<bytes.count], bytes[8...])
      let reopened = try RawSourceIO.open(data, fileName: "Custom.dng")
      XCTAssertEqual([reopened.width, reopened.height], expectedExtent)
      XCTAssertEqual(reopened.layers.first?.smartObject?.rawDevelopment?.crop?.aspectRatio, ratio)

      let state = shared.store.document
      var malformed = fields
      malformed["aspectRatio"] = ["width": true, "height": 4]
      let bad = try await helper.edit(service, shared, "raw.develop", [
        "layerID": layer.id.uuidString, "settings": ["crop": malformed],
      ])
      XCTAssertEqual(bad, 400)
      XCTAssertEqual(shared.store.document, state)
    }
  }
}
