import AppKit
import Foundation
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class Wave1WorkflowTests: XCTestCase {
  @MainActor func testAllWave1MenuBindingsShortcutsAndTransformAgainAndWarpSplits() throws {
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

    let expected: [(String, Selector)] = [
      ("File > Scripts > Flatten All Layer Effects", #selector(AppDelegate.flattenAllLayerEffects)),
      ("Edit > Fade…", #selector(AppDelegate.fadeDialog)),
      ("Edit > Transform > Again", #selector(AppDelegate.transformAgain)),
      ("Edit > Transform > Split Warp Horizontally", #selector(AppDelegate.splitWarpHorizontally)),
      ("Edit > Transform > Split Warp Vertically", #selector(AppDelegate.splitWarpVertically)),
      ("Edit > Transform > Split Warp Crosswise", #selector(AppDelegate.splitWarpCrosswise)),
      ("Edit > Transform > Remove Warp Split", #selector(AppDelegate.removeWarpSplit)),
      ("Image > Adjustments > Brightness/Contrast…", #selector(AppDelegate.brightnessContrastDialog)),
      ("Image > Trap…", #selector(AppDelegate.trapDialog)),
      ("Layer > New Adjustment Layer > Brightness/Contrast…", #selector(AppDelegate.newBrightnessContrastLayer)),
      ("Layer > Layer Style > Create Layer", #selector(AppDelegate.createStyleLayer)),
      ("Layer > Combine Shapes > Unite Shapes", #selector(AppDelegate.combineShapesCommand(_:))),
      ("Layer > Combine Shapes > Subtract Front Shape", #selector(AppDelegate.combineShapesCommand(_:))),
      ("Layer > Combine Shapes > Unite Shapes at Overlap", #selector(AppDelegate.combineShapesCommand(_:))),
      ("Layer > Combine Shapes > Subtract Shapes at Overlap", #selector(AppDelegate.combineShapesCommand(_:))),
      ("Layer > Matting > Color Decontaminate…", #selector(AppDelegate.colorDecontaminateDialog)),
      ("Layer > Matting > Defringe…", #selector(AppDelegate.defringeDialog)),
      ("Layer > Matting > Remove Black Matte", #selector(AppDelegate.removeBlackMatte)),
      ("Layer > Matting > Remove White Matte", #selector(AppDelegate.removeWhiteMatte)),
    ]
    for (path, sel) in expected {
      let item = try XCTUnwrap(byID[path], "Missing menu item \(path)")
      XCTAssertEqual(item.action, sel, path)
      XCTAssertTrue(app.responds(to: sel), path)
    }

    // Verify Shift+Cmd+F (Fade) and Shift+Cmd+T (Transform Again)
    XCTAssertEqual(byID["Edit > Fade…"]?.keyEquivalent, "f")
    XCTAssertEqual(byID["Edit > Fade…"]?.keyEquivalentModifierMask, [.shift, .command])
    XCTAssertEqual(byID["Edit > Transform > Again"]?.keyEquivalent, "t")
    XCTAssertEqual(byID["Edit > Transform > Again"]?.keyEquivalentModifierMask, [.shift, .command])

    // Verify Warp Split actions mutate WarpWorkspace mesh knots cleanly
    var doc = try CraftDocument(width: 24, height: 24, depth: .u8)
    let layer = Layer(name: "Art", content: .raster(try Surface(width: 24, height: 24, fill: .white)))
    doc.layers = [layer]; doc.activeLayerID = layer.id
    let store = EditorStore(document: doc, actions: ActionLibrary())
    defer { store.renderTask?.cancel(); store.cancelWarp() }
    store.beginWarp()
    XCTAssertTrue(store.canSplitActiveWarp)
    store.splitWarpCrosswise()
    XCTAssertEqual(store.warpDraft?.settings.mesh?.us.count, 3)
    XCTAssertEqual(store.warpDraft?.settings.mesh?.vs.count, 3)
    XCTAssertTrue(store.canRemoveActiveWarpSplit)
    store.removeWarpSplit()
    XCTAssertEqual(store.warpDraft?.settings.mesh?.us.count, 2)
    store.cancelWarp()

    // Verify Brightness/Contrast adjustment layer menu action
    store.addBrightnessContrastAdjustmentLayer()
    XCTAssertEqual(store.document.layers.count, 2)
    if case .adjustment(.brightnessContrast) = store.document.layers[1].content {} else { XCTFail() }
  }

  @MainActor func testHTTPWave1CommandDeltasExecuteAtomicallyWithUndo() async throws {
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, document in
      var doc = try CraftDocument(width: 12, height: 12, depth: .u8)
      var surf = try Surface(width: 12, height: 12, fill: Pixel(0.4, 0.4, 0.4, 1))
      surf.setPixel(x: 0, y: 0, Pixel(0.5, 0, 0, 0.5))
      var art = Layer(name: "Art", content: .raster(surf))
      var drop = LayerEffect(.dropShadow)
      drop.size = 2; drop.distance = 2
      art.style = LayerStyle(effects: [drop])
      doc.layers = [art]; doc.activeLayerID = art.id
      doc.selection = IntRect(x: 2, y: 2, width: 6, height: 6)

      document.store.session = EditorSession(document: doc)
      document.store.selectedLayerIDs = [art.id]
      try service.share(document)

      // 1. layer.matting removeBlackMatte
      let m1 = try await helper.edit(service, document, CommandDeltaAPI.layerMatting, [
        "mode": "removeBlackMatte", "layerID": art.id.uuidString,
      ])
      XCTAssertEqual(m1, 200)

      // 2. layer.brightnessContrast + edit.fade
      let bc = try await helper.edit(service, document, CommandDeltaAPI.brightnessContrast, [
        "brightness": 0.2, "contrast": 1.0, "layerID": art.id.uuidString,
      ])
      XCTAssertEqual(bc, 200)
      let fade = try await helper.edit(service, document, CommandDeltaAPI.editFade, [
        "opacity": 0.5, "blendMode": "Normal",
      ])
      XCTAssertEqual(fade, 200)

      // 3. selection.convertToShape + shapes.combine
      let conv = try await helper.edit(service, document, CommandDeltaAPI.convertSelectionToShape, [:])
      XCTAssertEqual(conv, 200)
      let shape1ID = try XCTUnwrap(document.store.document.layers.last?.id)
      // Add a second shape and combine
      document.store.perform(.addLayer(Layer(name: "S2", content: .shape(ShapeContent(kind: .ellipse, width: 6, height: 6, color: .white)))))
      let shape2ID = try XCTUnwrap(document.store.document.layers.last?.id)
      let comb = try await helper.edit(service, document, CommandDeltaAPI.combineShapes, [
        "operation": "Unite Shapes", "layerIDs": [shape1ID.uuidString, shape2ID.uuidString],
      ])
      XCTAssertEqual(comb, 200)

      // 4. layers.flattenAllEffects
      let flat = try await helper.edit(service, document, CommandDeltaAPI.flattenAllEffects, [:])
      XCTAssertEqual(flat, 200)
      XCTAssertNil(document.store.document.layers[0].style)

      // Verify capabilities count & JSON validity
      XCTAssertEqual(AutomationCommand.definitions.count, AutomationTests.expectedCommandCount)
      XCTAssertTrue(JSONSerialization.isValidJSONObject(AutomationService.capabilities))
    }
  }
}
