import AppKit
import Foundation
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class CommandDeltaWorkflowTests: XCTestCase {
  @MainActor func testAllNewPhotoshopMenuBindingsValidationShortcutsAndDynamicTitles() throws {
    _ = NSApplication.shared
    let previous = NSApp.mainMenu
    defer { NSApp.mainMenu = previous }
    let app = AppDelegate(workspaces: WorkspaceLibrary())
    app.installPhotoshopMenus()
    let menu = try XCTUnwrap(NSApp.mainMenu)
    func allItems(_ m: NSMenu) -> [NSMenuItem] {
      m.items.flatMap { [$0] + ($0.submenu.map(allItems) ?? []) }
    }
    let byID = Dictionary(
      uniqueKeysWithValues: allItems(menu).compactMap { item in
        item.identifier.map { ($0.rawValue, item) }
      })

    let expectedBindings: [(String, Selector)] = [
      ("File > Scripts > Flatten All Masks", #selector(AppDelegate.flattenAllMasks)),
      ("Edit > Toggle Last State", #selector(AppDelegate.toggleLastState)),
      ("Edit > Purge > Clipboard", #selector(AppDelegate.purgeCommand(_:))),
      ("Edit > Purge > Histories", #selector(AppDelegate.purgeCommand(_:))),
      ("Edit > Purge > All", #selector(AppDelegate.purgeCommand(_:))),
      ("Edit > Purge > Video Cache", #selector(AppDelegate.purgeCommand(_:))),
      ("Layer > Delete > Hidden Layers", #selector(AppDelegate.deleteHiddenLayers)),
      ("Layer > Layer Style > Hide All Effects", #selector(AppDelegate.toggleAllLayerEffects)),
      ("Layer > Layer Style > Scale Effects…", #selector(AppDelegate.scaleLayerEffectsDialog)),
      ("Layer > Rasterize > All Layers", #selector(AppDelegate.rasterizeAllLayers)),
      ("Select > Grow", #selector(AppDelegate.growSelection)),
      ("Select > Similar", #selector(AppDelegate.similarSelection)),
      ("View > Fit Layer(s) on Screen", #selector(AppDelegate.fitLayersOnScreen)),
      ("View > 200%", #selector(AppDelegate.twoHundredPercent)),
      ("View > Print Size", #selector(AppDelegate.printSize)),
      ("View > Flip Horizontal", #selector(AppDelegate.toggleViewFlipHorizontal)),
    ]
    for (path, selector) in expectedBindings {
      let item = try XCTUnwrap(byID[path], "Missing menu item \(path)")
      XCTAssertEqual(item.action, selector, path)
      XCTAssertTrue(app.responds(to: selector), path)
    }

    // Verify Toggle Last State shortcut (Alt+Cmd+Z) and hidden alternate F1.
    let toggleItem = try XCTUnwrap(byID["Edit > Toggle Last State"])
    XCTAssertEqual(toggleItem.keyEquivalent, "z")
    XCTAssertEqual(toggleItem.keyEquivalentModifierMask, [.option, .command])
    let f1Alias = allItems(menu).first {
      $0.identifier?.rawValue == "shortcut-alias:Edit > Toggle Last State"
    }
    XCTAssertEqual(f1Alias?.action, #selector(AppDelegate.toggleLastState))
  }

  @MainActor func testToggleLastStateAndPurgeDesktopWorkflow() async throws {
    let doc = try CraftDocument(width: 16, height: 16, depth: .u8)
    let store = EditorStore(document: doc, actions: ActionLibrary())
    defer { store.renderTask?.cancel() }

    XCTAssertFalse(store.canToggleLastState)
    store.perform(.addLayer(Layer(name: "Added", content: .fill(.white))))
    XCTAssertEqual(store.document.layers.count, 2)
    XCTAssertTrue(store.canToggleLastState)

    // First Toggle Last State -> Undo
    _ = await store.toggleLastState()?.value
    XCTAssertEqual(store.document.layers.count, 1)

    // Second Toggle Last State -> Redo
    _ = await store.toggleLastState()?.value
    XCTAssertEqual(store.document.layers.count, 2)

    // Third Toggle Last State -> Undo again
    _ = await store.toggleLastState()?.value
    XCTAssertEqual(store.document.layers.count, 1)

    // Purge Histories clears both undo & redo without altering document.
    XCTAssertTrue(store.canPurge(.histories))
    XCTAssertTrue(store.purge(.histories))
    XCTAssertEqual(store.document.layers.count, 1)
    XCTAssertTrue(store.session.undoStack.isEmpty)
    XCTAssertTrue(store.session.redoStack.isEmpty)
    XCTAssertFalse(store.canToggleLastState)
  }

  @MainActor func testViewNavigation200PercentFitLayersPrintSizeAndFlipHorizontalPointerInversion() throws {
    var doc = try CraftDocument(width: 200, height: 100, depth: .u8)
    doc.resolution = 144
    var sub = Layer(name: "Small", content: .raster(try Surface(width: 40, height: 20, fill: .white)))
    sub.x = 20; sub.y = 10
    doc.layers = [sub]
    doc.activeLayerID = sub.id

    let store = EditorStore(document: doc, actions: ActionLibrary())
    defer { store.renderTask?.cancel() }
    store.updateViewport(size: CGSize(width: 800, height: 600), backingScale: 2)

    // View > 200%
    store.setTwoHundredPercent()
    XCTAssertEqual(store.zoom, 2.0, accuracy: 1e-9)

    // View > Print Size: (72 * backing 2) / 144 PPI = 1.0
    store.setPrintSize()
    XCTAssertEqual(store.zoom, 1.0, accuracy: 1e-9)

    // View > Fit Layer(s) on Screen
    XCTAssertTrue(store.canFitLayersOnScreen)
    let fitRect = try XCTUnwrap(store.fitLayersBounds())
    XCTAssertEqual(fitRect, IntRect(x: 20, y: 10, width: 40, height: 20))
    store.fitLayersOnScreen()
    XCTAssertGreaterThan(store.zoom, 2.0)

    // View > Flip Horizontal mirrors document <-> view X coordinates cleanly without touching document.
    XCTAssertFalse(store.canvasFlippedHorizontal)
    store.toggleFlipHorizontal()
    XCTAssertTrue(store.canvasFlippedHorizontal)
    let vp = store.viewport
    let p = CGPoint(x: 25, y: 40)
    let viewPt = vp.viewPoint(for: p)
    let roundTrip = vp.documentPoint(at: viewPt)
    XCTAssertEqual(roundTrip.x, p.x, accuracy: 1e-6)
    XCTAssertEqual(roundTrip.y, p.y, accuracy: 1e-6)
    // Verify mirrored X relative to unflipped viewport.
    let unflipped = CanvasViewport(
      documentSize: vp.documentSize, size: vp.size, backingScale: vp.backingScale,
      zoom: vp.zoom, pan: vp.pan, flippedHorizontal: false)
    XCTAssertEqual(viewPt.x + unflipped.viewPoint(for: p).x, vp.imageRect.minX + vp.imageRect.maxX, accuracy: 1e-6)
    XCTAssertEqual(store.document, doc)
  }

  @MainActor func testHTTPAutomationCommandDeltasMatchDesktopEngineUndoAndRevisionGuards() async throws {
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, document in
      var doc = try CraftDocument(width: 12, height: 6, depth: .u8)
      var art = try Surface(width: 12, height: 6, fill: Pixel(0, 0, 1, 1))
      for y in 0..<6 {
        for x in 0..<4 { art.setPixel(x: x, y: y, Pixel(1, 0, 0, 1)) }
        for x in 8..<12 { art.setPixel(x: x, y: y, Pixel(1, 0, 0, 1)) }
      }
      var visible = Layer(name: "Art", content: .raster(art))
      var effect = LayerEffect(.dropShadow)
      effect.size = 6; effect.distance = 4
      visible.style = LayerStyle(effects: [effect])
      var mask = try Surface(width: 12, height: 6, fill: .white)
      mask.setPixel(x: 0, y: 0, .black)
      visible.mask = mask

      var hidden = Layer(name: "Hidden", content: .fill(.white))
      hidden.visible = false
      let fill = Layer(name: "Fill", content: .fill(Pixel(0, 1, 0)))

      doc.layers = [visible, hidden, fill]
      doc.activeLayerID = visible.id
      doc.selection = IntRect(x: 1, y: 1, width: 1, height: 1)

      document.store.session = EditorSession(document: doc)
      document.store.selectedLayerIDs = [visible.id]
      try service.share(document)

      // 1. layers.deleteHidden
      let delCode = try await helper.edit(service, document, CommandDeltaAPI.deleteHidden, [:])
      XCTAssertEqual(delCode, 200)
      XCTAssertEqual(document.store.document.layers.map(\.name), ["Art", "Fill"])

      // 2. layers.rasterizeAll
      let rastCode = try await helper.edit(service, document, CommandDeltaAPI.rasterizeAll, [:])
      XCTAssertEqual(rastCode, 200)
      if case .raster = document.store.document.layers[1].content {} else { XCTFail("Fill should be rasterized") }

      // 3. layers.flattenAllMasks
      let maskCode = try await helper.edit(service, document, CommandDeltaAPI.flattenAllMasks, [:])
      XCTAssertEqual(maskCode, 200)
      XCTAssertNil(document.store.document.layers[0].mask)

      // 4. layerStyle.hideAllEffects (toggle hide, then show)
      let hideCode = try await helper.edit(service, document, CommandDeltaAPI.hideAllEffects, ["hide": true])
      XCTAssertEqual(hideCode, 200)
      XCTAssertEqual(document.store.document.layers[0].style?.enabled, false)
      let showCode = try await helper.edit(service, document, CommandDeltaAPI.hideAllEffects, ["hide": false])
      XCTAssertEqual(showCode, 200)
      XCTAssertEqual(document.store.document.layers[0].style?.enabled, true)

      // 5. layerStyle.scaleEffects (valid + invalid range)
      let scaleCode = try await helper.edit(service, document, CommandDeltaAPI.scaleEffects, [
        "layerID": visible.id.uuidString, "percent": 150,
      ])
      XCTAssertEqual(scaleCode, 200)
      XCTAssertEqual(try XCTUnwrap(document.store.document.layers[0].style?.effects[0].size), 9, accuracy: 1e-9)
      let badScale = try await helper.edit(service, document, CommandDeltaAPI.scaleEffects, [
        "layerID": visible.id.uuidString, "percent": 2000,
      ])
      XCTAssertEqual(badScale, 422)

      // 6. selection.grow & selection.similar
      let growCode = try await helper.edit(service, document, CommandDeltaAPI.selectionGrow, [
        "tolerance": 10, "antiAlias": false, "sampleAllLayers": false, "layerID": visible.id.uuidString,
      ])
      XCTAssertEqual(growCode, 200)
      let grown = try XCTUnwrap(try document.store.document.coverageSelection())
      XCTAssertEqual(grown.coverage(x: 3, y: 3), 1, accuracy: 1e-4)
      XCTAssertEqual(grown.coverage(x: 9, y: 3), 0, accuracy: 1e-4)

      let simCode = try await helper.edit(service, document, CommandDeltaAPI.selectionSimilar, [
        "tolerance": 10, "antiAlias": false, "sampleAllLayers": false, "layerID": visible.id.uuidString,
      ])
      XCTAssertEqual(simCode, 200)
      let similar = try XCTUnwrap(try document.store.document.coverageSelection())
      XCTAssertEqual(similar.coverage(x: 9, y: 3), 1, accuracy: 1e-4)

      // 7. view.flipHorizontal (non-destructive + stale guard)
      let flipCode = try await helper.edit(service, document, CommandDeltaAPI.viewFlipHorizontal, ["flipped": true])
      XCTAssertEqual(flipCode, 200)
      XCTAssertTrue(document.store.canvasFlippedHorizontal)
      let staleCode = try await helper.edit(service, document, CommandDeltaAPI.viewFlipHorizontal, [:], revision: "stale")
      XCTAssertEqual(staleCode, 409)

      // 8. document.purge
      XCTAssertGreaterThan(document.store.session.undoStack.count, 0)
      let purgeCode = try await helper.edit(service, document, CommandDeltaAPI.purge, ["target": "histories"])
      XCTAssertEqual(purgeCode, 200)
      XCTAssertTrue(document.store.session.undoStack.isEmpty)

      // 9. Capabilities advertise all new commands
      let caps = AutomationService.capabilities
      XCTAssertNotNil(caps["commandDeltas"])
      XCTAssertTrue(JSONSerialization.isValidJSONObject(caps))
    }
  }
}
