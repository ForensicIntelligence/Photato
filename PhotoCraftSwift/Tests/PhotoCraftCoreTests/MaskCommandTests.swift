import Foundation
import PhotoCraftCore
import XCTest

final class MaskCommandTests: XCTestCase {
  func raster(_ layer: Layer) throws -> Surface {
    guard case .raster(let pixels) = layer.content else {
      throw CraftError.invalid("Expected pixels")
    }
    return pixels
  }

  // Port of PhotoCraft's layer_menu_cmds mask_apply_from_transparency_hide_selection case.
  func testHideSelectionApplyAndFromTransparencyAtEveryDepth() throws {
    for depth in PixelDepth.allCases {
      var doc = try CraftDocument(width: 4, height: 2, depth: depth)
      let id = doc.layers[0].id
      doc.layers[0].content = .raster(
        try Surface(width: 4, height: 2, depth: depth, fill: Pixel(0.2, 0.4, 0.6)))
      doc.selection = IntRect(x: 0, y: 0, width: 2, height: 2)
      var session = EditorSession(document: doc)
      try session.execute(.createMask(id, .hideSelection))
      XCTAssertNil(session.document.selection)
      XCTAssertEqual(try MaskSampler(layer: session.document.layers[0]).coverage(x: 0.5, y: 0.5), 0)
      XCTAssertEqual(try MaskSampler(layer: session.document.layers[0]).coverage(x: 3.5, y: 0.5), 1)
      try session.execute(.applyMask(id))
      let applied = session.document
      XCTAssertNil(applied.layers[0].mask)
      XCTAssertNil(applied.layers[0].maskProperties)
      let pixels = try raster(applied.layers[0])
      XCTAssertEqual(applied.layers[0].x, 2)
      XCTAssertEqual(pixels.width, 2)
      XCTAssertEqual(pixels.height, 2)
      XCTAssertEqual(pixels.pixel(x: 0, y: 0).a, 1)
      XCTAssertEqual(pixels.pixel(x: 1, y: 0).a, 1)
      XCTAssertEqual(pixels.pixel(x: 0, y: 0).rgb, try raster(doc.layers[0]).pixel(x: 2, y: 0).rgb)
      XCTAssertEqual(session.undoStack.last?.label, "Apply Layer Mask")
      try session.execute(.createMask(id, .fromTransparency))
      let split = session.document.layers[0]
      XCTAssertEqual(try raster(split).pixel(x: 0, y: 0).a, 1)
      let coverage = try MaskSampler(layer: split)
      XCTAssertEqual(coverage.coverage(x: 0.5, y: 0.5), 0)
      XCTAssertEqual(coverage.coverage(x: 3.5, y: 0.5), 1)
      XCTAssertEqual(
        try NativeArchive.decode(NativeArchive.encode(session.document)), session.document)
      try session.undo()
      XCTAssertEqual(session.document, applied)
      try session.undo()
      XCTAssertNotNil(session.document.layers[0].mask)
      try session.undo()
      XCTAssertEqual(session.document, doc)
    }
  }

  func testSelectionMasksUseDocumentCoordinatesForTransformedLayersAndGroups() throws {
    for group in [false, true] {
      var doc = try CraftDocument(width: 4, height: 2, depth: .u16)
      var layer = Layer(name: "Target", content: group ? .group(GroupContent()) : .fill(.white))
      layer.x = 9
      layer.y = -2
      layer.affine = .rotation(30)
      doc.layers = [layer]
      doc.activeLayerID = layer.id
      doc.setCoverageSelection(
        try SelectionMask(width: 4, height: 2, bytes: [0, 64, 128, 255, 0, 0, 0, 0]))
      for kind in [LayerMaskCreation.revealSelection, .hideSelection] {
        var session = EditorSession(document: doc)
        try session.execute(.createMask(layer.id, kind))
        let mask = try MaskSampler(layer: session.document.layers[0])
        for x in 0..<4 {
          let value = Float([0, 64, 128, 255][x]) / 255
          XCTAssertEqual(
            mask.coverage(x: Double(x) + 0.5, y: 0.5),
            kind == .hideSelection ? 1 - value : value, accuracy: 0.00002)
        }
        XCTAssertEqual(mask.coverage(x: -100, y: 100), kind == .hideSelection ? 1 : 0)
        XCTAssertNil(session.document.selectionMask)
        XCTAssertEqual(session.document.layers[0].content, layer.content)
        XCTAssertEqual(session.document.layers[0].mask?.depth, .u16)
      }
    }
  }

  func testApplyUsesFeatherDensityInversionAndLeavesOtherLayerStateEditable() throws {
    for depth in PixelDepth.allCases {
      var doc = try CraftDocument(width: 12, height: 10, depth: depth)
      var layer = Layer(
        name: "Offset",
        content: .raster(
          try Surface(width: 6, height: 6, depth: depth, fill: Pixel(0.8, 0.3, 0.1, 0.5))))
      layer.x = 3
      layer.y = 2
      layer.mask = try Surface(width: 1, height: 1, fill: .white)
      var properties = MaskProperties()
      properties.transform = .translation(2, 2)
      properties.feather = 1
      properties.density = 0.4
      properties.inverted = true
      properties.linked = false
      layer.maskProperties = properties
      layer.opacity = 0.6
      layer.blendMode = .multiply
      layer.vectorMask = VectorMask()
      layer.sourceTags = ["lyid": Data([0, 0, 0, 17])]
      doc.layers = [layer]
      doc.activeLayerID = layer.id
      // Apply affects the entire stored layer, regardless of the current selection.
      doc.selection = IntRect(x: 0, y: 0, width: 1, height: 1)
      var session = EditorSession(document: doc)
      try session.execute(.applyMask(layer.id))
      let result = session.document.layers[0]
      let old = try raster(layer).pixel(x: 2, y: 2)
      // The impulse receives the center tap (96/256) on both axes.
      // The integer paths round the filter stages and the resulting layer alpha.
      let expected: Float = switch depth {
      case .u8: 121 / 255
      case .u16: 30_926 / 65_535
      case .f32: 0.471875
      }
      XCTAssertEqual(try raster(result).pixel(x: 2, y: 2).a, expected)
      XCTAssertEqual(try raster(result).pixel(x: 2, y: 2).rgb, old.rgb)
      XCTAssertEqual(result.vectorMask, layer.vectorMask)
      XCTAssertEqual(result.opacity, layer.opacity)
      XCTAssertEqual(result.blendMode, layer.blendMode)
      XCTAssertEqual(result.sourceTags, layer.sourceTags)
      XCTAssertEqual(session.document.selection, doc.selection)
      try session.undo()
      XCTAssertEqual(session.document, doc)
    }
  }

  func testFromTransparencyRetainsOffCanvasAndExtendedHiddenRGB() throws {
    var doc = try CraftDocument(width: 2, height: 2, depth: .f32)
    var pixels = try Surface(width: 4, height: 2, depth: .f32, fill: Pixel(-0.2, 2, 0.8, 0.75))
    pixels.setPixel(x: 0, y: 0, Pixel(4, -1, 0.2, 0))
    var layer = Layer(name: "Off canvas", content: .raster(pixels))
    layer.x = -1
    doc.layers = [layer]
    doc.activeLayerID = layer.id
    var session = EditorSession(document: doc)
    try session.execute(.createMask(layer.id, .fromTransparency))
    XCTAssertEqual(session.document.layers[0].x, -1)
    XCTAssertEqual(session.document.layers[0].mask?.width, 4)
    XCTAssertEqual(try raster(session.document.layers[0]).pixel(x: 0, y: 0), Pixel(4, -1, 0.2, 1))
    XCTAssertEqual(session.document.layers[0].mask?.pixel(x: 0, y: 0).r, 0)
    try session.execute(.applyMask(layer.id))
    let result = try raster(session.document.layers[0])
    for y in 0..<2 {
      for x in 0..<4 { XCTAssertEqual(result.pixel(x: x, y: y), pixels.pixel(x: x, y: y)) }
    }
  }

  func testApplyDisabledMaskAndDeleteAreDistinct() throws {
    var doc = try CraftDocument(width: 2, height: 2)
    let id = doc.layers[0].id
    try Command.createMask(id, .hideAll).apply(to: &doc)
    doc.layers[0].maskProperties?.enabled = false
    var applied = EditorSession(document: doc)
    try applied.execute(.applyMask(id))
    XCTAssertEqual(try raster(applied.document.layers[0]).pixel(x: 0, y: 0).a, 0)
    var deleted = EditorSession(document: doc)
    try deleted.execute(.deleteMask(id))
    XCTAssertEqual(deleted.document.layers[0].content, doc.layers[0].content)
    XCTAssertNil(deleted.document.layers[0].maskProperties)
    try deleted.undo()
    XCTAssertEqual(deleted.document, doc)
  }

  func testApplySparseMaskAtMaximumCanvasCropsWithoutMaterializingTheCanvas() throws {
    let side = Surface.maxDimension
    var doc = try CraftDocument(width: side, height: side, depth: .u16)
    let id = doc.layers[0].id
    doc.layers[0].content = .raster(try Surface(width: side, height: side, depth: .u16, fill: .white))
    var mask = try Surface(width: 2, height: 2, depth: .u16, fill: .black)
    mask.setPixel(x: 1, y: 1, .white)
    doc.layers[0].mask = mask
    var options = MaskProperties()
    options.transform = .translation(Double(side - 2), Double(side - 2))
    doc.layers[0].maskProperties = options
    var session = EditorSession(document: doc)
    try session.execute(.applyMask(id))
    let layer = session.document.layers[0]
    let pixels = try raster(layer)
    XCTAssertEqual(layer.x, side - 1)
    XCTAssertEqual(layer.y, side - 1)
    XCTAssertEqual(pixels.width, 1)
    XCTAssertEqual(pixels.height, 1)
    XCTAssertEqual(pixels.pixel(x: 0, y: 0), .white)
    XCTAssertNil(layer.mask)
    try session.undo()
    XCTAssertEqual(session.document, doc)
  }

  func testAppliedMaskCropKeepsBrushAndPencilEditableOutsideTheStoredRaster() throws {
    var document = try CraftDocument(width: 32, height: 24)
    let id = document.layers[0].id
    document.layers[0].content = .raster(try Surface(width: 32, height: 24, fill: .white))
    document.selection = IntRect(x: 7, y: 5, width: 3, height: 2)
    var session = EditorSession(document: document)
    try session.execute(.createMask(id, .revealSelection))
    try session.execute(.applyMask(id))
    let cropped = try NativeArchive.decode(NativeArchive.encodeChunked(session.document))
    XCTAssertEqual(cropped.layers[0].x, 7)
    XCTAssertEqual(cropped.layers[0].y, 5)
    XCTAssertEqual(try raster(cropped.layers[0]).width, 3)

    var brush = Brush()
    brush.size = 1
    brush.hardness = 1
    brush.color = .black
    brush.settings = .init()
    let marks = [StrokePoint(x: 18.5, y: 16.5)]
    var painted = cropped
    try Command.stroke(id, marks, brush).apply(to: &painted)
    XCTAssertEqual(painted.layers[0].x, 0)
    XCTAssertEqual(painted.layers[0].y, 0)
    let pixels = try raster(painted.layers[0])
    XCTAssertEqual(pixels.pixel(x: 7, y: 5), .white)
    XCTAssertEqual(pixels.pixel(x: 18, y: 16), .black)
    XCTAssertEqual(pixels.pixel(x: 6, y: 5), .clear)

    let retained = try DocumentBrushStrokeSession(document: cropped, layerID: id, brush: brush)
    XCTAssertEqual(try retained.append([]), cropped)
    XCTAssertEqual(try retained.append(marks), painted)
    var history = EditorSession(document: cropped)
    try history.executePrepared(retained.prepareEdit(points: marks))
    XCTAssertEqual(history.document, painted)
    try history.undo()
    XCTAssertEqual(history.document, cropped)

    let pencil = PaintToolRequest(tool: .pencil, target: .pixels(id), points: marks, brush: brush)
    let pencilLayer = try PaintingEdit.prepare(pencil, in: cropped).result.layers[0]
    XCTAssertEqual(try raster(pencilLayer).pixel(x: 18, y: 16), .black)

    var clipped = cropped
    clipped.selection = IntRect(x: 7, y: 5, width: 3, height: 2)
    let before = clipped
    try Command.stroke(id, marks, brush).apply(to: &clipped)
    XCTAssertEqual(clipped, before)
  }

  func testInvalidMaskOperationsAreTransactionalIncludingInheritedLocks() throws {
    var doc = try CraftDocument(width: 4, height: 4)
    let id = doc.layers[0].id
    for command in [
      Command.applyMask(id), .deleteMask(id), .createMask(id, .revealSelection),
      .createMask(id, .hideSelection),
    ] {
      var session = EditorSession(document: doc)
      XCTAssertThrowsError(try session.execute(command))
      XCTAssertEqual(session.document, doc)
      XCTAssertTrue(session.undoStack.isEmpty)
    }
    try Command.createMask(id, .revealAll).apply(to: &doc)
    var existing = EditorSession(document: doc)
    XCTAssertThrowsError(try existing.execute(.createMask(id, .fromTransparency)))
    for content in [LayerContent.fill(.white), .group(GroupContent()), .adjustment(.invert)] {
      var candidate = doc
      candidate.layers[0].content = content
      var session = EditorSession(document: candidate)
      XCTAssertThrowsError(try session.execute(.applyMask(id)))
      XCTAssertEqual(session.document, candidate)
    }
    var parent = Layer(name: "Locked folder", content: .group(GroupContent()))
    parent.locked = true
    doc.layers[0].parentID = parent.id
    doc.layers.append(parent)
    for command in [Command.applyMask(id), .deleteMask(id)] {
      var session = EditorSession(document: doc)
      XCTAssertThrowsError(try session.execute(command))
      XCTAssertEqual(session.document, doc)
    }
  }
}

extension MaskCommandTests {
  func testSelectionMaskUsesItsRectangleWithoutAllocatingMaximumCanvas() throws {
    let size = Surface.maxDimension
    var source = try CraftDocument(width: size, height: size)
    source.selection = IntRect(x: 2, y: 3, width: size - 5, height: size - 7)
    let id = source.layers[0].id
    for kind in [LayerMaskCreation.revealSelection, .hideSelection] {
      var document = source
      try Command.createMask(id, kind).apply(to: &document)
      let layer = document.layers[0]
      let mask = try XCTUnwrap(layer.mask)
      XCTAssertEqual(mask.width, size - 5)
      XCTAssertEqual(mask.height, size - 7)
      XCTAssertEqual(mask.tileCount, 0)
      XCTAssertEqual(layer.maskCoordinateTransform, .translation(2, 3))
      let sampler = try MaskSampler(layer: layer)
      XCTAssertEqual(sampler.coverage(x: 2.5, y: 3.5), kind == .revealSelection ? 1 : 0)
      XCTAssertEqual(sampler.coverage(x: 0.5, y: 0.5), kind == .revealSelection ? 0 : 1)
      XCTAssertNil(document.selection)
    }
  }

  func testPaintingOutsideNewSelectionMaskRetainsItsExistingCoverage() throws {
    var document = try CraftDocument(width: 25, height: 20)
    document.selection = IntRect(x: 9, y: 8, width: 5, height: 5)
    let id = document.layers[0].id
    try Command.createMask(id, .revealSelection).apply(to: &document)
    XCTAssertEqual(document.layers[0].maskCoordinateTransform, .translation(9, 8))
    var brush = Brush()
    brush.color = .white
    brush.size = 2
    brush.hardness = 1
    try Command.maskStroke(id, [.init(x: 4.5, y: 9.5)], brush).apply(to: &document)
    let sampler = try MaskSampler(layer: document.layers[0])
    XCTAssertEqual(sampler.coverage(x: 4.5, y: 9.5), 1)
    XCTAssertEqual(sampler.coverage(x: 10.5, y: 9.5), 1)
    XCTAssertEqual(sampler.coverage(x: 20.5, y: 18.5), 0)
  }

  func testPagedSoftSelectionUsesCroppedStorageAtEachDepth() throws {
    let extent = Surface.maxDimension
    let region = IntRect(x: 288_997, y: 177_052, width: 3, height: 2)
    let selection = try SelectionMask.sampledCoverage(width: extent, height: extent, regions: [region]) { x, y in
      region.contains(x, y) ? [64, 128, 255][x - region.x] : 0
    }
    XCTAssertTrue(selection.isPaged)
    for depth in PixelDepth.allCases {
      for kind in [LayerMaskCreation.revealSelection, .hideSelection] {
        var document = try CraftDocument(width: extent, height: extent, depth: depth)
        document.setCoverageSelection(selection)
        try Command.createMask(document.layers[0].id, kind).apply(to: &document)
        let layer = document.layers[0]
        let mask = try XCTUnwrap(layer.mask)
        XCTAssertEqual(mask.depth, depth)
        XCTAssertEqual(mask.width, 3)
        XCTAssertEqual(mask.height, 2)
        XCTAssertEqual(layer.maskCoordinateTransform, .translation(Double(region.x), Double(region.y)))
        for x in 0..<region.width {
          let coverage = Float([64, 128, 255][x]) / 255
          XCTAssertEqual(mask.pixel(x: x, y: 0).r,
            depth.quantize(kind == .revealSelection ? coverage : 1 - coverage))
        }
      }
    }
  }
}
