import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class UserFeedbackRegressionTests: XCTestCase {

  @MainActor func testLaunchAndReopenKeepTheWorkspaceEmptyUntilAnExplicitNewDocument() throws {
    let application = NSApplication.shared
    let delegate = AppDelegate(workspaces: WorkspaceLibrary())
    let windows = delegate.controller.documentWindows
    defer { if let frame = windows.applicationFrame { windows.closeGroup(frame) } }
    XCTAssertTrue(delegate.applicationOpenUntitledFile(application))
    XCTAssertTrue(delegate.controller.documents.isEmpty)
    XCTAssertNil(windows.activeDocument)
    XCTAssertEqual(windows.applicationFrame?.window?.title, "Photato")
    XCTAssertFalse(delegate.applicationShouldHandleReopen(application, hasVisibleWindows: true))
    XCTAssertTrue(delegate.controller.documents.isEmpty)
  }

  @MainActor func testNewWindowsDefaultToFloatingAndHonorTheSavedTabMode() throws {
    _ = NSApplication.shared
    let suite = "Photato.PresentationTests." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let controller = CraftDocumentController(workspaces: WorkspaceLibrary())
    let windows = controller.documentWindows
    windows.usePresentationDefaults(defaults)
    // Default matches Photoshop (documents open as tabs); toggling to floating opens floating windows and persists.
    XCTAssertTrue(windows.opensAsTabs)
    windows.opensAsTabs = false
    let first = CraftNSDocument(model: try CraftNSDocument.blankModel(width: 72, height: 50))
    let second = CraftNSDocument(model: try CraftNSDocument.blankModel(width: 84, height: 60))
    defer {
      first.close()
      second.close()
      if let frame = windows.applicationFrame { windows.closeGroup(frame) }
    }
    controller.addDocument(first)
    first.makeWindowControllers()
    XCTAssertEqual(windows.group(for: first)?.workspace.floating, true)
    XCTAssertTrue(windows.applicationFrame?.workspace.documents.isEmpty == true)
    windows.opensAsTabs = true
    controller.addDocument(second)
    second.makeWindowControllers()
    XCTAssertTrue(windows.group(for: second) === windows.applicationFrame)
    XCTAssertEqual(windows.group(for: first)?.workspace.floating, true)
    let reopened = DocumentWindows()
    reopened.usePresentationDefaults(defaults)
    XCTAssertTrue(reopened.opensAsTabs)
  }

  @MainActor func testFilterAndLayerStyleUseMovableChildPanelsAndCancelOnClose() async throws {
    _ = NSApplication.shared
    var document = try CraftDocument(width: 16, height: 12)
    let layer = Layer(name: "Artwork", content: .raster(try Surface(width: 8, height: 6, fill: .white)))
    document.layers = [layer]
    document.activeLayerID = layer.id
    let store = EditorStore(document: document)
    let parent = PhotatoWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 240),
      styleMask: [.titled, .closable], backing: .buffered, defer: false)
    parent.isReleasedWhenClosed = false
    let anchor = NSView(frame: .zero)
    parent.contentView = anchor
    let coordinator = DocumentPreviewPanels.Coordinator()
    defer { coordinator.close(); parent.close(); store.renderTask?.cancel() }
    parent.orderFront(nil)

    store.beginLayerStyle(.dropShadow)
    let style = try XCTUnwrap(store.layerStyleDraft)
    coordinator.update(.style(style.sessionID), store: store, anchor: anchor)
    for _ in 0..<20 where parent.childWindows?.isEmpty != false {
      try await Task.sleep(for: .milliseconds(10))
    }
    let stylePanel = try XCTUnwrap(parent.childWindows?.first)
    XCTAssertEqual(stylePanel.title, "Layer Style")
    XCTAssertTrue(stylePanel.isMovable)
    XCTAssertNil(parent.attachedSheet)
    stylePanel.performClose(nil)
    XCTAssertNil(store.layerStyleDraft)
    XCTAssertTrue(parent.childWindows?.isEmpty ?? true)

    store.filterDraft = FilterDraft(id: layer.id, filter: RasterFilter(.reduceNoise))
    coordinator.update(.filter(layer.id), store: store, anchor: anchor)
    for _ in 0..<20 where parent.childWindows?.isEmpty != false {
      try await Task.sleep(for: .milliseconds(10))
    }
    let filterPanel = try XCTUnwrap(parent.childWindows?.first)
    XCTAssertEqual(filterPanel.title, "Reduce Noise")
    XCTAssertTrue(filterPanel.isMovable)
    XCTAssertNil(parent.attachedSheet)
    filterPanel.performClose(nil)
    XCTAssertNil(store.filterDraft)
    XCTAssertTrue(parent.childWindows?.isEmpty ?? true)
  }

  @MainActor func testWheelPanUsesTheNativeDeltaWithoutInvertingItAgain() throws {
    _ = NSApplication.shared
    let store = EditorStore(document: try CraftNSDocument.blankModel(width: 256, height: 256))
    store.zoom = 2
    let canvas = CraftCanvas(store: store)
    canvas.frame = CGRect(x: 0, y: 0, width: 180, height: 180)
    canvas.synchronizeViewport()
    defer { store.renderTask?.cancel() }
    let scroll = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel,
      wheelCount: 2, wheel1: -24, wheel2: 12, wheel3: 0))
    scroll.flags = []
    let event = try XCTUnwrap(NSEvent(cgEvent: scroll))
    XCTAssertLessThan(event.scrollingDeltaY, 0)
    XCTAssertGreaterThan(event.scrollingDeltaX, 0)
    canvas.scrollWheel(with: event)
    XCTAssertEqual(store.pan.width, event.scrollingDeltaX, accuracy: 0.01)
    XCTAssertEqual(store.pan.height, event.scrollingDeltaY, accuracy: 0.01)
  }

  @MainActor func testAnIndividualAppliedDropShadowReopensTheSameEffect() throws {
    var document = try CraftDocument(width: 16, height: 16)
    let layer = Layer(name: "Artwork", content: .raster(try Surface(width: 8, height: 8, fill: .white)))
    document.layers = [layer]
    document.activeLayerID = layer.id
    let store = EditorStore(document: document)
    defer { store.renderTask?.cancel() }
    store.beginLayerStyle(.dropShadow)
    store.addLayerEffect(.dropShadow)
    store.updateLayerEffect(1) { $0.distance = 17 }
    store.commitLayerStyle()
    XCTAssertNil(store.error)
    XCTAssertEqual(store.activeLayer?.style?.effects.count, 2)
    store.editLayerEffect(layer.id, index: 1)
    XCTAssertEqual(store.layerStyleDraft?.selected, 1)
    XCTAssertEqual(store.layerStyleDraft?.style.effects[1].distance, 17)
    store.cancelLayerStyle()
    XCTAssertEqual(store.activeLayer?.style?.effects[1].distance, 17)
  }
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
    // Floating windows stay attached above the application frame so clicking side panels never buries art.
    XCTAssertTrue(earlier.window !== later.window)
    XCTAssertTrue(earlier.workspace.floating)
    XCTAssertTrue(later.workspace.floating)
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

  @MainActor func testLayerSelectionAndAlignmentKeepFloatingArtAboveTheFrame() async throws {
    let app = NSApplication.shared
    let controller = CraftDocumentController(workspaces: WorkspaceLibrary())
    let windows = controller.documentWindows
    let previousTabPreference = windows.opensAsTabs
    defer { windows.opensAsTabs = previousTabPreference }
    windows.opensAsTabs = false
    var model = try CraftDocument(width: 64, height: 48)
    let surface = try Surface(width: 12, height: 12, fill: .white)
    var second = Layer(name: "Second", content: .raster(surface))
    second.x = 20
    model.layers = [Layer(name: "First", content: .raster(surface)), second]
    model.activeLayerID = second.id
    let document = CraftNSDocument(model: model)
    controller.addDocument(document)
    document.makeWindowControllers()
    let frame = try XCTUnwrap(windows.applicationFrame)
    let frameWindow = try XCTUnwrap(frame.window)
    let imageWindow = try XCTUnwrap(windows.group(for: document)?.window)
    defer {
      document.close()
      windows.closeGroup(frame)
    }

    frameWindow.orderFront(nil)
    frame.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification, object: frameWindow))
    document.store.select(second.id)
    document.store.selectAllLayers()
    document.store.arrangeLayers(.align(.left))
    await document.store.geometryTask?.value
    XCTAssertNil(document.store.error)
    XCTAssertEqual(document.store.document.layers.map(\.x), [0, 0])
    let order = app.orderedWindows
    let imagePosition = try XCTUnwrap(order.firstIndex { $0 === imageWindow })
    let framePosition = try XCTUnwrap(order.firstIndex { $0 === frameWindow })
    XCTAssertLessThan(imagePosition, framePosition)
    XCTAssertTrue(windows.activeDocument === document)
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
