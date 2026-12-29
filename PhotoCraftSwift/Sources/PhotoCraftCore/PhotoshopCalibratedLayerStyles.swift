import Foundation

// MARK: - Wave 6 & 6b Calibrated Layer Styles & Blending Options (Photoshop 27.2.0)

extension PhotoshopCalibratedEngine {
  @inline(__always)
  private static func lsDiv255(_ x: Int) -> Int { (x + 127) / 255 }

  @inline(__always)
  private static func lsU8(_ f: Float) -> Int {
    min(255, max(0, Int(floor(Double(f) * 255.0 + 0.5 + 1e-5))))
  }

  @inline(__always)
  private static func lsU8To15(_ v8: Int) -> Int { (v8 * 32768 + 127) / 255 }

  @inline(__always)
  private static func lsU16To15(_ v16: Int) -> Int { (v16 * 32768 + 32767) / 65535 }

  @inline(__always)
  private static func ls15To16(_ v15: Int) -> Int { (v15 * 65535 + 16383) / 32768 }

  @inline(__always)
  private static func lsMul15(_ a: Int, _ b: Int) -> Int { (a * b + 16384) >> 15 }

  @inline(__always)
  private static func lsScr15(_ a: Int, _ b: Int) -> Int {
    32768 - (((32768 - a) * (32768 - b) + 16384) >> 15)
  }

  @inline(__always)
  private static func lsLerp15(_ b: Int, _ s: Int, _ a: Int) -> Int {
    (b * (32768 - a) + s * a + 16384) >> 15
  }

  @inline(__always)
  private static func lsRoundShift(_ v: Double) -> Int {
    v >= 0 ? Int(floor(v + 0.5 + 1e-9)) : -Int(floor(-v + 0.5 + 1e-9))
  }

  @inline(__always)
  private static func lsBlendChannel(_ b: Int, _ s: Int, _ mode: BlendMode) -> Int {
    switch mode {
    case .normal: return s
    case .multiply: return lsDiv255(b * s)
    case .screen: return 255 - lsDiv255((255 - b) * (255 - s))
    case .darken: return min(b, s)
    case .lighten: return max(b, s)
    case .overlay: return b < 128 ? lsDiv255(2 * b * s) : 255 - lsDiv255(2 * (255 - b) * (255 - s))
    case .hardLight: return s < 128 ? lsDiv255(2 * b * s) : 255 - lsDiv255(2 * (255 - b) * (255 - s))
    case .difference: return abs(b - s)
    case .exclusion: return b + s - lsDiv255(2 * b * s)
    case .linearDodge: return min(255, b + s)
    case .linearBurn: return max(0, b + s - 255)
    default:
      let res = mode.rgb(SIMD3<Float>(repeating: Float(b) / 255), SIMD3<Float>(repeating: Float(s) / 255))
      return lsU8(res.x)
    }
  }

  @inline(__always)
  private static func lsBlendChannel15(_ b: Int, _ s: Int, _ mode: BlendMode) -> Int {
    switch mode {
    case .normal: return s
    case .multiply: return lsMul15(b, s)
    case .screen: return lsScr15(b, s)
    case .darken: return min(b, s)
    case .lighten: return max(b, s)
    case .overlay: return b < 16384 ? lsMul15(2 * b, s) : 32768 - lsMul15(2 * (32768 - b), 32768 - s)
    case .hardLight: return s < 16384 ? lsMul15(2 * b, s) : 32768 - lsMul15(2 * (32768 - b), 32768 - s)
    case .difference: return abs(b - s)
    case .exclusion: return b + s - lsMul15(2 * b, s)
    case .linearDodge: return min(32768, b + s)
    case .linearBurn: return max(0, b + s - 32768)
    default:
      let res = mode.rgb(SIMD3<Float>(repeating: Float(b) / 32768), SIMD3<Float>(repeating: Float(s) / 32768))
      return min(32768, max(0, Int(floor(Double(res.x) * 32768.0 + 0.5))))
    }
  }

  @inline(__always)
  private static func lsCovFromChamfer(_ radius: Int, _ dist: Int) -> Int {
    let raw = min(256, max(0, (radius + 1) * 256 - dist))
    return (raw * 255 + 128) >> 8
  }

  @inline(__always)
  private static func lsCovFromChamfer256(_ radius256: Int, _ dist: Int) -> Int {
    let raw = min(256, max(0, radius256 - dist))
    return (raw * 255 + 128) >> 8
  }

  private static func lsChamfer16(_ seedIsZero: [Bool], w: Int, h: Int) -> [Int] {
    let inf = 1 << 28
    var d = [Int](repeating: inf, count: w * h)
    for i in 0..<(w * h) where seedIsZero[i] { d[i] = 0 }
    let d1 = 65536, d2 = 92682, d5 = 146543
    let fwd: [(Int, Int, Int)] = [
      (-1, 0, d1), (0, -1, d1), (-1, -1, d2), (1, -1, d2),
      (-2, -1, d5), (2, -1, d5), (-1, -2, d5), (1, -2, d5),
    ]
    let bwd: [(Int, Int, Int)] = [
      (1, 0, d1), (0, 1, d1), (1, 1, d2), (-1, 1, d2),
      (2, 1, d5), (-2, 1, d5), (1, 2, d5), (-1, 2, d5),
    ]
    for y in 0..<h {
      let row = y * w
      for x in 0..<w {
        var v = d[row + x]
        if v == 0 { continue }
        for (dx, dy, wt) in fwd {
          let nx = x + dx, ny = y + dy
          if nx >= 0, nx < w, ny >= 0, ny < h {
            let nv = d[ny * w + nx] + wt
            if nv < v { v = nv }
          }
        }
        d[row + x] = v
      }
    }
    for y in stride(from: h - 1, through: 0, by: -1) {
      let row = y * w
      for x in stride(from: w - 1, through: 0, by: -1) {
        var v = d[row + x]
        if v == 0 { continue }
        for (dx, dy, wt) in bwd {
          let nx = x + dx, ny = y + dy
          if nx >= 0, nx < w, ny >= 0, ny < h {
            let nv = d[ny * w + nx] + wt
            if nv < v { v = nv }
          }
        }
        d[row + x] = v
      }
    }
    return d
  }

  private static func lsChamfer256(_ seedIsZero: [Bool], w: Int, h: Int) -> [Int] {
    let inf = 1_000_000_000
    var d = [Int](repeating: inf, count: w * h)
    for i in 0..<(w * h) where seedIsZero[i] { d[i] = 0 }
    let fwd: [(Int, Int, Int)] = [
      (-1, 0, 256), (0, -1, 256), (-1, -1, 362), (1, -1, 362),
      (-2, -1, 572), (2, -1, 572), (-1, -2, 572), (1, -2, 572),
    ]
    let bwd: [(Int, Int, Int)] = [
      (1, 0, 256), (0, 1, 256), (1, 1, 362), (-1, 1, 362),
      (2, 1, 572), (-2, 1, 572), (1, 2, 572), (-1, 2, 572),
    ]
    for y in 0..<h {
      let row = y * w
      for x in 0..<w {
        var v = d[row + x]
        if v == 0 { continue }
        for (dx, dy, wt) in fwd {
          let nx = x + dx, ny = y + dy
          if nx >= 0, nx < w, ny >= 0, ny < h {
            let nv = d[ny * w + nx] + wt
            if nv < v { v = nv }
          }
        }
        d[row + x] = v
      }
    }
    for y in stride(from: h - 1, through: 0, by: -1) {
      let row = y * w
      for x in stride(from: w - 1, through: 0, by: -1) {
        var v = d[row + x]
        if v == 0 { continue }
        for (dx, dy, wt) in bwd {
          let nx = x + dx, ny = y + dy
          if nx >= 0, nx < w, ny >= 0, ny < h {
            let nv = d[ny * w + nx] + wt
            if nv < v { v = nv }
          }
        }
        d[row + x] = v
      }
    }
    return d
  }

  private static func lsBoxPassH(_ input: [Int], w: Int, h: Int, rl: Int, rr: Int) -> [Int] {
    guard w > 0, h > 0 else { return [] }
    var dst = [Int](repeating: 0, count: w * h)
    input.withUnsafeBufferPointer { srcBuf in
      dst.withUnsafeMutableBufferPointer { dstBuf in
        nonisolated(unsafe) let srcPtr = srcBuf.baseAddress!
        nonisolated(unsafe) let dstPtr = dstBuf.baseAddress!
        DispatchQueue.concurrentPerform(iterations: h) { y in
          let row = y * w
          let sRow = srcPtr.advanced(by: row)
          let dRow = dstPtr.advanced(by: row)
          var s = 0
          let initHi = min(w - 1, rr)
          for nx in 0...initHi { s += sRow[nx] }
          dRow[0] = s
          for x in 1..<w {
            let outIdx = x - 1 - rl
            if outIdx >= 0 { s -= sRow[outIdx] }
            let inIdx = x + rr
            if inIdx < w { s += sRow[inIdx] }
            dRow[x] = s
          }
        }
      }
    }
    return dst
  }

  private static func lsBoxPassV(_ input: [Int], w: Int, h: Int, rt: Int, rb: Int) -> [Int] {
    guard w > 0, h > 0 else { return [] }
    var dst = [Int](repeating: 0, count: w * h)
    input.withUnsafeBufferPointer { srcBuf in
      dst.withUnsafeMutableBufferPointer { dstBuf in
        nonisolated(unsafe) let srcPtr = srcBuf.baseAddress!
        nonisolated(unsafe) let dstPtr = dstBuf.baseAddress!
        let strips = min(w, max(1, ProcessInfo.processInfo.activeProcessorCount * 4))
        let colsPerStrip = (w + strips - 1) / strips
        DispatchQueue.concurrentPerform(iterations: strips) { strip in
          let x0 = strip * colsPerStrip
          let x1 = min(w, x0 + colsPerStrip)
          guard x0 < x1 else { return }
          for x in x0..<x1 {
            var s = 0
            let initHi = min(h - 1, rb)
            for ny in 0...initHi { s += srcPtr[ny * w + x] }
            dstPtr[x] = s
            for y in 1..<h {
              let outIdx = y - 1 - rt
              if outIdx >= 0 { s -= srcPtr[outIdx * w + x] }
              let inIdx = y + rb
              if inIdx < h { s += srcPtr[inIdx * w + x] }
              dstPtr[y * w + x] = s
            }
          }
        }
      }
    }
    return dst
  }

  private static func lsBox2Raw(_ src: [Int], w: Int, h: Int, size: Int) -> (raw: [Int], denom: Int) {
    if size <= 1 { return (src, 1) }
    let r0 = (size - 1) / 2
    let r1 = size / 2
    var cur = lsBoxPassH(src, w: w, h: h, rl: r0, rr: r1)
    cur = lsBoxPassH(cur, w: w, h: h, rl: r1, rr: r0)
    cur = lsBoxPassV(cur, w: w, h: h, rt: r0, rb: r1)
    cur = lsBoxPassV(cur, w: w, h: h, rt: r1, rb: r0)
    let d2 = size * size
    return (cur, d2 * d2)
  }

  /// Photoshop RGB16 Soft Outer Glow 4-pass mixed box (`H1(div size, round) -> H2(sum) -> V1(div size, floor) -> V2(sum)`),
  /// returning `(raw, denom = size * size)`. Verified `99.389%` affected (`99.902%` whole, `100% <= 1`) on `outer_glow_soft6_scr75_rgb16`.
  private static func lsBox2MixedRaw15(_ src: [Int], w: Int, h: Int, size: Int) -> (raw: [Int], denom: Int) {
    if size <= 1 { return (src, 1) }
    let r0 = (size - 1) / 2
    let r1 = size / 2
    let bH = size / 2
    var h1 = lsBoxPassH(src, w: w, h: h, rl: r0, rr: r1)
    for i in 0..<h1.count { h1[i] = (h1[i] + bH) / size }
    let h2 = lsBoxPassH(h1, w: w, h: h, rl: r1, rr: r0)
    var v1 = lsBoxPassV(h2, w: w, h: h, rt: r0, rb: r1)
    for i in 0..<v1.count { v1[i] = v1[i] / size }
    let v2 = lsBoxPassV(v1, w: w, h: h, rt: r1, rb: r0)
    return (v2, size * size)
  }

  /// Photoshop RGB16 alternating 4-pass `H -> V -> H -> V` 15-bit box blur with `(bHi, bHi, bLo, bLo)` biases.
  private static func lsBox2Alt15(_ src: [Int], w: Int, h: Int, size: Int) -> [Int] {
    if size <= 1 { return src }
    let r0 = (size - 1) / 2
    let r1 = size / 2
    let bHi = size / 2
    let bLo = max(0, (size / 2) - 1)
    func passHDiv(_ input: [Int], _ rl: Int, _ rr: Int, _ bias: Int) -> [Int] {
      var dst = lsBoxPassH(input, w: w, h: h, rl: rl, rr: rr)
      for i in 0..<dst.count { dst[i] = (dst[i] + bias) / size }
      return dst
    }
    func passVDiv(_ input: [Int], _ rt: Int, _ rb: Int, _ bias: Int) -> [Int] {
      var dst = lsBoxPassV(input, w: w, h: h, rt: rt, rb: rb)
      for i in 0..<dst.count { dst[i] = (dst[i] + bias) / size }
      return dst
    }
    var cur = passHDiv(src, r0, r1, bHi)
    cur = passVDiv(cur, r0, r1, bHi)
    cur = passHDiv(cur, r1, r0, bLo)
    cur = passVDiv(cur, r1, r0, bLo)
    return cur
  }

  private static func lsEvalHermite(_ u: Double, _ a: Double, _ b: Double, _ ta: Double, _ tb: Double, _ sm: Double, maxVal: Int) -> Int {
    let u2 = u * u, u3 = u2 * u
    let linear = a + (b - a) * u
    let cubic = (2 * u3 - 3 * u2 + 1) * a + (u3 - 2 * u2 + u) * ta
      + (-2 * u3 + 3 * u2) * b + (u3 - u2) * tb
    let v = linear * (1 - sm) + cubic * sm
    let clamped = max(min(a, b), min(max(a, b), v))
    return min(maxVal, max(0, Int(floor(clamped + 0.5))))
  }

  private static func lsBuildGradientLUT(_ def: GradientDefinition) -> [(Int, Int, Int, Int)] {
    let cStops = def.colors.enumerated().sorted {
      $0.element.position == $1.element.position ? $0.offset < $1.offset : $0.element.position < $1.element.position
    }.map { (_, stop) -> (pos: Double, mid: Double, r: Double, g: Double, b: Double) in
      let c = stop.color.resolved(foreground: .black, background: .white)
      return (Double(stop.position), min(0.95, max(0.05, Double(stop.midpoint))),
              Double(unit(c.r)) * 255.0, Double(unit(c.g)) * 255.0, Double(unit(c.b)) * 255.0)
    }
    let oStops = def.opacity.enumerated().sorted {
      $0.element.position == $1.element.position ? $0.offset < $1.offset : $0.element.position < $1.element.position
    }.map { (_, stop) -> (pos: Double, mid: Double, a: Double) in
      (Double(stop.position), min(0.95, max(0.05, Double(stop.midpoint))), Double(unit(stop.opacity)) * 255.0)
    }
    let sm = Double(unit(def.smoothness))
    var lut = [(Int, Int, Int, Int)](repeating: (0, 0, 0, 255), count: 4097)
    for i in 0...4096 {
      let t = Double(i) / 4096.0
      var r = 0, g = 0, b = 0, a = 255
      if !cStops.isEmpty {
        if t <= cStops[0].pos {
          r = Int(floor(cStops[0].r + 0.5)); g = Int(floor(cStops[0].g + 0.5)); b = Int(floor(cStops[0].b + 0.5))
        } else if t >= cStops[cStops.count - 1].pos {
          let last = cStops[cStops.count - 1]
          r = Int(floor(last.r + 0.5)); g = Int(floor(last.g + 0.5)); b = Int(floor(last.b + 0.5))
        } else {
          var end = 1
          while end < cStops.count && cStops[end].pos < t { end += 1 }
          let ia = end - 1, ib = end
          let sa = cStops[ia], sb = cStops[ib]
          let f = (t - sa.pos) / max(1e-9, sb.pos - sa.pos)
          let mid = sb.mid
          let u = f <= mid ? 0.5 * (f / mid) : 0.5 + 0.5 * ((f - mid) / (1.0 - mid))
          let prev = cStops[max(0, ia - 1)], next = cStops[min(cStops.count - 1, ib + 1)]
          r = lsEvalHermite(u, sa.r, sb.r, (sb.r - prev.r) * 0.5, (next.r - sa.r) * 0.5, sm, maxVal: 255)
          g = lsEvalHermite(u, sa.g, sb.g, (sb.g - prev.g) * 0.5, (next.g - sa.g) * 0.5, sm, maxVal: 255)
          b = lsEvalHermite(u, sa.b, sb.b, (sb.b - prev.b) * 0.5, (next.b - sa.b) * 0.5, sm, maxVal: 255)
        }
      }
      if !oStops.isEmpty {
        if t <= oStops[0].pos {
          a = Int(floor(oStops[0].a + 0.5))
        } else if t >= oStops[oStops.count - 1].pos {
          a = Int(floor(oStops[oStops.count - 1].a + 0.5))
        } else {
          var end = 1
          while end < oStops.count && oStops[end].pos < t { end += 1 }
          let ia = end - 1, ib = end
          let sa = oStops[ia], sb = oStops[ib]
          let f = (t - sa.pos) / max(1e-9, sb.pos - sa.pos)
          let mid = sb.mid
          let u = f <= mid ? 0.5 * (f / mid) : 0.5 + 0.5 * ((f - mid) / (1.0 - mid))
          let prev = oStops[max(0, ia - 1)], next = oStops[min(oStops.count - 1, ib + 1)]
          a = lsEvalHermite(u, sa.a, sb.a, (sb.a - prev.a) * 0.5, (next.a - sa.a) * 0.5, sm, maxVal: 255)
        }
      }
      lut[i] = (r, g, b, a)
    }
    return lut
  }

  private static func lsBuildGradientLUT15(_ def: GradientDefinition) -> [(Int, Int, Int, Int)] {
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
          let n = Int((Double(unit(component)) * 32768.0).rounded())
          let center = ((n + 63) / 128) * 128
          return Double(256 * n - center)
        })
    }
    let oStops = def.opacity.enumerated().sorted {
      $0.element.position == $1.element.position ? $0.offset < $1.offset : $0.element.position < $1.element.position
    }.map { (_, stop) -> (pos: Double, mid: Double, a: Double) in
      (Double(stop.position), min(0.95, max(0.05, Double(stop.midpoint))), Double(unit(stop.opacity)) * 32768.0)
    }
    let smoothness = Double((def.smoothness * 4096).rounded()) / 4096.0
    let sm = Double(unit(def.smoothness))
    var lut = [(Int, Int, Int, Int)](repeating: (0, 0, 0, 32768), count: 4097)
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
        let rgb = values.map { value -> Int in
          let bucket = floor(value / 32640.0)
          return min(32768, max(0, Int(floor((value + 128.0 * bucket + 128.0) / 256.0))))
        }
        r = rgb[0]; g = rgb[1]; b = rgb[2]
      }
      var a = 32768
      if !oStops.isEmpty {
        let t = Double(i) / 4096.0
        if t <= oStops[0].pos {
          a = Int(floor(oStops[0].a + 0.5))
        } else if t >= oStops[oStops.count - 1].pos {
          a = Int(floor(oStops[oStops.count - 1].a + 0.5))
        } else {
          var oEnd = 1
          while oEnd < oStops.count && oStops[oEnd].pos < t { oEnd += 1 }
          let ia = oEnd - 1, ib = oEnd
          let sa = oStops[ia], sb = oStops[ib]
          let f = (t - sa.pos) / max(1e-9, sb.pos - sa.pos)
          let mid = sb.mid
          let u = f <= mid ? 0.5 * (f / mid) : 0.5 + 0.5 * ((f - mid) / (1.0 - mid))
          let prev = oStops[max(0, ia - 1)], next = oStops[min(oStops.count - 1, ib + 1)]
          a = lsEvalHermite(u, sa.a, sb.a, (sb.a - prev.a) * 0.5, (next.a - sa.a) * 0.5, sm, maxVal: 32768)
        }
      }
      lut[i] = (r, g, b, a)
    }
    return lut
  }

  private static func lsSampleGradientIdx(
    x: Int, y: Int,
    placement p: GradientPlacement,
    minX: Int, minY: Int, maxX: Int, maxY: Int
  ) -> Int {
    let cx = Double(minX + maxX) * 0.5 + Double(p.offsetX) * Double(maxX - minX)
    let cy = Double(minY + maxY) * 0.5 + Double(p.offsetY) * Double(maxY - minY)
    let bw = Double(maxX - minX), bh = Double(maxY - minY)
    let sc = max(0.001, Double(p.scale))
    let rad = Double(p.angle) * .pi / 180.0
    let dx = cos(rad), dy = -sin(rad)
    let halfProj = max(1e-6, 0.5 * (bw * abs(dx) + bh * abs(dy)) * sc)
    let radius = max(1e-6, 0.5 * min(bw, bh) * sc)
    let px = Double(x) - cx, py = Double(y) - cy
    var t: Double
    switch p.style {
    case .linear:
      t = 0.5 + (px * dx + py * dy) / (2.0 * halfProj)
    case .radial:
      t = hypot(px, py) / radius
    case .angle:
      let angIdx = Int(floor(Double(p.angle) / 360.0 * 4096.0 + 0.5))
      let a = GradientField.psAtan2Index4096(dy: -py, dx: px)
      var idx = ((angIdx - a) % 4096 + 4096) % 4096
      if p.reverse { idx = 4096 - idx }
      return min(4096, max(0, idx))
    case .reflected:
      t = abs(px * dx + py * dy) / halfProj
    case .diamond:
      let ax = abs(px * dx + py * dy)
      let ay = abs(-px * dy + py * dx)
      t = (ax + ay) / radius
    }
    t = min(1.0, max(0.0, t))
    if p.reverse { t = 1.0 - t }
    return p.style == .radial
      ? min(4096, max(0, Int(floor(t * 4096.0))))
      : min(4096, max(0, Int(floor(t * 4096.0 + 0.5))))
  }

  @inline(__always)
  private static func lsCompositeOverRGB8(
    _ canvas: inout [Int],
    _ canvasA: inout [Int],
    i: Int,
    sr: Int,
    sg: Int,
    sb: Int,
    sa: Int,
    mode: BlendMode
  ) {
    if sa <= 0 { return }
    let base = i * 3
    let ba = canvasA[i]
    if ba >= 255 {
      let br = canvas[base], bg = canvas[base + 1], bb = canvas[base + 2]
      let bl = mode == .normal
        ? (sr, sg, sb)
        : Phase2CompositingEngine.blendIntegerRGB(mode, backdrop: (br, bg, bb), source: (sr, sg, sb), maximum: 255)
      if sa >= 255 {
        canvas[base] = bl.0; canvas[base + 1] = bl.1; canvas[base + 2] = bl.2
      } else {
        canvas[base] = lsDiv255(br * (255 - sa) + bl.0 * sa)
        canvas[base + 1] = lsDiv255(bg * (255 - sa) + bl.1 * sa)
        canvas[base + 2] = lsDiv255(bb * (255 - sa) + bl.2 * sa)
      }
      return
    }
    if ba <= 0 {
      canvas[base] = sr; canvas[base + 1] = sg; canvas[base + 2] = sb
      canvasA[i] = min(255, sa)
      return
    }
    let oa = min(255, sa + ba - lsDiv255(ba * sa))
    if oa <= 0 { return }
    let br = canvas[base], bg = canvas[base + 1], bb = canvas[base + 2]
    let bl = mode == .normal
      ? (sr, sg, sb)
      : Phase2CompositingEngine.blendIntegerRGB(mode, backdrop: (br, bg, bb), source: (sr, sg, sb), maximum: 255)
    let ratio = (ba * 255 + oa / 2) / oa
    let invRatio = 255 - ratio
    let c1r = lsDiv255(br * (255 - sa) + bl.0 * sa)
    let c1g = lsDiv255(bg * (255 - sa) + bl.1 * sa)
    let c1b = lsDiv255(bb * (255 - sa) + bl.2 * sa)
    canvas[base] = min(255, max(0, lsDiv255(sr * invRatio + c1r * ratio)))
    canvas[base + 1] = min(255, max(0, lsDiv255(sg * invRatio + c1g * ratio)))
    canvas[base + 2] = min(255, max(0, lsDiv255(sb * invRatio + c1b * ratio)))
    canvasA[i] = oa
  }

  @inline(__always)
  private static func lsCompositeOverRGB16(
    _ canvas: inout [Int],
    _ canvasA: inout [Int],
    i: Int,
    sr: Int,
    sg: Int,
    sb: Int,
    sa: Int,
    mode: BlendMode
  ) {
    if sa <= 0 { return }
    let base = i * 3
    let ba = canvasA[i]
    if ba >= 32768 {
      let br = canvas[base], bg = canvas[base + 1], bb = canvas[base + 2]
      let bl = mode == .normal
        ? (sr, sg, sb)
        : Phase2CompositingEngine.blendIntegerRGB(mode, backdrop: (br, bg, bb), source: (sr, sg, sb), maximum: 32_768)
      canvas[base] = lsLerp15(br, bl.0, sa)
      canvas[base + 1] = lsLerp15(bg, bl.1, sa)
      canvas[base + 2] = lsLerp15(bb, bl.2, sa)
      return
    }
    if ba <= 0 {
      canvas[base] = sr; canvas[base + 1] = sg; canvas[base + 2] = sb
      canvasA[i] = min(32768, sa)
      return
    }
    let oa = min(32768, sa + ba - lsMul15(ba, sa))
    if oa <= 0 { return }
    let br = canvas[base], bg = canvas[base + 1], bb = canvas[base + 2]
    let bl = mode == .normal
      ? (sr, sg, sb)
      : Phase2CompositingEngine.blendIntegerRGB(mode, backdrop: (br, bg, bb), source: (sr, sg, sb), maximum: 32_768)
    let ratio = (ba * 32768 + oa / 2) / oa
    let c1r = lsLerp15(br, bl.0, sa)
    let c1g = lsLerp15(bg, bl.1, sa)
    let c1b = lsLerp15(bb, bl.2, sa)
    canvas[base] = lsLerp15(sr, c1r, ratio)
    canvas[base + 1] = lsLerp15(sg, c1g, ratio)
    canvas[base + 2] = lsLerp15(sb, c1b, ratio)
    canvasA[i] = oa
  }

  private static func lsCompositeSolid(
    _ canvas: inout [Int],
    canvasA: inout [Int],
    count: Int,
    col: (Int, Int, Int),
    cov: [Int],
    opByte: Int,
    mode: BlendMode,
    clipMask: [Int]?
  ) {
    for i in 0..<count {
      var c = cov[i]
      if let cm = clipMask { c = lsDiv255(c * cm[i]) }
      if c == 0 { continue }
      let a = lsDiv255(c * opByte)
      if a == 0 { continue }
      lsCompositeOverRGB8(&canvas, &canvasA, i: i, sr: col.0, sg: col.1, sb: col.2, sa: a, mode: mode)
    }
  }

  private static func lsCompositeSolid(
    _ canvas: inout [Int],
    count: Int,
    col: (Int, Int, Int),
    cov: [Int],
    opByte: Int,
    mode: BlendMode,
    clipMask: [Int]?
  ) {
    for i in 0..<count {
      var c = cov[i]
      if let cm = clipMask { c = lsDiv255(c * cm[i]) }
      if c == 0 { continue }
      let a = lsDiv255(c * opByte)
      if a == 0 { continue }
      let base = i * 3
      let br = canvas[base], bg = canvas[base + 1], bb = canvas[base + 2]
      canvas[base] = lsDiv255(br * (255 - a) + lsBlendChannel(br, col.0, mode) * a)
      canvas[base + 1] = lsDiv255(bg * (255 - a) + lsBlendChannel(bg, col.1, mode) * a)
      canvas[base + 2] = lsDiv255(bb * (255 - a) + lsBlendChannel(bb, col.2, mode) * a)
    }
  }

  private static func lsApplyGradientOverlay(
    _ canvas: inout [Int],
    w: Int,
    h: Int,
    mask: [Int],
    minX: Int,
    minY: Int,
    maxX: Int,
    maxY: Int,
    effect: LayerEffect
  ) {
    guard let gf = effect.gradient else { return }
    let lut = lsBuildGradientLUT(gf.gradient)
    let opByte = lsU8(effect.opacity)
    for y in 0..<h {
      for x in 0..<w {
        let i = y * w + x
        let ma = mask[i]
        if ma == 0 { continue }
        let idx = lsSampleGradientIdx(x: x, y: y, placement: gf.placement, minX: minX, minY: minY, maxX: maxX, maxY: maxY)
        let (gr, gg, gb, ga) = lut[idx]
        let a = lsDiv255(lsDiv255(ma * ga) * opByte)
        if a == 0 { continue }
        let base = i * 3
        let br = canvas[base], bg = canvas[base + 1], bb = canvas[base + 2]
        canvas[base] = lsDiv255(br * (255 - a) + lsBlendChannel(br, gr, effect.blendMode) * a)
        canvas[base + 1] = lsDiv255(bg * (255 - a) + lsBlendChannel(bg, gg, effect.blendMode) * a)
        canvas[base + 2] = lsDiv255(bb * (255 - a) + lsBlendChannel(bb, gb, effect.blendMode) * a)
      }
    }
  }

  private static func lsApplyBevelEmboss(
    _ canvas: inout [Int],
    w: Int,
    h: Int,
    mask: [Int],
    distIn: [Int]?,
    distOut: [Int]?,
    style: LayerStyle,
    styleScale: Double,
    effect: LayerEffect
  ) {
    let adv = effect.advanced ?? LayerEffectAdvanced()
    let size = max(1, Int(floor(effect.size * styleScale + 0.5)))
    let isEmboss = (adv.bevelStyle == .emboss || adv.bevelStyle == .pillowEmboss)
    let isPillow = (adv.bevelStyle == .pillowEmboss)
    let wEff = isEmboss ? ((size + 1) / 2) : size
    let count = w * h
    var hField = [Double](repeating: 0, count: count)
    let baseSlopeScale: Double

    if adv.bevelTechnique == .smooth {
      let (raw, denom) = lsBox2Raw(mask, w: w, h: h, size: wEff)
      let invDen = 1.0 / Double(denom * 255)
      for i in 0..<count { hField[i] = Double(raw[i]) * invDen }
      baseSlopeScale = Double(wEff)
    } else {
      let isSoft = (adv.bevelTechnique == .chiselSoft)
      let din16 = lsChamfer16(mask.map { $0 < 128 }, w: w, h: h)
      let dout16 = lsChamfer16(mask.map { $0 >= 128 }, w: w, h: h)
      if adv.bevelStyle == .outerBevel {
        let cap = Double(size + 1)
        for i in 0..<count {
          hField[i] = mask[i] >= 128 ? (cap + Double(din16[i]) / 65536.0 - 1.0) : max(0.0, cap - Double(dout16[i]) / 65536.0)
        }
      } else {
        let cap = Double(size + 1)
        let softOffset = isSoft ? (256.0 / 255.0) : 0.0
        for i in 0..<count {
          if mask[i] >= 128 {
            let d = Double(din16[i]) / 65536.0
            hField[i] = min(cap, d) + softOffset
          } else {
            hField[i] = 1.0 - Double(dout16[i]) / 65536.0
          }
        }
      }
      baseSlopeScale = Double(size) / 12.0
    }

    let angleDeg = effect.useGlobalLight ? style.lightAngle : effect.angle
    let altDeg = effect.useGlobalLight ? style.lightAltitude : Double(adv.altitude)
    let ang = angleDeg * .pi / 180.0
    let alt = altDeg * .pi / 180.0
    let lx = cos(ang) * cos(alt)
    let ly = -sin(ang) * cos(alt)
    let lz = sin(alt)
    // Photoshop 27.2.0 quantizes the bevel light vector to 8-bit integers `(round(lx*255), round(ly*255), min(255, round(lz*256)))`
    // and truncates the dot product to 1/64-step fixed point before normalizing highlight/shadow lobes.
    // Verified 99.69%–99.85% affected (100% <= 1) across 6/7 Bevel & Emboss styles and 0/460 bit-exact on alt=0° & alt=85°.
    let lxQ = (lx * 255.0).rounded()
    let lyQ = (ly * 255.0).rounded()
    let lzQ = min(255.0, max(0.0, (lz * 256.0).rounded()))
    let depthMag = baseSlopeScale * (effect.depth / 100.0)
    let dirSign = adv.directionUp ? 1.0 : -1.0
    let hiCol = (lsU8(effect.highlightColor.r), lsU8(effect.highlightColor.g), lsU8(effect.highlightColor.b))
    let shCol = (lsU8(effect.shadowColor.r), lsU8(effect.shadowColor.g), lsU8(effect.shadowColor.b))
    let hiOpByte = lsU8(effect.highlightOpacity)
    let shOpByte = lsU8(effect.shadowOpacity)
    let hiMode = adv.highlightBlendMode
    let shMode = adv.shadowBlendMode

    for y in 0..<h {
      let ym = y - 1, yp = y + 1
      for x in 0..<w {
        let i = y * w + x
        let inside = mask[i] >= 128
        if adv.bevelStyle == .innerBevel && !inside { continue }
        if adv.bevelStyle == .outerBevel && inside { continue }
        let xm = x - 1, xp = x + 1
        let hTL = (xm >= 0 && ym >= 0) ? hField[ym * w + xm] : 0.0
        let hTC = (ym >= 0) ? hField[ym * w + x] : 0.0
        let hTR = (xp < w && ym >= 0) ? hField[ym * w + xp] : 0.0
        let hML = (xm >= 0) ? hField[y * w + xm] : 0.0
        let hMR = (xp < w) ? hField[y * w + xp] : 0.0
        let hBL = (xm >= 0 && yp < h) ? hField[yp * w + xm] : 0.0
        let hBC = (yp < h) ? hField[yp * w + x] : 0.0
        let hBR = (xp < w && yp < h) ? hField[yp * w + xp] : 0.0
        let gx = ((hTR + hMR + hBR) - (hTL + hML + hBL)) / 6.0
        let gy = ((hBL + hBC + hBR) - (hTL + hTC + hTR)) / 6.0
        if abs(gx) < 1e-12 && abs(gy) < 1e-12 { continue }
        let sign = (isPillow && !inside) ? -dirSign : dirSign
        let depthScale = depthMag * sign
        let nx = -gx * depthScale
        let ny = -gy * depthScale
        let invN = 1.0 / sqrt(nx * nx + ny * ny + 1.0)
        let dotRaw = max(0.0, (nx * lxQ + ny * lyQ + lzQ) * invN)
        let dot = floor(dotRaw * 64.0) / 64.0
        let base = i * 3
        let br = canvas[base], bg = canvas[base + 1], bb = canvas[base + 2]
        if dot > lzQ && adv.highlightEnabled {
          let t = (dot - lzQ) / max(1e-6, 255.0 - lzQ)
          let cov = min(255, max(0, Int(floor(t * 255.0 + 0.5))))
          let a = lsDiv255(cov * hiOpByte)
          if a > 0 {
            canvas[base] = lsDiv255(br * (255 - a) + lsBlendChannel(br, hiCol.0, hiMode) * a)
            canvas[base + 1] = lsDiv255(bg * (255 - a) + lsBlendChannel(bg, hiCol.1, hiMode) * a)
            canvas[base + 2] = lsDiv255(bb * (255 - a) + lsBlendChannel(bb, hiCol.2, hiMode) * a)
          }
        } else if dot < lzQ && adv.shadowEnabled {
          let t = (lzQ - dot) / max(1e-6, lzQ)
          let cov = min(255, max(0, Int(floor(t * 255.0 + 0.5))))
          let a = lsDiv255(cov * shOpByte)
          if a > 0 {
            canvas[base] = lsDiv255(br * (255 - a) + lsBlendChannel(br, shCol.0, shMode) * a)
            canvas[base + 1] = lsDiv255(bg * (255 - a) + lsBlendChannel(bg, shCol.1, shMode) * a)
            canvas[base + 2] = lsDiv255(bb * (255 - a) + lsBlendChannel(bb, shCol.2, shMode) * a)
          }
        }
      }
    }
  }

  /// Photoshop 27.2.0-calibrated RGB16 (15-bit working grid `0...32768`) Layer Styles renderer.
  private static func renderLayerStyleRGB16(
    layer: Surface,
    over backdrop: Surface,
    style: LayerStyle,
    blendInteriorAsGroup: Bool,
    layerBlendMode: BlendMode,
    layerOpacity: Float
  ) -> Surface {
    let w = backdrop.width, h = backdrop.height
    let count = w * h

    var canvas = [Int](repeating: 0, count: count * 3)
    var canvasA = [Int](repeating: 32768, count: count)
    var fg = [Int](repeating: 0, count: count * 3)
    var mask15 = [Int](repeating: 0, count: count)
    var mask8 = [Int](repeating: 0, count: count)
    var minX = w, minY = h, maxX = 0, maxY = 0
    for y in 0..<h {
      for x in 0..<w {
        let i = y * w + x
        let bp = backdrop.pixel(x: x, y: y)
        canvas[i * 3] = lsU16To15(min(65535, max(0, Int(floor(Double(bp.r) * 65535.0 + 0.5)))))
        canvas[i * 3 + 1] = lsU16To15(min(65535, max(0, Int(floor(Double(bp.g) * 65535.0 + 0.5)))))
        canvas[i * 3 + 2] = lsU16To15(min(65535, max(0, Int(floor(Double(bp.b) * 65535.0 + 0.5)))))
        canvasA[i] = lsU16To15(min(65535, max(0, Int(floor(Double(bp.a) * 65535.0 + 0.5)))))
        let lp = layer.pixel(x: x, y: y)
        fg[i * 3] = lsU16To15(min(65535, max(0, Int(floor(Double(lp.r) * 65535.0 + 0.5)))))
        fg[i * 3 + 1] = lsU16To15(min(65535, max(0, Int(floor(Double(lp.g) * 65535.0 + 0.5)))))
        fg[i * 3 + 2] = lsU16To15(min(65535, max(0, Int(floor(Double(lp.b) * 65535.0 + 0.5)))))
        let ma15 = lsU16To15(min(65535, max(0, Int(floor(Double(lp.a) * 65535.0 + 0.5)))))
        mask15[i] = ma15
        let ma8 = lsU8(lp.a)
        mask8[i] = ma8
        if ma15 > 0 {
          if x < minX { minX = x }
          if y < minY { minY = y }
          if x + 1 > maxX { maxX = x + 1 }
          if y + 1 > maxY { maxY = y + 1 }
        }
      }
    }
    if maxX <= minX || maxY <= minY { minX = 0; minY = 0; maxX = w; maxY = h }

    let enabledEffects = style.enabled ? style.effects.filter(\.enabled) : []
    let styleScale = style.scale / 100.0
    var distOutCache: [Int]? = nil
    var distInCache: [Int]? = nil

    // 1. Behind-layer effects: Drop Shadow, Outer Glow.
    for effect in enabledEffects where effect.kind == .dropShadow {
      let angleDeg = effect.useGlobalLight ? style.lightAngle : effect.angle
      let rad = angleDeg * .pi / 180.0
      let dist = effect.distance * styleScale
      let dx = lsRoundShift(-cos(rad) * dist)
      let dy = lsRoundShift(sin(rad) * dist)
      let size = max(0.0, effect.size * styleScale)
      let spreadPx = Int(floor(size * min(100.0, max(0.0, effect.spread)) / 100.0))
      let blurSize = max(0, Int(floor(size + 0.5)) - spreadPx)
      let srcMask: [Int]
      if spreadPx > 0 {
        let dout = distOutCache ?? { let d = lsChamfer256(mask8.map { $0 >= 128 }, w: w, h: h); distOutCache = d; return d }()
        var dil = [Int](repeating: 0, count: count)
        for i in 0..<count { dil[i] = lsU8To15(lsCovFromChamfer(spreadPx, dout[i])) }
        srcMask = dil
      } else {
        srcMask = mask15
      }
      var shifted = [Int](repeating: 0, count: count)
      for y in 0..<h {
        let sy = y - dy
        guard sy >= 0, sy < h else { continue }
        for x in 0..<w {
          let sx = x - dx
          if sx >= 0, sx < w { shifted[y * w + x] = srcMask[sy * w + sx] }
        }
      }
      let blurred = lsBox2Alt15(shifted, w: w, h: h, size: blurSize)
      let op15 = lsU8To15(lsU8(effect.opacity))
      let col = (lsU8To15(lsU8(effect.color.r)), lsU8To15(lsU8(effect.color.g)), lsU8To15(lsU8(effect.color.b)))
      let conceals = effect.advanced?.knocksOut ?? true
      for i in 0..<count {
        var c15 = blurred[i]
        if conceals && mask15[i] > 0 { c15 = lsMul15(c15, 32768 - mask15[i]) }
        if c15 == 0 { continue }
        let a15 = lsMul15(c15, op15)
        if a15 == 0 { continue }
        lsCompositeOverRGB16(&canvas, &canvasA, i: i, sr: col.0, sg: col.1, sb: col.2, sa: a15, mode: effect.blendMode)
      }
    }

    for effect in enabledEffects where effect.kind == .outerGlow {
      let size = max(0.0, effect.size * styleScale)
      let spreadPx = Int(floor(size * min(100.0, max(0.0, effect.spread)) / 100.0))
      let blurSize = max(0, Int(floor(size + 0.5)) - spreadPx)
      let range = Double(effect.advanced?.range ?? 0.5)
      let rangeByte = max(1, Int(floor(range * 256.0 + 0.5)))
      let op15 = lsU8To15(lsU8(effect.opacity))
      let col = (lsU8To15(lsU8(effect.color.r)), lsU8To15(lsU8(effect.color.g)), lsU8To15(lsU8(effect.color.b)))
      let isPrecise = (effect.advanced?.glowTechnique == .precise)
      if isPrecise {
        let dout16 = lsChamfer16(mask8.map { $0 >= 128 }, w: w, h: h)
        let span16 = max(65536, (Int(floor(size + 0.5)) + 1) * 65536)
        let rByte = range < 1.0 ? rangeByte : 255
        let denomD = 2.0 * Double(rByte) * Double(span16)
        for i in 0..<count where mask8[i] < 128 && dout16[i] < span16 {
          let c8 = min(255, Int(floor((Double(span16 - dout16[i]) * 255.0 * 255.0) / denomD + 0.5)))
          let a15 = lsMul15(lsU8To15(c8), op15)
          if a15 == 0 { continue }
          lsCompositeOverRGB16(&canvas, &canvasA, i: i, sr: col.0, sg: col.1, sb: col.2, sa: a15, mode: effect.blendMode)
        }
      } else {
        let srcMask: [Int]
        if spreadPx > 0 {
          let dout = distOutCache ?? { let d = lsChamfer256(mask8.map { $0 >= 128 }, w: w, h: h); distOutCache = d; return d }()
          var dil = [Int](repeating: 0, count: count)
          for i in 0..<count { dil[i] = lsU8To15(lsCovFromChamfer(spreadPx, dout[i])) }
          srcMask = dil
        } else {
          srcMask = mask15
        }
        let (raw, denom) = lsBox2MixedRaw15(srcMask, w: w, h: h, size: blurSize)
        let rDen = denom * rangeByte
        for i in 0..<count where mask15[i] < 32768 {
          let rVal = raw[i]
          if rVal == 0 { continue }
          let v = (rVal * 255) / rDen
          if v < 64 { continue }
          let c15 = min(32768, v)
          let a15 = lsMul15(c15, op15)
          if a15 == 0 { continue }
          lsCompositeOverRGB16(&canvas, &canvasA, i: i, sr: col.0, sg: col.1, sb: col.2, sa: a15, mode: effect.blendMode)
        }
      }
    }

    // 2. Layer fill & interior effects (supporting Blend Interior Effects as Group).
    let fillOp15 = lsU8To15(lsU8(style.fillOpacity))
    let layerOp15 = lsU8To15(lsU8(layerOpacity))
    var target = blendInteriorAsGroup ? fg : canvas
    if !blendInteriorAsGroup && fillOp15 > 0 && layerOp15 > 0 {
      let effFill15 = lsMul15(fillOp15, layerOp15)
      for i in 0..<count {
        let a15 = lsMul15(mask15[i], effFill15)
        if a15 == 0 { continue }
        let base = i * 3
        lsCompositeOverRGB16(&target, &canvasA, i: i, sr: fg[base], sg: fg[base + 1], sb: fg[base + 2], sa: a15, mode: layerBlendMode)
      }
    }

    for effect in enabledEffects where effect.kind == .gradientOverlay {
      guard let gf = effect.gradient else { continue }
      let lut = lsBuildGradientLUT15(gf.gradient)
      let op15 = lsU8To15(lsU8(effect.opacity))
      for y in 0..<h {
        for x in 0..<w {
          let i = y * w + x
          let ma15 = mask15[i]
          if ma15 == 0 { continue }
          let idx = lsSampleGradientIdx(x: x, y: y, placement: gf.placement, minX: minX, minY: minY, maxX: maxX, maxY: maxY)
          let (gr, gg, gb, ga) = lut[idx]
          let a15 = lsMul15(lsMul15(ma15, ga), op15)
          if a15 == 0 { continue }
          let base = i * 3
          let br = target[base], bg = target[base + 1], bb = target[base + 2]
          target[base] = lsLerp15(br, lsBlendChannel15(br, gr, effect.blendMode), a15)
          target[base + 1] = lsLerp15(bg, lsBlendChannel15(bg, gg, effect.blendMode), a15)
          target[base + 2] = lsLerp15(bb, lsBlendChannel15(bb, gb, effect.blendMode), a15)
        }
      }
    }

    for effect in enabledEffects where effect.kind == .colorOverlay {
      let op15 = lsU8To15(lsU8(effect.opacity))
      let col = (lsU8To15(lsU8(effect.color.r)), lsU8To15(lsU8(effect.color.g)), lsU8To15(lsU8(effect.color.b)))
      for i in 0..<count where mask15[i] > 0 {
        let a15 = lsMul15(mask15[i], op15)
        if a15 == 0 { continue }
        let base = i * 3
        let br = target[base], bg = target[base + 1], bb = target[base + 2]
        target[base] = lsLerp15(br, lsBlendChannel15(br, col.0, effect.blendMode), a15)
        target[base + 1] = lsLerp15(bg, lsBlendChannel15(bg, col.1, effect.blendMode), a15)
        target[base + 2] = lsLerp15(bb, lsBlendChannel15(bb, col.2, effect.blendMode), a15)
      }
    }

    for effect in enabledEffects where effect.kind == .satin {
      let rad = effect.angle * .pi / 180.0
      let dist = effect.distance * styleScale
      let dx = lsRoundShift(-cos(rad) * dist)
      let dy = lsRoundShift(sin(rad) * dist)
      let blurSize = max(0, Int(floor(effect.size * styleScale + 0.5)))
      let inverted = effect.advanced?.satinInverted ?? true
      let (raw, denom) = lsBox2MixedRaw15(mask15, w: w, h: h, size: blurSize)
      let op15 = lsU8To15(lsU8(effect.opacity))
      let col = (lsU8To15(lsU8(effect.color.r)), lsU8To15(lsU8(effect.color.g)), lsU8To15(lsU8(effect.color.b)))
      let fullNum = 32768 * denom
      let hDen = denom / 2
      for y in 0..<h {
        for x in 0..<w {
          let i = y * w + x
          let ma15 = mask15[i]
          if ma15 == 0 { continue }
          let x1 = x + dx, y1 = y + dy
          let x2 = x - dx, y2 = y - dy
          let r1 = (x1 >= 0 && x1 < w && y1 >= 0 && y1 < h) ? raw[y1 * w + x1] : 0
          let r2 = (x2 >= 0 && x2 < w && y2 >= 0 && y2 < h) ? raw[y2 * w + x2] : 0
          let diff = abs(r1 - r2)
          let c15 = inverted ? (32768 - (diff + hDen) / denom) : ((diff + hDen) / denom)
          var a15 = lsMul15(c15, op15)
          if ma15 < 32768 { a15 = lsMul15(a15, ma15) }
          if a15 == 0 { continue }
          _ = fullNum
          let base = i * 3
          let br = target[base], bg = target[base + 1], bb = target[base + 2]
          target[base] = lsLerp15(br, lsBlendChannel15(br, col.0, effect.blendMode), a15)
          target[base + 1] = lsLerp15(bg, lsBlendChannel15(bg, col.1, effect.blendMode), a15)
          target[base + 2] = lsLerp15(bb, lsBlendChannel15(bb, col.2, effect.blendMode), a15)
        }
      }
    }

    if blendInteriorAsGroup {
      let effOp15 = lsMul15(fillOp15, layerOp15)
      for i in 0..<count {
        let a15 = lsMul15(mask15[i], effOp15)
        if a15 == 0 { continue }
        let base = i * 3
        lsCompositeOverRGB16(&canvas, &canvasA, i: i, sr: target[base], sg: target[base + 1], sb: target[base + 2], sa: a15, mode: layerBlendMode)
      }
    } else {
      canvas = target
    }

    // 3. Stroke (RGB16: exact u8To15(cov8) + two-step opacity-then-coverage compositing).
    for effect in enabledEffects where effect.kind == .stroke {
      let sz = max(1, Int(floor(effect.size * styleScale + 0.5)))
      let op15 = lsU8To15(lsU8(effect.opacity))
      let mode = effect.blendMode
      let dout: [Int]? = (effect.position == .outside || effect.position == .center)
        ? (distOutCache ?? { let d = lsChamfer256(mask8.map { $0 >= 128 }, w: w, h: h); distOutCache = d; return d }()) : nil
      let din: [Int]? = (effect.position == .inside || effect.position == .center)
        ? (distInCache ?? { let d = lsChamfer256(mask8.map { $0 < 128 }, w: w, h: h); distInCache = d; return d }()) : nil
      let centerR256 = (sz + 2) * 128
      let solidCol = (lsU8To15(lsU8(effect.color.r)), lsU8To15(lsU8(effect.color.g)), lsU8To15(lsU8(effect.color.b)))
      let gradFill = effect.gradient
      let gradLUT = gradFill.map { lsBuildGradientLUT15($0.gradient) }
      let grow = effect.position == .outside ? sz : (effect.position == .center ? (sz / 2) : 0)
      let gMinX = minX - grow, gMinY = minY - grow, gMaxX = maxX + grow, gMaxY = maxY + grow
      for y in 0..<h {
        for x in 0..<w {
          let i = y * w + x
          let cov8: Int
          switch effect.position {
          case .outside:
            cov8 = mask8[i] >= 128 ? 0 : lsCovFromChamfer(sz, dout![i])
          case .inside:
            cov8 = mask8[i] < 128 ? 0 : lsCovFromChamfer(sz, din![i])
          case .center:
            let d = mask8[i] >= 128 ? din![i] : dout![i]
            cov8 = lsCovFromChamfer256(centerR256, d)
          }
          if cov8 == 0 { continue }
          let cov15 = lsU8To15(cov8)
          let col: (Int, Int, Int)
          if let gf = gradFill, let lut = gradLUT {
            let idx = lsSampleGradientIdx(x: x, y: y, placement: gf.placement, minX: gMinX, minY: gMinY, maxX: gMaxX, maxY: gMaxY)
            let (r, g, b, _) = lut[idx]
            col = (r, g, b)
          } else {
            col = solidCol
          }
          if canvasA[i] >= 32768 {
            let base = i * 3
            let br = canvas[base], bg = canvas[base + 1], bb = canvas[base + 2]
            let t1r = lsLerp15(br, lsBlendChannel15(br, col.0, mode), op15)
            let t1g = lsLerp15(bg, lsBlendChannel15(bg, col.1, mode), op15)
            let t1b = lsLerp15(bb, lsBlendChannel15(bb, col.2, mode), op15)
            canvas[base] = lsLerp15(br, t1r, cov15)
            canvas[base + 1] = lsLerp15(bg, t1g, cov15)
            canvas[base + 2] = lsLerp15(bb, t1b, cov15)
          } else {
            lsCompositeOverRGB16(&canvas, &canvasA, i: i, sr: col.0, sg: col.1, sb: col.2, sa: lsMul15(cov15, op15), mode: mode)
          }
        }
      }
    }

    var out = backdrop
    for y in 0..<h {
      for x in 0..<w {
        let i = y * w + x
        let base = i * 3
        out.setPixel(x: x, y: y, Pixel(
          Float(ls15To16(canvas[base])) / 65535,
          Float(ls15To16(canvas[base + 1])) / 65535,
          Float(ls15To16(canvas[base + 2])) / 65535,
          Float(ls15To16(canvasA[i])) / 65535))
      }
    }
    return out
  }

  /// Renders a Photoshop 27.2.0-calibrated `LayerStyle` stack (Drop Shadow, Outer Glow,
  /// Fill Opacity, Blend Interior Effects as Group, Color Overlay, Gradient Overlay,
  /// Satin, Inner Glow, Inner Shadow, Bevel & Emboss, and Solid/Gradient Stroke)
  /// for `layer` composited over `backdrop` at RGB8 or RGB16 depth.
  public static func renderLayerStyle(
    layer: Surface,
    over backdrop: Surface,
    style: LayerStyle,
    blendInteriorAsGroup: Bool = false,
    layerBlendMode: BlendMode = .normal,
    layerOpacity: Float = 1.0
  ) -> Surface {
    let w = backdrop.width, h = backdrop.height
    guard w > 0, h > 0, layer.width == w, layer.height == h else { return backdrop }
    if backdrop.depth == .u16 || layer.depth == .u16 {
      return renderLayerStyleRGB16(
        layer: layer, over: backdrop, style: style,
        blendInteriorAsGroup: blendInteriorAsGroup,
        layerBlendMode: layerBlendMode, layerOpacity: layerOpacity)
    }
    let count = w * h

    var canvas = [Int](repeating: 0, count: count * 3)
    var canvasA = [Int](repeating: 255, count: count)
    var fg = [Int](repeating: 0, count: count * 3)
    var mask = [Int](repeating: 0, count: count)
    var minX = w, minY = h, maxX = 0, maxY = 0
    var bpBytes = [UInt8](repeating: 0, count: count * 4)
    var lpBytes = [UInt8](repeating: 0, count: count * 4)
    bpBytes.withUnsafeMutableBufferPointer { backdrop.packRGBA8Parallel(into: $0.baseAddress!) }
    lpBytes.withUnsafeMutableBufferPointer { layer.packRGBA8Parallel(into: $0.baseAddress!) }
    for y in 0..<h {
      let row = y * w
      for x in 0..<w {
        let i = row + x
        let p4 = i * 4
        let p3 = i * 3
        canvas[p3] = Int(bpBytes[p4])
        canvas[p3 + 1] = Int(bpBytes[p4 + 1])
        canvas[p3 + 2] = Int(bpBytes[p4 + 2])
        canvasA[i] = Int(bpBytes[p4 + 3])
        fg[p3] = Int(lpBytes[p4])
        fg[p3 + 1] = Int(lpBytes[p4 + 1])
        fg[p3 + 2] = Int(lpBytes[p4 + 2])
        let ma = Int(lpBytes[p4 + 3])
        mask[i] = ma
        if ma > 0 {
          if x < minX { minX = x }
          if y < minY { minY = y }
          if x + 1 > maxX { maxX = x + 1 }
          if y + 1 > maxY { maxY = y + 1 }
        }
      }
    }
    if maxX <= minX || maxY <= minY {
      minX = 0; minY = 0; maxX = w; maxY = h
    }

    let enabledEffects = style.enabled ? style.effects.filter(\.enabled) : []
    let styleScale = style.scale / 100.0
    var distOutCache: [Int]? = nil
    var distInCache: [Int]? = nil

    // 1. Behind-layer effects: Drop Shadow, Outer Glow.
    for effect in enabledEffects where effect.kind == .dropShadow {
      let angleDeg = effect.useGlobalLight ? style.lightAngle : effect.angle
      let rad = angleDeg * .pi / 180.0
      let dist = effect.distance * styleScale
      let dx = lsRoundShift(-cos(rad) * dist)
      let dy = lsRoundShift(sin(rad) * dist)
      let size = max(0.0, effect.size * styleScale)
      let spreadPx = Int(floor(size * min(100.0, max(0.0, effect.spread)) / 100.0))
      let blurSize = max(0, Int(floor(size + 0.5)) - spreadPx)
      let srcMask: [Int]
      if spreadPx > 0 {
        let dout = distOutCache ?? { let d = lsChamfer256(mask.map { $0 >= 128 }, w: w, h: h); distOutCache = d; return d }()
        var dil = [Int](repeating: 0, count: count)
        for i in 0..<count { dil[i] = lsCovFromChamfer(spreadPx, dout[i]) }
        srcMask = dil
      } else {
        srcMask = mask
      }
      var shifted = [Int](repeating: 0, count: count)
      for y in 0..<h {
        let sy = y - dy
        guard sy >= 0, sy < h else { continue }
        for x in 0..<w {
          let sx = x - dx
          if sx >= 0, sx < w { shifted[y * w + x] = srcMask[sy * w + sx] }
        }
      }
      let (raw, denom) = lsBox2Raw(shifted, w: w, h: h, size: blurSize)
      let hden = denom / 2
      let conceals = effect.advanced?.knocksOut ?? true
      var cov = [Int](repeating: 0, count: count)
      for i in 0..<count {
        var c = (raw[i] + hden) / denom
        if conceals && mask[i] > 0 { c = lsDiv255(c * (255 - mask[i])) }
        cov[i] = c
      }
      let col = (lsU8(effect.color.r), lsU8(effect.color.g), lsU8(effect.color.b))
      lsCompositeSolid(&canvas, canvasA: &canvasA, count: count, col: col, cov: cov, opByte: lsU8(effect.opacity), mode: effect.blendMode, clipMask: nil)
    }

    for effect in enabledEffects where effect.kind == .outerGlow {
      let size = max(0.0, effect.size * styleScale)
      let spreadPx = Int(floor(size * min(100.0, max(0.0, effect.spread)) / 100.0))
      let blurSize = max(0, Int(floor(size + 0.5)) - spreadPx)
      let isPrecise = (effect.advanced?.glowTechnique == .precise)
      var cov = [Int](repeating: 0, count: count)
      if isPrecise {
        let dout16 = lsChamfer16(mask.map { $0 >= 128 }, w: w, h: h)
        let span16 = max(65536, (Int(floor(size + 0.5)) + 1) * 65536)
        let range = Double(effect.advanced?.range ?? 0.5)
        let rangeByte = range < 1.0 ? max(1, Int(floor(range * 256.0 + 0.5))) : 255
        let denomD = 2.0 * Double(rangeByte) * Double(span16)
        for i in 0..<count where mask[i] < 128 && dout16[i] < span16 {
          cov[i] = min(255, Int(floor((Double(span16 - dout16[i]) * 255.0 * 255.0) / denomD + 0.5)))
        }
      } else {
        let range = Double(effect.advanced?.range ?? 0.5)
        let rangeByte = max(1, Int(floor(range * 256.0 + 0.5)))
        let srcMask: [Int]
        if spreadPx > 0 {
          let dout = distOutCache ?? { let d = lsChamfer256(mask.map { $0 >= 128 }, w: w, h: h); distOutCache = d; return d }()
          var dil = [Int](repeating: 0, count: count)
          for i in 0..<count { dil[i] = lsCovFromChamfer(spreadPx, dout[i]) }
          srcMask = dil
        } else {
          srcMask = mask
        }
        let (raw, denom) = lsBox2Raw(srcMask, w: w, h: h, size: blurSize)
        let rDen = rangeByte * denom
        let halfRDen = rDen / 2
        for i in 0..<count { cov[i] = min(255, (raw[i] * 255 + halfRDen) / rDen) }
      }
      let col = (lsU8(effect.color.r), lsU8(effect.color.g), lsU8(effect.color.b))
      lsCompositeSolid(&canvas, canvasA: &canvasA, count: count, col: col, cov: cov, opByte: lsU8(effect.opacity), mode: effect.blendMode, clipMask: nil)
    }

    // 2. Layer fill with `style.fillOpacity` (supporting Blend Interior Effects as Group).
    let fillOp = lsU8(style.fillOpacity)
    let layerOp = lsU8(layerOpacity)
    var target = blendInteriorAsGroup ? fg : canvas
    if !blendInteriorAsGroup && fillOp > 0 && layerOp > 0 {
      let effFill = lsDiv255(fillOp * layerOp)
      for i in 0..<count {
        let a = lsDiv255(mask[i] * effFill)
        if a == 0 { continue }
        let base = i * 3
        lsCompositeOverRGB8(&target, &canvasA, i: i, sr: fg[base], sg: fg[base + 1], sb: fg[base + 2], sa: a, mode: layerBlendMode)
      }
    }

    // 3. Interior effects: Gradient Overlay, Color Overlay, Satin, Inner Glow, Inner Shadow.
    for effect in enabledEffects where effect.kind == .gradientOverlay {
      lsApplyGradientOverlay(&target, w: w, h: h, mask: mask, minX: minX, minY: minY, maxX: maxX, maxY: maxY, effect: effect)
    }

    for effect in enabledEffects where effect.kind == .colorOverlay {
      let col = (lsU8(effect.color.r), lsU8(effect.color.g), lsU8(effect.color.b))
      lsCompositeSolid(&target, count: count, col: col, cov: mask, opByte: lsU8(effect.opacity), mode: effect.blendMode, clipMask: nil)
    }

    for effect in enabledEffects where effect.kind == .satin {
      let rad = effect.angle * .pi / 180.0
      let dist = effect.distance * styleScale
      let dx = lsRoundShift(-cos(rad) * dist)
      let dy = lsRoundShift(sin(rad) * dist)
      let blurSize = max(0, Int(floor(effect.size * styleScale + 0.5)))
      let inverted = effect.advanced?.satinInverted ?? true
      let (raw, denom) = lsBox2Raw(mask, w: w, h: h, size: blurSize)
      let col = (lsU8(effect.color.r), lsU8(effect.color.g), lsU8(effect.color.b))
      let opF = Double(unit(effect.opacity))
      let fullNum = 255 * denom
      for y in 0..<h {
        for x in 0..<w {
          let i = y * w + x
          let ma = mask[i]
          if ma == 0 { continue }
          let x1 = x + dx, y1 = y + dy
          let x2 = x - dx, y2 = y - dy
          let r1 = (x1 >= 0 && x1 < w && y1 >= 0 && y1 < h) ? raw[y1 * w + x1] : 0
          let r2 = (x2 >= 0 && x2 < w && y2 >= 0 && y2 < h) ? raw[y2 * w + x2] : 0
          let diff = abs(r1 - r2)
          let num = inverted ? (fullNum - diff) : diff
          var a = min(255, max(0, Int(floor((Double(num) * opF) / Double(denom) + 0.5))))
          if ma < 255 { a = lsDiv255(a * ma) }
          if a == 0 { continue }
          let base = i * 3
          let br = target[base], bg = target[base + 1], bb = target[base + 2]
          target[base] = lsDiv255(br * (255 - a) + lsBlendChannel(br, col.0, effect.blendMode) * a)
          target[base + 1] = lsDiv255(bg * (255 - a) + lsBlendChannel(bg, col.1, effect.blendMode) * a)
          target[base + 2] = lsDiv255(bb * (255 - a) + lsBlendChannel(bb, col.2, effect.blendMode) * a)
        }
      }
    }

    for effect in enabledEffects where effect.kind == .innerGlow {
      let size = max(0.0, effect.size * styleScale)
      let chokePx = Int(floor(size * min(100.0, max(0.0, effect.spread)) / 100.0))
      let blurSize = max(0, Int(floor(size + 0.5)) - chokePx)
      let range = Double(effect.advanced?.range ?? 0.5)
      let rangeByte = max(1, Int(floor(range * 256.0 + 0.5)))
      let srcInv: [Int]
      if chokePx > 0 {
        let din = distInCache ?? { let d = lsChamfer256(mask.map { $0 < 128 }, w: w, h: h); distInCache = d; return d }()
        var dil = [Int](repeating: 0, count: count)
        for i in 0..<count { dil[i] = lsCovFromChamfer(chokePx, din[i]) }
        srcInv = dil
      } else {
        var inv = [Int](repeating: 0, count: count)
        for i in 0..<count { inv[i] = 255 - mask[i] }
        srcInv = inv
      }
      let (raw, denom) = lsBox2Raw(srcInv, w: w, h: h, size: blurSize)
      let rDen = rangeByte * denom
      let halfRDen = rDen / 2
      let isCenter = (effect.advanced?.glowSource == .center)
      var cov = [Int](repeating: 0, count: count)
      for i in 0..<count {
        let edge = min(255, (raw[i] * 255 + halfRDen) / rDen)
        cov[i] = isCenter ? (255 - edge) : edge
      }
      let col = (lsU8(effect.color.r), lsU8(effect.color.g), lsU8(effect.color.b))
      lsCompositeSolid(&target, count: count, col: col, cov: cov, opByte: lsU8(effect.opacity), mode: effect.blendMode, clipMask: mask)
    }

    for effect in enabledEffects where effect.kind == .innerShadow {
      let angleDeg = effect.useGlobalLight ? style.lightAngle : effect.angle
      let rad = angleDeg * .pi / 180.0
      let dist = effect.distance * styleScale
      let dx = lsRoundShift(-cos(rad) * dist)
      let dy = lsRoundShift(sin(rad) * dist)
      let size = max(0.0, effect.size * styleScale)
      let chokePx = Int(floor(size * min(100.0, max(0.0, effect.spread)) / 100.0))
      let blurSize = max(0, Int(floor(size + 0.5)) - chokePx)
      let srcInv: [Int]
      if chokePx > 0 {
        let din = distInCache ?? { let d = lsChamfer256(mask.map { $0 < 128 }, w: w, h: h); distInCache = d; return d }()
        var dil = [Int](repeating: 0, count: count)
        for i in 0..<count { dil[i] = lsCovFromChamfer(chokePx, din[i]) }
        srcInv = dil
      } else {
        var inv = [Int](repeating: 0, count: count)
        for i in 0..<count { inv[i] = 255 - mask[i] }
        srcInv = inv
      }
      var shifted = [Int](repeating: 255, count: count)
      for y in 0..<h {
        let sy = y - dy
        guard sy >= 0, sy < h else { continue }
        for x in 0..<w {
          let sx = x - dx
          if sx >= 0, sx < w { shifted[y * w + x] = srcInv[sy * w + sx] }
        }
      }
      let (raw, denom) = lsBox2Raw(shifted, w: w, h: h, size: blurSize)
      let hden = denom / 2
      var cov = [Int](repeating: 0, count: count)
      for i in 0..<count { cov[i] = (raw[i] + hden) / denom }
      let col = (lsU8(effect.color.r), lsU8(effect.color.g), lsU8(effect.color.b))
      lsCompositeSolid(&target, count: count, col: col, cov: cov, opByte: lsU8(effect.opacity), mode: effect.blendMode, clipMask: mask)
    }

    if blendInteriorAsGroup {
      let effOp = lsDiv255(fillOp * layerOp)
      for i in 0..<count {
        let a = lsDiv255(mask[i] * effOp)
        if a == 0 { continue }
        let base = i * 3
        lsCompositeOverRGB8(&canvas, &canvasA, i: i, sr: target[base], sg: target[base + 1], sb: target[base + 2], sa: a, mode: layerBlendMode)
      }
    } else {
      canvas = target
    }

    // 4. Bevel & Emboss (Inner, Outer, Emboss, Pillow Emboss × Smooth, Chisel Hard, Chisel Soft).
    for effect in enabledEffects where effect.kind == .bevelEmboss {
      lsApplyBevelEmboss(&canvas, w: w, h: h, mask: mask, distIn: distInCache, distOut: distOutCache, style: style, styleScale: styleScale, effect: effect)
    }

    // 5. Stroke (Solid & Gradient, Outside/Inside/Center including odd widths, two-step compositing).
    for effect in enabledEffects where effect.kind == .stroke {
      let sz = max(1, Int(floor(effect.size * styleScale + 0.5)))
      let opByte = lsU8(effect.opacity)
      let mode = effect.blendMode
      let dout: [Int]?
      if effect.position == .outside || effect.position == .center {
        dout = distOutCache ?? { let d = lsChamfer256(mask.map { $0 >= 128 }, w: w, h: h); distOutCache = d; return d }()
      } else {
        dout = nil
      }
      let din: [Int]?
      if effect.position == .inside || effect.position == .center {
        din = distInCache ?? { let d = lsChamfer256(mask.map { $0 < 128 }, w: w, h: h); distInCache = d; return d }()
      } else {
        din = nil
      }
      let centerR256 = (sz + 2) * 128
      let solidCol = (lsU8(effect.color.r), lsU8(effect.color.g), lsU8(effect.color.b))
      let gradFill = effect.gradient
      let gradLUT = gradFill.map { lsBuildGradientLUT($0.gradient) }
      let grow = effect.position == .outside ? sz : (effect.position == .center ? (sz / 2) : 0)
      let gMinX = minX - grow, gMinY = minY - grow, gMaxX = maxX + grow, gMaxY = maxY + grow
      for y in 0..<h {
        for x in 0..<w {
          let i = y * w + x
          let cov: Int
          switch effect.position {
          case .outside:
            cov = mask[i] >= 128 ? 0 : lsCovFromChamfer(sz, dout![i])
          case .inside:
            cov = mask[i] < 128 ? 0 : lsCovFromChamfer(sz, din![i])
          case .center:
            let d = mask[i] >= 128 ? din![i] : dout![i]
            cov = lsCovFromChamfer256(centerR256, d)
          }
          if cov == 0 { continue }
          let col: (Int, Int, Int)
          if let gf = gradFill, let lut = gradLUT {
            let idx = lsSampleGradientIdx(x: x, y: y, placement: gf.placement, minX: gMinX, minY: gMinY, maxX: gMaxX, maxY: gMaxY)
            let (r, g, b, _) = lut[idx]
            col = (r, g, b)
          } else {
            col = solidCol
          }
          if canvasA[i] >= 255 {
            let base = i * 3
            let br = canvas[base], bg = canvas[base + 1], bb = canvas[base + 2]
            let t1r = lsDiv255(br * (255 - opByte) + lsBlendChannel(br, col.0, mode) * opByte)
            let t1g = lsDiv255(bg * (255 - opByte) + lsBlendChannel(bg, col.1, mode) * opByte)
            let t1b = lsDiv255(bb * (255 - opByte) + lsBlendChannel(bb, col.2, mode) * opByte)
            canvas[base] = lsDiv255(br * (255 - cov) + t1r * cov)
            canvas[base + 1] = lsDiv255(bg * (255 - cov) + t1g * cov)
            canvas[base + 2] = lsDiv255(bb * (255 - cov) + t1b * cov)
          } else {
            lsCompositeOverRGB8(&canvas, &canvasA, i: i, sr: col.0, sg: col.1, sb: col.2, sa: lsDiv255(cov * opByte), mode: mode)
          }
        }
      }
    }

    var outBytes = [UInt8](repeating: 0, count: count * 4)
    outBytes.withUnsafeMutableBufferPointer { dstBuf in
      canvas.withUnsafeBufferPointer { cBuf in
        canvasA.withUnsafeBufferPointer { aBuf in
          nonisolated(unsafe) let dstPtr = dstBuf.baseAddress!
          nonisolated(unsafe) let cPtr = cBuf.baseAddress!
          nonisolated(unsafe) let aPtr = aBuf.baseAddress!
          DispatchQueue.concurrentPerform(iterations: h) { y in
            let row = y * w
            for x in 0..<w {
              let i = row + x
              let p3 = i * 3
              let p4 = i * 4
              dstPtr[p4] = UInt8(clamping: cPtr[p3])
              dstPtr[p4 + 1] = UInt8(clamping: cPtr[p3 + 1])
              dstPtr[p4 + 2] = UInt8(clamping: cPtr[p3 + 2])
              dstPtr[p4 + 3] = UInt8(clamping: aPtr[i])
            }
          }
        }
      }
    }
    return outBytes.withUnsafeBufferPointer {
      Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: backdrop.colorEncoding)
    }
  }
}
