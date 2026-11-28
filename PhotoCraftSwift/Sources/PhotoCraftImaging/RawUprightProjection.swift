import Foundation
import simd
import PhotoCraftCore

package enum RawUprightProjection {
  /// Rectify the two guide families in a common square-pixel coordinate system.
  /// The normalized result is independent of preview size.
  package static func normalized(_ settings: RawGuidedUpright, width: Int, height: Int) throws -> ProjectiveTransform {
    try settings.validate()
    if let saved = settings.projection { return saved }
    guard settings.guides.count >= 2 else { return .identity }
    let w = Double(width), h = Double(height), length = max(w, h)
    let frame = Transform2D.scale(w / length, h / length) * .translation(-0.5, -0.5)
    func point(_ value: PathPoint) -> SIMD3<Double> {
      let pixel = value.transformed(frame)
      return SIMD3(pixel.x, pixel.y, 1)
    }
    let horizontal = settings.guides.filter { $0.axis == .horizontal }
    let vertical = settings.guides.filter { $0.axis == .vertical }
    func vanishingPoint(_ guides: [RawUprightGuide]) throws -> SIMD3<Double>? {
      guard guides.count == 2 else { return nil }
      let a = cross(point(guides[0].start), point(guides[0].end))
      let b = cross(point(guides[1].start), point(guides[1].end))
      let intersection = cross(a, b)
      guard simd_length(intersection) > 1e-10 else {
        throw CraftError.invalid("Draw distinct guides on separate edges.")
      }
      return simd_normalize(intersection)
    }
    let horizontalVP = try vanishingPoint(horizontal), verticalVP = try vanishingPoint(vertical)
    let horizon: SIMD2<Double>
    switch (horizontalVP, verticalVP) {
    case let (x?, y?):
      let line = cross(x, y)
      guard abs(line.z) > 1e-10 else { throw CraftError.invalid("The guide directions do not define a usable frame.") }
      horizon = SIMD2(line.x, line.y) / line.z
    case let (axis?, nil), let (nil, axis?):
      let center = SIMD2(axis.x, axis.y)
      let squared = simd_length_squared(center)
      guard squared > 1e-12 else { throw CraftError.invalid("The guides converge inside the photo.") }
      horizon = -axis.z * center / squared
    case (nil, nil):
      horizon = .zero
    }
    let perspective = try ProjectiveTransform([1, 0, 0, 0, 1, 0, horizon.x, horizon.y, 1])

    func direction(_ guides: [RawUprightGuide], axis: RawUprightGuide.Axis) throws -> SIMD2<Double>? {
      guard !guides.isEmpty else { return nil }
      var total = SIMD2<Double>.zero
      for guide in guides {
        let start = point(guide.start), end = point(guide.end)
        let a = try perspective.point(start.x, start.y), b = try perspective.point(end.x, end.y)
        let vector = SIMD2(b.x - a.x, b.y - a.y)
        let magnitude = simd_length(vector)
        guard magnitude > 1e-10 else { throw CraftError.invalid("The guide has no visible direction.") }
        let orientation = axis == .horizontal ? vector.x : vector.y
        total += vector * (orientation >= 0 ? 1 / magnitude : -1 / magnitude)
      }
      guard simd_length(total) > 1e-10 else { throw CraftError.invalid("The guides point in conflicting directions.") }
      return simd_normalize(total)
    }
    let x = try direction(horizontal, axis: .horizontal)
    let y = try direction(vertical, axis: .vertical)
    let across: SIMD2<Double>, down: SIMD2<Double>
    if let x { across = x } else if let y { across = SIMD2(y.y, -y.x) } else { return .identity }
    if let y { down = y } else { down = SIMD2(-across.y, across.x) }
    let determinant = across.x * down.y - across.y * down.x
    guard determinant > 1e-6 else { throw CraftError.invalid("Use clearly distinct horizontal and vertical guide directions.") }
    let align = Transform2D(a: down.y / determinant, b: -across.y / determinant,
      c: -down.x / determinant, d: across.x / determinant)
    let output = try frame.inverted() * align
    let rectified = try perspective.preceded(by: frame).followed(by: output)
    _ = try rectified.bounds(width: 1, height: 1)
    return rectified
  }
}
