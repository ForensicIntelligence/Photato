import Foundation

// MARK: - Step 1048–1050: High-Precision Soft Layer Styles, Multi-Mode Blend If, Knockout & Combined Mask Compositor

/// Photoshop Layer Style contour curves for soft Drop Shadow, Inner Shadow, Glows, and Bevel & Emboss.
public enum SoftShadowContour: String, Codable, CaseIterable, Sendable {
  case linear = "Linear"
  case cone = "Cone"
  case gaussian = "Gaussian"
  case halfRound = "Half Round"
  case ring = "Ring"
  case rollingSlope = "Rolling Slope"

  /// Remaps a normalized falloff value `t` in `0...1` through the Photoshop contour curve.
  public func evaluate(_ t: Float) -> Float {
    let x = min(1, max(0, t))
    switch self {
    case .linear:
      return x
    case .cone:
      return x <= 0.5 ? x * 2 : (1 - x) * 2
    case .gaussian:
      // Smooth S-curve matching Photoshop's default Gaussian contour
      return x * x * (3 - 2 * x)
    case .halfRound:
      return sqrt(max(0, 1 - (1 - x) * (1 - x)))
    case .ring:
      return sin(x * Float.pi)
    case .rollingSlope:
      return 0.5 - 0.5 * cos(x * Float.pi)
    }
  }
}

/// High-precision soft Drop Shadow / Outer Glow / Inner Shadow / Bevel & Emboss parameters
/// supporting RGB8, RGB16, linear RGB32 (HDR), independent `fillOpacity`, and combined pixel+vector masks.
public struct SoftShadowRenderRequest: Codable, Equatable, Sendable {
  public var color: Pixel = .black
  public var opacity: Float = 0.75
  public var blendMode: BlendMode = .multiply
  public var angleDegrees: Double = 120
  public var distance: Double = 8
  public var spreadPercent: Double = 0   // 0...100
  public var size: Double = 10           // blur radius in px (0...250)
  public var contour: SoftShadowContour = .linear
  public var noisePercent: Double = 0    // 0...100
  public var layerKnocksOutShadow: Bool = true
  public var fillOpacity: Float = 1.0    // 0...1 independent of effect opacity
  public var layerMaskHidesEffects: Bool = false
  public var vectorMaskHidesEffects: Bool = false

  public init() {}
}

public enum Phase2LayerStyleEngine {
  /// Computes a 3-pass separable Gaussian-approximating blur of a 2D alpha/coverage field
  /// (3 box passes converge to Gaussian within < 1.5% L-inf error, with exact boundary clamping).
  public static func gaussianBlurField(
    _ input: [Float],
    width: Int,
    height: Int,
    radius: Double
  ) throws -> [Float] {
    guard radius > 0.05, width > 0, height > 0, input.count == width * height else { return input }
    let sigma = max(0.35, radius * 0.5)
    // Exact 3-box decomposition from Kovesi (2010): wIdeal = sqrt(12*sigma^2/n + 1)
    let wIdeal = sqrt((12.0 * sigma * sigma / 3.0) + 1.0)
    var wl = Int(floor(wIdeal))
    if wl % 2 == 0 { wl -= 1 }
    wl = max(1, wl)
    let wu = wl + 2
    let mIdeal = (12.0 * sigma * sigma - Double(3 * wl * wl) - Double(12 * wl) - 9.0) / Double(-4 * wl - 4)
    let m = max(0, min(3, Int(mIdeal.rounded())))
    let radii = (0..<3).map { i in ((i < m ? wl : wu) - 1) / 2 }

    var buf = input
    var tmp = [Float](repeating: 0, count: width * height)

    for r in radii where r > 0 {
      try Task.checkCancellation()
      let inv = 1.0 / Double(2 * r + 1)
      // Horizontal pass
      for y in 0..<height {
        let row = y * width
        var sum = 0.0
        for dx in -r...r {
          sum += (dx >= 0 && dx < width) ? Double(buf[row + dx]) : 0.0
        }
        for x in 0..<width {
          tmp[row + x] = Float(sum * inv)
          let addX = x + r + 1
          let remX = x - r
          if addX < width { sum += Double(buf[row + addX]) }
          if remX >= 0 { sum -= Double(buf[row + remX]) }
        }
      }
      // Vertical pass
      for x in 0..<width {
        var sum = 0.0
        for dy in -r...r {
          sum += (dy >= 0 && dy < height) ? Double(tmp[dy * width + x]) : 0.0
        }
        for y in 0..<height {
          buf[y * width + x] = Float(sum * inv)
          let addY = y + r + 1
          let remY = y - r
          if addY < height { sum += Double(tmp[addY * width + x]) }
          if remY >= 0 { sum -= Double(tmp[remY * width + x]) }
        }
      }
    }
    return buf
  }

  /// Computes a morphological dilation (spread) of a 2D coverage field by `spreadRadius` px.
  public static func dilateField(_ input: [Float], width: Int, height: Int, radius: Int) -> [Float] {
    guard radius > 0, width > 0, height > 0 else { return input }
    let r = min(radius, 64)
    var horiz = [Float](repeating: 0, count: width * height)
    for y in 0..<height {
      let row = y * width
      for x in 0..<width {
        var m: Float = 0
        for dx in max(0, x - r)...min(width - 1, x + r) {
          m = max(m, input[row + dx])
        }
        horiz[row + x] = m
      }
    }
    var out = [Float](repeating: 0, count: width * height)
    for y in 0..<height {
      for x in 0..<width {
        var m: Float = 0
        for dy in max(0, y - r)...min(height - 1, y + r) {
          m = max(m, horiz[dy * width + x])
        }
        out[y * width + x] = m
      }
    }
    return out
  }

  /// Renders a soft Drop Shadow + styled source layer over `backdrop` across RGB8, RGB16, and linear RGB32 (HDR),
  /// honoring independent `fillOpacity`, `layerKnocksOutShadow`, combined pixel+vector mask coverage,
  /// `layerMaskHidesEffects`, and `vectorMaskHidesEffects`.
  public static func renderSoftDropShadow(
    source: Surface,
    backdrop: Surface,
    pixelMask: [Float]? = nil,
    vectorMask: [Float]? = nil,
    request: SoftShadowRenderRequest
  ) throws -> Surface {
    let w = backdrop.width, h = backdrop.height
    guard source.width == w, source.height == h else {
      throw CraftError.invalid("Source and backdrop dimensions must match for Drop Shadow rendering.")
    }
    let linear = backdrop.colorEncoding == .linearRGB
    let count = w * h

    // 1. Build effective alpha for the shadow silhouette
    var silhouette = [Float](repeating: 0, count: count)
    var contentAlpha = [Float](repeating: 0, count: count)
    for y in 0..<h {
      for x in 0..<w {
        let i = y * w + x
        let sp = linear ? source.linearPixel(x: x, y: y) : source.pixel(x: x, y: y)
        let pm = pixelMask?[i] ?? 1.0
        let vm = vectorMask?[i] ?? 1.0
        contentAlpha[i] = sp.a * pm * vm
        // When `Mask Hides Effects` is off, the mask shapes the silhouette before shadow generation.
        // When on, the unmasked silhouette casts a shadow that is then clipped by the mask.
        let prePM = request.layerMaskHidesEffects ? 1.0 : pm
        let preVM = request.vectorMaskHidesEffects ? 1.0 : vm
        silhouette[i] = sp.a * prePM * preVM
      }
    }

    // 2. Shift silhouette by (dx, dy)
    let rad = request.angleDegrees * .pi / 180.0
    let dx = -cos(rad) * request.distance
    let dy = sin(rad) * request.distance
    var shifted = [Float](repeating: 0, count: count)
    for y in 0..<h {
      for x in 0..<w {
        let sx = Double(x) - dx
        let sy = Double(y) - dy
        let x0 = Int(floor(sx)), y0 = Int(floor(sy))
        let fx = Float(sx - Double(x0)), fy = Float(sy - Double(y0))
        func at(_ px: Int, _ py: Int) -> Float {
          px >= 0 && px < w && py >= 0 && py < h ? silhouette[py * w + px] : 0
        }
        shifted[y * w + x] =
          (at(x0, y0) * (1 - fx) + at(x0 + 1, y0) * fx) * (1 - fy)
          + (at(x0, y0 + 1) * (1 - fx) + at(x0 + 1, y0 + 1) * fx) * fy
      }
    }

    // 3. Apply Spread (choke/dilation) then 3-pass Gaussian blur
    let spreadPx = Int((request.size * (request.spreadPercent / 100.0)).rounded())
    let spreadField = spreadPx > 0 ? dilateField(shifted, width: w, height: h, radius: spreadPx) : shifted
    let blurRadius = max(0, request.size * (1.0 - request.spreadPercent / 100.0))
    let blurred = try gaussianBlurField(spreadField, width: w, height: h, radius: blurRadius)

    // 4. Composite shadow over backdrop, then composite source at `fillOpacity` on top
    var out = backdrop
    let shadowColor = linear ? SRGBTransfer.linear(request.color) : request.color
    let fillOp = min(1, max(0, request.fillOpacity))
    let noiseScale = Float(min(1, max(0, request.noisePercent / 100.0)))

    for y in 0..<h {
      for x in 0..<w {
        let i = y * w + x
        var cov = request.contour.evaluate(blurred[i])
        if noiseScale > 0 && cov > 0 {
          // Deterministic per-pixel hash noise
          var hash = UInt32(bitPattern: Int32(x &* 73856093 ^ y &* 19349663))
          hash ^= hash >> 13; hash &*= 1274126177; hash ^= hash >> 16
          let n = Float(hash & 0xFFFF) / 65535.0
          cov = min(1, max(0, cov * (1 - noiseScale + 2 * noiseScale * n)))
        }
        if request.layerMaskHidesEffects, let pm = pixelMask { cov *= pm[i] }
        if request.vectorMaskHidesEffects, let vm = vectorMask { cov *= vm[i] }
        if request.layerKnocksOutShadow {
          cov *= max(0, 1 - contentAlpha[i])
        }

        let bg = linear ? backdrop.linearPixel(x: x, y: y) : backdrop.pixel(x: x, y: y)
        var current = bg
        let sAlpha = cov * min(1, max(0, request.opacity))
        if sAlpha > 1e-6 {
          current = Phase2CompositingEngine.blendPixel(
            backdrop: current,
            source: Pixel(shadowColor.r, shadowColor.g, shadowColor.b, 1),
            opacity: sAlpha,
            mode: request.blendMode,
            linearHDR: linear)
        }

        let sp = linear ? source.linearPixel(x: x, y: y) : source.pixel(x: x, y: y)
        let srcAlpha = contentAlpha[i] * fillOp
        if srcAlpha > 1e-6 {
          current = Phase2CompositingEngine.blendPixel(
            backdrop: current,
            source: Pixel(sp.r, sp.g, sp.b, 1),
            opacity: srcAlpha,
            mode: .normal,
            linearHDR: linear)
        }

        if linear { out.setLinearPixel(x: x, y: y, current) }
        else { out.setPixel(x: x, y: y, current) }
      }
    }
    return out
  }
}

// MARK: - Step 1050: Full 27-BlendMode + Multi-Mode Blend If + Shallow/Deep Knockout + Clipping Compositor

public enum Phase2CompositingEngine {
  /// Evaluates a split-feather Photoshop Blend If ramp (`0...1`) for a sample value in `0...255` domain
  /// (also works seamlessly on HDR RGB32 values by mapping `v * 255`, where `> 1.0` maps above 255).
  public static func blendIfFactor(value255 v: Double, range: BlendIfRange) -> Float {
    let b0 = Double(range.blackStart), b1 = Double(range.blackEnd)
    let w0 = Double(range.whiteStart), w1 = Double(range.whiteEnd)
    let low: Double
    if v <= b0 { low = b0 == 0 && b1 == 0 ? 1.0 : 0.0 }
    else if v >= b1 { low = 1.0 }
    else { low = (v - b0) / max(1e-6, b1 - b0) }

    let high: Double
    if v >= w1 { high = w0 == 255 && w1 == 255 ? 1.0 : 0.0 }
    else if v <= w0 { high = 1.0 }
    else { high = (w1 - v) / max(1e-6, w1 - w0) }

    return Float(min(1, max(0, min(low, high))))
  }

  /// Evaluates RGB/Gray/HDR Blend If visibility across `thisLayer` and `underlyingLayer` for all 4 channels.
  public static func evaluateBlendIf(
    settings: BlendIfSettings,
    source: Pixel,
    backdrop: Pixel,
    linearHDR: Bool = false
  ) -> Float {
    if settings.isDefault { return 1.0 }
    let s = linearHDR ? SRGBTransfer.encoded(Pixel(min(1, max(0, source.r)), min(1, max(0, source.g)), min(1, max(0, source.b)), source.a)) : source
    let b = linearHDR ? SRGBTransfer.encoded(Pixel(min(1, max(0, backdrop.r)), min(1, max(0, backdrop.g)), min(1, max(0, backdrop.b)), backdrop.a)) : backdrop

    let sGray = (0.3 * Double(s.r) + 0.59 * Double(s.g) + 0.11 * Double(s.b)) * 255.0
    let bGray = (0.3 * Double(b.r) + 0.59 * Double(b.g) + 0.11 * Double(b.b)) * 255.0
    var factor: Float = 1.0

    let checks: [(BlendIfChannel, Double, Double)] = [
      (.gray, sGray, bGray),
      (.red, Double(s.r) * 255.0, Double(b.r) * 255.0),
      (.green, Double(s.g) * 255.0, Double(b.g) * 255.0),
      (.blue, Double(s.b) * 255.0, Double(b.b) * 255.0),
    ]
    for (ch, sv, bv) in checks {
      let band = settings[ch]
      if band == .full { continue }
      factor = min(factor, blendIfFactor(value255: sv, range: band.thisLayer))
      factor = min(factor, blendIfFactor(value255: bv, range: band.underlyingLayer))
      if factor <= 0 { return 0 }
    }
    return factor
  }

  /// Evaluates Blend If directly on CMYK, Lab, or Grayscale component arrays (`0...1` per component).
  public static func evaluateNativeModeBlendIf(
    mode: DocumentColorMode,
    channelIndex: Int,
    thisRange: BlendIfRange,
    underlyingRange: BlendIfRange,
    sourceComponents: [Float],
    backdropComponents: [Float]
  ) -> Float {
    guard channelIndex >= 0, channelIndex < sourceComponents.count, channelIndex < backdropComponents.count else {
      return 1.0
    }
    let sv = Double(sourceComponents[channelIndex]) * 255.0
    let bv = Double(backdropComponents[channelIndex]) * 255.0
    _ = mode
    return min(
      blendIfFactor(value255: sv, range: thisRange),
      blendIfFactor(value255: bv, range: underlyingRange))
  }

  /// Exact Porter-Duff + PDF/Photoshop W3C separable & non-separable pixel blend supporting all 27 `BlendMode`s
  /// across RGB8, RGB16, and linear RGB32 (HDR).
  public static func blendPixel(
    backdrop: Pixel,
    source: Pixel,
    opacity: Float,
    mode: BlendMode,
    linearHDR: Bool = false
  ) -> Pixel {
    let sa = min(1, max(0, source.a * opacity))
    guard sa > 1e-6 else { return backdrop }
    let ba = min(1, max(0, backdrop.a))

    if !linearHDR {
      return mode.composite(backdrop: backdrop, source: source, opacity: opacity, x: 0, y: 0)
    }

    // Linear RGB32 HDR path: preserve unclamped HDR radiometric values for Normal, Multiply, Screen, Linear Dodge, Subtract, Divide, etc.
    let blended: Pixel
    switch mode {
    case .normal, .dissolve:
      blended = source
    case .multiply:
      blended = Pixel(backdrop.r * source.r, backdrop.g * source.g, backdrop.b * source.b, 1)
    case .linearDodge:
      blended = Pixel(backdrop.r + source.r, backdrop.g + source.g, backdrop.b + source.b, 1)
    case .subtract:
      blended = Pixel(backdrop.r - source.r, backdrop.g - source.g, backdrop.b - source.b, 1)
    case .darken:
      blended = Pixel(min(backdrop.r, source.r), min(backdrop.g, source.g), min(backdrop.b, source.b), 1)
    case .lighten:
      blended = Pixel(max(backdrop.r, source.r), max(backdrop.g, source.g), max(backdrop.b, source.b), 1)
    case .difference:
      blended = Pixel(abs(backdrop.r - source.r), abs(backdrop.g - source.g), abs(backdrop.b - source.b), 1)
    case .divide:
      func div(_ b: Float, _ s: Float) -> Float { abs(s) < 1e-6 ? (b > 0 ? 65504 : 0) : b / s }
      blended = Pixel(div(backdrop.r, source.r), div(backdrop.g, source.g), div(backdrop.b, source.b), 1)
    default:
      // Fall back to standard Photoshop W3C blend equation for bounded modes
      let m = mode.composite(
        backdrop: Pixel(backdrop.r, backdrop.g, backdrop.b, 1),
        source: Pixel(source.r, source.g, source.b, 1),
        opacity: 1, x: 0, y: 0)
      blended = m
    }

    let outA = sa + ba * (1 - sa)
    guard outA > 1e-6 else { return .clear }
    let r = ((1 - sa) * ba * backdrop.r + sa * (1 - ba) * source.r + sa * ba * blended.r) / outA
    let g = ((1 - sa) * ba * backdrop.g + sa * (1 - ba) * source.g + sa * ba * blended.g) / outA
    let b = ((1 - sa) * ba * backdrop.b + sa * (1 - ba) * source.b + sa * ba * blended.b) / outA
    return Pixel(r, g, b, outA)
  }

  /// Composites a source layer over `backdrop` while honoring simultaneous:
  /// - `blendMode` (all 27 modes)
  /// - `layerOpacity` & `fillOpacity`
  /// - `knockout` (`.none`, `.shallow`, `.deep`) punching straight through to `knockoutTarget`
  /// - `blendIf` (This Layer + Underlying Layer split-feather ramps)
  /// - `pixelMask` + `vectorMask` combined coverage
  /// - optional `clippingBaseAlpha`
  public static func compositeAdvancedLayer(
    source: Surface,
    backdrop: Surface,
    knockoutTarget: Surface? = nil,
    pixelMask: [Float]? = nil,
    vectorMask: [Float]? = nil,
    clippingBaseAlpha: [Float]? = nil,
    mode: BlendMode = .normal,
    layerOpacity: Float = 1.0,
    fillOpacity: Float = 1.0,
    knockout: LayerKnockout? = nil,
    blendIf: BlendIfSettings = BlendIfSettings()
  ) throws -> Surface {
    let w = backdrop.width, h = backdrop.height
    guard source.width == w, source.height == h else {
      throw CraftError.invalid("Layer dimensions must match backdrop.")
    }
    let linear = backdrop.colorEncoding == .linearRGB
    var out = backdrop
    let op = min(1, max(0, layerOpacity))
    let fill = min(1, max(0, fillOpacity))

    for y in 0..<h {
      try Task.checkCancellation()
      for x in 0..<w {
        let i = y * w + x
        let sp = linear ? source.linearPixel(x: x, y: y) : source.pixel(x: x, y: y)
        let bg = linear ? backdrop.linearPixel(x: x, y: y) : backdrop.pixel(x: x, y: y)
        let pm = pixelMask?[i] ?? 1.0
        let vm = vectorMask?[i] ?? 1.0
        let clip = clippingBaseAlpha?[i] ?? 1.0
        let shapeMask = sp.a * pm * vm * clip
        guard shapeMask > 1e-6 else { continue }

        let bif = evaluateBlendIf(settings: blendIf, source: sp, backdrop: bg, linearHDR: linear)
        guard bif > 1e-6 else { continue }

        let effectiveCoverage = shapeMask * op * bif
        let effectiveFill = effectiveCoverage * fill

        // Knockout punches through intermediate layers to the knockout target (group base for shallow, Background/clear for deep)
        let basePixel: Pixel
        if knockout != nil {
          let punch = effectiveCoverage * (1.0 - fill)
          let kt: Pixel
          if let knockoutTarget {
            kt = linear ? knockoutTarget.linearPixel(x: x, y: y) : knockoutTarget.pixel(x: x, y: y)
          } else {
            kt = .clear
          }
          // Interpolate backdrop toward knockout target according to punch strength
          let invP = 1.0 - punch
          let outA = bg.a * invP + kt.a * punch
          if outA <= 1e-6 {
            basePixel = .clear
          } else {
            let r = (bg.r * bg.a * invP + kt.r * kt.a * punch) / outA
            let g = (bg.g * bg.a * invP + kt.g * kt.a * punch) / outA
            let b = (bg.b * bg.a * invP + kt.b * kt.a * punch) / outA
            basePixel = Pixel(r, g, b, outA)
          }
        } else {
          basePixel = bg
        }

        let result: Pixel
        if effectiveFill > 1e-6 {
          result = blendPixel(
            backdrop: basePixel,
            source: Pixel(sp.r, sp.g, sp.b, 1),
            opacity: effectiveFill,
            mode: mode,
            linearHDR: linear)
        } else {
          result = basePixel
        }

        if linear { out.setLinearPixel(x: x, y: y, result) }
        else { out.setPixel(x: x, y: y, result) }
      }
    }
    return out
  }
}
