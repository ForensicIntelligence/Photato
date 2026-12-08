import Foundation

/// Clean-room Float32 interoperability kernels matching PhotoCraft's `photocraft-algo`
/// for uncached `.pcraft` Smart Filter stacks after authoring-cache invalidation.
/// Native Photato filter engines remain completely untouched.
enum OriginalFilterRendering {
  struct Rect: Equatable {
    var x0: Int, y0: Int, x1: Int, y1: Int
    var width: Int { max(0, x1 - x0) }
    var height: Int { max(0, y1 - y0) }
    var isEmpty: Bool { x1 <= x0 || y1 <= y0 }
    init(x0: Int, y0: Int, x1: Int, y1: Int) { self.x0 = x0; self.y0 = y0; self.x1 = x1; self.y1 = y1 }
    init(_ r: IntRect) { self.x0 = r.x; self.y0 = r.y; self.x1 = r.x + r.width; self.y1 = r.y + r.height }
    var intRect: IntRect { IntRect(x: x0, y: y0, width: width, height: height) }
    func contains(_ x: Int, _ y: Int) -> Bool { x >= x0 && x < x1 && y >= y0 && y < y1 }
    func inflate(_ r: Int) -> Rect { Rect(x0: x0 - r, y0: y0 - r, x1: x1 + r, y1: y1 + r) }
    func intersect(_ other: Rect) -> Rect {
      let ax0 = max(x0, other.x0), ay0 = max(y0, other.y0)
      let ax1 = min(x1, other.x1), ay1 = min(y1, other.y1)
      return ax0 < ax1 && ay0 < ay1 ? Rect(x0: ax0, y0: ay0, x1: ax1, y1: ay1) : Rect(x0: 0, y0: 0, x1: 0, y1: 0)
    }
    func union(_ other: Rect) -> Rect {
      if isEmpty { return other }
      if other.isEmpty { return self }
      return Rect(x0: min(x0, other.x0), y0: min(y0, other.y0), x1: max(x1, other.x1), y1: max(y1, other.y1))
    }
  }

  enum Edge { case transparent, repeatEdge, wrap }
  enum Halo: Equatable { case radius(Int), bounds }

  struct Image {
    let rect: Rect
    let data: [Float] // RGBA interleaved (ch = 4)
    var w: Int { rect.width }
    var h: Int { rect.height }

    @inline(__always)
    func idx(_ x: Int, _ y: Int) -> Int {
      ((y - rect.y0) * w + (x - rect.x0)) * 4
    }

    @inline(__always)
    func get(_ x: Int, _ y: Int, _ c: Int) -> Float {
      rect.contains(x, y) ? data[idx(x, y) + c] : 0
    }

    @inline(__always)
    func getEdge(_ x: Int, _ y: Int, _ c: Int, edge: Edge, area: Rect) -> Float {
      if area.contains(x, y) { return get(x, y, c) }
      switch edge {
      case .transparent: return 0
      case .repeatEdge:
        return get(min(area.x1 - 1, max(area.x0, x)), min(area.y1 - 1, max(area.y0, y)), c)
      case .wrap:
        let aw = max(1, area.width), ah = max(1, area.height)
        return get(area.x0 + remEuclid(x - area.x0, aw), area.y0 + remEuclid(y - area.y0, ah), c)
      }
    }

    func sample(_ x: Float, _ y: Float, edge: Edge, area: Rect) -> (Float, Float, Float, Float) {
      let fx = x - 0.5, fy = y - 0.5
      let fx0 = floorf(fx), fy0 = floorf(fy)
      let ax = fx - fx0, ay = fy - fy0
      let x0 = Int(fx0), y0 = Int(fy0)
      var o0: Float = 0, o1: Float = 0, o2: Float = 0, accA: Float = 0
      let taps: [(Int, Int, Float)] = [
        (0, 0, (1 - ax) * (1 - ay)),
        (1, 0, ax * (1 - ay)),
        (0, 1, (1 - ax) * ay),
        (1, 1, ax * ay),
      ]
      for (dx, dy, wgt) in taps {
        if wgt <= 0 { continue }
        let a = getEdge(x0 + dx, y0 + dy, 3, edge: edge, area: area)
        o0 += getEdge(x0 + dx, y0 + dy, 0, edge: edge, area: area) * a * wgt
        o1 += getEdge(x0 + dx, y0 + dy, 1, edge: edge, area: area) * a * wgt
        o2 += getEdge(x0 + dx, y0 + dy, 2, edge: edge, area: area) * a * wgt
        accA += a * wgt
      }
      if accA > 0 {
        o0 /= accA; o1 /= accA; o2 /= accA
      }
      return (o0, o1, o2, accA)
    }

    func crop(_ out: Rect) -> [Float] {
      var v = [Float]()
      v.reserveCapacity(out.width * out.height * 4)
      for y in out.y0..<out.y1 {
        for x in out.x0..<out.x1 {
          v.append(get(x, y, 0))
          v.append(get(x, y, 1))
          v.append(get(x, y, 2))
          v.append(get(x, y, 3))
        }
      }
      return v
    }

    static func read(_ surface: Surface, origin: (Int, Int), rect: Rect) -> Image {
      let w = rect.width, h = rect.height
      var data = [Float](repeating: 0, count: w * h * 4)
      let ox = origin.0, oy = origin.1
      let f32 = surface.depth == .f32
      for y in rect.y0..<rect.y1 {
        let sy = y - oy
        guard sy >= 0 && sy < surface.height else { continue }
        let row = (y - rect.y0) * w
        for x in rect.x0..<rect.x1 {
          let sx = x - ox
          guard sx >= 0 && sx < surface.width else { continue }
          let p = f32 ? surface.linearPixel(x: sx, y: sy) : surface.pixel(x: sx, y: sy)
          let o = (row + (x - rect.x0)) * 4
          data[o] = p.r; data[o + 1] = p.g; data[o + 2] = p.b; data[o + 3] = p.a
        }
      }
      return Image(rect: rect, data: data)
    }

    static func readClamped(_ surface: Surface, origin: (Int, Int), rect: Rect, extent: Rect) -> Image {
      let inner = rect.intersect(extent)
      if inner.isEmpty || inner == rect { return read(surface, origin: origin, rect: rect) }
      let src = read(surface, origin: origin, rect: inner)
      let w = rect.width, h = rect.height
      var data = [Float](repeating: 0, count: w * h * 4)
      for y in rect.y0..<rect.y1 {
        let sy = min(inner.y1 - 1, max(inner.y0, y))
        let row = (y - rect.y0) * w
        for x in rect.x0..<rect.x1 {
          let sx = min(inner.x1 - 1, max(inner.x0, x))
          let si = src.idx(sx, sy)
          let di = (row + (x - rect.x0)) * 4
          data[di] = src.data[si]
          data[di + 1] = src.data[si + 1]
          data[di + 2] = src.data[si + 2]
          data[di + 3] = src.data[si + 3]
        }
      }
      return Image(rect: rect, data: data)
    }
  }

  // MARK: - Math helpers (strict Rust f32 / i32 semantics)

  static let rustPi = Float(bitPattern: 0x4049_0fdb)       // std::f32::consts::PI
  static let rustTau = Float(bitPattern: 0x40c9_0fdb)      // std::f32::consts::TAU
  static let rustFracPi2 = Float(bitPattern: 0x3fc9_0fdb)  // std::f32::consts::FRAC_PI_2
  static let rustFracPi4 = Float(bitPattern: 0x3f49_0fdb)  // std::f32::consts::FRAC_PI_4

  @inline(__always) static func clamp(_ v: Float, _ lo: Float, _ hi: Float) -> Float { min(hi, max(lo, v)) }
  @inline(__always) static func toRadians(_ deg: Float) -> Float { deg * (rustPi / 180.0) }
  @inline(__always) static func signum(_ x: Float) -> Float { x.sign == .minus ? -1 : 1 }

  @inline(__always) static func remEuclid(_ a: Int, _ b: Int) -> Int {
    let r = a % b
    return r < 0 ? r + abs(b) : r
  }

  @inline(__always) static func divEuclid(_ a: Int, _ b: Int) -> Int {
    let q = a / b
    let r = a % b
    if r < 0 { return b > 0 ? q - 1 : q + 1 }
    return q
  }

  @inline(__always) static func remEuclid(_ x: Float, _ rhs: Float) -> Float {
    let r = x.truncatingRemainder(dividingBy: rhs)
    return r < 0 ? r + abs(rhs) : r
  }

  @inline(__always) static func smoothstep(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
    if e1 <= e0 { return x >= e1 ? 1 : 0 }
    let t = clamp((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)
  }

  @inline(__always) static func hash01(_ x: Int, _ y: Int, _ c: UInt32, _ seed: UInt32) -> Float {
    var h = (UInt32(truncatingIfNeeded: x) &* 0x8da6_b343)
      ^ (UInt32(truncatingIfNeeded: y) &* 0xd816_3841)
      ^ (c &* 0xcb1a_b31f)
      ^ (seed &* 0x9e37_79b9)
    h ^= h >> 16
    h = h &* 0x7feb_352d
    h ^= h >> 15
    h = h &* 0x846c_a68b
    h ^= h >> 16
    return Float(h >> 8) / 16_777_216.0
  }

  @inline(__always) static func cellPoint(_ cx: Int, _ cy: Int, _ cell: Float, _ seed: UInt32, _ origin: (Float, Float)) -> (Float, Float) {
    (origin.0 + (Float(cx) + 0.1 + 0.8 * hash01(cx, cy, 11, seed)) * cell,
     origin.1 + (Float(cy) + 0.1 + 0.8 * hash01(cx, cy, 12, seed)) * cell)
  }

  @inline(__always) static func luma(_ r: Float, _ g: Float, _ b: Float) -> Float {
    0.299 * r + 0.587 * g + 0.114 * b
  }

  static func edgeOf(_ edge: DistortionSettings.Edge) -> Edge {
    switch edge {
    case .repeatEdge: return .repeatEdge
    case .transparent: return .transparent
    case .wrapAround: return .wrap
    }
  }

  // MARK: - Support & Halo

  static func supports(_ filter: RasterFilter) -> Bool {
    switch filter.kind {
    case .blur, .blurMore, .gaussianBlur, .boxBlur, .motionBlur,
      .smartBlur, .despeckle, .median, .dustAndScratches,
      .addNoise, .reduceNoise, .unsharpMask, .sharpenEdges, .smartSharpen, .highPass,
      .twirl, .pinch, .spherize, .wave, .ripple, .polarCoordinates, .shear, .zigzag,
      .mosaic, .colorHalftone, .pointillize, .tiles:
      return true
    case .lensBlur:
      guard let s = filter.lensBlur else { return false }
      return s.depthSource == .none || s.depthSource == .transparency
    case .blurGallery:
      guard let s = filter.gallery, s.enabled.count == 1,
        s.lightBokeh == 0, s.noiseAmount == 0, s.strobeStrength == 0
      else { return false }
      if s.enabled[0] == .path { return s.paths.allSatisfy { !$0.curved } }
      return true
    case .filterGallery:
      guard let s = filter.artistic else { return false }
      return s.effects.filter(\.visible).allSatisfy { $0.texture == nil }
    default:
      return false
    }
  }

  private static func halo(of filter: RasterFilter) -> Halo {
    func g(_ sigma: Float) -> Halo { .radius(Int(ceilf(max(0, sigma) * 3.0)) + 1) }
    func r(_ v: Float) -> Halo { .radius(Int(ceilf(max(0, v))) + 1) }
    switch filter.kind {
    case .blur: return g(0.6)
    case .blurMore: return g(1.4)
    case .gaussianBlur, .highPass, .unsharpMask: return g(Float(filter.radius))
    case .sharpenEdges: return g(0.8)
    case .smartSharpen: return g(Float(filter.sharpen?.radius ?? 1))
    case .boxBlur: return r(Float(filter.radius))
    case .motionBlur: return .radius(Int(ceilf(abs(Float(filter.distance)) / 2.0)) + 2)
    case .despeckle: return r(2.0)
    case .smartBlur: return r(Float(filter.classicDetail?.radius ?? 3))
    case .lensBlur: return r(Float(filter.lensBlur?.radius ?? 15))
    case .median, .dustAndScratches: return r(Float(filter.classicDetail?.radius ?? 1))
    case .addNoise: return .radius(0)
    case .reduceNoise: return r(34.0)
    case .mosaic: return r(max(1.0, Float(filter.cellSize)))
    case .colorHalftone: return r(Float(filter.pixelate?.maxRadius ?? 8) * 3.0)
    case .pointillize: return r(max(1.0, Float(filter.pixelate?.cellSize ?? 5)) * 2.0)
    case .tiles, .twirl, .pinch, .spherize, .wave, .ripple, .polarCoordinates, .shear, .zigzag:
      return .bounds
    case .blurGallery:
      let s = filter.gallery!
      switch s.enabled[0] {
      case .spin: return .bounds
      case .tiltShift:
        let blur = Float(s.tiltShift.first?.blur ?? 0)
        return r(3.0 * sigmaOf(blur) + 2.0)
      case .iris:
        let blur = s.iris.map { Float($0.blur) }.reduce(0, max)
        return r(3.0 * sigmaOf(blur) + 2.0)
      case .field:
        let blur = s.field.map { Float($0.blur) }.reduce(0, max)
        return r(3.0 * sigmaOf(blur) + 2.0)
      case .path:
        let speed = s.paths.map { abs(Float($0.speed)) }.reduce(0, max)
        return r(speed / 2.0 + 1.0)
      }
    case .filterGallery:
      let effects = filter.artistic!.effects.filter(\.visible)
      return .radius(galleryReach(effects))
    default:
      return .radius(0)
    }
  }

  // MARK: - Top-level driver matching `algo::apply_in` + `apply_tiled_with`

  static func apply(_ filter: RasterFilter, to source: Surface, extentBounds: IntRect, canvas: IntRect) throws -> Surface? {
    guard supports(filter) else { return nil }
    let extent = Rect(extentBounds)
    let ctxBounds = Rect(canvas)
    let h = halo(of: filter)
    let content: Rect
    if let matched = try source.matchingBounds({ !$0.hasSameBits(as: .clear) }) {
      content = Rect(x0: matched.x + extent.x0, y0: matched.y + extent.y0,
        x1: matched.x + matched.width + extent.x0, y1: matched.y + matched.height + extent.y0)
    } else {
      content = Rect(x0: 0, y0: 0, x1: 0, y1: 0)
    }
    let rawArea: Rect
    switch h {
    case .bounds:
      rawArea = ctxBounds
    case .radius(let rad):
      rawArea = content.isEmpty ? Rect(x0: 0, y0: 0, x1: 0, y1: 0) : content.inflate(rad)
    }
    let area = rawArea.intersect(extent)
    if area.isEmpty { return source }

    let tileSize: Int
    switch h {
    case .radius(let rad):
      tileSize = min(2048, max(256, ((2 * rad + 63) / 64) * 64))
    case .bounds:
      tileSize = 256
    }

    let origin = (extent.x0, extent.y0)
    let shared: Image?
    if h == .bounds {
      let readRect = ctxBounds.union(area)
      guard readRect.width <= WarpRaster.maximumPixels / max(1, readRect.height) else { return nil }
      shared = Image.read(source, origin: origin, rect: readRect)
    } else {
      shared = nil
    }

    var result = source
    let f32 = result.depth == .f32
    var ty = area.y0
    while ty < area.y1 {
      var tx = area.x0
      while tx < area.x1 {
        try Task.checkCancellation()
        let tile = Rect(x0: tx, y0: ty, x1: min(tx + tileSize, area.x1), y1: min(ty + tileSize, area.y1))
        let src: Image
        if let s = shared {
          src = s
        } else if case .radius(let rad) = h {
          let win = tile.inflate(rad)
          guard win.width <= WarpRaster.maximumPixels / max(1, win.height) else { return nil }
          src = Image.readClamped(source, origin: origin, rect: win, extent: extent)
        } else {
          let readRect = ctxBounds.union(area)
          src = Image.read(source, origin: origin, rect: readRect)
        }
        guard let pixels = try runKernel(filter, src: src, out: tile, bounds: ctxBounds) else { return nil }
        let tw = tile.width
        for y in tile.y0..<tile.y1 {
          let dy = y - extent.y0
          let row = (y - tile.y0) * tw
          for x in tile.x0..<tile.x1 {
            let o = (row + (x - tile.x0)) * 4
            let px = Pixel(pixels[o], pixels[o + 1], pixels[o + 2], pixels[o + 3])
            if f32 { result.setLinearPixel(x: x - extent.x0, y: dy, px) }
            else { result.setPixel(x: x - extent.x0, y: dy, px) }
          }
        }
        tx += tileSize
      }
      ty += tileSize
    }
    return result
  }

  private static func runKernel(_ filter: RasterFilter, src: Image, out: Rect, bounds: Rect) throws -> [Float]? {
    switch filter.kind {
    case .blur:
      return gaussian(src, out, radius: 0.6)
    case .blurMore:
      return gaussian(src, out, radius: 1.4)
    case .gaussianBlur:
      return gaussian(src, out, radius: Float(filter.radius))
    case .boxBlur:
      return boxed(src, out, radius: Float(filter.radius))
    case .motionBlur:
      return motion(src, out, angle: Float(filter.angle), distance: Float(filter.distance))
    case .despeckle:
      return surfaceBlur(src, out, radius: 2.0, threshold: 12.0)
    case .smartBlur:
      let s = filter.classicDetail!
      return smartBlur(src, out, radius: Float(s.radius), threshold: Float(s.threshold), quality: s.quality, mode: s.mode)
    case .lensBlur:
      return lensBlur(src, out, settings: filter.lensBlur!)
    case .median:
      return median(src, out, radius: Float(filter.classicDetail!.radius), threshold: nil)
    case .dustAndScratches:
      let s = filter.classicDetail!
      return median(src, out, radius: Float(s.radius), threshold: Float(s.threshold))
    case .addNoise:
      return addNoise(src, out, amount: Float(filter.amount), dist: filter.distribution, mono: filter.monochromatic, seed: filter.seed)
    case .reduceNoise:
      return reduceNoise(src, out, settings: filter.denoise!)
    case .unsharpMask:
      return unsharp(src, out, amount: Float(filter.amount), radius: Float(filter.radius), threshold: Float(filter.threshold))
    case .sharpenEdges:
      return unsharp(src, out, amount: 100.0, radius: 0.8, threshold: 6.0)
    case .smartSharpen:
      let s = filter.sharpen!
      return smartSharpen(src, out, amount: Float(s.amount), radius: Float(s.radius), reduceNoise: Float(s.reduceNoise))
    case .highPass:
      return highPass(src, out, radius: Float(filter.radius))
    case .blurGallery:
      return blurGallery(src, out, bounds: bounds, settings: filter.gallery!)
    case .twirl:
      return twirl(src, out, bounds: bounds, angle: Float(filter.distortion!.angle))
    case .pinch:
      return pinch(src, out, bounds: bounds, amount: Float(filter.distortion!.amount))
    case .spherize:
      let s = filter.distortion!
      return spherize(src, out, bounds: bounds, amount: Float(s.amount), mode: s.sphereMode)
    case .wave:
      return wave(src, out, bounds: bounds, settings: filter.distortion!)
    case .ripple:
      let s = filter.distortion!
      return ripple(src, out, bounds: bounds, amount: Float(s.amount), size: s.rippleSize)
    case .polarCoordinates:
      return polar(src, out, bounds: bounds, mode: filter.distortion!.polarMode)
    case .shear:
      let s = filter.distortion!
      return shear(src, out, bounds: bounds, points: s.points, edge: edgeOf(s.edge))
    case .zigzag:
      let s = filter.distortion!
      return zigzag(src, out, bounds: bounds, amount: Float(s.amount), ridges: Float(s.ridges), style: s.zigzagStyle)
    case .mosaic:
      return mosaic(src, out, bounds: bounds, cell: Float(filter.cellSize))
    case .colorHalftone:
      let s = filter.pixelate!
      return colorHalftone(src, out, bounds: bounds, maxRadius: Float(s.maxRadius), angles: s.angles.map(Float.init))
    case .pointillize:
      let s = filter.pixelate!
      return pointillize(src, out, bounds: bounds, cellSize: Float(s.cellSize), seed: s.seed, background: s.background)
    case .tiles:
      return tiles(src, out, bounds: bounds, settings: filter.stylize!)
    case .filterGallery:
      return try artisticGallery(src, out, bounds: bounds, effects: filter.artistic!.effects.filter(\.visible))
    default:
      return nil
    }
  }

  // MARK: - Shared buffer helpers (`image.rs`, `fxutil.rs`)

  private static func premultiply(_ data: inout [Float]) {
    var i = 0
    while i < data.count {
      let a = data[i + 3]
      data[i] *= a; data[i + 1] *= a; data[i + 2] *= a
      i += 4
    }
  }

  private static func unpremultiply(_ data: inout [Float]) {
    var i = 0
    while i < data.count {
      let a = data[i + 3]
      if a > 1e-7 {
        data[i] /= a; data[i + 1] /= a; data[i + 2] /= a
      } else {
        data[i] = 0; data[i + 1] = 0; data[i + 2] = 0
      }
      i += 4
    }
  }

  private static func premulWindow(_ src: Image, _ win: Rect) -> [Float] {
    var v = [Float]()
    v.reserveCapacity(win.width * win.height * 4)
    for y in win.y0..<win.y1 {
      for x in win.x0..<win.x1 {
        let a = src.get(x, y, 3)
        v.append(src.get(x, y, 0) * a)
        v.append(src.get(x, y, 1) * a)
        v.append(src.get(x, y, 2) * a)
        v.append(a)
      }
    }
    return v
  }

  private static func boxRowsN(_ buf: inout [Float], w: Int, h: Int, n: Int, r: Int) {
    if r == 0 || w == 0 { return }
    let norm = 1.0 / Double(2 * r + 1)
    var scratch = [Float](repeating: 0, count: w * n)
    for y in 0..<h {
      let rowBase = y * w * n
      for i in 0..<(w * n) { scratch[i] = buf[rowBase + i] }
      for c in 0..<n {
        @inline(__always) func at(_ x: Int) -> Double {
          Double(scratch[min(w - 1, max(0, x)) * n + c])
        }
        var acc: Double = 0
        for x in (-r)...r { acc += at(x) }
        for x in 0..<w {
          buf[rowBase + x * n + c] = Float(acc * norm)
          acc += at(x + r + 1) - at(x - r)
        }
      }
    }
  }

  private static func boxColsN(_ buf: inout [Float], w: Int, h: Int, n: Int, r: Int) {
    if r == 0 || h == 0 { return }
    let norm = 1.0 / Double(2 * r + 1)
    var scratch = [Float](repeating: 0, count: h * n)
    for x in 0..<w {
      for y in 0..<h {
        let s = (y * w + x) * n
        let d = y * n
        for c in 0..<n { scratch[d + c] = buf[s + c] }
      }
      for c in 0..<n {
        @inline(__always) func at(_ y: Int) -> Double {
          Double(scratch[min(h - 1, max(0, y)) * n + c])
        }
        var acc: Double = 0
        for y in (-r)...r { acc += at(y) }
        for y in 0..<h {
          buf[(y * w + x) * n + c] = Float(acc * norm)
          acc += at(y + r + 1) - at(y - r)
        }
      }
    }
  }

  private static func boxBlurN(_ buf: inout [Float], w: Int, h: Int, n: Int, r: Int) {
    boxRowsN(&buf, w: w, h: h, n: n, r: r)
    boxColsN(&buf, w: w, h: h, n: n, r: r)
  }

  private static func gaussBoxRadii(_ sigma: Float) -> [Int] {
    let nf: Float = 3.0
    let wIdeal = sqrtf(12.0 * sigma * sigma / nf + 1.0)
    var wl = Int(floorf(wIdeal))
    if wl % 2 == 0 { wl -= 1 }
    wl = max(1, wl)
    let wu = wl + 2
    let wlf = Float(wl)
    let mIdeal = (12.0 * sigma * sigma - nf * Float(wl * wl) - 4.0 * nf * wlf - 3.0 * nf) / (-4.0 * wlf - 4.0)
    let m = Int(clamp(roundf(mIdeal), 0, nf))
    return (0..<3).map { $0 < m ? (wl - 1) / 2 : (wu - 1) / 2 }
  }

  private static func gaussBlurN(_ buf: inout [Float], w: Int, h: Int, n: Int, sigma: Float) {
    if sigma < 0.3 { return }
    let rs = gaussBoxRadii(sigma)
    for r in rs { boxRowsN(&buf, w: w, h: h, n: n, r: r) }
    for r in rs { boxColsN(&buf, w: w, h: h, n: n, r: r) }
  }

  private static func addSamplePremul(_ src: Image, _ x: Float, _ y: Float, clip: Rect, acc: inout (Float, Float, Float, Float)) {
    let fx = clamp(x - 0.5, Float(clip.x0), Float(clip.x1 - 1))
    let fy = clamp(y - 0.5, Float(clip.y0), Float(clip.y1 - 1))
    let x0 = Int(floorf(fx)), y0 = Int(floorf(fy))
    let x1 = min(clip.x1 - 1, x0 + 1), y1 = min(clip.y1 - 1, y0 + 1)
    let ax = fx - Float(x0), ay = fy - Float(y0)
    let taps: [(Int, Int, Float)] = [
      (x0, y0, (1 - ax) * (1 - ay)),
      (x1, y0, ax * (1 - ay)),
      (x0, y1, (1 - ax) * ay),
      (x1, y1, ax * ay),
    ]
    for (xx, yy, k) in taps {
      if k <= 0 { continue }
      let i = src.idx(xx, yy)
      let a = src.data[i + 3] * k
      acc.0 += src.data[i] * a
      acc.1 += src.data[i + 1] * a
      acc.2 += src.data[i + 2] * a
      acc.3 += a
    }
  }

  // MARK: - Blur (`blur.rs`)

  private static func gaussianKernel(_ sigma: Float) -> [Float] {
    if sigma < 0.05 { return [1.0] }
    let r = Int(ceilf(sigma * 3.0))
    var k = [Float]()
    k.reserveCapacity(2 * r + 1)
    var s: Float = 0
    for i in (-r)...r {
      let v = expf(-Float(i * i) / (2.0 * sigma * sigma))
      k.append(v)
      s += v
    }
    return k.map { $0 / s }
  }

  private static func convSep(_ src: Image, _ out: Rect, kx: [Float], ky: [Float]) -> [Float] {
    let rx = kx.count / 2, ry = ky.count / 2
    let ow = out.width, oh = out.height
    let th = oh + 2 * ry
    let win = Rect(x0: out.x0 - rx, y0: out.y0 - ry, x1: out.x1 + rx, y1: out.y1 + ry)
    let ww = win.width
    var p = [Float](repeating: 0, count: ww * win.height * 4)
    for y in win.y0..<win.y1 {
      for x in win.x0..<win.x1 {
        let o = ((y - win.y0) * ww + (x - win.x0)) * 4
        p[o] = src.get(x, y, 0); p[o + 1] = src.get(x, y, 1)
        p[o + 2] = src.get(x, y, 2); p[o + 3] = src.get(x, y, 3)
      }
    }
    premultiply(&p)
    var tmp = [Float](repeating: 0, count: ow * th * 4)
    for ty in 0..<th {
      let rowOff = ty * ww * 4
      let dstOff = ty * ow * 4
      for ox in 0..<ow {
        var d0: Float = 0, d1: Float = 0, d2: Float = 0, d3: Float = 0
        for (i, kv) in kx.enumerated() {
          let s = rowOff + (ox + i) * 4
          d0 += p[s] * kv; d1 += p[s + 1] * kv; d2 += p[s + 2] * kv; d3 += p[s + 3] * kv
        }
        let d = dstOff + ox * 4
        tmp[d] = d0; tmp[d + 1] = d1; tmp[d + 2] = d2; tmp[d + 3] = d3
      }
    }
    var res = [Float](repeating: 0, count: ow * oh * 4)
    for oy in 0..<oh {
      let dRow = oy * ow * 4
      for (i, kv) in ky.enumerated() {
        let sRow = (oy + i) * ow * 4
        for j in 0..<(ow * 4) { res[dRow + j] += tmp[sRow + j] * kv }
      }
    }
    unpremultiply(&res)
    return res
  }

  private static func boxRowsF32(_ buf: inout [Float], w: Int, h: Int, r: Int) {
    if r == 0 || w == 0 { return }
    let norm: Float = 1.0 / Float(2 * r + 1)
    let pad = r + 1
    var rowSrc = [Float](repeating: 0, count: (w + 2 * pad) * 4)
    for y in 0..<h {
      let base = y * w * 4
      for p in 0..<pad {
        for c in 0..<4 { rowSrc[p * 4 + c] = buf[base + c] }
      }
      for x in 0..<w {
        for c in 0..<4 { rowSrc[(pad + x) * 4 + c] = buf[base + x * 4 + c] }
      }
      for p in 0..<pad {
        for c in 0..<4 { rowSrc[(pad + w + p) * 4 + c] = buf[base + (w - 1) * 4 + c] }
      }
      var a0: Float = 0, a1: Float = 0, a2: Float = 0, a3: Float = 0
      for i in 0...(2 * r) {
        let o = (pad - r + i) * 4
        a0 += rowSrc[o]; a1 += rowSrc[o + 1]; a2 += rowSrc[o + 2]; a3 += rowSrc[o + 3]
      }
      for x in 0..<w {
        let add = (x + pad + r + 1) * 4, sub = (x + pad - r) * 4
        let d = base + x * 4
        buf[d] = a0 * norm; buf[d + 1] = a1 * norm; buf[d + 2] = a2 * norm; buf[d + 3] = a3 * norm
        a0 += rowSrc[add] - rowSrc[sub]
        a1 += rowSrc[add + 1] - rowSrc[sub + 1]
        a2 += rowSrc[add + 2] - rowSrc[sub + 2]
        a3 += rowSrc[add + 3] - rowSrc[sub + 3]
      }
    }
  }

  private static func transpose4(_ buf: [Float], w: Int, h: Int) -> [Float] {
    var out = [Float](repeating: 0, count: buf.count)
    for y in 0..<h {
      for x in 0..<w {
        let s = (y * w + x) * 4, d = (x * h + y) * 4
        out[d] = buf[s]; out[d + 1] = buf[s + 1]; out[d + 2] = buf[s + 2]; out[d + 3] = buf[s + 3]
      }
    }
    return out
  }

  private static func boxPasses(_ src: Image, _ out: Rect, boxes: [Int]) -> [Float] {
    let margin = boxes.reduce(0) { $0 + ($1 - 1) / 2 } + 1
    let win = Rect(x0: out.x0 - margin, y0: out.y0 - margin, x1: out.x1 + margin, y1: out.y1 + margin)
    let ww = win.width, wh = win.height
    var p = [Float](repeating: 0, count: ww * wh * 4)
    for yy in 0..<wh {
      let y = win.y0 + yy
      for xx in 0..<ww {
        let x = win.x0 + xx
        let o = (yy * ww + xx) * 4
        p[o] = src.get(x, y, 0); p[o + 1] = src.get(x, y, 1)
        p[o + 2] = src.get(x, y, 2); p[o + 3] = src.get(x, y, 3)
      }
    }
    premultiply(&p)
    for w in boxes { boxRowsF32(&p, w: ww, h: wh, r: (w - 1) / 2) }
    var t = transpose4(p, w: ww, h: wh)
    for w in boxes { boxRowsF32(&t, w: wh, h: ww, r: (w - 1) / 2) }
    let p2 = transpose4(t, w: wh, h: ww)
    let ow = out.width, oh = out.height
    var res = [Float](repeating: 0, count: ow * oh * 4)
    for y in 0..<oh {
      let s = ((y + margin) * ww + margin) * 4
      let d = y * ow * 4
      for j in 0..<(ow * 4) { res[d + j] = p2[s + j] }
    }
    unpremultiply(&res)
    return res
  }

  private static func gaussian(_ src: Image, _ out: Rect, radius: Float) -> [Float] {
    if radius <= 4.0 {
      let k = gaussianKernel(radius)
      return convSep(src, out, kx: k, ky: k)
    }
    let nf: Float = 3.0
    let wIdeal = sqrtf(12.0 * radius * radius / nf + 1.0)
    var wl = Int(floorf(wIdeal))
    if wl % 2 == 0 { wl -= 1 }
    wl = max(1, wl)
    let wu = wl + 2
    let wlf = Float(wl)
    let mIdeal = (12.0 * radius * radius - nf * Float(wl * wl) - 4.0 * nf * wlf - 3.0 * nf) / (-4.0 * wlf - 4.0)
    let m = Int(clamp(roundf(mIdeal), 0, nf))
    let boxes = (0..<3).map { $0 < m ? wl : wu }
    return boxPasses(src, out, boxes: boxes)
  }

  private static func boxed(_ src: Image, _ out: Rect, radius: Float) -> [Float] {
    let r = Int(roundf(max(0, radius)))
    if r <= 4 {
      let k = [Float](repeating: 1.0 / Float(2 * r + 1), count: 2 * r + 1)
      return convSep(src, out, kx: k, ky: k)
    }
    return boxPasses(src, out, boxes: [2 * r + 1])
  }

  private static func motion(_ src: Image, _ out: Rect, angle: Float, distance: Float) -> [Float] {
    let d = abs(distance)
    if d < 0.5 { return src.crop(out) }
    let rad = toRadians(angle)
    let s = sinf(rad), c = cosf(rad)
    let steps = Int(ceilf(d))
    var res = [Float]()
    res.reserveCapacity(out.width * out.height * 4)
    let invN: Float = 1.0 / Float(max(1, steps + 1))
    for y in out.y0..<out.y1 {
      for x in out.x0..<out.x1 {
        let cx = Float(x) + 0.5, cy = Float(y) + 0.5
        var a0: Float = 0, a1: Float = 0, a2: Float = 0, a3: Float = 0
        for i in 0...steps {
          let t = Float(i) / Float(steps) - 0.5
          let (r, g, b, al) = src.sample(cx + c * d * t, cy - s * d * t, edge: .transparent, area: src.rect)
          a0 += r * al; a1 += g * al; a2 += b * al; a3 += al
        }
        a0 *= invN; a1 *= invN; a2 *= invN; a3 *= invN
        if a3 > 1e-7 { a0 /= a3; a1 /= a3; a2 /= a3 } else { a0 = 0; a1 = 0; a2 = 0 }
        res.append(a0); res.append(a1); res.append(a2); res.append(a3)
      }
    }
    return res
  }

  private static func surfaceBlur(_ src: Image, _ out: Rect, radius: Float, threshold: Float) -> [Float] {
    let r = Int(roundf(max(0, radius)))
    let t = (max(1.0, threshold) / 255.0) * 2.5
    let reach = min(255, Int(ceilf(t * 255.0)))
    let side = 2 * r + 1
    if side * side > 2 * reach + 1 + 4 * side, let fast = surface8Bit(src, out, r: r, t: t, reach: reach) {
      return fast
    }
    var res = [Float]()
    res.reserveCapacity(out.width * out.height * 4)
    for y in out.y0..<out.y1 {
      for x in out.x0..<out.x1 {
        let pi = src.idx(x, y)
        for c in 0..<3 {
          let v0 = src.data[pi + c]
          var acc: Float = 0, wsum: Float = 0
          for yy in (y - r)...(y + r) {
            for xx in (x - r)...(x + r) {
              if src.get(xx, yy, 3) <= 0 { continue }
              let v = src.get(xx, yy, c)
              let w = max(0, 1.0 - abs(v - v0) / t)
              acc += v * w
              wsum += w
            }
          }
          res.append(wsum > 0 ? acc / wsum : v0)
        }
        res.append(src.data[pi + 3])
      }
    }
    return res
  }

  private static func surface8Bit(_ src: Image, _ out: Rect, r: Int, t: Float, reach: Int) -> [Float]? {
    let win = out.inflate(r)
    let ww = win.width, wh = win.height
    let skip: UInt16 = 256
    var lv = [UInt16](repeating: 0, count: ww * wh * 3)
    for y in win.y0..<win.y1 {
      for x in win.x0..<win.x1 {
        let i = ((y - win.y0) * ww + (x - win.x0)) * 3
        let isSkip = src.get(x, y, 3) <= 0
        for c in 0..<3 {
          let v = src.get(x, y, c)
          let k = roundf(v * 255.0)
          if !(k >= 0 && k <= 255) || (k / 255.0).bitPattern != v.bitPattern { return nil }
          lv[i + c] = isSkip ? skip : UInt16(k)
        }
      }
    }
    let ow = out.width, oh = out.height
    let side = 2 * r + 1
    var res = [Float](repeating: 0, count: ow * oh * 4)
    var hist = [UInt32](repeating: 0, count: 257)
    for oy in 0..<oh {
      for c in 0..<3 {
        for j in 0..<257 { hist[j] = 0 }
        for wx in 0..<side {
          for wy in oy..<(oy + side) { hist[Int(lv[(wy * ww + wx) * 3 + c])] += 1 }
        }
        for ox in 0..<ow {
          let v0 = src.data[src.idx(out.x0 + ox, out.y0 + oy) + c]
          let k0 = Int(roundf(v0 * 255.0))
          var acc: Double = 0, wsum: Double = 0
          let lo = max(0, k0 - reach), hi = min(255, k0 + reach)
          for k in lo...hi {
            let cnt = hist[k]
            if cnt == 0 { continue }
            let v = Float(k) / 255.0
            let w = max(0, 1.0 - abs(v - v0) / t)
            acc += Double(v * w) * Double(cnt)
            wsum += Double(w) * Double(cnt)
          }
          res[(oy * ow + ox) * 4 + c] = wsum > 0 ? Float(acc / wsum) : v0
          if ox + 1 < ow {
            for wy in oy..<(oy + side) { hist[Int(lv[(wy * ww + ox) * 3 + c])] -= 1 }
            for wy in oy..<(oy + side) { hist[Int(lv[(wy * ww + ox + side) * 3 + c])] += 1 }
          }
        }
      }
      for ox in 0..<ow {
        res[(oy * ow + ox) * 4 + 3] = src.data[src.idx(out.x0 + ox, out.y0 + oy) + 3]
      }
    }
    return res
  }

  // MARK: - Smart Blur & Lens Blur (`blur2.rs`)

  private struct Spans {
    let rows: [(Int, Int, Int)]
    let count: Double

    static func make(r: Float, inside: (Float, Float) -> Bool) -> Spans {
      if r < 0.5 { return Spans(rows: [(0, 0, 0)], count: 1.0) }
      let ri = Int(ceilf(max(0, r)))
      var rows: [(Int, Int, Int)] = []
      var count: Double = 0
      for dy in (-ri)...ri {
        var run: Int? = nil
        for dx in (-ri)...(ri + 1) {
          let hit = dx <= ri && inside(Float(dx) / r, Float(dy) / r)
          if hit && run == nil { run = dx }
          else if !hit, let s = run {
            rows.append((dy, s, dx - 1))
            count += Double(dx - s)
            run = nil
          }
        }
      }
      if rows.isEmpty { return Spans(rows: [(0, 0, 0)], count: 1.0) }
      return Spans(rows: rows, count: count)
    }
  }

  private struct Prefix4 {
    let w: Int, h: Int
    let data: [Double]

    init(p: [Float], w: Int, h: Int) {
      self.w = w; self.h = h
      var d = [Double](repeating: 0, count: (w + 1) * h * 4)
      for y in 0..<h {
        let sRow = y * w * 4
        let dRow = y * (w + 1) * 4
        for x in 0..<w {
          for c in 0..<4 {
            d[dRow + (x + 1) * 4 + c] = d[dRow + x * 4 + c] + Double(p[sRow + x * 4 + c])
          }
        }
      }
      self.data = d
    }

    func mean(_ spans: Spans, _ x: Int, _ y: Int) -> (Double, Double, Double, Double) {
      var a0: Double = 0, a1: Double = 0, a2: Double = 0, a3: Double = 0
      let stride = (w + 1) * 4
      for (dy, a, b) in spans.rows {
        let yy = y + dy
        if yy < 0 || yy >= h { continue }
        let x0 = min(w, max(0, x + a))
        let x1 = min(w, max(0, x + b + 1))
        let row = yy * stride
        let hi = row + x1 * 4, lo = row + x0 * 4
        a0 += data[hi] - data[lo]
        a1 += data[hi + 1] - data[lo + 1]
        a2 += data[hi + 2] - data[lo + 2]
        a3 += data[hi + 3] - data[lo + 3]
      }
      return (a0 / spans.count, a1 / spans.count, a2 / spans.count, a3 / spans.count)
    }
  }

  private static func polygonRadius(_ theta: Float, _ n: UInt32, _ rot: Float) -> Float {
    let seg = rustTau / Float(n)
    let a = remEuclid(theta - rot, seg) - seg / 2.0
    return cosf(rustPi / Float(n)) / cosf(a)
  }

  private static func smartBlur(_ src: Image, _ out: Rect, radius: Float, threshold: Float,
    quality: ClassicDetailSettings.Quality, mode: ClassicDetailSettings.Mode) -> [Float] {
    let r = clamp(radius, 0.1, 100.0)
    let t = clamp(threshold, 0.1, 100.0) / 255.0
    let ri = Int(ceilf(r))
    let target = quality == .low ? 4 : quality == .medium ? 7 : 12
    let strideVal = max(1, (ri + target - 1) / target)
    var offs: [(Int, Int)] = []
    var dy = -ri
    while dy <= ri {
      var dx = -ri
      while dx <= ri {
        if Float(dx * dx + dy * dy) <= r * r + 0.5 { offs.append((dx, dy)) }
        dx += strideVal
      }
      dy += strideVal
    }
    var res = src.crop(out)
    let ow = out.width
    for i in 0..<(ow * out.height) {
      let x = out.x0 + i % ow, y = out.y0 + i / ow
      let o = i * 4
      let m0 = res[o], m1 = res[o + 1], m2 = res[o + 2]
      if mode != .normal {
        var edge = false
        for (dx, dy) in [(1, 0), (0, 1), (-1, 0), (0, -1)] {
          if abs(src.get(x + dx, y + dy, 0) - m0) > t
            || abs(src.get(x + dx, y + dy, 1) - m1) > t
            || abs(src.get(x + dx, y + dy, 2) - m2) > t {
            edge = true; break
          }
        }
        if edge {
          res[o] = 1; res[o + 1] = 1; res[o + 2] = 1
        } else if mode == .edgeOnly {
          res[o] = 0; res[o + 1] = 0; res[o + 2] = 0
        }
        continue
      }
      var a0: Float = 0, a1: Float = 0, a2: Float = 0, a3: Float = 0, wsum: Float = 0
      for (dx, dy) in offs {
        let q0 = src.get(x + dx, y + dy, 0)
        let q1 = src.get(x + dx, y + dy, 1)
        let q2 = src.get(x + dx, y + dy, 2)
        if abs(q0 - m0) > t || abs(q1 - m1) > t || abs(q2 - m2) > t { continue }
        let qa = src.get(x + dx, y + dy, 3)
        a0 += q0 * qa; a1 += q1 * qa; a2 += q2 * qa; a3 += qa
        wsum += 1
      }
      if wsum > 0 {
        var r0 = a0 / wsum, r1 = a1 / wsum, r2 = a2 / wsum
        let ra = a3 / wsum
        if ra > 1e-7 { r0 /= ra; r1 /= ra; r2 /= ra } else { r0 = 0; r1 = 0; r2 = 0 }
        res[o] = r0; res[o + 1] = r1; res[o + 2] = r2; res[o + 3] = ra
      }
    }
    return res
  }

  private static func lensBlur(_ src: Image, _ out: Rect, settings s: LensBlurSettings) -> [Float] {
    let win = src.rect
    let ww = win.width, wh = win.height
    let rmax = clamp(Float(s.radius), 0, 100)
    let blades = UInt32(min(8, max(3, s.blades)))
    let curv = clamp(Float(s.bladeCurvature), 0, 100) / 100.0
    let rot = toRadians(Float(s.rotation))
    let lensLevels = 8
    let levels: [Spans] = (0...lensLevels).map { k in
      Spans.make(r: rmax * Float(k) / Float(lensLevels)) { u, v in
        let rho = sqrtf(u * u + v * v)
        let pr = polygonRadius(atan2f(v, u), blades, rot - rustFracPi2)
        return rho <= pr + (1.0 - pr) * curv
      }
    }
    var p = premulWindow(src, win)
    let boost = clamp(Float(s.brightness), 0, 100) / 100.0 * 4.0
    if boost > 0 {
      let th = clamp(Float(s.threshold), 0, 255) / 255.0
      var i = 0
      while i < p.count {
        let a = p[i + 3]
        if a > 0 {
          let l = luma(p[i] / a, p[i + 1] / a, p[i + 2] / a)
          let k = 1.0 + boost * smoothstep(th, th + 0.02, l)
          p[i] *= k; p[i + 1] *= k; p[i + 2] *= k
        }
        i += 4
      }
    }
    let pre = Prefix4(p: p, w: ww, h: wh)
    let focal = clamp(Float(s.focalDistance), 0, 255) / 255.0
    let amount = clamp(Float(s.noiseAmount), 0, 100) / 100.0 * 0.25
    let tau: Float = rustTau
    var res = [Float]()
    res.reserveCapacity(out.width * out.height * 4)
    for y in out.y0..<out.y1 {
      for x in out.x0..<out.x1 {
        let wx = x - win.x0, wy = y - win.y0
        let level: Float
        if s.depthSource == .transparency {
          let rawD = src.get(x, y, 3)
          let d = s.invert ? 1.0 - rawD : rawD
          level = min(Float(lensLevels), abs(d - focal) * Float(lensLevels))
        } else {
          level = Float(lensLevels)
        }
        let lo = Int(floorf(level))
        let frac = level - Float(lo)
        var acc = pre.mean(levels[lo], wx, wy)
        if frac > 1e-4 && lo < lensLevels {
          let acc2 = pre.mean(levels[lo + 1], wx, wy)
          let fd = Double(frac)
          acc.0 += (acc2.0 - acc.0) * fd
          acc.1 += (acc2.1 - acc.1) * fd
          acc.2 += (acc2.2 - acc.2) * fd
          acc.3 += (acc2.3 - acc.3) * fd
        }
        var p0 = Float(acc.0), p1 = Float(acc.1), p2 = Float(acc.2), p3 = Float(acc.3)
        if p3 > 1e-7 { p0 /= p3; p1 /= p3; p2 /= p3 } else { p0 = 0; p1 = 0; p2 = 0 }
        if amount > 0 && p3 > 0 {
          func delta(_ ch: UInt32) -> Float {
            switch s.distribution {
            case .uniform:
              return (hash01(x, y, ch + 200, s.seed) - 0.5) * 2.0 * amount
            case .gaussian:
              let u1 = max(1e-7, hash01(x, y, ch * 2 + 301, s.seed))
              let u2 = hash01(x, y, ch * 2 + 302, s.seed)
              return sqrtf(-2.0 * logf(u1)) * cosf(tau * u2) * amount * 0.5
            }
          }
          p0 += delta(0)
          p1 += delta(s.monochromatic ? 0 : 1)
          p2 += delta(s.monochromatic ? 0 : 2)
        }
        res.append(p0); res.append(p1); res.append(p2); res.append(p3)
      }
    }
    return res
  }

  // MARK: - Sharpen & High Pass (`sharpen.rs`)

  private static func withBlur(_ src: Image, _ out: Rect, radius: Float, _ f: (Float, Float) -> Float) -> [Float] {
    let k = gaussianKernel(radius)
    let blurred = convSep(src, out, kx: k, ky: k)
    var res = src.crop(out)
    var i = 0
    while i < res.count {
      if res[i + 3] > 0 {
        res[i] = f(res[i], blurred[i])
        res[i + 1] = f(res[i + 1], blurred[i + 1])
        res[i + 2] = f(res[i + 2], blurred[i + 2])
      }
      i += 4
    }
    return res
  }

  private static func unsharp(_ src: Image, _ out: Rect, amount: Float, radius: Float, threshold: Float) -> [Float] {
    let k = amount / 100.0
    let t = threshold / 255.0
    return withBlur(src, out, radius: radius) { o, b in
      let d = o - b
      return abs(d) + 1e-6 >= t ? o + k * d : o
    }
  }

  private static func smartSharpen(_ src: Image, _ out: Rect, amount: Float, radius: Float, reduceNoise: Float) -> [Float] {
    let k = amount / 100.0
    let nr = clamp(reduceNoise / 100.0, 0, 1)
    return withBlur(src, out, radius: radius) { o, b in
      let d = o - b
      let keep = 1.0 - nr * expf(-(abs(d) * 40.0))
      return o + k * d * keep
    }
  }

  private static func highPass(_ src: Image, _ out: Rect, radius: Float) -> [Float] {
    withBlur(src, out, radius: radius) { o, b in 0.5 + (o - b) }
  }

  // MARK: - Noise & Median (`noise.rs`)

  private static func addNoise(_ src: Image, _ out: Rect, amount: Float,
    dist: RasterFilter.Distribution, mono: Bool, seed: UInt32) -> [Float] {
    let a = max(0, amount) / 100.0 * 0.5
    var res = src.crop(out)
    let ow = out.width
    let tau: Float = rustTau
    for i in 0..<(ow * out.height) {
      let o = i * 4
      if res[o + 3] <= 0 { continue }
      let x = out.x0 + i % ow, y = out.y0 + i / ow
      for c in 0..<3 {
        let ch: UInt32 = mono ? 0 : UInt32(c)
        let v: Float
        switch dist {
        case .uniform:
          v = (hash01(x, y, ch, seed) - 0.5) * 2.0 * a
        case .gaussian:
          let u1 = max(1e-7, hash01(x, y, ch * 2 + 101, seed))
          let u2 = hash01(x, y, ch * 2 + 102, seed)
          v = sqrtf(-2.0 * logf(u1)) * cosf(tau * u2) * a * 0.5
        }
        res[o + c] += v
      }
    }
    return res
  }

  private static func median(_ src: Image, _ out: Rect, radius: Float, threshold: Float?) -> [Float] {
    let r = Int(roundf(max(0, radius)))
    if r == 0 { return src.crop(out) }
    var offs: [(Int, Int)] = []
    for dy in (-r)...r {
      for dx in (-r)...r {
        if dx * dx + dy * dy <= r * r + r { offs.append((dx, dy)) }
      }
    }
    let t = threshold.map { $0 / 255.0 }
    let mid = offs.count / 2
    var vals = [Float](repeating: 0, count: offs.count)
    var res = [Float]()
    res.reserveCapacity(out.width * out.height * 4)
    for y in out.y0..<out.y1 {
      for x in out.x0..<out.x1 {
        for c in 0..<4 {
          for (idx, (dx, dy)) in offs.enumerated() { vals[idx] = src.get(x + dx, y + dy, c) }
          vals.sort()
          let m = vals[mid]
          let o = src.get(x, y, c)
          if let t, abs(o - m) <= t { res.append(o) } else { res.append(m) }
        }
      }
    }
    return res
  }

  // MARK: - Reduce Noise (`denoise.rs`)

  private static func guided(_ g: [Float], _ p: [Float], w: Int, h: Int, r: Int, eps: Float) -> [Float] {
    let len = w * h
    var m = [Float](repeating: 0, count: len * 4)
    for i in 0..<len {
      let gv = g[i], pv = p[i]
      m[i * 4] = gv; m[i * 4 + 1] = pv; m[i * 4 + 2] = gv * gv; m[i * 4 + 3] = gv * pv
    }
    boxBlurN(&m, w: w, h: h, n: 4, r: r)
    var ab = [Float](repeating: 0, count: len * 2)
    for i in 0..<len {
      let mg = m[i * 4], mp = m[i * 4 + 1], mgg = m[i * 4 + 2], mgp = m[i * 4 + 3]
      let variance = max(0, mgg - mg * mg)
      let a = (mgp - mg * mp) / (variance + eps)
      ab[i * 2] = a; ab[i * 2 + 1] = mp - a * mg
    }
    boxBlurN(&ab, w: w, h: h, n: 2, r: r)
    return (0..<len).map { ab[$0 * 2] * g[$0] + ab[$0 * 2 + 1] }
  }

  private static func reduceNoise(_ src: Image, _ out: Rect, settings spec: ReduceNoiseSettings) -> [Float] {
    let win = src.rect
    let ww = win.width, wh = win.height
    let len = ww * wh
    let s = clamp(Float(spec.strength), 0, 10) / 10.0
    let col = clamp(Float(spec.reduceColorNoise), 0, 100) / 100.0
    let sh = clamp(Float(spec.sharpenDetails), 0, 100) / 100.0
    if (s <= 0 && col <= 0 && sh <= 0 && !spec.removeJpegArtifact) || len == 0 {
      return src.crop(out)
    }
    var yv = [Float](repeating: 0, count: len)
    var c1 = [Float](repeating: 0, count: len)
    var c2 = [Float](repeating: 0, count: len)
    for i in 0..<len {
      let x = win.x0 + i % ww, y = win.y0 + i / ww
      let r = src.get(x, y, 0), g = src.get(x, y, 1), b = src.get(x, y, 2)
      let l = 0.299 * r + 0.587 * g + 0.114 * b
      yv[i] = l; c1[i] = b - l; c2[i] = r - l
    }
    if spec.removeJpegArtifact && wh >= 3 && ww >= 3 {
      let orig = yv
      for yy in 1..<(wh - 1) {
        for xx in 1..<(ww - 1) {
          let dx = remEuclid(win.x0 + xx, 8), dy = remEuclid(win.y0 + yy, 8)
          if dx == 0 || dx == 7 || dy == 0 || dy == 7 {
            var a: Float = 0
            for j in 0..<3 {
              for k in 0..<3 { a += orig[(yy + j - 1) * ww + xx + k - 1] }
            }
            yv[yy * ww + xx] = 0.5 * orig[yy * ww + xx] + 0.5 * a / 9.0
          }
        }
      }
    }
    if s > 0 {
      let r = min(5, Int(roundf(1.0 + clamp(Float(spec.strength), 0, 10) * 0.4)))
      let keep = clamp(Float(spec.preserveDetails), 0, 100) / 100.0
      let base = 0.004 + 0.05 * s
      let eps = base * base * (1.05 - keep)
      let d = guided(yv, yv, w: ww, h: wh, r: r, eps: eps)
      let k = sqrtf(s)
      for i in 0..<len { yv[i] += (d[i] - yv[i]) * k }
    }
    if col > 0 {
      let r = min(9, Int(roundf(1.0 + col * 8.0)))
      let base = 0.01 + 0.05 * col
      let eps = base * base
      let d1 = guided(yv, c1, w: ww, h: wh, r: r, eps: eps)
      for i in 0..<len { c1[i] += (d1[i] - c1[i]) * col }
      let d2 = guided(yv, c2, w: ww, h: wh, r: r, eps: eps)
      for i in 0..<len { c2[i] += (d2[i] - c2[i]) * col }
    }
    if sh > 0 {
      var bl = yv
      gaussBlurN(&bl, w: ww, h: wh, n: 1, sigma: 1.0)
      for i in 0..<len { yv[i] += (yv[i] - bl[i]) * sh * 1.2 }
    }
    var res = src.crop(out)
    let ow = out.width
    for i in 0..<(ow * out.height) {
      let x = out.x0 + i % ow, y = out.y0 + i / ow
      let k = (y - win.y0) * ww + (x - win.x0)
      let l = yv[k]
      let b = c1[k] + l, r = c2[k] + l
      let g = (l - 0.299 * r - 0.114 * b) / 0.587
      let o = i * 4
      res[o] = r; res[o + 1] = g; res[o + 2] = b
    }
    return res
  }

  // MARK: - Blur Gallery (`gallery.rs`)

  private static func sigmaOf(_ blur: Float) -> Float { clamp(blur, 0, 500) * 0.6 }
  private static func shortSide(_ b: Rect) -> Float { max(1.0, Float(min(b.width, b.height))) }

  private static func variableBlur(_ src: Image, _ out: Rect, smax: Float, sigma: (Float, Float) -> Float) -> [Float] {
    if smax < 0.3 { return src.crop(out) }
    let win = src.rect
    let ww = win.width, wh = win.height
    let ow = out.width, oh = out.height
    let levels = 6
    var lv: [Float] = [0.0]
    for k in 0..<levels { lv.append(smax / powf(2.0, Float(levels - 1 - k))) }
    var sig = [Float](repeating: 0, count: ow * oh)
    for i in 0..<(ow * oh) {
      let x = out.x0 + i % ow, y = out.y0 + i / ow
      sig[i] = clamp(sigma(Float(x) + 0.5, Float(y) + 0.5), 0, smax)
    }
    func weight(_ k: Int, _ s: Float) -> Float {
      let c = lv[k]
      if k > 0 && s >= lv[k - 1] && s <= c {
        return (s - lv[k - 1]) / max(1e-6, c - lv[k - 1])
      } else if k + 1 < lv.count && s >= c && s <= lv[k + 1] {
        return (lv[k + 1] - s) / max(1e-6, lv[k + 1] - c)
      } else if k + 1 == lv.count && s >= c {
        return 1.0
      }
      return 0.0
    }
    let p = premulWindow(src, win)
    var acc = [Float](repeating: 0, count: ow * oh * 4)
    var buf = [Float]()
    for (k, lvk) in lv.enumerated() {
      var any = false
      for s in sig { if weight(k, s) > 0 { any = true; break } }
      if !any { continue }
      let level: [Float]
      if k == 0 {
        level = p
      } else {
        buf = p
        gaussBlurN(&buf, w: ww, h: wh, n: 4, sigma: lvk)
        level = buf
      }
      for i in 0..<(ow * oh) {
        let wk = weight(k, sig[i])
        if wk <= 0 { continue }
        let x = out.x0 + i % ow, y = out.y0 + i / ow
        let o = ((y - win.y0) * ww + (x - win.x0)) * 4
        let d = i * 4
        acc[d] += level[o] * wk
        acc[d + 1] += level[o + 1] * wk
        acc[d + 2] += level[o + 2] * wk
        acc[d + 3] += level[o + 3] * wk
      }
    }
    unpremultiply(&acc)
    return acc
  }

  private static func pinDistance(_ x: Float, _ y: Float, _ b: Rect,
    px: Float, py: Float, rx: Float, ry: Float, angle: Float, m: Float) -> (Float, Float, Float) {
    let ss = shortSide(b)
    let cx = Float(b.x0) + px * Float(b.width), cy = Float(b.y0) + py * Float(b.height)
    let rad = toRadians(angle)
    let s = sinf(rad), c = cosf(rad)
    let dx = x - cx, dy = y - cy
    let u0 = dx * c + dy * s, v0 = -dx * s + dy * c
    let u = u0 / (max(1e-3, rx) * ss), v = v0 / (max(1e-3, ry) * ss)
    let e = abs(m - 2.0) < 1e-3
      ? sqrtf(u * u + v * v)
      : powf(powf(abs(u), m) + powf(abs(v), m), 1.0 / m)
    return (e, u, v)
  }

  private static func blurGallery(_ src: Image, _ out: Rect, bounds b: Rect, settings s: BlurGallerySettings) -> [Float] {
    switch s.enabled[0] {
    case .tiltShift:
      guard let pin = s.tiltShift.first else { return src.crop(out) }
      let ss = shortSide(b)
      let cx = Float(b.x0) + Float(pin.x) * Float(b.width)
      let cy = Float(b.y0) + Float(pin.y) * Float(b.height)
      let rad = toRadians(Float(pin.angle))
      let nx = sinf(rad), ny = cosf(rad)
      let smax = sigmaOf(Float(pin.blur))
      let f0 = max(0, Float(pin.focus))
      let f1 = f0 + max(1e-3, Float(pin.transition))
      return variableBlur(src, out, smax: smax) { x, y in
        let d = abs((x - cx) * nx + (y - cy) * ny) / ss
        return smax * smoothstep(f0, f1, d)
      }
    case .iris:
      let pins = s.iris
      if pins.isEmpty { return src.crop(out) }
      let smax = pins.map { sigmaOf(Float($0.blur)) }.reduce(0, max)
      return variableBlur(src, out, smax: smax) { x, y in
        var best = Float.greatestFiniteMagnitude
        for p in pins {
          let m = 2.0 + clamp(Float(p.roundness), 0, 100) / 100.0 * 6.0
          let (e, _, _) = pinDistance(x, y, b, px: Float(p.x), py: Float(p.y),
            rx: Float(p.radiusX), ry: Float(p.radiusY), angle: Float(p.angle), m: m)
          let val = sigmaOf(Float(p.blur)) * smoothstep(clamp(Float(p.feather), 0, 0.999), 1.0, e)
          if val < best { best = val }
        }
        return best
      }
    case .field:
      let pins = s.field
      if pins.isEmpty { return src.crop(out) }
      let smax = pins.map { sigmaOf(Float($0.blur)) }.reduce(0, max)
      let pts = pins.map { (Float(b.x0) + Float($0.x) * Float(b.width), Float(b.y0) + Float($0.y) * Float(b.height), sigmaOf(Float($0.blur))) }
      return variableBlur(src, out, smax: smax) { x, y in
        var ws: Float = 0, sv: Float = 0
        for (px, py, sg) in pts {
          let dx = x - px, dy = y - py
          let w = 1.0 / (dx * dx + dy * dy + 1.0)
          ws += w; sv += w * sg
        }
        return sv / ws
      }
    case .spin:
      let pins = s.spin
      let ss = shortSide(b)
      var res = src.crop(out)
      let clip = b.intersect(src.rect)
      if clip.isEmpty { return res }
      let ow = out.width
      for i in 0..<(ow * out.height) {
        let x = out.x0 + i % ow, y = out.y0 + i / ow
        let fx = Float(x) + 0.5, fy = Float(y) + 0.5
        for p in pins {
          let rx = Float(p.radiusX), ry = Float(p.radiusY)
          let (e, u, v) = pinDistance(fx, fy, b, px: Float(p.x), py: Float(p.y), rx: rx, ry: ry, angle: Float(p.angle), m: 2.0)
          if e >= 1.0 { continue }
          let theta = toRadians(clamp(Float(p.blurAngle), 0, 360))
          let rpx = e * max(rx, ry) * ss
          let m = min(64, max(2, Int(ceilf(theta * rpx / 2.0))))
          let cx = Float(b.x0) + Float(p.x) * Float(b.width)
          let cy = Float(b.y0) + Float(p.y) * Float(b.height)
          let arad = toRadians(Float(p.angle))
          let sa = sinf(arad), ca = cosf(arad)
          var acc: (Float, Float, Float, Float) = (0, 0, 0, 0)
          for j in 0..<m {
            let phi = theta * (Float(j) / Float(m - 1) - 0.5)
            let sp = sinf(phi), cp = cosf(phi)
            let ru = u * cp - v * sp, rv = u * sp + v * cp
            let lu = ru * rx * ss, lv = rv * ry * ss
            let sx = cx + lu * ca - lv * sa, sy = cy + lu * sa + lv * ca
            addSamplePremul(src, sx, sy, clip: clip, acc: &acc)
          }
          let mf = Float(m)
          acc.0 /= mf; acc.1 /= mf; acc.2 /= mf; acc.3 /= mf
          if acc.3 > 1e-7 { acc.0 /= acc.3; acc.1 /= acc.3; acc.2 /= acc.3 }
          else { acc.0 = 0; acc.1 = 0; acc.2 = 0 }
          let k = 1.0 - smoothstep(0.85, 1.0, e)
          let o = i * 4
          res[o] += (acc.0 - res[o]) * k
          res[o + 1] += (acc.1 - res[o + 1]) * k
          res[o + 2] += (acc.2 - res[o + 2]) * k
          res[o + 3] += (acc.3 - res[o + 3]) * k
          break
        }
      }
      return res
    case .path:
      let bw = Float(b.width), bh = Float(b.height)
      var segs: [(Float, Float, Float, Float, Int, Float, Float)] = []
      for (pi, p) in s.paths.enumerated() {
        let pts = p.points.map { (Float(b.x0) + Float($0.x) * bw, Float(b.y0) + Float($0.y) * bh) }
        guard pts.count >= 2 else { continue }
        var total: Float = 0
        for idx in 0..<(pts.count - 1) { total += hypotf(pts[idx + 1].0 - pts[idx].0, pts[idx + 1].1 - pts[idx].1) }
        total = max(1e-3, total)
        var run: Float = 0
        for idx in 0..<(pts.count - 1) {
          let l = hypotf(pts[idx + 1].0 - pts[idx].0, pts[idx + 1].1 - pts[idx].1)
          segs.append((pts[idx].0, pts[idx].1, pts[idx + 1].0, pts[idx + 1].1, pi, run / total, (run + l) / total))
          run += l
        }
      }
      var res = src.crop(out)
      let clip = b.intersect(src.rect)
      if segs.isEmpty || clip.isEmpty { return res }
      let ow = out.width
      for i in 0..<(ow * out.height) {
        let x = out.x0 + i % ow, y = out.y0 + i / ow
        let fx = Float(x) + 0.5, fy = Float(y) + 0.5
        var dx: Float = 0, dy: Float = 0, len: Float = 0, ws: Float = 0
        for (ax, ay, bx, by, pi, t0, t1) in segs {
          let sx = bx - ax, sy = by - ay
          let l2 = max(1e-6, sx * sx + sy * sy)
          let t = clamp(((fx - ax) * sx + (fy - ay) * sy) / l2, 0, 1)
          let ex = fx - ax - sx * t, ey = fy - ay - sy * t
          let d2 = ex * ex + ey * ey
          let w = 1.0 / (d2 + 1.0)
          let l = sqrtf(l2)
          let path = s.paths[pi]
          let along = t0 + (t1 - t0) * t
          dx += w * sx / l
          dy += w * sy / l
          len += w * abs(Float(path.speed)) * (1.0 - clamp(Float(path.taper), 0, 100) / 100.0 * along)
          ws += w
        }
        let m = sqrtf(dx * dx + dy * dy)
        let avgLen = len / ws
        if m < 1e-6 || avgLen < 0.5 { continue }
        let ux = dx / m, uy = dy / m
        let steps = min(64, max(2, Int(ceilf(avgLen / 1.5)) + 1))
        var acc: (Float, Float, Float, Float) = (0, 0, 0, 0)
        for j in 0..<steps {
          let off = avgLen * (Float(j) / Float(steps - 1) - 0.5)
          addSamplePremul(src, fx + ux * off, fy + uy * off, clip: clip, acc: &acc)
        }
        let sf = Float(steps)
        acc.0 /= sf; acc.1 /= sf; acc.2 /= sf; acc.3 /= sf
        if acc.3 > 1e-7 { acc.0 /= acc.3; acc.1 /= acc.3; acc.2 /= acc.3 }
        else { acc.0 = 0; acc.1 = 0; acc.2 = 0 }
        let o = i * 4
        res[o] = acc.0; res[o + 1] = acc.1; res[o + 2] = acc.2; res[o + 3] = acc.3
      }
      return res
    }
  }

  // MARK: - Distortions (`distort.rs`, `distort2.rs`)

  private static func remap(_ src: Image, _ out: Rect, bounds: Rect, edge: Edge,
    _ f: (Float, Float) -> (Float, Float)) -> [Float] {
    var res = [Float]()
    res.reserveCapacity(out.width * out.height * 4)
    for y in out.y0..<out.y1 {
      for x in out.x0..<out.x1 {
        let (sx, sy) = f(Float(x) + 0.5, Float(y) + 0.5)
        let (r, g, b, a) = src.sample(sx, sy, edge: edge, area: bounds)
        res.append(r); res.append(g); res.append(b); res.append(a)
      }
    }
    return res
  }

  private static func centre(_ b: Rect) -> (Float, Float, Float) {
    let w = Float(b.width), h = Float(b.height)
    return (Float(b.x0) + w / 2.0, Float(b.y0) + h / 2.0, min(w, h) / 2.0)
  }

  private static func twirl(_ src: Image, _ out: Rect, bounds: Rect, angle: Float) -> [Float] {
    let (cx, cy, rr) = centre(bounds)
    let a = toRadians(angle)
    return remap(src, out, bounds: bounds, edge: .repeatEdge) { x, y in
      let dx = x - cx, dy = y - cy
      let r = sqrtf(dx * dx + dy * dy)
      if r >= rr || rr <= 0 { return (x, y) }
      let t = a * (1.0 - r / rr)
      let s = sinf(t), c = cosf(t)
      return (cx + dx * c - dy * s, cy + dx * s + dy * c)
    }
  }

  private static func pinch(_ src: Image, _ out: Rect, bounds: Rect, amount: Float) -> [Float] {
    let (cx, cy, rr) = centre(bounds)
    let a = clamp(amount / 100.0, -1, 1)
    return remap(src, out, bounds: bounds, edge: .repeatEdge) { x, y in
      let dx = x - cx, dy = y - cy
      let r = sqrtf(dx * dx + dy * dy)
      if r >= rr || r <= 0 { return (x, y) }
      let rs = rr * powf(r / rr, 1.0 - a * 0.5)
      return (cx + dx * rs / r, cy + dy * rs / r)
    }
  }

  private static func sphere1D(_ rn: Float, _ a: Float) -> Float {
    let target = a >= 0 ? asinf(rn) * 2.0 / rustPi : sinf(rn * rustFracPi2)
    return rn + abs(a) * (target - rn)
  }

  private static func spherize(_ src: Image, _ out: Rect, bounds b: Rect, amount: Float, mode: DistortionSettings.Sphere) -> [Float] {
    let (cx, cy, rr) = centre(b)
    let hx = Float(b.width) / 2.0, hy = Float(b.height) / 2.0
    let a = clamp(amount / 100.0, -1, 1)
    return remap(src, out, bounds: b, edge: .repeatEdge) { x, y in
      let dx = x - cx, dy = y - cy
      switch mode {
      case .normal:
        let r = sqrtf(dx * dx + dy * dy)
        if r >= rr || r <= 0 { return (x, y) }
        let rs = rr * sphere1D(r / rr, a)
        return (cx + dx * rs / r, cy + dy * rs / r)
      case .horizontalOnly:
        if abs(dx) >= hx { return (x, y) }
        return (cx + signum(dx) * hx * sphere1D(abs(dx) / hx, a), y)
      case .verticalOnly:
        if abs(dy) >= hy { return (x, y) }
        return (x, cy + signum(dy) * hy * sphere1D(abs(dy) / hy, a))
      }
    }
  }

  private static func wave(_ src: Image, _ out: Rect, bounds b: Rect, settings s: DistortionSettings) -> [Float] {
    let n = min(64, max(1, s.generators))
    let tau: Float = rustTau
    let wlMin = Float(s.wavelengthMin), wlMax = Float(s.wavelengthMax)
    let ampMin = Float(s.amplitudeMin), ampMax = Float(s.amplitudeMax)
    func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float { a + max(0, b - a) * t }
    let gens: [(Float, Float, Float, Float)] = (0..<n).map { i in
      let r1 = hash01(i, 1, 7, s.seed), r2 = hash01(i, 2, 7, s.seed)
      let r3 = hash01(i, 3, 7, s.seed), r4 = hash01(i, 4, 7, s.seed)
      return (max(1.0, lerp(wlMin, wlMax, r1)), lerp(ampMin, ampMax, r2), r3 * tau, r4 * tau)
    }
    func waveShape(_ phase: Float) -> Float {
      let p = remEuclid(phase, tau) / tau
      switch s.waveType {
      case .sine: return sinf(phase)
      case .triangle: return 1.0 - 4.0 * abs(p - 0.5)
      case .square: return p < 0.5 ? 1.0 : -1.0
      }
    }
    let nf = Float(n)
    return remap(src, out, bounds: b, edge: edgeOf(s.edge)) { x, y in
      let lx = x - Float(b.x0), ly = y - Float(b.y0)
      var dx: Float = 0, dy: Float = 0
      for (len, amp, p1, p2) in gens {
        dx += amp * waveShape(tau * ly / len + p1)
        dy += amp * waveShape(tau * lx / len + p2)
      }
      return (x + dx / nf, y + dy / nf)
    }
  }

  private static func ripple(_ src: Image, _ out: Rect, bounds b: Rect, amount: Float, size: DistortionSettings.Ripple) -> [Float] {
    let len: Float = size == .small ? 8.0 : size == .large ? 32.0 : 16.0
    let amp = amount / 100.0 * len / 8.0
    let tau: Float = rustTau
    return remap(src, out, bounds: b, edge: .repeatEdge) { x, y in
      let lx = x - Float(b.x0), ly = y - Float(b.y0)
      return (x + amp * sinf(tau * ly / len), y + amp * sinf(tau * lx / len))
    }
  }

  private static func polar(_ src: Image, _ out: Rect, bounds b: Rect, mode: DistortionSettings.Polar) -> [Float] {
    let w = Float(max(1, b.width)), h = Float(max(1, b.height))
    let cx = Float(b.x0) + w / 2.0, cy = Float(b.y0) + h / 2.0
    let rmax = min(w, h) / 2.0
    let tau: Float = rustTau
    return remap(src, out, bounds: b, edge: .transparent) { x, y in
      switch mode {
      case .rectangularToPolar:
        let dx = x - cx, dy = y - cy
        let theta = remEuclid(atan2f(dx, -dy), tau)
        let r = sqrtf(dx * dx + dy * dy)
        return (Float(b.x0) + theta / tau * w, Float(b.y0) + r / rmax * h)
      case .polarToRectangular:
        let theta = (x - Float(b.x0)) / w * tau
        let r = (y - Float(b.y0)) / h * rmax
        return (cx + r * sinf(theta), cy - r * cosf(theta))
      }
    }
  }

  private static func curveAt(_ pts: [(Float, Float)], _ t: Float) -> Float {
    if pts.isEmpty { return 0 }
    if pts.count == 1 { return pts[0].1 }
    if t <= pts[0].0 { return pts[0].1 }
    let last = pts.count - 1
    if t >= pts[last].0 { return pts[last].1 }
    var i = 0
    for k in 0..<last {
      if t >= pts[k].0 && t <= pts[k + 1].0 { i = k; break }
    }
    let p1 = pts[i], p2 = pts[i + 1]
    let p0 = i > 0 ? pts[i - 1] : p1
    let p3 = i + 2 <= last ? pts[i + 2] : p2
    let span = max(1e-6, p2.0 - p1.0)
    let s = (t - p1.0) / span
    let m1 = i > 0 ? (p2.1 - p0.1) / max(1e-6, p2.0 - p0.0) * span : p2.1 - p1.1
    let m2 = i + 2 <= last ? (p3.1 - p1.1) / max(1e-6, p3.0 - p1.0) * span : p2.1 - p1.1
    let s2 = s * s, s3 = s2 * s
    return (2.0 * s3 - 3.0 * s2 + 1.0) * p1.1 + (s3 - 2.0 * s2 + s) * m1
      + (-2.0 * s3 + 3.0 * s2) * p2.1 + (s3 - s2) * m2
  }

  private static func shear(_ src: Image, _ out: Rect, bounds b: Rect, points: [DistortionSettings.Point], edge: Edge) -> [Float] {
    var pts = points.map { (clamp(Float($0.position), 0, 1), clamp(Float($0.offset), -1, 1)) }
    pts.sort { $0.0 < $1.0 }
    var dedup: [(Float, Float)] = []
    for p in pts {
      if let prev = dedup.last, abs(p.0 - prev.0) < 1e-6 { continue }
      dedup.append(p)
    }
    let bw = Float(max(1, b.width)), bh = Float(max(1, b.height))
    let rows: [Float] = (out.y0..<out.y1).map { y in
      curveAt(dedup, (Float(y) + 0.5 - Float(b.y0)) / bh) * bw / 2.0
    }
    return remap(src, out, bounds: b, edge: edge) { x, y in
      let i = min(rows.count - 1, max(0, Int(y - 0.5) - out.y0))
      return (x - rows[i], y)
    }
  }

  @inline(never) private static func separateCosf(_ x: Float) -> Float { cosf(x) }
  @inline(never) private static func separateSinf(_ x: Float) -> Float { sinf(x) }

  private static func zigzag(_ src: Image, _ out: Rect, bounds b: Rect, amount: Float, ridges: Float, style: DistortionSettings.ZigZag) -> [Float] {
    let (cx, cy, rr) = centre(b)
    let a = clamp(amount / 100.0, -1, 1)
    let k = max(0.5, clamp(ridges, 0, 20))
    let tau: Float = rustTau
    return remap(src, out, bounds: b, edge: .repeatEdge) { x, y in
      let dx = x - cx, dy = y - cy
      let r = sqrtf(dx * dx + dy * dy)
      if r >= rr || r <= 0 || a == 0 { return (x, y) }
      let rn = r / rr
      let wv = sinf(tau * k * rn) * (1.0 - rn)
      let radial: Float, angular: Float
      switch style {
      case .outFromCenter: radial = a * wv * rr / (4.0 * k); angular = 0
      case .aroundCenter: radial = 0; angular = a * wv * rustPi / (2.0 * k)
      case .pondRipples: radial = a * wv * rr / (8.0 * k); angular = a * wv * rustPi / (4.0 * k)
      }
      let th = atan2f(dy, dx) + angular
      let rs = max(0, r + radial)
      return (cx + rs * separateCosf(th), cy + rs * separateSinf(th))
    }
  }

  // MARK: - Pixelate & Tiles (`stylize.rs`, `pixelate.rs`, `stylize2.rs`)

  private static func mosaic(_ src: Image, _ out: Rect, bounds b: Rect, cell: Float) -> [Float] {
    let cs = Int(roundf(max(1.0, cell)))
    var res = [Float]()
    res.reserveCapacity(out.width * out.height * 4)
    var cachedKey: (Int, Int)? = nil
    var cachedVal: (Float, Float, Float, Float) = (0, 0, 0, 0)
    for y in out.y0..<out.y1 {
      for x in out.x0..<out.x1 {
        let cx = divEuclid(x - b.x0, cs), cy = divEuclid(y - b.y0, cs)
        if cachedKey == nil || cachedKey! != (cx, cy) {
          let r = Rect(x0: b.x0 + cx * cs, y0: b.y0 + cy * cs,
            x1: b.x0 + (cx + 1) * cs, y1: b.y0 + (cy + 1) * cs).intersect(b)
          var a0: Float = 0, a1: Float = 0, a2: Float = 0, a3: Float = 0, count: Float = 0
          for yy in r.y0..<r.y1 {
            for xx in r.x0..<r.x1 {
              let a = src.get(xx, yy, 3)
              a0 += src.get(xx, yy, 0) * a
              a1 += src.get(xx, yy, 1) * a
              a2 += src.get(xx, yy, 2) * a
              a3 += a
              count += 1
            }
          }
          if count > 0 { a0 /= count; a1 /= count; a2 /= count; a3 /= count }
          if a3 > 1e-7 { a0 /= a3; a1 /= a3; a2 /= a3 } else { a0 = 0; a1 = 0; a2 = 0 }
          cachedKey = (cx, cy); cachedVal = (a0, a1, a2, a3)
        }
        res.append(cachedVal.0); res.append(cachedVal.1); res.append(cachedVal.2); res.append(cachedVal.3)
      }
    }
    return res
  }

  private static func colorHalftone(_ src: Image, _ out: Rect, bounds b: Rect, maxRadius: Float, angles: [Float]) -> [Float] {
    let rmax = max(1.0, maxRadius)
    let cell = rmax * sqrtf(2.0)
    var res = src.crop(out)
    let ox = Float(b.x0), oy = Float(b.y0)
    let rot: [(Float, Float)] = (0..<3).map { c in
      let rad = toRadians(angles[min(c, angles.count - 1)])
      return (sinf(rad), cosf(rad))
    }
    let clip = b.intersect(src.rect)
    if clip.isEmpty { return res }
    let dTap = cell * 0.25
    func value(_ x: Float, _ y: Float, _ c: Int) -> Float {
      var acc: Float = 0
      for (dx, dy) in [(Float(0), Float(0)), (-dTap, -dTap), (dTap, -dTap), (-dTap, dTap), (dTap, dTap)] {
        let ix = min(clip.x1 - 1, max(clip.x0, Int(floorf(x + dx))))
        let iy = min(clip.y1 - 1, max(clip.y0, Int(floorf(y + dy))))
        acc += src.get(ix, iy, c)
      }
      return acc / 5.0
    }
    let ow = out.width
    let touch = rustFracPi4
    let invSqrt2 = Float(1.0) / sqrtf(2.0)
    for i in 0..<(ow * out.height) {
      let x = out.x0 + i % ow, y = out.y0 + i / ow
      let fx = Float(x) + 0.5 - ox, fy = Float(y) + 0.5 - oy
      let o = i * 4
      for c in 0..<3 {
        let (s, co) = rot[c]
        let u = fx * co + fy * s, w2 = -fx * s + fy * co
        let cu = floorf(u / cell), cv = floorf(w2 / cell)
        var cov: Float = 0
        for dj in -1...1 {
          for di in -1...1 {
            let mu = (cu + Float(di) + 0.5) * cell
            let mv = (cv + Float(dj) + 0.5) * cell
            let du = u - mu, dv = w2 - mv
            let d = sqrtf(du * du + dv * dv)
            if d >= rmax + 0.5 { continue }
            let dx = mu * co - mv * s + ox, dy = mu * s + mv * co + oy
            let raw = clamp(value(dx, dy, c), 0, 1)
            let ink = 1.0 - raw
            let r = ink <= touch
              ? cell * sqrtf(ink / rustPi)
              : cell * (0.5 + (ink - touch) / (1.0 - touch) * (invSqrt2 - 0.5))
            cov = max(cov, min(rustPi * r * r, clamp(r - d + 0.5, 0, 1)))
          }
        }
        res[o + c] = 1.0 - cov
      }
    }
    return res
  }

  private static func pointillize(_ src: Image, _ out: Rect, bounds b: Rect, cellSize: Float, seed: UInt32, background bg: Pixel) -> [Float] {
    let cell = max(2.0, cellSize)
    let origin = (Float(b.x0), Float(b.y0))
    var res = src.crop(out)
    let ow = out.width
    for i in 0..<(ow * out.height) {
      let x = out.x0 + i % ow, y = out.y0 + i / ow
      let fx = Float(x) + 0.5, fy = Float(y) + 0.5
      let cx = Int(floorf((fx - origin.0) / cell))
      let cy = Int(floorf((fy - origin.1) / cell))
      var best: (Float, Int, Int, Float, Float)? = nil
      for dy in -1...1 {
        for dx in -1...1 {
          let gx = cx + dx, gy = cy + dy
          let (px0, py0) = cellPoint(gx, gy, cell, seed, origin)
          let rad = cell * (0.45 + 0.35 * hash01(gx, gy, 13, seed))
          let d = sqrtf((px0 - fx) * (px0 - fx) + (py0 - fy) * (py0 - fy))
          let depth = rad - d
          if depth > -0.5, best == nil || depth > best!.0 {
            best = (depth, gx, gy, px0, py0)
          }
        }
      }
      let o = i * 4
      let aOrig = res[o + 3]
      var c0 = bg.r, c1 = bg.g, c2 = bg.b, c3 = max(aOrig, min(1.0, bg.a))
      if let (depth, gx, gy, px0, py0) = best {
        let sx = Int(floorf(px0)), sy = Int(floorf(py0))
        let j = (hash01(gx, gy, 17, seed) - 0.5) * 0.08
        let d0 = clamp(src.get(sx, sy, 0) + j, 0, 1)
        let d1 = clamp(src.get(sx, sy, 1) + j, 0, 1)
        let d2 = clamp(src.get(sx, sy, 2) + j, 0, 1)
        let d3 = src.get(sx, sy, 3)
        let k = clamp(depth + 0.5, 0, 1)
        c0 += (d0 - c0) * k; c1 += (d1 - c1) * k; c2 += (d2 - c2) * k; c3 += (d3 - c3) * k
      }
      res[o] = c0; res[o + 1] = c1; res[o + 2] = c2; res[o + 3] = c3
    }
    return res
  }

  private static func tiles(_ src: Image, _ out: Rect, bounds b: Rect, settings s: StylizeSettings) -> [Float] {
    let cnt = min(99, max(1, Int(s.count)))
    let ts = max(1.0, Float(min(b.width, b.height)) / Float(cnt))
    let m = clamp(Float(s.maxOffset), 0, 99) / 100.0 * ts
    let fg = s.foreground, bg = s.background
    var res = src.crop(out)
    let ow = out.width
    func offset(_ gx: Int, _ gy: Int) -> (Float, Float) {
      ((hash01(gx, gy, 31, s.seed) * 2.0 - 1.0) * m, (hash01(gx, gy, 32, s.seed) * 2.0 - 1.0) * m)
    }
    for i in 0..<(ow * out.height) {
      let x = out.x0 + i % ow, y = out.y0 + i / ow
      if !b.contains(x, y) { continue }
      let fx = Float(x) + 0.5 - Float(b.x0), fy = Float(y) + 0.5 - Float(b.y0)
      let gx = Int(floorf(fx / ts)), gy = Int(floorf(fy / ts))
      var hit: ((Int, Int), Float, Float)? = nil
      for dy in -1...1 {
        for dx in -1...1 {
          let cx = gx + dx, cy = gy + dy
          let (ox, oy) = offset(cx, cy)
          let u = fx - ox - Float(cx) * ts, v = fy - oy - Float(cy) * ts
          if u >= 0 && v >= 0 && u < ts && v < ts
            && Float(cx) * ts < Float(b.width) && Float(cy) * ts < Float(b.height)
            && cx >= 0 && cy >= 0 {
            let order = (cy, cx)
            if hit == nil || order > hit!.0 { hit = (order, ox, oy) }
          }
        }
      }
      let o = i * 4
      if let (_, ox, oy) = hit {
        let sx = min(b.x1 - 1, max(b.x0, Int(floorf(Float(x) + 0.5 - ox))))
        let sy = min(b.y1 - 1, max(b.y0, Int(floorf(Float(y) + 0.5 - oy))))
        res[o] = src.get(sx, sy, 0); res[o + 1] = src.get(sx, sy, 1)
        res[o + 2] = src.get(sx, sy, 2); res[o + 3] = src.get(sx, sy, 3)
      } else {
        switch s.fill {
        case .background:
          res[o] = bg.r; res[o + 1] = bg.g; res[o + 2] = bg.b; res[o + 3] = bg.a
        case .foreground:
          res[o] = fg.r; res[o + 1] = fg.g; res[o + 2] = fg.b; res[o + 3] = fg.a
        case .inverse:
          res[o] = 1.0 - res[o]; res[o + 1] = 1.0 - res[o + 1]; res[o + 2] = 1.0 - res[o + 2]
        case .unaltered:
          break
        }
      }
    }
    return res
  }

  // MARK: - Filter Gallery (`artistic_fx.rs`)

  private static func gsReach(_ sigma: Float) -> Int {
    sigma < 0.3 ? 0 : gaussBoxRadii(sigma).reduce(0, +) + 1
  }

  private static func kuwaharaReach(_ r: Int) -> Int {
    2 * max(1, (r + 1) / 2) + 1
  }

  private static func effectReach(_ e: GalleryEffect) -> Int {
    let g = e.get
    switch e.filter {
    case .coloredPencil: return 2
    case .cutout: return gsReach(0.5 + g("edgeSimplicity") * (1.1 - 0.3 * g("edgeFidelity")))
    case .dryBrush, .fresco: return kuwaharaReach(1 + Int(g("brushSize"))) + gsReach(1.0) + 2
    case .filmGrain, .diffuseGlow, .chalkCharcoal, .reticulation, .grain, .mosaicTiles, .texturizer, .conteCrayon, .craquelure:
      return 0
    case .roughPastels: return Int(g("strokeLength") / 2.0) + 2
    case .neonGlow: return gsReach(abs(g("glowSize")) * 0.6 + 0.5)
    case .paintDaubs:
      let wide = ["wideSharp", "wideBlurry"].contains(e.choice("brushType"))
      let r = Int(max(1.0, g("brushSize") / 2.0 * (wide ? 1.5 : 1.0)))
      return kuwaharaReach(r) + gsReach(1.5) + 1
    case .paletteKnife:
      return kuwaharaReach(Int(max(1.0, g("strokeSize") / 3.0))) + gsReach(g("softness") * 0.5)
    case .plasticWrap: return gsReach(0.5 + g("smoothness") * 0.5 + (15.0 - g("detail")) * 0.2) + 2
    case .posterEdges: return gsReach(0.6 + g("edgeThickness") * 0.6) + 2
    case .smudgeStick: return Int(g("strokeLength") * 1.5) + 2
    case .sponge: return kuwaharaReach(1 + Int(g("brushSize")))
    case .underpainting: return gsReach(0.5 + g("brushSize") * 0.4)
    case .watercolor: return kuwaharaReach(1 + Int((15.0 - g("brushDetail")) / 2.5)) + 2
    case .accentedEdges: return gsReach(0.4 + g("smoothness") * 0.3) + gsReach(g("edgeWidth") * 0.5) + 2
    case .angledStrokes, .crosshatch: return Int(g("strokeLength") / 3.0) + gsReach(1.0) + 2
    case .darkStrokes: return 9
    case .inkOutlines: return Int(g("strokeLength") / 2.0) + 3
    case .spatter: return Int(ceilf(g("sprayRadius"))) + 2
    case .sprayedStrokes: return Int(ceilf(g("sprayRadius"))) + Int(g("strokeLength") / 2.0) + 3
    case .sumiE: return gsReach(g("strokeWidth") * 0.2) + Int(g("strokeWidth") / 2.0) + 2
    case .glass: return Int(ceilf(g("distortion") * 2.0)) + 2
    case .oceanRipple: return Int(ceilf(g("rippleMagnitude") * 0.9)) + 2
    case .basRelief: return gsReach(0.3 + g("smoothness") * 0.5 + (15.0 - g("detail")) * 0.12) + 2
    case .charcoal: return gsReach(1.0) + 2
    case .chrome: return gsReach(1.0 + g("smoothness") * 0.4) + 2
    case .graphicPen: return Int(g("strokeLength") / 2.0) + 2
    case .halftonePattern: return gsReach(0.5 + g("size") * 0.3)
    case .notePaper: return gsReach(1.0) + gsReach(1.2) + 2
    case .photocopy: return gsReach(1.0 + g("detail") * 0.5)
    case .plaster: return gsReach(0.5 + g("smoothness") * 0.8) + gsReach(1.5) + 2
    case .stamp: return gsReach(0.3 + g("smoothness") * 0.3)
    case .tornEdges: return gsReach(1.0)
    case .waterPaper: return 2 * Int(g("fiberLength") / 6.0) + 2
    case .glowingEdges: return gsReach(0.3 + g("smoothness") * 0.25) + gsReach(g("edgeWidth") * 0.4) + 2
    case .patchwork: return Int(ceilf(3.0 + g("squareSize") * 1.5)) + 2
    case .stainedGlass: return Int(ceilf((g("cellSize") * 1.6 + 1.0) * 2.5)) + 2
    }
  }

  private static func galleryReach(_ effects: [GalleryEffect]) -> Int {
    effects.reduce(0) { $0 + effectReach($1) }
  }

  private static func artisticGallery(_ src: Image, _ out: Rect, bounds: Rect, effects: [GalleryEffect]) throws -> [Float] {
    let w = src.w, h = src.h
    if effects.isEmpty || w == 0 || h == 0 { return src.crop(out) }
    var colors = [GalleryMath.V]()
    colors.reserveCapacity(w * h)
    var i = 0
    while i < src.data.count {
      colors.append(GalleryMath.V(src.data[i], src.data[i + 1], src.data[i + 2]))
      i += 4
    }
    let ctx = GalleryMath.Context(ox: src.rect.x0, oy: src.rect.y0, bounds: bounds.intRect, legacyShade: true)
    for effect in effects {
      try Task.checkCancellation()
      switch effect.filter.category {
      case "Artistic": colors = try GalleryMath.artistic(effect, colors, w, h, ctx)
      case "Sketch": colors = try GalleryMath.sketch(effect, colors, w, h, ctx)
      case "Texture": colors = try GalleryMath.textured(effect, colors, w, h, ctx)
      default: colors = try GalleryMath.brushDistort(effect, colors, w, h, ctx)
      }
    }
    var res = src.crop(out)
    let ow = out.width
    for k in 0..<(ow * out.height) {
      let x = out.x0 + k % ow, y = out.y0 + k / ow
      let c = GalleryMath.at(colors, w, h, x, y, ctx)
      let o = k * 4
      res[o] = clamp(c.x, 0, 1); res[o + 1] = clamp(c.y, 0, 1); res[o + 2] = clamp(c.z, 0, 1)
    }
    return res
  }
}
