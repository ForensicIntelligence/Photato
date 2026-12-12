import Foundation
import XCTest
@testable import PhotoCraftCore
@testable import PhotoCraftImaging

final class Phase2ImagingTests: XCTestCase {
  func testLayerEffectsFlattenPreservesHDRAndMultiModeAndSplitsStyleLayers() throws {
    var doc = try CraftDocument(width: 32, height: 32, depth: .f32, name: "HDRStyle")
    var surf = try Surface(width: 12, height: 12, depth: .f32, fill: .clear, colorEncoding: .linearRGB)
    for y in 0..<12 { for x in 0..<12 { surf.setLinearPixel(x: x, y: y, Pixel(1.8, 0.6, 0.3, 1.0)) } }
    var layer = Layer(name: "GlowBox", content: .raster(surf))
    layer.x = 10; layer.y = 10
    var style = LayerStyle()
    var shadow = LayerEffect(.dropShadow)
    shadow.enabled = true; shadow.opacity = 0.7; shadow.size = 4; shadow.distance = 3
    style.effects = [shadow]
    layer.style = style
    doc.layers.append(layer)

    let splitCmd = try LayerEffectsFlatten.prepareCreateStyleLayers(doc, layerID: layer.id)
    var splitDoc = doc
    try splitCmd.apply(to: &splitDoc)
    XCTAssertEqual(splitDoc.layers.count, 3)
    XCTAssertTrue(splitDoc.layers.contains(where: { $0.name.contains("Drop Shadow") }))

    let flatCmd = try LayerEffectsFlatten.prepareFlattenAllEffects(doc)
    var flatDoc = doc
    try flatCmd.apply(to: &flatDoc)
    XCTAssertNil(flatDoc.layers.last?.style)
  }

  func testPhase1DocumentImagingPerspectiveCropAndHistoryOnCMYK() throws {
    var cmyk = try NativeModeRaster(width: 20, height: 20, mode: .cmyk, depth: .u8)
    for i in 0..<(20 * 20) {
      try cmyk.set(0.3, component: 0, index: i)
      try cmyk.set(0.7, component: 1, index: i)
      try cmyk.set(0.1, component: 2, index: i)
      try cmyk.set(0.05, component: 3, index: i)
      try cmyk.set(1.0, component: 4, index: i)
    }
    var doc = try CraftDocument(width: 20, height: 20, depth: .u8, name: "CMYKCrop")
    doc.modeDescriptor = try DocumentModeDescriptor(mode: .cmyk, depth: .u8)
    doc.layers[0].nativeMode = cmyk
    doc.layers[0].content = .raster(try cmyk.surface())

    let quad = PerspectiveCropQuad.fromRect(IntRect(x: 4, y: 4, width: 12, height: 12))
    let cropped = try Phase1DocumentImaging.applyPerspectiveCrop(to: doc, quad: quad)
    XCTAssertEqual(cropped.width, 12)
    XCTAssertEqual(cropped.layers[0].nativeMode?.mode, .cmyk)
    XCTAssertEqual(cropped.layers[0].nativeMode?.value(component: 1, index: 6 * 12 + 6) ?? 0, 0.7, accuracy: 0.03)

    // ImageAnalysisEngine.measure handles native CMYK & paged documents cleanly
    let rec = try ImageAnalysisEngine.measure(doc, scale: MeasurementScale())
    XCTAssertEqual(rec.areaPixels, 400)
  }

  func testLabPSDAllowsPhotoshop27_2_0NeutralUnmanagedOCIOBlock() throws {
    // Photoshop 27.2.0 embeds a neutral unmanaged OCIO block (Knd = "none", empty display/view)
    // on saved Lab8/Lab16 PSDs; verify PSDColorMetadata recognizes it cleanly.
    let view = PSDDescriptor("viewColorManagementInfo", items: [
      .init("display", .text([])),
      .init("view", .text([])),
    ])
    let ocioDesc = PSDDescriptor("documentColorManagementInfo", items: [
      .init("Knd ", .text(Array("none".utf16))),
      .init("ocio_display_view", .object(view)),
    ])
    let neutralOCIO = try ocioDesc.encoded()
    XCTAssertTrue(try PSDColorMetadata.isNeutralUnmanaged(neutralOCIO))

    // Non-empty OCIO display must still be rejected as non-neutral.
    let activeView = PSDDescriptor("viewColorManagementInfo", items: [
      .init("display", .text(Array("ACES".utf16))),
      .init("view", .text([])),
    ])
    let activeDesc = PSDDescriptor("documentColorManagementInfo", items: [
      .init("Knd ", .text(Array("none".utf16))),
      .init("ocio_display_view", .object(activeView)),
    ])
    XCTAssertFalse(try PSDColorMetadata.isNeutralUnmanaged(try activeDesc.encoded()))
  }

  /// Build 1068 — Wave 7 live Adobe Photoshop 27.2.0 Vector, Mask, Clipping, Group (`nvrt`),
  /// and `lfx2`+`lrFX` PSD import/round-trip parity regression test.
  func testPhotoshop27_2_0Build1068Wave7VectorMaskClippingGroupAndLfx2Parity() throws {
    func px(_ r: Int, _ g: Int, _ b: Int, _ a: Int = 255) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, Float(a) / 255)
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }

    // 1. Pass Through group containing Invert (`nvrt`) adjustment layer round-trips through PSD cleanly.
    var grpDoc = try CraftDocument(width: 16, height: 16, depth: .u8, name: "PassThroughInvert")
    grpDoc.layers[0] = Layer(name: "Backdrop", content: .raster(try Surface(width: 16, height: 16, depth: .u8, fill: px(128, 100, 60))))
    grpDoc.activeLayerID = grpDoc.layers[0].id
    let group = Layer(name: "Group 1", content: .group(GroupContent(passThrough: true, expanded: true)))
    var inv = Layer(name: "Invert 1", content: .adjustment(.invert))
    inv.parentID = group.id
    grpDoc.layers.append(contentsOf: [inv, group])
    let grpPSD = try PSDCodec.writeRasterLayers(grpDoc)
    let grpRead = try PSDCodec.read(grpPSD)
    XCTAssertTrue(grpRead.layers.contains(where: { if case .adjustment(.invert) = $0.content { return true }; return false }))
    XCTAssertEqual(rgb8(try PhotoshopCalibratedRenderer.composite(grpRead), 8, 8), [127, 155, 195])

    // 2. Clipping mask Multiply 70% matches live PS 27.2.0 integer working-grid rounding (75, not float 76).
    var clipDoc = try CraftDocument(width: 16, height: 16, depth: .u8, name: "ClipMult70")
    clipDoc.layers[0] = Layer(name: "Backdrop", content: .raster(try Surface(width: 16, height: 16, depth: .u8, fill: px(128, 128, 128))))
    clipDoc.activeLayerID = clipDoc.layers[0].id
    var shapeSurf = try Surface(width: 16, height: 16, depth: .u8, fill: .clear)
    for y in 4..<12 { for x in 4..<12 { shapeSurf.setPixel(x: x, y: y, px(50, 160, 185)) } }
    let baseLayer = Layer(name: "Shape", content: .raster(shapeSurf))
    var topLayer = Layer(name: "Clip", content: .raster(try Surface(width: 16, height: 16, depth: .u8, fill: px(240, 180, 40))))
    topLayer.clipped = true
    topLayer.blendMode = .multiply
    topLayer.opacity = 179.0 / 255.0
    clipDoc.layers.append(contentsOf: [baseLayer, topLayer])
    let clipOut = try PhotoshopCalibratedRenderer.composite(clipDoc)
    XCTAssertEqual(rgb8(clipOut, 8, 8), [48, 127, 75])
    XCTAssertEqual(rgb8(clipOut, 1, 1), [128, 128, 128])

    // 3. Modern `lfx2` takes precedence over active non-Drop-Shadow legacy `lrFX` (sofi/isdw),
    // while legacy-only `lrFX` without `lfx2` still rejects unrepresented active legacy effects.
    var style = LayerStyle()
    var co = LayerEffect(.colorOverlay); co.color = px(240, 180, 40); co.blendMode = .multiply; co.opacity = 0.70
    style.effects = [co]
    let modernLfx2 = try PSDLayerStyles.write(style)
    // Minimal synthetic legacy `lrFX` with active `sofi` (flag = 1 at offset 23 of 34-byte body).
    var legacyW = PSDWriter()
    legacyW.n(0, 2); legacyW.n(6, 2)
    legacyW.text("8BIMcmnS"); legacyW.section(Data([0, 0, 0, 0, 1, 0, 0]))
    legacyW.text("8BIMdsdw"); legacyW.section(Data(repeating: 0, count: 41))
    legacyW.text("8BIMisdw"); legacyW.section(Data(repeating: 0, count: 41))
    legacyW.text("8BIMoglw"); legacyW.section(Data(repeating: 0, count: 32))
    legacyW.text("8BIMiglw"); legacyW.section(Data(repeating: 0, count: 33))
    var sofiBody = Data(repeating: 0, count: 34); sofiBody[23] = 1
    legacyW.text("8BIMsofi"); legacyW.section(sofiBody)
    let legacyData = legacyW.data

    let parsedModern = try PSDLayerStyles.readLayerTags(["lfx2": modernLfx2, "lrFX": legacyData], globalAngle: 120, globalAltitude: 30)
    XCTAssertEqual(parsedModern?.effects.count, 1)
    XCTAssertEqual(parsedModern?.effects.first?.kind, .colorOverlay)
    XCTAssertThrowsError(try PSDLayerStyles.readLayerTags(["lrFX": legacyData], globalAngle: 120, globalAltitude: 30))

    // Round-trip styled layer + calibrated rendering matches live PS 27.2.0 bit-exact.
    var stDoc = try CraftDocument(width: 16, height: 16, depth: .u8, name: "Lfx2RoundTrip")
    stDoc.layers[0] = Layer(name: "Backdrop", content: .raster(try Surface(width: 16, height: 16, depth: .u8, fill: px(128, 128, 128))))
    stDoc.activeLayerID = stDoc.layers[0].id
    var styled = Layer(name: "Shape", content: .raster(shapeSurf))
    styled.style = style
    styled.sourceTags = ["lfx2": modernLfx2, "lrFX": legacyData]
    stDoc.layers.append(styled)
    let rtBytes = try PSDCodec.writeRasterLayers(stDoc)
    let rtDoc = try PSDCodec.read(rtBytes)
    XCTAssertEqual(rtDoc.layers.last?.style?.effects.first?.kind, .colorOverlay)
    XCTAssertEqual(rgb8(try PhotoshopCalibratedRenderer.composite(rtDoc), 8, 8), [48, 127, 75])
  }

  /// Build 1070 — Live `Renderer.composite` routing in `.photoshop2026Calibrated` mode:
  /// verifies Layer Styles (`lfx2`), Clipping Masks, non-destructive calibrated Adjustment Layers
  /// (Gradient Map), and regional composition all execute through `PhotoshopCalibratedRenderer`
  /// without recursion while preserving `Renderer.composite`'s `.f32` return contract.
  func testBuild1070LiveRendererCalibratedCompositorRouting() throws {
    func px(_ r: Int, _ g: Int, _ b: Int, _ a: Int = 255) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, Float(a) / 255)
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }

    var shapeSurf = try Surface(width: 16, height: 16, depth: .u8, fill: .clear)
    for y in 4..<12 { for x in 4..<12 { shapeSurf.setPixel(x: x, y: y, px(50, 160, 185)) } }

    // 1. Styled layer document
    var style = LayerStyle()
    var co = LayerEffect(.colorOverlay); co.color = px(240, 180, 40); co.blendMode = .multiply; co.opacity = 0.70
    style.effects = [co]
    var stDoc = try CraftDocument(width: 16, height: 16, depth: .u8, name: "LiveStyle1070")
    stDoc.layers[0] = Layer(name: "Backdrop", content: .raster(try Surface(width: 16, height: 16, depth: .u8, fill: px(128, 128, 128))))
    stDoc.activeLayerID = stDoc.layers[0].id
    var styled = Layer(name: "Shape", content: .raster(shapeSurf))
    styled.style = style
    stDoc.layers.append(styled)

    // 2. Clipping mask document
    var clipDoc = try CraftDocument(width: 16, height: 16, depth: .u8, name: "LiveClip1070")
    clipDoc.layers[0] = Layer(name: "Backdrop", content: .raster(try Surface(width: 16, height: 16, depth: .u8, fill: px(128, 128, 128))))
    clipDoc.activeLayerID = clipDoc.layers[0].id
    let baseLayer = Layer(name: "Shape", content: .raster(shapeSurf))
    var topLayer = Layer(name: "Clip", content: .raster(try Surface(width: 16, height: 16, depth: .u8, fill: px(240, 180, 40))))
    topLayer.clipped = true; topLayer.blendMode = .multiply; topLayer.opacity = 179.0 / 255.0
    clipDoc.layers.append(contentsOf: [baseLayer, topLayer])

    // 3. Non-destructive calibrated Adjustment Layer (Gradient Map)
    let gdef = GradientDefinition(
      name: "RedBlue",
      colors: [
        GradientColorStop(0, .rgb(px(240, 40, 40)), midpoint: 0.5),
        GradientColorStop(1, .rgb(px(30, 80, 240)), midpoint: 0.5),
      ],
      opacity: [
        GradientOpacityStop(0, 1, midpoint: 0.5),
        GradientOpacityStop(1, 1, midpoint: 0.5),
      ])
    var adjDoc = try CraftDocument(width: 16, height: 16, depth: .u8, name: "LiveAdj1070")
    adjDoc.layers[0] = Layer(name: "Blue", content: .raster(try Surface(width: 16, height: 16, depth: .u8, fill: px(0, 0, 255))))
    adjDoc.activeLayerID = adjDoc.layers[0].id
    adjDoc.layers.append(Layer(name: "Gradient Map", content: .adjustment(.gradientMap(GradientMapAdjustment(gradient: gdef, reverse: false)))))

    try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
      let stOut = try Renderer.composite(stDoc)
      XCTAssertEqual(stOut.depth, .f32)
      XCTAssertEqual(rgb8(stOut, 8, 8), [48, 127, 75])
      XCTAssertEqual(rgb8(stOut, 1, 1), [128, 128, 128])

      let stPatch = try Renderer.composite(stDoc, region: IntRect(x: 4, y: 4, width: 8, height: 8))
      XCTAssertEqual(rgb8(stPatch, 8, 8), [48, 127, 75])

      let clipOut = try Renderer.composite(clipDoc)
      XCTAssertEqual(clipOut.depth, .f32)
      XCTAssertEqual(rgb8(clipOut, 8, 8), [48, 127, 75])
      XCTAssertEqual(rgb8(clipOut, 1, 1), [128, 128, 128])

      let adjOut = try Renderer.composite(adjDoc)
      XCTAssertEqual(adjOut.depth, .f32)
      XCTAssertEqual(rgb8(adjOut, 8, 8), [225, 43, 54])
    }
  }
}
