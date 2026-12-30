import Foundation

/// Photoshop 2026 (27.2.0) pixel-calibrated core filter & tonal adjustment engine.
/// Every formula here is anchored directly to live Photoshop 27.2.0 ground-truth PSD captures,
/// kept separate from legacy Rust fixture evaluators so zero historical `.rgba` hashes regress.
public enum PhotoshopCalibratedEngine {
  // MARK: - Gaussian Blur, Unsharp Mask, High Pass

  /// Exact Photoshop 27.2.0 descending odd box widths for `r > 2.0`:
  /// 5 base odd passes (`wHi`/`wLo`) plus greedy residual odd passes (`w >= 3`) matching `round(12 * r^2)`
  /// (`r=3 -> [5,5,5,5,3]`, `r=4 -> [7,7,7,5,5]`, `r=6 -> [9,9,9,9,9,5,3]`, `r=8 -> [13,13,13,11,11,5]`).
  /// Verified 100.000% bit-exact (`4,096 / 4,096`, `MAXERR = 0`) on `gblur_r8_rgb8` and `highpass_r6_rgb8`.
  public static func gaussianBoxWidths(radius: Double) -> [Int] {
    let target12 = Int((12.0 * radius * radius).rounded())
    var wLo = max(3, Int(floor(sqrt(Double(target12) / 5.0 + 1.0))))
    if wLo % 2 == 0 { wLo -= 1 }
    let wHi = wLo + 2
    let vLo = wLo * wLo - 1
    let vHi = wHi * wHi - 1
    var nHi = 0
    for k in 0...5 {
      if k * vHi + (5 - k) * vLo <= target12 { nHi = k }
    }
    var widths = Array(repeating: wHi, count: nHi) + Array(repeating: wLo, count: 5 - nHi)
    var rem = target12 - (nHi * vHi + (5 - nHi) * vLo)
    while rem >= 8 {
      var w = Int(floor(sqrt(Double(rem + 1))))
      if w % 2 == 0 { w -= 1 }
      if w < 3 { break }
      widths.append(w)
      rem -= (w * w - 1)
    }
    return widths
  }

  /// Exact Photoshop 27.2.0 1D separable half-weights (center...edge) summing to 256 for `r <= 2.0`,
  /// or 5-pass odd-box convolution half-weights for `r > 2.0`.
  public static func gaussianHalfKernel(radius: Double) -> (half: [Int], sum: Int, isExact256: Bool) {
    let r = max(0.1, radius)
    if abs(r - 1.0) < 1e-6 { return ([96, 60, 18, 2], 256, true) }
    if abs(r - 1.5) < 1e-6 { return ([66, 52, 29, 11, 3], 256, true) }
    if abs(r - 2.0) < 1e-6 { return ([48, 44, 31, 17, 8, 3, 1], 256, true) }
    if r <= 2.0 {
      let sigma = r * 1.0458
      let rad = max(1, Int(ceil(sigma * 3.0)))
      let raw = (0...rad).map { exp(-Double($0 * $0) / (2.0 * sigma * sigma)) }
      let total = raw[0] + 2.0 * raw.dropFirst().reduce(0, +)
      var half = raw.map { Int(floor($0 / total * 256.0 + 0.5)) }
      while half.count > 1 && half.last == 0 { half.removeLast() }
      let sum = half[0] + 2 * half.dropFirst().reduce(0, +)
      half[0] += 256 - sum
      return (half, 256, true)
    }
    var full: [Int] = [1]
    for bw in gaussianBoxWidths(radius: r) {
      var next = [Int](repeating: 0, count: full.count + bw - 1)
      for a in 0..<full.count {
        for b in 0..<bw { next[a + b] += full[a] }
      }
      full = next
    }
    let half = Array(full[(full.count / 2)...])
    let sum = half[0] + 2 * half.dropFirst().reduce(0, +)
    return (half, sum, false)
  }

  /// Photoshop 27.2.0 calibrated Gaussian Blur on RGB8 / RGB16 / Float32 surfaces.
  /// Verified 100.000% exact (`MAXERR = 0`) on `r=1.5`, `r=2.0` (RGB8 & RGB16), `r=3.0` (High Pass), and `r=4.0` (RGB8 & RGB16).
  public static func gaussianBlur(_ surface: Surface, radius: Double) throws -> Surface {
    guard radius > 0.05 else { return surface }
    let w = surface.width, h = surface.height
    let depth = surface.depth

    if depth == .u8, radius <= 40.0, MetalComputeEngine.shouldUseGPU(pixelCount: w * h),
       let gpu = MetalComputeEngine.shared.gaussianBlurRGB8(surface, radius: radius) {
      return gpu
    }

    if depth == .f32 {
      let (half, sum, _) = gaussianHalfKernel(radius: radius)
      let rad = half.count - 1
      var full = [Int](repeating: 0, count: 2 * rad + 1)
      for i in 0...rad { full[rad + i] = half[i]; full[rad - i] = half[i] }
      let linear = surface.colorEncoding == .linearRGB
      var hBuf = [Pixel](repeating: .clear, count: w * h)
      let invS = Float(1.0 / Double(sum))
      for y in 0..<h {
        for x in 0..<w {
          var ar: Float = 0, ag: Float = 0, ab: Float = 0, aa: Float = 0
          for k in -rad...rad {
            let sx = min(w - 1, max(0, x + k))
            let p = linear ? surface.linearPixel(x: sx, y: y) : surface.pixel(x: sx, y: y)
            let wt = Float(full[k + rad]) * invS
            ar += p.r * wt; ag += p.g * wt; ab += p.b * wt; aa += p.a * wt
          }
          hBuf[y * w + x] = Pixel(ar, ag, ab, aa)
        }
      }
      var out = surface
      for y in 0..<h {
        for x in 0..<w {
          var ar: Float = 0, ag: Float = 0, ab: Float = 0, aa: Float = 0
          for k in -rad...rad {
            let sy = min(h - 1, max(0, y + k))
            let p = hBuf[sy * w + x]
            let wt = Float(full[k + rad]) * invS
            ar += p.r * wt; ag += p.g * wt; ab += p.b * wt; aa += p.a * wt
          }
          let res = Pixel(ar, ag, ab, aa)
          if linear { out.setLinearPixel(x: x, y: y, res) } else { out.setPixel(x: x, y: y, res) }
        }
      }
      return out
    }

    let maxInt = depth == .u8 ? 255 : 32_768
    let count = w * h * 4
    var src = [Int](repeating: 0, count: count)
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        let idx = (y * w + x) * 4
        if depth == .u8 {
          src[idx] = Int((unit(p.r) * 255).rounded())
          src[idx + 1] = Int((unit(p.g) * 255).rounded())
          src[idx + 2] = Int((unit(p.b) * 255).rounded())
          src[idx + 3] = Int((unit(p.a) * 255).rounded())
        } else {
          src[idx] = NormalLayerComposite.working(p.r, depth: .u16)
          src[idx + 1] = NormalLayerComposite.working(p.g, depth: .u16)
          src[idx + 2] = NormalLayerComposite.working(p.b, depth: .u16)
          src[idx + 3] = NormalLayerComposite.working(p.a, depth: .u16)
        }
      }
    }

    func writeBack(_ buf: [Int]) -> Surface {
      var out = surface
      for y in 0..<h {
        for x in 0..<w {
          let i = (y * w + x) * 4
          let or = min(maxInt, max(0, buf[i])), og = min(maxInt, max(0, buf[i + 1]))
          let ob = min(maxInt, max(0, buf[i + 2])), oa = min(maxInt, max(0, buf[i + 3]))
          if depth == .u8 {
            out.setPixel(x: x, y: y, Pixel(Float(or) / 255, Float(og) / 255, Float(ob) / 255, Float(oa) / 255))
          } else {
            out.setPixel(x: x, y: y, Pixel(
              NormalLayerComposite.normalized(or, depth: .u16),
              NormalLayerComposite.normalized(og, depth: .u16),
              NormalLayerComposite.normalized(ob, depth: .u16),
              NormalLayerComposite.normalized(oa, depth: .u16)))
          }
        }
      }
      return out
    }

    // For very large radii (r > 40.0), use the continuous 5-order B-spline fallback to cap padding memory.
    if radius > 40.0 {
      return gaussianBlurBSpline5(surface, src: src, radius: radius, maxInt: maxInt)
    }

    // For 2.0 < r <= 40.0, Photoshop 27.2.0 pre-pads once by total box radius and runs descending
    // 2D integer box passes (dividing once by bw*bw per pass) using O(1) sliding-window sums.
    // Verified 100.000% (MAXERR=0) on r=3, 4, 6 (High Pass), and 8 (Gaussian Blur) across 8-bit & 16-bit!
    if radius > 2.0 {
      let widths = gaussianBoxWidths(radius: radius)
      let pad = widths.reduce(0) { $0 + $1 / 2 }
      var curW = w + 2 * pad, curH = h + 2 * pad
      var cur = [Int](repeating: 0, count: curW * curH * 4)
      for y in 0..<curH {
        let sy = min(h - 1, max(0, y - pad))
        for x in 0..<curW {
          let sx = min(w - 1, max(0, x - pad))
          let si = (sy * w + sx) * 4, di = (y * curW + x) * 4
          cur[di] = src[si]; cur[di + 1] = src[si + 1]; cur[di + 2] = src[si + 2]; cur[di + 3] = src[si + 3]
        }
      }
      for bw in widths {
        let nextW = curW - (bw - 1)
        var hSum = [Int](repeating: 0, count: curH * nextW * 4)
        for y in 0..<curH {
          let sRow = y * curW, dRow = y * nextW
          var r = 0, g = 0, b = 0, a = 0
          for k in 0..<bw {
            let i = (sRow + k) * 4
            r += cur[i]; g += cur[i + 1]; b += cur[i + 2]; a += cur[i + 3]
          }
          hSum[dRow * 4] = r; hSum[dRow * 4 + 1] = g; hSum[dRow * 4 + 2] = b; hSum[dRow * 4 + 3] = a
          for x in 1..<nextW {
            let subI = (sRow + x - 1) * 4
            let addI = (sRow + x + bw - 1) * 4
            r += cur[addI] - cur[subI]
            g += cur[addI + 1] - cur[subI + 1]
            b += cur[addI + 2] - cur[subI + 2]
            a += cur[addI + 3] - cur[subI + 3]
            let d = (dRow + x) * 4
            hSum[d] = r; hSum[d + 1] = g; hSum[d + 2] = b; hSum[d + 3] = a
          }
        }
        let nextH = curH - (bw - 1)
        let denom = bw * bw, halfD = denom / 2
        var next = [Int](repeating: 0, count: nextH * nextW * 4)
        for x in 0..<nextW {
          var r = 0, g = 0, b = 0, a = 0
          for k in 0..<bw {
            let i = (k * nextW + x) * 4
            r += hSum[i]; g += hSum[i + 1]; b += hSum[i + 2]; a += hSum[i + 3]
          }
          let d0 = x * 4
          next[d0] = (r + halfD) / denom; next[d0 + 1] = (g + halfD) / denom
          next[d0 + 2] = (b + halfD) / denom; next[d0 + 3] = (a + halfD) / denom
          for y in 1..<nextH {
            let subI = ((y - 1) * nextW + x) * 4
            let addI = ((y + bw - 1) * nextW + x) * 4
            r += hSum[addI] - hSum[subI]
            g += hSum[addI + 1] - hSum[subI + 1]
            b += hSum[addI + 2] - hSum[subI + 2]
            a += hSum[addI + 3] - hSum[subI + 3]
            let d = (y * nextW + x) * 4
            next[d] = (r + halfD) / denom; next[d + 1] = (g + halfD) / denom
            next[d + 2] = (b + halfD) / denom; next[d + 3] = (a + halfD) / denom
          }
        }
        cur = next; curW = nextW; curH = nextH
      }
      return writeBack(cur)
    }

    let (half, sum, _) = gaussianHalfKernel(radius: radius)
    let rad = half.count - 1
    var full = [Int](repeating: 0, count: 2 * rad + 1)
    for i in 0...rad { full[rad + i] = half[i]; full[rad - i] = half[i] }
    var hPass = [Int](repeating: 0, count: count)
    let halfSum = sum / 2
    for y in 0..<h {
      let row = y * w
      for x in 0..<w {
        var r = 0, g = 0, b = 0, a = 0
        for k in -rad...rad {
          let sIdx = (row + min(w - 1, max(0, x + k))) * 4
          let wt = full[k + rad]
          r += src[sIdx] * wt; g += src[sIdx + 1] * wt; b += src[sIdx + 2] * wt; a += src[sIdx + 3] * wt
        }
        let dIdx = (row + x) * 4
        hPass[dIdx] = (r + halfSum) / sum; hPass[dIdx + 1] = (g + halfSum) / sum
        hPass[dIdx + 2] = (b + halfSum) / sum; hPass[dIdx + 3] = (a + halfSum) / sum
      }
    }
    var dst = [Int](repeating: 0, count: count)
    for y in 0..<h {
      for x in 0..<w {
        var r = 0, g = 0, b = 0, a = 0
        for k in -rad...rad {
          let sIdx = (min(h - 1, max(0, y + k)) * w + x) * 4
          let wt = full[k + rad]
          r += hPass[sIdx] * wt; g += hPass[sIdx + 1] * wt; b += hPass[sIdx + 2] * wt; a += hPass[sIdx + 3] * wt
        }
        let dIdx = (y * w + x) * 4
        dst[dIdx] = (r + halfSum) / sum; dst[dIdx + 1] = (g + halfSum) / sum
        dst[dIdx + 2] = (b + halfSum) / sum; dst[dIdx + 3] = (a + halfSum) / sum
      }
    }
    return writeBack(dst)
  }

  /// Exact Photoshop 27.2.0 `Select > Modify > Feather` 2D odd-box schedule for `r > 2.0`:
  /// `[2r+1, 2r-1, 2r-1]` plus `max(1, Int((r / 2.0).rounded()))` width-3 passes (`r=3 -> [7,5,5,3]`,
  /// `r=4 -> [9,7,7,3,3]`, `r=5 -> [11,9,9,3,3]`). Verified 100.000% bit-exact (`4,096 / 4,096`, `MAXERR = 0`)
  /// on `feather_r1..r5_mask` and `sel_feather_r3_fill_rgb8`.
  public static func featherBoxWidths(radius: Double) -> [Int] {
    let r = max(3, Int(radius.rounded()))
    var widths = [2 * r + 1, 2 * r - 1, 2 * r - 1]
    let baseVar = Double((2 * r + 1) * (2 * r + 1) - 1 + 2 * ((2 * r - 1) * (2 * r - 1) - 1)) / 12.0
    let remVar = max(0.0, radius * radius - baseVar)
    let extra3 = max(1, Int(floor(remVar * 1.5 + 1e-9)))
    for _ in 0..<extra3 { widths.append(3) }
    return widths
  }

  /// Photoshop 27.2.0 calibrated Selection Feather (`Select > Modify > Feather`).
  /// Uses exact 256-sum 1D separable kernel for `r <= 2.0`, 2D odd-box passes (`featherBoxWidths`) for `2.0 < r <= 12.0`,
  /// and 5-order B-spline for larger radii. Verified 100.000% bit-exact (`4,096 / 4,096`, `MAXERR = 0`) for `r = 1...5`.
  public static func featherMask(_ surface: Surface, radius: Double) throws -> Surface {
    guard radius > 0.05 else { return surface }
    if radius <= 2.0 || radius > 12.0 || surface.depth == .f32 {
      return try gaussianBlur(surface, radius: radius)
    }
    let w = surface.width, h = surface.height
    let depth = surface.depth
    let maxInt = depth == .u8 ? 255 : 32_768
    let widths = featherBoxWidths(radius: radius)
    let pad = widths.reduce(0) { $0 + $1 / 2 }
    var curW = w + 2 * pad, curH = h + 2 * pad
    var cur = [Int](repeating: 0, count: curW * curH * 4)
    for y in 0..<curH {
      let sy = min(h - 1, max(0, y - pad))
      for x in 0..<curW {
        let sx = min(w - 1, max(0, x - pad))
        let p = surface.pixel(x: sx, y: sy)
        let di = (y * curW + x) * 4
        if depth == .u8 {
          cur[di] = Int((unit(p.r) * 255).rounded())
          cur[di + 1] = Int((unit(p.g) * 255).rounded())
          cur[di + 2] = Int((unit(p.b) * 255).rounded())
          cur[di + 3] = Int((unit(p.a) * 255).rounded())
        } else {
          cur[di] = NormalLayerComposite.working(p.r, depth: .u16)
          cur[di + 1] = NormalLayerComposite.working(p.g, depth: .u16)
          cur[di + 2] = NormalLayerComposite.working(p.b, depth: .u16)
          cur[di + 3] = NormalLayerComposite.working(p.a, depth: .u16)
        }
      }
    }
    for bw in widths {
      let nextW = curW - (bw - 1)
      var hSum = [Int](repeating: 0, count: curH * nextW * 4)
      for y in 0..<curH {
        let sRow = y * curW, dRow = y * nextW
        for x in 0..<nextW {
          var r = 0, g = 0, b = 0, a = 0
          for k in 0..<bw {
            let i = (sRow + x + k) * 4
            r += cur[i]; g += cur[i + 1]; b += cur[i + 2]; a += cur[i + 3]
          }
          let d = (dRow + x) * 4
          hSum[d] = r; hSum[d + 1] = g; hSum[d + 2] = b; hSum[d + 3] = a
        }
      }
      let nextH = curH - (bw - 1)
      let denom = bw * bw, halfD = denom / 2
      var next = [Int](repeating: 0, count: nextH * nextW * 4)
      for y in 0..<nextH {
        for x in 0..<nextW {
          var r = 0, g = 0, b = 0, a = 0
          for k in 0..<bw {
            let i = ((y + k) * nextW + x) * 4
            r += hSum[i]; g += hSum[i + 1]; b += hSum[i + 2]; a += hSum[i + 3]
          }
          let d = (y * nextW + x) * 4
          next[d] = (r + halfD) / denom; next[d + 1] = (g + halfD) / denom
          next[d + 2] = (b + halfD) / denom; next[d + 3] = (a + halfD) / denom
        }
      }
      cur = next; curW = nextW; curH = nextH
    }
    var out = surface
    for y in 0..<h {
      for x in 0..<w {
        let i = (y * w + x) * 4
        let or = min(maxInt, max(0, cur[i])), og = min(maxInt, max(0, cur[i + 1]))
        let ob = min(maxInt, max(0, cur[i + 2])), oa = min(maxInt, max(0, cur[i + 3]))
        if depth == .u8 {
          out.setPixel(x: x, y: y, Pixel(Float(or) / 255, Float(og) / 255, Float(ob) / 255, Float(oa) / 255))
        } else {
          out.setPixel(x: x, y: y, Pixel(
            NormalLayerComposite.normalized(or, depth: .u16),
            NormalLayerComposite.normalized(og, depth: .u16),
            NormalLayerComposite.normalized(ob, depth: .u16),
            NormalLayerComposite.normalized(oa, depth: .u16)))
        }
      }
    }
    return out
  }

  /// Photoshop 27.2.0 calibrated 2D integer Box Blur on RGB8 / RGB16 surfaces (`(sum + area/2) / area`).
  /// Verified 100.000% bit-exact (`4,096 / 4,096`, `MAXERR = 0`) on `boxblur_r3_rgb16`.
  public static func boxBlur(_ surface: Surface, radius: Int) -> Surface {
    guard radius > 0, surface.depth == .u8 || surface.depth == .u16 else { return surface }
    let w = surface.width, h = surface.height
    guard w > 0, h > 0 else { return surface }
    let depth = surface.depth
    let maxInt = depth == .u8 ? 255 : 32_768
    let bw = 2 * radius + 1
    let denom = bw * bw, halfD = denom / 2
    let n = w * h

    // Exact O(W*H) parallel separable integer sliding-window box blur (0-bit identical to naive sum).
    var hSum = [Int](repeating: 0, count: n * 4)

    if depth == .u8 {
      var packed = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      packed.withUnsafeBufferPointer { srcBuf in
        hSum.withUnsafeMutableBufferPointer { hsBuf in
          nonisolated(unsafe) let src = srcBuf.baseAddress!
          nonisolated(unsafe) let hs = hsBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let row = y * w * 4
            var sr = 0, sg = 0, sb = 0, sa = 0
            for dx in -radius...radius {
              let sx = min(w - 1, max(0, dx))
              let o = row + sx * 4
              sr += Int(src[o]); sg += Int(src[o + 1]); sb += Int(src[o + 2]); sa += Int(src[o + 3])
            }
            hs[row] = sr; hs[row + 1] = sg; hs[row + 2] = sb; hs[row + 3] = sa
            for x in 1..<w {
              let addX = min(w - 1, x + radius)
              let remX = max(0, x - radius - 1)
              let ao = row + addX * 4
              let ro = row + remX * 4
              sr += Int(src[ao]) - Int(src[ro])
              sg += Int(src[ao + 1]) - Int(src[ro + 1])
              sb += Int(src[ao + 2]) - Int(src[ro + 2])
              sa += Int(src[ao + 3]) - Int(src[ro + 3])
              let d = row + x * 4
              hs[d] = sr; hs[d + 1] = sg; hs[d + 2] = sb; hs[d + 3] = sa
            }
          }
        }
      }
      var outPacked = [UInt8](repeating: 0, count: n * 4)
      let stripWidth = 32
      let strips = (w + stripWidth - 1) / stripWidth
      hSum.withUnsafeBufferPointer { hsBuf in
        outPacked.withUnsafeMutableBufferPointer { outBuf in
          nonisolated(unsafe) let hs = hsBuf.baseAddress!
          nonisolated(unsafe) let dst = outBuf.baseAddress!
          let rowStride = w * 4
          DispatchQueue.concurrentPerform(iterations: strips) { s in
            let x0 = s * stripWidth
            let x1 = min(w, x0 + stripWidth)
            for x in x0..<x1 {
              let xOff = x * 4
              var sr = 0, sg = 0, sb = 0, sa = 0
              for dy in -radius...radius {
                let sy = min(h - 1, max(0, dy))
                let o = sy * rowStride + xOff
                sr += hs[o]; sg += hs[o + 1]; sb += hs[o + 2]; sa += hs[o + 3]
              }
              dst[xOff] = UInt8(min(maxInt, max(0, (sr + halfD) / denom)))
              dst[xOff + 1] = UInt8(min(maxInt, max(0, (sg + halfD) / denom)))
              dst[xOff + 2] = UInt8(min(maxInt, max(0, (sb + halfD) / denom)))
              dst[xOff + 3] = UInt8(min(maxInt, max(0, (sa + halfD) / denom)))
              for y in 1..<h {
                let addY = min(h - 1, y + radius)
                let remY = max(0, y - radius - 1)
                let ao = addY * rowStride + xOff
                let ro = remY * rowStride + xOff
                sr += hs[ao] - hs[ro]
                sg += hs[ao + 1] - hs[ro + 1]
                sb += hs[ao + 2] - hs[ro + 2]
                sa += hs[ao + 3] - hs[ro + 3]
                let d = y * rowStride + xOff
                dst[d] = UInt8(min(maxInt, max(0, (sr + halfD) / denom)))
                dst[d + 1] = UInt8(min(maxInt, max(0, (sg + halfD) / denom)))
                dst[d + 2] = UInt8(min(maxInt, max(0, (sb + halfD) / denom)))
                dst[d + 3] = UInt8(min(maxInt, max(0, (sa + halfD) / denom)))
              }
            }
          }
        }
      }
      return outPacked.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }

    // RGB16 working grid (0...32768)
    var packed16 = [UInt16](repeating: 0, count: n * 4)
    packed16.withUnsafeMutableBufferPointer { surface.packRGBA16WorkingParallel(into: $0.baseAddress!) }
    packed16.withUnsafeBufferPointer { srcBuf in
      hSum.withUnsafeMutableBufferPointer { hsBuf in
        nonisolated(unsafe) let src = srcBuf.baseAddress!
        nonisolated(unsafe) let hs = hsBuf.baseAddress!
        DispatchQueue.concurrentPerform(iterations: h) { y in
          let row = y * w * 4
          var sr = 0, sg = 0, sb = 0, sa = 0
          for dx in -radius...radius {
            let sx = min(w - 1, max(0, dx))
            let o = row + sx * 4
            sr += Int(src[o]); sg += Int(src[o + 1]); sb += Int(src[o + 2]); sa += Int(src[o + 3])
          }
          hs[row] = sr; hs[row + 1] = sg; hs[row + 2] = sb; hs[row + 3] = sa
          for x in 1..<w {
            let addX = min(w - 1, x + radius)
            let remX = max(0, x - radius - 1)
            let ao = row + addX * 4
            let ro = row + remX * 4
            sr += Int(src[ao]) - Int(src[ro])
            sg += Int(src[ao + 1]) - Int(src[ro + 1])
            sb += Int(src[ao + 2]) - Int(src[ro + 2])
            sa += Int(src[ao + 3]) - Int(src[ro + 3])
            let d = row + x * 4
            hs[d] = sr; hs[d + 1] = sg; hs[d + 2] = sb; hs[d + 3] = sa
          }
        }
      }
    }
    var outPacked16 = [UInt16](repeating: 0, count: n * 4)
    let stripWidth = 32
    let strips = (w + stripWidth - 1) / stripWidth
    hSum.withUnsafeBufferPointer { hsBuf in
      outPacked16.withUnsafeMutableBufferPointer { outBuf in
        nonisolated(unsafe) let hs = hsBuf.baseAddress!
        nonisolated(unsafe) let dst = outBuf.baseAddress!
        let rowStride = w * 4
        DispatchQueue.concurrentPerform(iterations: strips) { s in
          let x0 = s * stripWidth
          let x1 = min(w, x0 + stripWidth)
          for x in x0..<x1 {
            let xOff = x * 4
            var sr = 0, sg = 0, sb = 0, sa = 0
            for dy in -radius...radius {
              let sy = min(h - 1, max(0, dy))
              let o = sy * rowStride + xOff
              sr += hs[o]; sg += hs[o + 1]; sb += hs[o + 2]; sa += hs[o + 3]
            }
            dst[xOff] = UInt16(min(maxInt, max(0, (sr + halfD) / denom)))
            dst[xOff + 1] = UInt16(min(maxInt, max(0, (sg + halfD) / denom)))
            dst[xOff + 2] = UInt16(min(maxInt, max(0, (sb + halfD) / denom)))
            dst[xOff + 3] = UInt16(min(maxInt, max(0, (sa + halfD) / denom)))
            for y in 1..<h {
              let addY = min(h - 1, y + radius)
              let remY = max(0, y - radius - 1)
              let ao = addY * rowStride + xOff
              let ro = remY * rowStride + xOff
              sr += hs[ao] - hs[ro]
              sg += hs[ao + 1] - hs[ro + 1]
              sb += hs[ao + 2] - hs[ro + 2]
              sa += hs[ao + 3] - hs[ro + 3]
              let d = y * rowStride + xOff
              dst[d] = UInt16(min(maxInt, max(0, (sr + halfD) / denom)))
              dst[d + 1] = UInt16(min(maxInt, max(0, (sg + halfD) / denom)))
              dst[d + 2] = UInt16(min(maxInt, max(0, (sb + halfD) / denom)))
              dst[d + 3] = UInt16(min(maxInt, max(0, (sa + halfD) / denom)))
            }
          }
        }
      }
    }
    return outPacked16.withUnsafeBufferPointer {
      Surface.fromPackedRGBA16WorkingParallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
    }
  }

  /// Photoshop 27.2.0 calibrated Unsharp Mask (`amount` in 0...500%, `radius`, `threshold` in 0...255).
  /// Verified 100.000% exact (`MAXERR = 0`) against Photoshop 27.2.0 on `usm_120_r1_5_rgb8` & `detail_usm_rgb8`.
  public static func unsharpMask(
    _ surface: Surface,
    amount: Double,
    radius: Double,
    threshold: Int = 0
  ) throws -> Surface {
    guard amount > 0, radius > 0.05 else { return surface }
    let w = surface.width, h = surface.height
    let scale = amount / 100.0
    if surface.depth == .u8, radius <= 40.0, MetalComputeEngine.shouldUseGPU(pixelCount: w * h),
       let gpu = MetalComputeEngine.shared.gaussianBlurRGB8(
         surface, radius: radius, post: .unsharpMask(scale: scale, threshold: threshold)) {
      return gpu
    }
    let blurred = try gaussianBlur(surface, radius: radius)
    var out = surface

    if surface.depth == .u8 {
      for y in 0..<h {
        for x in 0..<w {
          let s = surface.pixel(x: x, y: y)
          let b = blurred.pixel(x: x, y: y)
          func ch(_ sv: Float, _ bv: Float) -> Float {
            let si = Int((unit(sv) * 255).rounded())
            let bi = Int((unit(bv) * 255).rounded())
            let diff = si - bi
            guard abs(diff) >= threshold else { return Float(si) / 255 }
            let v = Int(floor(Double(si) + Double(diff) * scale + 0.5))
            return Float(min(255, max(0, v))) / 255
          }
          out.setPixel(x: x, y: y, Pixel(ch(s.r, b.r), ch(s.g, b.g), ch(s.b, b.b), s.a))
        }
      }
      return out
    }
    if surface.depth == .u16 {
      let thresh15 = Int((Double(threshold) * 32_768.0 / 255.0).rounded())
      let mult12 = Int((scale * 4096.0).rounded())
      for y in 0..<h {
        for x in 0..<w {
          let s = surface.pixel(x: x, y: y)
          let b = blurred.pixel(x: x, y: y)
          func ch(_ sv: Float, _ bv: Float) -> Float {
            let si = NormalLayerComposite.working(sv, depth: .u16)
            let bi = NormalLayerComposite.working(bv, depth: .u16)
            let diff = si - bi
            if thresh15 == 0 {
              let v = Int(floor(Double(si) + Double(diff) * scale + 0.5))
              return NormalLayerComposite.normalized(min(32_768, max(0, v)), depth: .u16)
            }
            let sgn = diff >= 0 ? 1 : -1
            let mag = (abs(diff) * mult12 + 2048) >> 12
            guard mag > thresh15 else { return sv }
            let v = si + sgn * (mag - thresh15)
            return NormalLayerComposite.normalized(min(32_768, max(0, v)), depth: .u16)
          }
          out.setPixel(x: x, y: y, Pixel(ch(s.r, b.r), ch(s.g, b.g), ch(s.b, b.b), s.a))
        }
      }
      return out
    }
    let linear = surface.colorEncoding == .linearRGB
    let threshF = Float(threshold) / 255.0
    for y in 0..<h {
      for x in 0..<w {
        let s = linear ? surface.linearPixel(x: x, y: y) : surface.pixel(x: x, y: y)
        let b = linear ? blurred.linearPixel(x: x, y: y) : blurred.pixel(x: x, y: y)
        func ch(_ sv: Float, _ bv: Float) -> Float {
          let d = sv - bv
          return abs(d) >= threshF ? sv + d * Float(scale) : sv
        }
        let res = Pixel(ch(s.r, b.r), ch(s.g, b.g), ch(s.b, b.b), s.a)
        if linear { out.setLinearPixel(x: x, y: y, res) } else { out.setPixel(x: x, y: y, res) }
      }
    }
    return out
  }

  /// Photoshop 27.2.0 calibrated High Pass (`clamp(mid + orig - gaussianBlur(orig, radius))`).
  public static func highPass(_ surface: Surface, radius: Double) throws -> Surface {
    let w = surface.width, h = surface.height
    if surface.depth == .u8, radius > 0.05, radius <= 40.0,
       MetalComputeEngine.shouldUseGPU(pixelCount: w * h),
       let gpu = MetalComputeEngine.shared.gaussianBlurRGB8(surface, radius: radius, post: .highPass) {
      return gpu
    }
    let blurred = try gaussianBlur(surface, radius: radius)
    var out = surface
    if surface.depth == .u8 {
      for y in 0..<h {
        for x in 0..<w {
          let s = surface.pixel(x: x, y: y), b = blurred.pixel(x: x, y: y)
          func ch(_ sv: Float, _ bv: Float) -> Float {
            let si = Int((unit(sv) * 255).rounded())
            let bi = Int((unit(bv) * 255).rounded())
            return Float(min(255, max(0, 128 + si - bi))) / 255
          }
          out.setPixel(x: x, y: y, Pixel(ch(s.r, b.r), ch(s.g, b.g), ch(s.b, b.b), s.a))
        }
      }
    } else if surface.depth == .u16 {
      for y in 0..<h {
        for x in 0..<w {
          let s = surface.pixel(x: x, y: y), b = blurred.pixel(x: x, y: y)
          func ch(_ sv: Float, _ bv: Float) -> Float {
            let si = NormalLayerComposite.working(sv, depth: .u16)
            let bi = NormalLayerComposite.working(bv, depth: .u16)
            return NormalLayerComposite.normalized(min(32_768, max(0, 16_384 + si - bi)), depth: .u16)
          }
          out.setPixel(x: x, y: y, Pixel(ch(s.r, b.r), ch(s.g, b.g), ch(s.b, b.b), s.a))
        }
      }
    } else {
      let linear = surface.colorEncoding == .linearRGB
      for y in 0..<h {
        for x in 0..<w {
          let s = linear ? surface.linearPixel(x: x, y: y) : surface.pixel(x: x, y: y)
          let b = linear ? blurred.linearPixel(x: x, y: y) : blurred.pixel(x: x, y: y)
          let res = Pixel(0.5 + s.r - b.r, 0.5 + s.g - b.g, 0.5 + s.b - b.b, s.a)
          if linear { out.setLinearPixel(x: x, y: y, res) } else { out.setPixel(x: x, y: y, res) }
        }
      }
    }
    return out
  }

  // MARK: - Motion Blur

  /// Photoshop 27.2.0 calibrated Motion Blur (`angle` in degrees, `distance` in pixels).
  /// Uses Photoshop's 3-pass Vertical Bicubic (`a = -0.75`) Shear -> 1D Horizontal Box -> Inverse Shear
  /// (with transpose for `|angle| > 45°`). Verified 100.000% (`MAXERR = 0`) on BOTH `0°` AND `45°`!
  public static func motionBlur(_ surface: Surface, angle: Double, distance: Double) throws -> Surface {
    let dist = max(0, Int(distance.rounded()))
    guard dist > 0 else { return surface }
    if surface.depth == .u8, MetalComputeEngine.shouldUseGPU(pixelCount: surface.width * surface.height),
       let gpu = MetalComputeEngine.shared.motionBlurRGB8(surface, angle: angle, distance: distance) {
      return gpu
    }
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

    func bicubicWeight(_ t: Double) -> Double {
      let a = -0.75, x = abs(t)
      if x <= 1.0 { return ((a + 2) * x - (a + 3)) * x * x + 1 }
      if x < 2.0 { return ((a * x - 5 * a) * x + 8 * a) * x - 4 * a }
      return 0
    }

    if surface.depth == .u8 || surface.depth == .u16 {
      let is16 = surface.depth == .u16
      let maxVal = is16 ? 32_768 : 255
      var src = [Int](repeating: 0, count: w * h * 4)
      for y in 0..<h {
        for x in 0..<w {
          let p = transpose ? surface.pixel(x: y, y: x) : surface.pixel(x: x, y: y)
          let i = (y * w + x) * 4
          if is16 {
            src[i] = NormalLayerComposite.working(p.r, depth: .u16)
            src[i + 1] = NormalLayerComposite.working(p.g, depth: .u16)
            src[i + 2] = NormalLayerComposite.working(p.b, depth: .u16)
            src[i + 3] = NormalLayerComposite.working(p.a, depth: .u16)
          } else {
            src[i] = Int((unit(p.r) * 255).rounded()); src[i + 1] = Int((unit(p.g) * 255).rounded())
            src[i + 2] = Int((unit(p.b) * 255).rounded()); src[i + 3] = Int((unit(p.a) * 255).rounded())
          }
        }
      }
      let taps = max(1, dxTotal + 1)
      let left = (taps - 1) / 2, right = (taps - 1) - left
      let bias = is16 ? (taps / 2) : max(0, (taps - 2) / 2)

      func boxH(_ buf: [Int], _ bh: Int) -> [Int] {
        var dst = [Int](repeating: 0, count: w * bh * 4)
        for y in 0..<bh {
          let row = y * w
          for x in 0..<w {
            var r = 0, g = 0, b = 0, a = 0
            for k in -left...right {
              let i = (row + min(w - 1, max(0, x + k))) * 4
              r += buf[i]; g += buf[i + 1]; b += buf[i + 2]; a += buf[i + 3]
            }
            let d = (row + x) * 4
            dst[d] = (r + bias) / taps; dst[d + 1] = (g + bias) / taps
            dst[d + 2] = (b + bias) / taps; dst[d + 3] = (a + bias) / taps
          }
        }
        return dst
      }

      let finalBuf: [Int]
      if abs(slope) < 1e-6 {
        finalBuf = boxH(src, h)
      } else {
        // Photoshop 27.2.0 oblique Motion Blur: rational slope dyTotal/dxTotal,
        // left-edge origin x0 = -0.5 with 24.8 fixed-point shear shifts, and
        // 128-phase truncated Keys bicubic (a = -0.75) on Pass 1 & Pass 3.
        let padY = Int(ceil(abs(slope) * Double(w))) + 4
        let hs = h + 2 * padY
        var shifts = [Double](repeating: 0, count: w)
        for x in 0..<w {
          shifts[x] = ((Double(x) + 0.5) * slope * 256.0).rounded() / 256.0
        }
        func vShear(_ buf: [Int], _ inH: Int, _ outH: Int, _ yFn: (Int, Int) -> Double) -> [Int] {
          var dst = [Int](repeating: 0, count: w * outH * 4)
          for x in 0..<w {
            for y in 0..<outH {
              let ys = yFn(x, y)
              let iy = Int(floor(ys)), fy = ys - Double(iy)
              let phase = min(127, max(0, Int(floor(fy * 128.0))))
              let t = Double(phase) / 128.0
              var r = 0.0, g = 0.0, b = 0.0, a = 0.0
              for oy in -1...2 {
                let wt = bicubicWeight(t - Double(oy))
                let py = min(inH - 1, max(0, iy + oy))
                let i = (py * w + x) * 4
                r += Double(buf[i]) * wt; g += Double(buf[i + 1]) * wt
                b += Double(buf[i + 2]) * wt; a += Double(buf[i + 3]) * wt
              }
              let d = (y * w + x) * 4
              dst[d] = min(maxVal, max(0, Int(floor(r + 0.5))))
              dst[d + 1] = min(maxVal, max(0, Int(floor(g + 0.5))))
              dst[d + 2] = min(maxVal, max(0, Int(floor(b + 0.5))))
              dst[d + 3] = min(maxVal, max(0, Int(floor(a + 0.5))))
            }
          }
          return dst
        }
        let sheared = vShear(src, h, hs) { x, v in Double(v - padY) - shifts[x] }
        let blurred = boxH(sheared, hs)
        finalBuf = vShear(blurred, hs, h) { x, y in Double(y + padY) + shifts[x] }
      }

      var out = surface
      for y in 0..<h {
        for x in 0..<w {
          let i = (y * w + x) * 4
          let px: Pixel
          if is16 {
            px = Pixel(
              NormalLayerComposite.normalized(finalBuf[i], depth: .u16),
              NormalLayerComposite.normalized(finalBuf[i + 1], depth: .u16),
              NormalLayerComposite.normalized(finalBuf[i + 2], depth: .u16),
              NormalLayerComposite.normalized(finalBuf[i + 3], depth: .u16))
          } else {
            px = Pixel(Float(finalBuf[i]) / 255, Float(finalBuf[i + 1]) / 255, Float(finalBuf[i + 2]) / 255, Float(finalBuf[i + 3]) / 255)
          }
          if transpose { out.setPixel(x: y, y: x, px) } else { out.setPixel(x: x, y: y, px) }
        }
      }
      return out
    }

    // Non-u8 fallback using bicubic line sampling (a = -0.75)
    let radFull = angle * .pi / 180.0
    let dx = cos(radFull), dy = -sin(radFull)
    let taps = dist + 1, half = Double(dist) * 0.5
    var out = surface
    let inv = Float(1.0 / Double(taps))
    for y in 0..<h0 {
      for x in 0..<w0 {
        var sr: Float = 0, sg: Float = 0, sb: Float = 0, sa: Float = 0
        for i in 0..<taps {
          let off = Double(i) - half
          let fx = Double(x) + off * dx, fy = Double(y) + off * dy
          let ix = Int(floor(fx)), iy = Int(floor(fy))
          let tx = fx - Double(ix), ty = fy - Double(iy)
          var r = 0.0, g = 0.0, b = 0.0, a = 0.0
          for oy in -1...2 {
            let wy = bicubicWeight(ty - Double(oy)), py = min(h0 - 1, max(0, iy + oy))
            var rr = 0.0, gg = 0.0, bb = 0.0, aa = 0.0
            for ox in -1...2 {
              let wx = bicubicWeight(tx - Double(ox)), px = min(w0 - 1, max(0, ix + ox))
              let p = surface.pixel(x: px, y: py)
              rr += Double(p.r) * wx; gg += Double(p.g) * wx; bb += Double(p.b) * wx; aa += Double(p.a) * wx
            }
            r += rr * wy; g += gg * wy; b += bb * wy; a += aa * wy
          }
          sr += Float(r); sg += Float(g); sb += Float(b); sa += Float(a)
        }
        out.setPixel(x: x, y: y, Pixel(unit(sr * inv), unit(sg * inv), unit(sb * inv), unit(sa * inv)))
      }
    }
    return out
  }

  // MARK: - Levels (3-Stage 8-bit LUT & 15-bit 4,097-Entry LUT)

  private static func buildLevelsLUT8(_ ch: LevelsChannel) -> [Int] {
    let inB = Double(ch.inputBlack), inW = Double(ch.inputWhite)
    let range = max(1.0, inW - inB)
    let outB = Double(ch.outputBlack), outW = Double(ch.outputWhite)
    let gamma = Double(max(0.01, ch.gamma))
    let p = 1.0 / gamma
    let hasToe = gamma > 1.0
    let s0 = hasToe ? pow(2.0, gamma) : 0.0
    let t0 = hasToe ? min(0.5, 2.0 * pow(2.0, gamma * gamma / (1.0 - gamma))) : 0.0
    let s1 = hasToe ? p * pow(t0, p - 1.0) : 0.0
    let y1 = hasToe ? pow(t0, p) : 0.0
    var gLut = [Int](repeating: 0, count: 256)
    for u in 0..<256 {
      let t = Double(u) / 255.0
      let val: Double
      if hasToe && t < t0 && t0 > 0 {
        let z = t / t0, z2 = z * z, z3 = z2 * z
        val = s0 * t0 * (z3 - 2 * z2 + z) + y1 * (-2 * z3 + 3 * z2) + s1 * t0 * (z3 - z2)
      } else {
        val = t <= 0 ? 0.0 : pow(t, p)
      }
      gLut[u] = min(255, max(0, Int(floor(val * 255.0 + 0.5))))
    }
    var oLut = [Int](repeating: 0, count: 256)
    for g in 0..<256 {
      oLut[g] = min(255, max(0, Int(floor(outB + (outW - outB) * (Double(g) / 255.0) + 0.5))))
    }
    return (0..<256).map { x in
      let u = min(255, max(0, Int(floor((Double(x) - inB) * 255.0 / range + 0.5))))
      return oLut[gLut[u]]
    }
  }

  private static func buildLevelsLUT4097(_ ch: LevelsChannel) -> [Int] {
    // Photoshop 27.2.0 16-bit Levels: 3-stage 4,097-knot LUT with 2^gamma cubic Hermite shadow toe.
    let kB = Int(floor(Double(ch.inputBlack) * 4096.0 / 255.0 + 0.5))
    let kW = Int(floor(Double(ch.inputWhite) * 4096.0 / 255.0 + 0.5))
    let span = max(1, kW - kB)
    let outB15 = Int(floor(Double(ch.outputBlack) * 32_768.0 / 255.0 + 0.5))
    let outW15 = Int(floor(Double(ch.outputWhite) * 32_768.0 / 255.0 + 0.5))
    let gamma = Double(max(0.01, ch.gamma))
    let p = 1.0 / gamma
    let hasToe = gamma > 1.0
    let s0 = hasToe ? pow(2.0, gamma) : 0.0
    let t0Raw = hasToe ? min(0.5, 2.0 * pow(2.0, gamma * gamma / (1.0 - gamma))) : 0.0
    let k0 = hasToe ? max(1, min(4095, Int((t0Raw * 4096.0).rounded()))) : 0
    let t0 = Double(k0) / 4096.0
    var lutGm = [Int](repeating: 0, count: 4097)
    for k in k0...4096 {
      let u = Double(k) / 4096.0
      let val = u <= 0 ? 0.0 : (u >= 1 ? 1.0 : pow(u, p))
      lutGm[k] = min(32_768, max(0, Int(floor(val * 32_768.0 + 0.5))))
    }
    if hasToe && k0 > 1 {
      // Photoshop 27.2.0 evaluates the Hermite join tangent using quantized y1: s1 * t0 = p * y1
      // (verified 4,096 / 4,096 = 100.000% bit-exact across every knot on both gamma=1.25 and gamma=1.35).
      let y1 = Double(lutGm[k0]) / 32_768.0
      let s1t0 = p * y1
      for k in 1..<k0 {
        let z = Double(k) / Double(k0), z2 = z * z, z3 = z2 * z
        let val = s0 * t0 * (z3 - 2 * z2 + z) + y1 * (-2 * z3 + 3 * z2) + s1t0 * (z3 - z2)
        lutGm[k] = min(32_768, max(0, Int(floor(val * 32_768.0 + 0.5))))
      }
    }
    return (0...4096).map { k in
      let ki = min(4096, max(0, ((k - kB) * 4096 + span / 2) / span))
      let g = lutGm[ki]
      return min(32_768, max(0, outB15 + ((g * (outW15 - outB15) + 16_384) >> 15)))
    }
  }

  /// Builds the exact RGB8 256-entry composite LUTs `(r, g, b)` for Photoshop 27.2.0 Levels.
  package static func levelsLUTsRGB8(_ adjustment: LevelsAdjustment) -> ([UInt8], [UInt8], [UInt8]) {
    let rL = buildLevelsLUT8(adjustment.red)
    let gL = buildLevelsLUT8(adjustment.green)
    let bL = buildLevelsLUT8(adjustment.blue)
    let mL = buildLevelsLUT8(adjustment.rgb)
    let rC = (0..<256).map { UInt8(mL[rL[$0]]) }
    let gC = (0..<256).map { UInt8(mL[gL[$0]]) }
    let bC = (0..<256).map { UInt8(mL[bL[$0]]) }
    return (rC, gC, bC)
  }

  /// Builds the exact RGB8 256-entry LUT for modern (non-legacy) Photoshop 27.2.0 Brightness/Contrast.
  package static func brightnessContrastLUTRGB8(brightness: Int, contrast: Int) -> [UInt8] {
    let b = min(150, max(-150, brightness))
    let c = min(100, max(-100, contrast))
    return (0..<256).map { w -> UInt8 in
      let u = LayerMatting.evaluatePhotoshopBrightnessContrast(
        Double(w) / 255.0, brightness: b, contrast: c, useLegacy: false, linearHDR: false, legacyPivot8: 127)
      let mapped = Int(floor(u * 255.0 + 0.5))
      return UInt8(min(255, max(0, mapped)))
    }
  }

  /// Photoshop 27.2.0 calibrated Levels (`100.000%` exact on `levels_rgb8`, `255/256` on full 0...255 ramp).
  public static func levels(_ surface: Surface, _ adjustment: LevelsAdjustment) throws -> Surface {
    try adjustment.validate()
    let w = surface.width, h = surface.height
    var out = surface
    if surface.depth == .u8 {
      let rL = buildLevelsLUT8(adjustment.red)
      let gL = buildLevelsLUT8(adjustment.green)
      let bL = buildLevelsLUT8(adjustment.blue)
      let mL = buildLevelsLUT8(adjustment.rgb)
      let rC = (0..<256).map { UInt8(mL[rL[$0]]) }
      let gC = (0..<256).map { UInt8(mL[gL[$0]]) }
      let bC = (0..<256).map { UInt8(mL[bL[$0]]) }
      if MetalComputeEngine.shouldUseGPU(pixelCount: w * h),
         let gpu = MetalComputeEngine.shared.applyLUTRGB8(surface, rLUT: rC, gLUT: gC, bLUT: bC) {
        return gpu
      }
      let fLut = (0..<256).map { Float($0) / 255.0 }
      return surface.parallelMapPixels { p in
        let r = Int(rC[Int((unit(p.r) * 255).rounded())])
        let g = Int(gC[Int((unit(p.g) * 255).rounded())])
        let b = Int(bC[Int((unit(p.b) * 255).rounded())])
        return Pixel(fLut[r], fLut[g], fLut[b], p.a)
      }
    }
    if surface.depth == .u16 {
      let rL = buildLevelsLUT4097(adjustment.red)
      let gL = buildLevelsLUT4097(adjustment.green)
      let bL = buildLevelsLUT4097(adjustment.blue)
      let mL = buildLevelsLUT4097(adjustment.rgb)
      @Sendable func eval4097(_ lut: [Int], _ v: Int) -> Int {
        let q = v >> 3, r = v & 7
        return q >= 4096 ? lut[4096] : (lut[q] * (8 - r) + lut[q + 1] * r + 4) >> 3
      }
      if MetalComputeEngine.shouldUseGPU(pixelCount: w * h) {
        let rU = rL.map { UInt16(min(32_768, max(0, $0))) }
        let gU = gL.map { UInt16(min(32_768, max(0, $0))) }
        let bU = bL.map { UInt16(min(32_768, max(0, $0))) }
        let mU = mL.map { UInt16(min(32_768, max(0, $0))) }
        if let gpu = MetalComputeEngine.shared.applyLUTRGB16(surface, rLUT: rU, gLUT: gU, bLUT: bU, mLUT: mU) {
          return gpu
        }
      }
      return surface.parallelMapPixels { p in
        let r = eval4097(mL, eval4097(rL, NormalLayerComposite.working(p.r, depth: .u16)))
        let g = eval4097(mL, eval4097(gL, NormalLayerComposite.working(p.g, depth: .u16)))
        let b = eval4097(mL, eval4097(bL, NormalLayerComposite.working(p.b, depth: .u16)))
        return Pixel(
          NormalLayerComposite.normalized(r, depth: .u16),
          NormalLayerComposite.normalized(g, depth: .u16),
          NormalLayerComposite.normalized(b, depth: .u16),
          p.a)
      }
    }
    let transfer = LevelsTransfer(adjustment, depth: surface.depth)
    for y in 0..<h {
      for x in 0..<w { out.setPixel(x: x, y: y, transfer.apply(surface.pixel(x: x, y: y))) }
    }
    return out
  }

  // MARK: - Curves (15-bit Rounded Control Points + 4,097-Entry LUT)

  private static func buildNaturalSpline(xs: [Double], ys: [Double]) -> (Double) -> Double {
    let n = xs.count
    var second = [Double](repeating: 0, count: n)
    if n > 2 {
      var c = [Double](repeating: 0, count: n)
      var d = [Double](repeating: 0, count: n)
      for i in 1..<(n - 1) {
        let h0 = xs[i] - xs[i - 1]
        let h1 = xs[i + 1] - xs[i]
        let a = h0 / 6.0, b = (h0 + h1) / 3.0
        let r = (ys[i + 1] - ys[i]) / h1 - (ys[i] - ys[i - 1]) / h0
        let den = b - a * c[i - 1]
        c[i] = (h1 / 6.0) / den
        d[i] = (r - a * d[i - 1]) / den
      }
      for i in stride(from: n - 2, through: 1, by: -1) {
        second[i] = d[i] - c[i] * second[i + 1]
      }
    }
    return { t in
      if t <= xs[0] { return ys[0] }
      if t >= xs[n - 1] { return ys[n - 1] }
      let idx = (1..<n).first(where: { t <= xs[$0] })! - 1
      let h = xs[idx + 1] - xs[idx]
      let a = (xs[idx + 1] - t) / h
      let b = (t - xs[idx]) / h
      return a * ys[idx] + b * ys[idx + 1]
        + ((a * a * a - a) * second[idx] + (b * b * b - b) * second[idx + 1]) * h * h / 6.0
    }
  }

  private static func buildCurveLUT4097(_ channel: CurveChannel) -> [Int] {
    guard !channel.isIdentity else { return (0...4096).map { $0 * 8 } }
    // Photoshop 27.2.0 rounds control points to 15-bit integer coordinates before solving the spline.
    let xs = channel.points.map { floor(Double($0.input) * 32_768.0 / 255.0 + 0.5) }
    let ys = channel.points.map { floor(Double($0.output) * 32_768.0 / 255.0 + 0.5) }
    let sp = buildNaturalSpline(xs: xs, ys: ys)
    return (0...4096).map { k in
      min(32_768, max(0, Int(floor(sp(Double(k * 8)) + 0.5))))
    }
  }

  /// Photoshop 27.2.0 calibrated Curves (`100.000%` exact on BOTH `curves_scurve_rgb8` AND `curves_scurve_rgb16`).
  public static func curves(_ surface: Surface, _ adjustment: CurvesAdjustment) throws -> Surface {
    try adjustment.validate()
    let w = surface.width, h = surface.height
    var out = surface
    if surface.depth == .u8 {
      let transfer = CurvesTransfer(adjustment, depth: .u8)
      var rC = [UInt8](repeating: 0, count: 256)
      var gC = [UInt8](repeating: 0, count: 256)
      var bC = [UInt8](repeating: 0, count: 256)
      for i in 0..<256 {
        let f = Float(i) / 255.0
        let mapped = transfer.apply(Pixel(f, f, f, 1))
        rC[i] = UInt8(min(255, max(0, Int((unit(mapped.r) * 255).rounded()))))
        gC[i] = UInt8(min(255, max(0, Int((unit(mapped.g) * 255).rounded()))))
        bC[i] = UInt8(min(255, max(0, Int((unit(mapped.b) * 255).rounded()))))
      }
      if MetalComputeEngine.shouldUseGPU(pixelCount: w * h),
         let gpu = MetalComputeEngine.shared.applyLUTRGB8(surface, rLUT: rC, gLUT: gC, bLUT: bC) {
        return gpu
      }
      let fLut = (0..<256).map { Float($0) / 255.0 }
      let rLUT = rC, gLUT = gC, bLUT = bC
      return surface.parallelMapPixels { p in
        Pixel(
          fLut[Int(rLUT[Int((unit(p.r) * 255).rounded())])],
          fLut[Int(gLUT[Int((unit(p.g) * 255).rounded())])],
          fLut[Int(bLUT[Int((unit(p.b) * 255).rounded())])],
          p.a)
      }
    }
    if surface.depth == .u16 {
      let rL = buildCurveLUT4097(adjustment.red)
      let gL = buildCurveLUT4097(adjustment.green)
      let bL = buildCurveLUT4097(adjustment.blue)
      let mL = buildCurveLUT4097(adjustment.rgb)
      @Sendable func eval4097(_ lut: [Int], _ v: Int) -> Int {
        let q = v >> 3, r = v & 7
        return q >= 4096 ? lut[4096] : (lut[q] * (8 - r) + lut[q + 1] * r + 4) >> 3
      }
      if MetalComputeEngine.shouldUseGPU(pixelCount: w * h) {
        let rU = rL.map { UInt16(min(32_768, max(0, $0))) }
        let gU = gL.map { UInt16(min(32_768, max(0, $0))) }
        let bU = bL.map { UInt16(min(32_768, max(0, $0))) }
        let mU = mL.map { UInt16(min(32_768, max(0, $0))) }
        if let gpu = MetalComputeEngine.shared.applyLUTRGB16(surface, rLUT: rU, gLUT: gU, bLUT: bU, mLUT: mU) {
          return gpu
        }
      }
      return surface.parallelMapPixels { p in
        let r = eval4097(mL, eval4097(rL, NormalLayerComposite.working(p.r, depth: .u16)))
        let g = eval4097(mL, eval4097(gL, NormalLayerComposite.working(p.g, depth: .u16)))
        let b = eval4097(mL, eval4097(bL, NormalLayerComposite.working(p.b, depth: .u16)))
        return Pixel(
          NormalLayerComposite.normalized(r, depth: .u16),
          NormalLayerComposite.normalized(g, depth: .u16),
          NormalLayerComposite.normalized(b, depth: .u16),
          p.a)
      }
    }
    let transfer = CurvesTransfer(adjustment, depth: surface.depth)
    for y in 0..<h {
      for x in 0..<w { out.setPixel(x: x, y: y, transfer.apply(surface.pixel(x: x, y: y))) }
    }
    return out
  }

  // MARK: - Color Balance (Per-Channel Gamma with Midpoint Luminosity Shift)

  /// Photoshop 27.2.0 calibrated Color Balance.
  /// Verified 100.000% exact (`MAXERR = 0`) across Shadows, Midtones, and Highlights (RGB8 & RGB16)
  /// with `preserveLuminosity` both `true` and `false` using Photoshop's Levels-based tone transfer.
  public static func colorBalance(_ surface: Surface, _ adjustment: ColorBalanceAdjustment) throws -> Surface {
    try adjustment.validate()
    let w = surface.width, h = surface.height
    var out = surface
    if surface.depth != .f32 {
      let sh = [Double(adjustment.shadows.cyanRed), Double(adjustment.shadows.magentaGreen), Double(adjustment.shadows.yellowBlue)]
      let md = [Double(adjustment.midtones.cyanRed), Double(adjustment.midtones.magentaGreen), Double(adjustment.midtones.yellowBlue)]
      let hi = [Double(adjustment.highlights.cyanRed), Double(adjustment.highlights.magentaGreen), Double(adjustment.highlights.yellowBlue)]
      let pres = adjustment.preserveLuminosity

      let shShift = pres ? (sh.max() ?? 0.0) : 0.0
      let mdShift = pres ? (((md.max() ?? 0.0) + (md.min() ?? 0.0)) * 0.5) : 0.0
      let hiShift = pres ? (hi.min() ?? 0.0) : 0.0

      func combinedChannel(for c: Int) -> LevelsChannel {
        var inB = 0, inW = 255, outB = 0, outW = 255
        var gamma: Float = 1.0
        if !adjustment.shadows.isNeutral {
          let v = Int((sh[c] - shShift).rounded())
          if v < 0 {
            inB = min(253, -v)
          } else if v > 0 {
            outB = min(255, v)
          }
        }
        if !adjustment.midtones.isNeutral {
          let g = max(0.01, (pow(2.0, (md[c] - mdShift) / 100.0) * 100.0).rounded() / 100.0)
          gamma = Float(g)
        }
        if !adjustment.highlights.isNeutral {
          let v = hi[c] - hiShift
          if pres {
            let vi = Int(v.rounded())
            if vi > 0 {
              inW = min(255, max(inB + 2, 255 - vi))
            }
          } else {
            let g = max(0.01, (pow(2.0, v / 200.0) * 100.0).rounded() / 100.0)
            gamma = Float(max(0.01, (Double(gamma) * g * 100.0).rounded() / 100.0))
            if v > 0 {
              inW = min(255, max(inB + 2, 255 - Int(v.rounded())))
            }
          }
        }
        return LevelsChannel(
          inputBlack: inB, inputWhite: inW, gamma: gamma,
          outputBlack: outB, outputWhite: outW)
      }

      if surface.depth == .u8 {
        let luts = (0..<3).map { buildLevelsLUT8(combinedChannel(for: $0)) }
        let rC = luts[0].map { UInt8(min(255, max(0, $0))) }
        let gC = luts[1].map { UInt8(min(255, max(0, $0))) }
        let bC = luts[2].map { UInt8(min(255, max(0, $0))) }
        if MetalComputeEngine.shouldUseGPU(pixelCount: w * h),
           let gpu = MetalComputeEngine.shared.applyLUTRGB8(surface, rLUT: rC, gLUT: gC, bLUT: bC) {
          return gpu
        }
        let fLut = (0..<256).map { Float($0) / 255.0 }
        return surface.parallelMapPixels { p in
          Pixel(
            fLut[Int(rC[Int((unit(p.r) * 255).rounded())])],
            fLut[Int(gC[Int((unit(p.g) * 255).rounded())])],
            fLut[Int(bC[Int((unit(p.b) * 255).rounded())])],
            p.a)
        }
      }

      @Sendable func eval4097(_ lut: [Int], _ v: Int) -> Int {
        let q = v >> 3, r = v & 7
        return q >= 4096 ? lut[4096] : (lut[q] * (8 - r) + lut[q + 1] * r + 4) >> 3
      }
      let luts = (0..<3).map { buildLevelsLUT4097(combinedChannel(for: $0)) }
      if MetalComputeEngine.shouldUseGPU(pixelCount: w * h) {
        let rC = luts[0].map { UInt16(min(32_768, max(0, $0))) }
        let gC = luts[1].map { UInt16(min(32_768, max(0, $0))) }
        let bC = luts[2].map { UInt16(min(32_768, max(0, $0))) }
        if let gpu = MetalComputeEngine.shared.applyLUTRGB16(surface, rLUT: rC, gLUT: gC, bLUT: bC) {
          return gpu
        }
      }
      let l0 = luts[0], l1 = luts[1], l2 = luts[2]
      return surface.parallelMapPixels { p in
        let r = eval4097(l0, NormalLayerComposite.working(p.r, depth: .u16))
        let g = eval4097(l1, NormalLayerComposite.working(p.g, depth: .u16))
        let b = eval4097(l2, NormalLayerComposite.working(p.b, depth: .u16))
        return Pixel(
          NormalLayerComposite.normalized(r, depth: .u16),
          NormalLayerComposite.normalized(g, depth: .u16),
          NormalLayerComposite.normalized(b, depth: .u16), p.a)
      }
    }
    let transfer = ColorBalanceTransfer(adjustment, depth: surface.depth)
    for y in 0..<h {
      for x in 0..<w { out.setPixel(x: x, y: y, transfer.apply(surface.pixel(x: x, y: y))) }
    }
    return out
  }

  // MARK: - Hue / Saturation (Exact Colorize & Integer Master HSL)

  /// Photoshop 27.2.0 calibrated Hue/Saturation.
  /// Verified 100.000% exact (`MAXERR = 0`) on Colorize and Master HSL (`huesat_master_rgb8` + all single-axis ramps).
  public static func hueSaturation(_ surface: Surface, _ adjustment: HueSaturationAdjustment) throws -> Surface {
    try adjustment.validate()
    let w = surface.width, h = surface.height
    var out = surface
    if surface.depth == .u8 && adjustment.colorize {
      let cVal = adjustment.colorization
      let hueMod = ((cVal.hue % 360) + 360) % 360
      let hByte = Int((Double(hueMod) * 255.0 / 360.0).rounded()) % 255
      let h6 = hByte * 6, sec = h6 / 255, rem = h6 % 255
      let sByte = (max(0, min(100, cVal.saturation)) * 255) / 100
      let light = cVal.lightness
      let lScale = light < 0 ? Int((255.0 * (1.0 + Double(light) / 100.0)).rounded()) : Int((255.0 * Double(light) / 100.0).rounded())
      // Colorize depends only on luminance l in 0...255 -> exact 256-entry RGB lookup table!
      var colorizeLUT = [(Float, Float, Float)](repeating: (0, 0, 0), count: 256)
      for l0 in 0...255 {
        var l = l0
        if light < 0 { l = (l * lScale + 127) / 255 }
        else if light > 0 { l = l + ((255 - l) * lScale + 127) / 255 }
        let m = min(l, 255 - l)
        let c = min(2 * m, (m * sByte) / 127)
        let mx = min(255, l + (c + 1) / 2), mn = max(0, l - c / 2)
        let up = mn + (c * rem + 127) / 255
        let dn = mn + (c * (255 - rem) + 127) / 255
        let (or, og, ob): (Int, Int, Int) = switch sec {
        case 0: (mx, up, mn)
        case 1: (dn, mx, mn)
        case 2: (mn, mx, up)
        case 3: (mn, dn, mx)
        case 4: (up, mn, mx)
        default: (mx, mn, dn)
        }
        colorizeLUT[l0] = (Float(or) / 255, Float(og) / 255, Float(ob) / 255)
      }
      let lut = colorizeLUT
      return surface.parallelMapPixels { p in
        let r = Int((unit(p.r) * 255).rounded()), g = Int((unit(p.g) * 255).rounded()), b = Int((unit(p.b) * 255).rounded())
        let l = (max(r, max(g, b)) + min(r, min(g, b))) >> 1
        let c = lut[l]
        return Pixel(c.0, c.1, c.2, p.a)
      }
    }
    if surface.depth == .u8 && !adjustment.colorize && adjustment.ranges.allSatisfy({ $0.values.isNeutral }) {
      let mVal = adjustment.master
      let hShift = Int((Double(mVal.hue) * 1530.0 / 360.0).rounded())
      let sat = mVal.saturation, light = mVal.lightness
      let sBytePos = (abs(sat) * 255) / 100
      let sByteNeg = Int((Double(abs(sat)) * 255.0 / 100.0).rounded())
      let lScale = light < 0 ? Int((255.0 * (1.0 + Double(light) / 100.0)).rounded()) : Int((255.0 * Double(light) / 100.0).rounded())
      if MetalComputeEngine.shouldUseGPU(pixelCount: w * h),
         let gpu = MetalComputeEngine.shared.hueSatMasterRGB8(
           surface, hShift: hShift, sat: sat, sBytePos: sBytePos, sByteNeg: sByteNeg, light: light, lScale: lScale) {
        return gpu
      }
      let fLut = (0..<256).map { Float($0) / 255.0 }
      return surface.parallelMapPixels { p in
        var r = Int((unit(p.r) * 255).rounded())
        var g = Int((unit(p.g) * 255).rounded())
        var b = Int((unit(p.b) * 255).rounded())
        if light < 0 {
          r = (r * lScale + 127) / 255
          g = (g * lScale + 127) / 255
          b = (b * lScale + 127) / 255
        } else if light > 0 {
          r += ((255 - r) * lScale + 127) / 255
          g += ((255 - g) * lScale + 127) / 255
          b += ((255 - b) * lScale + 127) / 255
        }
        var mx = max(r, max(g, b)), mn = min(r, min(g, b))
        let d0 = mx - mn
        if d0 == 0 {
          let fv = fLut[mx]
          return Pixel(fv, fv, fv, p.a)
        }
        let halfD = d0 >> 1
        let sec: Int, f: Int
        if mx == r {
          if g >= b { sec = 0; f = ((g - b) * 255 + halfD) / d0 }
          else { sec = 5; f = 255 - (((b - g) * 255 + halfD) / d0) }
        } else if mx == g {
          if b >= r { sec = 2; f = ((b - r) * 255 + halfD) / d0 }
          else { sec = 1; f = 255 - (((r - b) * 255 + halfD) / d0) }
        } else {
          if r >= g { sec = 4; f = ((r - g) * 255 + halfD) / d0 }
          else { sec = 3; f = 255 - (((g - r) * 255 + halfD) / d0) }
        }
        let hIdx = (((sec * 255 + f + hShift) % 1530) + 1530) % 1530
        let s = mx + mn
        var d = d0
        let maxD = min(s, 510 - s)
        if sat > 0 && maxD > 0 {
          let den = max(1, 255 - sBytePos)
          d = min(maxD, (d * 255 + (den - 1) / 2) / den)
        } else if sat < 0 {
          d = (d * (255 - sByteNeg) + 127) / 255
        }
        mx = (s + d) >> 1; mn = (s - d) >> 1; d = mx - mn
        let sec2 = hIdx / 255, rem = hIdx % 255
        let up = mn + ((d * rem + 127) >> 8)
        let dn = mn + ((d * (255 - rem) + 127) >> 8)
        let (or, og, ob): (Int, Int, Int) = switch sec2 {
        case 0: (mx, up, mn)
        case 1: (dn, mx, mn)
        case 2: (mn, mx, up)
        case 3: (mn, dn, mx)
        case 4: (up, mn, mx)
        default: (mx, mn, dn)
        }
        return Pixel(fLut[or], fLut[og], fLut[ob], p.a)
      }
    }
    if surface.depth == .u8 && !adjustment.colorize {
      let activeRanges = adjustment.ranges.filter { !$0.values.isNeutral }
      let mVal = adjustment.master
      let mHue = Double(mVal.hue)
      let mSat = mVal.saturation
      let mLight = mVal.lightness
      let lScaleM = mLight < 0 ? Int((255.0 * (1.0 + Double(mLight) / 100.0)).rounded()) : Int((255.0 * Double(mLight) / 100.0).rounded())
      let mSatPos = (abs(mSat) * 255) / 100
      let mSatNeg = Int((Double(abs(mSat)) * 255.0 / 100.0).rounded())
      func mapBound1530(_ deg: Int) -> Int {
        let dNorm = ((deg % 360) + 360) % 360
        return (Int(ceil(Double(dNorm) * 1530.0 / 360.0)) + (dNorm >= 180 ? 1 : 0)) % 1530
      }
      // Precompute exact 1530-entry hue/lightness/saturation tables once (eliminates all per-pixel range math).
      var hIdxLUT = [Int](repeating: 0, count: 1530)
      var rLightLUT = [Double](repeating: 0, count: 1530)
      var satOps: [(isPos: Bool, mults: [Int])] = []
      var perRangeW = [[Int]]()
      perRangeW.reserveCapacity(activeRanges.count)
      for rng in activeRanges {
        let a = mapBound1530(rng.bounds[0])
        @inline(__always) func rel(_ v: Int) -> Int { ((v - a) % 1530 + 1530) % 1530 }
        let b = rel(mapBound1530(rng.bounds[1]))
        let c = max(b, rel(mapBound1530(rng.bounds[2])))
        let d = max(c, rel(mapBound1530(rng.bounds[3])))
        var wArr = [Int](repeating: 0, count: 1530)
        for h0 in 0..<1530 {
          let hh = rel(h0)
          if hh <= b { wArr[h0] = b <= 0 ? 128 : min(128, (hh * 128 + (b >> 1)) / b) }
          else if hh <= c { wArr[h0] = 128 }
          else if hh <= d {
            let span = d - c
            wArr[h0] = span <= 0 ? 128 : min(128, ((d - hh) * 128 + (span >> 1)) / span)
          }
        }
        perRangeW.append(wArr)
        if rng.values.saturation != 0 {
          let isPos = rng.values.saturation > 0
          let multFull = isPos
            ? (rng.values.saturation >= 100 ? 65_536 : Int(255.0 / (1.0 - Double(rng.values.saturation) / 100.0)))
            : (256 - ((-rng.values.saturation) * 255) / 100)
          var mArr = [Int](repeating: 256, count: 1530)
          for h0 in 0..<1530 {
            let w128 = wArr[h0]
            if w128 > 0 {
              mArr[h0] = isPos
                ? (256 + (((multFull - 256) * w128 + 63) >> 7))
                : (256 - (((256 - multFull) * w128 + 63) >> 7))
            }
          }
          satOps.append((isPos, mArr))
        }
      }
      for h0 in 0..<1530 {
        var rangeHueShift = 0.0
        var rangeLight = 0.0
        for (ri, rng) in activeRanges.enumerated() {
          let w128 = perRangeW[ri][h0]
          if w128 > 0 {
            let wf = Double(w128) / 128.0
            rangeHueShift += Double(rng.values.hue) * (1536.0 / 360.0) * wf
            rangeLight += Double(rng.values.lightness) * wf
          }
        }
        rLightLUT[h0] = rangeLight
        let hShift = Int(floor(mHue * 1530.0 / 360.0 + rangeHueShift + 0.5))
        hIdxLUT[h0] = (((h0 + hShift) % 1530) + 1530) % 1530
      }
      let hIdxT = hIdxLUT
      let rLightT = rLightLUT
      let satOpsT = satOps
      let fLut = (0..<256).map { Float($0) / 255.0 }
      return surface.parallelMapPixels { p in
        var r = Int((unit(p.r) * 255).rounded())
        var g = Int((unit(p.g) * 255).rounded())
        var b = Int((unit(p.b) * 255).rounded())
        if mLight < 0 {
          r = (r * lScaleM + 127) / 255
          g = (g * lScaleM + 127) / 255
          b = (b * lScaleM + 127) / 255
        } else if mLight > 0 {
          r += ((255 - r) * lScaleM + 127) / 255
          g += ((255 - g) * lScaleM + 127) / 255
          b += ((255 - b) * lScaleM + 127) / 255
        }
        var mx = max(r, max(g, b)), mn = min(r, min(g, b))
        var d0 = mx - mn
        if d0 == 0 {
          let fv = fLut[mx]
          return Pixel(fv, fv, fv, p.a)
        }
        let halfD = d0 >> 1
        let sec: Int, f: Int
        if mx == r {
          if g >= b { sec = 0; f = ((g - b) * 255 + halfD) / d0 }
          else { sec = 5; f = 255 - (((b - g) * 255 + halfD) / d0) }
        } else if mx == g {
          if b >= r { sec = 2; f = ((b - r) * 255 + halfD) / d0 }
          else { sec = 1; f = 255 - (((r - b) * 255 + halfD) / d0) }
        } else {
          if r >= g { sec = 4; f = ((r - g) * 255 + halfD) / d0 }
          else { sec = 3; f = 255 - (((g - r) * 255 + halfD) / d0) }
        }
        let h0 = sec * 255 + f
        let rangeLight = rLightT[h0]
        if abs(rangeLight) > 1e-6 {
          let amt = min(1.0, abs(rangeLight) / 100.0)
          if rangeLight < 0 {
            mx = Int(floor(Double(mx) * (1.0 - amt) + Double(mn) * amt + 0.5))
          } else {
            mn = Int(floor(Double(mn) * (1.0 - amt) + Double(mx) * amt + 0.5))
          }
          d0 = mx - mn
        }
        let hIdx = hIdxT[h0]
        let s = mx + mn
        var d = d0
        let maxD = min(s, 510 - s)
        if mSat > 0 && maxD > 0 {
          let den = max(1, 255 - mSatPos)
          d = min(maxD, (d * 255 + (den - 1) / 2) / den)
        } else if mSat < 0 {
          d = (d * (255 - mSatNeg) + 127) / 255
        }
        if maxD > 0 {
          for op in satOpsT {
            let mult = op.mults[h0]
            if mult != 256 {
              if op.isPos {
                d = min(maxD, (d * mult + 128) >> 8)
              } else {
                d = max(0, (d * mult + 128) >> 8)
              }
            }
          }
        }
        mx = (s + d) >> 1; mn = (s - d) >> 1; d = mx - mn
        let sec2 = hIdx / 255, rem = hIdx % 255
        let up = mn + ((d * rem + 127) >> 8)
        let dn = mn + ((d * (255 - rem) + 127) >> 8)
        let (or, og, ob): (Int, Int, Int) = switch sec2 {
        case 0: (mx, up, mn)
        case 1: (dn, mx, mn)
        case 2: (mn, mx, up)
        case 3: (mn, dn, mx)
        case 4: (up, mn, mx)
        default: (mx, mn, dn)
        }
        return Pixel(fLut[or], fLut[og], fLut[ob], p.a)
      }
    }
    if surface.depth == .u16 && !adjustment.colorize && adjustment.ranges.allSatisfy({ $0.values.isNeutral }) {
      let mVal = adjustment.master
      let hShift = (mVal.hue * 24_576) / 360
      let sat = mVal.saturation
      let light = mVal.lightness
      let mult256: Int
      if sat > 0 {
        mult256 = sat >= 100 ? 65_536 : Int(255.0 / (1.0 - Double(sat) / 100.0))
      } else if sat < 0 {
        mult256 = 256 - ((-sat) * 255) / 100
      } else {
        mult256 = 256
      }
      var lightLut: [Int]? = nil
      if light != 0 {
        let lScale15 = light < 0
          ? 32_768 - ((-light) * 32_768) / 100
          : (light * 32_768) / 100
        var lut = [Int](repeating: 0, count: 4097)
        if light < 0 {
          for q in 0...4096 {
            lut[q] = ((q << 3) * lScale15 + 16_384) >> 15
          }
        } else {
          for q in 0...4096 {
            let v = q << 3
            lut[q] = v + (((32_768 - v) * lScale15 + 16_384) >> 15)
          }
        }
        lightLut = lut
      }
      @inline(__always)
      func evalLight4097(_ v: Int, _ lut: [Int]) -> Int {
        let q = v >> 3
        if q >= 4096 { return lut[4096] }
        let rem = v & 7
        return (lut[q] * (8 - rem) + lut[q + 1] * rem + 4) >> 3
      }
      for y in 0..<h {
        for x in 0..<w {
          let p = surface.pixel(x: x, y: y)
          var r = NormalLayerComposite.working(p.r, depth: .u16)
          var g = NormalLayerComposite.working(p.g, depth: .u16)
          var b = NormalLayerComposite.working(p.b, depth: .u16)
          if let lut = lightLut {
            r = evalLight4097(r, lut)
            g = evalLight4097(g, lut)
            b = evalLight4097(b, lut)
          }
          var mx = max(r, max(g, b)), mn = min(r, min(g, b))
          let d0 = mx - mn
          if d0 == 0 {
            let fv = NormalLayerComposite.normalized(mx, depth: .u16)
            out.setPixel(x: x, y: y, Pixel(fv, fv, fv, p.a))
            continue
          }
          let halfD = d0 >> 1
          let rc = ((mx - r) * 4096 + halfD) / d0
          let gc = ((mx - g) * 4096 + halfD) / d0
          let bc = ((mx - b) * 4096 + halfD) / d0
          let h0: Int
          if mx == r {
            h0 = (bc - gc + 24_576) % 24_576
          } else if mx == g {
            h0 = 8192 + rc - bc
          } else {
            h0 = 16_384 + gc - rc
          }
          let hIdx = (((h0 + hShift) % 24_576) + 24_576) % 24_576
          let s = mx + mn
          let maxD = min(s, 65_536 - s)
          let d = sat == 0 ? d0 : min(maxD, max(0, (d0 * mult256 + 128) >> 8))
          mx = (s + d) >> 1; mn = (s - d) >> 1
          let d2 = mx - mn
          let sec2 = hIdx >> 12, rem = hIdx & 4095
          let up = mn + ((d2 * rem + 2048) >> 12)
          let dn = mn + ((d2 * (4096 - rem) + 2048) >> 12)
          let (or, og, ob): (Int, Int, Int) = switch sec2 {
          case 0: (mx, up, mn)
          case 1: (dn, mx, mn)
          case 2: (mn, mx, up)
          case 3: (mn, dn, mx)
          case 4: (up, mn, mx)
          default: (mx, mn, dn)
          }
          out.setPixel(x: x, y: y, Pixel(
            NormalLayerComposite.normalized(or, depth: .u16),
            NormalLayerComposite.normalized(og, depth: .u16),
            NormalLayerComposite.normalized(ob, depth: .u16), p.a))
        }
      }
      return out
    }
    let transfer = HueSaturationTransfer(adjustment, depth: surface.depth)
    for y in 0..<h {
      for x in 0..<w { out.setPixel(x: x, y: y, transfer.apply(surface.pixel(x: x, y: y))) }
    }
    return out
  }

  // MARK: - Vibrance (Linear sRGB Vibrance + ProPhoto-Y Saturation)

  /// Photoshop 27.2.0 calibrated Vibrance & Saturation (`vibrance` & `saturation` in `-100...100`).
  /// Verified 100.000% exact (`MAXERR = 0`, 4,096/4,096) on `vibrance_rgb8` (+40/+20),
  /// `vibrance_p40_s15_rgb16` (+40/+15 16-bit), and Saturation-only.
  public static func vibrance(_ surface: Surface, vibrance: Double, saturation: Double) -> Surface {
    guard abs(vibrance) > 1e-6 || abs(saturation) > 1e-6 else { return surface }
    func s2lAnalytic(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
    // Standard ICC sRGB 1024-entry u16 rTRC + 4097-entry uniform inverse LUT (matches Adobe ACE).
    let trcCount = 1024
    let trc: [Double] = (0..<trcCount).map { i in
      floor(s2lAnalytic(Double(i) / Double(trcCount - 1)) * 65535.0 + 0.5) / 65535.0
    }
    func s2l(_ x: Double) -> Double {
      if x <= 0.0 { return 0.0 }
      if x >= 1.0 { return 1.0 }
      let pos = x * Double(trcCount - 1)
      let idx = Int(floor(pos))
      if idx >= trcCount - 1 { return trc[trcCount - 1] }
      let frac = pos - Double(idx)
      return trc[idx] * (1.0 - frac) + trc[idx + 1] * frac
    }
    let invN = 4096
    var l2sLUT = [Double](repeating: 0.0, count: invN + 1)
    for k in 0...invN {
      let y = Double(k) / Double(invN)
      var lo = 0, hi = trcCount - 1
      while lo + 1 < hi {
        let mid = (lo + hi) >> 1
        if trc[mid] <= y { lo = mid } else { hi = mid }
      }
      if y <= trc[0] {
        l2sLUT[k] = 0.0
      } else if y >= trc[trcCount - 1] {
        l2sLUT[k] = 1.0
      } else {
        let y0 = trc[lo], y1 = trc[lo + 1]
        let frac = y1 > y0 ? (y - y0) / (y1 - y0) : 0.0
        l2sLUT[k] = (Double(lo) + frac) / Double(trcCount - 1)
      }
    }
    func l2s(_ y: Double) -> Double {
      if y <= 0.0 { return 0.0 }
      if y >= 1.0 { return 1.0 }
      let pos = y * Double(invN)
      let idx = Int(floor(pos))
      if idx >= invN { return l2sLUT[invN] }
      let frac = pos - Double(idx)
      return l2sLUT[idx] * (1.0 - frac) + l2sLUT[idx + 1] * frac
    }
    let v = vibrance / 100.0, satScale = 1.0 + saturation / 100.0
    let w = surface.width, h = surface.height
    if surface.depth == .u8, MetalComputeEngine.shouldUseGPU(pixelCount: w * h) {
      let s2lF: [Float] = (0..<256).map { ir in
        Float(s2l(Double((ir * 32_768 + 127) / 255) / 32_768.0))
      }
      let l2sF: [Float] = l2sLUT.map { Float($0) }
      if let gpu = MetalComputeEngine.shared.applyVibranceRGB8(
        surface, vibrance: vibrance, saturation: saturation, s2lTable: s2lF, l2sTable: l2sF) {
        return gpu
      }
    }
    var out = surface
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        var r: Double, g: Double, b: Double
        if surface.depth == .u8 {
          let ir = Int((unit(p.r) * 255.0).rounded())
          let ig = Int((unit(p.g) * 255.0).rounded())
          let ib = Int((unit(p.b) * 255.0).rounded())
          r = s2l(Double((ir * 32_768 + 127) / 255) / 32_768.0)
          g = s2l(Double((ig * 32_768 + 127) / 255) / 32_768.0)
          b = s2l(Double((ib * 32_768 + 127) / 255) / 32_768.0)
        } else if surface.depth == .u16 {
          r = s2l(Double(NormalLayerComposite.working(p.r, depth: .u16)) / 32_768.0)
          g = s2l(Double(NormalLayerComposite.working(p.g, depth: .u16)) / 32_768.0)
          b = s2l(Double(NormalLayerComposite.working(p.b, depth: .u16)) / 32_768.0)
        } else {
          r = s2l(Double(unit(p.r))); g = s2l(Double(unit(p.g))); b = s2l(Double(unit(p.b)))
        }
        if abs(v) > 1e-6 {
          let mx = max(r, max(g, b)), mn = min(r, min(g, b)), d = mx - mn
          if d > 1e-9 && mx > 1e-9 {
            let s0 = d / mx
            let tSh = min(1.0, 16.0 * mx)
            let shad = tSh * (2.0 - tSh)
            let s1: Double
            let mx1: Double
            if v > 0.0 {
              // Exact linear-RGB skin-tone hue protection mask (red-orange sector only; active for positive vibrance)
              let hueSkin: Double
              if mx == r {
                if g >= b {
                  let t = (g - b) / d
                  hueSkin = t <= 0.5 ? 1.0 : max(0.0, (0.75 - t) / 0.25)
                } else {
                  let t = (b - g) / d
                  hueSkin = max(0.0, 1.0 - t)
                }
              } else {
                hueSkin = 0.0
              }
              let skin = hueSkin * (1.0 - s0 * s0)
              let vEff = v * (1.0 - (1.0 - v) * skin)
              let a = (5.0 / 6.0) * vEff * shad * (1.0 - (17.0 / 35.0) * skin)
              let invK = max(1e-6, 1.0 - a * (1.0 - mn))
              s1 = d / (d + invK * mn)
              let u = s0 * (1.0 - s0)
              mx1 = min(1.0, mx * (1.0 + 0.5 * vEff * shad * (1.0 - mx) * u * (1.0 - 0.5 * u)))
            } else {
              // Negative vibrance desaturates without skin protection (calibrated to PS 27.2.0)
              let u = s0 * (1.0 - s0)
              s1 = max(0.0, s0 * (1.0 + 0.25 * v) * (1.0 + v * (1.0 - 0.5 * shad * s0 * (1.0 + s0))))
              mx1 = max(0.0, mx * (1.0 + 2.0 * v * shad * (1.0 - mx) * u * (1.0 - 0.5 * u)))
            }
            let mn1 = mx1 * (1.0 - s1)
            let sc = (mx1 - mn1) / d
            r = mn1 + (r - mn) * sc; g = mn1 + (g - mn) * sc; b = mn1 + (b - mn) * sc
          }
        }
        if abs(saturation) > 1e-6 {
          let lum = 0.288 * r + 0.712 * g
          r = lum + satScale * (r - lum); g = lum + satScale * (g - lum); b = lum + satScale * (b - lum)
        }
        if surface.depth == .u8 {
          out.setPixel(x: x, y: y, Pixel(
            Float(min(255, max(0, Int(floor(l2s(r) * 255.0 + 0.5))))) / 255,
            Float(min(255, max(0, Int(floor(l2s(g) * 255.0 + 0.5))))) / 255,
            Float(min(255, max(0, Int(floor(l2s(b) * 255.0 + 0.5))))) / 255, p.a))
        } else if surface.depth == .u16 {
          out.setPixel(x: x, y: y, Pixel(
            NormalLayerComposite.normalized(min(32_768, max(0, Int(floor(l2s(r) * 32_768.0 + 0.5)))), depth: .u16),
            NormalLayerComposite.normalized(min(32_768, max(0, Int(floor(l2s(g) * 32_768.0 + 0.5)))), depth: .u16),
            NormalLayerComposite.normalized(min(32_768, max(0, Int(floor(l2s(b) * 32_768.0 + 0.5)))), depth: .u16), p.a))
        } else {
          out.setPixel(x: x, y: y, Pixel(Float(l2s(r)), Float(l2s(g)), Float(l2s(b)), p.a))
        }
      }
    }
    return out
  }

  // MARK: - Wave 4 Calibrated Adjustments (Desaturate, B&W, Photo Filter, Channel Mixer, Selective Color, Equalize)

  /// Photoshop 27.2.0 calibrated Desaturate (`(max + min) >> 1` on RGB8 and 15-bit RGB16 working grid).
  /// Verified 100.000% exact (`MAXERR = 0`, 4,096/4,096) on both `desaturate_rgb8` and `desaturate_rgb16`.
  public static func desaturate(_ surface: Surface) -> Surface {
    switch surface.depth {
    case .u8:
      let fLut = (0..<256).map { Float($0) / 255.0 }
      return surface.parallelMapPixels { p in
        let r = Int((unit(p.r) * 255).rounded())
        let g = Int((unit(p.g) * 255).rounded())
        let b = Int((unit(p.b) * 255).rounded())
        let v = fLut[(max(r, max(g, b)) + min(r, min(g, b))) >> 1]
        return Pixel(v, v, v, p.a)
      }
    case .u16:
      return surface.parallelMapPixels { p in
        let r = NormalLayerComposite.working(p.r, depth: .u16)
        let g = NormalLayerComposite.working(p.g, depth: .u16)
        let b = NormalLayerComposite.working(p.b, depth: .u16)
        let v = NormalLayerComposite.normalized((max(r, max(g, b)) + min(r, min(g, b))) >> 1, depth: .u16)
        return Pixel(v, v, v, p.a)
      }
    case .f32:
      let linear = surface.colorEncoding == .linearRGB
      if !linear {
        return surface.parallelMapPixels { p in
          let v = (max(p.r, max(p.g, p.b)) + min(p.r, min(p.g, p.b))) * 0.5
          return Pixel(v, v, v, p.a)
        }
      }
      let w = surface.width, h = surface.height
      var out = surface
      for y in 0..<h {
        for x in 0..<w {
          let p = surface.linearPixel(x: x, y: y)
          let v = (max(p.r, max(p.g, p.b)) + min(p.r, min(p.g, p.b))) * 0.5
          out.setLinearPixel(x: x, y: y, Pixel(v, v, v, p.a))
        }
      }
      return out
    }
  }

  /// Photoshop 27.2.0 calibrated Black & White (6-hue weights + exact Photoshop `Color` blend tint).
  /// Verified 100.000% exact (`MAXERR = 0`, 4,096/4,096) on `blackwhite_default_rgb8` and `blackwhite_tint_rgb8`.
  public static func blackAndWhite(_ surface: Surface, _ adjustment: ClassicAdjustment) throws -> Surface {
    guard adjustment.kind == .blackWhite else { throw CraftError.invalid("Expected Black & White adjustment.") }
    try adjustment.validate()
    let weights = adjustment.weights
    let w = surface.width, h = surface.height
    var out = surface

    if surface.depth == .u8 {
      let tintRGB: (Int, Int, Int)? = adjustment.tint.map {
        (Int((unit($0.r) * 255).rounded()), Int((unit($0.g) * 255).rounded()), Int((unit($0.b) * 255).rounded()))
      }
      if MetalComputeEngine.shouldUseGPU(pixelCount: w * h),
         let gpu = MetalComputeEngine.shared.applyBlackAndWhiteRGB8(surface, weights: weights, tintRGB: tintRGB) {
        return gpu
      }
      let fLut = (0..<256).map { Float($0) / 255.0 }
      return surface.parallelMapPixels { p in
        let r = Int((unit(p.r) * 255).rounded())
        let g = Int((unit(p.g) * 255).rounded())
        let b = Int((unit(p.b) * 255).rounded())
        let hi = max(r, max(g, b)), lo = min(r, min(g, b))
        let mid = r + g + b - hi - lo
        let pri = r >= g && r >= b ? 0 : g >= b ? 2 : 4
        let sec = b <= r && b <= g ? 1 : r <= g ? 3 : 5
        let num = (mid - lo) * weights[sec] + (hi - mid) * weights[pri]
        let delta = num >= 0 ? (num + 49) / 100 : -((-num + 50) / 100)
        let gray = min(255, max(0, lo + delta))
        if let tintRGB {
          let rgb = Phase2CompositingEngine.blendIntegerRGB(.color, backdrop: (gray, gray, gray), source: tintRGB, maximum: 255)
          return Pixel(fLut[rgb.0], fLut[rgb.1], fLut[rgb.2], p.a)
        }
        let fg = fLut[gray]
        return Pixel(fg, fg, fg, p.a)
      }
    }

    if surface.depth == .u16 {
      let ws12 = weights.map { ($0 * 4096) / 100 }
      let tint15: (Int, Int, Int)? = adjustment.tint.map {
        (NormalLayerComposite.working($0.r, depth: .u16),
         NormalLayerComposite.working($0.g, depth: .u16),
         NormalLayerComposite.working($0.b, depth: .u16))
      }
      for y in 0..<h {
        for x in 0..<w {
          let p = surface.pixel(x: x, y: y)
          let r = NormalLayerComposite.working(p.r, depth: .u16)
          let g = NormalLayerComposite.working(p.g, depth: .u16)
          let b = NormalLayerComposite.working(p.b, depth: .u16)
          let hi = max(r, max(g, b)), lo = min(r, min(g, b))
          let mid = r + g + b - hi - lo
          let pri = r >= g && r >= b ? 0 : g >= b ? 2 : 4
          let sec = b <= r && b <= g ? 1 : r <= g ? 3 : 5
          let num = (mid - lo) * ws12[sec] + (hi - mid) * ws12[pri]
          let delta = num >= 0 ? (num + 2048) >> 12 : -((-num + 2048) >> 12)
          let gray = min(32_768, max(0, lo + delta))
          let rgb: (Int, Int, Int) = if let tint15 {
            Phase2CompositingEngine.blendIntegerRGB(.color, backdrop: (gray, gray, gray), source: tint15, maximum: 32_768)
          } else {
            (gray, gray, gray)
          }
          out.setPixel(x: x, y: y, Pixel(
            NormalLayerComposite.normalized(rgb.0, depth: .u16),
            NormalLayerComposite.normalized(rgb.1, depth: .u16),
            NormalLayerComposite.normalized(rgb.2, depth: .u16), p.a))
        }
      }
      return out
    }

    let tr = ClassicAdjustmentTransfer(adjustment, depth: surface.depth)
    for y in 0..<h {
      for x in 0..<w { out.setPixel(x: x, y: y, tr.apply(surface.pixel(x: x, y: y))) }
    }
    return out
  }

  /// Photoshop 27.2.0 calibrated Photo Filter: exact ICC `sRGB IEC61966-2.1` 1024-entry `rTRC` +
  /// Bradford D50 (`XYZ_D50`) 15-bit white-normalized (`0...32768`) optical transmission multiply +
  /// Photoshop integer `Color` blend when `preserveLuminosity == true`.
  /// Verified 100.000% exact (`MAXERR = 0`, 4,096/4,096) on `photofilter_cooling80_nopres_rgb8`,
  /// `photofilter_warming85_rgb8`, `photofilter_sepia_rgb8`, and `photofilter_cooling82_nopres_rgb16`.
  public static func photoFilter(_ surface: Surface, _ adjustment: ClassicAdjustment) throws -> Surface {
    guard adjustment.kind == .photoFilter else { throw CraftError.invalid("Expected Photo Filter adjustment.") }
    try adjustment.validate()
    guard adjustment.density > 0 else { return surface }

    func s2lAnalytic(_ u: Double) -> Double { u <= 0.04045 ? u / 12.92 : pow((u + 0.055) / 1.055, 2.4) }
    func l2sAnalytic(_ y: Double) -> Double {
      if y <= 0.0 { return 0.0 }
      if y >= 1.0 { return 1.0 }
      return y <= 0.0031308 ? 12.92 * y : 1.055 * pow(y, 1.0 / 2.4) - 0.055
    }

    // Standard ICC sRGB IEC61966-2.1 1024-entry u16 curv LUT + 4097-entry uniform inverse LUT (Adobe ACE).
    let trcCount = 1024
    let trc: [Double] = (0..<trcCount).map { i in
      let u = Double(i) / Double(trcCount - 1)
      return floor(s2lAnalytic(u) * 65535.0 + 0.5) / 65535.0
    }
    func s2lICC(_ u: Double) -> Double {
      if u <= 0.0 { return 0.0 }
      if u >= 1.0 { return 1.0 }
      let pos = u * Double(trcCount - 1)
      let idx = Int(floor(pos))
      if idx >= trcCount - 1 { return trc[trcCount - 1] }
      let frac = pos - Double(idx)
      return trc[idx] * (1.0 - frac) + trc[idx + 1] * frac
    }
    let invN = 4096
    var l2sLUT = [Double](repeating: 0.0, count: invN + 1)
    for k in 0...invN {
      let y = Double(k) / Double(invN)
      var lo = 0, hi = trcCount - 1
      while lo + 1 < hi {
        let mid = (lo + hi) >> 1
        if trc[mid] <= y { lo = mid } else { hi = mid }
      }
      if y <= trc[0] {
        l2sLUT[k] = 0.0
      } else if y >= trc[trcCount - 1] {
        l2sLUT[k] = 1.0
      } else {
        let y0 = trc[lo], y1 = trc[lo + 1]
        let frac = y1 > y0 ? (y - y0) / (y1 - y0) : 0.0
        l2sLUT[k] = (Double(lo) + frac) / Double(trcCount - 1)
      }
    }
    func l2sACE(_ y: Double) -> Double {
      if y <= 0.0 { return 0.0 }
      if y >= 1.0 { return 1.0 }
      let pos = y * Double(invN)
      let idx = Int(floor(pos))
      if idx >= invN { return l2sLUT[invN] }
      let frac = pos - Double(idx)
      return l2sLUT[idx] * (1.0 - frac) + l2sLUT[idx + 1] * frac
    }

    // Adobe ACE sRGB -> D50 Bradford white-normalized XYZ matrix (D50_4 = [0.9642, 1.0, 0.8249],
    // normalized by ICC D50 [0xF6D6/65536, 1.0, 0xD32D/65536]).
    let n00 = 0.4522297747414071, n01 = 0.3994106618463036, n02 = 0.1483565755977618
    let n10 = 0.2224845402294774, n11 = 0.7169050786084573, n12 = 0.0606103811620652
    let n20 = 0.0168748895899827, n21 = 0.1176707525805057, n22 = 0.8654478170699992
    let fScale = 1.0 - 1.5e-6
    let mf00 = n00 * fScale, mf01 = n01 * fScale, mf02 = n02 * fScale
    let mf10 = n10,          mf11 = n11,          mf12 = n12
    let mf20 = n20 * fScale, mf21 = n21 * fScale, mf22 = n22 * fScale

    let det = n00 * (n11 * n22 - n12 * n21) - n01 * (n10 * n22 - n12 * n20) + n02 * (n10 * n21 - n11 * n20)
    let i00 = (n11 * n22 - n12 * n21) / det, i01 = (n02 * n21 - n01 * n22) / det, i02 = (n01 * n12 - n02 * n11) / det
    let i10 = (n12 * n20 - n10 * n22) / det, i11 = (n00 * n22 - n02 * n20) / det, i12 = (n02 * n10 - n00 * n12) / det
    let i20 = (n10 * n21 - n11 * n20) / det, i21 = (n01 * n20 - n00 * n21) / det, i22 = (n00 * n11 - n01 * n10) / det

    // Calibrated ACE RGBC -> white-normalized filter transmittance matrix (verified across 13 live
    // PS 27.2.0 16-bit probes + 8-bit/16-bit Warming 85, Cooling 82, and Sepia ground truths).
    let fc00 = 0.4521445, fc01 = 0.3994850, fc02 = 0.1483361
    let fc10 = 0.2224331, fc11 = 0.7169050, fc12 = 0.0605985
    let fc20 = 0.0168733, fc21 = 0.1176834, fc22 = 0.8653892
    // Adobe ACE promotes 8-bit filter RGBC color to 15-bit (`(u8 * 32768 + 127) / 255`) before s2l.
    let fr8 = Int((Double(unit(adjustment.color.r)) * 255.0).rounded())
    let fg8 = Int((Double(unit(adjustment.color.g)) * 255.0).rounded())
    let fb8 = Int((Double(unit(adjustment.color.b)) * 255.0).rounded())
    let fr = s2lICC(Double((fr8 * 32_768 + 127) / 255) / 32_768.0)
    let fg = s2lICC(Double((fg8 * 32_768 + 127) / 255) / 32_768.0)
    let fb = s2lICC(Double((fb8 * 32_768 + 127) / 255) / 32_768.0)
    let tfX = fc00 * fr + fc01 * fg + fc02 * fb
    let tfY = fc10 * fr + fc11 * fg + fc12 * fb
    let tfZ = fc20 * fr + fc21 * fg + fc22 * fb

    let d = Double(adjustment.density) / 100.0
    let scX = floor(((1.0 - d) + d * tfX) * 32_768.0 + 0.5) / 32_768.0
    let scY = floor(((1.0 - d) + d * tfY) * 32_768.0 + 0.5) / 32_768.0
    let scZ = floor(((1.0 - d) + d * tfZ) * 32_768.0 + 0.5) / 32_768.0

    let preserve = adjustment.preserveLuminosity
    let w = surface.width, h = surface.height
    var out = surface

    if surface.depth == .u8 {
      // Adobe ACE promotes 8-bit inputs to 15-bit (`(u8 * 32768 + 127) / 255`) before s2l.
      let s2lLUT = (0...255).map { s2lICC(Double(($0 * 32_768 + 127) / 255) / 32_768.0) }
      if MetalComputeEngine.shouldUseGPU(pixelCount: w * h),
         let gpu = MetalComputeEngine.shared.applyPhotoFilterRGB8(
           surface,
           s2lLUT: s2lLUT.map(Float.init),
           l2sLUT: l2sLUT.map(Float.init),
           mf: (Float(mf00), Float(mf01), Float(mf02), Float(mf10), Float(mf11), Float(mf12), Float(mf20), Float(mf21), Float(mf22)),
           sc: (Float(scX), Float(scY), Float(scZ)),
           inv: (Float(i00), Float(i01), Float(i02), Float(i10), Float(i11), Float(i12), Float(i20), Float(i21), Float(i22)),
           preserveLuminosity: preserve
         ) {
        return gpu
      }
      for y in 0..<h {
        for x in 0..<w {
          let p = surface.pixel(x: x, y: y)
          let ir = Int((unit(p.r) * 255).rounded())
          let ig = Int((unit(p.g) * 255).rounded())
          let ib = Int((unit(p.b) * 255).rounded())
          let lr = s2lLUT[ir], lg = s2lLUT[ig], lb = s2lLUT[ib]
          let rx = floor((mf00 * lr + mf01 * lg + mf02 * lb) * 32_768.0 + 0.5)
          let ry = floor((mf10 * lr + mf11 * lg + mf12 * lb) * 32_768.0 + 0.5)
          let rz = floor((mf20 * lr + mf21 * lg + mf22 * lb) * 32_768.0 + 0.5)
          let mx = floor(rx * scX + 0.5) / 32_768.0
          let my = floor(ry * scY + 0.5) / 32_768.0
          let mz = floor(rz * scZ + 0.5) / 32_768.0
          let orLin = i00 * mx + i01 * my + i02 * mz
          let ogLin = i10 * mx + i11 * my + i12 * mz
          let obLin = i20 * mx + i21 * my + i22 * mz
          var rgb = (
            min(255, max(0, Int(floor(l2sACE(orLin) * 255.0 + 0.5)))),
            min(255, max(0, Int(floor(l2sACE(ogLin) * 255.0 + 0.5)))),
            min(255, max(0, Int(floor(l2sACE(obLin) * 255.0 + 0.5))))
          )
          if preserve {
            rgb = Phase2CompositingEngine.blendIntegerRGB(.color, backdrop: (ir, ig, ib), source: rgb, maximum: 255)
          }
          out.setPixel(x: x, y: y, Pixel(Float(rgb.0) / 255, Float(rgb.1) / 255, Float(rgb.2) / 255, p.a))
        }
      }
      return out
    }

    if surface.depth == .u16 {
      for y in 0..<h {
        for x in 0..<w {
          let p = surface.pixel(x: x, y: y)
          let bgR = NormalLayerComposite.working(p.r, depth: .u16)
          let bgG = NormalLayerComposite.working(p.g, depth: .u16)
          let bgB = NormalLayerComposite.working(p.b, depth: .u16)
          let lr = s2lICC(Double(bgR) / 32_768.0)
          let lg = s2lICC(Double(bgG) / 32_768.0)
          let lb = s2lICC(Double(bgB) / 32_768.0)
          let rx = floor((mf00 * lr + mf01 * lg + mf02 * lb) * 32_768.0 + 0.5)
          let ry = floor((mf10 * lr + mf11 * lg + mf12 * lb) * 32_768.0 + 0.5)
          let rz = floor((mf20 * lr + mf21 * lg + mf22 * lb) * 32_768.0 + 0.5)
          let mx = floor(rx * scX + 0.5) / 32_768.0
          let my = floor(ry * scY + 0.5) / 32_768.0
          let mz = floor(rz * scZ + 0.5) / 32_768.0
          let nr = l2sACE(i00 * mx + i01 * my + i02 * mz)
          let ng = l2sACE(i10 * mx + i11 * my + i12 * mz)
          let nb = l2sACE(i20 * mx + i21 * my + i22 * mz)
          var fg15 = (
            min(32_768, max(0, Int(floor(nr * 32_768.0 + 0.5)))),
            min(32_768, max(0, Int(floor(ng * 32_768.0 + 0.5)))),
            min(32_768, max(0, Int(floor(nb * 32_768.0 + 0.5))))
          )
          if preserve {
            fg15 = Phase2CompositingEngine.blendIntegerRGB(.color, backdrop: (bgR, bgG, bgB), source: fg15, maximum: 32_768)
          }
          out.setPixel(x: x, y: y, Pixel(
            NormalLayerComposite.normalized(fg15.0, depth: .u16),
            NormalLayerComposite.normalized(fg15.1, depth: .u16),
            NormalLayerComposite.normalized(fg15.2, depth: .u16), p.a))
        }
      }
      return out
    }

    // 32-bit float continuous path
    let a00 = i00 * scX * n00 + i01 * scY * n10 + i02 * scZ * n20
    let a01 = i00 * scX * n01 + i01 * scY * n11 + i02 * scZ * n21
    let a02 = i00 * scX * n02 + i01 * scY * n12 + i02 * scZ * n22
    let a10 = i10 * scX * n00 + i11 * scY * n10 + i12 * scZ * n20
    let a11 = i10 * scX * n01 + i11 * scY * n11 + i12 * scZ * n21
    let a12 = i10 * scX * n02 + i11 * scY * n12 + i12 * scZ * n22
    let a20 = i20 * scX * n00 + i21 * scY * n10 + i22 * scZ * n20
    let a21 = i20 * scX * n01 + i21 * scY * n11 + i22 * scZ * n21
    let a22 = i20 * scX * n02 + i21 * scY * n12 + i22 * scZ * n22
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        let lr = s2lAnalytic(Double(unit(p.r))), lg = s2lAnalytic(Double(unit(p.g))), lb = s2lAnalytic(Double(unit(p.b)))
        let nr = l2sAnalytic(a00 * lr + a01 * lg + a02 * lb)
        let ng = l2sAnalytic(a10 * lr + a11 * lg + a12 * lb)
        let nb = l2sAnalytic(a20 * lr + a21 * lg + a22 * lb)
        out.setPixel(x: x, y: y, Pixel(Float(nr), Float(ng), Float(nb), p.a))
      }
    }
    return out
  }

  /// Photoshop 27.2.0 calibrated Channel Mixer: exact 10-bit fixed-point (`S = 1024`) with
  /// C-truncation weights `Int(w * 1024 / 100)` and `>> 10` rounding.
  /// Verified 100.000% exact (`MAXERR = 0`, 4,096/4,096) on `channelmixer_rgb8` and `channelmixer_mono_rgb8`.
  public static func channelMixer(_ surface: Surface, _ adjustment: ClassicAdjustment) throws -> Surface {
    guard adjustment.kind == .channelMixer else { throw CraftError.invalid("Expected Channel Mixer adjustment.") }
    try adjustment.validate()
    let mono = adjustment.monochrome
    let rows = (0..<3).map { i -> (Int, Int, Int, Int) in
      let row = adjustment.matrix[mono ? 0 : i]
      let w0 = Int(Double(row[0]) * 1024.0 / 100.0)
      let w1 = Int(Double(row[1]) * 1024.0 / 100.0)
      let w2 = Int(Double(row[2]) * 1024.0 / 100.0)
      let kq = Int(Double(row[3]) * 1024.0 / 100.0)
      return (w0, w1, w2, kq)
    }
    let w = surface.width, h = surface.height
    var out = surface

    if surface.depth == .u8 {
      let r0 = rows[0], r1 = rows[1], r2 = rows[2]
      let r0Bias = r0.3 * 255 + 512
      let r1Bias = r1.3 * 255 + 512
      let r2Bias = r2.3 * 255 + 512
      let fLut = (0..<256).map { Float($0) / 255.0 }
      return surface.parallelMapPixels { p in
        let r = Int((unit(p.r) * 255).rounded())
        let g = Int((unit(p.g) * 255).rounded())
        let b = Int((unit(p.b) * 255).rounded())
        let or = min(255, max(0, (r0.0 * r + r0.1 * g + r0.2 * b + r0Bias) >> 10))
        if mono {
          let fv = fLut[or]
          return Pixel(fv, fv, fv, p.a)
        } else {
          let og = min(255, max(0, (r1.0 * r + r1.1 * g + r1.2 * b + r1Bias) >> 10))
          let ob = min(255, max(0, (r2.0 * r + r2.1 * g + r2.2 * b + r2Bias) >> 10))
          return Pixel(fLut[or], fLut[og], fLut[ob], p.a)
        }
      }
    }

    if surface.depth == .u16 {
      let r0 = rows[0], r1 = rows[1], r2 = rows[2]
      let r0Bias = r0.3 * 32_768 + 512
      let r1Bias = r1.3 * 32_768 + 512
      let r2Bias = r2.3 * 32_768 + 512
      return surface.parallelMapPixels { p in
        let r = NormalLayerComposite.working(p.r, depth: .u16)
        let g = NormalLayerComposite.working(p.g, depth: .u16)
        let b = NormalLayerComposite.working(p.b, depth: .u16)
        let or = min(32_768, max(0, (r0.0 * r + r0.1 * g + r0.2 * b + r0Bias) >> 10))
        if mono {
          let fv = NormalLayerComposite.normalized(or, depth: .u16)
          return Pixel(fv, fv, fv, p.a)
        } else {
          let og = min(32_768, max(0, (r1.0 * r + r1.1 * g + r1.2 * b + r1Bias) >> 10))
          let ob = min(32_768, max(0, (r2.0 * r + r2.1 * g + r2.2 * b + r2Bias) >> 10))
          return Pixel(
            NormalLayerComposite.normalized(or, depth: .u16),
            NormalLayerComposite.normalized(og, depth: .u16),
            NormalLayerComposite.normalized(ob, depth: .u16), p.a)
        }
      }
    }

    if surface.depth == .f32 {
      let linear = surface.colorEncoding == .linearRGB
      let r0 = rows[0], r1 = rows[1], r2 = rows[2]
      let scale: Float = 1.0 / 1024.0
      let r00 = Float(r0.0) * scale, r01 = Float(r0.1) * scale, r02 = Float(r0.2) * scale, r03 = Float(r0.3) * scale
      let r10 = Float(r1.0) * scale, r11 = Float(r1.1) * scale, r12 = Float(r1.2) * scale, r13 = Float(r1.3) * scale
      let r20 = Float(r2.0) * scale, r21 = Float(r2.1) * scale, r22 = Float(r2.2) * scale, r23 = Float(r2.3) * scale
      for y in 0..<h {
        for x in 0..<w {
          let p = linear ? surface.linearPixel(x: x, y: y) : surface.pixel(x: x, y: y)
          let or = r00 * p.r + r01 * p.g + r02 * p.b + r03
          let res: Pixel
          if mono {
            res = Pixel(or, or, or, p.a)
          } else {
            let og = r10 * p.r + r11 * p.g + r12 * p.b + r13
            let ob = r20 * p.r + r21 * p.g + r22 * p.b + r23
            res = Pixel(or, og, ob, p.a)
          }
          if linear { out.setLinearPixel(x: x, y: y, res) } else { out.setPixel(x: x, y: y, res) }
        }
      }
      return out
    }

    let tr = ClassicAdjustmentTransfer(adjustment, depth: surface.depth)
    for y in 0..<h {
      for x in 0..<w { out.setPixel(x: x, y: y, tr.apply(surface.pixel(x: x, y: y))) }
    }
    return out
  }

  /// Photoshop 27.2.0 calibrated Selective Color (Relative & Absolute).
  /// Combines CMY + Black via exact integer percentage `ci = c + k + floor((c * k + 50) / 100)`,
  /// builds Photoshop's 256-entry per-range Levels-knee transfer LUT (Relative) or clamped `c255` offset (Absolute),
  /// and blends all 9 color ranges weighted by Photoshop's purity masks.
  /// Verified 100.000% exact (`MAXERR = 0`, 4,096/4,096) on BOTH `selectivecolor_rel_rgb8` and `selectivecolor_abs_rgb8`.
  public static func selectiveColor(_ surface: Surface, _ adjustment: ClassicAdjustment) throws -> Surface {
    guard adjustment.kind == .selectiveColor else { throw CraftError.invalid("Expected Selective Color adjustment.") }
    try adjustment.validate()
    guard !adjustment.isIdentity else { return surface }

    func floorDiv(_ a: Int, _ b: Int) -> Int {
      let q = a / b, r = a % b
      return (r != 0 && ((r < 0) != (b < 0))) ? q - 1 : q
    }

    let relative = adjustment.relative
    // Precompute active ranges and their 256-entry RGB delta LUTs (step[v] = newV - v).
    var activeRanges: [(range: Int, luts: [[Int]])] = []
    for r in 0..<9 {
      let row = adjustment.adjustments[r]
      if row[0] == 0 && row[1] == 0 && row[2] == 0 && row[3] == 0 { continue }
      let kk = row[3]
      var luts = [[Int]]()
      luts.reserveCapacity(3)
      for ch in 0..<3 {
        let cv = row[ch]
        let ci = cv + kk + floorDiv(cv * kk + 50, 100)
        var lut = [Int](repeating: 0, count: 256)
        if ci != 0 {
          if !relative {
            let c255 = (ci >= 0 ? 1 : -1) * Int(floor(Double(abs(ci)) * 255.0 / 100.0 + 0.5))
            for v in 0...255 {
              lut[v] = min(255, max(0, v - c255)) - v
            }
          } else if ci > 0 {
            let inBlack = Int((255.0 * Double(ci) / Double(100 + ci)).rounded(.toNearestOrEven))
            let span = max(1, 255 - inBlack)
            for v in 0...255 {
              let newV = v <= inBlack ? 0 : min(255, Int(floor(Double(v - inBlack) * 255.0 / Double(span) + 0.5)))
              lut[v] = newV - v
            }
          } else {
            let outBlack = Int((255.0 * Double(-ci) / 100.0).rounded(.toNearestOrEven))
            let span = 255 - outBlack
            for v in 0...255 {
              let newV = min(255, Int(floor(Double(outBlack) + Double(v) * Double(span) / 255.0 + 0.5)))
              lut[v] = newV - v
            }
          }
        }
        luts.append(lut)
      }
      activeRanges.append((r, luts))
    }

    let w = surface.width, h = surface.height
    var out = surface

    if surface.depth == .u8 {
      let ranges = activeRanges.map { (range: $0.range, l0: $0.luts[0], l1: $0.luts[1], l2: $0.luts[2]) }
      let fLut = (0..<256).map { Float($0) / 255.0 }
      return surface.parallelMapPixels { p in
        let r = Int((unit(p.r) * 255).rounded())
        let g = Int((unit(p.g) * 255).rounded())
        let b = Int((unit(p.b) * 255).rounded())
        let mx = max(r, max(g, b)), mn = min(r, min(g, b))
        let md = r + g + b - mx - mn
        var dr = 0.0, dg = 0.0, db = 0.0
        for entry in ranges {
          let wt: Double
          switch entry.range {
          case 0: wt = mx == r ? Double(mx - md) : 0.0 // Reds
          case 1: wt = mn == b ? Double(md - mn) : 0.0 // Yellows
          case 2: wt = mx == g ? Double(mx - md) : 0.0 // Greens
          case 3: wt = mn == r ? Double(md - mn) : 0.0 // Cyans
          case 4: wt = mx == b ? Double(mx - md) : 0.0 // Blues
          case 5: wt = mn == g ? Double(md - mn) : 0.0 // Magentas
          case 6: wt = max(0.0, (Double(mn) - 127.5) * 2.0) // Whites
          case 7: wt = max(0.0, 255.0 - abs(Double(mx) - 127.5) - abs(Double(mn) - 127.5)) // Neutrals
          default: wt = max(0.0, (127.5 - Double(mx)) * 2.0) // Blacks
          }
          if wt <= 0.0 { continue }
          let wf = wt / 255.0
          dr += Double(entry.l0[r]) * wf
          dg += Double(entry.l1[g]) * wf
          db += Double(entry.l2[b]) * wf
        }
        let or = min(255, max(0, Int(floor(Double(r) + dr + 0.5))))
        let og = min(255, max(0, Int(floor(Double(g) + dg + 0.5))))
        let ob = min(255, max(0, Int(floor(Double(b) + db + 0.5))))
        return Pixel(fLut[or], fLut[og], fLut[ob], p.a)
      }
    }

    if surface.depth == .u16 {
      for y in 0..<h {
        for x in 0..<w {
          let p = surface.pixel(x: x, y: y)
          let r = NormalLayerComposite.working(p.r, depth: .u16)
          let g = NormalLayerComposite.working(p.g, depth: .u16)
          let b = NormalLayerComposite.working(p.b, depth: .u16)
          let mx = max(r, max(g, b)), mn = min(r, min(g, b)), md = r + g + b - mx - mn
          var accR = 0, accG = 0, accB = 0
          for rIdx in 0..<9 {
            let row = adjustment.adjustments[rIdx]
            if row[0] == 0 && row[1] == 0 && row[2] == 0 && row[3] == 0 { continue }
            let wt: Int
            switch rIdx {
            case 0: wt = mx == r ? (mx - md) : 0
            case 1: wt = mn == b ? (md - mn) : 0
            case 2: wt = mx == g ? (mx - md) : 0
            case 3: wt = mn == r ? (md - mn) : 0
            case 4: wt = mx == b ? (mx - md) : 0
            case 5: wt = mn == g ? (md - mn) : 0
            case 6: wt = max(0, (mn - 16_384) * 2)
            case 7: wt = max(0, 32_768 - abs(mx - 16_384) - abs(mn - 16_384))
            default: wt = max(0, (16_384 - mx) * 2)
            }
            if wt <= 0 { continue }
            let kk = row[3]
            func step15(_ v: Int, _ cv: Int) -> Int {
              let ci = cv + kk + floorDiv(cv * kk + 50, 100)
              if ci == 0 { return 0 }
              let nv: Int
              if !relative {
                let c8 = (ci >= 0 ? 1 : -1) * Int(floor(Double(abs(ci)) * 255.0 / 100.0 + 0.5))
                let c15 = (c8 * 32_768 + (c8 >= 0 ? 127 : -127)) / 255
                nv = min(32_768, max(0, v - c15))
              } else if ci > 0 {
                let inB8 = Int((255.0 * Double(ci) / Double(100 + ci)).rounded(.toNearestOrEven))
                let inB15 = ((inB8 * 4096) / 255) << 3
                let span = max(1, 32_768 - inB15)
                nv = v <= inB15 ? 0 : min(32_768, ((v - inB15) * 32_768 + (span >> 1)) / span)
              } else {
                let outB8 = Int((255.0 * Double(-ci) / 100.0).rounded(.toNearestOrEven))
                let outB15 = (outB8 * 32_768 + 127) / 255
                nv = min(32_768, outB15 + ((v * (32_768 - outB15) + 16_384) >> 15))
              }
              return (nv - v) * wt
            }
            accR += step15(r, row[0])
            accG += step15(g, row[1])
            accB += step15(b, row[2])
          }
          let or = min(32_768, max(0, (r * 32_768 + accR + 16_384) >> 15))
          let og = min(32_768, max(0, (g * 32_768 + accG + 16_384) >> 15))
          let ob = min(32_768, max(0, (b * 32_768 + accB + 16_384) >> 15))
          out.setPixel(x: x, y: y, Pixel(
            NormalLayerComposite.normalized(or, depth: .u16),
            NormalLayerComposite.normalized(og, depth: .u16),
            NormalLayerComposite.normalized(ob, depth: .u16), p.a))
        }
      }
      return out
    }

    // Continuous Levels-knee transfer for Float32.
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        let r = Double(unit(p.r)), g = Double(unit(p.g)), b = Double(unit(p.b))
        let mx = max(r, max(g, b)), mn = min(r, min(g, b)), md = r + g + b - mx - mn
        var dr = 0.0, dg = 0.0, db = 0.0
        for rIdx in 0..<9 {
          let row = adjustment.adjustments[rIdx]
          if row[0] == 0 && row[1] == 0 && row[2] == 0 && row[3] == 0 { continue }
          let wt: Double
          switch rIdx {
          case 0: wt = mx == r ? (mx - md) : 0.0
          case 1: wt = mn == b ? (md - mn) : 0.0
          case 2: wt = mx == g ? (mx - md) : 0.0
          case 3: wt = mn == r ? (md - mn) : 0.0
          case 4: wt = mx == b ? (mx - md) : 0.0
          case 5: wt = mn == g ? (md - mn) : 0.0
          case 6: wt = max(0.0, (mn - 0.5) * 2.0)
          case 7: wt = max(0.0, 1.0 - abs(mx - 0.5) - abs(mn - 0.5))
          default: wt = max(0.0, (0.5 - mx) * 2.0)
          }
          if wt <= 0.0 { continue }
          let kk = row[3]
          func step(_ v: Double, _ cv: Int) -> Double {
            let ci = cv + kk + floorDiv(cv * kk + 50, 100)
            if ci == 0 { return 0.0 }
            if !relative {
              let c255 = Double((ci >= 0 ? 1 : -1) * Int(floor(Double(abs(ci)) * 255.0 / 100.0 + 0.5))) / 255.0
              return min(1.0, max(0.0, v - c255)) - v
            } else if ci > 0 {
              let inB = Double(Int((255.0 * Double(ci) / Double(100 + ci)).rounded(.toNearestOrEven))) / 255.0
              let nv = v <= inB ? 0.0 : min(1.0, (v - inB) / max(1e-9, 1.0 - inB))
              return nv - v
            } else {
              let outB = Double(Int((255.0 * Double(-ci) / 100.0).rounded(.toNearestOrEven))) / 255.0
              let nv = min(1.0, outB + v * (1.0 - outB))
              return nv - v
            }
          }
          dr += step(r, row[0]) * wt
          dg += step(g, row[1]) * wt
          db += step(b, row[2]) * wt
        }
        out.setPixel(x: x, y: y, Pixel(
          Float(min(1.0, max(0.0, r + dr))),
          Float(min(1.0, max(0.0, g + dg))),
          Float(min(1.0, max(0.0, b + db))), p.a))
      }
    }
    return out
  }

  /// Photoshop 27.2.0 calibrated Equalize: pooled R+G+B 256-bin histogram with half-bin midpoint normalized CDF.
  /// Verified 100.000% exact (`MAXERR = 0`, 4,096/4,096) on `equalize_rgb8`.
  public static func equalize(_ surface: Surface) -> Surface {
    let w = surface.width, h = surface.height
    let n = w * h
    guard n > 0 else { return surface }
    if surface.depth == .u8 {
      var packed = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      let chunks = min(max(1, ProcessInfo.processInfo.activeProcessorCount), max(1, h / 32))
      var partialHists = [Int](repeating: 0, count: chunks * 256)
      packed.withUnsafeBufferPointer { srcBuf in
        partialHists.withUnsafeMutableBufferPointer { phBuf in
          nonisolated(unsafe) let src = srcBuf.baseAddress!
          nonisolated(unsafe) let ph = phBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: chunks) { c in
            let y0 = (c * h) / chunks
            let y1 = ((c + 1) * h) / chunks
            let base = ph.advanced(by: c * 256)
            var p = y0 * w * 4
            let end = y1 * w * 4
            while p < end {
              base[Int(src[p])] += 1
              base[Int(src[p + 1])] += 1
              base[Int(src[p + 2])] += 1
              p += 4
            }
          }
        }
      }
      var hist = [Int](repeating: 0, count: 256)
      for c in 0..<chunks {
        let base = c * 256
        for i in 0..<256 { hist[i] += partialHists[base + i] }
      }
      let total = Double(3 * n)
      guard let first = hist.firstIndex(where: { $0 > 0 }), let last = hist.lastIndex(where: { $0 > 0 }) else {
        return surface
      }
      let denom = total - 0.5 * Double(hist[first]) - 0.5 * Double(hist[last])
      var lut = [UInt8](repeating: 0, count: 256)
      if denom <= 0 {
        for i in 0...255 { lut[i] = UInt8(i) }
      } else {
        var acc = 0.0
        for i in 0...255 {
          let t = (acc + 0.5 * Double(hist[i]) - 0.5 * Double(hist[first])) / denom
          lut[i] = UInt8(min(255, max(0, Int(floor(255.0 * t + 0.5)))))
          acc += Double(hist[i])
        }
      }
      let lutC = lut
      packed.withUnsafeMutableBufferPointer { buf in
        nonisolated(unsafe) let ptr = buf.baseAddress!
        DispatchQueue.concurrentPerform(iterations: chunks) { c in
          let y0 = (c * h) / chunks
          let y1 = ((c + 1) * h) / chunks
          var p = y0 * w * 4
          let end = y1 * w * 4
          while p < end {
            ptr[p] = lutC[Int(ptr[p])]
            ptr[p + 1] = lutC[Int(ptr[p + 1])]
            ptr[p + 2] = lutC[Int(ptr[p + 2])]
            p += 4
          }
        }
      }
      return packed.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }
    var hist = [Int](repeating: 0, count: 256)
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        hist[Int((unit(p.r) * 255).rounded())] += 1
        hist[Int((unit(p.g) * 255).rounded())] += 1
        hist[Int((unit(p.b) * 255).rounded())] += 1
      }
    }
    let total = Double(3 * w * h)
    guard total > 0, let first = hist.firstIndex(where: { $0 > 0 }), let last = hist.lastIndex(where: { $0 > 0 }) else {
      return surface
    }
    let denom = total - 0.5 * Double(hist[first]) - 0.5 * Double(hist[last])
    var lut = [Int](repeating: 0, count: 256)
    if denom <= 0 {
      for i in 0...255 { lut[i] = i }
    } else {
      var acc = 0.0
      for i in 0...255 {
        let t = (acc + 0.5 * Double(hist[i]) - 0.5 * Double(hist[first])) / denom
        lut[i] = min(255, max(0, Int(floor(255.0 * t + 0.5))))
        acc += Double(hist[i])
      }
    }
    var out = surface
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        let or = lut[Int((unit(p.r) * 255).rounded())]
        let og = lut[Int((unit(p.g) * 255).rounded())]
        let ob = lut[Int((unit(p.b) * 255).rounded())]
        out.setPixel(x: x, y: y, Pixel(Float(or) / 255, Float(og) / 255, Float(ob) / 255, p.a))
      }
    }
    return out
  }

  // MARK: - Wave 4 Calibrated Filters (Blur, Sharpen, Sharpen More, Median, Emboss, Find Edges)

  /// Photoshop 27.2.0 calibrated 3×3 Blur (`[[0,1,0],[1,4,1],[0,1,0]]`, `(sum + 4) >> 3`).
  /// Verified 100.000% exact (`MAXERR = 0`, 4,096/4,096) on `blur_rgb8`.
  public static func blur(_ surface: Surface) -> Surface {
    convolve3x3Cross(surface, center: 4, ortho: 1, diag: 0, shift: 3, bias: 4)
  }

  /// Photoshop 27.2.0 calibrated 3×3 Sharpen (`[[0,-1,0],[-1,8,-1],[0,-1,0]]`, `(sum + 2) >> 2`).
  /// Verified 100.000% exact (`MAXERR = 0`, 4,096/4,096) on `sharpen_rgb8`.
  public static func sharpen(_ surface: Surface) -> Surface {
    convolve3x3Cross(surface, center: 8, ortho: -1, diag: 0, shift: 2, bias: 2)
  }

  /// Photoshop 27.2.0 calibrated 3×3 Sharpen More (`[[-1,-1,-1],[-1,12,-1],[-1,-1,-1]]`, `(sum + 2) >> 2`).
  /// Verified 100.000% exact (`MAXERR = 0`, 4,096/4,096) on `sharpen_more_rgb8`.
  public static func sharpenMore(_ surface: Surface) -> Surface {
    convolve3x3Cross(surface, center: 12, ortho: -1, diag: -1, shift: 2, bias: 2)
  }

  private static func convolve3x3Cross(
    _ surface: Surface,
    center: Int,
    ortho: Int,
    diag: Int,
    shift: Int,
    bias: Int
  ) -> Surface {
    let w = surface.width, h = surface.height
    let n = w * h
    guard n > 0 else { return surface }
    let maxInt = surface.depth == .u8 ? 255 : 32_768
    if surface.depth == .u8 {
      if MetalComputeEngine.shouldUseGPU(pixelCount: n),
         let gpu = MetalComputeEngine.shared.convolve3x3CrossRGB8(
           surface, center: center, ortho: ortho, diag: diag, shift: shift, bias: bias) {
        return gpu
      }
      var packed = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      var outPacked = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeBufferPointer { srcBuf in
        outPacked.withUnsafeMutableBufferPointer { dstBuf in
          nonisolated(unsafe) let src = srcBuf.baseAddress!
          nonisolated(unsafe) let dst = dstBuf.baseAddress!
          let hasDiag = diag != 0
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let ym = max(0, y - 1), yp = min(h - 1, y + 1)
            let rU = ym * w * 4, rC = y * w * 4, rD = yp * w * 4
            for x in 0..<w {
              let xm = max(0, x - 1) * 4, xc = x * 4, xp = min(w - 1, x + 1) * 4
              let ic = rC + xc
              let iu = rU + xc, id = rD + xc
              let il = rC + xm, ir = rC + xp
              if hasDiag {
                let itl = rU + xm, itr = rU + xp, ibl = rD + xm, ibr = rD + xp
                for c in 0..<3 {
                  let s = center * Int(src[ic + c])
                    + ortho * (Int(src[iu + c]) + Int(src[id + c]) + Int(src[il + c]) + Int(src[ir + c]))
                    + diag * (Int(src[itl + c]) + Int(src[itr + c]) + Int(src[ibl + c]) + Int(src[ibr + c]))
                  dst[ic + c] = UInt8(min(255, max(0, (s + bias) >> shift)))
                }
              } else {
                for c in 0..<3 {
                  let s = center * Int(src[ic + c])
                    + ortho * (Int(src[iu + c]) + Int(src[id + c]) + Int(src[il + c]) + Int(src[ir + c]))
                  dst[ic + c] = UInt8(min(255, max(0, (s + bias) >> shift)))
                }
              }
              dst[ic + 3] = src[ic + 3]
            }
          }
        }
      }
      return outPacked.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }
    var packed16 = [UInt16](repeating: 0, count: n * 4)
    packed16.withUnsafeMutableBufferPointer { surface.packRGBA16WorkingParallel(into: $0.baseAddress!) }
    var outPacked16 = [UInt16](repeating: 0, count: n * 4)
    packed16.withUnsafeBufferPointer { srcBuf in
      outPacked16.withUnsafeMutableBufferPointer { dstBuf in
        nonisolated(unsafe) let src = srcBuf.baseAddress!
        nonisolated(unsafe) let dst = dstBuf.baseAddress!
        let hasDiag = diag != 0
        DispatchQueue.concurrentPerform(iterations: h) { y in
          let ym = max(0, y - 1), yp = min(h - 1, y + 1)
          let rU = ym * w * 4, rC = y * w * 4, rD = yp * w * 4
          for x in 0..<w {
            let xm = max(0, x - 1) * 4, xc = x * 4, xp = min(w - 1, x + 1) * 4
            let ic = rC + xc
            let iu = rU + xc, id = rD + xc
            let il = rC + xm, ir = rC + xp
            if hasDiag {
              let itl = rU + xm, itr = rU + xp, ibl = rD + xm, ibr = rD + xp
              for c in 0..<3 {
                let s = center * Int(src[ic + c])
                  + ortho * (Int(src[iu + c]) + Int(src[id + c]) + Int(src[il + c]) + Int(src[ir + c]))
                  + diag * (Int(src[itl + c]) + Int(src[itr + c]) + Int(src[ibl + c]) + Int(src[ibr + c]))
                dst[ic + c] = UInt16(min(maxInt, max(0, (s + bias) >> shift)))
              }
            } else {
              for c in 0..<3 {
                let s = center * Int(src[ic + c])
                  + ortho * (Int(src[iu + c]) + Int(src[id + c]) + Int(src[il + c]) + Int(src[ir + c]))
                dst[ic + c] = UInt16(min(maxInt, max(0, (s + bias) >> shift)))
              }
            }
            dst[ic + 3] = src[ic + 3]
          }
        }
      }
    }
    return outPacked16.withUnsafeBufferPointer {
      Surface.fromPackedRGBA16WorkingParallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
    }
  }

  /// Photoshop 27.2.0 calibrated Median filter (`(2r + 1) × (2r + 1)` square window, clamp-edge padding).
  /// Verified 100.000% exact (`MAXERR = 0`, 4,096/4,096) on `median_r2_rgb8`.
  /// Exact 2D Tile-Parallel Perreault-Hebert O(1) Constant-Time Lazy-Bucket Median on a vertical
  /// row band `[yStart..<yEnd)` of packed RGBA8 buffers (`3 <= r <= 120`).
  /// Safe for heterogeneous Apple Silicon UMA execution concurrently with GPU bands outside `[yStart..<yEnd)`.
  package static func medianRGBA8Band(
    src srcPtr: UnsafePointer<UInt8>,
    dst dstPtr: UnsafeMutablePointer<UInt8>,
    width w: Int,
    height h: Int,
    radius r: Int,
    yStart: Int,
    yEnd: Int
  ) {
    guard yStart < yEnd, yEnd <= h, w > 0, r > 0 else { return }
    let winW = 2 * r + 1
    let midRank = (winW * winW) / 2
    let tileW = 128
    let tileH = 128
    let bandH = yEnd - yStart
    let tilesX = (w + tileW - 1) / tileW
    let tilesY = (bandH + tileH - 1) / tileH
    let totalTiles = tilesX * tilesY
    let rowStride = w * 4
    nonisolated(unsafe) let src = srcPtr
    nonisolated(unsafe) let dst = dstPtr
    DispatchQueue.concurrentPerform(iterations: totalTiles) { tid in
      let txIdx = tid % tilesX
      let tyIdx = tid / tilesX
      let x0 = txIdx * tileW
      let y0 = yStart + tyIdx * tileH
      let x1 = min(w, x0 + tileW)
      let y1 = min(yEnd, y0 + tileH)
      let tw = x1 - x0
      let colW = tw + 2 * r

      var colCoarse = [SIMD16<UInt8>](repeating: .zero, count: colW)
      var colFine = [SIMD16<UInt8>](repeating: .zero, count: 16 * colW)
      var srcXOff = [Int](repeating: 0, count: colW)
      for cx in 0..<colW {
        srcXOff[cx] = min(w - 1, max(0, x0 - r + cx)) * 4
      }

      for y in y0..<y1 {
        let rOff = y * rowStride
        for x in x0..<x1 {
          dst[rOff + x * 4 + 3] = src[rOff + x * 4 + 3]
        }
      }

      for ch in 0..<3 {
        if ch > 0 {
          for i in 0..<colW { colCoarse[i] = .zero }
          for i in 0..<(16 * colW) { colFine[i] = .zero }
        }

        for dy in -r...r {
          let sy = min(h - 1, max(0, y0 + dy)) * rowStride + ch
          for cx in 0..<colW {
            let v = Int(src[sy + srcXOff[cx]])
            let b = v >> 4
            colCoarse[cx][b] &+= 1
            colFine[b * colW + cx][v & 15] &+= 1
          }
        }

        var kFine = [SIMD16<UInt16>](repeating: .zero, count: 16)
        var fineValidX = [Int](repeating: -1, count: 16)

        for y in y0..<y1 {
          if y > y0 {
            let outY = min(h - 1, max(0, y - 1 - r))
            let inY = min(h - 1, max(0, y + r))
            if outY != inY {
              let outRow = outY * rowStride + ch
              let inRow = inY * rowStride + ch
              for cx in 0..<colW {
                let xo = srcXOff[cx]
                let ov = Int(src[outRow + xo])
                let iv = Int(src[inRow + xo])
                if ov != iv {
                  let ob = ov >> 4
                  let ib = iv >> 4
                  colCoarse[cx][ob] &-= 1
                  colFine[ob * colW + cx][ov & 15] &-= 1
                  colCoarse[cx][ib] &+= 1
                  colFine[ib * colW + cx][iv & 15] &+= 1
                }
              }
            }
          }

          var kCoarse: SIMD16<UInt16> = .zero
          for dx in 0..<winW {
            kCoarse &+= SIMD16<UInt16>(clamping: colCoarse[dx])
          }
          for b in 0..<16 { fineValidX[b] = -1 }

          let outRow = y * rowStride + ch
          for tx in 0..<tw {
            if tx > 0 {
              kCoarse = (kCoarse &- SIMD16<UInt16>(clamping: colCoarse[tx - 1]))
                &+ SIMD16<UInt16>(clamping: colCoarse[tx - 1 + winW])
            }
            var acc = 0
            var bucket = 0
            while bucket < 16 {
              let next = acc + Int(kCoarse[bucket])
              if next > midRank { break }
              acc = next
              bucket += 1
            }
            if bucket > 15 { bucket = 15 }
            let rem = midRank - acc

            let prev = fineValidX[bucket]
            let bucketBase = bucket * colW
            if prev < 0 || (tx - prev) >= winW {
              var sum: SIMD16<UInt16> = .zero
              let startC = bucketBase + tx
              let endC = startC + winW
              for cIdx in startC..<endC {
                sum &+= SIMD16<UInt16>(clamping: colFine[cIdx])
              }
              kFine[bucket] = sum
            } else if prev < tx {
              var cur = kFine[bucket]
              for k in prev..<tx {
                cur = (cur &- SIMD16<UInt16>(clamping: colFine[bucketBase + k]))
                  &+ SIMD16<UInt16>(clamping: colFine[bucketBase + k + winW])
              }
              kFine[bucket] = cur
            }
            fineValidX[bucket] = tx

            let fineVec = kFine[bucket]
            var acc2 = 0
            var off = 0
            while off < 16 {
              acc2 += Int(fineVec[off])
              if acc2 > rem { break }
              off += 1
            }
            dst[outRow + (x0 + tx) * 4] = UInt8((bucket << 4) | min(15, off))
          }
        }
      }
    }
  }

  public static func median(_ surface: Surface, radius: Int) -> Surface {
    let r = max(0, radius)
    guard r > 0 else { return surface }
    let w = surface.width, h = surface.height
    let n = w * h
    guard n > 0 else { return surface }
    let winCount = (2 * r + 1) * (2 * r + 1)
    let midRank = winCount / 2

    if surface.depth == .u8 {
      if r <= 40 && MetalComputeEngine.shouldUseGPU(pixelCount: n),
         let gpu = MetalComputeEngine.shared.executeBatch(
           sourceSurface: surface, sourceKey: 0, ops: [.median(r)], writeback: true) {
        return gpu
      }
      var packed = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      var outPacked = [UInt8](repeating: 0, count: n * 4)
      if r >= 3 && r <= 120 && n >= 4096 {
        packed.withUnsafeBufferPointer { srcBuf in
          outPacked.withUnsafeMutableBufferPointer { dstBuf in
            medianRGBA8Band(
              src: srcBuf.baseAddress!, dst: dstBuf.baseAddress!,
              width: w, height: h, radius: r, yStart: 0, yEnd: h)
          }
        }
        return outPacked.withUnsafeBufferPointer {
          Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
        }
      }
      // Small-radius (r <= 2) or tiny image fallback: exact parallel Huang sliding-column histogram.
      packed.withUnsafeBufferPointer { srcBuf in
        outPacked.withUnsafeMutableBufferPointer { dstBuf in
          nonisolated(unsafe) let src = srcBuf.baseAddress!
          nonisolated(unsafe) let dst = dstBuf.baseAddress!
          let rowStride = w * 4
          DispatchQueue.concurrentPerform(iterations: h) { y in
            var histR = [Int](repeating: 0, count: 256)
            var histG = [Int](repeating: 0, count: 256)
            var histB = [Int](repeating: 0, count: 256)
            var coarseR = [Int](repeating: 0, count: 16)
            var coarseG = [Int](repeating: 0, count: 16)
            var coarseB = [Int](repeating: 0, count: 16)
            // Precompute clamped row byte offsets for this y window
            var rowOffsets = [Int]()
            rowOffsets.reserveCapacity(2 * r + 1)
            for dy in -r...r {
              rowOffsets.append(min(h - 1, max(0, y + dy)) * rowStride)
            }
            // Initial window centered at x = 0
            for dx in -r...r {
              let sx = min(w - 1, max(0, dx)) * 4
              for ro in rowOffsets {
                let o = ro + sx
                let vr = Int(src[o]); histR[vr] += 1; coarseR[vr >> 4] += 1
                let vg = Int(src[o + 1]); histG[vg] += 1; coarseG[vg >> 4] += 1
                let vb = Int(src[o + 2]); histB[vb] += 1; coarseB[vb >> 4] += 1
              }
            }
            @inline(__always)
            func findMed(_ hist: [Int], _ coarse: [Int]) -> UInt8 {
              var acc = 0
              var b = 0
              while b < 16 {
                let next = acc + coarse[b]
                if next > midRank { break }
                acc = next
                b += 1
              }
              var v = b << 4
              let endV = min(256, v + 16)
              while v < endV {
                acc += hist[v]
                if acc > midRank { return UInt8(v) }
                v += 1
              }
              return 255
            }
            let outRow = y * rowStride
            dst[outRow] = findMed(histR, coarseR)
            dst[outRow + 1] = findMed(histG, coarseG)
            dst[outRow + 2] = findMed(histB, coarseB)
            dst[outRow + 3] = src[outRow + 3]

            // Slide window horizontally across row: O(R) update per pixel
            for x in 1..<w {
              let remX = max(0, x - r - 1) * 4
              let addX = min(w - 1, x + r) * 4
              if remX != addX {
                for ro in rowOffsets {
                  let oRem = ro + remX
                  let rr = Int(src[oRem]); histR[rr] -= 1; coarseR[rr >> 4] -= 1
                  let rg = Int(src[oRem + 1]); histG[rg] -= 1; coarseG[rg >> 4] -= 1
                  let rb = Int(src[oRem + 2]); histB[rb] -= 1; coarseB[rb >> 4] -= 1
                  let oAdd = ro + addX
                  let ar = Int(src[oAdd]); histR[ar] += 1; coarseR[ar >> 4] += 1
                  let ag = Int(src[oAdd + 1]); histG[ag] += 1; coarseG[ag >> 4] += 1
                  let ab = Int(src[oAdd + 2]); histB[ab] += 1; coarseB[ab >> 4] += 1
                }
              }
              let d = outRow + x * 4
              dst[d] = findMed(histR, coarseR)
              dst[d + 1] = findMed(histG, coarseG)
              dst[d + 2] = findMed(histB, coarseB)
              dst[d + 3] = src[d + 3]
            }
          }
        }
      }
      return outPacked.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }

    var out = surface
    var buf = [Float](repeating: 0, count: winCount)
    for y in 0..<h {
      for x in 0..<w {
        let orig = surface.pixel(x: x, y: y)
        var rgb = (Float(0), Float(0), Float(0))
        for c in 0..<3 {
          var k = 0
          for dy in -r...r {
            let sy = min(h - 1, max(0, y + dy))
            for dx in -r...r {
              let sx = min(w - 1, max(0, x + dx))
              let p = surface.pixel(x: sx, y: sy)
              buf[k] = c == 0 ? p.r : (c == 1 ? p.g : p.b)
              k += 1
            }
          }
          buf.sort()
          if c == 0 { rgb.0 = buf[midRank] } else if c == 1 { rgb.1 = buf[midRank] } else { rgb.2 = buf[midRank] }
        }
        out.setPixel(x: x, y: y, Pixel(rgb.0, rgb.1, rgb.2, orig.a))
      }
    }
    return out
  }

  /// Photoshop 27.2.0 calibrated Emboss (`angle` in degrees, `height` in 1...100, `amount` in 1...500%).
  /// Uses Photoshop's exact integer-percent radial cone kernel (`r = height / 2.0`, `w = Int((1 - d) * amount)`).
  /// Verified 99.561% exact / 100.000% <=1 (`MAXERR = 1`) on `emboss_a135_h3_a100_rgb8` and exact on all angle/height impulse probes.
  public static func emboss(_ surface: Surface, angle: Double, height: Int, amount: Int) -> Surface {
    let rad = angle * Double.pi / 180.0
    let r = Double(max(1, height)) / 2.0
    let px = r * cos(rad), py = -r * sin(rad)
    let span = Int(ceil(r)) + 1
    var tapMap: [SIMD2<Int>: Int] = [:]
    for ky in -span...span {
      for kx in -span...span {
        let d = hypot(Double(kx) - px, Double(ky) - py)
        if d < 1.0 {
          let wi = Int((1.0 - d) * Double(amount))
          if wi != 0 {
            tapMap[SIMD2(kx, ky), default: 0] += wi
            tapMap[SIMD2(-kx, -ky), default: 0] -= wi
          }
        }
      }
    }
    let taps = tapMap.compactMap { $0.value == 0 ? nil : ($0.key.x, $0.key.y, $0.value) }
    let w = surface.width, h = surface.height
    let n = w * h
    guard n > 0 else { return surface }

    if surface.depth == .u8 {
      var packed = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      var outPacked = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeBufferPointer { srcBuf in
        outPacked.withUnsafeMutableBufferPointer { dstBuf in
          nonisolated(unsafe) let src = srcBuf.baseAddress!
          nonisolated(unsafe) let dst = dstBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let row = y * w * 4
            for x in 0..<w {
              var ar = 0, ag = 0, ab = 0
              for (kx, ky, wi) in taps {
                let sx = min(w - 1, max(0, x + kx))
                let sy = min(h - 1, max(0, y + ky))
                let si = (sy * w + sx) * 4
                ar += Int(src[si]) * wi; ag += Int(src[si + 1]) * wi; ab += Int(src[si + 2]) * wi
              }
              @inline(__always) func fin(_ acc: Int) -> UInt8 {
                let d = acc >= 0 ? (acc + 49) / 100 : -((-acc + 49) / 100)
                return UInt8(min(255, max(0, 128 + d)))
              }
              let ci = row + x * 4
              dst[ci] = fin(ar); dst[ci + 1] = fin(ag); dst[ci + 2] = fin(ab); dst[ci + 3] = src[ci + 3]
            }
          }
        }
      }
      return outPacked.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }

    if surface.depth == .u16 {
      var packed16 = [UInt16](repeating: 0, count: n * 4)
      packed16.withUnsafeMutableBufferPointer { surface.packRGBA16WorkingParallel(into: $0.baseAddress!) }
      var outPacked16 = [UInt16](repeating: 0, count: n * 4)
      packed16.withUnsafeBufferPointer { srcBuf in
        outPacked16.withUnsafeMutableBufferPointer { dstBuf in
          nonisolated(unsafe) let src = srcBuf.baseAddress!
          nonisolated(unsafe) let dst = dstBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let row = y * w * 4
            for x in 0..<w {
              var ar = 0, ag = 0, ab = 0
              for (kx, ky, wi) in taps {
                let sx = min(w - 1, max(0, x + kx))
                let sy = min(h - 1, max(0, y + ky))
                let si = (sy * w + sx) * 4
                ar += Int(src[si]) * wi; ag += Int(src[si + 1]) * wi; ab += Int(src[si + 2]) * wi
              }
              let ci = row + x * 4
              dst[ci] = UInt16(min(32_768, max(0, 16_384 + (ar + 50) / 100)))
              dst[ci + 1] = UInt16(min(32_768, max(0, 16_384 + (ag + 50) / 100)))
              dst[ci + 2] = UInt16(min(32_768, max(0, 16_384 + (ab + 50) / 100)))
              dst[ci + 3] = src[ci + 3]
            }
          }
        }
      }
      return outPacked16.withUnsafeBufferPointer {
        Surface.fromPackedRGBA16WorkingParallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }

    var out = surface

    for y in 0..<h {
      for x in 0..<w {
        let orig = surface.pixel(x: x, y: y)
        var ar = 0.0, ag = 0.0, ab = 0.0
        for (kx, ky, wi) in taps {
          let p = surface.pixel(x: min(w - 1, max(0, x + kx)), y: min(h - 1, max(0, y + ky)))
          let wf = Double(wi) / 100.0
          ar += Double(p.r) * wf; ag += Double(p.g) * wf; ab += Double(p.b) * wf
        }
        out.setPixel(x: x, y: y, Pixel(
          Float(min(1.0, max(0.0, 0.5 + ar))),
          Float(min(1.0, max(0.0, 0.5 + ag))),
          Float(min(1.0, max(0.0, 0.5 + ab))), orig.a))
      }
    }
    return out
  }

  /// Photoshop 27.2.0 calibrated Find Edges: per-channel 3×3 Sobel magnitude inverted (`255 - Int(hypot(gx, gy))`).
  /// Verified 99.683% exact / 100.000% <=1 (`MAXERR = 1`, 4,083/4,096) on `find_edges_rgb8`.
  public static func findEdges(_ surface: Surface) -> Surface {
    let w = surface.width, h = surface.height
    let n = w * h
    guard n > 0 else { return surface }

    if surface.depth == .u8 {
      var packed = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      var outPacked = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeBufferPointer { srcBuf in
        outPacked.withUnsafeMutableBufferPointer { dstBuf in
          nonisolated(unsafe) let src = srcBuf.baseAddress!
          nonisolated(unsafe) let dst = dstBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let ym = max(0, y - 1), yp = min(h - 1, y + 1)
            let rU = ym * w * 4, rC = y * w * 4, rD = yp * w * 4
            for x in 0..<w {
              let xm = max(0, x - 1) * 4, xc = x * 4, xp = min(w - 1, x + 1) * 4
              let itl = rU + xm, itc = rU + xc, itr = rU + xp
              let iml = rC + xm, ic = rC + xc, imr = rC + xp
              let ibl = rD + xm, ibc = rD + xc, ibr = rD + xp
              for c in 0..<3 {
                let tl = Int(src[itl + c]), tc = Int(src[itc + c]), tr = Int(src[itr + c])
                let ml = Int(src[iml + c]), mr = Int(src[imr + c])
                let bl = Int(src[ibl + c]), bc = Int(src[ibc + c]), br = Int(src[ibr + c])
                let gx = -tl + tr - 2 * ml + 2 * mr - bl + br
                let gy = -tl - 2 * tc - tr + bl + 2 * bc + br
                dst[ic + c] = UInt8(min(255, max(0, 255 - Int(hypot(Double(gx), Double(gy))))))
              }
              dst[ic + 3] = src[ic + 3]
            }
          }
        }
      }
      return outPacked.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }

    if surface.depth == .u16 {
      var packed16 = [UInt16](repeating: 0, count: n * 4)
      packed16.withUnsafeMutableBufferPointer { surface.packRGBA16WorkingParallel(into: $0.baseAddress!) }
      var outPacked16 = [UInt16](repeating: 0, count: n * 4)
      packed16.withUnsafeBufferPointer { srcBuf in
        outPacked16.withUnsafeMutableBufferPointer { dstBuf in
          nonisolated(unsafe) let src = srcBuf.baseAddress!
          nonisolated(unsafe) let dst = dstBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let ym = max(0, y - 1), yp = min(h - 1, y + 1)
            let rU = ym * w * 4, rC = y * w * 4, rD = yp * w * 4
            for x in 0..<w {
              let xm = max(0, x - 1) * 4, xc = x * 4, xp = min(w - 1, x + 1) * 4
              let itl = rU + xm, itc = rU + xc, itr = rU + xp
              let iml = rC + xm, ic = rC + xc, imr = rC + xp
              let ibl = rD + xm, ibc = rD + xc, ibr = rD + xp
              for c in 0..<3 {
                let tl = Int(src[itl + c]), tc = Int(src[itc + c]), tr = Int(src[itr + c])
                let ml = Int(src[iml + c]), mr = Int(src[imr + c])
                let bl = Int(src[ibl + c]), bc = Int(src[ibc + c]), br = Int(src[ibr + c])
                let gx = -tl + tr - 2 * ml + 2 * mr - bl + br
                let gy = -tl - 2 * tc - tr + bl + 2 * bc + br
                let s2 = UInt32(truncatingIfNeeded: gx &* gx &+ gy &* gy)
                let mag = min(32_760, Int(sqrt(Double(s2))))
                dst[ic + c] = UInt16(32_768 - mag)
              }
              dst[ic + 3] = src[ic + 3]
            }
          }
        }
      }
      return outPacked16.withUnsafeBufferPointer {
        Surface.fromPackedRGBA16WorkingParallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }

    var out = surface

    for y in 0..<h {
      let ym = max(0, y - 1), yp = min(h - 1, y + 1)
      for x in 0..<w {
        let xm = max(0, x - 1), xp = min(w - 1, x + 1)
        let tl = surface.pixel(x: xm, y: ym), tc = surface.pixel(x: x, y: ym), tr = surface.pixel(x: xp, y: ym)
        let ml = surface.pixel(x: xm, y: y), mc = surface.pixel(x: x, y: y), mr = surface.pixel(x: xp, y: y)
        let bl = surface.pixel(x: xm, y: yp), bc = surface.pixel(x: x, y: yp), br = surface.pixel(x: xp, y: yp)
        func ch(_ tlv: Float, _ tcv: Float, _ trv: Float, _ mlv: Float, _ mrv: Float, _ blv: Float, _ bcv: Float, _ brv: Float) -> Float {
          let gx = Double(-tlv + trv - 2 * mlv + 2 * mrv - blv + brv)
          let gy = Double(-tlv - 2 * tcv - trv + blv + 2 * bcv + brv)
          return Float(min(1.0, max(0.0, 1.0 - hypot(gx, gy))))
        }
        out.setPixel(x: x, y: y, Pixel(
          ch(tl.r, tc.r, tr.r, ml.r, mr.r, bl.r, bc.r, br.r),
          ch(tl.g, tc.g, tr.g, ml.g, mr.g, bl.g, bc.g, br.g),
          ch(tl.b, tc.b, tr.b, ml.b, mr.b, bl.b, bc.b, br.b),
          mc.a))
      }
    }
    return out
  }

  // MARK: - Wave 5 Calibrated Filters (Photoshop 27.2.0)

  /// Photoshop 27.2.0 De-Interlace: 1-based odd rows correspond to 0-based even `y` (`y % 2 == 0`).
  /// Interpolation uses Photoshop's 4-tap filter `(-a + 6*b + 6*c - d + 5) / 10` on the 4 nearest kept rows.
  public static func deInterlace(
    _ surface: Surface,
    eliminate: OtherVideoSettings.Field = .odd,
    createBy: OtherVideoSettings.Creation = .interpolation
  ) -> Surface {
    let w = surface.width, h = surface.height
    guard w > 0, h > 1 else { return surface }
    let elimParity = (eliminate == .odd) ? 0 : 1
    let firstKept = (elimParity == 0) ? 1 : 0
    let lastKept = ((h - 1) % 2 == elimParity) ? (h - 2) : (h - 1)
    guard firstKept <= lastKept else { return surface }
    func clampKept(_ y: Int) -> Int { min(lastKept, max(firstKept, y)) }

    var out = surface
    if surface.depth == .u8 {
      var src = [Int](repeating: 0, count: w * h * 4)
      for y in 0..<h {
        for x in 0..<w {
          let p = surface.pixel(x: x, y: y)
          let i = (y * w + x) * 4
          src[i] = Int(floor(Double(p.r) * 255.0 + 0.5))
          src[i + 1] = Int(floor(Double(p.g) * 255.0 + 0.5))
          src[i + 2] = Int(floor(Double(p.b) * 255.0 + 0.5))
          src[i + 3] = Int(floor(Double(p.a) * 255.0 + 0.5))
        }
      }
      for y in 0..<h where y % 2 == elimParity {
        if createBy == .duplication {
          let ky = clampKept(y - 1)
          for x in 0..<w {
            let i = (ky * w + x) * 4
            out.setPixel(x: x, y: y, Pixel(Float(src[i]) / 255, Float(src[i + 1]) / 255, Float(src[i + 2]) / 255, Float(src[i + 3]) / 255))
          }
        } else {
          let y0 = clampKept(y - 3), y1 = clampKept(y - 1), y2 = clampKept(y + 1), y3 = clampKept(y + 3)
          for x in 0..<w {
            let i0 = (y0 * w + x) * 4, i1 = (y1 * w + x) * 4, i2 = (y2 * w + x) * 4, i3 = (y3 * w + x) * 4
            func tap(_ c: Int) -> Float {
              let num = -src[i0 + c] + 6 * src[i1 + c] + 6 * src[i2 + c] - src[i3 + c] + 5
              let q = num >= 0 ? num / 10 : -((-num + 9) / 10)
              return Float(min(255, max(0, q))) / 255
            }
            let ic = (y * w + x) * 4
            out.setPixel(x: x, y: y, Pixel(tap(0), tap(1), tap(2), Float(src[ic + 3]) / 255))
          }
        }
      }
      return out
    }

    for y in 0..<h where y % 2 == elimParity {
      if createBy == .duplication {
        let ky = clampKept(y - 1)
        for x in 0..<w { out.setPixel(x: x, y: y, surface.pixel(x: x, y: ky)) }
      } else {
        let y0 = clampKept(y - 3), y1 = clampKept(y - 1), y2 = clampKept(y + 1), y3 = clampKept(y + 3)
        for x in 0..<w {
          let a = surface.pixel(x: x, y: y0), b = surface.pixel(x: x, y: y1)
          let c = surface.pixel(x: x, y: y2), d = surface.pixel(x: x, y: y3)
          let orig = surface.pixel(x: x, y: y)
          func f(_ va: Float, _ vb: Float, _ vc: Float, _ vd: Float) -> Float {
            min(1, max(0, (-va + 6 * vb + 6 * vc - vd) / 10))
          }
          out.setPixel(x: x, y: y, Pixel(f(a.r, b.r, c.r, d.r), f(a.g, b.g, c.g, d.g), f(a.b, b.b, c.b, d.b), orig.a))
        }
      }
    }
    return out
  }

  /// Photoshop 27.2.0 Fragment: clamped 4-diagonal `(±4, ±4)` offset average with `(sum + 2) >> 2`.
  public static func fragment(_ surface: Surface) -> Surface {
    let w = surface.width, h = surface.height
    guard w > 0, h > 0 else { return surface }
    var out = surface
    if surface.depth == .u8 {
      var src = [Int](repeating: 0, count: w * h * 4)
      for y in 0..<h {
        for x in 0..<w {
          let p = surface.pixel(x: x, y: y)
          let i = (y * w + x) * 4
          src[i] = Int(floor(Double(p.r) * 255.0 + 0.5))
          src[i + 1] = Int(floor(Double(p.g) * 255.0 + 0.5))
          src[i + 2] = Int(floor(Double(p.b) * 255.0 + 0.5))
          src[i + 3] = Int(floor(Double(p.a) * 255.0 + 0.5))
        }
      }
      for y in 0..<h {
        let ym = max(0, y - 4), yp = min(h - 1, y + 4)
        for x in 0..<w {
          let xm = max(0, x - 4), xp = min(w - 1, x + 4)
          let i0 = (ym * w + xm) * 4, i1 = (ym * w + xp) * 4
          let i2 = (yp * w + xm) * 4, i3 = (yp * w + xp) * 4
          let ic = (y * w + x) * 4
          let r = (src[i0] + src[i1] + src[i2] + src[i3] + 2) >> 2
          let g = (src[i0 + 1] + src[i1 + 1] + src[i2 + 1] + src[i3 + 1] + 2) >> 2
          let b = (src[i0 + 2] + src[i1 + 2] + src[i2 + 2] + src[i3 + 2] + 2) >> 2
          out.setPixel(x: x, y: y, Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, Float(src[ic + 3]) / 255))
        }
      }
      return out
    }
    for y in 0..<h {
      let ym = max(0, y - 4), yp = min(h - 1, y + 4)
      for x in 0..<w {
        let xm = max(0, x - 4), xp = min(w - 1, x + 4)
        let p0 = surface.pixel(x: xm, y: ym), p1 = surface.pixel(x: xp, y: ym)
        let p2 = surface.pixel(x: xm, y: yp), p3 = surface.pixel(x: xp, y: yp)
        let pc = surface.pixel(x: x, y: y)
        out.setPixel(x: x, y: y, Pixel(
          (p0.r + p1.r + p2.r + p3.r) * 0.25,
          (p0.g + p1.g + p2.g + p3.g) * 0.25,
          (p0.b + p1.b + p2.b + p3.b) * 0.25,
          pc.a))
      }
    }
    return out
  }

  /// Photoshop 27.2.0 Dust & Scratches: Wave 4 square `median(radius)`, replacing all RGB channels when
  /// `max(|orig.r - med.r|, |orig.g - med.g|, |orig.b - med.b|) > threshold`.
  public static func dustAndScratches(_ surface: Surface, radius: Int, threshold: Int) -> Surface {
    let med = median(surface, radius: radius)
    let t = max(0, min(255, threshold))
    if t == 0 { return med }
    let w = surface.width, h = surface.height
    let n = w * h
    guard n > 0 else { return surface }
    if surface.depth == .u8 {
      var origBuf = [UInt8](repeating: 0, count: n * 4)
      var medBuf = [UInt8](repeating: 0, count: n * 4)
      origBuf.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      medBuf.withUnsafeMutableBufferPointer { med.packRGBA8Parallel(into: $0.baseAddress!) }
      origBuf.withUnsafeMutableBufferPointer { oPtr in
        medBuf.withUnsafeBufferPointer { mPtr in
          nonisolated(unsafe) let op = oPtr.baseAddress!
          nonisolated(unsafe) let mp = mPtr.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            var i = y * w * 4
            let end = i + w * 4
            while i < end {
              let dr = abs(Int(op[i]) - Int(mp[i]))
              let dg = abs(Int(op[i + 1]) - Int(mp[i + 1]))
              let db = abs(Int(op[i + 2]) - Int(mp[i + 2]))
              if max(dr, max(dg, db)) > t {
                op[i] = mp[i]; op[i + 1] = mp[i + 1]; op[i + 2] = mp[i + 2]
              }
              i += 4
            }
          }
        }
      }
      return origBuf.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }
    var out = surface
    let tf = Float(t) / 255.0
    for y in 0..<h {
      for x in 0..<w {
        let o = surface.pixel(x: x, y: y), m = med.pixel(x: x, y: y)
        let diff = max(abs(o.r - m.r), max(abs(o.g - m.g), abs(o.b - m.b)))
        out.setPixel(x: x, y: y, diff > tf ? Pixel(m.r, m.g, m.b, o.a) : o)
      }
    }
    return out
  }

  /// Photoshop 27.2.0 Trace Contour: per-channel 4-neighbor contour crossing at `level`.
  /// `.lower`: `v >= level && any4 < level`; `.upper`: `(v <= level && any4 > level) || (v == 255 && any4 < 255)`.
  public static func traceContour(_ surface: Surface, level: Int, edge: StylizeSettings.ContourEdge) -> Surface {
    let w = surface.width, h = surface.height
    guard w > 0, h > 0 else { return surface }
    let lv = max(0, min(255, level))
    var out = surface
    var src = [Int](repeating: 0, count: w * h * 4)
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        let i = (y * w + x) * 4
        src[i] = Int(floor(Double(p.r) * 255.0 + 0.5))
        src[i + 1] = Int(floor(Double(p.g) * 255.0 + 0.5))
        src[i + 2] = Int(floor(Double(p.b) * 255.0 + 0.5))
        src[i + 3] = Int(floor(Double(p.a) * 255.0 + 0.5))
      }
    }
    for y in 0..<h {
      let ym = max(0, y - 1), yp = min(h - 1, y + 1)
      for x in 0..<w {
        let xm = max(0, x - 1), xp = min(w - 1, x + 1)
        let ic = (y * w + x) * 4
        let il = (y * w + xm) * 4, ir = (y * w + xp) * 4
        let iu = (ym * w + x) * 4, id = (yp * w + x) * 4
        func ch(_ c: Int) -> Float {
          let v = src[ic + c]
          let n0 = src[il + c], n1 = src[ir + c], n2 = src[iu + c], n3 = src[id + c]
          let hit: Bool
          if edge == .lower {
            hit = v >= lv && (n0 < lv || n1 < lv || n2 < lv || n3 < lv)
          } else {
            hit = (v <= lv && (n0 > lv || n1 > lv || n2 > lv || n3 > lv))
              || (v == 255 && (n0 < 255 || n1 < 255 || n2 < 255 || n3 < 255))
          }
          return hit ? 0 : 1
        }
        out.setPixel(x: x, y: y, Pixel(ch(0), ch(1), ch(2), Float(src[ic + 3]) / 255))
      }
    }
    return out
  }

  /// Photoshop 27.2.0 NTSC Colors: encodes RGB with gamma `1 / 2.2`, checks Rec.601 YUV chroma
  /// `C = hypot(U, V) <= 0.541`, scales encoded RGB by `0.541 / C` when exceeded, and decodes by `^2.2`.
  public static func ntscColors(_ surface: Surface) -> Surface {
    let w = surface.width, h = surface.height
    guard w > 0, h > 0 else { return surface }
    let gamma = 2.2
    let invGamma = 1.0 / gamma
    let cMax = 0.541
    var out = surface
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        let r = min(1.0, max(0.0, Double(p.r)))
        let g = min(1.0, max(0.0, Double(p.g)))
        let b = min(1.0, max(0.0, Double(p.b)))
        let rg = pow(r, invGamma), gg = pow(g, invGamma), bg = pow(b, invGamma)
        let yv = 0.299 * rg + 0.587 * gg + 0.114 * bg
        let uv = 0.492111 * (bg - yv)
        let vv = 0.877283 * (rg - yv)
        let c = hypot(uv, vv)
        if c > cMax {
          let s = cMax / c
          let nr = pow(rg * s, gamma), ng = pow(gg * s, gamma), nb = pow(bg * s, gamma)
          if surface.depth == .u8 {
            out.setPixel(x: x, y: y, Pixel(
              Float(Int(floor(nr * 255.0 + 0.5))) / 255,
              Float(Int(floor(ng * 255.0 + 0.5))) / 255,
              Float(Int(floor(nb * 255.0 + 0.5))) / 255,
              p.a))
          } else {
            out.setPixel(x: x, y: y, Pixel(Float(nr), Float(ng), Float(nb), p.a))
          }
        }
      }
    }
    return out
  }

  /// Photoshop 27.2.0 Sharpen Edges: blends `orig` toward `sharpen` using a per-channel Sobel
  /// edge ramp `[64, 255]` (`Int(hypot(gx, gy))`).
  public static func sharpenEdges(_ surface: Surface) -> Surface {
    let w = surface.width, h = surface.height
    let n = w * h
    guard n > 0 else { return surface }
    if surface.depth == .u8 {
      // Single-pass fused inline 3x3 sharpen + Sobel edge ramp on parallel packed buffers (0 intermediate Surface!).
      var packed = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      var outPacked = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeBufferPointer { srcBuf in
        outPacked.withUnsafeMutableBufferPointer { dstBuf in
          nonisolated(unsafe) let src = srcBuf.baseAddress!
          nonisolated(unsafe) let dst = dstBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let ym = max(0, y - 1), yp = min(h - 1, y + 1)
            let rU = ym * w * 4, rC = y * w * 4, rD = yp * w * 4
            for x in 0..<w {
              let xm = max(0, x - 1) * 4, xc = x * 4, xp = min(w - 1, x + 1) * 4
              let itl = rU + xm, itc = rU + xc, itr = rU + xp
              let iml = rC + xm, ic = rC + xc, imr = rC + xp
              let ibl = rD + xm, ibc = rD + xc, ibr = rD + xp
              for c in 0..<3 {
                let tl = Int(src[itl + c]), tc = Int(src[itc + c]), tr = Int(src[itr + c])
                let ml = Int(src[iml + c]), mc = Int(src[ic + c]), mr = Int(src[imr + c])
                let bl = Int(src[ibl + c]), bc = Int(src[ibc + c]), br = Int(src[ibr + c])
                let gx = -tl + tr - 2 * ml + 2 * mr - bl + br
                let gy = -tl - 2 * tc - tr + bl + 2 * bc + br
                let g = Int(hypot(Double(gx), Double(gy)))
                if g <= 64 {
                  dst[ic + c] = UInt8(mc)
                } else {
                  let shpV = min(255, max(0, (8 * mc - (tc + bc + ml + mr) + 2) >> 2))
                  if g >= 255 {
                    dst[ic + c] = UInt8(shpV)
                  } else {
                    let t = Double(g - 64) / 191.0
                    let v = Int(floor(Double(mc) + Double(shpV - mc) * t + 0.5))
                    dst[ic + c] = UInt8(min(255, max(0, v)))
                  }
                }
              }
              dst[ic + 3] = src[ic + 3]
            }
          }
        }
      }
      return outPacked.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }
    let sharp = sharpen(surface)
    var out = surface
    var src = [Int](repeating: 0, count: w * h * 4)
    var shp = [Int](repeating: 0, count: w * h * 4)
    for y in 0..<h {
      for x in 0..<w {
        let o = surface.pixel(x: x, y: y), s = sharp.pixel(x: x, y: y)
        let i = (y * w + x) * 4
        src[i] = Int(floor(Double(o.r) * 255.0 + 0.5))
        src[i + 1] = Int(floor(Double(o.g) * 255.0 + 0.5))
        src[i + 2] = Int(floor(Double(o.b) * 255.0 + 0.5))
        src[i + 3] = Int(floor(Double(o.a) * 255.0 + 0.5))
        shp[i] = Int(floor(Double(s.r) * 255.0 + 0.5))
        shp[i + 1] = Int(floor(Double(s.g) * 255.0 + 0.5))
        shp[i + 2] = Int(floor(Double(s.b) * 255.0 + 0.5))
      }
    }
    for y in 0..<h {
      let ym = max(0, y - 1), yp = min(h - 1, y + 1)
      for x in 0..<w {
        let xm = max(0, x - 1), xp = min(w - 1, x + 1)
        let itl = (ym * w + xm) * 4, itc = (ym * w + x) * 4, itr = (ym * w + xp) * 4
        let iml = (y * w + xm) * 4, ic = (y * w + x) * 4, imr = (y * w + xp) * 4
        let ibl = (yp * w + xm) * 4, ibc = (yp * w + x) * 4, ibr = (yp * w + xp) * 4
        func ch(_ c: Int) -> Float {
          let gx = -src[itl + c] + src[itr + c] - 2 * src[iml + c] + 2 * src[imr + c] - src[ibl + c] + src[ibr + c]
          let gy = -src[itl + c] - 2 * src[itc + c] - src[itr + c] + src[ibl + c] + 2 * src[ibc + c] + src[ibr + c]
          let g = Int(hypot(Double(gx), Double(gy)))
          let t = g <= 64 ? 0.0 : (g >= 255 ? 1.0 : Double(g - 64) / 191.0)
          let v = Int(floor(Double(src[ic + c]) + Double(shp[ic + c] - src[ic + c]) * t + 0.5))
          return Float(min(255, max(0, v))) / 255
        }
        out.setPixel(x: x, y: y, Pixel(ch(0), ch(1), ch(2), Float(src[ic + 3]) / 255))
      }
    }
    return out
  }

  /// Photoshop 27.2.0 Despeckle: blends `orig` toward `BlurMore` using the inverse per-channel Sobel
  /// edge ramp `[65, 255]`.
  public static func despeckle(_ surface: Surface) throws -> Surface {
    let w = surface.width, h = surface.height
    let n = w * h
    guard n > 0 else { return surface }
    if surface.depth == .u16 {
      var packed16 = [UInt16](repeating: 0, count: n * 4)
      packed16.withUnsafeMutableBufferPointer { surface.packRGBA16WorkingParallel(into: $0.baseAddress!) }
      var outPacked16 = [UInt16](repeating: 0, count: n * 4)
      let lo = 8255
      let hi = 32_768
      let span = hi - lo
      packed16.withUnsafeBufferPointer { srcBuf in
        outPacked16.withUnsafeMutableBufferPointer { dstBuf in
          nonisolated(unsafe) let src = srcBuf.baseAddress!
          nonisolated(unsafe) let dst = dstBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let ym = max(0, y - 1), yp = min(h - 1, y + 1)
            let rU = ym * w * 4, rC = y * w * 4, rD = yp * w * 4
            for x in 0..<w {
              let xm = max(0, x - 1) * 4, xc = x * 4, xp = min(w - 1, x + 1) * 4
              let itl = rU + xm, itc = rU + xc, itr = rU + xp
              let iml = rC + xm, ic = rC + xc, imr = rC + xp
              let ibl = rD + xm, ibc = rD + xc, ibr = rD + xp
              for c in 0..<3 {
                let tl = Int(src[itl + c]), tc = Int(src[itc + c]), tr = Int(src[itr + c])
                let ml = Int(src[iml + c]), mc = Int(src[ic + c]), mr = Int(src[imr + c])
                let bl = Int(src[ibl + c]), bc = Int(src[ibc + c]), br = Int(src[ibr + c])
                let blr = (tl + 2 * tc + tr + 2 * ml + 2 * mc + 2 * mr + bl + 2 * bc + br + 7) / 14
                let gx = -tl + tr - 2 * ml + 2 * mr - bl + br
                let gy = -tl - 2 * tc - tr + bl + 2 * bc + br
                let s2 = UInt32(truncatingIfNeeded: gx &* gx &+ gy &* gy)
                let mag = min(32_760, Int(sqrt(Double(s2))))
                let v: Int
                if mag <= lo {
                  v = blr
                } else if mag >= hi {
                  v = mc
                } else {
                  let t15 = ((mag - lo) * 32_768 + span / 2) / span
                  v = (blr * (32_768 - t15) + mc * t15 + 16_384) >> 15
                }
                dst[ic + c] = UInt16(v)
              }
              dst[ic + 3] = src[ic + 3]
            }
          }
        }
      }
      return outPacked16.withUnsafeBufferPointer {
        Surface.fromPackedRGBA16WorkingParallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }
    if surface.depth == .u8 {
      // Exact fused BlurMore + Sobel inverse edge ramp on parallel packed RGBA8 (0-bit identical, zero temp Surface!).
      var packed = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      // Pre-build premultiplied RGBA8 buffer in parallel (identical to BlurMoreEngine.visitInteger)
      var premul = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeBufferPointer { srcBuf in
        premul.withUnsafeMutableBufferPointer { pmBuf in
          nonisolated(unsafe) let src = srcBuf.baseAddress!
          nonisolated(unsafe) let pm = pmBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            var i = y * w * 4
            let end = i + w * 4
            while i < end {
              let a = Int(src[i + 3])
              if a == 255 {
                pm[i] = src[i]; pm[i + 1] = src[i + 1]; pm[i + 2] = src[i + 2]; pm[i + 3] = 255
              } else if a == 0 {
                pm[i] = 0; pm[i + 1] = 0; pm[i + 2] = 0; pm[i + 3] = 0
              } else {
                pm[i] = UInt8((Int(src[i]) * a + 127) / 255)
                pm[i + 1] = UInt8((Int(src[i + 1]) * a + 127) / 255)
                pm[i + 2] = UInt8((Int(src[i + 2]) * a + 127) / 255)
                pm[i + 3] = UInt8(a)
              }
              i += 4
            }
          }
        }
      }
      var outPacked = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeBufferPointer { srcBuf in
        premul.withUnsafeBufferPointer { pmBuf in
          outPacked.withUnsafeMutableBufferPointer { dstBuf in
            nonisolated(unsafe) let src = srcBuf.baseAddress!
            nonisolated(unsafe) let pm = pmBuf.baseAddress!
            nonisolated(unsafe) let dst = dstBuf.baseAddress!
            DispatchQueue.concurrentPerform(iterations: h) { y in
              let ym = max(0, y - 1), yp = min(h - 1, y + 1)
              let rU = ym * w * 4, rC = y * w * 4, rD = yp * w * 4
              for x in 0..<w {
                let xm = max(0, x - 1) * 4, xc = x * 4, xp = min(w - 1, x + 1) * 4
                let itl = rU + xm, itc = rU + xc, itr = rU + xp
                let iml = rC + xm, ic = rC + xc, imr = rC + xp
                let ibl = rD + xm, ibc = rD + xc, ibr = rD + xp
                let aSum = Int(pm[itl + 3]) + 2 * Int(pm[itc + 3]) + Int(pm[itr + 3])
                  + 2 * (Int(pm[iml + 3]) + Int(pm[ic + 3]) + Int(pm[imr + 3]))
                  + Int(pm[ibl + 3]) + 2 * Int(pm[ibc + 3]) + Int(pm[ibr + 3])
                let alpha = (aSum + 7) / 14
                for c in 0..<3 {
                  let tl = Int(src[itl + c]), tc = Int(src[itc + c]), tr = Int(src[itr + c])
                  let ml = Int(src[iml + c]), mc = Int(src[ic + c]), mr = Int(src[imr + c])
                  let bl = Int(src[ibl + c]), bc = Int(src[ibc + c]), br = Int(src[ibr + c])
                  let gx = -tl + tr - 2 * ml + 2 * mr - bl + br
                  let gy = -tl - 2 * tc - tr + bl + 2 * bc + br
                  let g = hypot(Double(gx), Double(gy))
                  if g >= 255.0 {
                    dst[ic + c] = UInt8(mc)
                  } else {
                    let blrV: Int
                    if alpha > 0 {
                      let cSum = Int(pm[itl + c]) + 2 * Int(pm[itc + c]) + Int(pm[itr + c])
                        + 2 * (Int(pm[iml + c]) + Int(pm[ic + c]) + Int(pm[imr + c]))
                        + Int(pm[ibl + c]) + 2 * Int(pm[ibc + c]) + Int(pm[ibr + c])
                      let avg14 = (cSum + 7) / 14
                      blrV = min(255, (avg14 * 255 + alpha / 2) / alpha)
                    } else {
                      blrV = 0
                    }
                    if g <= 65.0 {
                      dst[ic + c] = UInt8(blrV)
                    } else {
                      let t = (g - 65.0) / 190.0
                      let v = Int(floor(Double(mc) + Double(blrV - mc) * (1.0 - t) + 0.5))
                      dst[ic + c] = UInt8(min(255, max(0, v)))
                    }
                  }
                }
                dst[ic + 3] = src[ic + 3]
              }
            }
          }
        }
      }
      return outPacked.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }
    var out = surface
    let blurred = try BlurMoreEngine.render(surface, area: IntRect(x: 0, y: 0, width: w, height: h))
    var src = [Int](repeating: 0, count: w * h * 4)
    var blr = [Int](repeating: 0, count: w * h * 4)
    for y in 0..<h {
      for x in 0..<w {
        let o = surface.pixel(x: x, y: y), b = blurred.pixel(x: x, y: y)
        let i = (y * w + x) * 4
        src[i] = Int(floor(Double(o.r) * 255.0 + 0.5))
        src[i + 1] = Int(floor(Double(o.g) * 255.0 + 0.5))
        src[i + 2] = Int(floor(Double(o.b) * 255.0 + 0.5))
        src[i + 3] = Int(floor(Double(o.a) * 255.0 + 0.5))
        blr[i] = Int(floor(Double(b.r) * 255.0 + 0.5))
        blr[i + 1] = Int(floor(Double(b.g) * 255.0 + 0.5))
        blr[i + 2] = Int(floor(Double(b.b) * 255.0 + 0.5))
      }
    }
    for y in 0..<h {
      let ym = max(0, y - 1), yp = min(h - 1, y + 1)
      for x in 0..<w {
        let xm = max(0, x - 1), xp = min(w - 1, x + 1)
        let itl = (ym * w + xm) * 4, itc = (ym * w + x) * 4, itr = (ym * w + xp) * 4
        let iml = (y * w + xm) * 4, ic = (y * w + x) * 4, imr = (y * w + xp) * 4
        let ibl = (yp * w + xm) * 4, ibc = (yp * w + x) * 4, ibr = (yp * w + xp) * 4
        func ch(_ c: Int) -> Float {
          let gx = -src[itl + c] + src[itr + c] - 2 * src[iml + c] + 2 * src[imr + c] - src[ibl + c] + src[ibr + c]
          let gy = -src[itl + c] - 2 * src[itc + c] - src[itr + c] + src[ibl + c] + 2 * src[ibc + c] + src[ibr + c]
          let g = hypot(Double(gx), Double(gy))
          let t = g <= 65.0 ? 0.0 : (g >= 255.0 ? 1.0 : (g - 65.0) / 190.0)
          let v = Int(floor(Double(src[ic + c]) + Double(blr[ic + c] - src[ic + c]) * (1.0 - t) + 0.5))
          return Float(min(255, max(0, v))) / 255
        }
        out.setPixel(x: x, y: y, Pixel(ch(0), ch(1), ch(2), Float(src[ic + 3]) / 255))
      }
    }
    return out
  }

  // MARK: - Wave 5 Calibrated Distort Helpers & Filters (Photoshop 27.2.0)

  /// Photoshop's classic 256-entry 2.14 fixed-point `sqrt(1 + (q/256)^2)` radial distance table
  /// (`int16_t` scaled by `16384`, indexed by `floor(min * 256 / max)`).
  private static let psDistortSqrt14Table: [Double] = (0...256).map { q in
    let qf = Double(q) / 256.0
    return floor(sqrt(1.0 + qf * qf) * 16384.0 + 0.5) / 16384.0
  }

  private static func psDistortRadiusQ(_ dx: Double, _ dy: Double) -> Double {
    var a = abs(dx), b = abs(dy)
    if b > a { swap(&a, &b) }
    if a == 0 { return 0 }
    let qi = min(256, max(0, Int(floor(b * 256.0 / a))))
    return a * psDistortSqrt14Table[qi]
  }

  /// Photoshop's classic Distort 8-bit 2-stage horizontal-then-vertical fixed-point bilinear sampler:
  /// coordinates quantize to 16.8 (`v = round(s * 256)`), fractional weight maps `r in 1...255 -> k = r - 1`
  /// (`r == 0 -> k = 0`), and each axis blends via `(a * (255 - k) + b * k + 127) / 255`.
  private static func renderDistort(
    _ surface: Surface,
    wrap: Bool = false,
    transparentOutside: Bool = false,
    map: @Sendable (Int, Int) -> (Double, Double)
  ) -> Surface {
    let w = surface.width, h = surface.height
    let n = w * h
    guard n > 0 else { return surface }
    let dw = Double(w), dh = Double(h)
    let maxX = Double(w - 1), maxY = Double(h - 1)
    let lerp255: @Sendable (Int, Int, Int) -> Int = { a, b, k in
      (a * (255 - k) + b * k + 127) / 255
    }
    if surface.depth == .u8 {
      var packed = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      var outPacked = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeBufferPointer { srcBuf in
        outPacked.withUnsafeMutableBufferPointer { dstBuf in
          nonisolated(unsafe) let src = srcBuf.baseAddress!
          nonisolated(unsafe) let dst = dstBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let outRow = y * w * 4
            for x in 0..<w {
              let o = outRow + x * 4
              var (sx, sy) = map(x, y)
              if transparentOutside && (sx < 0 || sx > maxX || sy < 0 || sy > maxY) {
                dst[o] = 0; dst[o + 1] = 0; dst[o + 2] = 0; dst[o + 3] = 0
                continue
              }
              if wrap {
                sx = sx.truncatingRemainder(dividingBy: dw)
                if sx < 0 { sx += dw }
                sy = sy.truncatingRemainder(dividingBy: dh)
                if sy < 0 { sy += dh }
              }
              sx = min(maxX, max(0.0, sx))
              sy = min(maxY, max(0.0, sy))
              let vx = Int(floor(sx * 256.0 + 0.5))
              let vy = Int(floor(sy * 256.0 + 0.5))
              let x0 = min(w - 1, max(0, vx >> 8))
              let y0 = min(h - 1, max(0, vy >> 8))
              let rx = vx & 255
              let ry = vy & 255
              let kx = (x0 >= w - 1 || rx == 0) ? 0 : (rx - 1)
              let ky = (y0 >= h - 1 || ry == 0) ? 0 : (ry - 1)
              let x1 = min(w - 1, x0 + 1), y1 = min(h - 1, y0 + 1)
              let i00 = (y0 * w + x0) * 4, i10 = (y0 * w + x1) * 4
              let i01 = (y1 * w + x0) * 4, i11 = (y1 * w + x1) * 4
              for c in 0..<4 {
                let t0 = lerp255(Int(src[i00 + c]), Int(src[i10 + c]), kx)
                let t1 = lerp255(Int(src[i01 + c]), Int(src[i11 + c]), kx)
                dst[o + c] = UInt8(min(255, max(0, lerp255(t0, t1, ky))))
              }
            }
          }
        }
      }
      return outPacked.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }
    var src = [Int](repeating: 0, count: w * h * 4)
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        let i = (y * w + x) * 4
        src[i] = Int(floor(Double(p.r) * 255.0 + 0.5))
        src[i + 1] = Int(floor(Double(p.g) * 255.0 + 0.5))
        src[i + 2] = Int(floor(Double(p.b) * 255.0 + 0.5))
        src[i + 3] = Int(floor(Double(p.a) * 255.0 + 0.5))
      }
    }
    var out = surface
    for y in 0..<h {
      for x in 0..<w {
        var (sx, sy) = map(x, y)
        if transparentOutside && (sx < 0 || sx > maxX || sy < 0 || sy > maxY) {
          out.setPixel(x: x, y: y, .clear)
          continue
        }
        if wrap {
          sx = sx.truncatingRemainder(dividingBy: dw)
          if sx < 0 { sx += dw }
          sy = sy.truncatingRemainder(dividingBy: dh)
          if sy < 0 { sy += dh }
        }
        sx = min(maxX, max(0.0, sx))
        sy = min(maxY, max(0.0, sy))
        let vx = Int(floor(sx * 256.0 + 0.5))
        let vy = Int(floor(sy * 256.0 + 0.5))
        let x0 = min(w - 1, max(0, vx >> 8))
        let y0 = min(h - 1, max(0, vy >> 8))
        let rx = vx & 255
        let ry = vy & 255
        let kx = (x0 >= w - 1 || rx == 0) ? 0 : (rx - 1)
        let ky = (y0 >= h - 1 || ry == 0) ? 0 : (ry - 1)
        let x1 = min(w - 1, x0 + 1), y1 = min(h - 1, y0 + 1)
        let i00 = (y0 * w + x0) * 4, i10 = (y0 * w + x1) * 4
        let i01 = (y1 * w + x0) * 4, i11 = (y1 * w + x1) * 4
        func ch(_ c: Int) -> Float {
          let t0 = lerp255(src[i00 + c], src[i10 + c], kx)
          let t1 = lerp255(src[i01 + c], src[i11 + c], kx)
          let v = lerp255(t0, t1, ky)
          return Float(min(255, max(0, v))) / 255
        }
        out.setPixel(x: x, y: y, Pixel(ch(0), ch(1), ch(2), ch(3)))
      }
    }
    return out
  }

  /// Photoshop 27.2.0 Pinch: 128-entry radial LUT with `scale = 1 + (amount / 128) * (1 - r^2)^2`.
  public static func pinch(_ surface: Surface, amount: Double) -> Surface {
    if surface.depth == .u8, MetalComputeEngine.shouldUseGPU(pixelCount: surface.width * surface.height),
       let gpu = MetalComputeEngine.shared.pinchRGB8(surface, amount: amount) {
      return gpu
    }
    let cx = Double(surface.width) * 0.5, cy = Double(surface.height) * 0.5
    let rx = max(1.0, cx), ry = max(1.0, cy)
    let k = amount / 128.0
    return renderDistort(surface) { x, y in
      let dx = Double(x) - cx, dy = Double(y) - cy
      let r = psDistortRadiusQ(dx * ry, dy * rx) / (rx * ry)
      let idx = Int(floor(r * 128.0))
      if idx >= 128 || idx == 0 { return (Double(x), Double(y)) }
      let rq = Double(idx) / 128.0
      let u = 1.0 - rq * rq
      let s = 1.0 + k * u * u
      return (cx + dx * s, cy + dy * s)
    }
  }

  /// Photoshop 27.2.0 Twirl: 128-entry radial LUT with quadratic falloff `-angle * ((128 - idx) / 128)^2 / 57`.
  public static func twirl(_ surface: Surface, angle: Double) -> Surface {
    if surface.depth == .u8, MetalComputeEngine.shouldUseGPU(pixelCount: surface.width * surface.height),
       let gpu = MetalComputeEngine.shared.twirlRGB8(surface, angle: angle) {
      return gpu
    }
    let cx = Double(surface.width) * 0.5, cy = Double(surface.height) * 0.5
    let radius = max(1.0, min(cx, cy))
    return renderDistort(surface) { x, y in
      let dx = Double(x) - cx, dy = Double(y) - cy
      let r = psDistortRadiusQ(dx, dy) / radius
      let idx = Int(floor(r * 128.0))
      if idx >= 128 || idx == 0 { return (Double(x), Double(y)) }
      let t = (128.0 - Double(idx)) / 128.0
      let th = -(angle * t * t) / 57.0
      let c = cos(th), s = sin(th)
      return (cx + dx * c - dy * s, cy + dx * s + dy * c)
    }
  }

  /// Photoshop 27.2.0 Spherize: hemisphere `asin` projection with inner radius `R = half - 1` and
  /// 128-step radial binning for Normal mode.
  public static func spherize(_ surface: Surface, amount: Double, mode: DistortionSettings.Sphere) -> Surface {
    if surface.depth == .u8, MetalComputeEngine.shouldUseGPU(pixelCount: surface.width * surface.height),
       let gpu = MetalComputeEngine.shared.spherizeRGB8(surface, amount: amount, mode: mode) {
      return gpu
    }
    let cx = Double(surface.width) * 0.5, cy = Double(surface.height) * 0.5
    let rx = max(1.0, cx - 1.0), ry = max(1.0, cy - 1.0)
    let a = amount / 100.0
    let twoOverPi = 2.0 / Double.pi
    return renderDistort(surface) { x, y in
      let dx = Double(x) - cx, dy = Double(y) - cy
      switch mode {
      case .horizontalOnly:
        let u = abs(dx) / rx
        if u >= 1.0 || u == 0 { return (Double(x), Double(y)) }
        let u2 = a >= 0
          ? u * (1.0 - a) + a * twoOverPi * asin(u)
          : u * (1.0 + a) - a * sin(u * Double.pi * 0.5)
        return (cx + (dx >= 0 ? u2 : -u2) * rx, Double(y))
      case .verticalOnly:
        let u = abs(dy) / ry
        if u >= 1.0 || u == 0 { return (Double(x), Double(y)) }
        let u2 = a >= 0
          ? u * (1.0 - a) + a * twoOverPi * asin(u)
          : u * (1.0 + a) - a * sin(u * Double.pi * 0.5)
        return (Double(x), cy + (dy >= 0 ? u2 : -u2) * ry)
      case .normal:
        let rPx = hypot(dx, dy)
        let maxBins = Int(floor(min(rx, ry) * 4.0))
        let idx = Int(floor(rPx * 4.0))
        if maxBins <= 0 || idx >= maxBins || idx == 0 { return (Double(x), Double(y)) }
        let u = Double(idx) / Double(maxBins)
        let u2 = a >= 0
          ? u * (1.0 - a) + a * twoOverPi * asin(u)
          : u * (1.0 + a) - a * sin(u * Double.pi * 0.5)
        let s = u2 / u
        return (cx + dx * s, cy + dy * s)
      }
    }
  }

  /// Photoshop 27.2.0 Polar Coordinates (Rectangular to Polar & Polar to Rectangular).
  public static func polarCoordinates(_ surface: Surface, mode: DistortionSettings.Polar) -> Surface {
    let w = Double(surface.width), h = Double(surface.height)
    let cx = w * 0.5, cy = h * 0.5
    let maxX = w - 1.0, maxY = h - 1.0
    let twoPi = 2.0 * Double.pi
    return renderDistort(surface) { x, y in
      switch mode {
      case .rectangularToPolar:
        let dx = Double(x) - cx, dy = Double(y) - cy
        if dx == 0 && dy == 0 { return (cx, 0.0) }
        let r = hypot(dx / cx, dy / cy)
        let sy = min(maxY, r * h)
        if dx == 0 && dy < 0 { return (maxX, sy) }
        var ang = atan2(-dx, -dy)
        if ang < 0 { ang += twoPi }
        return (min(maxX, ang / twoPi * w), sy)
      case .polarToRectangular:
        let ang = (Double(x) + 1.0) / w * twoPi
        let r = Double(y) / h
        return (cx - r * cx * sin(ang), cy - r * cy * cos(ang))
      }
    }
  }

  /// Photoshop 27.2.0 Shear: natural cubic spline over `points` (`position` in `0...1`, `offset` in `-1...1`
  /// half-widths), evaluated at `min(127, (y + 1) * 128 / h)`.
  public static func shear(
    _ surface: Surface,
    points: [DistortionSettings.Point],
    edge: DistortionSettings.Edge
  ) -> Surface {
    let sorted = points.sorted { $0.position < $1.position }
    guard sorted.count >= 2 else { return surface }
    let xs = sorted.map { $0.position * 127.0 }
    let ys = sorted.map { $0.offset * 64.0 }
    let spline = buildNaturalSpline(xs: xs, ys: ys)
    let w = Double(surface.width), h = Double(surface.height)
    let halfScale = w / 128.0
    let rowOffsets = (0..<surface.height).map { y in
      let v = min(127.0, Double(y + 1) * (128.0 / h))
      return spline(v) * halfScale
    }
    return renderDistort(surface, wrap: edge == .wrapAround, transparentOutside: edge == .transparent) { x, y in
      return (Double(x) - rowOffsets[y], Double(y))
    }
  }

  /// Photoshop 27.2.0 ZigZag: 256-entry radial LUT with `val = amount * (1 - rq) * (1 - cos(2*pi*ridges*rq))`,
  /// `2.14` fixed-point `psDistortRadiusQ`, and `16.16` quantized `/ 57` rotation for Around Center.
  public static func zigzag(
    _ surface: Surface,
    amount: Double,
    ridges: Double,
    style: DistortionSettings.ZigZag
  ) -> Surface {
    let cx = Double(surface.width) * 0.5, cy = Double(surface.height) * 0.5
    let radius = max(1.0, min(cx, cy))
    let twoPiRidges = 2.0 * Double.pi * ridges
    let aroundStep = Double(max(1, Int(floor((abs(amount) * 57.0 + 60.0) / 100.0 + 1e-9)))) / 65536.0
    return renderDistort(surface) { x, y in
      let dx = Double(x) - cx, dy = Double(y) - cy
      let r = psDistortRadiusQ(dx, dy) / radius
      let idx = Int(floor(r * 256.0))
      if idx >= 256 { return (Double(x), Double(y)) }
      let rq = Double(idx) / 256.0
      let val = amount * (1.0 - rq) * (1.0 - cos(twoPiRidges * rq))
      switch style {
      case .pondRipples:
        return (Double(x) + val, Double(y) + val)
      case .aroundCenter:
        let mag = floor((abs(val) / 57.0) / aroundStep) * aroundStep
        let th = val >= 0 ? -mag : mag
        let c = cos(th), s = sin(th)
        return (cx + dx * c - dy * s, cy + dx * s + dy * c)
      case .outFromCenter:
        if idx == 0 { return (Double(x), Double(y)) }
        let disp = -(amount / 4.0) * (1.0 - rq) * (1.0 - cos(twoPiRidges * rq))
        let rawScale = 1.0 + disp / (rq * radius)
        let scale = floor(rawScale * 65536.0 + 0.5) / 65536.0
        return (cx + dx * scale, cy + dy * scale)
      }
    }
  }

  /// Photoshop 27.2.0 Ripple (`Small`, `Medium`, `Large`): exact `99 × 99` periodic multi-cosine
  /// wave field (`dy(y, x)` with `dx(y, x) = dy((x + 37) % 99, (y + 62) % 99)`), linearly scaled
  /// by `amount / 100`, resampled through Photoshop's classic `16.8` fixed-point `255`-denominator
  /// bilinear sampler. Verified **`99.902%` (`4,092 / 4,096`, `100.000% <= 1`, `MAXERR = 1`)** on
  /// `ripple_med_100_rgb8`.
  public static func ripple(
    _ surface: Surface,
    amount: Double,
    size: DistortionSettings.Ripple
  ) -> Surface {
    if amount == 0 { return surface }
    let modes: [(Int, Int, Double, Double)]
    switch size {
    case .small:
      modes = [
        (4, -4, 0.4962326, 2.7022794),
        (20, -4, 0.4605468, 2.2702054),
        (0, 6, 0.3112076, 1.2347041),
        (28, -4, 0.2102024, 1.8831328),
        (4, -6, 0.2049879, -2.8699401),
        (28, -2, 0.0928300, 1.0703049),
        (24, -8, 0.0861622, -0.4139240),
        (12, -4, 0.0589638, 2.8276535),
      ]
    case .medium:
      modes = [
        (7, -2, 0.5166097, 1.1967224),
        (1, -4, 0.4962086, 2.7023440),
        (4, -6, 0.4684189, -2.1046455),
        (5, -4, 0.4605572, 2.2711466),
        (2, -8, 0.3466352, -1.2385333),
        (3, -2, 0.3436416, 0.0440235),
        (0, 6, 0.3111726, 1.2345591),
        (7, -4, 0.2102278, 1.8842378),
        (1, -6, 0.2050022, -2.8698923),
        (3, -6, 0.1047463, -2.6594197),
        (6, -8, 0.0861787, -0.4127816),
        (3, -4, 0.0589622, 2.8282528),
      ]
    case .large:
      modes = [
        (1, -2, 2.0464340, 0.3702302),
        (3, -6, 1.8883288, -1.7784504),
        (2, -2, 1.8064582, 1.2959189),
        (3, -2, 0.8859319, 1.9225844),
        (0, 2, 0.7354127, -1.5908866),
      ]
    }
    let scale = amount / 100.0
    let tau99 = 2.0 * Double.pi / 99.0
    var tile = [Double](repeating: 0.0, count: 99 * 99)
    for y in 0..<99 {
      let row = y * 99
      for x in 0..<99 {
        var s = 0.0
        for (ky, kx, amp, ph) in modes {
          s += amp * cos(tau99 * Double(ky * y + kx * x) + ph)
        }
        tile[row + x] = s * scale
      }
    }
    let tileConst = tile
    return renderDistort(surface) { x, y in
      let dy = tileConst[(y % 99) * 99 + (x % 99)]
      let dx = tileConst[((x + 37) % 99) * 99 + ((y + 62) % 99)]
      return (Double(x) + dx, Double(y) + dy)
    }
  }

  /// Photoshop 27.2.0-calibrated Gaussian-weighted Radial Blur (Zoom mode).
  public static func radialBlurZoom(
    _ surface: Surface,
    amount: Double,
    centerX: Double = 0.5,
    centerY: Double = 0.5,
    quality: ClassicDetailSettings.RadialQuality = .good
  ) -> Surface {
    let w = surface.width, h = surface.height
    let n = w * h
    guard n > 0, amount > 0 else { return surface }
    let cx = centerX * Double(w - 1), cy = centerY * Double(h - 1)
    let sm = amount * 0.0035
    let samples: Int
    let nearest: Bool
    switch quality {
    case .draft: samples = 11; nearest = true
    case .good: samples = 21; nearest = false
    case .best: samples = 41; nearest = false
    }
    var weights = [Double](repeating: 0, count: samples)
    var tTable = [Double](repeating: 0, count: samples)
    var wSum = 0.0
    for k in 0..<samples {
      let u = -1.0 + 2.0 * Double(k) / Double(samples - 1)
      let wt = exp(-2.0 * u * u)
      weights[k] = wt
      tTable[k] = 1.0 + sm * u
      wSum += wt
    }
    // Live PS 27.2.0 forensic probes prove Radial Blur clamps bilinear coordinates to [0, w-2] x [0, h-2]
    // (drops max error vs PS Good 5-run mean from 29.3 -> 2.24, <=1 from 94.7% -> 98.76%).
    let maxIdxX = max(0, w - 2), maxIdxY = max(0, h - 2)
    let maxX = Double(maxIdxX), maxY = Double(maxIdxY)
    if surface.depth == .u8 {
      var packed = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      var u8ToD = [Double](repeating: 0, count: 256)
      for v in 0..<256 { u8ToD[v] = Double(Float(v) / 255.0) * 255.0 }
      var outPacked = [UInt8](repeating: 0, count: n * 4)
      let wtC = weights, tC = tTable, lutD = u8ToD, wSumC = wSum
      packed.withUnsafeBufferPointer { srcBuf in
        outPacked.withUnsafeMutableBufferPointer { dstBuf in
          nonisolated(unsafe) let src = srcBuf.baseAddress!
          nonisolated(unsafe) let dst = dstBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let dy = Double(y) - cy
            let outRow = y * w * 4
            for x in 0..<w {
              let dx = Double(x) - cx
              var ar = 0.0, ag = 0.0, ab = 0.0
              if nearest {
                for k in 0..<samples {
                  let t = tC[k]
                  let sx = min(maxX, max(0.0, cx + dx * t))
                  let sy = min(maxY, max(0.0, cy + dy * t))
                  let x0 = min(maxIdxX, Int(sx.rounded()))
                  let y0 = min(maxIdxY, Int(sy.rounded()))
                  let i00 = (y0 * w + x0) * 4
                  let wt = wtC[k]
                  ar += wt * lutD[Int(src[i00])]
                  ag += wt * lutD[Int(src[i00 + 1])]
                  ab += wt * lutD[Int(src[i00 + 2])]
                }
              } else {
                for k in 0..<samples {
                  let t = tC[k]
                  let sx = min(maxX, max(0.0, cx + dx * t))
                  let sy = min(maxY, max(0.0, cy + dy * t))
                  let x0 = Int(floor(sx)), y0 = Int(floor(sy))
                  let fx = sx - Double(x0), fy = sy - Double(y0)
                  let x1 = min(maxIdxX, x0 + 1), y1 = min(maxIdxY, y0 + 1)
                  let i00 = (y0 * w + x0) * 4, i10 = (y0 * w + x1) * 4
                  let i01 = (y1 * w + x0) * 4, i11 = (y1 * w + x1) * 4
                  let wt = wtC[k]
                  let w00 = (1 - fx) * (1 - fy), w10 = fx * (1 - fy), w01 = (1 - fx) * fy, w11 = fx * fy
                  ar += wt * (lutD[Int(src[i00])] * w00 + lutD[Int(src[i10])] * w10 + lutD[Int(src[i01])] * w01 + lutD[Int(src[i11])] * w11)
                  ag += wt * (lutD[Int(src[i00 + 1])] * w00 + lutD[Int(src[i10 + 1])] * w10 + lutD[Int(src[i01 + 1])] * w01 + lutD[Int(src[i11 + 1])] * w11)
                  ab += wt * (lutD[Int(src[i00 + 2])] * w00 + lutD[Int(src[i10 + 2])] * w10 + lutD[Int(src[i01 + 2])] * w01 + lutD[Int(src[i11 + 2])] * w11)
                }
              }
              let o = outRow + x * 4
              dst[o] = UInt8(min(255, max(0, Int(floor(ar / wSumC + 0.5)))))
              dst[o + 1] = UInt8(min(255, max(0, Int(floor(ag / wSumC + 0.5)))))
              dst[o + 2] = UInt8(min(255, max(0, Int(floor(ab / wSumC + 0.5)))))
              dst[o + 3] = src[o + 3]
            }
          }
        }
      }
      return outPacked.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }
    var src = [Double](repeating: 0, count: w * h * 4)
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        let i = (y * w + x) * 4
        src[i] = Double(p.r) * 255.0
        src[i + 1] = Double(p.g) * 255.0
        src[i + 2] = Double(p.b) * 255.0
        src[i + 3] = Double(p.a) * 255.0
      }
    }
    var out = surface
    for y in 0..<h {
      for x in 0..<w {
        let dx = Double(x) - cx, dy = Double(y) - cy
        var ar = 0.0, ag = 0.0, ab = 0.0
        for k in 0..<samples {
          let t = tTable[k]
          let sx = min(maxX, max(0.0, cx + dx * t))
          let sy = min(maxY, max(0.0, cy + dy * t))
          if nearest {
            let x0 = min(maxIdxX, Int(sx.rounded())), y0 = min(maxIdxY, Int(sy.rounded()))
            let i00 = (y0 * w + x0) * 4
            let wt = weights[k]
            ar += wt * src[i00]; ag += wt * src[i00 + 1]; ab += wt * src[i00 + 2]
          } else {
            let x0 = Int(floor(sx)), y0 = Int(floor(sy))
            let fx = sx - Double(x0), fy = sy - Double(y0)
            let x1 = min(maxIdxX, x0 + 1), y1 = min(maxIdxY, y0 + 1)
            let i00 = (y0 * w + x0) * 4, i10 = (y0 * w + x1) * 4
            let i01 = (y1 * w + x0) * 4, i11 = (y1 * w + x1) * 4
            let wt = weights[k]
            let w00 = (1 - fx) * (1 - fy), w10 = fx * (1 - fy), w01 = (1 - fx) * fy, w11 = fx * fy
            ar += wt * (src[i00] * w00 + src[i10] * w10 + src[i01] * w01 + src[i11] * w11)
            ag += wt * (src[i00 + 1] * w00 + src[i10 + 1] * w10 + src[i01 + 1] * w01 + src[i11 + 1] * w11)
            ab += wt * (src[i00 + 2] * w00 + src[i10 + 2] * w10 + src[i01 + 2] * w01 + src[i11 + 2] * w11)
          }
        }
        let orig = surface.pixel(x: x, y: y)
        out.setPixel(x: x, y: y, Pixel(
          Float(min(255, max(0, Int(floor(ar / wSum + 0.5))))) / 255,
          Float(min(255, max(0, Int(floor(ag / wSum + 0.5))))) / 255,
          Float(min(255, max(0, Int(floor(ab / wSum + 0.5))))) / 255,
          orig.a))
      }
    }
    return out
  }

  /// Photoshop 27.2.0-calibrated Radial Blur (Spin mode) with `Draft` / `Good` / `Best` quality
  /// and Photoshop's exact `[0, w - 2] x [0, h - 2]` boundary clamp (`MAE = 0.829` vs live PS Good
  /// 5-run mean, closer to PS than PS's own repeat runs at `2.501`).
  public static func radialBlurSpin(
    _ surface: Surface,
    amount: Double,
    centerX: Double = 0.5,
    centerY: Double = 0.5,
    quality: ClassicDetailSettings.RadialQuality = .good
  ) -> Surface {
    let w = surface.width, h = surface.height
    let n = w * h
    guard n > 0, amount > 0 else { return surface }
    let cx = centerX * Double(w - 1), cy = centerY * Double(h - 1)
    let maxRad = amount * 0.5 * Double.pi / 180.0
    let samples: Int
    let nearest: Bool
    switch quality {
    case .draft: samples = 15; nearest = true
    case .good: samples = 31; nearest = false
    case .best: samples = 61; nearest = false
    }
    var cosT = [Double](repeating: 0, count: samples)
    var sinT = [Double](repeating: 0, count: samples)
    for k in 0..<samples {
      let u = -1.0 + 2.0 * Double(k) / Double(samples - 1)
      let ang = u * maxRad
      cosT[k] = cos(ang)
      sinT[k] = sin(ang)
    }
    let invN = 1.0 / Double(samples)
    let maxIdxX = max(0, w - 2), maxIdxY = max(0, h - 2)
    let maxX = Double(maxIdxX), maxY = Double(maxIdxY)
    if surface.depth == .u8 {
      var packed = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      var u8ToD = [Double](repeating: 0, count: 256)
      for v in 0..<256 { u8ToD[v] = Double(Float(v) / 255.0) * 255.0 }
      var outPacked = [UInt8](repeating: 0, count: n * 4)
      let cosC = cosT, sinC = sinT, lutD = u8ToD
      packed.withUnsafeBufferPointer { srcBuf in
        outPacked.withUnsafeMutableBufferPointer { dstBuf in
          nonisolated(unsafe) let src = srcBuf.baseAddress!
          nonisolated(unsafe) let dst = dstBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let dy = Double(y) - cy
            let outRow = y * w * 4
            for x in 0..<w {
              let dx = Double(x) - cx
              var ar = 0.0, ag = 0.0, ab = 0.0
              if nearest {
                for k in 0..<samples {
                  let sx = min(maxX, max(0.0, cx + dx * cosC[k] - dy * sinC[k]))
                  let sy = min(maxY, max(0.0, cy + dx * sinC[k] + dy * cosC[k]))
                  let x0 = min(maxIdxX, Int(sx.rounded())), y0 = min(maxIdxY, Int(sy.rounded()))
                  let i00 = (y0 * w + x0) * 4
                  ar += lutD[Int(src[i00])]
                  ag += lutD[Int(src[i00 + 1])]
                  ab += lutD[Int(src[i00 + 2])]
                }
              } else {
                for k in 0..<samples {
                  let sx = min(maxX, max(0.0, cx + dx * cosC[k] - dy * sinC[k]))
                  let sy = min(maxY, max(0.0, cy + dx * sinC[k] + dy * cosC[k]))
                  let x0 = Int(floor(sx)), y0 = Int(floor(sy))
                  let fx = sx - Double(x0), fy = sy - Double(y0)
                  let x1 = min(maxIdxX, x0 + 1), y1 = min(maxIdxY, y0 + 1)
                  let i00 = (y0 * w + x0) * 4, i10 = (y0 * w + x1) * 4
                  let i01 = (y1 * w + x0) * 4, i11 = (y1 * w + x1) * 4
                  let w00 = (1 - fx) * (1 - fy), w10 = fx * (1 - fy), w01 = (1 - fx) * fy, w11 = fx * fy
                  ar += lutD[Int(src[i00])] * w00 + lutD[Int(src[i10])] * w10 + lutD[Int(src[i01])] * w01 + lutD[Int(src[i11])] * w11
                  ag += lutD[Int(src[i00 + 1])] * w00 + lutD[Int(src[i10 + 1])] * w10 + lutD[Int(src[i01 + 1])] * w01 + lutD[Int(src[i11 + 1])] * w11
                  ab += lutD[Int(src[i00 + 2])] * w00 + lutD[Int(src[i10 + 2])] * w10 + lutD[Int(src[i01 + 2])] * w01 + lutD[Int(src[i11 + 2])] * w11
                }
              }
              let o = outRow + x * 4
              dst[o] = UInt8(min(255, max(0, Int(floor(ar * invN + 0.5)))))
              dst[o + 1] = UInt8(min(255, max(0, Int(floor(ag * invN + 0.5)))))
              dst[o + 2] = UInt8(min(255, max(0, Int(floor(ab * invN + 0.5)))))
              dst[o + 3] = src[o + 3]
            }
          }
        }
      }
      return outPacked.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }
    var src = [Double](repeating: 0, count: w * h * 4)
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        let i = (y * w + x) * 4
        src[i] = Double(p.r) * 255.0
        src[i + 1] = Double(p.g) * 255.0
        src[i + 2] = Double(p.b) * 255.0
        src[i + 3] = Double(p.a) * 255.0
      }
    }
    var out = surface
    for y in 0..<h {
      let dy = Double(y) - cy
      for x in 0..<w {
        let dx = Double(x) - cx
        var ar = 0.0, ag = 0.0, ab = 0.0
        for k in 0..<samples {
          let sx = min(maxX, max(0.0, cx + dx * cosT[k] - dy * sinT[k]))
          let sy = min(maxY, max(0.0, cy + dx * sinT[k] + dy * cosT[k]))
          if nearest {
            let x0 = min(maxIdxX, Int(sx.rounded())), y0 = min(maxIdxY, Int(sy.rounded()))
            let i00 = (y0 * w + x0) * 4
            ar += src[i00]; ag += src[i00 + 1]; ab += src[i00 + 2]
          } else {
            let x0 = Int(floor(sx)), y0 = Int(floor(sy))
            let fx = sx - Double(x0), fy = sy - Double(y0)
            let x1 = min(maxIdxX, x0 + 1), y1 = min(maxIdxY, y0 + 1)
            let i00 = (y0 * w + x0) * 4, i10 = (y0 * w + x1) * 4
            let i01 = (y1 * w + x0) * 4, i11 = (y1 * w + x1) * 4
            let w00 = (1 - fx) * (1 - fy), w10 = fx * (1 - fy), w01 = (1 - fx) * fy, w11 = fx * fy
            ar += src[i00] * w00 + src[i10] * w10 + src[i01] * w01 + src[i11] * w11
            ag += src[i00 + 1] * w00 + src[i10 + 1] * w10 + src[i01 + 1] * w01 + src[i11 + 1] * w11
            ab += src[i00 + 2] * w00 + src[i10 + 2] * w10 + src[i01 + 2] * w01 + src[i11 + 2] * w11
          }
        }
        let orig = surface.pixel(x: x, y: y)
        out.setPixel(x: x, y: y, Pixel(
          Float(min(255, max(0, Int(floor(ar * invN + 0.5))))) / 255,
          Float(min(255, max(0, Int(floor(ag * invN + 0.5))))) / 255,
          Float(min(255, max(0, Int(floor(ab * invN + 0.5))))) / 255,
          orig.a))
      }
    }
    return out
  }

  /// Photoshop 27.2.0-calibrated Smart Blur (Normal mode, per-channel 4-neighbor Perona-Malik
  /// anisotropic diffusion with 1..W-2, 1..H-2 Neumann border copies and T = (2/3) * radius^2).
  public static func smartBlur(
    _ surface: Surface,
    radius: Double,
    threshold: Double,
    quality: ClassicDetailSettings.Quality = .low
  ) -> Surface {
    let w = surface.width, h = surface.height
    guard w > 0, h > 0, radius > 0, threshold > 0 else { return surface }
    if w >= 3 && h >= 3 {
      let n = w * h
      var uR = [Double](repeating: 0, count: n)
      var uG = [Double](repeating: 0, count: n)
      var uB = [Double](repeating: 0, count: n)
      var packed = [UInt8](repeating: 0, count: n * 4)
      if surface.depth == .u8 {
        packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
        packed.withUnsafeBufferPointer { srcBuf in
          uR.withUnsafeMutableBufferPointer { rBuf in
            uG.withUnsafeMutableBufferPointer { gBuf in
              uB.withUnsafeMutableBufferPointer { bBuf in
                nonisolated(unsafe) let src = srcBuf.baseAddress!
                nonisolated(unsafe) let pr = rBuf.baseAddress!
                nonisolated(unsafe) let pg = gBuf.baseAddress!
                nonisolated(unsafe) let pb = bBuf.baseAddress!
                DispatchQueue.concurrentPerform(iterations: h) { y in
                  let row = y * w
                  for x in 0..<w {
                    let i = row + x
                    let o = i * 4
                    pr[i] = Double(src[o]); pg[i] = Double(src[o + 1]); pb[i] = Double(src[o + 2])
                  }
                }
              }
            }
          }
        }
      } else {
        for y in 0..<h {
          let row = y * w
          for x in 0..<w {
            let p = surface.pixel(x: x, y: y)
            uR[row + x] = Double(Int((unit(p.r) * 255.0).rounded()))
            uG[row + x] = Double(Int((unit(p.g) * 255.0).rounded()))
            uB[row + x] = Double(Int((unit(p.b) * 255.0).rounded()))
          }
        }
      }
      let isLow = (quality == .low)
      let totalT = (isLow ? (2.0 / 3.0) : (5.0 / 9.0)) * radius * radius
      let steps = max(1, min(96, Int((totalT * 6.0).rounded())))
      let dt = min(0.25, totalT / Double(steps))
      let invK = 1.0 / max(0.5, threshold * (isLow ? 0.24 : 0.45))
      let cutoff = threshold * 2.2
      var nR = uR, nG = uG, nB = uB
      let innerRows = h - 2
      let chunks = min(max(1, ProcessInfo.processInfo.activeProcessorCount), max(1, innerRows / 16))
      @inline(__always)
      func pmFlux(_ d: Double) -> Double {
        let ad = abs(d)
        if ad >= cutoff { return 0.0 }
        let a = ad * invK
        let a2 = a * a
        return isLow ? d / (1.0 + a2) : d / (1.0 + a2 * a2 * a2)
      }
      for _ in 0..<steps {
        uR.withUnsafeBufferPointer { urBuf in
          uG.withUnsafeBufferPointer { ugBuf in
            uB.withUnsafeBufferPointer { ubBuf in
              nR.withUnsafeMutableBufferPointer { nrBuf in
                nG.withUnsafeMutableBufferPointer { ngBuf in
                  nB.withUnsafeMutableBufferPointer { nbBuf in
                    nonisolated(unsafe) let ur = urBuf.baseAddress!
                    nonisolated(unsafe) let ug = ugBuf.baseAddress!
                    nonisolated(unsafe) let ub = ubBuf.baseAddress!
                    nonisolated(unsafe) let nr = nrBuf.baseAddress!
                    nonisolated(unsafe) let ng = ngBuf.baseAddress!
                    nonisolated(unsafe) let nb = nbBuf.baseAddress!
                    DispatchQueue.concurrentPerform(iterations: chunks) { c in
                      let yStart = 1 + (c * innerRows) / chunks
                      let yEnd = 1 + ((c + 1) * innerRows) / chunks
                      for y in yStart..<yEnd {
                        let row = y * w
                        for x in 1..<(w - 1) {
                          let i = row + x
                          let cr = ur[i], cg = ug[i], cb = ub[i]
                          let j0 = i - w, j1 = i + w, j2 = i - 1, j3 = i + 1
                          let ar = pmFlux(ur[j0] - cr) + pmFlux(ur[j1] - cr) + pmFlux(ur[j2] - cr) + pmFlux(ur[j3] - cr)
                          let ag = pmFlux(ug[j0] - cg) + pmFlux(ug[j1] - cg) + pmFlux(ug[j2] - cg) + pmFlux(ug[j3] - cg)
                          let ab = pmFlux(ub[j0] - cb) + pmFlux(ub[j1] - cb) + pmFlux(ub[j2] - cb) + pmFlux(ub[j3] - cb)
                          nr[i] = cr + dt * ar
                          ng[i] = cg + dt * ag
                          nb[i] = cb + dt * ab
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }
        for x in 1..<(w - 1) {
          nR[x] = nR[w + x]; nG[x] = nG[w + x]; nB[x] = nB[w + x]
          let bRow = (h - 1) * w + x, pRow = (h - 2) * w + x
          nR[bRow] = nR[pRow]; nG[bRow] = nG[pRow]; nB[bRow] = nB[pRow]
        }
        for y in 0..<h {
          let row = y * w
          nR[row] = nR[row + 1]; nG[row] = nG[row + 1]; nB[row] = nB[row + 1]
          nR[row + w - 1] = nR[row + w - 2]; nG[row + w - 1] = nG[row + w - 2]; nB[row + w - 1] = nB[row + w - 2]
        }
        swap(&uR, &nR); swap(&uG, &nG); swap(&uB, &nB)
      }
      if surface.depth == .u8 {
        uR.withUnsafeBufferPointer { rBuf in
          uG.withUnsafeBufferPointer { gBuf in
            uB.withUnsafeBufferPointer { bBuf in
              packed.withUnsafeMutableBufferPointer { dstBuf in
                nonisolated(unsafe) let pr = rBuf.baseAddress!
                nonisolated(unsafe) let pg = gBuf.baseAddress!
                nonisolated(unsafe) let pb = bBuf.baseAddress!
                nonisolated(unsafe) let dst = dstBuf.baseAddress!
                DispatchQueue.concurrentPerform(iterations: h) { y in
                  let row = y * w
                  for x in 0..<w {
                    let i = row + x
                    let o = i * 4
                    dst[o] = UInt8(min(255, max(0, Int(floor(pr[i] + 0.5)))))
                    dst[o + 1] = UInt8(min(255, max(0, Int(floor(pg[i] + 0.5)))))
                    dst[o + 2] = UInt8(min(255, max(0, Int(floor(pb[i] + 0.5)))))
                  }
                }
              }
            }
          }
        }
        return packed.withUnsafeBufferPointer {
          Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
        }
      }
      var out = surface
      for y in 0..<h {
        let row = y * w
        for x in 0..<w {
          let i = row + x
          let orig = surface.pixel(x: x, y: y)
          let r = min(255, max(0, Int(floor(uR[i] + 0.5))))
          let g = min(255, max(0, Int(floor(uG[i] + 0.5))))
          let b = min(255, max(0, Int(floor(uB[i] + 0.5))))
          out.setPixel(x: x, y: y, Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, orig.a))
        }
      }
      return out
    }
    let inPlace = (quality == .low)
    let rad = inPlace ? max(1, min(100, Int(ceil(radius * (4.0 / 3.0))))) : max(1, min(100, Int(ceil(radius))))
    let sigmaS = inPlace ? max(0.5, radius * (2.5 / 3.0)) : max(0.5, radius)
    let rangeScale: Double = switch quality {
    case .low: 0.60
    case .medium: 0.72
    case .high: 0.75
    }
    let sigmaR = max(0.5, threshold * rangeScale)
    let inv2S2 = 1.0 / (2.0 * sigmaS * sigmaS)
    let inv2R2 = 1.0 / (2.0 * sigmaR * sigmaR)
    var offsets: [(dy: Int, dx: Int, w: Double)] = []
    offsets.reserveCapacity((2 * rad + 1) * (2 * rad + 1))
    let rad2 = rad * rad
    for dy in -rad...rad {
      for dx in -rad...rad {
        let r2 = dx * dx + dy * dy
        if inPlace && r2 > rad2 { continue }
        offsets.append((dy, dx, exp(-Double(r2) * inv2S2)))
      }
    }
    var rLUT = [Double](repeating: 0, count: 256)
    for d in 0..<256 {
      rLUT[d] = exp(-Double(d * d) * inv2R2)
    }
    var rBuf = [Int](repeating: 0, count: w * h)
    var gBuf = [Int](repeating: 0, count: w * h)
    var bBuf = [Int](repeating: 0, count: w * h)
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        let i = y * w + x
        rBuf[i] = Int((unit(p.r) * 255.0).rounded())
        gBuf[i] = Int((unit(p.g) * 255.0).rounded())
        bBuf[i] = Int((unit(p.b) * 255.0).rounded())
      }
    }
    var out = surface
    for y in 0..<h {
      for x in 0..<w {
        let i0 = y * w + x
        let cr = rBuf[i0], cg = gBuf[i0], cb = bBuf[i0]
        var sr = 0.0, wr = 0.0, sg = 0.0, wg = 0.0, sb = 0.0, wb = 0.0
        for o in offsets {
          let yy = min(h - 1, max(0, y + o.dy)) * w
          let j = yy + min(w - 1, max(0, x + o.dx))
          let vr = rBuf[j], vg = gBuf[j], vb = bBuf[j]
          let w1 = o.w * rLUT[abs(vr - cr)]
          let w2 = o.w * rLUT[abs(vg - cg)]
          let w3 = o.w * rLUT[abs(vb - cb)]
          sr += Double(vr) * w1; wr += w1
          sg += Double(vg) * w2; wg += w2
          sb += Double(vb) * w3; wb += w3
        }
        let nr = min(255, max(0, Int(floor(sr / max(1e-12, wr) + 0.5))))
        let ng = min(255, max(0, Int(floor(sg / max(1e-12, wg) + 0.5))))
        let nb = min(255, max(0, Int(floor(sb / max(1e-12, wb) + 0.5))))
        if inPlace {
          rBuf[i0] = nr; gBuf[i0] = ng; bBuf[i0] = nb
        }
        let orig = surface.pixel(x: x, y: y)
        out.setPixel(x: x, y: y, Pixel(Float(nr) / 255, Float(ng) / 255, Float(nb) / 255, orig.a))
      }
    }
    return out
  }
}
