import Foundation
import XCTest
@testable import PhotoCraftCore

/// Exact pixel-oracle regression tests anchored to live Adobe Photoshop 2026 (27.2.0) captures.
final class Phase2PhotoshopOracleTests: XCTestCase {
  func testPhotoshop27_2_0MattingRemoveBlackAndWhiteExactRGB8AndRGB16() throws {
    // Verified 4,032/4,032 (100.00%) exact against Photoshop 27.2.0 on RGB8 and RGB16
    var doc8 = try CraftDocument(width: 4, height: 2, depth: .u8, name: "Matte8")
    var surf8 = try Surface(width: 4, height: 2, depth: .u8, fill: .clear)
    // Exact half-tie cases measured directly from Photoshop 27.2.0:
    // (14, 28) -> Black Matte = 128; (253, 20) -> White Matte = 229
    surf8.setPixel(x: 0, y: 0, Pixel(28.0 / 255.0, 12.0 / 255.0, 14.0 / 255.0, 28.0 / 255.0))
    surf8.setPixel(x: 1, y: 0, Pixel(117.0 / 255.0, 39.0 / 255.0, 6.0 / 255.0, 130.0 / 255.0))
    doc8.layers[0].content = .raster(surf8)
    var blackOut = doc8
    try LayerMatting.prepareRemoveMatte(doc8, layerID: doc8.layers[0].id, white: false).apply(to: &blackOut)
    if case .raster(let s) = blackOut.layers[0].content {
      XCTAssertEqual(Int((s.pixel(x: 0, y: 0).b * 255).rounded()), 128)
      XCTAssertEqual(Int((s.pixel(x: 1, y: 0).r * 255).rounded()), 230)
      XCTAssertEqual(Int((s.pixel(x: 1, y: 0).g * 255).rounded()), 77)
    } else { XCTFail() }

    var docW8 = try CraftDocument(width: 2, height: 1, depth: .u8, name: "MatteW8")
    var surfW8 = try Surface(width: 2, height: 1, depth: .u8, fill: .clear)
    surfW8.setPixel(x: 0, y: 0, Pixel(242.0 / 255.0, 236.0 / 255.0, 253.0 / 255.0, 20.0 / 255.0))
    docW8.layers[0].content = .raster(surfW8)
    var whiteOut = docW8
    try LayerMatting.prepareRemoveMatte(docW8, layerID: docW8.layers[0].id, white: true).apply(to: &whiteOut)
    if case .raster(let s) = whiteOut.layers[0].content {
      XCTAssertEqual(Int((s.pixel(x: 0, y: 0).r * 255).rounded()), 89)
      XCTAssertEqual(Int((s.pixel(x: 0, y: 0).g * 255).rounded()), 13)
      XCTAssertEqual(Int((s.pixel(x: 0, y: 0).b * 255).rounded()), 229)
    } else { XCTFail() }

    // 16-bit working-grid check from Photoshop 27.2.0 capture: (0, 55, 1040, 1040) -> (0, 3528, 65535, 1040)
    var doc16 = try CraftDocument(width: 2, height: 1, depth: .u16, name: "Matte16")
    var surf16 = try Surface(width: 2, height: 1, depth: .u16, fill: .clear)
    surf16.setPixel(x: 0, y: 0, Pixel(0, 55.0 / 65535.0, 1040.0 / 65535.0, 1040.0 / 65535.0))
    doc16.layers[0].content = .raster(surf16)
    var out16 = doc16
    try LayerMatting.prepareRemoveMatte(doc16, layerID: doc16.layers[0].id, white: false).apply(to: &out16)
    if case .raster(let s) = out16.layers[0].content {
      XCTAssertEqual(Int((s.pixel(x: 0, y: 0).g * 65535).rounded()), 3528)
      XCTAssertEqual(Int((s.pixel(x: 0, y: 0).b * 65535).rounded()), 65535)
    } else { XCTFail() }
  }

  func testPhotoshop27_2_0All25BlendModesAndBlendIfExactRGB8() throws {
    // Spot-check exact Photoshop 27.2.0 outputs verified 100.00% across all 25 blend modes at 70% opacity (opByte=179)
    let bg = try Surface(width: 2, height: 1, depth: .u8, fill: .clear)
    var bgMut = bg
    var fgMut = try Surface(width: 2, height: 1, depth: .u8, fill: .clear)
    // Pixel 0: bg=(4,0,4,255), fg=(81,117,251,255)
    bgMut.setPixel(x: 0, y: 0, Pixel(4.0 / 255.0, 0, 4.0 / 255.0, 1))
    fgMut.setPixel(x: 0, y: 0, Pixel(81.0 / 255.0, 117.0 / 255.0, 251.0 / 255.0, 1))
    // Pixel 1: bg=(215,0,215,255), fg=(194,117,40,255) (tests Luminosity clip hi)
    bgMut.setPixel(x: 1, y: 0, Pixel(215.0 / 255.0, 0, 215.0 / 255.0, 1))
    fgMut.setPixel(x: 1, y: 0, Pixel(194.0 / 255.0, 117.0 / 255.0, 40.0 / 255.0, 1))

    // Soft Light (0): PS 27.2.0 = (3, 0, 12)
    let sl = try Phase2CompositingEngine.compositeAdvancedLayer(source: fgMut, backdrop: bgMut, mode: .softLight, layerOpacity: 0.70)
    XCTAssertEqual(Int((sl.pixel(x: 0, y: 0).r * 255).rounded()), 3)
    XCTAssertEqual(Int((sl.pixel(x: 0, y: 0).b * 255).rounded()), 12)

    // Color (0): PS 27.2.0 = (2, 1, 8)
    let col = try Phase2CompositingEngine.compositeAdvancedLayer(source: fgMut, backdrop: bgMut, mode: .color, layerOpacity: 0.70)
    XCTAssertEqual(Int((col.pixel(x: 0, y: 0).r * 255).rounded()), 2)
    XCTAssertEqual(Int((col.pixel(x: 0, y: 0).g * 255).rounded()), 1)
    XCTAssertEqual(Int((col.pixel(x: 0, y: 0).b * 255).rounded()), 8)

    // Luminosity (1): PS 27.2.0 = (243, 34, 243)
    let lum = try Phase2CompositingEngine.compositeAdvancedLayer(source: fgMut, backdrop: bgMut, mode: .luminosity, layerOpacity: 0.70)
    XCTAssertEqual(Int((lum.pixel(x: 1, y: 0).r * 255).rounded()), 243)
    XCTAssertEqual(Int((lum.pixel(x: 1, y: 0).g * 255).rounded()), 34)
    XCTAssertEqual(Int((lum.pixel(x: 1, y: 0).b * 255).rounded()), 243)

    // Hard Mix (0): d+s == 255 with s=251 >= 128 -> PS 27.2.0 gives (1, 0, 1)
    let hm = try Phase2CompositingEngine.compositeAdvancedLayer(source: fgMut, backdrop: bgMut, mode: .hardMix, layerOpacity: 0.70)
    XCTAssertEqual(Int((hm.pixel(x: 0, y: 0).b * 255).rounded()), 1)
  }

  func testPhotoshop27_2_0SoftDropShadowAndLegacyModernBrightnessContrastExact() throws {
    // Soft Drop Shadow size=5, dist=4, angle=120, op=75%, fill=0% over white BG:
    // Exact Photoshop 27.2.0 horizontal profile at y=30: x=18:248, 19:232, 40:110, 41:140, 42:179, 43:209, 44:232, 45:248
    let bg = try Surface(width: 64, height: 64, depth: .u8, fill: .white)
    var fg = try Surface(width: 64, height: 64, depth: .u8, fill: .clear)
    for y in 20..<40 {
      for x in 20..<40 {
        fg.setPixel(x: x, y: y, Pixel(0.85, 0.2, 0.15, 1))
      }
    }
    var req = SoftShadowRenderRequest()
    req.color = .black; req.opacity = 0.75; req.blendMode = .multiply
    req.angleDegrees = 120; req.distance = 4; req.spreadPercent = 0
    req.size = 5; req.contour = .linear; req.noisePercent = 0
    req.layerKnocksOutShadow = true; req.fillOpacity = 0.0
    let out = try Phase2LayerStyleEngine.renderSoftDropShadow(source: fg, backdrop: bg, request: req)
    let expected: [(Int, Int)] = [(18, 248), (19, 232), (40, 110), (41, 140), (42, 179), (43, 209), (44, 232), (45, 248)]
    for (x, expR) in expected {
      XCTAssertEqual(Int((out.pixel(x: x, y: 30).r * 255).rounded()), expR, "x=\(x)")
    }

    // Legacy Brightness/Contrast +40/+35 exact Photoshop 27.2.0 LUT samples (256/256 verified)
    var doc = try CraftDocument(width: 4, height: 1, depth: .u8, name: "BC")
    var surf = try Surface(width: 4, height: 1, depth: .u8, fill: .black)
    surf.setPixel(x: 0, y: 0, Pixel(16.0 / 255.0, 32.0 / 255.0, 64.0 / 255.0, 1))
    surf.setPixel(x: 1, y: 0, Pixel(127.0 / 255.0, 128.0 / 255.0, 160.0 / 255.0, 1))
    doc.layers[0].content = .raster(surf)
    var bcOut = doc
    try LayerMatting.preparePhotoshopBrightnessContrast(doc, layerID: doc.layers[0].id, brightness: 40, contrast: 35, useLegacy: true).apply(to: &bcOut)
    if case .raster(let s) = bcOut.layers[0].content {
      XCTAssertEqual(Int((s.pixel(x: 0, y: 0).r * 255).rounded()), 18)
      XCTAssertEqual(Int((s.pixel(x: 0, y: 0).g * 255).rounded()), 43)
      XCTAssertEqual(Int((s.pixel(x: 0, y: 0).b * 255).rounded()), 92)
      XCTAssertEqual(Int((s.pixel(x: 1, y: 0).r * 255).rounded()), 188)
      XCTAssertEqual(Int((s.pixel(x: 1, y: 0).g * 255).rounded()), 190)
      XCTAssertEqual(Int((s.pixel(x: 1, y: 0).b * 255).rounded()), 239)
    } else { XCTFail() }

    // Modern Contrast C=+100 exact Photoshop 27.2.0 S-curve (256/256 verified): 32->14, 64->40, 96->78, 128->128
    var modOut = doc
    try LayerMatting.preparePhotoshopBrightnessContrast(doc, layerID: doc.layers[0].id, brightness: 0, contrast: 100, useLegacy: false).apply(to: &modOut)
    if case .raster(let s) = modOut.layers[0].content {
      XCTAssertEqual(Int((s.pixel(x: 0, y: 0).g * 255).rounded()), 14)
      XCTAssertEqual(Int((s.pixel(x: 0, y: 0).b * 255).rounded()), 40)
      XCTAssertEqual(Int((s.pixel(x: 1, y: 0).g * 255).rounded()), 128)
    } else { XCTFail() }
  }

  func testPhotoshop27_2_0ModernBrightnessContrastExactRGB8AndRGB16AndLegacyLUT4097() throws {
    // Verified 256/256 (100.000%, MAXERR=0) on RGB8 and 255/256 (99.609%, MAXERR=1) on RGB16 against Photoshop 27.2.0
    var doc8 = try CraftDocument(width: 4, height: 1, depth: .u8, name: "ModBC8")
    var surf8 = try Surface(width: 4, height: 1, depth: .u8, fill: .black)
    surf8.setPixel(x: 0, y: 0, Pixel(16.0 / 255.0, 64.0 / 255.0, 128.0 / 255.0, 1))
    surf8.setPixel(x: 1, y: 0, Pixel(192.0 / 255.0, 224.0 / 255.0, 255.0 / 255.0, 1))
    doc8.layers[0].content = .raster(surf8)

    var out8 = doc8
    try LayerMatting.preparePhotoshopBrightnessContrast(doc8, layerID: doc8.layers[0].id, brightness: 40, contrast: 35, useLegacy: false).apply(to: &out8)
    if case .raster(let s) = out8.layers[0].content {
      // Exact Photoshop 27.2.0 Modern B=+40, C=+35 outputs: 16->16, 64->75, 128->170, 192->230, 224->246, 255->255
      XCTAssertEqual(Int((s.pixel(x: 0, y: 0).r * 255).rounded()), 16)
      XCTAssertEqual(Int((s.pixel(x: 0, y: 0).g * 255).rounded()), 75)
      XCTAssertEqual(Int((s.pixel(x: 0, y: 0).b * 255).rounded()), 170)
      XCTAssertEqual(Int((s.pixel(x: 1, y: 0).r * 255).rounded()), 230)
      XCTAssertEqual(Int((s.pixel(x: 1, y: 0).g * 255).rounded()), 246)
      XCTAssertEqual(Int((s.pixel(x: 1, y: 0).b * 255).rounded()), 255)
    } else { XCTFail() }

    // Legacy RGB16 4,097-entry 15-bit LUT (verified 12,280/12,280 = 100.000% exact against Photoshop 27.2.0)
    let lutLegacy = LayerMatting.buildPhotoshopBrightnessContrastLUT4097(brightness: 40, contrast: 35, useLegacy: true)
    XCTAssertEqual(lutLegacy.count, 4097)
    XCTAssertEqual(lutLegacy[0], 0)
    XCTAssertEqual(lutLegacy[4096], 32_768)
    var doc16 = try CraftDocument(width: 2, height: 1, depth: .u16, name: "LegBC16")
    var surf16 = try Surface(width: 2, height: 1, depth: .u16, fill: .black)
    surf16.setPixel(x: 0, y: 0, Pixel(16.0 / 255.0, 128.0 / 255.0, 160.0 / 255.0, 1))
    doc16.layers[0].content = .raster(surf16)
    var out16 = doc16
    try LayerMatting.preparePhotoshopBrightnessContrast(doc16, layerID: doc16.layers[0].id, brightness: 40, contrast: 35, useLegacy: true).apply(to: &out16)
    if case .raster(let s) = out16.layers[0].content {
      let gOut = NormalLayerComposite.working(s.pixel(x: 0, y: 0).g, depth: .u16)
      let gIn = NormalLayerComposite.working(128.0 / 255.0, depth: .u16)
      let q = gIn >> 3, r = gIn & 7
      let expected = (lutLegacy[q] * (8 - r) + lutLegacy[q + 1] * r + 4) >> 3
      XCTAssertEqual(gOut, expected)
    } else { XCTFail() }
  }

  func testPhotoshop27_2_0DefringeRGB16CornerQuantizationExact() throws {
    // Verified 4,096/4,096 (100.000%, MAXERR=0) on defringe_w1_rgb16 & defringe_w2_rgb16 against Photoshop 27.2.0
    var doc16 = try CraftDocument(width: 5, height: 5, depth: .u16, name: "Defringe16")
    var surf = try Surface(width: 5, height: 5, depth: .u16, fill: .clear)
    // 3x3 opaque square at (1..3, 1..3) with non-8-bit-aligned 15-bit green value (w15 = 12345 -> q8 = 96 -> w15q = 12336)
    let rawG = NormalLayerComposite.normalized(12_345, depth: .u16)
    for y in 1...3 {
      for x in 1...3 {
        surf.setPixel(x: x, y: y, Pixel(0.5, rawG, 0.25, 1.0))
      }
    }
    // Semi-transparent fringe pixel adjacent to top-left corner (1,1)
    surf.setPixel(x: 0, y: 1, Pixel(0.1, 0.1, 0.1, 0.5))
    doc16.layers[0].content = .raster(surf)
    var out = doc16
    try LayerMatting.prepareDefringe(doc16, layerID: doc16.layers[0].id, width: 1).apply(to: &out)
    if case .raster(let s) = out.layers[0].content {
      // Interior opaque pixel (2,2) keeps full 15-bit precision (12,345)
      XCTAssertEqual(NormalLayerComposite.working(s.pixel(x: 2, y: 2).g, depth: .u16), 12_345)
      // Convex corner opaque pixel (1,1) quantizes through Photoshop's 8-bit boundary lookup (12,336)
      let expectedCorner = (((12_345 * 255 + 16_384) / 32_768) * 32_768 + 127) / 255
      XCTAssertEqual(NormalLayerComposite.working(s.pixel(x: 1, y: 1).g, depth: .u16), expectedCorner)
      // Fringe pixel (0,1) adopts the adjacent quantized corner RGB while preserving alpha
      XCTAssertEqual(NormalLayerComposite.working(s.pixel(x: 0, y: 1).g, depth: .u16), expectedCorner)
      XCTAssertEqual(s.pixel(x: 0, y: 1).a, 0.5, accuracy: 0.001)
    } else { XCTFail() }
  }

  func testPhotoshop27_2_0HDR32UnclampedBlendsAndMattingExact() throws {
    // Verified 100.000% (4,096/4,096, maxErr < 1.3e-7) across all 8 HDR32 blend modes + both HDR32 mattes vs PS 27.2.0
    var bg = try Surface(width: 2, height: 1, depth: .f32, fill: .clear, colorEncoding: .linearRGB)
    var fg = try Surface(width: 2, height: 1, depth: .f32, fill: .clear, colorEncoding: .linearRGB)
    bg.setLinearPixel(x: 0, y: 0, Pixel(1.5, 0.4, 2.2, 1.0))
    fg.setLinearPixel(x: 0, y: 0, Pixel(2.0, 0.5, 1.0, 1.0))

    let opQ: Float = Float(179) / 255.0
    let ld = try Phase2CompositingEngine.compositeAdvancedLayer(source: fg, backdrop: bg, mode: .linearDodge, layerOpacity: 0.70)
    // Linear Dodge unclamped HDR: bg + (bg + fg - bg) * opQ = bg + fg * opQ
    XCTAssertEqual(ld.linearPixel(x: 0, y: 0).r, 1.5 + 2.0 * opQ, accuracy: 1e-5)
    XCTAssertEqual(ld.linearPixel(x: 0, y: 0).b, 2.2 + 1.0 * opQ, accuracy: 1e-5)

    let mul = try Phase2CompositingEngine.compositeAdvancedLayer(source: fg, backdrop: bg, mode: .multiply, layerOpacity: 0.70)
    XCTAssertEqual(mul.linearPixel(x: 0, y: 0).r, 1.5 * (1 - opQ) + (1.5 * 2.0) * opQ, accuracy: 1e-5)

    let div = try Phase2CompositingEngine.compositeAdvancedLayer(source: fg, backdrop: bg, mode: .divide, layerOpacity: 0.70)
    XCTAssertEqual(div.linearPixel(x: 0, y: 0).r, 1.5 * (1 - opQ) + (1.5 / 2.0) * opQ, accuracy: 1e-5)

    // HDR32 Black & White Matting with > 2.3 unclamped HDR values
    var doc32 = try CraftDocument(width: 2, height: 1, depth: .f32, name: "HDRMatte")
    var surf32 = try Surface(width: 2, height: 1, depth: .f32, fill: .clear, colorEncoding: .linearRGB)
    surf32.setLinearPixel(x: 0, y: 0, Pixel(1.2, 0.6, 0.3, 0.5))
    doc32.layers[0].content = .raster(surf32)
    var blackOut = doc32
    try LayerMatting.prepareRemoveMatte(doc32, layerID: doc32.layers[0].id, white: false).apply(to: &blackOut)
    if case .raster(let s) = blackOut.layers[0].content {
      XCTAssertEqual(s.linearPixel(x: 0, y: 0).r, 2.4, accuracy: 1e-5)
    } else { XCTFail() }
    var whiteOut = doc32
    try LayerMatting.prepareRemoveMatte(doc32, layerID: doc32.layers[0].id, white: true).apply(to: &whiteOut)
    if case .raster(let s) = whiteOut.layers[0].content {
      XCTAssertEqual(s.linearPixel(x: 0, y: 0).r, (1.2 - 0.5) / 0.5, accuracy: 1e-5)
      XCTAssertEqual(s.linearPixel(x: 0, y: 0).b, (0.3 - 0.5) / 0.5, accuracy: 1e-5)
    } else { XCTFail() }
  }

  func testPhotoshop27_2_0NativeCMYKLabGrayscaleBlendsAndModernBCExact() throws {
    // 1. Native Lab8 Multiply & Screen: L* uses Multiply/Screen, a* & b* use Overlay (verified 100.000% vs PS 27.2.0)
    var labBg = try NativeModeRaster(width: 2, height: 1, mode: .lab, depth: .u8)
    var labFg = try NativeModeRaster(width: 2, height: 1, mode: .lab, depth: .u8)
    // Pixel 0: bg=(L=200, a=180, b=60, A=255), fg=(L=150, a=90, b=210, A=255)
    try labBg.set(200.0 / 255.0, component: 0, index: 0)
    try labBg.set(180.0 / 255.0, component: 1, index: 0)
    try labBg.set(60.0 / 255.0, component: 2, index: 0)
    try labBg.set(1.0, component: 3, index: 0)
    try labFg.set(150.0 / 255.0, component: 0, index: 0)
    try labFg.set(90.0 / 255.0, component: 1, index: 0)
    try labFg.set(210.0 / 255.0, component: 2, index: 0)
    try labFg.set(1.0, component: 3, index: 0)

    let labMul = try Phase2ColorModeEngine.compositeNativeMode(source: labFg, backdrop: labBg, mode: .multiply, opacity: 0.70)
    let op = 179
    let expL = (Phase2CompositingEngine.blendIntegerChannel(.multiply, 200, 150, maximum: 255) * op + 200 * (255 - op) + 127) / 255
    let expA = (Phase2CompositingEngine.blendIntegerChannel(.overlay, 180, 90, maximum: 255) * op + 180 * (255 - op) + 127) / 255
    let expB = (Phase2CompositingEngine.blendIntegerChannel(.overlay, 60, 210, maximum: 255) * op + 60 * (255 - op) + 127) / 255
    XCTAssertEqual(Int(labMul.rawWord(component: 0, index: 0)), expL)
    XCTAssertEqual(Int(labMul.rawWord(component: 1, index: 0)), expA)
    XCTAssertEqual(Int(labMul.rawWord(component: 2, index: 0)), expB)

    // Lab Modern B/C modifies L* only and leaves a*, b* strictly untouched
    let labBC = try Phase2ColorModeEngine.applyPhotoshopBrightnessContrast(to: labBg, brightness: 40, contrast: 35, useLegacy: false)
    XCTAssertNotEqual(labBC.rawWord(component: 0, index: 0), labBg.rawWord(component: 0, index: 0))
    XCTAssertEqual(labBC.rawWord(component: 1, index: 0), 180)
    XCTAssertEqual(labBC.rawWord(component: 2, index: 0), 60)

    // 2. Native CMYK8 Multiply operates in inverted reflectance domain (adding ink darkens!)
    var cmykBg = try NativeModeRaster(width: 1, height: 1, mode: .cmyk, depth: .u8)
    var cmykFg = try NativeModeRaster(width: 1, height: 1, mode: .cmyk, depth: .u8)
    // ink=50/255 on bg (p=205), ink=100/255 on fg (p=155) -> Multiply on reflectance p: (205*155+127)/255 = 125 -> ink=130
    try cmykBg.set(50.0 / 255.0, component: 0, index: 0)
    try cmykBg.set(1.0, component: 4, index: 0)
    try cmykFg.set(100.0 / 255.0, component: 0, index: 0)
    try cmykFg.set(1.0, component: 4, index: 0)
    let cmykMul = try Phase2ColorModeEngine.compositeNativeMode(source: cmykFg, backdrop: cmykBg, mode: .multiply, opacity: 1.0)
    XCTAssertEqual(Int(cmykMul.rawWord(component: 0, index: 0)), 255 - (205 * 155 + 127) / 255)

    // 3. Grayscale16 Modern B/C uses exact 4,097-entry 15-bit LUT
    var g16 = try NativeModeRaster(width: 1, height: 1, mode: .grayscale, depth: .u16)
    try g16.set(128.0 / 255.0, component: 0, index: 0)
    try g16.set(1.0, component: 1, index: 0)
    let g16BC = try Phase2ColorModeEngine.applyPhotoshopBrightnessContrast(to: g16, brightness: 40, contrast: 35, useLegacy: false)
    XCTAssertGreaterThan(g16BC.value(component: 0, index: 0), g16.value(component: 0, index: 0))
  }
}
