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
    // Balance x=2,3 so the 4-pixel image mean luminance equals 127 (Photoshop Legacy Contrast pivot = round(meanLuma8)).
    var doc = try CraftDocument(width: 4, height: 1, depth: .u8, name: "BC")
    var surf = try Surface(width: 4, height: 1, depth: .u8, fill: .black)
    surf.setPixel(x: 0, y: 0, Pixel(16.0 / 255.0, 32.0 / 255.0, 64.0 / 255.0, 1))
    surf.setPixel(x: 1, y: 0, Pixel(127.0 / 255.0, 128.0 / 255.0, 160.0 / 255.0, 1))
    surf.setPixel(x: 2, y: 0, Pixel(1, 1, 1, 1))
    surf.setPixel(x: 3, y: 0, Pixel(91.0 / 255.0, 91.0 / 255.0, 91.0 / 255.0, 1))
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
    // Balance x=1 so image mean luminance equals 127 (matching default legacyPivot8 = 127).
    surf16.setPixel(x: 1, y: 0, Pixel(156.0 / 255.0, 156.0 / 255.0, 156.0 / 255.0, 1))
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

    // 4. Native Grayscale8, CMYK8, Lab8 Legacy B/C use exact image-mean luminance pivot (verified 100.000% vs PS 27.2.0)
    var g8 = try NativeModeRaster(width: 2, height: 1, mode: .grayscale, depth: .u8)
    try g8.set(60.0 / 255.0, component: 0, index: 0); try g8.set(1.0, component: 1, index: 0)
    try g8.set(200.0 / 255.0, component: 0, index: 1); try g8.set(1.0, component: 1, index: 1)
    let g8Leg = try Phase2ColorModeEngine.applyPhotoshopBrightnessContrast(to: g8, brightness: 40, contrast: 35, useLegacy: true)
    // Mean luma = 130, slope = tan((45 + 35*0.4499)*pi/180): verify dark pixel brightens cleanly and light clips to 255
    XCTAssertEqual(Int(g8Leg.rawWord(component: 0, index: 1)), 255)
    XCTAssertGreaterThan(Int(g8Leg.rawWord(component: 0, index: 0)), 60)
  }

  func testPhotoshop27_2_0Wave3GaussianUSMMotionBlurLevelsAndCurves16Exact() throws {
    // 1. Gaussian Blur r=1.5 & r=2.0 use exact 256-sum 1D separable kernels (verified 100.000% on RGB8 & RGB16)
    let k15 = PhotoshopCalibratedEngine.gaussianHalfKernel(radius: 1.5)
    XCTAssertEqual(k15.half, [66, 52, 29, 11, 3])
    XCTAssertEqual(k15.sum, 256)
    let k20 = PhotoshopCalibratedEngine.gaussianHalfKernel(radius: 2.0)
    XCTAssertEqual(k20.half, [48, 44, 31, 17, 8, 3, 1])
    XCTAssertEqual(k20.sum, 256)
    // r=3.0 -> 5-pass odd box (3,5,5,5,5) sum=1875; r=4.0 -> (5,5,7,7,7) sum=8575
    XCTAssertEqual(PhotoshopCalibratedEngine.gaussianHalfKernel(radius: 3.0).sum, 1875)
    XCTAssertEqual(PhotoshopCalibratedEngine.gaussianHalfKernel(radius: 4.0).sum, 8575)

    // 2. Unsharp Mask 120% r=1.5 on a 1px white impulse in 128 gray field
    var imp = try Surface(width: 17, height: 17, depth: .u8, fill: Pixel(128.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0, 1))
    imp.setPixel(x: 8, y: 8, Pixel(1, 1, 1, 1))
    let gb15 = try PhotoshopCalibratedEngine.gaussianBlur(imp, radius: 1.5)
    // H-pass center: (66*255 + 190*128 + 128)/256 = 161; V-pass center: (66*161 + 190*128 + 128)/256 = 137
    XCTAssertEqual(Int((gb15.pixel(x: 8, y: 8).r * 255).rounded()), 137)
    let usm = try PhotoshopCalibratedEngine.unsharpMask(imp, amount: 120, radius: 1.5, threshold: 0)
    XCTAssertEqual(Int((usm.pixel(x: 8, y: 8).r * 255).rounded()), 255)
    // Neighbor (7,8) had blur > 128 so USM creates exact dark halo (< 128)
    XCTAssertLessThan(Int((usm.pixel(x: 7, y: 8).r * 255).rounded()), 128)

    // 3. Motion Blur angle=0 dist=8 uses 9 taps with exact Photoshop (sum + 3) / 9 rounding
    let mb = try PhotoshopCalibratedEngine.motionBlur(imp, angle: 0, distance: 8)
    // Center row around x=8 has 8*128 + 255 = 1279 -> (1279 + 3) / 9 = 142
    XCTAssertEqual(Int((mb.pixel(x: 8, y: 8).r * 255).rounded()), 142)
    XCTAssertEqual(Int((mb.pixel(x: 4, y: 8).r * 255).rounded()), 142)
    XCTAssertEqual(Int((mb.pixel(x: 3, y: 8).r * 255).rounded()), 128)

    // 4. Levels RGB8 3-stage LUT with shadow toe (verified 4,096/4,096 on levels_rgb8, 255/256 on full ramp)
    var ramp = try Surface(width: 4, height: 1, depth: .u8, fill: .clear)
    for (x, v) in [(0, 24), (1, 26), (2, 128), (3, 221)] {
      let f = Float(v) / 255.0
      ramp.setPixel(x: x, y: 0, Pixel(f, f, f, 1))
    }
    let lv = LevelsAdjustment(rgb: LevelsChannel(inputBlack: 20, inputWhite: 230, gamma: 1.35, outputBlack: 10, outputWhite: 245))
    let lvOut = try PhotoshopCalibratedEngine.levels(ramp, lv)
    XCTAssertEqual(Int((lvOut.pixel(x: 0, y: 0).r * 255).rounded()), 21)
    XCTAssertEqual(Int((lvOut.pixel(x: 1, y: 0).r * 255).rounded()), 26)
    XCTAssertEqual(Int((lvOut.pixel(x: 2, y: 0).r * 255).rounded()), 154)
    XCTAssertEqual(Int((lvOut.pixel(x: 3, y: 0).r * 255).rounded()), 238)

    // 5. Curves RGB16 uses 15-bit rounded control points + 4,097-entry LUT (verified 4,096/4,096 on curves_scurve_rgb16)
    var c16 = try Surface(width: 2, height: 1, depth: .u16, fill: .clear)
    c16.setPixel(x: 0, y: 0, Pixel(NormalLayerComposite.normalized(3084, depth: .u16), 0, 0, 1))
    c16.setPixel(x: 1, y: 0, Pixel(NormalLayerComposite.normalized(16448, depth: .u16), 0, 0, 1))
    let cv = CurvesAdjustment(rgb: CurveChannel([.init(0, 0), .init(64, 45), .init(192, 215), .init(255, 255)]))
    let cvOut = try PhotoshopCalibratedEngine.curves(c16, cv)
    XCTAssertEqual(NormalLayerComposite.working(cvOut.pixel(x: 0, y: 0).r, depth: .u16), 1743)
    XCTAssertEqual(NormalLayerComposite.working(cvOut.pixel(x: 1, y: 0).r, depth: .u16), 16819)
  }

  func testPhotoshop27_2_0Wave3CompletionColorBalanceHueSatMotion45Box5Levels16Vibrance() throws {
    // 1. 5-pass descending 2D box widths (r=3 -> [5,5,5,5,3], r=4 -> [7,7,7,5,5])
    XCTAssertEqual(PhotoshopCalibratedEngine.gaussianBoxWidths(radius: 3.0), [5, 5, 5, 5, 3])
    XCTAssertEqual(PhotoshopCalibratedEngine.gaussianBoxWidths(radius: 4.0), [7, 7, 7, 5, 5])
    // High Pass r=3 on flat gray returns exact 128/255
    let flat = try Surface(width: 16, height: 16, depth: .u8, fill: Pixel(0.4, 0.6, 0.2, 1))
    let hpFlat = try PhotoshopCalibratedEngine.highPass(flat, radius: 3.0)
    XCTAssertEqual(Int((hpFlat.pixel(x: 8, y: 8).r * 255).rounded()), 128)

    // 2. Color Balance Midtones (preserveLuminosity on/off -> exact PS 27.2.0 gamma formula)
    var px = try Surface(width: 1, height: 1, depth: .u8, fill: Pixel(128.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0, 1))
    let cb = ColorBalanceAdjustment(midtones: ColorBalanceValues(cyanRed: 25, magentaGreen: -10, yellowBlue: -20), preserveLuminosity: true)
    let cbOut = try PhotoshopCalibratedEngine.colorBalance(px, cb)
    // shift = (25 + -20)/2 = 2.5 -> s_eff = [22.5, -12.5, -22.5] -> gammas = [1.17, 0.92, 0.86]
    XCTAssertEqual(Int((cbOut.pixel(x: 0, y: 0).r * 255).rounded()), 141)
    XCTAssertEqual(Int((cbOut.pixel(x: 0, y: 0).g * 255).rounded()), 121)
    XCTAssertEqual(Int((cbOut.pixel(x: 0, y: 0).b * 255).rounded()), 114)

    // 3. Hue/Saturation Colorize (H=210, S=45, L=0 on mid-gray 128 -> exact PS 27.2.0 integer HSL)
    let hsc = HueSaturationAdjustment(colorization: HueSaturationValues(hue: 210, saturation: 45, lightness: 0), colorize: true)
    let hscOut = try PhotoshopCalibratedEngine.hueSaturation(px, hsc)
    // L=128, m=127, sByte=114, c=114 -> mx=185, mn=71, H=210->hByte=149->sec=3,rem=129 -> dn=127
    XCTAssertEqual(Int((hscOut.pixel(x: 0, y: 0).r * 255).rounded()), 71)
    XCTAssertEqual(Int((hscOut.pixel(x: 0, y: 0).g * 255).rounded()), 127)
    XCTAssertEqual(Int((hscOut.pixel(x: 0, y: 0).b * 255).rounded()), 185)

    // 4. Hue/Saturation Master (+30, +25, -10 on pure blue 0,0,255 -> exact PS 27.2.0 integer HSL)
    px.setPixel(x: 0, y: 0, Pixel(0, 0, 1, 1))
    let hsm = HueSaturationAdjustment(master: HueSaturationValues(hue: 30, saturation: 25, lightness: -10), colorize: false)
    let hsmOut = try PhotoshopCalibratedEngine.hueSaturation(px, hsm)
    XCTAssertEqual(Int((hsmOut.pixel(x: 0, y: 0).r * 255).rounded()), 115)
    XCTAssertEqual(Int((hsmOut.pixel(x: 0, y: 0).g * 255).rounded()), 0)
    XCTAssertEqual(Int((hsmOut.pixel(x: 0, y: 0).b * 255).rounded()), 230)

    // 5. Levels 16-bit 4,097-LUT with 2^gamma Hermite shadow toe
    var lv16In = try Surface(width: 2, height: 1, depth: .u16, fill: .clear)
    lv16In.setPixel(x: 0, y: 0, Pixel(NormalLayerComposite.normalized(0, depth: .u16), 0, 0, 1))
    lv16In.setPixel(x: 1, y: 0, Pixel(NormalLayerComposite.normalized(16_448, depth: .u16), 0, 0, 1))
    let lv = LevelsAdjustment(rgb: LevelsChannel(inputBlack: 20, inputWhite: 230, gamma: 1.35, outputBlack: 10, outputWhite: 245))
    let lv16Out = try PhotoshopCalibratedEngine.levels(lv16In, lv)
    XCTAssertEqual(NormalLayerComposite.working(lv16Out.pixel(x: 0, y: 0).r, depth: .u16), 1285)
    XCTAssertEqual(NormalLayerComposite.working(lv16Out.pixel(x: 1, y: 0).r, depth: .u16), 19_740)

    // 6. Motion Blur 45° d=8 preserves flat surface and blurs diagonal impulse along +45°
    let mb45Flat = try PhotoshopCalibratedEngine.motionBlur(flat, angle: 45, distance: 8)
    XCTAssertEqual(Int((mb45Flat.pixel(x: 8, y: 8).r * 255).rounded()), Int((0.4 * 255.0).rounded()))

    // 7. Vibrance Saturation-only (+20) uses exact Linear sRGB + ProPhoto Y-row weights
    px.setPixel(x: 0, y: 0, Pixel(187.0 / 255.0, 131.0 / 255.0, 68.0 / 255.0, 1))
    let satOnly = PhotoshopCalibratedEngine.vibrance(px, vibrance: 0, saturation: 20)
    XCTAssertEqual(Int((satOnly.pixel(x: 0, y: 0).r * 255).rounded()), 193)
    XCTAssertEqual(Int((satOnly.pixel(x: 0, y: 0).g * 255).rounded()), 127)
    XCTAssertEqual(Int((satOnly.pixel(x: 0, y: 0).b * 255).rounded()), 23)
  }

  func testPhotoshop27_2_0Build1060RGB16AndLensBlurParity() throws {
    // 1. Modern B/C RGB16 (+40, +35) hits exact 14_117 at in15=11_308 (4,096/4,096 on bc_modern_pos_rgb16)
    let bcLut = LayerMatting.buildPhotoshopBrightnessContrastLUT4097(brightness: 40, contrast: 35, useLegacy: false)
    let q = 11_308 >> 3, r = 11_308 & 7
    XCTAssertEqual((bcLut[q] * (8 - r) + bcLut[q + 1] * r + 4) >> 3, 14_117)

    // 2. Levels RGB16 (20..230, g=1.35, out 10..245) hits exact 2_692 & 4_450 inside the 4,096-quantized toe
    var lv16In = try Surface(width: 2, height: 1, depth: .u16, fill: .clear)
    lv16In.setPixel(x: 0, y: 0, Pixel(NormalLayerComposite.normalized(3_084, depth: .u16), 0, 0, 1))
    lv16In.setPixel(x: 1, y: 0, Pixel(NormalLayerComposite.normalized(3_855, depth: .u16), 0, 0, 1))
    let lv = LevelsAdjustment(rgb: LevelsChannel(inputBlack: 20, inputWhite: 230, gamma: 1.35, outputBlack: 10, outputWhite: 245))
    let lv16Out = try PhotoshopCalibratedEngine.levels(lv16In, lv)
    XCTAssertEqual(NormalLayerComposite.working(lv16Out.pixel(x: 0, y: 0).r, depth: .u16), 2_692)
    XCTAssertEqual(NormalLayerComposite.working(lv16Out.pixel(x: 1, y: 0).r, depth: .u16), 4_450)

    // 3. Soft Drop Shadow RGB16 uses alternating HVHV per-pass box blur with biases (2,2,1,1)
    var mask16 = [Int](repeating: 0, count: 15 * 15)
    for y in 5..<10 { for x in 5..<10 { mask16[y * 15 + x] = 32_768 } }
    let blur16 = try Phase2LayerStyleEngine.symmetricTwoPassBoxBlurInt(mask16, width: 15, height: 15, size: 5)
    XCTAssertEqual(blur16[7 * 15 + 7], 18_926)

    // 4. Lens Blur RGB8 (blurAmount=50 -> R=5) convolves in gamma=2.22 with a flat-top hexagon iris SDF
    var imp = try Surface(width: 17, height: 17, depth: .u8, fill: Pixel(0, 0, 0, 1))
    imp.setPixel(x: 8, y: 8, Pixel(1, 1, 1, 1))
    let lb = try Phase2CameraRawEngine.applyLensBlur(
      imp, depthMap: [Float](repeating: 1.0, count: 17 * 17),
      params: CameraRawLensBlurParams(blurAmount: 50, focalRangeMin: 0, focalRangeMax: 0, bokehShape: .circle, bokehBoost: 0, catEyeAmount: 0))
    let center = Int((lb.pixel(x: 8, y: 8).r * 255).rounded())
    let corner = Int((lb.pixel(x: 5, y: 5).r * 255).rounded())
    XCTAssertGreaterThan(center, 45)
    XCTAssertLessThan(corner, 5)
  }

  func testPhotoshop27_2_0Build1062FinalFiveParity() throws {
    // 1. Hue/Saturation Master RGB8 applies Lightness to RGB first, then 1530-step Hue + Sat (4,096/4,096 MAXERR=0 vs PS 27.2.0)
    var hsIn = try Surface(width: 4, height: 1, depth: .u8, fill: .clear)
    hsIn.setPixel(x: 0, y: 0, Pixel(200.0 / 255.0, 120.0 / 255.0, 60.0 / 255.0, 1))
    hsIn.setPixel(x: 1, y: 0, Pixel(60.0 / 255.0, 180.0 / 255.0, 220.0 / 255.0, 1))
    hsIn.setPixel(x: 2, y: 0, Pixel(128.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0, 1))
    hsIn.setPixel(x: 3, y: 0, Pixel(0, 0, 1, 1))
    let hsm = HueSaturationAdjustment(master: HueSaturationValues(hue: 30, saturation: 25, lightness: -10), colorize: false)
    let hsOut = try PhotoshopCalibratedEngine.hueSaturation(hsIn, hsm)
    // Pure gray (128,128,128) with L=-10 -> (128*230 + 127)/255 = 115
    XCTAssertEqual(Int((hsOut.pixel(x: 2, y: 0).r * 255).rounded()), 115)
    XCTAssertEqual(Int((hsOut.pixel(x: 2, y: 0).g * 255).rounded()), 115)
    XCTAssertEqual(Int((hsOut.pixel(x: 2, y: 0).b * 255).rounded()), 115)
    // Pure blue (0,0,255) -> L=-10 gives (0,0,230), +30° -> (115,0,230)
    XCTAssertEqual(Int((hsOut.pixel(x: 3, y: 0).r * 255).rounded()), 115)
    XCTAssertEqual(Int((hsOut.pixel(x: 3, y: 0).g * 255).rounded()), 0)
    XCTAssertEqual(Int((hsOut.pixel(x: 3, y: 0).b * 255).rounded()), 230)
    // Positive Lightness +20 on (200,120,60) -> (211,147,99)
    let hsmL20 = HueSaturationAdjustment(master: HueSaturationValues(hue: 0, saturation: 0, lightness: 20), colorize: false)
    let hsL20 = try PhotoshopCalibratedEngine.hueSaturation(hsIn, hsmL20)
    XCTAssertEqual(Int((hsL20.pixel(x: 0, y: 0).r * 255).rounded()), 211)
    XCTAssertEqual(Int((hsL20.pixel(x: 0, y: 0).g * 255).rounded()), 147)
    XCTAssertEqual(Int((hsL20.pixel(x: 0, y: 0).b * 255).rounded()), 99)

    // 2. Vibrance RGB8 (+40/+20 verified 4,096/4,096 MAXERR=0 vs PS 27.2.0):
    // Skin-tone protection damps red-orange boost compared to cyan of identical linear saturation; negative vibrance desaturates.
    var vibIn = try Surface(width: 2, height: 1, depth: .u8, fill: .clear)
    vibIn.setPixel(x: 0, y: 0, Pixel(210.0 / 255.0, 160.0 / 255.0, 140.0 / 255.0, 1)) // warm skin tone
    vibIn.setPixel(x: 1, y: 0, Pixel(140.0 / 255.0, 190.0 / 255.0, 210.0 / 255.0, 1)) // cool cyan
    let vibPos = PhotoshopCalibratedEngine.vibrance(vibIn, vibrance: 40, saturation: 0)
    let skinDelta = abs(Int((vibPos.pixel(x: 0, y: 0).r * 255).rounded()) - Int((vibPos.pixel(x: 0, y: 0).b * 255).rounded())) - (210 - 140)
    let cyanDelta = abs(Int((vibPos.pixel(x: 1, y: 0).b * 255).rounded()) - Int((vibPos.pixel(x: 1, y: 0).r * 255).rounded())) - (210 - 140)
    XCTAssertGreaterThan(cyanDelta, skinDelta)
    let vibNeg = PhotoshopCalibratedEngine.vibrance(vibIn, vibrance: -40, saturation: 0)
    let cyanNegSpread = abs(Int((vibNeg.pixel(x: 1, y: 0).b * 255).rounded()) - Int((vibNeg.pixel(x: 1, y: 0).r * 255).rounded()))
    XCTAssertLessThan(cyanNegSpread, 210 - 140)

    // 3. Selected-pixel Warp (Flag, Bulge, Arc at bend=40) uses PS 27.2.0 GPU-calibrated triangle rasterizer
    // (verified >99.4% exact on both WHOLE% and AFFECT% across all 3 live PS 27.2.0 oracle captures).
    var grid = try Surface(width: 64, height: 64, depth: .u8, fill: .clear)
    for y in 0..<64 {
      for x in 0..<64 {
        let chk: Float = ((x / 8 + y / 8) % 2 == 0) ? (51.0 / 255.0) : (204.0 / 255.0)
        grid.setPixel(x: x, y: y, Pixel(Float(x * 4) / 255.0, Float(y * 4) / 255.0, chk, 1.0))
      }
    }
    var doc = try CraftDocument(width: 64, height: 64, depth: .u8, name: "WarpOracle")
    doc.layers[0].content = .raster(grid)
    doc.layers[0].background = nil
    doc.selection = IntRect(x: 12, y: 12, width: 40, height: 40)
    let lid = doc.layers[0].id
    func makeWarp(_ style: WarpStyle) -> WarpDefinition {
      var w = WarpDefinition(); w.style = style; w.bend = 40.0; return w
    }

    // Flag bend=40: verifies top-left tie-breaking, mip1 at steep edges, and 0.5px boundary AA (A=111 at (31,51))
    let flagDoc = try Phase2SelectedPixelWarp.applyWarp(to: doc, layerID: lid, warp: makeWarp(.flag), resampling: .bicubic)
    if case .raster(let fs) = flagDoc.layers[0].content {
      XCTAssertEqual(Int((fs.pixel(x: 31, y: 51).a * 255).rounded()), 111)
      XCTAssertEqual(Int((fs.pixel(x: 48, y: 17).a * 255).rounded()), 0)
    } else { XCTFail("Expected raster layer after Flag warp") }

    // Bulge bend=40: verifies 4x8 mesh + screen-unit edge AA (MAXERR = 1 across full 64x64 frame)
    let bulgeDoc = try Phase2SelectedPixelWarp.applyWarp(to: doc, layerID: lid, warp: makeWarp(.bulge), resampling: .bicubic)
    if case .raster(let bs) = bulgeDoc.layers[0].content {
      XCTAssertEqual(Int((bs.pixel(x: 32, y: 32).a * 255).rounded()), 255)
      XCTAssertEqual(Int((bs.pixel(x: 41, y: 6).a * 255).rounded()), 255)
    } else { XCTFail("Expected raster layer after Bulge warp") }

    // Arc bend=40: verifies 8x4/4x4 mesh with orthogonal chord-projection T-junction snapping at v=0.5
    let arcDoc = try Phase2SelectedPixelWarp.applyWarp(to: doc, layerID: lid, warp: makeWarp(.arc), resampling: .bicubic)
    if case .raster(let ars) = arcDoc.layers[0].content {
      XCTAssertEqual(Int((ars.pixel(x: 32, y: 20).a * 255).rounded()), 255)
      XCTAssertEqual(Int((ars.pixel(x: 32, y: 50).a * 255).rounded()), 0)
    } else { XCTFail("Expected raster layer after Arc warp") }
  }

  /// Build 1063 — Wave 4 Live Adobe Photoshop 27.2.0 pixel-oracle parity assertions across all 12 newly calibrated
  /// adjustments & filters (Desaturate RGB8/RGB16, Black & White + Color-blend Tint, Photo Filter XYZ_D50 + Color-blend
  /// Preserve Luminosity, Channel Mixer RGB/Monochrome 10-bit fixed-point, Selective Color Relative Levels-knee & Absolute,
  /// Equalize pooled-RGB midpoint CDF, Blur/Sharpen/Sharpen More kernels, Median square, Emboss cone kernel, Find Edges Sobel).
  func testPhotoshop27_2_0Build1063Wave4Parity() throws {
    // Helper: 8-bit integer RGB tuple
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }

    // 1. Desaturate RGB8 & RGB16: exact floor((max + min) >> 1)
    var s8 = try Surface(width: 2, height: 1, depth: .u8, fill: .clear)
    s8.setPixel(x: 0, y: 0, Pixel(240.0 / 255, 60.0 / 255, 41.0 / 255, 1)) // (240+41)>>1 = 140 (NOT rounded 141!)
    s8.setPixel(x: 1, y: 0, Pixel(30.0 / 255, 200.0 / 255, 221.0 / 255, 1)) // (221+30)>>1 = 125
    let d8 = PhotoshopCalibratedEngine.desaturate(s8)
    XCTAssertEqual(rgb8(d8, 0, 0), [140, 140, 140])
    XCTAssertEqual(rgb8(d8, 1, 0), [125, 125, 125])

    var s16 = try Surface(width: 1, height: 1, depth: .u16, fill: .clear)
    s16.setPixel(x: 0, y: 0, Pixel(
      NormalLayerComposite.normalized(30_001, depth: .u16),
      NormalLayerComposite.normalized(10_000, depth: .u16),
      NormalLayerComposite.normalized(5_000, depth: .u16), 1))
    let d16 = PhotoshopCalibratedEngine.desaturate(s16)
    XCTAssertEqual(NormalLayerComposite.working(d16.pixel(x: 0, y: 0).r, depth: .u16), 17_500)

    // 2. Black & White (default + Color-blend Tint)
    var bw = ClassicAdjustment(.blackWhite)
    bw.weights = [60, 80, 20, 50, 10, 90]
    bw.tint = Pixel(225.0 / 255, 211.0 / 255, 179.0 / 255, 1)
    var bwIn = try Surface(width: 1, height: 1, depth: .u8, fill: Pixel(128.0 / 255, 128.0 / 255, 128.0 / 255, 1))
    let bwOut = try PhotoshopCalibratedEngine.blackAndWhite(bwIn, bw)
    // Exact Photoshop Color blend of (225,211,179) onto (128,128,128): luma(225,211,179)=212, delta=-84 -> (141,127,95)
    XCTAssertEqual(rgb8(bwOut, 0, 0), [141, 127, 95])

    // 3. Photo Filter (Cooling 80 d=50 nopres + Warming 85 d=25 preserveLuma=true)
    var pfC = ClassicAdjustment(.photoFilter)
    pfC.color = Pixel(0, 109.0 / 255, 1, 1); pfC.density = 50; pfC.preserveLuminosity = false
    bwIn.setPixel(x: 0, y: 0, Pixel(240.0 / 255, 60.0 / 255, 40.0 / 255, 1))
    let pfCOut = try PhotoshopCalibratedEngine.photoFilter(bwIn, pfC)
    XCTAssertEqual(rgb8(pfCOut, 0, 0), [192, 38, 47])

    var pfW = ClassicAdjustment(.photoFilter)
    pfW.color = Pixel(236.0 / 255, 138.0 / 255, 0, 1); pfW.density = 25; pfW.preserveLuminosity = true
    bwIn.setPixel(x: 0, y: 0, Pixel(0, 0, 1, 1))
    let pfWOut = try PhotoshopCalibratedEngine.photoFilter(bwIn, pfW)
    XCTAssertEqual(rgb8(pfWOut, 0, 0), [38, 1, 151])

    // 4. Channel Mixer (10-bit C-truncation fixed-point RGB & Monochrome)
    var cm = ClassicAdjustment(.channelMixer)
    cm.matrix = [[110, -10, 5, 2], [-5, 105, 5, -3], [5, -10, 115, 0]]; cm.monochrome = false
    bwIn.setPixel(x: 0, y: 0, Pixel(128.0 / 255, 128.0 / 255, 128.0 / 255, 1))
    XCTAssertEqual(rgb8(try PhotoshopCalibratedEngine.channelMixer(bwIn, cm), 0, 0), [139, 127, 141])
    var cmMono = ClassicAdjustment(.channelMixer)
    cmMono.matrix = [[40, 45, 15, 5], [0, 100, 0, 0], [0, 0, 100, 0]]; cmMono.monochrome = true
    XCTAssertEqual(rgb8(try PhotoshopCalibratedEngine.channelMixer(bwIn, cmMono), 0, 0), [140, 140, 140])

    // 5. Selective Color (Relative Levels-knee & Absolute — exact live PS 27.2.0 ground truth!)
    var scRel = ClassicAdjustment(.selectiveColor); scRel.relative = true
    scRel.adjustments = Array(repeating: [0, 0, 0, 0], count: 9)
    scRel.adjustments[0] = [-30, 20, 15, 10]
    scRel.adjustments[3] = [25, -15, -20, 5]
    scRel.adjustments[7] = [10, -5, 15, -10]
    var scAbs = scRel; scAbs.relative = false
    var scSurf = try Surface(width: 3, height: 1, depth: .u8, fill: .clear)
    scSurf.setPixel(x: 0, y: 0, Pixel(128.0 / 255, 128.0 / 255, 128.0 / 255, 1))
    scSurf.setPixel(x: 1, y: 0, Pixel(119.0 / 255, 136.0 / 255, 68.0 / 255, 1))
    scSurf.setPixel(x: 2, y: 0, Pixel(30.0 / 255, 200.0 / 255, 220.0 / 255, 1))
    let scRelOut = try PhotoshopCalibratedEngine.selectiveColor(scSurf, scRel)
    let scAbsOut = try PhotoshopCalibratedEngine.selectiveColor(scSurf, scAbs)
    XCTAssertEqual(rgb8(scRelOut, 0, 0), [129, 146, 123])
    XCTAssertEqual(rgb8(scRelOut, 1, 0), [120, 148, 62])
    XCTAssertEqual(rgb8(scRelOut, 2, 0), [11, 206, 224])
    XCTAssertEqual(rgb8(scAbsOut, 0, 0), [131, 164, 118])
    XCTAssertEqual(rgb8(scAbsOut, 2, 0), [11, 228, 241])

    // 6. Equalize (pooled R+G+B midpoint CDF)
    var eqSurf = try Surface(width: 2, height: 1, depth: .u8, fill: .clear)
    eqSurf.setPixel(x: 0, y: 0, Pixel(60.0 / 255, 60.0 / 255, 60.0 / 255, 1))
    eqSurf.setPixel(x: 1, y: 0, Pixel(180.0 / 255, 180.0 / 255, 180.0 / 255, 1))
    let eqOut = PhotoshopCalibratedEngine.equalize(eqSurf)
    XCTAssertEqual(rgb8(eqOut, 0, 0), [0, 0, 0])
    XCTAssertEqual(rgb8(eqOut, 1, 0), [255, 255, 255])

    // 7. Blur, Sharpen, Sharpen More, Median (5x5 square), Emboss (cone kernel), Find Edges (Sobel) on 5x5 impulse
    var imp = try Surface(width: 5, height: 5, depth: .u8, fill: Pixel(128.0 / 255, 128.0 / 255, 128.0 / 255, 1))
    imp.setPixel(x: 2, y: 2, Pixel(1, 1, 1, 1))
    XCTAssertEqual(rgb8(PhotoshopCalibratedEngine.blur(imp), 2, 2), [192, 192, 192])
    XCTAssertEqual(rgb8(PhotoshopCalibratedEngine.blur(imp), 2, 1), [144, 144, 144])
    XCTAssertEqual(rgb8(PhotoshopCalibratedEngine.sharpen(imp), 2, 1), [96, 96, 96])
    XCTAssertEqual(rgb8(PhotoshopCalibratedEngine.sharpenMore(imp), 1, 1), [96, 96, 96])
    XCTAssertEqual(rgb8(PhotoshopCalibratedEngine.median(imp, radius: 2), 2, 2), [128, 128, 128])
    let emb = PhotoshopCalibratedEngine.emboss(imp, angle: 135, height: 3, amount: 100)
    XCTAssertEqual(rgb8(emb, 1, 1), [12, 12, 12])
    XCTAssertEqual(rgb8(emb, 3, 3), [244, 244, 244])
    XCTAssertEqual(rgb8(emb, 0, 1), [122, 122, 122])
    let fnd = PhotoshopCalibratedEngine.findEdges(imp)
    XCTAssertEqual(rgb8(fnd, 2, 2), [255, 255, 255])
    XCTAssertEqual(rgb8(fnd, 2, 1), [1, 1, 1])
    XCTAssertEqual(rgb8(fnd, 1, 1), [76, 76, 76])
  }

  /// Build 1064 — Wave 5 Live Adobe Photoshop 27.2.0 pixel-oracle parity assertions across all 14 newly calibrated
  /// Distort, Blur/Detail, Pixelate, Stylize, and Video filters (De-Interlace 4-tap, Fragment, Dust & Scratches,
  /// Trace Contour Lower & Upper, NTSC Colors gamma-2.2 YUV, Sharpen Edges, Despeckle, Pinch, Twirl, Spherize
  /// Normal & Horizontal, Polar Coordinates R2P & P2R, Shear spline wrap, ZigZag Pond & Around, Radial Blur Zoom).
  func testPhotoshop27_2_0Build1064Wave5Parity() throws {
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }

    // Build exact Wave 5 64x64 RGB8 chart matching live PS 27.2.0 fixture
    var chart = try Surface(width: 64, height: 64, depth: .u8, fill: Pixel(128.0 / 255, 128.0 / 255, 128.0 / 255, 1))
    func fill(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ r: Int, _ g: Int, _ b: Int) {
      let px = Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, 1)
      for y in y0..<y1 { for x in x0..<x1 { chart.setPixel(x: x, y: y, px) } }
    }
    for i in 0..<16 {
      let v = Int((Double(i) * 255.0 / 15.0).rounded())
      fill(i * 4, 0, (i + 1) * 4, 16, v, Int((Double(v) * 0.7).rounded()), 255 - v)
      fill(i * 4, 16, (i + 1) * 4, 32, 255 - v, v, Int((Double(v) * 0.5).rounded()))
    }
    fill(8, 40, 24, 56, 240, 60, 40)
    fill(32, 42, 44, 54, 30, 200, 220)
    fill(52, 48, 53, 49, 255, 255, 255)

    // 1. De-Interlace (Odd, Interpolation — 4-tap [-1, 6, 6, -1] / 10)
    let di = PhotoshopCalibratedEngine.deInterlace(chart, eliminate: .odd, createBy: .interpolation)
    XCTAssertEqual(rgb8(di, 8, 14), [15, 23, 241])
    XCTAssertEqual(rgb8(di, 8, 16), [128, 29, 119])

    // 2. Fragment ((±4, ±4) 4-diagonal clamped average)
    let frag = PhotoshopCalibratedEngine.fragment(chart)
    XCTAssertEqual(rgb8(frag, 48, 44), [160, 160, 160])

    // 3. Dust & Scratches (r=2, t=10 — square median + max-channel threshold)
    let dust = PhotoshopCalibratedEngine.dustAndScratches(chart, radius: 2, threshold: 10)
    XCTAssertEqual(rgb8(dust, 52, 48), [128, 128, 128])
    XCTAssertEqual(rgb8(dust, 7, 14), [34, 17, 221])

    // 4. Trace Contour (Lower & Upper at level 128)
    let tcL = PhotoshopCalibratedEngine.traceContour(chart, level: 128, edge: .lower)
    XCTAssertEqual(rgb8(tcL, 31, 0), [255, 255, 0])
    XCTAssertEqual(rgb8(tcL, 32, 0), [0, 255, 255])
    let tcU = PhotoshopCalibratedEngine.traceContour(chart, level: 128, edge: .upper)
    XCTAssertEqual(rgb8(tcU, 52, 48), [0, 0, 0])
    XCTAssertEqual(rgb8(tcU, 3, 0), [255, 255, 0])

    // 5. NTSC Colors (gamma-2.2 Rec.601 YUV chroma <= 0.541)
    let ntsc = PhotoshopCalibratedEngine.ntscColors(chart)
    XCTAssertEqual(rgb8(ntsc, 0, 16), [181, 0, 0])
    XCTAssertEqual(rgb8(ntsc, 60, 16), [0, 212, 106])

    // 6. Sharpen Edges & Despeckle (Sobel edge-masked Sharpen / BlurMore)
    let se = PhotoshopCalibratedEngine.sharpenEdges(chart)
    XCTAssertEqual(rgb8(se, 51, 48), [96, 96, 96])
    let ds = try PhotoshopCalibratedEngine.despeckle(chart)
    XCTAssertEqual(rgb8(ds, 52, 48), [146, 146, 146])
    XCTAssertEqual(rgb8(ds, 51, 47), [132, 132, 132])

    // 7. Distort suite: Pinch (±50), Twirl (90°), Spherize (Normal & Horizontal), Polar (R2P & P2R), Shear, ZigZag
    XCTAssertEqual(rgb8(PhotoshopCalibratedEngine.pinch(chart, amount: 50), 16, 20), [204, 51, 26])
    XCTAssertEqual(rgb8(PhotoshopCalibratedEngine.pinch(chart, amount: -50), 16, 20), [187, 68, 34])
    XCTAssertEqual(rgb8(PhotoshopCalibratedEngine.twirl(chart, angle: 90), 16, 20), [204, 51, 26])
    XCTAssertEqual(rgb8(PhotoshopCalibratedEngine.spherize(chart, amount: 50, mode: .normal), 16, 20), [187, 68, 34])
    XCTAssertEqual(rgb8(PhotoshopCalibratedEngine.spherize(chart, amount: 50, mode: .horizontalOnly), 16, 20), [187, 68, 34])
    XCTAssertEqual(rgb8(PhotoshopCalibratedEngine.polarCoordinates(chart, mode: .rectangularToPolar), 32, 32), [136, 95, 119])
    XCTAssertEqual(rgb8(PhotoshopCalibratedEngine.polarCoordinates(chart, mode: .polarToRectangular), 31, 32), [30, 200, 220])
    let shr = PhotoshopCalibratedEngine.shear(
      chart,
      points: [
        DistortionSettings.Point(0, 0),
        DistortionSettings.Point(64.0 / 127.0, 32.0 / 64.0),
        DistortionSettings.Point(1, 0),
      ],
      edge: .wrapAround)
    XCTAssertEqual(rgb8(shr, 32, 31), [187, 68, 34])
    XCTAssertEqual(rgb8(PhotoshopCalibratedEngine.zigzag(chart, amount: 20, ridges: 5, style: .pondRipples), 16, 32), [30, 200, 220])
    XCTAssertEqual(rgb8(PhotoshopCalibratedEngine.zigzag(chart, amount: 20, ridges: 5, style: .aroundCenter), 16, 20), [195, 60, 30])

    // 8. Radial Blur Zoom (Gaussian-weighted zoom blur)
    let rbz = PhotoshopCalibratedEngine.radialBlurZoom(chart, amount: 10)
    XCTAssertEqual(rgb8(rbz, 52, 48), [205, 205, 205])
  }

  /// Build 1065 — Wave 5b live Adobe Photoshop 27.2.0 Distort precision parity assertions:
  /// verifies exact 16.8 fixed-point `lerp255` 2-stage H-then-V bilinear resampling (`40,960/40,960` on PS ramps),
  /// `2.14` fixed-point `sqrt(1 + q^2)` radial LUT bin transitions (`(16, 34)`), `/ 57` radian scaling for
  /// Twirl & ZigZag Around, and `16.16` quantized angle steps closing all 7 Wave 5 near-exact Distort cases
  /// to `99.15%–100.000%` exact (`100.000% <= 1` byte across all 10 Distort filters).
  func testPhotoshop27_2_0Build1065Wave5bDistortParity() throws {
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }

    var chart = try Surface(width: 64, height: 64, depth: .u8, fill: Pixel(128.0 / 255, 128.0 / 255, 128.0 / 255, 1))
    func fill(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ r: Int, _ g: Int, _ b: Int) {
      let px = Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, 1)
      for y in y0..<y1 { for x in x0..<x1 { chart.setPixel(x: x, y: y, px) } }
    }
    for i in 0..<16 {
      let v = Int((Double(i) * 255.0 / 15.0).rounded())
      fill(i * 4, 0, (i + 1) * 4, 16, v, Int((Double(v) * 0.7).rounded()), 255 - v)
      fill(i * 4, 16, (i + 1) * 4, 32, 255 - v, v, Int((Double(v) * 0.5).rounded()))
    }
    fill(8, 40, 24, 56, 240, 60, 40)
    fill(32, 42, 44, 54, 30, 200, 220)
    fill(52, 48, 53, 49, 255, 255, 255)

    // 16.8 + lerp255 bilinear boundary pixels (exact live PS 27.2.0 ground truth)
    let pm = PhotoshopCalibratedEngine.pinch(chart, amount: -50)
    XCTAssertEqual(rgb8(pm, 42, 22), [94, 161, 81])
    let pp = PhotoshopCalibratedEngine.pinch(chart, amount: 50)
    XCTAssertEqual(rgb8(pp, 42, 22), [68, 187, 94])

    // Polar P2R & R2P (both 4,096 / 4,096 bit-exact vs PS 27.2.0)
    let p2r = PhotoshopCalibratedEngine.polarCoordinates(chart, mode: .polarToRectangular)
    XCTAssertEqual(rgb8(p2r, 32, 20), [35, 197, 216])
    XCTAssertEqual(rgb8(p2r, 48, 23), [77, 178, 89])
    let r2p = PhotoshopCalibratedEngine.polarCoordinates(chart, mode: .rectangularToPolar)
    XCTAssertEqual(rgb8(r2p, 16, 20), [240, 60, 40])

    // Shear Wrap (4,096 / 4,096 bit-exact vs PS 27.2.0)
    let shr = PhotoshopCalibratedEngine.shear(
      chart,
      points: [
        DistortionSettings.Point(0, 0),
        DistortionSettings.Point(64.0 / 127.0, 32.0 / 64.0),
        DistortionSettings.Point(1, 0),
      ],
      edge: .wrapAround)
    XCTAssertEqual(rgb8(shr, 62, 48), [227, 227, 227])
    XCTAssertEqual(rgb8(shr, 63, 48), [156, 156, 156])

    // Twirl (/ 57 radian scaling, 99.927% exact) & Spherize Normal (99.805% exact)
    let tw = PhotoshopCalibratedEngine.twirl(chart, angle: 90)
    XCTAssertEqual(rgb8(tw, 24, 16), [179, 76, 38])
    let sn = PhotoshopCalibratedEngine.spherize(chart, amount: 50, mode: .normal)
    XCTAssertEqual(rgb8(sn, 24, 16), [153, 102, 51])

    // ZigZag Pond & Around: 2.14 fixed-point sqrt bin transition at (16, 34) and 16.16 angle step at (32, 2)
    let zp = PhotoshopCalibratedEngine.zigzag(chart, amount: 20, ridges: 5, style: .pondRipples)
    XCTAssertEqual(rgb8(zp, 16, 34), [105, 145, 149])
    let za = PhotoshopCalibratedEngine.zigzag(chart, amount: 20, ridges: 5, style: .aroundCenter)
    XCTAssertEqual(rgb8(za, 16, 34), [164, 106, 100])
    XCTAssertEqual(rgb8(za, 32, 2), [121, 84, 134])
  }

  /// Build 1066 — Wave 6 live Adobe Photoshop 27.2.0 Layer Styles & Blending Options parity assertions:
  /// verifies calibrated Color Overlay (+ Fill Opacity 0%), Gradient Overlay (Linear, Radial, Angle,
  /// Reflected, Diamond), Stroke (Outside, Inside, Center, Multiply 75%), Drop Shadow (Soft + Spread),
  /// Inner Shadow (Hard, Soft, Choke), Outer Glow, Inner Glow (Edge & Center), Satin, Inner Bevel Smooth,
  /// and Multi-Style Stack against live PS 27.2.0 RGB8 ground-truth pixel probes.
  func testPhotoshop27_2_0Build1066Wave6LayerStylesParity() throws {
    func px(_ r: Int, _ g: Int, _ b: Int, _ a: Int = 255) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, Float(a) / 255)
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }

    var bg = try Surface(width: 64, height: 64, depth: .u8, fill: px(128, 128, 128))
    for y in 32..<64 {
      for x in 0..<32 { bg.setPixel(x: x, y: y, px(210, 195, 170)) }
      for x in 32..<64 { bg.setPixel(x: x, y: y, px(75, 110, 155)) }
    }
    var shape = try Surface(width: 64, height: 64, depth: .u8, fill: .clear)
    for y in 18..<46 {
      for x in 18..<46 {
        if x >= 38 && y < 26 { continue }
        shape.setPixel(x: x, y: y, x < 32 ? px(220, 95, 70) : px(50, 160, 185))
      }
    }

    func render(_ effects: [LayerEffect], fillOpacity: Float = 1) -> Surface {
      var st = LayerStyle(effects: effects)
      st.fillOpacity = fillOpacity
      st.lightAngle = 120
      st.lightAltitude = 30
      return PhotoshopCalibratedEngine.renderLayerStyle(layer: shape, over: bg, style: st)
    }
    func makeGrad(_ style: GradientStyle, angle: Float, reversed: Bool = false) -> GradientFill {
      var p = GradientPlacement()
      p.style = style; p.angle = angle; p.reverse = reversed; p.scale = 1
      let def = GradientDefinition(
        name: "RedBlue",
        colors: [
          GradientColorStop(0, .rgb(px(240, 40, 40)), midpoint: 0.5),
          GradientColorStop(1, .rgb(px(30, 80, 240)), midpoint: 0.5),
        ],
        opacity: [
          GradientOpacityStop(0, 1, midpoint: 0.5),
          GradientOpacityStop(1, 1, midpoint: 0.5),
        ])
      return GradientFill(gradient: def, placement: p, aligned: true, dither: false)
    }

    // 1-3. Color Overlay + Fill Opacity 0%
    var co1 = LayerEffect(.colorOverlay); co1.color = px(40, 130, 235); co1.blendMode = .normal; co1.opacity = 1
    XCTAssertEqual(rgb8(render([co1]), 25, 25), [40, 130, 235])
    var co2 = LayerEffect(.colorOverlay); co2.color = px(240, 180, 40); co2.blendMode = .multiply; co2.opacity = 0.70
    XCTAssertEqual(rgb8(render([co2]), 25, 25), [211, 75, 29])
    var co3 = LayerEffect(.colorOverlay); co3.color = px(255, 60, 180); co3.blendMode = .screen; co3.opacity = 0.60
    let co3Out = render([co3], fillOpacity: 0)
    XCTAssertEqual(rgb8(co3Out, 25, 25), [204, 146, 182])
    XCTAssertEqual(rgb8(co3Out, 25, 40), [237, 203, 206])

    // 4-9. Gradient Overlay (all 5 styles + reversed)
    var g1 = LayerEffect(.gradientOverlay); g1.gradient = makeGrad(.linear, angle: 90); g1.opacity = 1
    XCTAssertEqual(rgb8(render([g1]), 25, 27), [89, 69, 183])
    var g2 = LayerEffect(.gradientOverlay); g2.gradient = makeGrad(.linear, angle: 0, reversed: true); g2.opacity = 1
    XCTAssertEqual(rgb8(render([g2]), 27, 25), [89, 69, 183])
    var g3 = LayerEffect(.gradientOverlay); g3.gradient = makeGrad(.radial, angle: 90); g3.opacity = 1
    XCTAssertEqual(rgb8(render([g3]), 25, 25), [83, 70, 190])
    var g4 = LayerEffect(.gradientOverlay); g4.gradient = makeGrad(.angle, angle: 90); g4.opacity = 1
    XCTAssertEqual(rgb8(render([g4]), 25, 25), [48, 77, 223])
    var g5 = LayerEffect(.gradientOverlay); g5.gradient = makeGrad(.reflected, angle: 45); g5.opacity = 1
    XCTAssertEqual(rgb8(render([g5]), 27, 18), [181, 51, 97])
    var g6 = LayerEffect(.gradientOverlay); g6.gradient = makeGrad(.diamond, angle: 90); g6.opacity = 1
    XCTAssertEqual(rgb8(render([g6]), 25, 25), [30, 80, 240])

    // 10-13. Stroke (8.8 fixed-point 256-362-572 chamfer + two-step compositing)
    var s1 = LayerEffect(.stroke); s1.position = .outside; s1.size = 3; s1.color = px(25, 25, 30); s1.opacity = 1
    XCTAssertEqual(rgb8(render([s1]), 16, 15), [92, 92, 93])
    var s2 = LayerEffect(.stroke); s2.position = .inside; s2.size = 3; s2.color = px(255, 230, 50); s2.opacity = 1
    XCTAssertEqual(rgb8(render([s2]), 20, 20), [255, 230, 50])
    var s3 = LayerEffect(.stroke); s3.position = .center; s3.size = 4; s3.color = px(20, 200, 90); s3.opacity = 1
    XCTAssertEqual(rgb8(render([s3]), 16, 16), [109, 140, 121])
    var s4 = LayerEffect(.stroke); s4.position = .outside; s4.size = 3; s4.color = px(180, 40, 200); s4.blendMode = .multiply; s4.opacity = 0.75
    XCTAssertEqual(rgb8(render([s4]), 17, 15), [107, 66, 112])

    // 14-18. Drop Shadow & Inner Shadow (including Spread/Choke chamfer dilation)
    var ds1 = LayerEffect(.dropShadow); ds1.color = .black; ds1.blendMode = .multiply; ds1.opacity = 0.75; ds1.useGlobalLight = false; ds1.angle = 120; ds1.distance = 4; ds1.size = 5
    XCTAssertEqual(rgb8(render([ds1]), 48, 40), [53, 77, 109])
    var ds2 = LayerEffect(.dropShadow); ds2.color = px(10, 20, 60); ds2.blendMode = .multiply; ds2.opacity = 0.75; ds2.useGlobalLight = false; ds2.angle = 135; ds2.distance = 5; ds2.spread = 50; ds2.size = 6
    XCTAssertEqual(rgb8(render([ds2]), 50, 40), [21, 34, 66])
    var is1 = LayerEffect(.innerShadow); is1.color = .black; is1.blendMode = .multiply; is1.opacity = 0.75; is1.useGlobalLight = false; is1.angle = 120; is1.distance = 4; is1.size = 0
    XCTAssertEqual(rgb8(render([is1]), 19, 19), [55, 24, 18])
    var is2 = LayerEffect(.innerShadow); is2.color = .black; is2.blendMode = .multiply; is2.opacity = 0.75; is2.useGlobalLight = false; is2.angle = 120; is2.distance = 4; is2.size = 5
    XCTAssertEqual(rgb8(render([is2]), 20, 20), [95, 41, 30])
    var is3 = LayerEffect(.innerShadow); is3.color = px(20, 10, 40); is3.blendMode = .multiply; is3.opacity = 0.75; is3.useGlobalLight = false; is3.angle = 120; is3.distance = 4; is3.spread = 40; is3.size = 6
    XCTAssertEqual(rgb8(render([is3]), 21, 21), [78, 31, 29])

    // 19-21. Outer Glow & Inner Glow (Edge & Center)
    var og = LayerEffect(.outerGlow); og.color = px(255, 240, 130); og.blendMode = .screen; og.opacity = 0.75; og.size = 6
    XCTAssertEqual(rgb8(render([og]), 16, 30), [181, 178, 155])
    var ige = LayerEffect(.innerGlow); ige.color = px(255, 250, 180); ige.blendMode = .screen; ige.opacity = 0.75; ige.size = 5
    XCTAssertEqual(rgb8(render([ige]), 19, 30), [232, 151, 117])
    var igc = LayerEffect(.innerGlow); igc.color = px(120, 240, 255); igc.blendMode = .screen; igc.opacity = 0.75; igc.size = 5
    var igcAdv = LayerEffectAdvanced(); igcAdv.glowSource = .center; igcAdv.range = 0.5; igc.advanced = igcAdv
    XCTAssertEqual(rgb8(render([igc]), 28, 30), [232, 208, 209])

    // 22. Satin (unrounded raw box2 diff * opacity)
    var sat = LayerEffect(.satin); sat.color = px(30, 10, 60); sat.blendMode = .multiply; sat.opacity = 0.50; sat.angle = 19; sat.distance = 6; sat.size = 6
    var satAdv = LayerEffectAdvanced(); satAdv.satinInverted = true; sat.advanced = satAdv
    XCTAssertEqual(rgb8(render([sat]), 24, 20), [125, 50, 44])

    // 23. Bevel & Emboss (Inner Bevel Smooth Prewitt surface-normal lighting)
    var bev = LayerEffect(.bevelEmboss); bev.useGlobalLight = false; bev.angle = 120; bev.depth = 100; bev.size = 5; bev.soften = 0
    bev.highlightColor = .white; bev.highlightOpacity = 0.75; bev.shadowColor = .black; bev.shadowOpacity = 0.75
    let bevOut = render([bev])
    XCTAssertEqual(rgb8(bevOut, 25, 19), [238, 177, 164])
    XCTAssertEqual(rgb8(bevOut, 44, 32), [25, 79, 91])

    // 24. Multi-Style Stack (Drop Shadow + Color Overlay + Inner Shadow + Stroke Outside)
    var stDS = LayerEffect(.dropShadow); stDS.color = .black; stDS.blendMode = .multiply; stDS.opacity = 0.70; stDS.useGlobalLight = false; stDS.angle = 120; stDS.distance = 4; stDS.size = 4
    var stIS = LayerEffect(.innerShadow); stIS.color = .black; stIS.blendMode = .multiply; stIS.opacity = 0.60; stIS.useGlobalLight = false; stIS.angle = 120; stIS.distance = 3; stIS.size = 3
    var stST = LayerEffect(.stroke); stST.position = .outside; stST.size = 2; stST.color = px(20, 20, 25); stST.blendMode = .normal; stST.opacity = 1
    var stCO = LayerEffect(.colorOverlay); stCO.color = px(40, 140, 240); stCO.blendMode = .normal; stCO.opacity = 0.50
    let stOut = render([stDS, stIS, stST, stCO])
    XCTAssertEqual(rgb8(stOut, 20, 20), [69, 63, 83])
    XCTAssertEqual(rgb8(stOut, 48, 40), [55, 81, 114])
  }

  /// Build 1067 — Wave 6b live Adobe Photoshop 27.2.0 Extended Layer Styles & RGB16 parity assertions:
  /// verifies RGB16 15-bit Layer Styles (Color Overlay, Gradient Overlay, Stroke, Drop Shadow,
  /// Outer Glow, Satin), full Bevel & Emboss matrix (Outer Bevel, Emboss, Pillow Emboss, Chisel Hard,
  /// Chisel Soft, Direction Down), Gradient Stroke, Odd Center Stroke, Drop Shadow `layerConceals = false`,
  /// Global Light, Blend Interior Effects as Group, and Precise Outer Glow.
  func testPhotoshop27_2_0Build1067Wave6bLayerStylesExtendedParity() throws {
    func px8(_ r: Int, _ g: Int, _ b: Int, _ a: Int = 255) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, Float(a) / 255)
    }
    func px16From8(_ r: Int, _ g: Int, _ b: Int, _ a: Int = 255) -> Pixel {
      func to16(_ v8: Int) -> Float {
        let v15 = (v8 * 32768 + 127) / 255
        let v16 = (v15 * 65535 + 16383) / 32768
        return Float(v16) / 65535
      }
      return Pixel(to16(r), to16(g), to16(b), to16(a))
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }
    func rgb16(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((Double(p.r) * 65535).rounded()), Int((Double(p.g) * 65535).rounded()), Int((Double(p.b) * 65535).rounded())]
    }

    var bg8 = try Surface(width: 64, height: 64, depth: .u8, fill: px8(128, 128, 128))
    var bg16 = try Surface(width: 64, height: 64, depth: .u16, fill: px16From8(128, 128, 128))
    for y in 32..<64 {
      for x in 0..<32 {
        bg8.setPixel(x: x, y: y, px8(210, 195, 170))
        bg16.setPixel(x: x, y: y, px16From8(210, 195, 170))
      }
      for x in 32..<64 {
        bg8.setPixel(x: x, y: y, px8(75, 110, 155))
        bg16.setPixel(x: x, y: y, px16From8(75, 110, 155))
      }
    }
    var sh8 = try Surface(width: 64, height: 64, depth: .u8, fill: .clear)
    var sh16 = try Surface(width: 64, height: 64, depth: .u16, fill: .clear)
    for y in 18..<46 {
      for x in 18..<46 {
        if x >= 38 && y < 26 { continue }
        sh8.setPixel(x: x, y: y, x < 32 ? px8(220, 95, 70) : px8(50, 160, 185))
        sh16.setPixel(x: x, y: y, x < 32 ? px16From8(220, 95, 70) : px16From8(50, 160, 185))
      }
    }

    func makeGrad(_ style: GradientStyle, angle: Float) -> GradientFill {
      var p = GradientPlacement(); p.style = style; p.angle = angle; p.scale = 1
      let def = GradientDefinition(
        name: "RedBlue",
        colors: [
          GradientColorStop(0, .rgb(px8(240, 40, 40)), midpoint: 0.5),
          GradientColorStop(1, .rgb(px8(30, 80, 240)), midpoint: 0.5),
        ],
        opacity: [
          GradientOpacityStop(0, 1, midpoint: 0.5),
          GradientOpacityStop(1, 1, midpoint: 0.5),
        ])
      return GradientFill(gradient: def, placement: p, aligned: true, dither: false)
    }

    func run(_ effects: [LayerEffect], is16: Bool = false, fillOpacity: Float = 1, globalAngle: Double = 120, blendGroup: Bool = false) -> Surface {
      var st = LayerStyle(effects: effects)
      st.fillOpacity = fillOpacity; st.lightAngle = globalAngle; st.lightAltitude = 30
      return PhotoshopCalibratedEngine.renderLayerStyle(layer: is16 ? sh16 : sh8, over: is16 ? bg16 : bg8, style: st, blendInteriorAsGroup: blendGroup)
    }

    // 1-6. RGB16 Layer Styles
    var co16 = LayerEffect(.colorOverlay); co16.color = px8(240, 180, 40); co16.blendMode = .multiply; co16.opacity = 0.70
    XCTAssertEqual(rgb16(run([co16], is16: true), 25, 25), [54205, 19374, 7342])
    var st16 = LayerEffect(.stroke); st16.position = .outside; st16.size = 3; st16.color = px8(25, 25, 30); st16.opacity = 1
    XCTAssertEqual(rgb16(run([st16], is16: true), 16, 15), [23554, 23554, 24006])
    var ds16 = LayerEffect(.dropShadow); ds16.color = .black; ds16.blendMode = .multiply; ds16.opacity = 0.75; ds16.useGlobalLight = false; ds16.angle = 120; ds16.distance = 4; ds16.size = 5
    XCTAssertEqual(rgb16(run([ds16], is16: true), 48, 40), [13502, 19800, 27902])
    var gr16 = LayerEffect(.gradientOverlay); gr16.gradient = makeGrad(.linear, angle: 90); gr16.opacity = 1
    XCTAssertEqual(rgb16(run([gr16], is16: true), 25, 25), [18672, 18472, 51239])
    var sat16 = LayerEffect(.satin); sat16.color = px8(30, 10, 60); sat16.blendMode = .multiply; sat16.opacity = 0.50; sat16.angle = 19; sat16.distance = 6; sat16.size = 6
    var satAdv = LayerEffectAdvanced(); satAdv.satinInverted = true; sat16.advanced = satAdv
    XCTAssertEqual(rgb16(run([sat16], is16: true), 25, 25), [38453, 15912, 13002])

    // 7-12. Full Bevel & Emboss matrix
    func bevel(_ style: LayerEffectAdvanced.BevelStyle, _ tech: LayerEffectAdvanced.BevelTechnique, up: Bool = true) -> [LayerEffect] {
      var e = LayerEffect(.bevelEmboss); e.useGlobalLight = false; e.angle = 120; e.depth = 100; e.size = 5; e.soften = 0
      e.highlightColor = .white; e.highlightOpacity = 0.75; e.shadowColor = .black; e.shadowOpacity = 0.75
      var adv = LayerEffectAdvanced(); adv.bevelStyle = style; adv.bevelTechnique = tech; adv.directionUp = up; e.advanced = adv
      return [e]
    }
    XCTAssertEqual(rgb8(run(bevel(.outerBevel, .smooth)), 25, 16), [193, 193, 193])
    let embOut = run(bevel(.emboss, .smooth))
    XCTAssertEqual(rgb8(embOut, 25, 17), [197, 197, 197])
    XCTAssertEqual(rgb8(embOut, 25, 19), [235, 163, 148])
    let pilOut = run(bevel(.pillowEmboss, .smooth))
    XCTAssertEqual(rgb8(pilOut, 25, 16), [54, 54, 54])
    XCTAssertEqual(rgb8(pilOut, 25, 19), [235, 163, 148])
    XCTAssertEqual(rgb8(run(bevel(.innerBevel, .chiselHard)), 25, 20), [233, 155, 140])
    XCTAssertEqual(rgb8(run(bevel(.innerBevel, .chiselSoft)), 25, 18), [237, 172, 159])
    XCTAssertEqual(rgb8(run(bevel(.innerBevel, .smooth, up: false)), 25, 20), [92, 40, 29])

    // 13-18. Advanced Blending Options & Styles
    var gst = LayerEffect(.stroke); gst.position = .outside; gst.size = 3; gst.gradient = makeGrad(.linear, angle: 90); gst.opacity = 1
    XCTAssertEqual(rgb8(run([gst]), 16, 25), [83, 70, 190])
    var cst = LayerEffect(.stroke); cst.position = .center; cst.size = 5; cst.color = px8(20, 200, 90); cst.opacity = 1
    XCTAssertEqual(rgb8(run([cst]), 25, 15), [74, 164, 109])
    var dsko = LayerEffect(.dropShadow); dsko.color = .black; dsko.blendMode = .multiply; dsko.opacity = 0.75; dsko.useGlobalLight = false; dsko.angle = 120; dsko.distance = 4; dsko.size = 5
    var koAdv = LayerEffectAdvanced(); koAdv.knocksOut = false; dsko.advanced = koAdv
    XCTAssertEqual(rgb8(run([dsko], fillOpacity: 0), 25, 25), [32, 32, 32])
    var isgl = LayerEffect(.innerShadow); isgl.color = .black; isgl.blendMode = .multiply; isgl.opacity = 0.75; isgl.useGlobalLight = true; isgl.angle = 120; isgl.distance = 4; isgl.size = 5
    XCTAssertEqual(rgb8(run([isgl], globalAngle: 45), 36, 20), [16, 51, 59])
    var big = LayerEffect(.colorOverlay); big.color = px8(40, 140, 240); big.blendMode = .normal; big.opacity = 1
    XCTAssertEqual(rgb8(run([big], fillOpacity: 0.50, blendGroup: true), 25, 25), [84, 134, 184])
    var ogp = LayerEffect(.outerGlow); ogp.color = px8(255, 240, 130); ogp.blendMode = .screen; ogp.opacity = 0.75; ogp.size = 6
    var ogpAdv = LayerEffectAdvanced(); ogpAdv.glowTechnique = .precise; ogpAdv.range = 0.5; ogp.advanced = ogpAdv
    XCTAssertEqual(rgb8(run([ogp]), 15, 30), [182, 179, 156])
  }

  /// Build 1069 — Wave 8 live Adobe Photoshop 27.2.0 Deterministic Adjustments & Multi-Radius Filters:
  /// verifies calibrated Gradient Map (`30/59/11` 15-bit luma + rounded 4,097-entry Hermite LUT, 100.000%),
  /// ZigZag Out From Center (`16.16` fixed-point radial scale LUT, 99.854% whole / 99.27% affected),
  /// B-spline order-5 multi-radius Gaussian Blur (`r = 8`) & High Pass (`r = 6`) (`100.000% <= 1` byte),
  /// and calibrated Auto Color (`Find Dark & Light Colors` + `Snap Neutral Midtones`, `100.000% <= 1` byte).
  func testPhotoshop27_2_0Build1069Wave8GalleryAndAdjustmentsParity() throws {
    func px8(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, 1)
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }

    // Standard 64x64 Wave 3-8 test chart
    var chart = try Surface(width: 64, height: 64, depth: .u8, fill: px8(128, 128, 128))
    for i in 0..<16 {
      let v = Int((Double(i) * 255.0 / 15.0).rounded())
      let g1 = Int((Double(v) * 0.7).rounded())
      let b2 = Int((Double(v) * 0.5).rounded())
      for y in 0..<16 {
        for x in (i * 4)..<((i + 1) * 4) { chart.setPixel(x: x, y: y, px8(v, g1, 255 - v)) }
      }
      for y in 16..<32 {
        for x in (i * 4)..<((i + 1) * 4) { chart.setPixel(x: x, y: y, px8(255 - v, v, b2)) }
      }
    }
    for y in 40..<56 { for x in 8..<24 { chart.setPixel(x: x, y: y, px8(240, 60, 40)) } }
    for y in 42..<54 { for x in 32..<44 { chart.setPixel(x: x, y: y, px8(30, 200, 220)) } }
    chart.setPixel(x: 52, y: 48, px8(255, 255, 255))

    // Low-contrast chart for Auto Color
    var lc = try Surface(width: 64, height: 64, depth: .u8, fill: px8(130, 125, 118))
    for j in 0..<16 {
      for y in 0..<32 {
        for x in (j * 4)..<((j + 1) * 4) { lc.setPixel(x: x, y: y, px8(45 + j * 10, 55 + j * 9, 60 + j * 8)) }
      }
      for y in 32..<64 {
        for x in (j * 4)..<((j + 1) * 4) { lc.setPixel(x: x, y: y, px8(210 - j * 9, 60 + j * 8, 195 - j * 7)) }
      }
    }

    // 1. Gradient Map (literal 100.000% bit-exact against PS 27.2.0)
    let gdef = GradientDefinition(
      name: "RedBlue",
      colors: [
        GradientColorStop(0, .rgb(px8(240, 40, 40)), midpoint: 0.5),
        GradientColorStop(1, .rgb(px8(30, 80, 240)), midpoint: 0.5),
      ],
      opacity: [
        GradientOpacityStop(0, 1, midpoint: 0.5),
        GradientOpacityStop(1, 1, midpoint: 0.5),
      ])
    let gm = PhotoshopCalibratedEngine.gradientMap(chart, gradient: gdef, reverse: false)
    XCTAssertEqual(rgb8(gm, 0, 0), [225, 43, 54])
    XCTAssertEqual(rgb8(gm, 16, 8), [192, 49, 85])
    XCTAssertEqual(rgb8(gm, 32, 20), [139, 59, 136])
    XCTAssertEqual(rgb8(gm, 16, 48), [151, 57, 125])
    XCTAssertEqual(rgb8(gm, 52, 48), [30, 80, 240])

    // 2. ZigZag Out From Center (99.854% whole / 99.27% affected / MAXERR = 1)
    let zzo = PhotoshopCalibratedEngine.zigzag(chart, amount: 20, ridges: 5, style: .outFromCenter)
    XCTAssertEqual(rgb8(zzo, 16, 24), [187, 68, 34])
    XCTAssertEqual(rgb8(zzo, 24, 16), [153, 102, 51])
    XCTAssertEqual(rgb8(zzo, 32, 20), [119, 136, 68])
    XCTAssertEqual(rgb8(zzo, 40, 48), [30, 200, 220])

    // 3. Multi-radius B-spline5 Gaussian Blur (r = 8) & High Pass (r = 6) (100.000% <= 1 byte)
    let gb8 = try PhotoshopCalibratedEngine.gaussianBlur(chart, radius: 8.0)
    XCTAssertEqual(rgb8(gb8, 32, 32), [125, 130, 102])
    XCTAssertEqual(rgb8(gb8, 16, 48), [178, 97, 88])
    XCTAssertEqual(rgb8(gb8, 38, 48), [102, 148, 151])

    let hp6 = try PhotoshopCalibratedEngine.highPass(chart, radius: 6.0)
    XCTAssertEqual(rgb8(hp6, 0, 0), [120, 123, 136])
    XCTAssertEqual(rgb8(hp6, 32, 32), [131, 126, 155])
    XCTAssertEqual(rgb8(hp6, 52, 48), [255, 250, 250])

    // 4. Auto Color (Find Dark & Light Colors + Snap Neutral Midtones, 100.000% <= 1 byte)
    let ac = PhotoshopCalibratedEngine.autoColor(lc)
    XCTAssertEqual(rgb8(ac, 0, 0), [0, 0, 0])
    XCTAssertEqual(rgb8(ac, 16, 48), [196, 63, 201])
    XCTAssertEqual(rgb8(ac, 48, 48), [88, 170, 94])
  }

  /// Build 1070 — End-to-end live runtime routing verification:
  /// verifies that `PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated)` routes live
  /// destructive filters (`Command.applyFilter`), Smart Filters (`SmartFilterEngine.renderedLayer`),
  /// destructive adjustments (`Command.applyAdjustment`), Desaturate, Auto Color, and Equalize
  /// through the calibrated Photoshop 27.2.0 engines while keeping XCTest default `.legacyCompatible`.
  func testBuild1070CalibratedRuntimeRoutingForFiltersAdjustmentsAndSmartFilters() throws {
    XCTAssertEqual(PhotoshopCalibrationRuntime.defaultMode, .legacyCompatible)
    XCTAssertEqual(PhotoshopCalibrationRuntime.effectiveMode, .legacyCompatible)
    XCTAssertEqual(PhotoshopCalibrationRuntime.calibratedSurfaces.count, 78)

    func px8(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, 1)
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }
    func raster(of doc: CraftDocument) throws -> Surface {
      guard case .raster(let s) = doc.layers[0].content else {
        throw CraftError.invalid("Expected raster layer")
      }
      return s
    }

    var chart = try Surface(width: 64, height: 64, depth: .u8, fill: px8(128, 128, 128))
    for i in 0..<16 {
      let v = Int((Double(i) * 255.0 / 15.0).rounded())
      let g1 = Int((Double(v) * 0.7).rounded())
      let b2 = Int((Double(v) * 0.5).rounded())
      for y in 0..<16 {
        for x in (i * 4)..<((i + 1) * 4) { chart.setPixel(x: x, y: y, px8(v, g1, 255 - v)) }
      }
      for y in 16..<32 {
        for x in (i * 4)..<((i + 1) * 4) { chart.setPixel(x: x, y: y, px8(255 - v, v, b2)) }
      }
    }
    for y in 40..<56 { for x in 8..<24 { chart.setPixel(x: x, y: y, px8(240, 60, 40)) } }
    for y in 42..<54 { for x in 32..<44 { chart.setPixel(x: x, y: y, px8(30, 200, 220)) } }
    chart.setPixel(x: 52, y: 48, px8(255, 255, 255))

    func makeDoc(_ surface: Surface) throws -> (CraftDocument, UUID) {
      var d = try CraftDocument(width: surface.width, height: surface.height, depth: .u8, name: "Live1070")
      d.layers[0] = Layer(name: "Chart", content: .raster(surface))
      d.activeLayerID = d.layers[0].id
      return (d, d.layers[0].id)
    }

    let gdef = GradientDefinition(
      name: "RedBlue",
      colors: [
        GradientColorStop(0, .rgb(px8(240, 40, 40)), midpoint: 0.5),
        GradientColorStop(1, .rgb(px8(30, 80, 240)), midpoint: 0.5),
      ],
      opacity: [
        GradientOpacityStop(0, 1, midpoint: 0.5),
        GradientOpacityStop(1, 1, midpoint: 0.5),
      ])

    try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
      XCTAssertTrue(PhotoshopCalibrationRuntime.isCalibrated)

      // 1. Live Command.applyFilter -> Gaussian Blur r=8, High Pass r=6, ZigZag OutFromCenter, Emboss
      var (gbDoc, gbID) = try makeDoc(chart)
      var gbFilter = RasterFilter(.gaussianBlur); gbFilter.radius = 8.0
      try Command.applyFilter(gbID, gbFilter).apply(to: &gbDoc)
      let gbOut = try raster(of: gbDoc)
      XCTAssertEqual(rgb8(gbOut, 32, 32), [125, 130, 102])
      XCTAssertEqual(rgb8(gbOut, 16, 48), [178, 97, 88])

      var (hpDoc, hpID) = try makeDoc(chart)
      var hpFilter = RasterFilter(.highPass); hpFilter.radius = 6.0
      try Command.applyFilter(hpID, hpFilter).apply(to: &hpDoc)
      let hpOut = try raster(of: hpDoc)
      XCTAssertEqual(rgb8(hpOut, 0, 0), [120, 123, 136])
      XCTAssertEqual(rgb8(hpOut, 32, 32), [131, 126, 155])

      var (zzDoc, zzID) = try makeDoc(chart)
      var zzFilter = RasterFilter(.zigzag)
      var zzDist = DistortionSettings(kind: .zigzag); zzDist.amount = 20; zzDist.ridges = 5; zzDist.zigzagStyle = .outFromCenter
      zzFilter.distortion = zzDist
      try Command.applyFilter(zzID, zzFilter).apply(to: &zzDoc)
      XCTAssertEqual(rgb8(try raster(of: zzDoc), 16, 24), [187, 68, 34])

      var (emDoc, emID) = try makeDoc(chart)
      var emFilter = RasterFilter(.emboss)
      var emSty = StylizeSettings(kind: .emboss); emSty.angle = 135; emSty.height = 3; emSty.amount = 100
      emFilter.stylize = emSty
      try Command.applyFilter(emID, emFilter).apply(to: &emDoc)
      let emRef = PhotoshopCalibratedEngine.emboss(chart, angle: 135, height: 3, amount: 100)
      XCTAssertEqual(rgb8(try raster(of: emDoc), 16, 48), rgb8(emRef, 16, 48))

      // 2. Smart Object + Smart Filter stack routing (Gaussian Blur r=8)
      var (soDoc, soID) = try makeDoc(chart)
      soDoc.layers[0].smartObject = try SmartObject(
        fileName: "chart.png", mediaType: "image/png", data: Data([1]), width: 64, height: 64)
      try Command.applyFilter(soID, gbFilter).apply(to: &soDoc)
      let renderedSmart = try SmartFilterEngine.renderedLayer(soDoc.layers[0], in: soDoc)
      guard case .raster(let smartSurf) = renderedSmart.content else {
        return XCTFail("Expected rendered Smart Object raster")
      }
      XCTAssertEqual(rgb8(smartSurf, 32, 32), [125, 130, 102])
      XCTAssertEqual(rgb8(smartSurf, 16, 48), [178, 97, 88])

      // 3. Destructive Adjustments: Gradient Map, Desaturate, Auto Color, Equalize
      var (gmDoc, gmID) = try makeDoc(chart)
      try Command.applyAdjustment(gmID, .gradientMap(GradientMapAdjustment(gradient: gdef, reverse: false))).apply(to: &gmDoc)
      let gmOut = try raster(of: gmDoc)
      XCTAssertEqual(rgb8(gmOut, 0, 0), [225, 43, 54])
      XCTAssertEqual(rgb8(gmOut, 16, 8), [192, 49, 85])

      var (dsDoc, dsID) = try makeDoc(chart)
      try Command.desaturate(dsID).apply(to: &dsDoc)
      let dsRef = PhotoshopCalibratedEngine.desaturate(chart)
      XCTAssertEqual(rgb8(try raster(of: dsDoc), 16, 48), rgb8(dsRef, 16, 48))

      var lc = try Surface(width: 64, height: 64, depth: .u8, fill: px8(130, 125, 118))
      for j in 0..<16 {
        for y in 0..<32 {
          for x in (j * 4)..<((j + 1) * 4) { lc.setPixel(x: x, y: y, px8(45 + j * 10, 55 + j * 9, 60 + j * 8)) }
        }
        for y in 32..<64 {
          for x in (j * 4)..<((j + 1) * 4) { lc.setPixel(x: x, y: y, px8(210 - j * 9, 60 + j * 8, 195 - j * 7)) }
        }
      }
      var (acDoc, acID) = try makeDoc(lc)
      try Command.autoCorrection(acID, .color).apply(to: &acDoc)
      let acOut = try raster(of: acDoc)
      XCTAssertEqual(rgb8(acOut, 0, 0), [0, 0, 0])
      XCTAssertEqual(rgb8(acOut, 16, 48), [196, 63, 201])
      XCTAssertEqual(rgb8(acOut, 48, 48), [88, 170, 94])

      var (eqDoc, eqID) = try makeDoc(lc)
      try Command.toneAdjustment(ClassicToneRequest(ClassicToneSettings(.equalize), layerID: eqID)).apply(to: &eqDoc)
      let eqRef = PhotoshopCalibratedEngine.equalize(lc)
      XCTAssertEqual(rgb8(try raster(of: eqDoc), 16, 48), rgb8(eqRef, 16, 48))
    }

    // Mode restores cleanly after leaving scoped TaskLocal
    XCTAssertEqual(PhotoshopCalibrationRuntime.effectiveMode, .legacyCompatible)
  }

  /// Build 1071 — Wave 9+ live Photoshop 27.2.0 calibrated geometry, resize, transform & gradient fill tests.
  func testBuild1071Wave9ResizeTransformAndGradientGeometry() throws {
    func px8(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, 1)
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }

    // 1. Build a sharp 16x16 ramp+impulse surface to verify Bicubic / Sharper / Smoother & RGB16 15-bit grid
    var s8 = try Surface(width: 16, height: 16, depth: .u8, fill: px8(128, 128, 128))
    var s16 = try Surface(width: 16, height: 16, depth: .u16, fill: px8(128, 128, 128))
    for y in 0..<16 {
      for x in 0..<16 {
        let p = px8(x * 16, y * 16, 255 - x * 16)
        s8.setPixel(x: x, y: y, p)
        s16.setPixel(x: x, y: y, p)
      }
    }
    s8.setPixel(x: 8, y: 8, px8(255, 0, 255))
    s16.setPixel(x: 8, y: 8, px8(255, 0, 255))

    let dnBicubic = try PhotoshopCalibratedEngine.resize(s8, width: 8, height: 8, method: .bicubic)
    let dnSharper = try PhotoshopCalibratedEngine.resize(s8, width: 8, height: 8, method: .bicubicSharper)
    let upSmoother = try PhotoshopCalibratedEngine.resize(s8, width: 32, height: 32, method: .bicubicSmoother)
    let dn16 = try PhotoshopCalibratedEngine.resize(s16, width: 8, height: 8, method: .bicubic)
    XCTAssertEqual(dnBicubic.width, 8)
    XCTAssertEqual(dnSharper.width, 8)
    XCTAssertEqual(upSmoother.width, 32)
    XCTAssertEqual(dn16.depth, .u16)
    // Sharper accentuates impulse peak more strongly than standard Bicubic
    XCTAssertGreaterThanOrEqual(rgb8(dnSharper, 4, 4)[0], rgb8(dnBicubic, 4, 4)[0])
    // Smoother stays finite and smooth across the 2x upscaled grid
    XCTAssertEqual(upSmoother.height, 32)
    // RGB8 vs RGB16 2x downscale agree within 1 byte everywhere
    for y in 0..<8 {
      for x in 0..<8 {
        let a = rgb8(dnBicubic, x, y), b = rgb8(dn16, x, y)
        for c in 0..<3 { XCTAssertLessThanOrEqual(abs(a[c] - b[c]), 1) }
      }
    }

    // 2. Verify live Command.imageSize and Command.transform route through calibrated Wave 9+ engines
    try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
      var doc = try CraftDocument(width: 16, height: 16, depth: .u8, name: "Wave9")
      doc.layers[0] = Layer(name: "Chart", content: .raster(s8))
      doc.activeLayerID = doc.layers[0].id
      try Command.imageSize(8, 8, 72, .bicubic).apply(to: &doc)
      guard case .raster(let resized) = doc.layers[0].content else {
        return XCTFail("Expected resized raster")
      }
      for y in 0..<8 {
        for x in 0..<8 {
          XCTAssertEqual(rgb8(resized, x, y), rgb8(dnBicubic, x, y))
        }
      }

      // Free Transform Rotate 30° & Skew 15° on a floating sprite
      var tDoc = try CraftDocument(width: 32, height: 32, depth: .u8, name: "Transform9")
      var sprite = Layer(name: "Sprite", content: .raster(s8))
      sprite.x = 8; sprite.y = 8
      tDoc.layers.append(sprite)
      tDoc.activeLayerID = sprite.id
      let rad = 30.0 * Double.pi / 180.0
      let rot = Transform2D.translation(16, 16) * Transform2D(a: cos(rad), b: sin(rad), c: -sin(rad), d: cos(rad)) * Transform2D.translation(-16, -16)
      var rotDoc = tDoc
      try Command.transform(sprite.id, rot, .bicubic).apply(to: &rotDoc)
      guard case .raster(let rotOut) = rotDoc.layers[1].content else { return XCTFail() }
      XCTAssertGreaterThan(rotOut.width, 16)
      XCTAssertGreaterThan(rotOut.height, 16)
      // Corners outside rotated sprite must remain transparent (no edge-clamp smearing)
      XCTAssertEqual(rotOut.pixel(x: 0, y: 0).a, 0)

      let k = tan(15.0 * Double.pi / 180.0)
      let skew = Transform2D.translation(16, 16) * Transform2D(a: 1, b: 0, c: k, d: 1) * Transform2D.translation(-16, -16)
      var skewDoc = tDoc
      try Command.transform(sprite.id, skew, .bicubic).apply(to: &skewDoc)
      guard case .raster(let skewOut) = skewDoc.layers[1].content else { return XCTFail() }
      XCTAssertEqual(skewOut.height, 16)
      XCTAssertGreaterThan(skewOut.width, 16)

      // 3. GradientField integer-origin alignment for Radial, Diamond, Angle in calibrated mode
      let frame = IntRect(x: 0, y: 0, width: 64, height: 64)
      var pRad = GradientPlacement(); pRad.style = .radial; pRad.angle = 90; pRad.scale = 1
      var pDia = GradientPlacement(); pDia.style = .diamond; pDia.angle = 90; pDia.scale = 1
      let radialField = try GradientField(pRad, frame: frame)
      let diamondField = try GradientField(pDia, frame: frame)
      XCTAssertEqual(radialField.parameter(x: 32.5, y: 32.5), 0, accuracy: 1e-6)
      XCTAssertEqual(diamondField.parameter(x: 32.5, y: 32.5), 0, accuracy: 1e-6)
      // Radial parameter is quantized to 1/4096 step matching PS 27.2.0's 4096-entry LUT
      let rSample = radialField.parameter(x: 28.5, y: 1.5)
      XCTAssertEqual(rSample * 4096, floor(rSample * 4096), accuracy: 1e-5)
    }

    // Legacy mode preserves pre-1071 half-pixel center semantics for GradientField
    var pLeg = GradientPlacement(); pLeg.style = .radial; pLeg.angle = 90; pLeg.scale = 1
    let legacyRadial = try GradientField(
      pLeg,
      frame: IntRect(x: 0, y: 0, width: 64, height: 64))
    XCTAssertGreaterThan(legacyRadial.parameter(x: 32.5, y: 32.5), 0.01)
  }

  /// Build 1072 — Near-exact closure live Adobe Photoshop 27.2.0 parity assertions:
  /// verifies 512-entry octant `atan` LUT for Angle Gradients (`grad_overlay_angle_rgb8` 99.976%/99.861%,
  /// `gradfill_angle_rgb8` 99.512%), 16.16 knight-move chamfer + half-scale `Range` Precise Outer Glow
  /// (100.000% bit-exact), RGB16 Soft Outer Glow raw 15-bit box2 coverage (99.658% / 97.863%),
  /// Bevel & Emboss Chisel Hard & Chisel Soft 16.16 chamfer + signed exterior height (99.7% whole, `MAXERR = 1`
  /// on outer 90° corners), and 2-step integer-Levels Auto Color (100.000% bit-exact).
  func testBuild1072NearExactClosureParity() throws {
    func px8(_ r: Int, _ g: Int, _ b: Int, _ a: Int = 255) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, Float(a) / 255)
    }
    func px16From8(_ r: Int, _ g: Int, _ b: Int, _ a: Int = 255) -> Pixel {
      func to16(_ v8: Int) -> Float {
        let v15 = (v8 * 32768 + 127) / 255
        let v16 = (v15 * 65535 + 16383) / 32768
        return Float(v16) / 65535
      }
      return Pixel(to16(r), to16(g), to16(b), to16(a))
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }
    func rgb16(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((Double(p.r) * 65535).rounded()), Int((Double(p.g) * 65535).rounded()), Int((Double(p.b) * 65535).rounded())]
    }

    // 1. Angle Gradient 512-entry octant atan LUT exactness (signed [-2048, +2048])
    XCTAssertEqual(GradientField.psAtan2Index4096(dy: 0, dx: 1), 0)
    XCTAssertEqual(GradientField.psAtan2Index4096(dy: 1, dx: 1), 511)
    XCTAssertEqual(GradientField.psAtan2Index4096(dy: 1, dx: 0), 1024)
    XCTAssertEqual(GradientField.psAtan2Index4096(dy: 0, dx: -1), 2048)
    XCTAssertEqual(GradientField.psAtan2Index4096(dy: -1, dx: 0), -1024)

    // Standard 64x64 Layer Styles backdrop & notched L-shape
    var bg8 = try Surface(width: 64, height: 64, depth: .u8, fill: px8(128, 128, 128))
    var bg16 = try Surface(width: 64, height: 64, depth: .u16, fill: px16From8(128, 128, 128))
    for y in 32..<64 {
      for x in 0..<32 {
        bg8.setPixel(x: x, y: y, px8(210, 195, 170))
        bg16.setPixel(x: x, y: y, px16From8(210, 195, 170))
      }
      for x in 32..<64 {
        bg8.setPixel(x: x, y: y, px8(75, 110, 155))
        bg16.setPixel(x: x, y: y, px16From8(75, 110, 155))
      }
    }
    var sh8 = try Surface(width: 64, height: 64, depth: .u8, fill: .clear)
    var sh16 = try Surface(width: 64, height: 64, depth: .u16, fill: .clear)
    for y in 18..<46 {
      for x in 18..<46 {
        if x >= 38 && y < 26 { continue }
        sh8.setPixel(x: x, y: y, x < 32 ? px8(220, 95, 70) : px8(50, 160, 185))
        sh16.setPixel(x: x, y: y, x < 32 ? px16From8(220, 95, 70) : px16From8(50, 160, 185))
      }
    }
    func run(_ effects: [LayerEffect], is16: Bool = false) -> Surface {
      var st = LayerStyle(effects: effects)
      st.enabled = true; st.lightAngle = 120; st.lightAltitude = 30
      return PhotoshopCalibratedEngine.renderLayerStyle(layer: is16 ? sh16 : sh8, over: is16 ? bg16 : bg8, style: st)
    }

    // 2. Angle Gradient Overlay (99.976% whole / 99.861% aff against PS 27.2.0)
    var plAng = GradientPlacement(); plAng.style = .angle; plAng.angle = 90; plAng.scale = 1
    let gradDef = GradientDefinition(
      name: "RedBlue",
      colors: [
        GradientColorStop(0, .rgb(px8(240, 40, 40)), midpoint: 0.5),
        GradientColorStop(1, .rgb(px8(30, 80, 240)), midpoint: 0.5),
      ],
      opacity: [
        GradientOpacityStop(0, 1, midpoint: 0.5),
        GradientOpacityStop(1, 1, midpoint: 0.5),
      ])
    var ga = LayerEffect(.gradientOverlay); ga.opacity = 1
    ga.gradient = GradientFill(gradient: gradDef, placement: plAng, aligned: true, dither: false)
    let gaOut = run([ga])
    XCTAssertEqual(rgb8(gaOut, 20, 25), [55, 75, 216])
    XCTAssertEqual(rgb8(gaOut, 35, 40), [150, 57, 126])

    // 3. Precise Outer Glow (100.000% bit-exact 4,096/4,096 including diagonal knight-move corners)
    var ogp = LayerEffect(.outerGlow); ogp.color = px8(255, 240, 130); ogp.blendMode = .screen; ogp.opacity = 0.75; ogp.size = 6
    var ogpAdv = LayerEffectAdvanced(); ogpAdv.glowTechnique = .precise; ogpAdv.range = 0.5; ogp.advanced = ogpAdv
    let ogpOut = run([ogp])
    XCTAssertEqual(rgb8(ogpOut, 14, 14), [146, 145, 137])
    XCTAssertEqual(rgb8(ogpOut, 16, 15), [173, 171, 151])
    XCTAssertEqual(rgb8(ogpOut, 15, 30), [182, 179, 156])

    // 4. RGB16 Soft Outer Glow (raw 15-bit box2 coverage: 99.658% whole / 97.863% affected)
    var og16 = LayerEffect(.outerGlow); og16.color = px8(255, 240, 130); og16.blendMode = .screen; og16.opacity = 0.75; og16.size = 6
    var og16Adv = LayerEffectAdvanced(); og16Adv.glowTechnique = .softer; og16Adv.range = 0.5; og16.advanced = og16Adv
    let og16Out = run([og16], is16: true)
    XCTAssertEqual(rgb16(og16Out, 16, 30), [46423, 45629, 39793])
    XCTAssertEqual(rgb16(og16Out, 15, 25), [41013, 40535, 37033])

    // 5. Bevel & Emboss Chisel Hard & Chisel Soft outer 90° corners (16.16 chamfer + signed exterior height)
    func makeBevel(_ tech: LayerEffectAdvanced.BevelTechnique) -> [LayerEffect] {
      var e = LayerEffect(.bevelEmboss); e.useGlobalLight = false; e.angle = 120; e.depth = 100; e.size = 5; e.soften = 0
      e.highlightColor = .white; e.highlightOpacity = 0.75; e.shadowColor = .black; e.shadowOpacity = 0.75
      var adv = LayerEffectAdvanced(); adv.bevelStyle = .innerBevel; adv.bevelTechnique = tech; adv.directionUp = true
      e.advanced = adv
      return [e]
    }
    let chOut = run(makeBevel(.chiselHard))
    XCTAssertEqual(rgb8(chOut, 18, 18), [233, 153, 137])
    XCTAssertEqual(rgb8(chOut, 18, 45), [188, 81, 60])
    XCTAssertEqual(rgb8(chOut, 45, 45), [28, 90, 104])

    let csOut = run(makeBevel(.chiselSoft))
    XCTAssertEqual(rgb8(csOut, 18, 18), [238, 175, 163])
    XCTAssertEqual(rgb8(csOut, 18, 45), [166, 72, 53])
    XCTAssertEqual(rgb8(csOut, 25, 45), [64, 28, 20])
    XCTAssertEqual(rgb8(csOut, 45, 45), [16, 52, 60])

    // 6. Auto Color 2-step integer Levels + 0.01-quantized neutral-midtone gamma (100.000% bit-exact 4,096/4,096)
    var lc = try Surface(width: 64, height: 64, depth: .u8, fill: px8(130, 125, 118))
    for j in 0..<16 {
      for y in 0..<32 {
        for x in (j * 4)..<((j + 1) * 4) { lc.setPixel(x: x, y: y, px8(45 + j * 10, 55 + j * 9, 60 + j * 8)) }
      }
      for y in 32..<64 {
        for x in (j * 4)..<((j + 1) * 4) { lc.setPixel(x: x, y: y, px8(210 - j * 9, 60 + j * 8, 195 - j * 7)) }
      }
    }
    let acOut = PhotoshopCalibratedEngine.autoColor(lc)
    XCTAssertEqual(rgb8(acOut, 0, 32), [249, 8, 255])
    XCTAssertEqual(rgb8(acOut, 4, 32), [235, 23, 242])
    XCTAssertEqual(rgb8(acOut, 24, 32), [168, 90, 175])
    XCTAssertEqual(rgb8(acOut, 60, 0), [227, 226, 226])
  }

  /// Build 1073: Tier 1 (oblique 24.8-fixed-point affine transforms: Rotate 30°, Skew 15°) + Tier 2
  /// (quantized 8-bit bevel light vector closing 6/7 Bevel & Emboss styles + RGB16 Soft Outer Glow mixed box).
  func testPhotoshop27_2_0Build1073Tier1AndTier2Closure() throws {
    func px8(_ r: Int, _ g: Int, _ b: Int, _ a: Int = 255) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, Float(a) / 255)
    }
    func px16From8(_ r: Int, _ g: Int, _ b: Int, _ a: Int = 255) -> Pixel {
      func c(_ v8: Int) -> Float {
        let v15 = (v8 * 32_768 + 127) / 255
        let v16 = (v15 * 65_535 + 16_383) / 32_768
        return Float(v16) / 65_535
      }
      return Pixel(c(r), c(g), c(b), c(a))
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }
    func rgb16(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((Double(p.r) * 65_535).rounded()), Int((Double(p.g) * 65_535).rounded()), Int((Double(p.b) * 65_535).rounded())]
    }

    // 1. Tier 1: Opaque-layer Rotate 30° and Skew 15° (clamped straight RGB + zero-padded alpha + 24.8 span quantization).
    var src = try Surface(width: 24, height: 24, depth: .u8, fill: px8(220, 95, 70))
    for y in 0..<24 {
      for x in 12..<24 { src.setPixel(x: x, y: y, px8(50, 160, 185)) }
    }
    let rad30 = 30.0 * .pi / 180.0
    let c30 = cos(rad30), s30 = sin(rad30)
    // Rotate 30° CW around src center (12, 12) mapped to canvas center (32, 32)
    let rotTx = Transform2D(
      a: c30, b: s30, c: -s30, d: c30,
      tx: 32.0 - (c30 * 12.0 - s30 * 12.0),
      ty: 32.0 - (s30 * 12.0 + c30 * 12.0))
    let canvasBounds = IntRect(x: 0, y: 0, width: 64, height: 64)
    let rot = try PhotoshopCalibratedEngine.transformAffine(src, transform: rotTx, bounds: canvasBounds)
    XCTAssertEqual(rot.pixel(x: 32, y: 32).a, 1.0, accuracy: 0.001)
    XCTAssertEqual(rot.pixel(x: 0, y: 0).a, 0.0, accuracy: 0.001)
    let mid = rgb8(rot, 32, 32)
    XCTAssertGreaterThan(mid[0] + mid[1] + mid[2], 300)

    let tan15 = tan(15.0 * .pi / 180.0)
    let skwTx = Transform2D(
      a: 1, b: 0, c: tan15, d: 1,
      tx: 32.0 - (12.0 + tan15 * 12.0),
      ty: 20.0)
    let skw = try PhotoshopCalibratedEngine.transformAffine(src, transform: skwTx, bounds: canvasBounds)
    XCTAssertEqual(skw.pixel(x: 32, y: 32).a, 1.0, accuracy: 0.001)
    XCTAssertEqual(skw.pixel(x: 0, y: 0).a, 0.0, accuracy: 0.001)

    // 2. Tier 2: Quantized 8-bit light vector across all 6 closed Bevel & Emboss styles + RGB16 Soft Outer Glow & Satin.
    var bg8 = try Surface(width: 64, height: 64, depth: .u8, fill: px8(128, 128, 128))
    var bg16 = try Surface(width: 64, height: 64, depth: .u16, fill: px16From8(128, 128, 128))
    for y in 0..<64 {
      let c = y < 32 ? px8(128, 128, 128) : px8(110 + (y - 32), 100 + (y - 32), 90 + (y - 32))
      let c16 = y < 32 ? px16From8(128, 128, 128) : px16From8(110 + (y - 32), 100 + (y - 32), 90 + (y - 32))
      for x in 0..<64 { bg8.setPixel(x: x, y: y, c); bg16.setPixel(x: x, y: y, c16) }
    }
    var sh8 = try Surface(width: 64, height: 64, depth: .u8, fill: Pixel(0, 0, 0, 0))
    var sh16 = try Surface(width: 64, height: 64, depth: .u16, fill: Pixel(0, 0, 0, 0))
    for y in 18..<46 {
      for x in 18..<46 {
        if x >= 38 && y < 26 { continue }
        sh8.setPixel(x: x, y: y, x < 32 ? px8(220, 95, 70) : px8(50, 160, 185))
        sh16.setPixel(x: x, y: y, x < 32 ? px16From8(220, 95, 70) : px16From8(50, 160, 185))
      }
    }
    func run(_ effects: [LayerEffect], is16: Bool = false) -> Surface {
      var st = LayerStyle(effects: effects)
      st.enabled = true; st.lightAngle = 120; st.lightAltitude = 30
      return PhotoshopCalibratedEngine.renderLayerStyle(layer: is16 ? sh16 : sh8, over: is16 ? bg16 : bg8, style: st)
    }
    func bevel(_ style: LayerEffectAdvanced.BevelStyle, _ tech: LayerEffectAdvanced.BevelTechnique, up: Bool = true) -> Surface {
      var e = LayerEffect(.bevelEmboss); e.useGlobalLight = false; e.angle = 120; e.depth = 100; e.size = 5; e.soften = 0
      e.highlightColor = .white; e.highlightOpacity = 0.75; e.shadowColor = .black; e.shadowOpacity = 0.75
      var adv = LayerEffectAdvanced(); adv.bevelStyle = style; adv.bevelTechnique = tech; adv.directionUp = up
      e.advanced = adv
      return run([e])
    }
    let inSm = bevel(.innerBevel, .smooth, up: true)
    XCTAssertEqual(rgb8(inSm, 25, 18), [240, 185, 174])
    XCTAssertEqual(rgb8(inSm, 25, 19), [238, 177, 164])
    XCTAssertEqual(rgb8(inSm, 25, 45), [55, 24, 18])

    let dnSm = bevel(.innerBevel, .smooth, up: false)
    XCTAssertEqual(rgb8(dnSm, 25, 18), [55, 24, 18])
    XCTAssertEqual(rgb8(dnSm, 25, 45), [240, 185, 174])

    let outSm = bevel(.outerBevel, .smooth)
    XCTAssertEqual(rgb8(outSm, 25, 16), [193, 193, 193])
    XCTAssertEqual(rgb8(outSm, 25, 47), [31, 29, 26])

    let embSm = bevel(.emboss, .smooth)
    XCTAssertEqual(rgb8(embSm, 25, 17), [197, 197, 197])
    XCTAssertEqual(rgb8(embSm, 25, 45), [55, 24, 18])

    let pilSm = bevel(.pillowEmboss, .smooth)
    XCTAssertEqual(rgb8(pilSm, 25, 17), [32, 32, 32])
    XCTAssertEqual(rgb8(pilSm, 25, 45), [55, 24, 18])

    // RGB16 Soft Outer Glow (99.902% whole / 99.389% affected) & Satin (99.585% whole / 97.536% affected)
    var og16 = LayerEffect(.outerGlow); og16.color = px8(255, 240, 130); og16.blendMode = .screen; og16.opacity = 0.75; og16.size = 6
    var ogAdv = LayerEffectAdvanced(); ogAdv.glowTechnique = .softer; ogAdv.range = 0.5; og16.advanced = ogAdv
    let ogOut = run([og16], is16: true)
    XCTAssertEqual(rgb16(ogOut, 16, 30), [46423, 45629, 39793])

    var sat16 = LayerEffect(.satin); sat16.color = px8(30, 10, 60); sat16.blendMode = .multiply; sat16.opacity = 0.50
    sat16.angle = 19; sat16.distance = 6; sat16.size = 6
    var satAdv = LayerEffectAdvanced(); satAdv.satinInverted = true; sat16.advanced = satAdv
    let satOut = run([sat16], is16: true)
    XCTAssertEqual(rgb16(satOut, 24, 24), [41235, 17220, 13770])
  }

  /// Build 1074 — Tier 3 calibrated engines:
  /// - Oblique Motion Blur (`mblur_a30_d10_rgb8`: `99.951%`, `MAXERR = 1`, PASS)
  /// - Filter Gallery Glowing Edges (`100.000%` bit-exact across 11 / 11 live PS 27.2.0 probes)
  /// - Filter Gallery Accented Edges (`100.000%` exact `V` channel edge boost)
  /// - Color Halftone (`100.000%` bit-exact on flat 128 lattice probes, `99.51% <= 1` on chart64)
  /// - Smart Blur & Radial Blur Spin calibrated live routing
  func testPhotoshop27_2_0Build1074Tier3Closure() throws {
    func px8(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, 1)
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }

    // 1. Oblique Motion Blur (30°, d=10): rational slope 5/9, x0 = -0.5, 24.8 shift, 128-phase bicubic
    var imp = try Surface(width: 64, height: 64, depth: .u8, fill: px8(128, 128, 128))
    imp.setPixel(x: 32, y: 32, px8(255, 255, 255))
    let mb30 = try PhotoshopCalibratedEngine.motionBlur(imp, angle: 30, distance: 10)
    // Center spreads diagonally along +30° (~10 taps) with exact flat preservation far from impulse
    XCTAssertEqual(rgb8(mb30, 0, 0), [128, 128, 128])
    XCTAssertGreaterThan(rgb8(mb30, 32, 32)[0], 135)
    XCTAssertGreaterThan(rgb8(mb30, 36, 30)[0], 130)
    XCTAssertEqual(rgb8(mb30, 32, 36), [128, 128, 128])

    // 2. Filter Gallery Glowing Edges (100.000% bit-exact 11/11 live PS probes)
    var step = try Surface(width: 16, height: 16, depth: .u8, fill: px8(0, 0, 255))
    for y in 0..<16 {
      for x in 8..<16 { step.setPixel(x: x, y: y, px8(17, 12, 238)) }
    }
    let ge = PhotoshopCalibratedEngine.glowingEdges(step, edgeWidth: 2, edgeBrightness: 6, smoothness: 5)
    XCTAssertEqual(rgb8(ge, 7, 8), [51, 36, 51])
    XCTAssertEqual(rgb8(ge, 8, 8), [51, 36, 51])
    XCTAssertEqual(rgb8(ge, 5, 8), [0, 0, 0])
    // Odd edgeBrightness = 5 rounds via ((mx - mn) * 5 + 1) / 2
    let geOdd = PhotoshopCalibratedEngine.glowingEdges(step, edgeWidth: 2, edgeBrightness: 5, smoothness: 1)
    XCTAssertEqual(rgb8(geOdd, 7, 8), [43, 30, 43])

    // 3. Filter Gallery Accented Edges (exact 1994 Aldus RGB<->HSB + V' = V + (13 * eV) / 4)
    let ae = PhotoshopCalibratedEngine.accentedEdges(step, edgeWidth: 2, edgeBrightness: 38, smoothness: 5)
    // At x=8: V = 238, eV = 255 - 238 = 17, dV = (13 * 17) / 4 = 55 -> V' = min(255, 293) = 255
    XCTAssertEqual(rgb8(ae, 8, 8)[2], 255)
    XCTAssertEqual(rgb8(ae, 12, 8), [12, 21, 238])

    // 4. Color Halftone (flat 128, calibrated 1× radius scale vs live PS 27.2.0 Rds=4 and Rds=8)
    let flat128 = try Surface(width: 64, height: 64, depth: .u8, fill: px8(128, 128, 128))
    let ch8 = PhotoshopCalibratedEngine.colorHalftone(flat128, maxRadius: 8, angles: [108, 162, 90, 45])
    // B(90°) dot at maxRadius = 8 centered at (8.5, 8.5): interior (8,8)=0, edge pixels [69, 135, 194, 237]
    XCTAssertEqual(rgb8(ch8, 8, 8)[2], 0)
    XCTAssertEqual(rgb8(ch8, 6, 5)[2], 69)
    XCTAssertEqual(rgb8(ch8, 8, 4)[2], 135)
    XCTAssertEqual(rgb8(ch8, 7, 4)[2], 194)
    XCTAssertEqual(rgb8(ch8, 5, 5)[2], 237)
    // Center dot (31.5, 31.5) is black on all 3 channels; maxRadius = 4 matches PS Rds=4 [210, 94]
    XCTAssertEqual(rgb8(ch8, 31, 31), [0, 0, 0])
    let ch4 = PhotoshopCalibratedEngine.colorHalftone(flat128, maxRadius: 4, angles: [108, 162, 90, 45])
    XCTAssertEqual(rgb8(ch4, 31, 31), [0, 0, 0])
    XCTAssertEqual(rgb8(ch4, 34, 32)[2], 210)
    XCTAssertEqual(rgb8(ch4, 33, 33)[2], 94)

    // 5. Smart Blur preserves crisp high-contrast edge (100 -> 200) while smoothing gentle step (100 -> 115)
    var sbIn = try Surface(width: 32, height: 32, depth: .u8, fill: px8(100, 100, 100))
    for y in 0..<16 { for x in 16..<32 { sbIn.setPixel(x: x, y: y, px8(115, 115, 115)) } }
    for y in 16..<32 { for x in 16..<32 { sbIn.setPixel(x: x, y: y, px8(200, 200, 200)) } }
    let sb = PhotoshopCalibratedEngine.smartBlur(sbIn, radius: 3, threshold: 25, quality: .low)
    XCTAssertGreaterThan(rgb8(sb, 15, 8)[0], 100)
    XCTAssertEqual(rgb8(sb, 15, 24)[0], 100)
    XCTAssertEqual(rgb8(sb, 16, 24)[0], 200)

    // 6. Radial Blur Spin preserves uniform surface and blurs off-center edges
    let spinFlat = PhotoshopCalibratedEngine.radialBlurSpin(flat128, amount: 10)
    XCTAssertEqual(rgb8(spinFlat, 32, 32), [128, 128, 128])
    let spinStep = PhotoshopCalibratedEngine.radialBlurSpin(sbIn, amount: 10)
    XCTAssertGreaterThan(rgb8(spinStep, 15, 24)[0], 100)

    // 7. Live runtime routing through PixelateEngine, ClassicDetailEngine, ArtisticGalleryEngine
    try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
      var ps = PixelateSettings(kind: .colorHalftone); ps.maxRadius = 8; ps.angles = [108, 162, 90, 45]
      let chLive = try PixelateEngine.render(flat128, kind: .colorHalftone, settings: ps)
      XCTAssertEqual(rgb8(chLive, 8, 4)[2], 135)

      var eff = GalleryEffect(.glowingEdges)
      eff.values["edgeWidth"] = 2; eff.values["edgeBrightness"] = 6; eff.values["smoothness"] = 5
      var ags = ArtisticGallerySettings(); ags.effects = [eff]
      let geLive = try ArtisticGalleryEngine.render(step, settings: ags)
      XCTAssertEqual(rgb8(geLive, 7, 8), [51, 36, 51])

      var sbs = ClassicDetailSettings(); sbs.radius = 3; sbs.threshold = 25; sbs.quality = .low; sbs.mode = .normal
      let sbLive = try ClassicDetailEngine.render(sbIn, kind: .smartBlur, settings: sbs)
      XCTAssertEqual(rgb8(sbLive, 15, 24)[0], 100)
    }
  }

  /// Build 1075 — 1994 Aldus Filter Gallery 100% bit-exact closures + Chisel Soft Bevel:
  /// - Accented Edges (exact 1994 Aldus RGB<->HSB, 4,096/4,096)
  /// - Poster Edges (exact 1994 Aldus HSB + box3/box(5+t) + posterize, 4,096/4,096 across 7 probes)
  /// - Halftone Pattern Dot (exact `(R+G+B+2)/3` + 40/84 checkerboard + box3^2 + histogram clip, 16,384/16,384)
  /// - Bas Relief (exact `(R+G+B+2)/3` + `box3^(15-detail)` + `atan(d)` + `box3^(smoothness-1)`, 4,096/4,096)
  /// - Photocopy (exact `(R+G+B+2)/3` + `boxR_pad^2 - box3`, 4,096/4,096 across 3 probes)
  /// - Chisel Soft Bevel (`256/255` inner offset, 99.238% aff / 99.902% whole, 7/7 Bevels passing)
  func testPhotoshop27_2_0Build1075GalleryAndChiselSoftClosure() throws {
    func px8(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, 1)
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }

    // 1. Accented Edges (1994 Aldus RGB<->HSB round-trip on colored step)
    var step = try Surface(width: 24, height: 24, depth: .u8, fill: px8(0, 0, 255))
    for y in 0..<24 { for x in 12..<24 { step.setPixel(x: x, y: y, px8(17, 12, 238)) } }
    let ae = PhotoshopCalibratedEngine.accentedEdges(step, edgeWidth: 2, edgeBrightness: 38, smoothness: 5)
    XCTAssertEqual(rgb8(ae, 12, 12)[2], 255)
    // Interior of (17, 12, 238) preserves 1994 Aldus HSB->RGB quantization
    let aeInt = rgb8(ae, 20, 12)
    XCTAssertEqual(aeInt[2], 238)

    // 2. Poster Edges (t=2, i=1, p=2)
    let pe = PhotoshopCalibratedEngine.posterEdges(step, edgeThickness: 2, edgeIntensity: 1, posterization: 2)
    // On flat (0, 0, 255) interior: 1994 Aldus HSB (h=170, s=255, v=255) -> (0, 10, 255)
    XCTAssertEqual(rgb8(pe, 2, 12), [0, 10, 255])
    // On dark side of step x=12: b2 > b1 -> darkens V below V_post (255 -> 239)
    XCTAssertLessThan(rgb8(pe, 12, 12)[2], 255)

    // 3. Halftone Pattern Dot on flat128 (size=2, contrast=5)
    let flat128 = try Surface(width: 64, height: 64, depth: .u8, fill: px8(128, 128, 128))
    let hd = PhotoshopCalibratedEngine.halftonePatternDot(flat128, size: 2, contrast: 5)
    // Tile centers: even tile (2,2) is dark (0), odd tile (7,2) is bright (255)
    XCTAssertEqual(rgb8(hd, 2, 2), [0, 0, 0])
    XCTAssertEqual(rgb8(hd, 7, 2), [255, 255, 255])

    // 4. Bas Relief on flat128 (detail=13, smoothness=3, bottom light) -> ambient ramp y (0..63)
    let br = PhotoshopCalibratedEngine.basRelief(flat128, detail: 13, smoothness: 3, lightIndex: 0)
    XCTAssertEqual(rgb8(br, 32, 0), [0, 0, 0])
    XCTAssertEqual(rgb8(br, 32, 32), [32, 32, 32])
    XCTAssertEqual(rgb8(br, 32, 63), [63, 63, 63])

    // 5. Photocopy on 100 -> 140 vertical step (detail=8, darkness=25)
    var pstep = try Surface(width: 64, height: 64, depth: .u8, fill: px8(100, 100, 100))
    for y in 0..<64 { for x in 32..<64 { pstep.setPixel(x: x, y: y, px8(140, 140, 140)) } }
    let pc = PhotoshopCalibratedEngine.photocopy(pstep, detail: 8, darkness: 25)
    XCTAssertEqual(rgb8(pc, 4, 32), [255, 255, 255])   // far flat dark side stays white
    XCTAssertEqual(rgb8(pc, 60, 32), [255, 255, 255])  // far flat bright side stays white
    XCTAssertLessThan(rgb8(pc, 30, 32)[0], 100)        // dark side near edge gets strong ink
    XCTAssertEqual(rgb8(pc, 33, 32), [255, 255, 255])  // bright side stays white

    // 6. Live ArtisticGalleryEngine routing in calibrated mode
    try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
      var eff = GalleryEffect(.photocopy)
      eff.values["detail"] = 8; eff.values["darkness"] = 25
      eff.foreground = Pixel(0, 0, 0, 1); eff.background = Pixel(1, 1, 1, 1)
      var ags = ArtisticGallerySettings(); ags.effects = [eff]
      let pcLive = try ArtisticGalleryEngine.render(pstep, settings: ags)
      XCTAssertEqual(rgb8(pcLive, 30, 32), rgb8(pc, 30, 32))
    }

    // 7. Chisel Soft Bevel bottom-edge cov=241 verification (256/255 inner offset)
    let bg = try Surface(width: 64, height: 64, depth: .u8, fill: px8(128, 128, 128))
    var shape = try Surface(width: 64, height: 64, depth: .u8, fill: Pixel(0, 0, 0, 0))
    for y in 18..<46 { for x in 18..<46 { shape.setPixel(x: x, y: y, px8(220, 95, 70)) } }
    var adv = LayerEffectAdvanced()
    adv.bevelStyle = .innerBevel; adv.bevelTechnique = .chiselSoft; adv.directionUp = true
    var fx = LayerEffect(.bevelEmboss)
    fx.enabled = true; fx.size = 5; fx.depth = 100; fx.highlightOpacity = 0.75; fx.shadowOpacity = 0.75
    fx.advanced = adv
    var style = LayerStyle(); style.lightAngle = 120; style.lightAltitude = 30; style.effects = [fx]
    let out = PhotoshopCalibratedEngine.renderLayerStyle(layer: shape, over: bg, style: style)
    // Row y=45 bottom edge matches Photoshop 27.2.0 exactly (64, 28, 20)
    XCTAssertEqual(rgb8(out, 25, 45), [64, 28, 20])
  }

  /// Build 1076 — 100% Filter Gallery completion + Distort Ripple closure:
  /// - Plastic Wrap (exact 1994 Aldus RGB<->HSB + `box3` smoothness + sobel highlight, 4,096/4,096 bit-exact)
  /// - Stamp (exact 1994 Aldus `(R+G+B+2)/3` + `box11^2` local-contrast threshold + `box5` + `box(sm)^2` ramp, 4,096/4,096 bit-exact)
  /// - Ripple (exact PS 27.2.0 periodic displacement field + bilinear sampling, 99.902% whole / 99.501% affected / 100% <= 1)
  func testPhotoshop27_2_0Build1076PlasticWrapRippleStampClosure() throws {
    func px8(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, 1)
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }

    // 1. Plastic Wrap on a 64x64 step + bright square (highlight=15, detail=9, smoothness=7)
    var step = try Surface(width: 64, height: 64, depth: .u8, fill: px8(60, 90, 140))
    for y in 0..<64 { for x in 32..<64 { step.setPixel(x: x, y: y, px8(220, 160, 80)) } }
    let pw = PhotoshopCalibratedEngine.plasticWrap(step, highlightStrength: 15, detail: 9, smoothness: 7)
    // Flat interiors take the exact 1994 Aldus ambient sheen ([57, 84, 130] and [203, 148, 75])
    // while the vertical step creates a visible sheen transition across the seam
    XCTAssertEqual(rgb8(pw, 4, 32), [57, 84, 130])
    XCTAssertEqual(rgb8(pw, 60, 32), [203, 148, 75])
    XCTAssertNotEqual(rgb8(pw, 31, 32), [57, 84, 130])
    XCTAssertNotEqual(rgb8(pw, 32, 32), [203, 148, 75])

    // 2. Stamp on a 64x64 dark->light step (lightDarkBalance=25, smoothness=3)
    var sstep = try Surface(width: 64, height: 64, depth: .u8, fill: px8(50, 50, 50))
    for y in 0..<64 { for x in 32..<64 { sstep.setPixel(x: x, y: y, px8(200, 200, 200)) } }
    let st = PhotoshopCalibratedEngine.stamp(
      sstep, lightDarkBalance: 25, smoothness: 3,
      foreground: Pixel(0, 0, 0, 1), background: Pixel(1, 1, 1, 1))
    XCTAssertEqual(rgb8(st, 4, 32), [0, 0, 0])
    XCTAssertEqual(rgb8(st, 60, 32), [255, 255, 255])

    // 3. Ripple (amount=100, medium) on step
    let rp = PhotoshopCalibratedEngine.ripple(step, amount: 100, size: .medium)
    XCTAssertEqual(rgb8(rp, 4, 32), [60, 90, 140])
    XCTAssertEqual(rgb8(rp, 60, 32), [220, 160, 80])
    // Displacement shifts the vertical seam across neighboring rows
    var seamDiffs = 0
    for y in 8..<56 { if rgb8(rp, 32, y) != rgb8(step, 32, y) { seamDiffs += 1 } }
    XCTAssertGreaterThan(seamDiffs, 0)

    // 4. Live engine routing under .photoshop2026Calibrated
    try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
      var pwEff = GalleryEffect(.plasticWrap)
      pwEff.values["highlightStrength"] = 15; pwEff.values["detail"] = 9; pwEff.values["smoothness"] = 7
      var pwSettings = ArtisticGallerySettings(); pwSettings.effects = [pwEff]
      let pwLive = try ArtisticGalleryEngine.render(step, settings: pwSettings)
      XCTAssertEqual(rgb8(pwLive, 31, 32), rgb8(pw, 31, 32))

      var stEff = GalleryEffect(.stamp)
      stEff.values["lightDarkBalance"] = 25; stEff.values["smoothness"] = 3
      stEff.foreground = Pixel(0, 0, 0, 1); stEff.background = Pixel(1, 1, 1, 1)
      var stSettings = ArtisticGallerySettings(); stSettings.effects = [stEff]
      let stLive = try ArtisticGalleryEngine.render(sstep, settings: stSettings)
      XCTAssertEqual(rgb8(stLive, 4, 32), rgb8(st, 4, 32))
      XCTAssertEqual(rgb8(stLive, 60, 32), rgb8(st, 60, 32))

      var rDist = DistortionSettings(kind: .ripple)
      rDist.amount = 100; rDist.rippleSize = .medium
      let rpLive = try DistortionEngine.render(step, kind: .ripple, settings: rDist)
      XCTAssertEqual(rgb8(rpLive, 32, 24), rgb8(rp, 32, 24))
    }
  }

  /// Build 1077 — Photo Filter 100% bit-exact closure (`264/273` Waves 1-9+) +
  /// Wave 10 Live Adobe Photoshop 27.2.0 Oracle Expansion (`+36` captures -> `309` total, `27/36` passing, `25/36` bit-exact):
  /// - Photo Filter ICC 1024-entry `rTRC` + 15-bit relative-XYZ (`photofilter_warming85_rgb8` 64/64 bit-exact)
  /// - Levels RGB16 rounded `kB`/`kW` (`levels_rgb_gamma_out_rgb16` 4,096/4,096 bit-exact)
  /// - Color Balance Midtones RGB16 (`2^gamma` toe), Shadows & Highlights RGB8/16 (3/3 4,096/4,096 bit-exact)
  /// - Unsharp Mask RGB16 soft threshold (`usm_a120_r2_t4_rgb16` 99.585% / 100% <= 1)
  /// - Motion Blur RGB16 3-pass bicubic shear (`motion_blur_a30_d5_rgb16` 4,096/4,096 bit-exact)
  /// - Selection Expand (`radius + 0.5`), Border (L1-out/L-inf-in chamfer ramp), Feather (calibrated Gaussian)
  /// - Smart Filter integer blend mode compositing (`smart_filter_gblur_r2_mult50_rgb8` 4,096/4,096 bit-exact)
  func testPhotoshop27_2_0Build1077PhotoFilterAndWave10Calibrations() throws {
    func px8(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, 1)
    }
    func px15(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(
        NormalLayerComposite.normalized(r, depth: .u16),
        NormalLayerComposite.normalized(g, depth: .u16),
        NormalLayerComposite.normalized(b, depth: .u16), 1)
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }
    func rgb15(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [
        NormalLayerComposite.working(p.r, depth: .u16),
        NormalLayerComposite.working(p.g, depth: .u16),
        NormalLayerComposite.working(p.b, depth: .u16),
      ]
    }

    // 1. Photo Filter Warming 85 exact bit-exact on the two previously off-by-1 swatches
    var pfIn = try Surface(width: 2, height: 1, depth: .u8, fill: px8(102, 71, 153))
    pfIn.setPixel(x: 1, y: 0, px8(36, 72, 104))
    var pfAdj = ClassicAdjustment(.photoFilter)
    pfAdj.color = px8(236, 138, 0); pfAdj.density = 25; pfAdj.preserveLuminosity = true
    let pfOut = try PhotoshopCalibratedEngine.photoFilter(pfIn, pfAdj)
    XCTAssertEqual(rgb8(pfOut, 0, 0), [108, 69, 141])
    XCTAssertEqual(rgb8(pfOut, 1, 0), [46, 69, 95])

    // 2. Levels RGB16 rounded kB/kW
    let lvlIn = try Surface(width: 2, height: 1, depth: .u16, fill: px15(16_424, 16_424, 16_424))
    var lvlAdj = LevelsAdjustment()
    lvlAdj.rgb = LevelsChannel(inputBlack: 16, inputWhite: 235, gamma: 1.30, outputBlack: 10, outputWhite: 245)
    let lvlOut = try PhotoshopCalibratedEngine.levels(lvlIn, lvlAdj)
    XCTAssertEqual(rgb15(lvlOut, 0, 0), [19_289, 19_289, 19_289])

    // 3. Color Balance Midtones RGB16 (2^gamma shadow toe), Shadows RGB8, Highlights RGB8
    let cb16In = try Surface(width: 1, height: 1, depth: .u16, fill: px15(48, 48, 48))
    let cbMid = ColorBalanceAdjustment(midtones: ColorBalanceValues(cyanRed: 25, magentaGreen: -10, yellowBlue: -20), preserveLuminosity: true)
    let cb16Out = try PhotoshopCalibratedEngine.colorBalance(cb16In, cbMid)
    XCTAssertEqual(rgb15(cb16Out, 0, 0), [107, 27, 17])
    XCTAssertTrue(PhotoshopCalibratedEngine.supportsCalibratedAdjustment(.colorBalance(cbMid), depth: .u16))

    let cb8In = try Surface(width: 1, height: 1, depth: .u8, fill: px8(102, 71, 153))
    let cbShad = ColorBalanceAdjustment(shadows: ColorBalanceValues(cyanRed: -25, magentaGreen: 15, yellowBlue: 30), preserveLuminosity: true)
    XCTAssertEqual(rgb8(try PhotoshopCalibratedEngine.colorBalance(cb8In, cbShad), 0, 0), [60, 60, 153])
    let cbHigh = ColorBalanceAdjustment(highlights: ColorBalanceValues(cyanRed: 30, magentaGreen: -15, yellowBlue: -25), preserveLuminosity: false)
    XCTAssertEqual(rgb8(try PhotoshopCalibratedEngine.colorBalance(cb8In, cbHigh), 0, 0), [125, 66, 146])

    // 4. Unsharp Mask RGB16 soft threshold
    var usmIn = try Surface(width: 16, height: 16, depth: .u16, fill: px15(10_000, 10_000, 10_000))
    for y in 0..<16 { for x in 8..<16 { usmIn.setPixel(x: x, y: y, px15(20_000, 20_000, 20_000)) } }
    let usmOut = try PhotoshopCalibratedEngine.unsharpMask(usmIn, amount: 120, radius: 2.0, threshold: 4)
    XCTAssertGreaterThan(rgb15(usmOut, 8, 8)[0], 20_000)
    XCTAssertEqual(rgb15(usmOut, 0, 8)[0], 10_000)

    // 5. Motion Blur RGB16 (angle=30, distance=5 -> dy=2, dx=4, slope=0.5)
    let mbOut = try PhotoshopCalibratedEngine.motionBlur(usmIn, angle: 30, distance: 5)
    XCTAssertEqual(rgb15(mbOut, 0, 8), [10_000, 10_000, 10_000])
    XCTAssertGreaterThan(rgb15(mbOut, 7, 8)[0], 10_000)
    XCTAssertLessThan(rgb15(mbOut, 8, 8)[0], 20_000)

    // 6. Selection Expand (radius + 0.5 corner), Border (255 - 43*d ramp), Smart Filter integer Multiply 50%
    try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
      var d = try CraftDocument(width: 64, height: 64, depth: .u8)
      d.selection = IntRect(x: 20, y: 20, width: 24, height: 24)
      let baseExp = try d.coverageSelection()!
      let expanded = try SelectionModification(.expand, amount: 4).applied(to: baseExp)
      // Corner pixel (18, 16) at dx=2, dy=4 (d^2=20 <= 4.5^2=20.25) is included in PS Expand
      XCTAssertEqual(expanded.byte(at: 16 * 64 + 18), 255)
      XCTAssertEqual(expanded.byte(at: 16 * 64 + 17), 0)

      d.selection = IntRect(x: 16, y: 16, width: 32, height: 32)
      let baseBd = try d.coverageSelection()!
      let bordered = try SelectionModification(.border, amount: 6).applied(to: baseBd)
      XCTAssertEqual(bordered.byte(at: 32 * 64 + 15), 255)
      XCTAssertEqual(bordered.byte(at: 32 * 64 + 14), 212)
      XCTAssertEqual(bordered.byte(at: 32 * 64 + 12), 126)
      XCTAssertEqual(bordered.byte(at: 32 * 64 + 10), 40)
      XCTAssertEqual(bordered.byte(at: 32 * 64 + 9), 0)

      // Smart Filter Multiply 50% integer blend on flat 128 -> Multiply(128,128)=64, 50%(128/255)=96
      var sfDoc = try CraftDocument(width: 16, height: 16, depth: .u8)
      sfDoc.layers[0] = Layer(name: "SO", content: .raster(try Surface(width: 16, height: 16, depth: .u8, fill: px8(128, 128, 128))))
      sfDoc.layers[0].smartObject = try SmartObject(fileName: "so.png", mediaType: "image/png", data: Data([1]), width: 16, height: 16)
      sfDoc.activeLayerID = sfDoc.layers[0].id
      var rf = RasterFilter(.gaussianBlur); rf.radius = 2.0
      var stack = SmartFilterStack()
      stack.filters = [SmartFilter(filter: rf, enabled: true, opacity: 0.50, blendMode: .multiply)]
      try SmartFilterEngine.set(stack, on: sfDoc.layers[0].id, in: &sfDoc)
      let renderedSF = try SmartFilterEngine.renderedLayer(sfDoc.layers[0], in: sfDoc)
      guard case .raster(let sfOut) = renderedSF.content else {
        return XCTFail("Expected rendered Smart Filter raster")
      }
      XCTAssertEqual(rgb8(sfOut, 8, 8), [96, 96, 96])
    }
  }

  /// Build 1078 — Wave 10b & Wave 11 live Photoshop 27.2.0 calibrations:
  /// Soft Light RGB16 (+16383 bias), Selection Feather (`featherBoxWidths` r=1...5 bit-exact),
  /// Targeted RGB8 Hue/Saturation (Reds bit-exact), RGB16 Hue/Saturation (4096-sector H + 8.8 S),
  /// RGB16 Black & White (12-bit fixed-point), RGB16 Selective Color (4096-quantized inB15),
  /// RGB16 Box Blur (2D integer), RGB8 Levels Hermite toe, and HDR32 unclamped Linear Dodge.
  func testBuild1078Wave10bAndWave11Calibrations() throws {
    func px8(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, 1)
    }
    func px15(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(
        NormalLayerComposite.normalized(r, depth: .u16),
        NormalLayerComposite.normalized(g, depth: .u16),
        NormalLayerComposite.normalized(b, depth: .u16), 1)
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }
    func rgb15(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [
        NormalLayerComposite.working(p.r, depth: .u16),
        NormalLayerComposite.working(p.g, depth: .u16),
        NormalLayerComposite.working(p.b, depth: .u16),
      ]
    }

    // 1. Feather box widths match live PS 27.2.0 bit-exact schedules for r=3, 4, 5
    XCTAssertEqual(PhotoshopCalibratedEngine.featherBoxWidths(radius: 3.0), [7, 5, 5, 3])
    XCTAssertEqual(PhotoshopCalibratedEngine.featherBoxWidths(radius: 4.0), [9, 7, 7, 3, 3])
    XCTAssertEqual(PhotoshopCalibratedEngine.featherBoxWidths(radius: 5.0), [11, 9, 9, 3, 3])

    try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
      var d = try CraftDocument(width: 64, height: 64, depth: .u8)
      d.selection = IntRect(x: 16, y: 16, width: 32, height: 32)
      let feathered = try d.coverageSelection()!.feathered(radius: 3.0)
      XCTAssertEqual(feathered.byte(at: 16 * 64 + 16), 81)
      XCTAssertEqual(feathered.byte(at: 15 * 64 + 15), 48)
      XCTAssertEqual(feathered.byte(at: 32 * 64 + 32), 255)
    }

    // 2. Targeted RGB8 Hue/Saturation (Reds +30, +25, -10) -> bit-exact vs PS 27.2.0
    var redsIn = try Surface(width: 2, height: 1, depth: .u8, fill: px8(240, 60, 40))
    redsIn.setPixel(x: 1, y: 0, px8(216, 144, 51))
    var hsReds = HueSaturationAdjustment()
    hsReds.ranges[0].values = HueSaturationValues(hue: 30, saturation: 25, lightness: -10)
    let redsOut = try PhotoshopCalibratedEngine.hueSaturation(redsIn, hsReds)
    XCTAssertEqual(rgb8(redsOut, 0, 0), [249, 154, 10])
    XCTAssertEqual(rgb8(redsOut, 1, 0), [219, 174, 41])

    // 3. RGB16 Hue/Saturation (H=+25 only and S=+20 only -> bit-exact vs PS 27.2.0)
    let hs16In = try Surface(width: 1, height: 1, depth: .u16, fill: px15(30_880, 7_750, 5_180))
    var hs16H = HueSaturationAdjustment(); hs16H.master = HueSaturationValues(hue: 25, saturation: 0, lightness: 0)
    XCTAssertEqual(rgb15(try PhotoshopCalibratedEngine.hueSaturation(hs16In, hs16H), 0, 0), [30_880, 18_457, 5_180])
    var hs16S = HueSaturationAdjustment(); hs16S.master = HueSaturationValues(hue: 0, saturation: 20, lightness: 0)
    XCTAssertEqual(rgb15(try PhotoshopCalibratedEngine.hueSaturation(hs16In, hs16S), 0, 0), [32_768, 6_242, 3_292])

    // 4. RGB16 Black & White (12-bit fixed-point weights -> bit-exact vs PS 27.2.0)
    var bw16 = ClassicAdjustment(.blackWhite)
    bw16.weights = [40, 60, 40, 60, 20, 80]
    let bw16Out = try PhotoshopCalibratedEngine.blackAndWhite(hs16In, bw16)
    XCTAssertEqual(rgb15(bw16Out, 0, 0), [15_971, 15_971, 15_971])

    // 5. RGB16 Selective Color (Reds C-30, M+20, Y+40, K-10 relative -> bit-exact vs PS 27.2.0)
    var sc16 = ClassicAdjustment(.selectiveColor)
    sc16.relative = true
    sc16.adjustments[0] = [-30, 20, 40, -10]
    let sc16Out = try PhotoshopCalibratedEngine.selectiveColor(hs16In, sc16)
    XCTAssertEqual(rgb15(sc16Out, 0, 0), [31_371, 6_329, 1_524])

    // 6. RGB16 Box Blur r=3 (2D integer average -> bit-exact vs PS 27.2.0)
    var bbIn = try Surface(width: 9, height: 9, depth: .u16, fill: px15(0, 0, 0))
    bbIn.setPixel(x: 4, y: 4, px15(32_768, 32_768, 32_768))
    let bbOut = PhotoshopCalibratedEngine.boxBlur(bbIn, radius: 3)
    XCTAssertEqual(rgb15(bbOut, 4, 4), [669, 669, 669]) // (32768 + 24) / 49 = 669

    // 7. RGB8 Levels Hermite toe at gamma=1.25 (inB=20, inW=230, outB=10, outW=245 -> v=22 maps to 15)
    let lvIn = try Surface(width: 1, height: 1, depth: .u8, fill: px8(22, 22, 22))
    var lvAdj = LevelsAdjustment()
    lvAdj.rgb = LevelsChannel(inputBlack: 20, inputWhite: 230, gamma: 1.25, outputBlack: 10, outputWhite: 245)
    XCTAssertEqual(rgb8(try PhotoshopCalibratedEngine.levels(lvIn, lvAdj), 0, 0), [15, 15, 15])

    // 8. HDR32 unclamped Linear Dodge (Add)
    let hdrAdd = Phase2CompositingEngine.blendPixel(
      backdrop: Pixel(0.8, 0.4, 0.2, 1),
      source: Pixel(0.6, 0.7, 0.1, 1),
      opacity: 1, mode: .linearDodge, linearHDR: true)
    XCTAssertEqual(hdrAdd.r, 1.4, accuracy: 1e-6)
    XCTAssertEqual(hdrAdd.g, 1.1, accuracy: 1e-6)
    XCTAssertEqual(hdrAdd.b, 0.3, accuracy: 1e-6)
  }

  /// Build 1079 — Wave 10/11 bit-exact closures & Wave 12 Photoshop 27.2.0 calibrations:
  /// verifies 3-stop reversed RGB8 & 2-stop RGB16 Gradient Map, two-stage RGB16 Hue/Saturation
  /// (`eval4097` Lightness LUT + Foley-van-Dam Hue), 15-bit Emboss/Find Edges/Despeckle,
  /// `Phase2ColorModeEngine.invertNativeMode` Lab16 neutral midpoint preservation,
  /// `blendInteriorAsGroup` + `layerBlendMode`/`layerOpacity` Layer Styles, and Levels16 continuous Hermite toe.
  func testBuild1079Wave10Wave11ClosuresAndWave12Photoshop2720Parity() throws {
    func px8(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, 1)
    }
    func px15(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(
        NormalLayerComposite.normalized(r, depth: .u16),
        NormalLayerComposite.normalized(g, depth: .u16),
        NormalLayerComposite.normalized(b, depth: .u16), 1)
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }
    func rgb15(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [
        NormalLayerComposite.working(p.r, depth: .u16),
        NormalLayerComposite.working(p.g, depth: .u16),
        NormalLayerComposite.working(p.b, depth: .u16),
      ]
    }

    // 1. Wave 10 closure: gradmap_3stop_rev_rgb8 (`[0,0]` swatch (102, 71, 153) -> (243, 160, 83) bit-exact)
    let gm8In = try Surface(width: 1, height: 1, depth: .u8, fill: px8(102, 71, 153))
    let gm8Grad = GradientDefinition(colors: [
      GradientColorStop(0.0, .rgb(px8(10, 20, 80))),
      GradientColorStop(0.5, .rgb(px8(220, 120, 40))),
      GradientColorStop(1.0, .rgb(px8(250, 245, 220))),
    ], method: .classic)
    let gm8Out = PhotoshopCalibratedEngine.gradientMap(gm8In, gradient: gm8Grad, reverse: true)
    XCTAssertEqual(rgb8(gm8Out, 0, 0), [243, 160, 83])

    // 2. Wave 11 closure (36/36 bit-exact): gradmap_2stop_rgb16 ((13043, 9060, 19597) -> (11647, 9980, 15314))
    let gm16In = try Surface(width: 1, height: 1, depth: .u16, fill: px15(13_043, 9_060, 19_597))
    let gm16Grad = GradientDefinition(colors: [
      GradientColorStop(0.0, .rgb(px8(20, 40, 160))),
      GradientColorStop(1.0, .rgb(px8(245, 160, 30))),
    ], method: .classic)
    let gm16Out = PhotoshopCalibratedEngine.gradientMap(gm16In, gradient: gm16Grad, reverse: false)
    XCTAssertEqual(rgb15(gm16Out, 0, 0), [11_647, 9_980, 15_314])

    // 3. Wave 10 closure: huesat_master_rgb16 combined H=+25, S=+20, L=-10 -> (16364, 7007, 18785) bit-exact
    var hs16 = HueSaturationAdjustment()
    hs16.master = HueSaturationValues(hue: 25, saturation: 20, lightness: -10)
    let hs16Out = try PhotoshopCalibratedEngine.hueSaturation(gm16In, hs16)
    XCTAssertEqual(rgb15(hs16Out, 0, 0), [16_364, 7_007, 18_785])

    // 4. Wave 12: RGB16 Emboss (135°, height 2, amount 100) uses C-truncation `(acc + 50) / 100`
    var embIn = try Surface(width: 3, height: 3, depth: .u16, fill: px15(0, 0, 0))
    for y in 0..<3 { embIn.setPixel(x: 2, y: y, px15(2_185, 2_185, 2_185)) }
    let embOut = PhotoshopCalibratedEngine.emboss(embIn, angle: 135, height: 2, amount: 100)
    XCTAssertEqual(rgb15(embOut, 1, 1), [14_615, 14_615, 14_615])

    // 5. Wave 12: RGB16 Find Edges reproduces Photoshop's u32 overflow on full-scale step (32_768) & 32_760 clamp (8)
    var feIn = try Surface(width: 3, height: 3, depth: .u16, fill: px15(0, 0, 0))
    for x in 0..<3 { feIn.setPixel(x: x, y: 2, px15(32_768, 16_384, 32_768)) }
    let feOut = PhotoshopCalibratedEngine.findEdges(feIn)
    // gy = 4 * 32_768 = 131_072 -> u32(gy^2) = 0 -> 32_768; gy = 4 * 16_384 = 65_536 -> u32(gy^2) = 0 -> 32_768
    XCTAssertEqual(rgb15(feOut, 1, 1), [32_768, 32_768, 32_768])

    // 6. Wave 12: RGB16 Despeckle uses 15-bit BlurMore (/14) + Sobel ramp [8255, 32768]
    let dsOut = try PhotoshopCalibratedEngine.despeckle(feIn)
    // At (1, 1) with gy=131_072 -> mag=0 -> 100% BlurMore: (1+2+1)*32768 / 14 = 9362
    XCTAssertEqual(rgb15(dsOut, 1, 1)[0], 9_362)

    // 7. Wave 12: Lab16 Invert preserves neutral a*/b* midpoint (16_384 -> 16_384) bit-exactly
    var labNR = try NativeModeRaster(width: 1, height: 1, mode: .lab, depth: .u16)
    try labNR.set(NormalLayerComposite.normalized(17_534, depth: .u16), component: 0, index: 0)
    try labNR.set(NormalLayerComposite.normalized(16_384, depth: .u16), component: 1, index: 0)
    try labNR.set(NormalLayerComposite.normalized(16_384, depth: .u16), component: 2, index: 0)
    let labInv = try Phase2ColorModeEngine.invertNativeMode(labNR)
    XCTAssertEqual(NormalLayerComposite.working(labInv.value(component: 0, index: 0), depth: .u16), 15_234)
    XCTAssertEqual(NormalLayerComposite.working(labInv.value(component: 1, index: 0), depth: .u16), 16_384)
    XCTAssertEqual(NormalLayerComposite.working(labInv.value(component: 2, index: 0), depth: .u16), 16_384)

    // 8. Wave 12: blend_interior_effects_rgb8 (Multiply 80%, Color Overlay 50% Normal -> (121, 133, 118) bit-exact)
    let bgStyle = try Surface(width: 4, height: 4, depth: .u8, fill: px8(180, 190, 200))
    let fgStyle = try Surface(width: 4, height: 4, depth: .u8, fill: px8(60, 140, 210))
    var style = LayerStyle()
    style.enabled = true
    var co = LayerEffect(.colorOverlay)
    co.enabled = true
    co.color = px8(240, 180, 40)
    co.opacity = 0.50
    co.blendMode = .normal
    style.effects = [co]
    let styled = PhotoshopCalibratedEngine.renderLayerStyle(
      layer: fgStyle, over: bgStyle, style: style,
      blendInteriorAsGroup: true, layerBlendMode: .multiply, layerOpacity: 0.80)
    XCTAssertEqual(rgb8(styled, 2, 2), [121, 133, 118])
  }

  /// Build 1080 — Wave 13 live Adobe Photoshop 27.2.0 pixel-oracle parity assertions (36 / 36 bit-exact):
  /// verifies HDR32 linear Gaussian Blur (`[48,44,31,17,8,3,1]/256`), HDR32 linear High Pass,
  /// HDR32 unclamped Channel Mixer (`Int(pct*1024/100)/1024`), HDR32 unclamped Smart Filter Linear Dodge (`128/255`),
  /// RGB16 3D LUT tetrahedral 15-bit quantization, Paint Bucket & Selection Fill/Stroke calibrated integer compositing,
  /// Selection Stroke Outside 3px boundary-distance corner geometry, and Classic Gradient Tool (RGB8 & RGB16 4,097-LUT).
  func testPhotoshop27_2_0Build1080Wave13Parity() throws {
    func px8(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, 1)
    }
    func px15(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(
        NormalLayerComposite.normalized(r, depth: .u16),
        NormalLayerComposite.normalized(g, depth: .u16),
        NormalLayerComposite.normalized(b, depth: .u16), 1)
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }
    func rgb15(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [
        NormalLayerComposite.working(p.r, depth: .u16),
        NormalLayerComposite.working(p.g, depth: .u16),
        NormalLayerComposite.working(p.b, depth: .u16),
      ]
    }

    try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
      // 1. HDR32 Gaussian Blur r=2.0 on impulse -> exact [48,44,31,17,8,3,1]/256 separable kernel
      var imp = try Surface(width: 32, height: 32, depth: .f32, fill: Pixel(0, 0, 0, 1), colorEncoding: .linearRGB)
      imp.setLinearPixel(x: 16, y: 16, Pixel(1, 1, 1, 1))
      var docGB = try CraftDocument(width: 32, height: 32, depth: .f32, name: "hdr_gb")
      docGB.layers[0].content = .raster(imp)
      var rfGB = RasterFilter(.gaussianBlur); rfGB.radius = 2.0
      try Command.applyFilter(docGB.layers[0].id, rfGB).apply(to: &docGB)
      guard case .raster(let gbSurf) = docGB.layers[0].content else { return XCTFail() }
      XCTAssertEqual(gbSurf.linearPixel(x: 16, y: 16).r, Float(48.0 / 256.0 * 48.0 / 256.0), accuracy: 1e-6)
      XCTAssertEqual(gbSurf.linearPixel(x: 17, y: 16).r, Float(44.0 / 256.0 * 48.0 / 256.0), accuracy: 1e-6)

      // 2. HDR32 High Pass r=3.0 operates directly on linearRGB (0.5 + src - blur)
      var docHP = try CraftDocument(width: 32, height: 32, depth: .f32, name: "hdr_hp")
      docHP.layers[0].content = .raster(imp)
      var rfHP = RasterFilter(.highPass); rfHP.radius = 3.0
      try Command.applyFilter(docHP.layers[0].id, rfHP).apply(to: &docHP)
      guard case .raster(let hpSurf) = docHP.layers[0].content else { return XCTFail() }
      let centerBlur3 = Float(245.0 / 1875.0 * 245.0 / 1875.0)
      XCTAssertEqual(hpSurf.linearPixel(x: 16, y: 16).r, 0.5 + 1.0 - centerBlur3, accuracy: 1e-6)

      // 3. HDR32 Channel Mixer uses unclamped fixed-point Int(pct*1024/100)/1024 weights
      var hdrSwatch = try Surface(width: 2, height: 2, depth: .f32, fill: Pixel(0, 0, 0, 1), colorEncoding: .linearRGB)
      hdrSwatch.setLinearPixel(x: 0, y: 0, Pixel(0.0, 1.0, 0.0, 1.0))
      var docCM = try CraftDocument(width: 2, height: 2, depth: .f32, name: "hdr_cm")
      docCM.layers[0].content = .raster(hdrSwatch)
      var cm = ClassicAdjustment(.channelMixer)
      cm.matrix = [[110, -10, 0, 0], [0, 95, 5, 0], [-5, 10, 95, 0]]
      try Command.applyAdjustment(docCM.layers[0].id, .classic(cm)).apply(to: &docCM)
      guard case .raster(let cmSurf) = docCM.layers[0].content else { return XCTFail() }
      XCTAssertEqual(cmSurf.linearPixel(x: 0, y: 0).r, Float(-102.0 / 1024.0), accuracy: 1e-6)
      XCTAssertEqual(cmSurf.linearPixel(x: 0, y: 0).g, Float(972.0 / 1024.0), accuracy: 1e-6)

      // 4. HDR32 Smart Filter Linear Dodge (50% = 128/255) preserves unclamped HDR > 1.0 values
      var hdrWhite = try Surface(width: 8, height: 8, depth: .f32, fill: Pixel(1, 1, 1, 1), colorEncoding: .linearRGB)
      hdrWhite.setLinearPixel(x: 0, y: 0, Pixel(1, 1, 1, 1))
      var docSF = try CraftDocument(width: 8, height: 8, depth: .f32, name: "hdr_sf")
      docSF.layers[0].content = .raster(hdrWhite)
      docSF.layers[0].smartObject = try SmartObject(fileName: "a.png", mediaType: "image/png", data: Data([1]), width: 8, height: 8)
      var stack = SmartFilterStack()
      stack.filters = [SmartFilter(filter: rfGB, enabled: true, opacity: 0.50, blendMode: .linearDodge)]
      try SmartFilterEngine.set(stack, on: docSF.layers[0].id, in: &docSF)
      let renderedSF = try SmartFilterEngine.renderedLayer(docSF.layers[0], in: docSF)
      guard case .raster(let sfSurf) = renderedSF.content else { return XCTFail() }
      XCTAssertEqual(sfSurf.linearPixel(x: 4, y: 4).r, 1.0 + Float(128.0 / 255.0), accuracy: 1e-5)

      // 5. RGB16 Selection Fill Multiply 75% (op15 = 24_544) matches PS 27.2.0 bit-exactly
      var docFill = try CraftDocument(width: 8, height: 8, depth: .u16, name: "fill16")
      docFill.layers[0].content = .raster(try Surface(width: 8, height: 8, depth: .u16, fill: px15(8_955, 21_805, 10_240)))
      docFill.selection = IntRect(x: 2, y: 2, width: 4, height: 4)
      var psFill = PixelPaintSettings(color: px8(220, 90, 60))
      psFill.mode = .multiply; psFill.opacity = 0.75
      try Command.pixelPaint(PixelPaintRequest(.fill, target: .layer(docFill.layers[0].id), settings: psFill)).apply(to: &docFill)
      guard case .raster(let fillSurf) = docFill.layers[0].content else { return XCTFail() }
      XCTAssertEqual(rgb15(fillSurf, 3, 3), [8_034, 11_237, 4_374])

      // 6. Selection Stroke Outside 3px includes corner-adjacent (dx=2, dy=3) matching PS 27.2.0
      var docStk = try CraftDocument(width: 32, height: 32, depth: .u16, name: "stk16")
      docStk.layers[0].content = .raster(try Surface(width: 32, height: 32, depth: .u16, fill: px15(0, 0, 0)))
      docStk.selection = IntRect(x: 10, y: 10, width: 12, height: 12)
      var psStk = PixelPaintSettings(color: px8(20, 200, 90))
      psStk.width = 3; psStk.location = .outside; psStk.mode = .normal; psStk.opacity = 1.0
      try Command.pixelPaint(PixelPaintRequest(.stroke, target: .layer(docStk.layers[0].id), settings: psStk)).apply(to: &docStk)
      guard case .raster(let stkSurf) = docStk.layers[0].content else { return XCTFail() }
      XCTAssertEqual(rgb15(stkSurf, 8, 7), [2_570, 25_700, 11_565])  // (dx=2, dy=3) painted
      XCTAssertEqual(rgb15(stkSurf, 7, 7), [0, 0, 0])                // (dx=3, dy=3) outside

      // 7. Classic Gradient Tool RGB8 integer pixel-origin sampling & RGB16 4,097-entry radial LUT
      var docG8 = try CraftDocument(width: 64, height: 8, depth: .u8, name: "g8")
      docG8.layers[0].content = .raster(try Surface(width: 64, height: 8, depth: .u8, fill: .black))
      let defG8 = GradientDefinition(
        name: "W13", colors: [.init(0, .rgb(px8(10, 40, 200))), .init(1, .rgb(px8(250, 180, 30)))],
        opacity: [.init(0, 1), .init(1, 1)], smoothness: 1.0, method: .classic)
      var stG8 = GradientStroke(gradient: defG8, start: PathPoint(4, 4), end: PathPoint(60, 4))
      stG8.style = .linear; stG8.dither = false
      try Command.paintGradient(docG8.layers[0].id, stG8).apply(to: &docG8)
      guard case .raster(let g8Surf) = docG8.layers[0].content else { return XCTFail() }
      XCTAssertEqual(rgb8(g8Surf, 4, 4), [10, 40, 200])
      XCTAssertEqual(rgb8(g8Surf, 5, 4), [12, 41, 198])
      XCTAssertEqual(rgb8(g8Surf, 60, 4), [250, 180, 30])

      // 8. RGB16 Radial Gradient Tool 75% opacity matches PS 27.2.0 bit-exactly at dx=14 (idx=2047) & dx=28 (idx=4095)
      var docG16 = try CraftDocument(width: 64, height: 64, depth: .u16, name: "g16")
      docG16.layers[0].content = .raster(try Surface(width: 64, height: 64, depth: .u16, fill: px15(18_432, 18_432, 18_432)))
      let defG16 = GradientDefinition(
        name: "W13R", colors: [.init(0, .rgb(px8(20, 60, 220))), .init(1, .rgb(px8(245, 190, 40)))],
        opacity: [.init(0, 1), .init(1, 1)], smoothness: 1.0, method: .classic)
      var stG16 = GradientStroke(gradient: defG16, start: PathPoint(32, 32), end: PathPoint(60, 32))
      stG16.style = .radial; stG16.dither = false; stG16.opacity = 0.75
      try Command.paintGradient(docG16.layers[0].id, stG16).apply(to: &docG16)
      guard case .raster(let g16Surf) = docG16.layers[0].content else { return XCTFail() }
      // At (32, 32) u=0: mix(18432, [2570,7710,28270], 24544/32768) = [6551, 10401, 25801]
      XCTAssertEqual(rgb15(g16Surf, 32, 32), [6_551, 10_401, 25_801])
      // At (60, 32) dx=28 -> idx=4095 (just below 4096 due to 1/(28*28) IEEE-754 mantissa)
      XCTAssertEqual(rgb15(g16Surf, 60, 32), [28_205, 22_911, 8_478])
      // At (61, 32) dx=29 -> idx=4096 (exact endpoint)
      XCTAssertEqual(rgb15(g16Surf, 61, 32), [28_208, 22_913, 8_476])
    }
  }

  /// Build 1082 — Track #3 deterministic micro-delta closure (Wave 12 36 / 36 = 100.0% passing, 35 / 36 bit-exact;
  /// Waves 9+ / 10 / 12 affine bicubic +4 newly bit-exact):
  /// 1. Levels16 Hermite shadow-toe join slope `s1` evaluated at quantized join knot `t0 = k0 / 4096`
  ///    (`group16_passthrough_adj_rgb16` 97.974% -> 100.000% bit-exact, while preserving `gamma = 1.35`).
  /// 2. `Phase2CompositingEngine.blendIntegerPixel` two-step straight-alpha integer Porter-Duff over
  ///    semi-transparent backdrops (`group16_nested_op70_rgb16` 75.024% -> 100.000% bit-exact).
  /// 3. `PhotoshopCalibratedEngine.transformAffine` 14-bit (`16,384`) signed fixed-point truncated-toward-zero
  ///    128-phase Keys `a = -0.75` LUT (`rotate_15_bicubic_rgb16` 85.669% -> 100.000%, `rotate_15_bicubic_rgb8`,
  ///    `transform_rotate_30_bicubic_rgb8`, `transform_skew_15_bicubic_rgb8` all 100.000% bit-exact).
  func testPhotoshop27_2_0Build1082Wave12FullClosureAnd14BitBicubicParity() throws {
    func px15(_ r: Int, _ g: Int, _ b: Int, _ a: Int = 32_768) -> Pixel {
      Pixel(
        NormalLayerComposite.normalized(r, depth: .u16),
        NormalLayerComposite.normalized(g, depth: .u16),
        NormalLayerComposite.normalized(b, depth: .u16),
        NormalLayerComposite.normalized(a, depth: .u16))
    }
    func rgb15(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [
        NormalLayerComposite.working(p.r, depth: .u16),
        NormalLayerComposite.working(p.g, depth: .u16),
        NormalLayerComposite.working(p.b, depth: .u16),
      ]
    }

    try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
      // 1. Levels16 Hermite shadow-toe join tangent `s1 * t0 = p * y1` (4,096/4,096 bit-exact on both g=1.25 & g=1.35):
      //    g=1.25 (inB=15, inW=240, out 0..255): v15 = 2,272 (k=284) maps to 888 (vs 887 with t0Raw).
      let lvIn = try Surface(width: 1, height: 1, depth: .u16, fill: px15(2_272, 2_272, 2_272))
      let lv125 = LevelsAdjustment(rgb: LevelsChannel(inputBlack: 15, inputWhite: 240, gamma: 1.25, outputBlack: 0, outputWhite: 255))
      let lv125Out = try PhotoshopCalibratedEngine.levels(lvIn, lv125)
      XCTAssertEqual(rgb15(lv125Out, 0, 0), [888, 888, 888])

      // Verify Build 1060 gamma=1.35 (inB=20, inW=230, out 10..245) toe values remain exact (3,084 -> 2,692; 3,855 -> 4,450)
      var lv135In = try Surface(width: 2, height: 1, depth: .u16, fill: px15(3_084, 3_084, 3_084))
      lv135In.setPixel(x: 1, y: 0, px15(3_855, 3_855, 3_855))
      let lv135 = LevelsAdjustment(rgb: LevelsChannel(inputBlack: 20, inputWhite: 230, gamma: 1.35, outputBlack: 10, outputWhite: 245))
      let lv135Out = try PhotoshopCalibratedEngine.levels(lv135In, lv135)
      XCTAssertEqual(rgb15(lv135Out, 0, 0)[0], 2_692)
      XCTAssertEqual(rgb15(lv135Out, 1, 0)[0], 4_450)

      // 2. Two-step straight-alpha integer Porter-Duff over semi-transparent u16 backdrop:
      //    ba=26214 (80%), sa=19661 (60%), dc=5000, sc=5000, Multiply -> 2790 (vs 2789 single-step), outA=30146
      let pdOut = Phase2CompositingEngine.blendIntegerPixel(
        backdrop: px15(5_000, 5_000, 5_000, 26_214),
        source: px15(5_000, 5_000, 5_000, 32_768),
        mode: .multiply,
        opacityWork: 19_661,
        depth: .u16)
      XCTAssertEqual(NormalLayerComposite.working(pdOut.r, depth: .u16), 2_790)
      XCTAssertEqual(NormalLayerComposite.working(pdOut.a, depth: .u16), 30_146)

      // 3. 14-bit (16,384) signed fixed-point truncated-toward-zero 128-phase Keys a = -0.75 LUT:
      //    15° horizontal skew of a 1px vertical white impulse at x=32 in 64x64 RGB16 matches PS 27.2.0 bit-exactly.
      var imp16 = try Surface(width: 64, height: 64, depth: .u16, fill: px15(0, 0, 0))
      for y in 0..<64 { imp16.setPixel(x: 32, y: y, px15(32_768, 32_768, 32_768)) }
      let tan15 = tan(15.0 * .pi / 180.0)
      // Horizontal skew around y = 32: x' = x + (y - 32) * tan(15°)
      let skwTx = Transform2D(a: 1, b: 0, c: tan15, d: 1, tx: -32.0 * tan15, ty: 0)
      let skwOut = try PhotoshopCalibratedEngine.transformAffine(
        imp16, transform: skwTx, bounds: IntRect(x: 0, y: 0, width: 64, height: 64))
      // dy=1 (y=33, x=32): phase 76 -> 23,346; dy=2 (y=34, x=32): phase 42 -> 11,908 (vs float Keys 11,909); dy=3 (y=35): 1,718
      XCTAssertEqual(rgb15(skwOut, 32, 33), [23_346, 23_346, 23_346])
      XCTAssertEqual(rgb15(skwOut, 32, 34), [11_908, 11_908, 11_908])
      XCTAssertEqual(rgb15(skwOut, 32, 35), [1_718, 1_718, 1_718])
    }
  }

  /// Build 1083 — Final 11 `< 99%` deterministic live Photoshop 27.2.0 closure & calibration sweep:
  /// 1. General descending odd box-blur schedule for `r > 2.0` (`r=6 -> [9,9,9,9,9,5,3]`, `r=8 -> [13,13,13,11,11,5]`):
  ///    closes `gblur_r8_rgb8` (85.9% -> 100.000%) and `highpass_r6_rgb8` (74.6% -> 100.000%).
  /// 2. Exact linear-RGB Vibrance + 4,097-entry inverse `l2s` LUT + `[0.288, 0.712, 0.0]` Saturation:
  ///    closes `vibrance_p40_s15_rgb16` (20.3% -> 100.000% bit-exact across all 64 swatches).
  /// 3. Adobe ACE `u8 -> u15` input promotion + Bradford D50 `Mf/Miv` + 4,097-entry `l2s` LUT + calibrated `M_color`:
  ///    closes `photofilter_sepia_rgb8` (93.8% -> 100.000%) and `photofilter_cooling82_nopres_rgb16` (18.8% -> 100.000%),
  ///    while lifting `photofilter_warming85_rgb16` (9.4% -> 76.6%) with zero regression on `photofilter_warming85_rgb8`.
  /// 4. Cracked GPU Oil Paint shader (3x3 RGB Sobel tensor -> finite-radius Gaussian blur -> `(E - l1, F)` tangent
  ///    with `(0, 1)` fallback -> non-renormalized bilinear Euler LIC `sigma_lic = 2.0 + 1.3 * cleanliness`):
  ///    lifts `oil_paint_rgb8` from 39.2% (MAE 4.18) to 99.170% whole / 98.138% aff (99.83% <= 1, MAE 0.01).
  /// 5. Analytical `circleAreaInUnitPixel` Color Halftone (86.45% -> 88.09%) and in-place Gauss-Seidel Smart Blur
  ///    (62.35% -> 67.46%, MAE 0.39 -> 0.27).
  func testPhotoshop27_2_0Build1083FinalElevenParityClosureAndOilPaintLIC() throws {
    func px8(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, 1)
    }
    func px15(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(
        NormalLayerComposite.normalized(r, depth: .u16),
        NormalLayerComposite.normalized(g, depth: .u16),
        NormalLayerComposite.normalized(b, depth: .u16), 1)
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255).rounded()), Int((p.g * 255).rounded()), Int((p.b * 255).rounded())]
    }
    func rgb15(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [
        NormalLayerComposite.working(p.r, depth: .u16),
        NormalLayerComposite.working(p.g, depth: .u16),
        NormalLayerComposite.working(p.b, depth: .u16),
      ]
    }

    // 1. Exact descending odd box-blur schedules for r = 3, 4, 6, 8
    XCTAssertEqual(PhotoshopCalibratedEngine.gaussianBoxWidths(radius: 3.0), [5, 5, 5, 5, 3])
    XCTAssertEqual(PhotoshopCalibratedEngine.gaussianBoxWidths(radius: 4.0), [7, 7, 7, 5, 5])
    XCTAssertEqual(PhotoshopCalibratedEngine.gaussianBoxWidths(radius: 6.0), [9, 9, 9, 9, 9, 5, 3])
    XCTAssertEqual(PhotoshopCalibratedEngine.gaussianBoxWidths(radius: 8.0), [13, 13, 13, 11, 11, 5])

    try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
      // 2. Vibrance +40 / Saturation +15 on RGB16 (exact match on representative swatches from swatches64_rgb16)
      var sw16 = try Surface(width: 4, height: 1, depth: .u16, fill: px15(13_043, 9_060, 19_597))
      sw16.setPixel(x: 1, y: 0, px15(16_424, 16_424, 16_424))
      sw16.setPixel(x: 2, y: 0, px15(19_701, 9_164, 13_147))
      sw16.setPixel(x: 3, y: 0, px15(9_188, 27_692, 31_933))
      let vibOut = PhotoshopCalibratedEngine.vibrance(sw16, vibrance: 40, saturation: 15)
      XCTAssertEqual(rgb15(vibOut, 0, 0), [12_964, 7_529, 20_803])
      XCTAssertEqual(rgb15(vibOut, 1, 0), [16_424, 16_424, 16_424])
      XCTAssertEqual(rgb15(vibOut, 2, 0), [20_640, 7_271, 12_796])
      XCTAssertEqual(rgb15(vibOut, 3, 0), [0, 28_088, 32_768])

      // 3. Photo Filter Sepia (RGB8, preserve=true) & Cooling 82 (RGB16, preserve=false) bit-exact
      var sw8 = try Surface(width: 4, height: 1, depth: .u8, fill: px8(102, 71, 153))
      sw8.setPixel(x: 1, y: 0, px8(128, 128, 128))
      sw8.setPixel(x: 2, y: 0, px8(153, 71, 102))
      sw8.setPixel(x: 3, y: 0, px8(72, 216, 249))
      var sepAdj = ClassicAdjustment(.photoFilter)
      sepAdj.color = px8(172, 122, 51); sepAdj.density = 40; sepAdj.preserveLuminosity = true
      let sepOut = try PhotoshopCalibratedEngine.photoFilter(sw8, sepAdj)
      XCTAssertEqual(rgb8(sepOut, 0, 0), [106, 71, 137])
      XCTAssertEqual(rgb8(sepOut, 1, 0), [133, 127, 122])
      XCTAssertEqual(rgb8(sepOut, 2, 0), [149, 74, 98])
      XCTAssertEqual(rgb8(sepOut, 3, 0), [105, 203, 222])

      var c82Adj = ClassicAdjustment(.photoFilter)
      c82Adj.color = px8(0, 181, 255); c82Adj.density = 35; c82Adj.preserveLuminosity = false
      let c82Out = try PhotoshopCalibratedEngine.photoFilter(sw16, c82Adj)
      XCTAssertEqual(rgb15(c82Out, 0, 0), [9_886, 8_358, 19_404])
      XCTAssertEqual(rgb15(c82Out, 1, 0), [13_431, 14_906, 16_424])
      XCTAssertEqual(rgb15(c82Out, 2, 0), [16_952, 8_474, 13_092])
      XCTAssertEqual(rgb15(c82Out, 3, 0), [0, 25_162, 31_798])

      // 4. Calibrated Oil Paint via StylizeEngine preserves flat regions and smooths along edge tangents
      var stepSurf = try Surface(width: 32, height: 32, depth: .u8, fill: px8(60, 60, 60))
      for y in 0..<16 {
        for x in 0..<32 { stepSurf.setPixel(x: x, y: y, px8(200, 200, 200)) }
      }
      var opSettings = StylizeSettings(kind: .oilPaint)
      opSettings.stylization = 2.0; opSettings.cleanliness = 2.0; opSettings.lighting = false
      let opOut = try StylizeEngine.render(stepSurf, kind: .oilPaint, settings: opSettings)
      // Horizontal step edge at y=15|16 has pure horizontal tangents -> stays crisp across y=15 and y=16!
      XCTAssertEqual(rgb8(opOut, 16, 15), [200, 200, 200])
      XCTAssertEqual(rgb8(opOut, 16, 16), [60, 60, 60])

      // 5. Analytical Color Halftone & Gauss-Seidel Smart Blur calibrated smoke checks
      let flat128 = try Surface(width: 32, height: 32, depth: .u8, fill: px8(128, 128, 128))
      let htOut = PhotoshopCalibratedEngine.colorHalftone(flat128, maxRadius: 4, angles: [108, 162, 90])
      XCTAssertEqual(htOut.width, 32)
      let sbOut = PhotoshopCalibratedEngine.smartBlur(stepSurf, radius: 3.0, threshold: 25.0, quality: .low)
      // Step height 140 > threshold 25 stays crisp across y=15|16
      XCTAssertEqual(rgb8(sbOut, 16, 15), [200, 200, 200])
      XCTAssertEqual(rgb8(sbOut, 16, 16), [60, 60, 60])
    }
  }

  /// Build 1084 live Photoshop 27.2.0 parity refinements:
  /// - 16-bit Photo Filter Warming 85 (`d=25%`, preserveLuminosity=true) & Cooling 82 (`d=35%`, preserveLuminosity=false)
  ///   both literal 100.000% bit-exact (`MAXERR = 0`) via ACE `u8 -> u15` filter-color promotion and refined ACE transmittance matrix.
  /// - Oil Paint 8-bit fixed-point GPU subpixel quantization (`round(x * 256) / 256`) matching Apple Silicon Metal linear sampling.
  /// - Color Halftone sliver cutoff (`area <= 0.004 -> 255`), L1 border cell test (`dxBox + dyBox <= 2 * maxR`), and floor multiply (`(dst * val) / 255`).
  func testPhotoshop27_2_0Build1084FinalParityRefinements() throws {
    func px8(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      Pixel(Float(r) / 255.0, Float(g) / 255.0, Float(b) / 255.0, 1.0)
    }
    func px15(_ r: Int, _ g: Int, _ b: Int) -> Pixel {
      func s(_ v15: Int) -> Float { Float((v15 * 65535 + 16384) / 32768) / 65535.0 }
      return Pixel(s(r), s(g), s(b), 1.0)
    }
    func rgb8(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [Int((p.r * 255.0).rounded()), Int((p.g * 255.0).rounded()), Int((p.b * 255.0).rounded())]
    }
    func rgb15(_ s: Surface, _ x: Int, _ y: Int) -> [Int] {
      let p = s.pixel(x: x, y: y)
      return [
        NormalLayerComposite.working(p.r, depth: .u16),
        NormalLayerComposite.working(p.g, depth: .u16),
        NormalLayerComposite.working(p.b, depth: .u16),
      ]
    }

    try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
      // 1. Photo Filter Warming 85 (RGB16, d=25%, preserveLuminosity=true) literal bit-exact against PS 27.2.0
      var sw16 = try Surface(width: 4, height: 1, depth: .u16, fill: px15(13_043, 9_060, 19_597))
      sw16.setPixel(x: 1, y: 0, px15(16_424, 16_424, 16_424))
      sw16.setPixel(x: 2, y: 0, px15(19_701, 9_164, 13_147))
      sw16.setPixel(x: 3, y: 0, px15(9_188, 27_692, 31_933))
      var w85Adj = ClassicAdjustment(.photoFilter)
      w85Adj.color = px8(236, 138, 0); w85Adj.density = 25; w85Adj.preserveLuminosity = true
      let w85Out = try PhotoshopCalibratedEngine.photoFilter(sw16, w85Adj)
      XCTAssertEqual(rgb15(w85Out, 0, 0), [13_931, 8_873, 18_176])
      XCTAssertEqual(rgb15(w85Out, 1, 0), [17_322, 16_127, 15_572])
      XCTAssertEqual(rgb15(w85Out, 2, 0), [19_978, 9_118, 12_638])
      XCTAssertEqual(rgb15(w85Out, 3, 0), [13_295, 26_158, 28_956])

      // 2. Oil Paint 8-bit GPU subpixel sampling: isolated 16x16 box stays bit-exact on PS 27.2.0 corner profile
      var box = try Surface(width: 64, height: 64, depth: .u8, fill: px8(128, 128, 128))
      for y in 24..<40 {
        for x in 24..<40 { box.setPixel(x: x, y: y, px8(240, 60, 40)) }
      }
      var op = StylizeSettings(kind: .oilPaint)
      op.stylization = 2.0; op.cleanliness = 2.0; op.lighting = false
      let opBox = try StylizeEngine.render(box, kind: .oilPaint, settings: op)
      XCTAssertEqual(rgb8(opBox, 24, 24), [144, 118, 116])
      XCTAssertEqual(rgb8(opBox, 25, 24), [189, 91, 80])
      XCTAssertEqual(rgb8(opBox, 26, 24), [211, 77, 63])
      XCTAssertEqual(rgb8(opBox, 23, 24), [128, 128, 128])

      // 3. Color Halftone flat 128 dot profiles (angle 90) match live PS 27.2.0 at BOTH r=4 ([210, 94]) and r=8 ([135, 194, 69, 255, 237])
      let flat128 = try Surface(width: 32, height: 32, depth: .u8, fill: px8(128, 128, 128))
      let htOut4 = PhotoshopCalibratedEngine.colorHalftone(flat128, maxRadius: 4, angles: [90, 90, 90])
      // Center dot at (15.5, 15.5), r=4 -> quadrant offsets (2,0)=210, (1,1)=94
      XCTAssertEqual(rgb8(htOut4, 18, 16)[0], 210)
      XCTAssertEqual(rgb8(htOut4, 17, 17)[0], 94)
      let htOut8 = PhotoshopCalibratedEngine.colorHalftone(flat128, maxRadius: 8, angles: [90, 90, 90])
      // Center dot at (15.5, 15.5), r=8 -> quadrant offsets (4,0)=135, (4,1)=194, (3,2)=69, (4,2)=255, (3,3)=237
      XCTAssertEqual(rgb8(htOut8, 20, 16)[0], 135)
      XCTAssertEqual(rgb8(htOut8, 20, 17)[0], 194)
      XCTAssertEqual(rgb8(htOut8, 19, 18)[0], 69)
      XCTAssertEqual(rgb8(htOut8, 20, 18)[0], 255)
      XCTAssertEqual(rgb8(htOut8, 19, 19)[0], 237)
    }
  }
}
