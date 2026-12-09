import Foundation

// MARK: - 1. Perspective Crop Engine

/// Four-corner perspective crop quadrilateral in document pixel coordinates
/// ordered clockwise: top-left, top-right, bottom-right, bottom-left.
public struct PerspectiveCropQuad: Codable, Equatable, Sendable {
  public var topLeft: PathPoint
  public var topRight: PathPoint
  public var bottomRight: PathPoint
  public var bottomLeft: PathPoint

  public init(
    topLeft: PathPoint,
    topRight: PathPoint,
    bottomRight: PathPoint,
    bottomLeft: PathPoint
  ) {
    self.topLeft = topLeft
    self.topRight = topRight
    self.bottomRight = bottomRight
    self.bottomLeft = bottomLeft
  }

  public static func fromRect(_ rect: IntRect) -> PerspectiveCropQuad {
    let x0 = Double(rect.x), y0 = Double(rect.y)
    let x1 = Double(rect.x + rect.width), y1 = Double(rect.y + rect.height)
    return PerspectiveCropQuad(
      topLeft: PathPoint(x0, y0),
      topRight: PathPoint(x1, y0),
      bottomRight: PathPoint(x1, y1),
      bottomLeft: PathPoint(x0, y1))
  }

  public var corners: [PathPoint] {
    get { [topLeft, topRight, bottomRight, bottomLeft] }
    set {
      guard newValue.count == 4 else { return }
      topLeft = newValue[0]
      topRight = newValue[1]
      bottomRight = newValue[2]
      bottomLeft = newValue[3]
    }
  }

  /// Natural rectified width (maximum of top and bottom edge lengths).
  public var naturalWidth: Int {
    let top = hypot(topRight.x - topLeft.x, topRight.y - topLeft.y)
    let bottom = hypot(bottomRight.x - bottomLeft.x, bottomRight.y - bottomLeft.y)
    return max(1, Int(max(top, bottom).rounded()))
  }

  /// Natural rectified height (maximum of left and right edge lengths).
  public var naturalHeight: Int {
    let left = hypot(bottomLeft.x - topLeft.x, bottomLeft.y - topLeft.y)
    let right = hypot(bottomRight.x - topRight.x, bottomRight.y - topRight.y)
    return max(1, Int(max(left, right).rounded()))
  }

  public var signedArea: Double {
    let pts = corners
    var sum = 0.0
    for i in 0..<4 {
      let a = pts[i]
      let b = pts[(i + 1) % 4]
      sum += a.x * b.y - b.x * a.y
    }
    return 0.5 * sum
  }

  public var isConvex: Bool {
    let pts = corners
    var sign = 0.0
    for i in 0..<4 {
      let a = pts[i]
      let b = pts[(i + 1) % 4]
      let c = pts[(i + 2) % 4]
      let cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
      if abs(cross) < 1e-6 { return false }
      if sign == 0 { sign = cross }
      else if sign * cross < 0 { return false }
    }
    return abs(signedArea) >= 1.0
  }

  public func validate() throws {
    for p in corners {
      guard p.x.isFinite, p.y.isFinite else {
        throw CraftError.invalid("Perspective crop corners must be finite.")
      }
    }
    guard isConvex else {
      throw CraftError.invalid("Perspective crop quadrilateral must be convex and non-degenerate.")
    }
  }
}

/// Exact 3x3 projective homography solver and bilinear perspective rectifier.
public enum PerspectiveCropEngine {
  /// Solves the 3x3 homography H mapping `dst[i]` -> `src[i]` (normalized so h[8] = 1).
  public static func solveHomography(from dst: [PathPoint], to src: [PathPoint]) throws -> [Double] {
    guard dst.count == 4, src.count == 4 else {
      throw CraftError.invalid("Homography requires exactly 4 point pairs.")
    }
    // 8x9 augmented linear system A * h = b for h0..h7 (with h8 = 1)
    var m = Array(repeating: Array(repeating: 0.0, count: 9), count: 8)
    for i in 0..<4 {
      let x = dst[i].x, y = dst[i].y
      let u = src[i].x, v = src[i].y
      let r0 = 2 * i
      m[r0] = [x, y, 1, 0, 0, 0, -u * x, -u * y, u]
      m[r0 + 1] = [0, 0, 0, x, y, 1, -v * x, -v * y, v]
    }
    // Gaussian elimination with partial pivoting
    for col in 0..<8 {
      var pivot = col
      var maxVal = abs(m[col][col])
      for r in (col + 1)..<8 {
        if abs(m[r][col]) > maxVal {
          maxVal = abs(m[r][col])
          pivot = r
        }
      }
      guard maxVal > 1e-12 else {
        throw CraftError.invalid("Singular perspective transform.")
      }
      if pivot != col { m.swapAt(col, pivot) }
      let diag = m[col][col]
      for c in col..<9 { m[col][c] /= diag }
      for r in 0..<8 where r != col {
        let factor = m[r][col]
        if abs(factor) < 1e-15 { continue }
        for c in col..<9 { m[r][c] -= factor * m[col][c] }
      }
    }
    return [m[0][8], m[1][8], m[2][8], m[3][8], m[4][8], m[5][8], m[6][8], m[7][8], 1.0]
  }

  /// Rectifies a surface using inverse projective mapping from the destination rectangle to `quad`.
  /// Preserves `depth` (u8, u16, f32) and `colorEncoding` (unclamped linear RGB32 HDR).
  public static func rectifySurface(
    _ source: Surface,
    quad: PerspectiveCropQuad,
    outputWidth: Int? = nil,
    outputHeight: Int? = nil,
    resampling: Resampling = .bilinear
  ) throws -> Surface {
    try quad.validate()
    let outW = max(1, min(16384, outputWidth ?? quad.naturalWidth))
    let outH = max(1, min(16384, outputHeight ?? quad.naturalHeight))
    let dst = [
      PathPoint(0, 0),
      PathPoint(Double(outW), 0),
      PathPoint(Double(outW), Double(outH)),
      PathPoint(0, Double(outH)),
    ]
    let h = try solveHomography(from: dst, to: quad.corners)
    let linear = source.colorEncoding == .linearRGB
    var out = try Surface(width: outW, height: outH, depth: source.depth, fill: .clear, colorEncoding: source.colorEncoding)
    let sw = source.width
    let sh = source.height

    func readPx(_ x: Int, _ y: Int) -> Pixel {
      let cx = max(0, min(sw - 1, x)), cy = max(0, min(sh - 1, y))
      return linear ? source.linearPixel(x: cx, y: cy) : source.pixel(x: cx, y: cy)
    }
    func cubicWeight(_ t: Float) -> Float {
      let a = abs(t)
      if a <= 1 { return 1.5 * a * a * a - 2.5 * a * a + 1 }
      if a < 2 { return -0.5 * a * a * a + 2.5 * a * a - 4 * a + 2 }
      return 0
    }

    for y in 0..<outH {
      let dy = Double(y) + 0.5
      for x in 0..<outW {
        let dx = Double(x) + 0.5
        let denom = h[6] * dx + h[7] * dy + h[8]
        guard abs(denom) > 1e-9 else { continue }
        let sx = (h[0] * dx + h[1] * dy + h[2]) / denom - 0.5
        let sy = (h[3] * dx + h[4] * dy + h[5]) / denom - 0.5
        guard sx >= -0.5, sy >= -0.5, sx <= Double(sw) - 0.5, sy <= Double(sh) - 0.5 else {
          continue
        }
        let sampled: Pixel
        switch resampling {
        case .nearest:
          sampled = readPx(Int(sx.rounded()), Int(sy.rounded()))
        case .bilinear:
          let x0 = Int(floor(sx)), y0 = Int(floor(sy))
          let fx = Float(sx - Double(x0)), fy = Float(sy - Double(y0))
          let p00 = readPx(x0, y0), p10 = readPx(x0 + 1, y0)
          let p01 = readPx(x0, y0 + 1), p11 = readPx(x0 + 1, y0 + 1)
          let w00 = (1 - fx) * (1 - fy), w10 = fx * (1 - fy)
          let w01 = (1 - fx) * fy, w11 = fx * fy
          let a = p00.a * w00 + p10.a * w10 + p01.a * w01 + p11.a * w11
          if a <= 1e-6 {
            sampled = .clear
          } else {
            let r = (p00.r * p00.a * w00 + p10.r * p10.a * w10 + p01.r * p01.a * w01 + p11.r * p11.a * w11) / a
            let g = (p00.g * p00.a * w00 + p10.g * p10.a * w10 + p01.g * p01.a * w01 + p11.g * p11.a * w11) / a
            let b = (p00.b * p00.a * w00 + p10.b * p10.a * w10 + p01.b * p01.a * w01 + p11.b * p11.a * w11) / a
            sampled = Pixel(r, g, b, min(1, max(0, a)))
          }
        case .bicubic:
          let x0 = Int(floor(sx)), y0 = Int(floor(sy))
          let fx = Float(sx - Double(x0)), fy = Float(sy - Double(y0))
          var pr: Float = 0, pg: Float = 0, pb: Float = 0, pa: Float = 0
          for ky in -1...2 {
            let wy = cubicWeight(Float(ky) - fy)
            for kx in -1...2 {
              let w = cubicWeight(Float(kx) - fx) * wy
              let p = readPx(x0 + kx, y0 + ky)
              pr += p.r * p.a * w; pg += p.g * p.a * w; pb += p.b * p.a * w; pa += p.a * w
            }
          }
          let clampedA = min(1, max(0, pa))
          if clampedA <= 1e-6 {
            sampled = .clear
          } else {
            let r = linear ? pr / clampedA : min(1, max(0, pr / clampedA))
            let g = linear ? pg / clampedA : min(1, max(0, pg / clampedA))
            let b = linear ? pb / clampedA : min(1, max(0, pb / clampedA))
            sampled = Pixel(r, g, b, clampedA)
          }
        }
        if linear { out.setLinearPixel(x: x, y: y, sampled) }
        else { out.setPixel(x: x, y: y, sampled) }
      }
    }
    return out
  }

  /// Prepares a perspective-cropped replacement document from a pre-composited surface.
  public static func apply(
    to document: CraftDocument,
    composite: Surface,
    quad: PerspectiveCropQuad,
    outputWidth: Int? = nil,
    outputHeight: Int? = nil,
    resolution: Double? = nil
  ) throws -> CraftDocument {
    try document.validate()
    try quad.validate()
    let rectified = try rectifySurface(composite, quad: quad, outputWidth: outputWidth, outputHeight: outputHeight)
    var next = document
    next.width = rectified.width
    next.height = rectified.height
    if let resolution, resolution.isFinite, resolution >= 1 {
      next.resolution = resolution
    }
    let layerName = document.layers.first?.name ?? "Background"
    var layer = Layer(name: layerName, content: .raster(rectified))
    layer.background = document.layers.first?.background
    next.layers = [layer]
    next.activeLayerID = layer.id
    next.selection = nil
    next.selectionMask = nil
    next.guides = nil
    return next
  }
}

// MARK: - 2. Slice Tool Engine

public enum SliceToolEngine {
  /// Hit-tests slices from topmost (last) to bottommost (first).
  public static func sliceAt(point: PathPoint, in slices: [DocumentSlice]) -> DocumentSlice? {
    for slice in slices.reversed() {
      let b = slice.bounds
      if point.x >= Double(b.x), point.x <= Double(b.x + b.width),
         point.y >= Double(b.y), point.y <= Double(b.y + b.height) {
        return slice
      }
    }
    return nil
  }

  /// Divides a slice into an even grid of `rows x columns` child slices.
  public static func divide(
    _ slice: DocumentSlice,
    rows: Int,
    columns: Int
  ) throws -> [DocumentSlice] {
    guard rows >= 1, columns >= 1, rows <= 100, columns <= 100 else {
      throw CraftError.invalid("Slice divisions must be between 1 and 100.")
    }
    let b = slice.bounds
    guard b.width >= columns, b.height >= rows else {
      throw CraftError.invalid("Slice is too small for the requested divisions.")
    }
    var result: [DocumentSlice] = []
    for r in 0..<rows {
      let y0 = b.y + (b.height * r) / rows
      let y1 = b.y + (b.height * (r + 1)) / rows
      for c in 0..<columns {
        let x0 = b.x + (b.width * c) / columns
        let x1 = b.x + (b.width * (c + 1)) / columns
        let rect = IntRect(x: x0, y: y0, width: max(1, x1 - x0), height: max(1, y1 - y0))
        let name = rows == 1 && columns == 1 ? slice.name : "\(slice.name)_\(r + 1)_\(c + 1)"
        result.append(DocumentSlice(name: name, bounds: rect, layerID: nil, url: slice.url, altText: slice.altText))
      }
    }
    return result
  }

  /// Crops a rendered composite surface to the slice's bounds (clamped to document).
  public static func cropSurface(_ composite: Surface, to slice: DocumentSlice) throws -> Surface {
    let x0 = max(0, min(composite.width - 1, slice.bounds.x))
    let y0 = max(0, min(composite.height - 1, slice.bounds.y))
    let x1 = max(x0 + 1, min(composite.width, slice.bounds.x + slice.bounds.width))
    let y1 = max(y0 + 1, min(composite.height, slice.bounds.y + slice.bounds.height))
    let w = x1 - x0
    let h = y1 - y0
    var out = try Surface(width: w, height: h, depth: composite.depth, fill: .clear)
    for y in 0..<h {
      for x in 0..<w {
        out.setPixel(x: x, y: y, composite.pixel(x: x0 + x, y: y0 + y))
      }
    }
    return out
  }
}

// MARK: - 3. Color Sampler Tool Engine

public struct ColorSamplerPoint: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var number: Int
  public var x: Double
  public var y: Double
  public var sampleSize: Int

  public init(id: UUID = UUID(), number: Int, x: Double, y: Double, sampleSize: Int = 1) {
    self.id = id
    self.number = number
    self.x = x
    self.y = y
    self.sampleSize = max(1, sampleSize)
  }
}

public struct ColorSampleReadout: Codable, Equatable, Sendable {
  public var r8: Int
  public var g8: Int
  public var b8: Int
  public var a8: Int
  /// Photoshop 16-bit readout scale (`0...32768`).
  public var r16: Int
  public var g16: Int
  public var b16: Int
  /// Unclamped 32-bit float HDR readout (preserves values > 1.0 and < 0.0).
  public var rFloat: Float
  public var gFloat: Float
  public var bFloat: Float
  public var c: Int
  public var m: Int
  public var y: Int
  public var k: Int
  public var hue: Int
  public var saturation: Int
  public var brightness: Int
  public var labL: Int
  public var labA: Int
  public var labB: Int
  public var hex: String

  public init(pixel: Pixel) {
    rFloat = pixel.r
    gFloat = pixel.g
    bFloat = pixel.b
    let rf = Double(unit(pixel.r))
    let gf = Double(unit(pixel.g))
    let bf = Double(unit(pixel.b))
    let af = Double(unit(pixel.a))
    r8 = Int((rf * 255).rounded())
    g8 = Int((gf * 255).rounded())
    b8 = Int((bf * 255).rounded())
    a8 = Int((af * 255).rounded())
    r16 = Int((rf * 32768).rounded())
    g16 = Int((gf * 32768).rounded())
    b16 = Int((bf * 32768).rounded())
    hex = String(format: "#%02X%02X%02X", r8, g8, b8)

    // Naive device CMYK readout
    let kf = 1.0 - max(rf, max(gf, bf))
    if kf >= 0.9999 {
      c = 0; m = 0; y = 0; k = 100
    } else {
      c = Int((((1.0 - rf - kf) / (1.0 - kf)) * 100).rounded())
      m = Int((((1.0 - gf - kf) / (1.0 - kf)) * 100).rounded())
      y = Int((((1.0 - bf - kf) / (1.0 - kf)) * 100).rounded())
      k = Int((kf * 100).rounded())
    }

    // HSB
    let maxC = max(rf, max(gf, bf))
    let minC = min(rf, min(gf, bf))
    let delta = maxC - minC
    brightness = Int((maxC * 100).rounded())
    saturation = maxC > 1e-6 ? Int(((delta / maxC) * 100).rounded()) : 0
    var hDeg = 0.0
    if delta > 1e-6 {
      if maxC == rf { hDeg = 60 * (((gf - bf) / delta).truncatingRemainder(dividingBy: 6)) }
      else if maxC == gf { hDeg = 60 * (((bf - rf) / delta) + 2) }
      else { hDeg = 60 * (((rf - gf) / delta) + 4) }
      if hDeg < 0 { hDeg += 360 }
    }
    hue = Int(hDeg.rounded()) % 360

    // sRGB -> CIE Lab (D65)
    func linearize(_ v: Double) -> Double {
      v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }
    let rl = linearize(rf), gl = linearize(gf), bl = linearize(bf)
    let x = (rl * 0.4124564 + gl * 0.3575761 + bl * 0.1804375) / 0.95047
    let yVal = (rl * 0.2126729 + gl * 0.7151522 + bl * 0.0721750) / 1.00000
    let z = (rl * 0.0193339 + gl * 0.1191920 + bl * 0.9503041) / 1.08883
    func fLab(_ t: Double) -> Double {
      t > 0.008856 ? cbrt(t) : (7.787 * t + 16.0 / 116.0)
    }
    let fx = fLab(x), fy = fLab(yVal), fz = fLab(z)
    labL = Int((116.0 * fy - 16.0).rounded())
    labA = Int((500.0 * (fx - fy)).rounded())
    labB = Int((200.0 * (fy - fz)).rounded())
  }
}

public enum ColorSamplerEngine {
  public static let maxSamplers = 10

  /// Samples an N x N square neighborhood centered at (x, y) in `surface`.
  /// Preserves unclamped linear HDR float values on `.linearRGB` surfaces.
  public static func sample(in surface: Surface, at x: Double, y: Double, sampleSize: Int = 1) -> ColorSampleReadout {
    let radius = max(0, sampleSize / 2)
    let cx = max(0, min(surface.width - 1, Int(floor(x))))
    let cy = max(0, min(surface.height - 1, Int(floor(y))))
    let linear = surface.colorEncoding == .linearRGB
    var sr = 0.0, sg = 0.0, sb = 0.0, sa = 0.0
    var count = 0.0
    for py in max(0, cy - radius)...min(surface.height - 1, cy + radius) {
      for px in max(0, cx - radius)...min(surface.width - 1, cx + radius) {
        let p = linear ? surface.linearPixel(x: px, y: py) : surface.pixel(x: px, y: py)
        sr += Double(p.r)
        sg += Double(p.g)
        sb += Double(p.b)
        sa += Double(p.a)
        count += 1
      }
    }
    let pixel = count > 0
      ? Pixel(Float(sr / count), Float(sg / count), Float(sb / count), Float(sa / count))
      : .clear
    return ColorSampleReadout(pixel: pixel)
  }

  /// Adds a sampler (up to 10) or returns nil if already at limit.
  public static func addSampler(
    to list: inout [ColorSamplerPoint],
    at point: PathPoint,
    sampleSize: Int = 1
  ) -> ColorSamplerPoint? {
    guard list.count < maxSamplers else { return nil }
    let used = Set(list.map(\.number))
    let number = (1...maxSamplers).first { !used.contains($0) } ?? (list.count + 1)
    let sampler = ColorSamplerPoint(number: number, x: point.x, y: point.y, sampleSize: sampleSize)
    list.append(sampler)
    return sampler
  }

  /// Removes the nearest sampler within `radius` document pixels, if any.
  @discardableResult
  public static func removeNearest(in list: inout [ColorSamplerPoint], to point: PathPoint, radius: Double = 14) -> Bool {
    guard let idx = list.enumerated()
      .min(by: { hypot($0.element.x - point.x, $0.element.y - point.y) < hypot($1.element.x - point.x, $1.element.y - point.y) })?
      .offset
    else { return false }
    let d = hypot(list[idx].x - point.x, list[idx].y - point.y)
    guard d <= radius else { return false }
    list.remove(at: idx)
    return true
  }
}

// MARK: - 4. Ruler Tool Engine

public struct RulerMeasurement: Codable, Equatable, Sendable {
  public var start: PathPoint
  public var end: PathPoint
  public var protractorEnd: PathPoint?

  public init(start: PathPoint, end: PathPoint, protractorEnd: PathPoint? = nil) {
    self.start = start
    self.end = end
    self.protractorEnd = protractorEnd
  }

  public var dx: Double { end.x - start.x }
  public var dy: Double { end.y - start.y }
  public var distancePixels: Double { hypot(dx, dy) }

  public var distance2Pixels: Double? {
    guard let p = protractorEnd else { return nil }
    return hypot(p.x - start.x, p.y - start.y)
  }

  /// Angle in degrees (-180...180) relative to +X horizontal axis (upward positive like Photoshop).
  public var angleDegrees: Double {
    let rad = atan2(-dy, dx)
    return rad * 180.0 / .pi
  }

  /// Interior angle in degrees between primary arm and protractor arm (0...180), if protractor active.
  public var protractorAngleDegrees: Double? {
    guard let p = protractorEnd else { return nil }
    let v1x = end.x - start.x, v1y = end.y - start.y
    let v2x = p.x - start.x, v2y = p.y - start.y
    let n1 = hypot(v1x, v1y), n2 = hypot(v2x, v2y)
    guard n1 > 1e-6, n2 > 1e-6 else { return 0 }
    let cosVal = max(-1.0, min(1.0, (v1x * v2x + v1y * v2y) / (n1 * n2)))
    return acos(cosVal) * 180.0 / .pi
  }

  /// Smallest rotation angle in degrees (-45...45) to align the ruler line horizontally or vertically.
  public var straightenAngleDegrees: Double {
    guard distancePixels > 1e-3 else { return 0 }
    var a = atan2(dy, dx) * 180.0 / .pi
    // Reduce modulo 90 degrees into (-45, 45]
    a = a.truncatingRemainder(dividingBy: 90.0)
    if a > 45.0 { a -= 90.0 }
    if a < -45.0 { a += 90.0 }
    return -a
  }

  public func logicalDistance(scale: MeasurementScale) -> Double {
    distancePixels * scale.unitsPerPixel
  }
}

// MARK: - 5. Count Tool Engine (Multi-Group)

public struct CountToolGroup: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var color: Pixel
  public var markerSize: Int
  public var labelSize: Int
  public var visible: Bool
  public var markers: [CountMarker]

  public init(
    id: UUID = UUID(),
    name: String = "Count Group 1",
    color: Pixel = Pixel(0.18, 0.52, 0.98, 1),
    markerSize: Int = 5,
    labelSize: Int = 12,
    visible: Bool = true,
    markers: [CountMarker] = []
  ) {
    self.id = id
    self.name = name
    self.color = color
    self.markerSize = max(1, min(10, markerSize))
    self.labelSize = max(8, min(72, labelSize))
    self.visible = visible
    self.markers = markers
  }

  @discardableResult
  public mutating func addMarker(at point: PathPoint) -> CountMarker {
    let nextNum = (markers.map(\.number).max() ?? 0) + 1
    let marker = CountMarker(number: nextNum, x: point.x, y: point.y)
    markers.append(marker)
    return marker
  }

  @discardableResult
  public mutating func removeNearestMarker(to point: PathPoint, radius: Double = 16) -> Bool {
    guard let idx = markers.enumerated()
      .min(by: { hypot($0.element.x - point.x, $0.element.y - point.y) < hypot($1.element.x - point.x, $1.element.y - point.y) })?
      .offset
    else { return false }
    guard hypot(markers[idx].x - point.x, markers[idx].y - point.y) <= radius else { return false }
    markers.remove(at: idx)
    // Renumber sequentially matching Photoshop Count Tool behavior
    for i in markers.indices { markers[i].number = i + 1 }
    return true
  }

  public mutating func clear() {
    markers.removeAll()
  }
}

// MARK: - 6 & 7. History Brush & Art History Brush Engine

public enum ArtHistoryStyle: String, Codable, CaseIterable, Sendable {
  case tightShort = "Tight Short"
  case tightMedium = "Tight Medium"
  case tightLong = "Tight Long"
  case looseMedium = "Loose Medium"
  case looseLong = "Loose Long"
  case dab = "Dab"
  case tightCurl = "Tight Curl"
  case looseCurl = "Loose Curl"
}

public struct ArtHistoryBrushOptions: Codable, Equatable, Sendable {
  public var style: ArtHistoryStyle = .tightShort
  public var area: Double = 50.0        // 1...500 px
  public var tolerance: Double = 0.0    // 0...100 %
  public var blendMode: BlendMode = .normal

  public init(
    style: ArtHistoryStyle = .tightShort,
    area: Double = 50.0,
    tolerance: Double = 0.0,
    blendMode: BlendMode = .normal
  ) {
    self.style = style
    self.area = area
    self.tolerance = tolerance
    self.blendMode = blendMode
  }

  public func validate() throws {
    guard area.isFinite, (1...500).contains(area),
          tolerance.isFinite, (0...100).contains(tolerance)
    else {
      throw CraftError.invalid("Art History Brush Area must be 1..500 and Tolerance 0..100%.")
    }
  }
}

public enum HistoryBrushEngine {
  /// Paints pixels sampled from `sourceSurface` (a history snapshot composite or layer surface)
  /// onto `targetDocument`'s active raster layer.
  public static func paintHistoryStroke(
    onto targetDocument: CraftDocument,
    layerID: UUID,
    sourceSurface: Surface,
    sourceInLayerCoords: Bool = false,
    points: [StrokePoint],
    brush: Brush,
    blendMode: BlendMode = .normal
  ) throws -> CraftDocument {
    try targetDocument.validate()
    guard !points.isEmpty else { return targetDocument }
    guard let idx = targetDocument.layers.firstIndex(where: { $0.id == layerID }),
          case .raster(var destSurface) = targetDocument.layers[idx].content
    else {
      throw CraftError.invalid("History Brush requires an editable raster layer.")
    }
    let layer = targetDocument.layers[idx]
    let sourceComposite = sourceSurface
    let usesLayerCoords = sourceInLayerCoords

    let radius = max(0.5, brush.size * 0.5)
    let hardness = Double(min(1, max(0, brush.hardness)))
    let opacity = Double(min(1, max(0, brush.opacity)))
    let step = max(1.0, radius * 0.25)

    // Accumulate maximum dab alpha per touched pixel so single strokes don't over-compound opacity
    var touchedAlpha: [Int: Double] = [:]
    let w = destSurface.width, h = destSurface.height

    func stamp(cx: Double, cy: Double, pressure: Double) {
      let r = max(0.5, radius * max(0.1, pressure))
      let minX = max(0, Int(floor(cx - r)))
      let maxX = min(w - 1, Int(ceil(cx + r)))
      let minY = max(0, Int(floor(cy - r)))
      let maxY = min(h - 1, Int(ceil(cy + r)))
      guard minX <= maxX, minY <= maxY else { return }
      let inner = r * hardness
      let falloff = max(1e-4, r - inner)
      for py in minY...maxY {
        let dy = (Double(py) + 0.5) - cy
        for px in minX...maxX {
          let dx = (Double(px) + 0.5) - cx
          let dist = hypot(dx, dy)
          guard dist <= r else { continue }
          let docX = px + layer.x
          let docY = py + layer.y
          let sel = Double(targetDocument.selectionCoverage(x: docX, y: docY))
          guard sel > 0 else { continue }
          let dab = dist <= inner ? 1.0 : max(0, 1.0 - (dist - inner) / falloff)
          let alpha = dab * dab * (3 - 2 * dab) * opacity * sel
          let key = py * w + px
          if alpha > (touchedAlpha[key] ?? 0) {
            touchedAlpha[key] = alpha
          }
        }
      }
    }

    for i in 0..<points.count {
      let p = points[i]
      let lx = p.x - Double(layer.x)
      let ly = p.y - Double(layer.y)
      if i == 0 {
        stamp(cx: lx, cy: ly, pressure: Double(p.pressure))
      } else {
        let prev = points[i - 1]
        let plx = prev.x - Double(layer.x)
        let ply = prev.y - Double(layer.y)
        let dist = hypot(lx - plx, ly - ply)
        let steps = max(1, Int(ceil(dist / step)))
        for s in 1...steps {
          let t = Double(s) / Double(steps)
          let sx = plx + (lx - plx) * t
          let sy = ply + (ly - ply) * t
          let sp = Double(prev.pressure) + (Double(p.pressure) - Double(prev.pressure)) * t
          stamp(cx: sx, cy: sy, pressure: sp)
        }
      }
    }

    let linearDest = destSurface.colorEncoding == .linearRGB
    let linearSrc = sourceComposite.colorEncoding == .linearRGB
    for (key, alpha) in touchedAlpha {
      let px = key % w
      let py = key / w
      let srcX = usesLayerCoords ? px : (px + layer.x)
      let srcY = usesLayerCoords ? py : (py + layer.y)
      guard srcX >= 0, srcX < sourceComposite.width, srcY >= 0, srcY < sourceComposite.height else { continue }
      let srcPx = linearSrc ? sourceComposite.linearPixel(x: srcX, y: srcY) : sourceComposite.pixel(x: srcX, y: srcY)
      let dstPx = linearDest ? destSurface.linearPixel(x: px, y: py) : destSurface.pixel(x: px, y: py)
      let blended = compositePixel(src: srcPx, dst: dstPx, opacity: Float(alpha), mode: blendMode, linearHDR: linearDest)
      if linearDest { destSurface.setLinearPixel(x: px, y: py, blended) }
      else { destSurface.setPixel(x: px, y: py, blended) }
    }

    var next = targetDocument
    next.layers[idx].content = .raster(destSurface)
    return next
  }

  /// Paints stylized artistic dabs sampled from `sourceSurface` according to `ArtHistoryBrushOptions`.
  public static func paintArtHistoryStroke(
    onto targetDocument: CraftDocument,
    layerID: UUID,
    sourceSurface: Surface,
    points: [StrokePoint],
    brush: Brush,
    options: ArtHistoryBrushOptions
  ) throws -> CraftDocument {
    try targetDocument.validate()
    try options.validate()
    guard !points.isEmpty else { return targetDocument }
    guard let idx = targetDocument.layers.firstIndex(where: { $0.id == layerID }),
          case .raster(var destSurface) = targetDocument.layers[idx].content
    else {
      throw CraftError.invalid("Art History Brush requires an editable raster layer.")
    }
    let layer = targetDocument.layers[idx]
    let sourceComposite = sourceSurface
    let w = destSurface.width, h = destSurface.height
    let dabRadius = max(1.0, brush.size * 0.35)
    let areaR = max(1.0, options.area * 0.5)
    let tol = Float(options.tolerance / 100.0)
    let opacity = Float(min(1, max(0, brush.opacity)))

    // Deterministic style parameters
    let (strokeCount, strokeLen, curlStrength): (Int, Double, Double) = {
      switch options.style {
      case .tightShort: return (4, dabRadius * 2.0, 0.2)
      case .tightMedium: return (5, dabRadius * 3.5, 0.25)
      case .tightLong: return (6, dabRadius * 5.0, 0.3)
      case .looseMedium: return (6, dabRadius * 4.0, 0.5)
      case .looseLong: return (7, dabRadius * 6.0, 0.6)
      case .dab: return (8, dabRadius * 1.1, 0.0)
      case .tightCurl: return (5, dabRadius * 3.5, 1.4)
      case .looseCurl: return (6, dabRadius * 5.0, 2.0)
      }
    }()

    // Deterministic LCG seeded from stroke geometry
    var rng: UInt64 = 0x517cc1b727220a95 ^ UInt64(bitPattern: Int64(points.first!.x.rounded())) &* 0x9e3779b97f4a7c15
    func nextUnit() -> Double {
      rng = rng &* 6364136223846793005 &+ 1442695040888963407
      return Double((rng >> 11) & ((1 << 53) - 1)) / Double(1 << 53)
    }

    func paintDab(cx: Double, cy: Double, r: Double, color: Pixel) {
      let minX = max(0, Int(floor(cx - r)))
      let maxX = min(w - 1, Int(ceil(cx + r)))
      let minY = max(0, Int(floor(cy - r)))
      let maxY = min(h - 1, Int(ceil(cy + r)))
      guard minX <= maxX, minY <= maxY else { return }
      for py in minY...maxY {
        let dy = (Double(py) + 0.5) - cy
        for px in minX...maxX {
          let dx = (Double(px) + 0.5) - cx
          let dist = hypot(dx, dy)
          guard dist <= r else { continue }
          let sel = Float(targetDocument.selectionCoverage(x: px + layer.x, y: py + layer.y))
          guard sel > 0 else { continue }
          let t = Float(1.0 - dist / max(0.5, r))
          let alpha = t * t * opacity * sel
          let dstPx = destSurface.pixel(x: px, y: py)
          let out = compositePixel(src: color, dst: dstPx, opacity: alpha, mode: options.blendMode)
          destSurface.setPixel(x: px, y: py, out)
        }
      }
    }

    for p in points {
      let baseX = p.x - Double(layer.x)
      let baseY = p.y - Double(layer.y)
      for _ in 0..<strokeCount {
        let ang = nextUnit() * 2.0 * .pi
        let rad = sqrt(nextUnit()) * areaR
        let sx = baseX + cos(ang) * rad
        let sy = baseY + sin(ang) * rad
        let sampleX = max(0, min(sourceComposite.width - 1, Int(floor(sx + Double(layer.x)))))
        let sampleY = max(0, min(sourceComposite.height - 1, Int(floor(sy + Double(layer.y)))))
        let sampled = sourceComposite.pixel(x: sampleX, y: sampleY)
        if tol > 0 {
          let dstX = max(0, min(w - 1, Int(floor(sx))))
          let dstY = max(0, min(h - 1, Int(floor(sy))))
          let cur = destSurface.pixel(x: dstX, y: dstY)
          let diff = (abs(sampled.r - cur.r) + abs(sampled.g - cur.g) + abs(sampled.b - cur.b)) / 3.0
          if diff < tol { continue }
        }
        let dir = nextUnit() * 2.0 * .pi
        let subSteps = max(1, Int(ceil(strokeLen / max(1.0, dabRadius * 0.6))))
        var cx = sx, cy = sy, theta = dir
        for _ in 0..<subSteps {
          paintDab(cx: cx, cy: cy, r: dabRadius, color: sampled)
          theta += (nextUnit() - 0.5) * curlStrength
          cx += cos(theta) * (strokeLen / Double(subSteps))
          cy += sin(theta) * (strokeLen / Double(subSteps))
        }
      }
    }

    var next = targetDocument
    next.layers[idx].content = .raster(destSurface)
    return next
  }

  private static func compositePixel(src: Pixel, dst: Pixel, opacity: Float, mode: BlendMode, linearHDR: Bool = false) -> Pixel {
    let a = min(1, max(0, src.a * opacity))
    guard a > 1e-6 else { return dst }
    let blended: Pixel
    if linearHDR && mode == .normal {
      blended = src
    } else {
      blended = Pixel(
        mode.channel(dst.r, src.r),
        mode.channel(dst.g, src.g),
        mode.channel(dst.b, src.b),
        src.a)
    }
    let outA = a + dst.a * (1 - a)
    guard outA > 1e-6 else { return .clear }
    let r = (blended.r * a + dst.r * dst.a * (1 - a)) / outA
    let g = (blended.g * a + dst.g * dst.a * (1 - a)) / outA
    let b = (blended.b * a + dst.b * dst.a * (1 - a)) / outA
    return Pixel(r, g, b, outA)
  }
}

// MARK: - 8. Type Mask Orientation & Selection Combiner

public enum TypeMaskOrientation: String, Codable, CaseIterable, Sendable {
  case horizontal = "Horizontal Type Mask"
  case vertical = "Vertical Type Mask"
}

public enum TypeMaskSelectionCombiner {
  /// Combines a newly rasterized glyph `SelectionMask` into `document.selection` / `selectionMask` using `mode`.
  public static func apply(
    mask glyphMask: SelectionMask,
    to document: CraftDocument,
    mode: SelectionMode
  ) throws -> CraftDocument {
    try document.validate()
    let w = document.width, h = document.height
    var out = try Surface(width: w, height: h, depth: .u8, fill: .clear)
    var minX = w, minY = h, maxX = -1, maxY = -1

    for y in 0..<h {
      for x in 0..<w {
        let existing = document.selection == nil ? Float(0) : document.selectionCoverage(x: x, y: y)
        let incoming = glyphMask.coverage(x: x, y: y)
        let combined: Float
        switch mode {
        case .replace: combined = incoming
        case .add: combined = min(1, existing + incoming)
        case .subtract: combined = max(0, existing - incoming)
        case .intersect: combined = min(existing, incoming)
        }
        if combined > 0.001 {
          minX = min(minX, x); minY = min(minY, y)
          maxX = max(maxX, x); maxY = max(maxY, y)
          out.setPixel(x: x, y: y, Pixel(1, 1, 1, combined))
        }
      }
    }

    var next = document
    if maxX >= minX && maxY >= minY {
      next.selection = IntRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
      next.selectionMask = try SelectionMask(coverage: out)
    } else {
      next.selection = nil
      next.selectionMask = nil
    }
    return next
  }
}

// MARK: - 9. Rotate View Math

public enum ViewRotationMath {
  /// Normalizes any angle into (-180, 180].
  public static func normalize(_ degrees: Double) -> Double {
    guard degrees.isFinite else { return 0 }
    var a = degrees.truncatingRemainder(dividingBy: 360.0)
    if a > 180.0 { a -= 360.0 }
    if a <= -180.0 { a += 360.0 }
    return abs(a) < 1e-6 ? 0 : a
  }

  /// Snaps an angle to the nearest multiple of `step` degrees (default 15° for Shift-drag).
  public static func snapped(_ degrees: Double, step: Double = 15.0) -> Double {
    guard step > 0 else { return normalize(degrees) }
    return normalize((degrees / step).rounded() * step)
  }

  /// Rotates a point around `center` by `degrees` clockwise in flipped view coordinates.
  public static func rotate(_ point: PathPoint, around center: PathPoint, degrees: Double) -> PathPoint {
    let rad = degrees * .pi / 180.0
    let c = cos(rad), s = sin(rad)
    let dx = point.x - center.x
    let dy = point.y - center.y
    return PathPoint(center.x + dx * c - dy * s, center.y + dx * s + dy * c)
  }
}
