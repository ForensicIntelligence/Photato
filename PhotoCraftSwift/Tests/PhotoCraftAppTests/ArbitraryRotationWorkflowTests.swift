import AppKit
import Foundation
import PhotoCraftCore
@testable import PhotoCraft
import XCTest

final class ArbitraryRotationWorkflowTests: XCTestCase {
  @MainActor
  func testMenuBindsArbitraryRotationToTheNativeSheetAction() throws {
    _ = NSApplication.shared
    let delegate = AppDelegate(workspaces: WorkspaceLibrary())
    delegate.buildMenus()
    let item = try XCTUnwrap(NSApp.mainMenu?.item(withTitle: "Image")?.submenu?
      .item(withTitle: "Image Rotation")?.submenu?.item(withTitle: "Arbitrary…"))
    XCTAssertEqual(item.action, #selector(AppDelegate.rotateArbitraryCanvas))
    XCTAssertEqual(item.keyEquivalent, "")
    XCTAssertFalse(delegate.validateMenuItem(item))
  }

  @MainActor
  func testAuthenticatedArbitraryRotationMatchesTheNativeTransactionAndUndoes() async throws {
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      var input = try CraftDocument(width: 12, height: 8)
      var pixels = try Surface(width: 12, height: 8)
      for y in 0..<8 {
        for x in 0..<12 {
          pixels.setPixel(x: x, y: y, Pixel(Float(x) / 11, Float(y) / 7, 0.3, 1))
        }
      }
      input.layers[0].content = .raster(pixels)
      try Command.backgroundLayer(.fromLayer(input.layers[0].id, .white)).apply(to: &input)
      let options = ArbitraryCanvasRotation(degrees: 30, background: Pixel(0.25, 0.5, 0.75, 1))
      var expected = input
      try Command.rotateCanvasAngle(options).apply(to: &expected)
      shared.store.session = EditorSession(document: input)
      try service.share(shared)
      let target = try XCTUnwrap(service.shares.first?.id)
      let endpoint = "/v1/documents/\(target)/commands"

      let (response, data) = try await helper.request(service, path: endpoint, body: [
        "command": "document.rotateArbitrary", "revision": service.revision(shared.store),
        "parameters": ["degrees": 30, "backgroundColor": [0.25, 0.5, 0.75, 1]],
      ])
      XCTAssertEqual(response.statusCode, 200, String(decoding: data, as: UTF8.self))
      XCTAssertEqual(shared.store.document, expected)
      XCTAssertEqual(shared.store.session.undoStack.last?.label, "Image Rotation")

      let (badResponse, _) = try await helper.request(service, path: endpoint, body: [
        "command": "document.rotateArbitrary", "revision": service.revision(shared.store),
        "parameters": ["degrees": 30, "backgroundColor": [0.25, 0.5, 0.75]],
      ])
      XCTAssertEqual(badResponse.statusCode, 400)
      XCTAssertEqual(shared.store.document, expected)
      try shared.store.session.undo()
      XCTAssertEqual(shared.store.document, input)
    }
  }

  func testPortableActionRoundTripUsesVersion82() throws {
    let document = try CraftDocument(width: 20, height: 12)
    let stored = ActionOperation(recording: .rotateCanvasAngle(.init(degrees: -15)), in: document)
    let action = RecordedAction(name: "Rotate", steps: [RecordedActionStep(name: "Image Rotation", operation: stored)])
    let file = ActionLibraryFile(actions: [action])
    XCTAssertEqual(file.requiredVersion, 82)
    let reopened = try ActionLibraryFile.decode(file.encoded())
    let operation = try XCTUnwrap(reopened.actions.first?.steps.first?.operation)
    let command = try XCTUnwrap(operation.command(in: document))
    var replay = document
    try command.apply(to: &replay)
    let expected = try ArbitraryCanvasRotation(degrees: -15).plan(width: 20, height: 12)
    XCTAssertEqual(replay.width, expected.width)
    XCTAssertEqual(replay.height, expected.height)
  }
}
