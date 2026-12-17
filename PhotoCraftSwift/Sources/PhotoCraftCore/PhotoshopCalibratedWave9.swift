import Foundation

/// Resampling kernels matching Adobe Photoshop 2026 (`27.2.0`) Image Size & Free Transform.
public enum PhotoshopResamplingMethod: String, CaseIterable, Codable, Sendable {
  case nearest = "Nearest Neighbor"
  case bilinear = "Bilinear"
  case bicubic = "Bicubic"
  case bicubicSharper = "Bicubic Sharper"
  case bicubicSmoother = "Bicubic Smoother"
}

extension PhotoshopCalibratedEngine {
  @inline(__always)
  private static func keysCubic(_ t: Double, a: Double) -> Double {
    let x = abs(t)
    if x < 1.0 {
      return ((a + 2.0) * x - (a + 3.0)) * x * x + 1.0
    }
    if x < 2.0 {
      return ((a * x - 5.0 * a) * x + 8.0 * a) * x - 4.0 * a
    }
    return 0.0
  }

  @inline(__always)
  private static func clampInt(_ v: Int, _ lo: Int, _ hi: Int) -> Int {
    v < lo ? lo : (v > hi ? hi : v)
  }

  @inline(__always)
  private static func toPS15(_ v16: Int) -> Int {
    (v16 * 32768 + 32767) / 65535
  }

  @inline(__always)
  private static func fromPS15(_ v15: Int) -> Int {
    (clampInt(v15, 0, 32768) * 65535 + 16383) / 32768
  }

  /// Photoshop 2026 (`27.2.0`)-calibrated separable H-then-V Image Size resampling.
  ///
  /// Calibrated against live Photoshop `27.2.0` RGB8 & RGB16 captures:
  /// - `.bicubic`: H-then-V separable Keys cubic (`a = -0.75`, `kscale = max(1, src/dst)`),
  ///   clamped edges, normalized per output pixel, with intermediate pass clamp & round
  ///   to `[0, 255]` (RGB8) or `[0, 32768]` 15-bit working grid (RGB16).
  /// - `.bicubicSharper`: Keys cubic with `s = 1.05` (`a = -1.80` downscale, `a = -1.00` upscale).
  /// - `.bicubicSmoother`: Keys cubic with `s = 1.15`, `a = -0.625` (`-5/8`).
  public static func resize(
    _ surface: Surface,
    width dstW: Int,
    height dstH: Int,
    method: PhotoshopResamplingMethod = .bicubic
  ) throws -> Surface {
    try surface.validated()
    guard dstW > 0, dstH > 0 else {
      throw CraftError.invalid("Resize dimensions must be positive.")
    }
    let srcW = surface.width, srcH = surface.height
    if dstW == srcW && dstH == srcH { return surface }

    switch method {
    case .nearest:
      let t = Transform2D.scale(Double(dstW) / Double(srcW), Double(dstH) / Double(srcH))
      return try RasterGeometry.render(
        surface, transform: t, bounds: IntRect(x: 0, y: 0, width: dstW, height: dstH),
        method: .nearest, clampEdges: true)
    case .bilinear:
      let t = Transform2D.scale(Double(dstW) / Double(srcW), Double(dstH) / Double(srcH))
      return try RasterGeometry.render(
        surface, transform: t, bounds: IntRect(x: 0, y: 0, width: dstW, height: dstH),
        method: .bilinear, clampEdges: true)
    case .bicubic, .bicubicSharper, .bicubicSmoother:
      break
    }

    guard surface.depth == .u8 || surface.depth == .u16 else {
      let t = Transform2D.scale(Double(dstW) / Double(srcW), Double(dstH) / Double(srcH))
      return try RasterGeometry.render(
        surface, transform: t, bounds: IntRect(x: 0, y: 0, width: dstW, height: dstH),
        method: .bicubic, clampEdges: true)
    }

    let is16 = surface.depth == .u16
    let maxVal = is16 ? 32768 : 255
    let maxValD = Double(maxVal)

    // Extract integer working grid (RGBA in 0...255 or 0...32768) in parallel
    let srcN = srcW * srcH
    var srcBuf = [Int](repeating: 0, count: srcN * 4)
    var hasTransparency = false
    if !is16 {
      var packed = [UInt8](repeating: 0, count: srcN * 4)
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      var rowHasTrans = [UInt8](repeating: 0, count: srcH)
      packed.withUnsafeBufferPointer { pBuf in
        srcBuf.withUnsafeMutableBufferPointer { sBuf in
          rowHasTrans.withUnsafeMutableBufferPointer { tBuf in
            nonisolated(unsafe) let src = pBuf.baseAddress!
            nonisolated(unsafe) let dst = sBuf.baseAddress!
            nonisolated(unsafe) let trans = tBuf.baseAddress!
            DispatchQueue.concurrentPerform(iterations: srcH) { y in
              var localT: UInt8 = 0
              let base = y * srcW * 4
              let end = base + srcW * 4
              var i = base
              while i < end {
                let a = src[i + 3]
                if a < 255 { localT = 1 }
                dst[i] = Int(src[i]); dst[i + 1] = Int(src[i + 1])
                dst[i + 2] = Int(src[i + 2]); dst[i + 3] = Int(a)
                i += 4
              }
              trans[y] = localT
            }
          }
        }
      }
      hasTransparency = rowHasTrans.contains(1)
    } else {
      var packed16 = [UInt16](repeating: 0, count: srcN * 4)
      packed16.withUnsafeMutableBufferPointer { surface.packRGBA16WorkingParallel(into: $0.baseAddress!) }
      var rowHasTrans = [UInt8](repeating: 0, count: srcH)
      packed16.withUnsafeBufferPointer { pBuf in
        srcBuf.withUnsafeMutableBufferPointer { sBuf in
          rowHasTrans.withUnsafeMutableBufferPointer { tBuf in
            nonisolated(unsafe) let src = pBuf.baseAddress!
            nonisolated(unsafe) let dst = sBuf.baseAddress!
            nonisolated(unsafe) let trans = tBuf.baseAddress!
            DispatchQueue.concurrentPerform(iterations: srcH) { y in
              var localT: UInt8 = 0
              let base = y * srcW * 4
              let end = base + srcW * 4
              var i = base
              while i < end {
                let a = src[i + 3]
                if a < 32768 { localT = 1 }
                dst[i] = Int(src[i]); dst[i + 1] = Int(src[i + 1])
                dst[i + 2] = Int(src[i + 2]); dst[i + 3] = Int(a)
                i += 4
              }
              trans[y] = localT
            }
          }
        }
      }
      hasTransparency = rowHasTrans.contains(1)
    }

    func kernelParams(srcLen: Int, dstLen: Int) -> (kscale: Double, a: Double) {
      let ratio = Double(srcLen) / Double(dstLen)
      let baseScale = max(1.0, ratio)
      switch method {
      case .bicubic:
        return (baseScale, -0.75)
      case .bicubicSharper:
        return (baseScale * 1.05, ratio > 1.0 ? -1.80 : -1.00)
      case .bicubicSmoother:
        return (baseScale * 1.15, -0.625)
      case .nearest, .bilinear:
        return (baseScale, -0.75)
      }
    }

    func buildTaps(srcLen: Int, dstLen: Int) -> [[(Int, Double)]] {
      let scale = Double(srcLen) / Double(dstLen)
      let (kscale, a) = kernelParams(srcLen: srcLen, dstLen: dstLen)
      let radius = 2.0 * kscale
      var taps = [[(Int, Double)]]()
      taps.reserveCapacity(dstLen)
      for d in 0..<dstLen {
        let center = (Double(d) + 0.5) * scale
        let lo = Int(floor(center - radius - 0.5))
        let hi = Int(ceil(center + radius - 0.5))
        var raw = [(Int, Double)]()
        var wsum = 0.0
        for s in lo...hi {
          let u = abs((Double(s) + 0.5) - center)
          let w = keysCubic(u / kscale, a: a)
          if w != 0.0 {
            let cs = clampInt(s, 0, srcLen - 1)
            raw.append((cs, w))
            wsum += w
          }
        }
        if wsum != 0.0 {
          for i in raw.indices { raw[i].1 /= wsum }
        }
        taps.append(raw)
      }
      return taps
    }

    // Pass 1 (Parallel): Horizontal (srcW x srcH -> dstW x srcH), clamp & round intermediate
    let hTaps = buildTaps(srcLen: srcW, dstLen: dstW)
    var midBuf = [Int](repeating: 0, count: dstW * srcH * 4)
    let hasTrans = hasTransparency
    srcBuf.withUnsafeBufferPointer { sPtr in
      midBuf.withUnsafeMutableBufferPointer { mPtr in
        nonisolated(unsafe) let sp = sPtr.baseAddress!
        nonisolated(unsafe) let mp = mPtr.baseAddress!
        DispatchQueue.concurrentPerform(iterations: srcH) { y in
          let sRow = y * srcW * 4
          let mRow = y * dstW * 4
          for dx in 0..<dstW {
            let tap = hTaps[dx]
            let oIdx = mRow + dx * 4
            if !hasTrans {
              var r = 0.0, g = 0.0, b = 0.0
              for (sx, w) in tap {
                let i = sRow + sx * 4
                r += Double(sp[i]) * w
                g += Double(sp[i + 1]) * w
                b += Double(sp[i + 2]) * w
              }
              mp[oIdx] = clampInt(Int(floor(r + 0.5)), 0, maxVal)
              mp[oIdx + 1] = clampInt(Int(floor(g + 0.5)), 0, maxVal)
              mp[oIdx + 2] = clampInt(Int(floor(b + 0.5)), 0, maxVal)
              mp[oIdx + 3] = maxVal
            } else {
              var r = 0.0, g = 0.0, b = 0.0, a = 0.0
              for (sx, w) in tap {
                let i = sRow + sx * 4
                let sa = Double(sp[i + 3])
                let af = sa / maxValD
                r += Double(sp[i]) * af * w
                g += Double(sp[i + 1]) * af * w
                b += Double(sp[i + 2]) * af * w
                a += sa * w
              }
              let ai = clampInt(Int(floor(a + 0.5)), 0, maxVal)
              if ai == 0 || a <= 1e-6 {
                mp[oIdx] = 0; mp[oIdx + 1] = 0; mp[oIdx + 2] = 0; mp[oIdx + 3] = 0
              } else {
                let invA = maxValD / a
                mp[oIdx] = clampInt(Int(floor(r * invA + 0.5)), 0, maxVal)
                mp[oIdx + 1] = clampInt(Int(floor(g * invA + 0.5)), 0, maxVal)
                mp[oIdx + 2] = clampInt(Int(floor(b * invA + 0.5)), 0, maxVal)
                mp[oIdx + 3] = ai
              }
            }
          }
        }
      }
    }

    // Pass 2 (Parallel): Vertical (dstW x srcH -> dstW x dstH)
    let vTaps = buildTaps(srcLen: srcH, dstLen: dstH)
    if !is16 {
      var outPacked = [UInt8](repeating: 0, count: dstW * dstH * 4)
      midBuf.withUnsafeBufferPointer { mPtr in
        outPacked.withUnsafeMutableBufferPointer { oPtr in
          nonisolated(unsafe) let mp = mPtr.baseAddress!
          nonisolated(unsafe) let op = oPtr.baseAddress!
          DispatchQueue.concurrentPerform(iterations: dstH) { dy in
            let tap = vTaps[dy]
            let outRow = dy * dstW * 4
            for dx in 0..<dstW {
              let o = outRow + dx * 4
              if !hasTrans {
                var r = 0.0, g = 0.0, b = 0.0
                for (sy, w) in tap {
                  let i = (sy * dstW + dx) * 4
                  r += Double(mp[i]) * w
                  g += Double(mp[i + 1]) * w
                  b += Double(mp[i + 2]) * w
                }
                op[o] = UInt8(clampInt(Int(floor(r + 0.5)), 0, maxVal))
                op[o + 1] = UInt8(clampInt(Int(floor(g + 0.5)), 0, maxVal))
                op[o + 2] = UInt8(clampInt(Int(floor(b + 0.5)), 0, maxVal))
                op[o + 3] = 255
              } else {
                var r = 0.0, g = 0.0, b = 0.0, a = 0.0
                for (sy, w) in tap {
                  let i = (sy * dstW + dx) * 4
                  let sa = Double(mp[i + 3])
                  let af = sa / maxValD
                  r += Double(mp[i]) * af * w
                  g += Double(mp[i + 1]) * af * w
                  b += Double(mp[i + 2]) * af * w
                  a += sa * w
                }
                let aOut = clampInt(Int(floor(a + 0.5)), 0, maxVal)
                if aOut == 0 || a <= 1e-6 {
                  op[o] = 0; op[o + 1] = 0; op[o + 2] = 0; op[o + 3] = 0
                } else {
                  let invA = maxValD / a
                  op[o] = UInt8(clampInt(Int(floor(r * invA + 0.5)), 0, maxVal))
                  op[o + 1] = UInt8(clampInt(Int(floor(g * invA + 0.5)), 0, maxVal))
                  op[o + 2] = UInt8(clampInt(Int(floor(b * invA + 0.5)), 0, maxVal))
                  op[o + 3] = UInt8(aOut)
                }
              }
            }
          }
        }
      }
      return outPacked.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: dstW, height: dstH, colorEncoding: surface.colorEncoding)
      }
    }
    var outPacked16 = [UInt16](repeating: 0, count: dstW * dstH * 4)
    midBuf.withUnsafeBufferPointer { mPtr in
      outPacked16.withUnsafeMutableBufferPointer { oPtr in
        nonisolated(unsafe) let mp = mPtr.baseAddress!
        nonisolated(unsafe) let op = oPtr.baseAddress!
        DispatchQueue.concurrentPerform(iterations: dstH) { dy in
          let tap = vTaps[dy]
          let outRow = dy * dstW * 4
          for dx in 0..<dstW {
            let o = outRow + dx * 4
            if !hasTrans {
              var r = 0.0, g = 0.0, b = 0.0
              for (sy, w) in tap {
                let i = (sy * dstW + dx) * 4
                r += Double(mp[i]) * w
                g += Double(mp[i + 1]) * w
                b += Double(mp[i + 2]) * w
              }
              op[o] = UInt16(clampInt(Int(floor(r + 0.5)), 0, maxVal))
              op[o + 1] = UInt16(clampInt(Int(floor(g + 0.5)), 0, maxVal))
              op[o + 2] = UInt16(clampInt(Int(floor(b + 0.5)), 0, maxVal))
              op[o + 3] = 32768
            } else {
              var r = 0.0, g = 0.0, b = 0.0, a = 0.0
              for (sy, w) in tap {
                let i = (sy * dstW + dx) * 4
                let sa = Double(mp[i + 3])
                let af = sa / maxValD
                r += Double(mp[i]) * af * w
                g += Double(mp[i + 1]) * af * w
                b += Double(mp[i + 2]) * af * w
                a += sa * w
              }
              let aOut = clampInt(Int(floor(a + 0.5)), 0, maxVal)
              if aOut == 0 || a <= 1e-6 {
                op[o] = 0; op[o + 1] = 0; op[o + 2] = 0; op[o + 3] = 0
              } else {
                let invA = maxValD / a
                op[o] = UInt16(clampInt(Int(floor(r * invA + 0.5)), 0, maxVal))
                op[o + 1] = UInt16(clampInt(Int(floor(g * invA + 0.5)), 0, maxVal))
                op[o + 2] = UInt16(clampInt(Int(floor(b * invA + 0.5)), 0, maxVal))
                op[o + 3] = UInt16(aOut)
              }
            }
          }
        }
      }
    }
    return outPacked16.withUnsafeBufferPointer {
      Surface.fromPackedRGBA16WorkingParallel($0.baseAddress!, width: dstW, height: dstH, colorEncoding: surface.colorEncoding)
    }
  }

  /// Photoshop 2026 (`27.2.0`)-calibrated 2-Pass separable Bicubic (`a = -0.75`, 128-phase truncated)
  /// affine Free Transform engine (Scale, Rotate, Skew, Translate, and arbitrary 2D affines).
  public static func transformAffine(
    _ surface: Surface,
    transform: Transform2D,
    bounds: IntRect,
    clampEdges: Bool = false
  ) throws -> Surface {
    try surface.validated()
    let inverse = try transform.inverted()
    let srcW = surface.width, srcH = surface.height
    let dstW = bounds.width, dstH = bounds.height
    guard dstW > 0, dstH > 0 else {
      return try Surface(
        width: max(1, dstW), height: max(1, dstH), depth: surface.depth, fill: .clear,
        colorEncoding: surface.colorEncoding)
    }

    // Fast path: pure axis-aligned positive scale + exact bounds origin -> exact separable resize
    if abs(transform.b) < 1e-12 && abs(transform.c) < 1e-12
      && transform.a > 0 && transform.d > 0
      && abs(transform.tx - Double(bounds.x)) < 1e-9
      && abs(transform.ty - Double(bounds.y)) < 1e-9
      && abs(transform.a * Double(srcW) - Double(dstW)) < 1e-6
      && abs(transform.d * Double(srcH) - Double(dstH)) < 1e-6
    {
      return try resize(surface, width: dstW, height: dstH, method: .bicubic)
    }

    guard surface.depth == .u8 || surface.depth == .u16 else {
      return try RasterGeometry.render(
        surface, transform: transform, bounds: bounds, method: .bicubic, clampEdges: clampEdges)
    }

    let is16 = surface.depth == .u16
    let maxVal = is16 ? 32768 : 255
    let maxValD = Double(maxVal)

    // Pre-extract source pixels: if fully opaque, Photoshop resamples RGB with clamped edges
    // and alpha separately with zero padding (preventing cross-seam outer-corner bleed).
    // If the source has internal semi-transparency, use premultiplied RGB.
    let srcN = srcW * srcH
    var srcBuf = [Double](repeating: 0, count: srcN * 4)
    var hasInternalTransparency = false
    if !is16 {
      var packed = [UInt8](repeating: 0, count: srcN * 4)
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      var rowTrans = [UInt8](repeating: 0, count: srcH)
      packed.withUnsafeBufferPointer { pBuf in
        srcBuf.withUnsafeMutableBufferPointer { sBuf in
          rowTrans.withUnsafeMutableBufferPointer { tBuf in
            nonisolated(unsafe) let src = pBuf.baseAddress!
            nonisolated(unsafe) let dst = sBuf.baseAddress!
            nonisolated(unsafe) let trans = tBuf.baseAddress!
            DispatchQueue.concurrentPerform(iterations: srcH) { y in
              var localT: UInt8 = 0
              var i = y * srcW * 4
              let end = i + srcW * 4
              while i < end {
                let a = src[i + 3]
                if a < 255 { localT = 1 }
                dst[i] = Double(src[i]); dst[i + 1] = Double(src[i + 1])
                dst[i + 2] = Double(src[i + 2]); dst[i + 3] = Double(a)
                i += 4
              }
              trans[y] = localT
            }
          }
        }
      }
      hasInternalTransparency = rowTrans.contains(1)
    } else {
      var packed16 = [UInt16](repeating: 0, count: srcN * 4)
      packed16.withUnsafeMutableBufferPointer { surface.packRGBA16WorkingParallel(into: $0.baseAddress!) }
      var rowTrans = [UInt8](repeating: 0, count: srcH)
      packed16.withUnsafeBufferPointer { pBuf in
        srcBuf.withUnsafeMutableBufferPointer { sBuf in
          rowTrans.withUnsafeMutableBufferPointer { tBuf in
            nonisolated(unsafe) let src = pBuf.baseAddress!
            nonisolated(unsafe) let dst = sBuf.baseAddress!
            nonisolated(unsafe) let trans = tBuf.baseAddress!
            DispatchQueue.concurrentPerform(iterations: srcH) { y in
              var localT: UInt8 = 0
              var i = y * srcW * 4
              let end = i + srcW * 4
              while i < end {
                let a = src[i + 3]
                if a < 32768 { localT = 1 }
                dst[i] = Double(src[i]); dst[i + 1] = Double(src[i + 1])
                dst[i + 2] = Double(src[i + 2]); dst[i + 3] = Double(a)
                i += 4
              }
              trans[y] = localT
            }
          }
        }
      }
      hasInternalTransparency = rowTrans.contains(1)
    }
    if hasInternalTransparency {
      srcBuf.withUnsafeMutableBufferPointer { sBuf in
        nonisolated(unsafe) let dst = sBuf.baseAddress!
        DispatchQueue.concurrentPerform(iterations: srcH) { y in
          var idx = y * srcW * 4
          let end = idx + srcW * 4
          while idx < end {
            let af = dst[idx + 3] / maxValD
            dst[idx] *= af; dst[idx + 1] *= af; dst[idx + 2] *= af
            idx += 4
          }
        }
      }
    }

    // Precompute Photoshop 27.2.0's exact 14-bit (16,384) signed fixed-point 128-phase
    // truncated-toward-zero Keys a = -0.75 4-tap LUT (normalizing residual onto dominant center tap).
    var lutInt = [Int](repeating: 0, count: 128 * 4)
    var lut = [Double](repeating: 0, count: 128 * 4)
    for ph in 0..<128 {
      let f = Double(ph) / 128.0
      let w0 = Int(keysCubic(f + 1.0, a: -0.75) * 16384.0)
      var w1 = Int(keysCubic(f, a: -0.75) * 16384.0)
      var w2 = Int(keysCubic(1.0 - f, a: -0.75) * 16384.0)
      let w3 = Int(keysCubic(2.0 - f, a: -0.75) * 16384.0)
      let rem = 16384 - (w0 + w1 + w2 + w3)
      if ph < 64 { w1 += rem } else { w2 += rem }
      let base = ph * 4
      lutInt[base + 0] = w0; lutInt[base + 1] = w1; lutInt[base + 2] = w2; lutInt[base + 3] = w3
      lut[base + 0] = Double(w0) / 16384.0
      lut[base + 1] = Double(w1) / 16384.0
      lut[base + 2] = Double(w2) / 16384.0
      lut[base + 3] = Double(w3) / 16384.0
    }

    // 1D sampling helper using raw pointer so it is lock-free & zero-copy inside concurrentPerform.
    let lutIntC = lutInt
    let lutC = lut
    @Sendable
    func sample1DPtr(
      buf: UnsafePointer<Double>, stride: Int, offset: Int, len: Int, coord: Double, kscale: Double,
      separateAlpha: Bool
    ) -> (Int, Int, Int, Int) {
      if kscale <= 1.0001 && separateAlpha {
        let i0 = Int(floor(coord))
        let frac = coord - Double(i0)
        var ph = Int(floor(frac * 128.0))
        if ph < 0 { ph = 0 } else if ph > 127 { ph = 127 }
        let baseW = ph * 4
        var ri = 0, gi = 0, bi = 0, ai = 0
        for k in 0..<4 {
          let idx = i0 + k - 1
          let w = lutIntC[baseW + k]
          let cidx = clampInt(idx, 0, len - 1)
          let pIdx = offset + cidx * stride
          ri += Int(buf[pIdx]) * w
          gi += Int(buf[pIdx + 1]) * w
          bi += Int(buf[pIdx + 2]) * w
          if idx >= 0 && idx < len {
            ai += Int(buf[pIdx + 3]) * w
          }
        }
        return (
          clampInt((ri + 8192) >> 14, 0, maxVal),
          clampInt((gi + 8192) >> 14, 0, maxVal),
          clampInt((bi + 8192) >> 14, 0, maxVal),
          clampInt((ai + 8192) >> 14, 0, maxVal)
        )
      }
      var r = 0.0, g = 0.0, b = 0.0, a = 0.0
      if kscale <= 1.0001 {
        let i0 = Int(floor(coord))
        let frac = coord - Double(i0)
        var ph = Int(floor(frac * 128.0))
        if ph < 0 { ph = 0 } else if ph > 127 { ph = 127 }
        let baseW = ph * 4
        for k in 0..<4 {
          let idx = i0 + k - 1
          let w = lutC[baseW + k]
          if idx < 0 || idx >= len { continue }
          let pIdx = offset + idx * stride
          r += buf[pIdx] * w
          g += buf[pIdx + 1] * w
          b += buf[pIdx + 2] * w
          a += buf[pIdx + 3] * w
        }
      } else {
        let radius = 2.0 * kscale
        let lo = Int(floor(coord - radius))
        let hi = Int(ceil(coord + radius))
        var wsum = 0.0
        for idx in lo...hi {
          let w = keysCubic(abs(Double(idx) - coord) / kscale, a: -0.75)
          if w == 0.0 { continue }
          wsum += w
          if separateAlpha {
            let cidx = clampInt(idx, 0, len - 1)
            let pIdx = offset + cidx * stride
            r += buf[pIdx] * w
            g += buf[pIdx + 1] * w
            b += buf[pIdx + 2] * w
            if idx >= 0 && idx < len {
              a += buf[pIdx + 3] * w
            }
          } else {
            if idx < 0 || idx >= len { continue }
            let pIdx = offset + idx * stride
            r += buf[pIdx] * w
            g += buf[pIdx + 1] * w
            b += buf[pIdx + 2] * w
            a += buf[pIdx + 3] * w
          }
        }
        if wsum != 0.0 {
          let inv = 1.0 / wsum
          r *= inv; g *= inv; b *= inv; a *= inv
        }
      }
      let ai = clampInt(Int(floor(a + 0.5)), 0, maxVal)
      if separateAlpha {
        let ri = clampInt(Int(floor(r + 0.5)), 0, maxVal)
        let gi = clampInt(Int(floor(g + 0.5)), 0, maxVal)
        let bi = clampInt(Int(floor(b + 0.5)), 0, maxVal)
        return (ri, gi, bi, ai)
      }
      if ai == 0 || a <= 1e-6 { return (0, 0, 0, 0) }
      let invA = maxValD / a
      let ri = clampInt(Int(floor(r * invA + 0.5)), 0, maxVal)
      let gi = clampInt(Int(floor(g * invA + 0.5)), 0, maxVal)
      let bi = clampInt(Int(floor(b * invA + 0.5)), 0, maxVal)
      return (ri, gi, bi, ai)
    }

    @Sendable
    func quant256(_ v: Double) -> Double {
      (v * 256.0).rounded() / 256.0
    }

    let ia = inverse.a, ib = inverse.b, ic = inverse.c, id = inverse.d
    let itx = inverse.tx, ity = inverse.ty
    let detInv = ia * id - ib * ic
    let sepAlpha = !hasInternalTransparency
    let bx = bounds.x, by = bounds.y

    var outPacked8 = is16 ? [] : [UInt8](repeating: 0, count: dstW * dstH * 4)
    var outPacked16 = is16 ? [UInt16](repeating: 0, count: dstW * dstH * 4) : []

    // Special case: Pure 1D horizontal skew / scale+H-skew (ib == 0, id == 1, integer ity)
    if abs(ib) < 1e-12 && abs(id - 1.0) < 1e-12 && abs(ity - ity.rounded()) < 1e-9 {
      let yShift = Int(ity.rounded())
      let kscaleX = max(1.0, abs(ia))
      let spanX = quant256(Double(srcW) / ia)
      let useSpanQ = abs(spanX) > 1e-6
      srcBuf.withUnsafeBufferPointer { sBuf in
        nonisolated(unsafe) let sp = sBuf.baseAddress!
        if !is16 {
          outPacked8.withUnsafeMutableBufferPointer { oBuf in
            nonisolated(unsafe) let op = oBuf.baseAddress!
            DispatchQueue.concurrentPerform(iterations: dstH) { dy in
              let yd = Double(by + dy)
              let syInt = (by + dy) + yShift
              if syInt < 0 || syInt >= srcH { return }
              let rowOff = syInt * srcW * 4
              let baseX = ic * (yd + 0.5) + itx + 0.5 * (ia - 1.0)
              let x0q = quant256(-baseX / ia)
              let outRow = dy * dstW * 4
              for dx in 0..<dstW {
                let xd = Double(bx + dx)
                let sx = useSpanQ ? (Double(srcW) * (xd - x0q) / spanX) : (ia * xd + baseX)
                if !clampEdges && (sx < -2.0 * kscaleX || sx > Double(srcW - 1) + 2.0 * kscaleX) { continue }
                let rgba = sample1DPtr(buf: sp, stride: 4, offset: rowOff, len: srcW, coord: sx, kscale: kscaleX, separateAlpha: sepAlpha)
                if rgba.3 > 0 {
                  let o = outRow + dx * 4
                  op[o] = UInt8(rgba.0); op[o + 1] = UInt8(rgba.1); op[o + 2] = UInt8(rgba.2); op[o + 3] = UInt8(rgba.3)
                }
              }
            }
          }
        } else {
          outPacked16.withUnsafeMutableBufferPointer { oBuf in
            nonisolated(unsafe) let op = oBuf.baseAddress!
            DispatchQueue.concurrentPerform(iterations: dstH) { dy in
              let yd = Double(by + dy)
              let syInt = (by + dy) + yShift
              if syInt < 0 || syInt >= srcH { return }
              let rowOff = syInt * srcW * 4
              let baseX = ic * (yd + 0.5) + itx + 0.5 * (ia - 1.0)
              let x0q = quant256(-baseX / ia)
              let outRow = dy * dstW * 4
              for dx in 0..<dstW {
                let xd = Double(bx + dx)
                let sx = useSpanQ ? (Double(srcW) * (xd - x0q) / spanX) : (ia * xd + baseX)
                if !clampEdges && (sx < -2.0 * kscaleX || sx > Double(srcW - 1) + 2.0 * kscaleX) { continue }
                let rgba = sample1DPtr(buf: sp, stride: 4, offset: rowOff, len: srcW, coord: sx, kscale: kscaleX, separateAlpha: sepAlpha)
                if rgba.3 > 0 {
                  let o = outRow + dx * 4
                  op[o] = UInt16(rgba.0); op[o + 1] = UInt16(rgba.1); op[o + 2] = UInt16(rgba.2); op[o + 3] = UInt16(rgba.3)
                }
              }
            }
          }
        }
      }
      if !is16 {
        return outPacked8.withUnsafeBufferPointer {
          Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: dstW, height: dstH, colorEncoding: surface.colorEncoding)
        }
      } else {
        return outPacked16.withUnsafeBufferPointer {
          Surface.fromPackedRGBA16WorkingParallel($0.baseAddress!, width: dstW, height: dstH, colorEncoding: surface.colorEncoding)
        }
      }
    }

    // General 2-Pass decomposition (Parallel Pass 1 H + Parallel Pass 2 V)
    if abs(id) >= abs(ib) {
      let a1 = detInv / id
      let c1 = ic / id
      let t1 = itx - (ic * ity) / id
      let kscale1 = abs(a1) > 1.35 ? abs(a1) : 1.0
      let kscale2 = abs(id) > 1.35 ? abs(id) : 1.0
      let spanH = quant256(Double(srcW) / a1)
      let useSpanH = abs(spanH) > 1e-6
      let spanV = quant256(Double(srcH) / id)
      let useSpanV = abs(spanV) > 1e-6

      var midBuf = [Double](repeating: 0, count: dstW * srcH * 4)
      srcBuf.withUnsafeBufferPointer { sBuf in
        midBuf.withUnsafeMutableBufferPointer { mBuf in
          nonisolated(unsafe) let sp = sBuf.baseAddress!
          nonisolated(unsafe) let mp = mBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: srcH) { sy in
            let srcRowOff = sy * srcW * 4
            let midRowOff = sy * dstW * 4
            let baseH = c1 * (Double(sy) + 0.5) + t1
            let x0q = quant256(-baseH / a1)
            for dx in 0..<dstW {
              let xd = Double(bx + dx)
              let sx = useSpanH ? (Double(srcW) * (xd - x0q) / spanH) : (a1 * xd + baseH)
              let rgba = sample1DPtr(buf: sp, stride: 4, offset: srcRowOff, len: srcW, coord: sx, kscale: kscale1, separateAlpha: sepAlpha)
              let mIdx = midRowOff + dx * 4
              if sepAlpha {
                mp[mIdx] = Double(rgba.0); mp[mIdx + 1] = Double(rgba.1)
                mp[mIdx + 2] = Double(rgba.2); mp[mIdx + 3] = Double(rgba.3)
              } else if rgba.3 > 0 {
                let af = Double(rgba.3) / maxValD
                mp[mIdx] = Double(rgba.0) * af; mp[mIdx + 1] = Double(rgba.1) * af
                mp[mIdx + 2] = Double(rgba.2) * af; mp[mIdx + 3] = Double(rgba.3)
              }
            }
          }
        }
      }

      // Pass 2 (V, parallel across column strips): produces dst(dx, dy) from column dx of midBuf
      let colStride = dstW * 4
      let stripWidth = 32
      let strips = (dstW + stripWidth - 1) / stripWidth
      midBuf.withUnsafeBufferPointer { mBuf in
        nonisolated(unsafe) let mp = mBuf.baseAddress!
        if !is16 {
          outPacked8.withUnsafeMutableBufferPointer { oBuf in
            nonisolated(unsafe) let op = oBuf.baseAddress!
            DispatchQueue.concurrentPerform(iterations: strips) { s in
              let x0 = s * stripWidth
              let x1 = min(dstW, x0 + stripWidth)
              for dx in x0..<x1 {
                let xd = Double(bx + dx)
                let baseV = ib * (xd + 0.5) + ity
                let y0q = quant256(-baseV / id)
                let colOff = dx * 4
                for dy in 0..<dstH {
                  let yd = Double(by + dy)
                  let sy = useSpanV ? (Double(srcH) * (yd - y0q) / spanV) : (id * yd + baseV)
                  if !clampEdges && (sy < -2.0 * kscale2 || sy > Double(srcH - 1) + 2.0 * kscale2) { continue }
                  let rgba = sample1DPtr(buf: mp, stride: colStride, offset: colOff, len: srcH, coord: sy, kscale: kscale2, separateAlpha: sepAlpha)
                  if rgba.3 > 0 {
                    let o = (dy * dstW + dx) * 4
                    op[o] = UInt8(rgba.0); op[o + 1] = UInt8(rgba.1); op[o + 2] = UInt8(rgba.2); op[o + 3] = UInt8(rgba.3)
                  }
                }
              }
            }
          }
        } else {
          outPacked16.withUnsafeMutableBufferPointer { oBuf in
            nonisolated(unsafe) let op = oBuf.baseAddress!
            DispatchQueue.concurrentPerform(iterations: strips) { s in
              let x0 = s * stripWidth
              let x1 = min(dstW, x0 + stripWidth)
              for dx in x0..<x1 {
                let xd = Double(bx + dx)
                let baseV = ib * (xd + 0.5) + ity
                let y0q = quant256(-baseV / id)
                let colOff = dx * 4
                for dy in 0..<dstH {
                  let yd = Double(by + dy)
                  let sy = useSpanV ? (Double(srcH) * (yd - y0q) / spanV) : (id * yd + baseV)
                  if !clampEdges && (sy < -2.0 * kscale2 || sy > Double(srcH - 1) + 2.0 * kscale2) { continue }
                  let rgba = sample1DPtr(buf: mp, stride: colStride, offset: colOff, len: srcH, coord: sy, kscale: kscale2, separateAlpha: sepAlpha)
                  if rgba.3 > 0 {
                    let o = (dy * dstW + dx) * 4
                    op[o] = UInt16(rgba.0); op[o + 1] = UInt16(rgba.1); op[o + 2] = UInt16(rgba.2); op[o + 3] = UInt16(rgba.3)
                  }
                }
              }
            }
          }
        }
      }
      if !is16 {
        return outPacked8.withUnsafeBufferPointer {
          Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: dstW, height: dstH, colorEncoding: surface.colorEncoding)
        }
      } else {
        return outPacked16.withUnsafeBufferPointer {
          Surface.fromPackedRGBA16WorkingParallel($0.baseAddress!, width: dstW, height: dstH, colorEncoding: surface.colorEncoding)
        }
      }
    } else {
      let t90 = Transform2D(a: 0, b: 1, c: -1, d: 0, tx: Double(srcH))
      let transposed = try RasterGeometry.render(
        surface, transform: t90, bounds: IntRect(x: 0, y: 0, width: srcH, height: srcW),
        method: .nearest, clampEdges: true)
      let adjusted = transform * (try t90.inverted())
      return try transformAffine(transposed, transform: adjusted, bounds: bounds, clampEdges: clampEdges)
    }
  }
}
