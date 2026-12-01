import PhotoCraftCore

/// Compiles the tone ranges once per layer, then modifies only the requested
/// region of its backdrop. Integer documents use Photoshop's working grid.
struct BlendIfRenderer {
  private struct Rule {
    let channel: BlendIfChannel
    let range: BlendIfRange
    let endpoints: SIMD4<Int>

    init(channel: BlendIfChannel, range: BlendIfRange, maximum: Int) {
      self.channel = channel
      self.range = range
      func working(_ byte: UInt8) -> Int { (Int(byte) * maximum + 127) / 255 }
      endpoints = SIMD4(working(range.blackStart), working(range.blackEnd),
        working(range.whiteStart), working(range.whiteEnd))
    }

    func integerCoverage(_ value: Int, maximum: Int) -> Int {
      let e = endpoints
      guard value >= e.x && value <= e.w else { return 0 }
      if value < e.y { return (value - e.x + 1) * maximum / (e.y - e.x + 1) }
      if value > e.z { return (e.w - value + 1) * maximum / (e.w - e.z + 1) }
      return maximum
    }

    func floatCoverage(_ value: Float) -> Float {
      let reciprocal: Float = 1 / 255
      let blackOuter = Float(range.blackStart) * reciprocal
      let blackInner = Float(range.blackEnd) * reciprocal
      let whiteInner = Float(range.whiteStart) * reciprocal
      let whiteOuter = Float(range.whiteEnd) * reciprocal
      // Split thresholds include one working-grid step on the outside.
      // Subtracting the expanded endpoint preserves the stored Float32 words.
      let step: Float = 1 / 32_768
      if value < blackInner {
        guard blackOuter < blackInner else { return 0 }
        let start = blackOuter - step
        return unit((value - start) / (blackInner - start))
      }
      if value > whiteInner {
        guard whiteOuter > whiteInner else { return 0 }
        let end = whiteOuter + step
        return unit((end - value) / (end - whiteInner))
      }
      return 1
    }
  }

  private let foreground: [Rule]
  private let underlying: [Rule]
  private let depth: PixelDepth
  private let maximum: Int
  private let opacity: Float
  private let fill: Float
  private let opacityWork: Int
  private let fillWork: Int
  private let opaqueFloatBackdrop: Bool
  private let normalFloatOpacity: Float
  private let normalFloatFill: Float
  private let normalFloatCombinedOpacity: Float

  init(_ settings: BlendIfSettings, depth: PixelDepth, opacity: Float, fill: Float,
    opaqueFloatBackdrop: Bool = false
  ) {
    self.opaqueFloatBackdrop = opaqueFloatBackdrop
    normalFloatOpacity = RGB32NormalRenderer.expandedOpacity(opacity, opaque: opaqueFloatBackdrop && fill == 1)
    normalFloatFill = RGB32NormalRenderer.expandedOpacity(fill, opaque: false)
    let opacityByte = (opacity * 255).rounded()
    let fillByte = (fill * 255).rounded()
    if opacity == opacityByte / 255, fill == fillByte / 255 {
      // Photoshop stores the product on the byte grid before extending a
      // source-only range to floating-point coverage.
      normalFloatCombinedOpacity = ((opacityByte * fillByte + 127) / 255).rounded(.down) * (1 / 255)
    } else {
      normalFloatCombinedOpacity = opacity * fill
    }
    self.depth = depth
    maximum = depth == .u8 ? 255 : 32_768
    let maximum = maximum
    func rules(_ range: KeyPath<BlendIfBand, BlendIfRange>) -> [Rule] {
      BlendIfChannel.allCases.compactMap { channel in
        let value = settings[channel][keyPath: range]
        return value == .full ? nil : Rule(channel: channel, range: value, maximum: maximum)
      }
    }
    foreground = rules(\.thisLayer)
    underlying = rules(\.underlyingLayer)
    self.opacity = opacity
    self.fill = fill
    opacityWork = NormalLayerComposite.clippingOpacity(opacity, depth: depth)
    fillWork = NormalLayerComposite.clippingOpacity(fill, depth: depth)
  }

  private func fraction(_ value: Int, _ weight: Int) -> Int {
    (value * weight + maximum / 2) / maximum
  }

  private func integerCoverage(_ pixel: Pixel, rules: [Rule]) -> Int {
    guard !rules.isEmpty else { return maximum }
    let r = NormalLayerComposite.working(pixel.r, depth: depth)
    let g = NormalLayerComposite.working(pixel.g, depth: depth)
    let b = NormalLayerComposite.working(pixel.b, depth: depth)
    return rules.reduce(maximum) { coverage, rule in
      let value = switch rule.channel {
      case .gray: (r * 9_830 + g * 19_334 + b * 3_604 + 16_384) >> 15
      case .red: r
      case .green: g
      case .blue: b
      }
      return fraction(coverage, rule.integerCoverage(value, maximum: maximum))
    }
  }

  private func floatCoverage(_ pixel: Pixel, rules: [Rule]) -> Float {
    rules.reduce(1) { coverage, rule in
      let value = switch rule.channel {
      case .gray:
        // The green product is rounded before fusing red and then blue.
        (pixel.g * Float(0.59)).addingProduct(pixel.r, 0.3).addingProduct(pixel.b, 0.11)
      case .red: pixel.r
      case .green: pixel.g
      case .blue: pixel.b
      }
      return coverage * rule.floatCoverage(unit(value))
    }
  }

  func composite(_ source: Pixel, over backdrop: Pixel, mode: BlendMode, x: Int, y: Int,
    includesTransparentSource: Bool = false
  ) -> Pixel? {
    if depth == .f32 {
      // A transparent sample inside the raster can still pass through the
      // underlying interpolation. Uncovered canvas must leave the base alone.
      guard source.a > 0 || (includesTransparentSource && mode == .normal && !underlying.isEmpty) else {
        return nil
      }
      return compositeFloat(source, over: backdrop, mode: mode, x: x, y: y)
    }
    guard source.a > 0 else { return nil }
    let sourceWeight = integerCoverage(source, rules: foreground)
    let baseAlpha = NormalLayerComposite.working(backdrop.a, depth: depth)
    let baseWeight = baseAlpha == 0 ? maximum : integerCoverage(backdrop, rules: underlying)
    let filled = fraction(NormalLayerComposite.working(source.a, depth: depth), fillWork)
    let sourceAlpha = fraction(filled, sourceWeight)
    if mode == .normal, !foreground.isEmpty, !underlying.isEmpty {
      // With both ranges present, the source gate produces a full-opacity
      // intermediate. The underlying gate and layer opacity interpolate
      // its premultiplied color and coverage back toward the backdrop.
      let weight = opacityWork - fraction(fraction(opacityWork, maximum - baseWeight), baseAlpha)
      guard sourceAlpha > 0, weight > 0 else { return nil }
      let intermediate = NormalLayerComposite.integerComposite(backdrop: backdrop, source: source,
        sourceAlpha: sourceAlpha, depth: depth)
      return NormalLayerComposite.attenuatePassThrough(before: backdrop, after: intermediate,
        opacity: weight, depth: depth)
    }
    let alpha = fraction(sourceAlpha, opacityWork)
    func blend(_ coverage: Int) -> Pixel {
      if mode == .normal {
        return NormalLayerComposite.integerComposite(backdrop: backdrop, source: source,
          sourceAlpha: coverage, depth: depth)
      }
      var pixel = source
      pixel.a = NormalLayerComposite.normalized(coverage, depth: depth)
      return mode.composite(backdrop: backdrop, source: pixel, x: x, y: y)
    }
    if baseAlpha == maximum, baseWeight != maximum {
      guard alpha > 0 && baseWeight > 0 else { return nil }
      // The two applications round separately on an opaque backdrop.
      return NormalLayerComposite.integerComposite(backdrop: backdrop, source: blend(alpha),
        sourceAlpha: baseWeight, depth: depth)
    }
    let visible = alpha - fraction(fraction(alpha, maximum - baseWeight), baseAlpha)
    return visible > 0 ? blend(visible) : nil
  }

  /// An adjustment gets its foreground tones from the fully evaluated color.
  /// Apply the resulting color to the existing coverage without painting alpha.
  func adjust(_ edited: Pixel, over before: Pixel, mode: BlendMode, mask: Float) -> Pixel? {
    guard before.a > 0, mask > 0 else { return nil }
    let target = mode == .normal ? edited.rgb : mode.rgb(before.rgb, edited.rgb)
    if depth == .f32 {
      let source = floatCoverage(edited, rules: foreground)
      let destination = floatCoverage(before, rules: underlying)
      let coverage = source * opacity * fill * mask * (1 - (1 - destination) * unit(before.a))
      guard coverage > 0 else { return nil }
      let rgb = before.rgb + (target - before.rgb) * coverage
      return Pixel(rgb.x, rgb.y, rgb.z, before.a)
    }
    let source = integerCoverage(edited, rules: foreground)
    let destination = integerCoverage(before, rules: underlying)
    let alpha = NormalLayerComposite.working(before.a, depth: depth)
    let maskWeight = NormalLayerComposite.working(mask, depth: depth)
    let amount = fraction(fraction(opacityWork, fillWork), maskWeight)
    let gatedAmount = amount - fraction(fraction(amount, maximum - destination), alpha)
    guard alpha > 0, source > 0, gatedAmount > 0 else { return nil }
    // The underlying gate rounds the covered part of the backdrop alpha.
    // Use that coverage to recover the straight-color weight, while leaving
    // the original alpha intact on an adjustment layer.
    let coveredAlpha = fraction(alpha, gatedAmount)
    let underlyingWeight = (coveredAlpha * maximum + alpha / 2) / alpha
    func mixed(_ b: Int, _ value: Int, _ coverage: Int) -> Int {
      (b * (maximum - coverage) + value * coverage + maximum / 2) / maximum
    }
    func channel(_ old: Float, _ new: Float) -> Float {
      let b = NormalLayerComposite.working(old, depth: depth)
      let color = NormalLayerComposite.working(new, depth: depth)
      let value = underlying.isEmpty
        ? mixed(b, color, fraction(source, amount))
        : mixed(b, mixed(b, color, source), underlyingWeight)
      return NormalLayerComposite.normalized(value, depth: depth)
    }
    return Pixel(channel(before.r, target.x), channel(before.g, target.y),
      channel(before.b, target.z), before.a)
  }

  private func compositeFloat(_ source: Pixel, over backdrop: Pixel, mode: BlendMode, x: Int, y: Int) -> Pixel? {
    let filledAlpha = unit(source.a) * fill
    let sourceWeight = floatCoverage(source, rules: foreground)
    let baseWeight = backdrop.a == 0 ? 1 : floatCoverage(backdrop, rules: underlying)
    if mode == .normal {
      return compositeFloatNormal(source, over: backdrop,
        sourceWeight: sourceWeight, baseWeight: baseWeight)
    }
    var pixel = source
    let alpha = filledAlpha * sourceWeight * opacity
    func blend(_ sample: Pixel, mode: BlendMode) -> Pixel {
      if mode == .normal { return NormalLayerComposite.composite(backdrop: backdrop, source: sample, depth: .f32) }
      return mode.composite(backdrop: backdrop, source: sample, x: x, y: y)
    }
    if backdrop.a == 1, baseWeight != 1 {
      guard alpha > 0 && baseWeight > 0 else { return nil }
      pixel.a = alpha
      var intermediate = blend(pixel, mode: mode)
      intermediate.a = baseWeight
      return blend(intermediate, mode: .normal)
    }
    pixel.a = alpha - alpha * (1 - baseWeight) * unit(backdrop.a)
    return pixel.a > 0 ? blend(pixel, mode: mode) : nil
  }

  private func compositeFloatNormal(_ source: Pixel, over backdrop: Pixel,
    sourceWeight: Float, baseWeight: Float
  ) -> Pixel? {
    func mix(_ before: Pixel, _ after: Pixel, weight: Float, alpha: Float) -> Pixel {
      Pixel(before.r.addingProduct(after.r - before.r, weight),
        before.g.addingProduct(after.g - before.g, weight),
        before.b.addingProduct(after.b - before.b, weight), alpha)
    }
    func firstComposite(_ coverage: Float) -> Pixel {
      guard coverage > 0 else { return backdrop }
      if opaqueFloatBackdrop { return mix(backdrop, source, weight: coverage, alpha: 1) }
      var sample = source
      sample.a = coverage
      return NormalLayerComposite.composite(backdrop: backdrop, source: sample, depth: .f32)
    }
    if underlying.isEmpty {
      let coverage = (unit(source.a) * normalFloatCombinedOpacity) * sourceWeight
      return coverage > 0 ? firstComposite(coverage) : nil
    }

    // The source range establishes the intermediate. The underlying range
    // and layer opacity weight its coverage against the original backdrop.
    let intermediate = firstComposite((unit(source.a) * normalFloatFill) * sourceWeight)
    let baseAlpha = unit(backdrop.a)
    let opacity = normalFloatOpacity
    let weight = opaqueFloatBackdrop && fill == 1
      ? opacity * baseWeight : opacity - (opacity * (1 - baseWeight)) * baseAlpha
    let intermediateAlpha = intermediate.a * weight
    let resultingAlpha = intermediateAlpha.addingProduct(baseAlpha, 1 - weight)
    guard resultingAlpha > 0 else { return nil }
    return mix(backdrop, intermediate, weight: unit(intermediateAlpha / resultingAlpha),
      alpha: resultingAlpha)
  }
}
