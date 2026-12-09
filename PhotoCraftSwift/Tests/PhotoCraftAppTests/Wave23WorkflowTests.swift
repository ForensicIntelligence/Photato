import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import XCTest

@testable import PhotoCraft

final class Wave23WorkflowTests: XCTestCase {
  @MainActor private func menuItem(_ path: String, in menu: NSMenu) -> NSMenuItem? {
    for item in menu.items {
      if item.identifier?.rawValue == path { return item }
      if let sub = item.submenu, let found = menuItem(path, in: sub) { return found }
    }
    return nil
  }

  @MainActor func testAllWave2AndWave3MenuBindingsShortcutsOverlaysArrangeWorkspacesAndPanels() throws {
    let app = AppDelegate(workspaces: WorkspaceLibrary())
    app.installPhotoshopMenus()
    let mainMenu = try XCTUnwrap(NSApp.mainMenu)

    let doc1 = CraftNSDocument(model: try CraftDocument(width: 64, height: 64))
    let doc2 = CraftNSDocument(model: try CraftDocument(width: 64, height: 64))
    app.controller.addDocument(doc1)
    app.controller.addDocument(doc2)
    app.controller.documentWindows.present(doc1)
    app.controller.documentWindows.present(doc2)
    defer {
      app.controller.removeDocument(doc2)
      app.controller.removeDocument(doc1)
    }

    let boundPaths = [
      "View > Extras",
      "View > Show > Layer Edges",
      "View > Show > Selection Edges",
      "View > Show > Target Path",
      "View > Show > Grid",
      "View > Show > Count",
      "View > Show > Smart Guides",
      "View > Show > Slices",
      "View > Show > Notes",
      "View > Show > Pixel Grid",
      "View > Show > Mesh",
      "View > Show > Edit Pins",
      "View > Show > All",
      "View > Show > None",
      "View > Show > Show Extras Options…",
      "View > Snap To > Grid",
      "View > Snap To > Layers",
      "View > Snap To > Slices",
      "View > Snap To > Document Bounds",
      "View > Snap To > All",
      "View > Snap To > None",
      "View > Lock Slices",
      "View > Clear Slices",
      "Layer > New Layer Based Slice",
      "View > Pixel Aspect Ratio > Custom Pixel Aspect Ratio…",
      "View > Pixel Aspect Ratio > Square",
      "View > Pixel Aspect Ratio > D1/DV NTSC (0.91)",
      "View > Pixel Aspect Ratio > D1/DV PAL (1.09)",
      "View > Pixel Aspect Ratio > D1/DV NTSC Widescreen (1.21)",
      "View > Pixel Aspect Ratio > HDV 1080/DVCPRO HD 720 (1.33)",
      "View > Pixel Aspect Ratio > D1/DV PAL Widescreen (1.46)",
      "View > Pixel Aspect Ratio > DVCPRO HD 1080 (1.5)",
      "View > Pixel Aspect Ratio > Anamorphic 2:1 (2)",
      "View > Pixel Aspect Ratio Correction",
      "View > 32-bit Preview Options…",
      "View > Pattern Preview",
      "View > Proof Setup > Color Blindness - Protanopia-type",
      "View > Proof Setup > Color Blindness - Deuteranopia-type",
      "Window > Arrange > Tile All Vertically",
      "Window > Arrange > Tile All Horizontally",
      "Window > Arrange > 2-up Horizontal",
      "Window > Arrange > 2-up Vertical",
      "Window > Arrange > 3-up Horizontal",
      "Window > Arrange > 3-up Vertical",
      "Window > Arrange > 3-up Stacked",
      "Window > Arrange > 4-up",
      "Window > Arrange > 6-up",
      "Window > Arrange > Cascade",
      "Window > Arrange > Tile",
      "Window > Arrange > New Window",
      "Window > Arrange > Match Zoom",
      "Window > Arrange > Match Location",
      "Window > Arrange > Match Rotation",
      "Window > Arrange > Match All",
      "Window > Workspace > Motion",
      "Window > Workspace > Painting",
      "Window > Workspace > Photography",
      "Window > Workspace > Graphic and Web",
      "Window > Character Styles",
      "Type > Panels > Character Styles Panel",
      "Window > Paragraph Styles",
      "Type > Panels > Paragraph Styles Panel",
      "Window > Histogram",
      "Window > Info",
      "Window > Measurement Log",
      "Window > Navigator",
      "Window > Notes",
      "Window > Tool Presets",
      "Window > Options",
      "Window > Tools",
    ]
    for path in boundPaths {
      let item = try XCTUnwrap(menuItem(path, in: mainMenu), "Missing menu item: \(path)")
      XCTAssertNotNil(item.action, "Unbound action for \(path)")
    }

    // Verify deterministic Arrange layout math for all 11 layouts
    let area = NSRect(x: 0, y: 0, width: 1200, height: 800)
    for layout in DocumentWindowArrangeLayout.allCases {
      let rects = DocumentWindowArrangeLayout.frames(for: layout, count: 4, in: area)
      XCTAssertEqual(rects.count, 4, layout.rawValue)
      for rect in rects {
        XCTAssertGreaterThan(rect.width, 0)
        XCTAssertGreaterThan(rect.height, 0)
      }
    }

    // Verify Match View syncs zoom, pan, and rotation from active document
    doc2.store.zoom = 2.0
    doc2.store.pan = CGSize(width: 42, height: -18)
    doc2.store.canvasRotationDegrees = 30
    app.controller.documentWindows.matchView(zoom: true, location: true, rotation: true)
    XCTAssertEqual(doc1.store.effectiveZoom, 2.0, accuracy: 0.01)
    XCTAssertEqual(doc1.store.pan, CGSize(width: 42, height: -18))
    XCTAssertEqual(doc1.store.canvasRotationDegrees, 30, accuracy: 0.01)

    // Verify Built-in Workspaces select cleanly without polluting customNames
    for preset in ["Photography", "Painting", "Graphic and Web", "Motion", "Pixel Art", "Essentials"] {
      try app.controller.workspaces.select(preset)
      XCTAssertEqual(app.controller.workspaces.activeName, preset)
      XCTAssertTrue(app.controller.workspaces.customNames.isEmpty)
    }

    // Verify slices lifecycle & locking
    XCTAssertNotNil(doc2.store.newLayerBasedSlice())
    XCTAssertEqual(doc2.store.documentSlices.count, 1)
    doc2.store.toggleLockSlices()
    XCTAssertNil(doc2.store.newLayerBasedSlice())
    doc2.store.toggleLockSlices()
    doc2.store.clearSlices()
    XCTAssertTrue(doc2.store.documentSlices.isEmpty)

    // Verify Histogram computation
    let hist = HistogramData.compute(from: doc2.store.image)
    XCTAssertEqual(hist.red.count, 256)
    XCTAssertEqual(hist.lum.count, 256)
  }

  @MainActor func testHTTPWave23CommandDeltas() async throws {
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, doc in
      try service.share(doc)

      let s1 = try await helper.edit(service, doc, "view.overlays", ["grid": true, "layerEdges": true])
      XCTAssertEqual(s1, 200)
      XCTAssertTrue(doc.store.viewOverlays.grid)
      XCTAssertTrue(doc.store.viewOverlays.layerEdges)

      let s2 = try await helper.edit(service, doc, "view.snapTo", ["all": false, "grid": true])
      XCTAssertEqual(s2, 200)
      XCTAssertTrue(doc.store.snapToOptions.grid)
      XCTAssertFalse(doc.store.snapToOptions.layers)

      let s3 = try await helper.edit(service, doc, "slices.manage", ["operation": "newFromLayer"])
      XCTAssertEqual(s3, 200)
      XCTAssertEqual(doc.store.documentSlices.count, 1)

      let s4 = try await helper.edit(service, doc, "view.pixelAspectRatio", ["preset": "Anamorphic 2:1 (2)", "correction": true])
      XCTAssertEqual(s4, 200)
      XCTAssertEqual(doc.store.pixelAspectRatioFactor, 2.0, accuracy: 0.001)

      let s5 = try await helper.edit(service, doc, "view.thirtyTwoBitPreview", ["exposure": 1.5, "gamma": 2.2])
      XCTAssertEqual(s5, 200)
      XCTAssertEqual(doc.store.thirtyTwoBitPreview.exposure, 1.5, accuracy: 0.001)

      let s6 = try await helper.edit(service, doc, "view.previewMode", ["patternPreview": true, "pixelArtPreview": true])
      XCTAssertEqual(s6, 200)
      XCTAssertTrue(doc.store.patternPreview)
      XCTAssertTrue(doc.store.pixelArtPreview)

      let s7 = try await helper.edit(service, doc, "workspace.preset", ["name": "Pixel Art"])
      XCTAssertEqual(s7, 200)
      XCTAssertEqual(service.controller.workspaces.activeName, "Pixel Art")

      let s8 = try await helper.edit(service, doc, "window.panel", ["panel": "options", "visible": false])
      XCTAssertEqual(s8, 200)
      XCTAssertFalse(service.controller.workspaces.layout.visibility.options)
    }
  }
}
