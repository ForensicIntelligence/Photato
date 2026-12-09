import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import XCTest

final class Wave45ImagingTests: XCTestCase {
  func testTypeOutlinesWorkPathConvertToShapeAntiAliasMissingFontsAndLoremIpsum() throws {
    var doc = try CraftDocument(width: 120, height: 60, depth: .u8)
    let tc = TextContent(text: "Hello", fontName: "NonExistentFontXYZ-Regular", size: 24, color: Pixel(0.1, 0.2, 0.8, 1))
    var textLayer = Layer(name: "Title", content: .text(tc))
    textLayer.x = 10; textLayer.y = 10
    doc.layers.append(textLayer)
    doc.activeLayerID = textLayer.id

    var session = EditorSession(document: doc)

    // 1. Missing fonts detection & resolution
    let available = Set(NSFontManager.shared.availableFonts)
    let missing = TypeOutlineEngine.missingFonts(in: session.document, available: available)
    XCTAssertTrue(missing.contains("NonExistentFontXYZ-Regular"))
    try session.execute(try TypeOutlineEngine.prepareResolveMissingFonts(session.document, fallbackFont: "HelveticaNeue", available: available))
    XCTAssertTrue(TypeOutlineEngine.missingFonts(in: session.document, available: available).isEmpty)

    func textContent(of id: UUID) -> TextContent? {
      guard let layer = session.document.layers.first(where: { $0.id == id }),
            case .text(let tc) = layer.content else { return nil }
      return tc
    }
    // 2. Anti-Alias mode
    try session.execute(try TypeOutlineEngine.prepareSetAntiAlias(session.document, layerID: textLayer.id, mode: .smooth))
    XCTAssertEqual(textContent(of: textLayer.id)?.typography?.antialiasMode, .smooth)

    // 3. Update All Text Layers
    try session.execute(try TypeOutlineEngine.prepareUpdateAllTextLayers(session.document))

    // 4. Create Work Path from CoreText glyph outlines
    try session.execute(try TypeOutlineEngine.prepareCreateWorkPath(session.document, layerID: textLayer.id))
    let workPath = try XCTUnwrap(session.document.paths?.first(where: \.isWorkPath))
    XCTAssertFalse(workPath.path.components.isEmpty)

    // 5. Paste Lorem Ipsum into active text layer
    try session.execute(try TypeOutlineEngine.preparePasteLoremIpsum(session.document, layerID: textLayer.id))
    XCTAssertTrue(textContent(of: textLayer.id)?.text.contains("Lorem ipsum") == true)

    // 6. Convert Type to Live Shape + Undo restores editable text
    try session.execute(try TypeOutlineEngine.prepareConvertToShape(session.document, layerID: textLayer.id))
    XCTAssertNotNil(session.document.layers.first(where: { $0.id == textLayer.id })?.shape?.definition)
    try session.undo()
    XCTAssertNotNil(textContent(of: textLayer.id))
  }

  func testAnalysisMeasurementsScaleMarkerImageAssetsGeneratorDropletAndNotesIO() throws {
    var doc = try CraftDocument(width: 64, height: 64, depth: .u8)
    let fill = try Surface(width: 64, height: 64, fill: Pixel(0.5, 0.5, 0.5, 1))
    doc.layers[0].content = .raster(fill)
    doc.layers[0].name = "200% hero.jpg80, icon.png"
    doc.selection = IntRect(x: 10, y: 10, width: 20, height: 10)

    // 1. Quantitative measurement with custom scale (2 px = 1 mm)
    let scale = MeasurementScale(pixelLength: 2, logicalLength: 1, logicalUnits: "mm")
    let rec = try ImageAnalysisEngine.measure(doc, scale: scale, countMarkers: [CountMarker(number: 1, x: 15, y: 15)])
    XCTAssertEqual(rec.areaPixels, 200)
    XCTAssertEqual(rec.areaLogical, 50.0, accuracy: 0.01)
    XCTAssertEqual(rec.count, 1)
    XCTAssertEqual(rec.grayMean, 127.5, accuracy: 2.0)
    XCTAssertTrue(rec.csvRow().contains("mm"))

    // 2. Place Scale Marker layer
    var session = EditorSession(document: doc)
    try session.execute(try ImageAnalysisEngine.preparePlaceScaleMarker(session.document, logicalLength: 10, scale: scale))
    XCTAssertEqual(session.document.layers.count, 2)
    XCTAssertTrue(session.document.layers.last?.name.contains("Scale Marker") == true)

    // 3. Image Assets Generator syntax parser & disk export
    let specs = ImageAssetsGenerator.specs(in: doc)
    XCTAssertEqual(specs.count, 2)
    XCTAssertEqual(specs[0].filename, "hero.jpg")
    XCTAssertEqual(specs[0].scaleFactor, 2.0, accuracy: 0.001)
    XCTAssertEqual(specs[0].quality, 80)
    XCTAssertEqual(specs[1].filename, "icon.png")
    let outDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: outDir) }
    let written = try ImageAssetsGenerator.generate(in: doc, to: outDir)
    XCTAssertEqual(written.count, 2)

    // 4. Droplet recipe & Notes import
    let dropletData = try DropletRecipe(actionName: "Web Resize", outputFormat: "png").encoded()
    XCTAssertFalse(dropletData.isEmpty)
    let notes = try DocumentNotesIO.decodeNotes(from: Data("First note\n\nSecond note".utf8))
    XCTAssertEqual(notes.count, 2)
  }
}
