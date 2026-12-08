import Foundation

/// Interoperability with PhotoCraft's licensed projection, warp, and blur sampler.
/// It operates on editable imported pixels after the authoring cache is invalidated.
enum OriginalSmartRendering {
  static let mediaType = "application/vnd.photocraft.project"

  static func supportsLensBlur(_ layer: Layer, settings: LensBlurSettings, in document: CraftDocument) -> Bool {
    document.sourceMetadata?["pcraft.manifest"] != nil
      && layer.smartObject?.mediaType == mediaType
      && layer.pristineSmartAppearance != nil
      && layer.pristineSmartAppearance?.pixels == nil
      && (settings.depthSource == .none || settings.depthSource == .transparency)
  }

  static func render(_ layer: Layer, in document: CraftDocument) throws -> (pixels: Surface, bounds: IntRect)? {
    guard document.sourceMetadata?["pcraft.manifest"] != nil,
      layer.smartObject?.mediaType == mediaType, layer.importedSmartAppearance != nil,
      case .raster(let pixels) = layer.content, let stack = layer.smartFilters,
      stack.mask == nil, !layer.warpsLinkedPixelMask,
      pixels.width <= WarpRaster.maximumPixels / pixels.height
    else { return nil }
    try stack.validate()
    let stages = stack.enabled ? stack.filters.filter { $0.enabled && $0.opacity > 0 } : []
    guard stages.allSatisfy({ OriginalFilterRendering.supports($0.filter) }) else { return nil }

    guard let projection = try place(pixels, from: layer) else { return nil }
    if stages.isEmpty { return projection }
    let canvas = IntRect(x: 0, y: 0, width: document.width, height: document.height)
    guard let bounds = try? PuppetEngine.union(canvas, projection.bounds) else { return nil }
    var output = try PuppetEngine.reframe(projection.pixels, from: projection.bounds, to: bounds)
    for stage in stages {
      guard let filtered = try OriginalFilterRendering.apply(stage.filter, to: output, extentBounds: bounds, canvas: canvas)
      else { return nil }
      if stage.blendMode == .normal && stage.opacity >= 1 {
        output = filtered
      } else {
        output = try blend(output, over: filtered, mode: stage.blendMode, opacity: min(1, max(0, stage.opacity)), origin: (bounds.x, bounds.y))
      }
    }
    return (output, bounds)
  }

  private static func place(_ pixels: Surface, from layer: Layer) throws -> (pixels: Surface, bounds: IntRect)? {
    let transform = layer.coordinateTransform
    let map: ProjectiveTransform
    if let perspective = layer.sourceProjection {
      map = try perspective.followed(by: transform)
    } else if layer.warp?.isIdentity != false, let position = transform.integralTranslation {
      return (pixels, IntRect(x: position.x, y: position.y, width: pixels.width, height: pixels.height))
    } else {
      map = ProjectiveTransform(transform)
    }
    let original = try map.bounds(width: pixels.width, height: pixels.height)
    if let warp = layer.warp, !warp.isIdentity { return try mesh(pixels, warp: warp, map: map) }

    // The original large reduction uses an additional prefilter before bicubic sampling.
    let cx = Double(pixels.width) * 0.5, cy = Double(pixels.height) * 0.5
    let left = try map.point(cx - 0.5, cy), right = try map.point(cx + 0.5, cy)
    let above = try map.point(cx, cy - 0.5), below = try map.point(cx, cy + 0.5)
    let areaScale = (right.x - left.x) * (below.y - above.y)
      - (right.y - left.y) * (below.x - above.x)
    guard sqrt(abs(areaScale)) >= 0.5 else { return nil }
    let bounds = IntRect(x: original.x - 1, y: original.y - 1, width: original.width + 2, height: original.height + 2)
    guard bounds.width <= Surface.maxDimension, bounds.height <= Surface.maxDimension,
      bounds.width <= WarpRaster.maximumPixels / bounds.height else { return nil }
    let inverse = try map.inverted().pointMapping()
    var output = try Surface(width: bounds.width, height: bounds.height, depth: pixels.depth, colorEncoding: pixels.colorEncoding)
    for y in 0..<bounds.height {
      try Task.checkCancellation()
      for x in 0..<bounds.width {
        guard let point = try? inverse.point(Double(bounds.x + x) + 0.5, Double(bounds.y + y) + 0.5) else { continue }
        write(sample(pixels, point, mesh: false), to: &output, x: x, y: y)
      }
    }
    return (output, bounds)
  }

  private static func mesh(_ pixels: Surface, warp: WarpDefinition,
    map: ProjectiveTransform) throws -> (pixels: Surface, bounds: IntRect)? {
    let columns = min(512, (pixels.width + 3) / 4), rows = min(512, (pixels.height + 3) / 4)
    guard (columns + 1) * (rows + 1) <= PagedWarpRaster.maximumVertices,
      2 * columns * rows <= PagedWarpRaster.maximumTriangles else { return nil }
    let projection = try map.pointMapping()
    var source = [PathPoint](), vertices = [PathPoint]()
    for y in 0...rows {
      try Task.checkCancellation()
      let v = Double(pixels.height) * Double(y) / Double(rows)
      for x in 0...columns {
        let u = Double(pixels.width) * Double(x) / Double(columns)
        let point = warp.point(u, v, width: Double(pixels.width), height: Double(pixels.height))
        source.append(PathPoint(u, v))
        vertices.append(try projection.point(point.x, point.y))
      }
    }
    let stride = columns + 1
    var triangles = [[Int]]()
    for y in 0..<rows {
      for x in 0..<columns {
        let a = y * stride + x
        triangles.append([a, a + 1, a + stride + 1])
        triangles.append([a, a + stride + 1, a + stride])
      }
    }
    let left = Int(floor(vertices.map(\.x).min()!)), right = Int(ceil(vertices.map(\.x).max()!))
    let top = Int(floor(vertices.map(\.y).min()!)), bottom = Int(ceil(vertices.map(\.y).max()!))
    let bounds = IntRect(x: left, y: top, width: max(1, right - left), height: max(1, bottom - top))
    guard bounds.width <= 60_000, bounds.height <= 60_000,
      bounds.width <= WarpRaster.maximumPixels / bounds.height else { return nil }
    let mapping = try WarpRaster.mapping(vertices: vertices, inputs: source, triangles: triangles, bounds: bounds)
    var output = try Surface(width: bounds.width, height: bounds.height, depth: pixels.depth, colorEncoding: pixels.colorEncoding)
    for y in 0..<bounds.height {
      try Task.checkCancellation()
      for x in 0..<bounds.width {
        let point = mapping.uv[y * bounds.width + x]
        if point.x.isFinite { write(sample(pixels, point, mesh: true), to: &output, x: x, y: y) }
      }
    }
    return (output, bounds)
  }

  private static func sample(_ pixels: Surface, _ point: PathPoint, mesh: Bool) -> Pixel {
    var u = point.x - 0.5, v = point.y - 0.5
    if mesh {
      if abs(u - u.rounded()) < 1e-7 { u = u.rounded() }
      if abs(v - v.rounded()) < 1e-7 { v = v.rounded() }
    } else {
      guard u >= -1, v >= -1, u <= Double(pixels.width), v <= Double(pixels.height) else { return .clear }
    }
    let ix = Int(floor(u)), iy = Int(floor(v))
    func weights(_ t: Double) -> [Double] {
      let square = t * t, cube = square * t
      return [-0.5 * cube + square - 0.5 * t, 1.5 * cube - 2.5 * square + 1,
        -1.5 * cube + 2 * square + 0.5 * t, 0.5 * cube - 0.5 * square]
    }
    let wx = weights(u - Double(ix)), wy = weights(v - Double(iy))
    var sum = SIMD4<Double>.zero
    for j in 0..<4 {
      for i in 0..<4 {
        let x = ix + i - 1, y = iy + j - 1
        guard x >= 0, y >= 0, x < pixels.width, y < pixels.height else { continue }
        let pixel = read(pixels, x, y)
        let value = SIMD4(Double(pixel.r * pixel.a), Double(pixel.g * pixel.a),
          Double(pixel.b * pixel.a), Double(pixel.a))
        sum += value * (wx[i] * wy[j])
      }
    }
    let alpha = max(0, min(1, sum.w))
    guard alpha > (mesh ? 1e-6 : 0) else { return .clear }
    func channel(_ value: Double) -> Float { Float(max(0, min(1, value / alpha))) }
    return Pixel(channel(sum.x), channel(sum.y), channel(sum.z), Float(alpha))
  }

  private static func blend(_ base: Surface, over top: Surface, mode: BlendMode, opacity: Float, origin: (Int, Int)) throws -> Surface {
    var output = base
    for y in 0..<base.height {
      try Task.checkCancellation()
      for x in 0..<base.width {
        let bottom = read(base, x, y)
        let src = read(top, x, y)
        if bottom.hasSameBits(as: .clear) && src.hasSameBits(as: .clear) { continue }
        let mixed = mode.legacySource13Composite(backdrop: bottom, source: src, opacity: opacity, x: x + origin.0, y: y + origin.1)
        write(mixed, to: &output, x: x, y: y)
      }
    }
    return output
  }

  private static func read(_ pixels: Surface, _ x: Int, _ y: Int) -> Pixel {
    pixels.depth == .f32 ? pixels.linearPixel(x: x, y: y) : pixels.pixel(x: x, y: y)
  }

  private static func write(_ pixel: Pixel, to output: inout Surface, x: Int, y: Int) {
    if output.depth == .f32 { output.setLinearPixel(x: x, y: y, pixel) }
    else { output.setPixel(x: x, y: y, pixel) }
  }
}
