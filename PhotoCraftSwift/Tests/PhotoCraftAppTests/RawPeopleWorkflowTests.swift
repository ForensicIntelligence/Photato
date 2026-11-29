import Foundation
import ImageIO
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class RawPeopleWorkflowTests: XCTestCase {
  private func photoDNG(_ name: String, crop: IntRect? = nil) throws -> Data {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/Raw/\(name).jpg")
    let source = try XCTUnwrap(CGImageSourceCreateWithURL(fixture as CFURL, nil))
    let image = try XCTUnwrap(CGImageSourceCreateThumbnailAtIndex(source, 0, [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: 1000,
    ] as CFDictionary))
    let sourceSurface = try RasterIO.surface(image, depth: .f32)
    let surface = if let crop { try sourceSurface.cropped(to: crop) } else { sourceSurface }
    return try dng(surface)
  }

  private func dng(_ surface: Surface) throws -> Data {
    var document = try CraftDocument(width: surface.width, height: surface.height, depth: .f32)
    document.layers[0].content = .raster(surface)
    let output = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".dng")
    defer { try? FileManager.default.removeItem(at: output) }
    try RawLinearDNG.write(document, to: output, settings: .init())
    return try Data(contentsOf: output)
  }

  @MainActor func testAuthenticatedPeopleMaskPreservesRecipeOriginalAndUndo() async throws {
    let bytes = try photoDNG("people-watkins-nasa")
    let original = try RawSourceIO.open(bytes, fileName: "Watkins.dng")
    let layer = try XCTUnwrap(original.activeLayerID)
    let api = AutomationTests()
    try await api.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: original)
      try service.share(shared)
      let id = try XCTUnwrap(service.shares.first?.id)
      let revision = service.revision(shared.store)
      let (inspected, body) = try await api.request(service, path: "/v1/documents/\(id)/commands",
        body: ["command": "raw.inspect", "revision": revision,
               "parameters": ["layerID": layer.uuidString, "detectPeople": true]], timeout: 50)
      XCTAssertEqual(inspected.statusCode, 200)
      let result = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
      let people = try XCTUnwrap(result["people"] as? [[String: Any]])
      XCTAssertEqual(people.compactMap { $0["personIndex"] as? Int }, [1])
      let features = try XCTUnwrap(result["peopleFeatures"] as? [String])
      XCTAssertTrue(Set(features).isSuperset(of: ["entirePerson", "lips", "teeth"]))
      XCTAssertEqual(result["revision"] as? String, revision)
      XCTAssertEqual(shared.store.document, original)
      XCTAssertTrue(shared.store.session.undoStack.isEmpty)

      let invalid = try await api.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "automaticMask": ["region": "people", "features": ["entirePerson", "teeth"]]])
      XCTAssertEqual(invalid, 400)
      XCTAssertEqual(shared.store.document, original)
      let ok = try await api.edit(service, shared, "raw.develop",
        ["layerID": layer.uuidString, "automaticMask": ["region": "people", "personIndex": 1,
          "features": ["lips", "teeth"]]], timeout: 50)
      XCTAssertEqual(ok, 200)
      let edited = shared.store.document
      let settings = try XCTUnwrap(edited.layers[0].smartObject?.rawDevelopment)
      let group = try XCTUnwrap(settings.localMasks?.first)
      XCTAssertEqual(settings.localMasks?.count, 1)
      XCTAssertEqual(group.orderedComponents.compactMap { $0.automatic?.peopleRecipe?.features }, [[.lips], [.teeth]])
      XCTAssertTrue(group.orderedComponents.allSatisfy { $0.automatic?.peopleRecipe?.synchronizeAll == true })
      XCTAssertEqual(edited.minimumArchiveVersion, RawDevelopment.peopleMaskArchiveVersion)
      XCTAssertEqual(try NativeArchive.decode(NativeArchive.encodeChunked(edited)), edited)
      let packagedDNG = try RawSourceIO.dngWithSettings(bytes, settings: settings)
      let reopened = try RawSourceIO.open(packagedDNG, fileName: "Watkins reopened.dng")
      XCTAssertEqual(reopened.layers[0].smartObject?.rawDevelopment?.localMasks, settings.localMasks)
      XCTAssertEqual(edited.layers[0].smartObject?.data, bytes)
      XCTAssertEqual(shared.store.session.undoStack.count, 1)
      let undone = try await api.edit(service, shared, "history.undo")
      XCTAssertEqual(undone, 200)
      XCTAssertEqual(shared.store.document, original)
    }
  }

  func testSoloPersonSyncRedetectsAGroupAndRetainsCustomNames() async throws {
    let portrait = try photoDNG("people-watkins-nasa")
    let crew = try photoDNG("people-expedition70-nasa")
    let original = try RawSourceIO.open(portrait, fileName: "Watkins.dng")
    let layer = try XCTUnwrap(original.activeLayerID)
    let recipe = try RawPeopleMaskRecipe(personIndex: 1, features: [.teeth])
    let command = try await RawSourceIO.peopleMaskCommand(.init(recipe: recipe), in: original, layerID: layer, allInstances: true)
    var edited = original
    try command.apply(to: &edited)
    var donor = try XCTUnwrap(edited.layers[0].smartObject?.rawDevelopment)
    let sourceMask = try XCTUnwrap(donor.localMasks?.first?.primaryComponent.automatic)
    XCTAssertTrue(sourceMask.peopleRecipe?.synchronizeAll == true)
    donor.localMasks?[0].gradientName = "Retouch teeth"
    let recipient = try RawSourceIO.open(crew, fileName: "Crew.dng")
    let crewSource = try XCTUnwrap(recipient.layers[0].smartObject)
    let people = try await RawSourceIO.inspectPeople(crewSource, depth: .u16)
    XCTAssertEqual(people.choices.compactMap(\.personIndex), Array(1...7))
    let target = try XCTUnwrap(crewSource.rawDevelopment)
    let result = try await RawSourceIO.synchronizingMasks(from: donor, sourceSize: nil, into: target,
      data: crew, depth: .u16, mode: .merge)
    let transferred = try XCTUnwrap(result.localMasks?.first?.primaryComponent)
    let destinationMask = try XCTUnwrap(transferred.automatic)
    XCTAssertNotEqual(destinationMask, sourceMask)
    XCTAssertNil(destinationMask.peopleRecipe?.personIndex)
    XCTAssertEqual(destinationMask.peopleRecipe?.features, [.teeth])
    XCTAssertEqual(transferred.name, "Retouch teeth")
    XCTAssertEqual(result.localMasks?.first?.id, donor.localMasks?.first?.id)
    XCTAssertEqual(destinationMask.width, 1000)
    XCTAssertEqual(destinationMask.height, 800)
    XCTAssertEqual(crewSource.data, crew)
  }

  @MainActor func testAuthenticatedPeopleSyncKeepsFallbackAndEmptyRecipientsEditable() async throws {
    let groupBytes = try photoDNG("people-expedition70-nasa")
    let croppedBytes = try photoDNG("people-expedition70-nasa", crop: IntRect(x: 650, y: 0, width: 350, height: 800))
    let emptyBytes = try dng(Surface(width: 160, height: 100, depth: .f32, fill: Pixel(0.27, 0.35, 0.46, 1)))
    let group = try RawSourceIO.open(groupBytes, fileName: "Crew.dng")
    let cropped = try RawSourceIO.open(croppedBytes, fileName: "Two people.dng")
    let empty = try RawSourceIO.open(emptyBytes, fileName: "Blank scene.dng")
    let layer = try XCTUnwrap(group.activeLayerID)
    let recipe = try RawPeopleMaskRecipe(personIndex: 7, features: [.entirePerson])
    let command = try await RawSourceIO.peopleMaskCommand(.init(recipe: recipe), in: group, layerID: layer, allInstances: true)
    var initial = group
    try command.apply(to: &initial)
    var donor = try XCTUnwrap(initial.layers[0].smartObject?.rawDevelopment)
    donor.localMasks?[0][.exposure] = -1
    donor.localMasks?[0].inverted = true
    donor.localMasks?[0].name = "Crew member seven"
    try RawSourceIO.command(in: initial, layerID: layer, settings: donor).apply(to: &initial)
    try initial.layers.append(XCTUnwrap(cropped.layers.first))
    try initial.layers.append(XCTUnwrap(empty.layers.first))
    let recipientIDs = initial.layers.dropFirst().map { $0.id.uuidString }
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      shared.store.session = EditorSession(document: initial)
      try service.share(shared)
      let status = try await helper.edit(service, shared, "raw.synchronize", ["sourceLayerID": layer.uuidString,
        "targetLayerIDs": recipientIDs, "groups": ["Masking"], "maskMode": "replace"], timeout: 60)
      XCTAssertEqual(status, 200)
      let edited = shared.store.document
      XCTAssertEqual(edited.layers[0], initial.layers[0])
      XCTAssertEqual(shared.store.session.undoStack.count, 1)
      XCTAssertEqual(edited.layers[1].smartObject?.data, croppedBytes)
      XCTAssertEqual(edited.layers[2].smartObject?.data, emptyBytes)
      let fallback = try XCTUnwrap(edited.layers[1].smartObject?.rawDevelopment?.localMasks?.first)
      let unavailable = try XCTUnwrap(edited.layers[2].smartObject?.rawDevelopment?.localMasks?.first)
      XCTAssertEqual(fallback.name, "Crew member seven")
      XCTAssertEqual(fallback.automatic?.peopleRecipe?.personIndex, 7)
      let matched = try XCTUnwrap(fallback.automatic?.peopleRecipe?.matchedPersonIndex)
      XCTAssertTrue((1...2).contains(matched))
      XCTAssertNil(fallback.automatic?.unavailableCoverage)
      XCTAssertNil(unavailable.automatic?.peopleRecipe?.matchedPersonIndex)
      XCTAssertEqual(unavailable.automatic?.unavailableCoverage, true)
      XCTAssertEqual(unavailable.id, fallback.id)
      XCTAssertEqual(unavailable[.exposure], -1)
      XCTAssertTrue(unavailable.inverted)
      XCTAssertEqual(edited.layers[2].content, empty.layers[0].content)
      XCTAssertEqual(edited.minimumArchiveVersion, RawDevelopment.peopleMaskFallbackArchiveVersion)
      XCTAssertEqual(try NativeArchive.decode(NativeArchive.encodeChunked(edited)), edited)
      let undo = try await helper.edit(service, shared, "history.undo")
      XCTAssertEqual(undo, 200)
      XCTAssertEqual(shared.store.document, initial)
    }
  }
}
