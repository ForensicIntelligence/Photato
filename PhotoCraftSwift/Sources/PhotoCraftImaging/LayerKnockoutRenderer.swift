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

  func knockout(before: Pixel, source: Pixel, target: Pixel, opacity: Float, fill: Float, targetOpaque: Bool) throws -> Pixel? {
    guard source.a > 0, opacity > 0 else { return nil }
    if depth == .f32 {
      let weight = unit(source.a) * RGB32NormalRenderer.expandedOpacity(opacity, opaque: false)
      let fill = RGB32NormalRenderer.expandedOpacity(fill, opaque: targetOpaque)
      let painted: Pixel
      if fill == 0 {
        painted = target
      } else if targetOpaque {
        let keep = 1 - fill
        painted = Pixel((target.r * keep).addingProduct(source.r, fill),
          (target.g * keep).addingProduct(source.g, fill),
          (target.b * keep).addingProduct(source.b, fill), 1)
      } else if target.a == 0 {
        painted = Pixel(source.r, source.g, source.b, fill)
      } else {
        painted = try RGB32NormalRenderer.blend(target, Pixel(source.r, source.g, source.b, fill),
          opaque: false, arithmetic: .fused)
      }
      let right = painted.a * weight
      let alpha = right.addingProduct(before.a, 1 - weight)
      guard alpha > 0 else { return RGB32NormalRenderer.transparentWhite }
      let ratio = unit(right / alpha)
      let result = Pixel(before.r.addingProduct(painted.r - before.r, ratio),
        before.g.addingProduct(painted.g - before.g, ratio),
        before.b.addingProduct(painted.b - before.b, ratio), alpha)
      guard result.isFinite else { throw CraftError.invalid("Knockout blend exceeds the floating-point range.") }
      return result
    }
    let weight = NormalLayerComposite.clippingAlpha(source.a,
      opacity: NormalLayerComposite.clippingOpacity(opacity, depth: depth), depth: depth)
    let fill = NormalLayerComposite.clippingOpacity(fill, depth: depth)
    let painted = NormalLayerComposite.integerComposite(backdrop: target, source: source, sourceAlpha: fill, depth: depth)
    return NormalLayerComposite.attenuatePassThrough(before: before, after: painted, opacity: weight, depth: depth)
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
    return KnockoutRasterInput(pixels: try isolatedContent(plain, in: document, cache: cache), x: 0, y: 0)
  }

  static func compositeKnockoutRaster(_ layer: Layer, clips: [Layer], in document: CraftDocument,
    over backdrop: Surface, scope: KnockoutScope, cache: GroupRenderCache
  ) throws -> (surface: Surface, opaque: Bool) {
    let region = cache.bounds(document)
    let raster = try knockoutRasterInput(layer, in: document, cache: cache)
    let source: KnockoutRasterInput
    if clips.isEmpty {
      source = raster
    } else {
      var plain = layer
      plain.style = nil
      let isolated = try isolatedContent(plain, in: document, cache: cache)
      let clustered = try compositeClips(clips, onto: isolated, in: document, cache: cache)
      source = KnockoutRasterInput(pixels: clustered, x: 0, y: 0)
    }
    let linear = document.depth == .f32
    let encoding: SurfaceColorEncoding = linear ? .linearRGB : .sRGB
    let renderer = LayerKnockoutRenderer(depth: document.depth)
    if let style = layer.style, let mode = style.knockout {
      let target = scope.target(for: mode)
      let surface = try backdrop.compositingPixels(in: region, sampleEncoding: encoding) { x, y, before in
        guard source.contains(x, y) else { return nil }
        let pixel = source.sample(x, y, linear: linear)
        let behind: Pixel
        if let target = target.surface {
          behind = linear ? target.linearPixel(x: x, y: y) : target.pixel(x: x, y: y)
        } else { behind = RGB32NormalRenderer.transparentWhite }
        return try renderer.knockout(before: before, source: pixel, target: behind,
          opacity: layer.opacity, fill: style.fillOpacity, targetOpaque: target.opaque)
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
