import Foundation

/// Nine-stage RGB development pipeline ported from the retained PhotoCraft Rust source.
public enum CameraRawEngine {
  typealias M = CameraRawMath
  typealias RGB = SIMD3<Float>
  public static let maximumRenderedDimension = 65_000
  public static let maximumRenderedPixels = 536_870_912

  package static func supportsLargeRenderedLayer(width: Int, height: Int) -> Bool {
    (1...maximumRenderedDimension).contains(width) && (1...maximumRenderedDimension).contains(height)
      && width <= maximumRenderedPixels / height
  }

  public static func develop(_ source: Surface, settings s: CameraRawSettings, maximumPixels: Int = RasterFilterEngine.maximumPixels) throws -> Surface {
    try develop(source, settings: s, localSharpness: nil, maximumPixels: maximumPixels)
  }

  static func develop(_ source: Surface, settings s: CameraRawSettings,
    localSharpness: CameraRawLocalSharpness?, maximumPixels: Int) throws -> Surface {
    try s.validate(); try Task.checkCancellation()
    guard (1...Surface.maxPixels).contains(maximumPixels), source.width <= maximumPixels/source.height else { throw CraftError.unsupported("Camera Raw exceeds its pixel budget.") }
    if s.isIdentity && localSharpness == nil { return source }
    if let masks = s.renderedMasks, masks.contains(where: { !$0.isIdentity }) {
      var global = s
      global.renderedMasks = nil
      let samples = try RenderedCameraRawMaskSamples(source,
        needsLuminance: masks.contains { !$0.isIdentity && $0.requiresLuminance },
        needsColor: masks.contains { !$0.isIdentity && $0.requiresColorSamples })
      return try RawLinearMaskRenderer.develop(source, masks: masks, luminance: samples.luminance,
        colorPlane: samples.color, maximumPixels: maximumPixels, renderedRGB: true, globalSettings: global)
    }
    if let lensBlur = s.lensBlur, lensBlur.amount > 0 {
      var unblurred = s
      unblurred.lensBlur = nil
      let developed = try develop(source, settings: unblurred, localSharpness: localSharpness, maximumPixels: maximumPixels)
      return try CameraRawLensBlur.render(developed, settings: lensBlur)
    }
    if source.width * source.height > Surface.maximumDensePixels {
      if localSharpness == nil, source.tileCount == 0, hasIndependentLightAdjustments(source, settings: s),
        s.temperature != 0 || s.tint != 0 || s.exposure != 0 {
        let sample = try source.reframedImplicitValue(width: 1, height: 1)
        let adjusted = try applyLightGains(sample, gains: lightGains(s))
        return try source.reframedImplicitValue(width: source.width, height: source.height,
          sample: adjusted.pixel(x: 0, y: 0), linear: false)
      }
      return try developPaged(source, settings: s, localSharpness: localSharpness)
    }
    return try developBand(source, settings: s, canvasHeight: source.height, top: 0, localSharpness: localSharpness)
  }

  private static func developBand(_ source: Surface, settings s: CameraRawSettings,
    canvasHeight: Int, top: Int, localSharpness: CameraRawLocalSharpness? = nil) throws -> Surface {
    let adjustsLightGains = s.temperature != 0 || s.tint != 0 || s.exposure != 0
    if localSharpness == nil, adjustsLightGains, hasIndependentLightAdjustments(source, settings: s) {
      return try applyLightGains(source, gains: lightGains(s))
    }
    if PhotoshopCalibrationRuntime.isCalibrated && source.colorEncoding == .sRGB {
      let w = source.width, h = source.height
      var pixels = [RGB](); pixels.reserveCapacity(w * h)
      for y in 0..<h {
        try Task.checkCancellation()
        for x in 0..<w {
          let p = source.pixel(x: x, y: y)
          guard p.isFinite, max(abs(p.r), abs(p.g), abs(p.b)) <= 1e6 else {
            throw CraftError.invalid("Camera Raw input exceeds its numeric range.")
          }
          pixels.append(p.rgb)
        }
      }
      try applyCalibratedProPhotoPV6(&pixels, width: w, height: h, canvasHeight: canvasHeight, top: top, settings: s)
      var colorOnly = s
      colorOnly.vibrance = 0
      colorOnly.saturation = 0
      try color(&pixels, colorOnly, w)
      if hasDetailAdjustments(s) || localSharpness != nil {
        try detail(&pixels, w, h, s, localSharpness: localSharpness)
      }
      var grainOnly = s
      grainOnly.vignetteAmount = 0
      return try finishBand(&pixels, source: source, settings: grainOnly, canvasHeight: canvasHeight, top: top)
    }
    var pixels = try prepareRGB(source, settings: s)
    if hasDetailAdjustments(s) || localSharpness != nil {
      try detail(&pixels, source.width, source.height, s, localSharpness: localSharpness)
    }
    return try finishBand(&pixels, source: source, settings: s, canvasHeight: canvasHeight, top: top)
  }

  static func exposedRGB(_ source: Surface, settings s: CameraRawSettings) throws -> [RGB] {
    let adjustsLightGains = s.temperature != 0 || s.tint != 0 || s.exposure != 0
    let w = source.width, h = source.height, n = w*h
    var pixels = [RGB](); pixels.reserveCapacity(n)
    for y in 0..<h { try Task.checkCancellation(); for x in 0..<w {
      let p = source.pixel(x:x,y:y)
      guard p.isFinite, max(abs(p.r),abs(p.g),abs(p.b)) <= 1e6 else { throw CraftError.invalid("Camera Raw input exceeds its numeric range.") }
      pixels.append(p.rgb)
    } }
    if adjustsLightGains {
      if PhotoshopCalibrationRuntime.isCalibrated {
        // Calibrated Adobe Camera Raw PV5/PV6 ProPhoto-linear Exposure & White Balance
        // with smooth filmic highlight shoulder & chromatic desaturation roll-off (matches Russet & PS 27.2.0).
        let tempN = s.temperature / 100
        let tintN = s.tint / 100
        var wb = tempN >= 0
          ? RGB(1 + 3.45 * tempN, 1 + 1.85 * tempN, max(0.2, 1 - 0.25 * tempN))
          : RGB(max(0.2, 1 + 0.35 * tempN), 1 - 0.90 * tempN, 1 - 3.20 * tempN)
        if tintN >= 0 {
          wb.x *= 1 + 0.55 * tintN
          wb.y *= max(0.2, 1 - 0.06 * tintN)
          wb.z *= 1 + 0.90 * tintN
        } else {
          wb.x *= max(0.2, 1 + 0.30 * tintN)
          wb.y *= 1 - 0.85 * tintN
          wb.z *= max(0.2, 1 + 0.40 * tintN)
        }
        for i in 0..<n {
          if i % w == 0 { try Task.checkCancellation() }
          var p = pixels[i]
          let lin = RGB(
            SRGBTransfer.linear(min(max(p.x, 0), 1)) * wb.x,
            SRGBTransfer.linear(min(max(p.y, 0), 1)) * wb.y,
            SRGBTransfer.linear(min(max(p.z, 0), 1)) * wb.z
          )
          if s.exposure > 0 {
            let evGain = pow(2, s.exposure * 1.10)
            let raw = lin * evGain
            let exSum = max(0, raw.x - 1) + max(0, raw.y - 1) + max(0, raw.z - 1)
            let lift = exSum * 0.055
            for c in 0..<3 {
              let v = raw[c]
              let rolled = v <= 0.48 ? v : 0.48 + 0.52 * (1 - exp(-(v - 0.48) / 0.66))
              p[c] = SRGBTransfer.encoded(min(max(rolled + lift * (1 - rolled), 0), 1))
            }
          } else if s.exposure < 0 {
            let evGain = pow(2, s.exposure * 1.18)
            let toe = 1 + min(-s.exposure, 2) * 0.06
            for c in 0..<3 {
              p[c] = SRGBTransfer.encoded(min(max(pow(max(0, lin[c] * evGain), toe), 0), 1))
            }
          } else {
            for c in 0..<3 {
              let v = lin[c]
              let rolled = v <= 0.48 ? v : 0.48 + 0.52 * (1 - exp(-(v - 0.48) / 0.62))
              p[c] = SRGBTransfer.encoded(min(max(rolled, 0), 1))
            }
          }
          pixels[i] = p
        }
      } else {
        let gains = lightGains(s)
        for i in 0..<n {
          if i%w == 0 { try Task.checkCancellation() }
          for c in 0..<3 { pixels[i][c] = adjustedLightSample(pixels[i][c], gain: gains[c]) }
        }
      }
    }
    return pixels
  }

  static func prepareRGB(_ source: Surface, settings s: CameraRawSettings) throws -> [RGB] {
    let w = source.width, h = source.height
    var pixels = try exposedRGB(source, settings: s)
    if s.dehaze != 0 { pixels = try dehaze(pixels, w, h, s.dehaze / 100) }
    try applyToneAndColor(&pixels, width: w, height: h, settings: s)
    return pixels
  }

  static func applyToneAndColor(_ pixels: inout [RGB], width w: Int, height h: Int, settings s: CameraRawSettings) throws {
    if usesBaseTone(s) {
      let luma = pixels.map { max(M.luma($0), 0) }, clipped = luma.map { min($0, 1) }
      let longSide = Float(max(w, h))
      let base = usesLocalLight(s)
        ? try M.guidedSelf(clipped, w, h, localLightRadius(longSide), 0.02) : clipped
      let clarity = s.clarity != 0
        ? try M.guidedSelf(clipped, w, h, localClarityRadius(longSide), 0.005) : clipped
      let texture = s.texture != 0 ? try M.gaussian(clipped, w, h, localTextureSigma(longSide, s)) : clipped
      for i in pixels.indices {
        if i % w == 0 { try Task.checkCancellation() }
        pixels[i] = tonedPixel(pixels[i], luma: luma[i], clipped: clipped[i], base: base[i],
          clarity: clarity[i], texture: texture[i], settings: s)
      }
    }
    try color(&pixels, s, w)
  }

  static func finishBand(_ pixels: inout [RGB], source: Surface, settings: CameraRawSettings,
    canvasHeight: Int, top: Int) throws -> Surface {
    let w = source.width, h = source.height
    try effects(&pixels, w, h, settings, canvasHeight: canvasHeight, top: top)
    var result = source
    for y in 0..<h { try Task.checkCancellation(); for x in 0..<w {
      let p = pixels[y*w+x], original = source.pixel(x:x,y:y)
      guard p.x.isFinite,p.y.isFinite,p.z.isFinite else { throw CraftError.invalid("Nonfinite Camera Raw result.") }
      if p.x.bitPattern == original.r.bitPattern && p.y.bitPattern == original.g.bitPattern
        && p.z.bitPattern == original.b.bitPattern { continue }
      result.setPixel(x:x,y:y,Pixel(p.x,p.y,p.z,original.a))
    } }
    return result
  }
  package static func developPaged(_ source: Surface, settings: CameraRawSettings) throws -> Surface {
    try developPaged(source, settings: settings, localSharpness: nil)
  }

  static func developPaged(_ source: Surface, settings: CameraRawSettings,
    localSharpness: CameraRawLocalSharpness?) throws -> Surface {
    if let lensBlur = settings.lensBlur, lensBlur.amount > 0 {
      var unblurred = settings
      unblurred.lensBlur = nil
      let developed = try developPaged(source, settings: unblurred, localSharpness: localSharpness)
      return try CameraRawLensBlur.render(developed, settings: lensBlur)
    }
    if hasDetailAdjustments(settings) || localSharpness != nil {
      return try developPagedDetail(source, settings: settings, localSharpness: localSharpness)
    }
    if usesSpatialPreparation(settings) { return try developPagedTone(source, settings: settings) }
    let paged = try Surface.PagedBuilder(width: source.width, height: source.height,
      depth: source.depth, fill: source.defaultPixel, colorEncoding: source.colorEncoding)
    let side = Surface.tileSide
    for y in stride(from: 0, to: source.height, by: side) {
      try Task.checkCancellation()
      let window = IntRect(x: 0, y: y, width: source.width, height: min(side, source.height - y))
      let band = try source.cropped(to: window)
      // The pointwise effects use absolute coordinates so their centers and
      // noise patterns agree across band boundaries.
      let developed = try developBand(band, settings: settings, canvasHeight: source.height, top: y)
      try paged.append(developed, atX: 0, atY: y)
    }
    return try paged.finish()
  }

  static func hasIndependentLightAdjustments(_ source: Surface, settings: CameraRawSettings) -> Bool {
    !PhotoshopCalibrationRuntime.isCalibrated && source.colorEncoding == .sRGB && source.depth != .f32 && usesOnlyLightGains(settings)
  }

  private static func usesOnlyLightGains(_ settings: CameraRawSettings) -> Bool {
    // Even a diagonal curve can apply a lookup and round or clamp its input.
    guard settings.pointCurve.isEmpty, settings.pointCurveRed.isEmpty,
      settings.pointCurveGreen.isEmpty, settings.pointCurveBlue.isEmpty else { return false }
    var remaining = settings
    remaining.temperature = 0
    remaining.tint = 0
    remaining.exposure = 0
    return remaining.isIdentity
  }

  private static func lightGains(_ settings: CameraRawSettings) -> RGB {
    var gains = RGB(1 + 0.35 * settings.temperature / 100, 1 - 0.25 * settings.tint / 100,
      1 - 0.35 * settings.temperature / 100)
    gains *= pow(2, settings.exposure) / M.luma(gains)
    return gains
  }

  private static func adjustedLightSample(_ sample: Float, gain: Float) -> Float {
    SRGBTransfer.encoded(max(0, SRGBTransfer.linear(sample) * gain))
  }

  struct LightAdjustment: Sendable {
    let gains: RGB
    let scale: Float
    let table: [RGB]

    init(gains: RGB, depth: PixelDepth, pixels: Int) throws {
      self.gains = gains
      let levels = depth == .u8 ? 255 : 65_535
      let scale = Float(levels)
      self.scale = scale
      var values: [RGB] = []
      if pixels >= 4 * (levels + 1) {
        values.reserveCapacity(levels + 1)
        for code in 0...levels {
          if code % 1024 == 0 { try Task.checkCancellation() }
          let sample = Float(code) / scale
          values.append(RGB(CameraRawEngine.adjustedLightSample(sample, gain: gains.x),
            CameraRawEngine.adjustedLightSample(sample, gain: gains.y), CameraRawEngine.adjustedLightSample(sample, gain: gains.z)))
        }
      }
      table = values
    }

    private func adjust(_ sample: Float, channel: Int) -> Float {
      if !table.isEmpty, (0...1).contains(sample) {
        let code = Int((sample * scale).rounded())
        // An old archive can retain floats outside the nominal integer grid.
        if (Float(code) / scale).bitPattern == sample.bitPattern { return table[code][channel] }
      }
      return CameraRawEngine.adjustedLightSample(sample, gain: gains[channel])
    }

    func applying(to pixel: Pixel) throws -> Pixel {
      guard pixel.isFinite, max(abs(pixel.r), abs(pixel.g), abs(pixel.b)) <= 1e6 else {
        throw CraftError.invalid("Camera Raw input exceeds its numeric range.")
      }
      return Pixel(adjust(pixel.r, channel: 0), adjust(pixel.g, channel: 1),
        adjust(pixel.b, channel: 2), pixel.a)
    }
  }

  static func prepareLightAdjustment(_ settings: CameraRawSettings, for source: Surface) throws -> LightAdjustment {
    try LightAdjustment(gains: lightGains(settings), depth: source.depth, pixels: source.width * source.height)
  }

  private static func applyLightGains(_ source: Surface, gains: RGB) throws -> Surface {
    let adjustment = try LightAdjustment(gains: gains, depth: source.depth, pixels: source.width * source.height)
    let region = IntRect(x: 0, y: 0, width: source.width, height: source.height)
    return try source.compositingPixels(in: region) { _, _, pixel in try adjustment.applying(to: pixel) }
  }

  static func color(_ p: inout [RGB],_ s: CameraRawSettings,_ w: Int) throws {
    let master = M.curve(s.pointCurve), channels = [M.curve(s.pointCurveRed),M.curve(s.pointCurveGreen),M.curve(s.pointCurveBlue)]
    let splits = [Float(0)] + s.curveSplits.map { $0/100 } + [1]
    let amounts = [s.curveShadows,s.curveDarks,s.curveLights,s.curveHighlights]
    var parametric = (0..<1024).map { Float($0)/1023 }
    for i in parametric.indices {
      let x = parametric[i]; var v = x
      for j in 0..<4 { let center = (splits[j]+splits[j+1])/2, width = max(0.1,splits[j+1]-splits[j]), d = (x-center)/width
        v += amounts[j]/100*0.25*exp(-d*d*2)*x*(1-x)*4
      }
      parametric[i] = max(i > 0 ? parametric[i-1] : 0,unit(v))
    }
    let hasCurves = amounts.contains { $0 != 0 } || [s.pointCurve,s.pointCurveRed,s.pointCurveGreen,s.pointCurveBlue].contains { !$0.isEmpty }
    let mixer = [s.hslHue,s.hslSat,s.hslLum].joined().contains { $0 != 0 }
    let centers: [Float] = [0,30,60,120,180,240,270,300,360]
    let wheels = [s.gradeShadows,s.gradeMidtones,s.gradeHighlights,s.gradeGlobal]
    let grading = wheels.contains { $0.sat != 0 || $0.lum != 0 }
    let tints = wheels.map { v -> RGB in let c = M.rgb(v.hue,1,1); return (c-RGB(repeating:M.luma(c)))*(v.sat/100*0.3) }
    for i in p.indices {
      if i%w == 0 { try Task.checkCancellation() }
      var c = p[i]
      if s.vibrance != 0 || s.saturation != 0 {
        let hsv = M.hsv(c), l = M.luma(c), skin = max(0,1-abs(hsv.x-25)/25)*0.5
        let k = max(0,1+s.saturation/100+s.vibrance/100*(1-hsv.y)*(1-skin))
        c = RGB(repeating:l)+(c-RGB(repeating:l))*k
      }
      if hasCurves { for j in 0..<3 { c[j] = M.lut(channels[j],M.lut(master,M.lut(parametric,c[j]))) } }
      if mixer {
        let hsv = M.hsv(c), j = min(7,(0..<8).first { hsv.x < centers[$0+1] } ?? 7), k = (j+1)%8
        let t = (hsv.x-centers[j])/(centers[j+1]-centers[j])
        let dh = s.hslHue[j]*(1-t)+s.hslHue[k]*t, ds = s.hslSat[j]*(1-t)+s.hslSat[k]*t, dl = s.hslLum[j]*(1-t)+s.hslLum[k]*t
        var adjusted = M.rgb(hsv.x+dh/100*30,unit(hsv.y*(1+ds/100)),hsv.z)
        let l = M.luma(adjusted); if l > 1e-6 { adjusted *= M.luma(c)/l }
        c = adjusted*pow(2,dl/100*hsv.y)
      }
      if grading {
        let l = unit(M.luma(c)), blend = 0.15+s.gradeBlending/100*0.35, bal = s.gradeBalance/100*0.25
        let sh = 1-M.smooth(0,0.5+bal+blend,l), hi = M.smooth(0.5+bal-blend,1,l)
        let masks = [sh,max(0,1-sh-hi),hi,1]
        for j in 0..<4 { c += tints[j]*masks[j]; c *= pow(2,masks[j]*wheels[j].lum/100*0.6) }
      }
      p[i] = c
    }
  }
}

/// Samples from the rendered layer before Camera Raw changes its colors.
package struct RenderedCameraRawMaskSamples: Sendable {
  package let luminance: CameraRawScalarPlane?
  package let color: RawColorSamplePlane?

  package init(_ source: Surface, needsLuminance: Bool, needsColor: Bool) throws {
    let width = source.width
    let height = source.height
    if needsLuminance {
      luminance = try CameraRawScalarPlane(width: width, height: height, filling: { offset, output in
        for i in output.indices {
          let pixel = offset + i
          if pixel % width == 0 { try Task.checkCancellation() }
          let rgb = source.linearPixel(x: pixel % width, y: pixel / width).rgb
          output[i] = min(1, max(0, CameraRawMath.luma(rgb)))
        }
      })
    } else { luminance = nil }
    if needsColor {
      let plane = try CameraRawScalarPlane(width: width * 3, height: height, filling: { offset, output in
        var previousPixel = -1
        var color = SIMD3<Float>.zero
        for i in output.indices {
          let (pixel, channel) = (offset + i).quotientAndRemainder(dividingBy: 3)
          if pixel != previousPixel {
            if pixel % width == 0 { try Task.checkCancellation() }
            let rgb = source.linearPixel(x: pixel % width, y: pixel / width).rgb
            color = RawColorSamplePlane.perceptualColor(red: rgb.x, green: rgb.y, blue: rgb.z)
            previousPixel = pixel
          }
          output[i] = color[channel]
        }
      })
      color = try RawColorSamplePlane(samples: plane)
    } else { color = nil }
  }
}
