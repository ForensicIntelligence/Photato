import XCTest
@testable import PhotoCraftCore

final class MetalComputeEngineTests: XCTestCase {

  /// Builds a deterministic, high-entropy synthetic RGB8 chart with gradients, edges,
  /// skin tones, saturated primaries, neutrals, and semi-transparent alpha regions.
  private func makeTestSurfaceU8(width: Int = 192, height: Int = 144) throws -> Surface {
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    for y in 0..<height {
      for x in 0..<width {
        let i = (y * width + x) * 4
        let r = UInt8((x * 7 + y * 3 + (x ^ y) * 5) & 255)
        let g = UInt8((x * 2 + y * 11 + ((x + y) & 63) * 3) & 255)
        let b = UInt8((255 - ((x * 5 + y * 7) & 255)))
        let a: UInt8 = (x < 12 && y < 12) ? 0 : ((x < 24 && y < 24) ? 160 : 255)
        bytes[i] = r
        bytes[i + 1] = g
        bytes[i + 2] = b
        bytes[i + 3] = a
      }
    }
    return bytes.withUnsafeBufferPointer {
      Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: width, height: height)
    }
  }

  /// Builds a deterministic RGB16 surface on Photoshop's 0...32768 working grid.
  private func makeTestSurfaceU16(width: Int = 128, height: Int = 96) throws -> Surface {
    var words = [UInt16](repeating: 0, count: width * height * 4)
    for y in 0..<height {
      for x in 0..<width {
        let i = (y * width + x) * 4
        words[i] = UInt16(((x * 257 + y * 131) & 32767))
        words[i + 1] = UInt16(((x * 97 + y * 313) & 32767))
        words[i + 2] = UInt16(32768 - ((x * 149 + y * 199) & 32767))
        words[i + 3] = 32768
      }
    }
    return words.withUnsafeBufferPointer {
      Surface.fromPackedRGBA16WorkingParallel($0.baseAddress!, width: width, height: height)
    }
  }

  private func maxChannelErrorU8(_ a: Surface, _ b: Surface) -> Int {
    XCTAssertEqual(a.width, b.width)
    XCTAssertEqual(a.height, b.height)
    let n = a.width * a.height * 4
    var ba = [UInt8](repeating: 0, count: n)
    var bb = [UInt8](repeating: 0, count: n)
    ba.withUnsafeMutableBufferPointer { a.packRGBA8Parallel(into: $0.baseAddress!) }
    bb.withUnsafeMutableBufferPointer { b.packRGBA8Parallel(into: $0.baseAddress!) }
    var maxErr = 0
    for i in 0..<n {
      let d = abs(Int(ba[i]) - Int(bb[i]))
      if d > maxErr { maxErr = d }
    }
    return maxErr
  }

  private func maxChannelErrorU16Working(_ a: Surface, _ b: Surface) -> Int {
    XCTAssertEqual(a.width, b.width)
    XCTAssertEqual(a.height, b.height)
    let n = a.width * a.height * 4
    var wa = [UInt16](repeating: 0, count: n)
    var wb = [UInt16](repeating: 0, count: n)
    wa.withUnsafeMutableBufferPointer { a.packRGBA16WorkingParallel(into: $0.baseAddress!) }
    wb.withUnsafeMutableBufferPointer { b.packRGBA16WorkingParallel(into: $0.baseAddress!) }
    var maxErr = 0
    for i in 0..<n {
      let d = abs(Int(wa[i]) - Int(wb[i]))
      if d > maxErr { maxErr = d }
    }
    return maxErr
  }

  private func runGPUAndCPU(
    _ block: () throws -> Surface
  ) rethrows -> (cpu: Surface, gpu: Surface) {
    let saved = MetalComputeEngine.forceGPUForTesting
    defer { MetalComputeEngine.forceGPUForTesting = saved }
    MetalComputeEngine.forceGPUForTesting = false
    let cpu = try block()
    MetalComputeEngine.forceGPUForTesting = true
    let gpu = try block()
    return (cpu, gpu)
  }

  func testMetalEngineIsAvailable() {
    XCTAssertTrue(MetalComputeEngine.shared.isAvailable, "All 19 Metal compute shaders must compile cleanly")
  }

  func testLUTKernelsRGB8AndRGB16BitExact() throws {
    let u8 = try makeTestSurfaceU8()
    let u16 = try makeTestSurfaceU16()

    // 1. Levels (RGB8 & RGB16)
    var lv = LevelsAdjustment()
    lv.rgb = LevelsChannel(inputBlack: 18, inputWhite: 232, gamma: 1.35, outputBlack: 8, outputWhite: 248)
    lv.red = LevelsChannel(inputBlack: 5, inputWhite: 250, gamma: 0.90, outputBlack: 0, outputWhite: 255)
    let (lvCpu8, lvGpu8) = try runGPUAndCPU { try PhotoshopCalibratedEngine.levels(u8, lv) }
    XCTAssertEqual(maxChannelErrorU8(lvCpu8, lvGpu8), 0, "Levels RGB8 GPU vs CPU must be bit-exact")

    let (lvCpu16, lvGpu16) = try runGPUAndCPU { try PhotoshopCalibratedEngine.levels(u16, lv) }
    XCTAssertEqual(maxChannelErrorU16Working(lvCpu16, lvGpu16), 0, "Levels RGB16 GPU vs CPU must be bit-exact")

    // 2. Curves (RGB8 & RGB16)
    var cv = CurvesAdjustment()
    cv.rgb = CurveChannel([CurvePoint(0, 0), CurvePoint(64, 42), CurvePoint(192, 220), CurvePoint(255, 255)])
    let (cvCpu8, cvGpu8) = try runGPUAndCPU { try PhotoshopCalibratedEngine.curves(u8, cv) }
    XCTAssertEqual(maxChannelErrorU8(cvCpu8, cvGpu8), 0, "Curves RGB8 GPU vs CPU must be bit-exact")

    let (cvCpu16, cvGpu16) = try runGPUAndCPU { try PhotoshopCalibratedEngine.curves(u16, cv) }
    XCTAssertEqual(maxChannelErrorU16Working(cvCpu16, cvGpu16), 0, "Curves RGB16 GPU vs CPU must be bit-exact")

    // 3. Color Balance (RGB8 & RGB16)
    let cb = ColorBalanceAdjustment(
      shadows: .init(cyanRed: -25, magentaGreen: 15, yellowBlue: 20),
      midtones: .init(cyanRed: 40, magentaGreen: -18, yellowBlue: -30),
      highlights: .init(cyanRed: 10, magentaGreen: 5, yellowBlue: -12),
      preserveLuminosity: true)
    let (cbCpu8, cbGpu8) = try runGPUAndCPU { try PhotoshopCalibratedEngine.colorBalance(u8, cb) }
    XCTAssertEqual(maxChannelErrorU8(cbCpu8, cbGpu8), 0, "ColorBalance RGB8 GPU vs CPU must be bit-exact")

    let (cbCpu16, cbGpu16) = try runGPUAndCPU { try PhotoshopCalibratedEngine.colorBalance(u16, cb) }
    XCTAssertEqual(maxChannelErrorU16Working(cbCpu16, cbGpu16), 0, "ColorBalance RGB16 GPU vs CPU must be bit-exact")

    // 4. Brightness/Contrast (RGB8 & RGB16 via LayerMatting)
    var doc8 = try CraftDocument(width: u8.width, height: u8.height, depth: .u8, name: "BC8")
    doc8.layers[0].content = .raster(u8)
    let (bcCpu8, bcGpu8) = try runGPUAndCPU {
      var d = doc8
      try LayerMatting.preparePhotoshopBrightnessContrast(d, layerID: d.layers[0].id, brightness: 42, contrast: 36, useLegacy: false).apply(to: &d)
      guard case .raster(let s) = d.layers[0].content else { fatalError() }
      return s
    }
    XCTAssertEqual(maxChannelErrorU8(bcCpu8, bcGpu8), 0, "BrightnessContrast RGB8 GPU vs CPU must be bit-exact")

    var doc16 = try CraftDocument(width: u16.width, height: u16.height, depth: .u16, name: "BC16")
    doc16.layers[0].content = .raster(u16)
    let (bcCpu16, bcGpu16) = try runGPUAndCPU {
      var d = doc16
      try LayerMatting.preparePhotoshopBrightnessContrast(d, layerID: d.layers[0].id, brightness: 42, contrast: 36, useLegacy: false).apply(to: &d)
      guard case .raster(let s) = d.layers[0].content else { fatalError() }
      return s
    }
    XCTAssertEqual(maxChannelErrorU16Working(bcCpu16, bcGpu16), 0, "BrightnessContrast RGB16 GPU vs CPU must be bit-exact")
  }

  func testBlackAndWhiteAndVibranceKernelsParity() throws {
    let u8 = try makeTestSurfaceU8()

    // Black & White (untinted)
    var bw = ClassicAdjustment(.blackWhite)
    bw.weights = [60, 90, 30, 50, 15, 85]
    let (bwCpu, bwGpu) = try runGPUAndCPU { try PhotoshopCalibratedEngine.blackAndWhite(u8, bw) }
    XCTAssertEqual(maxChannelErrorU8(bwCpu, bwGpu), 0, "Black & White RGB8 GPU vs CPU must be bit-exact")

    // Black & White (tinted)
    var bwTint = bw
    bwTint.tint = ClassicAdjustment.defaultTint
    let (bwtCpu, bwtGpu) = try runGPUAndCPU { try PhotoshopCalibratedEngine.blackAndWhite(u8, bwTint) }
    XCTAssertLessThanOrEqual(maxChannelErrorU8(bwtCpu, bwtGpu), 1, "Tinted Black & White GPU vs CPU within 1/255")

    // Vibrance
    let (vibCpu, vibGpu) = runGPUAndCPU { PhotoshopCalibratedEngine.vibrance(u8, vibrance: 65, saturation: 18) }
    XCTAssertLessThanOrEqual(maxChannelErrorU8(vibCpu, vibGpu), 1, "Vibrance RGB8 GPU vs CPU within 1/255")

    // Photo Filter (Warming 85, Preserve Luminosity ON & OFF)
    var pf = ClassicAdjustment(.photoFilter)
    pf.color = Pixel(236.0 / 255.0, 138.0 / 255.0, 0.0, 1.0)
    pf.density = 50
    pf.preserveLuminosity = true
    let (pfCpu, pfGpu) = try runGPUAndCPU { try PhotoshopCalibratedEngine.photoFilter(u8, pf) }
    XCTAssertLessThanOrEqual(maxChannelErrorU8(pfCpu, pfGpu), 1, "Photo Filter (preserve) RGB8 GPU vs CPU within 1/255")
    pf.preserveLuminosity = false
    let (pfNoCpu, pfNoGpu) = try runGPUAndCPU { try PhotoshopCalibratedEngine.photoFilter(u8, pf) }
    XCTAssertLessThanOrEqual(maxChannelErrorU8(pfNoCpu, pfNoGpu), 1, "Photo Filter (no preserve) RGB8 GPU vs CPU within 1/255")
  }

  func testGaussianUnsharpHighPassKernelsBitExact() throws {
    let u8 = try makeTestSurfaceU8()

    // Gaussian Blur FIR (r <= 2.0)
    let (firCpu, firGpu) = try runGPUAndCPU { try PhotoshopCalibratedEngine.gaussianBlur(u8, radius: 1.4) }
    XCTAssertEqual(maxChannelErrorU8(firCpu, firGpu), 0, "Gaussian Blur FIR (r=1.4) GPU vs CPU must be bit-exact")

    // Gaussian Blur Box Schedule (r > 2.0)
    let (boxCpu, boxGpu) = try runGPUAndCPU { try PhotoshopCalibratedEngine.gaussianBlur(u8, radius: 7.5) }
    XCTAssertEqual(maxChannelErrorU8(boxCpu, boxGpu), 0, "Gaussian Blur Box (r=7.5) GPU vs CPU must be bit-exact")

    // Unsharp Mask (fused GPU)
    let (usmCpu, usmGpu) = try runGPUAndCPU {
      try PhotoshopCalibratedEngine.unsharpMask(u8, amount: 150, radius: 3.5, threshold: 4)
    }
    XCTAssertEqual(maxChannelErrorU8(usmCpu, usmGpu), 0, "Unsharp Mask GPU vs CPU must be bit-exact")

    // High Pass (fused GPU)
    let (hpCpu, hpGpu) = try runGPUAndCPU { try PhotoshopCalibratedEngine.highPass(u8, radius: 8.0) }
    XCTAssertEqual(maxChannelErrorU8(hpCpu, hpGpu), 0, "High Pass GPU vs CPU must be bit-exact")
  }

  func testMotionBlurSurfaceBlurMosaicAndDistortsParity() throws {
    let u8 = try makeTestSurfaceU8()

    // Motion Blur horizontal (0 deg)
    let (mb0Cpu, mb0Gpu) = try runGPUAndCPU { try PhotoshopCalibratedEngine.motionBlur(u8, angle: 0, distance: 18) }
    XCTAssertEqual(maxChannelErrorU8(mb0Cpu, mb0Gpu), 0, "Motion Blur 0 deg GPU vs CPU must be bit-exact")

    // Motion Blur angled (30 deg)
    let (mb30Cpu, mb30Gpu) = try runGPUAndCPU { try PhotoshopCalibratedEngine.motionBlur(u8, angle: 30, distance: 16) }
    XCTAssertLessThanOrEqual(maxChannelErrorU8(mb30Cpu, mb30Gpu), 1, "Motion Blur 30 deg GPU vs CPU within 1/255")

    // Surface Blur
    var sbSettings = ClassicDetailSettings()
    sbSettings.radius = 4
    sbSettings.threshold = 25
    let (sbCpu, sbGpu) = try runGPUAndCPU {
      try ClassicDetailEngine.render(u8, kind: .surfaceBlur, settings: sbSettings)
    }
    XCTAssertLessThanOrEqual(maxChannelErrorU8(sbCpu, sbGpu), 1, "Surface Blur GPU vs CPU within 1/255")

    // Mosaic
    var mosDoc = try CraftDocument(width: u8.width, height: u8.height, depth: .u8, name: "Mos")
    mosDoc.layers[0].content = .raster(u8)
    var mosFilter = RasterFilter(.mosaic)
    mosFilter.cellSize = 12
    let (mosCpu, mosGpu) = try runGPUAndCPU {
      var d = mosDoc
      try RasterFilterEngine.apply(mosFilter, to: d.layers[0].id, in: &d)
      guard case .raster(let s) = d.layers[0].content else { fatalError() }
      return s
    }
    XCTAssertEqual(maxChannelErrorU8(mosCpu, mosGpu), 0, "Mosaic GPU vs CPU must be bit-exact")

    // Twirl
    let (twCpu, twGpu) = runGPUAndCPU { PhotoshopCalibratedEngine.twirl(u8, angle: 180) }
    XCTAssertLessThanOrEqual(maxChannelErrorU8(twCpu, twGpu), 1, "Twirl GPU vs CPU within 1/255")

    // Pinch
    let (piCpu, piGpu) = runGPUAndCPU { PhotoshopCalibratedEngine.pinch(u8, amount: 60) }
    XCTAssertLessThanOrEqual(maxChannelErrorU8(piCpu, piGpu), 1, "Pinch GPU vs CPU within 1/255")

    // Spherize (Normal, Horizontal, Vertical)
    for mode in [DistortionSettings.Sphere.normal, .horizontalOnly, .verticalOnly] {
      let (spCpu, spGpu) = runGPUAndCPU { PhotoshopCalibratedEngine.spherize(u8, amount: 75, mode: mode) }
      XCTAssertLessThanOrEqual(maxChannelErrorU8(spCpu, spGpu), 1, "Spherize \(mode) GPU vs CPU within 1/255")
    }
  }
}
