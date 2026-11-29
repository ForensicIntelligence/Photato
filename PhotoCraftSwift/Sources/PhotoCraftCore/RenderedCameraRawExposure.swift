import Foundation
import simd

/// An SDR local-exposure model for rendered RGB layers. A neutral-axis
/// calibration supplies the toe and shoulder. The fitted positive-exposure
/// basis models color coupling where the Rec. 2020 response is less accurate.
enum RenderedCameraRawExposure {
  private typealias RGB = SIMD3<Float>

  private static func convert(_ rgb: RGB, matrix: simd_double3x3) -> RGB {
    let value = SIMD3<Double>(Double(rgb.x), Double(rgb.y), Double(rgb.z))
    // Evaluate each row in a fixed order before rounding to Float32.
    let x = matrix.columns.0 * value.x
    let y = matrix.columns.1 * value.y
    let z = matrix.columns.2 * value.z
    let result = (x + y) + z
    return RGB(Float(result.x), Float(result.y), Float(result.z))
  }

  private static let toWorking = simd_double3x3(rows: [
    SIMD3<Double>(0.62740390, 0.32928304, 0.04331307),
    SIMD3<Double>(0.06909729, 0.91954040, 0.01136232),
    SIMD3<Double>(0.01639144, 0.08801331, 0.89559525)
  ])
  private static let toSRGB = simd_double3x3(rows: [
    SIMD3<Double>(1.66049100, -0.58764114, -0.07284986),
    SIMD3<Double>(-0.12455047, 1.13289990, -0.00834942),
    SIMD3<Double>(-0.01815076, -0.10057890, 1.11872966)
  ])

  private static let positiveWorking = simd_double3x3(rows: [
    SIMD3<Double>(0.742716393726, 0.177408036707, 0.079875569567),
    SIMD3<Double>(0.087847289309, 0.844540390805, 0.067612319886),
    SIMD3<Double>(0.000453940000, 0.156450810000, 0.843095250000)
  ])
  private static let positiveSRGB = simd_double3x3(rows: [
    SIMD3<Double>(1.378333829721, -0.269349906928, -0.108983922794),
    SIMD3<Double>(-0.145473102533, 1.230360008939, -0.084886906406),
    SIMD3<Double>(0.026252910173, -0.228169416556, 1.201916506382)
  ])

  private static let stops: [Float] = [-4, -2, -1, -0.5, 0, 0.5, 1, 2, 4]
  private static let pointPositions: [Float] = [0, 0.25, 0.5, 1] + (1...32).map { Float($0 * 2) }
  private static let tableSteps = 4096

  static func apply(_ pixel: Pixel, stops exposure: Float) -> Pixel {
    guard exposure != 0 else { return pixel }
    let bounded = min(stops[stops.count - 1], max(stops[0], exposure))
    let upper = stops.firstIndex { $0 >= bounded } ?? stops.count - 1
    let lower = max(0, upper - 1)
    let fraction = upper == lower ? 0 : (bounded - stops[lower]) / (stops[upper] - stops[lower])

    let linear = SRGBTransfer.linear(pixel).rgb
    let extensionGain = exposure == bounded ? 1 : SRGBTransfer.roundedPower(2, exposure - bounded)
    func rendered(working: simd_double3x3, encoded: simd_double3x3) -> RGB {
      let values = convert(linear, matrix: working)
      let developed = RGB(tone(values.x, lower: lower, upper: upper, fraction: fraction),
        tone(values.y, lower: lower, upper: upper, fraction: fraction),
        tone(values.z, lower: lower, upper: upper, fraction: fraction))
      let rgb = convert(developed * extensionGain, matrix: encoded)
      return RGB(SRGBTransfer.encoded(unit(rgb.x)), SRGBTransfer.encoded(unit(rgb.y)),
        SRGBTransfer.encoded(unit(rgb.z)))
    }
    let color: RGB
    if exposure <= 0 {
      color = rendered(working: toWorking, encoded: toSRGB)
    } else {
      // Very saturated warm highlights need the earlier gamut response.
      // Ease into it before the calibrated basis clips the blue channel.
      let redDominance = linear.x - max(linear.y, linear.z)
      let t = unit((redDominance - 0.28) / 0.34)
      let blend = t * t * (3 - 2 * t)
      if blend == 0 {
        color = rendered(working: positiveWorking, encoded: positiveSRGB)
      } else if blend == 1 {
        color = rendered(working: toWorking, encoded: toSRGB)
      } else {
        let calibrated = rendered(working: positiveWorking, encoded: positiveSRGB)
        let conservative = rendered(working: toWorking, encoded: toSRGB)
        color = calibrated + (conservative - calibrated) * blend
      }
    }
    return Pixel(color.x, color.y, color.z, pixel.a)
  }

  private static func tone(_ value: Float, lower: Int, upper: Int, fraction: Float) -> Float {
    let position = unit(value) * Float(tableSteps)
    let index = min(Int(position), tableSteps - 1)
    let offset = position - Float(index)
    let a = tableSample(lower, index, offset)
    let b = tableSample(upper, index, offset)
    return SRGBTransfer.linear(a + (b - a) * fraction)
  }

  private static func tableSample(_ curve: Int, _ index: Int, _ fraction: Float) -> Float {
    let a = encodedTables[curve][index]
    let b = encodedTables[curve][index + 1]
    return a + (b - a) * fraction
  }

  private static let encodedTables: [[Float]] = calibration.map { points in
    var segment = 0
    return (0...tableSteps).map { code in
      let encoded = SRGBTransfer.encoded(Float(code) / Float(tableSteps))
      if points.isEmpty { return encoded }
      let position = encoded * 64
      while segment + 1 < pointPositions.count - 1 && position > pointPositions[segment + 1] {
        segment += 1
      }
      let a = Float(points[segment]), b = Float(points[segment + 1])
      let start = pointPositions[segment]
      let fraction = (position - start) / (pointPositions[segment + 1] - start)
      return (a + (b - a) * fraction) / 65_535
    }
  }

  // Sampled from synthetic neutral ramps at whole mask coverage. The
  // quarter-stop reference and the original partial gradient were held out.
  private static let calibration: [[UInt16]] = [
    // -4 EV
    [0, 12, 26, 64, 128, 270, 452, 646, 850, 1069, 1315, 1572,
     1860, 2178, 2514, 2867, 3205, 3554, 3889, 4223, 4557, 4957, 5415, 5894,
     6396, 6980, 7638, 8393, 9256, 10250, 11397, 12742, 14339, 16286, 18857, 23346],
    // -2 EV
    [0, 64, 128, 244, 504, 1108, 1820, 2581, 3329, 4016, 4678, 5478,
     6266, 7098, 7995, 8929, 9893, 10881, 11891, 12908, 13951, 15052, 16218, 17454,
     18775, 20197, 21735, 23420, 25282, 27363, 29722, 32432, 35545, 39030, 43130, 49063],
    // -1 EV
    [0, 128, 244, 503, 1019, 2206, 3513, 4635, 5838, 7008, 8269, 9616,
     11005, 12438, 13891, 15346, 16802, 18252, 19699, 21141, 22612, 24158, 25796, 27541,
     29409, 31424, 33607, 35899, 38278, 40754, 43334, 46020, 48838, 51827, 55135, 59549],
    // -0.5 EV
    [0, 180, 362, 709, 1444, 3093, 4611, 6173, 7708, 9310, 10960, 12663,
     14388, 16119, 17844, 19567, 21292, 23014, 24729, 26445, 28193, 30037, 31992, 34064,
     36179, 38327, 40511, 42737, 45007, 47329, 49693, 52097, 54558, 57114, 59860, 63265],
    // 0 EV
    [],
    // 0.5 EV
    [0, 362, 710, 1407, 2869, 5449, 8140, 10837, 13438, 15932, 18367, 20796,
     23223, 25656, 28093, 30532, 32980, 35357, 37589, 39685, 41688, 43661, 45604, 47516,
     49393, 51239, 53047, 54827, 56579, 58305, 59987, 61613, 63151, 64538, 65535, 65535],
    // 1 EV
    [0, 504, 1008, 1988, 3861, 7196, 10786, 14185, 17307, 20260, 23148, 26033,
     28921, 31823, 34700, 37393, 39896, 42214, 44354, 46331, 48190, 49988, 51727, 53410,
     55038, 56614, 58139, 59609, 61017, 62351, 63576, 64647, 65481, 65535, 65535, 65535],
    // 2 EV
    [0, 1008, 2016, 3791, 6720, 12599, 18116, 22938, 27333, 31513, 35537, 39195,
     42484, 45442, 48088, 50444, 52544, 54415, 56083, 57572, 58927, 60194, 61370, 62453,
     63429, 64289, 65007, 65535, 65535, 65535, 65535, 65535, 65535, 65535, 65535, 65535],
    // 4 EV
    [0, 3824, 6656, 11589, 19590, 32144, 42003, 48581, 53216, 56681, 59384, 61528,
     63192, 64436, 65293, 65535, 65535, 65535, 65535, 65535, 65535, 65535, 65535, 65535,
     65535, 65535, 65535, 65535, 65535, 65535, 65535, 65535, 65535, 65535, 65535, 65535],
  ]
}
