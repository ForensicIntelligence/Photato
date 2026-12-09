import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import XCTest

@testable import PhotoCraft

final class Wave45WorkflowTests: XCTestCase {
  @MainActor private func menuItem(_ path: String, in menu: NSMenu) -> NSMenuItem? {
    for item in menu.items {
      if item.identifier?.rawValue == path { return item }
      if let sub = item.submenu, let found = menuItem(path, in: sub) { return found }
    }
    return nil
  }

  @MainActor func testAllWave4AndWave5MenuBindingsShortcutsAndPreferences() throws {
    let app = AppDelegate(workspaces: WorkspaceLibrary())
    app.installPhotoshopMenus()
    let mainMenu = try XCTUnwrap(NSApp.mainMenu)

    let paths = [
      // Wave 4 Typography & Video
      "Type > Anti-Alias > None",
      "Type > Anti-Alias > Sharp",
      "Type > Anti-Alias > Crisp",
      "Type > Anti-Alias > Strong",
      "Type > Anti-Alias > Smooth",
      "Type > Anti-Alias > Mac LCD",
      "Type > Anti-Alias > Mac",
      "Type > Font Preview Size > None",
      "Type > Font Preview Size > Small",
      "Type > Font Preview Size > Medium",
      "Type > Font Preview Size > Large",
      "Type > Font Preview Size > Extra Large",
      "Type > Font Preview Size > Huge",
      "Type > Language Options > Default Features",
      "Type > Language Options > East Asian Features",
      "Type > Language Options > Middle Eastern Features",
      "Type > Create Work Path",
      "Type > Convert to Shape",
      "Type > Update All Text Layers",
      "Type > Manage Missing Fonts",
      "Type > Paste Lorem Ipsum",
      "Type > Load Default Type Styles",
      "Type > Save Default Type Styles",
      "Layer > Video Layers > Insert Blank Frame",
      "Layer > Video Layers > Duplicate Frame",
      "Layer > Video Layers > Delete Frame",
      "Layer > Video Layers > Replace Footage…",
      "Layer > Video Layers > Interpret Footage…",
      "Layer > Video Layers > Show Altered Video",
      "Layer > Video Layers > Restore Frame",
      "Layer > Video Layers > Restore All Frames",
      "Layer > Video Layers > Reload Frame",
      "Layer > Video Layers > Rasterize",
      "Layer > Rasterize > Video",
      // Wave 5 Analysis, Settings, Search, Spelling, Toolbar, Presets, File
      "Image > Analysis > Set Measurement Scale > Default",
      "Image > Analysis > Set Measurement Scale > Custom…",
      "Image > Analysis > Select Data Points > Custom…",
      "Image > Analysis > Record Measurements",
      "Image > Analysis > Ruler Tool",
      "Image > Analysis > Count Tool",
      "Image > Analysis > Place Scale Marker…",
      "Photato > Settings… > Interface…",
      "Photato > Settings… > Workspace…",
      "Photato > Settings… > Tools…",
      "Photato > Settings… > History…",
      "Photato > Settings… > Export…",
      "Photato > Settings… > Performance…",
      "Photato > Settings… > Scratch Disks…",
      "Photato > Settings… > Cursors…",
      "Photato > Settings… > Transparency & Gamut…",
      "Photato > Settings… > Units & Rulers…",
      "Photato > Settings… > Guides, Grid & Slices…",
      "Photato > Settings… > Plugins…",
      "Photato > Settings… > Type…",
      "Photato > Settings… > Enhanced Controls…",
      "Edit > Search",
      "Edit > Check Spelling…",
      "Edit > Toolbar…",
      "Edit > Presets > Preset Manager…",
      "Edit > Presets > Migrate Presets",
      "File > Automate > Create Droplet…",
      "File > Automate > Conditional Mode Change…",
      "File > Automate > Lens Correction…",
      "File > Export > Save for Web…",
      "File > Import > Notes…",
      "File > Import > Images from Device…",
      "File > Scripts > Browse…",
    ]
    for path in paths {
      let item = try XCTUnwrap(menuItem(path, in: mainMenu), "Missing menu item: \(path)")
      XCTAssertNotNil(item.action, "Unbound action for \(path)")
    }

    // Verify Photato Settings tabs & Save/Reset
    let settings = PhotatoSettingsStore.shared
    settings.selectedTab = .performance
    settings.model.historyStates = 120
    settings.save()
    XCTAssertEqual(settings.model.historyStates, 120)
    settings.resetDefaults()
    XCTAssertEqual(settings.model.historyStates, 50)
  }

  @MainActor func testHTTPWave45CommandDeltas() async throws {
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, doc in
      var model = try CraftDocument(width: 40, height: 40, depth: .u8)
      model.layers[0].name = "badge.png"
      doc.store.session = EditorSession(document: model)
      try service.share(doc)

      // 1. Paste Lorem Ipsum creates a text layer
      let s1 = try await helper.edit(service, doc, CommandDeltaAPI.typePasteLoremIpsum, [:])
      XCTAssertEqual(s1, 200)
      let textID = try XCTUnwrap(doc.store.document.layers.last?.id)

      // 2. Anti-alias + Work Path + Update All + Convert to Shape
      let s2 = try await helper.edit(service, doc, CommandDeltaAPI.typeAntiAlias, ["mode": "crisp", "layerID": textID.uuidString])
      XCTAssertEqual(s2, 200)
      let s3 = try await helper.edit(service, doc, CommandDeltaAPI.typeCreateWorkPath, ["layerID": textID.uuidString])
      XCTAssertEqual(s3, 200)
      XCTAssertNotNil(doc.store.document.paths?.first(where: \.isWorkPath))
      let s4 = try await helper.edit(service, doc, CommandDeltaAPI.typeUpdateAll, [:])
      XCTAssertEqual(s4, 200)
      let s5 = try await helper.edit(service, doc, CommandDeltaAPI.typeConvertToShape, ["layerID": textID.uuidString])
      XCTAssertEqual(s5, 200)

      // 3. Analysis Measure + Scale Marker + Settings + Generate Image Assets + Notes Import
      let s6 = try await helper.edit(service, doc, CommandDeltaAPI.analysisMeasure, ["pixelLength": 2, "logicalLength": 1, "units": "mm"])
      XCTAssertEqual(s6, 200)
      XCTAssertEqual(doc.store.measurementLog.count, 1)

      let s7 = try await helper.edit(service, doc, CommandDeltaAPI.analysisScaleMarker, ["length": 10])
      XCTAssertEqual(s7, 200)

      let s8 = try await helper.edit(service, doc, CommandDeltaAPI.settingsConfigure, ["tab": "Performance", "historyStates": 75])
      XCTAssertEqual(s8, 200)
      XCTAssertEqual(PhotatoSettingsStore.shared.model.historyStates, 75)
      PhotatoSettingsStore.shared.resetDefaults()

      let s9 = try await helper.edit(service, doc, CommandDeltaAPI.generateImageAssets, [:])
      XCTAssertEqual(s9, 200)

      let s10 = try await helper.edit(service, doc, CommandDeltaAPI.notesImport, ["text": "Review color balance\n\nCheck print margins"])
      XCTAssertEqual(s10, 200)
      XCTAssertEqual(doc.store.documentNotes.count, 2)
    }
  }
}
