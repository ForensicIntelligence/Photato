import Foundation

// MARK: - Step 1052: Selected-Pixel Nonlinear Warp & Multi-Mode Selected-Pixel Transform

public enum Phase2SelectedPixelWarp {
  /// Warps ONLY the selected pixels of `layerID` using any Photoshop `WarpDefinition`
  /// (all 15 analytic Warp presets — Arc, Arch, Bulge, Flag, Wave, Fish, Fisheye, Inflate, Squeeze, Twist, etc.
  /// — plus custom cubic Bézier mesh grids with split warp lines), coherently warping the selection mask,
  /// filling the vacated hole on Background or transparent layers, and preserving RGB8/RGB16/linear RGB32 HDR.
  public static func applyWarp(
    to document: CraftDocument,
    layerID: UUID,
    warp: WarpDefinition,
    resampling: Resampling = .bilinear,
    backgroundColor: Pixel = .white
  ) throws -> CraftDocument {
    try document.validate()
    try warp.validate()
    guard let idx = document.layers.firstIndex(where: { $0.id == layerID }),
          !document.isLocked(layerID), !document.isImageLocked(layerID),
          case .raster(let original) = document.layers[idx].content,
          let selMask = try document.coverageSelection(),
          let selBounds = selMask.bounds
    else {
      throw CraftError.unsupported("Selected-pixel warp requires an unlocked raster layer with an active selection.")
    }
    if warp.isIdentity { return document }

    let layer = document.layers[idx]
    let isBg = layer.isBackground
    let linear = original.colorEncoding == .linearRGB
    let holeColor = linear ? SRGBTransfer.linear(backgroundColor) : backgroundColor
    let w = original.width, h = original.height
    let bw = Double(max(1, selBounds.width))
    let bh = Double(max(1, selBounds.height))

    // Build forward displacement lookup on normalized selection grid and invert via Gauss-Newton iteration
    func forwardPoint(u: Double, v: Double) -> PathPoint {
      let local = warp.point(u * bw, v * bh, width: bw, height: bh)
      return PathPoint(Double(selBounds.x) + local.x, Double(selBounds.y) + local.y)
    }

    // Invert forwardPoint(u, v) = (targetX, targetY) with 6 damped Newton steps (accurate to < 1e-4 px)
    func inverseUV(docX: Double, docY: Double) -> (Double, Double)? {
      var u = (docX - Double(selBounds.x)) / bw
      var v = (docY - Double(selBounds.y)) / bh
      let eps = 1e-3
      for _ in 0..<8 {
        let f = forwardPoint(u: u, v: v)
        let rx = f.x - docX, ry = f.y - docY
        if rx * rx + ry * ry < 1e-6 { break }
        let fu = forwardPoint(u: u + eps, v: v)
        let fv = forwardPoint(u: u, v: v + eps)
        let j00 = (fu.x - f.x) / eps, j01 = (fv.x - f.x) / eps
        let j10 = (fu.y - f.y) / eps, j11 = (fv.y - f.y) / eps
        let det = j00 * j11 - j01 * j10
        guard abs(det) > 1e-9 else { break }
        let du = (j11 * rx - j01 * ry) / det
        let dv = (-j10 * rx + j00 * ry) / det
        u -= max(-0.25, min(0.25, du))
        v -= max(-0.25, min(0.25, dv))
      }
      guard u.isFinite, v.isFinite, u >= -0.02, u <= 1.02, v >= -0.02, v <= 1.02 else { return nil }
      return (u, v)
    }

    // Estimate warped bounding box from 17x17 sample grid
    var minX = selBounds.x, minY = selBounds.y
    var maxX = selBounds.x + selBounds.width, maxY = selBounds.y + selBounds.height
    for gy in 0...16 {
      for gx in 0...16 {
        let p = forwardPoint(u: Double(gx) / 16.0, v: Double(gy) / 16.0)
        if p.x.isFinite && p.y.isFinite {
          minX = min(minX, Int(floor(p.x)) - 2)
          minY = min(minY, Int(floor(p.y)) - 2)
          maxX = max(maxX, Int(ceil(p.x)) + 2)
          maxY = max(maxY, Int(ceil(p.y)) + 2)
        }
      }
    }
    minX = max(0, minX); minY = max(0, minY)
    maxX = min(document.width, maxX); maxY = min(document.height, maxY)

    func readSrc(_ x: Int, _ y: Int) -> Pixel {
      let cx = max(0, min(w - 1, x)), cy = max(0, min(h - 1, y))
      return linear ? original.linearPixel(x: cx, y: cy) : original.pixel(x: cx, y: cy)
    }
    func selCov(_ x: Int, _ y: Int) -> Float {
      guard x >= 0, y >= 0, x < selMask.width, y < selMask.height else { return 0 }
      return Float(selMask.byte(at: y * selMask.width + x)) / 255.0
    }
    func sampleWarped(sx: Double, sy: Double) -> (Pixel, Float) {
      let lx = sx - Double(layer.x) - 0.5
      let ly = sy - Double(layer.y) - 0.5
      if resampling == .nearest {
        let ix = Int(lx.rounded()), iy = Int(ly.rounded())
        return (readSrc(ix, iy), selCov(Int(sx.rounded()), Int(sy.rounded())))
      }
      let x0 = Int(floor(lx)), y0 = Int(floor(ly))
      let fx = Float(lx - Double(x0)), fy = Float(ly - Double(y0))
      let w00 = (1 - fx) * (1 - fy), w10 = fx * (1 - fy), w01 = (1 - fx) * fy, w11 = fx * fy
      let p00 = readSrc(x0, y0), p10 = readSrc(x0 + 1, y0)
      let p01 = readSrc(x0, y0 + 1), p11 = readSrc(x0 + 1, y0 + 1)
      let c00 = selCov(x0 + layer.x, y0 + layer.y)
      let c10 = selCov(x0 + 1 + layer.x, y0 + layer.y)
      let c01 = selCov(x0 + layer.x, y0 + 1 + layer.y)
      let c11 = selCov(x0 + 1 + layer.x, y0 + 1 + layer.y)
      let cov = c00 * w00 + c10 * w10 + c01 * w01 + c11 * w11
      let a = p00.a * c00 * w00 + p10.a * c10 * w10 + p01.a * c01 * w01 + p11.a * c11 * w11
      if a <= 1e-6 { return (.clear, cov) }
      let r = (p00.r * p00.a * c00 * w00 + p10.r * p10.a * c10 * w10 + p01.r * p01.a * c01 * w01 + p11.r * p11.a * c11 * w11) / a
      let g = (p00.g * p00.a * c00 * w00 + p10.g * p10.a * c10 * w10 + p01.g * p01.a * c01 * w01 + p11.g * p11.a * c11 * w11) / a
      let b = (p00.b * p00.a * c00 * w00 + p10.b * p10.a * c10 * w10 + p01.b * p01.a * c01 * w01 + p11.b * p11.a * c11 * w11) / a
      return (Pixel(r, g, b, min(1, max(0, a))), min(1, max(0, cov)))
    }

    var outSurf = original
    var newMaskSurf = try Surface(width: document.width, height: document.height, depth: .u8, fill: .clear)
    var maskMinX = document.width, maskMinY = document.height, maskMaxX = -1, maskMaxY = -1

    for dy in minY..<maxY {
      try Task.checkCancellation()
      for dx in minX..<maxX {
        let lx = dx - layer.x, ly = dy - layer.y
        guard lx >= 0, ly >= 0, lx < w, ly < h else { continue }
        let oldCov = selCov(dx, dy)
        let oldPx = readSrc(lx, ly)
        // Base pixel after lifting out the original selection
        let basePx: Pixel
        if oldCov <= 1e-6 {
          basePx = oldPx
        } else if isBg {
          basePx = Pixel(
            oldPx.r * (1 - oldCov) + holeColor.r * oldCov,
            oldPx.g * (1 - oldCov) + holeColor.g * oldCov,
            oldPx.b * (1 - oldCov) + holeColor.b * oldCov, 1)
        } else {
          basePx = Pixel(oldPx.r, oldPx.g, oldPx.b, oldPx.a * (1 - oldCov))
        }

        var warpedPx = Pixel.clear
        var warpedCov: Float = 0
        if let (u, v) = inverseUV(docX: Double(dx) + 0.5, docY: Double(dy) + 0.5) {
          let sx = Double(selBounds.x) + u * bw
          let sy = Double(selBounds.y) + v * bh
          (warpedPx, warpedCov) = sampleWarped(sx: sx, sy: sy)
        }
        if warpedCov > 0.001 {
          maskMinX = min(maskMinX, dx); maskMinY = min(maskMinY, dy)
          maskMaxX = max(maskMaxX, dx); maskMaxY = max(maskMaxY, dy)
          newMaskSurf.setPixel(x: dx, y: dy, Pixel(1, 1, 1, warpedCov))
        }

        let outPx = Phase2CompositingEngine.blendPixel(
          backdrop: basePx, source: warpedPx, opacity: 1.0, mode: .normal, linearHDR: linear)
        if linear { outSurf.setLinearPixel(x: lx, y: ly, outPx) }
        else { outSurf.setPixel(x: lx, y: ly, outPx) }
      }
    }

    var next = document
    next.layers[idx].content = .raster(outSurf)
    if maskMaxX >= maskMinX && maskMaxY >= maskMinY {
      next.selection = IntRect(x: maskMinX, y: maskMinY, width: maskMaxX - maskMinX + 1, height: maskMaxY - maskMinY + 1)
      next.selectionMask = try SelectionMask(coverage: newMaskSurf)
    }
    return next
  }

  /// Applies a projective transform directly to selected pixels of a native CMYK, Lab, or Grayscale layer.
  public static func applyNativeModeSelectedTransform(
    to document: CraftDocument,
    layerID: UUID,
    matrix: ProjectiveTransform,
    resampling: Resampling = .bilinear
  ) throws -> CraftDocument {
    try document.validate()
    try matrix.validate()
    guard let idx = document.layers.firstIndex(where: { $0.id == layerID }),
          let srcNative = document.layers[idx].nativeMode,
          let selMask = try document.coverageSelection()
    else {
      throw CraftError.unsupported("Requires a CMYK, Lab, or Grayscale layer with an active selection.")
    }
    let inverse = try matrix.inverted()
    let layer = document.layers[idx]
    let w = srcNative.width, h = srcNative.height
    let compCount = srcNative.mode.componentCount + 1
    var outNative = srcNative
    let movedMask = try SelectionTransform.apply(selMask, projection: matrix, interpolation: resampling)

    func covAt(_ x: Int, _ y: Int) -> Float {
      guard x >= 0, y >= 0, x < selMask.width, y < selMask.height else { return 0 }
      return Float(selMask.byte(at: y * selMask.width + x)) / 255.0
    }

    for y in 0..<h {
      try Task.checkCancellation()
      for x in 0..<w {
        let docX = Double(x + layer.x) + 0.5
        let docY = Double(y + layer.y) + 0.5
        let dstIdx = y * w + x
        let oldCov = covAt(x + layer.x, y + layer.y)
        let srcPt = try? inverse.point(docX, docY)
        var newCov: Float = 0
        var sampledComps = [Float](repeating: 0, count: compCount)
        if let sp = srcPt {
          let sx = sp.x - Double(layer.x) - 0.5
          let sy = sp.y - Double(layer.y) - 0.5
          let ix = Int(floor(sx)), iy = Int(floor(sy))
          if ix >= 0, iy >= 0, ix < w, iy < h {
            newCov = covAt(ix + layer.x, iy + layer.y)
            let fx = Float(sx - Double(ix)), fy = Float(sy - Double(iy))
            for c in 0..<compCount {
              let x1 = min(w - 1, ix + 1), y1 = min(h - 1, iy + 1)
              let v00 = srcNative.value(component: c, index: iy * w + ix)
              let v10 = srcNative.value(component: c, index: iy * w + x1)
              let v01 = srcNative.value(component: c, index: y1 * w + ix)
              let v11 = srcNative.value(component: c, index: y1 * w + x1)
              sampledComps[c] = (v00 * (1 - fx) + v10 * fx) * (1 - fy) + (v01 * (1 - fx) + v11 * fx) * fy
            }
          }
        }
        guard oldCov > 1e-6 || newCov > 1e-6 else { continue }
        for c in 0..<compCount {
          let orig = srcNative.value(component: c, index: dstIdx)
          let base = c == compCount - 1 ? orig * (1 - oldCov) : orig
          let blended = base * (1 - newCov) + sampledComps[c] * newCov
          try outNative.set(blended, component: c, index: dstIdx)
        }
      }
    }

    var next = document
    next.layers[idx].nativeMode = outNative
    if let rgb = try? outNative.surface() { next.layers[idx].content = .raster(rgb) }
    next.setCoverageSelection(movedMask)
    return next
  }
}

// MARK: - Step 1053: Camera Raw Detail (Edge Masking), Optical Lens Blur & Compound Mask Graph

public struct CameraRawDetailParams: Codable, Equatable, Sendable {
  public var amount: Double = 40              // 0...150
  public var radius: Double = 1.0             // 0.5...3.0
  public var detail: Double = 25              // 0...100 (low = suppress fine-texture over-sharpening)
  public var masking: Double = 0              // 0...100 (edge mask threshold)
  public var luminanceNoiseReduction: Double = 0  // 0...100
  public var colorNoiseReduction: Double = 25     // 0...100

  public init(
    amount: Double = 40, radius: Double = 1.0, detail: Double = 25,
    masking: Double = 0, luminanceNoiseReduction: Double = 0, colorNoiseReduction: Double = 25
  ) {
    self.amount = amount
    self.radius = radius
    self.detail = detail
    self.masking = masking
    self.luminanceNoiseReduction = luminanceNoiseReduction
    self.colorNoiseReduction = colorNoiseReduction
  }

  public func validate() throws {
    guard (0...150).contains(amount), (0.5...3.0).contains(radius),
          (0...100).contains(detail), (0...100).contains(masking),
          (0...100).contains(luminanceNoiseReduction), (0...100).contains(colorNoiseReduction)
    else {
      throw CraftError.invalid("Camera Raw Detail parameters are out of range.")
    }
  }
}

public enum OpticalBokehShape: String, Codable, CaseIterable, Sendable {
  case circle = "Circle"
  case bubble = "Bubble"
  case fiveBlade = "5-Blade"
  case ring = "Ring"
  case catEye = "Cat Eye"
}

public struct CameraRawLensBlurParams: Codable, Equatable, Sendable {
  public var blurAmount: Double = 50       // 0...100
  public var focalRangeMin: Double = 0.0   // 0...1 depth
  public var focalRangeMax: Double = 0.3   // 0...1 depth
  public var bokehShape: OpticalBokehShape = .circle
  public var bokehBoost: Double = 50       // 0...100 specular boost
  public var catEyeAmount: Double = 0.35   // 0...1 optical vignetting

  public init(
    blurAmount: Double = 50, focalRangeMin: Double = 0.0, focalRangeMax: Double = 0.3,
    bokehShape: OpticalBokehShape = .circle, bokehBoost: Double = 50, catEyeAmount: Double = 0.35
  ) {
    self.blurAmount = blurAmount
    self.focalRangeMin = focalRangeMin
    self.focalRangeMax = focalRangeMax
    self.bokehShape = bokehShape
    self.bokehBoost = bokehBoost
    self.catEyeAmount = catEyeAmount
  }

  public func validate() throws {
    guard (0...100).contains(blurAmount), (0...1).contains(focalRangeMin),
          (0...1).contains(focalRangeMax), focalRangeMin <= focalRangeMax,
          (0...100).contains(bokehBoost), (0...1).contains(catEyeAmount)
    else {
      throw CraftError.invalid("Camera Raw Lens Blur parameters are out of range.")
    }
  }
}

/// Compound Camera Raw editable mask operations supporting arbitrary Add / Subtract / Intersect graphs.
public enum CameraRawMaskOp: String, Codable, CaseIterable, Sendable {
  case add, subtract, intersect
}

public enum CameraRawMaskPrimitive: Codable, Equatable, Sendable {
  case linearGradient(start: PathPoint, end: PathPoint)
  case radialGradient(center: PathPoint, radiusX: Double, radiusY: Double, feather: Double, invert: Bool)
  case luminanceRange(low: Double, high: Double, smoothness: Double)
  case colorRange(target: Pixel, tolerance: Double)
  case depthRange(low: Double, high: Double, feather: Double)
}

public struct CameraRawMaskStep: Codable, Equatable, Sendable {
  public var op: CameraRawMaskOp
  public var primitive: CameraRawMaskPrimitive
  public init(op: CameraRawMaskOp = .add, primitive: CameraRawMaskPrimitive) {
    self.op = op
    self.primitive = primitive
  }
}

public enum Phase2CameraRawEngine {
  /// Frequency-separated, edge-masked Camera Raw Detail sharpening + luma/chroma noise reduction
  /// supporting RGB8, RGB16, linear RGB32 (HDR), and paged/sparse surfaces.
  public static func applyDetail(
    _ surface: Surface,
    params: CameraRawDetailParams
  ) throws -> Surface {
    try params.validate()
    let linearHDR = surface.depth == .f32 && surface.colorEncoding == .linearRGB
    var working = surface

    // 1. Apply luminance / color noise reduction first (preserving HDR range)
    if params.luminanceNoiseReduction > 0.5 || params.colorNoiseReduction > 0.5 {
      working = try LocalAIFilterEngine.applyAIDenoise(working, settings: AIDenoiseSettings(
        strength: params.luminanceNoiseReduction / 100.0,
        preserveDetails: 0.65,
        colorNoiseReduction: params.colorNoiseReduction / 100.0,
        radius: 2))
    }

    guard params.amount > 0.5 else { return working }
    let w = working.width, h = working.height
    let rad = max(1, Int(ceil(params.radius)))
    let gain = Float(params.amount / 100.0) * 0.85
    let detailWeight = Float(params.detail / 100.0)
    let maskThresh = Float(params.masking / 100.0) * 0.18
    var out = working

    func readPx(_ x: Int, _ y: Int) -> Pixel {
      let cx = max(0, min(w - 1, x)), cy = max(0, min(h - 1, y))
      return linearHDR ? working.linearPixel(x: cx, y: cy) : working.pixel(x: cx, y: cy)
    }
    func luma(_ p: Pixel) -> Float { 0.2126 * p.r + 0.7152 * p.g + 0.0722 * p.b }

    let windows = Phase2PagedEngine.activeTileWindows(for: working)
    for win in windows {
      try Task.checkCancellation()
      for y in win.y..<(win.y + win.height) {
        for x in win.x..<(win.x + win.width) {
          let c = readPx(x, y)
          let cL = luma(c)
          // Wide blur at `params.radius` and narrow 1px fine-texture blur for Detail frequency separation
          var wideSum: Float = 0, wideW: Float = 0
          var fineSum: Float = 0, fineW: Float = 0
          for dy in -rad...rad {
            for dx in -rad...rad {
              let l = luma(readPx(x + dx, y + dy))
              let d2 = Double(dx * dx + dy * dy)
              let ww = Float(exp(-d2 / max(0.25, 2.0 * params.radius * params.radius)))
              wideSum += l * ww; wideW += ww
              if abs(dx) <= 1 && abs(dy) <= 1 {
                let fw = Float(exp(-d2 / 1.0))
                fineSum += l * fw; fineW += fw
              }
            }
          }
          let wideMean = wideSum / wideW
          let fineMean = fineSum / fineW

          // Separate high-frequency texture detail from macro edge structure:
          // low Detail suppresses excess fine texture at large Radius!
          let fineBand = cL - fineMean
          let macroBand = fineMean - wideMean
          let combinedDetail = macroBand + fineBand * (0.2 + 0.8 * detailWeight)

          // Sobel edge magnitude for Camera Raw Masking (0..100)
          let gx = abs(luma(readPx(x + 1, y)) - luma(readPx(x - 1, y)))
          let gy = abs(luma(readPx(x, y + 1)) - luma(readPx(x, y - 1)))
          let edgeMag = hypot(gx, gy)
          let edgeMask: Float
          if maskThresh <= 1e-5 {
            edgeMask = 1.0
          } else {
            let t = min(1, max(0, (edgeMag - maskThresh * 0.5) / max(1e-4, maskThresh)))
            edgeMask = t * t * (3 - 2 * t)
          }

          let delta = combinedDetail * gain * edgeMask
          // Proportional color reconstruction (preserves hue/saturation on high-chroma & HDR pixels)
          let scale: Float = cL > 1e-4 ? max(0, (cL + delta) / cL) : 1.0
          let r = linearHDR ? (cL > 1e-4 ? c.r * scale : c.r + delta) : min(1, max(0, c.r + delta))
          let g = linearHDR ? (cL > 1e-4 ? c.g * scale : c.g + delta) : min(1, max(0, c.g + delta))
          let b = linearHDR ? (cL > 1e-4 ? c.b * scale : c.b + delta) : min(1, max(0, c.b + delta))
          if linearHDR { out.setLinearPixel(x: x, y: y, Pixel(r, g, b, c.a)) }
          else { out.setPixel(x: x, y: y, Pixel(r, g, b, c.a)) }
        }
      }
    }
    return out
  }

  /// Depth-guided optical Lens Blur with configurable bokeh aperture shape & linear HDR specular Bokeh Boost.
  public static func applyLensBlur(
    _ surface: Surface,
    depthMap: [Float],
    params: CameraRawLensBlurParams
  ) throws -> Surface {
    try params.validate()
    let w = surface.width, h = surface.height
    guard depthMap.count == w * h else {
      throw CraftError.invalid("Depth map dimensions must match the image.")
    }
    guard params.blurAmount > 0.5 else { return surface }
    let linear = surface.colorEncoding == .linearRGB
    let maxRadius = max(1, min(12, Int((params.blurAmount / 100.0 * 10.0).rounded())))
    let boost = Float(params.bokehBoost / 100.0) * 2.5
    var out = surface

    func readPx(_ x: Int, _ y: Int) -> Pixel {
      let cx = max(0, min(w - 1, x)), cy = max(0, min(h - 1, y))
      return linear ? surface.linearPixel(x: cx, y: cy) : surface.pixel(x: cx, y: cy)
    }

    func apertureWeight(dx: Double, dy: Double, radius: Double, normX: Double, normY: Double) -> Float {
      let dist = hypot(dx, dy) / max(0.5, radius)
      guard dist <= 1.0 else { return 0 }
      switch params.bokehShape {
      case .circle:
        return 1.0
      case .bubble:
        return Float(0.35 + 0.65 * pow(dist, 2.2))
      case .ring:
        return dist >= 0.62 ? 1.0 : 0.15
      case .fiveBlade:
        let theta = atan2(dy, dx)
        let sector = (theta.truncatingRemainder(dividingBy: 2 * .pi / 5) + 2 * .pi / 5)
          .truncatingRemainder(dividingBy: 2 * .pi / 5) - .pi / 5
        let polyR = cos(.pi / 5) / max(0.1, cos(sector))
        return dist <= polyR ? 1.0 : 0
      case .catEye:
        // Optical vignetting clips outer edge away from image center
        let shiftX = normX * params.catEyeAmount * 0.5
        let shiftY = normY * params.catEyeAmount * 0.5
        let d2 = hypot(dx / max(0.5, radius) + shiftX, dy / max(0.5, radius) + shiftY)
        return d2 <= 1.0 ? 1.0 : 0
      }
    }

    for y in 0..<h {
      try Task.checkCancellation()
      let normY = (Double(y) / Double(max(1, h - 1))) * 2 - 1
      for x in 0..<w {
        let normX = (Double(x) / Double(max(1, w - 1))) * 2 - 1
        let d = Double(depthMap[y * w + x])
        let coc: Double
        if d < params.focalRangeMin { coc = (params.focalRangeMin - d) / max(0.05, params.focalRangeMin) }
        else if d > params.focalRangeMax { coc = (d - params.focalRangeMax) / max(0.05, 1.0 - params.focalRangeMax) }
        else { coc = 0 }
        let localR = min(Double(maxRadius), coc * Double(maxRadius))
        if localR < 0.6 { continue }
        let rInt = Int(ceil(localR))
        var sr: Float = 0, sg: Float = 0, sb: Float = 0, sa: Float = 0, wSum: Float = 0
        for dy in -rInt...rInt {
          for dx in -rInt...rInt {
            let aw = apertureWeight(dx: Double(dx), dy: Double(dy), radius: localR, normX: normX, normY: normY)
            guard aw > 0 else { continue }
            let p = readPx(x + dx, y + dy)
            let lum = 0.2126 * p.r + 0.7152 * p.g + 0.0722 * p.b
            let spec = boost > 0 && lum > 0.7 ? (1.0 + boost * (lum - 0.7)) : 1.0
            let wt = aw * spec
            sr += p.r * wt; sg += p.g * wt; sb += p.b * wt; sa += p.a * wt; wSum += wt
          }
        }
        if wSum > 0 {
          let px = Pixel(sr / wSum, sg / wSum, sb / wSum, min(1, max(0, sa / wSum)))
          if linear { out.setLinearPixel(x: x, y: y, px) }
          else { out.setPixel(x: x, y: y, px) }
        }
      }
    }
    return out
  }

  /// Evaluates a compound Camera Raw mask graph (`Add` / `Subtract` / `Intersect`) into a `0...1` coverage plane.
  public static func evaluateMaskGraph(
    steps: [CameraRawMaskStep],
    surface: Surface,
    depthMap: [Float]? = nil
  ) throws -> [Float] {
    let w = surface.width, h = surface.height
    let linear = surface.colorEncoding == .linearRGB
    var coverage = [Float](repeating: 0, count: w * h)

    func evalPrimitive(_ prim: CameraRawMaskPrimitive, x: Int, y: Int) -> Float {
      let fx = Double(x) + 0.5, fy = Double(y) + 0.5
      switch prim {
      case .linearGradient(let start, let end):
        let vx = end.x - start.x, vy = end.y - start.y
        let len2 = max(1e-6, vx * vx + vy * vy)
        let t = ((fx - start.x) * vx + (fy - start.y) * vy) / len2
        let c = Float(min(1, max(0, 1.0 - t)))
        return c * c * (3 - 2 * c)
      case .radialGradient(let center, let rx, let ry, let feather, let invert):
        let d = hypot((fx - center.x) / max(1e-3, rx), (fy - center.y) / max(1e-3, ry))
        let inner = max(0, 1.0 - min(1, max(0, feather)))
        let raw: Double
        if d <= inner { raw = 1 }
        else if d >= 1 { raw = 0 }
        else {
          let t = 1.0 - (d - inner) / max(1e-4, 1.0 - inner)
          raw = t * t * (3 - 2 * t)
        }
        return Float(invert ? (1.0 - raw) : raw)
      case .luminanceRange(let low, let high, let smoothness):
        let p = linear ? surface.linearPixel(x: x, y: y) : surface.pixel(x: x, y: y)
        let lum = 0.2126 * Double(p.r) + 0.7152 * Double(p.g) + 0.0722 * Double(p.b)
        let pad = max(0.01, smoothness * 0.25)
        let a = min(1, max(0, (lum - (low - pad)) / pad))
        let b = min(1, max(0, ((high + pad) - lum) / pad))
        return Float(min(a, b))
      case .colorRange(let target, let tolerance):
        let p = linear ? surface.linearPixel(x: x, y: y) : surface.pixel(x: x, y: y)
        let dist = sqrt(Double((p.r - target.r) * (p.r - target.r) + (p.g - target.g) * (p.g - target.g) + (p.b - target.b) * (p.b - target.b)))
        let tol = max(0.01, tolerance)
        let t = min(1, max(0, 1.0 - dist / tol))
        return Float(t * t * (3 - 2 * t))
      case .depthRange(let low, let high, let feather):
        guard let dm = depthMap, dm.count == w * h else { return 0 }
        let d = Double(dm[y * w + x])
        let pad = max(0.01, feather * 0.25)
        let a = min(1, max(0, (d - (low - pad)) / pad))
        let b = min(1, max(0, ((high + pad) - d) / pad))
        return Float(min(a, b))
      }
    }

    for (stepIdx, step) in steps.enumerated() {
      try Task.checkCancellation()
      for y in 0..<h {
        for x in 0..<w {
          let i = y * w + x
          let v = evalPrimitive(step.primitive, x: x, y: y)
          if stepIdx == 0 && step.op == .add {
            coverage[i] = v
          } else {
            switch step.op {
            case .add: coverage[i] = min(1, coverage[i] + v)
            case .subtract: coverage[i] = max(0, coverage[i] - v)
            case .intersect: coverage[i] = min(coverage[i], v)
            }
          }
        }
      }
    }
    return coverage
  }
}
