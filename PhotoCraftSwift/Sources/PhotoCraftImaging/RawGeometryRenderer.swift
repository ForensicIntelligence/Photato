import Foundation
import PhotoCraftCore

package struct RawGeometryLayout: Sendable {
  let placement: ProjectiveTransform
  let inverse: ProjectiveTransform
  let bounds: IntRect
  package let width: Int
  package let height: Int
  package var outputSize: CGSize { CGSize(width: bounds.width, height: bounds.height) }

  package func oriented(_ orientation: RawOrientation?) throws -> Self {
    guard let orientation, orientation != .up else { return self }
    let affine = orientation.transform(width: Double(bounds.width), height: Double(bounds.height))
    let transform = try placement.followed(by: affine * .translation(-Double(bounds.x), -Double(bounds.y)))
    let output = try affine.bounds(width: bounds.width, height: bounds.height)
    return Self(placement: transform, inverse: try transform.inverted(), bounds: output, width: width, height: height)
  }

  package func output(_ source: PathPoint) throws -> PathPoint {
    let result = try placement.point(source.x * Double(width), source.y * Double(height))
    return PathPoint((result.x - Double(bounds.x)) / Double(bounds.width),
      (result.y - Double(bounds.y)) / Double(bounds.height))
  }

  package func source(_ output: PathPoint) throws -> PathPoint {
    let result = try inverse.point(output.x * Double(bounds.width) + Double(bounds.x),
      output.y * Double(bounds.height) + Double(bounds.y))
    return PathPoint(result.x / Double(width), result.y / Double(height))
  }
}

package enum RawGeometryRenderer {
  static func resolvingGuides(in settings: RawDevelopment, width: Int, height: Int) throws -> RawDevelopment {
    guard var guided = settings.geometry?.guided, guided.projection == nil, guided.guides.count >= 2 else {
      return settings
    }
    guided.projection = try RawUprightProjection.normalized(guided, width: width, height: height)
    var resolved = settings
    resolved.geometry?.guided = guided
    return resolved
  }

  static func portableCrop(for geometry: RawGeometrySettings, width: Int, height: Int) throws -> RawCropBounds {
    let projected = try layout(width: width, height: height, geometry: geometry, crop: nil)
    let bounds = projected.bounds
    return try RawCropBounds(left: Float(bounds.x) / Float(width), top: Float(bounds.y) / Float(height),
      right: Float(bounds.x + bounds.width) / Float(width), bottom: Float(bounds.y + bounds.height) / Float(height))
  }

  static func develop(_ pixels: Surface, geometry: RawGeometrySettings?, crop: RawCropBounds?) throws -> Surface {
    if (crop?.angleDegrees ?? 0) == 0,
      geometry.map({ !$0.hasManualTransform && ($0.guided?.guides.count ?? 0) < 2
        && ($0.upright?.projection ?? .identity) == .identity }) ?? true {
      if let crop { return try pixels.cropped(to: crop.rectangle(width: pixels.width, height: pixels.height)) }
      return pixels
    }
    let layout = try layout(width: pixels.width, height: pixels.height, geometry: geometry, crop: crop)
    return try ProjectiveRaster.renderPaged(pixels, placement: layout.placement, bounds: layout.bounds, method: .bicubic)
  }

  package static func layout(width: Int, height: Int, geometry: RawGeometrySettings?,
    crop: RawCropBounds?) throws -> RawGeometryLayout {
    var cropRect = crop?.rectangle(width: width, height: height)
    let canvas = IntRect(x: 0, y: 0, width: width, height: height)
    var placement = try geometry.map { try placement($0, width: width, height: height) } ?? .identity
    let upright: ProjectiveTransform?
    if let guided = geometry?.guided, guided.guides.count >= 2 {
      upright = try RawUprightProjection.normalized(guided, width: width, height: height)
    } else { upright = geometry?.upright?.projection }
    if let rectified = upright, rectified != .identity {
      placement = try rectified.preceded(by: .scale(1 / Double(width), 1 / Double(height)))
        .followed(by: .scale(Double(width), Double(height))).followed(by: placement)
    }
    if let crop, crop.angleDegrees != 0 {
      let w = Double(width), h = Double(height)
      let frame = try crop.leveledFrame(width: w, height: h)
      let cropRotation = RawCropBounds.rotation(crop.angleDegrees, width: w, height: h)
      placement = try placement.followed(by: .translation(-frame.minX, -frame.minY) * cropRotation)
      cropRect = IntRect(x: 0, y: 0, width: max(1, Int(frame.width.rounded())), height: max(1, Int(frame.height.rounded())))
    }
    var bounds = cropRect ?? canvas
    if geometry?.constrainCrop == true {
      let covered = try constrainedBounds(placement, source: canvas, in: bounds)
      if let cropRect, covered != cropRect {
        // Preserve the recorded output dimensions when the projection leaves a clear edge.
        let fit = Transform2D.translation(Double(cropRect.x), Double(cropRect.y))
          * .scale(Double(cropRect.width) / Double(covered.width), Double(cropRect.height) / Double(covered.height))
          * .translation(-Double(covered.x), -Double(covered.y))
        placement = try placement.followed(by: fit)
      } else {
        bounds = covered
      }
    }
    return RawGeometryLayout(placement: placement, inverse: try placement.inverted(),
      bounds: bounds, width: width, height: height)
  }

  /// A centered homography combines keystone correction with the ordinary
  /// post-correction scale, aspect, rotation and translation.
  private static func placement(_ geometry: RawGeometrySettings, width: Int, height: Int) throws -> ProjectiveTransform {
    let w = Double(width), h = Double(height)
    let pitch = Double(geometry.vertical) * 0.009
    let yaw = Double(geometry.horizontal) * 0.009
    let cameraPlane = 0.94
    let keystone = try ProjectiveTransform([1 / cos(yaw), 0, 0, 0, 1 / cos(pitch), 0,
      -cameraPlane * sin(yaw) / w, -cameraPlane * sin(pitch) / h, 1])
    let factor = Double(geometry.scale) / 100
    let aspect = exp(-Double(geometry.aspect) / 1000)
    let affine = Transform2D.translation(w * (0.5 + Double(geometry.offsetX) * 0.00644),
      h * (0.5 - Double(geometry.offsetY) * 0.00680))
      * .rotation(Double(geometry.rotation)) * .scale(factor * aspect, factor / aspect)
    return try keystone.preceded(by: .translation(-w / 2, -h / 2)).followed(by: affine)
  }

  /// A transformed rectangle is convex. The horizontal intervals at a
  /// proposed crop's top and bottom bound its whole interior.
  private static func constrainedBounds(_ transform: ProjectiveTransform, source: IntRect,
    in canvas: IntRect) throws -> IntRect {
    let w = Double(source.width), h = Double(source.height)
    let corners = try [(0.0, 0.0), (w, 0), (w, h), (0, h)].map { try transform.point($0.0, $0.1) }
    let edges = zip(corners, Array(corners.dropFirst()) + [corners[0]])
    let top = Int(ceil(max(Double(canvas.y), corners.map(\.y).min()!)))
    let bottom = Int(floor(min(Double(canvas.y + canvas.height), corners.map(\.y).max()!)))
    guard top < bottom else { throw CraftError.invalid("The Geometry correction leaves no image inside the canvas.") }

    func interval(at y: Int) -> Range<Int>? {
      let row = Double(y)
      let crossings = edges.flatMap { a, b -> [Double] in
        guard min(a.y, b.y) <= row, row <= max(a.y, b.y) else { return [] }
        if a.y == b.y { return [a.x, b.x] }
        return [a.x + (b.x - a.x) * (row - a.y) / (b.y - a.y)]
      }
      guard let lower = crossings.min(), let upper = crossings.max() else { return nil }
      let left = Int(ceil(max(Double(canvas.x), lower)))
      let right = Int(floor(min(Double(canvas.x + canvas.width), upper)))
      return left < right ? left..<right : nil
    }
    let aspect = Double(canvas.width) / Double(canvas.height)
    var best: IntRect?
    var bestArea = 0
    var bestDistance = Double.infinity
    func evaluate(_ tops: [Int], _ bottoms: [Int]) {
      let startIntervals = tops.compactMap { y in interval(at: y).map { (y, $0) } }
      let endIntervals = bottoms.compactMap { y in interval(at: y).map { (y, $0) } }
      for (y, first) in startIntervals {
        for (bottom, last) in endIntervals where bottom > y {
          let height = bottom - y
          let width = max(1, Int((Double(height) * aspect).rounded()))
          let left = max(first.lowerBound, last.lowerBound)
          let right = min(first.upperBound, last.upperBound)
          let area = width * height
          guard width <= right - left, area >= bestArea else { continue }
          let x = min(right - width, max(left, canvas.x + (canvas.width - width) / 2))
          let distance = hypot(Double(2 * (x - canvas.x) + width - canvas.width),
            Double(2 * (y - canvas.y) + height - canvas.height))
          if area == bestArea && distance >= bestDistance { continue }
          best = IntRect(x: x, y: y, width: width, height: height)
          bestArea = area
          bestDistance = distance
        }
      }
    }
    func positions(_ first: Int, _ last: Int) -> [Int] {
      let span = last - first
      let subdivisions = min(128, span)
      guard subdivisions > 0 else { return [first] }
      return (0...subdivisions).map { first + span * $0 / subdivisions }
    }
    let rows = positions(top, bottom)
    evaluate(rows, rows)
    if let coarse = best, bottom - top > 128 {
      let step = (bottom - top + 127) / 128
      let lower = coarse.y + coarse.height
      evaluate(positions(max(top, coarse.y - step), min(bottom, coarse.y + step)),
               positions(max(top, lower - step), min(bottom, lower + step)))
    }
    guard let best else { throw CraftError.invalid("The Geometry correction leaves no image inside the canvas.") }
    return best
  }
}
