import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class CameraRawXMPWorkflowTests: XCTestCase {
  private let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/Raw")

  private func reference(_ mode: String) throws -> Data {
    try Data(contentsOf: fixtures.appendingPathComponent("camera-raw-\(mode)-settings.xmp"))
  }

  func testAdobeMaskPinsFollowThePreviewAndKeepScopedComponentIDs() throws {
    let packet = try Data(contentsOf: fixtures.appendingPathComponent("camera-raw-pin-layout.xmp"))
    var settings = try CameraRawXMP.read(packet, into: RawDevelopment())
    let masks = try XCTUnwrap(settings.localMasks)
    let layout = try RawGeometryRenderer.layout(width: 800, height: 1000, geometry: nil, crop: nil)
    let pins = RawMaskPin.projected(in: masks, layout: layout)
    let observed: [(Double, Double)] = [(570, 330), (873, 760), (565, 290), (621, 346),
      (505, 555), (900, 450), (685, 676)]
    XCTAssertEqual(pins.count, observed.count)
    XCTAssertEqual(pins.map(\.kind), [.linearGradient, .linearGradient, .linearGradient, .linearGradient,
      .brush, .brush, .radialGradient])
    for (index, sample) in zip(pins.indices, observed) {
      // The multisample stroke uses the first saved dab. Its Adobe icon position has not been qualified.
      if index == 4 { continue }
      let pin = pins[index]
      XCTAssertEqual(334 + 751 * pin.position.x, sample.0, accuracy: 1)
      XCTAssertEqual(76 + 939 * pin.position.y, sample.1, accuracy: 1)
    }
    XCTAssertEqual(pins[4].position, masks[3].brush?.strokes.first?.dabs.first?.point)

    let mask = masks[2]
    let component = try XCTUnwrap(mask.additionalComponents?.first)
    let sibling = RawMaskPin.visible(in: masks, layout: layout, selectedMask: mask.id,
      selectedComponent: component.id, includeUnselected: false)
    XCTAssertEqual(sibling.map(\.id), [.init(mask: mask.id, component: mask.gradientID)])
    let withOthers = RawMaskPin.visible(in: masks, layout: layout, selectedMask: mask.id,
      selectedComponent: component.id, includeUnselected: true)
    XCTAssertEqual(withOthers.count, observed.count - 1)

    let duplicate = try settings.editMaskGroup(mask.id, action: .duplicate)
    let rotated = try layout.oriented(.right)
    let all = RawMaskPin.visible(in: try XCTUnwrap(settings.localMasks), layout: rotated,
      selectedMask: mask.id, selectedComponent: component.id, includeUnselected: true)
    let copied = try XCTUnwrap(all.first { $0.id == .init(mask: duplicate, component: component.id) })
    XCTAssertEqual(copied.position.x, 1 - pins[3].position.y, accuracy: 0.000_001)
    XCTAssertEqual(copied.position.y, pins[3].position.x, accuracy: 0.000_001)
    XCTAssertEqual(Set(all.map(\.id)).count, all.count)

    let crop = try RawCropBounds(left: 0, top: 0, right: 0.65, bottom: 0.5)
    let cropped = try RawGeometryRenderer.layout(width: 800, height: 1000, geometry: nil, crop: crop)
    let remaining = RawMaskPin.projected(in: masks, layout: cropped)
    XCTAssertFalse(remaining.contains { $0.id.mask == masks[1].id || $0.id.mask == masks[4].id })
    XCTAssertTrue(remaining.contains { $0.id.mask == mask.id })

    let sample = PathPoint(0.25, 0.75)
    let color = try RawColorRange(refine: 0.5, samples: [RawColorRange.Sample(points: [sample])])
    let sampledLight = try RawLuminanceRange(lowerFeather: 0, lowerFull: 0.1, upperFull: 0.6,
      upperFeather: 1, samplePoints: [sample])
    let manualLight = try RawLuminanceRange(lowerFeather: 0, lowerFull: 0.1, upperFull: 0.6, upperFeather: 1)
    let ranged = [
      RawLocalMask(name: "Color", full: .init(0, 0), zero: .init(1, 1), colorRange: color),
      RawLocalMask(name: "Sampled luminance", full: .init(0, 0), zero: .init(1, 1), luminance: sampledLight),
      RawLocalMask(name: "Luminance without a sample", full: .init(0, 0), zero: .init(1, 1), luminance: manualLight),
    ]
    let rangePins = RawMaskPin.projected(in: ranged, layout: layout)
    XCTAssertEqual(rangePins.map(\.kind), [.colorRange, .luminanceRange])
    XCTAssertEqual(rangePins.map(\.position), [sample, sample])
  }

  func testAdobeMixedMaskDeletionPreservesTheRemainingSubtractComponent() throws {
    let before = try Data(contentsOf: fixtures.appendingPathComponent("camera-raw-mixed-mask-before-delete.xmp"))
    let after = try Data(contentsOf: fixtures.appendingPathComponent("camera-raw-mixed-mask-after-delete.xmp"))
    var settings = try CameraRawXMP.read(before, into: RawDevelopment())
    let original = try XCTUnwrap(settings.localMasks?.first)
    XCTAssertEqual(original.orderedComponents.map(\.operation), [.add, .subtract])
    let surviving = try XCTUnwrap(original.additionalComponents?.first)
    try settings.deleteMaskComponent(in: original.id, componentID: original.gradientID)
    let expected = try CameraRawXMP.read(after, into: RawDevelopment())
    XCTAssertEqual(settings.localMasks, expected.localMasks)
    let updated = try XCTUnwrap(settings.localMasks?.first)
    XCTAssertEqual(updated.orderedComponents, [surviving])
    let sampler = try RawMaskCoverage(mask: updated, size: CGSize(width: 800, height: 1000))
    for x in stride(from: 0.0, through: 1, by: 0.125) {
      XCTAssertEqual(sampler.coverage(at: PathPoint(x, 0.4)), 0)
    }
    XCTAssertEqual(try CameraRawXMP.read(CameraRawXMP.write(settings), into: RawDevelopment()).localMasks, expected.localMasks)
  }

  @MainActor func testAuthenticatedRawInspectionReportsProjectedMaskPins() async throws {
    let image = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-bayer.dng"))
    let original = try RawSourceIO.open(image, fileName: "Mask pins.dng")
    let layer = try XCTUnwrap(original.activeLayerID)
    var settings = try XCTUnwrap(original.layers.first?.smartObject?.rawDevelopment)
    let mask = RawLocalMask(name: "Light", full: PathPoint(0.20, 0.30), zero: PathPoint(0.60, 0.50))
    settings.localMasks = [mask, mask.removingAllComponents(groupID: UUID(), groupName: "Empty")]
    settings.orientation = .right
    var before = original
    try RawSourceIO.command(in: original, layerID: layer, settings: settings).apply(to: &before)
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: before)
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.first?.id)
      let path = "/v1/documents/\(share)/commands"
      let inspect = try await helper.request(service, path: path,
        body: ["command": "raw.inspect", "revision": service.revision(shared.store),
          "parameters": ["layerID": layer.uuidString]])
      XCTAssertEqual(inspect.0.statusCode, 200)
      let state = try XCTUnwrap(JSONSerialization.jsonObject(with: inspect.1) as? [String: Any])
      let pins = try XCTUnwrap(state["maskPins"] as? [[String: Any]])
      XCTAssertEqual(pins.count, 1)
      let pin = try XCTUnwrap(pins.first)
      XCTAssertEqual(pin["maskID"] as? String, mask.id.uuidString)
      XCTAssertEqual(pin["componentID"] as? String, mask.gradientID.uuidString)
      XCTAssertEqual(pin["kind"] as? String, RawMaskPin.Kind.linearGradient.rawValue)
      let position = try XCTUnwrap(pin["position"] as? [String: Double])
      XCTAssertEqual(try XCTUnwrap(position["x"]), 0.6, accuracy: 0.000_001)
      XCTAssertEqual(try XCTUnwrap(position["y"]), 0.4, accuracy: 0.000_001)
      XCTAssertEqual(shared.store.document, before)
    }
  }

  func testAdobeEmptyMaskXMPExplicitlyClearsPreviouslyAppliedMasks() throws {
    let photo = try Data(contentsOf: fixtures.appendingPathComponent("camera-raw-group-before.xmp"))
    let deletion = try Data(contentsOf: fixtures.appendingPathComponent("camera-raw-last-component-deleted.xmp"))
    var original = try CameraRawXMP.read(photo, into: RawDevelopment())
    let group = try XCTUnwrap(original.localMasks?.last)
    original.localMasks = [group]
    original.adjustments.vibrance = 24
    var current = original
    let retained = try XCTUnwrap(group.orderedComponents.last)
    try current.deleteMaskComponent(in: group.id, componentID: group.gradientID)
    XCTAssertEqual(current.localMasks?.first?.orderedComponents, [retained])
    XCTAssertEqual(current.localMasks?.first?.id, group.id)
    XCTAssertEqual(current.localMasks?.first?.adjustments, group.adjustments)
    try current.deleteMaskComponent(in: group.id, componentID: retained.id)
    let empty = try XCTUnwrap(current.localMasks?.first)
    XCTAssertEqual(empty.id, group.id)
    XCTAssertEqual(empty.name, group.name)
    XCTAssertEqual(empty.adjustments, group.adjustments)
    XCTAssertEqual(empty.amount, group.amount)
    XCTAssertTrue(empty.orderedComponents.isEmpty)
    XCTAssertTrue(empty.isIdentity)
    XCTAssertThrowsError(try current.deleteMaskComponent(in: group.id, componentID: retained.id))
    let coverage = try RawAutomaticMask(region: .subject, coverage: SelectionMask(width: 2, height: 2, bytes: [0, 70, 220, 255]))
    let refilled = try RawAutomaticMaskEdit(region: .subject, target: group.id).applying(coverage, to: current)
    let refilledMask = try XCTUnwrap(refilled.settings.localMasks?.first)
    XCTAssertEqual(refilledMask.orderedComponents.map(\.id), [refilled.component])
    XCTAssertEqual(refilledMask.adjustments, empty.adjustments)
    XCTAssertNil(refilledMask.emptyGroup)
    XCTAssertEqual(try CameraRawXMP.read(deletion, into: original).localMasks, [])
    XCTAssertEqual(try CameraRawXMP.read(deletion, into: original).adjustments, original.adjustments)
    let emptyPacket = try CameraRawXMP.write(current)
    XCTAssertTrue(String(decoding: emptyPacket, as: UTF8.self).contains("MaskDeleteOption=\"1\""))
    XCTAssertEqual(try CameraRawXMP.read(emptyPacket, into: original).localMasks, [empty])

    _ = try current.editMaskGroup(group.id, action: .delete)
    let written = try CameraRawXMP.write(current, replacing: photo)
    XCTAssertEqual(try CameraRawXMP.read(written, into: original).localMasks, [])
    XCTAssertFalse(String(decoding: written, as: UTF8.self).contains("MaskGroupBasedCorrections"))
    let restored = try CameraRawXMP.write(original, replacing: written)
    XCTAssertEqual(try CameraRawXMP.read(restored, into: current).localMasks, original.localMasks)
    XCTAssertFalse(String(decoding: restored, as: UTF8.self).contains("MaskDeleteOption=\"1\""))
  }

  @MainActor func testAuthenticatedMaskDeletionPreservesEmptyGroupAndUndoHistory() async throws {
    let raw = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-bayer.dng"))
    let unadjusted = try RawSourceIO.open(raw, fileName: "Component deletion.dng")
    let layer = try XCTUnwrap(unadjusted.activeLayerID)
    var settings = try XCTUnwrap(unadjusted.layers.first?.smartObject?.rawDevelopment)
    let mask = RawLocalMask(name: "Portrait", full: PathPoint(0.12, 0.22), zero: PathPoint(0.6, 0.72),
      adjustments: ["exposure": -0.5])
    settings.localMasks = [mask]
    var before = unadjusted
    try RawSourceIO.command(in: unadjusted, layerID: layer, settings: settings).apply(to: &before)
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: before)
      try service.share(shared)
      let component = ["maskID": mask.id.uuidString, "componentID": mask.gradientID.uuidString]
      let request: [String: Any] = ["layerID": layer.uuidString, "maskComponentDelete": component]
      let mixed = request.merging(["maskComponentCopy": component]) { _, new in new }
      let refused = try await helper.edit(service, shared, "raw.develop", mixed)
      XCTAssertEqual(refused, 400)
      XCTAssertEqual(shared.store.document, before)
      let accepted = try await helper.edit(service, shared, "raw.develop", request)
      XCTAssertEqual(accepted, 200)
      let after = shared.store.document
      let object = try XCTUnwrap(after.layers.first?.smartObject)
      let empty = try XCTUnwrap(object.rawDevelopment?.localMasks?.first)
      XCTAssertTrue(empty.orderedComponents.isEmpty)
      XCTAssertEqual(empty.adjustments, mask.adjustments)
      XCTAssertEqual(object.data, raw)
      XCTAssertEqual(after.layers.first?.content, unadjusted.layers.first?.content)
      XCTAssertEqual(after.minimumArchiveVersion, RawDevelopment.emptyMaskGroupArchiveVersion)
      XCTAssertEqual(try NativeArchive.decode(NativeArchive.encodeChunked(after)), after)

      let stale = try await helper.edit(service, shared, "raw.develop", request)
      XCTAssertEqual(stale, 400)
      XCTAssertEqual(shared.store.document, after)
      let deletion = try await helper.edit(service, shared, "raw.develop", ["layerID": layer.uuidString,
        "maskGroupEdit": ["maskID": mask.id.uuidString, "action": "delete"]])
      XCTAssertEqual(deletion, 200)
      XCTAssertEqual(shared.store.document.layers.first?.smartObject?.rawDevelopment?.localMasks, [])
      let undoGroup = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undoGroup, 200)
      XCTAssertEqual(shared.store.document, after)
      let undoComponent = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undoComponent, 200)
      XCTAssertEqual(shared.store.document, before)
    }
  }

  func testAdobeMaskComponentCopiesMatchZoomAndEdgePlacement() throws {
    func recipe(_ file: String) throws -> RawDevelopment {
      let packet = try Data(contentsOf: fixtures.appendingPathComponent("camera-raw-\(file).xmp"))
      return try CameraRawXMP.read(packet, into: RawDevelopment())
    }
    let layout = try RawGeometryRenderer.layout(width: 800, height: 1000, geometry: nil, crop: nil)
    let source = try recipe("component-copies")
    let groups = try XCTUnwrap(source.localMasks)
    XCTAssertEqual(groups.count, 5)
    let zooms = [0.5, 0.5, 1, 1, 1]
    for (group, zoom) in zip(groups, zooms) {
      let expected = try XCTUnwrap(group.additionalComponents?.first)
      let original = group.primaryComponent
      XCTAssertNotEqual(original.id, expected.id)
      var settings = source
      settings.localMasks = [group.replacingComponents(original, remaining: [])]
      let displaySize = CGSize(width: 800 * zoom, height: 1000 * zoom)
      let id = try settings.duplicateMaskComponent(in: group.id, componentID: original.id) {
        try layout.componentCopyOffset($0, displaySize: displaySize)
      }
      let result = try XCTUnwrap(settings.localMasks?.first)
      let copy = try XCTUnwrap(result.additionalComponents?.first)
      XCTAssertEqual(result.primaryComponent, original)
      XCTAssertEqual(copy.id, id)
      XCTAssertNotEqual(id, original.id)
      XCTAssertEqual(copy.name, expected.name)
      XCTAssertEqual(copy.radial, expected.radial)
      if let brush = copy.brush {
        XCTAssertEqual(brush.strokes.map(\.id), expected.brush?.strokes.map(\.id))
        guard let wanted = expected.brush else { XCTFail("Adobe Brush recipe was dropped."); continue }
        for (actual, reference) in zip(brush.strokes, wanted.strokes) {
          XCTAssertEqual(actual.radius, reference.radius)
          XCTAssertEqual(actual.dabs.count, reference.dabs.count)
          for (dab, reference) in zip(actual.dabs, reference.dabs) {
            XCTAssertEqual(dab.point.x, reference.point.x, accuracy: 0.000_001)
            XCTAssertEqual(dab.point.y, reference.point.y, accuracy: 0.000_001)
            XCTAssertEqual(dab.samplesColor, reference.samplesColor)
          }
        }
      } else {
        for (actual, wanted) in [(copy.full, expected.full), (copy.zero, expected.zero)] {
          XCTAssertEqual(actual.x, wanted.x, accuracy: 0.000_001)
          XCTAssertEqual(actual.y, wanted.y, accuracy: 0.000_001)
        }
      }
    }

    let range = try XCTUnwrap(recipe("luminance-copy").localMasks?.first)
    let luminanceCopy = try XCTUnwrap(range.additionalComponents?.first)
    XCTAssertEqual(range.primaryComponent.luminance, luminanceCopy.luminance)
    XCTAssertNotNil(luminanceCopy.luminance)
    let rangeOffset = try layout.componentCopyOffset(range.primaryComponent, displaySize: CGSize(width: 800, height: 1000))
    XCTAssertEqual(rangeOffset, PathPoint(0, 0))
    XCTAssertEqual(try range.primaryComponent.duplicated(name: "Copy", offset: rangeOffset).luminance, luminanceCopy.luminance)

    let gradient = try XCTUnwrap(groups.first?.primaryComponent)
    let rotated = try layout.oriented(.right)
    let displayed = CGSize(width: 500, height: 400)
    let offset = try rotated.componentCopyOffset(gradient, displaySize: displayed)
    let copy = try gradient.duplicated(name: "Rotated copy", offset: offset)
    let before = try rotated.output(gradient.full)
    let after = try rotated.output(copy.full)
    XCTAssertEqual((after.x - before.x) * displayed.width, 56, accuracy: 0.000_001)
    XCTAssertEqual((after.y - before.y) * displayed.height, 56, accuracy: 0.000_001)
  }

  @MainActor func testAuthenticatedMaskComponentCopyUsesDisplaySizeAndKeepsHistory() async throws {
    let image = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-bayer.dng"))
    let original = try RawSourceIO.open(image, fileName: "Component copy.dng")
    let layer = try XCTUnwrap(original.activeLayerID)
    var settings = try XCTUnwrap(original.layers.first?.smartObject?.rawDevelopment)
    let mask = RawLocalMask(name: "Portrait", full: PathPoint(0.12, 0.22), zero: PathPoint(0.6, 0.72),
      adjustments: ["exposure": -0.5])
    settings.localMasks = [mask]
    var source = original
    try RawSourceIO.command(in: original, layerID: layer, settings: settings).apply(to: &source)
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: source)
      try service.share(shared)
      let fields = ["maskID": mask.id.uuidString, "componentID": mask.gradientID.uuidString]
      var invalid: [String: Any] = fields
      invalid["displaySize"] = ["width": 560]
      let rejected = try await helper.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "maskComponentCopy": invalid])
      XCTAssertEqual(rejected, 400)
      XCTAssertEqual(shared.store.document, source)
      let values: [String: Any] = ["maskID": mask.id.uuidString, "componentID": mask.gradientID.uuidString,
        "displaySize": ["width": 560, "height": 280]]
      let accepted = try await helper.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "maskComponentCopy": values], timeout: 30)
      XCTAssertEqual(accepted, 200)
      let document = shared.store.document
      let edited = try XCTUnwrap(document.layers.first?.smartObject)
      let group = try XCTUnwrap(edited.rawDevelopment?.localMasks?.first)
      let copy = try XCTUnwrap(group.additionalComponents?.first)
      XCTAssertEqual(group.id, mask.id)
      XCTAssertEqual(group.primaryComponent, mask.primaryComponent)
      XCTAssertEqual(group.adjustments, mask.adjustments)
      XCTAssertEqual(copy.full.x, mask.full.x + 0.1, accuracy: 0.000_001)
      XCTAssertEqual(copy.full.y, mask.full.y + 0.2, accuracy: 0.000_001)
      XCTAssertNotEqual(copy.id, mask.gradientID)
      XCTAssertEqual(edited.data, image)
      XCTAssertEqual(try NativeArchive.decode(NativeArchive.encode(document)), document)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, source)
    }
  }

  func testAdobeMaskGroupEditsKeepTheComponentsAndScopedIDs() throws {
    func groupSettings(_ name: String) throws -> RawDevelopment {
      try CameraRawXMP.read(Data(contentsOf: fixtures.appendingPathComponent("camera-raw-group-\(name).xmp")),
        into: RawDevelopment())
    }
    let before = try groupSettings("before")
    let referenceInverted = try groupSettings("inverted")
    let referenceDuplicate = try groupSettings("duplicated")
    let original = try XCTUnwrap(before.localMasks?.last)
    let inverted = try XCTUnwrap(referenceInverted.localMasks?.last)
    var editable = before
    XCTAssertEqual(try editable.editMaskGroup(original.id, action: .invert), original.id)
    XCTAssertEqual(editable.localMasks, referenceInverted.localMasks)
    XCTAssertEqual(try editable.editMaskGroup(original.id, action: .invert), original.id)
    XCTAssertEqual(editable.localMasks, before.localMasks)
    let duplicateID = try editable.editMaskGroup(original.id, action: .duplicateAndInvert)
    let duplicate = try XCTUnwrap(editable.localMasks?.last)
    let adobeDuplicate = try XCTUnwrap(referenceDuplicate.localMasks?.last)
    XCTAssertEqual(duplicateID, duplicate.id)
    XCTAssertNotEqual(duplicateID, original.id)
    XCTAssertEqual(duplicate.name, adobeDuplicate.name)
    XCTAssertEqual(duplicate.orderedComponents, adobeDuplicate.orderedComponents)
    XCTAssertEqual(duplicate.orderedComponents, inverted.orderedComponents)
    XCTAssertTrue(editable.requiresScopedMaskComponentArchive)
    XCTAssertNoThrow(try editable.validate())
    let xmp = try CameraRawXMP.write(editable)
    XCTAssertEqual(try CameraRawXMP.read(xmp, into: RawDevelopment()).localMasks, editable.localMasks)
    var duplicateOfFirst = before
    let first = try XCTUnwrap(before.localMasks?.first)
    _ = try duplicateOfFirst.editMaskGroup(first.id, action: .duplicate)
    let raw = try Data(contentsOf: fixtures.appendingPathComponent("camera-raw-group-before.xmp"))
    let updated = try CameraRawXMP.write(duplicateOfFirst, replacing: raw)
    XCTAssertEqual(try CameraRawXMP.read(updated, into: RawDevelopment()).localMasks, duplicateOfFirst.localMasks)

  }

  @MainActor func testAuthenticatedMaskGroupDuplicationAndInversionAreUndoable() async throws {
    let image = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-bayer.dng"))
    let document = try RawSourceIO.open(image, fileName: "Mask groups.dng")
    let layer = try XCTUnwrap(document.activeLayerID)
    var settings = try XCTUnwrap(document.layers.first?.smartObject?.rawDevelopment)
    let bounds = RawRadialGradient(feather: 60)
    let mask = RawLocalMask(name: "Portrait", full: PathPoint(0.2, 0.2), zero: PathPoint(0.6, 0.7),
      adjustments: ["exposure": -1], radial: bounds)
    settings.localMasks = [mask]
    var before = document
    try RawSourceIO.command(in: document, layerID: layer, settings: settings).apply(to: &before)

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: before)
      try service.share(shared)
      service.setDocumentTransfersEnabled(true)
      let share = try XCTUnwrap(service.shares.first?.id)
      let path = "/v1/documents/\(share)"
      let request: [String: Any] = ["layerID": layer.uuidString,
        "maskGroupEdit": ["maskID": mask.id.uuidString, "action": "duplicateAndInvert"]]
      let invalid = request.merging(["settings": ["exposure": 0.5]]) { _, new in new }
      let refused = try await helper.edit(service, shared, "raw.develop", invalid)
      XCTAssertEqual(refused, 400)
      XCTAssertEqual(shared.store.document, before)
      let accepted = try await helper.edit(service, shared, "raw.develop", request, timeout: 30)
      XCTAssertEqual(accepted, 200)
      let after = shared.store.document
      let object = try XCTUnwrap(after.layers.first?.smartObject)
      let masks = try XCTUnwrap(object.rawDevelopment?.localMasks)
      XCTAssertEqual(object.data, image)
      XCTAssertEqual(masks.count, 2)
      XCTAssertEqual(masks.first, mask)
      XCTAssertEqual(masks.last?.name, "Portrait Copy")
      XCTAssertEqual(masks.last?.gradientID, mask.gradientID)
      XCTAssertEqual(masks.last?.inverted, true)
      XCTAssertEqual(after.minimumArchiveVersion, RawDevelopment.scopedMaskComponentArchiveVersion)
      XCTAssertEqual(try NativeArchive.decode(NativeArchive.encode(after)), after)
      let exported = try await helper.request(service, path: path + "/smart-objects/\(layer)/source.dng")
      XCTAssertEqual(exported.0.statusCode, 200)
      let replay = try RawSourceIO.open(exported.1, fileName: "Groups replay.dng")
      XCTAssertEqual(replay.layers.first?.smartObject?.rawDevelopment?.localMasks, masks)
      XCTAssertEqual(replay.layers.first?.content, after.layers.first?.content)
      let undone = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undone, 200)
      XCTAssertEqual(shared.store.document, before)
    }
  }

  func testPhotoshopXMPUsesSeparateWhiteBalanceAndPreservesUnspecifiedSettings() throws {
    var base = RawDevelopment()
    base.temperature = 5000
    base.tint = 8
    base.exposure = 0.25
    base.decoderVersion = "Apple-test"
    let raw = try CameraRawXMP.read(reference("source"), into: base)
    XCTAssertNil(raw.temperature)
    XCTAssertNil(raw.tint)
    XCTAssertEqual(raw.exposure, 0.25)
    XCTAssertEqual(raw.decoderVersion, "Apple-test")
    XCTAssertEqual(raw.adjustments.exposure, 0.75)
    XCTAssertEqual(raw.adjustments.contrast, 21)
    XCTAssertEqual(raw.adjustments.highlights, -17)
    XCTAssertEqual(raw.adjustments.vibrance, 9)
    XCTAssertEqual(raw.adjustments.sharpenAmount, 40)
    XCTAssertTrue(raw.adjustments.pointCurve.isEmpty)
    let rendered = try CameraRawXMP.read(reference("filter"))
    XCTAssertEqual(rendered.exposure, -0.35)
    XCTAssertEqual(rendered.temperature, 31)
    XCTAssertEqual(rendered.tint, -24)
    XCTAssertEqual(rendered.vibrance, 12)
    let alias = String(decoding: try reference("filter"), as: UTF8.self)
      .replacingOccurrences(of: "xmlns:crs=", with: "xmlns:reference=")
      .replacingOccurrences(of: "crs:", with: "reference:")
    XCTAssertEqual(try CameraRawXMP.read(Data(alias.utf8)), rendered)
  }

  func testNativeXMPConvertsCurvesMixerAndGradingAndRejectsInvalidValues() throws {
    var settings = try CameraRawXMP.read(reference("filter"))
    settings.pointCurve = [[0, 0], [128, 173], [255, 255]]
    settings.pointCurveBlue = [[0, 19], [255, 242]]
    settings.curveSplits = [21, 48, 76]
    settings.hslHue[4] = -26
    settings.hslSat[2] = 35
    settings.gradeShadows.hue = 219
    settings.gradeShadows.sat = 11
    settings.gradeGlobal.lum = 7
    settings.vignetteStyle = "paintOverlay"
    settings.vignetteAmount = -15
    let xmp = try CameraRawXMP.write(settings)
    XCTAssertEqual(try CameraRawXMP.read(xmp), settings)
    var raw = RawDevelopment()
    raw.temperature = 6800
    raw.tint = -4
    raw.adjustments.exposure = 0.75
    XCTAssertEqual(try CameraRawXMP.read(CameraRawXMP.write(raw), into: RawDevelopment()), raw)
    let original = String(decoding: xmp, as: UTF8.self)
    let invalidValues = [
      original.replacingOccurrences(of: ">-0.35<", with: ">NaN<"),
      original.replacingOccurrences(of: ">128, 173<", with: ">0, 173<"),
      original.replacingOccurrences(of: ">3<", with: ">-9223372036854775808<"),
    ]
    for text in invalidValues {
      XCTAssertNotEqual(text, original)
      XCTAssertThrowsError(try CameraRawXMP.read(Data(text.utf8)))
    }
    XCTAssertThrowsError(try CameraRawXMP.read(Data(repeating: 0x20, count: CameraRawXMP.maximumBytes + 1)))
    XCTAssertThrowsError(try CameraRawXMP.read(Data("not XMP".utf8)))
  }

  @MainActor func testNativeRawWorkspaceXMPUsesDraftUndoAndKeepsJSONAndSource() async throws {
    let bytes = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-bayer.dng"))
    let document = try RawSourceIO.open(bytes, fileName: "Sensor.dng")
    let layer = document.layers[0]
    let model = CameraRawWorkspace()
    defer { model.close() }
    await model.prepare(document: document,
      draft: FilterDraft(id: layer.id, filter: RasterFilter(.cameraRaw), rawDevelopment: layer.smartObject?.rawDevelopment))
    XCTAssertTrue(model.ready)
    try model.loadSettings(reference("source"), xmp: true)
    await model.task?.value
    XCTAssertTrue(model.ready)
    XCTAssertEqual(model.settings.exposure, 0.75)
    XCTAssertEqual(model.undoStates.count, 1)
    model.error = "Previous load failed"
    try model.loadSettings(reference("source"), xmp: true)
    XCTAssertNil(model.error)
    XCTAssertEqual(model.undoStates.count, 1)
    let json = try model.settingsData(xmp: false)
    let xmp = try model.settingsData(xmp: true)
    XCTAssertEqual(LUTDocument(data: xmp).outputWrapper().regularFileContents, xmp)
    XCTAssertEqual(LUTDocument(data: xmp, filename: "Camera Raw.xmp").outputWrapper().preferredFilename, "Camera Raw.xmp")
    XCTAssertEqual(try RawDevelopment.decodeJSON(json), model.sensorSettings)
    XCTAssertEqual(try CameraRawXMP.read(xmp, into: RawDevelopment()).adjustments, model.settings)
    model.undo()
    await model.task?.value
    XCTAssertEqual(model.settings.exposure, 0)
    model.redo()
    await model.task?.value
    XCTAssertEqual(model.settings.exposure, 0.75)
    XCTAssertEqual(document.layers[0].smartObject?.data, bytes)
  }

  @MainActor func testAuthenticatedConversionAndRenderedFilterUseSameXMPAdjustments() async throws {
    let helper = AutomationTests()
    let data = try reference("filter")
    let xmp = String(decoding: data, as: UTF8.self)
    let parsed = try CameraRawXMP.read(data)
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      var original = try CraftDocument(width: 24, height: 18)
      original.layers[0].content = .raster(try Surface(width: 24, height: 18, fill: Pixel(0.45, 0.25, 0.6)))
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.first)
      let route = "/v1/documents/\(share.id)/commands"
      let revision = service.revision(shared.store)
      @MainActor func convert(_ fields: [String: Any]) async throws -> (HTTPURLResponse, Data) {
        try await helper.request(service, path: route, body: ["command": CameraRawXMPAPI.name,
          "revision": revision, "parameters": fields])
      }
      let loaded = try await convert(["mode": "rendered", "xmp": xmp])
      XCTAssertEqual(loaded.0.statusCode, 200, String(decoding: loaded.1, as: UTF8.self))
      let result = try XCTUnwrap(JSONSerialization.jsonObject(with: loaded.1) as? [String: Any])
      let settings = try XCTUnwrap(result["settings"])
      let json = try JSONSerialization.data(withJSONObject: settings)
      XCTAssertEqual(try CameraRawSettings.decodeJSON(json), parsed)
      let exported = try await convert(["mode": "rendered", "settings": settings])
      XCTAssertEqual(exported.0.statusCode, 200, String(decoding: exported.1, as: UTF8.self))
      let object = try XCTUnwrap(JSONSerialization.jsonObject(with: exported.1) as? [String: Any])
      let serialized = try XCTUnwrap(object["xmp"] as? String)
      XCTAssertEqual(try CameraRawXMP.read(Data(serialized.utf8)), parsed)
      let conflict = try await convert(["mode": "rendered", "xmp": xmp, "settings": settings])
      XCTAssertEqual(conflict.0.statusCode, 400)
      XCTAssertEqual(shared.store.document, original)
      XCTAssertEqual(service.revision(shared.store), revision)
      let layer = try XCTUnwrap(original.activeLayerID)
      var filter = RasterFilter(.cameraRaw)
      filter.cameraRaw = parsed
      var expected = original
      try Command.applyFilter(layer, filter).apply(to: &expected)
      XCTAssertNotEqual(expected, original)
      let status = try await helper.edit(service, shared, "filter.apply",
        ["layerID": layer.uuidString, "filter": ["kind": "cameraRaw", "cameraRaw": settings]])
      XCTAssertEqual(status, 200)
      XCTAssertEqual(shared.store.document, expected)
    }
  }

  @MainActor func testLuminanceRangeRawAPIRequiresCurrentArchiveAndIsUndoable() async throws {
    let image = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-bayer.dng"))
    let original = try RawSourceIO.open(image, fileName: "Luminance source.dng")
    let layer = try XCTUnwrap(original.activeLayerID)
    let base = try XCTUnwrap(original.layers.first?.smartObject?.rawDevelopment)
    let values = try RawLuminanceRange(lowerFeather: 0.12, lowerFull: 0.21, upperFull: 0.82, upperFeather: 0.96,
      samplePoints: [PathPoint(0.45, 0.55)])
    let range = RawMaskComponent(name: "Midtones", full: PathPoint(0, 0), zero: PathPoint(1, 1),
      operation: .intersect, luminance: values)
    let mask = RawLocalMask(name: "Dim only midtones", full: PathPoint(0.15, 0.4), zero: PathPoint(0.9, 0.4),
      adjustments: ["exposure": -1], additionalComponents: [range])
    var settings = base
    settings.localMasks = [mask]
    var expected = original
    try RawSourceIO.command(in: original, layerID: layer, settings: settings).apply(to: &expected)
    XCTAssertNotEqual(expected.layers[0].content, original.layers[0].content)
    XCTAssertEqual(expected.minimumArchiveVersion, RawDevelopment.luminanceMaskArchiveVersion)

    let portable = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(settings)) as? [String: Any])
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      service.setDocumentTransfersEnabled(true)
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.first)
      let path = "/v1/documents/\(share.id)"
      var invalidMask = mask
      invalidMask.additionalComponents?[0].radial = RawRadialGradient(feather: 50)
      var invalidSettings = settings
      invalidSettings.localMasks = [invalidMask]
      let invalid = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(invalidSettings))
        as? [String: Any])
      let rejected = try await helper.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "settings": invalid])
      XCTAssertEqual(rejected, 400)
      XCTAssertEqual(shared.store.document, original)
      let edited = try await helper.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "settings": portable], timeout: 30)
      XCTAssertEqual(edited, 200)
      XCTAssertEqual(shared.store.document, expected)
      let previous = try await helper.request(service, path: path + "/file.photato",
        headers: ["X-Photato-Archive-Version": String(RawDevelopment.compoundMaskArchiveVersion)])
      XCTAssertEqual(previous.0.statusCode, 422)
      let archive = try await helper.request(service, path: path + "/file.photato",
        headers: ["X-Photato-Archive-Version": String(RawDevelopment.luminanceMaskArchiveVersion)])
      XCTAssertEqual(archive.0.statusCode, 200)
      XCTAssertEqual(try NativeArchive.decode(archive.1), expected)
      let source = try await helper.request(service, path: path + "/smart-objects/\(layer)/source")
      XCTAssertEqual(source.1, image)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }

  @MainActor func testColorRangeRawAPIRequiresCurrentArchiveAndIsUndoable() async throws {
    let image = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-bayer.dng"))
    let original = try RawSourceIO.open(image, fileName: "Color source.dng")
    let layer = try XCTUnwrap(original.activeLayerID)
    let base = try XCTUnwrap(original.layers.first?.smartObject?.rawDevelopment)
    let sample = try RawColorRange.Sample(points: [PathPoint(0.45, 0.55)])
    let values = try RawColorRange(refine: 0.5, samples: [sample])
    let range = RawMaskComponent(name: "Sampled color", full: PathPoint(0, 0), zero: PathPoint(1, 1),
      operation: .intersect, colorRange: values)
    let mask = RawLocalMask(name: "Dim matching colors", full: PathPoint(0.15, 0.4), zero: PathPoint(0.9, 0.4),
      adjustments: ["exposure": -1], additionalComponents: [range])
    var settings = base
    settings.localMasks = [mask]
    var expected = original
    try RawSourceIO.command(in: original, layerID: layer, settings: settings).apply(to: &expected)
    XCTAssertNotEqual(expected.layers[0].content, original.layers[0].content)
    XCTAssertEqual(expected.minimumArchiveVersion, RawDevelopment.colorRangeMaskArchiveVersion)

    let packet = try CameraRawXMP.write(settings)
    XCTAssertEqual(try CameraRawXMP.read(packet, into: RawDevelopment()).localMasks, [mask])
    let readyDNG = try RawSourceIO.dngWithSettings(image, settings: settings)
    let reopened = try RawSourceIO.open(readyDNG, fileName: "Photato Color Range.dng")
    XCTAssertEqual(reopened.layers.first?.smartObject?.rawDevelopment?.localMasks, [mask])
    XCTAssertEqual(reopened.layers[0].content, expected.layers[0].content)

    let portable = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(settings)) as? [String: Any])
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      service.setDocumentTransfersEnabled(true)
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.first)
      let path = "/v1/documents/\(share.id)"
      var invalidMask = mask
      invalidMask.additionalComponents?[0].radial = RawRadialGradient(feather: 50)
      var invalidSettings = settings
      invalidSettings.localMasks = [invalidMask]
      let invalid = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(invalidSettings))
        as? [String: Any])
      let rejected = try await helper.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "settings": invalid])
      XCTAssertEqual(rejected, 400)
      XCTAssertEqual(shared.store.document, original)
      let edited = try await helper.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "settings": portable], timeout: 30)
      XCTAssertEqual(edited, 200)
      XCTAssertEqual(shared.store.document, expected)
      let previous = try await helper.request(service, path: path + "/file.photato",
        headers: ["X-Photato-Archive-Version": String(RawDevelopment.luminanceMaskArchiveVersion)])
      XCTAssertEqual(previous.0.statusCode, 422)
      let archive = try await helper.request(service, path: path + "/file.photato",
        headers: ["X-Photato-Archive-Version": String(RawDevelopment.colorRangeMaskArchiveVersion)])
      XCTAssertEqual(archive.0.statusCode, 200)
      XCTAssertEqual(try NativeArchive.decode(archive.1), expected)
      let source = try await helper.request(service, path: path + "/smart-objects/\(layer)/source")
      XCTAssertEqual(source.1, image)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }

  @MainActor func testBrushRawAPIPaintsErasesAndKeepsTheOriginalSource() async throws {
    let source = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-bayer.dng"))
    let original = try RawSourceIO.open(source, fileName: "Brush source.dng")
    let layer = try XCTUnwrap(original.activeLayerID)
    var settings = try XCTUnwrap(original.layers.first?.smartObject?.rawDevelopment)
    let center = PathPoint(0.5, 0.5)
    let paint = try RawBrushMask.Stroke(radius: 0.25, centerWeight: 0, flow: 0.5, density: 1,
      dabs: [.init(point: PathPoint(0.45, 0.5)), .init(point: center)])
    let erase = try RawBrushMask.Stroke(radius: 0.06, centerWeight: 1, flow: 1, density: 0,
      dabs: [.init(point: center)])
    // A multi-stroke settings document can exceed the former 32 KiB transport limit.
    let longPath = (0..<700).map { index in
      RawBrushMask.Dab(point: PathPoint(Double(index) / 1_024, 0.375))
    }
    let retained = try RawBrushMask.Stroke(enabled: false, radius: 0.03, centerWeight: 1, flow: 0.5,
      density: 1, dabs: longPath)
    let brush = try RawBrushMask(strokes: [paint, erase, retained])
    settings.localMasks = [RawLocalMask(name: "Brush correction", gradientName: "Brush 1",
      full: PathPoint(0, 0), zero: PathPoint(1, 1), adjustments: ["exposure": -1], brush: brush)]
    let bytes = try JSONEncoder().encode(settings)
    XCTAssertGreaterThan(bytes.count, 32_768)
    XCTAssertEqual(try RawDevelopment.decodeJSON(bytes), settings)
    let packet = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    var expected = original
    try RawSourceIO.command(in: original, layerID: layer, settings: settings).apply(to: &expected)
    XCTAssertNotEqual(expected.layers[0].content, original.layers[0].content)
    XCTAssertEqual(expected.minimumArchiveVersion, RawDevelopment.brushMaskArchiveVersion)
    let dng = try RawSourceIO.dngWithSettings(source, settings: settings)
    let reopened = try RawSourceIO.open(dng, fileName: "Brush settings.dng")
    XCTAssertEqual(reopened.layers.first?.smartObject?.rawDevelopment?.localMasks, settings.localMasks)
    XCTAssertEqual(reopened.layers[0].content, expected.layers[0].content)

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      service.setDocumentTransfersEnabled(true)
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.first)
      let path = "/v1/documents/\(share.id)"
      let edited = try await helper.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "settings": packet], timeout: 30)
      XCTAssertEqual(edited, 200)
      XCTAssertEqual(shared.store.document, expected)
      let previous = try await helper.request(service, path: path + "/file.photato",
        headers: ["X-Photato-Archive-Version": String(RawDevelopment.colorRangeMaskArchiveVersion)])
      XCTAssertEqual(previous.0.statusCode, 422)
      let archive = try await helper.request(service, path: path + "/file.photato",
        headers: ["X-Photato-Archive-Version": String(RawDevelopment.brushMaskArchiveVersion)])
      XCTAssertEqual(archive.0.statusCode, 200)
      XCTAssertEqual(try NativeArchive.decode(archive.1), expected)
      let originalFile = try await helper.request(service, path: path + "/smart-objects/\(layer)/source")
      XCTAssertEqual(originalFile.1, source)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }

  @MainActor func testCompoundGradientRawAPIKeepsGeometrySourceAndHistory() async throws {
    let image = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-bayer.dng"))
    let original = try RawSourceIO.open(image, fileName: "Compound source.dng")
    let layer = try XCTUnwrap(original.activeLayerID)
    let base = try XCTUnwrap(original.layers.first?.smartObject?.rawDevelopment)
    let trim = RawMaskComponent(name: "Trim", full: PathPoint(0.25, 0.35), zero: PathPoint(0.45, 0.5),
      operation: .subtract)
    let limit = RawMaskComponent(name: "Keep inside", full: PathPoint(0.17, 0.1), zero: PathPoint(0.81, 0.71),
      radial: RawRadialGradient(angleDegrees: 33, feather: 47), operation: .intersect)
    let mask = RawLocalMask(name: "Dim foreground", full: PathPoint(0.15, 0.4), zero: PathPoint(0.79, 0.45),
      adjustments: ["exposure": -1], additionalComponents: [trim, limit])
    var settings = base
    settings.orientation = .right
    settings.crop = try RawCropBounds(left: 0.125, top: 0.125, right: 0.875, bottom: 0.875)
    settings.localMasks = [mask]
    let recipe = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(settings)) as? [String: Any])
    let masks = try XCTUnwrap(recipe["localMasks"] as? [[String: Any]])
    var invalid = masks[0]
    let parts = try XCTUnwrap(invalid["additionalComponents"] as? [[String: Any]])
    invalid["additionalComponents"] = [parts[0], parts[0]]

    var expected = original
    try RawSourceIO.command(in: original, layerID: layer, settings: settings).apply(to: &expected)
    XCTAssertEqual(expected.width, original.width)
    XCTAssertEqual(expected.height, original.height)
    let object = try XCTUnwrap(expected.layers[0].smartObject)
    XCTAssertEqual(object.width, 288)
    XCTAssertEqual(object.height, 384)
    XCTAssertEqual(original.minimumArchiveVersion, 22)
    XCTAssertEqual(expected.minimumArchiveVersion, RawDevelopment.compoundMaskArchiveVersion)
    XCTAssertEqual(try NativeArchive.decode(NativeArchive.encode(expected)), expected)
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".photato")
    defer { try? FileManager.default.removeItem(at: file) }
    try NativeArchive.write(expected, to: file)
    XCTAssertEqual(try NativeArchive.read(file), expected)
    var unmaskedSettings = settings
    unmaskedSettings.localMasks = nil
    var unmasked = original
    try RawSourceIO.command(in: original, layerID: layer, settings: unmaskedSettings).apply(to: &unmasked)
    XCTAssertNotEqual(expected.layers[0].content, unmasked.layers[0].content)

    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      service.setDocumentTransfersEnabled(true)
      try service.share(shared)
      let shareID = try XCTUnwrap(service.shares.first?.id)
      let documentPath = "/v1/documents/\(shareID)"
      let rejected = try await helper.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "settings": ["localMasks": [invalid]]])
      XCTAssertEqual(rejected, 400)
      XCTAssertEqual(shared.store.document, original)
      let developed = try await helper.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "settings": recipe], timeout: 20)
      XCTAssertEqual(developed, 200)
      XCTAssertEqual(shared.store.document, expected)
      let latestVersion = String(RawDevelopment.compoundMaskArchiveVersion)
      let legacy = try await helper.request(service, path: documentPath + "/file.photato",
        headers: ["X-Photato-Archive-Version": String(ShapeDefinition.exteriorArchiveVersion)])
      XCTAssertEqual(legacy.0.statusCode, 422)
      XCTAssertTrue(String(decoding: legacy.1, as: UTF8.self).contains(latestVersion))
      let saved = try await helper.request(service, path: documentPath + "/file.photato",
        headers: ["X-Photato-Archive-Version": latestVersion])
      XCTAssertEqual(saved.0.statusCode, 200, String(decoding: saved.1, as: UTF8.self))
      XCTAssertEqual(try NativeArchive.decode(saved.1), expected)
      let retained = try await helper.request(service, path: documentPath + "/smart-objects/\(layer)/source")
      XCTAssertEqual(retained.0.statusCode, 200)
      XCTAssertEqual(retained.1, image)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
      let redo = try await helper.edit(service, shared, "history.redo")
      XCTAssertEqual(redo, 200)
      XCTAssertEqual(shared.store.document, expected)
    }
  }

  @MainActor func testRawDevelopXMPResetsAsShotAndUsesSharedTransaction() async throws {
    let image = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-bayer.dng"))
    var custom = RawDevelopment()
    custom.temperature = 5500
    custom.tint = 10
    custom.exposure = 0.2
    let original = try RawSourceIO.open(image, fileName: "Native source.dng", settings: custom)
    let xmp = try reference("source")
    let layer = try XCTUnwrap(original.activeLayerID)
    let base = try XCTUnwrap(original.layers.first?.smartObject?.rawDevelopment)
    let settings = try CameraRawXMP.read(xmp, into: base)
    var expected = original
    try RawSourceIO.command(in: original, layerID: layer, settings: settings).apply(to: &expected)
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let share = try XCTUnwrap(service.shares.first)
      let route = "/v1/documents/\(share.id)/commands"
      let text = String(decoding: xmp, as: UTF8.self)
      let converted = try await helper.request(service, path: route, body: ["command": CameraRawXMPAPI.name,
        "revision": service.revision(shared.store), "parameters": ["mode": "raw", "xmp": text]])
      XCTAssertEqual(converted.0.statusCode, 200, String(decoding: converted.1, as: UTF8.self))
      let object = try XCTUnwrap(JSONSerialization.jsonObject(with: converted.1) as? [String: Any])
      let portable = try XCTUnwrap(object["settings"] as? [String: Any])
      XCTAssertTrue(portable["temperature"] is NSNull)
      XCTAssertTrue(portable["tint"] is NSNull)
      let status = try await helper.edit(service, shared, "raw.develop", ["layerID": layer.uuidString, "xmp": text])
      XCTAssertEqual(status, 200)
      XCTAssertEqual(shared.store.document, expected)
      XCTAssertNil(shared.store.document.layers[0].smartObject?.rawDevelopment?.temperature)
      XCTAssertEqual(shared.store.document.layers[0].smartObject?.rawDevelopment?.exposure, 0.2)
      XCTAssertEqual(shared.store.document.layers[0].smartObject?.data, image)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }
}
