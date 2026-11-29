import Foundation
import simd

/// Three interleaved exposure-neutral OKLab values per source pixel.
package struct RawColorSamplePlane: Sendable {
  private let samples: CameraRawScalarPlane
  package var width: Int { samples.width / 3 }
  package var height: Int { samples.height }

  package init(samples: CameraRawScalarPlane) throws {
    guard samples.width.isMultiple(of: 3) else {
      throw CraftError.invalid("Invalid Camera Raw color samples.")
    }
    self.samples = samples
  }

  package subscript(_ index: Int) -> SIMD3<Float> {
    samples.withSamples { values in
      let start = index * 3
      return SIMD3(values[start], values[start + 1], values[start + 2])
    }
  }

  package func sample(at point: PathPoint) -> SIMD3<Float>? {
    guard (0...1).contains(point.x), (0...1).contains(point.y) else { return nil }
    let x = min(width - 1, Int(point.x * Double(width)))
    let y = min(height - 1, Int(point.y * Double(height)))
    return self[y * width + x]
  }

  package static func perceptualColor(red: Float, green: Float, blue: Float) -> SIMD3<Float> {
    let l = cbrtf(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue)
    let m = cbrtf(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue)
    let s = cbrtf(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue)
    return SIMD3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
      1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
      0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
  }
}

package struct RawColorRangeCoverage {
  private let centers: [SIMD3<Float>]
  private let scale: SIMD3<Float>

  package init(range: RawColorRange, plane: RawColorSamplePlane) {
    scale = SIMD3(expf(2.76875 - 1.68902 * Float(range.refine)),
      expf(3.26286 - 1.35927 * Float(range.refine)), expf(2.61959 - 0.95208 * Float(range.refine)))
    centers = range.samples.flatMap { sample in
      guard sample.points.count == 5 else { return sample.points.compactMap(plane.sample) }
      let topLeft = sample.points[1], topRight = sample.points[2]
      let bottomLeft = sample.points[3], bottomRight = sample.points[4]
      return (0..<5).flatMap { row in
        let vertical = Double(row) / 4
        let left = Self.interpolate(topLeft, bottomLeft, at: vertical)
        let right = Self.interpolate(topRight, bottomRight, at: vertical)
        return (0..<5).compactMap { column in
          plane.sample(at: Self.interpolate(left, right, at: Double(column) / 4))
        }
      }
    }
  }

  private static func interpolate(_ start: PathPoint, _ end: PathPoint, at fraction: Double) -> PathPoint {
    PathPoint(start.x + fraction * (end.x - start.x), start.y + fraction * (end.y - start.y))
  }

  package func coverage(at value: SIMD3<Float>) -> Float {
    var smallest = Float.infinity
    for center in centers {
      let distance = (value - center) * scale
      smallest = min(smallest, simd_length_squared(distance))
    }
    let coverage = expf(-0.5 * powf(smallest, 1.21759))
    return coverage >= 1 / 65_535 ? coverage : 0
  }
}
