import AppKit
import SwiftUI

struct SelectMaskCanvas: NSViewRepresentable {
  @Bindable var model: SelectMaskWorkspace
  func makeNSView(context: Context) -> SelectMaskCanvasView { let v = SelectMaskCanvasView(); v.model = model; return v }
  func updateNSView(_ view: SelectMaskCanvasView,context: Context) {
    _ = model.image; _ = model.zoom; _ = model.pan; _ = model.size; _ = model.stroke
    _ = model.tool; _ = model.panTool
    view.model = model; view.needsDisplay = true; view.refreshToolCursor()
  }
}
@MainActor final class SelectMaskCanvasView: TaskspaceShortcutCanvas {
  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    clipsToBounds = true
    layer?.masksToBounds = true
  }

  required init?(coder: NSCoder) { nil }

  override var toolCursor: ToolCursor {
    guard let model else { return .unavailable }
    if (panning && cursorPointerDown) || (!cursorPointerDown && (spaceHeld || model.panTool)) { return cursorPointerDown ? .closedHand : .openHand }
    let tool = model.stroke?.tool ?? model.resolvedTool(alternate:cursorModifiers.contains(.option))
    switch tool {
    case .add,.subtract: return .symbol("paintbrush.pointed",tool == .add ? .add:.subtract)
    case .refine,.eraseRefinement: return .symbol("wand.and.stars",tool == .refine ? .add:.subtract)
    case .lassoAdd,.lassoSubtract: return .symbol("lasso",tool == .lassoAdd ? .add:.subtract)
    }
  }

  weak var model: SelectMaskWorkspace?
  private var cursor: CGPoint?
  private var previous: CGPoint?
  var panning = false
  private var tracking: NSTrackingArea?
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  var imageRect: CGRect {
    guard let m = model,let image = m.image else { return .zero }
    let fit = min(max(1,bounds.width-24)/Double(image.width),max(1,bounds.height-24)/Double(image.height))*m.zoom
    let size = CGSize(width:Double(image.width)*fit,height:Double(image.height)*fit)
    return CGRect(x:(bounds.width-size.width)/2+m.pan.width,y:(bounds.height-size.height)/2+m.pan.height,width:size.width,height:size.height)
  }
  override func updateTrackingAreas() {
    super.updateTrackingAreas(); if let tracking { removeTrackingArea(tracking) }
    tracking = NSTrackingArea(rect:bounds,options:[.mouseMoved,.mouseEnteredAndExited,.activeInKeyWindow,.inVisibleRect],owner:self); addTrackingArea(tracking!)
  }
  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    context.saveGState()
    defer { context.restoreGState() }
    context.clip(to: bounds)
    NSColor(calibratedWhite:0.15,alpha:1).setFill(); bounds.fill()
    guard let m = model,let image = m.image,let input = m.input else { return }
    let rect = imageRect
    NSImage(cgImage:image,size:NSSize(width:image.width,height:image.height)).draw(in:rect,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:[.interpolation:NSImageInterpolation.high])
    if let s = m.stroke, s.tool == .lassoAdd || s.tool == .lassoSubtract {
      let path = NSBezierPath()
      for (i,p) in s.points.enumerated() {
        let point = NSPoint(x:rect.minX+p[0]*rect.width/Double(input.mask.width),y:rect.minY+p[1]*rect.height/Double(input.mask.height))
        if i == 0 { path.move(to:point) } else { path.line(to:point) }
      }
      NSColor.white.setStroke(); path.lineWidth = 1; path.stroke()
    }
    if let cursor, !spaceHeld, !m.panTool, m.size.isFinite, (1...5000).contains(m.size) {
      let diameter = m.size*rect.width/Double(input.mask.width)
      let path = NSBezierPath(ovalIn:CGRect(x:cursor.x-diameter/2,y:cursor.y-diameter/2,width:diameter,height:diameter))
      NSColor.black.setStroke(); path.lineWidth = 2; path.stroke(); NSColor.white.setStroke(); path.lineWidth = 0.8; path.stroke()
    }
  }
  private func coordinates(_ p: CGPoint) -> CGPoint {
    guard let input = model?.input else { return .zero }; let r = imageRect
    return CGPoint(x:(p.x-r.minX)/max(1,r.width)*Double(input.mask.width),y:(p.y-r.minY)/max(1,r.height)*Double(input.mask.height))
  }
  override func mouseDown(with event: NSEvent) {
    beginCursorGesture(event); defer { refreshToolCursor() }
    guard let m = model, m.ready else { return }; window?.makeFirstResponder(self)
    let p = convert(event.locationInWindow,from:nil); previous = p; cursor = p; panning = spaceHeld || m.panTool
    if !panning && imageRect.contains(p) { let q = coordinates(p); m.begin(x:q.x,y:q.y,alternate:event.modifierFlags.contains(.option)) }
  }
  override func mouseDragged(with event: NSEvent) {
    updateCursorModifiers(event.modifierFlags)
    guard let m = model else { return }; let p = convert(event.locationInWindow,from:nil)
    if panning,let previous { m.pan.width += p.x-previous.x; m.pan.height += p.y-previous.y }
    else { let q = coordinates(p); m.drag(x:q.x,y:q.y) }
    previous = p; cursor = p; needsDisplay = true
  }
  override func mouseUp(with event: NSEvent) { defer { endCursorGesture(event) }; model?.end(); previous = nil; panning = false; needsDisplay = true }
  override func mouseMoved(with event: NSEvent) { super.mouseMoved(with:event); cursor = convert(event.locationInWindow,from:nil); needsDisplay = true }
  override func mouseExited(with event: NSEvent) { super.mouseExited(with:event); cursor = nil; needsDisplay = true }
  override func scrollWheel(with event: NSEvent) {
    guard let m = model else { return }
    if event.modifierFlags.contains(.option) { m.zoom = min(16,max(0.125,m.zoom*exp(-event.scrollingDeltaY*0.01))) }
    else { m.pan.width += event.scrollingDeltaX; m.pan.height += event.scrollingDeltaY }; needsDisplay = true
  }
  override func magnify(with event: NSEvent) { if let m = model { m.zoom = min(16,max(0.125,m.zoom*(1+event.magnification))) } }
  override var shortcutContext: TaskspaceShortcutContext? { .selectMask }
  override var shortcutPreferences: KeyboardShortcutPreferences? {
    model?.isFocus == false ? model?.shortcutPreferences : nil
  }
  override var originalPreviewVisible: Bool { model?.showOriginal == true }

  override func changeOriginalPreview(_ visible: Bool) {
    guard let model, model.showOriginal != visible else { return }
    model.showOriginal = visible
    model.refresh()
    needsDisplay = true
  }

  override func performTaskspaceCommand(_ command: TaskspaceShortcutContext.Command) -> Bool {
    guard let model else { return false }
    switch command {
    case .hand:
      model.panTool = true
    case .brush:
      model.tool = .add
      model.panTool = false
    case .refineEdge:
      guard !model.isFocus else { return false }
      model.tool = .refine
      model.panTool = false
    case .eraseRefinement:
      model.tool = model.isFocus ? .subtract : .eraseRefinement
      model.panTool = false
    case .lasso:
      guard !model.isFocus else { return false }
      model.tool = .lassoAdd
      model.panTool = false
    case .smallerBrush: model.size = max(1, model.size / 1.1)
    case .largerBrush: model.size = min(5000, model.size * 1.1)
    case .nextView:
      let views = SelectMaskView.allCases
      model.view = views[((views.firstIndex(of: model.view) ?? 0) + 1) % views.count]
      model.refresh()
    case .undo: model.undo()
    case .redo: model.redo()
    case .swapBrushMode, .showOriginal: return false
    }
    return true
  }
}
