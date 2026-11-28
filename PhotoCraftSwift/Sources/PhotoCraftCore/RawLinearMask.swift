import Foundation

/// One adjustable Camera Raw mask and its linear gradient in sensor coordinates.
public struct RawLinearMask: Identifiable, Codable, Equatable, Sendable {
  public enum Adjustment: String, CaseIterable, Sendable {
    case exposure, contrast, highlights, shadows, whites, blacks, temperature, tint, saturation

    public var title: String { rawValue.capitalized }
    public var range: ClosedRange<Float> { self == .exposure ? -4...4 : -100...100 }
  }

  public let id: UUID
  public let gradientID: UUID
  public var name: String
  public var gradientName: String
  public var full: PathPoint
  public var zero: PathPoint
  public var inverted: Bool
  public var enabled: Bool
  public var amount: Float
  public var adjustments: [String: Float]

  public init(id: UUID = UUID(), gradientID: UUID = UUID(), name: String, gradientName: String = "Linear Gradient 1",
    full: PathPoint, zero: PathPoint, inverted: Bool = false, enabled: Bool = true, amount: Float = 1,
    adjustments: [String: Float] = [:]) {
    self.id = id
    self.gradientID = gradientID
    self.name = name
    self.gradientName = gradientName
    self.full = full
    self.zero = zero
    self.inverted = inverted
    self.enabled = enabled
    self.amount = amount
    self.adjustments = adjustments
  }

  public static let maximumCount = 32
  public static let maximumNameBytes = 128

  public subscript(adjustment: Adjustment) -> Float {
    get { adjustments[adjustment.rawValue] ?? 0 }
    set {
      if newValue == 0 { adjustments.removeValue(forKey: adjustment.rawValue) }
      else { adjustments[adjustment.rawValue] = newValue }
    }
  }

  public func validate() throws {
    guard !name.isEmpty, name.utf8.count <= Self.maximumNameBytes, !gradientName.isEmpty,
      gradientName.utf8.count <= Self.maximumNameBytes,
      [full.x, full.y, zero.x, zero.y].allSatisfy({ (-2...3).contains($0) }),
      hypot(full.x - zero.x, full.y - zero.y) >= 0.000_01,
      (0...2).contains(amount) else {
      throw CraftError.invalid("Choose a named RAW gradient with distinct endpoints and an amount from 0 to 200%.")
    }
    for (key, value) in adjustments {
      guard let control = Adjustment(rawValue: key), control.range.contains(value) else {
        throw CraftError.invalid("Invalid Camera Raw linear gradient adjustment.")
      }
    }
  }

  package var isIdentity: Bool { !enabled || amount == 0 || adjustments.values.allSatisfy { $0 == 0 } }

  package var colorSettings: CameraRawSettings {
    var result = CameraRawSettings()
    for control in Adjustment.allCases {
      result[control.rawValue] = self[control] * amount
    }
    // The adjustment engine admits ±5 EV. A boosted local correction uses
    // successive exposures when its effective value exceeds that range.
    result.exposure = min(5, max(-5, result.exposure))
    for control in Adjustment.allCases where control != .exposure {
      result[control.rawValue] = min(100, max(-100, result[control.rawValue]))
    }
    return result
  }

  /// Sample a gradient perpendicular to its controls in square-pixel space.
  package func progress(at point: PathPoint, size: CGSize) -> Double {
    let x = (zero.x - full.x) * size.width
    let y = (zero.y - full.y) * size.height
    let lengthSquared = x * x + y * y
    guard lengthSquared > 0 else { return 0 }
    return ((point.x - full.x) * size.width * x + (point.y - full.y) * size.height * y) / lengthSquared
  }

  package func coverage(at point: PathPoint, size: CGSize) -> Float {
    let t = Float(min(1, max(0, progress(at: point, size: size))))
    let eased = t * t * (3 - 2 * t)
    return inverted ? eased : 1 - eased
  }
}

package enum RawLinearMaskRenderer {
  package static func develop(_ source: Surface, masks: [RawLinearMask], maximumPixels: Int) throws -> Surface {
    var result = source
    for mask in masks where !mask.isIdentity {
      let settings = mask.colorSettings
      let extraExposure = mask[.exposure] * mask.amount - settings.exposure
      var corrected = try CameraRawEngine.develop(result, settings: settings, maximumPixels: maximumPixels)
      if extraExposure != 0 {
        var exposure = CameraRawSettings()
        exposure.exposure = extraExposure
        corrected = try CameraRawEngine.develop(corrected, settings: exposure, maximumPixels: maximumPixels)
      }
      result = try blend(result, corrected: corrected, mask: mask)
    }
    return result
  }

  private static func blend(_ source: Surface, corrected: Surface, mask: RawLinearMask) throws -> Surface {
    let size = CGSize(width: source.width, height: source.height)
    func mix(_ original: Surface, top: Int) throws -> Surface {
      var band = original
      let width = original.width
      for row in 0..<original.height {
        try Task.checkCancellation()
        let y = top + row
        for x in 0..<width {
          let point = PathPoint((Double(x) + 0.5) / size.width, (Double(y) + 0.5) / size.height)
          let weight = mask.coverage(at: point, size: size)
          guard weight > 0 else { continue }
          if weight == 1 {
            band.setPixel(x: x, y: row, corrected.pixel(x: x, y: y))
            continue
          }
          let base = original.linearPixel(x: x, y: row)
          let edit = corrected.linearPixel(x: x, y: y)
          band.setLinearPixel(x: x, y: row, Pixel(base.r + (edit.r - base.r) * weight,
            base.g + (edit.g - base.g) * weight, base.b + (edit.b - base.b) * weight, base.a))
        }
      }
      return band
    }
    guard source.width * source.height > Surface.maximumDensePixels else { return try mix(source, top: 0) }
    let paged = try Surface.PagedBuilder(width: source.width, height: source.height, depth: source.depth,
      colorEncoding: source.colorEncoding)
    for top in stride(from: 0, to: source.height, by: Surface.tileSide) {
      let height = min(Surface.tileSide, source.height - top)
      let band = try source.cropped(to: IntRect(x: 0, y: top, width: source.width, height: height))
      try paged.append(mix(band, top: top), atX: 0, atY: top)
    }
    return try paged.finish()
  }
}
