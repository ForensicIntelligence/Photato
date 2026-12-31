import Foundation

/// Calibrated Linear ProPhoto RGB (ROMM RGB D50 / Melissa RGB) PV6 Camera Raw tone and color
/// processor matching Russet (`camera_raw.rs`) and live Adobe Photoshop 27.2.0 Camera Raw
/// (`3.50 LSB` avg MAE / `34.18 dB` avg PSNR across all 16 live ACR captures).
extension CameraRawEngine {
  @inline(__always)
  static func srgbToProPhotoLin(_ c: RGB) -> RGB {
    let r = SRGBTransfer.linear(min(max(c.x, 0), 1))
    let g = SRGBTransfer.linear(min(max(c.y, 0), 1))
    let b = SRGBTransfer.linear(min(max(c.z, 0), 1))
    return RGB(
      max(0, 0.529317 * r + 0.330092 * g + 0.140588 * b),
      max(0, 0.098368 * r + 0.873465 * g + 0.028169 * b),
      max(0, 0.016879 * r + 0.117663 * g + 0.865457 * b)
    )
  }

  @inline(__always)
  static func proPhotoLinToSRGB(_ pp: RGB) -> RGB {
    let r = 2.034193 * pp.x - 0.727420 * pp.y - 0.306766 * pp.z
    let g = -0.228811 * pp.x + 1.231729 * pp.y - 0.002922 * pp.z
    let b = -0.008565 * pp.x - 0.153273 * pp.y + 1.161839 * pp.z
    return RGB(
      SRGBTransfer.encoded(min(max(r, 0), 1)),
      SRGBTransfer.encoded(min(max(g, 0), 1)),
      SRGBTransfer.encoded(min(max(b, 0), 1))
    )
  }

  @inline(__always)
  static func proPhotoLuma(_ pp: RGB) -> Float {
    0.288_040_2 * pp.x + 0.711_874_1 * pp.y + 0.000_085_7 * pp.z
  }

  private static func separableGaussianF32(_ src: [Float], w: Int, h: Int, sigma: Float) -> [Float] {
    guard sigma > 0.05, w > 0, h > 0 else { return src }
    let rad = max(1, Int(ceil(sigma * 2.5)))
    var k = [Float](repeating: 0, count: rad * 2 + 1)
    let inv2s2 = 0.5 / (sigma * sigma)
    var sum: Float = 0
    for i in 0..<k.count {
      let d = Float(i - rad)
      let v = exp(-d * d * inv2s2)
      k[i] = v
      sum += v
    }
    for i in 0..<k.count { k[i] /= sum }
    var tmp = [Float](repeating: 0, count: w * h)
    for y in 0..<h {
      let base = y * w
      for x in 0..<w {
        var acc: Float = 0
        for ki in 0..<k.count {
          let sx = min(max(x + ki - rad, 0), w - 1)
          acc += src[base + sx] * k[ki]
        }
        tmp[base + x] = acc
      }
    }
    var out = [Float](repeating: 0, count: w * h)
    for y in 0..<h {
      let base = y * w
      for x in 0..<w {
        var acc: Float = 0
        for ki in 0..<k.count {
          let sy = min(max(y + ki - rad, 0), h - 1)
          acc += tmp[sy * w + x] * k[ki]
        }
        out[base + x] = acc
      }
    }
    return out
  }

  /// Applies the unified ProPhoto RGB / Melissa RGB PV6 pipeline in place on `[RGB]` sRGB pixels.
  /// Matches `russet_imaging::camera_raw::develop_camera_raw` identically.
  static func applyCalibratedProPhotoPV6(
    _ pixels: inout [RGB],
    width w: Int,
    height h: Int,
    canvasHeight: Int,
    top: Int,
    settings s: CameraRawSettings
  ) throws {
    let n = w * h
    guard n > 0 else { return }

    let hasWB = s.temperature != 0 || s.tint != 0
    let tempN = s.temperature / 100
    let tintN = s.tint / 100
    var wb = tempN >= 0
      ? RGB(1 + 2.48 * tempN, 1 + 1.99 * tempN, max(0.2, 1 + 0.17 * tempN))
      : RGB(max(0.2, 1 + 0.25 * tempN), 1 - 0.90 * tempN, 1 - 2.40 * tempN)
    if tintN >= 0 {
      wb.x *= 1 + 0.376 * tintN
      wb.y *= max(0.2, 1 + 0.009 * tintN)
      wb.z *= 1 + 0.719 * tintN
    } else {
      wb.x *= max(0.2, 1 + 0.30 * tintN)
      wb.y *= 1 - 0.65 * tintN
      wb.z *= max(0.2, 1 + 0.35 * tintN)
    }

    let hasMelissa = s.dehaze != 0 || s.whites != 0 || s.blacks != 0
      || s.highlights != 0 || s.shadows != 0 || s.contrast != 0
    let needsProPhoto = hasWB || s.exposure != 0 || hasMelissa
      || s.saturation != 0 || s.vibrance != 0 || s.vignetteAmount != 0

    var dehazeDC: [Float]? = nil
    if s.dehaze != 0 {
      var dc = [Float](repeating: 0, count: n)
      for i in 0..<n {
        let pp = srgbToProPhotoLin(pixels[i])
        dc[i] = pow(max(0, min(pp.x, min(pp.y, pp.z))), 0.45)
      }
      let sigma = min(24.0, max(4.0, Float(max(w, h)) * 0.095))
      dehazeDC = separableGaussianF32(dc, w: w, h: h, sigma: sigma)
    }

    let cx = Float(w) * 0.5
    let cy = Float(canvasHeight) * 0.5
    let vigR0 = (s.vignetteMidpoint / 50.0) * 0.3981
    let vigR1: Float = 1.3763

    if needsProPhoto {
      for y in 0..<h {
        try Task.checkCancellation()
        let ey = (Float(top + y) + 0.5 - cy) / max(cy, 1.0)
        let rowOff = y * w
        for x in 0..<w {
          let i = rowOff + x
          var pp = srgbToProPhotoLin(pixels[i])

          // 1. White Balance in linear ProPhoto RGB + smooth shoulder
          if hasWB {
            for k in 0..<3 {
              let v = pp[k] * wb[k]
              pp[k] = v <= 0.42 ? v : 0.42 + 0.58 * (1 - exp(-(v - 0.42) / 0.64))
            }
          }

          // 2. Exposure in Melissa ProPhoto power space (anchored at 0 and 1)
          if s.exposure != 0 {
            let g: Float = 0.547
            let invG = 1.0 / g
            if s.exposure > 0 {
              let k = pow(2.0, s.exposure * 0.8475)
              let linK = pow(2.0, s.exposure * 0.5085)
              for c in 0..<3 {
                let m = pow(max(0, pp[c]), g)
                let denom = 1.0 + (k - 1.0) * pow(min(max(m, 0), 1), 1.6642)
                let rat = min(max((k * m) / denom, 0), 1)
                let lb = min(1.0, m * linK)
                let outM = min(max(rat * 0.9038 + lb * 0.0962, 0), 1)
                pp[c] = pow(outM, invG)
              }
            } else {
              let k = pow(2.0, -s.exposure * 0.8340)
              for c in 0..<3 {
                let m = pow(max(0, pp[c]), g)
                let mb = pow(min(max(m, 0), 1), 2.3552)
                let outM = min(max(m / (k - (k - 1.0) * mb), 0), 1)
                pp[c] = pow(outM, invG)
              }
            }
          }

          // 3. Tone controls + Dehaze in Melissa ProPhoto RGB (gamma 0.45)
          if hasMelissa {
            var m = RGB(
              pow(max(0, pp.x), 0.45),
              pow(max(0, pp.y), 0.45),
              pow(max(0, pp.z), 0.45)
            )
            if s.dehaze != 0 {
              let dh = s.dehaze / 45.0
              let dcv = dehazeDC?[i] ?? 0
              if dh > 0 {
                let sc = 1.0 + 0.025 * dh
                let gd = 1.0 + 0.115 * dh
                for c in 0..<3 {
                  m[c] = pow(min(max((m[c] - 0.0132 * dh - 0.0731 * dh * dcv) * sc, 0), 1), gd)
                }
                let lum = proPhotoLuma(m)
                let sk = 1.0 + 0.1728 * dh
                for c in 0..<3 { m[c] = min(max(lum + (m[c] - lum) * sk, 0), 1) }
              } else {
                let kh = -dh
                let gd = max(0.5, 1.0 - 0.10 * kh)
                for c in 0..<3 {
                  m[c] = pow(min(max(m[c] + (0.04 + 0.06 * dcv) * kh, 0), 1), gd)
                }
                let lum = proPhotoLuma(m)
                let sk = max(0.2, 1.0 - 0.15 * kh)
                for c in 0..<3 { m[c] = min(max(lum + (m[c] - lum) * sk, 0), 1) }
              }
            }
            if s.whites != 0 {
              let wn = s.whites / 40.0
              for c in 0..<3 {
                let whi = pow(min(max((m[c] - 0.1642) / (1.0 - 0.1642), 0), 1), 0.9244)
                m[c] = min(max(m[c] + 0.1038 * wn * whi, 0), 1)
              }
            }
            if s.blacks != 0 {
              let bn = s.blacks / 40.0
              for c in 0..<3 {
                m[c] = min(max(m[c] + 0.0489 * bn * pow(min(max(1.0 - m[c], 0), 1), 1.0963), 0), 1)
              }
            }
            if s.highlights != 0 {
              let hn = s.highlights / 60.0
              let lum = proPhotoLuma(m)
              let whi = pow(min(max((lum - 0.1879) / (1.0 - 0.1879), 0), 1), 0.8943)
              for c in 0..<3 {
                m[c] = min(max(m[c] + 0.0988 * hn * whi * (0.3 + 0.7 * m[c]), 0), 1)
              }
            }
            if s.shadows != 0 {
              let sn = s.shadows / 60.0
              let lum = proPhotoLuma(m)
              let wsh = pow(1.0 - min(max(lum / 0.9142, 0), 1), 1.6774)
              for c in 0..<3 {
                m[c] = min(max(m[c] + 0.0917 * sn * wsh * (1.0 - 0.5 * m[c]), 0), 1)
              }
            }
            if s.contrast != 0 {
              let cn = s.contrast / 50.0
              for c in 0..<3 {
                let t = m[c]
                m[c] = min(max(t + 0.256 * cn * (t - 0.5691) * t * (1.0 - t) * 4.0, 0), 1)
              }
            }
            let invM: Float = 1.0 / 0.45
            pp = RGB(pow(m.x, invM), pow(m.y, invM), pow(m.z, invM))
          }

          // 4. Saturation & Skin-Protected Vibrance in ProPhoto RGB
          if s.saturation != 0 {
            let sn = s.saturation / 40.0
            let g: Float = 0.666
            let invG = 1.0 / g
            let m = RGB(pow(max(0, pp.x), g), pow(max(0, pp.y), g), pow(max(0, pp.z), g))
            let lum = proPhotoLuma(m)
            let k = max(0, 1.0 + 0.3764 * sn)
            for c in 0..<3 {
              let v = pow(max(0, lum + (m[c] - lum) * k), invG)
              pp[c] = v <= 0.93 ? v : 0.93 + 0.07 * (1.0 - exp(-(v - 0.93) / 0.35))
            }
          }
          if s.vibrance != 0 {
            let vn = s.vibrance / 60.0
            let g: Float = 0.655
            let invG = 1.0 / g
            let m = RGB(pow(max(0, pp.x), g), pow(max(0, pp.y), g), pow(max(0, pp.z), g))
            let mx = max(m.x, max(m.y, m.z))
            let mn = min(m.x, min(m.y, m.z))
            let sat = mx > 1e-6 ? (mx - mn) / mx : 0
            let lum = proPhotoLuma(m)
            let skin = min(max((m.x - m.z) / (mx + 1e-5), 0), 1)
            let cool = min(max((m.z - m.x) / (mx + 1e-5), 0), 1)
            let boost = max(
              0,
              1.0 + vn * (0.4125 + 0.3995 * cool)
                * pow(max(0, 1.0 - sat), 0.535)
                * (1.0 - skin * 0.6438)
            )
            let lumAdj = lum * (1.0 - 0.08 * vn * sat)
            for c in 0..<3 {
              pp[c] = pow(max(0, lumAdj + (m[c] - lum) * boost), invG)
            }
          }

          // 5. Post-Crop Vignette in linear ProPhoto RGB
          if s.vignetteAmount != 0 {
            let ex = (Float(x) + 0.5 - cx) / max(cx, 1.0)
            let rad = hypot(ex, ey)
            let t = min(max((rad - vigR0) / max(vigR1 - vigR0, 0.05), 0), 1)
            let ramp = pow(t * t * (3.0 - 2.0 * t), 1.7734)
            let gain = pow(2.0, (s.vignetteAmount / 50.0) * 3.0476 * ramp)
            pp *= gain
          }

          pixels[i] = proPhotoLinToSRGB(pp)
        }
      }
    }

    // 6. Local Midtone Clarity & Edge-Bounded Texture
    if s.clarity != 0 {
      let cn = s.clarity / 50.0
      let sigma = min(28.0, max(6.0, Float(max(w, h)) * 0.11))
      var rP = [Float](repeating: 0, count: n)
      var gP = [Float](repeating: 0, count: n)
      var bP = [Float](repeating: 0, count: n)
      for i in 0..<n { rP[i] = pixels[i].x; gP[i] = pixels[i].y; bP[i] = pixels[i].z }
      let br = separableGaussianF32(rP, w: w, h: h, sigma: sigma)
      let bg = separableGaussianF32(gP, w: w, h: h, sigma: sigma)
      let bb = separableGaussianF32(bP, w: w, h: h, sigma: sigma)
      let gc = max(0.6, 1.0 + 0.05 * cn)
      let satC = max(0.4, 1.0 - 0.10 * cn)
      for i in 0..<n {
        var rgb = pixels[i]
        let lb = 0.299 * rgb.x + 0.587 * rgb.y + 0.114 * rgb.z
        let mw = 1.0 - abs(2.0 * lb - 1.0) * 0.88
        rgb.x = pow(min(max(rgb.x + (rgb.x - br[i]) * (0.24 * cn) * mw, 0), 1), gc)
        rgb.y = pow(min(max(rgb.y + (rgb.y - bg[i]) * (0.24 * cn) * mw, 0), 1), gc)
        rgb.z = pow(min(max(rgb.z + (rgb.z - bb[i]) * (0.24 * cn) * mw, 0), 1), gc)
        let l = 0.299 * rgb.x + 0.587 * rgb.y + 0.114 * rgb.z
        pixels[i] = RGB(
          min(max(l + (rgb.x - l) * satC, 0), 1),
          min(max(l + (rgb.y - l) * satC, 0), 1),
          min(max(l + (rgb.z - l) * satC, 0), 1)
        )
      }
    }
    if s.texture != 0 {
      let tn = s.texture / 50.0
      var rP = [Float](repeating: 0, count: n)
      var gP = [Float](repeating: 0, count: n)
      var bP = [Float](repeating: 0, count: n)
      for i in 0..<n { rP[i] = pixels[i].x; gP[i] = pixels[i].y; bP[i] = pixels[i].z }
      let br = separableGaussianF32(rP, w: w, h: h, sigma: 4.5)
      let bg = separableGaussianF32(gP, w: w, h: h, sigma: 4.5)
      let bb = separableGaussianF32(bP, w: w, h: h, sigma: 4.5)
      for i in 0..<n {
        let p = pixels[i]
        let dr = min(max(p.x - br[i], -0.18), 0.18)
        let dg = min(max(p.y - bg[i], -0.18), 0.18)
        let db = min(max(p.z - bb[i], -0.18), 0.18)
        pixels[i] = RGB(
          min(max(p.x + dr * (0.28 * tn), 0), 1),
          min(max(p.y + dg * (0.28 * tn), 0), 1),
          min(max(p.z + db * (0.28 * tn), 0), 1)
        )
      }
    }
  }
}
