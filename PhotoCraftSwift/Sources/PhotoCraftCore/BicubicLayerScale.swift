import Foundation

/// Separable component sampling for a committed RGB8 raster scale. The two
/// passes quantize individually, including when one axis remains unchanged.
enum BicubicLayerScale {
  private static let precision: Int32 = 1 << 14

  private struct Tap {
    let index: Int
    let weight: Int32
    let inside: Bool
    let alphaWeight: Int32

    init(index: Int, weight: Int32, inside: Bool, alphaWeight: Int32? = nil) {
      self.index = index
      self.weight = weight
      self.inside = inside
      self.alphaWeight = alphaWeight ?? (inside ? weight : 0)
    }
  }

  static func bounds(for transform: Transform2D, source: Surface, allowsFractionalPlacement: Bool = false) throws -> IntRect? {
    let x = transform.tx.rounded()
    let y = transform.ty.rounded()
    guard source.depth == .u8, source.colorEncoding == .sRGB,
          source.tileCount == 0 || source.width <= Surface.maximumDensePixels / source.height
            || (source.defaultPixel.a > 0 && source.tileCount <= RasterGeometry.sparseGridSourceTileLimit),
          transform.b == 0, transform.c == 0, transform.a > 0, transform.d > 0,
          transform.a != 1 || transform.d != 1,
          allowsFractionalPlacement || (abs(x - transform.tx) < 1e-9 && abs(y - transform.ty) < 1e-9)
    else { return nil }
    let w = max(1, Int(floor(Double(source.width) * transform.a + 0.5)))
    let h = max(1, Int(floor(Double(source.height) * transform.d + 0.5)))
    guard w <= Surface.maxDimension, h <= Surface.maxDimension, w * h <= Surface.maxPixels,
          x + Double(w) <= 1_000_000, y + Double(h) <= 1_000_000 else {
      throw CraftError.invalid("Transformed image exceeds the supported dimensions.")
    }
    return .init(x: Int(x), y: Int(y), width: w, height: h)
  }

  static func linkedMaskOrigin(_ layer: Layer) -> (x: Int, y: Int)? {
    guard let mask = layer.mask, mask.depth == .u8, mask.colorEncoding == .sRGB,
      let properties = layer.maskProperties, properties.linked,
      properties.outside == 0 || properties.outside == 1,
      layer.coordinateTransform.integralTranslation != nil
    else { return nil }
    return layer.maskCoordinateTransform.integralTranslation
  }

  /// Round the stored mask bounds on the committed layer's pixel grid. The
  /// mask taps keep the layer's scale and the phase of the rounded mask origin.
  static func linkedMask(_ layer: Layer, scaledRaster: IntRect, visible: IntRect?) throws -> (Surface, Transform2D)? {
    guard case let .raster(raster) = layer.content, let mask = layer.mask,
      let origin = linkedMaskOrigin(layer) else { return nil }
    let old = layer.coordinateTransform
    let horizontalScale = Double(scaledRaster.width) / Double(raster.width)
    let verticalScale = Double(scaledRaster.height) / Double(raster.height)
    let width = max(1, Int((Double(mask.width) * horizontalScale).rounded()))
    let height = max(1, Int((Double(mask.height) * verticalScale).rounded()))
    guard width <= Surface.maxDimension, height <= Surface.maxDimension,
      width <= Surface.maxPixels / height else { return nil }

    let left = Double(scaledRaster.x) + (Double(origin.x) - old.tx) * horizontalScale
    let top = Double(scaledRaster.y) + (Double(origin.y) - old.ty) * verticalScale
    guard abs(left) <= 1_000_000, abs(top) <= 1_000_000 else { return nil }
    let bounds = IntRect(x: Int(left.rounded()), y: Int(top.rounded()), width: width, height: height)
    let gridX = (ratio: 1 / horizontalScale, bias: (Double(bounds.x) - left) / horizontalScale)
    let gridY = (ratio: 1 / verticalScale, bias: (Double(bounds.y) - top) / verticalScale)
    let outside = layer.effectiveMaskProperties.outside
    let fill = Pixel(outside, outside, outside)
    let sourceIsPaged = mask.mappedBytes > 0 || mask.width > Surface.maximumDensePixels / mask.height
    // Feather can reach across the viewport boundary. Preserve the complete
    // logical mask rectangle while rendering only the samples in its halo.
    let support = Int(ceil(MaskSampler.featherDamageRadius(layer.effectiveMaskProperties.feather))) + 1
    let halo = visible.map { IntRect(x: $0.x - support, y: $0.y - support,
      width: $0.width + support * 2, height: $0.height + support * 2) }
    let localHalo = halo.map {
      IntRect(x: $0.x - bounds.x, y: $0.y - bounds.y, width: $0.width, height: $0.height)
        .clipped(toWidth: width, height: height)
    }
    let regionWidth = localHalo?.width ?? width
    let regionHeight = localHalo?.height ?? height
    let regionIsPaged = regionHeight > 0 && regionWidth > Surface.maximumDensePixels / regionHeight
    let output: Surface
    if regionIsPaged || (visible == nil && sourceIsPaged) {
      output = try renderPagedMask(mask, width: width, height: height, outside: outside,
        gridX: gridX, gridY: gridY)
    } else {
      let occupied = sourceIsPaged ? storedRows(storedTileRects(mask)) : nil
      output = try DocumentGeometry.viewportRaster(in: bounds, visible: halo, like: mask, fill: fill) { clip in
        let x = clip.x - bounds.x, y = clip.y - bounds.y
        let columns = try footprints(input: mask.width, output: width, indices: x..<(x + clip.width),
          maskSampling: gridX)
        let rows = try footprints(input: mask.height, output: height, indices: y..<(y + clip.height),
          maskSampling: gridY)
        return try renderMask(mask, width: clip.width, height: clip.height, outside: outside,
          columns: columns[...], rows: rows[...], fill: fill, occupied: occupied)
      }
    }
    return (output, .translation(Double(bounds.x), Double(bounds.y)))
  }

  private static func renderMask(_ mask: Surface, width: Int, height: Int, outside: Float,
    columns: ArraySlice<[Tap]>, rows: ArraySlice<[Tap]>, fill: Pixel,
    occupied: [Int: [Range<Int>]]?) throws -> Surface {
    let output = try Surface(width: width, height: height, fill: fill)
    let implicit = maskDistance(mask.defaultPixel.r, outside: outside)
    let horizontalBase = occupied == nil ? [] : columns.map { implicit * coverageWeight($0) }
    let roundedBase = horizontalBase.map { Int32(roundedSample($0)) }
    var samples = [UInt8](repeating: 0, count: width * height)
    var cache: [Int: [Int32]] = [:]
    let cacheRows = (rows.map(\.count).max() ?? 1) <= 4_194_304 / width
    var sums = [Int32](repeating: 0, count: width)
    for (y, footprints) in rows.enumerated() {
      try Task.checkCancellation()
      let vertical = footprints.filter(\.inside)
      if cacheRows {
        let needed = Set(vertical.map(\.index))
        cache = cache.filter { needed.contains($0.key) }
      }
      if occupied == nil {
        sums.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
      } else {
        let weight = coverageWeight(footprints)
        for x in sums.indices { sums[x] = roundedBase[x] * weight }
      }
      for tap in vertical {
        let line: [Int32]
        if let cached = cache[tap.index] {
          line = cached
        } else if let occupied {
          guard let ranges = occupied[tap.index] else { continue }
          line = columns.enumerated().map { x, horizontal in
            var sum = horizontalBase[x]
            for range in ranges {
              for i in firstTap(in: horizontal, atOrAfter: range.lowerBound)..<firstTap(in: horizontal, atOrAfter: range.upperBound) {
                let sample = horizontal[i]
                guard sample.inside else { continue }
                let word = maskDistance(mask.pixel(x: sample.index, y: tap.index).r, outside: outside)
                sum += (word - implicit) * sample.weight
              }
            }
            return Int32(roundedSample(sum)) - roundedBase[x]
          }
          if cacheRows { cache[tap.index] = line }
        } else {
          line = columns.map { horizontal in
            var sum: Int32 = 0
            for sample in horizontal where sample.inside {
              let value = maskDistance(mask.pixel(x: sample.index, y: tap.index).r, outside: outside)
              sum += value * sample.weight
            }
            return Int32(roundedSample(sum))
          }
          if cacheRows { cache[tap.index] = line }
        }
        for x in line.indices { sums[x] += line[x] * tap.weight }
      }
      for x in sums.indices { samples[y * width + x] = roundedSample(sums[x]) }
    }
    let quantized = samples
    return try output.compositingPixels(in: .init(x: 0, y: 0, width: width, height: height)) { x, y, _ in
      maskPixel(quantized[y * width + x], outside: outside)
    }
  }

  private static func maskDistance(_ value: Float, outside: Float) -> Int32 {
    Int32((unit(outside == 1 ? 1 - value : value) * 255).rounded())
  }

  private static func maskPixel(_ value: UInt8, outside: Float) -> Pixel {
    let code = outside == 1 ? 255 - value : value
    let coverage = Float(code) / 255
    return Pixel(coverage, coverage, coverage)
  }

  private static func renderPagedMask(_ mask: Surface, width: Int, height: Int, outside: Float,
    gridX: (ratio: Double, bias: Double), gridY: (ratio: Double, bias: Double)) throws -> Surface {
    let implicit = maskDistance(mask.defaultPixel.r, outside: outside)
    let fill = maskPixel(UInt8(implicit), outside: outside)
    let template = try Surface(width: width, height: height, fill: fill)
    if implicit == 0 && mask.tileCount == 0 { return template }
    let columns = try footprints(input: mask.width, output: width, maskSampling: gridX)
    let rows = try footprints(input: mask.height, output: height, maskSampling: gridY)
    let xWeights = implicit == 0 ? [Int32](repeating: precision, count: width) : columns.map(coverageWeight)
    let yWeights = implicit == 0 ? [Int32](repeating: precision, count: height) : rows.map(coverageWeight)
    let tiles = storedTileRects(mask)
    let occupied = storedRows(tiles)
    let regions = tiles.map { tile in
      let x = destinationSupport(start: tile.x, length: tile.width, input: mask.width, output: width,
        ratio: gridX.ratio, bias: gridX.bias)
      let y = destinationSupport(start: tile.y, length: tile.height, input: mask.height, output: height,
        ratio: gridY.ratio, bias: gridY.bias)
      return IntRect(x: x.lowerBound, y: y.lowerBound, width: x.count, height: y.count)
    }
    return try renderPagedGrid(template, xWeights: xWeights, yWeights: yWeights, supports: regions) { weights in
      let tileWidth = weights.horizontal.count, tileHeight = weights.vertical.count
      return try Surface(width: tileWidth, height: tileHeight, fill: fill).compositingPixels(
        in: .init(x: 0, y: 0, width: tileWidth, height: tileHeight)
      ) { x, y, _ in
        let h = roundedSample(implicit * weights.horizontal[x])
        return maskPixel(roundedSample(Int32(h) * weights.vertical[y]), outside: outside)
      }
    } renderPatch: { patch in
      try renderMask(mask, width: patch.width, height: patch.height, outside: outside,
        columns: columns[patch.x..<(patch.x + patch.width)], rows: rows[patch.y..<(patch.y + patch.height)],
        fill: fill, occupied: occupied)
    }
  }

  static func render(_ source: Surface, width: Int, height: Int,
    filtersVerticalBorderColor: Bool = false) throws -> Surface {
    if source.tileCount == 0 || source.width > Surface.maximumDensePixels / source.height {
      return try renderSparse(source, width: width, height: height, filtersVerticalBorderColor: filtersVerticalBorderColor)
    }

    var bytes = try source.rgbaData(depth: .u8)
    let hasVisibleColor = try bytes.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
      try extendHiddenColor(raw.bindMemory(to: SIMD4<UInt8>.self), width: source.width, height: source.height)
    }
    var output = try Surface(width: width, height: height)
    guard hasVisibleColor else { return output }
    let horizontal = try footprints(input: source.width, output: width)
    let vertical = try footprints(input: source.height, output: height, filtersVerticalBorderColor: filtersVerticalBorderColor)
    let paged = width > Surface.maximumDensePixels / height || source.mappedBytes > 0
    let disk = paged ? try Surface.PagedBuilder(template: output) : nil
    let side = Surface.tileSide

    try bytes.withUnsafeBytes { raw in
      let sourcePixels = raw.bindMemory(to: SIMD4<UInt8>.self)
      var cache: [[Int: [SIMD4<UInt8>]]] = Array(repeating: [:], count: (width + 511) / 512)
      // A whole row cache would grow with output width times the vertical
      // reduction footprint. Retain it only when the bounded upper estimate fits.
      let maxVerticalTaps = vertical.map(\.count).max() ?? 1
      let keepBetweenBands = maxVerticalTaps <= 4_194_304 / width
      for top in stride(from: 0, to: height, by: side) {
        try Task.checkCancellation()
        let bandHeight = min(side, height - top)
        for left in stride(from: 0, to: width, by: 512) {
          let bandWidth = min(512, width - left)
          var rows = keepBetweenBands ? cache[left / 512] : [:]
          let rect = IntRect(x: left, y: top, width: bandWidth, height: bandHeight)
          let patch = try renderPatch(rect, fill: .clear, horizontal: horizontal, vertical: vertical,
                                      rows: &rows, keepRows: keepBetweenBands) { x, y in
            sourcePixels[y * source.width + x]
          }
          if keepBetweenBands { cache[left / 512] = rows }
          if let disk { try disk.append(patch, atX: left, atY: top) }
          else { try output.importOwnedPatch(patch, atX: left, atY: top) }
        }
      }
    }
    if let disk { return try disk.finish() }
    return output
  }

  /// Sample a window of the final layer using its global output dimensions,
  /// so shrinking the preview viewport never changes the sampling phase.
  static func renderRegion(_ source: Surface, width: Int, height: Int, region: IntRect,
    filtersVerticalBorderColor: Bool = false) throws -> Surface {
    guard region == region.clipped(toWidth: width, height: height), region.width > 0, region.height > 0 else {
      throw CraftError.invalid("The raster preview region exceeds the layer bounds.")
    }
    let x = region.x..<(region.x + region.width)
    let y = region.y..<(region.y + region.height)
    let horizontal = try footprints(input: source.width, output: width, indices: x)
    let vertical = try footprints(input: source.height, output: height, indices: y, filtersVerticalBorderColor: filtersVerticalBorderColor)
    let patch = IntRect(x: 0, y: 0, width: region.width, height: region.height)
    let cache = (vertical.map(\.count).max() ?? 1) <= 4_194_304 / region.width
    if source.tileCount == 0 || source.width > Surface.maximumDensePixels / source.height {
      if source.defaultPixel.a == 0 {
        guard source.tileCount == 0 else {
          throw CraftError.unsupported("Separable scaling of a large sparse raster requires a visible implicit color.")
        }
        return try Surface(width: region.width, height: region.height)
      }
      let tileRects = storedTileRects(source)
      return try renderSparsePatch(patch, source: source, sourceRows: storedRows(tileRects),
        hiddenColors: sparseHiddenColors(source, in: tileRects), horizontal: horizontal, vertical: vertical,
        xWeights: horizontal.map(coverageWeight), yWeights: vertical.map(coverageWeight), cacheRows: cache)
    }
    let columns = sourceRange(horizontal)
    let lines = sourceRange(vertical)
    let sourceRegion = IntRect(x: columns.lowerBound, y: lines.lowerBound, width: columns.count, height: lines.count)
    if sourceRegion.width * sourceRegion.height <= source.width * source.height / 2,
      let local = try renderVisibleSourceRegion(source, sourceRegion: sourceRegion, output: patch,
        horizontal: horizontal, vertical: vertical, cacheRows: cache) {
      return local
    }
    var bytes = try source.rgbaData(depth: .u8)
    let visible = try bytes.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
      try extendHiddenColor(raw.bindMemory(to: SIMD4<UInt8>.self), width: source.width, height: source.height)
    }
    guard visible else { return try Surface(width: region.width, height: region.height) }
    return try bytes.withUnsafeBytes { raw in
      let pixels = raw.bindMemory(to: SIMD4<UInt8>.self)
      var rows: [Int: [SIMD4<UInt8>]] = [:]
      return try renderPatch(patch, fill: .clear, horizontal: horizontal, vertical: vertical,
                             rows: &rows, keepRows: cache) { x, y in pixels[y * source.width + x] }
    }
  }

  private static func sourceRange(_ footprints: [[Tap]]) -> Range<Int> {
    var lower = Int.max
    var upper = 0
    for taps in footprints {
      for tap in taps {
        lower = min(lower, tap.index)
        upper = max(upper, tap.index + 1)
      }
    }
    return lower..<upper
  }

  /// Nonzero alpha taps already carry their final straight RGB. Transparent
  /// taps need the existing whole-layer color propagation because the nearest
  /// visible sample can lie beyond this window.
  private static func renderVisibleSourceRegion(_ source: Surface, sourceRegion: IntRect, output: IntRect,
    horizontal: [[Tap]], vertical: [[Tap]], cacheRows: Bool) throws -> Surface? {
    let rowBytes = sourceRegion.width * 4
    var bytes = Data(count: rowBytes * sourceRegion.height)
    try bytes.withUnsafeMutableBytes {
      try source.writeDisplayRGBA8(sourceRegion, to: $0, bytesPerRow: rowBytes)
    }
    return try bytes.withUnsafeBytes { raw in
      let pixels = raw.bindMemory(to: SIMD4<UInt8>.self)
      guard pixels.allSatisfy({ $0.w != 0 }) else { return nil }
      var rows: [Int: [SIMD4<UInt8>]] = [:]
      return try renderPatch(output, fill: .clear, horizontal: horizontal, vertical: vertical,
                             rows: &rows, keepRows: cacheRows) { x, y in
        pixels[(y - sourceRegion.y) * sourceRegion.width + x - sourceRegion.x]
      }
    }
  }

  private static func renderPatch(_ region: IntRect, fill: Pixel, horizontal: [[Tap]], vertical: [[Tap]],
    rows: inout [Int: [SIMD4<UInt8>]], keepRows: Bool, source: (Int, Int) -> SIMD4<UInt8>) throws -> Surface
  {
    var samples = [SIMD4<UInt8>]()
    samples.reserveCapacity(region.width * region.height)
    var sums = [SIMD4<Int32>](repeating: .zero, count: region.width)
    for y in region.y..<(region.y + region.height) {
      try Task.checkCancellation()
      let taps = vertical[y]
      if keepRows {
        let needed = Set(taps.map(\.index))
        rows = rows.filter { needed.contains($0.key) }
      }
      for x in sums.indices { sums[x] = .zero }
      for tap in taps {
        let row: [SIMD4<UInt8>]
        if let existing = rows[tap.index] {
          row = existing
        } else {
          row = horizontal[region.x..<(region.x + region.width)].map { h in
            var sum = SIMD4<Int32>.zero
            for t in h { sum &+= contribution(source(t.index, tap.index), t) }
            return roundedPixel(sum)
          }
          if keepRows { rows[tap.index] = row }
        }
        for x in sums.indices { sums[x] &+= contribution(row[x], tap) }
      }
      samples.append(contentsOf: sums.map(roundedPixel))
    }
    return try surface(region, fill: fill, samples: samples)
  }

  private static func surface(_ region: IntRect, fill: Pixel, samples: [SIMD4<UInt8>]) throws -> Surface {
    try Surface(width: region.width, height: region.height, fill: fill)
      .compositingPixels(in: .init(x: 0, y: 0, width: region.width, height: region.height)) { x, y, _ in
        let rgba = samples[y * region.width + x]
        return Pixel(Float(rgba.x) / 255, Float(rgba.y) / 255, Float(rgba.z) / 255, Float(rgba.w) / 255)
      }
  }

  @inline(__always) private static func contribution(_ sample: SIMD4<UInt8>, _ tap: Tap) -> SIMD4<Int32> {
    SIMD4<Int32>(clamping: sample) &* scaleWeights(tap)
  }

  @inline(__always) private static func roundedSample(_ sample: Int32) -> UInt8 {
    UInt8(clamping: (sample + precision / 2) >> 14)
  }

  @inline(__always) private static func roundedPixel(_ sum: SIMD4<Int32>) -> SIMD4<UInt8> {
    SIMD4(roundedSample(sum.x), roundedSample(sum.y), roundedSample(sum.z), roundedSample(sum.w))
  }

  private static func footprints(input: Int, output: Int, indices: Range<Int>? = nil,
    maskSampling: (ratio: Double, bias: Double)? = nil, filtersVerticalBorderColor: Bool = false) throws -> [[Tap]] {
    let dilation = min(1, maskSampling.map { 1 / $0.ratio } ?? Double(output) / Double(input))
    let radius = 2 / dilation
    return try (indices ?? 0..<output).map { index in
      if index.isMultiple(of: 1024) { try Task.checkCancellation() }
      let center: Double
      var border: Int?
      if let maskSampling {
        let location = (Double(index) + 0.5) * maskSampling.ratio - 0.5 + maskSampling.bias
        center = min(Double(input - 1), max(0, location))
      } else {
        center = (Double(index) + 0.5) * Double(input) / Double(output) - 0.5
        if center < 0 || center > Double(input - 1) {
          let nearest = center < 0 ? 0 : input - 1
          if !filtersVerticalBorderColor { return [Tap(index: nearest, weight: precision, inside: true)] }
          border = nearest
        }
      }
      let origin = floor(center)
      let phase = ((center - origin) * 128).rounded(.toNearestOrEven) / 128
      let location = origin + phase
      let first = Int(ceil(location - radius))
      let last = Int(floor(location + radius))
      let weights = (first...last).map { kernel(abs(location - Double($0)) * dilation) }
      let sum = weights.reduce(0, +)
      var codes = weights.map { Int32($0 / sum * Double(precision)) }
      let closest = Int(location.rounded(.toNearestOrAwayFromZero))
      let peak = location - floor(location) == 0.5 ? closest - 1 : closest
      codes[peak - first] += precision - codes.reduce(0, +)
      return codes.enumerated().compactMap { offset, weight in
        let i = first + offset
        // For linked desktop transforms, straight RGB filters clamped colors
        // at the border while the alpha plane uses the closest in-bounds sample.
        let alphaWeight = border.map { i == $0 ? precision : 0 }
        guard weight != 0 || (alphaWeight ?? 0) != 0 else { return nil }
        return Tap(index: min(input - 1, max(0, i)), weight: weight,
          inside: (0..<input).contains(i), alphaWeight: alphaWeight)
      }
    }
  }

  private static func kernel(_ x: Double) -> Double {
    if x < 1 { return 1.25 * x * x * x - 2.25 * x * x + 1 }
    if x < 2 { return -0.75 * x * x * x + 3.75 * x * x - 6 * x + 3 }
    return 0
  }

  /// The Manhattan distance field describes the simultaneous expansion of
  /// visible RGB. Backtrack smaller distances with a stable lower, upper,
  /// right, left preference. Memoizing the path visits each transparent cell
  /// at most once after the two distance sweeps.
  private static func extendHiddenColor(_ pixels: UnsafeMutableBufferPointer<SIMD4<UInt8>>,
    width: Int, height: Int) throws -> Bool {
    var hasTransparent = false
    var hasVisible = false
    for i in pixels.indices {
      if i.isMultiple(of: 16_384) { try Task.checkCancellation() }
      if pixels[i].w == 0 { hasTransparent = true } else { hasVisible = true }
      if hasTransparent && hasVisible { break }
    }
    guard hasVisible else { return false }
    guard hasTransparent else { return true }

    var distances = [Int32](repeating: Int32(width + height), count: pixels.count)
    for y in 0..<height {
      try Task.checkCancellation()
      for x in 0..<width {
        let i = y * width + x
        if pixels[i].w != 0 { distances[i] = 0; continue }
        if x > 0 { distances[i] = min(distances[i], distances[i - 1] + 1) }
        if y > 0 { distances[i] = min(distances[i], distances[i - width] + 1) }
      }
    }
    for y in (0..<height).reversed() {
      try Task.checkCancellation()
      for x in (0..<width).reversed() {
        let i = y * width + x
        if x + 1 < width { distances[i] = min(distances[i], distances[i + 1] + 1) }
        if y + 1 < height { distances[i] = min(distances[i], distances[i + width] + 1) }
      }
    }

    var route: [Int] = []
    let filled = Int32.min
    let distanceBits = Int32.max
    for start in pixels.indices {
      if start.isMultiple(of: 16_384) { try Task.checkCancellation() }
      guard distances[start] > 0 else { continue }
      var i = start
      route.removeAll(keepingCapacity: true)
      while distances[i] > 0 {
        route.append(i)
        let wanted = distances[i] - 1
        let x = i % width
        if i < pixels.count - width, distances[i + width] & distanceBits == wanted {
          i += width
        } else if i >= width, distances[i - width] & distanceBits == wanted {
          i -= width
        } else if x + 1 < width, distances[i + 1] & distanceBits == wanted {
          i += 1
        } else {
          // A point with positive distance has a neighbor one step closer.
          precondition(x > 0 && distances[i - 1] & distanceBits == wanted)
          i -= 1
        }
      }
      var color = pixels[i]
      color.w = 0
      for i in route {
        pixels[i] = color
        distances[i] |= filled
      }
    }
    return true
  }

  private struct ImplicitTileCoverage: Hashable {
    let horizontal: [Int32]
    let vertical: [Int32]
  }

  private static func renderSparse(_ source: Surface, width: Int, height: Int,
    filtersVerticalBorderColor: Bool) throws -> Surface {
    let fill = source.defaultPixel
    if fill.a == 0 {
      guard source.tileCount == 0 else {
        throw CraftError.unsupported("Separable scaling of a large sparse raster requires a visible implicit color.")
      }
      return try Surface(width: width, height: height)
    }
    let alpha = Int32((fill.a * 255).rounded())
    let horizontal = try footprints(input: source.width, output: width)
    let vertical = try footprints(input: source.height, output: height, filtersVerticalBorderColor: filtersVerticalBorderColor)
    let xWeights = horizontal.map(coverageWeight)
    let yWeights = vertical.map(coverageWeight)
    let template = try Surface(width: width, height: height, fill: fill)
    let sourceTiles = storedTileRects(source)
    let sourceColor = try sparseHiddenColors(source, in: sourceTiles)
    let sourceRows = storedRows(sourceTiles)
    let supports = sourceTiles.map { tile in
      let x = destinationSupport(start: tile.x, length: tile.width, input: source.width, output: width)
      let y = destinationSupport(start: tile.y, length: tile.height, input: source.height, output: height)
      return IntRect(x: x.lowerBound, y: y.lowerBound, width: x.count, height: y.count)
    }
    let maxVerticalTaps = vertical.map(\.count).max() ?? 1
    return try renderPagedGrid(template, xWeights: xWeights, yWeights: yWeights, supports: supports) { weights in
      let tileWidth = weights.horizontal.count, tileHeight = weights.vertical.count
      return try Surface(width: tileWidth, height: tileHeight, fill: fill).compositingPixels(
        in: .init(x: 0, y: 0, width: tileWidth, height: tileHeight)
      ) { x, y, _ in
        let horizontal = Int32(roundedSample(alpha * weights.horizontal[x]))
        let coverage = roundedSample(horizontal * weights.vertical[y])
        if coverage == alpha { return nil }
        return Pixel(fill.r, fill.g, fill.b, Float(coverage) / 255)
      }
    } renderPatch: { patch in
      try renderSparsePatch(patch, source: source, sourceRows: sourceRows, hiddenColors: sourceColor,
        horizontal: horizontal, vertical: vertical, xWeights: xWeights, yWeights: yWeights,
        cacheRows: maxVerticalTaps <= 4_194_304 / patch.width)
    }
  }

  /// Write the changed footprints and the exterior bands in row-major order.
  /// Constant tiles that repeat along a boundary share their mapped samples.
  private static func renderPagedGrid(_ template: Surface, xWeights: [Int32], yWeights: [Int32],
    supports: [IntRect], implicitTile: (ImplicitTileCoverage) throws -> Surface,
    renderPatch: (IntRect) throws -> Surface) throws -> Surface {
    let width = template.width, height = template.height
    let side = Surface.tileSide
    let columns = (width + side - 1) / side
    let rows = (height + side - 1) / side
    let xEdges = Set(xWeights.indices.lazy.filter { xWeights[$0] != precision }.map { $0 / side })
    let yEdges = Set(yWeights.indices.lazy.filter { yWeights[$0] != precision }.map { $0 / side })
    if xEdges.isEmpty && yEdges.isEmpty && supports.isEmpty { return template }
    let output = try Surface.PagedBuilder(template: template)
    let edgeColumns = xEdges.sorted()
    var uniqueTiles: [ImplicitTileCoverage: Surface.PagedBuilder.PreparedTile] = [:]

    func appendImplicit(row: Int, columns: Range<Int>) throws {
      let top = row * side
      let sampleRows = Array(yWeights[top..<min(top + side, height)])
      func append(_ range: Range<Int>) throws {
        let left = range.lowerBound * side
        let weights = ImplicitTileCoverage(horizontal: Array(xWeights[left..<min(left + side, width)]),
          vertical: sampleRows)
        let tile: Surface.PagedBuilder.PreparedTile
        if let existing = uniqueTiles[weights] {
          tile = existing
        } else {
          tile = try output.prepareTile(implicitTile(weights))
          uniqueTiles[weights] = tile
        }
        try output.append(tile, row: row, columns: range)
      }
      if !yEdges.contains(row) {
        for column in edgeColumns where columns.contains(column) { try append(column..<(column + 1)) }
        return
      }
      var column = columns.lowerBound
      while column < columns.upperBound {
        var end = column + 1
        if !xEdges.contains(column) && (column + 1) * side <= width {
          while end < columns.upperBound, (end + 1) * side <= width, !xEdges.contains(end) { end += 1 }
        }
        try append(column..<end)
        column = end
      }
    }

    let regions = GeometryPatchRegions(width: width, height: height, rectangles: supports).makeIterator()
    var region = regions.next()
    for row in 0..<rows {
      try Task.checkCancellation()
      if region?.y != row * side && !yEdges.contains(row) && xEdges.isEmpty { continue }
      var first = 0
      while let next = region, next.y == row * side {
        let start = next.x / side
        try appendImplicit(row: row, columns: first..<start)
        try output.append(renderPatch(next), atX: next.x, atY: next.y)
        first = start + (next.width + side - 1) / side
        region = regions.next()
      }
      try appendImplicit(row: row, columns: first..<columns)
    }
    return try output.finish()
  }

  private static func storedTileRects(_ source: Surface) -> [IntRect] {
    let side = Surface.tileSide
    let columns = (source.width + side - 1) / side
    return source.storedTileKeys.map { key in
      let left = key % columns * side, top = key / columns * side
      return .init(x: left, y: top, width: min(side, source.width - left), height: min(side, source.height - top))
    }
  }

  private static func storedRows(_ tiles: [IntRect]) -> [Int: [Range<Int>]] {
    var rows: [Int: [Range<Int>]] = [:]
    for tile in tiles {
      for y in tile.y..<(tile.y + tile.height) {
        rows[y, default: []].append(tile.x..<(tile.x + tile.width))
      }
    }
    return rows
  }

  /// Accumulate differences from the implicit color before each Q14 rounding
  /// step. A very small destination can cover the entire source with one
  /// filter footprint, so only materialized source ranges contribute deltas.
  private static func renderSparsePatch(_ region: IntRect, source: Surface, sourceRows: [Int: [Range<Int>]],
    hiddenColors: [Int: HiddenColor], horizontal: [[Tap]], vertical: [[Tap]], xWeights: [Int32],
    yWeights: [Int32], cacheRows: Bool) throws -> Surface
  {
    let fill = SIMD4<Int32>(clamping: bytes(source.defaultPixel))
    let columns = region.x..<(region.x + region.width)
    let baseline = columns.map { x in
      fill &* SIMD4(precision, precision, precision, xWeights[x])
    }
    let roundedBaseline = baseline.map(roundedPixel)
    var cache: [Int: [SIMD4<Int32>]] = [:]
    var samples: [SIMD4<UInt8>] = []
    samples.reserveCapacity(region.width * region.height)
    for y in region.y..<(region.y + region.height) {
      try Task.checkCancellation()
      let taps = vertical[y]
      if cacheRows {
        let needed = Set(taps.map(\.index))
        cache = cache.filter { needed.contains($0.key) }
      }
      let implicitWeight = SIMD4(precision, precision, precision, yWeights[y])
      var sums = roundedBaseline.map { SIMD4<Int32>(clamping: $0) &* implicitWeight }
      for (index, tap) in taps.enumerated() {
        if index.isMultiple(of: 1024) { try Task.checkCancellation() }
        guard let occupied = sourceRows[tap.index] else { continue }
        let differences: [SIMD4<Int32>]
        if let existing = cache[tap.index] {
          differences = existing
        } else {
          differences = columns.enumerated().map { column, x in
            let taps = horizontal[x]
            var sum = baseline[column]
            for range in occupied where range.upperBound > taps[0].index && range.lowerBound <= taps.last!.index {
              var i = firstTap(in: taps, atOrAfter: range.lowerBound)
              while i < taps.count, taps[i].index < range.upperBound {
                let t = taps[i]
                let sample = hiddenColors[tap.index * source.width + t.index]?.color
                  ?? bytes(source.pixel(x: t.index, y: tap.index))
                let difference = SIMD4<Int32>(clamping: sample) &- fill
                sum &+= difference &* scaleWeights(t)
                i += 1
              }
            }
            return SIMD4<Int32>(clamping: roundedPixel(sum)) &- SIMD4<Int32>(clamping: roundedBaseline[column])
          }
          if cacheRows { cache[tap.index] = differences }
        }
        let weight = scaleWeights(tap)
        for x in sums.indices { sums[x] &+= differences[x] &* weight }
      }
      samples.append(contentsOf: sums.map(roundedPixel))
    }
    return try surface(region, fill: source.defaultPixel, samples: samples)
  }

  @inline(__always) private static func scaleWeights(_ tap: Tap) -> SIMD4<Int32> {
    SIMD4(tap.weight, tap.weight, tap.weight, tap.alphaWeight)
  }

  private static func firstTap(in taps: [Tap], atOrAfter index: Int) -> Int {
    var lower = 0
    var upper = taps.count
    while lower < upper {
      let middle = lower + (upper - lower) / 2
      if taps[middle].index < index { lower = middle + 1 }
      else { upper = middle }
    }
    return lower
  }

  /// Conservative inverse support for a materialized source tile. The radius
  /// includes quantized phase and pixel-center offsets before clipping.
  private static func destinationSupport(start: Int, length: Int, input: Int, output: Int,
    ratio: Double? = nil, bias: Double = 0) -> Range<Int> {
    let factor = ratio.map { 1 / $0 } ?? Double(output) / Double(input)
    let halo = ceil(2 / min(1, factor)) + 1
    let low = start == 0 ? 0 : max(0, Int(floor((Double(start) - halo - bias) * factor - 1)))
    let high = start + length == input ? output
      : min(output, Int(ceil((Double(start + length) + halo - bias) * factor + 1)))
    return min(low, output)..<max(min(low, output), high)
  }

  private struct HiddenColor {
    var distance: Int32 = -1
    var color: SIMD4<UInt8> = .zero
  }

  /// A sparse positive-alpha implicit value bounds every fully transparent
  /// source cell to stored tiles. The wavefront visits only those cells.
  private static func sparseHiddenColors(_ source: Surface, in tiles: [IntRect]) throws -> [Int: HiddenColor] {
    let width = source.width
    let height = source.height
    var holes: [Int: HiddenColor] = [:]
    for tile in tiles {
      for y in tile.y..<(tile.y + tile.height) {
        try Task.checkCancellation()
        for x in tile.x..<(tile.x + tile.width) where source.pixel(x: x, y: y).a == 0 {
          holes[y * width + x] = HiddenColor()
        }
      }
    }
    if holes.isEmpty { return holes }

    func neighbors(_ i: Int) -> [Int] {
      let x = i % width
      let y = i / width
      var adj: [Int] = []
      if y + 1 < height { adj.append(i + width) }
      if y > 0 { adj.append(i - width) }
      if x + 1 < width { adj.append(i + 1) }
      if x > 0 { adj.append(i - 1) }
      return adj
    }

    var queue: [Int] = []
    for (index, k) in Array(holes.keys).enumerated() {
      if index.isMultiple(of: 16_384) { try Task.checkCancellation() }
      guard let nearest = neighbors(k).first(where: { holes[$0] == nil }) else { continue }
      holes[k] = HiddenColor(distance: 1, color: bytes(source.pixel(x: nearest % width, y: nearest / width), ignoreAlpha: true))
      queue.append(k)
    }
    var head = 0
    while head < queue.count {
      if head.isMultiple(of: 16_384) { try Task.checkCancellation() }
      let point = queue[head]
      head += 1
      let distance = holes[point]!.distance
      if distance > 1 {
        let previous = neighbors(point).first { holes[$0]?.distance == distance - 1 }!
        let color = holes[previous]!.color
        holes[point]!.color = color
      }
      for k in neighbors(point) where holes[k]?.distance == -1 {
        holes[k]!.distance = distance + 1
        queue.append(k)
      }
    }
    precondition(queue.count == holes.count, "Implicit visible color reaches every stored hole.")
    return holes
  }

  @inline(__always) private static func bytes(_ pixel: Pixel, ignoreAlpha: Bool = false) -> SIMD4<UInt8> {
    SIMD4(UInt8((pixel.r * 255).rounded()), UInt8((pixel.g * 255).rounded()),
          UInt8((pixel.b * 255).rounded()), ignoreAlpha ? 0 : UInt8((pixel.a * 255).rounded()))
  }

  private static func coverageWeight(_ taps: [Tap]) -> Int32 {
    taps.reduce(0) { $0 + $1.alphaWeight }
  }
}
