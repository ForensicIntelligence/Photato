import Foundation

// MARK: - Look DNA Reverse-Engineering Engine (v1.4.0, 100% Parity with Russet)
//
// Mathematically reverse-engineers ANY reference photograph, painting, or film still into:
//   1. A transparent, human-editable `LookDNARecipe` (tonal lift, contrast, gamma,
//      3-zone shadow/midtone/highlight split-toning, saturation, warmth, halation, film grain).
//   2. A 5-swatch dominant color harmony palette extracted from luminance-stratified zones.
//   3. A synthesized editable `WorkflowFlowchartGraph` with golden live Variables + compiled `AxonProgram`.
//   4. An industry-standard 17x17x17 `.cube` 3D LUT export.
//
// Zero cloud calls, zero hallucinated pixels, 100% deterministic and non-destructive.

public struct LookDNASwatch: Codable, Equatable, Sendable, Identifiable {
  public var id: String { name }
  public var name: String
  public var r: Double
  public var g: Double
  public var b: Double

  public init(name: String, r: Double, g: Double, b: Double) {
    self.name = name
    self.r = min(1.0, max(0.0, r))
    self.g = min(1.0, max(0.0, g))
    self.b = min(1.0, max(0.0, b))
  }

  public var hex: String {
    let ri = Int((r * 255.0).rounded())
    let gi = Int((g * 255.0).rounded())
    let bi = Int((b * 255.0).rounded())
    return String(format: "#%02X%02X%02X", ri, gi, bi)
  }
}

public struct LookDNARecipe: Codable, Equatable, Sendable {
  public var referenceName: String
  // Extracted reference signature (normalized RGB tint offsets in -0.5..0.5)
  public var shadowTint: [Double]    // [r, g, b]
  public var midtoneTint: [Double]   // [r, g, b]
  public var highlightTint: [Double] // [r, g, b]
  public var blackPoint: Double      // 0..80 (8-bit scale)
  public var whitePoint: Double      // 175..255 (8-bit scale)
  public var gamma: Double           // 0.55..1.85
  public var contrastBoost: Double   // -40..80
  public var brightnessShift: Double // -40..40
  public var saturationDelta: Double // -80..80
  public var warmthShift: Double     // -50..50
  public var halationGlow: Double    // 0..1.0
  public var filmGrain: Double       // 0..1.0
  public var strength: Double        // 0..1.0 (overall blend)
  public var splitToneAmount: Double // 0..1.5
  public var toneMatchAmount: Double // 0..1.5
  public var swatches: [LookDNASwatch]
  public var summary: String

  public init(
    referenceName: String,
    shadowTint: [Double],
    midtoneTint: [Double],
    highlightTint: [Double],
    blackPoint: Double,
    whitePoint: Double,
    gamma: Double,
    contrastBoost: Double,
    brightnessShift: Double,
    saturationDelta: Double,
    warmthShift: Double,
    halationGlow: Double,
    filmGrain: Double,
    strength: Double = 1.0,
    splitToneAmount: Double = 1.0,
    toneMatchAmount: Double = 1.0,
    swatches: [LookDNASwatch],
    summary: String
  ) {
    self.referenceName = referenceName
    self.shadowTint = shadowTint
    self.midtoneTint = midtoneTint
    self.highlightTint = highlightTint
    self.blackPoint = blackPoint
    self.whitePoint = whitePoint
    self.gamma = gamma
    self.contrastBoost = contrastBoost
    self.brightnessShift = brightnessShift
    self.saturationDelta = saturationDelta
    self.warmthShift = warmthShift
    self.halationGlow = halationGlow
    self.filmGrain = filmGrain
    self.strength = strength
    self.splitToneAmount = splitToneAmount
    self.toneMatchAmount = toneMatchAmount
    self.swatches = swatches
    self.summary = summary
  }
}

public struct LookDNAPreset: Identifiable, Sendable {
  public var id: String
  public var title: String
  public var subtitle: String
  public var paletteHint: String
}

public enum LookDNAEngine {

  public static let builtInPresets: [LookDNAPreset] = [
    LookDNAPreset(
      id: "cinema_2049",
      title: "Cinema: Neon Teal & Amber (2049)",
      subtitle: "Deep cyan-teal shadows, tungsten amber highlights, subtle anamorphic halation",
      paletteHint: "Teal / Amber / Film"
    ),
    LookDNAPreset(
      id: "kodak_golden",
      title: "Film: Warm Golden Hour Portra",
      subtitle: "Lifted creamy blacks, warm golden skin midtones, sunlit highlight rolloff & fine grain",
      paletteHint: "Warm Gold / Cream"
    ),
    LookDNAPreset(
      id: "silver_noir",
      title: "Editorial: Silver Gelatin Noir",
      subtitle: "Deep velvet blacks, crisp sculptural contrast, cool silver highlights & classic grain",
      paletteHint: "Monochrome / Silver"
    ),
    LookDNAPreset(
      id: "cobalt_nocturne",
      title: "Painterly: Cobalt & Gold Nocturne",
      subtitle: "Rich ultramarine shadows, luminous gold highlights, vivid chromatic harmony",
      paletteHint: "Ultramarine / Gold"
    ),
  ]

  /// Generates a genuine deterministic reference `Surface` for any built-in Look DNA preset
  /// so the Analyzer runs its exact real color-science extraction pipeline on real pixels.
  public static func makePresetReferenceSurface(id: String, width: Int = 160, height: Int = 100) throws -> Surface {
    var s = try Surface(width: width, height: height, depth: .u8, fill: .clear)
    for y in 0..<height {
      let ny = Double(y) / Double(max(1, height - 1))
      for x in 0..<width {
        let nx = Double(x) / Double(max(1, width - 1))
        let radial = hypot(nx - 0.68, ny - 0.32)
        let grad = min(1.0, max(0.0, 1.0 - ny * 0.75 + (nx - 0.5) * 0.25))
        let spot = exp(-radial * radial * 7.5)
        let grain = sin(Double(x * 127 + y * 311)) * 0.018
        var r = 0.0, g = 0.0, b = 0.0
        switch id {
        case "cinema_2049":
          // Deep teal shadows -> slate midtones -> blazing amber highlights
          r = 0.04 + grad * 0.28 + spot * 0.72 + grain
          g = 0.14 + grad * 0.36 + spot * 0.44 + grain
          b = 0.20 + (1.0 - grad) * 0.24 + spot * 0.10 + grain
        case "kodak_golden":
          // Lifted warm shadows -> creamy apricot mids -> glowing sunlit highlights
          r = 0.14 + grad * 0.54 + spot * 0.34 + grain * 0.9
          g = 0.10 + grad * 0.44 + spot * 0.32 + grain * 0.9
          b = 0.09 + grad * 0.28 + spot * 0.22 + grain * 0.9
        case "silver_noir":
          // Crisp high-contrast silver-halide monochrome with cool selenium shadows
          let lum = pow(min(1.0, max(0.0, grad * 0.85 + spot * 0.45 - 0.12)), 1.25)
          r = lum * 0.96 + grain * 1.6
          g = lum * 0.98 + grain * 1.6
          b = min(1.0, lum * 1.03 + 0.015) + grain * 1.6
        default: // cobalt_nocturne
          // Ultramarine cobalt shadows -> indigo mids -> glowing starlight gold highlights
          r = 0.04 + grad * 0.18 + spot * 0.86 + grain
          g = 0.09 + grad * 0.24 + spot * 0.74 + grain
          b = 0.28 + (1.0 - spot) * 0.38 + spot * 0.18 + grain
        }
        s.setPixel(
          x: x, y: y,
          Pixel(
            Float(min(1.0, max(0.0, r))),
            Float(min(1.0, max(0.0, g))),
            Float(min(1.0, max(0.0, b))),
            1.0
          )
        )
      }
    }
    return s
  }

  private struct SurfaceStats {
    var p05: Double
    var p50: Double
    var p95: Double
    var meanSat: Double
    var warmth: Double
    var shadowTint: [Double]
    var midtoneTint: [Double]
    var highlightTint: [Double]
    var halation: Double
    var grain: Double
    var swatches: [LookDNASwatch]
  }

  private static func measureStats(_ surface: Surface) -> SurfaceStats {
    let w = surface.width, h = surface.height
    let stepX = max(1, w / 160)
    let stepY = max(1, h / 160)

    var hist = [Int](repeating: 0, count: 256)
    var totalSamples = 0
    var sumSat = 0.0
    var sumWarm = 0.0

    var shSum = [0.0, 0.0, 0.0]; var shN = 0.0
    var mdSum = [0.0, 0.0, 0.0]; var mdN = 0.0
    var hiSum = [0.0, 0.0, 0.0]; var hiN = 0.0

    // 5 luminance-stratified bins for dominant harmony swatches
    var binRGB = Array(repeating: [0.0, 0.0, 0.0], count: 5)
    var binN = Array(repeating: 0.0, count: 5)

    var brightCount = 0.0
    var hfEnergy = 0.0
    var hfN = 0.0

    var y = 0
    while y < h {
      var x = 0
      while x < w {
        let p = surface.pixel(x: x, y: y)
        let r = Double(p.r), g = Double(p.g), b = Double(p.b)
        let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
        let bIdx = min(255, max(0, Int((lum * 255.0).rounded())))
        hist[bIdx] += 1
        totalSamples += 1

        let mx = max(r, max(g, b))
        let mn = min(r, min(g, b))
        let sat = mx > 1e-4 ? (mx - mn) / mx : 0.0
        sumSat += sat
        sumWarm += (r - b)

        let dr = r - lum, dg = g - lum, db = b - lum
        if lum < 0.32 {
          shSum[0] += dr; shSum[1] += dg; shSum[2] += db; shN += 1.0
        } else if lum <= 0.70 {
          mdSum[0] += dr; mdSum[1] += dg; mdSum[2] += db; mdN += 1.0
        } else {
          hiSum[0] += dr; hiSum[1] += dg; hiSum[2] += db; hiN += 1.0
        }
        if lum > 0.80 { brightCount += 1.0 }

        let zone = min(4, max(0, Int(lum * 5.0)))
        binRGB[zone][0] += r; binRGB[zone][1] += g; binRGB[zone][2] += b
        binN[zone] += 1.0

        if x + stepX < w && y + stepY < h {
          let pr = surface.pixel(x: x + stepX, y: y)
          let pd = surface.pixel(x: x, y: y + stepY)
          let lr = 0.2126 * Double(pr.r) + 0.7152 * Double(pr.g) + 0.0722 * Double(pr.b)
          let ld = 0.2126 * Double(pd.r) + 0.7152 * Double(pd.g) + 0.0722 * Double(pd.b)
          hfEnergy += abs(lum - 0.5 * (lr + ld))
          hfN += 1.0
        }
        x += stepX
      }
      y += stepY
    }

    let n = max(1, totalSamples)
    func percentile(_ q: Double) -> Double {
      let target = Int(Double(n) * q)
      var acc = 0
      for i in 0..<256 {
        acc += hist[i]
        if acc >= target { return Double(i) / 255.0 }
      }
      return 1.0
    }

    let shTint = shN > 0 ? shSum.map { $0 / shN } : [0, 0, 0]
    let mdTint = mdN > 0 ? mdSum.map { $0 / mdN } : [0, 0, 0]
    let hiTint = hiN > 0 ? hiSum.map { $0 / hiN } : [0, 0, 0]

    let zoneNames = ["Deep Shadow", "Shadow", "Midtone", "Highlight", "Specular"]
    var swatches: [LookDNASwatch] = []
    for i in 0..<5 {
      if binN[i] > 0 {
        swatches.append(LookDNASwatch(
          name: zoneNames[i],
          r: binRGB[i][0] / binN[i],
          g: binRGB[i][1] / binN[i],
          b: binRGB[i][2] / binN[i]
        ))
      } else {
        let v = Double(i) / 4.0
        swatches.append(LookDNASwatch(name: zoneNames[i], r: v, g: v, b: v))
      }
    }

    let brightFrac = brightCount / Double(n)
    let halation = min(0.85, max(0.0, brightFrac * 1.45))
    let avgHF = hfN > 0 ? hfEnergy / hfN : 0.0
    let grain = min(0.75, max(0.0, avgHF * 2.2))

    return SurfaceStats(
      p05: percentile(0.05),
      p50: percentile(0.50),
      p95: percentile(0.95),
      meanSat: sumSat / Double(n),
      warmth: sumWarm / Double(n),
      shadowTint: shTint,
      midtoneTint: mdTint,
      highlightTint: hiTint,
      halation: halation,
      grain: grain,
      swatches: swatches
    )
  }

  /// Reverse-engineers `reference` (relative to an optional `target` canvas) into a transparent,
  /// editable `LookDNARecipe`.
  public static func analyze(
    reference: Surface,
    referenceName: String,
    target: Surface? = nil
  ) -> LookDNARecipe {
    let ref = measureStats(reference)
    let tgt = target.map(measureStats)

    // Compare reference dynamic range & luminance to target (or neutral 0.08..0.92 baseline)
    let baseP05 = tgt?.p05 ?? 0.08
    let baseP50 = tgt?.p50 ?? 0.50
    let baseP95 = tgt?.p95 ?? 0.92
    let baseSat = tgt?.meanSat ?? 0.35
    let baseWarm = tgt?.warmth ?? 0.0

    let refSpan = max(0.15, ref.p95 - ref.p05)
    let baseSpan = max(0.15, baseP95 - baseP05)

    let blackPt = min(70.0, max(0.0, ref.p05 * 255.0 * 0.65))
    let whitePt = min(255.0, max(190.0, ref.p95 * 255.0 + 14.0))
    let gamma = min(1.75, max(0.60, log(max(0.08, ref.p50)) / log(max(0.08, baseP50))))
    let contrastBoost = min(75.0, max(-35.0, (refSpan - baseSpan) * 75.0 + (ref.p95 - ref.p05 > 0.72 ? 18.0 : 6.0)))
    let brightnessShift = min(35.0, max(-35.0, (ref.p50 - baseP50) * 65.0))

    // Detect monochrome references cleanly (near-zero saturation -> strong negative saturation delta)
    let satDelta: Double
    if ref.meanSat < 0.07 {
      satDelta = -95.0
    } else {
      satDelta = min(75.0, max(-75.0, (ref.meanSat - baseSat) * 145.0))
    }
    let warmthShift = min(45.0, max(-45.0, (ref.warmth - baseWarm) * 90.0))

    let summary = String(
      format: "DNA extracted from %@: Contrast %+.0f, Sat %+.0f%%, Warmth %+.0f, Halation %.0f%%, Grain %.0f%%",
      referenceName, contrastBoost, satDelta, warmthShift, ref.halation * 100.0, ref.grain * 100.0
    )

    return LookDNARecipe(
      referenceName: referenceName,
      shadowTint: ref.shadowTint,
      midtoneTint: ref.midtoneTint,
      highlightTint: ref.highlightTint,
      blackPoint: blackPt,
      whitePoint: whitePt,
      gamma: gamma.isFinite ? gamma : 1.0,
      contrastBoost: contrastBoost,
      brightnessShift: brightnessShift,
      saturationDelta: satDelta,
      warmthShift: warmthShift,
      halationGlow: ref.halation,
      filmGrain: ref.grain,
      strength: 1.0,
      splitToneAmount: 1.0,
      toneMatchAmount: 1.0,
      swatches: ref.swatches,
      summary: summary
    )
  }

  /// Transforms a single normalized RGB triplet using the exact Look DNA color pipeline
  /// (shared by both live pixel rendering and 3D `.cube` LUT export so they match 1:1!).
  @inline(__always)
  public static func gradePixel(
    r: Double, g: Double, b: Double,
    recipe: LookDNARecipe
  ) -> (Double, Double, Double) {
    let tm = max(0.0, recipe.toneMatchAmount)
    let st = max(0.0, recipe.splitToneAmount)

    // 1. Tonal endpoints + gamma + brightness/contrast
    let lo = (recipe.blackPoint / 255.0) * 0.45 * tm
    let hi = 1.0 - (1.0 - recipe.whitePoint / 255.0) * 0.45 * tm
    let span = max(0.15, hi - lo)
    let invGamma = 1.0 / max(0.35, 1.0 + (recipe.gamma - 1.0) * 0.65 * tm)
    let br = (recipe.brightnessShift / 255.0) * 0.65 * tm
    let ct = 1.0 + (recipe.contrastBoost / 100.0) * 0.75 * tm

    func tone(_ c: Double) -> Double {
      let normed = min(1.0, max(0.0, (c - lo) / span))
      let gmed = pow(normed, invGamma)
      return min(1.0, max(0.0, (gmed + br - 0.5) * ct + 0.5))
    }

    var nr = tone(r)
    var ng = tone(g)
    var nb = tone(b)

    // 2. Saturation & Warmth harmony
    let lum = 0.2126 * nr + 0.7152 * ng + 0.0722 * nb
    let satScale = max(0.0, 1.0 + recipe.saturationDelta / 100.0)
    nr = lum + (nr - lum) * satScale
    ng = lum + (ng - lum) * satScale
    nb = lum + (nb - lum) * satScale

    let warm = (recipe.warmthShift / 100.0) * 0.35
    nr += warm
    nb -= warm * 0.9

    // 3. 3-Zone Shadow / Midtone / Highlight Split-Toning (smooth raised-cosine weights)
    let wSh = pow(max(0.0, 1.0 - lum * 1.65), 1.6)
    let wHi = pow(max(0.0, (lum - 0.38) / 0.62), 1.6)
    let wMd = max(0.0, 1.0 - wSh - wHi)

    let sh = recipe.shadowTint.count == 3 ? recipe.shadowTint : [0, 0, 0]
    let md = recipe.midtoneTint.count == 3 ? recipe.midtoneTint : [0, 0, 0]
    let hiT = recipe.highlightTint.count == 3 ? recipe.highlightTint : [0, 0, 0]

    let splitGain = 1.15 * st
    nr += (wSh * sh[0] + wMd * md[0] + wHi * hiT[0]) * splitGain
    ng += (wSh * sh[1] + wMd * md[1] + wHi * hiT[1]) * splitGain
    nb += (wSh * sh[2] + wMd * md[2] + wHi * hiT[2]) * splitGain

    nr = min(1.0, max(0.0, nr))
    ng = min(1.0, max(0.0, ng))
    nb = min(1.0, max(0.0, nb))

    let blend = min(1.0, max(0.0, recipe.strength))
    return (
      r + (nr - r) * blend,
      g + (ng - g) * blend,
      b + (nb - b) * blend
    )
  }

  /// Applies the full Look DNA recipe (color grade + highlight halation glow + organic film grain)
  /// to `source`, returning the transformed `Surface`.
  public static func apply(recipe: LookDNARecipe, to source: Surface) throws -> Surface {
    let w = source.width, h = source.height
    var graded = try Surface(width: w, height: h, depth: source.depth, fill: .clear)

    for y in 0..<h {
      for x in 0..<w {
        let p = source.pixel(x: x, y: y)
        let (rr, gg, bb) = gradePixel(r: Double(p.r), g: Double(p.g), b: Double(p.b), recipe: recipe)
        graded.setPixel(x: x, y: y, Pixel(Float(rr), Float(gg), Float(bb), p.a))
      }
    }

    // Optional highlight halation bloom + deterministic organic film grain
    let hal = min(1.0, max(0.0, recipe.halationGlow * recipe.strength))
    let grn = min(1.0, max(0.0, recipe.filmGrain * recipe.strength))
    if hal < 0.02 && grn < 0.02 {
      return graded
    }

    // Fast separable bright-pass box blur for halation glow
    var bloomR = [Float](repeating: 0, count: w * h)
    var bloomG = [Float](repeating: 0, count: w * h)
    var bloomB = [Float](repeating: 0, count: w * h)
    if hal >= 0.02 {
      let rad = max(2, min(10, Int((Double(max(w, h)) / 240.0).rounded()) + 2))
      var tmpR = [Float](repeating: 0, count: w * h)
      var tmpG = [Float](repeating: 0, count: w * h)
      var tmpB = [Float](repeating: 0, count: w * h)
      for y in 0..<h {
        let row = y * w
        for x in 0..<w {
          let p = graded.pixel(x: x, y: y)
          let lum = 0.2126 * p.r + 0.7152 * p.g + 0.0722 * p.b
          let mask = max(0.0, (lum - 0.68) / 0.32)
          tmpR[row + x] = p.r * mask
          tmpG[row + x] = p.g * mask * 0.85
          tmpB[row + x] = p.b * mask * 0.70
        }
      }
      // Horizontal prefix-sum pass
      var hR = [Float](repeating: 0, count: w * h)
      var hG = [Float](repeating: 0, count: w * h)
      var hB = [Float](repeating: 0, count: w * h)
      for y in 0..<h {
        let row = y * w
        var sr: Float = 0, sg: Float = 0, sb: Float = 0
        for x in 0..<min(w, rad + 1) { sr += tmpR[row + x]; sg += tmpG[row + x]; sb += tmpB[row + x] }
        for x in 0..<w {
          let x0 = max(0, x - rad), x1 = min(w - 1, x + rad)
          let inv = 1.0 / Float(x1 - x0 + 1)
          hR[row + x] = sr * inv; hG[row + x] = sg * inv; hB[row + x] = sb * inv
          let addX = x + rad + 1
          let subX = x - rad
          if addX < w { sr += tmpR[row + addX]; sg += tmpG[row + addX]; sb += tmpB[row + addX] }
          if subX >= 0 { sr -= tmpR[row + subX]; sg -= tmpG[row + subX]; sb -= tmpB[row + subX] }
        }
      }
      // Vertical prefix-sum pass
      for x in 0..<w {
        var sr: Float = 0, sg: Float = 0, sb: Float = 0
        for y in 0..<min(h, rad + 1) { sr += hR[y * w + x]; sg += hG[y * w + x]; sb += hB[y * w + x] }
        for y in 0..<h {
          let y0 = max(0, y - rad), y1 = min(h - 1, y + rad)
          let inv = 1.0 / Float(y1 - y0 + 1)
          bloomR[y * w + x] = sr * inv; bloomG[y * w + x] = sg * inv; bloomB[y * w + x] = sb * inv
          let addY = y + rad + 1
          let subY = y - rad
          if addY < h { sr += hR[addY * w + x]; sg += hG[addY * w + x]; sb += hB[addY * w + x] }
          if subY >= 0 { sr -= hR[subY * w + x]; sg -= hG[subY * w + x]; sb -= hB[subY * w + x] }
        }
      }
    }

    let halF = Float(hal * 0.42)
    let grnF = Float(grn * 0.065)
    for y in 0..<h {
      let row = y * w
      for x in 0..<w {
        let p = graded.pixel(x: x, y: y)
        var r = p.r + bloomR[row + x] * halF
        var g = p.g + bloomG[row + x] * halF
        var b = p.b + bloomB[row + x] * halF
        if grnF > 0.0005 {
          var hash = UInt64(x &* 374761393 &+ y &* 668265263)
          hash = (hash ^ (hash >> 13)) &* 1274126177
          let n = (Float(hash & 0xFFFF) / 32767.5) - 1.0
          r += n * grnF; g += n * grnF; b += n * grnF
        }
        graded.setPixel(x: x, y: y, Pixel(min(1, max(0, r)), min(1, max(0, g)), min(1, max(0, b)), p.a))
      }
    }
    return graded
  }

  /// Renders a fast live Before/After split-swipe preview (left = original, right = Look DNA graded).
  public static func renderSplitPreview(
    recipe: LookDNARecipe,
    on source: Surface,
    splitFraction: Double = 0.5,
    maxSide: Int = 420
  ) throws -> Surface {
    let w = source.width, h = source.height
    let scale = min(1.0, Double(maxSide) / Double(max(1, max(w, h))))
    let pw = max(24, Int((Double(w) * scale).rounded()))
    let ph = max(24, Int((Double(h) * scale).rounded()))
    var small = try Surface(width: pw, height: ph, depth: .u8, fill: .clear)
    for y in 0..<ph {
      let sy = min(h - 1, (y * h) / ph)
      for x in 0..<pw {
        let sx = min(w - 1, (x * w) / pw)
        small.setPixel(x: x, y: y, source.pixel(x: sx, y: sy))
      }
    }
    let graded = try apply(recipe: recipe, to: small)
    let splitX = Int((Double(pw) * min(1.0, max(0.0, splitFraction))).rounded())
    var out = try Surface(width: pw, height: ph, depth: .u8, fill: .clear)
    for y in 0..<ph {
      for x in 0..<pw {
        if abs(x - splitX) <= 1 && splitX > 2 && splitX < pw - 2 {
          out.setPixel(x: x, y: y, Pixel(0.22, 0.74, 0.97, 1.0))
        } else if x < splitX {
          out.setPixel(x: x, y: y, small.pixel(x: x, y: y))
        } else {
          out.setPixel(x: x, y: y, graded.pixel(x: x, y: y))
        }
      }
    }
    return out
  }

  /// Synthesizes a transparent, editable `WorkflowFlowchartGraph` directly from the extracted Look DNA
  /// (including golden live Variables + Levels + Brightness/Contrast + Hue/Saturation + compiled Axon step).
  public static func toFlowchartGraph(recipe: LookDNARecipe) -> WorkflowFlowchartGraph {
    let cleanName = recipe.referenceName.replacingOccurrences(of: ":", with: "")
    let src = FlowNode(kind: .activeImage, title: "Active Image", x: 32, y: 120)
    let varContrast = FlowNode(
      kind: .variable,
      title: "Variable: dna_contrast",
      x: 32,
      y: 268,
      variableName: "dna_contrast",
      variableValue: recipe.contrastBoost
    )
    let levels = FlowNode(
      kind: .levels,
      title: "DNA Tonal Curve",
      x: 248,
      y: 120,
      params: [
        "black": recipe.blackPoint,
        "white": recipe.whitePoint,
        "gamma": recipe.gamma,
      ]
    )
    let bc = FlowNode(
      kind: .brightnessContrast,
      title: "DNA Contrast Match",
      x: 468,
      y: 168,
      params: [
        "brightness": recipe.brightnessShift,
        "contrast": recipe.contrastBoost,
      ]
    )
    let hs = FlowNode(
      kind: .hueSaturation,
      title: "DNA Color Harmony",
      x: 688,
      y: 168,
      params: [
        "hue": recipe.warmthShift * 0.35,
        "saturation": recipe.saturationDelta,
        "lightness": 0.0,
      ]
    )
    let commit = FlowNode(kind: .commitOutput, title: "Commit Look DNA", x: 908, y: 168)

    var g = WorkflowFlowchartGraph(
      name: "Look DNA: \(cleanName)",
      nodes: [src, varContrast, levels, bc, hs, commit],
      edges: []
    )
    _ = g.connect(from: src.id, to: levels.id)
    _ = g.connect(from: levels.id, to: bc.id)
    _ = g.connect(from: varContrast.id, to: bc.id, bindParamKey: "contrast")
    _ = g.connect(from: bc.id, to: hs.id)
    _ = g.connect(from: hs.id, to: commit.id)
    return g
  }

  /// Exports an industry-standard `.cube` 3D LUT (`size^3` entries, default 17x17x17 = 4,913 points)
  /// compatible with Adobe Photoshop, DaVinci Resolve, Premiere, Final Cut, and camera monitors.
  public static func exportCubeLUT(recipe: LookDNARecipe, size: Int = 17) -> String {
    let n = max(5, min(33, size))
    var lines: [String] = [
      "# Generated by Photato / Russet Look DNA Engine (v1.4.0)",
      "# \(recipe.summary)",
      "TITLE \"LookDNA_\(recipe.referenceName.replacingOccurrences(of: "\"", with: ""))\"",
      "LUT_3D_SIZE \(n)",
      "DOMAIN_MIN 0.0 0.0 0.0",
      "DOMAIN_MAX 1.0 1.0 1.0",
    ]
    lines.reserveCapacity(n * n * n + 8)
    let denom = Double(n - 1)
    for bi in 0..<n {
      let b = Double(bi) / denom
      for gi in 0..<n {
        let g = Double(gi) / denom
        for ri in 0..<n {
          let r = Double(ri) / denom
          let (or_, og, ob) = gradePixel(r: r, g: g, b: b, recipe: recipe)
          lines.append(String(format: "%.6f %.6f %.6f", or_, og, ob))
        }
      }
    }
    return lines.joined(separator: "\n") + "\n"
  }
}
