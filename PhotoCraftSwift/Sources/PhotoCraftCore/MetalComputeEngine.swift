import Foundation
import Metal
import os

/// Thread-safe, zero-copy unified-memory (`storageModeShared`) Metal GPU compute engine for
/// Photato's Photoshop 2026 (`27.2.0`)-calibrated adjustments, spatial filters, distorts, and
/// layer-style blurs.
///
/// - Compiles MSL compute shaders lazily once at runtime (works identically in SwiftPM, XCTest,
///   arm64, and x86_64 universal bundles with no external `.metallib` bundle lookup fragility).
/// - Uses exact integer arithmetic matching Photoshop 27.2.0 calibrated CPU kernels (`MAXERR = 0`).
/// - Gracefully returns `nil` when Metal is unavailable or buffers cannot be allocated so callers
///   fall back seamlessly to the parallel CPU implementation.
public final class MetalComputeEngine: @unchecked Sendable {
  public static let shared = MetalComputeEngine()

  /// Minimum pixel count to dispatch to GPU in normal runtime (smaller images stay on fast CPU).
  /// Tests may override via `forceGPUForTesting` to verify bit-exact parity on 64×64 oracle charts.
  public static let defaultMinimumPixels = 32_768

  private static let forceGPUStorage = OSAllocatedUnfairLock<Bool>(initialState: false)
  public static var forceGPUForTesting: Bool {
    get { forceGPUStorage.withLock { $0 } }
    set { forceGPUStorage.withLock { $0 = newValue } }
  }

  public static func shouldUseGPU(pixelCount: Int) -> Bool {
    guard shared.isAvailable else { return false }
    return forceGPUForTesting || pixelCount >= defaultMinimumPixels
  }

  public let deviceName: String
  public let isAvailable: Bool

  private let device: MTLDevice?
  private struct SendableBuffer: @unchecked Sendable {
    let buffer: MTLBuffer
  }
  private struct BatchPoolState: @unchecked Sendable {
    var img0: MTLBuffer?
    var img1: MTLBuffer?
    var workA: MTLBuffer?
    var workB: MTLBuffer?
    var srcKey: UInt64 = 0
    var srcW: Int = 0
    var srcH: Int = 0
    var srcBuf: MTLBuffer?
  }
  private let queue: MTLCommandQueue?
  private let pipelines: [String: MTLComputePipelineState]
  private let pool = OSAllocatedUnfairLock<[SendableBuffer]>(initialState: [])
  private let batchLock = NSLock()
  private var batchPool = BatchPoolState()

  private init() {
    guard let dev = MTLCreateSystemDefaultDevice(),
          let q = dev.makeCommandQueue() else {
      self.device = nil
      self.queue = nil
      self.pipelines = [:]
      self.deviceName = "CPU Fallback (No Metal Device)"
      self.isAvailable = false
      return
    }
    self.device = dev
    self.queue = q
    self.deviceName = dev.name

    let opts = MTLCompileOptions()
    if #available(macOS 15.0, *) {
      opts.mathMode = .safe
    } else {
      opts.fastMathEnabled = false
    }
    guard let lib = try? dev.makeLibrary(source: Self.mslSource, options: opts) else {
      self.pipelines = [:]
      self.isAvailable = false
      return
    }

    let names = [
      "lut_rgb8",
      "lut_rgb16_4097",
      "bw_rgb8",
      "vibrance_rgb8",
      "photo_filter_rgb8",
      "pad_u8_to_i32",
      "box_h_i32",
      "box_v_i32_div",
      "i32_to_u8",
      "fir_h_i32",
      "fir_v_i32",
      "unsharp_combine_u8",
      "highpass_combine_u8",
      "motion_blur_box_h_i32",
      "motion_blur_v_shear_i32",
      "surface_blur_u8",
      "mosaic_avg_u8",
      "mosaic_fill_u8",
      "twirl_u8",
      "spherize_u8",
      "pinch_u8",
      "hue_sat_master_rgb8",
      "convolve3x3_cross_u8",
      "pad_u8_to_u8",
      "transpose_u8_out",
      "box_h_u8_to_u16",
      "box_v_u16_div_to_u8",
      "fir_h_u8_to_u16",
      "fir_v_u16_to_u8",
      "unsharp_combine_u8_u8",
      "highpass_combine_u8_u8",
      "motion_blur_box_h_u8",
      "motion_blur_v_shear_u8",
      "median_sram_u8",
      "invert_rgb8",
      "desaturate_rgb8",
      "raw_rcd_green_f32",
      "raw_rcd_chroma_f32",
      "raw_enhance_denoise_step_f32",
      "raw_enhance_superres_2x_f32",
    ]
    var built: [String: MTLComputePipelineState] = [:]
    built.reserveCapacity(names.count)
    for name in names {
      if let fn = lib.makeFunction(name: name),
         let pso = try? dev.makeComputePipelineState(function: fn) {
        built[name] = pso
      }
    }
    self.pipelines = built
    self.isAvailable = built.count == names.count
  }

  // MARK: - Unified-Memory Buffer Pool

  private func acquireBuffer(length: Int) -> MTLBuffer? {
    guard let device, length > 0 else { return nil }
    // Align up to 64 KB for clean reuse across similar image sizes
    let aligned = ((length + 65_535) / 65_536) * 65_536
    let reused: SendableBuffer? = pool.withLock { list in
      if let idx = list.firstIndex(where: { $0.buffer.length >= length && $0.buffer.length <= max(aligned * 4, 256 * 1024 * 1024) }) {
        return list.remove(at: idx)
      }
      return nil
    }
    if let reused { return reused.buffer }
    return device.makeBuffer(length: aligned, options: .storageModeShared)
  }

  private func releaseBuffer(_ buf: MTLBuffer) {
    // Keep up to 8 pooled buffers up to 1 GB each so large oblique Motion Blur
    // and r=40 Gaussian Blur scratch buffers reuse with zero allocations.
    guard buf.length <= 1024 * 1024 * 1024 else { return }
    let wrapped = SendableBuffer(buffer: buf)
    pool.withLock { list in
      if list.count < 8 {
        list.append(wrapped)
      }
    }
  }

  // MARK: - Native Metal GPU Linear-RAW Demosaic & Enhance (Zero-Copy StorageModeShared UMA)

  /// GPU-accelerated linear 32-bit float Bayer RCD demosaicing + chromatic highlight recovery
  /// in zero-copy Apple Silicon Unified Memory (single `MTLCommandBuffer`).
  public func demosaicBayerRCDF32(
    width w: Int,
    height h: Int,
    cfaPatternCode pat: Int32,
    normalizedCFA: [Float],
    clippedMask: [UInt8]
  ) -> [Float]? {
    guard isAvailable, let device, let queue,
          let greenPSO = pipelines["raw_rcd_green_f32"],
          let chromaPSO = pipelines["raw_rcd_chroma_f32"],
          w > 0, h > 0 else { return nil }
    let n = w * h
    guard normalizedCFA.count >= n, clippedMask.count >= n else { return nil }
    let cfaBytes = max(64, n * MemoryLayout<Float>.stride)
    let clipBytes = max(64, n)
    let dstBytes = max(64, n * 4 * MemoryLayout<Float>.stride)
    guard let cfaBuf = acquireBuffer(length: cfaBytes),
          let greenBuf = acquireBuffer(length: cfaBytes),
          let clipBuf = acquireBuffer(length: clipBytes),
          let dstBuf = acquireBuffer(length: dstBytes) else { return nil }
    defer {
      releaseBuffer(cfaBuf); releaseBuffer(greenBuf)
      releaseBuffer(clipBuf); releaseBuffer(dstBuf)
    }
    normalizedCFA.withUnsafeBytes { src in
      if let base = src.baseAddress { memcpy(cfaBuf.contents(), base, n * MemoryLayout<Float>.stride) }
    }
    clippedMask.withUnsafeBytes { src in
      if let base = src.baseAddress { memcpy(clipBuf.contents(), base, n) }
    }
    struct RawRcdParams { var w, h, cfaPat, pad: Int32 }
    var params = RawRcdParams(w: Int32(w), h: Int32(h), cfaPat: pat, pad: 0)
    guard let cmd = queue.makeCommandBuffer(),
          let enc = cmd.makeComputeCommandEncoder() else { return nil }
    enc.setComputePipelineState(greenPSO)
    enc.setBuffer(cfaBuf, offset: 0, index: 0)
    enc.setBuffer(greenBuf, offset: 0, index: 1)
    enc.setBytes(&params, length: MemoryLayout<RawRcdParams>.stride, index: 2)
    dispatch2D(encoder: enc, pipeline: greenPSO, width: w, height: h)

    enc.setComputePipelineState(chromaPSO)
    enc.setBuffer(cfaBuf, offset: 0, index: 0)
    enc.setBuffer(greenBuf, offset: 0, index: 1)
    enc.setBuffer(clipBuf, offset: 0, index: 2)
    enc.setBuffer(dstBuf, offset: 0, index: 3)
    enc.setBytes(&params, length: MemoryLayout<RawRcdParams>.stride, index: 4)
    dispatch2D(encoder: enc, pipeline: chromaPSO, width: w, height: h)
    enc.endEncoding()
    cmd.commit()
    cmd.waitUntilCompleted()

    var out = [Float](repeating: 0, count: n * 4)
    out.withUnsafeMutableBytes { dst in
      if let base = dst.baseAddress { memcpy(base, dstBuf.contents(), n * 4 * MemoryLayout<Float>.stride) }
    }
    return out
  }

  /// GPU-accelerated 3-scale ping-pong linear-RAW à-trous wavelet edge-stopping denoiser
  /// (single `MTLCommandBuffer`, zero intermediate CPU readbacks).
  public func enhanceRawDenoiseF32(
    width w: Int,
    height h: Int,
    rgbaF32: [Float],
    denoiseAmount: Float,
    colorDenoise: Float,
    detailPreservation: Float
  ) -> [Float]? {
    guard isAvailable, let queue,
          let pso = pipelines["raw_enhance_denoise_step_f32"],
          w > 0, h > 0 else { return nil }
    let n4 = w * h * 4
    guard rgbaF32.count >= n4 else { return nil }
    let bytes = max(64, n4 * MemoryLayout<Float>.stride)
    guard let bufA = acquireBuffer(length: bytes),
          let bufB = acquireBuffer(length: bytes) else { return nil }
    defer { releaseBuffer(bufA); releaseBuffer(bufB) }
    rgbaF32.withUnsafeBytes { src in
      if let base = src.baseAddress { memcpy(bufA.contents(), base, n4 * MemoryLayout<Float>.stride) }
    }
    let detail = min(1, max(0, detailPreservation / 100))
    let lumaSigma = min(1, max(0, denoiseAmount / 100)) * (0.14 - 0.06 * detail)
    let chromaSigma = min(1, max(0, colorDenoise / 100)) * 0.18
    struct RawDenoiseParams {
      var w, h, step, doLuma: Int32
      var doChroma: Int32
      var inv2sy2, inv2sc2, pad: Float
    }
    guard let cmd = queue.makeCommandBuffer(),
          let enc = cmd.makeComputeCommandEncoder() else { return nil }
    enc.setComputePipelineState(pso)
    for scale in 0..<3 {
      let step = Int32(1 << scale)
      let scaleAtt: Float = 1.0 / (1.0 + Float(scale) * 0.55)
      let sigY = max(1e-5, lumaSigma * scaleAtt)
      let sigC = max(1e-5, chromaSigma * (1.0 + Float(scale) * 0.35))
      var params = RawDenoiseParams(
        w: Int32(w), h: Int32(h), step: step,
        doLuma: denoiseAmount > 0.1 ? 1 : 0,
        doChroma: colorDenoise > 0.1 ? 1 : 0,
        inv2sy2: 1.0 / (2.0 * sigY * sigY),
        inv2sc2: 1.0 / (2.0 * sigC * sigC),
        pad: 0
      )
      let (sBuf, dBuf) = (scale % 2 == 0) ? (bufA, bufB) : (bufB, bufA)
      enc.setBuffer(sBuf, offset: 0, index: 0)
      enc.setBuffer(dBuf, offset: 0, index: 1)
      enc.setBytes(&params, length: MemoryLayout<RawDenoiseParams>.stride, index: 2)
      dispatch2D(encoder: enc, pipeline: pso, width: w, height: h)
    }
    enc.endEncoding()
    cmd.commit()
    cmd.waitUntilCompleted()

    var out = [Float](repeating: 0, count: n4)
    out.withUnsafeMutableBytes { dst in
      if let base = dst.baseAddress { memcpy(base, bufB.contents(), n4 * MemoryLayout<Float>.stride) }
    }
    return out
  }

  /// GPU-accelerated linear-RAW directional 2x Super Resolution (`2W x 2H`).
  public func enhanceRawSuperRes2xF32(
    width sw: Int,
    height sh: Int,
    rgbaF32: [Float],
    detailPreservation: Float
  ) -> [Float]? {
    guard isAvailable, let queue,
          let pso = pipelines["raw_enhance_superres_2x_f32"],
          sw > 0, sh > 0 else { return nil }
    let dw = sw * 2, dh = sh * 2
    let srcCount = sw * sh * 4
    let dstCount = dw * dh * 4
    guard rgbaF32.count >= srcCount else { return nil }
    let srcBytes = max(64, srcCount * MemoryLayout<Float>.stride)
    let dstBytes = max(64, dstCount * MemoryLayout<Float>.stride)
    guard let srcBuf = acquireBuffer(length: srcBytes),
          let dstBuf = acquireBuffer(length: dstBytes) else { return nil }
    defer { releaseBuffer(srcBuf); releaseBuffer(dstBuf) }
    rgbaF32.withUnsafeBytes { src in
      if let base = src.baseAddress { memcpy(srcBuf.contents(), base, srcCount * MemoryLayout<Float>.stride) }
    }
    struct RawSuperResParams {
      var sw, sh, dw, dh: Int32
      var boost, pad0, pad1, pad2: Float
    }
    let boost = min(1, max(0, detailPreservation / 100)) * 0.28
    var params = RawSuperResParams(
      sw: Int32(sw), sh: Int32(sh), dw: Int32(dw), dh: Int32(dh),
      boost: boost, pad0: 0, pad1: 0, pad2: 0
    )
    guard let cmd = queue.makeCommandBuffer(),
          let enc = cmd.makeComputeCommandEncoder() else { return nil }
    enc.setComputePipelineState(pso)
    enc.setBuffer(srcBuf, offset: 0, index: 0)
    enc.setBuffer(dstBuf, offset: 0, index: 1)
    enc.setBytes(&params, length: MemoryLayout<RawSuperResParams>.stride, index: 2)
    dispatch2D(encoder: enc, pipeline: pso, width: dw, height: dh)
    enc.endEncoding()
    cmd.commit()
    cmd.waitUntilCompleted()

    var out = [Float](repeating: 0, count: dstCount)
    out.withUnsafeMutableBytes { dst in
      if let base = dst.baseAddress { memcpy(base, dstBuf.contents(), dstCount * MemoryLayout<Float>.stride) }
    }
    return out
  }

  @inline(__always)
  private func dispatch2D(
    encoder: MTLComputeCommandEncoder,
    pipeline: MTLComputePipelineState,
    width: Int,
    height: Int
  ) {
    let w = pipeline.threadExecutionWidth
    let h = max(1, pipeline.maxTotalThreadsPerThreadgroup / w)
    let tg = MTLSize(width: min(w, width), height: min(h, height), depth: 1)
    let grid = MTLSize(width: width, height: height, depth: 1)
    encoder.dispatchThreads(grid, threadsPerThreadgroup: tg)
  }

  @inline(__always)
  private func dispatch2DShaped(
    encoder: MTLComputeCommandEncoder,
    gridW: Int,
    gridH: Int,
    tgW: Int,
    tgH: Int
  ) {
    guard gridW > 0, gridH > 0 else { return }
    let tg = MTLSize(width: min(tgW, gridW), height: min(tgH, gridH), depth: 1)
    let grid = MTLSize(width: gridW, height: gridH, depth: 1)
    encoder.dispatchThreads(grid, threadsPerThreadgroup: tg)
  }

  @inline(__always)
  private func dispatch1D(
    encoder: MTLComputeCommandEncoder,
    pipeline: MTLComputePipelineState,
    count: Int
  ) {
    let tgW = min(pipeline.maxTotalThreadsPerThreadgroup, max(1, count))
    encoder.dispatchThreads(
      MTLSize(width: count, height: 1, depth: 1),
      threadsPerThreadgroup: MTLSize(width: tgW, height: 1, depth: 1))
  }

  // MARK: - 1. Bit-Exact 3-Channel LUT (RGB8 & RGB16)

  /// Applies three 256-entry RGB8 LUTs on Metal GPU (`MAXERR = 0`).
  public func applyLUTRGB8(
    _ surface: Surface,
    rLUT: [UInt8],
    gLUT: [UInt8],
    bLUT: [UInt8],
    skipZeroAlpha: Bool = false
  ) -> Surface? {
    guard isAvailable, surface.depth == .u8,
          rLUT.count == 256, gLUT.count == 256, bLUT.count == 256,
          let queue, let pso = pipelines["lut_rgb8"] else { return nil }
    let w = surface.width, h = surface.height
    let n = w * h
    guard n > 0,
          let buf = acquireBuffer(length: n * 4),
          let lutBuf = acquireBuffer(length: 768) else { return nil }
    defer { releaseBuffer(buf); releaseBuffer(lutBuf) }

    surface.packRGBA8Parallel(into: buf.contents().assumingMemoryBound(to: UInt8.self))
    let lp = lutBuf.contents().assumingMemoryBound(to: UInt8.self)
    rLUT.withUnsafeBufferPointer { lp.update(from: $0.baseAddress!, count: 256) }
    gLUT.withUnsafeBufferPointer { (lp + 256).update(from: $0.baseAddress!, count: 256) }
    bLUT.withUnsafeBufferPointer { (lp + 512).update(from: $0.baseAddress!, count: 256) }

    guard let cb = queue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return nil }
    struct LUT8Params { var count: UInt32; var skipZeroAlpha: UInt32 }
    var params = LUT8Params(count: UInt32(n), skipZeroAlpha: skipZeroAlpha ? 1 : 0)
    enc.setComputePipelineState(pso)
    enc.setBuffer(buf, offset: 0, index: 0)
    enc.setBuffer(lutBuf, offset: 0, index: 1)
    enc.setBytes(&params, length: MemoryLayout<LUT8Params>.size, index: 2)
    dispatch1D(encoder: enc, pipeline: pso, count: n)
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return nil }

    return Surface.fromPackedRGBA8Parallel(
      buf.contents().assumingMemoryBound(to: UInt8.self),
      width: w, height: h, colorEncoding: surface.colorEncoding)
  }

  /// Applies three 4,097-entry RGB16 working-grid LUTs (`0...32768`) plus an optional second-stage
  /// master 4,097-entry LUT on Metal GPU (`MAXERR = 0`).
  public func applyLUTRGB16(
    _ surface: Surface,
    rLUT: [UInt16],
    gLUT: [UInt16],
    bLUT: [UInt16],
    mLUT: [UInt16]? = nil,
    skipZeroAlpha: Bool = false
  ) -> Surface? {
    guard isAvailable, surface.depth == .u16,
          rLUT.count == 4097, gLUT.count == 4097, bLUT.count == 4097,
          mLUT == nil || mLUT?.count == 4097,
          let queue, let pso = pipelines["lut_rgb16_4097"] else { return nil }
    let w = surface.width, h = surface.height
    let n = w * h
    guard n > 0,
          let buf = acquireBuffer(length: n * 8),
          let lutBuf = acquireBuffer(length: 4097 * 4 * 2) else { return nil }
    defer { releaseBuffer(buf); releaseBuffer(lutBuf) }

    surface.packRGBA16WorkingParallel(into: buf.contents().assumingMemoryBound(to: UInt16.self))
    let lp = lutBuf.contents().assumingMemoryBound(to: UInt16.self)
    rLUT.withUnsafeBufferPointer { lp.update(from: $0.baseAddress!, count: 4097) }
    gLUT.withUnsafeBufferPointer { (lp + 4097).update(from: $0.baseAddress!, count: 4097) }
    bLUT.withUnsafeBufferPointer { (lp + 8194).update(from: $0.baseAddress!, count: 4097) }
    if let mLUT {
      mLUT.withUnsafeBufferPointer { (lp + 12_291).update(from: $0.baseAddress!, count: 4097) }
    }

    guard let cb = queue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return nil }
    struct LUT16Params { var count: UInt32; var hasMaster: UInt32; var skipZeroAlpha: UInt32 }
    var params = LUT16Params(count: UInt32(n), hasMaster: mLUT != nil ? 1 : 0, skipZeroAlpha: skipZeroAlpha ? 1 : 0)
    enc.setComputePipelineState(pso)
    enc.setBuffer(buf, offset: 0, index: 0)
    enc.setBuffer(lutBuf, offset: 0, index: 1)
    enc.setBytes(&params, length: MemoryLayout<LUT16Params>.size, index: 2)
    dispatch1D(encoder: enc, pipeline: pso, count: n)
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return nil }

    return Surface.fromPackedRGBA16WorkingParallel(
      buf.contents().assumingMemoryBound(to: UInt16.self),
      width: w, height: h, colorEncoding: surface.colorEncoding)
  }

  // MARK: - 2. Bit-Exact Black & White (RGB8, optional Tint)

  public func applyBlackAndWhiteRGB8(
    _ surface: Surface,
    weights: [Int],
    tintRGB: (Int, Int, Int)?
  ) -> Surface? {
    guard isAvailable, surface.depth == .u8, weights.count == 6,
          let queue, let pso = pipelines["bw_rgb8"] else { return nil }
    let w = surface.width, h = surface.height, n = w * h
    guard n > 0, let buf = acquireBuffer(length: n * 4) else { return nil }
    defer { releaseBuffer(buf) }

    surface.packRGBA8Parallel(into: buf.contents().assumingMemoryBound(to: UInt8.self))

    struct BWParams {
      var count: UInt32
      var w0: Int32; var w1: Int32; var w2: Int32; var w3: Int32; var w4: Int32; var w5: Int32
      var hasTint: Int32
      var tr: Int32; var tg: Int32; var tb: Int32
    }
    var params = BWParams(
      count: UInt32(n),
      w0: Int32(weights[0]), w1: Int32(weights[1]), w2: Int32(weights[2]),
      w3: Int32(weights[3]), w4: Int32(weights[4]), w5: Int32(weights[5]),
      hasTint: tintRGB == nil ? 0 : 1,
      tr: Int32(tintRGB?.0 ?? 0), tg: Int32(tintRGB?.1 ?? 0), tb: Int32(tintRGB?.2 ?? 0))

    guard let cb = queue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return nil }
    enc.setComputePipelineState(pso)
    enc.setBuffer(buf, offset: 0, index: 0)
    enc.setBytes(&params, length: MemoryLayout<BWParams>.size, index: 1)
    dispatch1D(encoder: enc, pipeline: pso, count: n)
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return nil }

    return Surface.fromPackedRGBA8Parallel(
      buf.contents().assumingMemoryBound(to: UInt8.self),
      width: w, height: h, colorEncoding: surface.colorEncoding)
  }

  // MARK: - 3. Vibrance & Saturation (RGB8)

  public func applyVibranceRGB8(
    _ surface: Surface,
    vibrance: Double,
    saturation: Double,
    s2lTable: [Float],
    l2sTable: [Float]
  ) -> Surface? {
    guard isAvailable, surface.depth == .u8,
          s2lTable.count == 256, l2sTable.count == 4097,
          let queue, let pso = pipelines["vibrance_rgb8"] else { return nil }
    let w = surface.width, h = surface.height, n = w * h
    guard n > 0,
          let buf = acquireBuffer(length: n * 4),
          let lutBuf = acquireBuffer(length: (256 + 4097) * 4) else { return nil }
    defer { releaseBuffer(buf); releaseBuffer(lutBuf) }

    surface.packRGBA8Parallel(into: buf.contents().assumingMemoryBound(to: UInt8.self))
    let fp = lutBuf.contents().assumingMemoryBound(to: Float.self)
    s2lTable.withUnsafeBufferPointer { fp.update(from: $0.baseAddress!, count: 256) }
    l2sTable.withUnsafeBufferPointer { (fp + 256).update(from: $0.baseAddress!, count: 4097) }

    struct VibParams {
      var count: UInt32
      var vib: Float
      var satScale: Float
      var hasSat: Int32
    }
    var params = VibParams(
      count: UInt32(n),
      vib: Float(vibrance / 100.0),
      satScale: Float(1.0 + saturation / 100.0),
      hasSat: abs(saturation) > 1e-6 ? 1 : 0)

    guard let cb = queue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return nil }
    enc.setComputePipelineState(pso)
    enc.setBuffer(buf, offset: 0, index: 0)
    enc.setBuffer(lutBuf, offset: 0, index: 1)
    enc.setBytes(&params, length: MemoryLayout<VibParams>.size, index: 2)
    dispatch1D(encoder: enc, pipeline: pso, count: n)
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return nil }

    return Surface.fromPackedRGBA8Parallel(
      buf.contents().assumingMemoryBound(to: UInt8.self),
      width: w, height: h, colorEncoding: surface.colorEncoding)
  }

  // MARK: - 4. Bit-Exact Gaussian Blur (Box Schedule & FIR) + Fused Unsharp Mask & High Pass

  public enum BlurPostMode {
    case blurOnly
    case unsharpMask(scale: Double, threshold: Int)
    case highPass
  }

  /// Executes Photoshop 27.2.0's exact integer Gaussian Blur (`r <= 40.0`), optionally fused with
  /// Unsharp Mask or High Pass directly on the Metal GPU (`MAXERR = 0` bit-exact!).
  public func gaussianBlurRGB8(
    _ surface: Surface,
    radius: Double,
    post: BlurPostMode = .blurOnly
  ) -> Surface? {
    guard isAvailable, surface.depth == .u8, radius > 0.05, radius <= 40.0,
          let queue,
          let padPSO = pipelines["pad_u8_to_i32"],
          let boxHPSO = pipelines["box_h_i32"],
          let boxVPSO = pipelines["box_v_i32_div"],
          let firHPSO = pipelines["fir_h_i32"],
          let firVPSO = pipelines["fir_v_i32"],
          let outPSO = pipelines["i32_to_u8"],
          let usmPSO = pipelines["unsharp_combine_u8"],
          let hpPSO = pipelines["highpass_combine_u8"] else { return nil }

    let w = surface.width, h = surface.height, n = w * h
    guard n > 0, let srcU8 = acquireBuffer(length: n * 4) else { return nil }
    defer { releaseBuffer(srcU8) }
    surface.packRGBA8Parallel(into: srcU8.contents().assumingMemoryBound(to: UInt8.self))

    let useBox = radius > 2.0
    let widths = useBox ? PhotoshopCalibratedEngine.gaussianBoxWidths(radius: radius) : []
    let pad = useBox ? widths.reduce(0) { $0 + $1 / 2 } : 0
    let maxW = w + 2 * pad
    let maxH = h + 2 * pad
    let bufBytes = maxW * maxH * 16 // int4 = 16 bytes/pixel
    guard bufBytes <= 512 * 1024 * 1024,
          let bufA = acquireBuffer(length: bufBytes),
          let bufB = acquireBuffer(length: bufBytes) else { return nil }
    defer { releaseBuffer(bufA); releaseBuffer(bufB) }

    guard let cb = queue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return nil }

    // Step 1: Unpack RGBA8 -> int4 (with border replicate pad if useBox)
    struct PadParams { var w: Int32; var h: Int32; var pad: Int32; var curW: Int32; var curH: Int32 }
    var pp = PadParams(w: Int32(w), h: Int32(h), pad: Int32(pad), curW: Int32(maxW), curH: Int32(maxH))
    enc.setComputePipelineState(padPSO)
    enc.setBuffer(srcU8, offset: 0, index: 0)
    enc.setBuffer(bufA, offset: 0, index: 1)
    enc.setBytes(&pp, length: MemoryLayout<PadParams>.size, index: 2)
    dispatch2D(encoder: enc, pipeline: padPSO, width: maxW, height: maxH)

    var curBuf = bufA
    var tmpBuf = bufB

    if useBox {
      let boxChunk = 256
      var curW = maxW, curH = maxH
      for bw in widths {
        let nextW = curW - (bw - 1)
        let nextH = curH - (bw - 1)
        struct BoxHParams { var srcW: Int32; var dstW: Int32; var h: Int32; var bw: Int32; var chunkW: Int32 }
        var hp = BoxHParams(srcW: Int32(curW), dstW: Int32(nextW), h: Int32(curH), bw: Int32(bw), chunkW: Int32(boxChunk))
        enc.setComputePipelineState(boxHPSO)
        enc.setBuffer(curBuf, offset: 0, index: 0)
        enc.setBuffer(tmpBuf, offset: 0, index: 1)
        enc.setBytes(&hp, length: MemoryLayout<BoxHParams>.size, index: 2)
        dispatch2DShaped(encoder: enc, gridW: (nextW + boxChunk - 1) / boxChunk, gridH: curH, tgW: 1, tgH: 64)

        struct BoxVParams { var w: Int32; var srcH: Int32; var dstH: Int32; var bw: Int32; var denom: Int32; var halfD: Int32; var chunkH: Int32 }
        let denom = bw * bw
        var vp = BoxVParams(w: Int32(nextW), srcH: Int32(curH), dstH: Int32(nextH), bw: Int32(bw), denom: Int32(denom), halfD: Int32(denom / 2), chunkH: Int32(boxChunk))
        enc.setComputePipelineState(boxVPSO)
        enc.setBuffer(tmpBuf, offset: 0, index: 0)
        enc.setBuffer(curBuf, offset: 0, index: 1)
        enc.setBytes(&vp, length: MemoryLayout<BoxVParams>.size, index: 2)
        dispatch2DShaped(encoder: enc, gridW: nextW, gridH: (nextH + boxChunk - 1) / boxChunk, tgW: 64, tgH: 1)

        curW = nextW; curH = nextH
      }
    } else {
      let (half, sum, _) = PhotoshopCalibratedEngine.gaussianHalfKernel(radius: radius)
      let rad = half.count - 1
      var full = [Int32](repeating: 0, count: 2 * rad + 1)
      for i in 0...rad { full[rad + i] = Int32(half[i]); full[rad - i] = Int32(half[i]) }
      struct FIRParams { var w: Int32; var h: Int32; var rad: Int32; var sum: Int32; var halfSum: Int32 }
      var fp = FIRParams(w: Int32(w), h: Int32(h), rad: Int32(rad), sum: Int32(sum), halfSum: Int32(sum / 2))
      enc.setComputePipelineState(firHPSO)
      enc.setBuffer(curBuf, offset: 0, index: 0)
      enc.setBuffer(tmpBuf, offset: 0, index: 1)
      enc.setBytes(&fp, length: MemoryLayout<FIRParams>.size, index: 2)
      enc.setBytes(full, length: full.count * 4, index: 3)
      dispatch2D(encoder: enc, pipeline: firHPSO, width: w, height: h)

      enc.setComputePipelineState(firVPSO)
      enc.setBuffer(tmpBuf, offset: 0, index: 0)
      enc.setBuffer(curBuf, offset: 0, index: 1)
      enc.setBytes(&fp, length: MemoryLayout<FIRParams>.size, index: 2)
      enc.setBytes(full, length: full.count * 4, index: 3)
      dispatch2D(encoder: enc, pipeline: firVPSO, width: w, height: h)
    }

    // Step 3: Write back or fuse Unsharp Mask / High Pass directly into srcU8!
    switch post {
    case .blurOnly:
      var countU32 = UInt32(n)
      enc.setComputePipelineState(outPSO)
      enc.setBuffer(curBuf, offset: 0, index: 0)
      enc.setBuffer(srcU8, offset: 0, index: 1)
      enc.setBytes(&countU32, length: 4, index: 2)
      dispatch1D(encoder: enc, pipeline: outPSO, count: n)
    case .unsharpMask(let scale, let threshold):
      struct USMParams { var count: UInt32; var scale: Float; var threshold: Int32 }
      var up = USMParams(count: UInt32(n), scale: Float(scale), threshold: Int32(threshold))
      enc.setComputePipelineState(usmPSO)
      enc.setBuffer(srcU8, offset: 0, index: 0)
      enc.setBuffer(curBuf, offset: 0, index: 1)
      enc.setBytes(&up, length: MemoryLayout<USMParams>.size, index: 2)
      dispatch1D(encoder: enc, pipeline: usmPSO, count: n)
    case .highPass:
      var countU32 = UInt32(n)
      enc.setComputePipelineState(hpPSO)
      enc.setBuffer(srcU8, offset: 0, index: 0)
      enc.setBuffer(curBuf, offset: 0, index: 1)
      enc.setBytes(&countU32, length: 4, index: 2)
      dispatch1D(encoder: enc, pipeline: hpPSO, count: n)
    }

    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return nil }

    return Surface.fromPackedRGBA8Parallel(
      srcU8.contents().assumingMemoryBound(to: UInt8.self),
      width: w, height: h, colorEncoding: surface.colorEncoding)
  }

  /// GPU-accelerated 2D integer odd-box schedule on an arbitrary flat `Int32` RGBA plane (used by
  /// Layer Style Drop Shadow / Outer Glow / Inner Glow / Bevel & Emboss / Mask Feather!).
  public func blurInt32Plane(
    _ src: [Int32],
    width w: Int,
    height h: Int,
    boxWidths widths: [Int]
  ) -> [Int32]? {
    guard isAvailable, !widths.isEmpty, src.count == w * h * 4,
          let queue,
          let boxHPSO = pipelines["box_h_i32"],
          let boxVPSO = pipelines["box_v_i32_div"] else { return nil }
    let pad = widths.reduce(0) { $0 + $1 / 2 }
    let maxW = w + 2 * pad, maxH = h + 2 * pad
    let bufBytes = maxW * maxH * 16
    guard bufBytes <= 256 * 1024 * 1024,
          let bufA = acquireBuffer(length: bufBytes),
          let bufB = acquireBuffer(length: bufBytes) else { return nil }
    defer { releaseBuffer(bufA); releaseBuffer(bufB) }

    // Border-replicate pad src into bufA in parallel across rows
    let dstPtr = bufA.contents().assumingMemoryBound(to: Int32.self)
    src.withUnsafeBufferPointer { sbp in
      let sBase = sbp.baseAddress!
      DispatchQueue.concurrentPerform(iterations: maxH) { y in
        let sy = min(h - 1, max(0, y - pad))
        let sRow = sBase + sy * w * 4
        let dRow = dstPtr + y * maxW * 4
        // Left pad
        for x in 0..<pad {
          let d = dRow + x * 4
          d[0] = sRow[0]; d[1] = sRow[1]; d[2] = sRow[2]; d[3] = sRow[3]
        }
        // Center copy
        (dRow + pad * 4).update(from: sRow, count: w * 4)
        // Right pad
        let last = sRow + (w - 1) * 4
        for x in (pad + w)..<maxW {
          let d = dRow + x * 4
          d[0] = last[0]; d[1] = last[1]; d[2] = last[2]; d[3] = last[3]
        }
      }
    }

    guard let cb = queue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return nil }
    let boxChunk = 256
    var curW = maxW, curH = maxH
    for bw in widths {
      let nextW = curW - (bw - 1)
      let nextH = curH - (bw - 1)
      struct BoxHParams { var srcW: Int32; var dstW: Int32; var h: Int32; var bw: Int32; var chunkW: Int32 }
      var hp = BoxHParams(srcW: Int32(curW), dstW: Int32(nextW), h: Int32(curH), bw: Int32(bw), chunkW: Int32(boxChunk))
      enc.setComputePipelineState(boxHPSO)
      enc.setBuffer(bufA, offset: 0, index: 0)
      enc.setBuffer(bufB, offset: 0, index: 1)
      enc.setBytes(&hp, length: MemoryLayout<BoxHParams>.size, index: 2)
      dispatch2DShaped(encoder: enc, gridW: (nextW + boxChunk - 1) / boxChunk, gridH: curH, tgW: 1, tgH: 64)

      struct BoxVParams { var w: Int32; var srcH: Int32; var dstH: Int32; var bw: Int32; var denom: Int32; var halfD: Int32; var chunkH: Int32 }
      let denom = bw * bw
      var vp = BoxVParams(w: Int32(nextW), srcH: Int32(curH), dstH: Int32(nextH), bw: Int32(bw), denom: Int32(denom), halfD: Int32(denom / 2), chunkH: Int32(boxChunk))
      enc.setComputePipelineState(boxVPSO)
      enc.setBuffer(bufB, offset: 0, index: 0)
      enc.setBuffer(bufA, offset: 0, index: 1)
      enc.setBytes(&vp, length: MemoryLayout<BoxVParams>.size, index: 2)
      dispatch2DShaped(encoder: enc, gridW: nextW, gridH: (nextH + boxChunk - 1) / boxChunk, tgW: 64, tgH: 1)
      curW = nextW; curH = nextH
    }
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return nil }

    let outPtr = bufA.contents().assumingMemoryBound(to: Int32.self)
    return Array(UnsafeBufferPointer(start: outPtr, count: w * h * 4))
  }

  // MARK: - 5. Bit-Exact Motion Blur (RGB8, 0° & Oblique 3-Pass Keys Bicubic)

  public func motionBlurRGB8(_ surface: Surface, angle: Double, distance: Double) -> Surface? {
    guard isAvailable, surface.depth == .u8,
          let queue,
          let boxHPSO = pipelines["motion_blur_box_h_i32"],
          let shearPSO = pipelines["motion_blur_v_shear_i32"],
          let outPSO = pipelines["i32_to_u8"] else { return nil }

    let dist = max(0, Int(distance.rounded()))
    guard dist > 0 else { return surface }
    var normAngle = angle.truncatingRemainder(dividingBy: 180.0)
    if normAngle > 90.0 { normAngle -= 180.0 }
    if normAngle <= -90.0 { normAngle += 180.0 }
    let transpose = abs(normAngle) > 45.0
    let theta = transpose ? (normAngle > 0 ? 90.0 - normAngle : -90.0 - normAngle) : normAngle
    let rad = theta * .pi / 180.0
    let dxTotal = Int((Double(dist) * cos(rad)).rounded(.toNearestOrEven))
    let dyTotal = Int((Double(dist) * sin(rad)).rounded(.toNearestOrEven))
    let slope = dxTotal > 0 ? Double(dyTotal) / Double(dxTotal) : 0.0
    let w0 = surface.width, h0 = surface.height
    let w = transpose ? h0 : w0
    let h = transpose ? w0 : h0
    let taps = max(1, dxTotal + 1)
    let left = (taps - 1) / 2
    let right = (taps - 1) - left
    let bias = max(0, (taps - 2) / 2)

    let padY = abs(slope) < 1e-6 ? 0 : (Int(ceil(abs(slope) * Double(w))) + 4)
    let hs = h + 2 * padY
    let bigBytes = w * hs * 16
    guard bigBytes <= 1024 * 1024 * 1024,
          let rawU8 = acquireBuffer(length: w0 * h0 * 4),
          let bufA = acquireBuffer(length: bigBytes),
          let bufB = acquireBuffer(length: bigBytes) else { return nil }
    defer { releaseBuffer(rawU8); releaseBuffer(bufA); releaseBuffer(bufB) }

    surface.packRGBA8Parallel(into: rawU8.contents().assumingMemoryBound(to: UInt8.self))
    let u8Ptr = rawU8.contents().assumingMemoryBound(to: UInt8.self)
    let aPtr = bufA.contents().assumingMemoryBound(to: Int32.self)
    DispatchQueue.concurrentPerform(iterations: h) { y in
      let dRow = aPtr + y * w * 4
      if !transpose {
        let sRow = u8Ptr + y * w * 4
        for x in 0..<(w * 4) { dRow[x] = Int32(sRow[x]) }
      } else {
        for x in 0..<w {
          let si = (x * w0 + y) * 4
          let di = x * 4
          dRow[di] = Int32(u8Ptr[si]); dRow[di + 1] = Int32(u8Ptr[si + 1])
          dRow[di + 2] = Int32(u8Ptr[si + 2]); dRow[di + 3] = Int32(u8Ptr[si + 3])
        }
      }
    }

    guard let cb = queue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return nil }

    let mbChunk = 256
    let finalBuf: MTLBuffer
    if abs(slope) < 1e-6 {
      struct MBoxParams { var w: Int32; var h: Int32; var left: Int32; var right: Int32; var taps: Int32; var bias: Int32; var chunkW: Int32 }
      var mp = MBoxParams(w: Int32(w), h: Int32(h), left: Int32(left), right: Int32(right), taps: Int32(taps), bias: Int32(bias), chunkW: Int32(mbChunk))
      enc.setComputePipelineState(boxHPSO)
      enc.setBuffer(bufA, offset: 0, index: 0)
      enc.setBuffer(bufB, offset: 0, index: 1)
      enc.setBytes(&mp, length: MemoryLayout<MBoxParams>.size, index: 2)
      dispatch2DShaped(encoder: enc, gridW: (w + mbChunk - 1) / mbChunk, gridH: h, tgW: 1, tgH: 64)
      finalBuf = bufB
    } else {
      var shifts = [Float](repeating: 0, count: w)
      for x in 0..<w { shifts[x] = Float(((Double(x) + 0.5) * slope * 256.0).rounded() / 256.0) }
      guard let shiftBuf = acquireBuffer(length: w * 4) else { return nil }
      defer { releaseBuffer(shiftBuf) }
      shifts.withUnsafeBufferPointer {
        shiftBuf.contents().assumingMemoryBound(to: Float.self).update(from: $0.baseAddress!, count: w)
      }

      struct ShearParams { var w: Int32; var inH: Int32; var outH: Int32; var padY: Int32; var sign: Float; var maxVal: Int32 }
      // Pass 1: forward vertical shear (bufA -> bufB)
      var sp1 = ShearParams(w: Int32(w), inH: Int32(h), outH: Int32(hs), padY: Int32(padY), sign: -1.0, maxVal: 255)
      enc.setComputePipelineState(shearPSO)
      enc.setBuffer(bufA, offset: 0, index: 0)
      enc.setBuffer(bufB, offset: 0, index: 1)
      enc.setBuffer(shiftBuf, offset: 0, index: 2)
      enc.setBytes(&sp1, length: MemoryLayout<ShearParams>.size, index: 3)
      dispatch2D(encoder: enc, pipeline: shearPSO, width: w, height: hs)

      // Pass 2: 1D horizontal box blur (bufB -> bufA)
      struct MBoxParams { var w: Int32; var h: Int32; var left: Int32; var right: Int32; var taps: Int32; var bias: Int32; var chunkW: Int32 }
      var mp = MBoxParams(w: Int32(w), h: Int32(hs), left: Int32(left), right: Int32(right), taps: Int32(taps), bias: Int32(bias), chunkW: Int32(mbChunk))
      enc.setComputePipelineState(boxHPSO)
      enc.setBuffer(bufB, offset: 0, index: 0)
      enc.setBuffer(bufA, offset: 0, index: 1)
      enc.setBytes(&mp, length: MemoryLayout<MBoxParams>.size, index: 2)
      dispatch2DShaped(encoder: enc, gridW: (w + mbChunk - 1) / mbChunk, gridH: hs, tgW: 1, tgH: 64)

      // Pass 3: inverse vertical shear (bufA -> bufB)
      var sp3 = ShearParams(w: Int32(w), inH: Int32(hs), outH: Int32(h), padY: Int32(padY), sign: 1.0, maxVal: 255)
      enc.setComputePipelineState(shearPSO)
      enc.setBuffer(bufA, offset: 0, index: 0)
      enc.setBuffer(bufB, offset: 0, index: 1)
      enc.setBuffer(shiftBuf, offset: 0, index: 2)
      enc.setBytes(&sp3, length: MemoryLayout<ShearParams>.size, index: 3)
      dispatch2D(encoder: enc, pipeline: shearPSO, width: w, height: h)
      finalBuf = bufB
    }

    if !transpose {
      var countU32 = UInt32(w * h)
      enc.setComputePipelineState(outPSO)
      enc.setBuffer(finalBuf, offset: 0, index: 0)
      enc.setBuffer(rawU8, offset: 0, index: 1)
      enc.setBytes(&countU32, length: 4, index: 2)
      dispatch1D(encoder: enc, pipeline: outPSO, count: w * h)
    }
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return nil }

    if transpose {
      let fPtr = finalBuf.contents().assumingMemoryBound(to: Int32.self)
      DispatchQueue.concurrentPerform(iterations: h0) { y0 in
        let dRow = u8Ptr + y0 * w0 * 4
        for x0 in 0..<w0 {
          let si = (x0 * w + y0) * 4
          let di = x0 * 4
          dRow[di] = UInt8(min(255, max(0, fPtr[si])))
          dRow[di + 1] = UInt8(min(255, max(0, fPtr[si + 1])))
          dRow[di + 2] = UInt8(min(255, max(0, fPtr[si + 2])))
          dRow[di + 3] = UInt8(min(255, max(0, fPtr[si + 3])))
        }
      }
    }

    return Surface.fromPackedRGBA8Parallel(
      u8Ptr, width: w0, height: h0, colorEncoding: surface.colorEncoding)
  }

  // MARK: - 6. Surface Blur (RGB8)

  public func surfaceBlurRGB8(_ surface: Surface, radius: Int, threshold: Int) -> Surface? {
    guard isAvailable, surface.depth == .u8, radius >= 1, radius <= 40,
          let queue, let pso = pipelines["surface_blur_u8"] else { return nil }
    let w = surface.width, h = surface.height, n = w * h
    guard n > 0,
          let srcBuf = acquireBuffer(length: n * 4),
          let dstBuf = acquireBuffer(length: n * 4) else { return nil }
    defer { releaseBuffer(srcBuf); releaseBuffer(dstBuf) }

    surface.packRGBA8Parallel(into: srcBuf.contents().assumingMemoryBound(to: UInt8.self))

    struct SBParams { var w: Int32; var h: Int32; var rad: Int32; var thresh: Int32 }
    var sp = SBParams(w: Int32(w), h: Int32(h), rad: Int32(radius), thresh: Int32(max(2, threshold)))
    guard let cb = queue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return nil }
    enc.setComputePipelineState(pso)
    enc.setBuffer(srcBuf, offset: 0, index: 0)
    enc.setBuffer(dstBuf, offset: 0, index: 1)
    enc.setBytes(&sp, length: MemoryLayout<SBParams>.size, index: 2)
    dispatch2D(encoder: enc, pipeline: pso, width: w, height: h)
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return nil }

    return Surface.fromPackedRGBA8Parallel(
      dstBuf.contents().assumingMemoryBound(to: UInt8.self),
      width: w, height: h, colorEncoding: surface.colorEncoding)
  }

  // MARK: - 3b. Photo Filter (RGB8, ACE XYZ_D50 + Optional Color Blend)

  public func applyPhotoFilterRGB8(
    _ surface: Surface,
    s2lLUT: [Float],
    l2sLUT: [Float],
    mf: (Float, Float, Float, Float, Float, Float, Float, Float, Float),
    sc: (Float, Float, Float),
    inv: (Float, Float, Float, Float, Float, Float, Float, Float, Float),
    preserveLuminosity: Bool
  ) -> Surface? {
    guard isAvailable, surface.depth == .u8,
          s2lLUT.count == 256, l2sLUT.count == 4097,
          let queue, let pso = pipelines["photo_filter_rgb8"] else { return nil }
    let w = surface.width, h = surface.height, n = w * h
    guard n > 0,
          let buf = acquireBuffer(length: n * 4),
          let lutBuf = acquireBuffer(length: (256 + 4097) * 4) else { return nil }
    defer { releaseBuffer(buf); releaseBuffer(lutBuf) }

    surface.packRGBA8Parallel(into: buf.contents().assumingMemoryBound(to: UInt8.self))
    let lp = lutBuf.contents().assumingMemoryBound(to: Float.self)
    s2lLUT.withUnsafeBufferPointer { lp.update(from: $0.baseAddress!, count: 256) }
    l2sLUT.withUnsafeBufferPointer { (lp + 256).update(from: $0.baseAddress!, count: 4097) }

    struct PFParams {
      var count: UInt32
      var preserve: UInt32
      var mf00: Float; var mf01: Float; var mf02: Float
      var mf10: Float; var mf11: Float; var mf12: Float
      var mf20: Float; var mf21: Float; var mf22: Float
      var scX: Float; var scY: Float; var scZ: Float
      var i00: Float; var i01: Float; var i02: Float
      var i10: Float; var i11: Float; var i12: Float
      var i20: Float; var i21: Float; var i22: Float
    }
    var params = PFParams(
      count: UInt32(n), preserve: preserveLuminosity ? 1 : 0,
      mf00: mf.0, mf01: mf.1, mf02: mf.2,
      mf10: mf.3, mf11: mf.4, mf12: mf.5,
      mf20: mf.6, mf21: mf.7, mf22: mf.8,
      scX: sc.0, scY: sc.1, scZ: sc.2,
      i00: inv.0, i01: inv.1, i02: inv.2,
      i10: inv.3, i11: inv.4, i12: inv.5,
      i20: inv.6, i21: inv.7, i22: inv.8)

    guard let cb = queue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return nil }
    enc.setComputePipelineState(pso)
    enc.setBuffer(buf, offset: 0, index: 0)
    enc.setBuffer(lutBuf, offset: 0, index: 1)
    enc.setBytes(&params, length: MemoryLayout<PFParams>.size, index: 2)
    dispatch1D(encoder: enc, pipeline: pso, count: n)
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return nil }

    return Surface.fromPackedRGBA8Parallel(
      buf.contents().assumingMemoryBound(to: UInt8.self),
      width: w, height: h, colorEncoding: surface.colorEncoding)
  }

  // MARK: - 7. Mosaic (RGB8 — 2-pass cell average + fill)

  public func mosaicRGB8(_ surface: Surface, cellSize: Int) -> Surface? {
    guard isAvailable, surface.depth == .u8, cellSize >= 2,
          let queue,
          let psoAvg = pipelines["mosaic_avg_u8"],
          let psoFill = pipelines["mosaic_fill_u8"] else { return nil }
    let w = surface.width, h = surface.height, n = w * h
    let cols = (w + cellSize - 1) / cellSize
    let rows = (h + cellSize - 1) / cellSize
    guard n > 0, cols > 0, rows > 0,
          let srcBuf = acquireBuffer(length: n * 4),
          let cellBuf = acquireBuffer(length: cols * rows * 4),
          let dstBuf = acquireBuffer(length: n * 4) else { return nil }
    defer { releaseBuffer(srcBuf); releaseBuffer(cellBuf); releaseBuffer(dstBuf) }

    surface.packRGBA8Parallel(into: srcBuf.contents().assumingMemoryBound(to: UInt8.self))

    struct MosParams { var w: Int32; var h: Int32; var cell: Int32; var cols: Int32; var rows: Int32 }
    var mp = MosParams(w: Int32(w), h: Int32(h), cell: Int32(cellSize), cols: Int32(cols), rows: Int32(rows))
    guard let cb = queue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return nil }
    enc.setComputePipelineState(psoAvg)
    enc.setBuffer(srcBuf, offset: 0, index: 0)
    enc.setBuffer(cellBuf, offset: 0, index: 1)
    enc.setBytes(&mp, length: MemoryLayout<MosParams>.size, index: 2)
    dispatch2D(encoder: enc, pipeline: psoAvg, width: cols, height: rows)

    enc.setComputePipelineState(psoFill)
    enc.setBuffer(cellBuf, offset: 0, index: 0)
    enc.setBuffer(dstBuf, offset: 0, index: 1)
    enc.setBytes(&mp, length: MemoryLayout<MosParams>.size, index: 2)
    dispatch2D(encoder: enc, pipeline: psoFill, width: w, height: h)

    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return nil }

    return Surface.fromPackedRGBA8Parallel(
      dstBuf.contents().assumingMemoryBound(to: UInt8.self),
      width: w, height: h, colorEncoding: surface.colorEncoding)
  }

  // MARK: - 7b. Master Hue/Saturation & 3x3 Sharpen / Sharpen More (RGB8, 0-bit exact)

  public func hueSatMasterRGB8(
    _ surface: Surface,
    hShift: Int,
    sat: Int,
    sBytePos: Int,
    sByteNeg: Int,
    light: Int,
    lScale: Int
  ) -> Surface? {
    guard isAvailable, surface.depth == .u8,
          let queue, let pso = pipelines["hue_sat_master_rgb8"] else { return nil }
    let w = surface.width, h = surface.height, n = w * h
    guard n > 0,
          let srcBuf = acquireBuffer(length: n * 4),
          let dstBuf = acquireBuffer(length: n * 4) else { return nil }
    defer { releaseBuffer(srcBuf); releaseBuffer(dstBuf) }

    surface.packRGBA8Parallel(into: srcBuf.contents().assumingMemoryBound(to: UInt8.self))

    struct HSParams {
      var count: UInt32
      var hShift: Int32
      var sat: Int32
      var sBytePos: Int32
      var sByteNeg: Int32
      var light: Int32
      var lScale: Int32
    }
    var hp = HSParams(
      count: UInt32(n),
      hShift: Int32(hShift),
      sat: Int32(sat),
      sBytePos: Int32(sBytePos),
      sByteNeg: Int32(sByteNeg),
      light: Int32(light),
      lScale: Int32(lScale)
    )
    guard let cb = queue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return nil }
    enc.setComputePipelineState(pso)
    enc.setBuffer(srcBuf, offset: 0, index: 0)
    enc.setBuffer(dstBuf, offset: 0, index: 1)
    enc.setBytes(&hp, length: MemoryLayout<HSParams>.size, index: 2)
    dispatch1D(encoder: enc, pipeline: pso, count: n)
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return nil }

    return Surface.fromPackedRGBA8Parallel(
      dstBuf.contents().assumingMemoryBound(to: UInt8.self),
      width: w, height: h, colorEncoding: surface.colorEncoding)
  }

  public func convolve3x3CrossRGB8(
    _ surface: Surface,
    center: Int,
    ortho: Int,
    diag: Int,
    shift: Int,
    bias: Int
  ) -> Surface? {
    guard isAvailable, surface.depth == .u8,
          let queue, let pso = pipelines["convolve3x3_cross_u8"] else { return nil }
    let w = surface.width, h = surface.height, n = w * h
    guard n > 0,
          let srcBuf = acquireBuffer(length: n * 4),
          let dstBuf = acquireBuffer(length: n * 4) else { return nil }
    defer { releaseBuffer(srcBuf); releaseBuffer(dstBuf) }

    surface.packRGBA8Parallel(into: srcBuf.contents().assumingMemoryBound(to: UInt8.self))

    struct ConvParams {
      var w: Int32; var h: Int32
      var center: Int32; var ortho: Int32; var diag: Int32
      var shift: Int32; var bias: Int32
    }
    var cp = ConvParams(
      w: Int32(w), h: Int32(h),
      center: Int32(center), ortho: Int32(ortho), diag: Int32(diag),
      shift: Int32(shift), bias: Int32(bias)
    )
    guard let cb = queue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return nil }
    enc.setComputePipelineState(pso)
    enc.setBuffer(srcBuf, offset: 0, index: 0)
    enc.setBuffer(dstBuf, offset: 0, index: 1)
    enc.setBytes(&cp, length: MemoryLayout<ConvParams>.size, index: 2)
    dispatch2D(encoder: enc, pipeline: pso, width: w, height: h)
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return nil }

    return Surface.fromPackedRGBA8Parallel(
      dstBuf.contents().assumingMemoryBound(to: UInt8.self),
      width: w, height: h, colorEncoding: surface.colorEncoding)
  }

  // MARK: - 8. Geometric Distorts (Twirl, Spherize, Pinch — RGB8)

  public func twirlRGB8(_ surface: Surface, angle: Double) -> Surface? {
    guard isAvailable, surface.depth == .u8,
          let queue, let pso = pipelines["twirl_u8"] else { return nil }
    let w = surface.width, h = surface.height, n = w * h
    guard n > 0,
          let srcBuf = acquireBuffer(length: n * 4),
          let dstBuf = acquireBuffer(length: n * 4) else { return nil }
    defer { releaseBuffer(srcBuf); releaseBuffer(dstBuf) }

    surface.packRGBA8Parallel(into: srcBuf.contents().assumingMemoryBound(to: UInt8.self))

    struct TwirlParams { var w: Int32; var h: Int32; var angle: Float }
    var tp = TwirlParams(w: Int32(w), h: Int32(h), angle: Float(angle))
    var trig = [SIMD2<Float>](repeating: .zero, count: 128)
    for idx in 1..<128 {
      let t = (128.0 - Double(idx)) / 128.0
      let th = -(angle * t * t) / 57.0
      trig[idx] = SIMD2<Float>(Float(cos(th)), Float(sin(th)))
    }
    guard let cb = queue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return nil }
    enc.setComputePipelineState(pso)
    enc.setBuffer(srcBuf, offset: 0, index: 0)
    enc.setBuffer(dstBuf, offset: 0, index: 1)
    enc.setBytes(&tp, length: MemoryLayout<TwirlParams>.size, index: 2)
    enc.setBytes(&trig, length: 128 * MemoryLayout<SIMD2<Float>>.stride, index: 3)
    dispatch2D(encoder: enc, pipeline: pso, width: w, height: h)
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return nil }

    return Surface.fromPackedRGBA8Parallel(
      dstBuf.contents().assumingMemoryBound(to: UInt8.self),
      width: w, height: h, colorEncoding: surface.colorEncoding)
  }

  public func spherizeRGB8(_ surface: Surface, amount: Double, mode: DistortionSettings.Sphere) -> Surface? {
    guard isAvailable, surface.depth == .u8,
          let queue, let pso = pipelines["spherize_u8"] else { return nil }
    let w = surface.width, h = surface.height, n = w * h
    guard n > 0,
          let srcBuf = acquireBuffer(length: n * 4),
          let dstBuf = acquireBuffer(length: n * 4) else { return nil }
    defer { releaseBuffer(srcBuf); releaseBuffer(dstBuf) }

    surface.packRGBA8Parallel(into: srcBuf.contents().assumingMemoryBound(to: UInt8.self))

    let modeCode: Int32 = mode == .normal ? 0 : (mode == .horizontalOnly ? 1 : 2)
    struct SphParams { var w: Int32; var h: Int32; var amount: Float; var mode: Int32 }
    var sp = SphParams(w: Int32(w), h: Int32(h), amount: Float(amount / 100.0), mode: modeCode)
    guard let cb = queue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return nil }
    enc.setComputePipelineState(pso)
    enc.setBuffer(srcBuf, offset: 0, index: 0)
    enc.setBuffer(dstBuf, offset: 0, index: 1)
    enc.setBytes(&sp, length: MemoryLayout<SphParams>.size, index: 2)
    dispatch2D(encoder: enc, pipeline: pso, width: w, height: h)
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return nil }

    return Surface.fromPackedRGBA8Parallel(
      dstBuf.contents().assumingMemoryBound(to: UInt8.self),
      width: w, height: h, colorEncoding: surface.colorEncoding)
  }

  public func pinchRGB8(_ surface: Surface, amount: Double) -> Surface? {
    guard isAvailable, surface.depth == .u8,
          let queue, let pso = pipelines["pinch_u8"] else { return nil }
    let w = surface.width, h = surface.height, n = w * h
    guard n > 0,
          let srcBuf = acquireBuffer(length: n * 4),
          let dstBuf = acquireBuffer(length: n * 4) else { return nil }
    defer { releaseBuffer(srcBuf); releaseBuffer(dstBuf) }

    surface.packRGBA8Parallel(into: srcBuf.contents().assumingMemoryBound(to: UInt8.self))

    struct PinchParams { var w: Int32; var h: Int32; var k: Float }
    var pp = PinchParams(w: Int32(w), h: Int32(h), k: Float(amount / 128.0))
    guard let cb = queue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return nil }
    enc.setComputePipelineState(pso)
    enc.setBuffer(srcBuf, offset: 0, index: 0)
    enc.setBuffer(dstBuf, offset: 0, index: 1)
    enc.setBytes(&pp, length: MemoryLayout<PinchParams>.size, index: 2)
    dispatch2D(encoder: enc, pipeline: pso, width: w, height: h)
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return nil }

    return Surface.fromPackedRGBA8Parallel(
      dstBuf.contents().assumingMemoryBound(to: UInt8.self),
      width: w, height: h, colorEncoding: surface.colorEncoding)
  }

  // MARK: - Apple Silicon Unified-Memory Single-CommandBuffer Batch Engine (M1-M5+)

  public enum GpuBatchOp: Sendable {
    case gaussianBlur(Double)
    case unsharpMask(amount: Double, radius: Double, threshold: Int)
    case highPass(Double)
    case motionBlur(angle: Double, distance: Double)
    case median(Int)
    case lutRGB8(r: [UInt8], g: [UInt8], b: [UInt8], skipZeroAlpha: Bool)
    case hueSatMaster(hue: Int, sat: Int, light: Int)
    case sharpen3x3
    case sharpenMore3x3
    case invert
    case desaturate
  }

  public func supportsBatchOp(_ op: GpuBatchOp) -> Bool {
    guard isAvailable else { return false }
    switch op {
    case .gaussianBlur(let r), .highPass(let r):
      return r <= 120.0
    case .unsharpMask(_, let r, _):
      return r <= 120.0
    case .median(let r):
      return r >= 1 && r <= 40
    default:
      return true
    }
  }

  private func ensureBatchBuffer(_ slot: inout MTLBuffer?, length: Int) -> MTLBuffer? {
    guard let device, length > 0 else { return nil }
    let aligned = ((length + 65_535) / 65_536) * 65_536
    if let existing = slot, existing.length >= aligned { return existing }
    let fresh = device.makeBuffer(length: aligned, options: .storageModeShared)
    slot = fresh
    return fresh
  }

  /// Executes an entire sequence of GPU operations on `sourceSurface` inside ONE single Metal
  /// command buffer (using compact `uchar4`/`ushort4` kernels, 800 GB/s `MTLBlitCommandEncoder`
  /// source caching, and true heterogeneous CPU+GPU UMA concurrency for Median `r >= 6`).
  /// Always commits and calls `waitUntilCompleted()`; returns `Surface` when `writeback == true`.
  public func executeBatch(
    sourceSurface: Surface,
    sourceKey: UInt64,
    ops: [GpuBatchOp],
    writeback: Bool
  ) -> Surface? {
    guard isAvailable, sourceSurface.depth == .u8, !ops.isEmpty,
          let device, let queue else { return nil }
    guard ops.allSatisfy({ supportsBatchOp($0) }) else { return nil }
    let w = sourceSurface.width, h = sourceSurface.height, n = w * h
    guard n > 0 else { return nil }
    let imgBytes = n * 4

    // Compute high-water-mark compact scratch size (uchar4/ushort4: 2.7x-4x smaller than int4!)
    var workBytes = n * 8
    for op in ops {
      switch op {
      case .gaussianBlur(let r), .unsharpMask(_, let r, _), .highPass(let r):
        if r > 2.0 {
          let widths = r <= 40.0
            ? PhotoshopCalibratedEngine.gaussianBoxWidths(radius: r)
            : { let bw = Int((2.0 * r).rounded()) | 1; return [bw, bw, bw] }()
          let pad = widths.reduce(0) { $0 + $1 / 2 }
          workBytes = max(workBytes, (w + 2 * pad) * (h + 2 * pad) * 8)
        }
      case .motionBlur(let angle, let distance):
        let dist = max(0, Int(distance.rounded()))
        if dist > 0 {
          var na = angle.truncatingRemainder(dividingBy: 180.0)
          if na > 90.0 { na -= 180.0 }
          if na <= -90.0 { na += 180.0 }
          let tr = abs(na) > 45.0
          let theta = tr ? (na > 0 ? 90.0 - na : -90.0 - na) : na
          let rad = theta * .pi / 180.0
          let dxT = Int((Double(dist) * cos(rad)).rounded(.toNearestOrEven))
          let dyT = Int((Double(dist) * sin(rad)).rounded(.toNearestOrEven))
          let slope = dxT > 0 ? Double(dyT) / Double(dxT) : 0.0
          let mw = tr ? h : w, mh = tr ? w : h
          let padY = abs(slope) < 1e-6 ? 0 : (Int(ceil(abs(slope) * Double(mw))) + 4)
          workBytes = max(workBytes, mw * (mh + 2 * padY) * 4)
        }
      default: break
      }
    }

    batchLock.lock()
    defer { batchLock.unlock() }

    guard let img0 = ensureBatchBuffer(&batchPool.img0, length: imgBytes),
          let img1 = ensureBatchBuffer(&batchPool.img1, length: imgBytes),
          let workA = ensureBatchBuffer(&batchPool.workA, length: workBytes),
          let workB = ensureBatchBuffer(&batchPool.workB, length: workBytes) else { return nil }

    let useSourceCache = sourceKey != 0
    let blitFromCache: MTLBuffer?
    if useSourceCache {
      if batchPool.srcKey == sourceKey && batchPool.srcW == w && batchPool.srcH == h,
         let cached = batchPool.srcBuf {
        blitFromCache = cached
      } else {
        guard let cached = ensureBatchBuffer(&batchPool.srcBuf, length: imgBytes) else { return nil }
        sourceSurface.packRGBA8Parallel(into: cached.contents().assumingMemoryBound(to: UInt8.self))
        batchPool.srcKey = sourceKey
        batchPool.srcW = w
        batchPool.srcH = h
        blitFromCache = cached
      }
    } else {
      sourceSurface.packRGBA8Parallel(into: img0.contents().assumingMemoryBound(to: UInt8.self))
      blitFromCache = nil
    }

    guard var cb = queue.makeCommandBuffer() else { return nil }
    if let cached = blitFromCache {
      guard let blit = cb.makeBlitCommandEncoder() else { return nil }
      blit.copy(from: cached, sourceOffset: 0, to: img0, destinationOffset: 0, size: imgBytes)
      blit.endEncoding()
    }

    var curIs0 = true
    guard var enc = cb.makeComputeCommandEncoder() else { return nil }

    for op in ops {
      let curBuf = curIs0 ? img0 : img1
      let altBuf = curIs0 ? img1 : img0
      switch op {
      case .gaussianBlur(let r):
        encodeCompactGaussianChain(
          enc: enc, origBuf: curBuf, workA: workA, workB: workB,
          w: w, h: h, radius: r, mode: 0, usmScale: 0, usmThreshold: 0)
      case .unsharpMask(let amount, let r, let threshold):
        if amount > 0 && r > 0.05 {
          encodeCompactGaussianChain(
            enc: enc, origBuf: curBuf, workA: workA, workB: workB,
            w: w, h: h, radius: r, mode: 1, usmScale: Float(amount / 100.0), usmThreshold: Int32(threshold))
        }
      case .highPass(let r):
        encodeCompactGaussianChain(
          enc: enc, origBuf: curBuf, workA: workA, workB: workB,
          w: w, h: h, radius: r, mode: 2, usmScale: 0, usmThreshold: 0)
      case .motionBlur(let angle, let distance):
        encodeCompactMotionBlur(
          device: device, enc: enc, origBuf: curBuf, workA: workA, workB: workB,
          w0: w, h0: h, angle: angle, distance: distance)
      case .median(let r):
        if r > 0 {
          if r >= 6 && n >= 262_144 && h >= 256 {
            // True Heterogeneous Apple Silicon UMA Concurrent Median:
            // GPU runs top band [0..<splitY) while all CPU cores run bottom band [splitY..<h)
            // simultaneously on the exact same StorageModeShared buffers!
            enc.endEncoding()
            cb.commit()
            cb.waitUntilCompleted()

            let gpuPct = (r <= 10) ? 50 : 36
            let splitY = min(h - 64, (((h * gpuPct) / 100) + 63) / 64 * 64)
            if let cbMed = queue.makeCommandBuffer(),
               let encMed = cbMed.makeComputeCommandEncoder() {
              encodeMedianSRAMBand(
                enc: encMed, srcBuf: curBuf, dstBuf: altBuf,
                w: w, h: h, radius: r, yStart: 0, yEnd: splitY)
              encMed.endEncoding()
              cbMed.commit()

              let srcPtr = curBuf.contents().assumingMemoryBound(to: UInt8.self)
              let dstPtr = altBuf.contents().assumingMemoryBound(to: UInt8.self)
              PhotoshopCalibratedEngine.medianRGBA8Band(
                src: srcPtr, dst: dstPtr, width: w, height: h, radius: r, yStart: splitY, yEnd: h)
              cbMed.waitUntilCompleted()
            }
            curIs0.toggle()
            guard let nextCB = queue.makeCommandBuffer(),
                  let nextEnc = nextCB.makeComputeCommandEncoder() else { return nil }
            cb = nextCB
            enc = nextEnc
          } else {
            encodeMedianSRAMBand(
              enc: enc, srcBuf: curBuf, dstBuf: altBuf,
              w: w, h: h, radius: r, yStart: 0, yEnd: h)
            curIs0.toggle()
          }
        }
      case .lutRGB8(let rLUT, let gLUT, let bLUT, let skipZeroAlpha):
        if let pso = pipelines["lut_rgb8"], rLUT.count == 256, gLUT.count == 256, bLUT.count == 256 {
          var combined = [UInt8](repeating: 0, count: 768)
          for i in 0..<256 {
            combined[i] = rLUT[i]; combined[256 + i] = gLUT[i]; combined[512 + i] = bLUT[i]
          }
          struct LUT8Params { var count: UInt32; var skipZeroAlpha: UInt32 }
          var lp = LUT8Params(count: UInt32(n), skipZeroAlpha: skipZeroAlpha ? 1 : 0)
          enc.setComputePipelineState(pso)
          enc.setBuffer(curBuf, offset: 0, index: 0)
          enc.setBytes(combined, length: 768, index: 1)
          enc.setBytes(&lp, length: MemoryLayout<LUT8Params>.size, index: 2)
          dispatch1D(encoder: enc, pipeline: pso, count: n)
        }
      case .hueSatMaster(let hue, let sat, let light):
        if let pso = pipelines["hue_sat_master_rgb8"] {
          let hShift = Int((Double(hue) * 1530.0 / 360.0).rounded())
          let sBytePos = (abs(sat) * 255) / 100
          let sByteNeg = Int((Double(abs(sat)) * 255.0 / 100.0).rounded())
          let lScale = light < 0
            ? Int((255.0 * (1.0 + Double(light) / 100.0)).rounded())
            : Int((255.0 * Double(light) / 100.0).rounded())
          struct HSParams {
            var count: UInt32; var hShift: Int32; var sat: Int32
            var sBytePos: Int32; var sByteNeg: Int32; var light: Int32; var lScale: Int32
          }
          var hp = HSParams(
            count: UInt32(n), hShift: Int32(hShift), sat: Int32(sat),
            sBytePos: Int32(sBytePos), sByteNeg: Int32(sByteNeg),
            light: Int32(light), lScale: Int32(lScale))
          enc.setComputePipelineState(pso)
          enc.setBuffer(curBuf, offset: 0, index: 0)
          enc.setBuffer(curBuf, offset: 0, index: 1)
          enc.setBytes(&hp, length: MemoryLayout<HSParams>.size, index: 2)
          dispatch1D(encoder: enc, pipeline: pso, count: n)
        }
      case .sharpen3x3:
        if let pso = pipelines["convolve3x3_cross_u8"] {
          struct ConvParams { var w: Int32; var h: Int32; var center: Int32; var ortho: Int32; var diag: Int32; var shift: Int32; var bias: Int32 }
          var cp = ConvParams(w: Int32(w), h: Int32(h), center: 8, ortho: -1, diag: 0, shift: 2, bias: 2)
          enc.setComputePipelineState(pso)
          enc.setBuffer(curBuf, offset: 0, index: 0)
          enc.setBuffer(altBuf, offset: 0, index: 1)
          enc.setBytes(&cp, length: MemoryLayout<ConvParams>.size, index: 2)
          dispatch2D(encoder: enc, pipeline: pso, width: w, height: h)
          curIs0.toggle()
        }
      case .sharpenMore3x3:
        if let pso = pipelines["convolve3x3_cross_u8"] {
          struct ConvParams { var w: Int32; var h: Int32; var center: Int32; var ortho: Int32; var diag: Int32; var shift: Int32; var bias: Int32 }
          var cp = ConvParams(w: Int32(w), h: Int32(h), center: 12, ortho: -1, diag: -1, shift: 2, bias: 2)
          enc.setComputePipelineState(pso)
          enc.setBuffer(curBuf, offset: 0, index: 0)
          enc.setBuffer(altBuf, offset: 0, index: 1)
          enc.setBytes(&cp, length: MemoryLayout<ConvParams>.size, index: 2)
          dispatch2D(encoder: enc, pipeline: pso, width: w, height: h)
          curIs0.toggle()
        }
      case .invert:
        if let pso = pipelines["invert_rgb8"] {
          var countU32 = UInt32(n)
          enc.setComputePipelineState(pso)
          enc.setBuffer(curBuf, offset: 0, index: 0)
          enc.setBytes(&countU32, length: 4, index: 1)
          dispatch1D(encoder: enc, pipeline: pso, count: n)
        }
      case .desaturate:
        if let pso = pipelines["desaturate_rgb8"] {
          var countU32 = UInt32(n)
          enc.setComputePipelineState(pso)
          enc.setBuffer(curBuf, offset: 0, index: 0)
          enc.setBytes(&countU32, length: 4, index: 1)
          dispatch1D(encoder: enc, pipeline: pso, count: n)
        }
      }
    }

    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return nil }
    guard writeback else { return nil }

    let finalBuf = curIs0 ? img0 : img1
    return Surface.fromPackedRGBA8Parallel(
      finalBuf.contents().assumingMemoryBound(to: UInt8.self),
      width: w, height: h, colorEncoding: sourceSurface.colorEncoding)
  }

  private func encodeCompactGaussianChain(
    enc: MTLComputeCommandEncoder,
    origBuf: MTLBuffer,
    workA: MTLBuffer,
    workB: MTLBuffer,
    w: Int, h: Int,
    radius: Double,
    mode: Int, // 0 = Blur, 1 = USM, 2 = HighPass
    usmScale: Float,
    usmThreshold: Int32
  ) {
    guard radius > 0.05 else { return }
    let n = w * h
    if radius <= 2.0 {
      guard let firH = pipelines["fir_h_u8_to_u16"],
            let firV = pipelines["fir_v_u16_to_u8"] else { return }
      let (half, sum, _) = PhotoshopCalibratedEngine.gaussianHalfKernel(radius: radius)
      let rad = half.count - 1
      var full = [Int32](repeating: 0, count: 2 * rad + 1)
      for i in 0...rad { full[rad + i] = Int32(half[i]); full[rad - i] = Int32(half[i]) }
      struct FIRParams { var w: Int32; var h: Int32; var rad: Int32; var sum: Int32; var halfSum: Int32 }
      var fp = FIRParams(w: Int32(w), h: Int32(h), rad: Int32(rad), sum: Int32(sum), halfSum: Int32(sum / 2))
      enc.setComputePipelineState(firH)
      enc.setBuffer(origBuf, offset: 0, index: 0)
      enc.setBuffer(workB, offset: 0, index: 1)
      enc.setBytes(&fp, length: MemoryLayout<FIRParams>.size, index: 2)
      enc.setBytes(full, length: full.count * 4, index: 3)
      dispatch2D(encoder: enc, pipeline: firH, width: w, height: h)

      let vDst = (mode == 0) ? origBuf : workA
      enc.setComputePipelineState(firV)
      enc.setBuffer(workB, offset: 0, index: 0)
      enc.setBuffer(vDst, offset: 0, index: 1)
      enc.setBytes(&fp, length: MemoryLayout<FIRParams>.size, index: 2)
      enc.setBytes(full, length: full.count * 4, index: 3)
      dispatch2D(encoder: enc, pipeline: firV, width: w, height: h)
    } else {
      guard let padPSO = pipelines["pad_u8_to_u8"],
            let boxH = pipelines["box_h_u8_to_u16"],
            let boxV = pipelines["box_v_u16_div_to_u8"] else { return }
      let widths = radius <= 40.0
        ? PhotoshopCalibratedEngine.gaussianBoxWidths(radius: radius)
        : { let bw = Int((2.0 * radius).rounded()) | 1; return [bw, bw, bw] }()
      let pad = widths.reduce(0) { $0 + $1 / 2 }
      var curW = w + 2 * pad, curH = h + 2 * pad
      struct PadU8Params { var w: Int32; var h: Int32; var pad: Int32; var curW: Int32; var curH: Int32; var transpose: Int32 }
      var pp = PadU8Params(w: Int32(w), h: Int32(h), pad: Int32(pad), curW: Int32(curW), curH: Int32(curH), transpose: 0)
      enc.setComputePipelineState(padPSO)
      enc.setBuffer(origBuf, offset: 0, index: 0)
      enc.setBuffer(workA, offset: 0, index: 1)
      enc.setBytes(&pp, length: MemoryLayout<PadU8Params>.size, index: 2)
      dispatch2D(encoder: enc, pipeline: padPSO, width: curW, height: curH)

      let boxChunk = 256
      let lastIdx = widths.count - 1
      for (idx, bw) in widths.enumerated() {
        let nextW = curW - (bw - 1)
        let nextH = curH - (bw - 1)
        struct BoxHParams { var srcW: Int32; var dstW: Int32; var h: Int32; var bw: Int32; var chunkW: Int32 }
        var hp = BoxHParams(srcW: Int32(curW), dstW: Int32(nextW), h: Int32(curH), bw: Int32(bw), chunkW: Int32(boxChunk))
        enc.setComputePipelineState(boxH)
        enc.setBuffer(workA, offset: 0, index: 0)
        enc.setBuffer(workB, offset: 0, index: 1)
        enc.setBytes(&hp, length: MemoryLayout<BoxHParams>.size, index: 2)
        dispatch2DShaped(encoder: enc, gridW: (nextW + boxChunk - 1) / boxChunk, gridH: curH, tgW: 1, tgH: 64)

        struct BoxVParamsU16 { var w: Int32; var srcH: Int32; var dstH: Int32; var bw: Int32; var denom: UInt32; var halfD: UInt32; var chunkH: Int32 }
        let denom = UInt32(bw * bw)
        var vp = BoxVParamsU16(w: Int32(nextW), srcH: Int32(curH), dstH: Int32(nextH), bw: Int32(bw), denom: denom, halfD: denom / 2, chunkH: Int32(boxChunk))
        let vDst = (idx == lastIdx && mode == 0) ? origBuf : workA
        enc.setComputePipelineState(boxV)
        enc.setBuffer(workB, offset: 0, index: 0)
        enc.setBuffer(vDst, offset: 0, index: 1)
        enc.setBytes(&vp, length: MemoryLayout<BoxVParamsU16>.size, index: 2)
        dispatch2DShaped(encoder: enc, gridW: nextW, gridH: (nextH + boxChunk - 1) / boxChunk, tgW: 64, tgH: 1)
        curW = nextW; curH = nextH
      }
    }

    if mode == 1, let usmPSO = pipelines["unsharp_combine_u8_u8"] {
      struct USMParams { var count: UInt32; var scale: Float; var threshold: Int32 }
      var up = USMParams(count: UInt32(n), scale: usmScale, threshold: usmThreshold)
      enc.setComputePipelineState(usmPSO)
      enc.setBuffer(origBuf, offset: 0, index: 0)
      enc.setBuffer(workA, offset: 0, index: 1)
      enc.setBytes(&up, length: MemoryLayout<USMParams>.size, index: 2)
      dispatch1D(encoder: enc, pipeline: usmPSO, count: n)
    } else if mode == 2, let hpPSO = pipelines["highpass_combine_u8_u8"] {
      var countU32 = UInt32(n)
      enc.setComputePipelineState(hpPSO)
      enc.setBuffer(origBuf, offset: 0, index: 0)
      enc.setBuffer(workA, offset: 0, index: 1)
      enc.setBytes(&countU32, length: 4, index: 2)
      dispatch1D(encoder: enc, pipeline: hpPSO, count: n)
    }
  }

  private func encodeCompactMotionBlur(
    device: MTLDevice,
    enc: MTLComputeCommandEncoder,
    origBuf: MTLBuffer,
    workA: MTLBuffer,
    workB: MTLBuffer,
    w0: Int, h0: Int,
    angle: Double,
    distance: Double
  ) {
    guard let padPSO = pipelines["pad_u8_to_u8"],
          let trOutPSO = pipelines["transpose_u8_out"],
          let boxHPSO = pipelines["motion_blur_box_h_u8"],
          let shearPSO = pipelines["motion_blur_v_shear_u8"] else { return }
    let dist = max(0, Int(distance.rounded()))
    guard dist > 0 else { return }
    var normAngle = angle.truncatingRemainder(dividingBy: 180.0)
    if normAngle > 90.0 { normAngle -= 180.0 }
    if normAngle <= -90.0 { normAngle += 180.0 }
    let transpose = abs(normAngle) > 45.0
    let theta = transpose ? (normAngle > 0 ? 90.0 - normAngle : -90.0 - normAngle) : normAngle
    let rad = theta * .pi / 180.0
    let dxTotal = Int((Double(dist) * cos(rad)).rounded(.toNearestOrEven))
    let dyTotal = Int((Double(dist) * sin(rad)).rounded(.toNearestOrEven))
    let slope = dxTotal > 0 ? Double(dyTotal) / Double(dxTotal) : 0.0
    let w = transpose ? h0 : w0
    let h = transpose ? w0 : h0
    let taps = max(1, dxTotal + 1)
    let left = (taps - 1) / 2
    let right = (taps - 1) - left
    let bias = max(0, (taps - 2) / 2)
    let isOblique = abs(slope) >= 1e-6
    let padY = isOblique ? (Int(ceil(abs(slope) * Double(w))) + 4) : 0
    let hs = h + 2 * padY
    let mbChunk = 256

    struct PadU8Params { var w: Int32; var h: Int32; var pad: Int32; var curW: Int32; var curH: Int32; var transpose: Int32 }
    struct TransposeOutParams { var w: Int32; var h: Int32 }
    struct MBoxParams { var w: Int32; var h: Int32; var left: Int32; var right: Int32; var taps: Int32; var bias: Int32; var chunkW: Int32 }

    let srcIn: MTLBuffer
    if transpose {
      var pp = PadU8Params(w: Int32(w), h: Int32(h), pad: 0, curW: Int32(w), curH: Int32(h), transpose: 1)
      enc.setComputePipelineState(padPSO)
      enc.setBuffer(origBuf, offset: 0, index: 0)
      enc.setBuffer(workA, offset: 0, index: 1)
      enc.setBytes(&pp, length: MemoryLayout<PadU8Params>.size, index: 2)
      dispatch2D(encoder: enc, pipeline: padPSO, width: w, height: h)
      srcIn = workA
    } else {
      srcIn = origBuf
    }

    if !isOblique {
      var mp = MBoxParams(w: Int32(w), h: Int32(h), left: Int32(left), right: Int32(right), taps: Int32(taps), bias: Int32(bias), chunkW: Int32(mbChunk))
      enc.setComputePipelineState(boxHPSO)
      enc.setBuffer(srcIn, offset: 0, index: 0)
      enc.setBuffer(workB, offset: 0, index: 1)
      enc.setBytes(&mp, length: MemoryLayout<MBoxParams>.size, index: 2)
      dispatch2DShaped(encoder: enc, gridW: (w + mbChunk - 1) / mbChunk, gridH: h, tgW: 1, tgH: 64)

      if transpose {
        var tp = TransposeOutParams(w: Int32(w), h: Int32(h))
        enc.setComputePipelineState(trOutPSO)
        enc.setBuffer(workB, offset: 0, index: 0)
        enc.setBuffer(origBuf, offset: 0, index: 1)
        enc.setBytes(&tp, length: MemoryLayout<TransposeOutParams>.size, index: 2)
        dispatch2D(encoder: enc, pipeline: trOutPSO, width: w, height: h)
      } else {
        var pp = PadU8Params(w: Int32(w), h: Int32(h), pad: 0, curW: Int32(w), curH: Int32(h), transpose: 0)
        enc.setComputePipelineState(padPSO)
        enc.setBuffer(workB, offset: 0, index: 0)
        enc.setBuffer(origBuf, offset: 0, index: 1)
        enc.setBytes(&pp, length: MemoryLayout<PadU8Params>.size, index: 2)
        dispatch2D(encoder: enc, pipeline: padPSO, width: w, height: h)
      }
    } else {
      var shifts = [Float](repeating: 0, count: w)
      for x in 0..<w { shifts[x] = Float(((Double(x) + 0.5) * slope * 256.0).rounded() / 256.0) }
      guard let shiftBuf = device.makeBuffer(bytes: shifts, length: max(16, w * 4), options: .storageModeShared) else { return }
      struct ShearParams { var w: Int32; var inH: Int32; var outH: Int32; var padY: Int32; var sign: Float; var maxVal: Int32 }

      var sp1 = ShearParams(w: Int32(w), inH: Int32(h), outH: Int32(hs), padY: Int32(padY), sign: -1.0, maxVal: 255)
      enc.setComputePipelineState(shearPSO)
      enc.setBuffer(srcIn, offset: 0, index: 0)
      enc.setBuffer(workB, offset: 0, index: 1)
      enc.setBuffer(shiftBuf, offset: 0, index: 2)
      enc.setBytes(&sp1, length: MemoryLayout<ShearParams>.size, index: 3)
      dispatch2D(encoder: enc, pipeline: shearPSO, width: w, height: hs)

      var mp = MBoxParams(w: Int32(w), h: Int32(hs), left: Int32(left), right: Int32(right), taps: Int32(taps), bias: Int32(bias), chunkW: Int32(mbChunk))
      enc.setComputePipelineState(boxHPSO)
      enc.setBuffer(workB, offset: 0, index: 0)
      enc.setBuffer(workA, offset: 0, index: 1)
      enc.setBytes(&mp, length: MemoryLayout<MBoxParams>.size, index: 2)
      dispatch2DShaped(encoder: enc, gridW: (w + mbChunk - 1) / mbChunk, gridH: hs, tgW: 1, tgH: 64)

      let sh2Dst = transpose ? workB : origBuf
      var sp2 = ShearParams(w: Int32(w), inH: Int32(hs), outH: Int32(h), padY: Int32(padY), sign: 1.0, maxVal: 255)
      enc.setComputePipelineState(shearPSO)
      enc.setBuffer(workA, offset: 0, index: 0)
      enc.setBuffer(sh2Dst, offset: 0, index: 1)
      enc.setBuffer(shiftBuf, offset: 0, index: 2)
      enc.setBytes(&sp2, length: MemoryLayout<ShearParams>.size, index: 3)
      dispatch2D(encoder: enc, pipeline: shearPSO, width: w, height: h)

      if transpose {
        var tp = TransposeOutParams(w: Int32(w), h: Int32(h))
        enc.setComputePipelineState(trOutPSO)
        enc.setBuffer(workB, offset: 0, index: 0)
        enc.setBuffer(origBuf, offset: 0, index: 1)
        enc.setBytes(&tp, length: MemoryLayout<TransposeOutParams>.size, index: 2)
        dispatch2D(encoder: enc, pipeline: trOutPSO, width: w, height: h)
      }
    }
  }

  private func encodeMedianSRAMBand(
    enc: MTLComputeCommandEncoder,
    srcBuf: MTLBuffer,
    dstBuf: MTLBuffer,
    w: Int, h: Int,
    radius: Int,
    yStart: Int, yEnd: Int
  ) {
    guard yStart < yEnd, let pso = pipelines["median_sram_u8"] else { return }
    let wStrip = (radius <= 24) ? 64 : 32
    let colW = wStrip + 2 * radius
    let tileH = 64
    let win = 2 * radius + 1
    let midRank = (win * win) / 2
    struct MedianParams { var w: Int32; var h: Int32; var r: Int32; var wStrip: Int32; var tileH: Int32; var midRank: Int32; var yStart: Int32; var yEnd: Int32 }
    var mp = MedianParams(
      w: Int32(w), h: Int32(h), r: Int32(radius), wStrip: Int32(wStrip),
      tileH: Int32(tileH), midRank: Int32(midRank), yStart: Int32(yStart), yEnd: Int32(yEnd))
    let coarseBytes = ((colW * 16 + 15) / 16) * 16
    let fineBytes = ((16 * colW * 16 + 15) / 16) * 16
    enc.setComputePipelineState(pso)
    enc.setBuffer(srcBuf, offset: 0, index: 0)
    enc.setBuffer(dstBuf, offset: 0, index: 1)
    enc.setBytes(&mp, length: MemoryLayout<MedianParams>.size, index: 2)
    enc.setThreadgroupMemoryLength(coarseBytes, index: 0)
    enc.setThreadgroupMemoryLength(fineBytes, index: 1)
    let gx = (w + wStrip - 1) / wStrip
    let gy = ((yEnd - yStart) + tileH - 1) / tileH
    let tgThreads = max(64, ((colW + 31) / 32) * 32)
    enc.dispatchThreadgroups(
      MTLSize(width: gx, height: gy, depth: 1),
      threadsPerThreadgroup: MTLSize(width: tgThreads, height: 1, depth: 1))
  }

  // MARK: - Embedded Metal Shading Language (MSL) Kernels

  private static let mslSource = """
#include <metal_stdlib>
using namespace metal;

// 1. Exact 3-Channel RGB8 LUT (Levels, Curves, Color Balance, Brightness/Contrast)
struct LUT8Params { uint count; uint skipZeroAlpha; };
kernel void lut_rgb8(
  device uchar4* pixels [[buffer(0)]],
  device const uchar* luts [[buffer(1)]],
  constant LUT8Params& lp [[buffer(2)]],
  uint gid [[thread_position_in_grid]]
) {
  if (gid >= lp.count) return;
  uchar4 p = pixels[gid];
  if (lp.skipZeroAlpha != 0u && p.w == 0u) return;
  pixels[gid] = uchar4(luts[p.x], luts[256 + p.y], luts[512 + p.z], p.w);
}

// 2. Exact 4,097-Entry RGB16 Working-Grid LUT (0...32768) with optional 2nd-stage Master LUT
inline ushort eval4097(device const ushort* lut, ushort v) {
  uint q = uint(v) >> 3;
  uint r = uint(v) & 7u;
  if (q >= 4096u) return lut[4096];
  return ushort((uint(lut[q]) * (8u - r) + uint(lut[q + 1]) * r + 4u) >> 3);
}

struct LUT16Params { uint count; uint hasMaster; uint skipZeroAlpha; };
kernel void lut_rgb16_4097(
  device ushort4* pixels [[buffer(0)]],
  device const ushort* luts [[buffer(1)]],
  constant LUT16Params& lp [[buffer(2)]],
  uint gid [[thread_position_in_grid]]
) {
  if (gid >= lp.count) return;
  ushort4 p = pixels[gid];
  if (lp.skipZeroAlpha != 0u && p.w == 0u) return;
  ushort r = eval4097(luts, p.x);
  ushort g = eval4097(luts + 4097, p.y);
  ushort b = eval4097(luts + 8194, p.z);
  if (lp.hasMaster != 0u) {
    device const ushort* mLut = luts + 12291;
    r = eval4097(mLut, r);
    g = eval4097(mLut, g);
    b = eval4097(mLut, b);
  }
  pixels[gid] = ushort4(r, g, b, p.w);
}

// 3. Exact 6-Channel Photoshop Black & White + optional Color-blend Tint
struct BWParams {
  uint count;
  int w0, w1, w2, w3, w4, w5;
  int hasTint;
  int tr, tg, tb;
};

inline int3 setLum255(int3 c, int l) {
  // Exact match to Phase2CompositingEngine.blendIntegerRGB(.color, max=255)
  float rf = float(c.x) / 255.0f;
  float gf = float(c.y) / 255.0f;
  float bf = float(c.z) / 255.0f;
  float lf = float(l) / 255.0f;
  float curL = 0.30f * rf + 0.59f * gf + 0.11f * bf;
  float d = lf - curL;
  rf += d; gf += d; bf += d;
  float mn = min(rf, min(gf, bf));
  float mx = max(rf, max(gf, bf));
  if (mn < 0.0f && (lf - mn) > 1e-7f) {
    float k = lf / (lf - mn);
    rf = lf + (rf - lf) * k;
    gf = lf + (gf - lf) * k;
    bf = lf + (bf - lf) * k;
  }
  if (mx > 1.0f && (mx - lf) > 1e-7f) {
    float k = (1.0f - lf) / (mx - lf);
    rf = lf + (rf - lf) * k;
    gf = lf + (gf - lf) * k;
    bf = lf + (bf - lf) * k;
  }
  return int3(
    clamp(int(floor(rf * 255.0f + 0.5f)), 0, 255),
    clamp(int(floor(gf * 255.0f + 0.5f)), 0, 255),
    clamp(int(floor(bf * 255.0f + 0.5f)), 0, 255)
  );
}

kernel void bw_rgb8(
  device uchar4* pixels [[buffer(0)]],
  constant BWParams& p [[buffer(1)]],
  uint gid [[thread_position_in_grid]]
) {
  if (gid >= p.count) return;
  uchar4 px = pixels[gid];
  int r = int(px.x), g = int(px.y), b = int(px.z);
  int hi = max(r, max(g, b));
  int lo = min(r, min(g, b));
  int mid = r + g + b - hi - lo;
  int ws[6] = { p.w0, p.w1, p.w2, p.w3, p.w4, p.w5 };
  int pri = (r >= g && r >= b) ? 0 : (g >= b ? 2 : 4);
  int sec = (b <= r && b <= g) ? 1 : (r <= g ? 3 : 5);
  int num = (mid - lo) * ws[sec] + (hi - mid) * ws[pri];
  int delta = (num >= 0) ? ((num + 49) / 100) : -((-num + 50) / 100);
  int gray = clamp(lo + delta, 0, 255);
  if (p.hasTint != 0) {
    int3 rgb = setLum255(int3(p.tr, p.tg, p.tb), gray);
    pixels[gid] = uchar4(uchar(rgb.x), uchar(rgb.y), uchar(rgb.z), px.w);
  } else {
    uchar gu = uchar(gray);
    pixels[gid] = uchar4(gu, gu, gu, px.w);
  }
}

// 4. Vibrance & Saturation (Linear RGB + Skin-Tone Protection + 4097-Entry Inverse LUT)
struct VibParams {
  uint count;
  float vib;
  float satScale;
  int hasSat;
};

inline float evalL2S(device const float* l2s, float y) {
  if (y <= 0.0f) return 0.0f;
  if (y >= 1.0f) return 1.0f;
  float pos = y * 4096.0f;
  int idx = int(floor(pos));
  if (idx >= 4096) return l2s[4096];
  float frac = pos - float(idx);
  return l2s[idx] * (1.0f - frac) + l2s[idx + 1] * frac;
}

kernel void vibrance_rgb8(
  device uchar4* pixels [[buffer(0)]],
  device const float* tables [[buffer(1)]],
  constant VibParams& vp [[buffer(2)]],
  uint gid [[thread_position_in_grid]]
) {
  if (gid >= vp.count) return;
  device const float* s2l = tables;
  device const float* l2s = tables + 256;
  uchar4 px = pixels[gid];
  float r = s2l[px.x], g = s2l[px.y], b = s2l[px.z];
  float v = vp.vib;
  if (fabs(v) > 1e-6f) {
    float mx = max(r, max(g, b));
    float mn = min(r, min(g, b));
    float d = mx - mn;
    if (d > 1e-7f && mx > 1e-7f) {
      float s0 = d / mx;
      float tSh = min(1.0f, 16.0f * mx);
      float shad = tSh * (2.0f - tSh);
      float s1, mx1;
      if (v > 0.0f) {
        float hueSkin = 0.0f;
        if (mx == r) {
          if (g >= b) {
            float t = (g - b) / d;
            hueSkin = (t <= 0.5f) ? 1.0f : max(0.0f, (0.75f - t) / 0.25f);
          } else {
            float t = (b - g) / d;
            hueSkin = max(0.0f, 1.0f - t);
          }
        }
        float skin = hueSkin * (1.0f - s0 * s0);
        float vEff = v * (1.0f - (1.0f - v) * skin);
        float a = (5.0f / 6.0f) * vEff * shad * (1.0f - (17.0f / 35.0f) * skin);
        float invK = max(1e-6f, 1.0f - a * (1.0f - mn));
        s1 = d / (d + invK * mn);
        float u = s0 * (1.0f - s0);
        mx1 = min(1.0f, mx * (1.0f + 0.5f * vEff * shad * (1.0f - mx) * u * (1.0f - 0.5f * u)));
      } else {
        float u = s0 * (1.0f - s0);
        s1 = max(0.0f, s0 * (1.0f + 0.25f * v) * (1.0f + v * (1.0f - 0.5f * shad * s0 * (1.0f + s0))));
        mx1 = max(0.0f, mx * (1.0f + 2.0f * v * shad * (1.0f - mx) * u * (1.0f - 0.5f * u)));
      }
      float mn1 = mx1 * (1.0f - s1);
      float sc = (mx1 - mn1) / d;
      r = mn1 + (r - mn) * sc;
      g = mn1 + (g - mn) * sc;
      b = mn1 + (b - mn) * sc;
    }
  }
  if (vp.hasSat != 0) {
    float lum = 0.288f * r + 0.712f * g;
    r = lum + vp.satScale * (r - lum);
    g = lum + vp.satScale * (g - lum);
    b = lum + vp.satScale * (b - lum);
  }
  pixels[gid] = uchar4(
    uchar(clamp(int(floor(evalL2S(l2s, r) * 255.0f + 0.5f)), 0, 255)),
    uchar(clamp(int(floor(evalL2S(l2s, g) * 255.0f + 0.5f)), 0, 255)),
    uchar(clamp(int(floor(evalL2S(l2s, b) * 255.0f + 0.5f)), 0, 255)),
    px.w
  );
}

// 5. Exact Integer Gaussian Blur (Box Schedule + FIR) + Fused USM & High Pass
struct PadParams { int w, h, pad, curW, curH; };
kernel void pad_u8_to_i32(
  device const uchar4* src [[buffer(0)]],
  device int4* dst [[buffer(1)]],
  constant PadParams& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.curW || y >= p.curH) return;
  int sx = clamp(x - p.pad, 0, p.w - 1);
  int sy = clamp(y - p.pad, 0, p.h - 1);
  dst[y * p.curW + x] = int4(src[sy * p.w + sx]);
}

struct BoxHParams { int srcW, dstW, h, bw, chunkW; };
kernel void box_h_i32(
  device const int4* src [[buffer(0)]],
  device int4* dst [[buffer(1)]],
  constant BoxHParams& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x0 = int(gid.x) * p.chunkW;
  int y = int(gid.y);
  if (x0 >= p.dstW || y >= p.h) return;
  int x1 = min(x0 + p.chunkW, p.dstW);
  int srcRow = y * p.srcW;
  int dstRow = y * p.dstW;
  int bw = p.bw;
  int4 acc = int4(0);
  for (int k = 0; k < bw; k++) {
    acc += src[srcRow + x0 + k];
  }
  dst[dstRow + x0] = acc;
  for (int x = x0 + 1; x < x1; x++) {
    acc = acc - src[srcRow + x - 1] + src[srcRow + x + bw - 1];
    dst[dstRow + x] = acc;
  }
}

struct BoxVParams { int w, srcH, dstH, bw, denom, halfD, chunkH; };
kernel void box_v_i32_div(
  device const int4* src [[buffer(0)]],
  device int4* dst [[buffer(1)]],
  constant BoxVParams& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x);
  int y0 = int(gid.y) * p.chunkH;
  if (x >= p.w || y0 >= p.dstH) return;
  int y1 = min(y0 + p.chunkH, p.dstH);
  int bw = p.bw;
  int w = p.w;
  int4 acc = int4(0);
  for (int k = 0; k < bw; k++) {
    acc += src[(y0 + k) * w + x];
  }
  dst[y0 * w + x] = (acc + p.halfD) / p.denom;
  for (int y = y0 + 1; y < y1; y++) {
    acc = acc - src[(y - 1) * w + x] + src[(y + bw - 1) * w + x];
    dst[y * w + x] = (acc + p.halfD) / p.denom;
  }
}

struct FIRParams { int w, h, rad, sum, halfSum; };
kernel void fir_h_i32(
  device const int4* src [[buffer(0)]],
  device int4* dst [[buffer(1)]],
  constant FIRParams& p [[buffer(2)]],
  constant int* weights [[buffer(3)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.w || y >= p.h) return;
  int row = y * p.w;
  int4 acc = int4(0);
  for (int k = -p.rad; k <= p.rad; k++) {
    int sx = clamp(x + k, 0, p.w - 1);
    acc += src[row + sx] * weights[k + p.rad];
  }
  dst[row + x] = (acc + p.halfSum) / p.sum;
}

kernel void fir_v_i32(
  device const int4* src [[buffer(0)]],
  device int4* dst [[buffer(1)]],
  constant FIRParams& p [[buffer(2)]],
  constant int* weights [[buffer(3)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.w || y >= p.h) return;
  int4 acc = int4(0);
  for (int k = -p.rad; k <= p.rad; k++) {
    int sy = clamp(y + k, 0, p.h - 1);
    acc += src[sy * p.w + x] * weights[k + p.rad];
  }
  dst[y * p.w + x] = (acc + p.halfSum) / p.sum;
}

kernel void i32_to_u8(
  device const int4* src [[buffer(0)]],
  device uchar4* dst [[buffer(1)]],
  constant uint& count [[buffer(2)]],
  uint gid [[thread_position_in_grid]]
) {
  if (gid >= count) return;
  int4 v = clamp(src[gid], int4(0), int4(255));
  dst[gid] = uchar4(v);
}

struct USMParams { uint count; float scale; int threshold; };
kernel void unsharp_combine_u8(
  device uchar4* orig [[buffer(0)]],
  device const int4* blurred [[buffer(1)]],
  constant USMParams& p [[buffer(2)]],
  uint gid [[thread_position_in_grid]]
) {
  if (gid >= p.count) return;
  uchar4 s = orig[gid];
  int4 b = clamp(blurred[gid], int4(0), int4(255));
  int sr = int(s.x), sg = int(s.y), sb = int(s.z);
  int dr = sr - b.x, dg = sg - b.y, db = sb - b.z;
  int or_ = (abs(dr) >= p.threshold) ? clamp(int(floor(float(sr) + float(dr) * p.scale + 0.5f)), 0, 255) : sr;
  int og_ = (abs(dg) >= p.threshold) ? clamp(int(floor(float(sg) + float(dg) * p.scale + 0.5f)), 0, 255) : sg;
  int ob_ = (abs(db) >= p.threshold) ? clamp(int(floor(float(sb) + float(db) * p.scale + 0.5f)), 0, 255) : sb;
  orig[gid] = uchar4(uchar(or_), uchar(og_), uchar(ob_), s.w);
}

kernel void highpass_combine_u8(
  device uchar4* orig [[buffer(0)]],
  device const int4* blurred [[buffer(1)]],
  constant uint& count [[buffer(2)]],
  uint gid [[thread_position_in_grid]]
) {
  if (gid >= count) return;
  uchar4 s = orig[gid];
  int4 b = clamp(blurred[gid], int4(0), int4(255));
  int or_ = clamp(128 + int(s.x) - b.x, 0, 255);
  int og_ = clamp(128 + int(s.y) - b.y, 0, 255);
  int ob_ = clamp(128 + int(s.z) - b.z, 0, 255);
  orig[gid] = uchar4(uchar(or_), uchar(og_), uchar(ob_), s.w);
}

// 6. Motion Blur (Chunked O(1) 1D Horizontal Box + 128-Phase Keys a=-0.75 Vertical Shear)
struct MBoxParams { int w, h, left, right, taps, bias, chunkW; };
kernel void motion_blur_box_h_i32(
  device const int4* src [[buffer(0)]],
  device int4* dst [[buffer(1)]],
  constant MBoxParams& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x0 = int(gid.x) * p.chunkW;
  int y = int(gid.y);
  if (x0 >= p.w || y >= p.h) return;
  int x1 = min(x0 + p.chunkW, p.w);
  int row = y * p.w;
  int4 acc = int4(0);
  for (int k = -p.left; k <= p.right; k++) {
    acc += src[row + clamp(x0 + k, 0, p.w - 1)];
  }
  dst[row + x0] = (acc + p.bias) / p.taps;
  for (int x = x0 + 1; x < x1; x++) {
    int remX = clamp(x - 1 - p.left, 0, p.w - 1);
    int addX = clamp(x + p.right, 0, p.w - 1);
    acc = acc - src[row + remX] + src[row + addX];
    dst[row + x] = (acc + p.bias) / p.taps;
  }
}

inline float bicubicWeightKeys(float t) {
  float a = -0.75f;
  float x = fabs(t);
  if (x <= 1.0f) return ((a + 2.0f) * x - (a + 3.0f)) * x * x + 1.0f;
  if (x < 2.0f) return ((a * x - 5.0f * a) * x + 8.0f * a) * x - 4.0f * a;
  return 0.0f;
}

struct ShearParams { int w, inH, outH, padY; float sign; int maxVal; };
kernel void motion_blur_v_shear_i32(
  device const int4* src [[buffer(0)]],
  device int4* dst [[buffer(1)]],
  device const float* shifts [[buffer(2)]],
  constant ShearParams& p [[buffer(3)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.w || y >= p.outH) return;
  float ys = (p.sign < 0.0f)
    ? (float(y - p.padY) - shifts[x])
    : (float(y + p.padY) + shifts[x]);
  int iy = int(floor(ys));
  float fy = ys - float(iy);
  int phase = clamp(int(floor(fy * 128.0f)), 0, 127);
  float t = float(phase) / 128.0f;
  float4 acc = float4(0.0f);
  for (int oy = -1; oy <= 2; oy++) {
    float wt = bicubicWeightKeys(t - float(oy));
    int py = clamp(iy + oy, 0, p.inH - 1);
    acc += float4(src[py * p.w + x]) * wt;
  }
  dst[y * p.w + x] = clamp(int4(floor(acc + 0.5f)), int4(0), int4(p.maxVal));
}

// 7. Edge-Preserving Surface Blur (RGB8) — matches ClassicDetailEngine.surface
struct SBParams { int w, h, rad, thresh; };
kernel void surface_blur_u8(
  device const uchar4* src [[buffer(0)]],
  device uchar4* dst [[buffer(1)]],
  constant SBParams& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.w || y >= p.h) return;
  uchar4 center = src[y * p.w + x];
  float cr = float(center.x), cg = float(center.y), cb = float(center.z);
  float th = float(max(1, p.thresh));
  float invTh = 1.0f / (2.5f * th);
  float sr = 0.0f, sg = 0.0f, sb = 0.0f;
  float wr = 0.0f, wg = 0.0f, wb = 0.0f;
  for (int dy = -p.rad; dy <= p.rad; dy++) {
    int ny = clamp(y + dy, 0, p.h - 1);
    int row = ny * p.w;
    for (int dx = -p.rad; dx <= p.rad; dx++) {
      int nx = clamp(x + dx, 0, p.w - 1);
      uchar4 sp = src[row + nx];
      if (sp.w == 0) continue;
      float dr = fabs(float(sp.x) - cr);
      float dg = fabs(float(sp.y) - cg);
      float db = fabs(float(sp.z) - cb);
      float w_r = max(0.0f, 1.0f - dr * invTh);
      float w_g = max(0.0f, 1.0f - dg * invTh);
      float w_b = max(0.0f, 1.0f - db * invTh);
      sr += float(sp.x) * w_r; wr += w_r;
      sg += float(sp.y) * w_g; wg += w_g;
      sb += float(sp.z) * w_b; wb += w_b;
    }
  }
  uchar or_ = wr > 0.0f ? uchar(clamp(int(floor(sr / wr + 0.5f)), 0, 255)) : center.x;
  uchar og_ = wg > 0.0f ? uchar(clamp(int(floor(sg / wg + 0.5f)), 0, 255)) : center.y;
  uchar ob_ = wb > 0.0f ? uchar(clamp(int(floor(sb / wb + 0.5f)), 0, 255)) : center.z;
  dst[y * p.w + x] = uchar4(or_, og_, ob_, center.w);
}

// 8. Pixelate: Mosaic (RGB8 — 2-pass cell average + fill)
struct MosParams { int w, h, cell, cols, rows; };
kernel void mosaic_avg_u8(
  device const uchar4* src [[buffer(0)]],
  device uchar4* cells [[buffer(1)]],
  constant MosParams& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int cx = int(gid.x), cy = int(gid.y);
  if (cx >= p.cols || cy >= p.rows) return;
  int bx = cx * p.cell;
  int by = cy * p.cell;
  int ex = min(p.w, bx + p.cell);
  int ey = min(p.h, by + p.cell);
  int4 acc = int4(0);
  int cnt = 0;
  for (int y = by; y < ey; y++) {
    int row = y * p.w;
    for (int x = bx; x < ex; x++) {
      acc += int4(src[row + x]);
      cnt++;
    }
  }
  int4 avg = (acc + cnt / 2) / max(1, cnt);
  cells[cy * p.cols + cx] = uchar4(clamp(avg, int4(0), int4(255)));
}

kernel void mosaic_fill_u8(
  device const uchar4* cells [[buffer(0)]],
  device uchar4* dst [[buffer(1)]],
  constant MosParams& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.w || y >= p.h) return;
  dst[y * p.w + x] = cells[(y / p.cell) * p.cols + (x / p.cell)];
}

// 8b. Photo Filter (RGB8 — ACE XYZ_D50 + Optional Integer Color Blend)
struct PFParams {
  uint count;
  uint preserve;
  float mf00, mf01, mf02;
  float mf10, mf11, mf12;
  float mf20, mf21, mf22;
  float scX, scY, scZ;
  float i00, i01, i02;
  float i10, i11, i12;
  float i20, i21, i22;
};

inline float l2sLookup(device const float* l2s, float y) {
  if (y <= 0.0f) return 0.0f;
  if (y >= 1.0f) return 1.0f;
  float pos = y * 4096.0f;
  int idx = int(floor(pos));
  if (idx >= 4096) return l2s[4096];
  float frac = pos - float(idx);
  return l2s[idx] * (1.0f - frac) + l2s[idx + 1] * frac;
}

inline int workingLuma255(int r, int g, int b) {
  return (r * 9830 + g * 19334 + b * 3604 + 16384) >> 15;
}

kernel void photo_filter_rgb8(
  device uchar4* pixels [[buffer(0)]],
  device const float* luts [[buffer(1)]],
  constant PFParams& p [[buffer(2)]],
  uint gid [[thread_position_in_grid]]
) {
  if (gid >= p.count) return;
  uchar4 px = pixels[gid];
  int ir = int(px.x), ig = int(px.y), ib = int(px.z);
  device const float* s2l = luts;
  device const float* l2s = luts + 256;
  float lr = s2l[ir], lg = s2l[ig], lb = s2l[ib];
  float rx = floor((p.mf00 * lr + p.mf01 * lg + p.mf02 * lb) * 32768.0f + 0.5f);
  float ry = floor((p.mf10 * lr + p.mf11 * lg + p.mf12 * lb) * 32768.0f + 0.5f);
  float rz = floor((p.mf20 * lr + p.mf21 * lg + p.mf22 * lb) * 32768.0f + 0.5f);
  float mx = floor(rx * p.scX + 0.5f) / 32768.0f;
  float my = floor(ry * p.scY + 0.5f) / 32768.0f;
  float mz = floor(rz * p.scZ + 0.5f) / 32768.0f;
  float orLin = p.i00 * mx + p.i01 * my + p.i02 * mz;
  float ogLin = p.i10 * mx + p.i11 * my + p.i12 * mz;
  float obLin = p.i20 * mx + p.i21 * my + p.i22 * mz;
  int r = clamp(int(floor(l2sLookup(l2s, orLin) * 255.0f + 0.5f)), 0, 255);
  int g = clamp(int(floor(l2sLookup(l2s, ogLin) * 255.0f + 0.5f)), 0, 255);
  int b = clamp(int(floor(l2sLookup(l2s, obLin) * 255.0f + 0.5f)), 0, 255);
  if (p.preserve != 0) {
    int l = workingLuma255(ir, ig, ib);
    int delta = l - workingLuma255(r, g, b);
    r += delta; g += delta; b += delta;
    int mn = min(r, min(g, b));
    int mxv = max(r, max(g, b));
    if (mn < 0) {
      int den = l - mn;
      if (den > 0) {
        int h = den / 2;
        r = l + ((r - l) * l + h) / den;
        g = l + ((g - l) * l + h) / den;
        b = l + ((b - l) * l + h) / den;
      } else {
        r = l; g = l; b = l;
      }
    }
    if (mxv > 255) {
      int den = mxv - l;
      if (den > 0) {
        int h = den / 2;
        r = l + ((r - l) * (255 - l) + h) / den;
        g = l + ((g - l) * (255 - l) + h) / den;
        b = l + ((b - l) * (255 - l) + h) / den;
      } else {
        r = l; g = l; b = l;
      }
    }
    r = clamp(r, 0, 255);
    g = clamp(g, 0, 255);
    b = clamp(b, 0, 255);
  }
  pixels[gid] = uchar4(uchar(r), uchar(g), uchar(b), px.w);
}

// 9. Geometric Distorts (Exact 255-Fixed-Point Bilinear Sampler)
inline int lerp255(int a, int b, int k) {
  return (a * (255 - k) + b * k + 127) / 255;
}

inline uchar4 sampleDistortU8(device const uchar4* src, int w, int h, float sx, float sy) {
  sx = clamp(sx, 0.0f, float(w - 1));
  sy = clamp(sy, 0.0f, float(h - 1));
  int vx = int(floor(sx * 256.0f + 0.5f));
  int vy = int(floor(sy * 256.0f + 0.5f));
  int x0 = clamp(vx >> 8, 0, w - 1);
  int y0 = clamp(vy >> 8, 0, h - 1);
  int rx = vx & 255;
  int ry = vy & 255;
  int kx = (x0 >= w - 1 || rx == 0) ? 0 : (rx - 1);
  int ky = (y0 >= h - 1 || ry == 0) ? 0 : (ry - 1);
  int x1 = min(w - 1, x0 + 1);
  int y1 = min(h - 1, y0 + 1);
  int4 p00 = int4(src[y0 * w + x0]);
  int4 p10 = int4(src[y0 * w + x1]);
  int4 p01 = int4(src[y1 * w + x0]);
  int4 p11 = int4(src[y1 * w + x1]);
  int4 t0 = int4(lerp255(p00.x, p10.x, kx), lerp255(p00.y, p10.y, kx), lerp255(p00.z, p10.z, kx), lerp255(p00.w, p10.w, kx));
  int4 t1 = int4(lerp255(p01.x, p11.x, kx), lerp255(p01.y, p11.y, kx), lerp255(p01.z, p11.z, kx), lerp255(p01.w, p11.w, kx));
  int4 v = int4(lerp255(t0.x, t1.x, ky), lerp255(t0.y, t1.y, ky), lerp255(t0.z, t1.z, ky), lerp255(t0.w, t1.w, ky));
  return uchar4(clamp(v, int4(0), int4(255)));
}

inline long psDistortTab14(int qi) {
  float qf = float(qi) / 256.0f;
  return long(floor(sqrt(1.0f + qf * qf) * 16384.0f + 0.5f));
}

struct TwirlParams { int w, h; float angle; };
kernel void twirl_u8(
  device const uchar4* src [[buffer(0)]],
  device uchar4* dst [[buffer(1)]],
  constant TwirlParams& p [[buffer(2)]],
  constant float2* trig [[buffer(3)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.w || y >= p.h) return;
  long dx2 = long(x) * 2L - long(p.w);
  long dy2 = long(y) * 2L - long(p.h);
  long ax = abs(dx2), ay = abs(dy2);
  long big = max(ax, ay), small = min(ax, ay);
  int idx = 0;
  if (big > 0L) {
    int qi = clamp(int((small * 256L) / big), 0, 256);
    long tab14 = psDistortTab14(qi);
    long rad2 = max(2L, min(long(p.w), long(p.h)));
    idx = int((big * tab14 * 128L) / (rad2 * 16384L));
  }
  if (idx >= 128 || idx == 0) {
    dst[y * p.w + x] = src[y * p.w + x];
    return;
  }
  float cx = float(p.w) * 0.5f, cy = float(p.h) * 0.5f;
  float dx = float(x) - cx, dy = float(y) - cy;
  float2 cs = trig[idx];
  dst[y * p.w + x] = sampleDistortU8(src, p.w, p.h, cx + dx * cs.x - dy * cs.y, cy + dx * cs.y + dy * cs.x);
}

struct SphParams { int w, h; float amount; int mode; };
kernel void spherize_u8(
  device const uchar4* src [[buffer(0)]],
  device uchar4* dst [[buffer(1)]],
  constant SphParams& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.w || y >= p.h) return;
  float cx = float(p.w) * 0.5f, cy = float(p.h) * 0.5f;
  float rx = max(1.0f, cx - 1.0f), ry = max(1.0f, cy - 1.0f);
  float dx = float(x) - cx, dy = float(y) - cy;
  float a = p.amount;
  float twoOverPi = 0.6366197723675814f;
  float halfPi = 1.5707963267948966f;
  float sx = float(x), sy = float(y);
  if (p.mode == 1) {
    float u = fabs(dx) / rx;
    if (u < 1.0f && u > 0.0f) {
      float u2 = (a >= 0.0f) ? (u * (1.0f - a) + a * twoOverPi * asin(u)) : (u * (1.0f + a) - a * sin(u * halfPi));
      sx = cx + ((dx >= 0.0f) ? u2 : -u2) * rx;
    }
  } else if (p.mode == 2) {
    float u = fabs(dy) / ry;
    if (u < 1.0f && u > 0.0f) {
      float u2 = (a >= 0.0f) ? (u * (1.0f - a) + a * twoOverPi * asin(u)) : (u * (1.0f + a) - a * sin(u * halfPi));
      sy = cy + ((dy >= 0.0f) ? u2 : -u2) * ry;
    }
  } else {
    float rPx = sqrt(dx * dx + dy * dy);
    int maxBins = int(floor(min(rx, ry) * 4.0f));
    int idx = int(floor(rPx * 4.0f));
    if (maxBins > 0 && idx > 0 && idx < maxBins) {
      float u = float(idx) / float(maxBins);
      float u2 = (a >= 0.0f) ? (u * (1.0f - a) + a * twoOverPi * asin(u)) : (u * (1.0f + a) - a * sin(u * halfPi));
      float s = u2 / u;
      sx = cx + dx * s;
      sy = cy + dy * s;
    }
  }
  dst[y * p.w + x] = sampleDistortU8(src, p.w, p.h, sx, sy);
}

struct PinchParams { int w, h; float k; };
kernel void pinch_u8(
  device const uchar4* src [[buffer(0)]],
  device uchar4* dst [[buffer(1)]],
  constant PinchParams& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.w || y >= p.h) return;
  long rx2 = max(2L, long(p.w));
  long ry2 = max(2L, long(p.h));
  long ax = abs(long(x) * 2L - long(p.w)) * ry2;
  long ay = abs(long(y) * 2L - long(p.h)) * rx2;
  long big = max(ax, ay), small = min(ax, ay);
  int idx = 0;
  if (big > 0L) {
    int qi = clamp(int((small * 256L) / big), 0, 256);
    long tab14 = psDistortTab14(qi);
    idx = int((big * tab14 * 128L) / (rx2 * ry2 * 16384L));
  }
  if (idx >= 128 || idx == 0) {
    dst[y * p.w + x] = src[y * p.w + x];
    return;
  }
  float cx = float(p.w) * 0.5f, cy = float(p.h) * 0.5f;
  float dx = float(x) - cx, dy = float(y) - cy;
  float rq = float(idx) / 128.0f;
  float u = 1.0f - rq * rq;
  float s = 1.0f + p.k * u * u;
  dst[y * p.w + x] = sampleDistortU8(src, p.w, p.h, cx + dx * s, cy + dy * s);
}

struct HSParams {
  uint count;
  int hShift;
  int sat;
  int sBytePos;
  int sByteNeg;
  int light;
  int lScale;
};

kernel void hue_sat_master_rgb8(
  device const uchar4* src [[buffer(0)]],
  device uchar4* dst [[buffer(1)]],
  constant HSParams& p [[buffer(2)]],
  uint gid [[thread_position_in_grid]]
) {
  if (gid >= p.count) return;
  uchar4 px = src[gid];
  int r = int(px.x), g = int(px.y), b = int(px.z);
  if (p.light < 0) {
    r = (r * p.lScale + 127) / 255;
    g = (g * p.lScale + 127) / 255;
    b = (b * p.lScale + 127) / 255;
  } else if (p.light > 0) {
    r += ((255 - r) * p.lScale + 127) / 255;
    g += ((255 - g) * p.lScale + 127) / 255;
    b += ((255 - b) * p.lScale + 127) / 255;
  }
  int mx = max(r, max(g, b));
  int mn = min(r, min(g, b));
  int d0 = mx - mn;
  if (d0 == 0) {
    uchar v = uchar(mx);
    dst[gid] = uchar4(v, v, v, px.w);
    return;
  }
  int halfD = d0 >> 1;
  int sec, f;
  if (mx == r) {
    if (g >= b) { sec = 0; f = ((g - b) * 255 + halfD) / d0; }
    else { sec = 5; f = 255 - (((b - g) * 255 + halfD) / d0); }
  } else if (mx == g) {
    if (b >= r) { sec = 2; f = ((b - r) * 255 + halfD) / d0; }
    else { sec = 1; f = 255 - (((r - b) * 255 + halfD) / d0); }
  } else {
    if (r >= g) { sec = 4; f = ((r - g) * 255 + halfD) / d0; }
    else { sec = 3; f = 255 - (((g - r) * 255 + halfD) / d0); }
  }
  int hIdx = (((sec * 255 + f + p.hShift) % 1530) + 1530) % 1530;
  int s = mx + mn;
  int d = d0;
  int maxD = min(s, 510 - s);
  if (p.sat > 0 && maxD > 0) {
    int den = max(1, 255 - p.sBytePos);
    d = min(maxD, (d * 255 + (den - 1) / 2) / den);
  } else if (p.sat < 0) {
    d = (d * (255 - p.sByteNeg) + 127) / 255;
  }
  mx = (s + d) >> 1;
  mn = (s - d) >> 1;
  d = mx - mn;
  int sec2 = hIdx / 255;
  int rem = hIdx % 255;
  int up = mn + ((d * rem + 127) >> 8);
  int dn = mn + ((d * (255 - rem) + 127) >> 8);
  int orr, ogg, obb;
  if (sec2 == 0) { orr = mx; ogg = up; obb = mn; }
  else if (sec2 == 1) { orr = dn; ogg = mx; obb = mn; }
  else if (sec2 == 2) { orr = mn; ogg = mx; obb = up; }
  else if (sec2 == 3) { orr = mn; ogg = dn; obb = mx; }
  else if (sec2 == 4) { orr = up; ogg = mn; obb = mx; }
  else { orr = mx; ogg = mn; obb = dn; }
  dst[gid] = uchar4(uchar(orr), uchar(ogg), uchar(obb), px.w);
}

struct ConvParams {
  int w, h, center, ortho, diag, shift, bias;
};

kernel void convolve3x3_cross_u8(
  device const uchar4* src [[buffer(0)]],
  device uchar4* dst [[buffer(1)]],
  constant ConvParams& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.w || y >= p.h) return;
  int xm = max(0, x - 1), xp = min(p.w - 1, x + 1);
  int ym = max(0, y - 1), yp = min(p.h - 1, y + 1);
  int rU = ym * p.w, rC = y * p.w, rD = yp * p.w;
  uchar4 cc = src[rC + x];
  int3 s = p.center * int3(cc.xyz)
         + p.ortho * (int3(src[rU + x].xyz) + int3(src[rD + x].xyz) + int3(src[rC + xm].xyz) + int3(src[rC + xp].xyz));
  if (p.diag != 0) {
    s += p.diag * (int3(src[rU + xm].xyz) + int3(src[rU + xp].xyz) + int3(src[rD + xm].xyz) + int3(src[rD + xp].xyz));
  }
  int3 out3 = clamp((s + p.bias) >> p.shift, int3(0), int3(255));
  dst[rC + x] = uchar4(uchar(out3.x), uchar(out3.y), uchar(out3.z), cc.w);
}

// Compact uchar4/ushort4 Apple Silicon Kernels (2.7x-4x lower memory bandwidth + 32KB SRAM Median)
struct PadU8Params { int w, h, pad, curW, curH, transpose; };
kernel void pad_u8_to_u8(
  device const uchar4* src [[buffer(0)]],
  device uchar4* dst [[buffer(1)]],
  constant PadU8Params& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.curW || y >= p.curH) return;
  int sx = clamp(x - p.pad, 0, p.w - 1);
  int sy = clamp(y - p.pad, 0, p.h - 1);
  int srcIdx = (p.transpose != 0) ? (sx * p.h + sy) : (sy * p.w + sx);
  dst[y * p.curW + x] = src[srcIdx];
}

struct TransposeOutParams { int w, h; };
kernel void transpose_u8_out(
  device const uchar4* src [[buffer(0)]],
  device uchar4* dst [[buffer(1)]],
  constant TransposeOutParams& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.w || y >= p.h) return;
  dst[x * p.h + y] = src[y * p.w + x];
}

kernel void box_h_u8_to_u16(
  device const uchar4* src [[buffer(0)]],
  device ushort4* dst [[buffer(1)]],
  constant BoxHParams& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x0 = int(gid.x) * p.chunkW;
  int y = int(gid.y);
  if (x0 >= p.dstW || y >= p.h) return;
  int x1 = min(x0 + p.chunkW, p.dstW);
  int srcRow = y * p.srcW;
  int dstRow = y * p.dstW;
  int bw = p.bw;
  uint4 acc = uint4(0);
  for (int k = 0; k < bw; k++) { acc += uint4(src[srcRow + x0 + k]); }
  dst[dstRow + x0] = ushort4(acc);
  for (int x = x0 + 1; x < x1; x++) {
    acc = acc - uint4(src[srcRow + x - 1]) + uint4(src[srcRow + x + bw - 1]);
    dst[dstRow + x] = ushort4(acc);
  }
}

struct BoxVParamsU16 { int w, srcH, dstH, bw; uint denom, halfD; int chunkH; };
kernel void box_v_u16_div_to_u8(
  device const ushort4* src [[buffer(0)]],
  device uchar4* dst [[buffer(1)]],
  constant BoxVParamsU16& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x);
  int y0 = int(gid.y) * p.chunkH;
  if (x >= p.w || y0 >= p.dstH) return;
  int y1 = min(y0 + p.chunkH, p.dstH);
  int bw = p.bw, w = p.w;
  uint4 acc = uint4(0);
  for (int k = 0; k < bw; k++) { acc += uint4(src[(y0 + k) * w + x]); }
  dst[y0 * w + x] = uchar4((acc + p.halfD) / p.denom);
  for (int y = y0 + 1; y < y1; y++) {
    acc = acc - uint4(src[(y - 1) * w + x]) + uint4(src[(y + bw - 1) * w + x]);
    dst[y * w + x] = uchar4((acc + p.halfD) / p.denom);
  }
}

kernel void fir_h_u8_to_u16(
  device const uchar4* src [[buffer(0)]],
  device ushort4* dst [[buffer(1)]],
  constant FIRParams& p [[buffer(2)]],
  constant int* weights [[buffer(3)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.w || y >= p.h) return;
  int row = y * p.w;
  int4 acc = int4(0);
  for (int k = -p.rad; k <= p.rad; k++) {
    int sx = clamp(x + k, 0, p.w - 1);
    acc += int4(src[row + sx]) * weights[k + p.rad];
  }
  dst[row + x] = ushort4((acc + p.halfSum) / p.sum);
}

kernel void fir_v_u16_to_u8(
  device const ushort4* src [[buffer(0)]],
  device uchar4* dst [[buffer(1)]],
  constant FIRParams& p [[buffer(2)]],
  constant int* weights [[buffer(3)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.w || y >= p.h) return;
  int4 acc = int4(0);
  for (int k = -p.rad; k <= p.rad; k++) {
    int sy = clamp(y + k, 0, p.h - 1);
    acc += int4(src[sy * p.w + x]) * weights[k + p.rad];
  }
  dst[y * p.w + x] = uchar4(clamp((acc + p.halfSum) / p.sum, int4(0), int4(255)));
}

kernel void unsharp_combine_u8_u8(
  device uchar4* orig [[buffer(0)]],
  device const uchar4* blurred [[buffer(1)]],
  constant USMParams& p [[buffer(2)]],
  uint gid [[thread_position_in_grid]]
) {
  if (gid >= p.count) return;
  uchar4 s = orig[gid];
  uchar4 b = blurred[gid];
  int sr = int(s.x), sg = int(s.y), sb = int(s.z);
  int dr = sr - int(b.x), dg = sg - int(b.y), db = sb - int(b.z);
  int or_ = (abs(dr) >= p.threshold) ? clamp(int(floor(float(sr) + float(dr) * p.scale + 0.5f)), 0, 255) : sr;
  int og_ = (abs(dg) >= p.threshold) ? clamp(int(floor(float(sg) + float(dg) * p.scale + 0.5f)), 0, 255) : sg;
  int ob_ = (abs(db) >= p.threshold) ? clamp(int(floor(float(sb) + float(db) * p.scale + 0.5f)), 0, 255) : sb;
  orig[gid] = uchar4(uchar(or_), uchar(og_), uchar(ob_), s.w);
}

kernel void highpass_combine_u8_u8(
  device uchar4* orig [[buffer(0)]],
  device const uchar4* blurred [[buffer(1)]],
  constant uint& count [[buffer(2)]],
  uint gid [[thread_position_in_grid]]
) {
  if (gid >= count) return;
  uchar4 s = orig[gid];
  uchar4 b = blurred[gid];
  int or_ = clamp(128 + int(s.x) - int(b.x), 0, 255);
  int og_ = clamp(128 + int(s.y) - int(b.y), 0, 255);
  int ob_ = clamp(128 + int(s.z) - int(b.z), 0, 255);
  orig[gid] = uchar4(uchar(or_), uchar(og_), uchar(ob_), s.w);
}

kernel void motion_blur_box_h_u8(
  device const uchar4* src [[buffer(0)]],
  device uchar4* dst [[buffer(1)]],
  constant MBoxParams& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x0 = int(gid.x) * p.chunkW;
  int y = int(gid.y);
  if (x0 >= p.w || y >= p.h) return;
  int x1 = min(x0 + p.chunkW, p.w);
  int row = y * p.w;
  int4 acc = int4(0);
  for (int k = -p.left; k <= p.right; k++) { acc += int4(src[row + clamp(x0 + k, 0, p.w - 1)]); }
  dst[row + x0] = uchar4((acc + p.bias) / p.taps);
  for (int x = x0 + 1; x < x1; x++) {
    int remX = clamp(x - 1 - p.left, 0, p.w - 1);
    int addX = clamp(x + p.right, 0, p.w - 1);
    acc = acc - int4(src[row + remX]) + int4(src[row + addX]);
    dst[row + x] = uchar4((acc + p.bias) / p.taps);
  }
}

kernel void motion_blur_v_shear_u8(
  device const uchar4* src [[buffer(0)]],
  device uchar4* dst [[buffer(1)]],
  device const float* shifts [[buffer(2)]],
  constant ShearParams& p [[buffer(3)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.w || y >= p.outH) return;
  float ys = (p.sign < 0.0f) ? (float(y - p.padY) - shifts[x]) : (float(y + p.padY) + shifts[x]);
  int iy = int(floor(ys));
  float fy = ys - float(iy);
  int phase = clamp(int(floor(fy * 128.0f)), 0, 127);
  float t = float(phase) / 128.0f;
  float4 acc = float4(0.0f);
  for (int oy = -1; oy <= 2; oy++) {
    float wt = bicubicWeightKeys(t - float(oy));
    int py = clamp(iy + oy, 0, p.inH - 1);
    acc += float4(src[py * p.w + x]) * wt;
  }
  dst[y * p.w + x] = uchar4(clamp(int4(floor(acc + 0.5f)), int4(0), int4(p.maxVal)));
}

inline void find_bin16(
  ushort4 v0, ushort4 v1, ushort4 v2, ushort4 v3,
  int target, thread int& outBin, thread int& outAcc
) {
  int a = 0, n;
  n = a + int(v0.x); if (n > target) { outBin = 0; outAcc = a; return; } a = n;
  n = a + int(v0.y); if (n > target) { outBin = 1; outAcc = a; return; } a = n;
  n = a + int(v0.z); if (n > target) { outBin = 2; outAcc = a; return; } a = n;
  n = a + int(v0.w); if (n > target) { outBin = 3; outAcc = a; return; } a = n;
  n = a + int(v1.x); if (n > target) { outBin = 4; outAcc = a; return; } a = n;
  n = a + int(v1.y); if (n > target) { outBin = 5; outAcc = a; return; } a = n;
  n = a + int(v1.z); if (n > target) { outBin = 6; outAcc = a; return; } a = n;
  n = a + int(v1.w); if (n > target) { outBin = 7; outAcc = a; return; } a = n;
  n = a + int(v2.x); if (n > target) { outBin = 8; outAcc = a; return; } a = n;
  n = a + int(v2.y); if (n > target) { outBin = 9; outAcc = a; return; } a = n;
  n = a + int(v2.z); if (n > target) { outBin = 10; outAcc = a; return; } a = n;
  n = a + int(v2.w); if (n > target) { outBin = 11; outAcc = a; return; } a = n;
  n = a + int(v3.x); if (n > target) { outBin = 12; outAcc = a; return; } a = n;
  n = a + int(v3.y); if (n > target) { outBin = 13; outAcc = a; return; } a = n;
  n = a + int(v3.z); if (n > target) { outBin = 14; outAcc = a; return; } a = n;
  outBin = 15; outAcc = a;
}

struct MedianParams { int w, h, r, wStrip, tileH, midRank, yStart, yEnd; };
kernel void median_sram_u8(
  device const uchar* srcB [[buffer(0)]],
  device uchar* dstB [[buffer(1)]],
  constant MedianParams& p [[buffer(2)]],
  threadgroup uchar4* colCoarse [[threadgroup(0)]],
  threadgroup uchar4* colFine [[threadgroup(1)]],
  uint2 tgid [[threadgroup_position_in_grid]],
  uint tid_u [[thread_index_in_threadgroup]]
) {
  threadgroup uchar* colCoarseB = (threadgroup uchar*)colCoarse;
  threadgroup uchar* colFineB = (threadgroup uchar*)colFine;
  int tid = int(tid_u);
  int w = p.w, h = p.h, r = p.r, wStrip = p.wStrip;
  int colW = wStrip + 2 * r;
  int winW = 2 * r + 1;
  int midRank = p.midRank;
  int x0 = int(tgid.x) * wStrip;
  int y0 = p.yStart + int(tgid.y) * p.tileH;
  int y1 = min(p.yEnd, y0 + p.tileH);
  if (x0 >= w || y0 >= p.yEnd) return;
  int sx = clamp(x0 - r + tid, 0, w - 1);
  int outX = x0 + tid;
  bool activeCol = (tid < colW);
  bool activeOut = (tid < wStrip && outX < w);

  for (int ch = 0; ch < 3; ch++) {
    if (activeCol) {
      int cBase = tid * 4;
      colCoarse[cBase] = uchar4(0); colCoarse[cBase + 1] = uchar4(0);
      colCoarse[cBase + 2] = uchar4(0); colCoarse[cBase + 3] = uchar4(0);
      for (int b = 0; b < 16; b++) {
        int fBase = (b * colW + tid) * 4;
        colFine[fBase] = uchar4(0); colFine[fBase + 1] = uchar4(0);
        colFine[fBase + 2] = uchar4(0); colFine[fBase + 3] = uchar4(0);
      }
    }
    threadgroup_barrier(mem_flags::mem_threadgroup);

    if (activeCol) {
      for (int dy = -r; dy <= r; dy++) {
        int sy = clamp(y0 + dy, 0, h - 1);
        int v = int(srcB[(sy * w + sx) * 4 + ch]);
        int b = v >> 4;
        colCoarseB[tid * 16 + b] += 1;
        colFineB[(b * colW + tid) * 16 + (v & 15)] += 1;
      }
    }
    threadgroup_barrier(mem_flags::mem_threadgroup);

    for (int y = y0; y < y1; y++) {
      if (y > y0 && activeCol) {
        int outY = clamp(y - 1 - r, 0, h - 1);
        int inY = clamp(y + r, 0, h - 1);
        if (outY != inY) {
          int ov = int(srcB[(outY * w + sx) * 4 + ch]);
          int iv = int(srcB[(inY * w + sx) * 4 + ch]);
          if (ov != iv) {
            int ob = ov >> 4, ib = iv >> 4;
            colCoarseB[tid * 16 + ob] -= 1;
            colFineB[(ob * colW + tid) * 16 + (ov & 15)] -= 1;
            colCoarseB[tid * 16 + ib] += 1;
            colFineB[(ib * colW + tid) * 16 + (iv & 15)] += 1;
          }
        }
      }
      threadgroup_barrier(mem_flags::mem_threadgroup);

      if (activeOut) {
        ushort4 c0 = ushort4(0), c1 = ushort4(0), c2 = ushort4(0), c3 = ushort4(0);
        int baseC = tid * 4;
        for (int k = 0; k < winW; k++) {
          c0 += ushort4(colCoarse[baseC]); c1 += ushort4(colCoarse[baseC + 1]);
          c2 += ushort4(colCoarse[baseC + 2]); c3 += ushort4(colCoarse[baseC + 3]);
          baseC += 4;
        }
        int bucket = 0, acc = 0;
        find_bin16(c0, c1, c2, c3, midRank, bucket, acc);
        int rem = midRank - acc;

        ushort4 f0 = ushort4(0), f1 = ushort4(0), f2 = ushort4(0), f3 = ushort4(0);
        int baseF = (bucket * colW + tid) * 4;
        for (int k = 0; k < winW; k++) {
          f0 += ushort4(colFine[baseF]); f1 += ushort4(colFine[baseF + 1]);
          f2 += ushort4(colFine[baseF + 2]); f3 += ushort4(colFine[baseF + 3]);
          baseF += 4;
        }
        int off = 0, dummyAcc = 0;
        find_bin16(f0, f1, f2, f3, rem, off, dummyAcc);
        int dstOff = (y * w + outX) * 4;
        dstB[dstOff + ch] = uchar((bucket << 4) | off);
        if (ch == 0) { dstB[dstOff + 3] = srcB[dstOff + 3]; }
      }
      threadgroup_barrier(mem_flags::mem_threadgroup);
    }
  }
}

kernel void invert_rgb8(
  device uchar4* px [[buffer(0)]],
  constant uint& count [[buffer(1)]],
  uint gid [[thread_position_in_grid]]
) {
  if (gid >= count) return;
  uchar4 p = px[gid];
  px[gid] = uchar4(255 - p.x, 255 - p.y, 255 - p.z, p.w);
}

kernel void desaturate_rgb8(
  device uchar4* px [[buffer(0)]],
  constant uint& count [[buffer(1)]],
  uint gid [[thread_position_in_grid]]
) {
  if (gid >= count) return;
  uchar4 p = px[gid];
  uchar mx = max(p.x, max(p.y, p.z));
  uchar mn = min(p.x, min(p.y, p.z));
  uchar v = uchar((int(mx) + int(mn)) >> 1);
  px[gid] = uchar4(v, v, v, p.w);
}

struct RawRcdParams { int w, h, cfa_pat, pad; };

inline int bayer_color(int x, int y, int pat) {
  int rx = x & 1, ry = y & 1;
  if (pat == 0) return (ry == 0 && rx == 0) ? 0 : ((ry == 1 && rx == 1) ? 2 : 1);
  if (pat == 1) return (ry == 0 && rx == 0) ? 2 : ((ry == 1 && rx == 1) ? 0 : 1);
  if (pat == 2) return (ry == 0 && rx == 1) ? 0 : ((ry == 1 && rx == 0) ? 2 : 1);
  return (ry == 0 && rx == 1) ? 2 : ((ry == 1 && rx == 0) ? 0 : 1);
}

inline float sample_f32_clamped(device const float* buf, int w, int h, int x, int y) {
  return buf[clamp(y, 0, h - 1) * w + clamp(x, 0, w - 1)];
}

kernel void raw_rcd_green_f32(
  device const float* cfa [[buffer(0)]],
  device float* green [[buffer(1)]],
  constant RawRcdParams& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.w || y >= p.h) return;
  int idx = y * p.w + x;
  if (bayer_color(x, y, p.cfa_pat) == 1) { green[idx] = cfa[idx]; return; }
  const float eps = 1e-5f;
  float c0 = sample_f32_clamped(cfa, p.w, p.h, x, y);
  float gn = sample_f32_clamped(cfa, p.w, p.h, x, y - 1);
  float gs = sample_f32_clamped(cfa, p.w, p.h, x, y + 1);
  float gw = sample_f32_clamped(cfa, p.w, p.h, x - 1, y);
  float ge = sample_f32_clamped(cfa, p.w, p.h, x + 1, y);
  float cn = sample_f32_clamped(cfa, p.w, p.h, x, y - 2);
  float cs = sample_f32_clamped(cfa, p.w, p.h, x, y + 2);
  float cw = sample_f32_clamped(cfa, p.w, p.h, x - 2, y);
  float ce = sample_f32_clamped(cfa, p.w, p.h, x + 2, y);
  float v_grad = fabs(gn - gs) + fabs(2.0f * c0 - cn - cs)
    + 0.5f * (fabs(sample_f32_clamped(cfa, p.w, p.h, x, y - 3) - gn)
            + fabs(sample_f32_clamped(cfa, p.w, p.h, x, y + 3) - gs));
  float h_grad = fabs(gw - ge) + fabs(2.0f * c0 - cw - ce)
    + 0.5f * (fabs(sample_f32_clamped(cfa, p.w, p.h, x - 3, y) - gw)
            + fabs(sample_f32_clamped(cfa, p.w, p.h, x + 3, y) - ge));
  float v_est = 0.5f * (gn + gs) + 0.25f * (2.0f * c0 - cn - cs);
  float h_est = 0.5f * (gw + ge) + 0.25f * (2.0f * c0 - cw - ce);
  float wv = 1.0f / (v_grad * v_grad + eps);
  float wh = 1.0f / (h_grad * h_grad + eps);
  float est = (wv * v_est + wh * h_est) / (wv + wh);
  float g_min = min(min(gn, gs), min(gw, ge));
  float g_max = max(max(gn, gs), max(gw, ge));
  green[idx] = max(clamp(est, g_min * 0.85f, g_max * 1.15f), 0.0f);
}

kernel void raw_rcd_chroma_f32(
  device const float* cfa [[buffer(0)]],
  device const float* green [[buffer(1)]],
  device const uchar* clipped [[buffer(2)]],
  device float4* dst [[buffer(3)]],
  constant RawRcdParams& p [[buffer(4)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.w || y >= p.h) return;
  int idx = y * p.w + x;
  int ch = bayer_color(x, y, p.cfa_pat);
  float g0 = green[idx];
  const float eps = 1e-5f;
  float r = g0, g = g0, b = g0;
  if (ch == 0 || ch == 2) {
    float d_nw = sample_f32_clamped(cfa, p.w, p.h, x - 1, y - 1) - sample_f32_clamped(green, p.w, p.h, x - 1, y - 1);
    float d_ne = sample_f32_clamped(cfa, p.w, p.h, x + 1, y - 1) - sample_f32_clamped(green, p.w, p.h, x + 1, y - 1);
    float d_sw = sample_f32_clamped(cfa, p.w, p.h, x - 1, y + 1) - sample_f32_clamped(green, p.w, p.h, x - 1, y + 1);
    float d_se = sample_f32_clamped(cfa, p.w, p.h, x + 1, y + 1) - sample_f32_clamped(green, p.w, p.h, x + 1, y + 1);
    float dp = d_nw - d_se, dq = d_ne - d_sw;
    float wp = 1.0f / (dp * dp + eps), wq = 1.0f / (dq * dq + eps);
    float opp_diff = (wp * 0.5f * (d_nw + d_se) + wq * 0.5f * (d_ne + d_sw)) / (wp + wq);
    if (ch == 0) { r = cfa[idx]; b = max(g0 + opp_diff, 0.0f); }
    else { b = cfa[idx]; r = max(g0 + opp_diff, 0.0f); }
  } else {
    float dh_l = sample_f32_clamped(cfa, p.w, p.h, x - 1, y) - sample_f32_clamped(green, p.w, p.h, x - 1, y);
    float dh_r = sample_f32_clamped(cfa, p.w, p.h, x + 1, y) - sample_f32_clamped(green, p.w, p.h, x + 1, y);
    float dv_u = sample_f32_clamped(cfa, p.w, p.h, x, y - 1) - sample_f32_clamped(green, p.w, p.h, x, y - 1);
    float dv_d = sample_f32_clamped(cfa, p.w, p.h, x, y + 1) - sample_f32_clamped(green, p.w, p.h, x, y + 1);
    float h_val = max(g0 + 0.5f * (dh_l + dh_r), 0.0f);
    float v_val = max(g0 + 0.5f * (dv_u + dv_d), 0.0f);
    if (bayer_color(min(x + 1, p.w - 1), y, p.cfa_pat) == 0) { r = h_val; b = v_val; }
    else { b = h_val; r = v_val; }
  }
  if (clipped[idx] != 0) {
    float max_c = max(r, max(g, b)), min_c = min(r, min(g, b));
    if (max_c > 0.98f) {
      float blend = clamp((max_c - 0.98f) / 0.35f, 0.0f, 1.0f);
      float lum = max(r * 0.2126f + g * 0.7152f + b * 0.0722f, min_c);
      float target = max(lum, max_c * 0.96f);
      r = mix(r, target, blend); g = mix(g, target, blend); b = mix(b, target, blend);
    }
  }
  dst[idx] = float4(r, g, b, 1.0f);
}

struct RawDenoiseParams {
  int w, h, step, do_luma;
  int do_chroma;
  float inv_2sy2, inv_2sc2, pad;
};

inline float3 lin_rgb_to_ycbcr(float3 c) {
  float y = 0.2126f * c.x + 0.7152f * c.y + 0.0722f * c.z;
  return float3(y, (c.z - y) * 0.5389f, (c.x - y) * 0.6350f);
}
inline float3 ycbcr_to_lin_rgb(float3 ycc) {
  float r = ycc.x + ycc.z / 0.6350f;
  float b = ycc.x + ycc.y / 0.5389f;
  float g = (ycc.x - 0.2126f * r - 0.0722f * b) / 0.7152f;
  return max(float3(r, g, b), float3(0.0f));
}

kernel void raw_enhance_denoise_step_f32(
  device const float4* src [[buffer(0)]],
  device float4* dst [[buffer(1)]],
  constant RawDenoiseParams& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int x = int(gid.x), y = int(gid.y);
  if (x >= p.w || y >= p.h) return;
  int idx = y * p.w + x;
  float4 c_rgba = src[idx];
  float3 c_ycc = lin_rgb_to_ycbcr(c_rgba.xyz);
  const float kw[3] = { 0.25f, 0.5f, 0.25f };
  float acc_y = 0.0f, w_y = 0.0f, acc_cb = 0.0f, acc_cr = 0.0f, w_c = 0.0f;
  float adaptive = 1.0f + sqrt(max(c_ycc.x, 0.0f)) * 2.0f;
  for (int ky = 0; ky < 3; ky++) {
    int ny = clamp(y + (ky - 1) * p.step, 0, p.h - 1);
    for (int kx = 0; kx < 3; kx++) {
      int nx = clamp(x + (kx - 1) * p.step, 0, p.w - 1);
      float sp = kw[kx] * kw[ky];
      float3 n_ycc = lin_rgb_to_ycbcr(src[ny * p.w + nx].xyz);
      float dy = n_ycc.x - c_ycc.x;
      if (p.do_luma != 0) {
        float wr = sp * exp(-(dy * dy) * p.inv_2sy2 / adaptive);
        acc_y += n_ycc.x * wr; w_y += wr;
      }
      if (p.do_chroma != 0) {
        float dcb = n_ycc.y - c_ycc.y, dcr = n_ycc.z - c_ycc.z;
        float wc = sp * exp(-(dcb * dcb + dcr * dcr + dy * dy * 0.35f) * p.inv_2sc2);
        acc_cb += n_ycc.y * wc; acc_cr += n_ycc.z * wc; w_c += wc;
      }
    }
  }
  float oy = (p.do_luma != 0 && w_y > 1e-6f) ? (acc_y / w_y) : c_ycc.x;
  float ocb = (p.do_chroma != 0 && w_c > 1e-6f) ? (acc_cb / w_c) : c_ycc.y;
  float ocr = (p.do_chroma != 0 && w_c > 1e-6f) ? (acc_cr / w_c) : c_ycc.z;
  dst[idx] = float4(ycbcr_to_lin_rgb(float3(oy, ocb, ocr)), c_rgba.w);
}

struct RawSuperResParams { int sw, sh, dw, dh; float boost, pad0, pad1, pad2; };
inline float4 sample_f4_clamped(device const float4* src, int w, int h, int x, int y) {
  return src[clamp(y, 0, h - 1) * w + clamp(x, 0, w - 1)];
}
inline float4 catmull4(float t, float4 p0, float4 p1, float4 p2, float4 p3) {
  float t2 = t * t, t3 = t2 * t;
  return 0.5f * ((2.0f * p1) + (-p0 + p2) * t + (2.0f * p0 - 5.0f * p1 + 4.0f * p2 - p3) * t2
    + (-p0 + 3.0f * p1 - 3.0f * p2 + p3) * t3);
}

kernel void raw_enhance_superres_2x_f32(
  device const float4* src [[buffer(0)]],
  device float4* dst [[buffer(1)]],
  constant RawSuperResParams& p [[buffer(2)]],
  uint2 gid [[thread_position_in_grid]]
) {
  int dx = int(gid.x), dy = int(gid.y);
  if (dx >= p.dw || dy >= p.dh) return;
  float sx_f = (float(dx) + 0.5f) * 0.5f - 0.5f;
  float sy_f = (float(dy) + 0.5f) * 0.5f - 0.5f;
  int x0 = int(floor(sx_f)), y0 = int(floor(sy_f));
  float fx = sx_f - float(x0), fy = sy_f - float(y0);
  float4 p00 = sample_f4_clamped(src, p.sw, p.sh, x0, y0);
  float4 p10 = sample_f4_clamped(src, p.sw, p.sh, x0 + 1, y0);
  float4 p01 = sample_f4_clamped(src, p.sw, p.sh, x0, y0 + 1);
  float4 p11 = sample_f4_clamped(src, p.sw, p.sh, x0 + 1, y0 + 1);
  float l00 = 0.2126f * p00.x + 0.7152f * p00.y + 0.0722f * p00.z;
  float l10 = 0.2126f * p10.x + 0.7152f * p10.y + 0.0722f * p10.z;
  float l01 = 0.2126f * p01.x + 0.7152f * p01.y + 0.0722f * p01.z;
  float l11 = 0.2126f * p11.x + 0.7152f * p11.y + 0.0722f * p11.z;
  float dA = fabs(l00 - l11), dB = fabs(l10 - l01);
  float wA = 1.0f / (dA * dA + 1e-4f), wB = 1.0f / (dB * dB + 1e-4f);
  float aniso = clamp(fabs(dA - dB) / (dA + dB + 0.02f), 0.0f, 1.0f);
  float4 col[4];
  for (int j = 0; j < 4; j++) {
    int yy = y0 + j - 1;
    col[j] = catmull4(fx, sample_f4_clamped(src, p.sw, p.sh, x0 - 1, yy),
      sample_f4_clamped(src, p.sw, p.sh, x0, yy),
      sample_f4_clamped(src, p.sw, p.sh, x0 + 1, yy),
      sample_f4_clamped(src, p.sw, p.sh, x0 + 2, yy));
  }
  float4 bicubic = catmull4(fy, col[0], col[1], col[2], col[3]);
  float4 diag = (wA * 0.5f * (p00 + p11) + wB * 0.5f * (p10 + p01)) / (wA + wB);
  float4 blended = mix(bicubic, diag, aniso * 0.45f);
  float4 cmin = min(min(p00, p10), min(p01, p11));
  float4 cmax = max(max(p00, p10), max(p01, p11));
  float3 clamped = clamp(blended.xyz, cmin.xyz * 0.96f, cmax.xyz * 1.04f + 1e-4f);
  float3 avg = 0.25f * (p00.xyz + p10.xyz + p01.xyz + p11.xyz);
  dst[dy * p.dw + dx] = float4(max(clamped + (clamped - avg) * p.boost, float3(0.0f)), clamp(blended.w, 0.0f, 1.0f));
}
"""
}
