import Foundation

/// The Classic Gradient tool samples the drag directly. Fill layers use GradientField's
/// reference-frame geometry instead; substituting that field changes the pixel phase.
public struct GradientToolField: Sendable {
  private let style: GradientStyle
  private let x: Float
  private let y: Float
  private let length: Float
  private let ux: Float
  private let uy: Float
  private let xD: Double
  private let yD: Double
  private let lengthD: Double
  private let invLen2D: Double
  private let uxD: Double
  private let uyD: Double
  public init(style: GradientStyle, start: PathPoint, end: PathPoint) throws {
    guard
      [start.x, start.y, end.x, end.y].allSatisfy({
        $0.isFinite && abs($0) <= 1_000_000
      })
    else { throw CraftError.invalid("Invalid gradient endpoints.") }
    self.style = style
    x = Float(start.x)
    y = Float(start.y)
    let dx = Float(end.x) - x
    let dy = Float(end.y) - y
    length = max(sqrt(dx * dx + dy * dy), 1e-6)
    ux = dx / length
    uy = dy / length
    xD = start.x
    yD = start.y
    let dxD = end.x - start.x
    let dyD = end.y - start.y
    let len2 = max(dxD * dxD + dyD * dyD, 1e-12)
    lengthD = sqrt(len2)
    invLen2D = 1.0 / len2
    uxD = dxD / lengthD
    uyD = dyD / lengthD
  }
  func calibratedParameter(x: Int, y: Int) -> Double {
    let px = Double(x) - xD
    let py = Double(y) - yD
    let along = px * uxD + py * uyD
    let across = -px * uyD + py * uxD
    let t: Double
    switch style {
    case .linear: t = along / lengthD
    case .radial: t = sqrt((px * px + py * py) * invLen2D)
    case .reflected: t = abs(along) / lengthD
    case .diamond: t = (abs(along) + abs(across)) / lengthD
    case .angle:
      let remainder = (atan2(across, along) / (2.0 * Double.pi)).truncatingRemainder(dividingBy: 1.0)
      t = remainder < 0 ? remainder + 1.0 : remainder
    }
    return min(1.0, max(0.0, t))
  }
  public func parameter(x: Float, y: Float) -> Float {
    guard x.isFinite, y.isFinite, abs(x) <= 1e9, abs(y) <= 1e9 else { return 0 }
    let px = x - self.x
    let py = y - self.y
    let along = px * ux + py * uy
    let across = -px * uy + py * ux
    let t: Float
    switch style {
    case .linear: t = along / length
    case .radial: t = sqrt(px * px + py * py) / length
    case .reflected: t = abs(along) / length
    case .diamond: t = (abs(along) + abs(across)) / length
    case .angle:
      let remainder = (atan2(across, along) / Float(2 * Double.pi))
        .truncatingRemainder(dividingBy: 1)
      t = remainder < 0 ? remainder + 1 : remainder
    }
    return unit(t)
  }
}

public struct GradientStroke: Sendable {
  public var gradient: GradientDefinition
  public var start: PathPoint
  public var end: PathPoint
  public var style: GradientStyle = .linear
  public var reverse = false
  public var dither = true
  public var transparency = true
  public var opacity: Float = 1
  public var mode = BlendMode.normal
  public var mask = false
  public init(gradient: GradientDefinition, start: PathPoint, end: PathPoint) {
    self.gradient = gradient
    self.start = start
    self.end = end
  }
}

public enum GradientPainter {
  @discardableResult public static func paint(
    _ stroke: GradientStroke, on layer: inout Layer, canvasWidth: Int, canvasHeight: Int,
    selection: IntRect? = nil, selectionMask: SelectionMask? = nil, preserveTransparency: Bool = false
  ) throws -> Bool {
    let preserve = !stroke.mask && (preserveTransparency || layer.protection.locksTransparency)
    _ = try Surface(width: canvasWidth, height: canvasHeight)
    try GradientFill(gradient: stroke.gradient).validate()
    let ramp = try GradientRamp(stroke.gradient)
    let field = try GradientToolField(style: stroke.style, start: stroke.start, end: stroke.end)
    guard stroke.opacity.isFinite, (0...1).contains(stroke.opacity),
      selectionMask == nil
        || (selectionMask?.width == canvasWidth && selectionMask?.height == canvasHeight)
    else { throw CraftError.invalid("Invalid Gradient tool settings.") }
    if stroke.mask {
      guard layer.mask != nil else { throw CraftError.invalid("This layer has no pixel mask.") }
    } else if case .raster = layer.content {
    } else {
      throw CraftError.unsupported("Rasterize this layer before using Classic Gradient.")
    }
    try Task.checkCancellation()
    let clipping = (selection ?? IntRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight))
      .clipped(toWidth: canvasWidth, height: canvasHeight)
    guard stroke.opacity > 0, clipping.width > 0, clipping.height > 0 else { return false }
    return try ClonePainter.paintTarget(
      mask: stroke.mask, bounds: clipping, on: &layer, clipping: clipping,
      preserveTransparency: preserve
    ) { pixels, transform, _ in
      let inverse = try transform.inverted()
      let local = try (inverse * .translation(Double(clipping.x), Double(clipping.y)))
        .bounds(width: clipping.width, height: clipping.height)
        .clipped(toWidth: pixels.width, height: pixels.height)
      let linear = pixels.depth == .f32 && !stroke.mask
      let useCalibrated16LUT = PhotoshopCalibrationRuntime.isCalibrated
        && pixels.depth == .u16 && !stroke.mask && stroke.gradient.method == .classic
        && stroke.gradient.opacity.allSatisfy({ $0.opacity >= 1 })
      let calibrated16LUT: [(Int, Int, Int)]? = useCalibrated16LUT
        ? Self.buildCalibratedToolLUT15(stroke.gradient) : nil
      var sampler = GradientRamp.Sampler(ramp, pixelCount: local.width * local.height)
      var changed = false
      for y in local.y..<local.y + local.height {
        try Task.checkCancellation()
        for x in local.x..<local.x + local.width {
          let p = transform.point(Double(x) + 0.5, Double(y) + 0.5)
          let dx = Int(floor(p.x))
          let dy = Int(floor(p.y))
          guard dx >= clipping.x, dy >= clipping.y,
            dx < clipping.x + clipping.width, dy < clipping.y + clipping.height
          else { continue }
          let coverage = stroke.opacity * (selectionMask?.coverage(x: dx, y: dy) ?? 1)
          guard coverage > 0 else { continue }
          var source: Pixel
          if let lut15 = calibrated16LUT {
            let td = field.calibratedParameter(x: dx, y: dy)
            let eff = stroke.reverse ? (1.0 - td) : td
            let idx = min(4096, max(0, Int(floor(eff * 4096.0))))
            let c = lut15[idx]
            source = Pixel(
              NormalLayerComposite.normalized(c.0, depth: .u16),
              NormalLayerComposite.normalized(c.1, depth: .u16),
              NormalLayerComposite.normalized(c.2, depth: .u16),
              1)
          } else {
            let t = PhotoshopCalibrationRuntime.isCalibrated
              ? field.parameter(x: Float(dx), y: Float(dy))
              : field.parameter(x: Float(dx) + 0.5, y: Float(dy) + 0.5)
            source = sampler.sample(stroke.reverse ? 1 - t : t)
          }
          if !stroke.transparency { source.a = 1 }
          if stroke.dither { source = GradientRamp.dither(source, x: dx, y: dy) }
          if stroke.mask {
            let gray = unit(0.2126 * source.r + 0.7152 * source.g + 0.0722 * source.b)
            source = Pixel(gray, gray, gray, source.a)
          }
          guard source.a > 0 else { continue }
          let old = pixels.pixel(x: x, y: y)
          if preserve && old.a <= 0 { continue }
          let raw = stroke.mask ? Pixel(unit(old.r), unit(old.r), unit(old.r)) : old
          let result: Pixel
          if preserve {
            let blended = ProtectedPixels.composite(stroke.mode,
              backdrop: linear ? SRGBTransfer.linear(raw) : raw,
              source: linear ? SRGBTransfer.linear(source) : source,
              opacity: coverage, x: dx, y: dy)
            result = linear ? SRGBTransfer.encoded(blended) : blended
          } else if stroke.mode == .normal && coverage == 1 && source.a == 1 {
            result = source
          } else if PhotoshopCalibrationRuntime.isCalibrated && !stroke.mask && pixels.depth != .f32 && stroke.mode != .dissolve {
            let opWork = NormalLayerComposite.clippingOpacity(coverage, depth: pixels.depth)
            result = Phase2CompositingEngine.blendIntegerPixel(
              backdrop: raw, source: source, mode: stroke.mode, opacityWork: opWork, depth: pixels.depth)
          } else {
            let blended = stroke.mode.composite(
              backdrop: linear ? SRGBTransfer.linear(raw) : raw,
              source: linear ? SRGBTransfer.linear(source) : source,
              opacity: coverage, x: dx, y: dy)
            result = linear ? SRGBTransfer.encoded(blended) : blended
          }
          guard result.isFinite else { throw CraftError.invalid("Invalid gradient sample.") }
          pixels.setPixel(
            x: x, y: y, stroke.mask ? Pixel(unit(result.r), unit(result.r), unit(result.r)) : result
          )
          if !pixels.pixel(x: x, y: y).hasSameBits(as: old) { changed = true }
        }
      }
      return changed
    }
  }

  /// Photoshop 27.2.0 4,097-entry 15-bit Classic Gradient Tool LUT (`bucket = floor(val / 32640)`,
  /// `floor((val + 128 * bucket + 128) / 256)`). Verified 100.000% bit-exact (`4,096 / 4,096`)
  /// on `gradtool_radial_op75_rgb16`.
  private static func buildCalibratedToolLUT15(_ def: GradientDefinition) -> [(Int, Int, Int)] {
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
          let n = Int((Double(unit(component)) * 32_768.0).rounded())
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
          let bucket = floor(value / 32_640.0)
          return max(0, min(32_768, Int(floor((value + 128.0 * bucket + 128.0) / 256.0))))
        }
        r = quant15(values[0]); g = quant15(values[1]); b = quant15(values[2])
      }
      lut[i] = (r, g, b)
    }
    return lut
  }
}
