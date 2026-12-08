import Foundation

/// Implements Select > Grow (contiguous expansion) and Select > Similar (global expansion)
/// from an active pixel selection using the shared 8-bit RGBA ColorRegion matcher.
public enum SelectionColorExpand {
  public enum Mode: String, Codable, CaseIterable, Sendable {
    case grow
    case similar

    public var title: String {
      switch self {
      case .grow: "Grow"
      case .similar: "Similar"
      }
    }
  }

  public static func expandedSelection(
    current: SelectionMask,
    source: CloneSample,
    width: Int,
    height: Int,
    mode: Mode,
    options: ColorMatchOptions,
    mask: Bool = false
  ) throws -> SelectionMask {
    _ = try Surface(width: width, height: height)
    try options.validate()
    try Task.checkCancellation()
    guard current.width == width, current.height == height else {
      throw CraftError.invalid("Selection dimensions do not match the document.")
    }
    guard width <= Surface.maximumDensePixels / height else {
      throw CraftError.unsupported("Select \(mode.title) currently requires a dense canvas up to 16 megapixels.")
    }
    guard source.outside.isFinite, (0...1).contains(source.outside.a) else {
      throw CraftError.invalid("Invalid color sample.")
    }
    try source.surface.validated()
    let projection = try ColorRegionProjection(source: source, width: width, height: height, mask: mask)
    let count = width * height
    var pixels = [SIMD4<UInt8>](repeating: .zero, count: count)
    var initial = [UInt8](repeating: 0, count: count)
    var hasAnySelected = false
    var minR = 255, minG = 255, minB = 255, minA = 255
    var maxR = 0, maxG = 0, maxB = 0, maxA = 0

    for y in 0..<height {
      try Task.checkCancellation()
      let row = y * width
      for x in 0..<width {
        let p = projection.sample(x, y)
        pixels[row + x] = p
        let cov = current.coverage(x: x, y: y)
        if cov > 0 {
          let byte = UInt8((cov * 255).rounded())
          initial[row + x] = max(1, byte)
          hasAnySelected = true
          minR = min(minR, Int(p.x)); maxR = max(maxR, Int(p.x))
          minG = min(minG, Int(p.y)); maxG = max(maxG, Int(p.y))
          minB = min(minB, Int(p.z)); maxB = max(maxB, Int(p.z))
          minA = min(minA, Int(p.w)); maxA = max(maxA, Int(p.w))
        }
      }
    }
    guard hasAnySelected else {
      throw CraftError.invalid("Make a selection first.")
    }

    let tol = options.tolerance
    let loR = minR - tol, hiR = maxR + tol
    let loG = minG - tol, hiG = maxG + tol
    let loB = minB - tol, hiB = maxB + tol
    let loA = minA - tol, hiA = maxA + tol

    @inline(__always) func matchesRange(_ idx: Int) -> Bool {
      let p = pixels[idx]
      let r = Int(p.x), g = Int(p.y), b = Int(p.z), a = Int(p.w)
      return r >= loR && r <= hiR && g >= loG && g <= hiG && b >= loB && b <= hiB && a >= loA && a <= hiA
    }

    var marks = [UInt8](repeating: 0, count: count)
    switch mode {
    case .grow:
      var stack: [Int] = []
      stack.reserveCapacity(width * 2)
      for i in 0..<count where initial[i] > 0 {
        marks[i] = 255
      }
      // Seed flood from every 4-neighbor of initially selected pixels that matches the expanded color range.
      for y in 0..<height {
        try Task.checkCancellation()
        let row = y * width
        for x in 0..<width where initial[row + x] > 0 {
          if x > 0, marks[row + x - 1] == 0, matchesRange(row + x - 1) { stack.append(row + x - 1) }
          if x + 1 < width, marks[row + x + 1] == 0, matchesRange(row + x + 1) { stack.append(row + x + 1) }
          if y > 0, marks[row - width + x] == 0, matchesRange(row - width + x) { stack.append(row - width + x) }
          if y + 1 < height, marks[row + width + x] == 0, matchesRange(row + width + x) { stack.append(row + width + x) }
        }
      }
      while let index = stack.popLast() {
        try Task.checkCancellation()
        if marks[index] != 0 || !matchesRange(index) { continue }
        let y = index / width
        let x = index % width
        let row = y * width
        var left = x
        var right = x
        while left > 0 && marks[row + left - 1] == 0 && matchesRange(row + left - 1) { left -= 1 }
        while right + 1 < width && marks[row + right + 1] == 0 && matchesRange(row + right + 1) { right += 1 }
        for nx in left...right { marks[row + nx] = 255 }
        for ny in [y - 1, y + 1] where ny >= 0 && ny < height {
          var inRun = false
          for nx in left...right {
            let i = ny * width + nx
            let ok = marks[i] == 0 && matchesRange(i)
            if ok && !inRun { stack.append(i) }
            inRun = ok
          }
        }
      }

    case .similar:
      for i in 0..<count {
        if initial[i] > 0 || matchesRange(i) { marks[i] = 255 }
      }
    }

    var output = [UInt8](repeating: 0, count: count)
    if options.antiAlias {
      for y in 0..<height {
        try Task.checkCancellation()
        let row = y * width
        for x in 0..<width {
          let i = row + x
          let orig = initial[i]
          let inside = marks[i] != 0
          // Check 3x3 neighborhood for boundary detection.
          var neighbors = 0
          for dy in -1...1 {
            let ny = y + dy
            if ny < 0 || ny >= height { continue }
            let nrow = ny * width
            for dx in -1...1 {
              let nx = x + dx
              if nx >= 0, nx < width, marks[nrow + nx] != 0 { neighbors += 1 }
            }
          }
          if neighbors == 0 {
            output[i] = orig
          } else if neighbors == 9 {
            output[i] = max(orig, 255)
          } else {
            let smoothed = ColorRegion.edgeCoverage(selected: inside, count: neighbors)
            output[i] = max(orig, inside ? max(smoothed, 128) : smoothed)
          }
        }
      }
    } else {
      for i in 0..<count {
        output[i] = max(initial[i], marks[i])
      }
    }

    return try SelectionMask(width: width, height: height, bytes: output)
  }

  public static func prepare(
    _ document: CraftDocument,
    source: CloneSample,
    mode: Mode,
    options: ColorMatchOptions,
    mask: Bool = false
  ) throws -> Command {
    try document.validate()
    guard let current = try document.coverageSelection() else {
      throw CraftError.invalid("Make a selection first.")
    }
    let next = try expandedSelection(
      current: current, source: source, width: document.width, height: document.height,
      mode: mode, options: options, mask: mask)
    var result = document
    result.setCoverageSelection(next)
    return .preparedAction(.init(source: document, result: result, title: mode.title))
  }
}
