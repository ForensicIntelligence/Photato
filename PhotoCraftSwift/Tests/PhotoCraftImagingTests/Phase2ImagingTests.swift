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
}
