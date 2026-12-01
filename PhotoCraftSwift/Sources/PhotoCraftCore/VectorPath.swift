import Foundation

/// Bézier geometry uses document pixels with positive Y downward, as in PhotoCraft.
public struct PathPoint: Codable, Equatable, Sendable {
  public var x: Double
  public var y: Double
  public init(_ x: Double, _ y: Double) {
    self.x = x
    self.y = y
  }
  public func transformed(_ t: Transform2D) -> Self {
    let q = t.point(x, y)
    return Self(q.x, q.y)
  }
  public func interpolated(to p: Self, at t: Double) -> Self {
    Self(x + (p.x - x) * t, y + (p.y - y) * t)
  }
}
public struct PathKnot: Codable, Equatable, Sendable {
  public var anchor: PathPoint
  public var incoming: PathPoint
  public var outgoing: PathPoint
  public var smooth: Bool
  public init(
    _ anchor: PathPoint, incoming: PathPoint? = nil, outgoing: PathPoint? = nil,
    smooth: Bool = false
  ) {
    self.anchor = anchor
    self.incoming = incoming ?? anchor
    self.outgoing = outgoing ?? anchor
    self.smooth = smooth
  }
  public func transformed(_ t: Transform2D) -> Self {
    Self(
      anchor.transformed(t), incoming: incoming.transformed(t),
      outgoing: outgoing.transformed(t), smooth: smooth)
  }
  public mutating func moveAnchor(to p: PathPoint) {
    self = transformed(.translation(p.x - anchor.x, p.y - anchor.y))
  }
  public mutating func moveHandle(incoming isIncoming: Bool, to p: PathPoint, independent: Bool) {
    let other = isIncoming ? outgoing : incoming
    let distance = hypot(other.x - anchor.x, other.y - anchor.y)
    let length = hypot(p.x - anchor.x, p.y - anchor.y)
    if isIncoming { incoming = p } else { outgoing = p }
    if independent { smooth = false }
    if smooth && length > 1e-9 {
      let opposite = PathPoint(
        anchor.x - (p.x - anchor.x) * distance / length,
        anchor.y - (p.y - anchor.y) * distance / length)
      if isIncoming { outgoing = opposite } else { incoming = opposite }
    }
  }
}
public enum PathOperation: String, Codable, CaseIterable, Sendable {
  case combine = "Combine"
  case subtract = "Subtract"
  case intersect = "Intersect"
  case exclude = "Exclude"
  case join = "Join"
}
public enum PathFillRule: String, Codable, CaseIterable, Sendable {
  case nonZero = "Nonzero"
  case evenOdd = "Even-Odd"
}
public struct PathComponent: Codable, Equatable, Sendable {
  public var knots: [PathKnot]
  public var closed: Bool
  public var operation: PathOperation
  public init(knots: [PathKnot] = [], closed: Bool = false, operation: PathOperation = .combine) {
    self.knots = knots
    self.closed = closed
    self.operation = operation
  }
  /// De Casteljau subdivision preserves the curve exactly, including the closing segment.
  public mutating func split(segment: Int, at t: Double) throws {
    guard t.isFinite, t > 0, t < 1, knots.count >= 2, segment >= 0,
      segment < (closed ? knots.count : knots.count - 1), knots.count < VectorPath.maxKnots
    else { throw CraftError.invalid("Invalid path segment or anchor limit.") }
    let next = (segment + 1) % knots.count
    let a = knots[segment]
    let b = knots[next]
    let p = a.anchor.interpolated(to: a.outgoing, at: t)
    let q = a.outgoing.interpolated(to: b.incoming, at: t)
    let r = b.incoming.interpolated(to: b.anchor, at: t)
    let s = p.interpolated(to: q, at: t)
    let u = q.interpolated(to: r, at: t)
    knots[segment].outgoing = p
    knots[next].incoming = r
    knots.insert(
      PathKnot(s.interpolated(to: u, at: t), incoming: s, outgoing: u, smooth: true),
      at: segment + 1)
  }
  public func point(segment: Int, at t: Double) -> PathPoint? {
    guard knots.count >= 2, segment >= 0, segment < (closed ? knots.count : knots.count - 1)
    else { return nil }
    let a = knots[segment]
    let b = knots[(segment + 1) % knots.count]
    let p = a.anchor.interpolated(to: a.outgoing, at: t)
    let q = a.outgoing.interpolated(to: b.incoming, at: t)
    let r = b.incoming.interpolated(to: b.anchor, at: t)
    return p.interpolated(to: q, at: t).interpolated(to: q.interpolated(to: r, at: t), at: t)
  }
}
public struct VectorPath: Codable, Equatable, Sendable {
  // Bound the native boolean solver's input as well as document storage.
  public static let maxKnots = 4096
  public var components: [PathComponent]
  public var fillRule: PathFillRule
  public var inverted: Bool
  public init(
    components: [PathComponent] = [], fillRule: PathFillRule = .nonZero,
    inverted: Bool = false
  ) {
    self.components = components
    self.fillRule = fillRule
    self.inverted = inverted
  }
  public var knotCount: Int { components.reduce(0) { $0 + $1.knots.count } }
  public var isEmpty: Bool { components.allSatisfy { $0.knots.isEmpty } }
  public func validate() throws {
    guard components.count <= 256, knotCount <= Self.maxKnots,
      components.flatMap(\.knots).allSatisfy({ knot in
        [knot.anchor, knot.incoming, knot.outgoing].allSatisfy {
          $0.x.isFinite && $0.y.isFinite && abs($0.x) <= 1_000_000 && abs($0.y) <= 1_000_000
        }
      })
    else { throw CraftError.invalid("Path geometry exceeds the supported limits.") }
  }
  public func transformed(_ t: Transform2D) -> Self {
    var result = self
    for i in result.components.indices {
      result.components[i].knots = result.components[i].knots.map { $0.transformed(t) }
    }
    return result
  }
}
public struct NamedPath: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var path: VectorPath
  public var isWorkPath: Bool
  public init(name: String = "Work Path", path: VectorPath = VectorPath(), isWorkPath: Bool = true)
  {
    id = UUID()
    self.name = name
    self.path = path
    self.isWorkPath = isWorkPath
  }
}
/// Raw coverage saved by the source application, before Density or Feather.
package struct ImportedVectorMaskCoverage: Codable, Equatable, Sendable {
  package static let archiveVersion = 121
  package static let partialArchiveVersion = 122
  package static let mergedSelectionArchiveVersion = 123
  package static let opaqueRasterMaskArchiveVersion = 124
  package static let overlappingMaskArchiveVersion = 125
  package static let partialRGB32ArchiveVersion = 126

  /// The rectangle stored with the channel may omit samples hidden by the user mask.
  /// An exclusion is expressed in the stored plane's local coordinates.
  package enum Extent: Codable, Equatable, Sendable {
    case cropped
    case excluding(IntRect)
  }

  /// Mask coverage recoverable from the saved merged alpha of an opaque raster.
  package struct MergedSelection: Codable, Equatable, Sendable {
    package struct OpaqueRaster: Codable, Equatable, Sendable {
      package let bounds: IntRect
      package let userMaskBounds: IntRect
      package var canvasX = 0
      package var canvasY = 0

      package init(bounds: IntRect, userMaskBounds: IntRect) {
        self.bounds = bounds
        self.userMaskBounds = userMaskBounds
      }

      func validate(samples: Surface, canvasWidth: Int, canvasHeight: Int) throws {
        try LayerLayout.validate(bounds)
        try LayerLayout.validate(userMaskBounds)
        try LayerLayout.validate(IntRect(x: canvasX, y: canvasY, width: canvasWidth, height: canvasHeight))
        guard bounds.width == samples.width, bounds.height == samples.height,
          userMaskBounds.width <= Surface.maxDimension, userMaskBounds.height <= Surface.maxDimension
        else { throw CraftError.invalid("Invalid imported opaque raster mask bounds.") }
      }
    }

    package let samples: Surface
    package let density: Float
    package let feather: Double
    package var opaqueRaster: OpaqueRaster?
    // When true, the red and green samples bound the possible mask byte.
    // Older files hold exact grayscale coverage.
    package let containsIntervals: Bool?

    package init(samples: Surface, mask: VectorMask, opaqueRaster: OpaqueRaster? = nil,
      containsIntervals: Bool? = nil
    ) {
      self.samples = samples
      self.density = mask.density
      self.feather = mask.feather
      self.opaqueRaster = opaqueRaster
      self.containsIntervals = containsIntervals
    }
  }

  package let samples: Surface
  package let extent: Extent?
  package var mergedSelection: MergedSelection?

  // In a cropped RGB32 plane, alpha identifies pixels whose coverage was observed.
  package var hasPartialRGB32Samples: Bool { samples.depth == .f32 && extent == .cropped }

  var allocatedBytes: Int { samples.allocatedBytes + (mergedSelection?.samples.allocatedBytes ?? 0) }
  package private(set) var x: Int
  package private(set) var y: Int
  package let outside: Float
  let canvasWidth: Int
  let canvasHeight: Int

  package init(samples: Surface, x: Int, y: Int, outside: Float, canvasWidth: Int, canvasHeight: Int,
    extent: Extent? = nil
  ) {
    self.samples = samples
    self.extent = extent
    self.x = x
    self.y = y
    self.outside = outside
    self.canvasWidth = canvasWidth
    self.canvasHeight = canvasHeight
  }

  private var validBounds: Bool {
    [Double(x), Double(y), Double(x) + Double(samples.width), Double(y) + Double(samples.height)]
      .allSatisfy { abs($0) <= 1_000_000 }
  }

  func validate() throws {
    let supportedSamples = samples.depth == .u8
      || ((extent == nil || hasPartialRGB32Samples) && mergedSelection == nil)
    guard validBounds, supportedSamples, samples.colorEncoding == .sRGB,
      outside == 0 || outside == 1, (1...Surface.maxDimension).contains(canvasWidth),
      (1...Surface.maxDimension).contains(canvasHeight)
    else { throw CraftError.invalid("Invalid imported vector mask coverage.") }
    if case .excluding(let excluded) = extent {
      guard excluded.width > 0, excluded.height > 0,
        excluded == excluded.clipped(toWidth: samples.width, height: samples.height),
        excluded.width != samples.width || excluded.height != samples.height
      else { throw CraftError.invalid("Invalid excluded vector-mask coverage rectangle.") }
    }
    try samples.validated()
    if let mergedSelection {
      guard mergedSelection.samples.depth == .u8, mergedSelection.samples.colorEncoding == .sRGB,
        (0...1).contains(mergedSelection.density), VectorMask.featherRange.contains(mergedSelection.feather)
      else { throw CraftError.invalid("Invalid merged selection mask coverage.") }
      switch (extent, mergedSelection.opaqueRaster) {
      case (.cropped, nil) where mergedSelection.samples.width == samples.width &&
        mergedSelection.samples.height == samples.height:
        break
      case (.excluding, let raster?):
        try raster.validate(samples: mergedSelection.samples, canvasWidth: canvasWidth, canvasHeight: canvasHeight)
      default:
        throw CraftError.invalid("Invalid merged selection mask extent.")
      }
      try mergedSelection.samples.validated()
    }
  }

  func following(_ old: VectorPath, to new: VectorPath) -> Self? {
    if old == new { return self }
    guard let from = old.components.lazy.compactMap({ $0.knots.first?.anchor }).first,
      let to = new.components.lazy.compactMap({ $0.knots.first?.anchor }).first
    else { return nil }
    let dx = (to.x - from.x).rounded(), dy = (to.y - from.y).rounded()
    guard abs(dx) <= 2_000_000, abs(dy) <= 2_000_000,
      old.transformed(.translation(dx, dy)) == new
    else { return nil }
    var moved = self
    moved.x += Int(dx)
    moved.y += Int(dy)
    if var raster = moved.mergedSelection?.opaqueRaster {
      raster.canvasX += Int(dx)
      raster.canvasY += Int(dy)
      let bounds = IntRect(x: raster.canvasX, y: raster.canvasY, width: canvasWidth, height: canvasHeight)
      guard (try? LayerLayout.validate(bounds)) != nil else { return nil }
      moved.mergedSelection?.opaqueRaster = raster
    }
    return moved.validBounds ? moved : nil
  }
}

public struct VectorMask: Codable, Equatable, Sendable {
  public static let featherRange: ClosedRange<Double> = 0...1000

  public var path: VectorPath {
    didSet {
      if let importedCoverage {
        self.importedCoverage = importedCoverage.following(oldValue, to: path)
      }
    }
  }
  package var importedCoverage: ImportedVectorMaskCoverage?
  public var enabled = true
  public var linked = true
  public var density: Float = 1
  public var feather: Double = 0
  public init(path: VectorPath = VectorPath()) { self.path = path }

  package func rawCoverage(in document: CraftDocument) -> ImportedVectorMaskCoverage? {
    guard let captured = savedCoverage(in: document), captured.extent == nil else { return nil }
    return captured
  }

  package func savedCoverage(in document: CraftDocument) -> ImportedVectorMaskCoverage? {
    guard let importedCoverage, document.colorMode == .rgb, document.depth == importedCoverage.samples.depth,
      document.width == importedCoverage.canvasWidth, document.height == importedCoverage.canvasHeight
    else { return nil }
    return importedCoverage
  }

  public func validate() throws {
    try path.validate()
    guard density.isFinite, (0...1).contains(density), feather.isFinite, Self.featherRange.contains(feather)
    else {
      throw CraftError.invalid("Invalid vector mask properties. Feather must be between 0 and \(Int(Self.featherRange.upperBound)) pixels.")
    }
  }
}
extension CraftDocument {
  mutating func transformSavedPaths(by t: Transform2D) {
    vanishingPoint=vanishingPoint?.transformed(t)
    guard var paths else { return }
    for i in paths.indices { paths[i].path = paths[i].path.transformed(t) }
    self.paths = paths
  }
}
