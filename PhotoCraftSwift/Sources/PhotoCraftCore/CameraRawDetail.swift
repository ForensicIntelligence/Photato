import Foundation

extension CameraRawEngine {
  struct SharpeningBlur {
    let passes: Float
    let boxRadius: Int
    let widerWeight: Float

    init(radius: Float, scale: Float) {
      // A single radius-one box is the measured starting point at Radius 1.
      // Blend successive passes to change the variance smoothly between settings.
      if scale <= 1 {
        passes = radius * scale * scale
        boxRadius = 1
        widerWeight = 0
      } else {
        passes = radius
        // At larger scales, mix nearby box widths to match the scaled
        // second moment while keeping the pass count bounded.
        let varianceUnits = 2 * scale * scale
        let lower = Int((sqrt(1 + 4 * varianceUnits) - 1) / 2)
        boxRadius = lower
        widerWeight = (varianceUnits - Float(lower * (lower + 1))) / Float(2 * (lower + 1))
      }
    }

    func matchesGaussian(sigma: Float) -> Bool {
      guard widerWeight == 0, passes.rounded(.down) == passes else { return false }
      let radii = M.gaussianRadii(sigma).filter { $0 > 0 }
      return radii.count == Int(passes) && radii.allSatisfy { $0 == boxRadius }
    }

    func apply<Plane>(to source: Plane, box: (Plane, Int) throws -> Plane,
      mix: (Plane, Plane, Float) throws -> Plane) throws -> Plane {
      func pass(_ plane: Plane) throws -> Plane {
        let narrow = try box(plane, boxRadius)
        guard widerWeight > 0 else { return narrow }
        return try mix(narrow, box(plane, boxRadius + 1), widerWeight)
      }
      var plane = source
      let wholePasses = Int(passes)
      for _ in 0..<wholePasses { plane = try pass(plane) }
      let partialPass = passes - Float(wholePasses)
      guard partialPass > 0 else { return plane }
      return try mix(plane, pass(plane), partialPass)
    }
  }

  struct DetailSettings {
    private static let maximumGlobalCorrection: Float = 0.125

    let luminanceRadius: Int
    let luminanceEpsilon: Float
    let luminanceKeep: Float
    let colorSigma: Float
    let colorKeep: Float
    let sharpeningBlur: SharpeningBlur
    private let textureBlur: SharpeningBlur
    private let textureWeight: Float
    let localSharpenSigma: Float
    let moderateSofteningSigma: Float
    let strongSofteningSigma: Float
    let maskSigma: Float
    let sharpenLimit: Float
    let sharpenAmount: Float
    let localRadiusScale: Float
    let maskThreshold: Float
    let sharpenDetail: Float

    init(_ settings: CameraRawSettings) {
      let noise = settings.noiseLuminance / 100
      luminanceRadius = max(1, Int(((1 + 3 * noise) * settings.pixelScale).rounded()))
      luminanceEpsilon = pow(noise * 0.06, 2) + 1e-6
      luminanceKeep = settings.noiseLuminanceDetail / 100 * 0.5
      colorSigma = max(settings.noiseColor / 100 * 6 * settings.pixelScale, 0.3)
      colorKeep = settings.noiseColorDetail / 100 * 0.3
      sharpeningBlur = SharpeningBlur(radius: settings.sharpenRadius, scale: settings.pixelScale)
      textureBlur = SharpeningBlur(radius: 1, scale: settings.pixelScale)
      // Wide radii need less boost on fine textures at lower Detail settings.
      // Keep the measured response at narrow radii and at maximum Detail.
      let distance = max(0, settings.sharpenRadius - 1.4)
      let detailWeight = min(1, sqrt((100 - settings.sharpenDetail) / 75))
      textureWeight = settings.sharpenAmount > 0
        ? 0.75 * (1 - exp(-2.1470588 * pow(distance, 1.25))) * detailWeight : 0
      localSharpenSigma = max(settings.sharpenRadius * settings.pixelScale, 0.3)
      moderateSofteningSigma = 3.375 * settings.pixelScale
      strongSofteningSigma = 4.375 * settings.pixelScale
      maskSigma = max(settings.pixelScale, 0.5)
      sharpenLimit = 0.03 + settings.sharpenDetail / 100 * 0.3
      // Estimate the gain from the measured global Amount response at Radius 1.
      let strength = settings.sharpenAmount / 100
      sharpenAmount = 4 * strength / (1 - 0.355 * strength)
      localRadiusScale = pow(settings.sharpenRadius, -0.36)
      // Fit the edge transition to the measured Masking response on the owned chart.
      maskThreshold = 0.136 * pow(settings.sharpenMasking / 100, 1.55)
      sharpenDetail = 0.5 + 0.5 * settings.sharpenDetail / 100
    }

    func globalSharpeningBlur<Plane>(luma: Plane, broad: Plane, box: (Plane, Int) throws -> Plane,
      subtract: (Plane, Plane) throws -> Plane, mix: (Plane, Plane, Float) throws -> Plane) throws -> Plane {
      guard textureWeight > 0 else { return broad }
      let residual = try subtract(luma, broad)
      let smooth = try textureBlur.apply(to: residual, box: box, mix: mix)
      let filtered = try mix(residual, smooth, textureWeight)
      return try subtract(luma, filtered)
    }

    func sharpen(_ sample: Float, blurred: Float, locallyBlurred: Float, index: Int, width: Int, height: Int,
      mask: UnsafeBufferPointer<Float>, localAmount: Float, softened: Float?, stronglySoftened: Float?) -> Float {
      if localAmount < -50, let softened, let stronglySoftened {
        // Use the measured moderate and strong blur scales, with a continuous onset at −50.
        let step = (-localAmount - 50) / 25
        if step <= 1 { return sample + (softened - sample) * sqrt(sqrt(step)) }
        return softened + (stronglySoftened - softened) * (step - 1)
      }
      let positive = max(0, localAmount) / 100
      let localGain = 4.8 * positive / (1 + positive) * localRadiusScale
      let globalRetention = max(0, 1 + min(0, localAmount) / 50)
      guard sharpenAmount * globalRetention != 0 || localGain != 0 else { return sample }
      var weight: Float = 1
      if maskThreshold > 0 {
        let x = index % width, y = index / width
        let gx = (mask[y * width + min(width - 1, x + 1)] - mask[y * width + max(0, x - 1)]) / 2
        let gy = (mask[min(height - 1, y + 1) * width + x] - mask[max(0, y - 1) * width + x]) / 2
        weight = M.smooth(0, maskThreshold, sqrt(gx * gx + gy * gy))
      }
      let highPass = sample - blurred
      let localDetail = min(sharpenLimit, max(-sharpenLimit, sample - locallyBlurred)) * sharpenDetail
      let limit = Self.maximumGlobalCorrection
      let globalResponse = sharpenAmount == 0 ? 0 : tanh(highPass * sharpenDetail * sharpenAmount / limit)

      // Global correction saturates on strong edges. A negative mask reduces that
      // correction; positive local detail has less room where it already saturates.
      let globalCorrection = limit * globalResponse * globalRetention
      let localCorrection = localGain * localDetail * (1 - globalResponse * globalResponse)
      return sample + (globalCorrection + localCorrection) * weight
    }
  }

  static func hasDetailAdjustments(_ settings: CameraRawSettings) -> Bool {
    settings.noiseLuminance > 0 || settings.noiseColor > 0 || settings.sharpenAmount > 0
  }

  static func detailRGB(luma: Float, cb: Float, cr: Float) -> RGB {
    let r = cr + luma, b = cb + luma, g = (luma - 0.2126 * r - 0.0722 * b) / 0.7152
    return RGB(r, g, b)
  }

  static func detail(_ p: inout [RGB], _ w: Int, _ h: Int, _ s: CameraRawSettings,
    localSharpness: CameraRawLocalSharpness?) throws {
    let detail = DetailSettings(s)
    var y = p.map(M.luma), cb = p.indices.map { p[$0].z - y[$0] }, cr = p.indices.map { p[$0].x - y[$0] }
    if s.noiseLuminance > 0 {
      let sm = try M.guidedSelf(y, w, h, detail.luminanceRadius, detail.luminanceEpsilon)
      for i in y.indices { y[i] = sm[i] + (y[i] - sm[i]) * detail.luminanceKeep }
    }
    if s.noiseColor > 0 {
      let b = try M.gaussian(cb, w, h, detail.colorSigma), r = try M.gaussian(cr, w, h, detail.colorSigma)
      for i in cb.indices {
        cb[i] = b[i] + (cb[i] - b[i]) * detail.colorKeep
        cr[i] = r[i] + (cr[i] - r[i]) * detail.colorKeep
      }
    }
    if detail.sharpenAmount != 0 || localSharpness != nil {
      let sharpensGlobally = detail.sharpenAmount > 0
      let sharpensLocally = localSharpness?.canSharpen == true
      func box(_ plane: [Float], _ radius: Int) throws -> [Float] { try M.box(plane, w, h, radius) }
      func mix(_ original: [Float], _ filtered: [Float], _ weight: Float) throws -> [Float] {
        var output = original
        for row in stride(from: 0, to: output.count, by: w) {
          try Task.checkCancellation()
          for i in row..<(row + w) { output[i] += (filtered[i] - original[i]) * weight }
        }
        return output
      }
      let broad = sharpensGlobally ? try detail.sharpeningBlur.apply(to: y, box: box, mix: mix) : y
      let blur = try detail.globalSharpeningBlur(luma: y, broad: broad, box: box, subtract: { a, b in
        var result = a
        for row in stride(from: 0, to: result.count, by: w) {
          try Task.checkCancellation()
          for i in row..<(row + w) { result[i] -= b[i] }
        }
        return result
      }, mix: mix)
      // Positive local masks retain their calibrated radius response.
      let localBlur = sharpensLocally && !(sharpensGlobally && detail.sharpeningBlur.matchesGaussian(sigma: detail.localSharpenSigma))
        ? try M.gaussian(y, w, h, detail.localSharpenSigma) : broad
      let mask = (sharpensGlobally || sharpensLocally) && s.sharpenMasking > 0
        ? try M.gaussian(y, w, h, detail.maskSigma) : y
      let softened = localSharpness?.canSoften == true
        ? try M.gaussian(y, w, h, detail.moderateSofteningSigma) : nil
      let stronglySoftened = localSharpness?.canSoften == true
        ? try M.gaussian(y, w, h, detail.strongSofteningSigma) : nil
      try mask.withUnsafeBufferPointer { mask in
        for py in 0..<h {
          try Task.checkCancellation()
          for px in 0..<w {
            let i = py * w + px
            y[i] = detail.sharpen(y[i], blurred: blur[i], locallyBlurred: localBlur[i],
              index: i, width: w, height: h, mask: mask,
              localAmount: localSharpness?.amount(at: i) ?? 0,
              softened: softened?[i], stronglySoftened: stronglySoftened?[i])
          }
        }
      }
    }
    let keepUnchanged = localSharpness != nil && !hasDetailAdjustments(s)
    for i in p.indices {
      if i % w == 0 { try Task.checkCancellation() }
      if keepUnchanged && y[i] == M.luma(p[i]) { continue }
      p[i] = detailRGB(luma: y[i], cb: cb[i], cr: cr[i])
    }
  }

  static func effects(_ p: inout [RGB], _ w: Int, _ h: Int, _ s: CameraRawSettings,
    canvasHeight: Int, top: Int) throws {
    guard s.vignetteAmount != 0 || s.grainAmount != 0 else { return }
    let cx = Float(w)/2, cy = Float(canvasHeight)/2, round = s.vignetteRoundness/100
    let radius = min(cx,cy)+(max(cx,cy)-min(cx,cy))*(1-max(0,round))
    let ax = round >= 0 && cx >= cy ? radius : cx, ay = round >= 0 && cy > cx ? radius : cy
    let power = 2+max(-round,0)*6, inner = 1-s.vignetteMidpoint/100*0.8, feather = s.vignetteFeather/100
    let edge0 = inner-feather*0.5*inner, edge1 = inner+feather*0.5*(1.4-inner)+0.02
    for y in 0..<h { try Task.checkCancellation(); for x in 0..<w {
      let absoluteY = y + top
      let i = y*w+x; var c = p[i]
      if s.vignetteAmount != 0 {
        let dx = abs((Float(x)+0.5-cx)/ax), dy = abs((Float(absoluteY)+0.5-cy)/ay)
        let r = pow(pow(dx,power)+pow(dy,power),1/power), m = M.smooth(edge0,edge1,r), amount = s.vignetteAmount/100
        if s.vignetteStyle == "paintOverlay" { c += (RGB(repeating:amount < 0 ? 0 : 1)-c)*(m*abs(amount)) }
        else {
          var k = pow(2,amount*2*m)
          if amount < 0 { k += (1-k)*M.smooth(0.6,1,M.luma(c))*s.vignetteHighlights/100 }
          if s.vignetteStyle == "colorPriority" { c += RGB(repeating:M.luma(c)*(k-1)) } else { c *= k }
        }
      }
      if s.grainAmount > 0 {
        let cell = (1+s.grainSize/25)*s.pixelScale, fx = Float(x)/cell, fy = Float(absoluteY)/cell, rough = s.grainRoughness/100
        let n = M.noise(fx,fy,s.seed)*(1-rough)+M.noise(fx*2.3,fy*2.3,s.seed &+ 7)*rough, l = unit(M.luma(c))
        c += RGB(repeating:(n-0.5)*2*s.grainAmount/100*0.12*(0.4+2.4*l*(1-l)))
      }
      p[i] = c
    } }
  }
  struct HazeModel {
    let width: Int
    let height: Int
    let scale: Float
    let airlight: RGB
    let atmosphereLuminance: Float
    let atmosphereStrength: Float
    let surroundingColor: RGB
    let transmission: [Float]

    func corrected(_ pixel: RGB, x: Int, y: Int, amount: Float) -> RGB {
      let t = min(1, max(0.1, M.sample(transmission, width, height,
        (Float(x) + 0.5) / scale - 0.5, (Float(y) + 0.5) / scale - 0.5)))
      if amount > 0 { return removingHaze(from: pixel, transmission: t, strength: amount) }
      guard amount < 0 else { return pixel }

      // Negative Dehaze lifts low channel values toward the estimated airlight.
      // The response was fitted to owned reference charts using the same
      // transmission field as the positive correction.
      let strength = -amount
      let gain = exp(strength * (1.42 + 0.11 * strength + 0.48 * (1 - t)))
      let lift = 0.186 * strength * strength * strength
      let bounded = RGB(min(airlight.x, max(0, pixel.x)), min(airlight.y, max(0, pixel.y)),
        min(airlight.z, max(0, pixel.z)))
      let normalized = bounded / airlight
      let curve = gain * normalized / (1 + (gain - 1) * normalized)
      let adjusted = airlight * (curve + (1 - curve) * lift)
      return pixel + (adjusted - bounded)
    }

    private func removingHaze(from pixel: RGB, transmission: Float, strength: Float) -> RGB {
      let sample = RGB(unit(pixel.x), unit(pixel.y), unit(pixel.z))
      let luminance = M.luma(sample)
      let scattering = 1 / transmission - 1
      let highlightLimit = atmosphereLuminance + 0.68 * (1 - atmosphereLuminance)
      let tonalGain = strength * (0.67 + 0.29 * strength)
      let light = min(0, luminance - highlightLimit) * tonalGain * scattering * atmosphereStrength
        / (1 + 0.305 * scattering * luminance)

      // Separate the luminance response from the color of the local haze and the surrounding scene.
      let sampleColor = sample - RGB(repeating: luminance)
      let hazeColor = airlight - RGB(repeating: atmosphereLuminance)
      let color = (sampleColor * 1.386 - hazeColor * 1.152 - surroundingColor * 0.311)
        * (strength * scattering / (1 + 0.159 * scattering))

      // Preserve more of the direct scattering correction for channels that
      // are weak relative to the other channels, where chroma shifts are larger.
      let maximum = max(sample.x, sample.y, sample.z)
      let weight = RGB(unit(4 * strength * (maximum - sample.x)), unit(4 * strength * (maximum - sample.y)),
        unit(4 * strength * (maximum - sample.z)))
      let direct = (sample - airlight) * (strength * scattering)
      let attenuation = RGB(min(0, direct.x), min(0, direct.y), min(0, direct.z)) * (0.7 * strength * strength)
      return pixel + (RGB(repeating: light) + color) * (1 - weight) + (direct + attenuation) * weight
    }
  }

  /// A clipped rectangular minimum over the finite haze-model samples.
  static func hazeNeighborhoodMinimum(_ source: [Float], width: Int, height: Int,
    radius: Int) throws -> [Float] {
    func pass(_ input: [Float], lines: Int, length: Int, lineStep: Int,
      sampleStep: Int) throws -> [Float] {
      var output = input
      var candidates = [Int](repeating: 0, count: length)
      for line in 0..<lines {
        try Task.checkCancellation()
        let base = line * lineStep
        var head = 0
        var tail = 0
        var next = 0
        for center in 0..<length {
          let first = max(0, center - radius)
          let last = min(length - 1, center + radius)
          while head < tail && candidates[head] < first { head += 1 }
          while next <= last {
            let sample = input[base + next * sampleStep]
            // Keep the earliest equal sample, including ties between signed zeros.
            while head < tail && sample < input[base + candidates[tail - 1] * sampleStep] {
              tail -= 1
            }
            candidates[tail] = next
            tail += 1
            next += 1
          }
          output[base + center * sampleStep] = input[base + candidates[head] * sampleStep]
        }
      }
      return output
    }

    let horizontal = try pass(source, lines: height, length: width, lineStep: width, sampleStep: 1)
    return try pass(horizontal, lines: width, length: height, lineStep: 1, sampleStep: width)
  }

  static func estimateHaze(width w: Int, height h: Int, includeSurroundingColor: Bool,
    pixel: (Int) -> RGB) throws -> HazeModel {
    let scale = max(1,(max(w,h)+767)/768), sw = (w+scale-1)/scale, sh = (h+scale-1)/scale
    var small = [RGB](repeating:.zero,count:sw*sh)
    var sceneSum = SIMD3<Double>.zero
    var sceneWeight = 0.0
    for y in 0..<sh { try Task.checkCancellation(); for x in 0..<sw {
      var c = RGB.zero; var count: Float = 0
      for py in y*scale..<min(h,(y+1)*scale) { for px in x*scale..<min(w,(x+1)*scale) { let v = pixel(py*w+px); c += RGB(unit(v.x),unit(v.y),unit(v.z)); count += 1 } }
      let average = c / count
      small[y * sw + x] = average
      if includeSurroundingColor {
        let luminance = Double(M.luma(average))
        let weight = luminance * luminance
        sceneSum += SIMD3<Double>(average) * weight
        sceneWeight += weight
      }
    } }
    let r = max(max(sw,sh)/60,2)
    let dark = try hazeNeighborhoodMinimum(small.map { min($0.x,$0.y,$0.z) },
      width: sw, height: sh, radius: r)
    let count = max(1, small.count / 1000)
    let brightest = dark.indices.sorted { dark[$0] > dark[$1] }.prefix(count)
    var air = RGB.zero
    for i in brightest { air += small[i] }; air /= Float(count)
    for c in 0..<3 { air[c] = max(0.2,air[c]) }
    let normalized = try hazeNeighborhoodMinimum(
      small.map { let c = $0 / air; return min(c.x, c.y, c.z) }, width: sw, height: sh, radius: r)
    let trans = try M.guided(small.map(M.luma),normalized.map { 1-0.95*$0 },sw,sh,r*2,0.001)
    let atmosphere = M.luma(air)
    let scene = sceneWeight > 0 ? RGB(sceneSum / sceneWeight) : .zero
    let surroundingColor = scene - RGB(repeating: M.luma(scene))
    return HazeModel(width: sw, height: sh, scale: Float(scale), airlight: air,
      atmosphereLuminance: atmosphere, atmosphereStrength: pow(atmosphere, 1.88),
      surroundingColor: surroundingColor, transmission: trans)
  }

  static func dehaze(_ pixels: [RGB], _ w: Int, _ h: Int, _ amount: Float) throws -> [RGB] {
    let model = try estimateHaze(width: w, height: h, includeSurroundingColor: amount > 0,
      pixel: { pixels[$0] })
    var corrected = pixels
    for y in 0..<h {
      try Task.checkCancellation()
      for x in 0..<w {
        let i = y * w + x
        corrected[i] = model.corrected(pixels[i], x: x, y: y, amount: amount)
      }
    }
    return corrected
  }
}
