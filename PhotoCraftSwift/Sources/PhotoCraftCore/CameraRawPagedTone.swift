import Foundation

extension CameraRawEngine {
  private typealias Plane = CameraRawScalarPlane

  static func usesLocalLight(_ s: CameraRawSettings) -> Bool { s.highlights != 0 || s.shadows != 0 }
  static func usesLocalTone(_ s: CameraRawSettings) -> Bool {
    usesLocalLight(s) || s.clarity != 0 || s.texture != 0
  }
  static func usesSpatialPreparation(_ s: CameraRawSettings) -> Bool {
    usesLocalTone(s) || s.dehaze != 0
  }
  static func usesBaseTone(_ s: CameraRawSettings) -> Bool {
    usesLocalTone(s) || s.contrast != 0 || s.whites != 0 || s.blacks != 0
  }

  static func localLightRadius(_ longSide: Float) -> Int { max(2, Int(longSide * 0.015)) }
  static func localClarityRadius(_ longSide: Float) -> Int { max(3, Int(longSide * 0.02)) }
  static func localTextureSigma(_ longSide: Float, _ s: CameraRawSettings) -> Float {
    max(longSide * 0.002, 1.5 * s.pixelScale)
  }

  static func tonedPixel(_ pixel: RGB, luma: Float, clipped: Float, base: Float,
    clarity: Float, texture: Float, settings s: CameraRawSettings) -> RGB {
    if PhotoshopCalibrationRuntime.isCalibrated {
      var c = pixel
      if s.whites != 0 {
        let k = max(0.05, 1 + (s.whites / 100) * 0.55)
        let lin = RGB(
          max(0, c.x) * max(0, c.x) * k,
          max(0, c.y) * max(0, c.y) * k,
          max(0, c.z) * max(0, c.z) * k
        )
        let exSum = max(0, lin.x - 1) + max(0, lin.y - 1) + max(0, lin.z - 1)
        let lift = exSum * 0.07
        for ch in 0..<3 {
          let b = min(max(lin[ch], 0), 1)
          c[ch] = sqrt(min(max(b + lift * (1 - b), 0), 1))
        }
      }
      if s.blacks != 0 {
        let b = (s.blacks / 100) * 0.14
        for ch in 0..<3 {
          c[ch] = b < 0
            ? min(max((c[ch] + b) / (1 + b), 0), 1)
            : min(max(c[ch] + b * (1 - c[ch]) * (1 - c[ch]), 0), 1)
        }
      }
      if s.highlights != 0 {
        let l = min(max(0.299 * c.x + 0.587 * c.y + 0.114 * c.z, 0), 1)
        let wHi = pow(min(max((l - 0.30) / 0.70, 0), 1), 1.2)
        let d = (s.highlights / 100) * 0.14 * wHi
        for ch in 0..<3 { c[ch] = min(max(c[ch] + d * (0.3 + 0.7 * c[ch]), 0), 1) }
      }
      if s.shadows != 0 {
        let l = min(max(0.299 * c.x + 0.587 * c.y + 0.114 * c.z, 0), 1)
        let wSh = pow(1 - min(max(l / 0.75, 0), 1), 1.3)
        let d = (s.shadows / 100) * 0.14 * wSh
        for ch in 0..<3 { c[ch] = min(max(c[ch] + d * (1 - 0.5 * c[ch]), 0), 1) }
      }
      if s.clarity != 0 || s.texture != 0 {
        let curL = min(max(0.299 * c.x + 0.587 * c.y + 0.114 * c.z, 0), 1)
        let middle = 2 * curL - 1
        var dv: Float = 0
        if s.clarity != 0 { dv += s.clarity / 100 * 0.8 * (clipped - clarity) * (1 - middle * middle) }
        if s.texture != 0 { dv += s.texture / 100 * 0.9 * min(0.1, max(-0.1, clipped - texture)) }
        if curL > 1e-5 {
          let sc = max(0, curL + dv) / curL
          for ch in 0..<3 { c[ch] = min(max(c[ch] * sc, 0), 1) }
        }
      }
      if s.contrast != 0 {
        let a = (s.contrast / 100) * 0.55
        for ch in 0..<3 {
          let t = c[ch]
          c[ch] = min(max(t + a * (t - 0.42) * (1 - abs(2 * t - 1) * 0.5) * 1.15, 0), 1)
        }
      }
      return c
    }
    let highlights = M.smooth(0.45, 0.95, base), shadows = 1 - M.smooth(0.05, 0.5, base)
    var value = clipped * pow(2, s.highlights / 100 * 1.2 * highlights + s.shadows / 100 * 1.4 * shadows)
    let middle = 2 * unit(value) - 1
    value += s.clarity / 100 * 0.8 * (clipped - clarity) * (1 - middle * middle)
    value += s.texture / 100 * 0.9 * min(0.1, max(-0.1, clipped - texture))
    value += s.whites / 100 * 0.25 * M.smooth(0.4, 1, value)
    value += s.blacks / 100 * 0.15 * (1 - M.smooth(0, 0.45, value))
    value -= s.contrast / 100 * 0.6 * sin(2 * Float.pi * unit(value)) / (2 * Float.pi)
    value = max(0, value) + (luma - clipped)
    return luma > 1e-5 ? pixel * (value / luma) : pixel + RGB(repeating: value - luma)
  }

  static func writePagedRGB(_ source: Surface, writing write: (([SIMD4<Float>]) throws -> Void) throws -> Void)
    throws -> FileBackedSource {
    let bytes = source.width * source.height * MemoryLayout<SIMD4<Float>>.stride
    return try FileBackedSource.writing(maximumBytes: bytes) { url in
      let writer = try AtomicFileWriter(to: url, maximumBytes: bytes)
      try write { try writer.append($0.withUnsafeBytes { Data($0) }) }
      try writer.commit()
    }
  }

  static func preparePagedRGB(_ source: Surface, settings s: CameraRawSettings,
    consume: (Int, [RGB]) throws -> Void) throws {
    let w = source.width, h = source.height, side = Surface.tileSide
    guard usesSpatialPreparation(s) else {
      for top in stride(from: 0, to: h, by: side) {
        let band = try source.cropped(to: IntRect(x: 0, y: top, width: w, height: min(side, h - top)))
        try consume(top, prepareRGB(band, settings: s))
      }
      return
    }

    let exposed = try writePagedRGB(source) { append in
      for top in stride(from: 0, to: h, by: side) {
        try Task.checkCancellation()
        let band = try source.cropped(to: IntRect(x: 0, y: top, width: w, height: min(side, h - top)))
        try append(exposedRGB(band, settings: s).map { pixel in
          SIMD4(pixel.x, pixel.y, pixel.z, max(M.luma(pixel), 0))
        })
      }
    }

    let input: FileBackedSource
    if s.dehaze != 0 {
      input = try dehazedRGB(exposed, source: source, amount: s.dehaze / 100)
    } else {
      input = exposed
    }
    guard usesLocalTone(s) else {
      try input.data.withUnsafeBytes { raw in
        let pixels = raw.bindMemory(to: SIMD4<Float>.self)
        for top in stride(from: 0, to: h, by: side) {
          try Task.checkCancellation()
          let rows = min(side, h - top)
          var band = (top * w..<(top + rows) * w).map { i in
            let p = pixels[i]
            return RGB(p.x, p.y, p.z)
          }
          try applyToneAndColor(&band, width: w, height: rows, settings: s)
          try consume(top, band)
        }
      }
      return
    }

    let longSide = Float(max(w, h))
    try input.data.withUnsafeBytes { raw in
      let pixels = raw.bindMemory(to: SIMD4<Float>.self)
      let clipped = try Plane(width: w, height: h, values: { min(pixels[$0].w, 1) })
      let base = usesLocalLight(s) ? try clipped.guidedSelf(radius: localLightRadius(longSide), epsilon: 0.02) : clipped
      let clarity = s.clarity != 0 ? try clipped.guidedSelf(radius: localClarityRadius(longSide), epsilon: 0.005) : clipped
      let texture = s.texture != 0 ? try clipped.gaussian(sigma: localTextureSigma(longSide, s)) : clipped
      try base.withSamples { base in
        try clarity.withSamples { clarity in
          try texture.withSamples { texture in
            for top in stride(from: 0, to: h, by: side) {
              try Task.checkCancellation()
              let rows = min(side, h - top)
              var band = (top * w..<(top + rows) * w).map { i in
                let p = pixels[i]
                return tonedPixel(RGB(p.x, p.y, p.z), luma: p.w, clipped: min(p.w, 1), base: base[i],
                  clarity: clarity[i], texture: texture[i], settings: s)
              }
              try color(&band, s, w)
              try consume(top, band)
            }
          }
        }
      }
    }
  }

  private static func dehazedRGB(_ exposed: FileBackedSource, source: Surface, amount: Float) throws -> FileBackedSource {
    let w = source.width, h = source.height, side = Surface.tileSide
    return try exposed.data.withUnsafeBytes { raw in
      let pixels = raw.bindMemory(to: SIMD4<Float>.self)
      let model = try estimateHaze(width: w, height: h, includeSurroundingColor: amount > 0, pixel: { i in
        let p = pixels[i]
        return RGB(p.x, p.y, p.z)
      })
      return try writePagedRGB(source) { append in
        for top in stride(from: 0, to: h, by: side) {
          try Task.checkCancellation()
          let rows = min(side, h - top)
          let corrected = (top * w..<(top + rows) * w).map { i in
            let p = pixels[i]
            let rgb = model.corrected(RGB(p.x, p.y, p.z), x: i % w, y: i / w, amount: amount)
            return SIMD4(rgb.x, rgb.y, rgb.z, max(M.luma(rgb), 0))
          }
          try append(corrected)
        }
      }
    }
  }

  static func developPagedTone(_ source: Surface, settings s: CameraRawSettings) throws -> Surface {
    let w = source.width, h = source.height
    let paged = try Surface.PagedBuilder(width: w, height: h, depth: source.depth,
      fill: source.defaultPixel, colorEncoding: source.colorEncoding)
    try preparePagedRGB(source, settings: s) { top, toned in
      let sourceBand = try source.cropped(to: IntRect(x: 0, y: top, width: w, height: toned.count / w))
      var pixels = toned
      let developed = try finishBand(&pixels, source: sourceBand, settings: s, canvasHeight: h, top: top)
      try paged.append(developed, atX: 0, atY: top)
    }
    return try paged.finish()
  }
}
