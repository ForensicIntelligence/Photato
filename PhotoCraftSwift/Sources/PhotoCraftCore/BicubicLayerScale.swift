import Foundation

/// Separable component sampling for a committed RGB8 raster scale. The two
/// passes quantize individually, including when one axis remains unchanged.
enum BicubicLayerScale {
  private static let precision: Int32 = 1 << 14

  private struct Tap {
    let index: Int
    let weight: Int32
    let inside: Bool
  }

  static func bounds(for transform: Transform2D, source: Surface) throws -> IntRect? {
    let x = transform.tx.rounded()
    let y = transform.ty.rounded()
    guard source.depth == .u8, source.colorEncoding == .sRGB,
          source.tileCount == 0 || source.width <= Surface.maximumDensePixels / source.height,
          transform.b == 0, transform.c == 0, transform.a > 0, transform.d > 0,
          transform.a != 1 || transform.d != 1,
          abs(x - transform.tx) < 1e-9, abs(y - transform.ty) < 1e-9 else { return nil }
    let w = max(1, Int(floor(Double(source.width) * transform.a + 0.5)))
    let h = max(1, Int(floor(Double(source.height) * transform.d + 0.5)))
    guard w <= Surface.maxDimension, h <= Surface.maxDimension, w * h <= Surface.maxPixels,
          x + Double(w) <= 1_000_000, y + Double(h) <= 1_000_000 else {
      throw CraftError.invalid("Transformed image exceeds the supported dimensions.")
    }
    return .init(x: Int(x), y: Int(y), width: w, height: h)
  }

  static func render(_ source: Surface, width: Int, height: Int) throws -> Surface {
    if source.tileCount == 0 {
      return try renderImplicit(source, width: width, height: height)
    }

    var bytes = try source.rgbaData(depth: .u8)
    let hasVisibleColor = try bytes.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
      try extendHiddenColor(raw.bindMemory(to: SIMD4<UInt8>.self), width: source.width, height: source.height)
    }
    var output = try Surface(width: width, height: height)
    guard hasVisibleColor else { return output }
    let horizontal = try footprints(input: source.width, output: width)
    let vertical = try footprints(input: source.height, output: height)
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
          var samples = [SIMD4<UInt8>]()
          samples.reserveCapacity(bandWidth * bandHeight)
          var sums = [SIMD4<Int32>](repeating: .zero, count: bandWidth)
          for y in top..<(top + bandHeight) {
            try Task.checkCancellation()
            let taps = vertical[y]
            let needed = Set(taps.map(\.index))
            rows = rows.filter { needed.contains($0.key) }
            for x in sums.indices { sums[x] = .zero }
            for t in taps {
              let row: [SIMD4<UInt8>]
              if let existing = rows[t.index] {
                row = existing
              } else {
                let offset = t.index * source.width
                row = horizontal[left..<(left + bandWidth)].map { h in
                  var sum = SIMD4<Int32>.zero
                  for tap in h {
                    sum &+= contribution(sourcePixels[offset + tap.index], tap)
                  }
                  return roundedPixel(sum)
                }
                if keepBetweenBands { rows[t.index] = row }
              }
              for x in sums.indices { sums[x] &+= contribution(row[x], t) }
            }
            samples.append(contentsOf: sums.map(roundedPixel))
          }
          if keepBetweenBands { cache[left / 512] = rows }
          let patch = try Surface(width: bandWidth, height: bandHeight)
            .compositingPixels(in: .init(x: 0, y: 0, width: bandWidth, height: bandHeight)) { x, y, _ in
              let rgba = samples[y * bandWidth + x]
              return Pixel(Float(rgba.x) / 255, Float(rgba.y) / 255, Float(rgba.z) / 255, Float(rgba.w) / 255)
            }
          if let disk { try disk.append(patch, atX: left, atY: top) }
          else { try output.importOwnedPatch(patch, atX: left, atY: top) }
        }
      }
    }
    if let disk { return try disk.finish() }
    return output
  }

  @inline(__always) private static func contribution(_ sample: SIMD4<UInt8>, _ tap: Tap) -> SIMD4<Int32> {
    var value = SIMD4<Int32>(clamping: sample)
    if !tap.inside { value.w = 0 }
    return value &* SIMD4(repeating: tap.weight)
  }

  @inline(__always) private static func roundedSample(_ sample: Int32) -> UInt8 {
    UInt8(clamping: (sample + precision / 2) >> 14)
  }

  @inline(__always) private static func roundedPixel(_ sum: SIMD4<Int32>) -> SIMD4<UInt8> {
    SIMD4(roundedSample(sum.x), roundedSample(sum.y), roundedSample(sum.z), roundedSample(sum.w))
  }

  private static func footprints(input: Int, output: Int) throws -> [[Tap]] {
    let dilation = min(1, Double(output) / Double(input))
    let radius = 2 / dilation
    return try (0..<output).map { index in
      if index.isMultiple(of: 1024) { try Task.checkCancellation() }
      let center = (Double(index) + 0.5) * Double(input) / Double(output) - 0.5
      if center < 0 || center > Double(input - 1) {
        return [Tap(index: center < 0 ? 0 : input - 1, weight: precision, inside: true)]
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
        guard weight != 0 else { return nil }
        let i = first + offset
        return Tap(index: min(input - 1, max(0, i)), weight: weight, inside: (0..<input).contains(i))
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

  private static func renderImplicit(_ source: Surface, width: Int, height: Int) throws -> Surface {
    let fill = source.defaultPixel
    guard fill.a > 0 else { return try Surface(width: width, height: height) }
    let alpha = Int32((fill.a * 255).rounded())
    let xWeights = try footprints(input: source.width, output: width).map(coverageWeight)
    let yWeights = try footprints(input: source.height, output: height).map(coverageWeight)
    let side = Surface.tileSide
    let columns = (width + side - 1) / side
    let rows = (height + side - 1) / side
    let xEdges = Set(xWeights.indices.lazy.filter { xWeights[$0] != precision }.map { $0 / side })
    let yEdges = Set(yWeights.indices.lazy.filter { yWeights[$0] != precision }.map { $0 / side })
    let template = try Surface(width: width, height: height, fill: fill)
    if xEdges.isEmpty && yEdges.isEmpty { return template }
    let output = try Surface.PagedBuilder(template: template)
    var uniqueTiles: [ImplicitTileCoverage: Surface.PagedBuilder.PreparedTile] = [:]

    for row in 0..<rows where yEdges.contains(row) || !xEdges.isEmpty {
      try Task.checkCancellation()
      let top = row * side
      let tileHeight = min(side, height - top)
      var column = 0
      while column < columns {
        let selected = xEdges.contains(column)
        if !selected && !yEdges.contains(row) { column += 1; continue }
        let left = column * side
        let tileWidth = min(side, width - left)
        let weights = ImplicitTileCoverage(horizontal: Array(xWeights[left..<(left + tileWidth)]),
                                           vertical: Array(yWeights[top..<(top + tileHeight)]))
        let tile: Surface.PagedBuilder.PreparedTile
        if let existing = uniqueTiles[weights] {
          tile = existing
        } else {
          let patch = try Surface(width: tileWidth, height: tileHeight, fill: fill)
            .compositingPixels(in: .init(x: 0, y: 0, width: tileWidth, height: tileHeight)) { x, y, _ in
              let horizontal = Int32(roundedSample(alpha * weights.horizontal[x]))
              let coverage = roundedSample(horizontal * weights.vertical[y])
              if coverage == alpha { return nil }
              return Pixel(fill.r, fill.g, fill.b, Float(coverage) / 255)
            }
          tile = try output.prepareTile(patch)
          uniqueTiles[weights] = tile
        }
        var end = column + 1
        if !selected && tileWidth == side {
          while end < columns, (end + 1) * side <= width, !xEdges.contains(end) { end += 1 }
        }
        try output.append(tile, row: row, columns: column..<end)
        column = end
      }
    }
    return try output.finish()
  }

  private static func coverageWeight(_ taps: [Tap]) -> Int32 {
    taps.reduce(0) { $0 + ($1.inside ? $1.weight : 0) }
  }
}
