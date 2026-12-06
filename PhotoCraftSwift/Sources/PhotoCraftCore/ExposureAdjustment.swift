import Foundation

/// Editable Exposure controls. Document rendering prepares the transfer for the input depth and profile.
public struct ExposureAdjustment: Codable, Equatable, Sendable {
  public var exposure: Float
  public var offset: Float
  public var gammaCorrection: Float
  /// Retain the licensed PhotoCraft curve on imported bounded Exposure layers.
  package var legacyPhotoCraftCurve: Bool?
  public init(exposure: Float = 0, offset: Float = 0, gammaCorrection: Float = 1) {
    self.exposure = exposure; self.offset = offset; self.gammaCorrection = gammaCorrection
  }
  public func validate() throws {
    guard exposure.isFinite, offset.isFinite, gammaCorrection.isFinite,
      (-20...20).contains(exposure), (-0.5...0.5).contains(offset),
      (0.01...9.99).contains(gammaCorrection) else {
      throw CraftError.invalid("Exposure requires -20…20 EV, -0.5…0.5 Offset and 0.01…9.99 Gamma Correction.")
    }
  }
  public var isIdentity: Bool { exposure == 0 && offset == 0 && gammaCorrection == 1 }
  /// Prepare the signed power curve for linear RGB32 samples.
  package func linearEvaluator() -> @Sendable (Pixel) -> Pixel {
    if isIdentity { return { $0 } }
    let gain = powf(2, exposure)
    let exponent = 1 / gammaCorrection
    let offset = self.offset
    return { input in
      guard input.a > 0, input.isFinite else { return input }
      func channel(_ sample: Float) -> Float {
        let adjusted = offset.addingProduct(sample, gain)
        return copysignf(powf(abs(adjusted), exponent), adjusted)
      }
      return Pixel(channel(input.r), channel(input.g), channel(input.b), input.a)
    }
  }

  func documentIntegerEvaluator(depth: PixelDepth, profile: Data?) -> @Sendable (Pixel) -> Pixel {
    guard !isIdentity, (try? validate()) != nil else { return { $0 } }
    let curve = ExposureColorCurve(profile: profile)
    let gain = powf(2, exposure)
    let inverseGamma = 1 / gammaCorrection
    let offset = self.offset
    return { pixel in
      guard pixel.a > 0, pixel.isFinite else { return pixel }
      func channel(_ input: Float) -> Float {
        let stored = NormalLayerComposite.working(input, depth: depth)
        let working = depth == .u8 ? (stored * 32_768 + 127) / 255 : stored
        let linear = offset.addingProduct(curve.decode(working), gain)
        guard linear > 0 else { return 0 }
        guard linear < 1 else { return 1 }
        let encoded = curve.encode(powf(linear, inverseGamma))
        let adjusted = Int(floorf(encoded * 32_768 + 0.5))
        let result = depth == .u8 ? (adjusted * 255 + 16_384) / 32_768 : adjusted
        return NormalLayerComposite.normalized(result, depth: depth)
      }
      return Pixel(channel(pixel.r), channel(pixel.g), channel(pixel.b), pixel.a)
    }
  }

  /// The standalone compatibility entry point takes encoded tone coordinates.
  public func apply(_ pixel: Pixel, depth: PixelDepth) -> Pixel {
    guard !isIdentity, pixel.a > 0, pixel.isFinite else { return pixel }
    if depth == .f32 {
      return SRGBTransfer.encoded(linearEvaluator()(SRGBTransfer.linear(pixel)))
    }
    let gain = pow(Float(2), exposure), exponent = 1 / gammaCorrection
    func channel(_ sample: Float) -> Float {
      let linear = pow(max(0, sample), 2.2)
      let result = pow(max(0, linear * gain + offset), exponent)
      return min(1, pow(result, 1 / 2.2))
    }
    return Pixel(channel(pixel.r), channel(pixel.g), channel(pixel.b), pixel.a)
  }
}

/// Exposure samples a bounded working curve before and after the linear edit.
private struct ExposureColorCurve: Sendable {
  private static let intervals = 4_096
  private static let standardGamma: UInt16 = 563
  private static let proPhotoGamma: UInt16 = 461
  private static let standard = Self(gammaCode: standardGamma)
  private static let proPhoto = Self(gammaCode: proPhotoGamma)
  private let gamma: Float
  private let forward: [Float]
  private let inverse: [Float]

  init(profile: Data?) {
    let code = profile.flatMap(Self.scalarGamma) ?? Self.standardGamma
    switch code {
    case Self.standardGamma: self = Self.standard
    case Self.proPhotoGamma: self = Self.proPhoto
    default: self.init(gammaCode: code)
    }
  }

  private init(gammaCode: UInt16) {
    let gamma = Float(gammaCode) / 256
    self.gamma = gamma
    let intervals = Self.intervals
    forward = (0...intervals).map { Float(pow(Double($0) / Double(intervals), Double(gamma))) }
    // The measured inverse stores 20-bit endpoints before interpolation.
    let inverseGamma = 1 / gamma
    let fixedScale: Float = 1_048_576
    inverse = (0...intervals).map {
      (powf(Float($0) / Float(intervals), inverseGamma) * fixedScale).rounded() / fixedScale
    }
  }

  func decode(_ code: Int) -> Float {
    // The darkest source samples use the direct power curve.
    if code < 128 { return powf(Float(code) / 32_768, gamma) }
    let index = code / 8, remainder = code % 8
    let left = forward[index]
    guard remainder != 0 else { return left }
    return left + (forward[index + 1] - left) * (Float(remainder) / 8)
  }

  func encode(_ value: Float) -> Float {
    let address = value * Float(Self.intervals)
    let index = Int(address)
    guard index < Self.intervals else { return 1 }
    let left = inverse[index]
    return left.addingProduct(inverse[index + 1] - left, address - Float(index))
  }

  private static func scalarGamma(_ profile: Data) -> UInt16? {
    guard let tags = try? ICCProfile.tags(profile) else { return nil }
    let fields = ["rTRC", "gTRC", "bTRC"].compactMap { tags[$0] }
    guard fields.count == 3 else { return nil }
    let curves = fields.compactMap { field -> UInt16? in
      guard field.count >= 14 else { return nil }
      let start = field.lowerBound
      guard profile[start..<start + 4].elementsEqual("curv".utf8),
        profile[start + 8..<start + 12].elementsEqual([0, 0, 0, 1])
      else { return nil }
      let code = UInt16(profile[start + 12]) << 8 | UInt16(profile[start + 13])
      return code == 0 ? nil : code
    }
    guard curves.count == 3, let gamma = curves.first, curves.allSatisfy({ $0 == gamma })
    else { return nil }
    return gamma
  }
}
