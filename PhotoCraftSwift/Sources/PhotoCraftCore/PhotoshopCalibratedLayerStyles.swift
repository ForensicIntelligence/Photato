import Foundation

// MARK: - Wave 6 Calibrated Layer Styles & Blending Options (Photoshop 27.2.0)

extension PhotoshopCalibratedEngine {
  @inline(__always)
  private static func lsDiv255(_ x: Int) -> Int { (x + 127) / 255 }

  @inline(__always)
  private static func lsU8(_ f: Float) -> Int {
    min(255, max(0, Int(floor(Double(f) * 255.0 + 0.5 + 1e-5))))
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
  private static func lsCovFromChamfer(_ radius: Int, _ dist: Int) -> Int {
    let raw = min(256, max(0, (radius + 1) * 256 - dist))
    return (raw * 255 + 128) >> 8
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
    var dst = [Int](repeating: 0, count: w * h)
    for y in 0..<h {
      let row = y * w
      for x in 0..<w {
        var s = 0
        let lo = max(0, x - rl), hi = min(w - 1, x + rr)
        for nx in lo...hi { s += input[row + nx] }
        dst[row + x] = s
      }
    }
    return dst
  }

  private static func lsBoxPassV(_ input: [Int], w: Int, h: Int, rt: Int, rb: Int) -> [Int] {
    var dst = [Int](repeating: 0, count: w * h)
    for x in 0..<w {
      for y in 0..<h {
        var s = 0
        let lo = max(0, y - rt), hi = min(h - 1, y + rb)
        for ny in lo...hi { s += input[ny * w + x] }
        dst[y * w + x] = s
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

  private static func lsEvalHermite(_ u: Double, _ a: Double, _ b: Double, _ ta: Double, _ tb: Double, _ sm: Double) -> Int {
    let u2 = u * u, u3 = u2 * u
    let linear = a + (b - a) * u
    let cubic = (2 * u3 - 3 * u2 + 1) * a + (u3 - 2 * u2 + u) * ta
      + (-2 * u3 + 3 * u2) * b + (u3 - u2) * tb
    let v = linear * (1 - sm) + cubic * sm
    let clamped = max(min(a, b), min(max(a, b), v))
    return min(255, max(0, Int(floor(clamped + 0.5))))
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
          r = lsEvalHermite(u, sa.r, sb.r, (sb.r - prev.r) * 0.5, (next.r - sa.r) * 0.5, sm)
          g = lsEvalHermite(u, sa.g, sb.g, (sb.g - prev.g) * 0.5, (next.g - sa.g) * 0.5, sm)
          b = lsEvalHermite(u, sa.b, sb.b, (sb.b - prev.b) * 0.5, (next.b - sa.b) * 0.5, sm)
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
          a = lsEvalHermite(u, sa.a, sb.a, (sb.a - prev.a) * 0.5, (next.a - sa.a) * 0.5, sm)
        }
      }
      lut[i] = (r, g, b, a)
    }
    return lut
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
    let p = gf.placement
    let cx = Double(minX + maxX) * 0.5 + Double(p.offsetX) * Double(maxX - minX)
    let cy = Double(minY + maxY) * 0.5 + Double(p.offsetY) * Double(maxY - minY)
    let bw = Double(maxX - minX), bh = Double(maxY - minY)
    let sc = max(0.001, Double(p.scale))
    let rad = Double(p.angle) * .pi / 180.0
    let dx = cos(rad), dy = -sin(rad)
    let halfProj = max(1e-6, 0.5 * (bw * abs(dx) + bh * abs(dy)) * sc)
    let radius = max(1e-6, 0.5 * min(bw, bh) * sc)
    let opByte = lsU8(effect.opacity)
    let twoPi = 2.0 * .pi
    for y in 0..<h {
      for x in 0..<w {
        let i = y * w + x
        let ma = mask[i]
        if ma == 0 { continue }
        let px = Double(x) - cx, py = Double(y) - cy
        var t: Double
        switch p.style {
        case .linear:
          t = 0.5 + (px * dx + py * dy) / (2.0 * halfProj)
        case .radial:
          t = hypot(px, py) / radius
        case .angle:
          let raw = (rad - atan2(-py, px)) / twoPi
          t = raw - floor(raw)
        case .reflected:
          t = abs(px * dx + py * dy) / halfProj
        case .diamond:
          let ax = abs(px * dx + py * dy)
          let ay = abs(-px * dy + py * dx)
          t = (ax + ay) / radius
        }
        t = min(1.0, max(0.0, t))
        if p.reverse { t = 1.0 - t }
        let idx = p.style == .radial
          ? min(4096, max(0, Int(floor(t * 4096.0))))
          : min(4096, max(0, Int(floor(t * 4096.0 + 0.5))))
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
    style: LayerStyle,
    styleScale: Double,
    effect: LayerEffect
  ) {
    let adv = effect.advanced ?? LayerEffectAdvanced()
    let size = max(1, Int(floor(effect.size * styleScale + 0.5)))
    let (raw, denom) = lsBox2Raw(mask, w: w, h: h, size: size)
    let invDen = 1.0 / Double(denom * 255)
    var hField = [Double](repeating: 0, count: w * h)
    for i in 0..<(w * h) { hField[i] = Double(raw[i]) * invDen }
    let angleDeg = effect.useGlobalLight ? style.lightAngle : effect.angle
    let altDeg = effect.useGlobalLight ? style.lightAltitude : Double(adv.altitude)
    let ang = angleDeg * .pi / 180.0
    let alt = altDeg * .pi / 180.0
    let lx = cos(ang) * cos(alt)
    let ly = -sin(ang) * cos(alt)
    let lz = sin(alt)
    let depthScale = Double(size) * (effect.depth / 100.0) * (adv.directionUp ? 1.0 : -1.0)
    let hiCol = (lsU8(effect.highlightColor.r), lsU8(effect.highlightColor.g), lsU8(effect.highlightColor.b))
    let shCol = (lsU8(effect.shadowColor.r), lsU8(effect.shadowColor.g), lsU8(effect.shadowColor.b))
    let hiOp = Double(unit(effect.highlightOpacity)) * 255.0
    let shOp = Double(unit(effect.shadowOpacity)) * 255.0
    let hiMode = adv.highlightBlendMode
    let shMode = adv.shadowBlendMode
    for y in 0..<h {
      let ym = y - 1, yp = y + 1
      for x in 0..<w {
        let i = y * w + x
        let ma = mask[i]
        if ma == 0 { continue }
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
        let nx = -gx * depthScale
        let ny = -gy * depthScale
        let invN = 1.0 / sqrt(nx * nx + ny * ny + 1.0)
        let dot = max(0.0, (nx * lx + ny * ly + lz) * invN)
        let base = i * 3
        let br = canvas[base], bg = canvas[base + 1], bb = canvas[base + 2]
        if dot > lz && adv.highlightEnabled {
          let t = (dot - lz) / max(1e-6, 1.0 - lz)
          var a = min(255, max(0, Int(floor(t * hiOp + 0.5))))
          if ma < 255 { a = lsDiv255(a * ma) }
          if a > 0 {
            canvas[base] = lsDiv255(br * (255 - a) + lsBlendChannel(br, hiCol.0, hiMode) * a)
            canvas[base + 1] = lsDiv255(bg * (255 - a) + lsBlendChannel(bg, hiCol.1, hiMode) * a)
            canvas[base + 2] = lsDiv255(bb * (255 - a) + lsBlendChannel(bb, hiCol.2, hiMode) * a)
          }
        } else if dot < lz && adv.shadowEnabled {
          let t = (lz - dot) / max(1e-6, lz)
          var a = min(255, max(0, Int(floor(t * shOp))))
          if ma < 255 { a = lsDiv255(a * ma) }
          if a > 0 {
            canvas[base] = lsDiv255(br * (255 - a) + lsBlendChannel(br, shCol.0, shMode) * a)
            canvas[base + 1] = lsDiv255(bg * (255 - a) + lsBlendChannel(bg, shCol.1, shMode) * a)
            canvas[base + 2] = lsDiv255(bb * (255 - a) + lsBlendChannel(bb, shCol.2, shMode) * a)
          }
        }
      }
    }
  }

  /// Renders a Photoshop 27.2.0-calibrated `LayerStyle` stack (Drop Shadow, Outer Glow,
  /// Fill Opacity, Color Overlay, Gradient Overlay, Satin, Inner Glow, Inner Shadow,
  /// Bevel & Emboss, and Stroke) for `layer` composited over `backdrop`.
  public static func renderLayerStyle(
    layer: Surface,
    over backdrop: Surface,
    style: LayerStyle
  ) -> Surface {
    let w = backdrop.width, h = backdrop.height
    guard w > 0, h > 0, layer.width == w, layer.height == h else { return backdrop }
    let count = w * h

    var canvas = [Int](repeating: 0, count: count * 3)
    var canvasA = [Int](repeating: 255, count: count)
    var fg = [Int](repeating: 0, count: count * 3)
    var mask = [Int](repeating: 0, count: count)
    var minX = w, minY = h, maxX = 0, maxY = 0
    for y in 0..<h {
      for x in 0..<w {
        let i = y * w + x
        let bp = backdrop.pixel(x: x, y: y)
        canvas[i * 3] = lsU8(bp.r)
        canvas[i * 3 + 1] = lsU8(bp.g)
        canvas[i * 3 + 2] = lsU8(bp.b)
        canvasA[i] = lsU8(bp.a)
        let lp = layer.pixel(x: x, y: y)
        fg[i * 3] = lsU8(lp.r)
        fg[i * 3 + 1] = lsU8(lp.g)
        fg[i * 3 + 2] = lsU8(lp.b)
        let ma = lsU8(lp.a)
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
      var cov = [Int](repeating: 0, count: count)
      for i in 0..<count { cov[i] = (raw[i] + hden) / denom }
      let col = (lsU8(effect.color.r), lsU8(effect.color.g), lsU8(effect.color.b))
      lsCompositeSolid(&canvas, count: count, col: col, cov: cov, opByte: lsU8(effect.opacity), mode: effect.blendMode, clipMask: nil)
    }

    for effect in enabledEffects where effect.kind == .outerGlow {
      let size = max(0.0, effect.size * styleScale)
      let spreadPx = Int(floor(size * min(100.0, max(0.0, effect.spread)) / 100.0))
      let blurSize = max(0, Int(floor(size + 0.5)) - spreadPx)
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
      var cov = [Int](repeating: 0, count: count)
      for i in 0..<count { cov[i] = min(255, (raw[i] * 255 + halfRDen) / rDen) }
      let col = (lsU8(effect.color.r), lsU8(effect.color.g), lsU8(effect.color.b))
      lsCompositeSolid(&canvas, count: count, col: col, cov: cov, opByte: lsU8(effect.opacity), mode: effect.blendMode, clipMask: nil)
    }

    // 2. Layer fill with `style.fillOpacity`.
    let fillOp = lsU8(style.fillOpacity)
    if fillOp > 0 {
      for i in 0..<count {
        let a = lsDiv255(mask[i] * fillOp)
        if a == 0 { continue }
        let base = i * 3
        if a == 255 {
          canvas[base] = fg[base]
          canvas[base + 1] = fg[base + 1]
          canvas[base + 2] = fg[base + 2]
        } else {
          canvas[base] = lsDiv255(canvas[base] * (255 - a) + fg[base] * a)
          canvas[base + 1] = lsDiv255(canvas[base + 1] * (255 - a) + fg[base + 1] * a)
          canvas[base + 2] = lsDiv255(canvas[base + 2] * (255 - a) + fg[base + 2] * a)
        }
      }
    }

    // 3. Interior effects: Gradient Overlay, Color Overlay, Satin, Inner Glow, Inner Shadow, Bevel & Emboss.
    for effect in enabledEffects where effect.kind == .gradientOverlay {
      lsApplyGradientOverlay(&canvas, w: w, h: h, mask: mask, minX: minX, minY: minY, maxX: maxX, maxY: maxY, effect: effect)
    }

    for effect in enabledEffects where effect.kind == .colorOverlay {
      let col = (lsU8(effect.color.r), lsU8(effect.color.g), lsU8(effect.color.b))
      lsCompositeSolid(&canvas, count: count, col: col, cov: mask, opByte: lsU8(effect.opacity), mode: effect.blendMode, clipMask: nil)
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
          let br = canvas[base], bg = canvas[base + 1], bb = canvas[base + 2]
          canvas[base] = lsDiv255(br * (255 - a) + lsBlendChannel(br, col.0, effect.blendMode) * a)
          canvas[base + 1] = lsDiv255(bg * (255 - a) + lsBlendChannel(bg, col.1, effect.blendMode) * a)
          canvas[base + 2] = lsDiv255(bb * (255 - a) + lsBlendChannel(bb, col.2, effect.blendMode) * a)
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
      lsCompositeSolid(&canvas, count: count, col: col, cov: cov, opByte: lsU8(effect.opacity), mode: effect.blendMode, clipMask: mask)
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
      lsCompositeSolid(&canvas, count: count, col: col, cov: cov, opByte: lsU8(effect.opacity), mode: effect.blendMode, clipMask: mask)
    }

    for effect in enabledEffects where effect.kind == .bevelEmboss {
      lsApplyBevelEmboss(&canvas, w: w, h: h, mask: mask, style: style, styleScale: styleScale, effect: effect)
    }

    // 4. Stroke (two-step opacity-then-coverage compositing).
    for effect in enabledEffects where effect.kind == .stroke {
      let sz = max(1, Int(floor(effect.size * styleScale + 0.5)))
      let col = (lsU8(effect.color.r), lsU8(effect.color.g), lsU8(effect.color.b))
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
      let half = sz / 2
      for i in 0..<count {
        let cov: Int
        switch effect.position {
        case .outside:
          cov = mask[i] >= 128 ? 0 : lsCovFromChamfer(sz, dout![i])
        case .inside:
          cov = mask[i] < 128 ? 0 : lsCovFromChamfer(sz, din![i])
        case .center:
          let d = mask[i] >= 128 ? din![i] : dout![i]
          cov = lsCovFromChamfer(half, d)
        }
        if cov == 0 { continue }
        let base = i * 3
        let br = canvas[base], bg = canvas[base + 1], bb = canvas[base + 2]
        let t1r = lsDiv255(br * (255 - opByte) + lsBlendChannel(br, col.0, mode) * opByte)
        let t1g = lsDiv255(bg * (255 - opByte) + lsBlendChannel(bg, col.1, mode) * opByte)
        let t1b = lsDiv255(bb * (255 - opByte) + lsBlendChannel(bb, col.2, mode) * opByte)
        canvas[base] = lsDiv255(br * (255 - cov) + t1r * cov)
        canvas[base + 1] = lsDiv255(bg * (255 - cov) + t1g * cov)
        canvas[base + 2] = lsDiv255(bb * (255 - cov) + t1b * cov)
      }
    }

    var out = backdrop
    for y in 0..<h {
      for x in 0..<w {
        let i = y * w + x
        let base = i * 3
        out.setPixel(x: x, y: y, Pixel(
          Float(canvas[base]) / 255,
          Float(canvas[base + 1]) / 255,
          Float(canvas[base + 2]) / 255,
          Float(canvasA[i]) / 255))
      }
    }
    return out
  }
}
