import AppKit
import XCTest
import PhotoCraftCore
import PhotoCraftImaging
@testable import PhotoCraft

@MainActor
private final class MockDialogClipboard: ClipboardAccess {
  var changeCount: Int = 1
  var stored: ClipboardInput?
  var hasImage: Bool { stored != nil }

  init(_ input: ClipboardInput? = nil) { self.stored = input }
  func read() throws -> ClipboardInput {
    guard let stored else { throw CraftError.invalid("No image on mock clipboard.") }
    return stored
  }
  func write(_ value: ClipboardRepresentations) throws {
    stored = .native(value.native)
    changeCount += 1
  }
}

final class PhotoshopDialogParityTests: XCTestCase {
  @MainActor
  func testNewDocumentAutoDetectsNativeClipboardDimensionsModeDepthAndPPI() throws {
    _ = NSApplication.shared
    let suiteName = "photato.test.newdoc.native.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let sourceDoc = try DocumentCreation.blank(
      width: 320, height: 180, depth: .u16, background: .white,
      name: "Source", mode: .rgb, resolution: 300
    )
    let content = try ClipboardContent(
      kind: .pixels,
      document: sourceDoc,
      bounds: IntRect(x: 0, y: 0, width: 320, height: 180)
    )
    let clipboard = MockDialogClipboard(.native(try content.encoded()))
    let dialog = NewDocumentDialog(
      defaultName: "Untitled-1",
      clipboard: clipboard,
      defaults: defaults
    )

    let probe = try XCTUnwrap(dialog.clipboardProbe)
    XCTAssertEqual(probe.width, 320)
    XCTAssertEqual(probe.height, 180)
    XCTAssertEqual(probe.resolutionPPI, 300, accuracy: 0.01)
    XCTAssertEqual(probe.colorMode, .rgb)
    XCTAssertEqual(probe.depth, .u16)

    XCTAssertEqual(dialog.selectedCategory, .recent)
    XCTAssertEqual(dialog.selectedPresetID, "clipboard")
    XCTAssertEqual(dialog.widthField.stringValue, "320")
    XCTAssertEqual(dialog.heightField.stringValue, "180")
    XCTAssertEqual(dialog.resolutionField.stringValue, "300")
    XCTAssertEqual(dialog.selectedDepth, .u16)

    let created = try dialog.buildDocument(fallbackName: "Untitled-1")
    XCTAssertEqual(created.width, 320)
    XCTAssertEqual(created.height, 180)
    XCTAssertEqual(created.pixelsPerInch, 300, accuracy: 0.01)
    XCTAssertEqual(created.colorMode, .rgb)
    XCTAssertEqual(created.depth, .u16)
  }

  @MainActor
  func testNewDocumentAutoDetectsExternalPNGClipboardDimensions() throws {
    _ = NSApplication.shared
    let suiteName = "photato.test.newdoc.png.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let surface = try Surface(width: 240, height: 150, fill: Pixel(0.2, 0.5, 0.8, 1))
    let doc = try DocumentCreation.blank(width: 240, height: 150, depth: .u8, background: Pixel(0.2, 0.5, 0.8, 1), name: "Clip", mode: .rgb, resolution: 72)
    let pngData = try ClipboardRenderer.imageData(surface, type: .png, document: doc)
    let clipboard = MockDialogClipboard(.image(pngData))

    let dialog = NewDocumentDialog(
      defaultName: "Untitled-2",
      clipboard: clipboard,
      defaults: defaults
    )

    let probe = try XCTUnwrap(dialog.clipboardProbe)
    XCTAssertEqual(probe.width, 240)
    XCTAssertEqual(probe.height, 150)
    XCTAssertEqual(dialog.selectedPresetID, "clipboard")

    let created = try dialog.buildDocument(fallbackName: "Untitled-2")
    XCTAssertEqual(created.width, 240)
    XCTAssertEqual(created.height, 150)
  }

  @MainActor
  func testNewDocumentPresetsUnitsOrientationArtboardsAndSavedCatalog() throws {
    _ = NSApplication.shared
    let suiteName = "photato.test.newdoc.presets.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let emptyClipboard = MockDialogClipboard(nil)
    let dialog = NewDocumentDialog(
      defaultName: "Poster",
      clipboard: emptyClipboard,
      defaults: defaults
    )
    XCTAssertNil(dialog.clipboardProbe)
    XCTAssertEqual(dialog.selectedPresetID, NewDocumentPresetCatalog.defaultPhotoshopSize.id)

    // Verify every built-in Photoshop category is populated.
    for cat in NewDocumentCategory.allCases where cat != .saved {
      XCTAssertFalse(dialog.catalog.presets(for: cat, clipboard: nil).isEmpty, "Category \(cat.rawValue) should have presets")
    }

    // Apply A4 Print preset (210 x 297 mm @ 300 ppi -> 2480 x 3508 px)
    let a4 = try XCTUnwrap(NewDocumentPresetCatalog.printPresets.first { $0.id == "print-a4" })
    dialog.selectCategory(.print)
    dialog.applyPreset(a4)
    let a4Doc = try dialog.buildDocument(fallbackName: "Untitled")
    XCTAssertEqual(a4Doc.width, 2480)
    XCTAssertEqual(a4Doc.height, 3508)
    XCTAssertEqual(a4Doc.pixelsPerInch, 300, accuracy: 0.01)

    // Flip orientation to Landscape (swaps width/height)
    dialog.orientationControl.selectedSegment = 1
    dialog.orientationChanged()
    let landscapeA4 = try dialog.buildDocument(fallbackName: "Untitled")
    XCTAssertEqual(landscapeA4.width, 3508)
    XCTAssertEqual(landscapeA4.height, 2480)

    // Web preset creates an Artboard document
    let webLarge = try XCTUnwrap(NewDocumentPresetCatalog.webPresets.first { $0.id == "web-large" })
    dialog.applyPreset(webLarge)
    XCTAssertEqual(dialog.artboardsCheck.state, .on)
    let webDoc = try dialog.buildDocument(fallbackName: "WebMock")
    XCTAssertEqual(webDoc.width, 1920)
    XCTAssertEqual(webDoc.height, 1080)
    XCTAssertTrue(webDoc.layers.contains { $0.artboard != nil })

    // Saved preset persistence round-trip
    let custom = NewDocumentPreset(name: "Banner 1600x400", width: 1600, height: 400, unit: .pixels, resolutionPPI: 72, isCustom: true)
    dialog.catalog.saveCustomPreset(custom)
    let saved = dialog.catalog.savedPresets()
    XCTAssertEqual(saved.count, 1)
    XCTAssertEqual(saved[0].name, "Banner 1600x400")
    dialog.catalog.deleteSavedPreset(id: saved[0].id)
    XCTAssertTrue(dialog.catalog.savedPresets().isEmpty)
  }

  @MainActor
  func testDimensionUnitsIncludeMillimetersPointsAndPicas() {
    XCTAssertEqual(DimensionUnit.millimeters.pixels(25.4, original: 100, resolution: 300), 300, accuracy: 0.001)
    XCTAssertEqual(DimensionUnit.points.pixels(72, original: 100, resolution: 300), 300, accuracy: 0.001)
    XCTAssertEqual(DimensionUnit.picas.pixels(6, original: 100, resolution: 300), 300, accuracy: 0.001)
    XCTAssertEqual(DimensionUnit.millimeters.value(300, original: 100, resolution: 300), 25.4, accuracy: 0.001)
    XCTAssertEqual(DimensionUnit.points.value(300, original: 100, resolution: 300), 72, accuracy: 0.001)
    XCTAssertEqual(DimensionUnit.picas.value(300, original: 100, resolution: 300), 6, accuracy: 0.001)
  }

  @MainActor
  func testPhotoshopModalDialogAndSliderControlChrome() {
    _ = NSApplication.shared
    let slider = PhotoshopSliderControl(title: "Brightness:", value: 0, range: -150...150)
    slider.setValue(45)
    XCTAssertEqual(slider.intValue, 45)
    XCTAssertEqual(slider.field.stringValue, "45")
    slider.setValue(999)
    XCTAssertEqual(slider.intValue, 150)

    let dialog = PhotoshopModalDialog(title: "Brightness/Contrast", content: slider.view)
    XCTAssertEqual(dialog.panel.title, "Brightness/Contrast")
    XCTAssertEqual(dialog.panel.appearance?.name, .darkAqua)
  }
}
