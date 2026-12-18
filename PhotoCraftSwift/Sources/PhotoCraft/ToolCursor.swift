import AppKit
import PhotoCraftCore
import SwiftUI

/// Cursor semantics follow the operation actually dispatched, including the mode captured at stroke start.
enum ToolCursor: Hashable {
  enum Badge: String { case add, subtract, intersect, constrain, center, constrainCenter, copy, constrainCopy, background }
  case arrow, text, pathText, crosshair, openHand, closedHand, unavailable, blockEraser
  case gunsight(Badge? = nil)
  case symbol(String, Badge? = nil)
  case selectedPixels(copy:Bool,constrained:Bool,unsnapped:Bool)

  static func pathType(available:Bool)->Self{available ? .pathText:.unavailable}
  static func selection(_ symbol: String, _ mode: SelectionMode) -> Self {
    .symbol(symbol, mode == .add ? .add : mode == .subtract ? .subtract : mode == .intersect ? .intersect : nil)
  }
  static func selectionGunsight(_ mode: SelectionMode) -> Self {
    .gunsight(mode == .add ? .add : mode == .subtract ? .subtract : mode == .intersect ? .intersect : nil)
  }
  static func marqueeCreation(symbol: String, mode: SelectionMode, repositioning: Bool) -> Self {
    repositioning ? .closedHand : selectionGunsight(mode)
  }
  static func geometry(_ flags: NSEvent.ModifierFlags) -> Badge? {
    flags.contains(.shift) ? (flags.contains(.option) ? .constrainCenter : .constrain) : flags.contains(.option) ? .center : nil
  }
  static func rawCrop(_ flags: NSEvent.ModifierFlags, aspectLocked: Bool) -> Self {
    rawCrop(constrained: aspectLocked || flags.contains(.shift), centered: flags.contains(.option))
  }
  static func rawCrop(constrained: Bool, centered: Bool) -> Self {
    let badge: Badge? = constrained ? (centered ? .constrainCenter : .constrain) : (centered ? .center : nil)
    return .symbol("crop", badge)
  }
  enum RawColorSampleMode: Equatable {
    case replace, add, remove, unavailable

    init(_ flags: NSEvent.ModifierFlags, sampleCount: Int) {
      if flags.contains(.option) { self = sampleCount > 0 ? .remove : .unavailable }
      else if flags.contains(.shift) { self = sampleCount < RawColorRange.maximumSamples ? .add : .unavailable }
      else { self = .replace }
    }

    var cursor: ToolCursor {
      switch self {
      case .replace: .symbol("eyedropper")
      case .add: .symbol("eyedropper", .add)
      case .remove: .symbol("eyedropper", .subtract)
      case .unavailable: .unavailable
      }
    }
  }

  enum RawBrushMode: Equatable {
    case paint, erase, unavailable

    init(_ flags: NSEvent.ModifierFlags, erasing: Bool, canErase: Bool) {
      let wantsErase = erasing != flags.contains(.option)
      self = wantsErase ? (canErase ? .erase : .unavailable) : .paint
    }

    var cursor: ToolCursor {
      switch self {
      case .paint: .crosshair
      case .erase: .symbol("minus")
      case .unavailable: .unavailable
      }
    }
  }

  enum RawRadialDrag: Equatable {
    case create, move, resizeX, resizeY, rotate

    static func constrains(_ flags: NSEvent.ModifierFlags) -> Bool { flags.contains(.shift) }

    func cursor(constrained: Bool, active: Bool) -> ToolCursor {
      let badge: Badge? = constrained ? .constrain : nil
      switch self {
      case .create: return constrained ? .symbol("scope", badge) : .crosshair
      case .move:
        if constrained { return .symbol("arrow.up.and.down.and.arrow.left.and.right", badge) }
        return active ? .closedHand : .openHand
      case .resizeX: return .symbol("arrow.left.and.right", badge)
      case .resizeY: return .symbol("arrow.up.and.down", badge)
      case .rotate: return .symbol("arrow.clockwise", badge)
      }
    }
  }
  static func connectsBrushStroke(_ flags: NSEvent.ModifierFlags) -> Bool {
    flags.contains(.shift) && !flags.contains(.option)
  }
  enum VanishingStrokeMode: Equatable {
    case paint, straight, sample

    init(stamp: Bool, modifiers: NSEvent.ModifierFlags) {
      if stamp && modifiers.contains(.option) { self = .sample }
      else { self = ToolCursor.connectsBrushStroke(modifiers) ? .straight : .paint }
    }

    var cursor: ToolCursor {
      if self == .sample { return .symbol("scope") }
      return .symbol("paintbrush.pointed", self == .straight ? .constrain : nil)
    }
  }
  struct MeasurementConstraint: Equatable {
    let keepAngle: Bool
    let keepLength: Bool
    let snapAngle: Bool

    init(_ flags: NSEvent.ModifierFlags) {
      keepAngle = flags.contains(.option)
      keepLength = flags.contains(.shift)
      snapAngle = flags.contains(.command) && !keepAngle
    }

    var cursor: ToolCursor {
      if keepAngle && keepLength { return .symbol("lock") }
      if keepAngle { return .symbol("arrow.left.and.right") }
      if snapAngle { return .symbol("angle", .constrain) }
      if keepLength { return .symbol("rotate.right") }
      return .symbol("ruler", .add)
    }

    func vector(from original: PathPoint, proposed: PathPoint) -> PathPoint {
      var angle = keepAngle ? atan2(original.y,original.x) : atan2(proposed.y,proposed.x)
      if snapAngle {
        let increment = Double.pi / 12
        angle = (angle / increment).rounded() * increment
      }
      let length = keepLength ? hypot(original.x,original.y) : hypot(proposed.x,proposed.y)
      return .init(cos(angle)*length,sin(angle)*length)
    }
  }
  static func vanishingMeasurement(endpoint: MeasurementConstraint?, moving: Bool,
    available: Bool, active: Bool) -> Self
  {
    if let endpoint { return endpoint.cursor }
    if moving { return active ? .closedHand : .openHand }
    return available ? .symbol("ruler") : .unavailable
  }
  @MainActor private static var cache: [Self: NSCursor] = [:]
  @MainActor var native: NSCursor {
    switch self {
    case .arrow: return .arrow
    case .text: return .iBeam
    case .pathText:
      if let value=Self.cache[self]{return value}
      let image=NSImage(size:NSSize(width:32,height:32),flipped:false){_ in
        NSCursor.iBeam.image.draw(in:NSRect(x:8,y:10,width:14,height:20))
        let path=NSBezierPath();path.move(to:.init(x:3,y:7));path.curve(to:.init(x:29,y:7),controlPoint1:.init(x:11,y:18),controlPoint2:.init(x:21,y:-4))
        NSColor.black.setStroke();path.lineWidth=3;path.stroke();NSColor.white.setStroke();path.lineWidth=1;path.stroke();return true
      }
      let value=NSCursor(image:image,hotSpot:.init(x:15,y:12));Self.cache[self]=value;return value
    case .blockEraser:
      if let cached=Self.cache[self] { return cached }
      let image=NSImage(size:NSSize(width:20,height:20),flipped:false){_ in
        let p=NSBezierPath(rect:NSRect(x:2,y:2,width:16,height:16))
        NSColor.black.setStroke();p.lineWidth=3;p.stroke();NSColor.white.setStroke();p.lineWidth=1;p.stroke();return true
      }
      let value=NSCursor(image:image,hotSpot:NSPoint(x:10,y:10));Self.cache[self]=value;return value
    case .crosshair:
      return ToolCursor.gunsight(nil).native
    case .gunsight(let badge):
      if let cached = Self.cache[self] { return cached }
      let image = NSImage(size: NSSize(width: 32, height: 32), flipped: true) { _ in
        let c = NSPoint(x: 12.5, y: 12.5)
        let arms = NSBezierPath()
        arms.move(to: NSPoint(x: c.x, y: 1.5)); arms.line(to: NSPoint(x: c.x, y: 9.0))
        arms.move(to: NSPoint(x: c.x, y: 16.0)); arms.line(to: NSPoint(x: c.x, y: 23.5))
        arms.move(to: NSPoint(x: 1.5, y: c.y)); arms.line(to: NSPoint(x: 9.0, y: c.y))
        arms.move(to: NSPoint(x: 16.0, y: c.y)); arms.line(to: NSPoint(x: 23.5, y: c.y))
        NSColor.black.withAlphaComponent(0.92).setStroke(); arms.lineWidth = 3.0; arms.stroke()
        NSColor.white.setStroke(); arms.lineWidth = 1.1; arms.stroke()
        NSColor.black.setFill()
        NSBezierPath(ovalIn: NSRect(x: c.x - 1.2, y: c.y - 1.2, width: 2.4, height: 2.4)).fill()
        NSColor.white.setFill()
        NSBezierPath(ovalIn: NSRect(x: c.x - 0.6, y: c.y - 0.6, width: 1.2, height: 1.2)).fill()
        if let badge {
          let circle = NSBezierPath(ovalIn: NSRect(x: 17, y: 17, width: 14, height: 14))
          NSColor.black.withAlphaComponent(0.9).setFill(); circle.fill()
          NSColor.white.setStroke(); circle.lineWidth = 1.0; circle.stroke()
          let p = NSBezierPath(); p.lineWidth = 1.4
          switch badge {
          case .add, .subtract:
            p.move(to: .init(x: 20, y: 24)); p.line(to: .init(x: 28, y: 24))
            if badge == .add { p.move(to: .init(x: 24, y: 20)); p.line(to: .init(x: 24, y: 28)) }
          case .intersect:
            p.move(to: .init(x: 21, y: 21)); p.line(to: .init(x: 27, y: 27))
            p.move(to: .init(x: 27, y: 21)); p.line(to: .init(x: 21, y: 27))
          case .constrain, .constrainCenter:
            p.appendRect(.init(x: 20.5, y: 20.5, width: 7, height: 7))
            if badge == .constrainCenter { p.appendOval(in: .init(x: 23, y: 23, width: 2, height: 2)) }
          case .center:
            p.appendOval(in: .init(x: 20.5, y: 20.5, width: 7, height: 7))
          case .background, .copy, .constrainCopy:
            p.appendRect(.init(x: 20, y: 20, width: 5, height: 5))
            p.appendRect(.init(x: 23, y: 23, width: 5, height: 5))
          }
          p.stroke()
        }
        return true
      }
      let value = NSCursor(image: image, hotSpot: NSPoint(x: 12.5, y: 12.5))
      if Self.cache.count >= 128 { Self.cache.removeAll(keepingCapacity: true) }
      Self.cache[self] = value
      return value
    case .openHand: return .openHand
    case .closedHand: return .closedHand
    case .unavailable: return .operationNotAllowed
    case .selectedPixels(let copy,let constrained,let unsnapped):
      let badge:Badge?=copy ? (constrained ? .constrainCopy:.copy):constrained ? .constrain:nil
      let base=ToolCursor.symbol("arrow.up.and.down.and.arrow.left.and.right",badge).native
      guard unsnapped else{return base};if let cached=Self.cache[self]{return cached}
      let image=base.image.copy() as! NSImage;image.lockFocus()
      let grid=NSBezierPath();grid.lineWidth=1
      for i in [3.0,6.0,9.0]{grid.move(to:.init(x:i,y:1));grid.line(to:.init(x:i,y:10));grid.move(to:.init(x:1,y:i));grid.line(to:.init(x:10,y:i))}
      NSColor.black.setStroke();grid.lineWidth=3;grid.stroke();NSColor.white.setStroke();grid.lineWidth=1;grid.stroke()
      let slash=NSBezierPath();slash.move(to:.init(x:1,y:1));slash.line(to:.init(x:10,y:10));NSColor.black.setStroke();slash.lineWidth=3;slash.stroke();NSColor.white.setStroke();slash.lineWidth=1;slash.stroke();image.unlockFocus()
      let value=NSCursor(image:image,hotSpot:base.hotSpot);if Self.cache.count>=128{Self.cache.removeAll(keepingCapacity:true)};Self.cache[self]=value;return value
    case .symbol(let name, let badge):
      if let cached = Self.cache[self] { return cached }
      let image = NSImage(size: NSSize(width: 32, height: 32), flipped: false) { _ in
        let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)
          ?? NSImage(systemSymbolName: "plus", accessibilityDescription: nil)!
        let rect = NSRect(x: 2, y: 10, width: 20, height: 20)
        // A dark silhouette and white inset remain readable on light and dark pixels.
        func draw(_ color: NSColor, dx: CGFloat, dy: CGFloat) {
          let tinted = symbol.copy() as! NSImage
          tinted.lockFocus(); color.set(); NSRect(origin: .zero, size: tinted.size).fill(using: .sourceIn); tinted.unlockFocus()
          tinted.draw(in: rect.offsetBy(dx: dx, dy: dy), from: .zero, operation: .sourceOver, fraction: 1)
        }
        for d: CGPoint in [.init(x:-1,y:0),.init(x:1,y:0),.init(x:0,y:-1),.init(x:0,y:1)] { draw(.black, dx: d.x, dy: d.y) }
        draw(.white, dx: 0, dy: 0)
        if let badge {
          let circle = NSBezierPath(ovalIn: NSRect(x: 17, y: 0, width: 15, height: 15))
          NSColor.black.setFill(); circle.fill(); NSColor.white.setStroke(); circle.lineWidth = 1; circle.stroke()
          let path = NSBezierPath(); path.lineWidth = 1.5
          switch badge {
          case .add, .subtract:
            path.move(to: .init(x:20,y:7.5)); path.line(to: .init(x:29,y:7.5))
            if badge == .add { path.move(to: .init(x:24.5,y:3)); path.line(to: .init(x:24.5,y:12)) }
          case .background:
            path.appendRect(.init(x:20,y:6,width:6,height:6));path.appendRect(.init(x:23,y:3,width:6,height:6));NSColor.white.setFill();NSRect(x:25,y:3,width:4,height:4).fill()
          case .copy,.constrainCopy:
            path.appendRect(.init(x:20,y:6,width:6,height:6));path.appendRect(.init(x:23,y:3,width:6,height:6))
            if badge == .constrainCopy{path.move(to:.init(x:20,y:2));path.line(to:.init(x:29,y:2))}
          case .intersect:
            path.appendRect(.init(x:20,y:6,width:6,height:6)); path.appendRect(.init(x:23,y:3,width:6,height:6))
          case .constrain, .constrainCenter:
            path.appendRect(.init(x:20.5,y:3.5,width:8,height:8))
            if badge == .constrainCenter { path.appendOval(in:.init(x:23.5,y:6.5,width:2,height:2)) }
          case .center:
            path.appendOval(in:.init(x:20.5,y:3.5,width:8,height:8))
            path.move(to:.init(x:24.5,y:2)); path.line(to:.init(x:24.5,y:13))
            path.move(to:.init(x:19,y:7.5)); path.line(to:.init(x:30,y:7.5))
          }
          path.stroke()
        }
        return true
      }
      let result = NSCursor(image: image, hotSpot: .init(x: 12, y: 12))
      if Self.cache.count >= 128 { Self.cache.removeAll(keepingCapacity: true) }
      Self.cache[self] = result
      return result
    }
  }
}

extension EditorTool {
  /// Exhaustive by design: adding a tool must include its effective cursor policy.
  func cursor(modifiers flags: NSEvent.ModifierFlags, selection: SelectionMode = .replace,
              adjustmentSubtract: Bool = false, fingerPainting: Bool = false, eraserMode: EraserMode = .brush, removeSubtract: Bool = false) -> ToolCursor {
    let option = flags.contains(.option)
    switch self {
    case .zoom: return .symbol(option ? "minus.magnifyingglass" : "plus.magnifyingglass")
    case .hand: return .openHand
    case .move: return .arrow
    case .pathSelection:
      return flags.contains(.shift) ? .symbol("cursorarrow", .add) : .arrow
    case .directSelection:
      return .symbol(option ? "arrow.triangle.branch" : "cursorarrow", flags.contains(.shift) ? .add : nil)
    case .text, .verticalText: return .text
    case .marquee, .ellipticalMarquee, .rowMarquee, .columnMarquee:
      return .selectionGunsight(selection)
    case .magneticLasso:return ToolCursor.magnetic(modifiers:flags,mode:selection,active:false)
    case .lasso, .polygonLasso: return .selection("lasso", selection)
    case .objectSelection: return .selection("viewfinder", selection)
    case .quickSelection, .selectionBrush: return .selection("paintbrush.pointed", selection)
    case .magicWand: return .selection("wand.and.stars", selection)
    case .cloneStamp, .healingBrush:
      return .symbol(option ? "scope" : self == .cloneStamp ? "paintbrush.pointed" : "bandage")
    case .mixerBrush: return .symbol(option ? "eyedropper" : "paintbrush.pointed")
    case .dodge: return .symbol(option ? "flame" : "sun.max")
    case .burn: return .symbol(option ? "sun.max" : "flame")
    case .smudge: return .symbol(fingerPainting != option ? "hand.draw.fill" : "hand.draw")
    case .adjustmentBrush: return .symbol("paintbrush.pointed", adjustmentSubtract != option ? .subtract : .add)
    case .rectangle, .ellipse, .triangle, .polygon, .star, .line, .customShape:
      return .gunsight(ToolCursor.geometry(flags))
    case .frame, .artboard: return .symbol("viewfinder", flags.contains(.shift) ? .constrain : nil)
    case .crop: return .symbol("crop", ToolCursor.geometry(flags))
    case .blur: return .symbol("drop")
    case .sharpen: return .symbol("triangle")
    case .sponge: return .symbol("circle.lefthalf.filled")
    case .patch, .contentAwareMove: return .selection("lasso", selection)
    case .redEye: return .symbol("eye")
    case .spotHealing: return .symbol("bandage")
    case .remove: return .symbol(self.symbol,removeSubtract != option ? .subtract:.add)
    case .pencil: return .symbol("pencil.tip")
    case .colorReplacement: return .symbol("paintbrush.pointed.fill")
    case .patternStamp: return .symbol("square.grid.2x2")
    case .eraser:
      if option { return .unavailable }
      switch eraserMode {case .brush:return .symbol("eraser");case .pencil:return .symbol("pencil.tip");case .block:return .blockEraser}
    case .backgroundEraser, .magicEraser: return .symbol("eraser")
    case .brush: return .crosshair
    case .paintBucket: return .symbol("drop.fill")
    case .gradient: return .gunsight(flags.contains(.shift) ? .constrain : nil)
    case .eyedropper: return .colorSample(target:flags.contains(.option) ? .background:.foreground,available:!flags.contains(.shift))
    case .pen, .freeformPen, .curvaturePen: return .symbol("pencil.tip")
    case .perspectiveCrop: return .symbol("crop.rotate", ToolCursor.geometry(flags))
    case .slice: return .symbol("scissors")
    case .colorSampler: return .symbol(option ? "scissors" : "eyedropper.halffull")
    case .ruler: return .symbol("ruler")
    case .count: return .symbol(option ? "minus.circle" : "plus.circle")
    case .historyBrush, .artHistoryBrush: return .crosshair
    case .typeMask: return .text
    case .rotateView: return .symbol("rotate.right")
    }
  }
}

/// One AppKit lifecycle for every editing canvas. Modifier events are observed without consuming them,
/// including when a control elsewhere in the same window has keyboard focus.
@MainActor class ModifierCursorView: NSView {
  private(set) var cursorModifiers: NSEvent.ModifierFlags = []
  private(set) var cursorGestureModifiers: NSEvent.ModifierFlags?
  private(set) var cursorPointerDown = false
  var spaceHeld = false { didSet { if oldValue != spaceHeld { refreshToolCursor() } } }
  private var modifierMonitor: Any?
  private var windowObservers: [NSObjectProtocol] = []
  private var cursorTracking: NSTrackingArea?
  private var registeredCursor: ToolCursor?
  var toolCursor: ToolCursor { .crosshair }
  var cursorAllowsChildHit: Bool { false }
  var hasCursorMonitor: Bool { modifierMonitor != nil }
  isolated deinit { removeCursorObservers() }
  private func removeCursorObservers() {
    if let modifierMonitor { NSEvent.removeMonitor(modifierMonitor) }; modifierMonitor = nil
    for observer in windowObservers { NotificationCenter.default.removeObserver(observer) }; windowObservers = []
  }
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow(); removeCursorObservers(); registeredCursor = nil; clearCursorInput()
    guard let target = window else { return }
    cursorModifiers = NSEvent.modifierFlags
    modifierMonitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged,.keyUp]) { [weak self, weak target] event in
      MainActor.assumeIsolated {
        if let self, let target, self.window === target { self.observeCursorModifiers(event) }
      }
      return event
    }
    for name in [NSWindow.didResignKeyNotification, NSWindow.didBecomeKeyNotification] {
      let resigned = name == NSWindow.didResignKeyNotification
      windowObservers.append(NotificationCenter.default.addObserver(forName: name, object: target, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          if resigned { self.clearCursorInput() }
          else { self.updateCursorModifiers(NSEvent.modifierFlags) }
        }
      })
    }
    refreshToolCursor()
  }
  func clearCursorInput() {
    spaceHeld = false; cursorPointerDown = false; cursorGestureModifiers = nil; cursorModifiers = []
    refreshToolCursor()
  }
  func updateCursorModifiers(_ flags: NSEvent.ModifierFlags) {
    cursorModifiers = flags.intersection([.control,.command,.option,.shift]); refreshToolCursor()
  }
  func beginCursorGesture(_ event: NSEvent) {
    cursorPointerDown = true; cursorGestureModifiers = event.modifierFlags
    updateCursorModifiers(event.modifierFlags)
  }
  func endCursorGesture(_ event: NSEvent) {
    cursorPointerDown = false; cursorGestureModifiers = nil; updateCursorModifiers(event.modifierFlags)
  }
  func observeCursorModifiers(_ event: NSEvent) {
    guard let window, NSApp?.isActive == true, window.isVisible,
      window.attachedSheet == nil, NSApp?.modalWindow == nil
    else { updateCursorModifiers([]); return }
    guard event.window == nil || event.window === window || window.isKeyWindow else {
      updateCursorModifiers(event.modifierFlags)
      return
    }
    if event.type == .keyUp {
      if event.keyCode == 49 { spaceHeld = false }
      return
    }
    updateCursorModifiers(event.modifierFlags)
  }
  func ownsToolCursor(atWindowPoint pointInWindow: NSPoint) -> Bool {
    guard let window, !isHiddenOrHasHiddenAncestor, visibleRect.contains(convert(pointInWindow,from:nil)) else { return false }
    if !cursorAllowsChildHit, let content = window.contentView {
      let point = content.superview?.convert(pointInWindow,from:nil) ?? pointInWindow
      if content.hitTest(point) !== self { return false }
    }
    return true
  }
  func refreshToolCursor() {
    let descriptor = toolCursor
    if registeredCursor != descriptor { window?.invalidateCursorRects(for: self); registeredCursor = descriptor }
    guard let window, NSApp?.isActive == true, window.isVisible, window.attachedSheet == nil,
          NSApp?.modalWindow == nil, !isHiddenOrHasHiddenAncestor else { return }
    guard ownsToolCursor(atWindowPoint:window.mouseLocationOutsideOfEventStream) else { return }
    let cursor = descriptor.native
    if NSCursor.current !== cursor { cursor.set() }
  }
  override func resetCursorRects() { addCursorRect(visibleRect, cursor: toolCursor.native) }
  override func flagsChanged(with event: NSEvent) { updateCursorModifiers(event.modifierFlags) }
  override func cursorUpdate(with event: NSEvent) { updateCursorModifiers(event.modifierFlags) }
  override func mouseEntered(with event: NSEvent) { updateCursorModifiers(event.modifierFlags) }
  override func mouseMoved(with event: NSEvent) { updateCursorModifiers(event.modifierFlags) }
  override func mouseExited(with event: NSEvent) { window?.invalidateCursorRects(for: self) }
  override func updateTrackingAreas() {
    super.updateTrackingAreas(); if let cursorTracking { removeTrackingArea(cursorTracking) }
    let area = NSTrackingArea(rect: .zero, options: [.cursorUpdate,.mouseEnteredAndExited,.activeInActiveApp,.inVisibleRect], owner: self)
    addTrackingArea(area); cursorTracking = area
  }
}

/// Non-hit-testing cursor region for native SwiftUI previews; gestures remain owned by SwiftUI.
struct ToolCursorRegion: NSViewRepresentable {
  var descriptor: (NSEvent.ModifierFlags) -> ToolCursor
  func makeNSView(context: Context) -> Region { Region() }
  func updateNSView(_ view: Region, context: Context) { view.descriptor = descriptor; view.refreshToolCursor() }
  final class Region: ModifierCursorView {
    var descriptor: (NSEvent.ModifierFlags) -> ToolCursor = { _ in .crosshair }
    override var toolCursor: ToolCursor { descriptor(cursorModifiers) }
    override var cursorAllowsChildHit: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  }
}
extension View {
  func toolCursor(_ descriptor: @escaping (NSEvent.ModifierFlags) -> ToolCursor) -> some View {
    background(ToolCursorRegion(descriptor: descriptor))
  }
}

extension ToolCursor {
  static func colorSample(target:ColorSampleTarget,available:Bool)->Self {available ? .symbol("eyedropper",target == .background ? .background:nil):.unavailable}
}
