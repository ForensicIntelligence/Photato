import Foundation

/// One adjustable Camera Raw gradient mask in original sensor coordinates.
public struct RawLocalMask: Identifiable, Codable, Equatable, Sendable {
  public enum Adjustment: String, CaseIterable, Sendable {
    case exposure, contrast, highlights, shadows, whites, blacks, temperature, tint, saturation
    case texture, clarity, dehaze, sharpness

    public var title: String { rawValue.capitalized }
    public var range: ClosedRange<Float> { self == .exposure ? -4...4 : -100...100 }
  }

  public let id: UUID
  public let gradientID: UUID
  public var name: String
  public var gradientName: String
  public var full: PathPoint
  public var zero: PathPoint
  /// With a radial gradient, full and zero are its two opposite rotated corners.
  public var radial: RawRadialGradient?
  public var luminance: RawLuminanceRange?
  public var colorRange: RawColorRange?
  public var brush: RawBrushMask?
  public var automatic: RawAutomaticMask?
  public var primaryOperation: RawMaskOperation?
  public var primaryEnabled: Bool?
  public var additionalComponents: [RawMaskComponent]?
  public private(set) var emptyGroup: Bool?
  public var inverted: Bool
  public var enabled: Bool
  public var amount: Float
  public var adjustments: [String: Float]

  public init(id: UUID = UUID(), gradientID: UUID = UUID(), name: String, gradientName: String = "Linear Gradient 1",
    full: PathPoint, zero: PathPoint, inverted: Bool = false, enabled: Bool = true, amount: Float = 1,
    adjustments: [String: Float] = [:], radial: RawRadialGradient? = nil,
    primaryOperation: RawMaskOperation? = nil, primaryEnabled: Bool? = nil,
    additionalComponents: [RawMaskComponent]? = nil, luminance: RawLuminanceRange? = nil,
    colorRange: RawColorRange? = nil, brush: RawBrushMask? = nil, automatic: RawAutomaticMask? = nil) {
    self.id = id
    self.gradientID = gradientID
    self.name = name
    self.gradientName = gradientName
    self.full = full
    self.zero = zero
    self.radial = radial
    self.luminance = luminance
    self.colorRange = colorRange
    self.brush = brush
    self.automatic = automatic
    self.primaryOperation = primaryOperation
    self.primaryEnabled = primaryEnabled
    self.additionalComponents = additionalComponents
    self.inverted = inverted
    self.enabled = enabled
    self.amount = amount
    self.adjustments = adjustments
  }

  public static let maximumCount = 32
  public static let maximumNameBytes = 128
  public static let spatialEffectsArchiveVersion = 114
  public static let localSharpnessArchiveVersion = 115

  var hasLocalSharpness: Bool { adjustments[Adjustment.sharpness.rawValue] != nil }

  var hasSpatialEffects: Bool {
    adjustments[Adjustment.texture.rawValue] != nil
      || adjustments[Adjustment.clarity.rawValue] != nil
      || adjustments[Adjustment.dehaze.rawValue] != nil
  }

  static func validateGroups(_ masks: [Self]?) throws {
    guard let masks else { return }
    guard masks.count <= maximumCount, Set(masks.map(\.id)).count == masks.count else {
      throw CraftError.invalid("Use unique identifiers for the Camera Raw mask groups.")
    }
    for mask in masks { try mask.validate() }
  }

  public subscript(adjustment: Adjustment) -> Float {
    get { adjustments[adjustment.rawValue] ?? 0 }
    set {
      if newValue == 0 { adjustments.removeValue(forKey: adjustment.rawValue) }
      else { adjustments[adjustment.rawValue] = newValue }
    }
  }

  public func validate() throws {
    let components = orderedComponents
    if emptyGroup == true {
      let placeholder = removingAllComponents()
      guard self == placeholder else {
        throw CraftError.invalid("An empty RAW mask group cannot carry component settings.")
      }
    }
    guard Set(components.map(\.id)).count == components.count else {
      throw CraftError.invalid("Use unique component identifiers within each RAW mask.")
    }
    guard !name.isEmpty, name.utf8.count <= Self.maximumNameBytes, (0...2).contains(amount) else {
      throw CraftError.invalid("Choose a named RAW mask and an amount from 0 to 200%.")
    }
    for component in components { try component.validate() }
    for (key, value) in adjustments {
      guard let control = Adjustment(rawValue: key), control.range.contains(value) else {
        throw CraftError.invalid("Invalid Camera Raw gradient adjustment.")
      }
    }
  }

  package var primaryComponent: RawMaskComponent {
    get {
      RawMaskComponent(id: gradientID, name: gradientName, full: full, zero: zero, radial: radial,
        inverted: inverted, enabled: primaryEnabled ?? true, operation: primaryOperation ?? .add,
        luminance: luminance, colorRange: colorRange, brush: brush, automatic: automatic)
    }
    set {
      gradientName = newValue.name
      full = newValue.full
      zero = newValue.zero
      radial = newValue.radial
      luminance = newValue.luminance
      colorRange = newValue.colorRange
      brush = newValue.brush
      automatic = newValue.automatic
      inverted = newValue.inverted
      primaryOperation = newValue.operation == .add ? nil : newValue.operation
      primaryEnabled = newValue.enabled ? nil : false
    }
  }

  package func transformed(_ transform: Transform2D, widthScale: Double) throws -> Self {
    guard emptyGroup != true else { return self }
    var result = self
    result.primaryComponent = try primaryComponent.transformed(transform, widthScale: widthScale)
    result.additionalComponents = try additionalComponents?.map { try $0.transformed(transform, widthScale: widthScale) }
    return result
  }

  package var orderedComponents: [RawMaskComponent] {
    emptyGroup == true ? [] : [primaryComponent] + (additionalComponents ?? [])
  }

  package func removingAllComponents(groupID: UUID? = nil, groupName: String? = nil) -> Self {
    let id = groupID ?? self.id
    // Keep the legacy geometry fields inert when a reader sees the supplemental XMP.
    var group = Self(id: id, gradientID: id, name: groupName ?? name, gradientName: "Empty",
      full: PathPoint(0, 0), zero: PathPoint(1, 1), enabled: enabled, amount: amount,
      adjustments: adjustments, primaryEnabled: false)
    group.emptyGroup = true
    return group
  }

  package func replacingComponents(_ primary: RawMaskComponent, remaining: ArraySlice<RawMaskComponent>,
    groupID: UUID? = nil, groupName: String? = nil) -> Self {
    Self(id: groupID ?? id, gradientID: primary.id, name: groupName ?? name, gradientName: primary.name,
      full: primary.full, zero: primary.zero, inverted: primary.inverted, enabled: enabled, amount: amount,
      adjustments: adjustments, radial: primary.radial, primaryOperation: primary.operation == .add ? nil : primary.operation,
      primaryEnabled: primary.enabled ? nil : false, additionalComponents: remaining.isEmpty ? nil : Array(remaining),
      luminance: primary.luminance, colorRange: primary.colorRange, brush: primary.brush, automatic: primary.automatic)
  }

  package var canInvertGroup: Bool { orderedComponents.contains(where: Self.contributesCoverage) }

  private static func contributesCoverage(_ component: RawMaskComponent) -> Bool {
    component.enabled && component.operation == .add && component.automatic?.unavailableCoverage != true
  }

  package func invertingGroup() throws -> Self {
    var components = orderedComponents
    guard let start = components.firstIndex(where: Self.contributesCoverage) else {
      throw CraftError.invalid("Enable a component with coverage to invert this RAW mask.")
    }
    // Complement each accumulated step. Add and Subtract exchange roles; an
    // Intersection adds the complement of its operand. The first Add seeds the fold.
    components[start].inverted.toggle()
    for index in components.indices.dropFirst(start + 1) {
      switch components[index].operation {
      case .add where components[index].inverted:
        components[index].operation = .intersect
        components[index].inverted = false
      case .add: components[index].operation = .subtract
      case .subtract: components[index].operation = .add
      case .intersect:
        components[index].operation = .add
        components[index].inverted.toggle()
      }
    }
    return replacingComponents(components[0], remaining: components.dropFirst())
  }


  package var requiresLuminance: Bool { orderedComponents.contains { $0.enabled && $0.luminance != nil } }

  package var requiresColorRange: Bool { orderedComponents.contains { $0.enabled && $0.colorRange != nil } }

  package var requiresColorSamples: Bool {
    orderedComponents.contains { $0.enabled && ($0.colorRange != nil || $0.brush?.requiresColorSamples == true) }
  }

  package var hasPeopleFallback: Bool {
    orderedComponents.contains { component in
      (component.automatic?.region == .people && component.automatic?.unavailableCoverage == true)
        || component.automatic?.peopleRecipe?.matchedPersonIndex != nil
    }
  }

  package var hasUnavailableAutomaticCoverage: Bool {
    orderedComponents.contains {
      guard let automatic = $0.automatic else { return false }
      return automatic.region != .people && automatic.unavailableCoverage == true
    }
  }

  package var isIdentity: Bool { emptyGroup == true || !enabled || amount == 0 || adjustments.values.allSatisfy { $0 == 0 } }

  package var colorSettings: CameraRawSettings {
    var result = CameraRawSettings()
    for control in Adjustment.allCases where control != .sharpness {
      result[control.rawValue] = self[control] * amount
    }
    // The adjustment engine admits ±5 EV. A boosted local correction uses
    // successive exposures when its effective value exceeds that range.
    result.exposure = min(5, max(-5, result.exposure))
    for control in Adjustment.allCases where control != .exposure && control != .sharpness {
      result[control.rawValue] = min(100, max(-100, result[control.rawValue]))
    }
    return result
  }

  /// Sample a gradient perpendicular to its controls in square-pixel space.
  package func progress(at point: PathPoint, size: CGSize) -> Double {
    Self.progress(at: point, size: size, full: full, zero: zero)
  }

  static func progress(at point: PathPoint, size: CGSize, full: PathPoint, zero: PathPoint) -> Double {
    let x = (zero.x - full.x) * size.width
    let y = (zero.y - full.y) * size.height
    let lengthSquared = x * x + y * y
    guard lengthSquared > 0 else { return 0 }
    return ((point.x - full.x) * size.width * x + (point.y - full.y) * size.height * y) / lengthSquared
  }

  package func coverage(at point: PathPoint, size: CGSize, radialGeometry: RawRadialGeometry? = nil) -> Float {
    if let automatic {
      guard automatic.unavailableCoverage != true else { return 0 }
      let value = automatic.sampler().coverage(at: point)
      return inverted ? 1 - value : value
    }
    let geometry = radialGeometry ?? radial?.geometry(full: full, zero: zero, in: size)
    if radial != nil, geometry == nil { return 0 }
    return Self.sample(point, size: size, full: full, zero: zero, inverted: inverted, radialGeometry: geometry)
  }

  static func sample(_ point: PathPoint, size: CGSize, full: PathPoint, zero: PathPoint,
    inverted: Bool, radialGeometry: RawRadialGeometry?) -> Float {
    if let radialGeometry {
      let interior = radialGeometry.interiorCoverage(at: point)
      return inverted ? 1 - interior : interior
    }
    let t = Float(min(1, max(0, progress(at: point, size: size, full: full, zero: zero))))
    let eased = t * t * (3 - 2 * t)
    return inverted ? eased : 1 - eased
  }
}

/// The original public spelling remains available for existing Swift clients.
public typealias RawLinearMask = RawLocalMask

public struct RawRadialGradient: Codable, Equatable, Sendable {
  public var angleDegrees: Double
  public var feather: Double

  public init(angleDegrees: Double = 0, feather: Double = 50) {
    self.angleDegrees = angleDegrees
    self.feather = feather
  }

  package func validate() throws {
    guard (-360...360).contains(angleDegrees), (0...100).contains(feather) else {
      throw CraftError.invalid("Choose a valid RAW radial angle and a feather from 0 to 100.")
    }
  }

  package func geometry(full: PathPoint, zero: PathPoint, in size: CGSize) -> RawRadialGeometry? {
    let angle = angleDegrees * .pi / 180
    let cosine = cos(angle)
    let sine = sin(angle)
    let x = (zero.x - full.x) * size.width / 2
    let y = (zero.y - full.y) * size.height / 2
    let radii = CGSize(width: abs(cosine * x + sine * y), height: abs(-sine * x + cosine * y))
    guard size.width > 0, size.height > 0, radii.width > 0.000_001, radii.height > 0.000_001 else { return nil }
    let center = PathPoint((full.x + zero.x) / 2, (full.y + zero.y) / 2)
    return RawRadialGeometry(center: center, radii: radii, size: size, angleDegrees: angleDegrees, feather: feather)
  }
}

package struct RawRadialGeometry {
  package let center: PathPoint
  package let radii: CGSize
  private let size: CGSize
  private let cosine: Double
  private let sine: Double
  private let feather: RawRadialFeather

  package var outerRadius: Double { feather.outerRadius }

  package init(center: PathPoint, radii: CGSize, size: CGSize, angleDegrees: Double, feather: Double = 0) {
    self.center = center
    self.radii = radii
    self.size = size
    self.feather = RawRadialFeather(amount: feather)
    let angle = angleDegrees * .pi / 180
    cosine = cos(angle)
    sine = sin(angle)
  }

  package func point(x: Double, y: Double) -> PathPoint {
    let u = x * radii.width
    let v = y * radii.height
    return PathPoint(center.x + (cosine * u - sine * v) / size.width,
      center.y + (sine * u + cosine * v) / size.height)
  }

  package func axes(at point: PathPoint) -> CGPoint {
    let x = (point.x - center.x) * size.width
    let y = (point.y - center.y) * size.height
    return CGPoint(x: cosine * x + sine * y, y: -sine * x + cosine * y)
  }

  func interiorCoverage(at point: PathPoint) -> Float {
    let location = axes(at: point)
    return feather.coverage(at: hypot(location.x / radii.width, location.y / radii.height))
  }
}

struct CameraRawLocalSharpness {
  private struct Correction {
    let amount: Float
    let coverage: RawMaskCoverage
    let luminance: CameraRawScalarPlane?
    let color: RawColorSamplePlane?
  }

  private let corrections: [Correction]
  private let width: Int
  private let height: Int
  let canSharpen: Bool
  let canSoften: Bool

  init?(masks: [RawLinearMask], width: Int, height: Int, globalAmount: Float,
    luminance: CameraRawScalarPlane?, color: RawColorSamplePlane?) throws {
    let size = CGSize(width: width, height: height)
    let bounds = IntRect(x: 0, y: 0, width: width, height: height)
    let corrections: [Correction] = try masks.compactMap { mask in
      let amount = mask[.sharpness] * mask.amount
      guard !mask.isIdentity, amount != 0 else { return nil }
      let light = mask.requiresLuminance ? luminance : nil
      let colorSamples = mask.requiresColorSamples ? color : nil
      let coverage = try RawMaskCoverage(mask: mask, size: size, includesLuminance: light != nil, colorPlane: colorSamples)
      guard !coverage.isOutside(bounds) else { return nil }
      return Correction(amount: amount, coverage: coverage, luminance: light, color: colorSamples)
    }
    let canSharpen = corrections.contains { $0.amount > 0 }
    let negativeTotal = corrections.reduce(Float.zero) { $0 + min(0, $1.amount) }
    let canSoften = negativeTotal < -50
    guard canSharpen || canSoften || (globalAmount > 0 && negativeTotal < 0) else { return nil }
    self.corrections = corrections
    self.width = width
    self.height = height
    self.canSharpen = canSharpen
    self.canSoften = canSoften
  }

  func amount(at index: Int) -> Float {
    let point = PathPoint((Double(index % width) + 0.5) / Double(width),
      (Double(index / width) + 0.5) / Double(height))
    let amount = corrections.reduce(Float.zero) { sum, correction in
      sum + correction.amount * correction.coverage.coverage(at: point,
        luminance: correction.luminance?[index], color: correction.color?[index])
    }
    return min(100, max(-100, amount))
  }
}

package enum RawLinearMaskRenderer {
  package static func develop(_ source: Surface, masks: [RawLinearMask],
    luminance: CameraRawScalarPlane? = nil, colorPlane: RawColorSamplePlane? = nil, maximumPixels: Int,
    renderedRGB: Bool = false, globalSettings: CameraRawSettings = .init()) throws -> Surface {
    if let luminance, (luminance.width != source.width || luminance.height != source.height) {
      throw CraftError.invalid("Camera Raw luminance samples do not match the source dimensions.")
    }
    if let colorPlane, (colorPlane.width != source.width || colorPlane.height != source.height) {
      throw CraftError.invalid("Camera Raw color samples do not match the source dimensions.")
    }
    let calibratedExposure = renderedRGB && source.depth != .f32 && source.colorEncoding == .sRGB
    let size = CGSize(width: source.width, height: source.height)
    let bounds = IntRect(x: 0, y: 0, width: source.width, height: source.height)
    let sharpness = try CameraRawLocalSharpness(masks: masks, width: source.width, height: source.height,
      globalAmount: globalSettings.sharpenAmount, luminance: luminance, color: colorPlane)
    var unblurred = globalSettings
    unblurred.lensBlur = nil
    var result = try CameraRawEngine.develop(source, settings: unblurred,
      localSharpness: sharpness, maximumPixels: maximumPixels)
    for mask in masks where !mask.isIdentity {
      var settings = mask.colorSettings
      let exposure = mask[.exposure] * mask.amount
      if settings.isIdentity && exposure == 0 { continue }
      let light = mask.requiresLuminance ? luminance : nil
      let color = mask.requiresColorSamples ? colorPlane : nil
      let coverage = try RawMaskCoverage(mask: mask, size: size, includesLuminance: light != nil, colorPlane: color)
      if coverage.isOutside(bounds) { continue }
      if calibratedExposure && exposure != 0 {
        result = try renderExposure(result, stops: exposure, coverage: coverage, luminance: light, colorPlane: color)
        settings.exposure = 0
        if settings.isIdentity { continue }
      }
      let extraExposure = calibratedExposure ? 0 : exposure - settings.exposure
      var corrected = try CameraRawEngine.develop(result, settings: settings, maximumPixels: maximumPixels)
      if extraExposure != 0 {
        var exposure = CameraRawSettings()
        exposure.exposure = extraExposure
        corrected = try CameraRawEngine.develop(corrected, settings: exposure, maximumPixels: maximumPixels)
      }
      result = try blend(result, corrected: corrected, coverage: coverage, luminance: light, colorPlane: color)
    }
    if let lensBlur = globalSettings.lensBlur, lensBlur.amount > 0 {
      return try CameraRawLensBlur.render(result, settings: lensBlur)
    }
    return result
  }

  private static func renderExposure(_ source: Surface, stops: Float, coverage: RawMaskCoverage,
    luminance: CameraRawScalarPlane?, colorPlane: RawColorSamplePlane?) throws -> Surface {
    let size = coverage.size
    let width = source.width
    func render(_ patch: Surface, left: Int, top: Int) throws -> Surface {
      let bounds = IntRect(x: 0, y: 0, width: patch.width, height: patch.height)
      return try patch.compositingPixels(in: bounds) { px, py, pixel in
        let x = left + px, y = top + py
        let point = PathPoint((Double(x) + 0.5) / size.width, (Double(y) + 0.5) / size.height)
        let index = y * width + x
        let weight = coverage.coverage(at: point, luminance: luminance?[index], color: colorPlane?[index])
        guard weight > 0 else { return nil }
        return RenderedCameraRawExposure.apply(pixel, stops: stops * weight)
      }
    }
    return try renderCoveredPatches(source, coverage: coverage, render: render)
  }

  private static func blend(_ source: Surface, corrected: Surface, coverage: RawMaskCoverage,
    luminance: CameraRawScalarPlane?, colorPlane: RawColorSamplePlane?) throws -> Surface {
    let size = coverage.size
    let sourceWidth = source.width
    func mix(_ original: Surface, left: Int, top: Int) throws -> Surface {
      var band = original
      let width = original.width
      for row in 0..<original.height {
        try Task.checkCancellation()
        let y = top + row
        for column in 0..<width {
          let x = left + column
          let point = PathPoint((Double(x) + 0.5) / size.width, (Double(y) + 0.5) / size.height)
          let index = y * sourceWidth + x
          let weight = coverage.coverage(at: point, luminance: luminance?[index], color: colorPlane?[index])
          guard weight > 0 else { continue }
          if weight == 1 {
            band.setPixel(x: column, y: row, corrected.pixel(x: x, y: y))
            continue
          }
          let base = original.linearPixel(x: column, y: row)
          let edit = corrected.linearPixel(x: x, y: y)
          band.setLinearPixel(x: column, y: row, Pixel(base.r + (edit.r - base.r) * weight,
            base.g + (edit.g - base.g) * weight, base.b + (edit.b - base.b) * weight, base.a))
        }
      }
      return band
    }
    return try renderCoveredPatches(source, coverage: coverage, render: mix)
  }

  private static func renderCoveredPatches(_ source: Surface, coverage: RawMaskCoverage,
    render: (Surface, Int, Int) throws -> Surface) throws -> Surface {
    let width = source.width
    guard width * source.height > Surface.maximumDensePixels else { return try render(source, 0, 0) }
    let paged = try Surface.PagedBuilder(template: source.reframedImplicitValue(width: width, height: source.height))
    for top in stride(from: 0, to: source.height, by: Surface.tileSide) {
      let height = min(Surface.tileSide, source.height - top)
      for left in stride(from: 0, to: width, by: 2048) {
        try Task.checkCancellation()
        let bounds = IntRect(x: left, y: top, width: min(2048, width - left), height: height)
        let patch = try source.cropped(to: bounds)
        let result = coverage.isOutside(bounds) ? patch : try render(patch, left, top)
        try paged.append(result, atX: left, atY: top)
      }
    }
    return try paged.finish()
  }
}
