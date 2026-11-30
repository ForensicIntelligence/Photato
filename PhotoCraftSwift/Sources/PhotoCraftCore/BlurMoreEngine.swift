import Foundation

/// Shared fixed-point and Float32 stencil for raster and editable Blur More.
enum BlurMoreEngine {
  private typealias Sample = SIMD4<Float>

  static func render(_ source: Surface, area: IntRect) throws -> Surface {
    let canvas = IntRect(x: 0, y: 0, width: source.width, height: source.height)
    let area = area.clipped(toWidth: canvas.width, height: canvas.height)
    guard area.width > 0, area.height > 0 else { return source }
    let footprint: IntRect?
    if source.depth == .f32 {
      guard let occupied = try source.contentBounds() else { return source }
      footprint = outset(occupied).clipped(toWidth: canvas.width, height: canvas.height)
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
        let value = coverage >= 1 ? after : before.mixing(after, coverage: coverage)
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

  private static func renderPaged(_ source: Surface, area: IntRect, canvas: IntRect,
    footprint: IntRect?) throws -> Surface {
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
    // Every translated stream stays sorted. At most nine tile heads are kept.
    let sourceTiles = (-1...1).flatMap { dy in (-1...1).map { dx in
      AnySequence(source.storedTileKeys.lazy.compactMap { key -> Int? in
        let row = key / columns + dy, column = key % columns + dx
        guard row >= 0, row < rows, column >= 0, column < columns else { return nil }
        return row * columns + column
      })
    }}
    var constants: [ConstantTile: Surface.PagedBuilder.PreparedTile] = [:]
    let patches = PagedSmartFilterStorage.patchRegions(width: canvas.width, height: canvas.height,
      tileKeys: sourceTiles, rectangles: written)
    for rect in patches {
      try Task.checkCancellation()
      if !source.hasStoredTiles(in: outset(rect)),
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
        : try source.cropped(to: rect)
      if update.width > 0, update.height > 0 {
        try visit(source, area: update, footprint: footprint) { x, y, pixel in
          if storedLinear || !linear {
            let initial = fullPatch ? implicit : storedSample(source, x: x, y: y)
            if pixel.hasSameBits(as: initial) { return }
          }
          store(pixel, atX: x - rect.x, y: y - rect.y, in: &patch, linear: linear)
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

}
