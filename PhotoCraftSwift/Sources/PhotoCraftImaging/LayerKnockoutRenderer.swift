import PhotoCraftCore

/// Samples above a Pass Through entrance retain the enclosing Deep boundary.
/// An isolated group starts a fresh boundary for both knockout modes.
struct KnockoutScope {
  let deep: Surface?
  let shallow: Surface?
  let deepOpaque: Bool
  let shallowOpaque: Bool
  let backdropOpaque: Bool
  let startsEmpty: Bool

  static let isolated = Self(deep: nil, shallow: nil, deepOpaque: false, shallowOpaque: false,
    backdropOpaque: false, startsEmpty: true)

  static func root(_ document: CraftDocument) -> Self {
    let background = document.layers.first { $0.isBackground && $0.visible }
    let pixels: Surface?
    if let background, case .raster(let source) = background.content { pixels = source }
    else { pixels = nil }
    return Self(deep: pixels, shallow: pixels, deepOpaque: pixels != nil, shallowOpaque: pixels != nil,
      backdropOpaque: false, startsEmpty: true)
  }

  func entering(_ backdrop: Surface, opaque: Bool, empty: Bool) -> Self {
    Self(deep: deep, shallow: backdrop, deepOpaque: deepOpaque, shallowOpaque: opaque,
      backdropOpaque: opaque, startsEmpty: empty)
  }

  func current(opaque: Bool, empty: Bool) -> Self {
    Self(deep: deep, shallow: shallow, deepOpaque: deepOpaque, shallowOpaque: shallowOpaque,
      backdropOpaque: opaque, startsEmpty: empty)
  }

  func target(for mode: LayerKnockout) -> (surface: Surface?, opaque: Bool) {
    mode == .shallow ? (shallow, shallowOpaque) : (deep, deepOpaque)
  }
}

/// Paint the knockout target at Fill Opacity, then replace the premultiplied
/// input by the source coverage and overall layer opacity.
struct LayerKnockoutRenderer {
  let depth: PixelDepth

  static func blendIf(for layer: Layer, style: LayerStyle, depth: PixelDepth) -> BlendIfRenderer? {
    guard layer.blendMode == .normal,
      let settings = style.blendIf, !settings.isDefault else { return nil }
    return BlendIfRenderer(settings, depth: depth, opacity: layer.opacity, fill: style.fillOpacity)
  }

  func normal(_ before: Pixel, _ source: Pixel, opacity: Float, opaque: Bool, seeded: Bool) throws -> Pixel? {
    if depth == .f32 {
      let a = unit(source.a) * RGB32NormalRenderer.expandedOpacity(opacity, opaque: opaque)
      let top = Pixel(source.r, source.g, source.b, a)
      if !seeded { return top }
      if a == 0 { return nil }
      return try RGB32NormalRenderer.blend(before, top, opaque: opaque, arithmetic: .fused)
    }
    let coverage = NormalLayerComposite.clippingAlpha(source.a,
      opacity: NormalLayerComposite.clippingOpacity(opacity, depth: depth), depth: depth)
    guard coverage > 0 else { return nil }
    return NormalLayerComposite.integerComposite(backdrop: before, source: source, sourceAlpha: coverage, depth: depth)
  }

  func knockout(before: Pixel, source: Pixel, target revealed: Pixel?, blendMode: BlendMode, opacity: Float, fill: Float,
    targetOpaque: Bool
  ) throws -> Pixel? {
    guard source.a > 0, opacity > 0 else { return nil }
    let target = revealed ?? RGB32NormalRenderer.transparentWhite
    if depth == .f32 {
      let weight = unit(source.a) * RGB32NormalRenderer.expandedOpacity(opacity, opaque: false)
      let painted = try paintFloat(target: target, source: source, blendMode: blendMode,
        fill: fill, targetOpaque: targetOpaque, hasRevealedColor: revealed != nil)
      let right: Float
      let alpha: Float
      if fill == 1 && blendMode != .normal && !targetOpaque {
        right = weight
        alpha = (before.a + weight).addingProduct(-before.a, weight)
      } else {
        right = painted.a * weight
        alpha = right.addingProduct(before.a, 1 - weight)
      }
      guard alpha > 0 else { return RGB32NormalRenderer.transparentWhite }
      let result: Pixel
      // Full Fill still runs the final interpolation, even at unit coverage.
      if weight == 1, fill > 0, fill < 1 {
        result = painted
      } else {
        let ratio = unit(right / alpha)
        result = Pixel(before.r.addingProduct(painted.r - before.r, ratio),
          before.g.addingProduct(painted.g - before.g, ratio),
          before.b.addingProduct(painted.b - before.b, ratio), alpha)
      }
      guard result.isFinite else { throw CraftError.invalid("Knockout blend exceeds the floating-point range.") }
      return result
    }
    let weight = NormalLayerComposite.clippingAlpha(source.a,
      opacity: NormalLayerComposite.clippingOpacity(opacity, depth: depth), depth: depth)
    let fill = NormalLayerComposite.clippingOpacity(fill, depth: depth)
    let painted = try paintInteger(target: target, source: source, blendMode: blendMode, fill: fill)
    if depth == .u16 && blendMode != .normal && fill == 32_768 {
      // The full-Fill blend path subtracts the rounded overlap. This changes
      // the output alpha at exact half ties on the RGB16 grid.
      return NormalLayerComposite.integerComposite(backdrop: before, source: painted, sourceAlpha: weight, depth: depth)
    }
    return NormalLayerComposite.attenuatePassThrough(before: before, after: painted, opacity: weight, depth: depth)
  }

  private func paintInteger(target: Pixel, source: Pixel, blendMode: BlendMode, fill: Int) throws -> Pixel {
    guard blendMode != .normal, target.a > 0, fill > 0 else {
      return NormalLayerComposite.integerComposite(backdrop: target, source: source, sourceAlpha: fill, depth: depth)
    }
    let blend = IntegerKnockoutBlend(depth: depth, fill: fill)
    let maximum = blend.maximum
    let targetAlpha = NormalLayerComposite.working(target.a, depth: depth)
    let overlap = blend.rounded(targetAlpha * fill)
    let sourceOnly = fill - overlap
    let alpha = targetAlpha + sourceOnly
    guard alpha > 0 else { return RGB32NormalRenderer.transparentWhite }
    let uncoveredWeight = min(maximum, (sourceOnly * maximum + alpha / 2) / alpha)
    let b = SIMD3<Int>(NormalLayerComposite.working(target.r, depth: depth),
      NormalLayerComposite.working(target.g, depth: depth), NormalLayerComposite.working(target.b, depth: depth))
    let s = SIMD3<Int>(NormalLayerComposite.working(source.r, depth: depth),
      NormalLayerComposite.working(source.g, depth: depth), NormalLayerComposite.working(source.b, depth: depth))
    let opaque: SIMD3<Int>
    if blendMode == .darkerColor || blendMode == .lighterColor {
      let base = NormalLayerComposite.workingLuma(b.x, b.y, b.z)
      let top = NormalLayerComposite.workingLuma(s.x, s.y, s.z)
      let sourceWins = blendMode == .darkerColor ? top < base : top > base
      opaque = sourceWins ? SIMD3(blend.mixed(b.x, s.x, weight: fill),
        blend.mixed(b.y, s.y, weight: fill), blend.mixed(b.z, s.z, weight: fill)) : b
    } else {
      opaque = try SIMD3(blend.opaque(blendMode, background: b.x, source: s.x),
        blend.opaque(blendMode, background: b.y, source: s.y), blend.opaque(blendMode, background: b.z, source: s.z))
    }
    func channel(_ covered: Int, _ uncovered: Int) -> Float {
      let mixed = blend.mixed(covered, uncovered, weight: uncoveredWeight)
      return NormalLayerComposite.normalized(mixed, depth: depth)
    }
    return Pixel(channel(opaque.x, s.x), channel(opaque.y, s.y), channel(opaque.z, s.z),
      NormalLayerComposite.normalized(alpha, depth: depth))
  }

  private func paintFloat(target: Pixel, source: Pixel, blendMode: BlendMode, fill: Float,
    targetOpaque: Bool, hasRevealedColor: Bool
  ) throws -> Pixel {
    let coverage = RGB32NormalRenderer.expandedOpacity(fill, opaque: targetOpaque)
    guard coverage > 0 else { return target }
    if target.a == 0 && !hasRevealedColor {
      return Pixel(source.r, source.g, source.b, coverage)
    }
    if blendMode == .normal {
      if targetOpaque {
        let keep = 1 - coverage
        return Pixel((target.r * keep).addingProduct(source.r, coverage),
          (target.g * keep).addingProduct(source.g, coverage),
          (target.b * keep).addingProduct(source.b, coverage), 1)
      }
      return try RGB32NormalRenderer.blend(target, Pixel(source.r, source.g, source.b, coverage),
        opaque: false, arithmetic: .fused)
    }
    let opaqueFill = RGB32NormalRenderer.expandedOpacity(fill, opaque: true)
    let alpha: Float = targetOpaque ? 1 : (target.a + coverage).addingProduct(-target.a, coverage)
    // At full Fill the uncovered fraction comes directly from the target mask.
    let uncoveredWeight = fill == 1 ? 1 - target.a : unit((alpha - target.a) / alpha)
    if blendMode == .darkerColor || blendMode == .lighterColor {
      let base = NormalLayerComposite.workingLuma(target)
      let top = NormalLayerComposite.workingLuma(source)
      let sourceWins = blendMode == .darkerColor ? top < base : top > base
      let wholeColorFill = RGB32NormalRenderer.expandedOpacity(fill, opaque: false)
      func wholeColorChannel(_ b: Float, _ s: Float) -> Float {
        // The product rounds independently on this blend path.
        let opaque = sourceWins ? b + (s - b) * wholeColorFill : b
        return opaque.addingProduct(s - opaque, uncoveredWeight)
      }
      return Pixel(wholeColorChannel(target.r, source.r), wholeColorChannel(target.g, source.g),
        wholeColorChannel(target.b, source.b), alpha)
    }
    func channel(_ b: Float, _ s: Float) throws -> Float {
      let opaque: Float
      switch blendMode {
      case .darken:
        opaque = (b * (1 - opaqueFill)).addingProduct(min(b, s), opaqueFill)
      case .multiply:
        opaque = b * (1 - opaqueFill).addingProduct(s, opaqueFill)
      case .lighten:
        opaque = (b * (1 - opaqueFill)).addingProduct(max(b, s), opaqueFill)
      case .linearDodge:
        opaque = b.addingProduct(s, opaqueFill)
      case .difference:
        opaque = (b * (1 - opaqueFill)).addingProduct(abs(b - s), opaqueFill)
      case .subtract:
        opaque = (b * (1 - opaqueFill)).addingProduct(b - s, opaqueFill)
      default:
        throw CraftError.unsupported("Unsupported RGB32 Knockout blend mode.")
      }
      return opaque.addingProduct(s - opaque, uncoveredWeight)
    }
    return try Pixel(channel(target.r, source.r), channel(target.g, source.g), channel(target.b, source.b), alpha)
  }
}

/// Work on the PSD sample grid before applying the revealed layer's coverage.
/// Fill changes the input to certain modes instead of interpolating their output.
private struct IntegerKnockoutBlend {
  let depth: PixelDepth
  let fill: Int

  var maximum: Int { depth == .u8 ? 255 : 32_768 }

  func rounded(_ numerator: Int) -> Int {
    (numerator + maximum / 2) / maximum
  }

  func mixed(_ first: Int, _ second: Int, weight: Int) -> Int {
    rounded(first * (maximum - weight) + second * weight)
  }

  private func burned(_ background: Int, amount: Int) -> Int {
    let divisor = maximum - amount
    guard divisor > 0 else { return background == maximum ? maximum : 0 }
    if depth == .u16 {
      let numerator = (background - amount) * maximum
      return max(0, (numerator + divisor / 2) / divisor)
    }
    let complement = ((maximum - background) * maximum + divisor / 2) / divisor
    return maximum - min(maximum, complement)
  }

  private func dodged(_ background: Int, amount: Int, tiesUp: Bool = true) -> Int {
    let divisor = maximum - amount
    guard divisor > 0 else { return maximum }
    let bias = (divisor - (tiesUp ? 0 : 1)) / 2
    return min(maximum, (background * maximum + bias) / divisor)
  }

  func opaque(_ mode: BlendMode, background b: Int, source s: Int) throws -> Int {
    let midpoint = (maximum + 1) / 2
    let blended: Int
    switch mode {
    case .darken:
      blended = min(b, s)
    case .multiply:
      blended = rounded(b * s)
    case .colorBurn:
      return burned(b, amount: rounded((maximum - s) * fill))
    case .linearBurn:
      return max(0, b - rounded((maximum - s) * fill))
    case .lighten:
      blended = max(b, s)
    case .screen:
      blended = maximum - rounded((maximum - b) * (maximum - s))
    case .colorDodge:
      return dodged(b, amount: rounded(s * fill))
    case .linearDodge:
      return min(maximum, b + rounded(s * fill))
    case .overlay:
      blended = b * 2 <= maximum ? rounded(2 * b * s)
        : maximum - rounded(2 * (maximum - b) * (maximum - s))
    case .hardLight:
      blended = s < midpoint ? rounded(2 * b * s) : mixed(b, maximum, weight: 2 * (s - midpoint))
    case .vividLight where depth == .u16:
      if s < midpoint { return burned(b, amount: rounded((maximum - 2 * s) * fill)) }
      return dodged(b, amount: rounded(2 * (s - midpoint) * fill), tiesUp: false)
    case .linearLight where depth == .u16:
      if s < midpoint { return max(0, b - rounded((maximum - 2 * s) * fill)) }
      return min(maximum, b + rounded(2 * (s - midpoint) * fill))
    case .pinLight where depth == .u16:
      blended = s < midpoint ? min(b, 2 * s) : max(b, 2 * (s - midpoint))
    case .difference where depth == .u8:
      return abs(b - rounded(s * fill))
    case .difference:
      blended = abs(b - s)
    case .exclusion where depth == .u8:
      blended = b + s - 2 * rounded(b * s)
    case .subtract:
      blended = max(0, b - s)
    case .divide:
      if s == 0 { blended = b == 0 ? 0 : maximum }
      else { blended = min(maximum, (b * maximum + s / 2) / s) }
    default:
      throw CraftError.unsupported("Unsupported integer Knockout blend mode.")
    }
    return mixed(b, blended, weight: fill)
  }
}

extension Renderer {
  struct KnockoutRasterInput {
    let pixels: Surface
    let x: Int
    let y: Int

    func contains(_ x: Int, _ y: Int) -> Bool {
      x >= self.x && y >= self.y && x - self.x < pixels.width && y - self.y < pixels.height
    }

    func sample(_ x: Int, _ y: Int, linear: Bool) -> Pixel {
      linear ? pixels.linearPixel(x: x - self.x, y: y - self.y) : pixels.pixel(x: x - self.x, y: y - self.y)
    }

    func isOpaque(in document: CraftDocument) throws -> Bool {
      guard x <= 0, y <= 0, pixels.width + x >= document.width,
        pixels.height + y >= document.height else { return false }
      return try pixels.isOpaque()
    }
  }

  static func knockoutRasterInput(_ layer: Layer, in document: CraftDocument,
    cache: GroupRenderCache
  ) throws -> KnockoutRasterInput {
    if case .raster(let pixels) = layer.content, layer.mask == nil, layer.vectorMask == nil,
      let origin = layer.coordinateTransform.integralTranslation
    {
      return KnockoutRasterInput(pixels: pixels, x: origin.x, y: origin.y)
    }
    var plain = layer
    plain.style = nil
    let pixels = try isolatedContent(plain, in: document, cache: cache,
      promotesRGB16Opacity: layer.style?.knockout != nil && layer.mask != nil)
    return KnockoutRasterInput(pixels: pixels, x: 0, y: 0)
  }

  static func compositeKnockoutRaster(_ layer: Layer, clips: [Layer], in document: CraftDocument,
    over backdrop: Surface, scope: KnockoutScope, cache: GroupRenderCache
  ) throws -> (surface: Surface, opaque: Bool) {
    let region = cache.bounds(document)
    let source: KnockoutRasterInput
    if clips.isEmpty {
      source = try knockoutRasterInput(layer, in: document, cache: cache)
    } else {
      var plain = layer
      plain.style = nil
      // The 16-bit mask is filtered and multiplied into raster coverage on
      // the working grid before the clipping stack supplies its straight RGB.
      let isolated = try isolatedContent(plain, in: document, cache: cache,
        promotesRGB16Opacity: layer.style?.knockout != nil && layer.mask != nil)
      let roundsKnockoutClips = document.depth != .u8
        && layer.style?.knockout != nil && layer.style?.blendIf?.isDefault == false
      let clustered = try compositeClips(clips, onto: isolated, in: document, cache: cache,
        roundsKnockoutClips: roundsKnockoutClips)
      source = KnockoutRasterInput(pixels: clustered, x: 0, y: 0)
    }
    let linear = document.depth == .f32
    let encoding: SurfaceColorEncoding = linear ? .linearRGB : .sRGB
    let renderer = LayerKnockoutRenderer(depth: document.depth)
    if let style = layer.style, let mode = style.knockout {
      let target = scope.target(for: mode)
      let ranges = LayerKnockoutRenderer.blendIf(for: layer, style: style, depth: document.depth)
      let isolatedFirst = linear && scope.startsEmpty && target.surface == nil
        && layer.parentID.flatMap { id in document.layers.first { $0.id == id } }?.group?.passThrough == false
      let surface = try backdrop.compositingPixels(in: region, sampleEncoding: encoding) { x, y, before in
        guard source.contains(x, y) else { return nil }
        let pixel = source.sample(x, y, linear: linear)
        let behind: Pixel?
        if let target = target.surface {
          behind = linear ? target.linearPixel(x: x, y: y) : target.pixel(x: x, y: y)
        } else { behind = nil }
        if let ranges {
          let mixed = try ranges.compositeNormalKnockout(pixel, over: before, revealing: behind,
            targetOpaque: target.opaque,
            opaqueClippingBase: !clips.isEmpty && scope.backdropOpaque && target.opaque)
          if isolatedFirst, before.a == 0, let mixed, mixed.a > 0 {
            // With no revealed color, the first contribution retains its straight RGB.
            return Pixel(pixel.r, pixel.g, pixel.b, mixed.a)
          }
          return mixed
        }
        return try renderer.knockout(before: before, source: pixel, target: behind,
          blendMode: layer.blendMode, opacity: layer.opacity, fill: style.fillOpacity, targetOpaque: target.opaque)
      }
      return (surface, scope.backdropOpaque && target.opaque)
    }
    let surface = try backdrop.compositingPixels(in: region, sampleEncoding: encoding) { x, y, before in
      guard source.contains(x, y) else { return nil }
      return try renderer.normal(before, source.sample(x, y, linear: linear), opacity: layer.opacity,
        opaque: scope.backdropOpaque, seeded: !scope.startsEmpty)
    }
    let opaque = try scope.backdropOpaque || (scope.startsEmpty && layer.opacity == 1 && source.isOpaque(in: document))
    return (surface, opaque)
  }
}
