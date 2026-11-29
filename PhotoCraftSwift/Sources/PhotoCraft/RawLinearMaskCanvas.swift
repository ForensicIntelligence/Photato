import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

struct RawLinearMaskCanvas: View {
  let layout: RawGeometryLayout
  let selection: RawLinearMask?
  let drawing: Bool
  let showOverlay: Bool
  let focusCanvas: () -> Void
  let commit: (RawLinearMask) -> Void

  private enum EditMode: Equatable { case create, full, zero, move }
  private struct Edit {
    let mode: EditMode
    let start: PathPoint
    let initial: RawLinearMask
    var current: RawLinearMask
  }
  @State private var edit: Edit?
  @State private var pointer = CGPoint(x: -100, y: -100)

  private var sensorSize: CGSize { CGSize(width: layout.width, height: layout.height) }

  var body: some View {
    Canvas { context, size in
      guard let mask = edit?.current ?? selection else { return }
      if showOverlay, mask.enabled { paintOverlay(mask, size: size, context: context) }
      guard let full = display(mask.full, in: size), let zero = display(mask.zero, in: size) else { return }
      let center = CGPoint(x: (full.x + zero.x) / 2, y: (full.y + zero.y) / 2)
      var handle = Path()
      handle.move(to: full)
      handle.addLine(to: zero)
      context.stroke(handle, with: .color(.black.opacity(0.75)), lineWidth: 3)
      context.stroke(handle, with: .color(.white), lineWidth: 1)
      for (point, color) in [(full, Color.orange), (zero, Color.cyan), (center, Color.white)] {
        let marker = Path(ellipseIn: CGRect(x: point.x - 5, y: point.y - 5, width: 10, height: 10))
        context.fill(marker, with: .color(color))
        context.stroke(marker, with: .color(.black), lineWidth: 1)
      }
    }
    .contentShape(Rectangle())
    .allowsHitTesting(drawing || selection != nil)
    .accessibilityLabel("Linear Gradient on the RAW preview")
    .overlay {
      GeometryReader { proxy in
        Color.clear.contentShape(Rectangle())
          .gesture(drag(in: proxy.size))
          .onContinuousHover { phase in
            switch phase {
            case .active(let point): pointer = point
            case .ended: pointer = CGPoint(x: -100, y: -100)
            }
          }
          .toolCursor { _ in cursor(in: proxy.size) }
      }
    }
    .clipped()
    .onChange(of: drawing) { _, _ in edit = nil }
    .onChange(of: selection?.id) { _, _ in edit = nil }
  }

  private func cursor(in size: CGSize) -> ToolCursor {
    if let edit, edit.mode == .move { return .closedHand }
    if drawing || edit != nil { return .crosshair }
    guard let mask = selection, let first = display(mask.full, in: size),
      let last = display(mask.zero, in: size) else { return .arrow }
    if hypot(pointer.x - first.x, pointer.y - first.y) <= 16
      || hypot(pointer.x - last.x, pointer.y - last.y) <= 16 { return .crosshair }
    let center = CGPoint(x: (first.x + last.x) / 2, y: (first.y + last.y) / 2)
    return hypot(pointer.x - center.x, pointer.y - center.y) <= 18 ? .openHand : .arrow
  }

  private func drag(in size: CGSize) -> some Gesture {
    DragGesture(minimumDistance: 3).onChanged { value in
      guard let start = source(value.startLocation, in: size), let point = source(value.location, in: size) else { return }
      if edit == nil {
        if drawing {
          focusCanvas()
          let initial = RawLinearMask(name: "Mask", full: start, zero: point)
          edit = Edit(mode: .create, start: start, initial: initial, current: initial)
        } else if let mask = selection, let full = display(mask.full, in: size), let zero = display(mask.zero, in: size) {
          let center = CGPoint(x: (full.x + zero.x) / 2, y: (full.y + zero.y) / 2)
          let mode: EditMode
          if hypot(full.x - value.startLocation.x, full.y - value.startLocation.y) <= 16 { mode = .full }
          else if hypot(zero.x - value.startLocation.x, zero.y - value.startLocation.y) <= 16 { mode = .zero }
          else if hypot(center.x - value.startLocation.x, center.y - value.startLocation.y) <= 18 { mode = .move }
          else { return }
          focusCanvas()
          edit = Edit(mode: mode, start: start, initial: mask, current: mask)
        }
      }
      guard var edit else { return }
      switch edit.mode {
      case .create, .zero: edit.current.zero = point
      case .full: edit.current.full = point
      case .move:
        let dx = min(3 - max(edit.initial.full.x, edit.initial.zero.x),
          max(-2 - min(edit.initial.full.x, edit.initial.zero.x), point.x - edit.start.x))
        let dy = min(3 - max(edit.initial.full.y, edit.initial.zero.y),
          max(-2 - min(edit.initial.full.y, edit.initial.zero.y), point.y - edit.start.y))
        edit.current.full = PathPoint(edit.initial.full.x + dx, edit.initial.full.y + dy)
        edit.current.zero = PathPoint(edit.initial.zero.x + dx, edit.initial.zero.y + dy)
      }
      self.edit = edit
    }.onEnded { _ in
      guard let result = edit?.current else { return }
      edit = nil
      if (try? result.validate()) != nil { commit(result) }
    }
  }

  private func display(_ point: PathPoint, in size: CGSize) -> CGPoint? {
    guard let normalized = try? layout.output(point) else { return nil }
    return CGPoint(x: normalized.x * size.width, y: normalized.y * size.height)
  }

  private func source(_ point: CGPoint, in size: CGSize) -> PathPoint? {
    guard size.width > 0, size.height > 0,
      let normalized = try? layout.source(PathPoint(point.x / size.width, point.y / size.height)) else { return nil }
    return PathPoint(min(3, max(-2, normalized.x)), min(3, max(-2, normalized.y)))
  }

  private func paintOverlay(_ mask: RawLinearMask, size: CGSize, context: GraphicsContext) {
    let corners = [PathPoint(0, 0), PathPoint(1, 0), PathPoint(1, 1), PathPoint(0, 1)]
    let sensor = sensorSize
    let divisions = 24
    // Project the bands of the sensor mask. A perspective correction maps
    // their edges to lines while keeping the coverage anchored to the RAW.
    for band in 0...divisions + 1 {
      let polygon: [PathPoint]
      let progress: Double
      if band == 0 {
        polygon = clip(corners, at: 0, below: true, mask: mask, sensor: sensor)
        progress = 0
      } else if band == divisions + 1 {
        polygon = clip(corners, at: 1, below: false, mask: mask, sensor: sensor)
        progress = 1
      } else {
        let low = Double(band - 1) / Double(divisions), high = Double(band) / Double(divisions)
        let above = clip(corners, at: low, below: false, mask: mask, sensor: sensor)
        polygon = clip(above, at: high, below: true, mask: mask, sensor: sensor)
        progress = (low + high) / 2
      }
      let points = polygon.compactMap { display($0, in: size) }
      guard points.count == polygon.count, points.count >= 3 else { continue }
      let sample = mask.full.interpolated(to: mask.zero, at: progress)
      let opacity = Double(mask.coverage(at: sample, size: sensor)) * 0.38
      if opacity > 0 {
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        context.fill(path, with: .color(.red.opacity(opacity)))
      }
    }
  }

  private func clip(_ polygon: [PathPoint], at threshold: Double, below: Bool,
    mask: RawLinearMask, sensor: CGSize) -> [PathPoint] {
    guard let first = polygon.first else { return [] }
    var result: [PathPoint] = []
    let sign = below ? 1.0 : -1.0
    for (a, b) in zip(polygon, polygon.dropFirst() + [first]) {
      let p = (mask.progress(at: a, size: sensor) - threshold) * sign
      let q = (mask.progress(at: b, size: sensor) - threshold) * sign
      if p <= 0 { result.append(a) }
      if (p <= 0) != (q <= 0) { result.append(a.interpolated(to: b, at: p / (p - q))) }
    }
    return result
  }
}

struct RawRadialMaskCanvas: View {
  let layout: RawGeometryLayout
  let selection: RawLocalMask?
  let drawing: Bool
  let showOverlay: Bool
  let feather: Double
  let focusCanvas: () -> Void
  let commit: (RawLocalMask) -> Void

  private struct Edit {
    let mode: ToolCursor.RawRadialDrag
    let constrained: Bool
    let start: PathPoint
    let initial: RawLocalMask
    var current: RawLocalMask
  }

  @State private var edit: Edit?
  @State private var pointer = CGPoint(x: -100, y: -100)

  private var sensor: CGSize { CGSize(width: layout.width, height: layout.height) }

  var body: some View {
    Canvas { context, size in
      guard let mask = edit?.current ?? selection, let geometry = geometry(of: mask) else { return }
      if showOverlay, mask.enabled { drawOverlay(mask, geometry: geometry, in: size, context: context) }
      let outline = ellipse(geometry, radius: 1, in: size)
      context.stroke(outline, with: .color(.black.opacity(0.8)), lineWidth: 3)
      context.stroke(outline, with: .color(.white), lineWidth: 1)
      let handles = handles(for: geometry, in: size)
      if let bottom = display(geometry.point(x: 0, y: 1), in: size),
        let rotation = handles.first(where: { $0.0 == .rotate })?.1 {
        context.stroke(Path { $0.move(to: bottom); $0.addLine(to: rotation) }, with: .color(.white), lineWidth: 1)
      }
      for (_, point) in handles {
        let circle = Path(ellipseIn: CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8))
        context.fill(circle, with: .color(.white))
        context.stroke(circle, with: .color(.black), lineWidth: 1)
      }
    }
    .accessibilityLabel("Radial Gradient on the RAW preview")
    .contentShape(Rectangle())
    .allowsHitTesting(drawing || selection != nil)
    .overlay {
      GeometryReader { proxy in
        Color.clear.contentShape(Rectangle())
          .gesture(drag(in: proxy.size))
          .onContinuousHover { phase in
            switch phase {
            case .active(let point): pointer = point
            case .ended: pointer = CGPoint(x: -100, y: -100)
            }
          }
          .toolCursor { flags in
            if let edit { return edit.mode.cursor(constrained: edit.constrained, active: true) }
            return hit(pointer, in: proxy.size)?.cursor(constrained: ToolCursor.RawRadialDrag.constrains(flags), active: false) ?? .arrow
          }
      }
    }
    .clipped()
    .onChange(of: drawing) { _, _ in edit = nil }
    .onChange(of: selection?.id) { _, _ in edit = nil }
  }

  private func geometry(of mask: RawLocalMask) -> RawRadialGeometry? {
    mask.radial?.geometry(full: mask.full, zero: mask.zero, in: sensor)
  }

  private func display(_ point: PathPoint, in size: CGSize) -> CGPoint? {
    guard let normalized = try? layout.output(point) else { return nil }
    return CGPoint(x: normalized.x * size.width, y: normalized.y * size.height)
  }

  private func source(_ point: CGPoint, in size: CGSize) -> PathPoint? {
    guard size.width > 0, size.height > 0,
      let normalized = try? layout.source(PathPoint(point.x / size.width, point.y / size.height)) else { return nil }
    return PathPoint(min(3, max(-2, normalized.x)), min(3, max(-2, normalized.y)))
  }

  private func handles(for geometry: RawRadialGeometry, in size: CGSize) -> [(ToolCursor.RawRadialDrag, CGPoint)] {
    let axes: [(ToolCursor.RawRadialDrag, Double, Double)] = [
      (.resizeX, -1, 0), (.resizeX, 1, 0), (.resizeY, 0, -1), (.resizeY, 0, 1), (.move, 0, 0)
    ]
    var points = axes.compactMap { mode, x, y in display(geometry.point(x: x, y: y), in: size).map { (mode, $0) } }
    if let center = display(geometry.center, in: size), let bottom = display(geometry.point(x: 0, y: 1), in: size) {
      let dx = bottom.x - center.x, dy = bottom.y - center.y
      let length = hypot(dx, dy)
      if length > 0.001 {
        points.append((.rotate, CGPoint(x: bottom.x + dx * 24 / length, y: bottom.y + dy * 24 / length)))
      }
    }
    return points
  }

  private func hit(_ location: CGPoint, in size: CGSize) -> ToolCursor.RawRadialDrag? {
    if drawing { return .create }
    guard let selection, let geometry = geometry(of: selection) else { return nil }
    return handles(for: geometry, in: size).first {
      hypot($0.1.x - location.x, $0.1.y - location.y) <= 13
    }?.0
  }

  private func drag(in size: CGSize) -> some Gesture {
    DragGesture(minimumDistance: 3).onChanged { value in
      guard let start = source(value.startLocation, in: size), let point = source(value.location, in: size) else { return }
      if edit == nil {
        guard let mode = hit(value.startLocation, in: size) else { return }
        focusCanvas()
        let initial = selection ?? RawLocalMask(name: "Mask", gradientName: "Radial Gradient 1",
          full: start, zero: point, radial: RawRadialGradient(feather: feather))
        edit = Edit(mode: mode, constrained: ToolCursor.RawRadialDrag.constrains(NSEvent.modifierFlags), start: start,
          initial: initial, current: initial)
      }
      guard var edit else { return }
      edit.current = editedMask(edit, to: point)
      self.edit = edit
    }.onEnded { _ in
      guard let mask = edit?.current else { return }
      edit = nil
      if (try? mask.validate()) != nil, geometry(of: mask) != nil { commit(mask) }
    }
  }

  private func editedMask(_ edit: Edit, to point: PathPoint) -> RawLocalMask {
    if edit.mode == .create {
      let dx = (point.x - edit.start.x) * sensor.width
      let dy = (point.y - edit.start.y) * sensor.height
      let radius = hypot(dx, dy)
      let radii = edit.constrained ? CGSize(width: radius, height: radius) :
        CGSize(width: max(0.5, abs(dx) * sqrt(2)), height: max(0.5, abs(dy) * sqrt(2)))
      return mask(edit.initial, centeredAt: edit.start, radii: radii, angle: 0)
    }

    guard let geometry = geometry(of: edit.initial), let radial = edit.initial.radial else { return edit.initial }
    var center = geometry.center
    var radii = geometry.radii
    var angle = radial.angleDegrees
    switch edit.mode {
    case .create: break
    case .move:
      var dx = point.x - edit.start.x
      var dy = point.y - edit.start.y
      if edit.constrained {
        if abs(dx * sensor.width) >= abs(dy * sensor.height) { dy = 0 }
        else { dx = 0 }
      }
      center = PathPoint(center.x + dx, center.y + dy)
    case .resizeX, .resizeY:
      let location = geometry.axes(at: point)
      if edit.mode == .resizeX {
        radii.width = max(0.5, abs(location.x))
        if edit.constrained { radii.height = radii.width * geometry.radii.height / geometry.radii.width }
      } else {
        radii.height = max(0.5, abs(location.y))
        if edit.constrained { radii.width = radii.height * geometry.radii.width / geometry.radii.height }
      }
    case .rotate:
      func direction(_ location: PathPoint) -> Double {
        atan2((location.y - center.y) * sensor.height, (location.x - center.x) * sensor.width)
      }
      angle += (direction(point) - direction(edit.start)) * 180 / .pi
      if edit.constrained { angle = (angle / 15).rounded() * 15 }
      angle = angle.remainder(dividingBy: 360)
    }
    return mask(edit.initial, centeredAt: center, radii: radii, angle: angle)
  }

  private func mask(_ initial: RawLocalMask, centeredAt center: PathPoint, radii: CGSize, angle: Double) -> RawLocalMask {
    let geometry = RawRadialGeometry(center: center, radii: radii, size: sensor, angleDegrees: angle)
    var result = initial
    result.full = geometry.point(x: -1, y: -1)
    result.zero = geometry.point(x: 1, y: 1)
    result.radial?.angleDegrees = angle
    return (try? result.validate()) != nil ? result : initial
  }

  private func ellipse(_ geometry: RawRadialGeometry, radius: Double, in size: CGSize) -> Path {
    let vertices = (0..<64).compactMap { step in
      let angle = Double(step) * .pi / 32
      return display(geometry.point(x: radius * cos(angle), y: radius * sin(angle)), in: size)
    }
    return Path {
      $0.addLines(vertices)
      $0.closeSubpath()
    }
  }

  private func drawOverlay(_ mask: RawLocalMask, geometry: RawRadialGeometry, in size: CGSize, context: GraphicsContext) {
    if mask.inverted {
      var exterior = Path(CGRect(origin: .zero, size: size))
      exterior.addPath(ellipse(geometry, radius: geometry.outerRadius, in: size))
      context.fill(exterior, with: .color(.red.opacity(0.38)), style: FillStyle(eoFill: true))
    }
    var innerRadius = 0.0
    var inner = Path()
    for outerRadius in geometry.featherBoundaries where outerRadius > innerRadius {
      let outer = ellipse(geometry, radius: outerRadius, in: size)
      var region = outer
      region.addPath(inner)
      let sample = geometry.point(x: (innerRadius + outerRadius) / 2, y: 0)
      let opacity = Double(mask.coverage(at: sample, size: sensor, radialGeometry: geometry)) * 0.38
      if opacity > 0 { context.fill(region, with: .color(.red.opacity(opacity)), style: FillStyle(eoFill: true)) }
      inner = outer
      innerRadius = outerRadius
    }
  }
}
