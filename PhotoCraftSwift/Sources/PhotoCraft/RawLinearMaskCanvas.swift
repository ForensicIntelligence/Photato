import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

struct RawLinearMaskCanvas: View {
  let layout: RawGeometryLayout
  let selection: RawLinearMask?
  let drawing: Bool
  let showOverlay: Bool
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
          let initial = RawLinearMask(name: "Mask", full: start, zero: point)
          edit = Edit(mode: .create, start: start, initial: initial, current: initial)
        } else if let mask = selection, let full = display(mask.full, in: size), let zero = display(mask.zero, in: size) {
          let center = CGPoint(x: (full.x + zero.x) / 2, y: (full.y + zero.y) / 2)
          let mode: EditMode
          if hypot(full.x - value.startLocation.x, full.y - value.startLocation.y) <= 16 { mode = .full }
          else if hypot(zero.x - value.startLocation.x, zero.y - value.startLocation.y) <= 16 { mode = .zero }
          else if hypot(center.x - value.startLocation.x, center.y - value.startLocation.y) <= 18 { mode = .move }
          else { return }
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
