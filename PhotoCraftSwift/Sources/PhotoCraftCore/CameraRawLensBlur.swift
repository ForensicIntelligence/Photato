import Foundation

/// Relative depth at pixel centres, with zero nearest the camera.
public struct CameraRawDepthMap: Codable, Equatable, Sendable {
  public enum Source: String, Codable, Sendable { case embedded, estimated }
  public static let maximumSide = 1024
  private static let unknown = UInt16.max

  public let width: Int
  public let height: Int
  public let source: Source
  /// Little-endian samples 0...65534. 65535 marks missing depth.
  public let samples: Data

  public init(width: Int, height: Int, source: Source, depth: [Float?]) throws {
    guard Self.valid(width, height), depth.count == width * height else {
      throw CraftError.invalid("Invalid Camera Raw depth map dimensions.")
    }
    let words = try depth.map { sample -> UInt16 in
      guard let sample else { return Self.unknown.littleEndian }
      guard sample.isFinite, (0...1).contains(sample) else {
        throw CraftError.invalid("Camera Raw depth samples must be between zero and one.")
      }
      return UInt16((sample * Float(Self.unknown - 1)).rounded()).littleEndian
    }
    self.width = width
    self.height = height
    self.source = source
    samples = words.withUnsafeBytes { Data($0) }
  }

  private static func valid(_ width: Int, _ height: Int) -> Bool {
    (1...maximumSide).contains(width) && (1...maximumSide).contains(height)
  }

  public func validate() throws {
    guard Self.valid(width, height), samples.count == width * height * MemoryLayout<UInt16>.size,
      samples.contains(where: { $0 != 255 }) else {
      throw CraftError.invalid("Camera Raw needs a complete depth map with at least one known sample.")
    }
  }

  public func depth(at point: PathPoint) -> Float? {
    guard point.x.isFinite, point.y.isFinite, (0...1).contains(point.x), (0...1).contains(point.y),
      Self.valid(width, height), samples.count == width * height * MemoryLayout<UInt16>.size else { return nil }
    return samples.withUnsafeBytes { sample($0, x: point.x, y: point.y) }
  }

  fileprivate func sample(_ storage: UnsafeRawBufferPointer, x: Double, y: Double) -> Float? {
    let column = min(width - 1, Int(x * Double(width)))
    let row = min(height - 1, Int(y * Double(height)))
    let word = UInt16(littleEndian: storage.loadUnaligned(fromByteOffset: (row * width + column) * 2, as: UInt16.self))
    return word == Self.unknown ? nil : Float(word) / Float(Self.unknown - 1)
  }
}

public struct CameraRawLensRefinement: Codable, Equatable, Sendable {
  public enum Mode: String, CaseIterable, Codable, Sendable { case focus, blur }
  public static let maximumStrokes = 128

  public let mode: Mode
  public let stroke: RawBrushMask.Stroke

  public init(mode: Mode, stroke: RawBrushMask.Stroke) {
    self.mode = mode
    self.stroke = stroke
  }
}

/// Camera Raw controls that can be applied to a different photo's depth map.
package struct CameraRawLensBlurTransfer: Codable, Equatable, Sendable {
  let amount: Float
  let nearFocus: Float
  let farFocus: Float
  let bokeh: CameraRawLensBlurSettings.Bokeh
  let catEye: Float
  let highlightBoost: Float
  let opticalModel: CameraRawLensBlurSettings.OpticalModel?
  package var focusOnSubject: Bool?

  package init(_ lens: CameraRawLensBlurSettings) {
    amount = lens.amount
    nearFocus = lens.nearFocus
    farFocus = lens.farFocus
    bokeh = lens.bokeh
    catEye = lens.catEye
    highlightBoost = lens.highlightBoost
    opticalModel = lens.opticalModel
  }

  package func validate() throws {
    try CameraRawLensBlurSettings.validateControls(amount: amount, near: nearFocus, far: farFocus,
      catEye: catEye, highlightBoost: highlightBoost)
  }

  package func applying(to target: CameraRawLensBlurSettings?,
    prepareDepth: () throws -> CameraRawDepthMap) throws -> CameraRawLensBlurSettings {
    try validate()
    var result = try target ?? CameraRawLensBlurSettings(depth: prepareDepth())
    result.amount = amount
    result.nearFocus = nearFocus
    result.farFocus = farFocus
    result.bokeh = bokeh
    result.catEye = catEye
    result.highlightBoost = highlightBoost
    result.opticalModel = opticalModel
    return result
  }
}

public struct CameraRawLensBlurSettings: Codable, Equatable, Sendable {
  public enum Bokeh: String, Codable, CaseIterable, Sendable {
    case circle, bubble, fiveBlade, ring, anamorphic
  }

  /// Recipes without a stored model retain their original aperture response.
  public enum OpticalModel: String, Codable, CaseIterable, Sendable {
    case nonlinearDefocus
  }

  public static let archiveVersion = 116
  public static let refinementArchiveVersion = 117
  public static let opticalModelArchiveVersion = 118

  public var depth: CameraRawDepthMap
  public var amount: Float = 50
  public var nearFocus: Float = 0.3
  public var farFocus: Float = 0.55
  public var bokeh: Bokeh = .circle
  public var catEye: Float = 0
  public var highlightBoost: Float = 50
  public var opticalModel: OpticalModel? = .nonlinearDefocus
  public var refinements: [CameraRawLensRefinement]?

  public var archiveRequirement: Int {
    if opticalModel != nil { return Self.opticalModelArchiveVersion }
    return refinements?.isEmpty == false ? Self.refinementArchiveVersion : Self.archiveVersion
  }

  public init(depth: CameraRawDepthMap) { self.depth = depth }

  public func validate() throws {
    try depth.validate()
    try Self.validateControls(amount: amount, near: nearFocus, far: farFocus, catEye: catEye,
      highlightBoost: highlightBoost)
    if let refinements, !refinements.isEmpty {
      guard refinements.count <= CameraRawLensRefinement.maximumStrokes,
        refinements.allSatisfy({ $0.stroke.radius <= 2 }) else {
        throw CraftError.invalid("Lens Blur refinement exceeds its stroke or brush size limit.")
      }
      _ = try RawBrushMask(strokes: refinements.map(\.stroke))
    }
  }

  fileprivate static func validateControls(amount: Float, near: Float, far: Float,
    catEye: Float, highlightBoost: Float) throws {
    guard [amount, catEye, highlightBoost].allSatisfy({ $0.isFinite && (0...100).contains($0) }),
          near.isFinite, far.isFinite, (0...1).contains(near), (near...1).contains(far) else {
      throw CraftError.invalid("Camera Raw Lens Blur needs an ordered focus range and controls between 0 and 100.")
    }
  }

  public func focused(at point: PathPoint) throws -> Self {
    guard let value = depth.depth(at: point) else { throw CraftError.invalid("There is no depth at this focus point.") }
    var result = self
    let halfWidth = (farFocus - nearFocus) / 2
    result.nearFocus = max(0, min(1 - 2 * halfWidth, value - halfWidth))
    result.farFocus = min(1, result.nearFocus + 2 * halfWidth)
    try result.validate()
    return result
  }

  /// Estimates the focus band from the middle 90% of known depths in the selected area.
  /// The optional mapping takes displayed coordinates back to the unmodified depth plane.
  public func focused(in area: CGRect, mapping: (PathPoint) -> PathPoint? = { $0 }) throws -> Self {
    try validate()
    guard [area.minX, area.minY, area.maxX, area.maxY].allSatisfy({ $0.isFinite && (0...1).contains($0) }),
          area.size.width >= 0, area.size.height >= 0 else {
      throw CraftError.invalid("Choose a focus area inside the photo.")
    }
    if area.width == 0, area.height == 0 {
      guard let point = mapping(PathPoint(area.midX, area.midY)) else {
        throw CraftError.invalid("There is no depth at this focus point.")
      }
      return try focused(at: point)
    }
    let columns = max(1, min(48, Int(ceil(area.width * Double(depth.width)))))
    let rows = max(1, min(48, Int(ceil(area.height * Double(depth.height)))))
    var samples: [Float] = []
    samples.reserveCapacity(columns * rows)
    for row in 0..<rows {
      for column in 0..<columns {
        let point = PathPoint(area.minX + (Double(column) + 0.5) * area.width / Double(columns),
          area.minY + (Double(row) + 0.5) * area.height / Double(rows))
        if let source = mapping(point), let value = depth.depth(at: source) { samples.append(value) }
      }
    }
    guard !samples.isEmpty else { throw CraftError.invalid("There is no depth in this focus area.") }
    samples.sort()
    let margin = (samples.count - 1) / 20
    return withFocusBand(samples[margin], samples[samples.count - margin - 1])
  }

  package func focused(on subject: RawAutomaticMask, visible: (PathPoint) -> Bool = { _ in true }) throws -> Self {
    try validate()
    let mask = subject.sampler()
    let columns = max(depth.width, 64), rows = max(depth.height, 64)
    let step = max(1, max(columns, rows) / 160)
    var histogram = [Int](repeating: 0, count: 512)
    for y in stride(from: 0, to: rows, by: step) {
      try Task.checkCancellation()
      for x in stride(from: 0, to: columns, by: step) {
        let point = PathPoint((Double(x) + 0.5) / Double(columns), (Double(y) + 0.5) / Double(rows))
        let weight = mask.coverage(at: point)
        guard weight >= 0.5, visible(point), let z = depth.depth(at: point) else { continue }
        histogram[Int((z * 511).rounded())] += Int((weight * 255).rounded())
      }
    }
    let total = histogram.reduce(0, +)
    guard total > 0 else { throw CraftError.invalid("The visible subject has no usable depth. Choose a point or area.") }
    func percentile(_ rank: Int) -> Float {
      var cumulative = 0
      for (bin, weight) in histogram.enumerated() {
        cumulative += weight
        if cumulative > rank { return Float(bin) / 511 }
      }
      return 1
    }
    return withFocusBand(percentile(total / 20), percentile(total - total / 20 - 1))
  }

  private func withFocusBand(_ nearest: Float, _ farthest: Float) -> Self {
    var result = self
    if farthest - nearest >= 0.05 {
      result.nearFocus = nearest
      result.farFocus = farthest
    } else {
      let center = (nearest + farthest) / 2
      let width = max(0.05, farFocus - nearFocus)
      result.nearFocus = max(0, min(1 - width, center - width / 2))
      result.farFocus = min(1, result.nearFocus + width)
    }
    return result
  }

  public static func decodeJSON(_ value: Any) throws -> Self {
    let required: Set<String> = ["amount", "nearFocus", "farFocus", "bokeh", "catEye", "highlightBoost", "depth"]
    guard let object = value as? [String: Any], let depth = object["depth"] as? [String: Any],
      required.isSubset(of: Set(object.keys)), Set(object.keys).isSubset(of: required.union(["refinements", "opticalModel"])),
      Set(depth.keys) == ["width", "height", "source", "samples"] else {
      throw CraftError.invalid("Invalid Camera Raw Lens Blur settings.")
    }
    let decoded = try JSONDecoder().decode(Self.self, from: JSONSerialization.data(withJSONObject: object))
    try decoded.validate()
    return decoded
  }
}

/// Applies variable optical defocus within bounded windows. The original depth plane
/// stays immutable, so tile boundaries and preview downsampling cannot move focus.
public enum CameraRawLensBlur {
  private struct Tap {
    let offset: SIMD2<Float>
    let weight: Float
  }

  public static func render(_ source: Surface, settings: CameraRawLensBlurSettings) throws -> Surface {
    try settings.validate()
    let strokes = (settings.refinements ?? []).filter { $0.stroke.enabled && $0.stroke.flow > 0 && $0.stroke.density > 0 }
    let allInFocus = settings.nearFocus == 0 && settings.farFocus == 1
    if settings.amount == 0 || (allInFocus && !strokes.contains { $0.mode == .blur })
      || (source.tileCount == 0 && settings.highlightBoost == 0) { return source }
    let refinement = LensRefinementCoverage(strokes, source: source)
    let longSide = max(source.width, source.height)
    let nonlinearDefocus = settings.opticalModel == .nonlinearDefocus
    let apertureScale: Float = nonlinearDefocus ? 0.01375 : 0.025
    let blurRadius = min(128, Float(longSide) * apertureScale) * settings.amount / 100
    let taps = aperture(settings.bokeh)
    let output = try Surface.PagedBuilder(template: source.reframedImplicitValue(width: source.width, height: source.height))
    let side = Surface.tileSide
    let halo = Int(ceil(blurRadius)) + 2
    try settings.depth.samples.withUnsafeBytes { depth in
      for y in stride(from: 0, to: source.height, by: side) {
        try Task.checkCancellation()
        for x in stride(from: 0, to: source.width, by: side) {
          let extent = IntRect(x: x, y: y, width: min(side, source.width - x), height: min(side, source.height - y))
          let left = max(0, x - halo), top = max(0, y - halo)
          let right = min(source.width, x + extent.width + halo), bottom = min(source.height, y + extent.height + halo)
          let window = IntRect(x: left, y: top, width: right - left, height: bottom - top)
          let input = try source.cropped(to: window)
          var result = try input.cropped(to: IntRect(x: x - left, y: y - top, width: extent.width, height: extent.height))
          try renderWindow(input, into: &result, canvasWidth: source.width, canvasHeight: source.height,
            extent: extent, window: window, depth: depth, settings: settings, radius: blurRadius, taps: taps,
            refinement: refinement.visible(in: extent))
          try output.append(result, atX: x, atY: y)
        }
      }
    }
    return try output.finish()
  }

  private static func aperture(_ shape: CameraRawLensBlurSettings.Bokeh) -> [Tap] {
    // A fixed spiral samples the same aperture in every tile and at every scale.
    (0..<32).map { index in
      let angle = Float(index) * 2.3999632
      let radial = sqrt((Float(index) + 0.5) / 32)
      var radius = radial
      var weight: Float = 1
      var aspect: Float = 1
      switch shape {
      case .circle: break
      case .bubble: weight = 0.3 + radial * radial * 1.4
      case .fiveBlade:
        let sector = 2 * Float.pi / 5
        let local = angle - floor(angle / sector) * sector - sector / 2
        radius *= cos(sector / 2) / cos(local)
      case .ring: radius = 0.68 + radial * 0.32
      case .anamorphic: aspect = 0.55
      }
      return Tap(offset: SIMD2(cos(angle) * radius * aspect, sin(angle) * radius), weight: weight)
    }
  }

  private static func renderWindow(_ input: Surface, into result: inout Surface, canvasWidth: Int, canvasHeight: Int,
    extent: IntRect, window: IntRect, depth: UnsafeRawBufferPointer, settings: CameraRawLensBlurSettings,
    radius: Float, taps: [Tap], refinement: [LensRefinementCoverage.Stroke]) throws {
    var depths: [Float?] = []
    var colors: [Pixel] = []
    depths.reserveCapacity(window.width * window.height)
    colors.reserveCapacity(window.width * window.height)
    for y in 0..<window.height {
      try Task.checkCancellation()
      for x in 0..<window.width {
        let u = (Double(window.x + x) + 0.5) / Double(canvasWidth)
        let v = (Double(window.y + y) + 0.5) / Double(canvasHeight)
        depths.append(settings.depth.sample(depth, x: u, y: v))
        colors.append(input.linearPixel(x: x, y: y))
      }
    }
    let focalScale = max(settings.nearFocus, 1 - settings.farFocus)
    let nonlinearDefocus = settings.opticalModel == .nonlinearDefocus
    let needsBrushColor = refinement.contains(where: \.autoMask)
    for y in 0..<extent.height {
      try Task.checkCancellation()
      for x in 0..<extent.width {
        let px = extent.x - window.x + x, py = extent.y - window.y + y
        let index = py * window.width + px
        let center = colors[index]
        guard center.a > 0, let sample = depths[index] else { continue }
        var defocus: Float = focalScale > 0
          ? max(0, max(settings.nearFocus - sample, sample - settings.farFocus)) / focalScale : 0
        if !refinement.isEmpty {
          let point = PathPoint((Double(extent.x + x) + 0.5) / Double(canvasWidth),
            (Double(extent.y + y) + 0.5) / Double(canvasHeight))
          let color = needsBrushColor
            ? RawColorSamplePlane.perceptualColor(red: center.r, green: center.g, blue: center.b) : nil
          for stroke in refinement {
            let target: Float = stroke.mode == .focus ? 0 : 1
            defocus += (target - defocus) * stroke.brush.coverage(at: point, color: color)
          }
        }
        // The narrower aperture suppresses blur close to the focal range. Keep the
        // original linear response when opening a recipe written before this model.
        let spread = radius * (nonlinearDefocus ? pow(defocus, 1.3) : defocus)
        guard spread >= 0.5 else { continue }
        let u = (Float(extent.x + x) + 0.5) / Float(canvasWidth) * 2 - 1
        let v = (Float(extent.y + y) + 0.5) / Float(canvasHeight) * 2 - 1
        let field = SIMD2(u, v)
        let fieldLength = sqrt(u * u + v * v)
        let direction = fieldLength > 0 ? field / fieldLength : .zero
        let squeeze = min(1, fieldLength) * settings.catEye / 160
        var accumulated = center.rgb * center.a
        var coverage = center.a
        for tap in taps {
          let projection = tap.offset.x * direction.x + tap.offset.y * direction.y
          let offset = (tap.offset - direction * (projection * squeeze)) * spread
          let sx = min(window.width - 1, max(0, px + Int(offset.x.rounded())))
          let sy = min(window.height - 1, max(0, py + Int(offset.y.rounded())))
          let neighbor = sy * window.width + sx
          guard let tapDepth = depths[neighbor], tapDepth >= sample - 0.125 else { continue }
          // A nearer object occludes rays from a farther focal plane.
          let color = colors[neighbor]
          let weight = tap.weight * color.a
          let light = max(0, CameraRawMath.luma(color.rgb) - 0.65)
          accumulated += color.rgb * weight * (1 + settings.highlightBoost / 100 * light)
          coverage += weight
        }
        let rgb = accumulated / coverage
        guard rgb.x.isFinite, rgb.y.isFinite, rgb.z.isFinite else { throw CraftError.invalid("Invalid Lens Blur output.") }
        result.setLinearPixel(x: x, y: y, Pixel(rgb.x, rgb.y, rgb.z, center.a))
      }
    }
  }
}


private struct LensRefinementCoverage {
  struct Stroke {
    let mode: CameraRawLensRefinement.Mode
    let autoMask: Bool
    let bounds: CGRect
    let brush: RawBrushCoverage
  }

  private let strokes: [Stroke]

  init(_ refinements: [CameraRawLensRefinement], source: Surface) {
    let size = CGSize(width: source.width, height: source.height)
    strokes = refinements.map { item in
      let stroke = item.stroke
      let radius = stroke.radius * size.width
      var bounds = CGRect.null
      for dab in stroke.dabs {
        bounds = bounds.union(CGRect(x: dab.point.x * size.width - radius,
          y: dab.point.y * size.height - radius, width: radius * 2, height: radius * 2))
      }
      let brush = RawBrushCoverage(stroke: stroke, size: size) { point in
        let x = min(source.width - 1, Int(point.x * size.width))
        let y = min(source.height - 1, Int(point.y * size.height))
        let pixel = source.linearPixel(x: x, y: y)
        return RawColorSamplePlane.perceptualColor(red: pixel.r, green: pixel.g, blue: pixel.b)
      }
      return Stroke(mode: item.mode, autoMask: stroke.dabs.contains(where: \.samplesColor), bounds: bounds, brush: brush)
    }
  }

  func visible(in tile: IntRect) -> [Stroke] {
    let rect = CGRect(x: tile.x, y: tile.y, width: tile.width, height: tile.height)
    return strokes.filter { $0.bounds.intersects(rect) }
  }
}
