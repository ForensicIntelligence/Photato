import Foundation

/// TIFF Orientation defines a presentation of the original sensor frame.
public enum RawOrientation: Int, CaseIterable, Codable, Sendable {
  case up = 1
  case upMirrored
  case down
  case downMirrored
  case leftMirrored
  case right
  case rightMirrored
  case left

  package var swapsAxes: Bool { rawValue >= Self.leftMirrored.rawValue }
  package var inverse: Self {
    switch self {
    case .right: .left
    case .left: .right
    default: self
    }
  }

  package func transform(width: Double, height: Double) -> Transform2D {
    switch self {
    case .up: .identity
    case .upMirrored: .init(a: -1, tx: width)
    case .down: .init(a: -1, d: -1, tx: width, ty: height)
    case .downMirrored: .init(d: -1, ty: height)
    case .leftMirrored: .init(a: 0, b: 1, c: 1, d: 0)
    case .right: .init(a: 0, b: 1, c: -1, d: 0, tx: height)
    case .rightMirrored: .init(a: 0, b: -1, c: -1, d: 0, tx: height, ty: width)
    case .left: .init(a: 0, b: -1, c: 1, d: 0, ty: width)
    }
  }

  package func size(_ source: CGSize) -> CGSize {
    swapsAxes ? CGSize(width: source.height, height: source.width) : source
  }

  package func applying(_ turn: CanvasTurn) -> Self {
    let composed = turn.transform(width: 1, height: 1) * transform(width: 1, height: 1)
    return Self.forTransform(composed) ?? self
  }

  package func relative(to baseline: Self) -> Self {
    let composed = transform(width: 1, height: 1) * baseline.inverse.transform(width: 1, height: 1)
    return Self.forTransform(composed) ?? .up
  }

  package static func forTransform(_ transform: Transform2D) -> Self? {
    allCases.first { $0.transform(width: 1, height: 1) == transform }
  }

  /// Map between the crop editor's oriented screen and the stored RAW frame.
  package func converting(_ crop: RawCropBounds, in source: CGSize) throws -> RawCropBounds {
    guard self != .up else { return crop }
    let frame = try crop.leveledFrame(width: source.width, height: source.height)
    let affine = transform(width: source.width, height: source.height)
    let mapped = frame.applying(CGAffineTransform(a: affine.a, b: affine.b, c: affine.c, d: affine.d,
      tx: affine.tx, ty: affine.ty))
    let angle = affine.a * affine.d < affine.b * affine.c ? -crop.angleDegrees : crop.angleDegrees
    let destination = size(source)
    var result = try RawCropBounds.fromLeveledFrame(mapped, width: destination.width, height: destination.height, angle: angle)
    result.aspectRatio = swapsAxes ? crop.aspectRatio?.swapped : crop.aspectRatio
    return result
  }

  package func applying(to source: Surface) throws -> Surface {
    guard self != .up else { return source }
    let affine = transform(width: Double(source.width), height: Double(source.height))
    let bounds = try affine.bounds(width: source.width, height: source.height)
    return try RasterGeometry.render(source, transform: affine, bounds: bounds, method: .nearest)
  }
}
