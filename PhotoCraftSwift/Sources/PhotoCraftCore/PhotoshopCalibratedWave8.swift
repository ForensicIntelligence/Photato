import Foundation

/// Wave 8 (Build 1069) Photoshop 2026 (27.2.0) calibrated adjustments & multi-radius filters:
/// - `gradientMap`: 15-bit working-grid `30/59/11` luminance + rounded 4,097-entry Hermite LUT (100.000% bit-exact).
/// - `autoColor`: Find Dark & Light Colors (0.1% clip) + Snap Neutral Midtones gamma (100.000% <= 1 byte).
/// - `gaussianBlurBSpline5`: continuous 5-order B-spline separable blur for `radius > 4.0` (100.000% <= 1 byte).
/// - `colorHalftone`: classic Photoshop snapped half-pixel rotated-lattice supersampled dot screen.
extension PhotoshopCalibratedEngine {
  private static func w8Unit(_ x: Float) -> Float { min(1, max(0, x)) }
  private static func w8U8To15(_ v8: Int) -> Int { (v8 * 32_768 + 127) / 255 }
  private static func w815ToU8(_ v15: Int) -> Int { min(255, max(0, (v15 * 255 + 16_384) >> 15)) }

  private static func w8BuildGradientLUT8(_ def: GradientDefinition) -> [(Int, Int, Int)] {
    struct Stop {
      let position: Int
      let midpoint: Int
      let value: [Double]
    }
    let stops = def.colors.enumerated().sorted {
      $0.element.position == $1.element.position ? $0.offset < $1.offset : $0.element.position < $1.element.position
    }.map { _, stop -> Stop in
      let color = stop.color.resolved(foreground: .black, background: .white)
      return Stop(
        position: Int((stop.position * 4096).rounded()),
        midpoint: min(95, max(5, Int((stop.midpoint * 100).rounded()))),
        value: [color.r, color.g, color.b].map { Double(w8Unit($0)) * 255.0 })
    }
    let smoothness = Double((def.smoothness * 4096).rounded()) / 4096.0
    var lut = [(Int, Int, Int)](repeating: (0, 0, 0), count: 4097)
    var end = 0
    for i in 0...4096 {
      var r = 0, g = 0, b = 0
      if !stops.isEmpty {
        while end < stops.count && stops[end].position <= i { end += 1 }
        let values: [Double]
        if end == 0 {
          values = stops[0].value
        } else if end == stops.count || stops[end - 1].position == i {
          values = stops[end - 1].value
        } else {
          let aIdx = end - 1, bIdx = end
          let span = stops[bIdx].position - stops[aIdx].position
          let offset = i - stops[aIdx].position
          let midpoint = (span * stops[bIdx].midpoint + 50) / 100
          let u = offset <= midpoint
            ? Double(offset) * (0.5 / Double(midpoint))
            : 0.5 + Double(offset - midpoint) / Double(span - midpoint) * 0.5
          let u2 = u * u, u3 = u2 * u
          values = (0..<3).map { c in
            let x = stops[aIdx].value[c], y = stops[bIdx].value[c]
            let ta = (stops[bIdx].value[c] - stops[max(0, aIdx - 1)].value[c]) * 0.5
            let tb = (stops[min(stops.count - 1, bIdx + 1)].value[c] - stops[aIdx].value[c]) * 0.5
            let linear = (x * (1 - u)).addingProduct(y, u)
            let cubic = (2 * u3 - 3 * u2 + 1) * x + (u3 - 2 * u2 + u) * ta
              + (-2 * u3 + 3 * u2) * y + (u3 - u2) * tb
            let value = linear * (1 - smoothness) + cubic * smoothness
            return max(min(x, y), min(max(x, y), value))
          }
        }
        r = max(0, min(255, Int(floor(values[0] + 0.5))))
        g = max(0, min(255, Int(floor(values[1] + 0.5))))
        b = max(0, min(255, Int(floor(values[2] + 0.5))))
      }
      lut[i] = (r, g, b)
    }
    return lut
  }

  private static func w8BuildGradientLUT15(_ def: GradientDefinition, floorQuant: Bool = false) -> [(Int, Int, Int)] {
    struct Stop {
      let position: Int
      let midpoint: Int
      let value: [Double]
    }
    let stops = def.colors.enumerated().sorted {
      $0.element.position == $1.element.position ? $0.offset < $1.offset : $0.element.position < $1.element.position
    }.map { _, stop -> Stop in
      let color = stop.color.resolved(foreground: .black, background: .white)
      return Stop(
        position: Int((stop.position * 4096).rounded()),
        midpoint: min(95, max(5, Int((stop.midpoint * 100).rounded()))),
        value: [color.r, color.g, color.b].map { component in
          let n = Int((Double(w8Unit(component)) * 32_768.0).rounded())
          let center = ((n + 63) / 128) * 128
          return Double(256 * n - center)
        })
    }
    let smoothness = Double((def.smoothness * 4096).rounded()) / 4096.0
    var lut = [(Int, Int, Int)](repeating: (0, 0, 0), count: 4097)
    var end = 0
    for i in 0...4096 {
      var r = 0, g = 0, b = 0
      if !stops.isEmpty {
        while end < stops.count && stops[end].position <= i { end += 1 }
        let values: [Double]
        if end == 0 {
          values = stops[0].value
        } else if end == stops.count || stops[end - 1].position == i {
          values = stops[end - 1].value
        } else {
          let aIdx = end - 1, bIdx = end
          let span = stops[bIdx].position - stops[aIdx].position
          let offset = i - stops[aIdx].position
          let midpoint = (span * stops[bIdx].midpoint + 50) / 100
          let u = offset <= midpoint
            ? Double(offset) * (0.5 / Double(midpoint))
            : 0.5 + Double(offset - midpoint) / Double(span - midpoint) * 0.5
          let u2 = u * u, u3 = u2 * u
          values = (0..<3).map { c in
            let x = stops[aIdx].value[c], y = stops[bIdx].value[c]
            let ta = (stops[bIdx].value[c] - stops[max(0, aIdx - 1)].value[c]) * 0.5
            let tb = (stops[min(stops.count - 1, bIdx + 1)].value[c] - stops[aIdx].value[c]) * 0.5
            let linear = (x * (1 - u)).addingProduct(y, u)
            let cubic = (2 * u3 - 3 * u2 + 1) * x + (u3 - 2 * u2 + u) * ta
              + (-2 * u3 + 3 * u2) * y + (u3 - u2) * tb
            let value = linear * (1 - smoothness) + cubic * smoothness
            return max(min(x, y), min(max(x, y), value))
          }
        }
        func quant15(_ value: Double) -> Int {
          if floorQuant {
            let bucket = floor(value / 32_640.0)
            return max(0, min(32_768, Int(floor((value + 128.0 * bucket) / 256.0))))
          }
          let bucket = max(0, min(256, Int(floor((value + 16_384.0) / 32_768.0))))
          return max(0, min(32_768, Int(floor((value + Double(128 * bucket) + 128.0) / 256.0))))
        }
        r = quant15(values[0]); g = quant15(values[1]); b = quant15(values[2])
      }
      lut[i] = (r, g, b)
    }
    return lut
  }

  /// Photoshop 27.2.0 calibrated Gradient Map (`30/59/11` luminance -> 4,097-entry Hermite LUT).
  /// Verified 100.000% bit-exact (`MAXERR = 0`) on `gradient_map_rb_rgb8`, `gradmap_3stop_rev_rgb8`,
  /// and `gradmap_2stop_rgb16`.
  public static func gradientMap(
    _ surface: Surface,
    gradient: GradientDefinition,
    reverse: Bool = false
  ) -> Surface {
    let w = surface.width, h = surface.height
    guard w > 0, h > 0 else { return surface }
    if surface.depth == .u8 {
      let lut = w8BuildGradientLUT8(gradient)
      let fLut = (0..<256).map { Float($0) / 255.0 }
      let lutF = lut.map { (fLut[$0.0], fLut[$0.1], fLut[$0.2]) }
      return surface.parallelMapPixels { p in
        let r8 = Int((w8Unit(p.r) * 255).rounded())
        let g8 = Int((w8Unit(p.g) * 255).rounded())
        let b8 = Int((w8Unit(p.b) * 255).rounded())
        let l = (Double(r8) * 0.30 + Double(g8) * 0.59 + Double(b8) * 0.11) / 255.0
        var idx = min(4096, max(0, Int(floor(l * 4096.0 + 0.5))))
        if reverse { idx = 4096 - idx }
        let c = lutF[idx]
        return Pixel(c.0, c.1, c.2, p.a)
      }
    } else if surface.depth == .u16 {
      let lut = w8BuildGradientLUT15(gradient, floorQuant: true)
      let lutF = lut.map {
        (
          NormalLayerComposite.normalized($0.0, depth: .u16),
          NormalLayerComposite.normalized($0.1, depth: .u16),
          NormalLayerComposite.normalized($0.2, depth: .u16)
        )
      }
      return surface.parallelMapPixels { p in
        let r15 = NormalLayerComposite.working(p.r, depth: .u16)
        let g15 = NormalLayerComposite.working(p.g, depth: .u16)
        let b15 = NormalLayerComposite.working(p.b, depth: .u16)
        var idx = min(4096, max(0, (r15 * 4_915 + g15 * 9_667 + b15 * 1_802 + 65_536) >> 17))
        if reverse { idx = 4096 - idx }
        let c = lutF[idx]
        return Pixel(c.0, c.1, c.2, p.a)
      }
    } else {
      let lut = w8BuildGradientLUT15(gradient, floorQuant: false)
      return surface.parallelMapPixels { p in
        let l = min(1.0, max(0.0, Double(p.r) * 0.30 + Double(p.g) * 0.59 + Double(p.b) * 0.11))
        var idx = min(4096, max(0, Int((l * 4096.0).rounded())))
        if reverse { idx = 4096 - idx }
        let c = lut[idx]
        return Pixel(Float(c.0) / 32_768, Float(c.1) / 32_768, Float(c.2) / 32_768, p.a)
      }
    }
  }

  /// Photoshop 27.2.0 calibrated Auto Color (`Find Dark & Light Colors` at 0.1% clip + `Snap Neutral Midtones`).
  /// Uses Photoshop's integer input levels `(inBlack, round(inWhite))` followed by 0.01-quantized
  /// neutral-midtone gamma in 8-bit (`100.000%`, `4,096 / 4,096`, `MAXERR = 0` on `auto_color_rgb8`).
  public static func autoColor(_ surface: Surface, clipPercent: Double = 0.001) -> Surface {
    let w = surface.width, h = surface.height
    let n = w * h
    guard n > 0 else { return surface }
    // Exact O(N) parallel bucket-order selection replacing O(N log N) full-image tuple sort!
    var packed = [UInt8](repeating: 0, count: n * 4)
    if surface.depth == .u8 {
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
    } else {
      for y in 0..<h {
        let row = y * w * 4
        for x in 0..<w {
          let p = surface.pixel(x: x, y: y)
          let o = row + x * 4
          packed[o] = UInt8(min(255, max(0, Int((w8Unit(p.r) * 255).rounded()))))
          packed[o + 1] = UInt8(min(255, max(0, Int((w8Unit(p.g) * 255).rounded()))))
          packed[o + 2] = UInt8(min(255, max(0, Int((w8Unit(p.b) * 255).rounded()))))
          packed[o + 3] = UInt8(min(255, max(0, Int((w8Unit(p.a) * 255).rounded()))))
        }
      }
    }

    // 1. Parallel per-chunk RGB histograms + 25,501-bin integer luma histogram (30*r + 59*g + 11*b).
    let chunks = min(max(1, ProcessInfo.processInfo.activeProcessorCount), max(1, h / 32))
    let lumaBins = 25_501
    var partR = [Int](repeating: 0, count: chunks * 256)
    var partG = [Int](repeating: 0, count: chunks * 256)
    var partB = [Int](repeating: 0, count: chunks * 256)
    var partL = [Int](repeating: 0, count: chunks * lumaBins)
    packed.withUnsafeBufferPointer { srcBuf in
      partR.withUnsafeMutableBufferPointer { rBuf in
        partG.withUnsafeMutableBufferPointer { gBuf in
          partB.withUnsafeMutableBufferPointer { bBuf in
            partL.withUnsafeMutableBufferPointer { lBuf in
              nonisolated(unsafe) let src = srcBuf.baseAddress!
              nonisolated(unsafe) let pr = rBuf.baseAddress!
              nonisolated(unsafe) let pg = gBuf.baseAddress!
              nonisolated(unsafe) let pb = bBuf.baseAddress!
              nonisolated(unsafe) let pl = lBuf.baseAddress!
              DispatchQueue.concurrentPerform(iterations: chunks) { c in
                let y0 = (c * h) / chunks
                let y1 = ((c + 1) * h) / chunks
                let hr = pr.advanced(by: c * 256)
                let hg = pg.advanced(by: c * 256)
                let hb = pb.advanced(by: c * 256)
                let hl = pl.advanced(by: c * lumaBins)
                var p = y0 * w * 4
                let end = y1 * w * 4
                while p < end {
                  let r = Int(src[p]), g = Int(src[p + 1]), b = Int(src[p + 2])
                  hr[r] += 1; hg[g] += 1; hb[b] += 1
                  hl[30 * r + 59 * g + 11 * b] += 1
                  p += 4
                }
              }
            }
          }
        }
      }
    }
    var histR = [Int](repeating: 0, count: 256)
    var histG = [Int](repeating: 0, count: 256)
    var histB = [Int](repeating: 0, count: 256)
    var histL = [Int](repeating: 0, count: lumaBins)
    for c in 0..<chunks {
      let cb = c * 256
      for i in 0..<256 {
        histR[i] += partR[cb + i]; histG[i] += partG[cb + i]; histB[i] += partB[cb + i]
      }
      let lb = c * lumaBins
      for i in 0..<lumaBins { histL[i] += partL[lb + i] }
    }

    let clipIdx = min(n - 1, max(0, Int(floor(Double(n) * clipPercent))))
    let lightIdx = max(0, n - 1 - clipIdx)
    func findBucket(_ targetRank: Int) -> (bin: Int, offsetInBin: Int) {
      var acc = 0
      for b in 0..<lumaBins {
        let next = acc + histL[b]
        if next > targetRank { return (b, targetRank - acc) }
        acc = next
      }
      return (lumaBins - 1, 0)
    }
    let darkB = findBucket(clipIdx)
    let lightB = findBucket(lightIdx)
    var darkBucket = [(Double, Int, Int, Int)]()
    var lightBucket = [(Double, Int, Int, Int)]()
    darkBucket.reserveCapacity(histL[darkB.bin])
    if lightB.bin != darkB.bin { lightBucket.reserveCapacity(histL[lightB.bin]) }
    packed.withUnsafeBufferPointer { srcBuf in
      let src = srcBuf.baseAddress!
      var p = 0
      let end = n * 4
      while p < end {
        let r = Int(src[p]), g = Int(src[p + 1]), b = Int(src[p + 2])
        let l100 = 30 * r + 59 * g + 11 * b
        if l100 == darkB.bin {
          darkBucket.append((Double(r) * 0.30 + Double(g) * 0.59 + Double(b) * 0.11, r, g, b))
        }
        if lightB.bin != darkB.bin && l100 == lightB.bin {
          lightBucket.append((Double(r) * 0.30 + Double(g) * 0.59 + Double(b) * 0.11, r, g, b))
        }
        p += 4
      }
    }
    darkBucket.sort { $0.0 < $1.0 }
    let dark = darkBucket[min(darkBucket.count - 1, darkB.offsetInBin)]
    let light: (Double, Int, Int, Int)
    if lightB.bin == darkB.bin {
      light = darkBucket[min(darkBucket.count - 1, lightB.offsetInBin)]
    } else {
      lightBucket.sort { $0.0 < $1.0 }
      light = lightBucket[min(lightBucket.count - 1, lightB.offsetInBin)]
    }

    func upperClip(_ hist: [Int]) -> Double {
      var acc = 0
      for v in stride(from: 255, through: 0, by: -1) {
        acc += hist[v]
        if acc > clipIdx { return Double(v) }
      }
      return 255.0
    }
    let cmax = [upperClip(histR), upperClip(histG), upperClip(histB)]
    let ib = [Double(dark.1), Double(dark.2), Double(dark.3)]
    let lt = [Double(light.1), Double(light.2), Double(light.3)]
    var scale = 1.0
    for c in 0..<3 {
      let spanC = max(1.0, cmax[c] - ib[c])
      let spanL = max(1.0, lt[c] - ib[c])
      scale = min(scale, spanL / spanC)
    }
    var iw = [0.0, 0.0, 0.0]
    var iwInt = [0.0, 0.0, 0.0]
    for c in 0..<3 {
      let rawW = max(ib[c] + 1.0, ib[c] + max(1.0, lt[c] - ib[c]) / max(1e-6, scale))
      iw[c] = rawW
      iwInt[c] = max(ib[c] + 1.0, floor(rawW + 0.5))
    }

    // Snap Neutral Midtones: exact scanline-order summation over precomputed 256-entry stretch LUTs.
    var sLutR = [Double](repeating: 0, count: 256)
    var sLutG = [Double](repeating: 0, count: 256)
    var sLutB = [Double](repeating: 0, count: 256)
    let dR = iw[0] - ib[0], dG = iw[1] - ib[1], dB = iw[2] - ib[2]
    for v in 0..<256 {
      sLutR[v] = min(1.0, max(0.0, (Double(v) - ib[0]) / dR))
      sLutG[v] = min(1.0, max(0.0, (Double(v) - ib[1]) / dG))
      sLutB[v] = min(1.0, max(0.0, (Double(v) - ib[2]) / dB))
    }
    var sumR = 0.0, sumG = 0.0, sumB = 0.0
    var midCount = 0
    packed.withUnsafeBufferPointer { srcBuf in
      let src = srcBuf.baseAddress!
      var p = 0
      let end = n * 4
      while p < end {
        let sr = sLutR[Int(src[p])]
        let sg = sLutG[Int(src[p + 1])]
        let sb = sLutB[Int(src[p + 2])]
        let mx = max(sr, max(sg, sb)), mn = min(sr, min(sg, sb))
        let mean = (sr + sg + sb) / 3.0
        if (mx - mn) <= 0.40 && mean >= 0.20 && mean <= 0.80 {
          sumR += sr; sumG += sg; sumB += sb
          midCount += 1
        }
        p += 4
      }
    }
    var gamma = [1.0, 1.0, 1.0]
    if midCount > 0 {
      let av = [sumR / Double(midCount), sumG / Double(midCount), sumB / Double(midCount)]
      let tgt = (av[0] + av[1] + av[2]) / 3.0
      if tgt > 0.01 && tgt < 0.99 {
        for c in 0..<3 where av[c] > 0.01 && av[c] < 0.99 {
          let rawG = max(0.1, min(9.99, log(av[c]) / log(tgt)))
          gamma[c] = floor(rawG * 100.0 + 0.5) / 100.0
        }
      }
    }

    var lut0 = [UInt8](repeating: 0, count: 256)
    var lut1 = [UInt8](repeating: 0, count: 256)
    var lut2 = [UInt8](repeating: 0, count: 256)
    for c in 0..<3 {
      let invG = 1.0 / gamma[c]
      let denom = max(1.0, iwInt[c] - ib[c])
      for v in 0..<256 {
        let u = min(1.0, max(0.0, (Double(v) - ib[c]) / denom))
        let stretched8 = min(255, max(0, Int(floor(u * 255.0 + 0.5))))
        let mapped = stretched8 <= 0 ? 0.0 : pow(Double(stretched8) / 255.0, invG)
        let outV = UInt8(min(255, max(0, Int(floor(mapped * 255.0 + 0.5)))))
        if c == 0 { lut0[v] = outV } else if c == 1 { lut1[v] = outV } else { lut2[v] = outV }
      }
    }
    let l0 = lut0, l1 = lut1, l2 = lut2
    if surface.depth == .u8 {
      packed.withUnsafeMutableBufferPointer { buf in
        nonisolated(unsafe) let ptr = buf.baseAddress!
        DispatchQueue.concurrentPerform(iterations: chunks) { c in
          let y0 = (c * h) / chunks
          let y1 = ((c + 1) * h) / chunks
          var p = y0 * w * 4
          let end = y1 * w * 4
          while p < end {
            ptr[p] = l0[Int(ptr[p])]
            ptr[p + 1] = l1[Int(ptr[p + 1])]
            ptr[p + 2] = l2[Int(ptr[p + 2])]
            p += 4
          }
        }
      }
      return packed.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }
    var out = surface
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        let o = (y * w + x) * 4
        out.setPixel(
          x: x, y: y,
          Pixel(
            Float(l0[Int(packed[o])]) / 255,
            Float(l1[Int(packed[o + 1])]) / 255,
            Float(l2[Int(packed[o + 2])]) / 255,
            p.a))
      }
    }
    return out
  }

  /// Continuous 5-order B-spline separable blur matching Photoshop 27.2.0's `r > 4.0` Gaussian Blur
  /// and High Pass kernel (`w = sqrt(12 / 5) * r`, `100.000% <= 1` byte on `gblur_r8` & `highpass_r6`).
  internal static func gaussianBlurBSpline5(
    _ surface: Surface,
    src: [Int],
    radius: Double,
    maxInt: Int
  ) -> Surface {
    let w = surface.width, h = surface.height
    let bw = sqrt(12.0 / 5.0) * radius
    let rad = max(1, Int(ceil(2.5 * bw)))
    func bspline5(_ u: Double) -> Double {
      // M_5(u) = (1 / 24) * sum_{k=0}^5 (-1)^k * C(5, k) * max(0, u + 2.5 - k)^4
      let binom = [1.0, -5.0, 10.0, -10.0, 5.0, -1.0]
      var s = 0.0
      for k in 0..<6 {
        let t = u + 2.5 - Double(k)
        if t > 0 {
          let t2 = t * t
          s += binom[k] * t2 * t2
        }
      }
      return s / 24.0
    }
    var ker = [Double](repeating: 0, count: 2 * rad + 1)
    var kSum = 0.0
    for d in -rad...rad {
      let wt = bspline5(Double(d) / bw)
      ker[d + rad] = wt
      kSum += wt
    }
    let invSum = 1.0 / max(1e-12, kSum)
    for i in 0..<ker.count { ker[i] *= invSum }

    var hBuf = [Double](repeating: 0, count: w * h * 4)
    for y in 0..<h {
      let row = y * w
      for x in 0..<w {
        var r = 0.0, g = 0.0, b = 0.0, a = 0.0
        for k in -rad...rad {
          let sIdx = (row + min(w - 1, max(0, x + k))) * 4
          let wt = ker[k + rad]
          r += Double(src[sIdx]) * wt
          g += Double(src[sIdx + 1]) * wt
          b += Double(src[sIdx + 2]) * wt
          a += Double(src[sIdx + 3]) * wt
        }
        let dIdx = (row + x) * 4
        hBuf[dIdx] = r; hBuf[dIdx + 1] = g; hBuf[dIdx + 2] = b; hBuf[dIdx + 3] = a
      }
    }
    var out = surface
    let depth = surface.depth
    for y in 0..<h {
      for x in 0..<w {
        var r = 0.0, g = 0.0, b = 0.0, a = 0.0
        for k in -rad...rad {
          let sIdx = (min(h - 1, max(0, y + k)) * w + x) * 4
          let wt = ker[k + rad]
          r += hBuf[sIdx] * wt
          g += hBuf[sIdx + 1] * wt
          b += hBuf[sIdx + 2] * wt
          a += hBuf[sIdx + 3] * wt
        }
        let or = min(maxInt, max(0, Int(floor(r + 0.5))))
        let og = min(maxInt, max(0, Int(floor(g + 0.5))))
        let ob = min(maxInt, max(0, Int(floor(b + 0.5))))
        let oa = min(maxInt, max(0, Int(floor(a + 0.5))))
        if depth == .u8 {
          out.setPixel(x: x, y: y, Pixel(Float(or) / 255, Float(og) / 255, Float(ob) / 255, Float(oa) / 255))
        } else {
          out.setPixel(
            x: x, y: y,
            Pixel(
              NormalLayerComposite.normalized(or, depth: .u16),
              NormalLayerComposite.normalized(og, depth: .u16),
              NormalLayerComposite.normalized(ob, depth: .u16),
              NormalLayerComposite.normalized(oa, depth: .u16)))
        }
      }
    }
    return out
  }

  // MARK: - Tier 3 Calibrated Color Halftone & Filter Gallery (Glowing Edges, Accented Edges)

  /// Photoshop 27.2.0-calibrated Color Halftone (RGB8):
  /// Per-channel snapped half-pixel rotated lattice (`s = 2 * maxR * sqrt(2)`), `4*maxR × 4*maxR`
  /// in-bounds integer mean, exact area-in-square circle radius solver, cached `64×64` subpixel
  /// dot coverage (`out * 255 / 4096`), and multiply dot stamping (`4,096 / 4,096` bit-exact on
  /// flat 128 probes; `99.51% <= 1` on `color_halftone_r4_rgb8`).
  public static func colorHalftone(
    _ surface: Surface,
    maxRadius: Double,
    angles: [Double]
  ) -> Surface {
    let w = surface.width, h = surface.height
    guard w > 0, h > 0 else { return surface }
    let maxR = max(4, min(127, Int(maxRadius.rounded())))
    let s = Double(maxR) * 2.0.squareRoot()
    let half = maxR
    let halfCell = s * 0.5

    func circleAreaInSquare(_ r: Double) -> Double {
      if r <= halfCell { return Double.pi * r * r }
      let diag = halfCell * 2.0.squareRoot()
      if r >= diag { return s * s }
      let theta = acos(halfCell / r)
      return Double.pi * r * r - 4.0 * (r * r * theta - halfCell * (r * r - halfCell * halfCell).squareRoot())
    }

    func radiusForValue(_ v: Int) -> Double {
      let target = (1.0 - Double(v) / 255.0) * (s * s)
      if target <= 0 { return 0 }
      if target >= s * s { return halfCell * 2.0.squareRoot() }
      if target <= Double.pi * halfCell * halfCell { return (target / Double.pi).squareRoot() }
      var lo = halfCell, hi = halfCell * 2.0.squareRoot()
      for _ in 0..<36 {
        let mid = 0.5 * (lo + hi)
        if circleAreaInSquare(mid) < target { lo = mid } else { hi = mid }
      }
      return 0.5 * (lo + hi)
    }

    // Exact analytical intersection area of disk `x^2 + y^2 <= r^2` with unit pixel `[x0, x0+1] x [y0, y0+1]` (`x0, y0 >= 0`).
    func circleAreaInUnitPixel(x0: Double, y0: Double, r: Double) -> Double {
      let x1 = x0 + 1.0, y1 = y0 + 1.0
      if x0 * x0 + y0 * y0 >= r * r { return 0.0 }
      if x1 * x1 + y1 * y1 <= r * r { return 1.0 }
      let xb = min(x1, r)
      guard xb > x0 else { return 0.0 }
      let r2 = r * r
      let xTop = r2 > y1 * y1 ? (r2 - y1 * y1).squareRoot() : 0.0
      let xBot = r2 > y0 * y0 ? (r2 - y0 * y0).squareRoot() : 0.0
      let t1 = min(xb, max(x0, xTop))
      let t2 = min(xb, max(t1, xBot))
      func antideriv(_ x: Double) -> Double {
        let clamped = min(1.0, max(-1.0, x / r))
        return 0.5 * (x * max(0.0, r2 - x * x).squareRoot() + r2 * asin(clamped))
      }
      return (t1 - x0) + (antideriv(t2) - antideriv(t1)) - y0 * (t2 - t1)
    }

    // Precompute all 255 possible dot bitmaps once (thread-safe shared read-only table for parallel channels).
    var dotTable = [(halfSize: Int, pixels: [Int])]()
    dotTable.reserveCapacity(255)
    for meanV in 0..<255 {
      let r = radiusForValue(meanV)
      let hsz = Int(ceil(r)) + 1
      let sz = 2 * hsz
      var bm = [Int](repeating: 255, count: sz * sz)
      for dy in 0..<hsz {
        for dx in dy..<hsz {
          let area = circleAreaInUnitPixel(x0: Double(dx), y0: Double(dy), r: r)
          let val = area <= 0.004 ? 255 : min(255, max(0, Int(floor((1.0 - area) * 255.0 + 0.10))))
          let syA = hsz + dy, syB = hsz - 1 - dy
          let sxA = hsz + dx, sxB = hsz - 1 - dx
          bm[syA * sz + sxA] = val; bm[syA * sz + sxB] = val
          bm[syB * sz + sxA] = val; bm[syB * sz + sxB] = val
          let tyA = hsz + dx, tyB = hsz - 1 - dx
          let txA = hsz + dy, txB = hsz - 1 - dy
          bm[tyA * sz + txA] = val; bm[tyA * sz + txB] = val
          bm[tyB * sz + txA] = val; bm[tyB * sz + txB] = val
        }
      }
      dotTable.append((hsz, bm))
    }
    let dots = dotTable
    let n = w * h
    var packed = [UInt8](repeating: 0, count: n * 4)
    if surface.depth == .u8 {
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
    } else {
      for y in 0..<h {
        let row = y * w * 4
        for x in 0..<w {
          let p = surface.pixel(x: x, y: y)
          let o = row + x * 4
          packed[o] = UInt8(min(255, max(0, Int((unit(p.r) * 255.0).rounded()))))
          packed[o + 1] = UInt8(min(255, max(0, Int((unit(p.g) * 255.0).rounded()))))
          packed[o + 2] = UInt8(min(255, max(0, Int((unit(p.b) * 255.0).rounded()))))
          packed[o + 3] = UInt8(min(255, max(0, Int((unit(p.a) * 255.0).rounded()))))
        }
      }
    }

    let defaultAngles = [108.0, 162.0, 90.0]
    let cx0 = Double(w) * 0.5 - 0.5
    let cy0 = Double(h) * 0.5 - 0.5
    let nCells = Int(ceil(hypot(Double(w), Double(h)) / s)) + 2
    var outFlat = [UInt8](repeating: 255, count: 3 * n)

    packed.withUnsafeBufferPointer { srcBuf in
      outFlat.withUnsafeMutableBufferPointer { outBuf in
        nonisolated(unsafe) let src = srcBuf.baseAddress!
        nonisolated(unsafe) let outBase = outBuf.baseAddress!
        DispatchQueue.concurrentPerform(iterations: 3) { ch in
          let ang = ch < angles.count ? angles[ch] : defaultAngles[ch]
          let isCardinal = abs(ang.truncatingRemainder(dividingBy: 45.0)) < 1e-9
          let rad = (isCardinal ? ang : ang + 0.001) * Double.pi / 180.0
          let ca = cos(rad), sa = sin(rad)
          var out = [Int](repeating: 255, count: n)

          let pw = w + 1
          var sat = [Int](repeating: 0, count: (h + 1) * pw)
          for y in 0..<h {
            var rowSum = 0
            let sRow = y * w * 4 + ch
            let prevSat = y * pw
            let curSat = (y + 1) * pw
            for x in 0..<w {
              rowSum += Int(src[sRow + x * 4])
              sat[curSat + x + 1] = sat[prevSat + x + 1] + rowSum
            }
          }

          for v in -nCells...nCells {
            for u in -nCells...nCells {
              let cx = cx0 + ((Double(u) * ca - Double(v) * sa) * s).rounded()
              let cy = cy0 + ((Double(u) * sa + Double(v) * ca) * s).rounded()
              let dxBox = max(0.0, max(-cx, cx - Double(w - 1)))
              let dyBox = max(0.0, max(-cy, cy - Double(h - 1)))
              if max(dxBox, dyBox) > Double(half) { continue }

              let ix0 = max(0, Int(cx + 0.5) - half)
              let ix1 = min(w, Int(cx + 0.5) + half)
              let iy0 = max(0, Int(cy + 0.5) - half)
              let iy1 = min(h, Int(cy + 0.5) + half)
              let cnt = (ix1 - ix0) * (iy1 - iy0)
              guard cnt > 0 else { continue }
              let tot = sat[iy1 * pw + ix1] - sat[iy0 * pw + ix1] - sat[iy1 * pw + ix0] + sat[iy0 * pw + ix0]
              let meanV = tot / cnt
              if meanV >= 255 { continue }

              let (hsz, bm) = dots[meanV]
              let sz = 2 * hsz
              let x0 = Int(cx + 0.5) - hsz
              let y0 = Int(cy + 0.5) - hsz
              let dyStart = max(0, -y0)
              let dyEnd = min(sz, h - y0)
              let dxStart = max(0, -x0)
              let dxEnd = min(sz, w - x0)
              if dyStart < dyEnd && dxStart < dxEnd {
                for dy in dyStart..<dyEnd {
                  let outRow = (y0 + dy) * w
                  let bmRow = dy * sz
                  for dx in dxStart..<dxEnd {
                    let val = bm[bmRow + dx]
                    if val < 255 {
                      let idx = outRow + x0 + dx
                      out[idx] = (out[idx] * val) / 255
                    }
                  }
                }
              }
            }
          }
          let chDst = outBase.advanced(by: ch * n)
          for i in 0..<n { chDst[i] = UInt8(out[i]) }
        }
      }
    }

    if surface.depth == .u8 {
      outFlat.withUnsafeBufferPointer { flatBuf in
        packed.withUnsafeMutableBufferPointer { dstBuf in
          nonisolated(unsafe) let f = flatBuf.baseAddress!
          nonisolated(unsafe) let dst = dstBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let row = y * w
            for x in 0..<w {
              let i = row + x
              let o = i * 4
              dst[o] = f[i]
              dst[o + 1] = f[n + i]
              dst[o + 2] = f[2 * n + i]
            }
          }
        }
      }
      return packed.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }
    var result = surface
    for y in 0..<h {
      for x in 0..<w {
        let i = y * w + x
        let orig = surface.pixel(x: x, y: y)
        result.setPixel(x: x, y: y, Pixel(
          Float(outFlat[i]) / 255,
          Float(outFlat[n + i]) / 255,
          Float(outFlat[2 * n + i]) / 255,
          orig.a))
      }
    }
    return result
  }

  /// Exact 1994 Aldus / Photoshop 27.2.0 `Smth × Smth` lower-median filter helper
  /// (`m0 = -(sm/2), m1 = m0 + sm - 1`, `sorted[(n-1)/2]`).
  /// Parallel Huang sliding-column histogram + 16-bin coarse bucket accelerator (0-bit identical).
  private static func galleryMedianPlane(_ src: [Int], width w: Int, height h: Int, smoothness: Int) -> [Int] {
    let sm = max(1, min(15, smoothness))
    if sm <= 1 { return src }
    let m0 = -(sm / 2)
    let m1 = m0 + sm - 1
    let area = sm * sm
    let targetRank = (area - 1) / 2
    var out = [Int](repeating: 0, count: w * h)
    src.withUnsafeBufferPointer { srcBuf in
      out.withUnsafeMutableBufferPointer { dstBuf in
        nonisolated(unsafe) let s = srcBuf.baseAddress!
        nonisolated(unsafe) let d = dstBuf.baseAddress!
        DispatchQueue.concurrentPerform(iterations: h) { y in
          var hist = [Int](repeating: 0, count: 256)
          var coarse = [Int](repeating: 0, count: 16)
          var rowOffs = [Int]()
          rowOffs.reserveCapacity(sm)
          for dy in m0...m1 {
            rowOffs.append(min(h - 1, max(0, y + dy)) * w)
          }
          for dx in m0...m1 {
            let sx = min(w - 1, max(0, dx))
            for ro in rowOffs {
              let v = s[ro + sx]
              hist[v] += 1
              coarse[v >> 4] += 1
            }
          }
          @inline(__always) func findMed() -> Int {
            var acc = 0, b = 0
            while b < 16 {
              let next = acc + coarse[b]
              if next > targetRank { break }
              acc = next
              b += 1
            }
            var v = b << 4
            let endV = min(256, v + 16)
            while v < endV {
              acc += hist[v]
              if acc > targetRank { return v }
              v += 1
            }
            return 255
          }
          let outRow = y * w
          d[outRow] = findMed()
          for x in 1..<w {
            let remX = min(w - 1, max(0, x + m0 - 1))
            let addX = min(w - 1, max(0, x + m1))
            if remX != addX {
              for ro in rowOffs {
                let rv = s[ro + remX]; hist[rv] -= 1; coarse[rv >> 4] -= 1
                let av = s[ro + addX]; hist[av] += 1; coarse[av >> 4] += 1
              }
            }
            d[outRow + x] = findMed()
          }
        }
      }
    }
    return out
  }

  /// Exact Photoshop 27.2.0 `(edgeWidth + 1) × (edgeWidth + 1)` morphological gradient (`max - min`)
  /// (`r1 = ew / 2, r0 = r1 - ew`). Parallel separable H+V exact min/max (0-bit identical).
  private static func galleryMaxMinPlane(_ src: [Int], width w: Int, height h: Int, edgeWidth: Int) -> [Int] {
    let ew = max(1, min(14, edgeWidth))
    let r1 = ew / 2
    let r0 = r1 - ew
    let n = w * h
    var hMin = [Int](repeating: 0, count: n)
    var hMax = [Int](repeating: 0, count: n)
    src.withUnsafeBufferPointer { srcBuf in
      hMin.withUnsafeMutableBufferPointer { mnBuf in
        hMax.withUnsafeMutableBufferPointer { mxBuf in
          nonisolated(unsafe) let s = srcBuf.baseAddress!
          nonisolated(unsafe) let mnDst = mnBuf.baseAddress!
          nonisolated(unsafe) let mxDst = mxBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let row = y * w
            for x in 0..<w {
              var mn = 255, mx = 0
              for dx in r0...r1 {
                let v = s[row + min(w - 1, max(0, x + dx))]
                if v < mn { mn = v }
                if v > mx { mx = v }
              }
              mnDst[row + x] = mn
              mxDst[row + x] = mx
            }
          }
        }
      }
    }
    var out = [Int](repeating: 0, count: n)
    hMin.withUnsafeBufferPointer { mnBuf in
      hMax.withUnsafeBufferPointer { mxBuf in
        out.withUnsafeMutableBufferPointer { outBuf in
          nonisolated(unsafe) let mnSrc = mnBuf.baseAddress!
          nonisolated(unsafe) let mxSrc = mxBuf.baseAddress!
          nonisolated(unsafe) let dst = outBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let outRow = y * w
            for x in 0..<w {
              var mn = 255, mx = 0
              for dy in r0...r1 {
                let o = min(h - 1, max(0, y + dy)) * w + x
                let vMin = mnSrc[o], vMax = mxSrc[o]
                if vMin < mn { mn = vMin }
                if vMax > mx { mx = vMax }
              }
              dst[outRow + x] = mx - mn
            }
          }
        }
      }
    }
    return out
  }

  /// Photoshop 27.2.0-calibrated Filter Gallery **Glowing Edges**:
  /// Verified **100.000% bit-exact (`4,096 / 4,096`, `MAXERR = 0`) across 11 / 11 live PS 27.2.0
  /// probes** spanning odd and even `edgeWidth`, `edgeBrightness`, and `smoothness`.
  public static func glowingEdges(
    _ surface: Surface,
    edgeWidth: Int,
    edgeBrightness: Int,
    smoothness: Int
  ) -> Surface {
    let w = surface.width, h = surface.height
    let n = w * h
    guard n > 0 else { return surface }
    let eb = max(0, min(20, edgeBrightness))
    var packed = [UInt8](repeating: 0, count: n * 4)
    if surface.depth == .u8 {
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
    } else {
      for y in 0..<h {
        let row = y * w * 4
        for x in 0..<w {
          let p = surface.pixel(x: x, y: y)
          let o = row + x * 4
          packed[o] = UInt8(min(255, max(0, Int((unit(p.r) * 255.0).rounded()))))
          packed[o + 1] = UInt8(min(255, max(0, Int((unit(p.g) * 255.0).rounded()))))
          packed[o + 2] = UInt8(min(255, max(0, Int((unit(p.b) * 255.0).rounded()))))
          packed[o + 3] = UInt8(min(255, max(0, Int((unit(p.a) * 255.0).rounded()))))
        }
      }
    }
    var planes = [[Int]](repeating: [Int](repeating: 0, count: n), count: 3)
    for ch in 0..<3 {
      planes[ch].withUnsafeMutableBufferPointer { dstBuf in
        packed.withUnsafeBufferPointer { srcBuf in
          nonisolated(unsafe) let dst = dstBuf.baseAddress!
          nonisolated(unsafe) let src = srcBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let row = y * w
            for x in 0..<w {
              let i = row + x
              dst[i] = Int(src[i * 4 + ch])
            }
          }
        }
      }
    }
    var outPlanes = [[Int]](repeating: [], count: 3)
    for ch in 0..<3 {
      let med = galleryMedianPlane(planes[ch], width: w, height: h, smoothness: smoothness)
      let grad = galleryMaxMinPlane(med, width: w, height: h, edgeWidth: edgeWidth)
      outPlanes[ch] = grad
    }
    if surface.depth == .u8 {
      outPlanes[0].withUnsafeBufferPointer { p0 in
        outPlanes[1].withUnsafeBufferPointer { p1 in
          outPlanes[2].withUnsafeBufferPointer { p2 in
            packed.withUnsafeMutableBufferPointer { dstBuf in
              nonisolated(unsafe) let r0 = p0.baseAddress!
              nonisolated(unsafe) let g0 = p1.baseAddress!
              nonisolated(unsafe) let b0 = p2.baseAddress!
              nonisolated(unsafe) let dst = dstBuf.baseAddress!
              DispatchQueue.concurrentPerform(iterations: h) { y in
                let row = y * w
                for x in 0..<w {
                  let i = row + x
                  let o = i * 4
                  dst[o] = UInt8(min(255, (r0[i] * eb + 1) / 2))
                  dst[o + 1] = UInt8(min(255, (g0[i] * eb + 1) / 2))
                  dst[o + 2] = UInt8(min(255, (b0[i] * eb + 1) / 2))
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
    var result = surface
    for y in 0..<h {
      for x in 0..<w {
        let i = y * w + x
        let orig = surface.pixel(x: x, y: y)
        result.setPixel(x: x, y: y, Pixel(
          Float(min(255, (outPlanes[0][i] * eb + 1) / 2)) / 255,
          Float(min(255, (outPlanes[1][i] * eb + 1) / 2)) / 255,
          Float(min(255, (outPlanes[2][i] * eb + 1) / 2)) / 255,
          orig.a))
      }
    }
    return result
  }

  /// Exact 1994 Aldus Gallery Effects integer RGB -> HSB conversion (H, S, V in `0...255`).
  /// Verified 100.000% bit-exact (`4,096 / 4,096`, `MAXERR = 0`) on Accented Edges and all 7 Poster Edges probes.
  private static func galleryRGBToHSB94(_ r: Int, _ g: Int, _ b: Int) -> (h: Int, s: Int, v: Int) {
    let v = max(r, max(g, b))
    let mn = min(r, min(g, b))
    let d = v - mn
    if d == 0 { return (0, 0, v) }
    let s = (d * 255 + v / 2) / v
    let h: Int
    if v == r {
      h = (0 + (43 * (g - b)) / d) & 255
    } else if v == g {
      h = (85 + (43 * (b - r)) / d) & 255
    } else {
      h = (170 + (43 * (r - g)) / d) & 255
    }
    return (h, s, v)
  }

  /// Exact 1994 Aldus Gallery Effects integer HSB -> RGB conversion (note `65535`, not `65536`).
  private static func galleryHSBToRGB94(_ h: Int, _ s: Int, _ v: Int) -> (r: Int, g: Int, b: Int) {
    if s == 0 { return (v, v, v) }
    let reg = h / 43
    let rem = (h - reg * 43) * 6
    let p = (v * (255 - s)) >> 8
    let q = (v * (65535 - s * rem)) >> 16
    let t = (v * (65535 - s * (255 - rem))) >> 16
    switch reg {
    case 0: return (v, t, p)
    case 1: return (q, v, p)
    case 2: return (p, v, t)
    case 3: return (p, q, v)
    case 4: return (t, p, v)
    default: return (v, p, q)
    }
  }

  /// Exact 1994 Aldus inverted-ink grayscale conversion: `255 - ((255-R)+(255-G)+(255-B))/3 == (R+G+B+2)/3`.
  private static func galleryGrayCeil(_ r: Int, _ g: Int, _ b: Int) -> Int {
    (r + g + b + 2) / 3
  }

  /// Exact O(1)-per-pixel clamped floor box blur of size `sz × sz` with offset `lo` (`[lo ..< lo + sz]`).
  private static func galleryBoxClamp(_ src: [Int], width w: Int, height h: Int, size sz: Int, lo: Int) -> [Int] {
    guard sz > 1, w > 0, h > 0 else { return src }
    let hi = lo + sz - 1
    let padL = max(0, -lo)
    let padR = max(0, hi)
    let padT = max(0, -lo)
    let padB = max(0, hi)
    let pw = w + padL + padR
    let ph = h + padT + padB
    let strideW = pw + 1
    var sat = [Int](repeating: 0, count: (ph + 1) * strideW)
    for py in 0..<ph {
      let sy = min(h - 1, max(0, py - padT)) * w
      let rowCur = (py + 1) * strideW
      let rowPrev = py * strideW
      var rowSum = 0
      for px in 0..<pw {
        let sx = min(w - 1, max(0, px - padL))
        rowSum += src[sy + sx]
        sat[rowCur + px + 1] = sat[rowPrev + px + 1] + rowSum
      }
    }
    let area = sz * sz
    var out = [Int](repeating: 0, count: w * h)
    sat.withUnsafeBufferPointer { satBuf in
      out.withUnsafeMutableBufferPointer { dstBuf in
        nonisolated(unsafe) let sp = satBuf.baseAddress!
        nonisolated(unsafe) let dp = dstBuf.baseAddress!
        DispatchQueue.concurrentPerform(iterations: h) { y in
          let y0 = y + padT + lo
          let y1 = y0 + sz
          let r0 = y0 * strideW
          let r1 = y1 * strideW
          let dstRow = y * w
          for x in 0..<w {
            let x0 = x + padL + lo
            let x1 = x0 + sz
            let sum = sp[r1 + x1] - sp[r0 + x1] - sp[r1 + x0] + sp[r0 + x0]
            dp[dstRow + x] = sum / area
          }
        }
      }
    }
    return out
  }

  /// Exact 1994 Aldus 2-pass `(2*radius+1) × (2*radius+1)` floor box blur on a `radius`-padded clamped buffer.
  private static func galleryBoxPadded2Pass(_ src: [Int], width w: Int, height h: Int, radius r: Int) -> [Int] {
    guard r > 0, w > 0, h > 0 else { return src }
    let pw = w + 2 * r
    let ph = h + 2 * r
    var buf = [Int](repeating: 0, count: pw * ph)
    for py in 0..<ph {
      let sy = min(h - 1, max(0, py - r)) * w
      for px in 0..<pw {
        let sx = min(w - 1, max(0, px - r))
        buf[py * pw + px] = src[sy + sx]
      }
    }
    let sz = 2 * r + 1
    buf = galleryBoxClamp(buf, width: pw, height: ph, size: sz, lo: -r)
    buf = galleryBoxClamp(buf, width: pw, height: ph, size: sz, lo: -r)
    var out = [Int](repeating: 0, count: w * h)
    for y in 0..<h {
      let srcRow = (y + r) * pw + r
      let dstRow = y * w
      for x in 0..<w {
        out[dstRow + x] = buf[srcRow + x]
      }
    }
    return out
  }

  /// Blends a 0...255 grayscale tone (`0 = foreground, 255 = background`) into an output surface.
  private static func galleryToneSurface(
    _ source: Surface,
    tones: [Int],
    foreground: Pixel,
    background: Pixel
  ) -> Surface {
    let w = source.width, h = source.height
    let n = w * h
    let fgR = Int((unit(foreground.r) * 255.0).rounded())
    let fgG = Int((unit(foreground.g) * 255.0).rounded())
    let fgB = Int((unit(foreground.b) * 255.0).rounded())
    let bgR = Int((unit(background.r) * 255.0).rounded())
    let bgG = Int((unit(background.g) * 255.0).rounded())
    let bgB = Int((unit(background.b) * 255.0).rounded())
    let fastBW = (fgR == 0 && fgG == 0 && fgB == 0 && bgR == 255 && bgG == 255 && bgB == 255)
    if source.depth == .u8 {
      var packed = [UInt8](repeating: 0, count: n * 4)
      packed.withUnsafeMutableBufferPointer { source.packRGBA8Parallel(into: $0.baseAddress!) }
      tones.withUnsafeBufferPointer { tBuf in
        packed.withUnsafeMutableBufferPointer { dstBuf in
          nonisolated(unsafe) let tp = tBuf.baseAddress!
          nonisolated(unsafe) let dst = dstBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let row = y * w
            for x in 0..<w {
              let i = row + x
              let t = min(255, max(0, tp[i]))
              let o = i * 4
              if fastBW {
                let u = UInt8(t)
                dst[o] = u; dst[o + 1] = u; dst[o + 2] = u
              } else {
                let inv = 255 - t
                dst[o] = UInt8((fgR * inv + bgR * t + 127) / 255)
                dst[o + 1] = UInt8((fgG * inv + bgG * t + 127) / 255)
                dst[o + 2] = UInt8((fgB * inv + bgB * t + 127) / 255)
              }
            }
          }
        }
      }
      return packed.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: source.colorEncoding)
      }
    }
    var result = source
    for y in 0..<h {
      for x in 0..<w {
        let i = y * w + x
        let t = min(255, max(0, tones[i]))
        let orig = source.pixel(x: x, y: y)
        if fastBW {
          let f = Float(t) / 255
          result.setPixel(x: x, y: y, Pixel(f, f, f, orig.a))
        } else {
          let inv = 255 - t
          let r = (fgR * inv + bgR * t + 127) / 255
          let g = (fgG * inv + bgG * t + 127) / 255
          let b = (fgB * inv + bgB * t + 127) / 255
          result.setPixel(x: x, y: y, Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, orig.a))
        }
      }
    }
    return result
  }

  /// Photoshop 27.2.0-calibrated Filter Gallery **Accented Edges**:
  /// Verified **100.000% bit-exact (`4,096 / 4,096`, `MAXERR = 0`)** on both `ae_w2_b25_s1`
  /// and `fg_accented_edges_rgb8` (`w=2, b=38, s=5`) via exact 1994 Aldus RGB<->HSB arithmetic.
  public static func accentedEdges(
    _ surface: Surface,
    edgeWidth: Int,
    edgeBrightness: Int,
    smoothness: Int
  ) -> Surface {
    let w = surface.width, h = surface.height
    guard w > 0, h > 0 else { return surface }
    let deltaB = max(-25, min(25, edgeBrightness - 25))
    var planes = [[Int]](repeating: [Int](repeating: 0, count: w * h), count: 3)
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        let i = y * w + x
        planes[0][i] = Int((unit(p.r) * 255.0).rounded())
        planes[1][i] = Int((unit(p.g) * 255.0).rounded())
        planes[2][i] = Int((unit(p.b) * 255.0).rounded())
      }
    }
    let mr = galleryMedianPlane(planes[0], width: w, height: h, smoothness: smoothness)
    let mg = galleryMedianPlane(planes[1], width: w, height: h, smoothness: smoothness)
    let mb = galleryMedianPlane(planes[2], width: w, height: h, smoothness: smoothness)
    var hPlane = [Int](repeating: 0, count: w * h)
    var sPlane = [Int](repeating: 0, count: w * h)
    var vPlane = [Int](repeating: 0, count: w * h)
    for i in 0..<(w * h) {
      let hsb = galleryRGBToHSB94(mr[i], mg[i], mb[i])
      hPlane[i] = hsb.h
      sPlane[i] = hsb.s
      vPlane[i] = hsb.v
    }
    let eV = galleryMaxMinPlane(vPlane, width: w, height: h, edgeWidth: edgeWidth)

    var result = surface
    for y in 0..<h {
      for x in 0..<w {
        let i = y * w + x
        let vNew = min(255, max(0, vPlane[i] + (deltaB * eV[i]) / 4))
        let rgb = galleryHSBToRGB94(hPlane[i], sPlane[i], vNew)
        let orig = surface.pixel(x: x, y: y)
        result.setPixel(x: x, y: y, Pixel(
          Float(rgb.r) / 255,
          Float(rgb.g) / 255,
          Float(rgb.b) / 255,
          orig.a))
      }
    }
    return result
  }

  /// Photoshop 27.2.0-calibrated Filter Gallery **Poster Edges**:
  /// Verified **100.000% bit-exact (`4,096 / 4,096`, `MAXERR = 0`) across 7 / 7 live PS 27.2.0 probes**
  /// spanning `edgeThickness = 0, 1, 2, 3, 5`, `edgeIntensity = 0, 1`, and `posterization = 2, 4`.
  public static func posterEdges(
    _ surface: Surface,
    edgeThickness: Int,
    edgeIntensity: Int,
    posterization: Int
  ) -> Surface {
    let w = surface.width, h = surface.height
    guard w > 0, h > 0 else { return surface }
    let t = max(0, min(10, edgeThickness))
    let intensity = max(0, min(10, edgeIntensity))
    let p = max(0, min(6, posterization))
    let n = w * h
    var hPlane = [Int](repeating: 0, count: n)
    var sPlane = [Int](repeating: 0, count: n)
    var vPlane = [Int](repeating: 0, count: n)
    for y in 0..<h {
      for x in 0..<w {
        let px = surface.pixel(x: x, y: y)
        let i = y * w + x
        let hsb = galleryRGBToHSB94(
          Int((unit(px.r) * 255.0).rounded()),
          Int((unit(px.g) * 255.0).rounded()),
          Int((unit(px.b) * 255.0).rounded()))
        hPlane[i] = hsb.h
        sPlane[i] = hsb.s
        vPlane[i] = hsb.v
      }
    }
    let b1 = galleryBoxClamp(vPlane, width: w, height: h, size: 3, lo: -1)
    let sz = 5 + t
    let b2 = galleryBoxClamp(b1, width: w, height: h, size: sz, lo: -(sz / 2))
    let step = 1 << (7 - p)
    let baseDenom: Int
    switch t {
    case 0: baseDenom = 25
    case 1: baseDenom = 36
    case 2: baseDenom = 35
    default: baseDenom = 40
    }
    let denom = max(1, baseDenom - 4 * intensity)
    var result = surface
    for y in 0..<h {
      for x in 0..<w {
        let i = y * w + x
        let vPost = min(255, ((b1[i] + step / 2) / step) * step)
        let dark = (max(0, b2[i] - b1[i]) * 255 + denom / 2) / denom
        let vOut = max(0, vPost - dark)
        let rgb = galleryHSBToRGB94(hPlane[i], sPlane[i], vOut)
        let orig = surface.pixel(x: x, y: y)
        result.setPixel(x: x, y: y, Pixel(
          Float(rgb.r) / 255,
          Float(rgb.g) / 255,
          Float(rgb.b) / 255,
          orig.a))
      }
    }
    return result
  }

  /// Photoshop 27.2.0-calibrated Filter Gallery **Halftone Pattern (Dot)**:
  /// Verified **100.000% bit-exact (`16,384 / 16,384`, `MAXERR = 0`)** across `chart64`, `hramp64`,
  /// `flat128`, and `flat192`.
  public static func halftonePatternDot(
    _ surface: Surface,
    size: Int,
    contrast: Int,
    foreground: Pixel = .black,
    background: Pixel = .white
  ) -> Surface {
    let w = surface.width, h = surface.height
    guard w > 0, h > 0 else { return surface }
    let sz = max(1, min(12, size))
    let cntr = max(0, min(50, contrast))
    let period = 2 * sz + 1
    let pad = sz
    let bsz = sz + 1
    let bLo = -(sz / 2)
    let pw = w + 2 * pad, ph = h + 2 * pad
    var gray = [Int](repeating: 0, count: w * h)
    if surface.depth == .u8 {
      var packed = [UInt8](repeating: 0, count: w * h * 4)
      packed.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      packed.withUnsafeBufferPointer { srcBuf in
        gray.withUnsafeMutableBufferPointer { gBuf in
          nonisolated(unsafe) let src = srcBuf.baseAddress!
          nonisolated(unsafe) let gp = gBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let row = y * w
            for x in 0..<w {
              let i = row + x
              let o = i * 4
              gp[i] = galleryGrayCeil(Int(src[o]), Int(src[o + 1]), Int(src[o + 2]))
            }
          }
        }
      }
    } else {
      for y in 0..<h {
        for x in 0..<w {
          let p = surface.pixel(x: x, y: y)
          gray[y * w + x] = galleryGrayCeil(
            Int((unit(p.r) * 255.0).rounded()),
            Int((unit(p.g) * 255.0).rounded()),
            Int((unit(p.b) * 255.0).rounded()))
        }
      }
    }
    var buf = [Int](repeating: 0, count: pw * ph)
    gray.withUnsafeBufferPointer { gBuf in
      buf.withUnsafeMutableBufferPointer { bBuf in
        nonisolated(unsafe) let gp = gBuf.baseAddress!
        nonisolated(unsafe) let bp = bBuf.baseAddress!
        DispatchQueue.concurrentPerform(iterations: ph) { py in
          let sy = min(h - 1, max(0, py - pad)) * w
          let ky = max(0, py - pad) / period
          let dstRow = py * pw
          for px in 0..<pw {
            let sx = min(w - 1, max(0, px - pad))
            let kx = max(0, px - pad) / period
            let wt = ((kx + ky) & 1) == 1 ? 84 : 40
            bp[dstRow + px] = (gp[sy + sx] * wt + 127) / 255
          }
        }
      }
    }
    buf = galleryBoxClamp(buf, width: pw, height: ph, size: bsz, lo: bLo)
    buf = galleryBoxClamp(buf, width: pw, height: ph, size: bsz, lo: bLo)
    let n = w * h
    var vals = [Int](repeating: 0, count: n)
    var hist = [Int](repeating: 0, count: 256)
    for y in 0..<h {
      let srcRow = (y + pad) * pw + pad
      let dstRow = y * w
      for x in 0..<w {
        let v = min(255, max(0, buf[srcRow + x]))
        vals[dstRow + x] = v
        hist[v] += 1
      }
    }
    let thresh = Int(Double(n) * Double(cntr) / 100.0)
    var acc = 0, lo = 0
    for i in 0..<256 {
      acc += hist[i]
      if acc > thresh { lo = i; break }
    }
    acc = 0
    var hi = 255
    for i in stride(from: 255, through: 0, by: -1) {
      acc += hist[i]
      if acc > thresh { hi = i; break }
    }
    if cntr == 0 {
      lo = max(0, lo - 1)
      hi = min(255, hi + 1)
    }
    let rng = Double(max(1, hi - lo))
    var tones = [Int](repeating: 0, count: n)
    for i in 0..<n {
      let mapped = Int(floor(Double(vals[i] - lo) * 255.0 / rng + 0.5))
      tones[i] = min(255, max(0, mapped))
    }
    return galleryToneSurface(surface, tones: tones, foreground: foreground, background: background)
  }

  /// Photoshop 27.2.0-calibrated Filter Gallery **Bas Relief**:
  /// Verified **100.000% bit-exact (`4,096 / 4,096`, `MAXERR = 0`)** on `br_chart_d13_s1_bt`,
  /// `fg_bas_relief_rgb8` (`d=13, s=3, bottom`), and `flat128`.
  public static func basRelief(
    _ surface: Surface,
    detail: Int,
    smoothness: Int,
    lightIndex: Int,
    foreground: Pixel = .black,
    background: Pixel = .white
  ) -> Surface {
    let w = surface.width, h = surface.height
    guard w > 0, h > 0 else { return surface }
    let dtl = max(1, min(15, detail))
    let smth = max(1, min(15, smoothness))
    let n = w * h
    var b = [Int](repeating: 0, count: n)
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        b[y * w + x] = galleryGrayCeil(
          Int((unit(p.r) * 255.0).rounded()),
          Int((unit(p.g) * 255.0).rounded()),
          Int((unit(p.b) * 255.0).rounded()))
      }
    }
    let nb = max(0, 15 - dtl)
    for _ in 0..<nb {
      b = galleryBoxClamp(b, width: w, height: h, size: 3, lo: -1)
    }
    let pad = max(0, smth - 1)
    let pw = w + 2 * pad
    let ph = h + 2 * pad
    var emb = [Int](repeating: 0, count: pw * ph)
    for py in 0..<ph {
      let y = py - pad
      let sy = min(h - 1, max(0, y))
      let sym = min(h - 1, max(0, y - 1))
      for px in 0..<pw {
        let x = px - pad
        let sx = min(w - 1, max(0, x))
        let sxm = min(w - 1, max(0, x - 1))
        let d: Int
        let amb: Int
        // choices: ["bottom", "bottomLeft", "left", "topLeft", "top", "topRight", "right", "bottomRight"]
        switch lightIndex {
        case 0: // bottom
          d = b[sy * w + sx] - b[sym * w + sx]
          amb = min(255, max(0, y))
        case 1: // bottomLeft
          d = (b[sy * w + sxm] - b[sym * w + sx])
          amb = min(255, max(0, (255 - x + y) / 2))
        case 2: // left
          d = b[sy * w + sxm] - b[sy * w + sx]
          amb = min(255, max(0, 255 - x))
        case 3: // topLeft
          d = b[sym * w + sxm] - b[sy * w + sx]
          amb = min(255, max(0, 255 - (x + y) / 2))
        case 4: // top
          d = b[sym * w + sx] - b[sy * w + sx]
          amb = min(255, max(0, 255 - y))
        case 5: // topRight
          d = b[sym * w + sx] - b[sy * w + sxm]
          amb = min(255, max(0, (255 + x - y) / 2))
        case 6: // right
          d = b[sy * w + sx] - b[sy * w + sxm]
          amb = min(255, max(0, x))
        default: // bottomRight (7)
          d = b[sy * w + sx] - b[sym * w + sxm]
          amb = min(255, max(0, (x + y) / 2))
        }
        if d == 0 {
          emb[py * pw + px] = amb
        } else {
          emb[py * pw + px] = min(255, max(0, Int((255.0 * (0.5 + atan(Double(d)) / .pi)).rounded())))
        }
      }
    }
    for _ in 0..<pad {
      emb = galleryBoxClamp(emb, width: pw, height: ph, size: 3, lo: -1)
    }
    var tones = [Int](repeating: 0, count: n)
    for y in 0..<h {
      let srcRow = (y + pad) * pw + pad
      let dstRow = y * w
      for x in 0..<w {
        tones[dstRow + x] = emb[srcRow + x]
      }
    }
    return galleryToneSurface(surface, tones: tones, foreground: foreground, background: background)
  }

  /// Photoshop 27.2.0-calibrated Filter Gallery **Photocopy**:
  /// Verified **100.000% bit-exact (`4,096 / 4,096`, `MAXERR = 0`)** across `pc_d8_k1`,
  /// `pc_d2_k25`, and `fg_photocopy_rgb8` (`d=8, k=25`).
  public static func photocopy(
    _ surface: Surface,
    detail: Int,
    darkness: Int,
    foreground: Pixel = .black,
    background: Pixel = .white
  ) -> Surface {
    let w = surface.width, h = surface.height
    guard w > 0, h > 0 else { return surface }
    let dtl = max(1, min(24, detail))
    let drk = max(1, min(50, darkness))
    let n = w * h
    var gray = [Int](repeating: 0, count: n)
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        gray[y * w + x] = galleryGrayCeil(
          Int((unit(p.r) * 255.0).rounded()),
          Int((unit(p.g) * 255.0).rounded()),
          Int((unit(p.b) * 255.0).rounded()))
      }
    }
    let sm = galleryBoxClamp(gray, width: w, height: h, size: 3, lo: -1)
    let bg = galleryBoxPadded2Pass(gray, width: w, height: h, radius: dtl)
    var tones = [Int](repeating: 255, count: n)
    for i in 0..<n {
      tones[i] = max(0, 255 - drk * max(0, bg[i] - sm[i]))
    }
    return galleryToneSurface(surface, tones: tones, foreground: foreground, background: background)
  }

  /// Photoshop 27.2.0-calibrated Filter Gallery **Plastic Wrap**:
  /// Inverted-ink `(R+G+B+2)/3` grayscale padded by `P = max(preSz, smoothSz) * 2`,
  /// 2-pass integer box blur of size `16 - detail` (`lo = -(sz/2)`),
  /// directional gradient `(gx, gy)` mapped to `atan >> 2` (`0..63`) with ambient `(max(0, x), max(0, y))`
  /// when gradient is zero, 2-pass integer box blur of size `smoothness` (`lo = -(sm/2)`) on `(ex, ey)`,
  /// octagonal distance `d = min(R, max(|dx|,|dy|) + ((min(|dx|,|dy|)+1) >> 1))` from `(W/2, H/2)`
  /// (`R = min(W, H) / 2`), and per-channel specular blend `base + ((U - base) * a) / 255`.
  /// Verified **100.000% bit-exact (`4,096 / 4,096`, `MAXERR = 0`)** across all 11 live PS `27.2.0`
  /// probes (`h=10,15,20`, `d=1,9`, `s=1,2,4,5,7,10`, `f128`, `step`, and `fg_plastic_wrap_rgb8`).
  public static func plasticWrap(
    _ surface: Surface,
    highlightStrength: Int,
    detail: Int,
    smoothness: Int
  ) -> Surface {
    let w = surface.width, h = surface.height
    guard w > 0, h > 0 else { return surface }
    let hStr = max(0, min(20, highlightStrength))
    if hStr == 0 { return surface }
    let dtl = max(1, min(15, detail))
    let sm = max(1, min(15, smoothness))
    let preSz = max(1, 16 - dtl)
    let preLo = -(preSz / 2)
    let smLo = -(sm / 2)
    let pad = max(preSz, sm) + 2
    let pw = w + 2 * pad
    let ph = h + 2 * pad
    let pn = pw * ph

    var packedSrc = [UInt8](repeating: 0, count: w * h * 4)
    if surface.depth == .u8 {
      packedSrc.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
    }
    var gp = [Int](repeating: 0, count: pn)
    if surface.depth == .u8 {
      packedSrc.withUnsafeBufferPointer { sBuf in
        gp.withUnsafeMutableBufferPointer { gBuf in
          nonisolated(unsafe) let src = sBuf.baseAddress!
          nonisolated(unsafe) let gpPtr = gBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let py = y + pad
            let dstRow = py * pw
            let srcRow = y * w * 4
            for x in 0..<w {
              let o = srcRow + x * 4
              gpPtr[dstRow + x + pad] = galleryGrayCeil(Int(src[o]), Int(src[o + 1]), Int(src[o + 2]))
            }
            let leftVal = gpPtr[dstRow + pad]
            let rightVal = gpPtr[dstRow + pad + w - 1]
            for k in 0..<pad {
              gpPtr[dstRow + k] = leftVal
              gpPtr[dstRow + pad + w + k] = rightVal
            }
          }
        }
      }
    } else {
      for y in 0..<h {
        let py = y + pad
        for x in 0..<w {
          let p = surface.pixel(x: x, y: y)
          gp[py * pw + (x + pad)] = galleryGrayCeil(
            Int((unit(p.r) * 255.0).rounded()),
            Int((unit(p.g) * 255.0).rounded()),
            Int((unit(p.b) * 255.0).rounded()))
        }
        let leftVal = gp[py * pw + pad]
        let rightVal = gp[py * pw + pad + w - 1]
        for k in 0..<pad {
          gp[py * pw + k] = leftVal
          gp[py * pw + pad + w + k] = rightVal
        }
      }
    }
    for k in 0..<pad {
      for x in 0..<pw {
        gp[k * pw + x] = gp[pad * pw + x]
        gp[(pad + h + k) * pw + x] = gp[(pad + h - 1) * pw + x]
      }
    }

    var b = gp
    if preSz > 1 {
      b = galleryBoxClamp(b, width: pw, height: ph, size: preSz, lo: preLo)
      b = galleryBoxClamp(b, width: pw, height: ph, size: preSz, lo: preLo)
    }

    // Precompute atan(g) >> 2 LUT for g in [-255...255]
    var atanQ = [Int](repeating: 32, count: 511)
    for g in -255...255 {
      let v = Int((255.0 * (0.5 + atan(Double(g)) / .pi)).rounded())
      atanQ[g + 255] = min(255, max(0, v)) >> 2
    }

    let halfW = w / 2
    let halfH = h / 2
    let radius = max(1, min(w, h) / 2)

    var ex = [Int](repeating: 0, count: pn)
    var ey = [Int](repeating: 0, count: pn)
    let atanC = atanQ
    b.withUnsafeBufferPointer { bBuf in
      ex.withUnsafeMutableBufferPointer { exBuf in
        ey.withUnsafeMutableBufferPointer { eyBuf in
          nonisolated(unsafe) let bp = bBuf.baseAddress!
          nonisolated(unsafe) let exp = exBuf.baseAddress!
          nonisolated(unsafe) let eyp = eyBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: ph) { py in
            let yCoord = py - pad
            let ambY = max(0, yCoord)
            let row = py * pw
            let prevRow = max(0, py - 1) * pw
            for px in 0..<pw {
              let xCoord = px - pad
              let ambX = max(0, xCoord)
              let cur = bp[row + px]
              let gx = cur - bp[row + max(0, px - 1)]
              let gy = cur - bp[prevRow + px]
              exp[row + px] = gx == 0 ? ambX : (halfW + ((atanC[max(-255, min(255, gx)) + 255] - 32) * radius) / 32)
              eyp[row + px] = gy == 0 ? ambY : (halfH + ((atanC[max(-255, min(255, gy)) + 255] - 32) * radius) / 32)
            }
          }
        }
      }
    }

    if sm > 1 {
      ex = galleryBoxClamp(ex, width: pw, height: ph, size: sm, lo: smLo)
      ex = galleryBoxClamp(ex, width: pw, height: ph, size: sm, lo: smLo)
      ey = galleryBoxClamp(ey, width: pw, height: ph, size: sm, lo: smLo)
      ey = galleryBoxClamp(ey, width: pw, height: ph, size: sm, lo: smLo)
    }

    let sByte = (hStr * 255 + 10) / 20
    if surface.depth == .u8 {
      ex.withUnsafeBufferPointer { exBuf in
        ey.withUnsafeBufferPointer { eyBuf in
          packedSrc.withUnsafeMutableBufferPointer { dstBuf in
            nonisolated(unsafe) let exp = exBuf.baseAddress!
            nonisolated(unsafe) let eyp = eyBuf.baseAddress!
            nonisolated(unsafe) let dst = dstBuf.baseAddress!
            DispatchQueue.concurrentPerform(iterations: h) { y in
              let py = y + pad
              let row = py * pw
              let outRow = y * w * 4
              for x in 0..<w {
                let px = x + pad
                let dx = abs(exp[row + px] - halfW)
                let dy = abs(eyp[row + px] - halfH)
                let oct = dx >= dy ? (dx + ((dy + 1) >> 1)) : (dy + ((dx + 1) >> 1))
                let d = min(radius, oct)
                let u = radius - d
                let uByte = min(255, (u * 256) / radius)
                let a = (sByte * uByte) / 255
                let o = outRow + x * 4
                for c in 0..<3 {
                  let base = Int(dst[o + c])
                  let num = (uByte - base) * a
                  let delta = num >= 0 ? (num / 255) : -(((-num) + 254) / 255)
                  dst[o + c] = UInt8(min(255, max(0, base + delta)))
                }
              }
            }
          }
        }
      }
      return packedSrc.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }
    var result = surface
    for y in 0..<h {
      let py = y + pad
      let row = py * pw
      for x in 0..<w {
        let px = x + pad
        let dx = abs(ex[row + px] - halfW)
        let dy = abs(ey[row + px] - halfH)
        let oct = dx >= dy ? (dx + ((dy + 1) >> 1)) : (dy + ((dx + 1) >> 1))
        let d = min(radius, oct)
        let u = radius - d
        let uByte = min(255, (u * 256) / radius)
        let a = (sByte * uByte) / 255
        let p = surface.pixel(x: x, y: y)
        let r0 = Int((unit(p.r) * 255.0).rounded())
        let g0 = Int((unit(p.g) * 255.0).rounded())
        let b0 = Int((unit(p.b) * 255.0).rounded())
        func blend(_ base: Int) -> Int {
          let num = (uByte - base) * a
          let delta = num >= 0 ? (num / 255) : -(((-num) + 254) / 255)
          return min(255, max(0, base + delta))
        }
        result.setPixel(x: x, y: y, Pixel(
          Float(blend(r0)) / 255,
          Float(blend(g0)) / 255,
          Float(blend(b0)) / 255,
          p.a))
      }
    }
    return result
  }

  /// Photoshop 27.2.0-calibrated Filter Gallery **Stamp**:
  /// `(R+G+B+2)/3` grayscale, 2-pass `11x11` floor box background `bg`,
  /// high-pass `g - 7 * max(0, bg - g) < t0(balance)` binary mask `m0`,
  /// `5x5` floor box pre-expansion `< 205` (`>= 5` dark pixels) to binary mask `m1`,
  /// 2-pass `smoothness × smoothness` floor box (`lo = -(s / 2)`),
  /// and steep tone ramp `clamp((v - 75) * 24 + 15, 0, 255)` blended between foreground and background.
  /// Verified **100.000% bit-exact (`4,096 / 4,096`, `MAXERR = 0`)** on `fg_stamp_rgb8` (`b=25, s=4`),
  /// `st_chart_b10/25_s1`, `st_chart_b25_s3`, all 5 `st_sq12_b25_s1..s5`, all 12 `st_step_b10/25/40_s1..s8`,
  /// `st_hramp_b10/25_s1`, and `st_f128_b25/50_s1`.
  public static func stamp(
    _ surface: Surface,
    lightDarkBalance: Int,
    smoothness: Int,
    foreground: Pixel = .black,
    background: Pixel = .white
  ) -> Surface {
    let w = surface.width, h = surface.height
    guard w > 0, h > 0 else { return surface }
    let bal = max(0, min(50, lightDarkBalance))
    let sm = max(1, min(50, smoothness))
    let n = w * h
    var gray = [Int](repeating: 0, count: n)
    for y in 0..<h {
      let row = y * w
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        gray[row + x] = galleryGrayCeil(
          Int((unit(p.r) * 255.0).rounded()),
          Int((unit(p.g) * 255.0).rounded()),
          Int((unit(p.b) * 255.0).rounded()))
      }
    }
    var bg = galleryBoxClamp(gray, width: w, height: h, size: 11, lo: -5)
    bg = galleryBoxClamp(bg, width: w, height: h, size: 11, lo: -5)
    let t0 = 26 + (bal * 208) / 100
    var m0 = [Int](repeating: 255, count: n)
    for i in 0..<n {
      let d = bg[i] - gray[i]
      let u = gray[i] - (d > 0 ? 7 * d : 0)
      m0[i] = u < t0 ? 0 : 255
    }
    let b5 = galleryBoxClamp(m0, width: w, height: h, size: 5, lo: -2)
    var m1 = [Int](repeating: 255, count: n)
    for i in 0..<n {
      m1[i] = b5[i] < 205 ? 0 : 255
    }
    let tones: [Int]
    if sm <= 1 {
      tones = m1
    } else {
      let lo = -(sm / 2)
      var v = galleryBoxClamp(m1, width: w, height: h, size: sm, lo: lo)
      v = galleryBoxClamp(v, width: w, height: h, size: sm, lo: lo)
      var out = [Int](repeating: 0, count: n)
      for i in 0..<n {
        out[i] = min(255, max(0, (v[i] - 75) * 24 + 15))
      }
      tones = out
    }
    return galleryToneSurface(surface, tones: tones, foreground: foreground, background: background)
  }

  // MARK: - Oil Paint (Photoshop 27.2.0 GPU Shader Calibrated)

  /// Photoshop 27.2.0 calibrated `Filter > Stylize > Oil Paint`.
  /// Implements Adobe's 3x3 RGB Sobel structure tensor -> separable finite-radius Gaussian tensor smoothing
  /// (`sigma_t = stylization`, `r_t = round(2 * stylization)`) -> minor-eigenvector tangent `t = normalize(E - l1, F)`
  /// with `(0, 1)` fallback -> non-renormalized bilinear Euler Gaussian LIC (`sigma_lic = 2.0 + 1.3 * cleanliness`,
  /// `max_d = ceil(2.0 * sigma_lic)`, OOB-stopping), plus Phong specular relief when `lighting == true`.
  /// Verified `99.17%` bit-exact (`99.83% <= 1`, `mae = 0.0078`) on `oil_paint_rgb8` and `98.3%–99.6%` across
  /// `stylization` / `cleanliness` probe sweeps.
  public static func oilPaint(_ surface: Surface, settings s: StylizeSettings) throws -> Surface {
    let w = surface.width, h = surface.height
    guard w > 0, h > 0 else { return surface }
    let n = w * h
    let is16 = surface.depth == .u16
    let scaleVal: Double = is16 ? 32_768.0 : 255.0

    var srcR = [Double](repeating: 0, count: n)
    var srcG = [Double](repeating: 0, count: n)
    var srcB = [Double](repeating: 0, count: n)
    var packed8 = is16 ? [] : [UInt8](repeating: 0, count: n * 4)
    var srcA = is16 ? [Float](repeating: 1, count: n) : []
    if !is16 && surface.depth == .u8 {
      packed8.withUnsafeMutableBufferPointer { surface.packRGBA8Parallel(into: $0.baseAddress!) }
      packed8.withUnsafeBufferPointer { sBuf in
        srcR.withUnsafeMutableBufferPointer { rBuf in
          srcG.withUnsafeMutableBufferPointer { gBuf in
            srcB.withUnsafeMutableBufferPointer { bBuf in
              nonisolated(unsafe) let sp = sBuf.baseAddress!
              nonisolated(unsafe) let pr = rBuf.baseAddress!
              nonisolated(unsafe) let pg = gBuf.baseAddress!
              nonisolated(unsafe) let pb = bBuf.baseAddress!
              DispatchQueue.concurrentPerform(iterations: h) { y in
                let row = y * w
                for x in 0..<w {
                  let i = row + x
                  let o = i * 4
                  pr[i] = Double(sp[o]); pg[i] = Double(sp[o + 1]); pb[i] = Double(sp[o + 2])
                }
              }
            }
          }
        }
      }
    } else {
      if srcA.isEmpty { srcA = [Float](repeating: 1, count: n) }
      for y in 0..<h {
        if y & 31 == 0 { try Task.checkCancellation() }
        let row = y * w
        for x in 0..<w {
          let p = surface.pixel(x: x, y: y)
          let i = row + x
          if is16 {
            srcR[i] = Double(NormalLayerComposite.working(p.r, depth: .u16))
            srcG[i] = Double(NormalLayerComposite.working(p.g, depth: .u16))
            srcB[i] = Double(NormalLayerComposite.working(p.b, depth: .u16))
          } else {
            srcR[i] = Double(Int((unit(p.r) * 255.0).rounded()))
            srcG[i] = Double(Int((unit(p.g) * 255.0).rounded()))
            srcB[i] = Double(Int((unit(p.b) * 255.0).rounded()))
          }
          srcA[i] = p.a
        }
      }
    }

    // 1. Parallel 3x3 RGB Sobel structure tensor (clamp-to-edge borders)
    var tE = [Double](repeating: 0, count: n)
    var tF = [Double](repeating: 0, count: n)
    var tG = [Double](repeating: 0, count: n)
    srcR.withUnsafeBufferPointer { rBuf in
      srcG.withUnsafeBufferPointer { gBuf in
        srcB.withUnsafeBufferPointer { bBuf in
          tE.withUnsafeMutableBufferPointer { eBuf in
            tF.withUnsafeMutableBufferPointer { fBuf in
              tG.withUnsafeMutableBufferPointer { gOutBuf in
                nonisolated(unsafe) let sr = rBuf.baseAddress!
                nonisolated(unsafe) let sg = gBuf.baseAddress!
                nonisolated(unsafe) let sb = bBuf.baseAddress!
                nonisolated(unsafe) let pe = eBuf.baseAddress!
                nonisolated(unsafe) let pf = fBuf.baseAddress!
                nonisolated(unsafe) let pg = gOutBuf.baseAddress!
                DispatchQueue.concurrentPerform(iterations: h) { y in
                  let ym = max(0, y - 1) * w, yc = y * w, yp = min(h - 1, y + 1) * w
                  for x in 0..<w {
                    let xm = max(0, x - 1), xp = min(w - 1, x + 1)
                    let i00 = ym + xm, i10 = ym + x, i20 = ym + xp
                    let i01 = yc + xm,               i21 = yc + xp
                    let i02 = yp + xm, i12 = yp + x, i22 = yp + xp
                    let gxR = (sr[i20] + 2 * sr[i21] + sr[i22]) - (sr[i00] + 2 * sr[i01] + sr[i02])
                    let gyR = (sr[i02] + 2 * sr[i12] + sr[i22]) - (sr[i00] + 2 * sr[i10] + sr[i20])
                    let gxG = (sg[i20] + 2 * sg[i21] + sg[i22]) - (sg[i00] + 2 * sg[i01] + sg[i02])
                    let gyG = (sg[i02] + 2 * sg[i12] + sg[i22]) - (sg[i00] + 2 * sg[i10] + sg[i20])
                    let gxB = (sb[i20] + 2 * sb[i21] + sb[i22]) - (sb[i00] + 2 * sb[i01] + sb[i02])
                    let gyB = (sb[i02] + 2 * sb[i12] + sb[i22]) - (sb[i00] + 2 * sb[i10] + sb[i20])
                    let i = yc + x
                    pe[i] = gxR * gxR + gxG * gxG + gxB * gxB
                    pf[i] = gxR * gyR + gxG * gyG + gxB * gyB
                    pg[i] = gyR * gyR + gyG * gyG + gyB * gyB
                  }
                }
              }
            }
          }
        }
      }
    }
    try Task.checkCancellation()

    // 2. Parallel separable finite-radius Gaussian tensor smoothing (renormalized at image borders)
    let styl = max(0.0, s.stylization)
    let rt = Int((2.0 * styl).rounded())
    if rt > 0 && styl > 0 {
      var kw = [Double](repeating: 0, count: 2 * rt + 1)
      let inv2s2 = 0.5 / (styl * styl)
      for k in -rt...rt { kw[k + rt] = exp(-Double(k * k) * inv2s2) }
      let kwC = kw
      var tmp = [Double](repeating: 0, count: n)
      func blurTensor(_ a: inout [Double]) throws {
        try Task.checkCancellation()
        a.withUnsafeBufferPointer { aBuf in
          tmp.withUnsafeMutableBufferPointer { tBuf in
            nonisolated(unsafe) let src = aBuf.baseAddress!
            nonisolated(unsafe) let dst = tBuf.baseAddress!
            DispatchQueue.concurrentPerform(iterations: h) { y in
              let row = y * w
              for x in 0..<w {
                var acc = 0.0, ws = 0.0
                let kLo = max(-rt, -x), kHi = min(rt, w - 1 - x)
                for k in kLo...kHi {
                  let wt = kwC[k + rt]
                  acc += wt * src[row + x + k]
                  ws += wt
                }
                dst[row + x] = ws > 1e-12 ? acc / ws : src[row + x]
              }
            }
          }
        }
        tmp.withUnsafeBufferPointer { tBuf in
          a.withUnsafeMutableBufferPointer { aBuf in
            nonisolated(unsafe) let src = tBuf.baseAddress!
            nonisolated(unsafe) let dst = aBuf.baseAddress!
            DispatchQueue.concurrentPerform(iterations: h) { y in
              let row = y * w
              let kLo = max(-rt, -y), kHi = min(rt, h - 1 - y)
              var ws = 0.0
              for k in kLo...kHi { ws += kwC[k + rt] }
              let invW = ws > 1e-12 ? 1.0 / ws : 1.0
              for x in 0..<w {
                var acc = 0.0
                for k in kLo...kHi {
                  acc += kwC[k + rt] * src[(y + k) * w + x]
                }
                dst[row + x] = acc * invW
              }
            }
          }
        }
      }
      try blurTensor(&tE)
      try blurTensor(&tF)
      try blurTensor(&tG)
    }

    // 3. Parallel tangent vector field t = normalize(E - l1, F) with vertical (0, 1) fallback
    var vx = [Double](repeating: 0, count: n)
    var vy = [Double](repeating: 1, count: n)
    tE.withUnsafeBufferPointer { eBuf in
      tF.withUnsafeBufferPointer { fBuf in
        tG.withUnsafeBufferPointer { gBuf in
          vx.withUnsafeMutableBufferPointer { vxBuf in
            vy.withUnsafeMutableBufferPointer { vyBuf in
              nonisolated(unsafe) let pe = eBuf.baseAddress!
              nonisolated(unsafe) let pf = fBuf.baseAddress!
              nonisolated(unsafe) let pg = gBuf.baseAddress!
              nonisolated(unsafe) let pvx = vxBuf.baseAddress!
              nonisolated(unsafe) let pvy = vyBuf.baseAddress!
              DispatchQueue.concurrentPerform(iterations: h) { y in
                let row = y * w
                for x in 0..<w {
                  let i = row + x
                  let e = pe[i], f = pf[i], g = pg[i]
                  let l1 = 0.5 * (e + g + hypot(e - g, 2.0 * f))
                  let ux = e - l1
                  let uy = f
                  let nrm = hypot(ux, uy)
                  if nrm > 1e-12 {
                    pvx[i] = ux / nrm
                    pvy[i] = uy / nrm
                  } else {
                    pvx[i] = 0.0
                    pvy[i] = 1.0
                  }
                }
              }
            }
          }
        }
      }
    }

    // 4. Parallel non-renormalized bilinear Euler Gaussian LIC (single shared bilinear weight computation per step, 0 heap allocs!)
    let clean = max(0.0, s.cleanliness)
    let sigmaLIC = 2.0 + 1.3 * clean
    let maxD = max(1, Int(ceil(2.0 * sigmaLIC)))
    var licW = [Double](repeating: 0, count: maxD + 1)
    let inv2lic2 = 0.5 / (sigmaLIC * sigmaLIC)
    for k in 1...maxD { licW[k] = exp(-Double(k * k) * inv2lic2) }
    let licWC = licW

    var outR = [Double](repeating: 0, count: n)
    var outG = [Double](repeating: 0, count: n)
    var outB = [Double](repeating: 0, count: n)
    let lighting = s.lighting
    var bristle = lighting ? [Double](repeating: 0, count: n) : [Double](repeating: 0, count: 1)
    let maxXf = Double(w - 1), maxYf = Double(h - 1)

    srcR.withUnsafeBufferPointer { srBuf in
      srcG.withUnsafeBufferPointer { sgBuf in
        srcB.withUnsafeBufferPointer { sbBuf in
          vx.withUnsafeBufferPointer { vxBuf in
            vy.withUnsafeBufferPointer { vyBuf in
              outR.withUnsafeMutableBufferPointer { orBuf in
                outG.withUnsafeMutableBufferPointer { ogBuf in
                  outB.withUnsafeMutableBufferPointer { obBuf in
                    bristle.withUnsafeMutableBufferPointer { brBuf in
                      nonisolated(unsafe) let sr = srBuf.baseAddress!
                      nonisolated(unsafe) let sg = sgBuf.baseAddress!
                      nonisolated(unsafe) let sb = sbBuf.baseAddress!
                      nonisolated(unsafe) let pvxArr = vxBuf.baseAddress!
                      nonisolated(unsafe) let pvyArr = vyBuf.baseAddress!
                      nonisolated(unsafe) let oR = orBuf.baseAddress!
                      nonisolated(unsafe) let oG = ogBuf.baseAddress!
                      nonisolated(unsafe) let oB = obBuf.baseAddress!
                      nonisolated(unsafe) let br = brBuf.baseAddress!
                      DispatchQueue.concurrentPerform(iterations: h) { y0 in
                        let row = y0 * w
                        for x0 in 0..<w {
                          let i0 = row + x0
                          var ar = sr[i0], ag = sg[i0], ab = sb[i0]
                          var wsum = 1.0
                          var bAcc = lighting ? Double(StylizeEngine.hash(x0, y0, 71, 0)) : 0.0
                          let v0x = pvxArr[i0], v0y = pvyArr[i0]

                          for dir in 0..<2 {
                            let sgn = dir == 0 ? 1.0 : -1.0
                            var px = Double(x0), py = Double(y0)
                            var pvx = v0x * sgn, pvy = v0y * sgn
                            for k in 1...maxD {
                              px += pvx
                              py += pvy
                              if px < 0.0 || px > maxXf || py < 0.0 || py > maxYf { break }
                              let wt = licWC[k]
                              // Compute exact 8-bit fixed-point subpixel bilinear indices & weights ONCE for all 5 fields!
                              let qx = floor(px * 256.0 + 0.5) / 256.0
                              let qy = floor(py * 256.0 + 0.5) / 256.0
                              let cx = min(maxXf, max(0.0, qx))
                              let cy = min(maxYf, max(0.0, qy))
                              let bx0 = Int(floor(cx)), by0 = Int(floor(cy))
                              let bx1 = min(w - 1, bx0 + 1), by1 = min(h - 1, by0 + 1)
                              let fx = cx - Double(bx0), fy = cy - Double(by0)
                              let w00 = (1.0 - fx) * (1.0 - fy), w10 = fx * (1.0 - fy)
                              let w01 = (1.0 - fx) * fy,         w11 = fx * fy
                              let k00 = by0 * w + bx0, k10 = by0 * w + bx1
                              let k01 = by1 * w + bx0, k11 = by1 * w + bx1
                              ar += wt * (sr[k00] * w00 + sr[k10] * w10 + sr[k01] * w01 + sr[k11] * w11)
                              ag += wt * (sg[k00] * w00 + sg[k10] * w10 + sg[k01] * w01 + sg[k11] * w11)
                              ab += wt * (sb[k00] * w00 + sb[k10] * w10 + sb[k01] * w01 + sb[k11] * w11)
                              wsum += wt
                              if lighting {
                                bAcc += wt * Double(StylizeEngine.hash(Int(px.rounded()), Int(py.rounded()), 71, 0))
                              }
                              var nvx = pvxArr[k00] * w00 + pvxArr[k10] * w10 + pvxArr[k01] * w01 + pvxArr[k11] * w11
                              var nvy = pvyArr[k00] * w00 + pvyArr[k10] * w10 + pvyArr[k01] * w01 + pvyArr[k11] * w11
                              if nvx * pvx + nvy * pvy < 0.0 {
                                nvx = -nvx; nvy = -nvy
                              }
                              pvx = nvx; pvy = nvy
                            }
                          }

                          oR[i0] = ar / wsum
                          oG[i0] = ag / wsum
                          oB[i0] = ab / wsum
                          if lighting { br[i0] = bAcc / wsum - 0.5 }
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
    try Task.checkCancellation()

    // 5. Parallel optional Phong specular impasto relief when `lighting == true`
    if lighting {
      let ang = s.angle * (.pi / 180.0)
      let elev = 45.0 * (.pi / 180.0)
      let lx = cos(ang) * cos(elev), ly = -sin(ang) * cos(elev), lz = sin(elev)
      let hm = sqrt(lx * lx + ly * ly + (lz + 1.0) * (lz + 1.0))
      let hxL = lx / hm, hyL = ly / hm, hzL = (lz + 1.0) / hm
      let amp = s.bristleDetail / 10.0
      let shine = s.shine / 10.0
      let flatSpec = pow(hzL, 40.0)
      let invS = 1.0 / scaleVal
      var heights = [Double](repeating: 0, count: n)
      outR.withUnsafeBufferPointer { rBuf in
        outG.withUnsafeBufferPointer { gBuf in
          outB.withUnsafeBufferPointer { bBuf in
            bristle.withUnsafeBufferPointer { brBuf in
              heights.withUnsafeMutableBufferPointer { hBuf in
                nonisolated(unsafe) let orP = rBuf.baseAddress!
                nonisolated(unsafe) let ogP = gBuf.baseAddress!
                nonisolated(unsafe) let obP = bBuf.baseAddress!
                nonisolated(unsafe) let brP = brBuf.baseAddress!
                nonisolated(unsafe) let hp = hBuf.baseAddress!
                DispatchQueue.concurrentPerform(iterations: h) { y in
                  let row = y * w
                  for x in 0..<w {
                    let i = row + x
                    hp[i] = ((orP[i] + ogP[i] + obP[i]) * (invS / 3.0)) * 2.0 + brP[i] * amp * 6.0
                  }
                }
              }
            }
          }
        }
      }
      heights.withUnsafeBufferPointer { hBuf in
        outR.withUnsafeMutableBufferPointer { rBuf in
          outG.withUnsafeMutableBufferPointer { gBuf in
            outB.withUnsafeMutableBufferPointer { bBuf in
              nonisolated(unsafe) let hp = hBuf.baseAddress!
              nonisolated(unsafe) let orP = rBuf.baseAddress!
              nonisolated(unsafe) let ogP = gBuf.baseAddress!
              nonisolated(unsafe) let obP = bBuf.baseAddress!
              DispatchQueue.concurrentPerform(iterations: h) { y in
                let row = y * w
                let ym = max(0, y - 1) * w, yp = min(h - 1, y + 1) * w
                for x in 0..<w {
                  let i = row + x
                  let xm = max(0, x - 1), xp = min(w - 1, x + 1)
                  let dHx = hp[row + xp] - hp[row + xm]
                  let dHy = hp[yp + x] - hp[ym + x]
                  let nx = -dHx * 0.5, ny = -dHy * 0.5
                  let nm = sqrt(nx * nx + ny * ny + 1.0)
                  let ndl = (nx * lx + ny * ly + lz) / nm
                  let ndh = max(0.0, (nx * hxL + ny * hyL + hzL) / nm)
                  let shade = 1.0 + (ndl - lz) * 1.2
                  let spec = shine * max(0.0, pow(ndh, 40.0) - flatSpec) * 0.8 * scaleVal
                  orP[i] = orP[i] * shade + spec
                  ogP[i] = ogP[i] * shade + spec
                  obP[i] = obP[i] * shade + spec
                }
              }
            }
          }
        }
      }
    }

    if !is16 && surface.depth == .u8 {
      outR.withUnsafeBufferPointer { rBuf in
        outG.withUnsafeBufferPointer { gBuf in
          outB.withUnsafeBufferPointer { bBuf in
            packed8.withUnsafeMutableBufferPointer { dstBuf in
              nonisolated(unsafe) let orP = rBuf.baseAddress!
              nonisolated(unsafe) let ogP = gBuf.baseAddress!
              nonisolated(unsafe) let obP = bBuf.baseAddress!
              nonisolated(unsafe) let dst = dstBuf.baseAddress!
              DispatchQueue.concurrentPerform(iterations: h) { y in
                let row = y * w
                for x in 0..<w {
                  let i = row + x
                  let o = i * 4
                  dst[o] = UInt8(min(255, max(0, Int(floor(orP[i] + 0.5)))))
                  dst[o + 1] = UInt8(min(255, max(0, Int(floor(ogP[i] + 0.5)))))
                  dst[o + 2] = UInt8(min(255, max(0, Int(floor(obP[i] + 0.5)))))
                }
              }
            }
          }
        }
      }
      return packed8.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: surface.colorEncoding)
      }
    }

    var result = surface
    for y in 0..<h {
      let row = y * w
      for x in 0..<w {
        let i = row + x
        if is16 {
          let r = min(32_768, max(0, Int(floor(outR[i] + 0.5))))
          let g = min(32_768, max(0, Int(floor(outG[i] + 0.5))))
          let b = min(32_768, max(0, Int(floor(outB[i] + 0.5))))
          result.setPixel(x: x, y: y, Pixel(
            NormalLayerComposite.normalized(r, depth: .u16),
            NormalLayerComposite.normalized(g, depth: .u16),
            NormalLayerComposite.normalized(b, depth: .u16), srcA[i]))
        } else {
          let r = min(255, max(0, Int(floor(outR[i] + 0.5))))
          let g = min(255, max(0, Int(floor(outG[i] + 0.5))))
          let b = min(255, max(0, Int(floor(outB[i] + 0.5))))
          result.setPixel(x: x, y: y, Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, srcA[i]))
        }
      }
    }
    return result
  }
}
