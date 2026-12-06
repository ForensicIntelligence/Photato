import Foundation
import PhotoCraftCore

/// Reconstructs missing source pixels for a solid contour stroke. The polygon
/// coverage follows the licensed PhotoCraft vector renderer in photocraft-main.
enum PcraftStrokeAppearance {
  private typealias Point = SIMD2<Double>
  private static let tolerance = 0.01
  private static let maximumEdges = 32_768

  private struct Vertex {
    let point: Point
    let knot: Bool
  }

  static func render(_ definition: ShapeDefinition, depth: PixelDepth,
                     canvas: IntRect, budget: inout Int) throws -> PcraftSamples.Placed? {
    let stroke = definition.stroke
    guard definition.fill.kind == .none, stroke.paint.kind == .solid,
      stroke.width > 0, let opacity = stroke.opacity, opacity > 0 else { return nil }
    let path = try definition.path()
    guard stroke.alignment == .center || path.components.contains(where: { !$0.closed }) else {
      return nil
    }
    let bounds = try definition.renderBounds()
    let tile = Surface.tileSide
    let bytes = ((bounds.width + tile - 1) / tile) * ((bounds.height + tile - 1) / tile)
      * tile * tile * MemoryLayout<Pixel>.stride
    // A missing source preview may exceed the remaining import budget. Keep
    // the editable geometry available through the ordinary renderer in that case.
    guard bytes <= budget else { return nil }
    var edges: [Edge] = []
    var vertexAllowance = maximumEdges
    let dashLengths = stroke.dash.map { $0 * stroke.width }
    for component in path.components {
      try Task.checkCancellation()
      guard let vertices = try flatten(component, width: stroke.width, allowance: &vertexAllowance)
      else { return nil }
      if dashLengths.contains(where: { $0 > 0 }) {
        guard let runs = try dash(vertices, closed: component.closed, lengths: dashLengths,
          offset: stroke.phase * stroke.width, allowance: &vertexAllowance) else { return nil }
        for run in runs {
          guard strokeEdges(run, closed: false, stroke: stroke, into: &edges) else { return nil }
        }
      } else {
        guard strokeEdges(vertices, closed: component.closed, stroke: stroke, into: &edges) else { return nil }
      }
    }
    edges.sort { $0.y0 < $1.y0 }
    guard !edges.isEmpty else { return nil }
    let x0 = Int(floor(edges.reduce(Double.infinity) { min($0, $1.x0, $1.x1) }))
    let x1 = Int(ceil(edges.reduce(-Double.infinity) { max($0, $1.x0, $1.x1) })) + 1
    let y0 = Int(floor(edges[0].y0))
    let y1 = Int(ceil(edges.reduce(-Double.infinity) { max($0, $1.y1) })) + 1
    // Shapes spanning the source canvas edge keep using their live path for
    // pixels beyond the canvas. A cache clipped there would lose those pixels.
    guard x0 >= canvas.x, y0 >= canvas.y, x1 <= canvas.x + canvas.width,
      y1 <= canvas.y + canvas.height else { return nil }
    let start = max(bounds.x, x0), stop = min(bounds.x + bounds.width, x1)
    let firstRow = max(bounds.y, y0), lastRow = min(bounds.y + bounds.height, y1)
    guard start < stop, firstRow < lastRow else { return nil }
    let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
    var surface = try Surface(width: bounds.width, height: bounds.height, depth: depth, colorEncoding: encoding)
    var intervalBudget = 8_388_608
    var active: [Edge] = []
    var next = 0
    let tint = stroke.paint.color
    for row in firstRow..<lastRow {
      try Task.checkCancellation()
      let y = Double(row)
      active.removeAll { $0.y1 <= y }
      while next < edges.count && edges[next].y0 < y + 1 {
        if edges[next].y1 > y { active.append(edges[next]) }
        next += 1
      }
      if active.isEmpty { continue }
      // The historical rasterizer accumulates coverage in Float, including the
      // running sum over a row. Converting edge samples to an 8-bit mask loses
      // information even when the destination is itself eight-bit.
      var cells = [Float](repeating: 0, count: stop - start + 1)
      var cuts = [y, y + 1]
      for edge in active {
        if edge.y0 > y { cuts.append(edge.y0) }
        if edge.y1 < y + 1 { cuts.append(edge.y1) }
      }
      cuts.sort()
      for i in 1..<cuts.count {
        guard try cover(cuts[i-1], cuts[i], left: start, edges: active, depth: 0,
          intervalBudget: &intervalBudget, cells: &cells) else { return nil }
      }
      var coverage: Float = 0
      for x in start..<stop {
        coverage += cells[x - start]
        let alpha = tint.a * min(1, max(0, coverage)) * opacity
        guard alpha > 0 else { continue }
        // Reproduce the source's straight-alpha composition over clear.
        let pixel = Pixel(tint.r * alpha / alpha, tint.g * alpha / alpha, tint.b * alpha / alpha, alpha)
        if depth == .f32 { surface.setLinearPixel(x: x - bounds.x, y: row - bounds.y, pixel) }
        else { surface.setPixel(x: x - bounds.x, y: row - bounds.y, pixel) }
      }
    }
    budget -= surface.allocatedBytes
    return .init(surface: surface, x: bounds.x, y: bounds.y, outside: 0)
  }

  private static func point(_ p: PathPoint) -> Point { .init(p.x, p.y) }
  private static func dot(_ a: Point, _ b: Point) -> Double { a.x * b.x + a.y * b.y }
  private static func cross(_ a: Point, _ b: Point) -> Double { a.x * b.y - a.y * b.x }
  private static func length(_ p: Point) -> Double { hypot(p.x, p.y) }
  private static func normal(_ p: Point) -> Point {
    let magnitude = length(p)
    return magnitude > 0 ? p / magnitude : .zero
  }
  private static func leftNormal(_ p: Point) -> Point { .init(p.y, -p.x) }

  private static func flatten(_ component: PathComponent, width: Double,
                              allowance: inout Int) throws -> [Vertex]? {
    guard let first = component.knots.first else { return [] }
    let tolerance = max(0.001, min(Self.tolerance * 4, max(0.01, width) * 0.1))
    var vertices = [Vertex(point: point(first.anchor), knot: true)]
    let count = component.closed ? component.knots.count : component.knots.count - 1
    for i in 0..<count {
      if i.isMultiple(of: 32) { try Task.checkCancellation() }
      let start = component.knots[i], end = component.knots[(i + 1) % component.knots.count]
      let a = point(start.anchor), b = point(start.outgoing), c = point(end.incoming), d = point(end.anchor)
      let chord = d - a
      let square = dot(chord, chord)
      func onChord(_ p: Point) -> Bool {
        let v = p - a
        if square < 1e-24 { return abs(v.x) < 1e-9 && abs(v.y) < 1e-9 }
        return (-1e-9...(1 + 1e-9)).contains(dot(v, chord) / square)
          && abs(cross(v, chord)) / sqrt(square) < 1e-9
      }
      if onChord(b) && onChord(c) {
        append(d, knot: true, to: &vertices)
      } else {
        let v = a - 2 * b + c, w = b - 2 * c + d
        let curvature = max(sqrt(dot(v,v)), sqrt(dot(w,w)))
        let size = length(b - a) + length(c - b) + length(d - c)
        let tolerance = max(0.0001, min(tolerance, size * 0.001))
        let pieces = max(1, min(65_536, Int(ceil(sqrt(0.75 * curvature / tolerance)))))
        guard pieces <= allowance else { return nil }
        allowance -= pieces
        for j in 1...pieces {
          let t = Double(j) / Double(pieces), p = 1 - t
          let start = (p * p * p) * a + (3 * p * p * t) * b
          let end = (3 * p * t * t) * c
          append(start + end + (t * t * t) * d, knot: j == pieces, to: &vertices)
        }
      }
    }
    if component.closed, vertices.count > 1,
      length(vertices[0].point - vertices[vertices.count - 1].point) < 1e-12 {
      vertices.removeLast()
    }
    return vertices
  }

  private static func append(_ point: Point, knot: Bool, to vertices: inout [Vertex]) {
    if let last = vertices.last, abs(last.point.x - point.x) < 1e-12, abs(last.point.y - point.y) < 1e-12 {
      if knot && !last.knot { vertices[vertices.count - 1] = .init(point: last.point, knot: true) }
    } else {
      vertices.append(.init(point: point, knot: knot))
    }
  }

  private static func dash(_ original: [Vertex], closed: Bool, lengths: [Double],
                           offset: Double, allowance: inout Int) throws -> [[Vertex]]? {
    guard let first = original.first else { return [] }
    let pattern = lengths.count.isMultiple(of: 2) ? lengths : lengths + lengths
    let total = pattern.reduce(0, +)
    guard total > 0 else { return [original] }
    let vertices = closed ? original + [first] : original
    var index = 0
    var left = pattern[0]
    var skip = offset.truncatingRemainder(dividingBy: total)
    if skip < 0 { skip += total }
    while skip > 0 {
      if skip < left { left -= skip; break }
      skip -= left
      index = (index + 1) % pattern.count
      left = pattern[index]
    }
    var current: [Vertex]? = index.isMultiple(of: 2) ? [first] : nil
    var runs: [[Vertex]] = []
    for i in 1..<vertices.count {
      let a = vertices[i-1].point, b = vertices[i].point
      let distance = length(b - a)
      var travelled = 0.0
      while distance - travelled > 1e-12 {
        guard allowance > 0 else { return nil }
        allowance -= 1
        if allowance.isMultiple(of: 256) { try Task.checkCancellation() }
        let step = min(left, distance - travelled)
        travelled += step
        left -= step
        let finishedSegment = distance - travelled <= 1e-12
        let tip = finishedSegment ? b : a + (b - a) * (travelled / distance)
        current?.append(.init(point: tip, knot: !finishedSegment || vertices[i].knot))
        if left <= 1e-12 {
          index = (index + 1) % pattern.count
          left = pattern[index]
          if index.isMultiple(of: 2) {
            current = [.init(point: tip, knot: true)]
          } else if let run = current {
            runs.append(run)
            current = nil
          }
        }
      }
    }
    if let run = current, run.count > 1 { runs.append(run) }
    return runs
  }

  private static func strokeEdges(_ vertices: [Vertex], closed: Bool, stroke: ShapeStroke,
                                  into edges: inout [Edge]) -> Bool {
    var points: [Vertex] = []
    for vertex in vertices {
      if let last = points.last, length(last.point - vertex.point) < 1e-9 { continue }
      points.append(vertex)
    }
    if closed, points.count > 1, length(points[0].point - points[points.count - 1].point) < 1e-9 {
      points.removeLast()
    }
    guard let first = points.first?.point else { return true }
    let radius = stroke.width * 0.5
    guard points.count > 1 else {
      if stroke.cap == .round { addPolygon(circle(first, radius), to: &edges) }
      if stroke.cap == .square {
        let square = [Point(-radius,-radius), .init(radius,-radius), .init(radius,radius), .init(-radius,radius)]
        addPolygon(square.map { first + $0 }, to: &edges)
      }
      return edges.count <= maximumEdges
    }
    let loops = closed && points.count >= 3
    let segments = loops ? points.count : points.count - 1
    let vectors = (0..<segments).map { points[($0 + 1) % points.count].point - points[$0].point }
    let directions = vectors.map(normal)
    var left: [Point] = []
    var right: [Point] = []
    for i in 0..<segments {
      let j = (i + 1) % points.count
      let a = points[i].point, b = points[j].point, n = leftNormal(directions[i]) * radius
      if left.isEmpty { left.append(a + n); right.append(a - n) }
      let hasJoin = loops || j < segments
      let cosine = hasJoin ? dot(directions[i], directions[j]) : 1
      if hasJoin && j != 0 && smooth(points[j], cosine: cosine, radius: radius,
                                       length: min(length(vectors[i]), length(vectors[j]))) {
        let next = leftNormal(directions[j]) * radius
        let offset = normal(n + next) * (radius / sqrt(max(1e-9, (1 + cosine) * 0.5)))
        left.append(b + offset)
        right.append(b - offset)
        continue
      }
      left.append(b + n)
      right.append(b - n)
      addPolygon(left + right.reversed(), to: &edges)
      left.removeAll(keepingCapacity: true)
      right.removeAll(keepingCapacity: true)
      if hasJoin {
        let corner = points[j].knot
        let join = stroke.join == .round || corner ? stroke.join : .miter
        let limit = corner ? stroke.miterLimit : Double.infinity
        addPolygon(joinPolygon(b, directions[i], directions[j], radius, join, limit), to: &edges)
      }
      if edges.count > maximumEdges { return false }
    }
    if !loops {
      addPolygon(cap(first, -directions[0], radius, stroke.cap), to: &edges)
      addPolygon(cap(points[points.count - 1].point, directions[segments - 1], radius, stroke.cap), to: &edges)
    }
    return edges.count <= maximumEdges
  }

  private static func smooth(_ vertex: Vertex, cosine: Double, radius: Double, length: Double) -> Bool {
    if vertex.knot { return cosine > 1 - 1e-12 }
    return cosine >= cos(25 * .pi / 180)
      && radius * sqrt(max(0, (1 - cosine) / (1 + cosine))) < 0.5 * length
  }

  private static func arcStep(_ radius: Double) -> Double {
    guard radius > tolerance else { return .pi / 2 }
    return min(.pi / 2, max(0.01, 2 * acos(min(1, max(-1, 1 - tolerance / radius)))))
  }

  private static func circle(_ point: Point, _ radius: Double) -> [Point] {
    let count = max(8, Int(ceil(2 * .pi / arcStep(radius))))
    let step = 2 * Double.pi / Double(count)
    let corrected = radius * sqrt(step / sin(step))
    return (0..<count).map { i in
      let angle = 2 * .pi * Double(i) / Double(count)
      return point + .init(corrected * cos(angle), corrected * sin(angle))
    }
  }

  private static func cap(_ point: Point, _ direction: Point, _ radius: Double,
                          _ cap: ShapeStroke.Cap) -> [Point] {
    switch cap {
    case .butt: return []
    case .round: return circle(point, radius)
    case .square:
      let n = leftNormal(direction) * radius, e = direction * radius
      return [point + n, point + n + e, point - n + e, point - n]
    }
  }

  private static func joinPolygon(_ point: Point, _ incoming: Point, _ outgoing: Point,
                                  _ radius: Double, _ join: ShapeStroke.Join, _ limit: Double) -> [Point] {
    let turn = cross(incoming, outgoing), cosine = dot(incoming, outgoing)
    if abs(turn) < 1e-12 && cosine > 0 { return [] }
    let side = turn > 0 ? radius : -radius
    let n1 = leftNormal(incoming) * side, n2 = leftNormal(outgoing) * side
    let a = point + n1, b = point + n2
    switch join {
    case .bevel: return [point, a, b]
    case .miter:
      let half = sqrt(max(0, (1 + cosine) * 0.5))
      if half < 1e-9 || 1 / half > limit { return [point, a, b] }
      return [point, a, point + normal(n1 + n2) * (radius / half), b]
    case .round:
      let start = atan2(n1.y, n1.x)
      var delta = atan2(n2.y, n2.x) - start
      if delta > .pi { delta -= 2 * .pi }
      if delta < -.pi { delta += 2 * .pi }
      if abs(turn) < 1e-12 { delta = cross(n1, incoming) > 0 ? .pi : -.pi }
      let end = start + delta
      let count = max(1, Int(ceil(abs(delta) / arcStep(radius))))
      let step = abs(delta) / Double(count)
      let corrected = step < 1e-9 ? radius : radius * sqrt(step / sin(step))
      let arc = (1..<count).map { i in
        let angle = start + (end - start) * Double(i) / Double(count)
        return point + .init(corrected * cos(angle), corrected * sin(angle))
      }
      return [point, a] + arc + [b]
    }
  }

  private struct Edge {
    let x0: Double
    let x1: Double
    let y0: Double
    let y1: Double
    let slope: Double
    let direction: Int
    func x(at y: Double) -> Double { x0 + (y - y0) * slope }
  }

  private static func addPolygon(_ points: [Point], to edges: inout [Edge]) {
    guard points.count >= 3 else { return }
    var area: Double = 0
    for i in points.indices { area += cross(points[i], points[(i + 1) % points.count]) }
    guard abs(area * 0.5) >= 1e-12 else { return }
    let contour = area < 0 ? Array(points.reversed()) : points
    for i in contour.indices {
      let a = contour[i], b = contour[(i + 1) % contour.count]
      guard a.y != b.y else { continue }
      let (p, q, direction) = a.y < b.y ? (a, b, 1) : (b, a, -1)
      edges.append(.init(x0: p.x, x1: q.x, y0: p.y, y1: q.y, slope: (q.x - p.x) / (q.y - p.y),
                         direction: direction))
    }
  }

  private struct IntervalEdge {
    let top: Double
    let bottom: Double
    let direction: Int
    var middle: Double { 0.5 * (top + bottom) }
  }

  private static func cover(_ a: Double, _ b: Double, left: Int, edges: [Edge], depth: Int,
                            intervalBudget: inout Int, cells: inout [Float]) throws -> Bool {
    let height = b - a
    if height <= 1e-12 { return true }
    intervalBudget -= edges.count + 1
    guard intervalBudget > 0 else { return false }
    let mid = 0.5 * (a + b)
    let band = edges.lazy.filter { $0.y0 <= mid && $0.y1 >= mid }
      .map { IntervalEdge(top: $0.x(at: a), bottom: $0.x(at: b), direction: $0.direction) }
      .sorted { $0.middle < $1.middle }
    if depth < 24 && band.count > 1 {
      for i in 1..<band.count {
        let top = band[i - 1].top - band[i].top
        let bottom = band[i - 1].bottom - band[i].bottom
        if top > 1e-9 || bottom > 1e-9 {
          let t = abs(top - bottom) > 1e-15 ? top / (top - bottom) : 0.5
          let y = a + height * min(1, max(0, t))
          let split = y <= a + 1e-9 || y >= b - 1e-9 ? mid : y
          return try cover(a, split, left: left, edges: edges, depth: depth + 1,
                           intervalBudget: &intervalBudget, cells: &cells)
            && cover(split, b, left: left, edges: edges, depth: depth + 1,
                     intervalBudget: &intervalBudget, cells: &cells)
        }
      }
    }
    var winding = 0
    for edge in band {
      let wasInside = winding != 0
      winding += edge.direction
      let inside = winding != 0
      if inside != wasInside {
        addBoundary(edge, left: left, height: height, sign: inside ? 1 : -1, to: &cells)
      }
    }
    return true
  }

  private static func addBoundary(_ edge: IntervalEdge, left: Int, height: Double, sign: Double,
                                  to cells: inout [Float]) {
    var start = min(edge.top, edge.bottom) - Double(left)
    let stop = max(edge.top, edge.bottom) - Double(left)
    let span = stop - start
    func intervalHeight(_ a: Double, _ b: Double) -> Double {
      span > 1e-12 ? height * (b - a) / span : height
    }
    if start < 0 {
      cells[0] += Float(sign * intervalHeight(start, min(stop, 0)))
      if stop <= 0 { return }
      start = 0
    }
    let width = Double(cells.count - 1)
    guard start < width else { return }
    if span <= 1e-12 {
      let column = floor(start), fraction = start - column
      cells[Int(column)] += Float(sign * height * (1 - fraction))
      cells[Int(column) + 1] += Float(sign * height * fraction)
      return
    }
    let end = min(stop, width)
    while start < end {
      let column = floor(start)
      let next = min(column + 1, end)
      let h = intervalHeight(start, next)
      let fraction = 0.5 * (start + next) - column
      cells[Int(column)] += Float(sign * h * (1 - fraction))
      cells[Int(column) + 1] += Float(sign * h * fraction)
      start = next
    }
  }
}
