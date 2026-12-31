import Foundation
import PhotoCraftCore

/// Clean-room On-Device Linear-RAW Denoise & 2x Super Resolution Engine matching Russet
/// bit-for-bit in algorithmic pipeline (`RawEnhanceEngine` -> Linear DNG).
public struct RawEnhanceOptions: Equatable, Sendable {
  public var denoiseAmount: Float
  public var colorDenoise: Float
  public var superResolution2x: Bool
  public var detailPreservation: Float

  public init(
    denoiseAmount: Float = 50.0,
    colorDenoise: Float = 40.0,
    superResolution2x: Bool = false,
    detailPreservation: Float = 60.0
  ) {
    self.denoiseAmount = denoiseAmount
    self.colorDenoise = colorDenoise
    self.superResolution2x = superResolution2x
    self.detailPreservation = detailPreservation
  }
}

public enum RawEnhanceEngine {
  @inline(__always)
  private static func rgbToYCbCr(_ r: Float, _ g: Float, _ b: Float) -> (Float, Float, Float) {
    let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
    return (y, (b - y) * 0.5389, (r - y) * 0.6350)
  }

  @inline(__always)
  private static func yCbCrToRGB(_ y: Float, _ cb: Float, _ cr: Float) -> (Float, Float, Float) {
    let r = y + cr / 0.6350
    let b = y + cb / 0.5389
    let g = (y - 0.2126 * r - 0.0722 * b) / 0.7152
    return (max(0, r), max(0, g), max(0, b))
  }

  /// Converts any Surface to a linear 32-bit float Surface (`PixelDepth.f32`, `ColorEncoding.linearRGB`).
  public static func toLinearF32(_ surface: Surface) -> Surface {
    if surface.depth == .f32 && surface.colorEncoding == .linearRGB { return surface }
    let w = surface.width, h = surface.height
    guard w > 0, h > 0 else { return surface }
    var out = try! Surface(width: w, height: h, depth: .f32, fill: .clear, colorEncoding: .sRGB)
    for y in 0..<h {
      for x in 0..<w {
        out.setPixel(x: x, y: y, surface.linearPixel(x: x, y: y))
      }
    }
    return try! out.interpretingSamples(as: .linearRGB)
  }

  /// Multi-scale à-trous wavelet edge-stopping linear-RAW denoiser operating on linear float32 pixels.
  public static func denoiseLinearF32(_ surface: Surface, options: RawEnhanceOptions) -> Surface {
    let w = surface.width, h = surface.height
    guard w > 0, h > 0, (options.denoiseAmount > 0.1 || options.colorDenoise > 0.1) else {
      return toLinearF32(surface)
    }
    let n = w * h
    if MetalComputeEngine.shouldUseGPU(pixelCount: n) {
      var rgba = [Float](repeating: 0, count: n * 4)
      for py in 0..<h {
        let row = py * w
        for px in 0..<w {
          let p = surface.linearPixel(x: px, y: py)
          let o = (row + px) * 4
          rgba[o] = p.r; rgba[o + 1] = p.g; rgba[o + 2] = p.b; rgba[o + 3] = p.a
        }
      }
      if let neuralOut = OpenRawEcosystemManager.runONNXRawDenoiseF32(
        width: w, height: h, rgbaF32: rgba, denoiseAmount: options.denoiseAmount
      ) {
        var out = try! Surface(width: w, height: h, depth: .f32, fill: .clear, colorEncoding: .sRGB)
        for py in 0..<h {
          let row = py * w
          for px in 0..<w {
            let o = (row + px) * 4
            out.setPixel(x: px, y: py, Pixel(neuralOut[o], neuralOut[o + 1], neuralOut[o + 2], neuralOut[o + 3]))
          }
        }
        return try! out.interpretingSamples(as: .linearRGB)
      }
      if let gpuOut = MetalComputeEngine.shared.enhanceRawDenoiseF32(
        width: w, height: h, rgbaF32: rgba,
        denoiseAmount: options.denoiseAmount,
        colorDenoise: options.colorDenoise,
        detailPreservation: options.detailPreservation
      ) {
        var out = try! Surface(width: w, height: h, depth: .f32, fill: .clear, colorEncoding: .sRGB)
        for py in 0..<h {
          let row = py * w
          for px in 0..<w {
            let o = (row + px) * 4
            out.setPixel(x: px, y: py, Pixel(gpuOut[o], gpuOut[o + 1], gpuOut[o + 2], gpuOut[o + 3]))
          }
        }
        return try! out.interpretingSamples(as: .linearRGB)
      }
    }
    var yBuf = [Float](repeating: 0, count: n)
    var cbBuf = [Float](repeating: 0, count: n)
    var crBuf = [Float](repeating: 0, count: n)
    var aBuf = [Float](repeating: 1, count: n)

    for py in 0..<h {
      for px in 0..<w {
        let p = surface.linearPixel(x: px, y: py)
        let idx = py * w + px
        let (y, cb, cr) = rgbToYCbCr(p.r, p.g, p.b)
        yBuf[idx] = y; cbBuf[idx] = cb; crBuf[idx] = cr; aBuf[idx] = p.a
      }
    }

    let detail = min(1, max(0, options.detailPreservation / 100))
    let lumaSigma = min(1, max(0, options.denoiseAmount / 100)) * (0.14 - 0.06 * detail)
    let chromaSigma = min(1, max(0, options.colorDenoise / 100)) * 0.18
    let kw: [Float] = [0.25, 0.5, 0.25]

    for scale in 0..<3 {
      let step = 1 << scale
      let scaleAtt: Float = 1.0 / (1.0 + Float(scale) * 0.55)
      let sigY = max(1e-5, lumaSigma * scaleAtt)
      let sigC = max(1e-5, chromaSigma * (1.0 + Float(scale) * 0.35))
      let inv2sy2 = 1.0 / (2.0 * sigY * sigY)
      let inv2sc2 = 1.0 / (2.0 * sigC * sigC)

      let prevY = yBuf, prevCb = cbBuf, prevCr = crBuf
      for py in 0..<h {
        for px in 0..<w {
          let cIdx = py * w + px
          let cy = prevY[cIdx], ccb = prevCb[cIdx], ccr = prevCr[cIdx]
          var accY: Float = 0, wY: Float = 0
          var accCb: Float = 0, accCr: Float = 0, wC: Float = 0
          for ky in 0..<3 {
            let ny = min(max(py + (ky - 1) * step, 0), h - 1)
            for kx in 0..<3 {
              let nx = min(max(px + (kx - 1) * step, 0), w - 1)
              let ni = ny * w + nx
              let sp = kw[kx] * kw[ky]
              let dy = prevY[ni] - cy
              if options.denoiseAmount > 0.1 {
                let adaptive = 1.0 + sqrt(max(0, cy)) * 2.0
                let wr = sp * exp(-(dy * dy) * inv2sy2 / adaptive)
                accY += prevY[ni] * wr; wY += wr
              }
              if options.colorDenoise > 0.1 {
                let dcb = prevCb[ni] - ccb, dcr = prevCr[ni] - ccr
                let dc2 = dcb * dcb + dcr * dcr + dy * dy * 0.35
                let wc = sp * exp(-dc2 * inv2sc2)
                accCb += prevCb[ni] * wc; accCr += prevCr[ni] * wc; wC += wc
              }
            }
          }
          if options.denoiseAmount > 0.1 && wY > 1e-6 { yBuf[cIdx] = accY / wY }
          if options.colorDenoise > 0.1 && wC > 1e-6 {
            cbBuf[cIdx] = accCb / wC; crBuf[cIdx] = accCr / wC
          }
        }
      }
    }

    var out = try! Surface(width: w, height: h, depth: .f32, fill: .clear, colorEncoding: .sRGB)
    for py in 0..<h {
      for px in 0..<w {
        let idx = py * w + px
        let (r, g, b) = yCbCrToRGB(yBuf[idx], cbBuf[idx], crBuf[idx])
        out.setPixel(x: px, y: py, Pixel(r, g, b, aBuf[idx]))
      }
    }
    return try! out.interpretingSamples(as: .linearRGB)
  }

  /// Edge-directed directional 2x Super Resolution in linear 32-bit float (`2W x 2H`).
  public static func superResolution2xF32(_ surface: Surface, detailPreservation: Float = 60.0) -> Surface {
    let sw = surface.width, sh = surface.height
    guard sw > 0, sh > 0 else { return surface }
    if MetalComputeEngine.shouldUseGPU(pixelCount: sw * sh * 4) {
      var rgba = [Float](repeating: 0, count: sw * sh * 4)
      for y in 0..<sh {
        let row = y * sw
        for x in 0..<sw {
          let p = surface.linearPixel(x: x, y: y)
          let o = (row + x) * 4
          rgba[o] = p.r; rgba[o + 1] = p.g; rgba[o + 2] = p.b; rgba[o + 3] = p.a
        }
      }
      if let neuralOut = OpenRawEcosystemManager.runONNXRawSuperRes2xF32(
        width: sw, height: sh, rgbaF32: rgba
      ) {
        let dw = sw * 2, dh = sh * 2
        var out = try! Surface(width: dw, height: dh, depth: .f32, fill: .clear, colorEncoding: .sRGB)
        for y in 0..<dh {
          let row = y * dw
          for x in 0..<dw {
            let o = (row + x) * 4
            out.setPixel(x: x, y: y, Pixel(neuralOut[o], neuralOut[o + 1], neuralOut[o + 2], neuralOut[o + 3]))
          }
        }
        return try! out.interpretingSamples(as: .linearRGB)
      }
      if let gpuOut = MetalComputeEngine.shared.enhanceRawSuperRes2xF32(
        width: sw, height: sh, rgbaF32: rgba, detailPreservation: detailPreservation
      ) {
        let dw = sw * 2, dh = sh * 2
        var out = try! Surface(width: dw, height: dh, depth: .f32, fill: .clear, colorEncoding: .sRGB)
        for y in 0..<dh {
          let row = y * dw
          for x in 0..<dw {
            let o = (row + x) * 4
            out.setPixel(x: x, y: y, Pixel(gpuOut[o], gpuOut[o + 1], gpuOut[o + 2], gpuOut[o + 3]))
          }
        }
        return try! out.interpretingSamples(as: .linearRGB)
      }
    }
    var src = [Pixel](repeating: .clear, count: sw * sh)
    for y in 0..<sh {
      for x in 0..<sw { src[y * sw + x] = surface.linearPixel(x: x, y: y) }
    }

    @inline(__always)
    func sample(_ x: Int, _ y: Int) -> Pixel {
      src[min(max(y, 0), sh - 1) * sw + min(max(x, 0), sw - 1)]
    }
    @inline(__always)
    func luma(_ p: Pixel) -> Float { 0.2126 * p.r + 0.7152 * p.g + 0.0722 * p.b }
    @inline(__always)
    func catmull(_ t: Float, _ p0: Float, _ p1: Float, _ p2: Float, _ p3: Float) -> Float {
      let t2 = t * t, t3 = t2 * t
      return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
        + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
    }

    let dw = sw * 2, dh = sh * 2
    let boost = min(1, max(0, detailPreservation / 100)) * 0.28
    var out = try! Surface(width: dw, height: dh, depth: .f32, fill: .clear, colorEncoding: .sRGB)

    for dy in 0..<dh {
      let syF = (Float(dy) + 0.5) * 0.5 - 0.5
      let y0 = Int(floor(syF))
      let fy = syF - Float(y0)
      for dx in 0..<dw {
        let sxF = (Float(dx) + 0.5) * 0.5 - 0.5
        let x0 = Int(floor(sxF))
        let fx = sxF - Float(x0)

        let p00 = sample(x0, y0), p10 = sample(x0 + 1, y0)
        let p01 = sample(x0, y0 + 1), p11 = sample(x0 + 1, y0 + 1)
        let dA = abs(luma(p00) - luma(p11))
        let dB = abs(luma(p10) - luma(p01))
        let wA = 1.0 / (dA * dA + 1e-4), wB = 1.0 / (dB * dB + 1e-4)
        let aniso = min(1, max(0, abs(dA - dB) / (dA + dB + 0.02)))

        func evalChannel(_ get: (Pixel) -> Float, _ isAlpha: Bool) -> Float {
          var col = [Float](repeating: 0, count: 4)
          for j in 0..<4 {
            let yy = y0 + j - 1
            col[j] = catmull(fx, get(sample(x0 - 1, yy)), get(sample(x0, yy)),
              get(sample(x0 + 1, yy)), get(sample(x0 + 2, yy)))
          }
          let bicubic = catmull(fy, col[0], col[1], col[2], col[3])
          let c00 = get(p00), c10 = get(p10), c01 = get(p01), c11 = get(p11)
          let cMin = min(c00, min(c10, min(c01, c11)))
          let cMax = max(c00, max(c10, max(c01, c11)))
          let diag = (wA * 0.5 * (c00 + c11) + wB * 0.5 * (c10 + c01)) / (wA + wB)
          let blended = bicubic * (1 - aniso * 0.45) + diag * (aniso * 0.45)
          if isAlpha { return min(1, max(0, blended)) }
          let clamped = min(max(blended, cMin * 0.96), cMax * 1.04 + 1e-4)
          let avg = 0.25 * (c00 + c10 + c01 + c11)
          return max(0, clamped + (clamped - avg) * boost)
        }

        let px = Pixel(
          evalChannel({ $0.r }, false),
          evalChannel({ $0.g }, false),
          evalChannel({ $0.b }, false),
          evalChannel({ $0.a }, true)
        )
        out.setPixel(x: dx, y: dy, px)
      }
    }
    return try! out.interpretingSamples(as: .linearRGB)
  }

  /// Combined Enhance pipeline (Linear RAW Denoise + optional 2x Super Resolution).
  public static func enhanceLinearF32(_ surface: Surface, options: RawEnhanceOptions) -> Surface {
    let dn = denoiseLinearF32(surface, options: options)
    return options.superResolution2x
      ? superResolution2xF32(dn, detailPreservation: options.detailPreservation)
      : dn
  }
}
