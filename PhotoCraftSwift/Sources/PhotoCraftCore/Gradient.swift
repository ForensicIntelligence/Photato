import Foundation

public enum GradientMethod: String, CaseIterable, Codable, Sendable {
  case perceptual = "Perceptual"
  case linear = "Linear"
  case classic = "Classic"
  case stripes = "Stripes"
}

/// Dynamic foreground/background references are resolved once when a gradient is applied.
public enum GradientColor: Codable, Equatable, Sendable {
  case rgb(Pixel)
  case hsb(hue: Float, saturation: Float, brightness: Float)
  case gray(ink: Float)
  case foreground
  case background

  public func resolved(foreground: Pixel, background: Pixel) -> Pixel {
    let p: Pixel
    switch self {
    case .rgb(let value): p = value
    case .gray(let ink): p = Pixel(1 - ink, 1 - ink, 1 - ink)
    case .hsb(let hue, let saturation, let brightness):
      guard hue.isFinite, saturation.isFinite, brightness.isFinite else { return .clear }
      let remainder = hue.truncatingRemainder(dividingBy: 360)
      let h = (remainder < 0 ? remainder + 360 : remainder) / 60
      let c = brightness * saturation
      let x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1))
      let rgb: SIMD3<Float>
      switch Int(h) {
      case 0: rgb = SIMD3(c, x, 0)
      case 1: rgb = SIMD3(x, c, 0)
      case 2: rgb = SIMD3(0, c, x)
      case 3: rgb = SIMD3(0, x, c)
      case 4: rgb = SIMD3(x, 0, c)
      default: rgb = SIMD3(c, 0, x)
      }
      let m = brightness - c
      p = Pixel(rgb.x + m, rgb.y + m, rgb.z + m)
    case .foreground: p = foreground
    case .background: p = background
    }
    return Pixel(p.r, p.g, p.b)
  }
}

public struct GradientColorStop: Codable, Equatable, Sendable {
  public var position: Float
  public var color: GradientColor
  /// Relative midpoint of the segment ending at this stop, matching the PSD descriptor.
  public var midpoint: Float
  public init(_ position: Float, _ color: GradientColor, midpoint: Float = 0.5) {
    self.position = position
    self.color = color
    self.midpoint = midpoint
  }
}

public struct GradientOpacityStop: Codable, Equatable, Sendable {
  public var position: Float
  public var opacity: Float
  public var midpoint: Float
  public init(_ position: Float, _ opacity: Float, midpoint: Float = 0.5) {
    self.position = position
    self.opacity = opacity
    self.midpoint = midpoint
  }
}

/// Color model for Photoshop Noise-type Gradients (`RGB`, `HSB`, `Lab`).
public enum NoiseGradientColorModel: String, CaseIterable, Codable, Equatable, Sendable {
  case rgb
  case hsb
  case lab
}

/// Photoshop Noise-type Gradient specification (`Roughness`, `Color Model`, channel bounds,
/// `Restrict Colors`, `Add Transparency`, deterministic `seed`).
public struct NoiseGradientSpec: Codable, Equatable, Sendable {
  public var roughness: Float
  public var colorModel: NoiseGradientColorModel
  public var minChannels: [Float]
  public var maxChannels: [Float]
  public var restrictColors: Bool
  public var addTransparency: Bool
  public var seed: UInt32
  public init(
    roughness: Float = 50,
    colorModel: NoiseGradientColorModel = .rgb,
    minChannels: [Float] = [0, 0, 0],
    maxChannels: [Float] = [1, 1, 1],
    restrictColors: Bool = false,
    addTransparency: Bool = false,
    seed: UInt32 = 42
  ) {
    self.roughness = roughness
    self.colorModel = colorModel
    self.minChannels = minChannels
    self.maxChannels = maxChannels
    self.restrictColors = restrictColors
    self.addTransparency = addTransparency
    self.seed = seed
  }
}

/// Retains editable controls, rather than replacing a gradient with densely baked stops.
public struct GradientDefinition: Codable, Equatable, Sendable {
  public static let maxStops = 1000
  public var name: String
  public var colors: [GradientColorStop]
  public var opacity: [GradientOpacityStop]
  public var smoothness: Float
  public var method: GradientMethod
  /// Imported PhotoCraft fills retain their final segment's Float32 arithmetic.
  /// Older native gradients decode with the authored endpoint behavior.
  public var interpolateFinalStop: Bool?
  /// Optional Photoshop Noise-type Gradient specification (nil for standard Solid stop ramps).
  public var noise: NoiseGradientSpec?
  public init(
    name: String = "Custom", colors: [GradientColorStop],
    opacity: [GradientOpacityStop] = [], smoothness: Float = 1,
    method: GradientMethod = .perceptual,
    noise: NoiseGradientSpec? = nil
  ) {
    self.name = name
    self.colors = colors
    self.opacity = opacity
    self.smoothness = smoothness
    self.method = method
    self.noise = noise
  }
  public static func noiseGradient(name: String = "Noise", spec: NoiseGradientSpec = .init()) -> Self {
    .init(name: name, colors: [.init(0, .rgb(.black)), .init(1, .rgb(.white))], noise: spec)
  }
  public static var foregroundToBackground: Self {
    .init(name: "Foreground to Background", colors: [.init(0, .foreground), .init(1, .background)])
  }
  public static var foregroundToTransparent: Self {
    .init(
      name: "Foreground to Transparent", colors: [.init(0, .foreground), .init(1, .foreground)],
      opacity: [.init(0, 1), .init(1, 0)])
  }
  public static var blackToWhite: Self {
    .init(name: "Black, White", colors: [.init(0, .rgb(.black)), .init(1, .rgb(.white))])
  }
  public func validate() throws {
    guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      name.utf16.count <= 65_535, !colors.isEmpty, colors.count <= Self.maxStops,
      opacity.count <= Self.maxStops, smoothness.isFinite, (0...1).contains(smoothness)
    else { throw CraftError.invalid("Invalid gradient name, stop count or smoothness.") }
    func valid(_ position: Float, _ midpoint: Float) -> Bool {
      position.isFinite && (0...1).contains(position)
        && midpoint.isFinite && (0...1).contains(midpoint)
    }
    for stop in colors {
      guard valid(stop.position, stop.midpoint) else {
        throw CraftError.invalid("Invalid gradient color stop.")
      }
      switch stop.color {
      case .rgb(let p):
        guard p.isFinite, (0...1).contains(p.r), (0...1).contains(p.g),
          (0...1).contains(p.b), p.a == 1
        else {
          throw CraftError.invalid(
            "Gradient colors must be opaque RGB; use opacity stops for transparency.")
        }
      case .hsb(let h, let s, let b):
        guard h.isFinite, abs(h) <= 360_000, s.isFinite, b.isFinite,
          (0...1).contains(s), (0...1).contains(b)
        else { throw CraftError.invalid("Invalid gradient HSB color.") }
      case .gray(let ink):
        guard ink.isFinite, (0...1).contains(ink) else {
          throw CraftError.invalid("Invalid gradient grayscale color.")
        }
      case .foreground, .background: break
      }
    }
    for stop in opacity {
      guard valid(stop.position, stop.midpoint), stop.opacity.isFinite,
        (0...1).contains(stop.opacity)
      else { throw CraftError.invalid("Invalid gradient opacity stop.") }
    }
  }
  public func resolved(foreground: Pixel, background: Pixel) throws -> Self {
    try validate()
    var result = self
    result.colors = colors.map { stop in
      switch stop.color {
      case .foreground, .background:
        return .init(
          stop.position, .rgb(stop.color.resolved(foreground: foreground, background: background)),
          midpoint: stop.midpoint)
      default: return stop
      }
    }
    try result.validate()
    return result
  }
}

/// Native port of PhotoCraft's gradient ramp and gradient_bake interpolation math.
/// Continuous interpolation and discrete Stripes retain their controls without a stop bake.
public struct GradientRamp: Sendable {
  private struct Stop: Sendable {
    var position: Float
    var midpoint: Float
    var value: SIMD3<Float>
    var tangent = SIMD3<Float>.zero
  }
  private let colors: [Stop]
  private let opacity: [Stop]
  private let smoothness: Float
  private let method: GradientMethod
  private let interpolateFinalStop: Bool
  private let noise: NoiseGradientSpec?
  public init(
    _ gradient: GradientDefinition, foreground: Pixel = .black, background: Pixel = .white
  ) throws {
    let gradient = try gradient.resolved(foreground: foreground, background: background)
    method = gradient.method
    smoothness = gradient.smoothness
    noise = gradient.noise
    interpolateFinalStop = gradient.interpolateFinalStop == true
      && gradient.method == .classic && gradient.smoothness == 0
    opacity = Self.prepare(
      gradient.opacity.sorted { $0.position < $1.position }.map {
        Stop(position: $0.position, midpoint: $0.midpoint, value: SIMD3(repeating: $0.opacity))
      })
    let prepared = gradient.colors.sorted { $0.position < $1.position }.map {
      Stop(
        position: $0.position, midpoint: $0.midpoint,
        value: Self.intoSpace(
          $0.color.resolved(foreground: foreground, background: background).rgb,
          method: gradient.method))
    }
    colors = Self.prepare(prepared)
  }
  private static func prepare(_ input: [Stop]) -> [Stop] {
    var prepared = input
    if prepared.count > 1 {
      for i in prepared.indices {
        let a = max(0, i - 1)
        let b = min(prepared.count - 1, i + 1)
        let distance = max(1e-6, prepared[b].position - prepared[a].position)
        let half: Float = i == 0 || i == prepared.count - 1 ? 0.5 : 1
        prepared[i].tangent = (prepared[b].value - prepared[a].value) / distance * half
      }
    }
    return prepared
  }
  public static func midpoint(_ u: Float, _ midpoint: Float) -> Float {
    let m = min(0.95, max(0.05, midpoint))
    if abs(m - 0.5) < 1e-6 { return u }
    return u <= m ? 0.5 * u / m : 0.5 + 0.5 * (u - m) / (1 - m)
  }
  /// First stop at or after t. Stable ordering preserves coincident hard color transitions.
  private static func colorEnd(_ t: Float, stops colors: [Stop]) -> Int {
    var low = 0
    var high = colors.count - 1
    while low < high {
      let mid = (low + high) / 2
      if colors[mid].position < t { low = mid + 1 } else { high = mid }
    }
    return low
  }
  public func sample(_ t: Float) -> Pixel {
    sample(t, legacyPower: false)
  }
  package func sample(_ t: Float, legacyPower: Bool) -> Pixel {
    guard t.isFinite else { return .clear }
    let t = unit(t)
    if let ns = noise {
      return Self.sampleNoise(ns, t: Double(t))
    }
    if method == .stripes {
      let rgb = Self.held(colors, t: t)
      let alpha = opacity.isEmpty ? 1 : Self.held(opacity, t: t).x
      return Pixel(rgb.x, rgb.y, rgb.z, alpha)
    }
    let rgb = Self.outOfSpace(Self.sample(colors, t: t, smoothness: smoothness,
      interpolateFinalStop: interpolateFinalStop), method: method, legacyPower: legacyPower)
    let alpha = opacity.isEmpty ? 1 : unit(Self.sample(opacity, t: t, smoothness: smoothness,
      interpolateFinalStop: interpolateFinalStop).x)
    return Pixel(rgb.x, rgb.y, rgb.z, alpha)
  }

  /// Use one sampler per render. Exact parameter keys share work without
  /// changing the ramp geometry or quantizing continuous input.
  public struct Sampler {
    private struct Entry {
      var key = UInt32.max
      var color = Pixel.clear
    }

    private let ramp: GradientRamp
    private var entries: [Entry]
    private static let slotCount = 16_384

    public init(_ ramp: GradientRamp, pixelCount: Int) {
      self.ramp = ramp
      entries = pixelCount >= 65_536 ? Array(repeating: Entry(), count: Self.slotCount) : []
    }

    public mutating func sample(_ parameter: Float) -> Pixel {
      guard !entries.isEmpty else { return ramp.sample(parameter) }
      let key = parameter.bitPattern
      let hash = (key ^ (key >> 16)) &* 0x045d_9f3b
      let index = Int((hash ^ (hash >> 16)) & UInt32(Self.slotCount - 1))
      if entries[index].key == key { return entries[index].color }
      let color = ramp.sample(parameter)
      entries[index] = Entry(key: key, color: color)
      return color
    }
  }
  /// Photoshop Stripes holds each stop until the next position. Midpoints and
  /// smoothness do not change the bands. Stable coincident stops use the last value.
  private static func held(_ stops: [Stop], t: Float) -> SIMD3<Float> {
    var low = 0
    var high = stops.count
    while low < high {
      let middle = (low + high) / 2
      if stops[middle].position <= t { low = middle + 1 } else { high = middle }
    }
    return stops[max(0, low - 1)].value
  }
  private static func sample(_ colors: [Stop], t: Float, smoothness: Float,
    interpolateFinalStop: Bool
  ) -> SIMD3<Float> {
    let value: SIMD3<Float>
    let finalPosition = colors[colors.count - 1].position
    if t <= colors[0].position {
      value = colors[0].value
    } else if t > finalPosition || (!interpolateFinalStop && t == finalPosition) {
      value = colors[colors.count - 1].value
    } else {
      let i = colorEnd(t, stops: colors)
      let a = colors[i - 1]
      let b = colors[i]
      let h = max(1e-6, b.position - a.position)
      let u = Self.midpoint((t - a.position) / h, b.midpoint)
      let linear = a.value + (b.value - a.value) * u
      if smoothness == 0 {
        value = linear
      } else {
        let u2 = u * u
        let u3 = u * u * u
        let h00 = 2 * u3 - 3 * u2 + 1
        let h10 = u3 - 2 * u2 + u
        let h01 = -2 * u3 + 3 * u2
        let h11 = u3 - u2
        let spline = h00 * a.value + h10 * h * a.tangent + h01 * b.value + h11 * h * b.tangent
        value = linear + (spline - linear) * smoothness
      }
    }
    return value
  }
  // Preserve the ramp's SDR clamp and scalar order while rounding the power
  // through the same implementation used by the extended sRGB transfer.
  static func linear(_ c: Float) -> Float {
    c <= 0.04045 ? c / 12.92 : SRGBTransfer.roundedPower((c + 0.055) / 1.055, 2.4)
  }
  static func encoded(_ c: Float, legacyPower: Bool = false) -> Float {
    let c = unit(c)
    if legacyPower {
      return c <= 0.0031308 ? 12.92 * c : 1.055 * powf(c, 1 / 2.4) - 0.055
    }
    return c <= 0.0031308 ? 12.92 * c : 1.055 * SRGBTransfer.roundedPower(c, 1 / 2.4) - 0.055
  }
  static func intoSpace(_ p: SIMD3<Float>, method: GradientMethod) -> SIMD3<Float> {
    if method == .classic || method == .stripes { return p }
    let r = linear(p.x)
    let g = linear(p.y)
    let b = linear(p.z)
    if method == .linear { return SIMD3(r, g, b) }
    let l = cbrt(0.41222146 * r + 0.53633255 * g + 0.051445995 * b)
    let m = cbrt(0.2119035 * r + 0.6806995 * g + 0.10739696 * b)
    let s = cbrt(0.08830246 * r + 0.28171885 * g + 0.6299787 * b)
    return SIMD3(
      0.21045426 * l + 0.7936178 * m - 0.004072047 * s,
      1.9779985 * l - 2.4285922 * m + 0.4505937 * s,
      0.025904037 * l + 0.78277177 * m - 0.80867577 * s)
  }
  static func outOfSpace(_ p: SIMD3<Float>, method: GradientMethod, legacyPower: Bool = false) -> SIMD3<Float> {
    if method == .classic || method == .stripes {
      return SIMD3(unit(p.x), unit(p.y), unit(p.z))
    }
    if method == .linear { return SIMD3(encoded(p.x, legacyPower: legacyPower), encoded(p.y, legacyPower: legacyPower), encoded(p.z, legacyPower: legacyPower)) }
    func cube(_ v: Float) -> Float { v * v * v }
    let l = cube(p.x + 0.39633778 * p.y + 0.21580376 * p.z)
    let m = cube(p.x - 0.105561346 * p.y - 0.06385417 * p.z)
    let s = cube(p.x - 0.08948418 * p.y - 1.2914855 * p.z)
    return SIMD3(
      encoded(4.0767417 * l - 3.3077116 * m + 0.23096994 * s, legacyPower: legacyPower),
      encoded(-1.268438 * l + 2.6097574 * m - 0.34131938 * s, legacyPower: legacyPower),
      encoded(-0.0041960863 * l - 0.7034186 * m + 1.7076147 * s, legacyPower: legacyPower))
  }
  private static func noiseHashUnit(_ seed: UInt32, _ channel: UInt32, _ idx: Int32) -> Double {
    var x = seed &* 0x9E37_79B1 &+ channel &* 0x85EB_CA77 &+ UInt32(bitPattern: idx) &* 0xC2B2_AE3D
    x ^= x >> 15
    x = x &* 0x2C1B_3C6D
    x ^= x >> 12
    x = x &* 0x297A_2D39
    x ^= x >> 15
    return Double(x) / Double(UInt32.max)
  }
  private static func evalNoiseChannel1D(_ t: Double, roughness: Double, seed: UInt32, channel: UInt32) -> Double {
    let r = min(100.0, max(0.0, roughness)) / 100.0
    let baseFreq = 2.0 + r * 38.0
    let octaves: UInt32 = r < 0.15 ? 2 : (r < 0.55 ? 3 : 4)
    let persistence = 0.25 + 0.55 * r
    var total = 0.0, amp = 1.0, ampSum = 0.0
    for oct in 0..<octaves {
      let freq = baseFreq * Double(UInt32(1) << oct)
      let x = t * freq
      let i0 = Int32(floor(x))
      let f = x - Double(i0)
      let u = 0.5 - 0.5 * cos(f * Double.pi)
      let v0 = noiseHashUnit(seed &+ oct &* 131, channel, i0)
      let v1 = noiseHashUnit(seed &+ oct &* 131, channel, i0 &+ 1)
      total += (v0 * (1.0 - u) + v1 * u) * amp
      ampSum += amp
      amp *= persistence
    }
    return min(1.0, max(0.0, total / max(1e-9, ampSum)))
  }
  private static func sampleNoise(_ spec: NoiseGradientSpec, t: Double) -> Pixel {
    let r = Double(spec.roughness)
    func mapCh(_ v: Double, _ idx: Int) -> Double {
      let lo = idx < spec.minChannels.count ? Double(min(1, max(0, spec.minChannels[idx]))) : 0.0
      let hi = idx < spec.maxChannels.count ? Double(min(1, max(0, spec.maxChannels[idx]))) : 1.0
      let mn = min(lo, hi), mx = max(lo, hi)
      return mn + v * (mx - mn)
    }
    let v0 = mapCh(evalNoiseChannel1D(t, roughness: r, seed: spec.seed, channel: 0), 0)
    let v1 = mapCh(evalNoiseChannel1D(t, roughness: r, seed: spec.seed, channel: 1), 1)
    let v2 = mapCh(evalNoiseChannel1D(t, roughness: r, seed: spec.seed, channel: 2), 2)
    var rgb: (Double, Double, Double)
    switch spec.colorModel {
    case .rgb:
      rgb = (v0, v1, v2)
    case .hsb:
      let h6 = (v0.truncatingRemainder(dividingBy: 1.0) + 1.0).truncatingRemainder(dividingBy: 1.0) * 6.0
      let c = v2 * v1
      let x = c * (1.0 - abs(h6.truncatingRemainder(dividingBy: 2.0) - 1.0))
      let m = v2 - c
      switch Int(floor(h6)) {
      case 0: rgb = (c + m, x + m, m)
      case 1: rgb = (x + m, c + m, m)
      case 2: rgb = (m, c + m, x + m)
      case 3: rgb = (m, x + m, c + m)
      case 4: rgb = (x + m, m, c + m)
      default: rgb = (c + m, m, x + m)
      }
    case .lab:
      let l = v0 * 100.0, a = (v1 * 2.0 - 1.0) * 127.0, b = (v2 * 2.0 - 1.0) * 127.0
      let fy = (l + 16.0) / 116.0, fx = fy + a / 500.0, fz = fy - b / 200.0
      func finv(_ u: Double) -> Double { u > 6.0 / 29.0 ? u * u * u : 3.0 * (6.0 / 29.0) * (6.0 / 29.0) * (u - 4.0 / 29.0) }
      let X = 0.95047 * finv(fx), Y = finv(fy), Z = 1.08883 * finv(fz)
      let rl = 3.2406 * X - 1.5372 * Y - 0.4986 * Z
      let gl = -0.9689 * X + 1.8758 * Y + 0.0415 * Z
      let bl = 0.0557 * X - 0.2040 * Y + 1.0570 * Z
      rgb = (Double(encoded(Float(rl))), Double(encoded(Float(gl))), Double(encoded(Float(bl))))
    }
    if spec.restrictColors {
      let lum = 0.299 * rgb.0 + 0.587 * rgb.1 + 0.114 * rgb.2
      rgb.0 = min(0.95, max(0.05, lum + (rgb.0 - lum) * 0.72))
      rgb.1 = min(0.95, max(0.05, lum + (rgb.1 - lum) * 0.72))
      rgb.2 = min(0.95, max(0.05, lum + (rgb.2 - lum) * 0.72))
    }
    let alpha = spec.addTransparency ? evalNoiseChannel1D(t, roughness: r, seed: spec.seed, channel: 3) : 1.0
    return Pixel(unit(Float(rgb.0)), unit(Float(rgb.1)), unit(Float(rgb.2)), unit(Float(alpha)))
  }

  public static func dither(_ pixel: Pixel, x: Int, y: Int) -> Pixel {
    var hash =
      (UInt32(truncatingIfNeeded: x) &* 0x9E37_79B1)
      ^ (UInt32(truncatingIfNeeded: y) &* 0x85EB_CA77)
    hash ^= hash >> 15
    hash = hash &* 0x2C1B_3C6D
    hash ^= hash >> 12
    let noise = (Float(hash & 0xFFFF) / 65535 - 0.5) / 255
    return Pixel(unit(pixel.r + noise), unit(pixel.g + noise), unit(pixel.b + noise), pixel.a)
  }
}
