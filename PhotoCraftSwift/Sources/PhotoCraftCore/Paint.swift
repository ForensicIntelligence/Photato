import Foundation

public struct StrokePoint: Codable, Equatable, Sendable {
  public var x: Double
  public var y: Double
  public var pressure: Float
  public var tiltX: Double?
  public var tiltY: Double?
  public var rotation: Double?
  public var wheel: Double?
  /// Monotonic time in milliseconds from the beginning of the stroke.
  public var time: Double?
  public init(x: Double, y: Double, pressure: Float = 1, tiltX: Double? = nil, tiltY: Double? = nil, rotation: Double? = nil, wheel: Double? = nil, time: Double? = nil) {
    self.tiltX=tiltX;self.tiltY=tiltY;self.rotation=rotation;self.wheel=wheel;self.time=time
    self.x = x
    self.y = y
    self.pressure = pressure
  }
}
public struct Brush: Codable, Equatable, Sendable {
  public static let diameterRange: ClosedRange<Double> = 0.5...5_000
  static let legacyDiameterRange: ClosedRange<Double> = 0.5...2_048
  var supportedDiameterRange: ClosedRange<Double> { settings == nil ? Self.legacyDiameterRange : Self.diameterRange }

  public var size: Double = 30
  public var hardness: Float = 0.8
  public var opacity: Float = 1
  public var color: Pixel = Pixel(0.3, 0.45, 0.95)
  public var erase = false
  public var backgroundColor: Pixel?
  // Keep Command's associated brush value small. The large settings value lives
  // in immutable indirect storage, preserving value semantics across snapshots.
  private indirect enum SettingsStorage:Equatable,Sendable { case value(BrushSettings) }
  private var storedSettings:SettingsStorage?
  public var settings:BrushSettings? {
    get { if case .value(let value)=storedSettings { return value };return nil }
    set { storedSettings=newValue.map{.value($0)} }
  }
  public init() {}
  private enum CodingKeys:String,CodingKey { case size,hardness,opacity,color,erase,backgroundColor,settings }
  public init(from decoder:any Decoder)throws {
    let c=try decoder.container(keyedBy:CodingKeys.self)
    size=try c.decode(Double.self,forKey:.size);hardness=try c.decode(Float.self,forKey:.hardness)
    opacity=try c.decode(Float.self,forKey:.opacity);color=try c.decode(Pixel.self,forKey:.color);erase=try c.decode(Bool.self,forKey:.erase)
    backgroundColor=try c.decodeIfPresent(Pixel.self,forKey:.backgroundColor)
    settings=try c.decodeIfPresent(BrushSettings.self,forKey:.settings)
  }
  public func encode(to encoder:any Encoder)throws {
    var c=encoder.container(keyedBy:CodingKeys.self)
    try c.encode(size,forKey:.size);try c.encode(hardness,forKey:.hardness);try c.encode(opacity,forKey:.opacity);try c.encode(color,forKey:.color);try c.encode(erase,forKey:.erase)
    try c.encodeIfPresent(backgroundColor,forKey:.backgroundColor);try c.encodeIfPresent(settings,forKey:.settings)
  }
}
extension CraftDocument {
  /// Called by desktop, automation and replay before a special paint stroke
  /// can alter pixels. A new ordinary layer has its own effective protection.
  public func validateBrushPaintModeTarget(layerID: UUID) throws {
    guard depth != .f32, DocumentColorMode.componentModes.contains(colorMode) else {
      throw CraftError.unsupported("Behind and Clear require an 8- or 16-bit document with layer transparency.")
    }
    guard let layer = layers.first(where: { $0.id == layerID }) else { throw CraftError.invalid("Choose a pixel layer.") }
    guard !layer.isBackground, !isImageLocked(layerID), !isTransparencyLocked(layerID) else {
      throw CraftError.invalid("Unlock the layer and its transparency before using Behind or Clear.")
    }
  }
}

public enum Painter {
  public static func stroke(
    surface: inout Surface, points: [StrokePoint], brush: Brush, selection: IntRect? = nil,
    selectionMask: SelectionMask? = nil, offsetX: Int = 0, offsetY: Int = 0,
    transform: Transform2D? = nil, grayscaleMask: Bool = false,
    preserveTransparency: Bool = false
  ) throws {
    if brush.settings != nil {
      try BrushPainter.stroke(surface: &surface, points: points, brush: brush, selection: selection, selectionMask: selectionMask, transform: transform ?? .translation(Double(offsetX),Double(offsetY)), grayscaleMask: grayscaleMask, preserveTransparency: preserveTransparency)
      return
    }
    guard brush.size.isFinite, Brush.legacyDiameterRange.contains(brush.size), brush.hardness.isFinite,
      (0...1).contains(brush.hardness), brush.opacity.isFinite, (0...1).contains(brush.opacity),
      brush.color.isFinite, brush.backgroundColor?.isFinite != false, points.count <= 100_000
    else { throw CraftError.invalid("Invalid brush settings or stroke size.") }
    for p in points {
      guard p.x.isFinite, p.y.isFinite, abs(p.x) <= 1_000_000, abs(p.y) <= 1_000_000,
        p.pressure.isFinite, (0...1).contains(p.pressure)
      else { throw CraftError.invalid("Invalid stroke sample.") }
    }
    let matrix = transform ?? .translation(Double(offsetX), Double(offsetY))
    let inverse = try matrix.inverted()
    let original = surface
    var coverage: [Int: Float] = [:]
    func dab(_ p: StrokePoint) {
      guard p.pressure > 0 else { return }
      let tx = (p.tiltX ?? 0) / 90.0
      let ty = (p.tiltY ?? 0) / 90.0
      let tiltMag = min(1.0, hypot(tx, ty))
      let hasStylusShape = tiltMag > 0.05 || p.rotation != nil
      let majorRadius = max(0.25, brush.size * Double(p.pressure) * (1.0 + 0.35 * tiltMag) / 2.0)
      let minorRadius = max(0.25, majorRadius * (1.0 - 0.55 * tiltMag))
      let nibAngle: Double
      if let rot = p.rotation, rot.isFinite {
        nibAngle = rot * .pi / 180.0
      } else if tiltMag > 0.05 {
        nibAngle = atan2(ty, tx)
      } else {
        nibAngle = 0
      }
      let cosA = cos(nibAngle)
      let sinA = sin(nibAngle)
      let radius = majorRadius
      let center = inverse.point(p.x, p.y)
      let rx = radius * hypot(inverse.a, inverse.c)
      let ry = radius * hypot(inverse.b, inverse.d)
      let x0 = Int(max(0, min(Double(surface.width), floor(center.x - rx))))
      let x1 = Int(max(-1, min(Double(surface.width - 1), ceil(center.x + rx))))
      let y0 = Int(max(0, min(Double(surface.height), floor(center.y - ry))))
      let y1 = Int(max(-1, min(Double(surface.height - 1), ceil(center.y + ry))))
      guard x0 <= x1, y0 <= y1 else { return }
      for y in y0...y1 {
        for x in x0...x1 {
          let point = matrix.point(Double(x) + 0.5, Double(y) + 0.5)
          let dx = Int(floor(point.x))
          let dy = Int(floor(point.y))
          if let selection, !selection.contains(dx, dy) { continue }
          let selectionCoverage = selectionMask?.coverage(x: dx, y: dy) ?? 1
          guard selectionCoverage > 0 else { continue }
          let ox = point.x - p.x
          let oy = point.y - p.y
          let d: Float
          if hasStylusShape && tiltMag > 0.05 {
            let rxLocal = ox * cosA + oy * sinA
            let ryLocal = -ox * sinA + oy * cosA
            d = Float(hypot(rxLocal / majorRadius, ryLocal / minorRadius))
          } else {
            d = Float(hypot(ox, oy) / radius)
          }
          guard d <= 1 else { continue }
          let edge =
            brush.hardness >= 0.999
            ? Float(min(1, max(0, (1 - Double(d)) * radius + 0.5)))
            : unit((1 - d) / max(0.001, 1 - brush.hardness))
          let key = y * surface.width + x
          let alpha = max(
            coverage[key] ?? 0, edge * brush.opacity * brush.color.a * selectionCoverage)
          coverage[key] = alpha
          var before = original.pixel(x: x, y: y)
          if preserveTransparency && !grayscaleMask && before.a <= 0 { continue }
          if grayscaleMask {
            let v = unit(before.r)
            before = Pixel(v, v, v)
          }
          if preserveTransparency && !grayscaleMask {
            var ink = brush.erase ? (brush.backgroundColor ?? .white) : brush.color
            ink.a = alpha
            surface.setPixel(x: x, y: y,
              ProtectedPixels.composite(.normal, backdrop: before, source: ink))
          } else if brush.erase {
            surface.setPixel(
              x: x, y: y, Pixel(before.r, before.g, before.b, before.a * (1 - alpha)))
          } else {
            var ink = brush.color
            ink.a = alpha
            surface.setPixel(x: x, y: y, BlendMode.normal.composite(backdrop: before, source: ink))
          }
        }
      }
    }
    guard let first = points.first else { return }
    dab(first)
    var previous = first
    var dabCount = 1
    for p in points.dropFirst() {
      let distance = hypot(p.x - previous.x, p.y - previous.y)
      let count = max(1, Int(ceil(distance / max(0.5, brush.size * 0.12))))
      dabCount += count
      guard dabCount <= 200_000 else { throw CraftError.invalid("Stroke is too long.") }
      for i in 1...count {
        let t = Double(i) / Double(count)
        dab(
          StrokePoint(
            x: previous.x + (p.x - previous.x) * t, y: previous.y + (p.y - previous.y) * t,
            pressure: previous.pressure + (p.pressure - previous.pressure) * Float(t)))
      }
      previous = p
    }
  }
}
