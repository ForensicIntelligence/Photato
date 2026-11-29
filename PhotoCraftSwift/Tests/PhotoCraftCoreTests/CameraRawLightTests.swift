import Foundation
import XCTest
@testable import PhotoCraftCore

final class CameraRawLightTests: XCTestCase {
  private func reference(_ input: Surface, settings: CameraRawSettings) -> Surface {
    var gains = SIMD3<Float>(1 + 0.35 * settings.temperature / 100,
      1 - 0.25 * settings.tint / 100, 1 - 0.35 * settings.temperature / 100)
    let luminance = 0.2126 * gains.x + 0.7152 * gains.y + 0.0722 * gains.z
    gains *= pow(2, settings.exposure) / luminance
    var output = input
    for y in 0..<input.height {
      for x in 0..<input.width {
        let p = input.pixel(x: x, y: y)
        let rgb = p.rgb
        var adjusted = SIMD3<Float>.zero
        for channel in 0..<3 {
          adjusted[channel] = SRGBTransfer.encoded(max(0, SRGBTransfer.linear(rgb[channel]) * gains[channel]))
        }
        output.setPixel(x: x, y: y, Pixel(adjusted.x, adjusted.y, adjusted.z, p.a))
      }
    }
    return output
  }

  func testGainLUTMatchesEveryIntegerCodeAndPreservesArchivedTiles() throws {
    for depth in [PixelDepth.u8, .u16] {
      let side = depth == .u8 ? 65 : 513
      let maxCode = depth == .u8 ? 255 : 65_535
      let scale = Float(maxCode)
      var input = try Surface(width: side, height: side, depth: depth)
      for y in 0..<side {
        for x in 0..<side {
          let code = (y * side + x) & maxCode
          input.setPixel(x: x, y: y, Pixel(Float(code) / scale, Float(code ^ maxCode) / scale,
            Float((code * 17) & maxCode) / scale, Float(x % 7) / 6))
        }
      }
      var settings = CameraRawSettings()
      settings.exposure = depth == .u8 ? 1.25 : -0.75
      settings.temperature = 33
      settings.tint = -21
      let expected = reference(input, settings: settings)
      let result = try CameraRawEngine.develop(input, settings: settings)
      XCTAssertEqual(result, expected)
      XCTAssertEqual(result.depth, input.depth)
      XCTAssertEqual(result.colorEncoding, input.colorEncoding)
      let encoder = JSONEncoder()
      encoder.outputFormatting = .sortedKeys
      XCTAssertEqual(try encoder.encode(result), try encoder.encode(expected))
    }
  }

  func testGainLUTUsesScalarForLegacySamplesOutsideTheNominalIntegerGrid() throws {
    struct LegacySurface: Encodable {
      let width = 513
      let height = 513
      let depth = PixelDepth.u16
      let defaultPixel = Pixel.black
      let tiles: [String: [Pixel]]
    }

    var storage = [Pixel](repeating: .black, count: Surface.tileSide * Surface.tileSide)
    storage[0] = Pixel(0.001234, 0.1234, -0.08, 0)
    storage[1] = Pixel(0.83735, 0.62426, 0.137525, 0.6)
    storage[2] = Pixel(1.13, -0.0, 0.512562)
    let encoded = try JSONEncoder().encode(LegacySurface(tiles: ["0": storage]))
    let input = try JSONDecoder().decode(Surface.self, from: encoded)
    XCTAssertEqual(input.pixel(x: 0, y: 0).r, 0.001234)
    var settings = CameraRawSettings()
    settings.exposure = -2.17
    settings.temperature = -9
    settings.tint = 17
    XCTAssertEqual(try CameraRawEngine.develop(input, settings: settings), reference(input, settings: settings))
  }
}

extension CameraRawLightTests {
  func testPagedVignetteAndGrainMatchDenseSensorCoordinatesExactly() throws {
    for depth in [PixelDepth.u16, .f32] {
      let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
      var source = try Surface(width: 131, height: 183, depth: depth, colorEncoding: encoding)
      for y in 0..<source.height {
        for x in 0..<source.width {
          let sample = Pixel(Float(x) / Float(source.width), Float(y) / Float(source.height),
            Float((x + 19 * y) % 137) / 137, Float((x + y) % 11) / 10)
          if depth == .f32 { source.setLinearPixel(x: x, y: y, sample) }
          else { source.setPixel(x: x, y: y, sample) }
        }
      }
      for mode in ["highlightPriority", "colorPriority", "paintOverlay"] {
        var settings = CameraRawSettings()
        settings.exposure = 0.6
        settings.vignetteStyle = mode
        settings.vignetteAmount = mode == "paintOverlay" ? 73 : -42
        settings.vignetteMidpoint = 9
        settings.vignetteRoundness = 22
        settings.vignetteFeather = 38
        settings.vignetteHighlights = 35
        settings.grainAmount = 69
        settings.grainSize = 73
        settings.grainRoughness = 22
        settings.pixelScale = 1.25
        settings.seed = 47
        let dense = try CameraRawEngine.develop(source, settings: settings)
        let paged = try CameraRawEngine.developPaged(source, settings: settings)
        XCTAssertGreaterThan(paged.mappedTileCount, 0)
        XCTAssertEqual(paged, dense)
        XCTAssertNotEqual(paged, source)
      }
    }
  }
}

extension CameraRawLightTests {
  func testPagedDetailScalarPassesPreserveDenseFloatWords() throws {
    let w = 131, h = 183
    let input = (0..<(w * h)).map { i in
      Float((i * 109 + i / w * 57) % 2047 - 1023) * pow(Float(2), Float(i % 31 - 26))
    }
    let plane = try CameraRawScalarPlane(width: w, height: h, values: { input[$0] })
    for radius in [1, 9, 133] {
      let dense = try CameraRawMath.box(input, w, h, radius)
      let paged = try plane.box(radius: radius)
      XCTAssertEqual(paged.withSamples { $0.map(\.bitPattern) }, dense.map(\.bitPattern))
    }
    let dense = try CameraRawMath.guided(input, input, w, h, 7, 0.001)
    let selfGuided = try CameraRawMath.guidedSelf(input, w, h, 7, 0.001)
    let paged = try plane.guidedSelf(radius: 7, epsilon: 0.001)
    XCTAssertEqual(selfGuided.map(\.bitPattern), dense.map(\.bitPattern))
    XCTAssertEqual(paged.withSamples { $0.map(\.bitPattern) }, dense.map(\.bitPattern))
  }

  func testPagedDetailMatchesDenseSamplesAcrossEveryBand() throws {
    for depth in [PixelDepth.u16, .f32] {
      let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
      var source = try Surface(width: 131, height: 183, depth: depth, colorEncoding: encoding)
      for y in 0..<source.height {
        for x in 0..<source.width {
          let p = Pixel(Float((x * 5 + y * 19) % 193) / 160, Float((x * 23 + y * 3) % 139) / 144,
            Float((x * 11 + y * 29) % 229) / 183, Float((x + y * 3) % 11) / 10)
          if depth == .f32 { source.setLinearPixel(x: x, y: y, p) }
          else { source.setPixel(x: x, y: y, p) }
        }
      }
      for masking: Float in [0, 74] {
        var settings = CameraRawSettings()
        settings.exposure = 0.42
        settings.contrast = -31
        settings.vibrance = 22
        settings.noiseLuminance = 53
        settings.noiseLuminanceDetail = 67
        settings.noiseColor = 81
        settings.noiseColorDetail = 39
        settings.sharpenAmount = 92
        settings.sharpenRadius = 1.9
        settings.sharpenDetail = 76
        settings.sharpenMasking = masking
        settings.vignetteAmount = -47
        settings.grainAmount = 17
        settings.pixelScale = 1.75
        let dense = try CameraRawEngine.develop(source, settings: settings)
        let paged = try CameraRawEngine.developPaged(source, settings: settings)
        XCTAssertGreaterThan(paged.mappedTileCount, 0)
        XCTAssertNotEqual(paged, source)
        XCTAssertEqual(paged, dense)
      }
    }
  }
}

extension CameraRawLightTests {
  func testPagedLocalTonePreservesDenseRadiusesAndSamples() throws {
    for depth in [PixelDepth.u16, .f32] {
      let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
      var source = try Surface(width: 131, height: 517, depth: depth, colorEncoding: encoding)
      for y in 0..<source.height {
        for x in 0..<source.width {
          let sample = Pixel(Float((x * 11 + y * 3) % 293) / 180, Float((x * 7 + y * 19) % 239) / 190,
            Float((x * 23 + y * 17) % 199) / 230, Float((x / 4 + y) % 7) / 6)
          if depth == .f32 { source.setLinearPixel(x: x, y: y, sample) }
          else { source.setPixel(x: x, y: y, sample) }
        }
      }
      var settings = CameraRawSettings()
      settings.temperature = 17
      settings.exposure = 0.33
      settings.highlights = -69
      settings.shadows = 61
      settings.texture = 42
      settings.clarity = -28
      settings.contrast = 35
      settings.whites = -51
      settings.blacks = -9
      settings.vibrance = 39
      settings.vignetteAmount = -26
      settings.pixelScale = 2.25
      for sharpening: Float in [0, 79] {
        settings.sharpenAmount = sharpening
        let dense = try CameraRawEngine.develop(source, settings: settings)
        let paged = try CameraRawEngine.developPaged(source, settings: settings)
        XCTAssertGreaterThan(paged.mappedTileCount, 0)
        XCTAssertNotEqual(paged, source)
        XCTAssertEqual(paged, dense)
      }
    }
  }
}

extension CameraRawLightTests {
  func testHazeNeighborhoodMinimumMatchesClippedScanAndZeroTies() throws {
    for (width, height) in [(1, 1), (1, 23), (21, 1), (19, 17), (65, 61)] {
      let source: [Float] = (0..<(width * height)).map { index in
        let code = (index * 13 + index / width * 7) % 31
        if code < 20 { return index.isMultiple(of: 2) ? 0 : -0.0 }
        return Float(code - 20) / 11
      }
      for radius in [0, 2, 7, 80] {
        let reduced = try CameraRawEngine.hazeNeighborhoodMinimum(source, width: width,
          height: height, radius: radius)
        for y in 0..<height {
          for x in 0..<width {
            var minimum = Float.greatestFiniteMagnitude
            for yy in max(0, y - radius)...min(height - 1, y + radius) {
              for xx in max(0, x - radius)...min(width - 1, x + radius) {
                minimum = min(minimum, source[yy * width + xx])
              }
            }
            XCTAssertEqual(reduced[y * width + x].bitPattern, minimum.bitPattern,
              "Window at (\(x), \(y)) with radius \(radius)")
          }
        }
      }
    }
  }

  func testPagedDehazeUsesTheSameFullImageTransmissionAsDense() throws {
    for depth in [PixelDepth.u16, .f32] {
      let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
      var source = try Surface(width: 61, height: 807, depth: depth, colorEncoding: encoding)
      for y in 0..<source.height {
        for x in 0..<source.width {
          let p = Pixel(Float((x * 11 + y * 3) % 293) / 180, Float((x * 7 + y * 19) % 239) / 190,
            Float((x * 23 + y * 17) % 199) / 230, Float((x / 4 + y) % 7) / 6)
          if depth == .f32 { source.setLinearPixel(x: x, y: y, p) }
          else { source.setPixel(x: x, y: y, p) }
        }
      }
      for amount: Float in [47, -38] {
        var settings = CameraRawSettings()
        settings.dehaze = amount
        settings.contrast = 35
        settings.blacks = -9
        settings.exposure = 0.46
        settings.grainAmount = 20
        if amount > 0 {
          settings.clarity = -28
          settings.sharpenAmount = 62
        }
        let dense = try CameraRawEngine.develop(source, settings: settings)
        let paged = try CameraRawEngine.developPaged(source, settings: settings)
        XCTAssertGreaterThan(paged.mappedTileCount, 0)
        XCTAssertNotEqual(paged, source)
        XCTAssertEqual(paged, dense)
      }
    }
  }
}
