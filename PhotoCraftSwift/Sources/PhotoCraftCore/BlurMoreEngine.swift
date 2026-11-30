import Foundation

/// Shared fixed-point and Float32 stencil for raster and editable Blur More.
enum BlurMoreEngine {
  private typealias Sample = SIMD4<Float>

  static func render(_ source: Surface, area: IntRect, visibleFootprint: IntRect? = nil) throws -> Surface {
    let canvas = IntRect(x: 0, y: 0, width: source.width, height: source.height)
    let area = area.clipped(toWidth: canvas.width, height: canvas.height)
    guard area.width > 0, area.height > 0 else { return source }
    let footprint: IntRect?
    if source.depth == .f32 {
      if let visibleFootprint {
        footprint = visibleFootprint.clipped(toWidth: canvas.width, height: canvas.height)
      } else {
        guard let occupied = try source.contentBounds() else { return source }
        footprint = outset(occupied).clipped(toWidth: canvas.width, height: canvas.height)
      }
    } else {
      footprint = nil
    }
    if canvas.width <= RasterFilterEngine.maximumPixels / canvas.height
      || area.width <= RasterGeometry.maximumPatchPixels / area.height {
      var result = source
      try visit(source, area: area, footprint: footprint) { x, y, pixel in
        if source.colorEncoding == .linearRGB || source.depth != .f32,
          pixel.hasSameBits(as: storedSample(source, x: x, y: y)) { return }
        store(pixel, atX: x, y: y, in: &result, linear: source.depth == .f32)
      }
      return result
    }
    return try renderPaged(source, area: area, canvas: canvas, footprint: footprint)
  }

  static func apply(_ settings: ClassicDetailSettings, source: Surface, layerID: UUID, index: Int,
    document: inout CraftDocument) throws {
    let original = document
    var layer = original.layers[index]
    let placement = layer.coordinateTransform
    if layer.sourceProjection == nil, layer.nativeMode == nil, let offset = placement.integralTranslation {
      let input = IntRect(x: offset.x, y: offset.y, width: source.width, height: source.height)
      if offset.x != 0 || offset.y != 0 || source.width != original.width || source.height != original.height {
        try placement.validated()
        try applyOffsetRaster(source, input: input, layerID: layerID, index: index, document: &document)
        return
      }
      if layer.affine != nil {
        // Equivalent placement can be stored as an affine in older native files.
        // Keep that representation for edits with no effect.
        var normalized = original
        let maskPlacement = layer.maskCoordinateTransform
        layer.x = 0
        layer.y = 0
        layer.affine = nil
        if layer.mask != nil {
          var properties = layer.effectiveMaskProperties
          properties.transform = maskPlacement
          layer.maskProperties = properties
        }
        normalized.layers[index] = layer
        try apply(settings, source: source, layerID: layerID, index: index, document: &normalized)
        if normalized.layers[index] != layer {
          document.layers[index] = normalized.layers[index]
        }
        return
      }
    }
    let extent = try SmartFilterEngine.renderBounds(layer, in: original, allowPagedRaster: true)
    if extent.width <= RasterFilterEngine.maximumPixels / extent.height {
      try ClassicDetailEngine.apply(settings, kind: .blurMore, source: source,
        layerID: layerID, index: index, document: &document)
      return
    }
    let canvas = IntRect(x: 0, y: 0, width: original.width, height: original.height)
    let selection = original.selectionMask?.bounds ?? original.selection
    if original.selectionMask != nil, selection == nil { return }
    let area = intersection(canvas, selection ?? canvas)
    guard area.width > 0, area.height > 0 else { return }
    let sourceFrame = IntRect(x: extent.x - layer.x, y: extent.y - layer.y,
      width: extent.width, height: extent.height)
    let mapped = layer.affine == nil && abs(sourceFrame.x) <= 1_000_000 && abs(sourceFrame.y) <= 1_000_000
      ? try source.reframedExactly(bounds: sourceFrame, fill: .clear)
      : try RasterGeometry.render(source, transform: layer.coordinateTransform, bounds: extent, method: .bicubic)
    let filterArea = IntRect(x: area.x - extent.x, y: area.y - extent.y,
      width: area.width, height: area.height)
    let filtered = try render(mapped, area: filterArea)
    if filtered == mapped { return }
    let protect = original.isTransparencyLocked(layerID)
    let linear = source.depth == .f32
    let encodedHDR = linear && source.colorEncoding != .linearRGB
    let transformToWorking: (Pixel) -> Pixel = encodedHDR ? SRGBTransfer.linear : { $0 }
    let transformToStored: (Pixel) -> Pixel = encodedHDR ? SRGBTransfer.encoded : { $0 }
    let wholeAlignedLayer = layer.affine == nil && sourceFrame.x == 0 && sourceFrame.y == 0
      && sourceFrame.width == source.width && sourceFrame.height == source.height && extent == canvas
    if wholeAlignedLayer && original.selectionMask == nil && !protect && !encodedHDR {
      layer.content = .raster(filtered)
      if linear && selection == nil && layer.sourceProjection == nil && layer.nativeMode == nil {
        try LayerLayout.trimRasterStorage(&layer, preservingHiddenRGB: true)
      }
      try Task.checkCancellation()
      document.layers[index] = layer
      return
    }

    let changed = try ClonePainter.paintTarget(mask: false, bounds: area, on: &layer,
      clipping: area, preserveTransparency: protect, pagedStorage: true) { pixels, transform, _ in
      let inverse = try transform.inverted()
      let local = IntRect(x: 0, y: 0, width: pixels.width, height: pixels.height)
      let target = try (inverse * .translation(Double(area.x), Double(area.y)))
        .viewportBounds(width: area.width, height: area.height, in: local)
      guard target.width > 0, target.height > 0 else { return false }
      func blend(_ originalSample: Pixel, _ filteredSample: Pixel, _ coverage: Float) -> Pixel {
        if coverage <= 0 || (protect && originalSample.a == 0) { return originalSample }
        let before = transformToWorking(originalSample)
        var after = transformToWorking(filteredSample)
        if protect { after.a = before.a }
        var value = coverage >= 1 ? after : before.mixing(after, coverage: coverage)
        if protect { value.a = before.a }
        return value.hasSameBits(as: before) ? originalSample : transformToStored(value)
      }
      let result: Surface
      if target.width <= RasterGeometry.maximumPatchPixels / target.height {
        result = try pixels.compositingPixels(in: target, sampleEncoding: pixels.colorEncoding) { x, y, before in
          let q = transform.point(Double(x) + 0.5, Double(y) + 0.5)
          let dx = Int(floor(q.x)), dy = Int(floor(q.y))
          guard area.contains(dx, dy) else { return nil }
          let coverage = original.selectionCoverage(x: dx, y: dy)
          let value = blend(before, storedSample(filtered, x: dx - extent.x, y: dy - extent.y), coverage)
          return value.hasSameBits(as: before) ? nil : value
        }
      } else {
        let mappedFilter = try RasterGeometry.render(filtered,
          transform: inverse * .translation(Double(extent.x), Double(extent.y)), bounds: local, method: .nearest)
        let beforeDefault = storedSample(try pixels.reframedImplicitValue(width: 1, height: 1), x: 0, y: 0)
        let afterDefault = storedSample(try mappedFilter.reframedImplicitValue(width: 1, height: 1), x: 0, y: 0)
        let mappedCoverage: Surface?
        if original.selectionMask == nil, blend(beforeDefault, afterDefault, 1).hasSameBits(as: beforeDefault) {
          // A hard rectangle cannot change equal implicit samples. The input
          // tile streams alone identify every tile that can differ.
          mappedCoverage = nil
        } else {
          let coverage = try original.selectionMask?.coverageSurface()
            ?? Surface.rectangularCoverage(width: original.width, height: original.height, rectangle: area)
          mappedCoverage = try RasterGeometry.renderChannel(coverage, transform: inverse,
            bounds: local, method: .nearest)
        }
        result = try PagedSmartFilterStorage.combine(pixels, mappedFilter, pointwise: true,
          extraSources: mappedCoverage.map { [$0] } ?? [], useStoredSamples: true,
          implicitOperation: { blend($0, $1, mappedCoverage?.defaultPixel.r ?? 0) }) { before, after, x, y in
          if let mappedCoverage { return blend(before, after, mappedCoverage.pixel(x: x, y: y).r) }
          let q = transform.point(Double(x) + 0.5, Double(y) + 0.5)
          return area.contains(Int(floor(q.x)), Int(floor(q.y))) ? blend(before, after, 1) : before
        }
      }
      if result == pixels { return false }
      pixels = result
      return true
    }
    if changed, linear, selection == nil, !protect, layer.affine == nil,
      layer.sourceProjection == nil, layer.nativeMode == nil {
      try LayerLayout.trimRasterStorage(&layer, preservingHiddenRGB: true)
    }
    try Task.checkCancellation()
    document.layers[index] = layer
  }

  private struct FillRegion {
    let rect: IntRect
    let pixel: Pixel
  }

  private struct ConstantTile: Hashable {
    let fill: Int
    let width: Int
    let height: Int
  }

  private static func renderPaged(_ source: Surface, area sourceArea: IntRect, canvas sourceCanvas: IntRect,
    footprint sourceFootprint: IntRect?, cropToArea: Bool = false) throws -> Surface {
    let frame = cropToArea ? sourceArea : sourceCanvas
    let canvas = IntRect(x: 0, y: 0, width: frame.width, height: frame.height)
    let area = translated(sourceArea, x: -frame.x, y: -frame.y)
    let footprint = sourceFootprint.map { translated($0, x: -frame.x, y: -frame.y) }
    let linear = source.depth == .f32
    var probe = try source.reframedImplicitValue(width: 1, height: 1)
    let before = storedSample(probe, x: 0, y: 0)
    let originalDefault = probe
    let unit = IntRect(x: 0, y: 0, width: 1, height: 1)
    try visit(originalDefault, area: unit, footprint: footprint == nil ? nil : unit) { _, _, pixel in
      store(pixel, atX: 0, y: 0, in: &probe, linear: linear)
    }
    let filtered = storedSample(probe, x: 0, y: 0)
    var fills = outside(area, in: canvas).map { FillRegion(rect: $0, pixel: before) }
    if linear, before.a == 0, let footprint {
      let inside = intersection(area, footprint)
      fills.append(FillRegion(rect: inside, pixel: filtered))
      fills += outside(inside, in: area).map { FillRegion(rect: $0, pixel: .clear) }
    } else {
      fills.append(FillRegion(rect: area, pixel: filtered))
    }
    fills.removeAll { $0.rect.width == 0 || $0.rect.height == 0 }
    let implicit = fills.max { $0.rect.width * $0.rect.height < $1.rect.width * $1.rect.height }!.pixel
    let storedLinear = source.colorEncoding == .linearRGB
    let template = try source.reframedImplicitValue(width: canvas.width, height: canvas.height,
      sample: implicit, linear: storedLinear)
    let builder = try Surface.PagedBuilder(template: template)
    let written = fills.filter { !$0.pixel.hasSameBits(as: implicit) }.map(\.rect)
    let side = Surface.tileSide
    let columns = (canvas.width + side - 1) / side
    let rows = (canvas.height + side - 1) / side
    let sourceColumns = (source.width + side - 1) / side
    let firstSourceColumn = (frame.x + side - 1) / side
    let firstSourceRow = (frame.y + side - 1) / side
    // Shift the tile streams into destination coordinates, including the halo.
    // Each stream stays sorted. At most nine tile heads are kept.
    let sourceTiles = (-1...1).flatMap { dy in (-1...1).map { dx in
      AnySequence(source.storedTileKeys.lazy.compactMap { key -> Int? in
        let row = key / sourceColumns - firstSourceRow + dy
        let column = key % sourceColumns - firstSourceColumn + dx
        guard row >= 0, row < rows, column >= 0, column < columns else { return nil }
        return row * columns + column
      })
    }}
    var constants: [ConstantTile: Surface.PagedBuilder.PreparedTile] = [:]
    let patches = PagedSmartFilterStorage.patchRegions(width: canvas.width, height: canvas.height,
      tileKeys: sourceTiles, rectangles: written)
    for rect in patches {
      try Task.checkCancellation()
      let sourceRect = translated(rect, x: frame.x, y: frame.y)
      if !source.hasStoredTiles(in: outset(sourceRect)),
        let index = fills.firstIndex(where: { intersection(rect, $0.rect) == rect }) {
        let fill = fills[index].pixel
        if fill.hasSameBits(as: implicit) { continue }
        var column = rect.x / side
        let end = (rect.x + rect.width + side - 1) / side
        while column < end {
          let width = min(side, canvas.width - column * side)
          let runEnd = width == side ? min(end, canvas.width / side) : end
          let key = ConstantTile(fill: index, width: width, height: rect.height)
          let tile: Surface.PagedBuilder.PreparedTile
          if let cached = constants[key] { tile = cached }
          else {
            let patch = try template.reframedImplicitValue(width: width, height: rect.height,
              sample: fill, linear: storedLinear)
            tile = try builder.prepareTile(patch)
            constants[key] = tile
          }
          try builder.append(tile, row: rect.y / side, columns: column..<runEnd)
          column = runEnd
        }
        continue
      }
      let update = intersection(rect, area)
      let fullPatch = update == rect
      var patch = fullPatch ? try template.reframedImplicitValue(width: rect.width, height: rect.height)
        : try source.cropped(to: sourceRect)
      if update.width > 0, update.height > 0 {
        try visit(source, area: translated(update, x: frame.x, y: frame.y), footprint: sourceFootprint) { x, y, pixel in
          if storedLinear || !linear {
            let initial = fullPatch ? implicit : storedSample(source, x: x, y: y)
            if pixel.hasSameBits(as: initial) { return }
          }
          store(pixel, atX: x - sourceRect.x, y: y - sourceRect.y, in: &patch, linear: linear)
        }
      }
      try builder.append(patch, atX: rect.x, atY: rect.y)
    }
    return try builder.finish()
  }

  private static func visit(_ source: Surface, area: IntRect, footprint: IntRect?,
    write: (Int, Int, Pixel) -> Void) throws {
    if let footprint { try visitFloat(source, area: area, footprint: footprint, write: write) }
    else { try visitInteger(source, area: area, write: write) }
  }

  private static func store(_ pixel: Pixel, atX x: Int, y: Int, in surface: inout Surface,
    linear: Bool) {
    if linear { surface.setLinearPixel(x: x, y: y, pixel) }
    else { surface.setPixel(x: x, y: y, pixel) }
  }

  private static func storedSample(_ surface: Surface, x: Int, y: Int) -> Pixel {
    surface.colorEncoding == .linearRGB ? surface.linearPixel(x: x, y: y) : surface.pixel(x: x, y: y)
  }

  private static func outset(_ rect: IntRect) -> IntRect {
    IntRect(x: rect.x - 1, y: rect.y - 1, width: rect.width + 2, height: rect.height + 2)
  }

  private static func intersection(_ a: IntRect, _ b: IntRect) -> IntRect {
    let x = max(a.x, b.x), y = max(a.y, b.y)
    return IntRect(x: x, y: y, width: max(0, min(a.x + a.width, b.x + b.width) - x),
      height: max(0, min(a.y + a.height, b.y + b.height) - y))
  }

  private static func outside(_ rect: IntRect, in canvas: IntRect) -> [IntRect] {
    guard rect.width > 0, rect.height > 0 else { return [canvas] }
    let right = rect.x + rect.width, bottom = rect.y + rect.height
    return [IntRect(x: canvas.x, y: canvas.y, width: canvas.width, height: rect.y - canvas.y),
      IntRect(x: canvas.x, y: bottom, width: canvas.width, height: canvas.y + canvas.height - bottom),
      IntRect(x: canvas.x, y: rect.y, width: rect.x - canvas.x, height: rect.height),
      IntRect(x: right, y: rect.y, width: canvas.x + canvas.width - right, height: rect.height)]
  }

  private static func visitFloat(_ source: Surface, area: IntRect, footprint: IntRect,
    write: (Int, Int, Pixel) -> Void) throws {
    let columns = (area.x - 1)...(area.x + area.width)
    let scale: Float = 1.0 / 14.0
    let transparentWhite = Pixel(1, 1, 1, 0)

    func row(_ y: Int) throws -> [Sample] {
      let clippedY = min(source.height - 1, max(0, y))
      return try columns.map { x in
        let clippedX = min(source.width - 1, max(0, x))
        let p = source.linearPixel(x: clippedX, y: clippedY)
        guard p.isFinite, max(abs(p.r), abs(p.g), abs(p.b)) <= 1e12 else {
          throw CraftError.invalid("Filter input exceeds the supported numeric range.")
        }
        return Sample(p.r * p.a, p.g * p.a, p.b * p.a, p.a)
      }
    }

    var above = try row(area.y - 1)
    var middle = try row(area.y)
    for y in area.y..<(area.y + area.height) {
      try Task.checkCancellation()
      let below = try row(y + 1)
      for x in 0..<area.width {
        let center = x + 1
        // Independent RGB32 references distinguish this grouping from a flat sum.
        let left = (above[x] + below[x]) + middle[x] * 2
        let right = (above[x + 2] + below[x + 2]) + middle[x + 2] * 2
        let centerColumn = ((above[center] + below[center]) + middle[center] * 2) - middle[center]
        let filtered = ((left + right) + centerColumn * 2) * scale
        let targetX = area.x + x
        let pixel: Pixel
        if filtered.w > 0 {
          pixel = Pixel(filtered.x / filtered.w, filtered.y / filtered.w, filtered.z / filtered.w, filtered.w)
        } else {
          pixel = footprint.contains(targetX, y) ? transparentWhite : .clear
        }
        write(targetX, y, pixel)
      }
      above = middle
      middle = below
    }
  }

  // Blur More extends the image at its edges and weights the neighborhood
  // [1, 2, 1; 2, 2, 2; 1, 2, 1] before normalizing by fourteen.
  private static func visitInteger(_ source: Surface, area: IntRect,
    write: (Int, Int, Pixel) -> Void) throws {
    let width = source.width, height = source.height
    let paddedColumns = (area.x - 1)...(area.x + area.width)
    // RGB16 uses a 0...32768 working grid. Convert both endpoints with
    // integers so Float rounding near an odd 16-bit file sample cannot shift it.
    let range: Int32 = source.depth == .u8 ? 255 : 32768
    func rounded(_ sum: Int32, _ divisor: Int32) -> Int32 { (sum + divisor/2)/divisor }
    func sample(_ value: Float) -> Int32 {
      if source.depth == .u8 { return Int32((value*255).rounded()) }
      return rounded(Int32((value*65535).rounded())*range, 65535)
    }
    func output(_ value: Int32) -> Float {
      if source.depth == .u8 { return Float(value)/255 }
      return Float(rounded(value*65535,range))/65535
    }
    func row(_ y: Int) -> [SIMD4<Int32>] {
      let y = min(height - 1, max(0, y))
      return paddedColumns.map { x in
        let p = source.pixel(x: min(width - 1, max(0, x)), y: y)
        let a = sample(p.a)
        return SIMD4(rounded(sample(p.r)*a, range),
                     rounded(sample(p.g)*a, range),
                     rounded(sample(p.b)*a, range), a)
      }
    }
    var above = row(area.y-1), middle = row(area.y)
    for y in area.y..<(area.y+area.height) {
      try Task.checkCancellation()
      let below = row(y+1)
      for x in 0..<area.width {
        let c = x+1
        let sum = above[x] &+ (above[c] &* 2) &+ above[x+2]
            &+ ((middle[x] &+ middle[c] &+ middle[x+2]) &* 2)
            &+ below[x] &+ (below[c] &* 2) &+ below[x+2]
        let alpha = rounded(sum.w, 14)
        let p: Pixel
        if alpha > 0 {
          func channel(_ total: Int32) -> Float {
            output(min(range,rounded(rounded(total,14)*range,alpha)))
          }
          p = Pixel(channel(sum.x),channel(sum.y),channel(sum.z),output(alpha))
        } else {
          p = .clear
        }
        write(area.x+x, y, p)
      }
      above = middle
      middle = below
    }
  }

  private struct RenderedWindow {
    let bounds: IntRect
    let pixels: Surface
  }

  /// The sampling domain can be wider than a document. It is a coordinate
  /// rectangle, not a surface. Only the affected layer footprint is rendered.
  private static func applyOffsetRaster(_ source: Surface, input: IntRect, layerID: UUID, index: Int,
    document: inout CraftDocument) throws {
    let original = document
    var layer = original.layers[index]
    let canvas = IntRect(x: 0, y: 0, width: original.width, height: original.height)
    let samplingBounds = union(input, canvas)
    let selection = original.selectionMask?.bounds ?? original.selection
    if original.selectionMask != nil && selection == nil { return }
    let footprint = intersection(outset(input), samplingBounds)
    let editBounds = intersection(footprint, selection ?? samplingBounds)
    guard editBounds.width > 0, editBounds.height > 0 else { return }
    let linear = source.depth == .f32
    let encodedHDR = linear && source.colorEncoding != .linearRGB
    let lockAlpha = original.isTransparencyLocked(layerID)
    let visible: IntRect?
    if linear {
      guard let content = try source.contentBounds() else { return }
      visible = intersection(outset(translated(content, x: input.x, y: input.y)), samplingBounds)
    } else { visible = nil }

    let windows = try renderWindows(source, input: input, samplingBounds: samplingBounds,
      editBounds: editBounds, visible: visible)
    let replaceWholeLayer = selection == nil && !lockAlpha && !encodedHDR
    let transparentWhite = Pixel(1, 1, 1, 0)
    var outputBounds: IntRect? = replaceWholeLayer ? nil : input
    if !lockAlpha {
      for window in windows {
        if replaceWholeLayer {
          let stored = try linear
            ? window.pixels.matchingBounds { !$0.hasSameBits(as: .clear) }
            : window.pixels.contentBounds()
          if let stored { include(translated(stored, x: window.bounds.x, y: window.bounds.y), in: &outputBounds) }
        } else {
          let inner = intersection(window.bounds, input)
          // The only candidate growth lies within one sample of the old edges.
          for border in outside(inner, in: window.bounds) where border.width > 0 && border.height > 0 {
            for y in border.y..<(border.y + border.height) {
              try Task.checkCancellation()
              for x in border.x..<(border.x + border.width) {
                let coverage = original.selectionCoverage(x: x, y: y)
                let alpha = storedSample(window.pixels, x: x - window.bounds.x, y: y - window.bounds.y).a
                if source.depth.quantize(alpha * coverage) > 0 {
                  include(IntRect(x: x, y: y, width: 1, height: 1), in: &outputBounds)
                }
              }
            }
          }
        }
      }
    }
    // The last visible integer sample can round to zero. Keep the empty layer
    // at its original placement while committing the cleared pixels.
    let targetBounds = outputBounds ?? input
    let pixels: Surface
    if replaceWholeLayer, windows.count == 1 {
      let window = windows[0]
      pixels = try window.pixels.cropped(to: translated(targetBounds, x: -window.bounds.x, y: -window.bounds.y))
    } else {
      let work: Surface
      if replaceWholeLayer {
        work = try Surface(width: targetBounds.width, height: targetBounds.height, depth: source.depth,
          colorEncoding: source.colorEncoding)
      } else {
        work = try source.reframedExactly(bounds: translated(targetBounds, x: -input.x, y: -input.y),
          fill: selection == nil ? .clear : transparentWhite)
      }
      pixels = try blendWindows(windows, into: work, targetBounds: targetBounds,
        document: original, lockAlpha: lockAlpha, encodedHDR: encodedHDR)
    }
    if targetBounds == input && pixels == source { return }
    let oldMaskCoordinates = layer.maskCoordinateTransform
    layer.content = .raster(pixels)
    layer.x = targetBounds.x
    layer.y = targetBounds.y
    layer.affine = nil
    if layer.mask != nil {
      var properties = layer.effectiveMaskProperties
      properties.transform = try layer.coordinateTransform.inverted() * oldMaskCoordinates
      layer.maskProperties = properties
    }
    try Task.checkCancellation()
    document.layers[index] = layer
  }

  private static func renderWindows(_ source: Surface, input: IntRect, samplingBounds: IntRect,
    editBounds: IntRect, visible: IntRect?) throws -> [RenderedWindow] {
    func window(_ area: IntRect) throws -> RenderedWindow {
      let padded = intersection(outset(area), samplingBounds)
      let samples = try source.reframedExactly(bounds: translated(padded, x: -input.x, y: -input.y), fill: .clear)
      let local = translated(area, x: -padded.x, y: -padded.y)
      let footprint = visible.map { translated($0, x: -padded.x, y: -padded.y) }
      let sourceCanvas = IntRect(x: 0, y: 0, width: padded.width, height: padded.height)
      let filtered: Surface
      if local.width > RasterGeometry.maximumPatchPixels / local.height {
        filtered = try renderPaged(samples, area: local, canvas: sourceCanvas,
          footprint: footprint.map { intersection($0, sourceCanvas) }, cropToArea: true)
      } else {
        filtered = try render(samples, area: local, visibleFootprint: footprint).cropped(to: local)
      }
      return RenderedWindow(bounds: area, pixels: filtered)
    }
    let padded = intersection(outset(editBounds), samplingBounds)
    let dimension = Surface.maxDimension
    if padded.width <= dimension && padded.height <= dimension { return [try window(editBounds)] }
    // Leave one sample for each halo edge on both sides of a window.
    var windows: [RenderedWindow] = []
    for y in stride(from: editBounds.y, to: editBounds.y + editBounds.height, by: dimension - 2) {
      for x in stride(from: editBounds.x, to: editBounds.x + editBounds.width, by: dimension - 2) {
        let rect = intersection(editBounds, IntRect(x: x, y: y, width: dimension - 2, height: dimension - 2))
        windows.append(try window(rect))
      }
    }
    return windows
  }

  private struct PlacedWindow {
    let pixels: Surface
    let area: IntRect
    let x: Int
    let y: Int
  }

  private static func blendWindows(_ windows: [RenderedWindow], into target: Surface, targetBounds: IntRect,
    document: CraftDocument, lockAlpha: Bool, encodedHDR: Bool) throws -> Surface {
    let placed = windows.compactMap { window -> PlacedWindow? in
      let common = intersection(window.bounds, targetBounds)
      guard common.width > 0, common.height > 0 else { return nil }
      return PlacedWindow(pixels: window.pixels, area: translated(common, x: -targetBounds.x, y: -targetBounds.y),
        x: window.bounds.x - targetBounds.x, y: window.bounds.y - targetBounds.y)
    }
    guard let first = placed.first else { return target }
    func blend(_ retained: Pixel, _ filtered: Pixel, _ coverage: Float) -> Pixel {
      if coverage <= 0 || (lockAlpha && retained.a == 0) { return retained }
      let before = encodedHDR ? SRGBTransfer.linear(retained) : retained
      var after = encodedHDR ? SRGBTransfer.linear(filtered) : filtered
      if lockAlpha { after.a = before.a }
      var result = coverage >= 1 ? after : before.mixing(after, coverage: coverage)
      // The feather interpolation can round an otherwise unchanged Float32 alpha.
      if lockAlpha { result.a = before.a }
      if result.hasSameBits(as: before) { return retained }
      return encodedHDR ? SRGBTransfer.encoded(result) : result
    }
    if placed.count == 1, first.area.width <= RasterGeometry.maximumPatchPixels / first.area.height {
      return try target.compositingPixels(in: first.area, sampleEncoding: target.colorEncoding) { x, y, before in
        let after = storedSample(first.pixels, x: x - first.x, y: y - first.y)
        let result = blend(before, after, document.selectionCoverage(x: x + targetBounds.x, y: y + targetBounds.y))
        return result.hasSameBits(as: before) ? nil : result
      }
    }
    let mask = try document.selectionMask.map { selection in
      try RasterGeometry.renderChannel(selection.coverageSurface(),
        transform: .translation(-Double(targetBounds.x), -Double(targetBounds.y)),
        bounds: IntRect(x: 0, y: 0, width: target.width, height: target.height), method: .nearest)
    }
    return try blendPagedWindows(placed, into: target, mask: mask, blend: blend)
  }

  private struct BlendTileRegion: Hashable {
    let fill: Int
    let rectangle: SIMD4<Int>
  }

  private struct BlendTile: Hashable {
    let width: Int
    let height: Int
    let regions: [BlendTileRegion]
  }

  /// Assemble all disjoint windows in the destination grid in one pass. Uniform
  /// or partially covered boundary tiles can share immutable sample storage.
  private static func blendPagedWindows(_ windows: [PlacedWindow], into target: Surface,
    mask: Surface?, blend: (Pixel, Pixel, Float) -> Pixel) throws -> Surface {
    let canvas = IntRect(x: 0, y: 0, width: target.width, height: target.height)
    let baseDefault = storedSample(try target.reframedImplicitValue(width: 1, height: 1), x: 0, y: 0)
    let defaultCoverage = mask?.defaultPixel.r ?? 1
    let drawn = try windows.map { window in
      let filtered = storedSample(try window.pixels.reframedImplicitValue(width: 1, height: 1), x: 0, y: 0)
      return FillRegion(rect: window.area, pixel: blend(baseDefault, filtered, defaultCoverage))
    }
    let drawnBounds = drawn.dropFirst().reduce(drawn[0].rect) { union($0, $1.rect) }
    let fills = drawn + outside(drawnBounds, in: canvas).map { FillRegion(rect: $0, pixel: baseDefault) }
    let implicit = fills.max { $0.rect.width * $0.rect.height < $1.rect.width * $1.rect.height }!.pixel
    let different = fills.filter { !$0.pixel.hasSameBits(as: implicit) }.map(\.rect)
    let linear = target.colorEncoding == .linearRGB
    let template = try target.reframedImplicitValue(width: canvas.width, height: canvas.height,
      sample: implicit, linear: linear)
    let builder = try Surface.PagedBuilder(template: template)
    let side = Surface.tileSide
    let columns = (canvas.width + side - 1) / side, rows = (canvas.height + side - 1) / side
    func floorTile(_ value: Int) -> Int { value < 0 ? (value - side + 1) / side : value / side }
    let projected = windows.flatMap { window -> [AnySequence<Int>] in
      let sourceColumns = (window.pixels.width + side - 1) / side
      let columnOffset = floorTile(window.x), rowOffset = floorTile(window.y)
      let xOverlap = window.x % side == 0 ? 0 : 1
      let yOverlap = window.y % side == 0 ? 0 : 1
      return (0...yOverlap).flatMap { dy in (0...xOverlap).map { dx in
        AnySequence(window.pixels.storedTileKeys.lazy.compactMap { key -> Int? in
          let column = key % sourceColumns + columnOffset + dx
          let row = key / sourceColumns + rowOffset + dy
          guard row >= 0, row < rows, column >= 0, column < columns else { return nil }
          return row * columns + column
        })
      }}
    }
    let keys = [target.storedTileKeys] + (mask.map { [$0.storedTileKeys] } ?? []) + projected
    var repeated: [BlendTile: Surface.PagedBuilder.PreparedTile] = [:]
    let patches = PagedSmartFilterStorage.patchRegions(width: canvas.width, height: canvas.height,
      tileKeys: keys, rectangles: different)
    for patch in patches {
      try Task.checkCancellation()
      let overlapping = windows.filter { intersection($0.area, patch).width > 0 && intersection($0.area, patch).height > 0 }
      let windowHasSamples = overlapping.contains { window in
        let covered = intersection(window.area, patch)
        return window.pixels.hasStoredTiles(in: translated(covered, x: -window.x, y: -window.y))
      }
      if !windowHasSamples, !target.hasStoredTiles(in: patch), mask?.hasStoredTiles(in: patch) != true {
        let first = patch.x / side, end = first + (patch.width + side - 1) / side
        for column in first..<end {
          let tile = IntRect(x: column * side, y: patch.y,
            width: min(side, canvas.width - column * side), height: patch.height)
          let coverage = fills.enumerated().compactMap { index, fill -> BlendTileRegion? in
            guard !fill.pixel.hasSameBits(as: implicit) else { return nil }
            let common = intersection(tile, fill.rect)
            guard common.width > 0, common.height > 0 else { return nil }
            return BlendTileRegion(fill: index, rectangle: SIMD4(common.x - tile.x, common.y - tile.y, common.width, common.height))
          }
          let key = BlendTile(width: tile.width, height: tile.height, regions: coverage)
          let prepared: Surface.PagedBuilder.PreparedTile
          if let value = repeated[key] {
            prepared = value
          } else {
            var samples = try template.reframedImplicitValue(width: tile.width, height: tile.height)
            if coverage.count == 1, let fill = coverage.first, fill.rectangle == SIMD4(0, 0, tile.width, tile.height) {
              samples = try template.reframedImplicitValue(width: tile.width, height: tile.height,
                sample: fills[fill.fill].pixel, linear: linear)
            } else {
              for region in coverage {
                let bounds = region.rectangle, value = fills[region.fill].pixel
                for y in bounds.y..<(bounds.y + bounds.w) {
                  for x in bounds.x..<(bounds.x + bounds.z) { store(value, atX: x, y: y, in: &samples, linear: linear) }
                }
              }
            }
            prepared = try builder.prepareTile(samples)
            repeated[key] = prepared
          }
          try builder.append(prepared, row: tile.y / side, columns: column..<(column + 1))
        }
        continue
      }
      var samples = try template.reframedImplicitValue(width: patch.width, height: patch.height)
      for y in patch.y..<(patch.y + patch.height) {
        try Task.checkCancellation()
        for x in patch.x..<(patch.x + patch.width) {
          let before = storedSample(target, x: x, y: y)
          let value: Pixel
          if let window = overlapping.first(where: { $0.area.contains(x, y) }) {
            value = blend(before, storedSample(window.pixels, x: x - window.x, y: y - window.y), mask?.pixel(x: x, y: y).r ?? 1)
          } else { value = before }
          if !value.hasSameBits(as: implicit) { store(value, atX: x - patch.x, y: y - patch.y, in: &samples, linear: linear) }
        }
      }
      try builder.append(samples, atX: patch.x, atY: patch.y)
    }
    return try builder.finish()
  }

  private static func translated(_ rect: IntRect, x: Int, y: Int) -> IntRect {
    IntRect(x: rect.x + x, y: rect.y + y, width: rect.width, height: rect.height)
  }

  private static func union(_ a: IntRect, _ b: IntRect) -> IntRect {
    let x = min(a.x, b.x), y = min(a.y, b.y)
    return IntRect(x: x, y: y, width: max(a.x + a.width, b.x + b.width) - x,
      height: max(a.y + a.height, b.y + b.height) - y)
  }

  private static func include(_ rect: IntRect, in bounds: inout IntRect?) {
    bounds = bounds.map { union($0, rect) } ?? rect
  }

}
