import Foundation
import PhotoCraftCore

package struct RawGeometryLayout: Sendable {
  let placement: ProjectiveTransform
  let bounds: IntRect
  package let width: Int
  package let height: Int
  private let forward: ProjectiveTransform.PointMapping
  private let inverse: ProjectiveTransform.PointMapping
  package var outputSize: CGSize { CGSize(width: bounds.width, height: bounds.height) }

  init(placement: ProjectiveTransform, bounds: IntRect, width: Int, height: Int) throws {
    self.placement = placement
    self.bounds = bounds
    self.width = width
    self.height = height
    forward = try placement.pointMapping()
    inverse = try placement.inverted().pointMapping()
  }

  package func oriented(_ orientation: RawOrientation?) throws -> Self {
    guard let orientation, orientation != .up else { return self }
    let affine = orientation.transform(width: Double(bounds.width), height: Double(bounds.height))
    let transform = try placement.followed(by: affine * .translation(-Double(bounds.x), -Double(bounds.y)))
    let output = try affine.bounds(width: bounds.width, height: bounds.height)
    return try Self(placement: transform, bounds: output, width: width, height: height)
  }

  package func output(_ source: PathPoint) throws -> PathPoint {
    let result = try forward.point(source.x * Double(width), source.y * Double(height))
    return PathPoint((result.x - Double(bounds.x)) / Double(bounds.width),
      (result.y - Double(bounds.y)) / Double(bounds.height))
  }

  package func source(_ output: PathPoint) throws -> PathPoint {
    let result = try inverse.point(output.x * Double(bounds.width) + Double(bounds.x),
      output.y * Double(bounds.height) + Double(bounds.y))
    return PathPoint(result.x / Double(width), result.y / Double(height))
  }

  /// Translate a movable component by 56 preview points, working in original sensor coordinates.
  package func componentCopyOffset(_ component: RawMaskComponent, displaySize: CGSize) throws -> PathPoint {
    guard component.movesOnCopy else { return PathPoint(0, 0) }
    guard min(displaySize.width, displaySize.height) > 0,
      displaySize.width.isFinite, displaySize.height.isFinite else {
      throw CraftError.invalid("Provide the displayed size of the RAW image.")
    }
    let bounds = component.copyBounds
    let center = PathPoint(bounds.midX, bounds.midY)
    let preview = try output(center)
    let shifted = try source(PathPoint(preview.x + 56 / displaySize.width, preview.y + 56 / displaySize.height))
    return PathPoint(shifted.x - center.x, shifted.y - center.y)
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
    return try RawGeometryLayout(placement: placement,
      bounds: bounds, width: width, height: height)
  }

  /// Match a guided crop's level dimensions and place it as close as possible
  /// to the transferred center. Corrected and original sensor edges are
  /// expressed in the same leveled, square-pixel frame.
  package static func synchronizeGuidedCrop(_ crop: RawCropBounds, from source: CGSize, to target: CGSize,
    mapping: Transform2D, geometry: RawGeometrySettings) throws -> RawCropBounds {
    let w = Double(target.width), h = Double(target.height)
    let bounds = try crop.leveledFrame(width: source.width, height: source.height)
    let scale = hypot(w, h) / hypot(source.width, source.height)
    let halfWidth = Double(bounds.width) * scale / 2
    let halfHeight = Double(bounds.height) * scale / 2
    let angle = mapping.a * mapping.d < mapping.b * mapping.c ? -crop.angleDegrees : crop.angleDegrees
    let rotation = RawCropBounds.rotation(angle, width: w, height: h)
    let center = PathPoint((Double(crop.left) + Double(crop.right)) / 2,
      (Double(crop.top) + Double(crop.bottom)) / 2).transformed(mapping)
    let requested = PathPoint(center.x * w, center.y * h).transformed(rotation)
    let corners = [PathPoint(0, 0), PathPoint(1, 0), PathPoint(1, 1), PathPoint(0, 1)]
    var edges = CropEdge.boundaries(corners.map { PathPoint($0.x * w, $0.y * h).transformed(rotation) })
    if geometry.constrainCrop {
      var correction = geometry
      correction.constrainCrop = false
      let layout = try layout(width: Int(w), height: Int(h), geometry: correction, crop: nil)
      let corrected = try corners.map { try layout.placement.point($0.x * w, $0.y * h).transformed(rotation) }
      edges += CropEdge.boundaries(corrected)
    }

    func closest(_ scale: Double) -> PathPoint? {
      let region = edges.map { $0.inset(halfWidth: halfWidth * scale, halfHeight: halfHeight * scale) }
      return CropEdge.closest(to: requested, in: region)
    }
    var factor = 1.0
    var fitted = closest(factor)
    if fitted == nil {
      // Some transfers need to reduce the frame before any position will fit.
      var upper = factor
      factor = 0
      for _ in 0..<36 {
        let middle = (factor + upper) / 2
        if let position = closest(middle) {
          fitted = position
          factor = middle
        } else {
          upper = middle
        }
      }
    }
    guard let fitted, factor > 0 else {
      throw CraftError.invalid("The transferred Guided Upright correction leaves no room for this crop.")
    }
    let frame = CGRect(x: fitted.x - halfWidth * factor, y: fitted.y - halfHeight * factor,
      width: 2 * halfWidth * factor, height: 2 * halfHeight * factor)
    var result = try RawCropBounds.fromLeveledFrame(frame, width: w, height: h, angle: angle)
    result.aspectRatio = crop.aspectRatio
    return result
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

/// A unit outward normal defines the allowed half-plane. Insetting by the
/// rectangular footprint gives the region of valid crop centers.
private struct CropEdge {
  let x: Double
  let y: Double
  let limit: Double

  static func boundaries(_ polygon: [PathPoint]) -> [Self] {
    let mean = PathPoint(polygon.reduce(0) { $0 + $1.x } / Double(polygon.count),
      polygon.reduce(0) { $0 + $1.y } / Double(polygon.count))
    return zip(polygon, polygon.dropFirst() + [polygon[0]]).map { a, b in
      let nx = b.y - a.y, ny = a.x - b.x
      let direction = nx * (mean.x - a.x) + ny * (mean.y - a.y) > 0 ? -1.0 : 1.0
      let scale = direction / hypot(nx, ny)
      return Self(x: nx * scale, y: ny * scale, limit: (nx * a.x + ny * a.y) * scale)
    }
  }

  func inset(halfWidth: Double, halfHeight: Double) -> Self {
    Self(x: x, y: y, limit: limit - abs(x) * halfWidth - abs(y) * halfHeight)
  }

  func excess(_ point: PathPoint) -> Double { x * point.x + y * point.y - limit }

  /// A nearest point on a convex region is inside the region, on a single
  /// boundary, or at the intersection of two boundaries.
  static func closest(to requested: PathPoint, in edges: [Self]) -> PathPoint? {
    func contained(_ point: PathPoint) -> Bool { edges.allSatisfy { $0.excess(point) <= 1e-9 } }
    if contained(requested) { return requested }
    var nearest: PathPoint?
    var distance = Double.infinity
    func consider(_ point: PathPoint) {
      let delta = hypot(point.x - requested.x, point.y - requested.y)
      if delta < distance, contained(point) {
        nearest = point
        distance = delta
      }
    }
    for (index, edge) in edges.enumerated() {
      let excess = edge.excess(requested)
      consider(PathPoint(requested.x - excess * edge.x, requested.y - excess * edge.y))
      for other in edges.dropFirst(index + 1) {
        let cross = edge.x * other.y - edge.y * other.x
        if abs(cross) > 1e-12 {
          consider(PathPoint((edge.limit * other.y - edge.y * other.limit) / cross,
            (edge.x * other.limit - edge.limit * other.x) / cross))
        }
      }
    }
    return nearest
  }
}
