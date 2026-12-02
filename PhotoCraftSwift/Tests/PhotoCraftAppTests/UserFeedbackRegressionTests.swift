import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class UserFeedbackRegressionTests: XCTestCase {
  @MainActor func testFloatsAreIndependentAndBackgroundClickIsReadOnly() throws {
    _ = NSApplication.shared
    let controller = CraftDocumentController(workspaces: WorkspaceLibrary())
    let workspace = controller.documentWindows
    let first = CraftNSDocument(model: try CraftNSDocument.blankModel(width: 60, height: 40))
    let second = CraftNSDocument(model: try CraftNSDocument.blankModel(width: 60, height: 40))
    controller.addDocument(first)
    controller.addDocument(second)
    first.makeWindowControllers()
    second.makeWindowControllers()
    defer {
      first.close()
      second.close()
      if let frame = workspace.applicationFrame { workspace.closeGroup(frame) }
    }
    workspace.float(first)
    workspace.float(second)
    let earlier = try XCTUnwrap(workspace.group(for: first))
    let later = try XCTUnwrap(workspace.group(for: second))
    XCTAssertNil(earlier.window?.parent)
    XCTAssertNil(later.window?.parent)
    XCTAssertNotEqual(earlier.window?.frame.origin, later.window?.frame.origin)
    earlier.workspace.select(first)
    XCTAssertTrue(workspace.activeDocument === first)

    let store = first.store
    store.tool = .move
    let canvas = CraftCanvas(store: store)
    canvas.frame = CGRect(x: 0, y: 0, width: 140, height: 120)
    let point = CGPoint(x: 65, y: 55)
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
        timestamp: 0, windowNumber: 0, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
      if type == .leftMouseDown { canvas.mouseDown(with: event) } else { canvas.mouseUp(with: event) }
    }
    XCTAssertNil(store.error)
    XCTAssertNil(store.transformDraft)
    XCTAssertTrue(store.session.undoStack.isEmpty)
    later.workspace.select(second)
    XCTAssertTrue(workspace.activeDocument === second)
    first.close()
    second.close()
    XCTAssertEqual(workspace.applicationFrame?.window?.title, "Photato")
    XCTAssertNil(workspace.activeDocument)
  }

  @MainActor func testDraggingLockedBackgroundCopiesItAsEditableArtworkWithoutTouchingClipboard() async throws {
    let clipboard = MemoryClipboard()
    let model = try CraftNSDocument.blankModel(width: 8, height: 6)
    let source = EditorStore(document: model, clipboard: clipboard)
    let target = EditorStore(document: try CraftNSDocument.blankModel(width: 20, height: 20), clipboard: clipboard)
    defer { source.renderTask?.cancel(); target.renderTask?.cancel() }
    let before = target.document
    XCTAssertTrue(source.activeLayer?.isBackground == true)
    let drag = CanvasArtworkDrag(store: source, origin: CGPoint(x: 2, y: 3))
    XCTAssertFalse(drag.canCopy(to: source))
    XCTAssertTrue(drag.copy(to: target, at: CGPoint(x: 6, y: 10), centered: false))
    await target.geometryTask?.value
    XCTAssertNil(target.error)
    XCTAssertEqual(target.document.layers.count, 2)
    XCTAssertEqual(target.activeLayer?.x, 4)
    XCTAssertEqual(target.activeLayer?.y, 7)
    XCTAssertFalse(target.activeLayer?.isBackground ?? true)
    XCTAssertFalse(target.activeLayer?.protection.locksPosition ?? true)
    XCTAssertEqual(source.document, model)
    XCTAssertTrue(source.session.undoStack.isEmpty)
    XCTAssertEqual(clipboard.changeCount, 0)
    await target.undo()
    XCTAssertEqual(target.document, before)
  }

  @MainActor func testHTTPPasteAtPointMatchesTheDragAndRejectsMissingCoordinates() async throws {
    let helper = AutomationTests()
    try await helper.withService(actions: ActionLibrary(), pressedMouseButtons: { 0 }) { service, document in
      let model = try CraftNSDocument.blankModel(width: 8, height: 6)
      let clipboard = try ClipboardRenderer.copy(model, layerIDs: [try XCTUnwrap(model.activeLayerID)])
      var destination = try CraftNSDocument.blankModel(width: 20, height: 20)
      destination.selection = IntRect(x: 12, y: 13, width: 3, height: 3)
      document.store.session = EditorSession(document: destination)
      try service.share(document)
      let route: [String: Any] = ["payloadBase64": try clipboard.encoded().base64EncodedString(), "placement": "atPoint"]
      let bad = try await helper.edit(service, document, "clipboard.paste", route)
      XCTAssertEqual(bad, 400)
      XCTAssertEqual(document.store.document, destination)
      var valid = route
      valid["center"] = [8, 10]
      let result = try await helper.edit(service, document, "clipboard.paste", valid)
      XCTAssertEqual(result, 200)
      XCTAssertEqual(document.store.activeLayer?.x, 4)
      XCTAssertEqual(document.store.activeLayer?.y, 7)
      XCTAssertEqual(document.store.session.undoStack.count, 1)
      let undone = try await helper.edit(service, document, "history.undo")
      XCTAssertEqual(undone, 200)
      XCTAssertEqual(document.store.document, destination)
    }
  }

  @MainActor func testMidtoneMappingAndMemoryPolicy() {
    for gamma: Float in [0.1, 0.7, 1, 2, 9.99] {
      let level = LevelsChannel(inputBlack: 27, inputWhite: 231, gamma: gamma)
      let location = LevelsHandleTrack.midtonePosition(level)
      XCTAssertGreaterThan(location, 27)
      XCTAssertLessThan(location, 231)
      XCTAssertEqual(LevelsHandleTrack.gamma(at: location, in: level), Double(gamma), accuracy: 0.00001)
    }
    XCTAssertTrue(LocalGenerativeFill.prefersReducedMemory(physicalMemory: 16 << 30))
    XCTAssertFalse(LocalGenerativeFill.prefersReducedMemory(physicalMemory: 24 << 30))
    XCTAssertEqual(LocalGenerativeFill.defaultVariationCount(physicalMemory: 16 << 30), 1)
    XCTAssertEqual(LocalGenerativeFill.defaultVariationCount(physicalMemory: 24 << 30), 3)
  }

  @MainActor func testGeneratedPhotoshopDownloadUsesTheSameEditableCopyAsDesktop() async throws {
    let helper = AutomationTests()
    let fixture = GeneratedVariationTests()
    let (model, _) = try fixture.append(Pixel(0, 0, 1), to: fixture.source())
    try await helper.withService(actions: ActionLibrary(), pressedMouseButtons: { 0 }) { service, document in
      document.store.session = EditorSession(document: model)
      try service.share(document)
      service.setDocumentTransfersEnabled(true)
      let id = try XCTUnwrap(service.shares.first?.id)
      let response = try await helper.request(service, path: "/v1/documents/\(id)/file.psd")
      XCTAssertEqual(response.0.statusCode, 200)
      guard case .file(let file) = try DocumentIO.prepareOutput(model, format: .psd, persistence: false) else {
        return XCTFail("Expected a staged desktop PSD.")
      }
      XCTAssertEqual(response.1, try Data(contentsOf: file.url))
      XCTAssertEqual(document.store.document, model)
      XCTAssertTrue(document.store.session.undoStack.isEmpty)
    }
  }

  func testPhotoshopCopyUsesLayeredPSDForGeneratedAlternatives() throws {
    let fixture = GeneratedVariationTests()
    let (document, original) = try fixture.append(Pixel(0, 0, 1), to: fixture.source())
    for format: DocumentIO.Format in [.psd, .psb] {
      let output = try DocumentIO.prepareOutput(document, format: format, persistence: false)
      guard case .file(let file) = output else { return XCTFail("Expected a staged Photoshop document.") }
      let data = try Data(contentsOf: file.url)
      let read = try PSDCodec.read(data)
      XCTAssertEqual(read.layers.count, document.layers.count)
      XCTAssertEqual(try Renderer.composite(read), try Renderer.composite(document))
      let layer = try XCTUnwrap(read.layers.last)
      let object = try XCTUnwrap(layer.smartObject)
      XCTAssertEqual(object.mediaType, "image/vnd.adobe.photoshop")
      XCTAssertTrue(object.data.starts(with: Data("8BPS".utf8)))
      let cmls = try XCTUnwrap(object.data.range(of: Data("8BIMcmls".utf8)))
      let length = object.data[cmls.upperBound + 4..<cmls.upperBound + 8].reduce(0) { ($0 << 8) | Int($1) }
      XCTAssertGreaterThan(length, 0)
      XCTAssertEqual(length % 4, 0)
      XCTAssertNil(layer.sourceTags?[GeneratedVariations.key])
      let inner = try SmartObjectIO.sourceDocument(object)
      XCTAssertEqual(inner.layers.count, 2)
      XCTAssertEqual(inner.layerComps?.comps.count, 2)
      XCTAssertEqual(try GeneratedVariations.read(XCTUnwrap(document.layers.last)), original)
      if let directory = ProcessInfo.processInfo.environment["PHOTATO_FEEDBACK_FIXTURE_DIR"] {
        try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("Generated-feedback.\(format.rawValue)"))
      }
    }
  }
}
