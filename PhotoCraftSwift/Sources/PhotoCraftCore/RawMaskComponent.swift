import Foundation

/// Coverage operations used by an editable Camera Raw mask group.
public enum RawMaskOperation: String, CaseIterable, Codable, Hashable, Sendable {
  case add, subtract, intersect

  package func combining(_ current: Float, with value: Float) -> Float {
    switch self {
    case .add: current + (1 - current) * value
    case .subtract: current * (1 - value)
    case .intersect: current * value
    }
  }
}

public struct RawMaskComponent: Identifiable, Codable, Equatable, Sendable {
  public let id: UUID
  public var name: String
  public var full: PathPoint
  public var zero: PathPoint
  public var radial: RawRadialGradient?
  public var luminance: RawLuminanceRange?
  public var colorRange: RawColorRange?
  public var brush: RawBrushMask?
  public var automatic: RawAutomaticMask?
  public var inverted: Bool
  public var enabled: Bool
  public var operation: RawMaskOperation

  public init(id: UUID = UUID(), name: String, full: PathPoint, zero: PathPoint,
    radial: RawRadialGradient? = nil, inverted: Bool = false, enabled: Bool = true,
    operation: RawMaskOperation = .add, luminance: RawLuminanceRange? = nil,
    colorRange: RawColorRange? = nil, brush: RawBrushMask? = nil, automatic: RawAutomaticMask? = nil) {
    self.id = id
    self.name = name
    self.full = full
    self.zero = zero
    self.radial = radial
    self.luminance = luminance
    self.colorRange = colorRange
    self.brush = brush
    self.automatic = automatic
    self.inverted = inverted
    self.enabled = enabled
    self.operation = operation
  }

  package func validate() throws {
    guard !name.isEmpty, name.utf8.count <= RawLocalMask.maximumNameBytes else {
      throw CraftError.invalid("Choose a name for the RAW mask component.")
    }
    guard [full.x, full.y, zero.x, zero.y].allSatisfy({ (-2...3).contains($0) }) else {
      throw CraftError.invalid("The RAW mask coordinates fall outside the supported range.")
    }
    let shapeTypes = [radial != nil, luminance != nil, colorRange != nil, brush != nil, automatic != nil].filter { $0 }
    guard shapeTypes.count <= 1 else {
      throw CraftError.invalid("Choose a single RAW mask component type.")
    }
    if luminance != nil || colorRange != nil || brush != nil || automatic != nil { return }
    guard hypot(full.x - zero.x, full.y - zero.y) >= 0.000_01 else {
      throw CraftError.invalid("Choose a named RAW gradient with distinct endpoints.")
    }
    try radial?.validate()
  }

  package var movesOnCopy: Bool { luminance == nil && colorRange == nil && automatic == nil }

  package var copyBounds: CGRect {
    var minimumX = min(full.x, zero.x), maximumX = max(full.x, zero.x)
    var minimumY = min(full.y, zero.y), maximumY = max(full.y, zero.y)
    if let brush, let first = brush.strokes.first?.dabs.first?.point {
      minimumX = first.x; maximumX = first.x
      minimumY = first.y; maximumY = first.y
      for stroke in brush.strokes {
        for dab in stroke.dabs {
          minimumX = min(minimumX, dab.point.x); maximumX = max(maximumX, dab.point.x)
          minimumY = min(minimumY, dab.point.y); maximumY = max(maximumY, dab.point.y)
        }
      }
    }
    return CGRect(x: minimumX, y: minimumY, width: maximumX - minimumX, height: maximumY - minimumY)
  }

  package func duplicated(name: String, offset: PathPoint) throws -> Self {
    let geometry: Self
    if movesOnCopy && (offset.x != 0 || offset.y != 0) {
      let bounds = copyBounds
      let x = min(3 - bounds.maxX, max(-2 - bounds.minX, offset.x))
      let y = min(3 - bounds.maxY, max(-2 - bounds.minY, offset.y))
      geometry = try transformed(.translation(x, y), widthScale: 1)
    } else {
      geometry = self
    }
    return Self(name: name, full: geometry.full, zero: geometry.zero,
      radial: radial, inverted: inverted, enabled: enabled, operation: operation,
      luminance: geometry.luminance, colorRange: geometry.colorRange, brush: geometry.brush, automatic: geometry.automatic)
  }

  package func transformed(_ transform: Transform2D, widthScale: Double) throws -> Self {
    var result = self
    if let automatic {
      result.automatic = try automatic.transformed(transform, widthScale: widthScale)
      return result
    }
    if let brush {
      result.brush = try brush.transformed(transform, radiusScale: widthScale)
      return result
    }
    if let colorRange {
      result.colorRange = (try? colorRange.transformed(transform)) ?? colorRange
      return result
    }
    if let range = luminance {
      if let points = range.samplePoints {
        result.luminance = (try? RawLuminanceRange(lowerFeather: range.lowerFeather, lowerFull: range.lowerFull,
          upperFull: range.upperFull, upperFeather: range.upperFeather,
          samplePoints: points.map { $0.transformed(transform) })) ?? range
      }
      return result
    }
    result.full = full.transformed(transform)
    result.zero = zero.transformed(transform)
    if var radial {
      let angle = radial.angleDegrees * .pi / 180
      let x = cos(angle), y = sin(angle)
      radial.angleDegrees = atan2(transform.b * x + transform.d * y,
        transform.a * x + transform.c * y) * 180 / .pi
      result.radial = radial
    }
    return result
  }
}

/// Geometry prepared once per render and shared by the RGB and sensor-exposure passes.
package struct RawMaskCoverage {
  private struct PreparedComponent {
    let component: RawMaskComponent
    let radial: RawRadialGeometry?
    let color: RawColorRangeCoverage?
    let brush: RawBrushCoverage?
    let automatic: RawAutomaticMaskCoverage?
  }

  let size: CGSize
  private let components: [PreparedComponent]

  package init(mask: RawLocalMask, size: CGSize, includesLuminance: Bool = false,
    colorPlane: RawColorSamplePlane? = nil, allowsUnfilteredBrushPreview: Bool = false) throws {
    guard includesLuminance || !mask.requiresLuminance else {
      throw CraftError.invalid("The RAW luminance mask needs an exposure-neutral source.")
    }
    let needsColors = allowsUnfilteredBrushPreview ? mask.requiresColorRange : mask.requiresColorSamples
    guard colorPlane != nil || !needsColors else {
      throw CraftError.invalid("The RAW color mask needs exposure-neutral source colors.")
    }
    guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
      throw CraftError.invalid("The RAW mask needs valid sensor dimensions.")
    }
    self.size = size
    components = try mask.orderedComponents.filter(\.enabled).map { component in
      let radial = component.radial?.geometry(full: component.full, zero: component.zero, in: size)
      if component.radial != nil, radial == nil {
        throw CraftError.invalid("The RAW radial gradient has an empty axis.")
      }
      let color = component.colorRange.flatMap { range in
        colorPlane.map { RawColorRangeCoverage(range: range, plane: $0) }
      }
      let brush = component.brush.map { RawBrushCoverage($0, size: size, colors: colorPlane) }
      return PreparedComponent(component: component, radial: radial, color: color, brush: brush,
        automatic: component.automatic?.sampler())
    }
  }

  package func coverage(at point: PathPoint, luminance: Float? = nil, color: SIMD3<Float>? = nil) -> Float {
    components.reduce(0) { current, item in
      let component = item.component
      let value: Float
      if component.automatic?.unavailableCoverage == true {
        value = 0
      } else if let automatic = item.automatic {
        let coverage = automatic.coverage(at: point)
        value = component.inverted ? 1 - coverage : coverage
      } else if let brush = item.brush {
        let coverage = brush.coverage(at: point, color: color)
        value = component.inverted ? 1 - coverage : coverage
      } else if let model = item.color, let color {
        let coverage = model.coverage(at: color)
        value = component.inverted ? 1 - coverage : coverage
      } else if let range = component.luminance, let luminance {
        let coverage = range.coverage(at: luminance)
        value = component.inverted ? 1 - coverage : coverage
      } else {
        guard component.luminance == nil, component.colorRange == nil else { return current }
        value = RawLocalMask.sample(point, size: size, full: component.full,
          zero: component.zero, inverted: component.inverted, radialGeometry: item.radial)
      }
      return component.operation.combining(current, with: value)
    }
  }

  /// For one linear gradient, projection onto its axis is monotone in each coordinate.
  /// Checking the extreme pixel center proves that the entire patch is outside the mask.
  func isOutside(_ bounds: IntRect) -> Bool {
    if components.isEmpty { return true }
    guard components.count == 1, let item = components.first else { return false }
    let component = item.component
    guard component.operation == .add, component.radial == nil,
      component.luminance == nil, component.colorRange == nil,
      component.brush == nil, component.automatic == nil else { return false }
    let maximum = component.inverted
    let x = ((component.zero.x >= component.full.x) == maximum) ? bounds.x + bounds.width - 1 : bounds.x
    let y = ((component.zero.y >= component.full.y) == maximum) ? bounds.y + bounds.height - 1 : bounds.y
    let point = PathPoint((Double(x) + 0.5) / size.width, (Double(y) + 0.5) / size.height)
    let position = RawLocalMask.progress(at: point, size: size, full: component.full, zero: component.zero)
    return maximum ? position <= 0 : position >= 1
  }
}
