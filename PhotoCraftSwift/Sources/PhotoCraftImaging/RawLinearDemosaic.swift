import Foundation
import PhotoCraftCore

/// Clean-room linear 32-bit float Bayer RCD & Fujifilm X-Trans demosaicing with
/// Chromatic Highlight Recovery, matching Russet's `raw_demosaic.rs` cross-platform reference.
public enum RawCFAPattern: Equatable, Sendable {
  case rggb
  case bggr
  case grbg
  case gbrg
  case xTrans([UInt8])

  public static let fujiXTransDefault = RawCFAPattern.xTrans([
    1, 2, 0, 1, 0, 2,
    0, 1, 1, 2, 1, 1,
    2, 1, 1, 0, 1, 1,
    1, 0, 2, 1, 2, 0,
    2, 1, 1, 0, 1, 1,
    0, 1, 1, 2, 1, 1,
  ])

  @inline(__always)
  public func colorAt(x: Int, y: Int) -> Int {
    switch self {
    case .rggb:
      if (y & 1) == 0 && (x & 1) == 0 { return 0 }
      if (y & 1) == 1 && (x & 1) == 1 { return 2 }
      return 1
    case .bggr:
      if (y & 1) == 0 && (x & 1) == 0 { return 2 }
      if (y & 1) == 1 && (x & 1) == 1 { return 0 }
      return 1
    case .grbg:
      if (y & 1) == 0 && (x & 1) == 1 { return 0 }
      if (y & 1) == 1 && (x & 1) == 0 { return 2 }
      return 1
    case .gbrg:
      if (y & 1) == 0 && (x & 1) == 1 { return 2 }
      if (y & 1) == 1 && (x & 1) == 0 { return 0 }
      return 1
    case .xTrans(let grid):
      guard grid.count == 36 else { return 1 }
      return Int(grid[(y % 6) * 6 + (x % 6)])
    }
  }
}

public struct RawLinearSensorPlane: Sendable {
  public var width: Int
  public var height: Int
  public var cfa: RawCFAPattern
  public var blackLevel: (Float, Float, Float, Float)
  public var whiteLevel: (Float, Float, Float, Float)
  public var wbMultipliers: (Float, Float, Float)
  public var data: [Float]

  public init(
    width: Int,
    height: Int,
    cfa: RawCFAPattern,
    blackLevel: (Float, Float, Float, Float) = (0, 0, 0, 0),
    whiteLevel: (Float, Float, Float, Float) = (16383, 16383, 16383, 16383),
    wbMultipliers: (Float, Float, Float) = (1, 1, 1),
    data: [Float]
  ) {
    self.width = width
    self.height = height
    self.cfa = cfa
    self.blackLevel = blackLevel
    self.whiteLevel = whiteLevel
    self.wbMultipliers = wbMultipliers
    self.data = data
  }
}

public enum RawLinearDemosaic {
  public static func demosaicF32(_ plane: RawLinearSensorPlane) -> Surface {
    let w = plane.width, h = plane.height
    guard w > 0, h > 0, plane.data.count >= w * h else {
      return (try? Surface(width: 1, height: 1, depth: .f32, fill: .clear, colorEncoding: .linearRGB))!
    }

    let n = w * h
    let bl = [plane.blackLevel.0, plane.blackLevel.1, plane.blackLevel.2, plane.blackLevel.3]
    let wl = [plane.whiteLevel.0, plane.whiteLevel.1, plane.whiteLevel.2, plane.whiteLevel.3]
    let minWB = max(1e-5, min(plane.wbMultipliers.0, min(plane.wbMultipliers.1, plane.wbMultipliers.2)))
    let wb = [plane.wbMultipliers.0 / minWB, plane.wbMultipliers.1 / minWB, plane.wbMultipliers.2 / minWB]

    var cfa = [Float](repeating: 0, count: n)
    var clipped = [Bool](repeating: false, count: n)
    var clippedU8 = [UInt8](repeating: 0, count: n)
    for y in 0..<h {
      let rowBase = y * w
      for x in 0..<w {
        let ch = plane.cfa.colorAt(x: x, y: y)
        let phase = ch == 0 ? 0 : (ch == 1 ? ((y & 1) == 0 ? 1 : 2) : 3)
        let b = bl[phase]
        let wt = max(b + 1.0, wl[phase])
        let lin = max(0.0, (plane.data[rowBase + x] - b) / (wt - b))
        let isClip = lin >= 0.985
        clipped[rowBase + x] = isClip
        clippedU8[rowBase + x] = isClip ? 1 : 0
        cfa[rowBase + x] = lin * wb[ch]
      }
    }

    // Native Apple Silicon Metal GPU fast path for Bayer mosaics (single MTLCommandBuffer, StorageModeShared UMA)
    let bayerCode: Int32? = {
      switch plane.cfa {
      case .rggb: return 0
      case .bggr: return 1
      case .grbg: return 2
      case .gbrg: return 3
      case .xTrans: return nil
      }
    }()
    if let code = bayerCode,
       MetalComputeEngine.shouldUseGPU(pixelCount: n),
       let gpuOut = MetalComputeEngine.shared.demosaicBayerRCDF32(
         width: w, height: h, cfaPatternCode: code, normalizedCFA: cfa, clippedMask: clippedU8
       ) {
      var out = try! Surface(width: w, height: h, depth: .f32, fill: .clear, colorEncoding: .sRGB)
      for y in 0..<h {
        let row = y * w
        for x in 0..<w {
          let o = (row + x) * 4
          out.setPixel(x: x, y: y, Pixel(gpuOut[o], gpuOut[o + 1], gpuOut[o + 2], gpuOut[o + 3]))
        }
      }
      return try! out.interpretingSamples(as: .linearRGB)
    }

    @inline(__always)
    func sample(_ buf: [Float], _ x: Int, _ y: Int) -> Float {
      let cx = min(max(x, 0), w - 1)
      let cy = min(max(y, 0), h - 1)
      return buf[cy * w + cx]
    }

    let eps: Float = 1e-5
    var green = cfa
    if case .xTrans = plane.cfa {
      let dirs = [(1, 0), (0, 1), (1, 1), (1, -1)]
      for y in 0..<h {
        for x in 0..<w where plane.cfa.colorAt(x: x, y: y) != 1 {
          var sumW: Float = 0, sumG: Float = 0
          for (dx, dy) in dirs {
            var vals: [Float] = []
            for sign in [-1, 1] {
              for dist in 1...2 {
                let nx = min(max(x + dx * sign * dist, 0), w - 1)
                let ny = min(max(y + dy * sign * dist, 0), h - 1)
                if plane.cfa.colorAt(x: nx, y: ny) == 1 {
                  vals.append(cfa[ny * w + nx])
                  break
                }
              }
            }
            if vals.count == 2 {
              let g = abs(vals[0] - vals[1])
              let wt = 1.0 / (g * g + eps)
              sumW += wt; sumG += wt * 0.5 * (vals[0] + vals[1])
            } else if vals.count == 1 {
              sumW += 0.25; sumG += 0.25 * vals[0]
            }
          }
          if sumW > 0 { green[y * w + x] = max(0, sumG / sumW) }
        }
      }
    } else {
      for y in 0..<h {
        for x in 0..<w where plane.cfa.colorAt(x: x, y: y) != 1 {
          let c0 = sample(cfa, x, y)
          let gn = sample(cfa, x, y - 1), gs = sample(cfa, x, y + 1)
          let gw = sample(cfa, x - 1, y), ge = sample(cfa, x + 1, y)
          let cn = sample(cfa, x, y - 2), cs = sample(cfa, x, y + 2)
          let cw = sample(cfa, x - 2, y), ce = sample(cfa, x + 2, y)

          let vGrad = abs(gn - gs) + abs(2 * c0 - cn - cs)
            + 0.5 * (abs(sample(cfa, x, y - 3) - gn) + abs(sample(cfa, x, y + 3) - gs))
          let hGrad = abs(gw - ge) + abs(2 * c0 - cw - ce)
            + 0.5 * (abs(sample(cfa, x - 3, y) - gw) + abs(sample(cfa, x + 3, y) - ge))
          let vEst = 0.5 * (gn + gs) + 0.25 * (2 * c0 - cn - cs)
          let hEst = 0.5 * (gw + ge) + 0.25 * (2 * c0 - cw - ce)
          let wv = 1.0 / (vGrad * vGrad + eps), wh = 1.0 / (hGrad * hGrad + eps)
          let est = (wv * vEst + wh * hEst) / (wv + wh)
          let gMin = min(gn, min(gs, min(gw, ge)))
          let gMax = max(gn, max(gs, max(gw, ge)))
          green[y * w + x] = max(0, min(max(est, gMin * 0.85), gMax * 1.15))
        }
      }
    }

    var pixels = [Pixel](repeating: .clear, count: n)
    let isXTrans: Bool = { if case .xTrans = plane.cfa { return true }; return false }()

    for y in 0..<h {
      for x in 0..<w {
        let idx = y * w + x
        let g0 = green[idx]
        let ch = plane.cfa.colorAt(x: x, y: y)
        var r: Float = g0, b: Float = g0
        if isXTrans {
          var rSum: Float = 0, rW: Float = 0, bSum: Float = 0, bW: Float = 0
          for dy in -2...2 {
            let ny = min(max(y + dy, 0), h - 1)
            for dx in -2...2 {
              let nx = min(max(x + dx, 0), w - 1)
              let nch = plane.cfa.colorAt(x: nx, y: ny)
              if nch == 1 { continue }
              let wt = 1.0 / Float(max(1, dx * dx + dy * dy))
              let cd = cfa[ny * w + nx] - green[ny * w + nx]
              if nch == 0 { rSum += wt * cd; rW += wt } else { bSum += wt * cd; bW += wt }
            }
          }
          r = ch == 0 ? cfa[idx] : (rW > 0 ? max(0, g0 + rSum / rW) : g0)
          b = ch == 2 ? cfa[idx] : (bW > 0 ? max(0, g0 + bSum / bW) : g0)
        } else {
          func diff(_ dx: Int, _ dy: Int) -> Float { sample(cfa, x + dx, y + dy) - sample(green, x + dx, y + dy) }
          if ch == 0 {
            r = cfa[idx]
            let nw = diff(-1, -1), ne = diff(1, -1), sw = diff(-1, 1), se = diff(1, 1)
            let wp = 1.0 / ((nw - se) * (nw - se) + eps), wq = 1.0 / ((ne - sw) * (ne - sw) + eps)
            b = max(0, g0 + (wp * 0.5 * (nw + se) + wq * 0.5 * (ne + sw)) / (wp + wq))
          } else if ch == 2 {
            b = cfa[idx]
            let nw = diff(-1, -1), ne = diff(1, -1), sw = diff(-1, 1), se = diff(1, 1)
            let wp = 1.0 / ((nw - se) * (nw - se) + eps), wq = 1.0 / ((ne - sw) * (ne - sw) + eps)
            r = max(0, g0 + (wp * 0.5 * (nw + se) + wq * 0.5 * (ne + sw)) / (wp + wq))
          } else {
            let hCh = plane.cfa.colorAt(x: min(x + 1, w - 1), y: y)
            let hd = 0.5 * (diff(-1, 0) + diff(1, 0))
            let vd = 0.5 * (diff(0, -1) + diff(0, 1))
            if hCh == 0 { r = max(0, g0 + hd); b = max(0, g0 + vd) }
            else { r = max(0, g0 + vd); b = max(0, g0 + hd) }
          }
        }
        // Chromatic highlight reconstruction
        if clipped[idx] {
          let maxC = max(r, max(g0, b))
          let minC = min(r, min(g0, b))
          if maxC > 0.98 {
            let blend = min(1.0, max(0.0, (maxC - 0.98) / 0.35))
            let lum = max(minC, r * 0.2126 + g0 * 0.7152 + b * 0.0722)
            let target = max(lum, maxC * 0.96)
            r = r * (1 - blend) + target * blend
            let gNew = g0 * (1 - blend) + target * blend
            b = b * (1 - blend) + target * blend
            pixels[idx] = Pixel(r, gNew, b, 1.0)
            continue
          }
        }
        pixels[idx] = Pixel(r, g0, b, 1.0)
      }
    }

    var surface = try! Surface(width: w, height: h, depth: .f32, fill: .clear, colorEncoding: .sRGB)
    for y in 0..<h {
      for x in 0..<w {
        surface.setPixel(x: x, y: y, pixels[y * w + x])
      }
    }
    return try! surface.interpretingSamples(as: .linearRGB)
  }
}
