import AppKit
import PhotoCraftCore
import SwiftUI

enum RawCropAspect: String, CaseIterable {
  case full = "Full"
  case free = "Unlocked"
  case locked = "Locked"
  case original = "As Shot"
  case square = "1 × 1"
  case fourFive = "4 × 5"
  case letter = "8.5 × 11"
  case fiveSeven = "5 × 7"
  case twoThree = "2 × 3"
  case fourThree = "4 × 3"
  case sixteenNine = "16 × 9"
  case sixteenTen = "16 × 10"
  case custom = "Custom"

  func preset(for size: CGSize) -> RawCropRatio? {
    let dimensions: (Float, Float)
    switch self {
    case .full, .free, .locked, .custom: return nil
    case .original: dimensions = (Float(size.width), Float(size.height))
    case .square: dimensions = (1, 1)
    case .fourFive: dimensions = (4, 5)
    case .letter: dimensions = (8.5, 11)
    case .fiveSeven: dimensions = (5, 7)
    case .twoThree: dimensions = (2, 3)
    case .fourThree: dimensions = (4, 3)
    case .sixteenNine: dimensions = (16, 9)
    case .sixteenTen: dimensions = (16, 10)
    }
    return try? RawCropRatio(width: dimensions.0, height: dimensions.1)
  }

  static func matching(_ ratio: RawCropRatio, size: CGSize) -> Self {
    if ratio == Self.original.preset(for: size) { return .original }
    return allCases.first { preset in
      guard preset != .original, let candidate = preset.preset(for: size) else { return false }
      return abs(ratio.value - candidate.value) < 0.000_001
        || abs(ratio.value - candidate.swapped.value) < 0.000_001
    } ?? .custom
  }
}

/// Interaction uses square-pixel preview coordinates. Edits are translated
/// into the source corners shared with the XMP and API writers.
struct RawCropFraming {
  let size: CGSize
  let angle: Float

  var full: CGRect { CGRect(origin: .zero, size: size) }

  func current(_ crop: RawCropBounds?) -> CGRect {
    guard let crop, let frame = try? crop.leveledFrame(width: size.width, height: size.height) else { return full }
    return frame
  }

  func fitting(_ requested: CGRect) throws -> RawCropBounds {
    let w = size.width, h = size.height
    let rotation = RawCropBounds.rotation(angle, width: w, height: h)
    let inverse = try rotation.inverted()
    let halfW = abs(inverse.a) * requested.width / 2 + abs(inverse.c) * requested.height / 2
    let halfH = abs(inverse.b) * requested.width / 2 + abs(inverse.d) * requested.height / 2
    guard halfW.isFinite, halfH.isFinite, halfW > 0, halfH > 0 else {
      throw CraftError.invalid("Choose a nonempty crop.")
    }
    let factor = min(1, w / (2 * halfW), h / (2 * halfH))
    let center = inverse.point(requested.midX, requested.midY)
    let centerX = min(w - halfW * factor, max(halfW * factor, center.x))
    let centerY = min(h - halfH * factor, max(halfH * factor, center.y))
    let leveled = rotation.point(centerX, centerY)
    let width = requested.width * factor, height = requested.height * factor
    return try RawCropBounds.fromLeveledFrame(
      CGRect(x: leveled.x - width / 2, y: leveled.y - height / 2, width: width, height: height),
      width: w, height: h, angle: angle)
  }

  static func aspect(_ ratio: Double, in frame: CGRect) -> CGRect {
    let w = min(frame.width, frame.height * ratio), h = w / ratio
    return CGRect(x: frame.midX - w / 2, y: frame.midY - h / 2, width: w, height: h)
  }

  static func straighten(_ a: CGPoint, _ b: CGPoint) -> Float? {
    guard hypot(b.x - a.x, b.y - a.y) > 1 else { return nil }
    let angle = atan2(b.y - a.y, b.x - a.x) * 180 / .pi
    return Float((angle / 90).rounded() * 90 - angle)
  }
}

struct RawCameraCropOverlay: View {
  let sourceSize: CGSize
  let crop: RawCropBounds?
  let ratio: Double?
  let straightening: Bool
  let change: (RawCropBounds) -> Void
  let changeAngle: (Float) -> Void
  let endStraightening: () -> Void

  private enum Operation { case draw, move, resize(Int), straighten }
  private struct Drag {
    let start: CGPoint
    var end: CGPoint
    let frame: CGRect
    let operation: Operation
    let ratio: Double?
    let centered: Bool
  }

  @FocusState private var focused: Bool
  @State private var drag: Drag?

  private var framing: RawCropFraming { .init(size: sourceSize, angle: crop?.angleDegrees ?? 0) }

  var body: some View {
    GeometryReader { geometry in
      let size = geometry.size
      let scale = min(size.width / sourceSize.width, size.height / sourceSize.height)
      let sourceFrame = drag.flatMap { proposed($0, framing: framing) }.map { framing.current($0) } ?? framing.current(crop)
      let display = sourceFrame.applying(.init(scaleX: scale, y: scale))
      Canvas { context, canvas in
        var shade = Path(CGRect(origin: .zero, size: canvas))
        shade.addRect(display)
        context.fill(shade, with: .color(.black.opacity(0.54)), style: FillStyle(eoFill: true))
        context.stroke(Path(display), with: .color(.white), lineWidth: 1)
        if crop != nil || drag != nil {
          var grid = Path()
          for index in 1...2 {
            let offset = CGFloat(index) / 3
            let x = display.minX + display.width * offset
            let y = display.minY + display.height * offset
            grid.move(to: CGPoint(x: x, y: display.minY)); grid.addLine(to: CGPoint(x: x, y: display.maxY))
            grid.move(to: CGPoint(x: display.minX, y: y)); grid.addLine(to: CGPoint(x: display.maxX, y: y))
          }
          context.stroke(grid, with: .color(.white.opacity(0.55)), lineWidth: 0.75)
          for point in Self.handles(display) {
            let box = CGRect(x: point.x - 3.5, y: point.y - 3.5, width: 7, height: 7)
            context.fill(Path(box), with: .color(.white))
            context.stroke(Path(box), with: .color(.black), lineWidth: 0.75)
          }
        }
        if let drag, case .straighten = drag.operation {
          var line = Path()
          line.move(to: CGPoint(x: drag.start.x * scale, y: drag.start.y * scale))
          line.addLine(to: CGPoint(x: drag.end.x * scale, y: drag.end.y * scale))
          context.stroke(line, with: .color(.yellow), lineWidth: 2)
        }
      }
      .contentShape(Rectangle())
      .gesture(DragGesture(minimumDistance: 3).onChanged { value in
        guard scale > 0 else { return }
        if drag == nil {
          focused = true
          let start = self.point(value.startLocation, scale: scale)
          let flags = NSEvent.modifierFlags
          let frame = framing.current(crop)
          let operation: Operation
          if straightening { operation = .straighten }
          else if crop != nil, let nearest = Self.handles(frame).enumerated().min(by: {
            hypot($0.element.x - start.x, $0.element.y - start.y) < hypot($1.element.x - start.x, $1.element.y - start.y)
          }), hypot(nearest.element.x - start.x, nearest.element.y - start.y) * scale <= 11 {
            operation = .resize(nearest.offset)
          } else if crop != nil, frame.contains(start) { operation = .move }
          else { operation = .draw }
          drag = .init(start: start, end: start, frame: frame, operation: operation,
            ratio: ratio ?? (flags.contains(.shift) ? frame.width / frame.height : nil), centered: flags.contains(.option))
        }
        drag?.end = self.point(value.location, scale: scale)
      }.onEnded { value in
        guard var completed = drag, scale > 0 else { return }
        drag = nil
        completed.end = point(value.location, scale: scale)
        switch completed.operation {
        case .straighten:
          if let adjustment = RawCropFraming.straighten(completed.start, completed.end) {
            changeAngle(max(-45, min(45, framing.angle + adjustment)))
          }
          endStraightening()
        default:
          if let result = proposed(completed, framing: framing) { change(result) }
        }
      })
      .toolCursor { flags in
        if let drag {
          switch drag.operation {
          case .straighten: return .symbol("ruler")
          case .move: return .closedHand
          case .draw, .resize:
            return ToolCursor.rawCrop(constrained: drag.ratio != nil, centered: drag.centered)
          }
        }
        if straightening { return .symbol("ruler") }
        return ToolCursor.rawCrop(flags, aspectLocked: ratio != nil)
      }
    }
    .focusable()
    .focused($focused)
    .accessibilityLabel("Crop frame. Use arrow keys to move the crop.")
    .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { key in
      guard let crop, !straightening else { return .ignored }
      let step: Double = key.modifiers.contains(.shift) ? 10 : 1
      let x: Double = key.key == .leftArrow ? -step : key.key == .rightArrow ? step : 0
      let y: Double = key.key == .upArrow ? -step : key.key == .downArrow ? step : 0
      if let moved = try? framing.fitting(framing.current(crop).offsetBy(dx: x, dy: y)) { change(moved) }
      return .handled
    }
  }

  private func point(_ point: CGPoint, scale: Double) -> CGPoint {
    CGPoint(x: point.x / scale, y: point.y / scale)
  }

  private static func handles(_ frame: CGRect) -> [CGPoint] {
    [CGPoint(x: frame.minX, y: frame.minY), CGPoint(x: frame.midX, y: frame.minY),
     CGPoint(x: frame.maxX, y: frame.minY), CGPoint(x: frame.maxX, y: frame.midY),
     CGPoint(x: frame.maxX, y: frame.maxY), CGPoint(x: frame.midX, y: frame.maxY),
     CGPoint(x: frame.minX, y: frame.maxY), CGPoint(x: frame.minX, y: frame.midY)]
  }

  private func proposed(_ drag: Drag, framing: RawCropFraming) -> RawCropBounds? {
    let origin = drag.start, stop = drag.end
    var rect: CGRect
    switch drag.operation {
    case .straighten: return nil
    case .move: rect = drag.frame.offsetBy(dx: stop.x - origin.x, dy: stop.y - origin.y)
    case .draw: rect = rectangle(anchor: origin, moving: stop, ratio: drag.ratio, centered: drag.centered)
    case .resize(let index):
      let frame = drag.frame
      let handles = Self.handles(frame)
      let original = handles[index]
      let delta = CGPoint(x: stop.x - origin.x, y: stop.y - origin.y)
      let opposite = handles[(index + 4) % handles.count]
      if index.isMultiple(of: 2) {
        rect = rectangle(anchor: drag.centered ? CGPoint(x: frame.midX, y: frame.midY) : opposite,
          moving: CGPoint(x: original.x + delta.x, y: original.y + delta.y), ratio: drag.ratio, centered: drag.centered)
      } else if index == 1 || index == 5 {
        let factor = drag.centered ? 2.0 : 1.0
        let height = max(1, frame.height + delta.y * (index == 1 ? -factor : factor))
        let width = drag.ratio.map { height * $0 } ?? frame.width
        let y = drag.centered ? frame.midY - height / 2 : index == 1 ? frame.maxY - height : frame.minY
        rect = CGRect(x: frame.midX - width / 2, y: y, width: width, height: height)
      } else {
        let factor = drag.centered ? 2.0 : 1.0
        let width = max(1, frame.width + delta.x * (index == 7 ? -factor : factor))
        let height = drag.ratio.map { width / $0 } ?? frame.height
        let x = drag.centered ? frame.midX - width / 2 : index == 7 ? frame.maxX - width : frame.minX
        rect = CGRect(x: x, y: frame.midY - height / 2, width: width, height: height)
      }
    }
    return try? framing.fitting(rect)
  }

  private func rectangle(anchor: CGPoint, moving: CGPoint, ratio: Double?, centered: Bool) -> CGRect {
    let dx = moving.x - anchor.x, dy = moving.y - anchor.y
    var width = max(1, abs(dx)), height = max(1, abs(dy))
    if let ratio {
      if width > height * ratio { height = width / ratio }
      else { width = height * ratio }
    }
    if centered { return CGRect(x: anchor.x - width, y: anchor.y - height, width: 2 * width, height: 2 * height) }
    return CGRect(x: dx < 0 ? anchor.x - width : anchor.x, y: dy < 0 ? anchor.y - height : anchor.y,
      width: width, height: height)
  }
}
