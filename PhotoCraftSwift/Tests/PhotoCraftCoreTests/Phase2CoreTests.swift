import Foundation
import XCTest
@testable import PhotoCraftCore

final class Phase2CoreTests: XCTestCase {
  // MARK: - Step 1043: RGB16 & Linear RGB32 HDR + Paged LayerMatting / Trap / Fade / BrightnessContrast

  func testHDRLinearRGB32MattingAndBrightnessContrastPreserveUnclampedValues() throws {
    var doc = try CraftDocument(width: 16, height: 16, depth: .f32, name: "HDRMatting")
    var surf = try Surface(width: 16, height: 16, depth: .f32, fill: .clear, colorEncoding: .linearRGB)
    // Super-white HDR pixel (> 1.0) at 50% alpha
    surf.setLinearPixel(x: 8, y: 8, Pixel(1.5, 0.8, 0.2, 0.5))
    surf.setLinearPixel(x: 9, y: 8, Pixel(3.0, 1.2, 0.4, 1.0))
    doc.layers[0].content = .raster(surf)
    let id = doc.layers[0].id

    // Remove Black Matte should divide by 0.5 -> 3.0 without clamping to 1.0!
    let matteCmd = try LayerMatting.prepareRemoveMatte(doc, layerID: id, white: false)
    var afterMatte = doc
    try matteCmd.apply(to: &afterMatte)
    if case .raster(let out) = afterMatte.layers[0].content {
      XCTAssertEqual(out.colorEncoding, .linearRGB)
      XCTAssertGreaterThan(out.linearPixel(x: 8, y: 8).r, 2.5)
    } else { XCTFail() }

    // Brightness/Contrast in HDR preserves values > 1.0
    let bcCmd = try LayerMatting.prepareBrightnessContrast(doc, layerID: id, brightness: 0.2, contrast: 1.2)
    var afterBC = doc
    try bcCmd.apply(to: &afterBC)
    if case .raster(let out) = afterBC.layers[0].content {
      XCTAssertGreaterThan(out.linearPixel(x: 9, y: 8).r, 3.0)
    } else { XCTFail() }

    // Fade in linear RGB32 preserves HDR range
    let fadeCmd = try LayerMatting.prepareFade(previous: doc, current: afterBC, opacity: 0.5, mode: .normal)
    var faded = afterBC
    try fadeCmd.apply(to: &faded)
    if case .raster(let out) = faded.layers[0].content {
      XCTAssertGreaterThan(out.linearPixel(x: 9, y: 8).r, 3.0)
    } else { XCTFail() }
  }

  func testPaged300kMattingCropSelectionAndMeasurement() throws {
    // 300,000 x 300,000 sparse/paged surface (0 dense allocation!)
    var paged = try Surface(width: 300_000, height: 300_000, depth: .u8, fill: .clear)
    paged.setPixel(x: 100, y: 100, Pixel(0.5, 0.25, 0.1, 0.5))
    paged.setPixel(x: 101, y: 100, Pixel(1.0, 0.5, 0.2, 1.0))
    XCTAssertTrue(paged.isPagedSurface)

    var doc = try CraftDocument(width: 300_000, height: 300_000, depth: .u8, name: "Huge300k")
    doc.layers[0].content = .raster(paged)
    let id = doc.layers[0].id

    // Matting succeeds on 300k x 300k paged layer!
    let cmd = try LayerMatting.prepareRemoveMatte(doc, layerID: id, white: false)
    var next = doc
    try cmd.apply(to: &next)
    if case .raster(let out) = next.layers[0].content {
      XCTAssertGreaterThan(out.pixel(x: 100, y: 100).r, 0.9)
    } else { XCTFail() }

    // Paged slice crop reads only intersecting tiles
    let cropped = try Phase2PagedEngine.cropPagedSurface(paged, to: IntRect(x: 96, y: 96, width: 16, height: 16))
    XCTAssertEqual(cropped.width, 16)
    XCTAssertEqual(cropped.height, 16)
    XCTAssertGreaterThan(cropped.pixel(x: 5, y: 4).r, 0.95)

    // Paged measurement streams populated tiles without OOM
    let rec = try Phase2PagedEngine.measureDocument(doc, scale: MeasurementScale())
    XCTAssertEqual(rec.areaPixels, 2)
  }

  // MARK: - Step 1044–1045: Linear RGB32 Perspective Crop, Color Sampler, History Brush & AI Filters

  func testHDRLinearPerspectiveCropColorSamplerAndAIFilters() throws {
    var hdr = try Surface(width: 24, height: 24, depth: .f32, fill: .clear, colorEncoding: .linearRGB)
    for y in 0..<24 {
      for x in 0..<24 {
        hdr.setLinearPixel(x: x, y: y, Pixel(2.4, 1.2, 0.6, 1.0))
      }
    }
    let quad = PerspectiveCropQuad.fromRect(IntRect(x: 4, y: 4, width: 16, height: 16))
    let rectBicubic = try PerspectiveCropEngine.rectifySurface(hdr, quad: quad, resampling: .bicubic)
    XCTAssertEqual(rectBicubic.colorEncoding, .linearRGB)
    XCTAssertEqual(rectBicubic.linearPixel(x: 8, y: 8).r, 2.4, accuracy: 0.05)

    // Color Sampler reports 16-bit (0..32768) and unclamped HDR floats
    let readout = ColorSamplerEngine.sample(in: hdr, at: 12, y: 12, sampleSize: 3)
    XCTAssertEqual(readout.rFloat, 2.4, accuracy: 0.01)
    XCTAssertEqual(readout.r16, 32768)

    // AI Denoise & AI Sharpen preserve linear RGB32 HDR values > 1.0
    hdr.setLinearPixel(x: 12, y: 12, Pixel(2.6, 1.2, 0.6, 1.0))
    let denoised = try LocalAIFilterEngine.applyAIDenoise(hdr, settings: AIDenoiseSettings(strength: 0.6, preserveDetails: 0.5, colorNoiseReduction: 0.5))
    XCTAssertGreaterThan(denoised.linearPixel(x: 12, y: 12).r, 2.0)

    let sharpened = try LocalAIFilterEngine.applyAISharpen(hdr, settings: AISharpenSettings(amount: 0.8, radius: 1.0, suppressNoise: 0.1))
    XCTAssertGreaterThan(sharpened.linearPixel(x: 12, y: 12).r, 2.0)
  }

  // MARK: - Step 1046: Multi-Mode Native Pixel Engine (CMYK, Lab, Grayscale, Multichannel, Duotone, Indexed, Bitmap)

  func testMultiModeNativeColorSamplingRectifyHistoryDenoiseAndSharpen() throws {
    // 1. CMYK 16-bit NativeModeRaster
    var cmyk = try NativeModeRaster(width: 16, height: 16, mode: .cmyk, depth: .u16)
    for i in 0..<(16 * 16) {
      try cmyk.set(0.2, component: 0, index: i) // C
      try cmyk.set(0.6, component: 1, index: i) // M
      try cmyk.set(0.8, component: 2, index: i) // Y
      try cmyk.set(0.1, component: 3, index: i) // K
      try cmyk.set(1.0, component: 4, index: i) // A
    }
    var doc = try CraftDocument(width: 16, height: 16, depth: .u16, name: "CMYK")
    doc.modeDescriptor = try DocumentModeDescriptor(mode: .cmyk, depth: .u16)
    doc.layers[0].nativeMode = cmyk
    doc.layers[0].content = .raster(try cmyk.surface())

    let sample = Phase2ColorModeEngine.sample(in: doc, at: 8, y: 8)
    XCTAssertEqual(sample.mode, .cmyk)
    XCTAssertEqual(sample.channels["Cyan"] ?? -1, 20.0, accuracy: 0.5)
    XCTAssertEqual(sample.channels["Yellow"] ?? -1, 80.0, accuracy: 0.5)

    // Direct CMYK perspective rectification preserves mode and depth
    let quad = PerspectiveCropQuad.fromRect(IntRect(x: 2, y: 2, width: 12, height: 12))
    let rectCMYK = try Phase2ColorModeEngine.rectifyNativeMode(cmyk, quad: quad)
    XCTAssertEqual(rectCMYK.mode, .cmyk)
    XCTAssertEqual(rectCMYK.depth, .u16)
    XCTAssertEqual(rectCMYK.width, 12)
    XCTAssertEqual(rectCMYK.value(component: 2, index: 6 * 12 + 6), 0.8, accuracy: 0.02)

    // Lab L*-only sharpen leaves a* and b* completely untouched!
    var lab = try NativeModeRaster(width: 12, height: 12, mode: .lab, depth: .u8)
    for i in 0..<(12 * 12) {
      try lab.set(0.5, component: 0, index: i)
      try lab.set(0.7, component: 1, index: i)
      try lab.set(0.3, component: 2, index: i)
      try lab.set(1.0, component: 3, index: i)
    }
    try lab.set(0.85, component: 0, index: 6 * 12 + 6)
    let sharpLab = try Phase2ColorModeEngine.sharpenNativeMode(lab, settings: AISharpenSettings(amount: 0.8, radius: 1.0, suppressNoise: 0))
    XCTAssertEqual(sharpLab.value(component: 1, index: 6 * 12 + 6), lab.value(component: 1, index: 6 * 12 + 6), accuracy: 1e-4)
    XCTAssertEqual(sharpLab.value(component: 2, index: 6 * 12 + 6), lab.value(component: 2, index: 6 * 12 + 6), accuracy: 1e-4)

    let denoisedLab = try Phase2ColorModeEngine.denoiseNativeMode(lab, settings: AIDenoiseSettings(strength: 0.7, preserveDetails: 0.4, colorNoiseReduction: 0.5))
    XCTAssertLessThan(denoisedLab.value(component: 0, index: 6 * 12 + 6), 0.85)

    // Native CMYK History Brush restores original cyan plate
    var modifiedCMYK = cmyk
    for i in 0..<(16 * 16) { try modifiedCMYK.set(0.9, component: 0, index: i) }
    var modDoc = doc
    modDoc.layers[0].nativeMode = modifiedCMYK
    var brush = Brush(); brush.size = 10; brush.hardness = 1; brush.opacity = 1
    let restoredDoc = try Phase2ColorModeEngine.paintNativeModeHistoryStroke(
      onto: modDoc, layerID: doc.layers[0].id, sourceDocument: doc,
      points: [StrokePoint(x: 8, y: 8, pressure: 1)], brush: brush)
    let restoredCyan = try XCTUnwrap(restoredDoc.layers[0].nativeMode).value(component: 0, index: 8 * 16 + 8)
    XCTAssertEqual(restoredCyan, 0.2, accuracy: 0.03)
  }

  // MARK: - Step 1049–1050: Soft Drop Shadow, Contours, Blend If + Knockout + Reduced Fill + Combined Masks

  func testSoftDropShadowWithZeroFillOpacityContoursAndCombinedMasks() throws {
    let w = 32, h = 32
    var src = try Surface(width: w, height: h, depth: .f32, fill: .clear, colorEncoding: .linearRGB)
    for y in 10..<20 {
      for x in 10..<20 {
        src.setLinearPixel(x: x, y: y, Pixel(1.5, 0.2, 0.2, 1.0))
      }
    }
    let bg = try Surface(width: w, height: h, depth: .f32, fill: .white, colorEncoding: .linearRGB)

    // Fill opacity 0% hides red interior while keeping soft Drop Shadow visible!
    var req = SoftShadowRenderRequest()
    req.fillOpacity = 0.0
    req.distance = 4
    req.size = 6
    req.opacity = 0.8
    req.contour = .gaussian
    req.layerKnocksOutShadow = true

    let rendered = try Phase2LayerStyleEngine.renderSoftDropShadow(source: src, backdrop: bg, request: req)
    // Interior at (14,14) should stay white (knocked out + 0% fill)
    XCTAssertGreaterThan(rendered.linearPixel(x: 14, y: 14).r, 0.95)
    // Shadow cast outside box at (21, 18) should darken backdrop below 1.0
    XCTAssertLessThan(rendered.linearPixel(x: 21, y: 18).r, 0.95)

    // Verify all contour curves evaluate smoothly within [0, 1]
    for c in SoftShadowContour.allCases {
      let mid = c.evaluate(0.5)
      XCTAssertTrue((0...1).contains(mid), c.rawValue)
    }
  }

  func testAdvancedCompositorBlendIfKnockoutAndAll27BlendModes() throws {
    let w = 8, h = 8
    let src = try Surface(width: w, height: h, depth: .u8, fill: Pixel(0.8, 0.2, 0.2, 1))
    let bg = try Surface(width: w, height: h, depth: .u8, fill: Pixel(0.2, 0.6, 0.8, 1))
    let knockoutTarget = try Surface(width: w, height: h, depth: .u8, fill: Pixel(0, 0, 0, 0))

    // Deep knockout with 0% fill punches straight through opaque backdrop to transparency!
    let punched = try Phase2CompositingEngine.compositeAdvancedLayer(
      source: src, backdrop: bg, knockoutTarget: knockoutTarget,
      mode: .normal, layerOpacity: 1.0, fillOpacity: 0.0, knockout: .deep)
    XCTAssertEqual(punched.pixel(x: 4, y: 4).a, 0, accuracy: 0.01)

    // Blend If hides source when underlying luminance exceeds white threshold
    var bif = BlendIfSettings()
    bif[.gray] = BlendIfBand(thisLayer: .full, underlyingLayer: BlendIfRange(blackStart: 0, blackEnd: 0, whiteStart: 50, whiteEnd: 80))
    let maskedByBif = try Phase2CompositingEngine.compositeAdvancedLayer(
      source: src, backdrop: bg, mode: .normal, blendIf: bif)
    // Backdrop gray (~128) > 80 -> source fully hidden -> backdrop unchanged
    XCTAssertEqual(maskedByBif.pixel(x: 4, y: 4).r, bg.pixel(x: 4, y: 4).r, accuracy: 0.01)

    // Exercise all 27 Photoshop blend modes in both sRGB and linear RGB32
    let hdrSrc = try Surface(width: 4, height: 4, depth: .f32, fill: .clear, colorEncoding: .linearRGB)
    let hdrBg = try Surface(width: 4, height: 4, depth: .f32, fill: .white, colorEncoding: .linearRGB)
    for mode in BlendMode.allCases {
      let out8 = try Phase2CompositingEngine.compositeAdvancedLayer(source: src, backdrop: bg, mode: mode, layerOpacity: 0.7)
      XCTAssertTrue(out8.pixel(x: 2, y: 2).isFinite, mode.rawValue)
      let out32 = try Phase2CompositingEngine.compositeAdvancedLayer(source: hdrSrc, backdrop: hdrBg, mode: mode, layerOpacity: 0.7)
      XCTAssertTrue(out32.linearPixel(x: 2, y: 2).isFinite, mode.rawValue)
    }

    // Native CMYK Blend If evaluation
    let cmykFactor = Phase2CompositingEngine.evaluateNativeModeBlendIf(
      mode: .cmyk, channelIndex: 0,
      thisRange: BlendIfRange(blackStart: 50, blackEnd: 100, whiteStart: 255, whiteEnd: 255),
      underlyingRange: .full,
      sourceComponents: [0.3, 0, 0, 0, 1], backdropComponents: [0, 0, 0, 0, 1])
    XCTAssertGreaterThan(cmykFactor, 0.4)
    XCTAssertLessThan(cmykFactor, 0.7)
  }

  // MARK: - Step 1052: Selected-Pixel Warp & Multi-Mode Selected-Pixel Transform

  func testSelectedPixelNonlinearWarpAndNativeCMYKSelectedTransform() throws {
    var doc = try CraftDocument(width: 32, height: 32, depth: .u8, name: "WarpSel")
    var surf = try Surface(width: 32, height: 32, depth: .u8, fill: .white)
    for y in 8..<24 {
      for x in 8..<24 {
        surf.setPixel(x: x, y: y, Pixel(0.9, 0.1, 0.1, 1))
      }
    }
    doc.layers[0].content = .raster(surf)
    doc.selection = IntRect(x: 8, y: 8, width: 16, height: 16)

    var warp = WarpDefinition()
    warp.style = .arc
    warp.bend = 0.4
    let warped = try Phase2SelectedPixelWarp.applyWarp(to: doc, layerID: doc.layers[0].id, warp: warp)
    XCTAssertNotNil(warped.selection)
    XCTAssertNotEqual(warped.layers[0].content, doc.layers[0].content)

    // Native CMYK selected-pixel projective transform
    var cmyk = try NativeModeRaster(width: 24, height: 24, mode: .cmyk, depth: .u8)
    for y in 4..<12 { for x in 4..<12 { try cmyk.set(0.9, component: 0, index: y * 24 + x); try cmyk.set(1, component: 4, index: y * 24 + x) } }
    var cmykDoc = try CraftDocument(width: 24, height: 24, depth: .u8, name: "CMYKTransform")
    cmykDoc.modeDescriptor = try DocumentModeDescriptor(mode: .cmyk, depth: .u8)
    cmykDoc.layers[0].nativeMode = cmyk
    cmykDoc.layers[0].content = .raster(try cmyk.surface())
    cmykDoc.selection = IntRect(x: 4, y: 4, width: 8, height: 8)

    let shifted = try Phase2SelectedPixelWarp.applyNativeModeSelectedTransform(
      to: cmykDoc, layerID: cmykDoc.layers[0].id,
      matrix: ProjectiveTransform(Transform2D.translation(6, 4)))
    XCTAssertEqual(shifted.selection?.x, 10)
    XCTAssertEqual(shifted.selection?.y, 8)
    let movedCyan = try XCTUnwrap(shifted.layers[0].nativeMode).value(component: 0, index: 10 * 24 + 12)
    XCTAssertGreaterThan(movedCyan, 0.8)
  }

  // MARK: - Step 1053: Camera Raw Detail Edge Masking, Optical Lens Blur & Compound Mask Graph

  func testCameraRawDetailEdgeMaskingLensBlurAndCompoundMaskGraph() throws {
    var surf = try Surface(width: 24, height: 24, depth: .f32, fill: .clear, colorEncoding: .linearRGB)
    for y in 0..<24 {
      for x in 0..<24 {
        let v: Float = x < 12 ? 0.3 : 1.6 // Crisp vertical edge + HDR bright half
        surf.setLinearPixel(x: x, y: y, Pixel(v, v * 0.8, v * 0.6, 1))
      }
    }

    // Detail sharpening with high Masking protects flat areas while sharpening the edge at x=12
    let detailed = try Phase2CameraRawEngine.applyDetail(
      surf,
      params: CameraRawDetailParams(amount: 90, radius: 1.5, detail: 30, masking: 75, luminanceNoiseReduction: 10, colorNoiseReduction: 20))
    XCTAssertEqual(detailed.colorEncoding, .linearRGB)
    XCTAssertEqual(detailed.linearPixel(x: 2, y: 12).r, 0.3, accuracy: 0.03)
    XCTAssertGreaterThan(detailed.linearPixel(x: 12, y: 12).r, 1.5)

    // Optical Lens Blur across all 5 bokeh aperture shapes
    var depthMap = [Float](repeating: 0.9, count: 24 * 24)
    for y in 8..<16 { for x in 8..<16 { depthMap[y * 24 + x] = 0.1 } } // Center in focus
    for shape in OpticalBokehShape.allCases {
      let blurred = try Phase2CameraRawEngine.applyLensBlur(
        surf, depthMap: depthMap,
        params: CameraRawLensBlurParams(blurAmount: 60, focalRangeMin: 0.0, focalRangeMax: 0.25, bokehShape: shape, bokehBoost: 60))
      // In-focus center stays crisp
      XCTAssertEqual(blurred.linearPixel(x: 10, y: 10).r, 0.3, accuracy: 0.02, shape.rawValue)
    }

    // Compound Camera Raw mask graph: Add radial, Subtract linear, Intersect luminance
    let steps = [
      CameraRawMaskStep(op: .add, primitive: .radialGradient(center: PathPoint(12, 12), radiusX: 10, radiusY: 10, feather: 0.4, invert: false)),
      CameraRawMaskStep(op: .subtract, primitive: .linearGradient(start: PathPoint(0, 0), end: PathPoint(8, 0))),
      CameraRawMaskStep(op: .intersect, primitive: .luminanceRange(low: 0.5, high: 2.0, smoothness: 0.2)),
    ]
    let mask = try Phase2CameraRawEngine.evaluateMaskGraph(steps: steps, surface: surf, depthMap: depthMap)
    XCTAssertEqual(mask.count, 24 * 24)
    // Right-center bright pixel (14,12) should be selected; dark left pixel (4,12) should be ~0
    XCTAssertGreaterThan(mask[12 * 24 + 14], 0.5)
    XCTAssertLessThan(mask[12 * 24 + 4], 0.1)
  }
}
