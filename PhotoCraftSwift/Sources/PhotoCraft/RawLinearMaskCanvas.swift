import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

struct RawLinearMaskCanvas: View {
  let layout: RawGeometryLayout
  let selection: RawLinearMask?
  let drawing: Bool
  let showOverlay: Bool
  let showGuides: Bool
  let photo: CGImage
  let appearance: RawMaskOverlayAppearance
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
      if showOverlay, mask.enabled, let alpha = RawMaskPreviewRaster.alpha(layout: layout, size: size,
        maximumSide: edit == nil ? 256 : 96, sample: { mask.coverage(at: $0, size: sensorSize) }) {
        appearance.draw(in: context, size: size, photo: photo, alpha: alpha)
      }
      guard showGuides else { return }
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
    .accessibilityLabel("Linear Gradient on the Camera Raw preview")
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
    .allowsHitTesting(drawing || (showGuides && selection != nil))
    .clipped()
    .onChange(of: showGuides) { _, visible in
      if !visible, !drawing { edit = nil }
    }
    .onChange(of: drawing) { _, _ in edit = nil }
    .onChange(of: selection?.id) { _, _ in edit = nil }
  }

  private func cursor(in size: CGSize) -> ToolCursor {
    if let edit, edit.mode == .move { return .closedHand }
    if drawing || edit != nil { return .crosshair }
    guard showGuides, let mask = selection, let first = display(mask.full, in: size),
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
        } else if showGuides, let mask = selection, let full = display(mask.full, in: size), let zero = display(mask.zero, in: size) {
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
}

struct RawRadialMaskCanvas: View {
  let layout: RawGeometryLayout
  let selection: RawLocalMask?
  let drawing: Bool
  let showOverlay: Bool
  let showGuides: Bool
  let photo: CGImage
  let appearance: RawMaskOverlayAppearance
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
      if showOverlay, mask.enabled, let alpha = RawMaskPreviewRaster.alpha(layout: layout, size: size,
        maximumSide: edit == nil ? 256 : 96, sample: { mask.coverage(at: $0, size: sensor, radialGeometry: geometry) }) {
        appearance.draw(in: context, size: size, photo: photo, alpha: alpha)
      }
      guard showGuides else { return }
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
    .accessibilityLabel("Radial Gradient on the Camera Raw preview")
    .contentShape(Rectangle())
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
    .allowsHitTesting(drawing || (showGuides && selection != nil))
    .clipped()
    .onChange(of: showGuides) { _, visible in
      if !visible, !drawing { edit = nil }
    }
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
    guard showGuides, let selection, let geometry = geometry(of: selection) else { return nil }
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
}
