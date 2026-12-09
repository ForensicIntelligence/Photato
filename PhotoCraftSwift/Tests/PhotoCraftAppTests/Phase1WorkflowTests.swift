import AppKit
import XCTest
@testable import PhotoCraft
@testable import PhotoCraftCore
@testable import PhotoCraftImaging

final class Phase1WorkflowTests: XCTestCase {
  @MainActor func testAll65ToolbarToolsAreNativelyMappedWithCursors() throws {
    XCTAssertEqual(WorkspaceCatalog.tools.count, 65)
    XCTAssertTrue(WorkspaceCatalog.tools.allSatisfy { $0.native != nil }, "Every toolbar tool must have a native EditorTool mapping")
    let store = EditorStore(document: try CraftDocument(width: 64, height: 64, depth: .u8, name: "Tools"))
    defer { store.renderTask?.cancel(); store.geometryTask?.cancel() }

    let newToolIDs = [
      "perspectiveCrop", "slice", "colorSampler", "ruler", "count",
      "historyBrush", "artHistoryBrush", "typeMask", "rotateView",
    ]
    for id in newToolIDs {
      let wt = WorkspaceCatalog.tool(id)
      XCTAssertNotNil(wt.native, id)
      store.chooseTool(wt)
      XCTAssertNil(store.unavailableToolID, id)
      XCTAssertEqual(store.selectedTool.id, id)
      _ = store.tool.cursor(modifiers: [])
      _ = WorkflowGuideContext(tool: store.tool)
    }
  }

  @MainActor func testInteractivePhase1ToolsEndToEnd() async throws {
    let doc = try CraftDocument(width: 80, height: 80, depth: .u8, name: "Phase1Tools")
    let store = EditorStore(document: doc)
    defer { store.renderTask?.cancel(); store.geometryTask?.cancel() }

    // 1. Slice tool create, divide, delete
    let slice = try XCTUnwrap(store.createUserSlice(bounds: IntRect(x: 0, y: 0, width: 40, height: 40), name: "Tile"))
    XCTAssertEqual(store.documentSlices.count, 1)
    store.selectedSliceID = slice.id
    store.divideSelectedSlice(rows: 2, columns: 2)
    XCTAssertEqual(store.documentSlices.count, 4)
    store.deleteSelectedSlice()
    XCTAssertEqual(store.documentSlices.count, 3)

    // 2. Color Sampler add, readout, clear
    store.handleColorSamplerClick(at: PathPoint(10, 10), remove: false)
    XCTAssertEqual(store.colorSamplers.count, 1)
    let readout = store.colorSamplerReadout(for: store.colorSamplers[0])
    XCTAssertEqual(readout.hex, "#FFFFFF")
    store.clearColorSamplers()
    XCTAssertTrue(store.colorSamplers.isEmpty)

    // 3. Ruler tool & clear
    store.rulerMeasurement = RulerMeasurement(start: PathPoint(0, 0), end: PathPoint(40, 0))
    XCTAssertEqual(store.rulerMeasurement?.distancePixels ?? 0, 40, accuracy: 0.01)
    store.clearRulerMeasurement()
    XCTAssertNil(store.rulerMeasurement)

    // 4. Count multi-group
    store.handleCountClick(at: PathPoint(20, 20), remove: false)
    store.addCountGroup(name: "Group B")
    store.handleCountClick(at: PathPoint(30, 30), remove: false)
    XCTAssertEqual(store.countGroups.count, 2)
    XCTAssertEqual(store.countMarkers.count, 2)

    // 5. Rotate View
    store.setCanvasRotation(22, snapped: true)
    XCTAssertEqual(store.canvasRotationDegrees, 15, accuracy: 0.01)
    store.resetCanvasRotation()
    XCTAssertEqual(store.canvasRotationDegrees, 0, accuracy: 0.01)

    // 6. Perspective Crop commit
    store.tool = .perspectiveCrop
    store.perspectiveCropQuad = PerspectiveCropQuad.fromRect(IntRect(x: 10, y: 10, width: 40, height: 30))
    store.commitPerspectiveCrop()
    await store.geometryTask?.value
    XCTAssertEqual(store.document.width, 40)
    XCTAssertEqual(store.document.height, 30)

    // 7. Type Mask commit selection
    store.tool = .typeMask
    store.fontSize = 20
    store.typeMaskOrigin = PathPoint(4, 4)
    store.commitTypeMask(text: "A", mode: .replace)
    await store.geometryTask?.value
    XCTAssertNotNil(store.document.selection)
  }

  @MainActor func testPhase1LocalMenusAreBoundAndWork() async throws {
    _ = NSApplication.shared
    let app = AppDelegate()
    let prev = NSApp.mainMenu
    defer { NSApp.mainMenu = prev }
    app.installPhotoshopMenus()
    let main = try XCTUnwrap(NSApp.mainMenu)

    func collect(_ menu: NSMenu) -> [String: NSMenuItem] {
      var out: [String: NSMenuItem] = [:]
      for item in menu.items {
        if let id = item.identifier?.rawValue { out[id] = item }
        if let sub = item.submenu { out.merge(collect(sub)) { a, _ in a } }
      }
      return out
    }
    let items = collect(main)

    let requiredPaths = [
      "Photato > Settings… > Notifications…",
      "Photato > Settings… > Image Processing…",
      "Photato > Settings… > Technology Previews…",
      "Photato > Settings… > Product Improvement…",
      "File > Open as Smart Object…",
      "File > Automate > PDF Presentation…",
      "File > Scripts > Load Multiple DICOM Files…",
      "File > Version History",
      "Edit > Paste Special > Paste without Formatting",
      "Edit > Adobe PDF Presets…",
      "Edit > Remote Connections…",
      "Edit > OpenColorIO Settings…",
      "Layer > Copy CSS",
      "Layer > Copy SVG",
      "Layer > Smart Objects > Rasterize",
      "Layer > Rasterize > Type",
      "Layer > Rasterize > Layer Style",
      "Type > OpenType > Justification Alternates",
      "Type > Convert to Dynamic Text > Circle",
      "Type > Match Font…",
      "Type > Language Options > Hindi Digits",
      "Type > Language Options > Right-to-Left Character Direction",
      "Filter > Neural Filters…",
      "Filter > AI Denoise…",
      "Filter > AI Sharpen…",
      "View > Actual Size",
      "Plugins > Plugins Panel",
      "Window > Canvas HUD",
      "Window > Comments",
      "Window > Materials",
      "Window > Application Frame",
      "Window > Contextual Task Bar",
      "Help > What's New…",
      "Help > System Info…",
      "Help > GPU Compatibility…",
    ]
    for path in requiredPaths {
      let item = try XCTUnwrap(items[path], "Missing menu item: \(path)")
      XCTAssertNotNil(item.action, "Menu item must be bound: \(path)")
    }

    // Verify Copy CSS / Copy SVG / Local AI Denoise / System Info
    let store = EditorStore(document: try CraftDocument(width: 24, height: 24, depth: .u8, name: "MenuDoc"))
    defer { store.renderTask?.cancel(); store.geometryTask?.cancel() }
    XCTAssertTrue(store.copyLayerCSS(toPasteboard: false)?.contains("position: absolute;") == true)
    XCTAssertTrue(store.copyLayerSVG(toPasteboard: false)?.contains("<svg") == true)
    XCTAssertTrue(AppDelegate.collectSystemInfoText().contains("Photato Build:"))

    store.applyAIDenoise(AIDenoiseSettings(strength: 0.4))
    await store.geometryTask?.value
    XCTAssertNil(store.error)

    store.applyAISharpen(AISharpenSettings(amount: 0.5))
    await store.geometryTask?.value
    XCTAssertNil(store.error)
  }
}
