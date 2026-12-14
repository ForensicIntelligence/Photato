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

    // Extract integer working grid (RGBA in 0...255 or 0...32768)
    var srcBuf = [Int](repeating: 0, count: srcW * srcH * 4)
    var hasTransparency = false
    for y in 0..<srcH {
      let rowBase = y * srcW * 4
      for x in 0..<srcW {
        let p = surface.pixel(x: x, y: y)
        let idx = rowBase + x * 4
        if is16 {
          let r16 = clampInt(Int((Double(p.r) * 65535.0).rounded()), 0, 65535)
          let g16 = clampInt(Int((Double(p.g) * 65535.0).rounded()), 0, 65535)
          let b16 = clampInt(Int((Double(p.b) * 65535.0).rounded()), 0, 65535)
          let a16 = clampInt(Int((Double(p.a) * 65535.0).rounded()), 0, 65535)
          let a15 = toPS15(a16)
          if a15 < 32768 { hasTransparency = true }
          srcBuf[idx] = toPS15(r16)
          srcBuf[idx + 1] = toPS15(g16)
          srcBuf[idx + 2] = toPS15(b16)
          srcBuf[idx + 3] = a15
        } else {
          let r8 = clampInt(Int((Double(p.r) * 255.0).rounded()), 0, 255)
          let g8 = clampInt(Int((Double(p.g) * 255.0).rounded()), 0, 255)
          let b8 = clampInt(Int((Double(p.b) * 255.0).rounded()), 0, 255)
          let a8 = clampInt(Int((Double(p.a) * 255.0).rounded()), 0, 255)
          if a8 < 255 { hasTransparency = true }
          srcBuf[idx] = r8
          srcBuf[idx + 1] = g8
          srcBuf[idx + 2] = b8
          srcBuf[idx + 3] = a8
        }
      }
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

    // Pass 1: Horizontal (srcW x srcH -> dstW x srcH), clamp & round intermediate
    let hTaps = buildTaps(srcLen: srcW, dstLen: dstW)
    var midBuf = [Int](repeating: 0, count: dstW * srcH * 4)
    for y in 0..<srcH {
      let sRow = y * srcW * 4
      let mRow = y * dstW * 4
      for dx in 0..<dstW {
        let tap = hTaps[dx]
        let oIdx = mRow + dx * 4
        if !hasTransparency {
          var r = 0.0, g = 0.0, b = 0.0
          for (sx, w) in tap {
            let i = sRow + sx * 4
            r += Double(srcBuf[i]) * w
            g += Double(srcBuf[i + 1]) * w
            b += Double(srcBuf[i + 2]) * w
          }
          midBuf[oIdx] = clampInt(Int(floor(r + 0.5)), 0, maxVal)
          midBuf[oIdx + 1] = clampInt(Int(floor(g + 0.5)), 0, maxVal)
          midBuf[oIdx + 2] = clampInt(Int(floor(b + 0.5)), 0, maxVal)
          midBuf[oIdx + 3] = maxVal
        } else {
          var r = 0.0, g = 0.0, b = 0.0, a = 0.0
          for (sx, w) in tap {
            let i = sRow + sx * 4
            let sa = Double(srcBuf[i + 3])
            let af = sa / maxValD
            r += Double(srcBuf[i]) * af * w
            g += Double(srcBuf[i + 1]) * af * w
            b += Double(srcBuf[i + 2]) * af * w
            a += sa * w
          }
          let ai = clampInt(Int(floor(a + 0.5)), 0, maxVal)
          if ai == 0 || a <= 1e-6 {
            midBuf[oIdx] = 0; midBuf[oIdx + 1] = 0; midBuf[oIdx + 2] = 0; midBuf[oIdx + 3] = 0
          } else {
            let invA = maxValD / a
            midBuf[oIdx] = clampInt(Int(floor(r * invA + 0.5)), 0, maxVal)
            midBuf[oIdx + 1] = clampInt(Int(floor(g * invA + 0.5)), 0, maxVal)
            midBuf[oIdx + 2] = clampInt(Int(floor(b * invA + 0.5)), 0, maxVal)
            midBuf[oIdx + 3] = ai
          }
        }
      }
    }

    // Pass 2: Vertical (dstW x srcH -> dstW x dstH)
    let vTaps = buildTaps(srcLen: srcH, dstLen: dstH)
    var output = try Surface(
      width: dstW, height: dstH, depth: surface.depth, fill: .clear,
      colorEncoding: surface.colorEncoding)
    for dy in 0..<dstH {
      let tap = vTaps[dy]
      for dx in 0..<dstW {
        var rOut = 0, gOut = 0, bOut = 0, aOut = maxVal
        if !hasTransparency {
          var r = 0.0, g = 0.0, b = 0.0
          for (sy, w) in tap {
            let i = (sy * dstW + dx) * 4
            r += Double(midBuf[i]) * w
            g += Double(midBuf[i + 1]) * w
            b += Double(midBuf[i + 2]) * w
          }
          rOut = clampInt(Int(floor(r + 0.5)), 0, maxVal)
          gOut = clampInt(Int(floor(g + 0.5)), 0, maxVal)
          bOut = clampInt(Int(floor(b + 0.5)), 0, maxVal)
        } else {
          var r = 0.0, g = 0.0, b = 0.0, a = 0.0
          for (sy, w) in tap {
            let i = (sy * dstW + dx) * 4
            let sa = Double(midBuf[i + 3])
            let af = sa / maxValD
            r += Double(midBuf[i]) * af * w
            g += Double(midBuf[i + 1]) * af * w
            b += Double(midBuf[i + 2]) * af * w
            a += sa * w
          }
          aOut = clampInt(Int(floor(a + 0.5)), 0, maxVal)
          if aOut == 0 || a <= 1e-6 {
            rOut = 0; gOut = 0; bOut = 0; aOut = 0
          } else {
            let invA = maxValD / a
            rOut = clampInt(Int(floor(r * invA + 0.5)), 0, maxVal)
            gOut = clampInt(Int(floor(g * invA + 0.5)), 0, maxVal)
            bOut = clampInt(Int(floor(b * invA + 0.5)), 0, maxVal)
          }
        }
        let px: Pixel
        if is16 {
          px = Pixel(
            Float(fromPS15(rOut)) / 65535.0,
            Float(fromPS15(gOut)) / 65535.0,
            Float(fromPS15(bOut)) / 65535.0,
            Float(fromPS15(aOut)) / 65535.0)
        } else {
          px = Pixel(
            Float(rOut) / 255.0,
            Float(gOut) / 255.0,
            Float(bOut) / 255.0,
            Float(aOut) / 255.0)
        }
        if !px.hasSameBits(as: .clear) {
          output.setPixel(x: dx, y: dy, px)
        }
      }
    }
    return output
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
    var srcBuf = [Double](repeating: 0, count: srcW * srcH * 4)
    var hasInternalTransparency = false
    for y in 0..<srcH {
      let rowBase = y * srcW * 4
      for x in 0..<srcW {
        let p = surface.pixel(x: x, y: y)
        let i = rowBase + x * 4
        if is16 {
          let r = Double(toPS15(clampInt(Int((Double(p.r) * 65535.0).rounded()), 0, 65535)))
          let g = Double(toPS15(clampInt(Int((Double(p.g) * 65535.0).rounded()), 0, 65535)))
          let b = Double(toPS15(clampInt(Int((Double(p.b) * 65535.0).rounded()), 0, 65535)))
          let a = Double(toPS15(clampInt(Int((Double(p.a) * 65535.0).rounded()), 0, 65535)))
          if a < 32768.0 { hasInternalTransparency = true }
          srcBuf[i] = r; srcBuf[i + 1] = g; srcBuf[i + 2] = b; srcBuf[i + 3] = a
        } else {
          let r = Double(clampInt(Int((Double(p.r) * 255.0).rounded()), 0, 255))
          let g = Double(clampInt(Int((Double(p.g) * 255.0).rounded()), 0, 255))
          let b = Double(clampInt(Int((Double(p.b) * 255.0).rounded()), 0, 255))
          let a = Double(clampInt(Int((Double(p.a) * 255.0).rounded()), 0, 255))
          if a < 255.0 { hasInternalTransparency = true }
          srcBuf[i] = r; srcBuf[i + 1] = g; srcBuf[i + 2] = b; srcBuf[i + 3] = a
        }
      }
    }
    if hasInternalTransparency {
      for idx in stride(from: 0, to: srcBuf.count, by: 4) {
        let af = srcBuf[idx + 3] / maxValD
        srcBuf[idx] *= af
        srcBuf[idx + 1] *= af
        srcBuf[idx + 2] *= af
      }
    }

    // Precompute Photoshop 27.2.0's exact 14-bit (16,384) signed fixed-point 128-phase
    // truncated-toward-zero Keys a = -0.75 4-tap LUT (normalizing residual onto dominant center tap).
    var lutInt = [Int](repeating: 0, count: 128 * 4)
    var lut = [Double](repeating: 0, count: 128 * 4)
    for ph in 0..<128 {
      let f = Double(ph) / 128.0
      var w0 = Int(keysCubic(f + 1.0, a: -0.75) * 16384.0)
      var w1 = Int(keysCubic(f, a: -0.75) * 16384.0)
      var w2 = Int(keysCubic(1.0 - f, a: -0.75) * 16384.0)
      var w3 = Int(keysCubic(2.0 - f, a: -0.75) * 16384.0)
      let rem = 16384 - (w0 + w1 + w2 + w3)
      if ph < 64 { w1 += rem } else { w2 += rem }
      let base = ph * 4
      lutInt[base + 0] = w0; lutInt[base + 1] = w1; lutInt[base + 2] = w2; lutInt[base + 3] = w3
      lut[base + 0] = Double(w0) / 16384.0
      lut[base + 1] = Double(w1) / 16384.0
      lut[base + 2] = Double(w2) / 16384.0
      lut[base + 3] = Double(w3) / 16384.0
    }

    // 1D sampling helper with 128-phase 14-bit fixed-point Keys cubic (or widened support when kscale > 1.0).
    // When `separateAlpha` is true (opaque source), RGB clamps at [0, len-1] while alpha zero-pads outside.
    @inline(__always)
    func sample1D(
      buf: [Double], stride: Int, offset: Int, len: Int, coord: Double, kscale: Double,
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
          let w = lutInt[baseW + k]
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
          let w = lut[baseW + k]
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

    @inline(__always)
    func quant256(_ v: Double) -> Double {
      (v * 256.0).rounded() / 256.0
    }

    // Factor inverse mapping (x_dst_doc, y_dst_doc) -> (x_src, y_src) into 2 separable 1D passes.
    // Inverse matrix:
    //   sx = ia * xd + ic * yd + itx
    //   sy = ib * xd + id * yd + ity
    let ia = inverse.a, ib = inverse.b, ic = inverse.c, id = inverse.d
    let itx = inverse.tx, ity = inverse.ty
    let detInv = ia * id - ib * ic
    let sepAlpha = !hasInternalTransparency

    var output = try Surface(
      width: dstW, height: dstH, depth: surface.depth, fill: .clear,
      colorEncoding: surface.colorEncoding)

    @inline(__always)
    func writePixel(dx: Int, dy: Int, _ rgba: (Int, Int, Int, Int)) {
      if rgba.3 == 0 { return }
      let px: Pixel
      if is16 {
        px = Pixel(
          Float(fromPS15(rgba.0)) / 65535.0,
          Float(fromPS15(rgba.1)) / 65535.0,
          Float(fromPS15(rgba.2)) / 65535.0,
          Float(fromPS15(rgba.3)) / 65535.0)
      } else {
        px = Pixel(
          Float(rgba.0) / 255.0,
          Float(rgba.1) / 255.0,
          Float(rgba.2) / 255.0,
          Float(rgba.3) / 255.0)
      }
      if !px.hasSameBits(as: .clear) {
        output.setPixel(x: dx, y: dy, px)
      }
    }

    // Special case: Pure 1D horizontal skew / scale+H-skew (ib == 0, id == 1, integer ity)
    if abs(ib) < 1e-12 && abs(id - 1.0) < 1e-12 && abs(ity - ity.rounded()) < 1e-9 {
      let yShift = Int(ity.rounded())
      let kscaleX = max(1.0, abs(ia))
      let spanX = quant256(Double(srcW) / ia)
      let useSpanQ = abs(spanX) > 1e-6
      for dy in 0..<dstH {
        let yd = Double(bounds.y + dy)
        let syInt = (bounds.y + dy) + yShift
        if syInt < 0 || syInt >= srcH { continue }
        let rowOff = syInt * srcW * 4
        // PS 27.2.0 quantizes each 1D resample span start and length to 24.8 (1/256 px).
        let baseX = ic * (yd + 0.5) + itx + 0.5 * (ia - 1.0)
        let x0q = quant256(-baseX / ia)
        for dx in 0..<dstW {
          let xd = Double(bounds.x + dx)
          let sx = useSpanQ ? (Double(srcW) * (xd - x0q) / spanX) : (ia * xd + baseX)
          if !clampEdges && (sx < -2.0 * kscaleX || sx > Double(srcW - 1) + 2.0 * kscaleX) { continue }
          let rgba = sample1D(
            buf: srcBuf, stride: 4, offset: rowOff, len: srcW, coord: sx, kscale: kscaleX,
            separateAlpha: sepAlpha)
          writePixel(dx: dx, dy: dy, rgba)
        }
      }
      return output
    }

    // General 2-Pass decomposition:
    // Choose H-then-V when |id| >= |ib|, else V-then-H to avoid singular division.
    if abs(id) >= abs(ib) {
      let a1 = detInv / id
      let c1 = ic / id
      let t1 = itx - (ic * ity) / id
      // Notice: for rotation, |a1| = 1/cos(30°) = 1.1547 — PS uses unscaled 4-tap Keys when |a1| <= 1.35.
      let kscale1 = abs(a1) > 1.35 ? abs(a1) : 1.0
      let kscale2 = abs(id) > 1.35 ? abs(id) : 1.0
      let spanH = quant256(Double(srcW) / a1)
      let useSpanH = abs(spanH) > 1e-6
      let spanV = quant256(Double(srcH) / id)
      let useSpanV = abs(spanV) > 1e-6

      var midBuf = [Double](repeating: 0, count: dstW * srcH * 4)
      for sy in 0..<srcH {
        let srcRowOff = sy * srcW * 4
        let midRowOff = sy * dstW * 4
        let baseH = c1 * (Double(sy) + 0.5) + t1
        let x0q = quant256(-baseH / a1)
        for dx in 0..<dstW {
          let xd = Double(bounds.x + dx)
          let sx = useSpanH ? (Double(srcW) * (xd - x0q) / spanH) : (a1 * xd + baseH)
          let rgba = sample1D(
            buf: srcBuf, stride: 4, offset: srcRowOff, len: srcW, coord: sx, kscale: kscale1,
            separateAlpha: sepAlpha)
          let mIdx = midRowOff + dx * 4
          if sepAlpha {
            midBuf[mIdx] = Double(rgba.0)
            midBuf[mIdx + 1] = Double(rgba.1)
            midBuf[mIdx + 2] = Double(rgba.2)
            midBuf[mIdx + 3] = Double(rgba.3)
          } else if rgba.3 > 0 {
            let af = Double(rgba.3) / maxValD
            midBuf[mIdx] = Double(rgba.0) * af
            midBuf[mIdx + 1] = Double(rgba.1) * af
            midBuf[mIdx + 2] = Double(rgba.2) * af
            midBuf[mIdx + 3] = Double(rgba.3)
          }
        }
      }

      // Pass 2 (V): produces dst(dx, dy) from column dx of midBuf
      let colStride = dstW * 4
      for dx in 0..<dstW {
        let xd = Double(bounds.x + dx)
        let baseV = ib * (xd + 0.5) + ity
        let y0q = quant256(-baseV / id)
        let colOff = dx * 4
        for dy in 0..<dstH {
          let yd = Double(bounds.y + dy)
          let sy = useSpanV ? (Double(srcH) * (yd - y0q) / spanV) : (id * yd + baseV)
          if !clampEdges && (sy < -2.0 * kscale2 || sy > Double(srcH - 1) + 2.0 * kscale2) { continue }
          let rgba = sample1D(
            buf: midBuf, stride: colStride, offset: colOff, len: srcH, coord: sy, kscale: kscale2,
            separateAlpha: sepAlpha)
          writePixel(dx: dx, dy: dy, rgba)
        }
      }
    } else {
      // V-then-H when |ib| > |id| (e.g. rotations near ±90°)
      // Pass 1 (V): produces mid(sx, dy) of size (srcW x dstH)
      // Substitute xd = (sx - itx - ic * (yd + 0.5)) / ia -> wait: use ib (which is guaranteed nonzero since |ib| > |id| >= 0):
      //   From sy = ib * xd + id * yd + ity -> xd = (sy - ity - id * yd) / ib
      //   Actually for V-then-H, intermediate is (sx, yd):
      //   Pass 2 (H) maps (xd, yd) -> sx = ia * xd + ic * (yd + 0.5) + itx
      //   Substitute xd = (sx - itx - ic * yd) / ia into sy? Only if |ia| >= |ic|!
      //   Better: for |ib| > |id|, |ic| is large (since det != 0), so:
      //   If |ia| >= |ic|: Pass 1 (V) mid(sx, dy): sy = (ib/ia)*(sx + 0.5) + (detInv/ia)*yd + (ity - ib*itx/ia), Pass 2 (H): sx = ia*xd + ic*(yd + 0.5) + itx.
      //   Else (near 90° rotation, |ib| > |id| AND |ic| > |ia|): swap axes (90° transpose first, then H-then-V)!
      let t90 = Transform2D(a: 0, b: 1, c: -1, d: 0, tx: Double(srcH))
      let transposed = try RasterGeometry.render(
        surface, transform: t90, bounds: IntRect(x: 0, y: 0, width: srcH, height: srcW),
        method: .nearest, clampEdges: true)
      let adjusted = transform * (try t90.inverted())
      return try transformAffine(transposed, transform: adjusted, bounds: bounds, clampEdges: clampEdges)
    }

    return output
  }
}
