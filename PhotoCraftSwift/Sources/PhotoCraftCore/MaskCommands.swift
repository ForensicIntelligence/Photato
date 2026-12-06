import Foundation

public struct RasterizedVectorMask: Sendable {
  let layerID: UUID
  let samples: Surface
  let properties: MaskProperties

  package init(layerID: UUID, samples: Surface, properties: MaskProperties) {
    self.layerID = layerID
    self.samples = samples
    self.properties = properties
  }
}

public enum LayerMaskCreation: Sendable, Codable {
  case revealAll, hideAll, revealSelection, hideSelection, fromTransparency
}

extension Layer {
  public var canApplyPixelMask: Bool {
    guard mask != nil else { return false }
    if case .raster = content { return true }
    return false
  }

  /// A pixel layer's affine preview is sampled in document space before changing its alpha.
  /// This also retains pixels outside the canvas, as ordinary layer transforms do.
  private func pixelMaskSource() throws -> (Surface, Layer) {
    guard case .raster(let source) = content else {
      throw CraftError.unsupported(
        "This mask operation requires a pixel layer. Rasterize it first.")
    }
    guard affine != nil else { return (source, self) }
    let matrix = coordinateTransform
    let inverse = try matrix.inverted()
    let bounds = try matrix.bounds(width: source.width, height: source.height)
    var pixels = try Surface(width: bounds.width, height: bounds.height, depth: source.depth)
    for y in 0..<bounds.height {
      try Task.checkCancellation()
      for x in 0..<bounds.width {
        let point = inverse.point(Double(x + bounds.x) + 0.5, Double(y + bounds.y) + 0.5)
        let value = RasterGeometry.sample(source, x: point.x, y: point.y, method: .bilinear)
        if value != .clear { pixels.setPixel(x: x, y: y, value) }
      }
    }
    var result = self
    result.x = bounds.x
    result.y = bounds.y
    result.affine = nil
    return (pixels, result)
  }

  func creatingPixelMask(_ kind: LayerMaskCreation, in document: CraftDocument) throws -> Layer {
    try document.validate()
    guard mask == nil else {
      throw CraftError.invalid("Delete or apply the existing layer mask first.")
    }
    var result = self
    var properties = MaskProperties()
    if kind == .fromTransparency {
      let (source, normalized) = try pixelMaskSource()
      result = normalized
      var background = source.defaultPixel
      let alpha = background.a
      background.a = 1
      var pixels = try Surface(
        width: source.width, height: source.height, depth: source.depth, fill: background)
      var coverage = try Surface(
        width: source.width, height: source.height, depth: source.depth,
        fill: Pixel(alpha, alpha, alpha))
      for y in 0..<source.height {
        try Task.checkCancellation()
        for x in 0..<source.width {
          var pixel = source.pixel(x: x, y: y)
          if pixel.a != alpha {
            coverage.setPixel(x: x, y: y, Pixel(pixel.a, pixel.a, pixel.a))
          }
          pixel.a = 1
          if pixel != background { pixels.setPixel(x: x, y: y, pixel) }
        }
      }
      result.content = .raster(pixels)
      result.mask = coverage
    } else if kind == .revealSelection || kind == .hideSelection {
      guard let bounds = document.selection else { throw CraftError.invalid("Make a selection first.") }
      let hides = kind == .hideSelection
      let storedDefault: Float = hides ? 0 : 1
      properties.outside = 1 - storedDefault
      properties.transform = try coordinateTransform.inverted() * .translation(Double(bounds.x), Double(bounds.y))
      if let selection = document.selectionMask, selection.isPaged {
        let region = try selection.coverageSurface().cropped(to: bounds)
        let samples = hides ? try region.mappedStoredSamples { pixel in
          let value = 1 - pixel.r
          return Pixel(value, value, value)
        } : region
        result.mask = try samples.quantizedStoredDepth(document.depth)
      } else {
        var samples = try Surface(width: bounds.width, height: bounds.height, depth: document.depth,
          fill: Pixel(storedDefault, storedDefault, storedDefault))
        // A plain rectangular selection is uniform inside its bounds.
        if let selection = document.selectionMask {
          for y in 0..<bounds.height {
            try Task.checkCancellation()
            for x in 0..<bounds.width {
              let selected = selection.coverage(x: x + bounds.x, y: y + bounds.y)
              let value = hides ? 1 - selected : selected
              if value != storedDefault { samples.setPixel(x: x, y: y, Pixel(value, value, value)) }
            }
          }
        }
        result.mask = samples
      }
    } else {
      let outside: Float = kind == .revealAll ? 1 : 0
      properties.outside = outside
      properties.transform = try coordinateTransform.inverted()
      result.mask = try Surface(width: document.width, height: document.height, depth: document.depth,
        fill: Pixel(outside, outside, outside))
    }
    result.maskProperties = properties
    return result
  }

  func applyingPixelMask(in document: CraftDocument) throws -> Layer {
    try document.validate()
    guard let mask else { throw CraftError.invalid("This layer has no mask.") }
    var masked = self
    var properties = effectiveMaskProperties
    // Apply is an explicit request to bake the stored mask, including when it was disabled.
    properties.enabled = true
    masked.maskProperties = properties
    let rgb = document.colorMode == .rgb && nativeMode == nil
    let integer16 = document.colorMode == .rgb && document.depth == .u16
      && MaskSampler.usesRGB16RasterWorkingGrid(on: masked)
    let sampler = try MaskSampler(layer: masked, canvasSize: (document.width, document.height),
      usesRGB16Density: integer16 && mask.depth == .u16,
      includesRasterInFeatherBounds: properties.linked)
    var (pixels, result) = try pixelMaskSource()
    let alignedMask = masked.maskCoordinateTransform.integralTranslation
    let alignedRaster = masked.coordinateTransform.integralTranslation
    let integer8 = document.colorMode == .rgb && document.depth == .u8 && pixels.depth == .u8
      && mask.depth == .u8 && alignedRaster != nil && alignedMask != nil
    let depth = pixels.depth
    func applied(_ source: Pixel, coverage: Float) -> Pixel {
      guard source.a != 0, coverage != 1 else { return source }
      var pixel = source
      pixel.a = integer8 || integer16
        ? NormalLayerComposite.applyClippedPixelMask(coverage, to: pixel.a, depth: depth)
        : pixel.a * coverage
      return pixel
    }

    if rgb, properties.feather == 0, properties.linked, alignedRaster != nil, let maskOrigin = alignedMask,
      pixels.width > Surface.maximumDensePixels / pixels.height {
      // For aligned masks, combining the two stored grids preserves implicit
      // coverage and visits allocated tiles instead of walking a huge canvas.
      let localMask = IntRect(x: result.x - maskOrigin.x, y: result.y - maskOrigin.y,
        width: pixels.width, height: pixels.height)
      let overlap = localMask.clipped(toWidth: mask.width, height: mask.height)
      if overlap.width == 0 || overlap.height == 0 {
        let coverage = sampler.adjustedCoverage(properties.outside, roundingDensityAsByte: integer8)
        pixels = try pixels.mappedStoredSamples { applied($0, coverage: coverage) }.quantizedStoredDepth(depth)
      } else {
        let encoded = mask.colorEncoding == .linearRGB
          ? try mask.mappedStoredSamples(encoding: .sRGB) { SRGBTransfer.encoded($0) } : mask
        let v = properties.outside
        let coverage = try encoded.reframedExactly(bounds: localMask, fill: Pixel(v, v, v))
          .interpretingSamples(as: pixels.colorEncoding)
        pixels = try pixels.combiningStoredSamples(with: coverage) { pixel, sample in
          applied(pixel, coverage: sampler.adjustedCoverage(unit(sample.r), roundingDensityAsByte: integer8))
        }.quantizedStoredDepth(depth)
      }
    } else {
      let affected: IntRect?
      if properties.linked {
        affected = nil
      } else {
        // Unlinked masks only affect the canvas and the stored mask rectangle's
        // enclosing bounds. Off-canvas pixels beyond that box remain editable.
        let maskBounds = try masked.maskCoordinateTransform.bounds(width: mask.width, height: mask.height)
        let left = min(0, maskBounds.x), top = min(0, maskBounds.y)
        affected = IntRect(x: left, y: top,
          width: max(document.width, maskBounds.x + maskBounds.width) - left,
          height: max(document.height, maskBounds.y + maskBounds.height) - top)
      }
      let linear = pixels.colorEncoding == .linearRGB
      for y in 0..<pixels.height {
        try Task.checkCancellation()
        let worldY = y + result.y
        for x in 0..<pixels.width {
          let worldX = x + result.x
          if affected?.contains(worldX, worldY) == false { continue }
          let pixel = linear ? pixels.linearPixel(x: x, y: y) : pixels.pixel(x: x, y: y)
          if pixel.a == 0 { continue }
          let coverage = sampler.coverage(x: Double(worldX) + 0.5,
            y: Double(worldY) + 0.5, roundingDensityAsByte: integer8)
          let baked = applied(pixel, coverage: coverage)
          guard baked.a != pixel.a else { continue }
          if linear { pixels.setLinearPixel(x: x, y: y, baked) }
          else { pixels.setPixel(x: x, y: y, baked) }
        }
      }
    }
    result.content = .raster(pixels)
    result.mask = nil
    result.maskProperties = nil
    if rgb && result.smartObject == nil {
      let original = result
      try LayerLayout.trimRasterStorage(&result, emptyEditingCanvas: (document.width, document.height))
      if result.usesEmptyRasterRecord {
        result.sourceTags?.removeValue(forKey: Layer.appliedMaskPaintFrameTag)
      } else if result.content != original.content {
        try result.retainAppliedMaskPaintFrame(from: original, pixels: pixels)
      }
    }
    return result
  }
}

extension Layer {
  package static let appliedMaskPaintFrameTag = "PhMF"

  /// The previous editable raster rectangle, relative to the newly cropped raster.
  func appliedMaskPaintFrame(for pixels: Surface) -> IntRect? {
    guard affine == nil, !isBackground, nativeMode == nil, smartObject == nil, sourceProjection == nil,
      let data = sourceTags?[Self.appliedMaskPaintFrameTag],
      let frame = try? JSONDecoder().decode(IntRect.self, from: data),
      (1...Surface.maxDimension).contains(frame.width), (1...Surface.maxDimension).contains(frame.height),
      (-Surface.maxDimension...0).contains(frame.x), (-Surface.maxDimension...0).contains(frame.y),
      frame.x + frame.width >= pixels.width, frame.y + frame.height >= pixels.height
    else { return nil }
    return frame
  }

  mutating func retainAppliedMaskPaintFrame(from original: Layer, pixels: Surface) throws {
    let originalFrame = original.appliedMaskPaintFrame(for: pixels)
      ?? IntRect(x: 0, y: 0, width: pixels.width, height: pixels.height)
    let frame = IntRect(x: originalFrame.x + original.x - x, y: originalFrame.y + original.y - y,
      width: originalFrame.width, height: originalFrame.height)
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    if sourceTags == nil { sourceTags = [:] }
    sourceTags?[Self.appliedMaskPaintFrameTag] = try encoder.encode(frame)
  }
}

/// A cropped mask result can grow into the transparent area that was editable
/// before Apply. Standalone, retained, and Pencil strokes use the same mapping.
struct MaskAppliedPaintRaster {
  private let original: Layer
  private let workingLayer: Layer
  let pixels: Surface
  private let expanded: Bool
  var transform: Transform2D { workingLayer.coordinateTransform }

  init(_ original: Layer, pixels: Surface, canAddCoverage: Bool) throws {
    self.original = original
    var layer = original
    if canAddCoverage, let frame = original.appliedMaskPaintFrame(for: pixels),
      frame != IntRect(x: 0, y: 0, width: pixels.width, height: pixels.height),
      (-1_000_000...1_000_000).contains(original.x + frame.x),
      (-1_000_000...1_000_000).contains(original.y + frame.y) {
      layer.x += frame.x
      layer.y += frame.y
      if layer.mask != nil {
        var properties = layer.effectiveMaskProperties
        properties.transform = try layer.coordinateTransform.inverted() * original.maskCoordinateTransform
        layer.maskProperties = properties
      }
      layer.sourceTags?.removeValue(forKey: Layer.appliedMaskPaintFrameTag)
      self.pixels = try pixels.reframedExactly(bounds: frame, fill: .clear)
      expanded = true
    } else {
      self.pixels = pixels
      expanded = false
    }
    workingLayer = layer
  }

  func applying(_ output: Surface) -> Layer {
    if expanded && output == pixels { return original }
    var result = workingLayer
    result.content = .raster(output)
    return result
  }
}
