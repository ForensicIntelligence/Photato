import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

struct RawBrushTip: Equatable {
  var size: Double
  var feather: Double
  var flow: Double
  var density: Double
  var autoMask: Bool
  var radiusOverride: Double? = nil

  // Measurements use a radius relative to sensor width and a nonlinear
  // center weight. The three reference feather settings are 0, 50 and 100.
  var hardRadius: Double { 0.049973 * pow(size / 10, 1.03042) }
  var radius: Double {
    let softness = feather / 100
    return radiusOverride ?? hardRadius * (1 + 1.1424 * softness + 0.40827 * softness * softness)
  }
  var centerWeight: Double { pow(1 - feather / 100, 2.6247) }

  static let paint = Self(size: 30, feather: 100, flow: 50, density: 100, autoMask: false)
  static let erase = Self(size: 10, feather: 0, flow: 50, density: 0, autoMask: false)
}

/// Sample at constant arc length. Carry unused distance across mouse events so
/// the paint density does not depend on mouse frequency or zoom.
struct RawBrushStrokeDraft {
  let mode: ToolCursor.RawBrushMode
  let tip: RawBrushTip
  let sensor: CGSize
  let viewport: CGSize
  private(set) var dabs: [RawBrushMask.Dab]
  private var lastPoint: PathPoint
  private var remaining: Double
  private let id = UUID()
  private var spacing: Double { tip.radius * sensor.width * 0.2 }

  init(mode: ToolCursor.RawBrushMode, tip: RawBrushTip, sensor: CGSize, viewport: CGSize, start: PathPoint) {
    self.mode = mode
    self.tip = tip
    self.sensor = sensor
    self.viewport = viewport
    lastPoint = start
    remaining = tip.radius * sensor.width * 0.2
    dabs = [.init(point: start, samplesColor: tip.autoMask)]
  }

  mutating func append(_ next: PathPoint) -> Bool {
    guard dabs.count < RawBrushMask.maximumDabsPerStroke else { return false }
    let start = lastPoint
    lastPoint = next
    let dx = next.x - start.x, dy = next.y - start.y
    let length = hypot(dx * sensor.width, dy * sensor.height)
    guard length >= remaining else {
      remaining -= length
      return false
    }
    let countBefore = dabs.count
    var offset = remaining
    while offset <= length, dabs.count < RawBrushMask.maximumDabsPerStroke {
      let t = offset / length
      let point = PathPoint(start.x + dx * t, start.y + dy * t)
      dabs.append(.init(point: point, samplesColor: tip.autoMask))
      offset += spacing
    }
    remaining = max(0, offset - length)
    return dabs.count != countBefore
  }

  func stroke() -> RawBrushMask.Stroke? {
    let density = mode == .erase ? 0 : tip.density / 100
    guard tip.flow > 0, mode == .erase || density > 0 else { return nil }
    return try? RawBrushMask.Stroke(id: id, radius: tip.radius, centerWeight: tip.centerWeight,
      flow: tip.flow / 100, density: density, dabs: dabs)
  }
}

struct RawBrushMaskCanvas: NSViewRepresentable {
  let layout: RawGeometryLayout
  let paint: RawBrushTip
  let erase: RawBrushTip
  let erasing: Bool
  let canErase: Bool
  let onDraft: (RawBrushMask.Stroke?) -> Void
  let commit: (RawBrushMask.Stroke) -> Void
  let key: (NSEvent) -> Bool
  let stop: () -> Void
  var showGuides = true
  var objectGuide = false
  var lensRefinement = false

  func makeNSView(context: Context) -> CanvasView {
    let view = CanvasView()
    view.setAccessibilityElement(true)
    view.setAccessibilityRole(.group)
    if lensRefinement {
      view.setAccessibilityLabel("Refine the Lens Blur focus on the Camera Raw preview")
      view.setAccessibilityHelp("Drag to paint with the selected Focus or Blur brush.")
    } else {
      view.setAccessibilityLabel(objectGuide ? "Brush over an object on the Camera Raw preview" : "Paint a mask on the Camera Raw preview")
      view.setAccessibilityHelp(objectGuide ? "Paint a guide stroke over the area you want to detect." :
        "Drag to paint. Hold Option to erase from an existing Brush component.")
    }
    return view
  }

  func updateNSView(_ view: CanvasView, context: Context) {
    view.configuration = self
    view.refreshToolCursor()
    view.refreshFootprint()
  }

  final class CanvasView: ModifierCursorView {
    var configuration: RawBrushMaskCanvas?
    private var draft: RawBrushStrokeDraft?
    private var pointer: CGPoint?
    private var footprint: NSBezierPath?
    private var moveTracking: NSTrackingArea?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var toolCursor: ToolCursor { mode.cursor }

    private var mode: ToolCursor.RawBrushMode {
      if let draft { return draft.mode }
      guard let configuration else { return .unavailable }
      return .init((configuration.objectGuide || configuration.lensRefinement) ? [] : cursorModifiers, erasing: configuration.erasing, canErase: configuration.canErase)
    }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      // The canvas appears only when the user explicitly arms this tool.
      if let window, window.isKeyWindow { window.makeFirstResponder(self) }
    }

    override func updateTrackingAreas() {
      super.updateTrackingAreas()
      if let moveTracking { removeTrackingArea(moveTracking) }
      let region = NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect],
        owner: self)
      addTrackingArea(region)
      moveTracking = region
    }

    override func mouseEntered(with event: NSEvent) {
      super.mouseEntered(with: event)
      updatePointer(event)
    }

    override func mouseMoved(with event: NSEvent) {
      super.mouseMoved(with: event)
      updatePointer(event)
    }

    override func mouseExited(with event: NSEvent) {
      super.mouseExited(with: event)
      pointer = nil
      refreshFootprint()
    }

    override func updateCursorModifiers(_ flags: NSEvent.ModifierFlags) {
      super.updateCursorModifiers(flags)
      refreshFootprint()
    }

    override func clearCursorInput() {
      if draft != nil { cancelDraft() }
      pointer = nil
      refreshFootprint()
      super.clearCursorInput()
    }

    override func keyDown(with event: NSEvent) {
      if event.keyCode == 53 {
        if draft != nil { cancelDraft() }
        else { configuration?.stop() }
      } else if draft == nil, configuration?.key(event) == true {
        return
      } else {
        super.keyDown(with: event)
      }
    }

    override func mouseDown(with event: NSEvent) {
      guard let configuration else { return }
      let point = convert(event.locationInWindow, from: nil)
      guard let source = sensorPoint(point, with: configuration.layout, inset: false) else { return }
      let mode = ToolCursor.RawBrushMode((configuration.objectGuide || configuration.lensRefinement) ? [] : event.modifierFlags, erasing: configuration.erasing,
        canErase: configuration.canErase)
      guard mode != .unavailable else { return }
      let tip = mode == .erase ? configuration.erase : configuration.paint
      guard tip.flow > 0, mode == .erase || tip.density > 0 else { return }
      window?.makeFirstResponder(self)
      draft = RawBrushStrokeDraft(mode: mode, tip: tip,
        sensor: CGSize(width: configuration.layout.width, height: configuration.layout.height),
        viewport: bounds.size, start: source)
      beginCursorGesture(event)
      updatePointer(event)
      configuration.onDraft(draft?.stroke())
    }

    override func mouseDragged(with event: NSEvent) {
      updatePointer(event)
      guard let configuration, addSample(event, with: configuration.layout) else { return }
      configuration.onDraft(draft?.stroke())
    }

    override func mouseUp(with event: NSEvent) {
      guard let configuration else { return }
      _ = addSample(event, with: configuration.layout)
      let stroke = draft?.stroke()
      draft = nil
      endCursorGesture(event)
      updatePointer(event)
      if let stroke { configuration.commit(stroke) }
      configuration.onDraft(nil)
    }

    private func cancelDraft() {
      draft = nil
      configuration?.onDraft(nil)
      refreshToolCursor()
    }

    private func addSample(_ event: NSEvent, with layout: RawGeometryLayout) -> Bool {
      guard let draft else { return false }
      guard draft.viewport == bounds.size, draft.sensor == CGSize(width: layout.width, height: layout.height) else {
        cancelDraft()
        return false
      }
      let point = convert(event.locationInWindow, from: nil)
      guard let source = sensorPoint(point, with: layout, inset: true) else { return false }
      return self.draft?.append(source) == true
    }

    private func sensorPoint(_ point: CGPoint, with layout: RawGeometryLayout, inset: Bool) -> PathPoint? {
      guard bounds.width > 0, bounds.height > 0 else { return nil }
      let output = PathPoint(point.x / bounds.width, point.y / bounds.height)
      guard let source = try? layout.source(output) else { return nil }
      if inset { return PathPoint(min(1, max(0, source.x)), min(1, max(0, source.y))) }
      guard (0...1).contains(source.x), (0...1).contains(source.y) else { return nil }
      return source
    }

    private func updatePointer(_ event: NSEvent) {
      let point = convert(event.locationInWindow, from: nil)
      pointer = visibleRect.contains(point) ? point : nil
      refreshFootprint()
    }

    func refreshFootprint() {
      let previous = footprint
      footprint = nil
      if let configuration, configuration.showGuides, let pointer, mode != .unavailable,
        let center = sensorPoint(pointer, with: configuration.layout, inset: false) {
        let tip = draft?.tip ?? (mode == .erase ? configuration.erase : configuration.paint)
        let path = NSBezierPath()
        addCircle(radius: tip.radius, center: center, layout: configuration.layout, to: path)
        if tip.feather > 1 {
          addCircle(radius: tip.hardRadius, center: center, layout: configuration.layout, to: path)
        }
        footprint = path
      }
      for path in [previous, footprint].compactMap({ $0 }) {
        setNeedsDisplay(path.bounds.insetBy(dx: -3, dy: -3))
      }
    }

    private func addCircle(radius: Double, center: PathPoint, layout: RawGeometryLayout, to path: NSBezierPath) {
      let vertical = radius * Double(layout.width) / Double(layout.height)
      let points = (0..<32).compactMap { step -> CGPoint? in
        let angle = Double(step) * .pi / 16
        let sensor = PathPoint(center.x + cos(angle) * radius, center.y + sin(angle) * vertical)
        guard let output = try? layout.output(sensor) else { return nil }
        return CGPoint(x: output.x * bounds.width, y: output.y * bounds.height)
      }
      guard points.count == 32, let first = points.first else { return }
      path.move(to: first)
      for point in points.dropFirst() { path.line(to: point) }
      path.close()
    }

    override func draw(_ dirtyRect: NSRect) {
      super.draw(dirtyRect)
      guard let footprint else { return }
      NSColor.black.setStroke()
      footprint.lineWidth = 2.5
      footprint.stroke()
      NSColor.white.setStroke()
      footprint.lineWidth = 1
      footprint.stroke()
    }
  }
}
