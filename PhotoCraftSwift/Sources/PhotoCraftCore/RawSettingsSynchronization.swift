import Foundation

package enum RawSettingsGroup: String, CaseIterable, Codable, Sendable {
  case sensor = "Sensor"
  case light = "Light"
  case color = "Color"
  case effects = "Effects"
  case curve = "Curve"
  case mixer = "Color Mixer"
  case grading = "Color Grading"
  case detail = "Detail"
  case geometry = "Geometry"
  case cropAndGeometry = "Crop & Geometry"
  case masking = "Masking"
  case lensBlur = "Lens Blur"

  package static let filmstripGroups = allCases.filter { $0 != .geometry }
  package static let filmstripDefaults = Set(filmstripGroups).subtracting([.cropAndGeometry, .masking, .lensBlur])
}

package enum RawMaskSyncMode: String, CaseIterable, Sendable {
  case merge, replace
}

extension RawDevelopment {
  /// With no baseline this copies the chosen groups. With a baseline it applies
  /// only changed controls, keeping each destination's other adjustments.
  package func synchronizing(_ source: Self, groups: Set<RawSettingsGroup>,
    changesFrom before: Self? = nil) -> Self {
    func includes<Value: Equatable>(_ value: Value, _ original: (Self) -> Value) -> Bool {
      before.map { original($0) != value } ?? true
    }
    var result = self
    if groups.contains(.masking), before == nil { result.localMasks = source.localMasks }
    if groups.contains(.sensor) {
      func transfer<Value: Equatable>(_ key: WritableKeyPath<Self, Value>) {
        let value = source[keyPath: key]
        if includes(value, { $0[keyPath: key] }) { result[keyPath: key] = value }
      }
      transfer(\.temperature); transfer(\.tint); transfer(\.exposure)
      transfer(\.boost); transfer(\.shadowBoost); transfer(\.extendedRange)
      transfer(\.lensCorrection); transfer(\.highlightRecovery)
    }

    if groups.contains(.cropAndGeometry), includes(source.crop, { $0.crop }) {
      result.crop = source.crop
    }
    if groups.contains(.geometry) || groups.contains(.cropAndGeometry) {
      var geometry = result.geometry ?? .init()
      let incoming = source.geometry ?? .init()
      let original = before?.geometry ?? .init()
      for control in RawGeometrySettings.controls {
        let key = control.key
        if before == nil || incoming[keyPath: key] != original[keyPath: key] {
          geometry[keyPath: key] = incoming[keyPath: key]
        }
      }
      if before == nil || incoming.constrainCrop != original.constrainCrop { geometry.constrainCrop = incoming.constrainCrop }
      if before == nil || incoming.guided != original.guided {
        geometry.guided = incoming.guided
        if incoming.guided != nil { geometry.upright = nil }
      }
      if before == nil || incoming.upright != original.upright {
        geometry.upright = incoming.upright.map { RawAutomaticUpright(mode: $0.mode) }
        if incoming.upright != nil { geometry.guided = nil }
      }
      result.geometry = geometry.isIdentity && !geometry.constrainCrop ? nil : geometry
    }

    let rgb = source.adjustments
    var adjusted = result.adjustments
    for control in CameraRawSettings.controls {
      guard let group = RawSettingsGroup(rawValue: control.group), groups.contains(group),
        includes(rgb[control.key], { $0.adjustments[control.key] }) else { continue }
      adjusted[control.key] = rgb[control.key]
    }
    func copy<Value: Equatable>(_ key: WritableKeyPath<CameraRawSettings, Value>) {
      let value = rgb[keyPath: key]
      if includes(value, { $0.adjustments[keyPath: key] }) { adjusted[keyPath: key] = value }
    }
    if groups.contains(.effects) {
      copy(\.vignetteStyle); copy(\.seed)
    }
    if groups.contains(.curve) {
      copy(\.curveSplits); copy(\.pointCurve); copy(\.pointCurveRed); copy(\.pointCurveGreen); copy(\.pointCurveBlue)
    }
    if groups.contains(.mixer) {
      for index in 0..<8 {
        copy(\.hslHue[index]); copy(\.hslSat[index]); copy(\.hslLum[index])
      }
    }
    if groups.contains(.grading) {
      let wheels: [WritableKeyPath<CameraRawSettings, CameraRawSettings.Wheel>] = [
        \.gradeShadows, \.gradeMidtones, \.gradeHighlights, \.gradeGlobal,
      ]
      for wheel in wheels {
        copy(wheel.appending(path: \.hue))
        copy(wheel.appending(path: \.sat))
        copy(wheel.appending(path: \.lum))
      }
    }
    result.adjustments = adjusted
    return result
  }
}

extension RawCropBounds {
  /// Match the crop's scale relative to the sensor diagonal. Preserve its
  /// normalized center unless the frame must move or shrink to fit.
  package func synchronized(from source: CGSize, to target: CGSize) throws -> Self {
    guard source != target else { return self }
    let scale = hypot(target.width, target.height) / hypot(source.width, source.height)
    let spanX = (Double(right) - Double(left)) * source.width / target.width * scale
    let spanY = (Double(bottom) - Double(top)) * source.height / target.height * scale
    let fit = max(1, abs(spanX), abs(spanY))
    func endpoints(_ start: Float, _ end: Float, span: Double) -> (Float, Float) {
      let half = span / (2 * fit)
      let extent = abs(half)
      let center = min(1 - extent, max(extent, (Double(start) + Double(end)) / 2))
      return (Float(center - half), Float(center + half))
    }
    let (left, right) = endpoints(left, right, span: spanX)
    let (top, bottom) = endpoints(top, bottom, span: spanY)
    return try Self(left: left, top: top, right: right, bottom: bottom,
      angle: angle, aspectRatio: aspectRatio)
  }
}
