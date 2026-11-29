import Foundation

extension CameraRawEngine {
  private typealias DetailPlane = CameraRawScalarPlane

  private static func prepareDetailPlanes(_ source: Surface, settings: CameraRawSettings, keepOriginal: Bool) throws
    -> (luma: DetailPlane, cb: DetailPlane, cr: DetailPlane, original: FileBackedSource?) {
    let w = source.width, h = source.height
    let scratch = try writePagedRGB(source) { append in
      try preparePagedRGB(source, settings: settings) { _, pixels in
        try append(pixels.map { pixel in SIMD4(pixel.x, pixel.y, pixel.z, M.luma(pixel)) })
      }
    }
    return try scratch.data.withUnsafeBytes { bytes in
      let samples = bytes.bindMemory(to: SIMD4<Float>.self)
      return (try DetailPlane(width: w, height: h, values: { samples[$0].w }),
        try DetailPlane(width: w, height: h, values: { samples[$0].z - samples[$0].w }),
        try DetailPlane(width: w, height: h, values: { samples[$0].x - samples[$0].w }),
        keepOriginal ? scratch : nil)
    }
  }

  static func developPagedDetail(_ source: Surface, settings s: CameraRawSettings,
    localSharpness: CameraRawLocalSharpness?) throws -> Surface {
    let w = source.width, h = source.height, side = Surface.tileSide
    let detail = DetailSettings(s)
    let keepOriginal = localSharpness != nil && !hasDetailAdjustments(s)
    let planes = try prepareDetailPlanes(source, settings: s, keepOriginal: keepOriginal)
    var luma = planes.luma, cb = planes.cb, cr = planes.cr
    if s.noiseLuminance > 0 {
      luma = try luma.mixing(luma.guidedSelf(radius: detail.luminanceRadius, epsilon: detail.luminanceEpsilon),
        keeping: detail.luminanceKeep)
    }
    if s.noiseColor > 0 {
      cb = try cb.mixing(cb.gaussian(sigma: detail.colorSigma), keeping: detail.colorKeep)
      cr = try cr.mixing(cr.gaussian(sigma: detail.colorSigma), keeping: detail.colorKeep)
    }
    if detail.sharpenAmount != 0 || localSharpness != nil {
      let sharpensGlobally = detail.sharpenAmount > 0
      let sharpensLocally = localSharpness?.canSharpen == true
      func box(_ plane: DetailPlane, _ radius: Int) throws -> DetailPlane { try plane.box(radius: radius) }
      func mix(_ original: DetailPlane, _ filtered: DetailPlane, _ weight: Float) throws -> DetailPlane {
        try filtered.mixing(original, keeping: weight)
      }
      let broad = sharpensGlobally ? try detail.sharpeningBlur.apply(to: luma, box: box, mix: mix) : luma
      let blur = try detail.globalSharpeningBlur(luma: luma, broad: broad, box: box, subtract: { a, b in
        try a.withSamples { input in
          try b.withSamples { blur in
            try DetailPlane(width: w, height: h, values: { input[$0] - blur[$0] })
          }
        }
      }, mix: mix)
      let localBlur = sharpensLocally && !(sharpensGlobally && detail.sharpeningBlur.matchesGaussian(sigma: detail.localSharpenSigma))
        ? try luma.gaussian(sigma: detail.localSharpenSigma) : broad
      let mask = (sharpensGlobally || sharpensLocally) && s.sharpenMasking > 0 ? try luma.gaussian(sigma: detail.maskSigma) : luma
      let softened = localSharpness?.canSoften == true ? try luma.gaussian(sigma: detail.moderateSofteningSigma) : nil
      let stronglySoftened = localSharpness?.canSoften == true ? try luma.gaussian(sigma: detail.strongSofteningSigma) : nil
      luma = try luma.withSamples { y in
        try blur.withSamples { smooth in
          try localBlur.withSamples { localSmooth in
            try mask.withSamples { mask in
              func adjust(_ soft: UnsafeBufferPointer<Float>?, _ strong: UnsafeBufferPointer<Float>?) throws -> DetailPlane {
                try DetailPlane(width: w, height: h, values: { i in
                  detail.sharpen(y[i], blurred: smooth[i], locallyBlurred: localSmooth[i],
                    index: i, width: w, height: h, mask: mask,
                    localAmount: localSharpness?.amount(at: i) ?? 0,
                    softened: soft?[i], stronglySoftened: strong?[i])
                })
              }
              if let softened, let stronglySoftened {
                return try softened.withSamples { soft in
                  try stronglySoftened.withSamples { strong in try adjust(soft, strong) }
                }
              }
              return try adjust(nil, nil)
            }
          }
        }
      }
    }

    let implicit = try source.reframedImplicitValue(width: w, height: h)
    let paged = try Surface.PagedBuilder(template: implicit)
    return try luma.withSamples { y in
      try cb.withSamples { cb in
        try cr.withSamples { cr in
          func output(_ original: UnsafeBufferPointer<SIMD4<Float>>?) throws -> Surface {
            for top in stride(from: 0, to: h, by: side) {
              try Task.checkCancellation()
              let rows = min(side, h - top)
              let band = try source.cropped(to: IntRect(x: 0, y: top, width: w, height: rows))
              var pixels = (top * w..<(top + rows) * w).map { i in
                if let before = original?[i], before.w == y[i] { return RGB(before.x, before.y, before.z) }
                return detailRGB(luma: y[i], cb: cb[i], cr: cr[i])
              }
              let developed = try finishBand(&pixels, source: band, settings: s, canvasHeight: h, top: top)
              try paged.append(developed, atX: 0, atY: top)
            }
            return try paged.finish()
          }
          if let original = planes.original {
            return try original.data.withUnsafeBytes { try output($0.bindMemory(to: SIMD4<Float>.self)) }
          }
          return try output(nil)
        }
      }
    }
  }
}
