import Foundation

/// Run the same kernel on bounded raster patches, keeping the true input edge
/// outside each patch. Sparse tiles outside the kernel's reach remain implicit.
package enum PagedShapeBlur {
  /// Render the same patches as the paged commit and return only the visible samples.
  /// Keeping the original patch bounds retains the original Float64 prefix-sum order.
  package static func preview(_ source: Surface, settings: ClassicDetailSettings, region: IntRect,
    selection: IntRect? = nil, selectionMask: SelectionMask? = nil,
    preserveTransparency: Bool = false) throws -> Surface
  {
    let canvas = IntRect(x: 0, y: 0, width: source.width, height: source.height)
    guard region.width > 0, region.height > 0, intersection(region, canvas) == region else {
      throw CraftError.invalid("The Shape Blur viewport must lie inside the source.")
    }
    let side = Surface.tileSide
    let x = region.x / side * side, y = region.y / side * side
    let right = min(canvas.width, (region.x + region.width + side - 1) / side * side)
    let bottom = min(canvas.height, (region.y + region.height + side - 1) / side * side)
    let aligned = IntRect(x: x, y: y, width: right - x, height: bottom - y)
    guard aligned.width <= RasterFilterEngine.maximumPixels / aligned.height else {
      throw CraftError.invalid("The Shape Blur viewport exceeds the bounded sample budget.")
    }
    let selected = selectionMask?.bounds ?? selection
    let area = intersection(canvas, selected ?? canvas)
    let visible = intersection(region, area)
    if (selectionMask != nil && selected == nil) || visible.width == 0 || visible.height == 0 {
      return try source.cropped(to: region)
    }
    let rendered = try render(source, settings: settings, area: area, window: aligned)
    let filtered = try rendered.cropped(to: IntRect(x: region.x - x, y: region.y - y,
      width: region.width, height: region.height))
    guard selected != nil || preserveTransparency else { return filtered }

    let coverage: Surface
    if let selectionMask {
      coverage = try selectionMask.coverageSurface(in: region)
    } else {
      coverage = try Surface.rectangularCoverage(width: region.width, height: region.height,
        rectangle: IntRect(x: visible.x - region.x, y: visible.y - region.y,
          width: visible.width, height: visible.height))
    }
    return try blendSelection(source.cropped(to: region), filtered, coverage: coverage,
      preserveTransparency: preserveTransparency)
  }

  static func render(_ source: Surface, settings: ClassicDetailSettings, area: IntRect,
    window: IntRect? = nil) throws -> Surface
  {
    guard area.width > 0, area.height > 0 else { return source }
    let canvas = IntRect(x: 0, y: 0, width: source.width, height: source.height)
    let window = window ?? canvas
    let stencil = try ClassicDetailEngine.ShapeStencil(settings)
    let linear = source.colorEncoding == .linearRGB
    func stored(_ surface: Surface, _ x: Int = 0, _ y: Int = 0) -> Pixel {
      linear ? surface.linearPixel(x: x, y: y) : surface.pixel(x: x, y: y)
    }

    let unit = try source.reframedImplicitValue(width: 1, height: 1)
    let filtered = try ClassicDetailEngine.render(unit, kind: .shapeBlur, settings: settings,
      area: nil, shapeStencil: stencil)
    let sourceDefault = stored(unit)
    let blurDefault = stored(filtered)
    let resultDefault = area == canvas ? blurDefault : sourceDefault
    let side = Surface.tileSide
    let rows = (window.y / side)..<((window.y + window.height + side - 1) / side)
    let rowBand = IntRect(x: 0, y: rows.lowerBound * side, width: source.width,
      height: rows.count * side).clipped(toWidth: source.width, height: source.height)
    let affected = area != canvas && !blurDefault.hasSameBits(as: sourceDefault)
      ? [intersection(area, rowBand)] : []

    let template = try source.reframedImplicitValue(width: window.width, height: window.height,
      sample: resultDefault, linear: linear)
    let builder = try Surface.PagedBuilder(template: template)
    // A patch's row run can start left of the viewport. Keep the full width
    // in the index query so the convolution uses the commit's prefix order.
    let tiles = neighboringTileKeys(source, radius: stencil.radius, outputRows: rows)
    for rect in PagedSmartFilterStorage.patchRegions(width: source.width, height: source.height,
      tileKeys: tiles, rectangles: affected)
    {
      try Task.checkCancellation()
      if rect.y >= window.y + window.height { break }
      let visible = intersection(rect, window)
      guard visible.width > 0, visible.height > 0 else { continue }
      let output = intersection(visible, area)
      var patch = try source.cropped(to: rect)
      if output.width > 0, output.height > 0 {
        let canonical = intersection(rect, area)
        let halo = IntRect(x: canonical.x - stencil.radius, y: canonical.y - stencil.radius,
          width: canonical.width + 2 * stencil.radius, height: canonical.height + 2 * stencil.radius)
          .clipped(toWidth: source.width, height: source.height)
        if source.hasStoredTiles(in: halo) {
          let input = try source.cropped(to: halo)
          let local = IntRect(x: output.x - halo.x, y: output.y - halo.y, width: output.width, height: output.height)
          let samples = try ClassicDetailEngine.render(input, kind: .shapeBlur, settings: settings,
            area: local, shapeStencil: stencil)
          for y in output.y..<(output.y + output.height) {
            try Task.checkCancellation()
            for x in output.x..<(output.x + output.width) {
              store(stored(samples, x - halo.x, y - halo.y), x - rect.x, y - rect.y, in: &patch, linear: linear)
            }
          }
        } else if output == rect {
          patch = try filtered.reframedImplicitValue(width: rect.width, height: rect.height)
        } else {
          for y in output.y..<(output.y + output.height) {
            try Task.checkCancellation()
            for x in output.x..<(output.x + output.width) {
              store(blurDefault, x - rect.x, y - rect.y, in: &patch, linear: linear)
            }
          }
        }
      }
      if visible != rect {
        patch = try patch.cropped(to: IntRect(x: visible.x - rect.x, y: visible.y - rect.y,
          width: visible.width, height: visible.height))
      }
      try builder.append(patch, atX: visible.x - window.x, atY: visible.y - window.y)
    }
    try Task.checkCancellation()
    return try builder.finish()
  }

  static func apply(_ settings: ClassicDetailSettings, source: Surface, layerID: UUID, index: Int,
    document: inout CraftDocument) throws
  {
    let original = document
    var layer = original.layers[index]
    let canvas = IntRect(x: 0, y: 0, width: original.width, height: original.height)
    let selected = original.selectionMask?.bounds ?? original.selection
    if original.selectionMask != nil && selected == nil { return }
    let area = intersection(canvas, selected ?? canvas)
    guard area.width > 0, area.height > 0 else { return }
    let extent = try SmartFilterEngine.renderBounds(layer, in: original, allowPagedRaster: true)
    let mapped: Surface
    if let offset = layer.coordinateTransform.integralTranslation,
      layer.sourceProjection == nil, layer.nativeMode == nil {
      mapped = try source.reframedExactly(bounds: IntRect(x: extent.x - offset.x, y: extent.y - offset.y,
        width: extent.width, height: extent.height), fill: .clear)
    } else {
      mapped = try RasterGeometry.render(source, transform: layer.coordinateTransform,
        bounds: extent, method: .bicubic, clampEdges: false)
    }
    let localArea = IntRect(x: area.x - extent.x, y: area.y - extent.y, width: area.width, height: area.height)
    let filtered = try ClassicDetailEngine.render(mapped, kind: .shapeBlur, settings: settings, area: localArea)
    if filtered == mapped { return }

    let protect = original.isTransparencyLocked(layerID)
    let changed = try ClonePainter.paintTarget(mask: false, bounds: area, on: &layer,
      clipping: area, preserveTransparency: protect, pagedStorage: true) { pixels, transform, _ in
      let inverse = try transform.inverted()
      let local = IntRect(x: 0, y: 0, width: pixels.width, height: pixels.height)
      let projection = inverse * .translation(Double(extent.x), Double(extent.y))
      let placed: Surface
      if let shift = projection.integralTranslation {
        placed = try filtered.reframedExactly(bounds: IntRect(x: -shift.x, y: -shift.y,
          width: local.width, height: local.height), fill: .clear)
      } else {
        placed = try RasterGeometry.render(filtered, transform: projection, bounds: local, method: .nearest)
      }

      let coverage: Surface
      if let mask = original.selectionMask {
        coverage = try mask.coverageSurface()
      } else {
        coverage = try Surface.rectangularCoverage(width: canvas.width, height: canvas.height, rectangle: area)
      }
      let placedCoverage: Surface
      if transform == .identity && pixels.width == canvas.width && pixels.height == canvas.height {
        placedCoverage = coverage
      } else {
        placedCoverage = try RasterGeometry.renderChannel(coverage, transform: inverse, bounds: local, method: .nearest)
      }
      let result = try blendSelection(pixels, placed, coverage: placedCoverage,
        preserveTransparency: protect)
      if result == pixels { return false }
      pixels = result
      return true
    }
    if changed, selected == nil, !protect, layer.affine == nil, layer.sourceProjection == nil,
      layer.nativeMode == nil, document.depth == .u16, settings.kernel != nil {
      try LayerLayout.trimRasterStorage(&layer, preservingHiddenRGB: true)
    }
    try Task.checkCancellation()
    document.layers[index] = layer
  }

  private static func blendSelection(_ pixels: Surface, _ placed: Surface,
    coverage: Surface, preserveTransparency: Bool) throws -> Surface
  {
    let useLinear = pixels.depth == .f32 && pixels.colorEncoding != .linearRGB
    func blend(_ a: Pixel, _ b: Pixel, _ coverage: Float) -> Pixel {
      if coverage <= 0 || (preserveTransparency && a.a == 0) { return a }
      let before = useLinear ? SRGBTransfer.linear(a) : a
      var after = useLinear ? SRGBTransfer.linear(b) : b
      if preserveTransparency { after.a = before.a }
      let value = coverage >= 1 ? after : before.mixing(after, coverage: coverage)
      return value.hasSameBits(as: before) ? a : (useLinear ? SRGBTransfer.encoded(value) : value)
    }

    let implicitCoverage = coverage.defaultPixel.r
    if implicitCoverage == 1, coverage.tileCount == 0, !useLinear,
      placed.depth == pixels.depth, placed.colorEncoding == pixels.colorEncoding
    {
      // A fully selected patch needs no blend. For transparency locks, both
      // surfaces must be opaque before the rendered alpha can replace the input.
      let canReplace: Bool
      if preserveTransparency {
        canReplace = try pixels.isOpaque() && placed.isOpaque()
      } else {
        canReplace = true
      }
      if canReplace {
        return placed
      }
    }
    return try PagedSmartFilterStorage.combine(pixels, placed, pointwise: true,
      extraSources: [coverage], useStoredSamples: true, implicitOperation: { blend($0, $1, implicitCoverage) }
    ) { a, b, x, y in
      blend(a, b, coverage.pixel(x: x, y: y).r)
    }
  }

  private static func neighboringTileKeys(_ source: Surface, radius: Int,
    outputRows: Range<Int>) -> [AnySequence<Int>]
  {
    let side = Surface.tileSide
    let columns = (source.width + side - 1) / side
    let rows = (source.height + side - 1) / side
    let distance = (radius + side - 1) / side
    return (-distance...distance).flatMap { dy -> [AnySequence<Int>] in
      let first = max(0, outputRows.lowerBound - dy)
      let end = min(rows, outputRows.upperBound - dy)
      guard first < end else { return [] }
      let keys = source.storedTileKeys(in: (first * columns)..<(end * columns))
      return (-distance...distance).map { dx in
        AnySequence(keys.lazy.compactMap { key -> Int? in
          let x = key % columns + dx
          let y = key / columns + dy
          return x >= 0 && x < columns ? y * columns + x : nil
        })
      }
    }
  }

  private static func intersection(_ a: IntRect, _ b: IntRect) -> IntRect {
    let x = max(a.x, b.x), y = max(a.y, b.y)
    return IntRect(x: x, y: y, width: max(0, min(a.x + a.width, b.x + b.width) - x),
      height: max(0, min(a.y + a.height, b.y + b.height) - y))
  }

  private static func store(_ pixel: Pixel, _ x: Int, _ y: Int, in image: inout Surface, linear: Bool) {
    if linear { image.setLinearPixel(x: x, y: y, pixel) }
    else { image.setPixel(x: x, y: y, pixel) }
  }
}
