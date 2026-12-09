import Foundation

/// Layer > Matting (Remove Black/White Matte, Defringe, Color Decontaminate),
/// Image > Trap, Edit > Fade, and destructive Image > Adjustments > Brightness/Contrast.
public enum LayerMatting {
  public enum Mode: String, Codable, CaseIterable, Sendable {
    case removeBlackMatte
    case removeWhiteMatte
    case defringe
    case colorDecontaminate

    public var title: String {
      switch self {
      case .removeBlackMatte: "Remove Black Matte"
      case .removeWhiteMatte: "Remove White Matte"
      case .defringe: "Defringe"
      case .colorDecontaminate: "Color Decontaminate"
      }
    }
  }

  private static func editableRasterIndex(_ layerID: UUID, in document: CraftDocument) throws -> Int {
    guard let index = document.layers.firstIndex(where: { $0.id == layerID }) else {
      throw CraftError.invalid("Layer not found.")
    }
    guard !document.isLocked(layerID), !document.isImageLocked(layerID) else {
      throw CraftError.invalid("Unlock this layer before editing pixels.")
    }
    guard document.layers[index].smartObject == nil,
      case .raster = document.layers[index].content
    else {
      throw CraftError.unsupported("This operation requires a pixel layer. Rasterize it first.")
    }
    return index
  }

  /// Removes black or white edge fringe from semi-transparent pixels (`0 < a < 1`).
  public static func prepareRemoveMatte(
    _ document: CraftDocument, layerID: UUID, white: Bool
  ) throws -> Command {
    try document.validate()
    let index = try editableRasterIndex(layerID, in: document)
    guard case .raster(let source) = document.layers[index].content else {
      throw CraftError.invalid("Missing raster pixels.")
    }
    guard source.width <= Surface.maximumDensePixels / source.height else {
      throw CraftError.unsupported("Matting requires a dense pixel layer up to 16 megapixels.")
    }
    var updated = source
    updated.mapPixels { _, _, p in
      guard p.a > 0 && p.a < 1 else { return p }
      let invA = 1.0 / p.a
      if white {
        let bias = 1.0 - p.a
        return Pixel(
          min(1, max(0, (p.r - bias) * invA)),
          min(1, max(0, (p.g - bias) * invA)),
          min(1, max(0, (p.b - bias) * invA)),
          p.a)
      } else {
        return Pixel(
          min(1, max(0, p.r * invA)),
          min(1, max(0, p.g * invA)),
          min(1, max(0, p.b * invA)),
          p.a)
      }
    }
    var result = document
    result.layers[index].content = .raster(updated)
    return .preparedAction(.init(
      source: document, result: result,
      title: white ? Mode.removeWhiteMatte.title : Mode.removeBlackMatte.title))
  }

  /// Replaces fringe RGB on semi-transparent edge pixels using higher-alpha interior neighbors within `width` px.
  public static func prepareDefringe(
    _ document: CraftDocument, layerID: UUID, width: Int
  ) throws -> Command {
    try document.validate()
    guard (1...200).contains(width) else {
      throw CraftError.invalid("Defringe width must be between 1 and 200 pixels.")
    }
    let index = try editableRasterIndex(layerID, in: document)
    guard case .raster(let source) = document.layers[index].content else {
      throw CraftError.invalid("Missing raster pixels.")
    }
    guard source.width <= Surface.maximumDensePixels / source.height else {
      throw CraftError.unsupported("Defringe requires a dense pixel layer up to 16 megapixels.")
    }
    let w = source.width, h = source.height
    var out = try Surface(width: w, height: h, depth: source.depth, colorEncoding: source.colorEncoding)
    let r = min(width, 32)
    for y in 0..<h {
      try Task.checkCancellation()
      for x in 0..<w {
        let p = source.pixel(x: x, y: y)
        guard p.a > 0 && p.a < 0.999 else {
          if p != .clear { out.setPixel(x: x, y: y, p) }
          continue
        }
        var sumR: Float = 0, sumG: Float = 0, sumB: Float = 0, sumW: Float = 0
        let y0 = max(0, y - r), y1 = min(h - 1, y + r)
        let x0 = max(0, x - r), x1 = min(w - 1, x + r)
        for ny in y0...y1 {
          for nx in x0...x1 {
            let np = source.pixel(x: nx, y: ny)
            if np.a > p.a {
              let dist = hypot(Float(nx - x), Float(ny - y))
              if dist <= Float(width) {
                let weight = (np.a - p.a) / max(1, dist)
                sumR += np.r * weight
                sumG += np.g * weight
                sumB += np.b * weight
                sumW += weight
              }
            }
          }
        }
        if sumW > 0 {
          out.setPixel(x: x, y: y, Pixel(
            min(1, max(0, sumR / sumW)),
            min(1, max(0, sumG / sumW)),
            min(1, max(0, sumB / sumW)),
            p.a))
        } else {
          out.setPixel(x: x, y: y, p)
        }
      }
    }
    var result = document
    result.layers[index].content = .raster(out)
    return .preparedAction(.init(source: document, result: result, title: Mode.defringe.title))
  }

  /// Decontaminates edge fringe color on semi-transparent pixels by `amount` (0...1).
  public static func prepareColorDecontaminate(
    _ document: CraftDocument, layerID: UUID, amount: Float
  ) throws -> Command {
    try document.validate()
    guard amount.isFinite, (0...1).contains(amount) else {
      throw CraftError.invalid("Color Decontaminate amount must be between 0% and 100%.")
    }
    let index = try editableRasterIndex(layerID, in: document)
    guard case .raster(let source) = document.layers[index].content else {
      throw CraftError.invalid("Missing raster pixels.")
    }
    guard source.width <= Surface.maximumDensePixels / source.height else {
      throw CraftError.unsupported("Color Decontaminate requires a dense pixel layer up to 16 megapixels.")
    }
    let w = source.width, h = source.height
    var out = try Surface(width: w, height: h, depth: source.depth, colorEncoding: source.colorEncoding)
    let r = 4
    for y in 0..<h {
      try Task.checkCancellation()
      for x in 0..<w {
        let p = source.pixel(x: x, y: y)
        guard p.a > 0 && p.a < 0.999 && amount > 0 else {
          if p != .clear { out.setPixel(x: x, y: y, p) }
          continue
        }
        var best = p
        var bestA = p.a
        let y0 = max(0, y - r), y1 = min(h - 1, y + r)
        let x0 = max(0, x - r), x1 = min(w - 1, x + r)
        for ny in y0...y1 {
          for nx in x0...x1 {
            let np = source.pixel(x: nx, y: ny)
            if np.a > bestA {
              bestA = np.a
              best = np
            }
          }
        }
        if bestA > p.a {
          let mix = amount * (1 - p.a)
          out.setPixel(x: x, y: y, Pixel(
            p.r + (best.r - p.r) * mix,
            p.g + (best.g - p.g) * mix,
            p.b + (best.b - p.b) * mix,
            p.a))
        } else {
          out.setPixel(x: x, y: y, p)
        }
      }
    }
    var result = document
    result.layers[index].content = .raster(out)
    return .preparedAction(.init(source: document, result: result, title: Mode.colorDecontaminate.title))
  }

  /// Prepress color trapping (`Image > Trap…`): spreads lighter channel components by `width` px across contrast edges.
  public static func prepareTrap(_ document: CraftDocument, width: Int) throws -> Command {
    try document.validate()
    guard (1...100).contains(width) else {
      throw CraftError.invalid("Trap width must be between 1 and 100 pixels.")
    }
    guard document.layers.count == 1, let layer = document.layers.first,
      !document.isLocked(layer.id), !document.isImageLocked(layer.id),
      case .raster(let source) = layer.content
    else {
      throw CraftError.invalid("Trap requires a single unlocked raster layer (flatten image first).")
    }
    guard source.width <= Surface.maximumDensePixels / source.height else {
      throw CraftError.unsupported("Trap requires a dense canvas up to 16 megapixels.")
    }
    let w = source.width, h = source.height
    var out = try Surface(width: w, height: h, depth: source.depth, colorEncoding: source.colorEncoding)
    let r = min(width, 16)
    for y in 0..<h {
      try Task.checkCancellation()
      for x in 0..<w {
        let p = source.pixel(x: x, y: y)
        var maxR = p.r, maxG = p.g, maxB = p.b
        let y0 = max(0, y - r), y1 = min(h - 1, y + r)
        let x0 = max(0, x - r), x1 = min(w - 1, x + r)
        for ny in y0...y1 {
          for nx in x0...x1 {
            let np = source.pixel(x: nx, y: ny)
            if np.a > 0 {
              maxR = max(maxR, np.r)
              maxG = max(maxG, np.g)
              maxB = max(maxB, np.b)
            }
          }
        }
        // Subtle spread of lighter channels into darker neighbors to prevent misregistration gaps.
        let lum = 0.2126 * p.r + 0.7152 * p.g + 0.0722 * p.b
        let maxLum = 0.2126 * maxR + 0.7152 * maxG + 0.0722 * maxB
        if maxLum > lum + 0.05 {
          out.setPixel(x: x, y: y, Pixel(
            max(p.r, maxR * 0.5 + p.r * 0.5),
            max(p.g, maxG * 0.5 + p.g * 0.5),
            max(p.b, maxB * 0.5 + p.b * 0.5),
            p.a))
        } else if p != .clear {
          out.setPixel(x: x, y: y, p)
        }
      }
    }
    var result = document
    result.layers[0].content = .raster(out)
    return .preparedAction(.init(source: document, result: result, title: "Trap"))
  }

  /// Blends the active raster layer's pixels from `current` over `previous` at `opacity` and `mode` (`Edit > Fade…`).
  public static func prepareFade(
    previous: CraftDocument,
    current: CraftDocument,
    opacity: Float,
    mode: BlendMode
  ) throws -> Command {
    try current.validate()
    guard opacity.isFinite, (0...1).contains(opacity) else {
      throw CraftError.invalid("Fade opacity must be between 0% and 100%.")
    }
    guard let id = current.activeLayerID,
      let curIdx = current.layers.firstIndex(where: { $0.id == id }),
      let prevIdx = previous.layers.firstIndex(where: { $0.id == id }),
      !current.isLocked(id), !current.isImageLocked(id),
      case .raster(let curSurf) = current.layers[curIdx].content,
      case .raster(let prevSurf) = previous.layers[prevIdx].content,
      curSurf.width == prevSurf.width, curSurf.height == prevSurf.height,
      curSurf.depth == prevSurf.depth
    else {
      throw CraftError.invalid("Fade applies immediately after a pixel edit on the active raster layer.")
    }
    guard curSurf.width <= Surface.maximumDensePixels / curSurf.height else {
      throw CraftError.unsupported("Fade requires a dense raster layer up to 16 megapixels.")
    }
    var blended = try Surface(
      width: curSurf.width, height: curSurf.height,
      depth: curSurf.depth, colorEncoding: curSurf.colorEncoding)
    for y in 0..<curSurf.height {
      try Task.checkCancellation()
      for x in 0..<curSurf.width {
        let before = prevSurf.pixel(x: x, y: y)
        let after = curSurf.pixel(x: x, y: y)
        let pixel: Pixel
        if opacity <= 0 {
          pixel = before
        } else if opacity >= 1 && mode == .normal {
          pixel = after
        } else {
          pixel = mode.composite(backdrop: before, source: after, opacity: opacity, x: x, y: y)
        }
        if pixel != .clear { blended.setPixel(x: x, y: y, pixel) }
      }
    }
    var result = current
    result.layers[curIdx].content = .raster(blended)
    return .preparedAction(.init(source: current, result: result, title: "Fade"))
  }

  /// Destructive Brightness/Contrast on the active raster layer (`Image > Adjustments > Brightness/Contrast…`).
  /// `brightness` is in `-1...1` (UI `-100...100`), `contrast` is in `0...3` (UI `-100...100` mapped via `1 + c/100`).
  public static func prepareBrightnessContrast(
    _ document: CraftDocument, layerID: UUID, brightness: Float, contrast: Float
  ) throws -> Command {
    try document.validate()
    guard brightness.isFinite, (-1...1).contains(brightness),
      contrast.isFinite, (0...10).contains(contrast)
    else {
      throw CraftError.invalid("Invalid Brightness/Contrast values.")
    }
    let index = try editableRasterIndex(layerID, in: document)
    guard case .raster(let source) = document.layers[index].content else {
      throw CraftError.invalid("Missing raster pixels.")
    }
    guard source.width <= Surface.maximumDensePixels / source.height else {
      throw CraftError.unsupported("Brightness/Contrast requires a dense raster layer up to 16 megapixels.")
    }
    let layer = document.layers[index]
    let matrix = layer.coordinateTransform
    let adj = Adjustment.brightnessContrast(brightness, contrast)
    var updated = source
    updated.mapPixels { x, y, p in
      guard p.a > 0 else { return p }
      let q = matrix.point(Double(x) + 0.5, Double(y) + 0.5)
      let cov = document.selectionCoverage(x: Int(floor(q.x)), y: Int(floor(q.y)))
      guard cov > 0 else { return p }
      let mapped = adj.apply(p)
      let r = min(1, max(0, p.r + (mapped.r - p.r) * cov))
      let g = min(1, max(0, p.g + (mapped.g - p.g) * cov))
      let b = min(1, max(0, p.b + (mapped.b - p.b) * cov))
      return Pixel(r, g, b, p.a)
    }
    var result = document
    result.layers[index].content = .raster(updated)
    return .preparedAction(.init(source: document, result: result, title: "Brightness/Contrast"))
  }
}
