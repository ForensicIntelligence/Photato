import AppKit
import Combine
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

struct CanvasHost: NSViewRepresentable {
  var store: EditorStore
  var revision: Int
  var zoom: Double
  var pan: CGSize
  var selection: IntRect?
  var showRulers: Bool
  var showLayerBounds: Bool
  var screenMode = DocumentScreenMode.standard
  var activateDocument: () -> Bool = { true }
  func makeNSView(context: Context) -> CraftCanvas { CraftCanvas(store: store) }
  func updateNSView(_ view: CraftCanvas, context: Context) {
    _ = store.dimensionUnit
    _ = store.eraserMode; _ = store.brushGesture?.eraserMode
    _ = store.brushOptions.paintMode; _ = store.brushGesture?.brush.settings?.paintMode
    _ = store.bucketOptions.clearsAlpha
    _ = store.brushStrokeEndpoint; _ = store.geometryBusy
    _ = store.eyedropperGesture; _ = store.eyedropperResult; _ = store.eyedropperSettings
    _ = store.selectionBorderDrag
    _ = store.transformDraft;_ = store.selectionTransform?.previewPath;_ = store.selectionTransform?.pixelPreview
    _ = store.selectionTransform?.directLayerPreview
    _ = store.pendingLayerMoveDisplay
    _ = store.pendingPixelPreviewDisplay
    _ = store.selectionTransform?.vectorPreviews;_ = store.selectedPathChoices;_ = store.pathMarquee
    _ = store.pathWarp?.pathEdit; _ = store.pathWarp?.settings; _ = store.pathWarp?.showGuides
    _ = store.pathWarp?.selectedPoint; _ = store.pathWarp?.pathProjection
    _ = store.guideDraft?.previewLines; _ = store.guideGesture; _ = store.showCanvasGuides; _ = store.guidesLocked; _ = store.selectedGuideIDs
    _ = store.viewOverlays; _ = store.documentSlices; _ = store.documentNotes; _ = store.countMarkers
    _ = store.perspectiveCropQuad; _ = store.selectedSliceID; _ = store.sliceDragRect
    _ = store.colorSamplers; _ = store.rulerMeasurement; _ = store.countGroups
    _ = store.historyStrokePoints; _ = store.typeMaskEditing; _ = store.typeMaskText; _ = store.typeMaskOrigin
    _ = store.showCanvasHUD; _ = store.showContextualTaskBar
    _ = store.pixelAspectRatioCorrection; _ = store.pixelAspectRatioFactor
    _ = store.patternPreview; _ = store.pixelArtPreview; _ = store.canvasRotationDegrees
    _ = store.shapeGesture; _ = store.frameGesture; _ = store.frameTarget; _ = store.artboardGesture; _ = store.showArtboardNames; _ = store.showArtboardGuides
    view.store = store
    view.activateDocument = activateDocument
    view.screenMode = screenMode
    view.synchronizeTool()
    view.synchronizeFrameProbe()
    if store.brushGesture == nil && store.cloneDraft == nil { view.drawingEvents.end() }
    _ = store.typeEditingDraft?.content
    view.synchronizeTypeEditor()
    _ = store.peopleWorkspace.image
    _ = store.objectFinder.image
    store.refreshObjectFinderIfNeeded()
    _ = store.displayedMaskImage
    _ = store.cloneOverlay
    _ = store.gradientGesture
    _ = store.gradientSelectedStop
    _ = store.gradientOptions.mode
    _ = store.removeDraft; _ = store.removeStroke; _ = store.removeApplying; _ = store.removeSettings
    _ = store.cloneState.slot
    _ = store.cloneState.showOverlay
    _ = store.cloneState.overlayOpacity
    _ = store.cloneState.clippedOverlay
    _ = store.cloneState.autoHideOverlay
    _ = store.cloneState.overlayBlend
    store.refreshCloneOverlay()
    view.needsDisplay = true
    view.refreshToolCursor()
    view.synchronizeSelectionAnts()
  }
}
@MainActor final class CraftCanvas: ModifierCursorView {
  override func clearCursorInput() {
    temporaryClearKey = nil
    cancelMarqueeCreation()
    if selectionBorderGesture { start = nil; end = nil }; selectionBorderGesture = false
    store.cancelSelectionBorderInteraction()
    store.cancelPathMarquee()
    finishPathWarpGesture()
    if store.tool.singlePixelMarquee != nil { start = nil; end = nil; needsDisplay = true }
    store.cancelEyedropper()
    store.cancelRemoveGesture()
    pathTypePress=nil
    cancelTransformReference()
    store.artboardNeighborPress = nil; needsDisplay = true
    super.clearCursorInput()
  }
  var transformReferenceGesture: TransformReferenceGesture?
  var pathWarpGesture: PathWarpGesture?
  var selectionAnts: SelectionAntsOverlay?
  var magneticPrecision=false
  override func updateCursorModifiers(_ flags:NSEvent.ModifierFlags) {
    let previous = cursorModifiers
    if store.magneticDraft == nil {magneticPrecision=flags.contains(.capsLock)}
    if !flags.contains(.option) {store.magneticDraft?.alternateReady=true}
    super.updateCursorModifiers(flags)
    if previous.contains(.shift) != flags.contains(.shift), cursorPointerDown,
       case .cylinder = pathWarpGesture?.handle, let point = cursorDocumentPoint {
      updatePathWarpGesture(to: point, modifiers: flags)
    }
    if store.selectionBorderDrag != nil, let point = cursorDocumentPoint, cursorPointerDown {
      store.updateSelectionBorderDrag(to: point, modifiers: flags); needsDisplay = true
    }
    if store.tool == .magneticLasso {needsDisplay=true}
    if let original=transformStart,original.movingLayers,let start,let point=cursorDocumentPoint,cursorPointerDown{store.updateWholeLayerMove(original,from:start,to:point,modifiers:flags,zoom:Double(scale));needsDisplay=true}
    if let original=transformStart,original.movingPixels,let start,let point=cursorDocumentPoint,cursorPointerDown{store.updateSelectedPixelMove(original,from:start,to:point,modifiers:flags,zoom:Double(scale));needsDisplay=true}
    let transformFlags: NSEvent.ModifierFlags = [.shift, .option]
    if previous.intersection(transformFlags) != flags.intersection(transformFlags), cursorPointerDown,
       let original = transformStart, original.hasAffineArtworkFrame, let start, let point = cursorDocumentPoint {
      let shift = flags.contains(.shift), option = flags.contains(.option)
      let next = original.selection
        ? original.selectionDragging(handle: transformHandle, from: start, to: point,
                                     mode: selectionTransformGestureMode ?? .free, shift: shift, option: option)
        : original.dragging(handle: transformHandle, from: start, to: point, shift: shift, option: option)
      if next != store.transformDraft { store.updateTransform(next); needsDisplay = true }
    }
  }
  override var toolCursor: ToolCursor {
    if store.pathWarp != nil {
      if spaceHeld || panningGesture { return cursorPointerDown ? .closedHand : .openHand }
      return pathWarpCursor
    }
    if !spaceHeld, !panningGesture, store.unavailableToolID == nil, store.tool == .artboard, let cursor = artboardNeighborCursor { return cursor }
    if (transformReferenceGesture != nil || (!spaceHeld && cursorLocationInView.map(transformReferenceHit) == true)), !panningGesture { return .transformReference(available: store.canEditTransformReference) }
    if !spaceHeld, let point=cursorLocationInView,let axis=guideAxis(at:point) {return ToolCursor.guide(axis,modifiers:cursorModifiers,selection:guideCursorSelection(at:point))}
    guard store.unavailableToolID == nil else { return .unavailable }
    if (panningGesture && cursorPointerDown) || (spaceHeld && !cursorPointerDown) || store.tool == .hand {
      if spaceHeld && cursorModifiers.contains(.command) {
        return .symbol(cursorModifiers.contains(.option) ? "minus.magnifyingglass" : "plus.magnifyingglass")
      }
      return cursorPointerDown ? .closedHand : .openHand
    }
    if tempZoomGesture {
      return .symbol(cursorModifiers.contains(.option) ? "minus.magnifyingglass" : "plus.magnifyingglass")
    }
    if tempMoveGesture || (!spaceHeld && !cursorPointerDown && store.tool != .move && !store.usesPathTool && store.transformDraft == nil && !store.editingComponent && cursorModifiers.intersection([.command, .control, .option, .shift]) == .command) {
      return .symbol("arrow.up.and.down.and.arrow.left.and.right")
    }
    if pathTypePress != nil{return ToolCursor.pathType(available:true)}
    if !spaceHeld,pathTypeHit != nil{return ToolCursor.pathType(available:pathTypeAvailable)}
    if store.tool == .magneticLasso {
      let draft=store.magneticDraft
      return ToolCursor.magnetic(modifiers:cursorModifiers,mode:draft?.mode ?? store.selectionMode(modifiers:cursorModifiers),active:draft != nil,alternateReady:draft?.alternateReady ?? true,nearStart:magneticNearStart,precision:magneticPrecision)
    }
    let captured = store.brushGesture != nil || store.cloneDraft != nil || store.removeStroke != nil
    let flags = captured ? cursorGestureModifiers ?? cursorModifiers : cursorModifiers
    if store.tool == .frame, flags.contains(.option), let point = cursorDocumentPoint {
      let cornerHit = store.selectedFrame?.frameBounds.map { rect in
        artboardCorners(rect).contains { hypot($0.x-point.x,$0.y-point.y)*scale < 9 }
      } ?? false
      if !cornerHit { return .symbol("viewfinder",.add) }
    }
    if let draft=store.transformDraft,draft.movingLayers{if store.geometryBusy{return .unavailable};return .selectedPixels(copy:draft.copyWholeLayers,constrained:cursorModifiers.contains(.shift),unsnapped:store.snappingEnabled && store.snapToGuides && (cursorModifiers.contains(.command) || cursorModifiers.contains(.shift)))}
    if let draft=store.transformDraft,draft.movingPixels {
      if store.geometryBusy{return .unavailable}
      return .selectedPixels(copy:draft.copySelectedPixels,constrained:cursorModifiers.contains(.shift),unsnapped:store.snappingEnabled && store.snapToGuides && (cursorModifiers.contains(.command) || cursorModifiers.contains(.shift)))
    }
    if store.transformDraft==nil,store.document.selection != nil,store.tool == .move,!store.editingMask,!store.editingComponent,let point=cursorDocumentPoint,point.x>=0,point.y>=0,point.x<Double(store.document.width),point.y<Double(store.document.height),store.document.selectionCoverage(x:Int(point.x),y:Int(point.y))>0 {
      guard store.canBeginSelectedPixelMove else{return .unavailable}
      return .selectedPixels(copy:flags.contains(.option),constrained:flags.contains(.shift),unsnapped:store.snappingEnabled && store.snapToGuides && (flags.contains(.command) || flags.contains(.shift)))
    }
    if store.transformDraft==nil,store.document.selection==nil,store.tool == .move,!store.editingMask,!store.editingComponent{guard store.canBeginWholeLayerMove(copy:flags.contains(.option)) else{return .unavailable};return .selectedPixels(copy:flags.contains(.option),constrained:flags.contains(.shift),unsnapped:store.snappingEnabled && store.snapToGuides && (flags.contains(.command) || flags.contains(.shift)))}
    if let draft=store.transformDraft,draft.selection {
      let handle=cursorPointerDown ? transformHandle:cursorDocumentPoint.map{selectionTransformHit($0,draft:draft)} ?? 4
      let mode=selectionTransformGestureMode ?? draft.selectionMode(handle:handle,modifiers:cursorModifiers)
      guard draft.supportsSelectionMode(mode) else{return .unavailable}
      if draft.hasAffineArtworkFrame, [.free, .scale, .rotate].contains(mode) {
        return ToolCursor.artworkTransform(draft, handle: mode == .rotate ? 8 : handle, flags: cursorModifiers)
      }
      return ToolCursor.selectionTransform(mode,handle:handle,flags:cursorModifiers,proportional:draft.proportional)
    }
    if let draft = store.transformDraft, draft.artworkFrame != nil, let point = cursorDocumentPoint {
      let handle = cursorPointerDown && transformStart != nil ? transformHandle : draft.hitHandle(at: point, tolerance: 10 / scale)
      return ToolCursor.artworkTransform(draft, handle: handle, flags: cursorModifiers)
    }
    if store.transformDraft != nil { return .symbol("arrow.up.and.down.and.arrow.left.and.right",ToolCursor.geometry(flags)) }
    if let marquee = store.pathMarquee {
      return EditorTool.directSelection.cursor(modifiers: marquee.extending ? [.shift] : [])
    }
    if creatingMarquee {
      return .marqueeCreation(symbol: store.tool.symbol, mode: selectionDragMode, repositioning: spaceHeld)
    }
    if store.selectionBorderDrag != nil || (polygonPoints.isEmpty && !cursorPointerDown && start == nil && cursorDocumentPoint.map { store.canDragSelectionBorder(at: $0, modifiers: flags) } == true) {
      return .symbol("arrow.up.and.down.and.arrow.left.and.right", flags.contains(.shift) ? .constrain : nil)
    }
    let selection: SelectionMode
    if let capturedSelection = store.brushGesture?.selection?.mode {
      selection = capturedSelection
    } else if (start != nil && !panningGesture) || !polygonPoints.isEmpty {
      selection = selectionDragMode
    } else if [.quickSelection,.selectionBrush,.objectSelection].contains(store.tool) {
      selection = store.selectionToolMode(modifiers: flags)
    } else { selection = store.selectionMode(modifiers: flags) }
    if [.patch,.contentAwareMove].contains(store.tool) {
      if store.regionRetouchDraft != nil { return .symbol("arrow.up.and.down.and.arrow.left.and.right", ToolCursor.geometry(flags)) }
      if !regionRetouchSelecting, flags.intersection([.option,.shift]).isEmpty,
         let point = cursorDocumentPoint, point.x.isFinite, point.y.isFinite,
         store.document.selectionCoverage(x:Int(floor(point.x)),y:Int(floor(point.y))) > 0 {
        return .symbol("arrow.up.and.down.and.arrow.left.and.right")
      }
    }
    if store.tool == .pen, let point = cursorDocumentPoint, let path = store.selectedVectorPath, store.pathIsEditable {
      let p = PathPoint(point.x,point.y), tolerance = 6 / max(0.000001,scale)
      if let c = store.penComponent, path.components.indices.contains(c),
         !path.components[c].closed, path.components[c].knots.count >= 2,
         let first = path.components[c].knots.first, hypot(first.anchor.x-p.x,first.anchor.y-p.y) <= tolerance {
        return .symbol("pencil.tip.crop.circle")
      }
      if path.components.contains(where: { $0.knots.contains { hypot($0.anchor.x-p.x,$0.anchor.y-p.y) <= tolerance } }) {
        return flags.contains(.option) ? .symbol("point.3.connected.trianglepath.dotted") : .symbol("pencil.tip",.subtract)
      }
      if store.nearestSegment(in:path,to:p,tolerance:tolerance) != nil { return .symbol("pencil.tip",.add) }
    }
    if store.tool == .remove {
      if store.geometryBusy || !store.canUseRemove { return .unavailable }
      if let stroke = store.removeStroke { return .symbol(store.tool.symbol,stroke.subtract ? .subtract:.add) }
    }
    if let adjustment = store.brushGesture?.adjustment {
      return .symbol("paintbrush.pointed",adjustment.subtract ? .subtract:.add)
    }
    let connectsStroke = store.brushGesture?.connectsToPrevious == true ||
      (!cursorPointerDown && ToolCursor.connectsBrushStroke(flags) && store.canConnectBrushStroke)
    if let tool = store.tool.paintTool,
      let mode = store.brushGesture.map({ $0.brush.settings?.paintMode }) ?? (holdsTemporaryClear ? .clear : store.brushOptions.paintMode),
      mode.supports(tool) {
      if (try? store.validateBrushPaintDestination()) == nil { return .unavailable }
      if mode == .clear { return .symbol("eraser", connectsStroke ? .constrain : nil) }
    }
    if connectsStroke {
      return .symbol(store.tool == .pencil ? "pencil.tip" : "paintbrush.pointed", .constrain)
    }
    if let draft = store.cloneDraft {
      if let toning = draft.toning, toning != .sponge { return .symbol(toning == .burn ? "flame":"sun.max") }
      if draft.focus == .smudge { return .symbol(draft.focusOptions.fingerPainting ? "hand.draw.fill":"hand.draw") }
    }
    if store.tool == .paintBucket {
      if flags.contains(.option) {
        return .colorSample(target: .foreground, available: store.canUseBucketContext
          && (store.surface != nil || store.patternCanvasPreview != nil || store.rasterViewportPreview != nil))
      }
      if store.bucketOptions.clearsAlpha {
        return store.canUseBucket(clearsAlpha: true) ? .symbol("drop.fill", .subtract) : .unavailable
      }
    }
    if store.tool == .eyedropper {
      if cursorPointerDown,let g=store.eyedropperGesture{return .colorSample(target:g.target,available:true)}
      return .colorSample(target:cursorModifiers.contains(.option) ? .background:.foreground,available:store.canUseEyedropper && !cursorModifiers.contains(.shift))
    }
    if cursorPointerDown, let g = store.eyedropperGesture, g.temporary {
      return .colorSample(target: g.target, available: true)
    }
    if !spaceHeld, !cursorPointerDown, !store.editingComponent,
      flags.intersection([.option, .shift, .command, .control]) == .option,
      store.tool == .brush || store.tool == .pencil || store.tool == .gradient {
      return .colorSample(target: .foreground, available: store.canUseEyedropper)
    }
    return store.tool.cursor(modifiers:flags,selection:selection,
      adjustmentSubtract:store.adjustmentBrushSubtract,fingerPainting:store.retouchSettings.focus.fingerPainting,eraserMode:store.brushGesture?.eraserMode ?? store.eraserMode,removeSubtract:store.removeSettings.subtract)
  }

  var store: EditorStore {
    didSet {
      if oldValue !== store { brushNumberPrefix = nil; temporaryClearKey = nil; observeCanvasFrames() }
    }
  }
  private var canvasFrameObservation: AnyCancellable?
  private var brushNumberPrefix: BrushNumberPrefix?
  private var temporaryClearKey: UInt16?
  var holdsTemporaryClear: Bool { temporaryClearKey != nil && store.tool == .brush }
  var typeOverlay: CanvasTypeEditor?
  var pathTypePress:PathTypePress?
  var typeBaselinePath:VectorPath?
  var typeBaseline:PathTextBaseline?
  var activateDocument: () -> Bool = { true }
  var viewportUpdateQueued = false
  var cloneHover: CGPoint?
  var cloneTracking: NSTrackingArea?
  let checkerboard = CanvasCheckerboard()
  let drawingEvents = DrawingEventCapture()
  var frameProbe: CanvasFrameProbe?
  var drawingFocusObservation: AnyCancellable?
  var samples: [StrokePoint] = []
  var brushStartTime: TimeInterval = 0
  var airbrushTimer: Timer?
  var start: CGPoint?
  var end: CGPoint?
  var dragLayerOrigin = CGPoint.zero
  var dragPanOrigin = CGSize.zero
  var cursorLocationInView: CGPoint?
  var cursorDocumentPoint: CGPoint? { cursorLocationInView.map { viewport.documentPoint(at:$0) } }
  var panningGesture = false
  var tempZoomGesture = false
  var tempZoomStartView = CGPoint.zero
  var tempZoomStartZoom = 1.0
  var tempZoomDragged = false
  var tempMoveGesture = false
  var brushHUDAnchor: CGPoint?
  var brushHUDStartSize: Double = 24
  var brushHUDStartHardness: Double = 0.8
  var dragModifiers: NSEvent.ModifierFlags = []
  var cropStart: CropDraft?
  var cropHandle = -1
  var cropLineGesture = false
  var phase1Gesture = Phase1CanvasGestureState()
  var selectionTransformGestureMode:SelectionTransformMode?
  var transformStart: TransformDraft?
  var artworkDrag: CanvasArtworkDrag?
  var isArtworkDropTargeted = false
  var pendingPixelMove = false
  var gradientDragStart: GradientFill?
  var patternDragStart: PatternFill?
  var transformHandle = -1
  var regionRetouchStart: RegionRetouchDraft?
  var regionRetouchHandle = -1
  var regionRetouchSelecting = false
  var lassoPoints: [SelectionPoint] = []
  var polygonPoints: [SelectionPoint] = []
  var marqueeCreation: MarqueeCreation?
  var selectionBorderGesture = false
  var selectionDragMode = SelectionMode.replace
  var selectionStartModifiers: NSEvent.ModifierFlags = []
  var singlePixelMarqueeFeather = 0.0
  var gestureToolID: String
  init(store: EditorStore) {
    self.store = store
    gestureToolID = store.selectedTool.id
    super.init(frame: .zero)
    wantsLayer = true
    clipsToBounds = true
    layer?.masksToBounds = true
    layer?.drawsAsynchronously = true
    if #available(macOS 14.0, *) {
      layer?.wantsExtendedDynamicRangeContent = store.document.depth == .f32
    }
    selectionAnts = SelectionAntsOverlay(self)
    registerForDraggedTypes([.string, ChannelDrag.pasteboardType, CanvasArtworkDrag.pasteboardType])
  }
  isolated deinit { cancelTransformReference(); frameProbe?.invalidate(); airbrushTimer?.invalidate() }
  required init?(coder: NSCoder) { return nil }
  private func observeCanvasFrames() {
    canvasFrameObservation = window.map { _ in
      store.canvasFramePublished.sink { [weak self] in
        // Publication takes place on the main actor after the complete frame is installed.
        let apply: @MainActor () -> Void = {
          guard let self else { return }
          self.needsDisplay = true
          self.store.canvasFrameTrace?.invalidated()
        }
        if Thread.isMainThread { MainActor.assumeIsolated(apply) }
        else { Task { @MainActor in apply() } }
      }
    }
  }
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    observeCanvasFrames()
    selectionAnts?.observeWindow()
    synchronizeFrameProbe()
    if window == nil { store.cancelPathMarquee() }
    if window == nil {selectionBorderGesture = false; start = nil; end = nil; store.cancelSelectionBorderInteraction(); if store.transformDraft?.movingPixels == true || store.transformDraft?.pixelMask == true || store.transformDraft?.channelTarget != nil || store.transformDraft?.collectionLayerIDs != nil{store.cancelTransform()}; store.guideGesture=nil; drawingEvents.end(); airbrushTimer?.invalidate();airbrushTimer=nil;store.cancelBrush() }
    drawingFocusObservation = window.map { target in
      NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)
        .sink { [weak self, weak target] note in
          guard let target, note.object as? NSWindow === target else { return }
          let cancelTransient: @MainActor () -> Void = {
            self?.brushNumberPrefix = nil
            self?.temporaryClearKey = nil
            self?.store.cancelPathMarquee()
            self?.drawingEvents.end()
            self?.airbrushTimer?.invalidate(); self?.airbrushTimer = nil
            if self?.store.transformDraft?.movingPixels == true || self?.store.transformDraft?.pixelMask == true || self?.store.transformDraft?.channelTarget != nil || self?.store.transformDraft?.collectionLayerIDs != nil{self?.store.cancelTransform()}; self?.store.guideGesture=nil; self?.store.cancelMagneticLasso(); self?.store.cancelBrush(); self?.store.cancelClone()
          }
          if Thread.isMainThread { MainActor.assumeIsolated(cancelTransient) }
          else { Task { @MainActor in cancelTransient() } }
        }
    }
    WorkspaceLayoutDiagnostics.log("canvas.attached", ["hasWindow": window != nil])
    window?.makeFirstResponder(self)
  }
  func synchronizeTool() {
    guard gestureToolID != store.selectedTool.id else { return }
    brushNumberPrefix = nil
    temporaryClearKey = nil
    cancelMarqueeCreation()
    store.cancelSelectionBorderInteraction()
    pathTypePress=nil
    cancelTransformReference()
    gestureToolID = store.selectedTool.id
    if store.transformDraft?.movingPixels == true || store.transformDraft?.pixelMask == true || store.transformDraft?.channelTarget != nil || store.transformDraft?.collectionLayerIDs != nil,(store.tool != .move || store.unavailableToolID != nil){store.cancelTransform()}
    drawingEvents.end()
    store.cancelClone()
    airbrushTimer?.invalidate();airbrushTimer=nil;store.cancelBrush()
    store.guideGesture=nil
    store.artboardNeighborPress=nil
    store.cancelGradientGesture()
    cloneHover = nil
    store.resetPathGesture(keepingSelection: store.usesPathTool)
    polygonPoints = []
    lassoPoints = []
    samples = []
    start = nil
    end = nil
    panningGesture = false
    cropStart = nil; cropLineGesture = false
    regionRetouchStart = nil;regionRetouchSelecting = false
  }
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func resignFirstResponder() -> Bool {
    let resigned = super.resignFirstResponder()
    if resigned { brushNumberPrefix = nil; temporaryClearKey = nil; store.cancelPathMarquee(); refreshToolCursor() }
    return resigned
  }
  override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
    if let artwork = CanvasArtworkDrag.payload(sender) {
      let ok = artwork.canCopy(to: store)
      if isArtworkDropTargeted != ok {
        isArtworkDropTargeted = ok
        needsDisplay = true
      }
      return ok ? .copy : []
    }
    if isArtworkDropTargeted {
      isArtworkDropTargeted = false
      needsDisplay = true
    }
    if sender.draggingPasteboard.availableType(from: [ChannelDrag.pasteboardType]) != nil {
      return ChannelDrag.canReceive(.canvas, in: store) ? .copy : []
    }
    guard let value = sender.draggingPasteboard.string(forType: .string),
      store.gradientCanvasDrop(value) != nil
    else { return [] }
    return .copy
  }
  override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
    draggingEntered(sender)
  }
  override func draggingExited(_ sender: (any NSDraggingInfo)?) {
    if isArtworkDropTargeted {
      isArtworkDropTargeted = false
      needsDisplay = true
    }
  }
  override func concludeDragOperation(_ sender: (any NSDraggingInfo)?) {
    if isArtworkDropTargeted {
      isArtworkDropTargeted = false
      needsDisplay = true
    }
  }
  override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    draggingEntered(sender) == .copy
  }
  override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    if isArtworkDropTargeted {
      isArtworkDropTargeted = false
      needsDisplay = true
    }
    if let artwork = CanvasArtworkDrag.payload(sender) {
      guard artwork.canCopy(to: store), activateDocument() else { return false }
      window?.makeKeyAndOrderFront(nil)
      let target = viewport.documentPoint(at: convert(sender.draggingLocation, from: nil))
      return artwork.copy(to: store, at: target, centered: NSEvent.modifierFlags.contains(.shift))
    }
    if sender.draggingPasteboard.availableType(from: [ChannelDrag.pasteboardType]) != nil {
      guard let token = sender.draggingPasteboard.data(forType: ChannelDrag.pasteboardType) else { return false }
      return ChannelDrag.receive(token, destination: .canvas, in: store, activate: activateDocument)
    }
    guard let value = sender.draggingPasteboard.string(forType: .string),
      let id = store.gradientCanvasDrop(value)
    else { return false }
    guard activateDocument() else { return false }
    store.activateGradientPreset(id)
    return true
  }
  override func layout() {
    super.layout()
    queueViewportUpdate()
    synchronizeTypeEditor()
    synchronizeSelectionAnts()
  }
  override func viewDidHide() { super.viewDidHide(); synchronizeSelectionAnts() }
  override func viewDidUnhide() { super.viewDidUnhide(); synchronizeSelectionAnts() }
  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    synchronizeSelectionAnts()
    queueViewportUpdate()
    needsDisplay = true
  }
  func queueViewportUpdate() {
    guard !viewportUpdateQueued else { return }
    viewportUpdateQueued = true
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      viewportUpdateQueued = false
      guard window != nil else { return }
      synchronizeViewport()
    }
  }
  func synchronizeViewport() {
    guard bounds.width > 0, bounds.height > 0 else { return }
    store.updateViewport(size: bounds.size, backingScale: Double(window?.backingScaleFactor ?? 1))
  }
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let cloneTracking { removeTrackingArea(cloneTracking) }
    let area = NSTrackingArea(
      rect: .zero,
      options: [.mouseMoved, .mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
      owner: self)
    addTrackingArea(area)
    cloneTracking = area
  }
  override func mouseEntered(with event: NSEvent) {
    cursorLocationInView = convert(event.locationInWindow,from:nil);super.mouseEntered(with:event)
  }
  override func mouseMoved(with event: NSEvent) {
    cursorLocationInView = convert(event.locationInWindow,from:nil)
    super.mouseMoved(with: event)
    if magneticMotion(event,dragging:false) {return}
    if store.tool == .objectSelection {let p=docPoint(event);store.hoverObject(at:.init(p.x,p.y));needsDisplay=true;return}
    if store.tool.usesPaintingStroke { needsDisplay = true }
    guard store.tool.usesRetouchStroke else { return }
    let previous = cloneHover
    cloneHover = docPoint(event)
    store.refreshCloneOverlay()
    invalidateRetouchFeedback(from: previous)
  }
  override func mouseExited(with event: NSEvent) {
    cursorLocationInView = nil
    super.mouseExited(with: event)
    let previous = cloneHover
    store.clearObjectHover()
    cloneHover = nil
    if store.tool.usesRetouchStroke { invalidateRetouchFeedback(from: previous) }
    else { needsDisplay = true }
  }
  func drawCloneOverlay(in c: CGContext) {
    guard store.tool.usesRetouchStroke, let hover = cloneHover else { return }
    let state = store.cloneState
    let mapping =
      store.tool.samplesRetouchSource
      ? (store.cloneDraft?.mapping
        ?? (try? state.slot.mapping(
          at: PathPoint(hover.x, hover.y), target: store, aligned: store.retouchSettings.aligned)))
      : nil
    let center = viewPoint(hover)
    let radius = store.retouchSettings.brush.size * scale / 2
    c.saveGState()
    c.clip(to: imageRect)
    if store.tool.samplesRetouchSource, state.showOverlay,
      !(state.autoHideOverlay && store.cloneDraft != nil),
      let overlay = store.cloneOverlay, let mapping,
      let inverse = try? mapping.transform().inverted()
    {
      c.saveGState()
      if state.clippedOverlay {
        c.addEllipse(
          in: CGRect(
            x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        c.clip()
      }
      c.setAlpha(CGFloat(state.overlayOpacity))
      c.setBlendMode(state.overlayBlend.cgMode)
      let t = inverse * overlay.transform
      if overlay.outside.a > 0 {
        // Draw the mask's implicit outside coverage only outside its stored rectangle.
        // Filling beneath the image as well would apply overlay opacity twice.
        c.saveGState()
        c.addRect(imageRect)
        let corners = [
          t.point(0, 0), t.point(Double(overlay.image.width), 0),
          t.point(Double(overlay.image.width), Double(overlay.image.height)),
          t.point(0, Double(overlay.image.height)),
        ].map { viewPoint(CGPoint(x: $0.x, y: $0.y)) }
        c.move(to: corners[0])
        for corner in corners.dropFirst() { c.addLine(to: corner) }
        c.closePath()
        c.clip(using: .evenOdd)
        let p = overlay.outside
        c.setFillColor(
          NSColor(
            srgbRed: CGFloat(p.r), green: CGFloat(p.g), blue: CGFloat(p.b), alpha: CGFloat(p.a)
          ).cgColor)
        c.fill(imageRect)
        c.restoreGState()
      }
      c.translateBy(x: imageRect.minX, y: imageRect.minY)
      c.scaleBy(x: scale, y: scale)
      c.concatenate(CGAffineTransform(a: t.a, b: t.b, c: t.c, d: t.d, tx: t.tx, ty: t.ty))
      c.translateBy(x: 0, y: CGFloat(overlay.image.height))
      c.scaleBy(x: 1, y: -1)
      c.draw(
        overlay.image,
        in: CGRect(x: 0, y: 0, width: overlay.image.width, height: overlay.image.height))
      c.restoreGState()
    }
    c.setLineWidth(1)
    c.setStrokeColor(NSColor.white.cgColor)
    c.strokeEllipse(
      in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    c.setStrokeColor(NSColor.black.cgColor)
    c.strokeEllipse(
      in: CGRect(
        x: center.x - radius - 1, y: center.y - radius - 1, width: radius * 2 + 2,
        height: radius * 2 + 2))
    if state.slot.store === store, let mapping, let t = try? mapping.transform() {
      let point = t.point(hover.x, hover.y)
      let p = viewPoint(CGPoint(x: point.x, y: point.y))
      c.setStrokeColor(NSColor.white.cgColor)
      c.setLineWidth(3)
      for width in [3.0, 1.0] {
        c.setLineWidth(width)
        c.setStrokeColor(width == 3 ? NSColor.black.cgColor : NSColor.white.cgColor)
        c.move(to: CGPoint(x: p.x - 6, y: p.y))
        c.addLine(to: CGPoint(x: p.x + 6, y: p.y))
        c.move(to: CGPoint(x: p.x, y: p.y - 6))
        c.addLine(to: CGPoint(x: p.x, y: p.y + 6))
        c.strokePath()
      }
    }
    c.restoreGState()
  }
  var viewport: CanvasViewport {
    CanvasViewport(
      documentSize: CGSize(width: store.document.width, height: store.document.height),
      size: bounds.size, backingScale: Double(window?.backingScaleFactor ?? 1), zoom: store.zoom,
      pan: store.pan, flippedHorizontal: store.canvasFlippedHorizontal)
  }
  var screenMode = DocumentScreenMode.standard
  var scale: CGFloat { viewport.scale }
  var imageRect: CGRect { viewport.imageRect }
  func docPoint(_ event: NSEvent) -> CGPoint {
    viewport.documentPoint(at: convert(event.locationInWindow, from: nil))
  }
  override func draw(_ dirtyRect: NSRect) {
    synchronizeSelectionAnts()
    guard let c = NSGraphicsContext.current?.cgContext else { return }
    // Zoomed/panned image bounds, shadows and tool overlays may exceed the viewport.
    let drawTrace = store.canvasFrameTrace?.beginDraw()
    defer { store.canvasFrameTrace?.drew(drawTrace) }
    c.saveGState()
    defer { c.restoreGState() }
    c.clip(to: bounds)
    let surround = screenMode == .canvasOnly ? 0.0 : (screenMode == .withMenuBar ? 0.5 : 0.17)
    NSColor(srgbRed: surround, green: surround, blue: surround, alpha: 1).setFill()
    bounds.fill()
    let r = imageRect
    c.saveGState()
    if screenMode == .standard {
      c.setShadow(offset: CGSize(width: 0, height: 6), blur: 22,
        color: NSColor.black.withAlphaComponent(0.35).cgColor)
    }
    c.setFillColor(NSColor.white.cgColor)
    c.fill(r)
    c.restoreGState()
    c.saveGState()
    c.clip(to: r)
    let cell: CGFloat = max(2, 8 * scale)
    checkerboard.draw(in: c, viewport: bounds, imageRect: r, cell: cell,
      backing: CGFloat(window?.backingScaleFactor ?? 1))
    if abs(store.canvasRotationDegrees) > 0.01 {
      c.translateBy(x: r.midX, y: r.midY)
      c.rotate(by: CGFloat(store.canvasRotationDegrees * .pi / 180.0))
      c.translateBy(x: -r.midX, y: -r.midY)
    }
    if store.canvasFlippedHorizontal {
      c.translateBy(x: r.minX + r.maxX, y: 0)
      c.scaleBy(x: -1, y: 1)
    }
    if store.pixelAspectRatioCorrection && abs(store.pixelAspectRatioFactor - 1.0) > 0.001 {
      let cx = r.midX
      c.translateBy(x: cx, y: 0)
      c.scaleBy(x: CGFloat(store.pixelAspectRatioFactor), y: 1)
      c.translateBy(x: -cx, y: 0)
    }
    if let draft = store.transformDraft, let preview = store.selectionTransform?.directLayerPreview {
      c.interpolationQuality = viewport.resolvedZoom >= 1 ? .none : .low
      preview.draw(in: c, imageRect: r, scale: scale, dx: draft.moveOffsetX, dy: draft.moveOffsetY)
    } else if let move = store.pendingLayerMoveDisplay {
      c.interpolationQuality = viewport.resolvedZoom >= 1 ? .none : .low
      move.preview.draw(in: c, imageRect: r, scale: scale, dx: move.dx, dy: move.dy)
    } else if let preview = store.pendingPixelPreviewDisplay,
              preview.documentRegion == nil || preview.documentRegion == viewport.largeCanvasRequest.region {
      let target = preview.documentRegion.map {
        CGRect(x: r.minX + CGFloat($0.x) * scale, y: r.minY + CGFloat($0.y) * scale,
               width: CGFloat($0.width) * scale, height: CGFloat($0.height) * scale)
      } ?? r
      c.saveGState()
      c.translateBy(x: target.minX, y: target.maxY); c.scaleBy(x: 1, y: -1)
      c.interpolationQuality = preview.documentRegion != nil && viewport.resolvedZoom >= 1 ? .none : .high
      c.draw(preview.image, in: CGRect(origin: .zero, size: target.size))
      c.restoreGState()
    } else if store.transformDraft?.selectedPixels == true,
       let preview = store.selectionTransform?.pixelPreview,
       preview.documentRegion == nil || preview.documentRegion == viewport.largeCanvasRequest.region {
      let target = preview.documentRegion.map {
        CGRect(x: r.minX + CGFloat($0.x) * scale, y: r.minY + CGFloat($0.y) * scale,
               width: CGFloat($0.width) * scale, height: CGFloat($0.height) * scale)
      } ?? r
      c.saveGState()
      c.translateBy(x: target.minX, y: target.maxY); c.scaleBy(x: 1, y: -1)
      c.interpolationQuality = preview.documentRegion != nil && viewport.resolvedZoom >= 1 ? .none : .high
      c.draw(preview.image, in: CGRect(origin: .zero, size: target.size))
      c.restoreGState()
    } else if let preview = store.canvasRasterPreview {
      c.saveGState(); c.translateBy(x: r.minX, y: r.minY); c.scaleBy(x: scale, y: scale)
      c.interpolationQuality = viewport.resolvedZoom >= 1 ? .none : .high
      preview.draw(in: c); c.restoreGState()
    } else if let image = store.image {
      c.saveGState()
      let drawSize: CGSize
      if store.document.width <= Surface.maximumDensePixels / max(1, store.document.height),
        image.width != store.document.width || image.height != store.document.height {
        drawSize = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
      } else {
        drawSize = r.size
      }
      c.translateBy(x: r.minX, y: r.minY + drawSize.height)
      c.scaleBy(x: 1, y: -1)
      c.interpolationQuality = (store.pixelArtPreview || viewport.resolvedZoom >= 1) ? .none : .high
      c.draw(image, in: CGRect(origin: .zero, size: drawSize))
      c.restoreGState()
    }
    if let maskImage = store.transformDraft?.pixelMask == true ? store.selectionTransform?.pixelPreview?.maskImage:(store.tool == .selectionBrush ? store.selectionOverlayImage:store.displayedMaskImage) {
      c.saveGState()
      c.interpolationQuality = viewport.resolvedZoom >= 1 ? .none : .high
      if let region = store.transformDraft?.pixelMask == true ? nil:(store.tool == .selectionBrush ? store.selectionOverlayRegion:store.maskViewRegion) {
        c.translateBy(x: r.minX, y: r.minY); c.scaleBy(x: scale, y: scale)
        CanvasRasterPreview(base: maskImage, documentRegion: region).draw(in: c)
      } else {
        c.translateBy(x: r.minX, y: r.maxY); c.scaleBy(x: 1, y: -1)
        c.draw(maskImage, in: CGRect(origin: .zero, size: r.size))
      }
      c.restoreGState()
    }
    if store.tool == .objectSelection,
      let overlay = (store.canSelectPeople ? store.peopleWorkspace.image:nil)
        ?? (store.canFindObjects && store.objectFinderEnabled ? store.objectFinder.image:nil) {
      c.saveGState();c.translateBy(x:r.minX,y:r.maxY);c.scaleBy(x:1,y:-1)
      c.draw(overlay,in:CGRect(origin:.zero,size:r.size));c.restoreGState()
    }
    c.restoreGState()
    if store.patternPreview, let image = store.image, r.width > 4, r.height > 4 {
      c.saveGState()
      c.setAlpha(0.72)
      c.interpolationQuality = store.pixelArtPreview ? .none : .low
      for dy in -1...1 {
        for dx in -1...1 where dx != 0 || dy != 0 {
          let tile = r.offsetBy(dx: CGFloat(dx) * r.width, dy: CGFloat(dy) * r.height)
          if tile.intersects(bounds) {
            c.saveGState()
            c.translateBy(x: tile.minX, y: tile.maxY)
            c.scaleBy(x: 1, y: -1)
            c.draw(image, in: CGRect(origin: .zero, size: tile.size))
            c.restoreGState()
          }
        }
      }
      c.restoreGState()
    }
    drawEyedropperRing(in:c)
    drawCloneOverlay(in: c)
    drawGradientOverlay(in: c)
    drawVectorPath(in: c)
    drawPathWarp(in: c)
    drawPathMarquee(in: c)
    let pathPoints =
      (store.tool == .lasso || store.tool.isRetouchSelectionTool || (store.tool == .objectSelection && store.objectSelectionMode == .lasso)) ? lassoPoints : store.tool == .polygonLasso ? polygonPoints : []
    if !pathPoints.isEmpty {
      c.saveGState()
      c.clip(to: imageRect)
      c.setStrokeColor(NSColor.systemBlue.cgColor)
      c.setLineWidth(1)
      for (index, point) in pathPoints.enumerated() {
        let p = viewPoint(CGPoint(x: point.x, y: point.y))
        if index == 0 { c.move(to: p) } else { c.addLine(to: p) }
      }
      if let end, store.tool == .polygonLasso { c.addLine(to: viewPoint(end)) }
      c.strokePath()
      c.restoreGState()
    }
    drawMagneticLasso(in:c)
    drawArtboards(in: c)
    drawShapeGesture(in:c)
    drawFrames(in: c)
    drawCrop(in:c)
    drawRegionRetouch(in:c)
    drawRemoveOverlay(in:c)
    if let draft = store.transformDraft {
      if !draft.movingPixels && !draft.movingLayers{drawTransform(draft, in: c)}
    } else if store.showLayerBounds, store.tool == .move,
      let boxInDocument = store.activeLayerBounds
    {
      let box = CGRect(
        x: r.minX + CGFloat(boxInDocument.x) * scale, y: r.minY + CGFloat(boxInDocument.y) * scale,
        width: CGFloat(boxInDocument.width) * scale, height: CGFloat(boxInDocument.height) * scale)
      c.setStrokeColor(NSColor.systemBlue.cgColor)
      c.setLineWidth(1)
      c.stroke(box)
    }
    drawDocumentGuides(in:c)
    drawWave2Overlays(in: c, imageRect: r)
    drawPhase1ToolOverlays(in: c, imageRect: r)
    drawBrushHoverOutline(in: c)
    if isArtworkDropTargeted {
      c.saveGState()
      c.setStrokeColor(NSColor(calibratedRed: 0.22, green: 0.59, blue: 1.0, alpha: 0.95).cgColor)
      c.setLineWidth(3.5)
      c.stroke(bounds.insetBy(dx: 2, dy: 2))
      c.restoreGState()
    }
    if screenMode == .standard && store.showRulers { drawRulers(in: c, imageRect: r) }
  }
  func drawBrushHoverOutline(in c: CGContext) {
    guard store.tool.usesPaintingStroke, !spaceHeld, !panningGesture, !tempZoomGesture, !tempMoveGesture,
      store.eyedropperGesture == nil,
      cursorModifiers.intersection([.option, .command, .control]).isEmpty,
      let center = cursorLocationInView
    else { return }
    let radius = max(2.0, min(600.0, CGFloat(store.brush.size) * scale * 0.5))
    let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
    c.saveGState()
    c.setLineDash(phase: 0, lengths: [])
    c.setLineWidth(1.2)
    c.setStrokeColor(NSColor.black.withAlphaComponent(0.75).cgColor)
    c.strokeEllipse(in: rect.insetBy(dx: -0.6, dy: -0.6))
    c.setLineWidth(1.0)
    c.setStrokeColor(NSColor.white.withAlphaComponent(0.92).cgColor)
    c.strokeEllipse(in: rect)
    if radius >= 7 {
      c.move(to: CGPoint(x: center.x - 3, y: center.y))
      c.addLine(to: CGPoint(x: center.x + 3, y: center.y))
      c.move(to: CGPoint(x: center.x, y: center.y - 3))
      c.addLine(to: CGPoint(x: center.x, y: center.y + 3))
      c.strokePath()
    }
    c.restoreGState()
    if let anchor = brushHUDAnchor {
      drawBrushSizeHardnessHUD(at: anchor, in: c)
    }
  }
  private func drawBrushSizeHardnessHUD(at anchor: CGPoint, in c: CGContext) {
    let diameter = max(1.0, Double(store.brush.size))
    let hardness = max(0.0, min(1.0, Double(store.brush.hardness)))
    let r = max(2.0, CGFloat(diameter * 0.5) * scale)
    let circleRect = CGRect(x: anchor.x - r, y: anchor.y - r, width: r * 2, height: r * 2)
    c.saveGState()
    // Ruby translucent Photoshop brush preview (soft falloff scaled by hardness)
    let fillAlpha = CGFloat(0.28 + 0.36 * hardness)
    c.setFillColor(NSColor(calibratedRed: 0.90, green: 0.14, blue: 0.18, alpha: fillAlpha).cgColor)
    c.fillEllipse(in: circleRect)
    let innerR = r * CGFloat(0.15 + 0.85 * hardness)
    let innerRect = CGRect(x: anchor.x - innerR, y: anchor.y - innerR, width: innerR * 2, height: innerR * 2)
    c.setFillColor(NSColor(calibratedRed: 0.96, green: 0.16, blue: 0.20, alpha: 0.45).cgColor)
    c.fillEllipse(in: innerRect)
    c.setStrokeColor(NSColor.white.withAlphaComponent(0.92).cgColor)
    c.setLineWidth(1.2)
    c.strokeEllipse(in: circleRect)
    // Floating Spectrum Dark readout pill
    let label = String(format: "Diameter: %.0f px   Hardness: %.0f%%", diameter, hardness * 100.0)
    let attrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold),
      .foregroundColor: NSColor.white,
    ]
    let nsLabel = NSString(string: label)
    let textSize = nsLabel.size(withAttributes: attrs)
    let pillW = textSize.width + 16
    let pillH = textSize.height + 10
    let pillRect = CGRect(x: anchor.x + r + 12, y: anchor.y - pillH * 0.5, width: pillW, height: pillH)
    let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 6, cornerHeight: 6, transform: nil)
    c.setFillColor(NSColor(calibratedWhite: 0.12, alpha: 0.92).cgColor)
    c.addPath(pillPath)
    c.fillPath()
    c.setStrokeColor(NSColor(calibratedWhite: 0.36, alpha: 0.9).cgColor)
    c.setLineWidth(1)
    c.addPath(pillPath)
    c.strokePath()
    nsLabel.draw(at: CGPoint(x: pillRect.minX + 8, y: pillRect.minY + 5), withAttributes: attrs)
    c.restoreGState()
  }
  func viewPoint(_ p: CGPoint) -> CGPoint {
    viewport.viewPoint(for: p)
  }
  override func menu(for event:NSEvent)->NSMenu? {
    pathWarpMenu() ?? selectionTransformMenu(for: event) ?? pathComponentLayoutMenu() ?? super.menu(for: event)
  }
  func drawTransform(_ draft: TransformDraft, in c: CGContext) {
    let points = draft.handles.map(viewPoint)
    c.setLineDash(phase: 0, lengths: [])
    c.setStrokeColor(NSColor.systemBlue.cgColor)
    c.setLineWidth(1)
    c.move(to: points[0])
    for index in [2, 4, 6] { c.addLine(to: points[index]) }
    c.closePath()
    c.strokePath()
    for p in points {
      let box = CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)
      c.setFillColor(NSColor.white.cgColor)
      c.fill(box)
      c.stroke(box)
    }
    if store.transformDraft != nil, !store.showTransformReferencePoint { return }
    let pivot=draft.transformReferencePoint
    let center = viewPoint(CGPoint(x:pivot.x,y:pivot.y))
    c.move(to: CGPoint(x: center.x - 5, y: center.y))
    c.addLine(to: CGPoint(x: center.x + 5, y: center.y))
    c.move(to: CGPoint(x: center.x, y: center.y - 5))
    c.addLine(to: CGPoint(x: center.x, y: center.y + 5))
    c.strokePath()
  }
  func drawRulers(in c: CGContext, imageRect r: CGRect) {
    c.setFillColor(NSColor(calibratedWhite: 0.28, alpha: 1).cgColor)
    c.fill(CGRect(x: 0, y: 0, width: bounds.width, height: 18))
    c.fill(CGRect(x: 0, y: 0, width: 18, height: bounds.height))
    let unit = store.dimensionUnit
    let resolution = store.document.pixelsPerInch
    let step = unit.rulerSpacing(at: scale, resolution: resolution)
    func label(_ position: Double) -> String {
      unit.value(position, original: 1, resolution: resolution).formatted(
        .number.precision(.fractionLength(0...5)).grouping(.never))
    }
    let attrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 8), .foregroundColor: NSColor.lightGray,
    ]
    c.setStrokeColor(NSColor.lightGray.cgColor)
    c.setLineWidth(0.5)
    for value in stride(
      from: floor(-r.minX / scale / step) * step, through: (bounds.width - r.minX) / scale, by: step
    ) {
      let x = r.minX + value * scale
      c.move(to: CGPoint(x: x, y: 13))
      c.addLine(to: CGPoint(x: x, y: 18))
      c.strokePath()
      label(value).draw(at: CGPoint(x: x + 2, y: 1), withAttributes: attrs)
    }
    for value in stride(
      from: floor(-r.minY / scale / step) * step, through: (bounds.height - r.minY) / scale,
      by: step)
    {
      let y = r.minY + value * scale
      c.move(to: CGPoint(x: 13, y: y))
      c.addLine(to: CGPoint(x: 18, y: y))
      c.strokePath()
      c.saveGState()
      c.translateBy(x: 2, y: y + 2)
      c.rotate(by: -.pi / 2)
      label(value).draw(at: .zero, withAttributes: attrs)
      c.restoreGState()
    }
  }
  func outline(_ rect: CGRect, in c: CGContext) {
    c.setLineWidth(1)
    c.setStrokeColor(NSColor.white.cgColor)
    c.setLineDash(phase: 0, lengths: [])
    c.stroke(rect)
    c.setStrokeColor(NSColor.black.cgColor)
    c.setLineDash(phase: 0, lengths: [4, 4])
    c.stroke(rect)
    c.setLineDash(phase: 0, lengths: [])
  }
  func drawVectorPath(in c: CGContext) {
    guard store.usesPathTool || store.layersTab == .paths || store.transformDraft?.pathTarget != nil ||
          store.pathWarp != nil else { return }
    let choices = store.selectedPathChoices
    guard !choices.isEmpty else { return }
    c.saveGState()
    defer { c.restoreGState() }
    c.translateBy(x: imageRect.minX, y: imageRect.minY)
    c.scaleBy(x: scale, y: scale)
    let projected = store.pathWarp?.pathEdit?.geometry ?? store.selectionTransform?.vectorPreviews ?? []
    let previews = Dictionary(uniqueKeysWithValues: projected.map {
      ($0.choice.target, $0)
    })
    let marquee = Dictionary(uniqueKeysWithValues: (store.pathMarquee?.previewChoices ?? []).map {
      ($0.target, $0.selection)
    })
    for choice in choices.reversed() {
      let focused = choice.target == store.pathTarget
      let preview = previews[choice.target]
      let path = preview?.path ?? (focused ? store.displayedVectorPath
        : try? PathTransform.path(choice.target, in: store.document))
      if let path {
        drawVectorPath(path, selection: preview?.choice.selection ?? marquee[choice.target] ?? choice.selection,
                       focused: focused, multiple: choices.count > 1, in: c)
      }
    }
  }

  private func drawVectorPath(_ path: VectorPath, selection: PathTransformSelection,
                              focused: Bool, multiple: Bool, in c: CGContext) {
    guard let outline = try? VectorRasterizer.outline(path) else { return }
    let focus = focused ? store.pathAnchor : nil
    c.setStrokeColor(NSColor.systemBlue.cgColor)
    c.setLineWidth(1.5 / scale)
    c.addPath(outline)
    c.strokePath()
    guard store.pathWarp == nil else { return }
    let isSelected = store.pathAnchorHighlight(selection: selection, focus: focus)
    for (i, component) in path.components.enumerated() {
      for (j, knot) in component.knots.enumerated() {
        let anchor = PathAnchorSelection(component: i, knot: j)
        let selected = (multiple && selection == .all) || isSelected(anchor)
        if selected && focus == anchor && store.transformDraft?.pathTarget == nil {
          c.setLineWidth(1 / scale)
          for handle in [knot.incoming, knot.outgoing] where handle != knot.anchor {
            c.move(to: CGPoint(x: knot.anchor.x, y: knot.anchor.y))
            c.addLine(to: CGPoint(x: handle.x, y: handle.y))
            c.strokePath()
            c.setFillColor(NSColor.systemBlue.cgColor)
            c.fillEllipse(
              in: CGRect(
                x: handle.x - 2.5 / scale, y: handle.y - 2.5 / scale,
                width: 5 / scale, height: 5 / scale))
          }
        }
        let box = CGRect(
          x: knot.anchor.x - 3 / scale, y: knot.anchor.y - 3 / scale,
          width: 6 / scale, height: 6 / scale)
        c.setFillColor((selected ? NSColor.systemBlue : NSColor.white).cgColor)
        c.fill(box)
        c.stroke(box)
      }
    }
  }
  override func mouseDown(with event: NSEvent) {
    brushNumberPrefix = nil
    pendingPixelMove = false
    cursorLocationInView = convert(event.locationInWindow,from:nil)
    beginCursorGesture(event); defer { refreshToolCursor() }
    guard activateDocument() else { return }
    if window?.isKeyWindow != true {
      window?.makeKeyAndOrderFront(nil)
    }
    synchronizeTool()
    if store.typeEditingDraft != nil, !store.finishType() { return }
    synchronizeTypeEditor()
    window?.makeFirstResponder(self)
    if store.liveLayerNudgeActive { store.flushLiveLayerNudge() }
    if store.selectionBorderNudgeTask != nil { store.cancelSelectionBorderInteraction() }
    guard !store.geometryBusy else { return }
    // Adobe Photoshop Ctrl+Option+Drag: Live Ruby Brush Diameter (horizontal) & Hardness (vertical) HUD
    if event.modifierFlags.contains([.control, .option]) && !event.modifierFlags.contains(.command) {
      let loc = convert(event.locationInWindow, from: nil)
      brushHUDAnchor = loc
      brushHUDStartSize = Double(store.brush.size)
      brushHUDStartHardness = Double(store.brush.hardness)
      needsDisplay = true
      return
    }
    // Adobe Photoshop Space+Command (temp Zoom In) / Space+Command+Option (temp Zoom Out) + Scrubby Zoom
    if spaceHeld && event.modifierFlags.contains(.command) {
      synchronizeViewport()
      tempZoomGesture = true
      tempZoomStartView = convert(event.locationInWindow, from: nil)
      tempZoomStartZoom = store.effectiveZoom
      tempZoomDragged = false
      needsDisplay = true
      return
    }
    // Adobe Photoshop Command-hold = temporary Move Tool from non-Move / non-Path tools
    if !spaceHeld && store.tool != .move && !store.usesPathTool && store.transformDraft == nil
      && !store.editingComponent && store.pathWarp == nil
      && event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command
    {
      let p = docPoint(event)
      tempMoveGesture = true
      dragModifiers = event.modifierFlags
      start = p
      end = p
      needsDisplay = true
      return
    }
    if store.pathWarp != nil {
      if spaceHeld { panningGesture = true }
      else { startPathWarpGesture(event) }
      return
    }
    if magneticDown(event) {return}
    if beginTransformReference(event) { return }
    if beginArtboardNeighbor(event) { return }
    if beginGuideGesture(event) {return}
    guard spaceHeld || store.canUseComponentCanvasTool else {
      store.status = "This tool is not available for individual channels yet. Select RGB to use it."
      return
    }
    if let draft = store.gradientFillDraft {
      start = docPoint(event)
      gradientDragStart = draft.fill
      return
    }
    if let draft = store.patternFillDraft {
      start = docPoint(event)
      patternDragStart = draft.fill.linked ? draft.fill : nil
      return
    }
    guard store.unavailableToolID == nil else { return }
    let p = docPoint(event)
    if beginPathTypePress(event){return}
    if beginShapeGesture(event,at:p) { return }
    if beginFrameGesture(event, at: p) { return }
    if beginArtboardGesture(event, at: p) { return }
    if beginCropGesture(event,at:p) { return }
    if beginPhase1ToolGesture(event, at: p) { return }
    if beginRegionRetouchGesture(event,at:p) { return }
    if let draft = store.transformDraft, !spaceHeld {
      transformStart = draft
      start = p
      if draft.selection {transformHandle=selectionTransformHit(p,draft:draft);selectionTransformGestureMode=draft.selectionMode(handle:transformHandle,modifiers:event.modifierFlags);return}
      transformHandle = draft.hitHandle(at: p, tolerance: 10 / scale)
      return
    }
    if !spaceHeld, polygonPoints.isEmpty, store.beginSelectionBorderDrag(at: p, modifiers: event.modifierFlags) {
      selectionBorderGesture = true; start = p; end = p; panningGesture = false; needsDisplay = true; return
    }
    if (store.tool == .magicWand || store.tool == .paintBucket) && !spaceHeld {
      store.colorRegionClick(at: PathPoint(p.x, p.y), modifiers: event.modifierFlags)
      return
    }
    if store.tool == .objectSelection && store.objectSelectionMode == .point && !spaceHeld {
      store.selectObject(point:.init(p.x,p.y),mode:store.selectionToolMode(modifiers:event.modifierFlags));return
    }
    if store.tool == .mixerBrush && !spaceHeld && event.modifierFlags.contains(.option) {
      store.sampleMixer(at:PathPoint(p.x,p.y));return
    }
    if store.tool == .adjustmentBrush && store.adjustmentBrushObject && !spaceHeld {
      store.applyAdjustmentObject(at:PathPoint(p.x,p.y),alternate:event.modifierFlags.contains(.option));return
    }
    if store.tool == .magicEraser && !spaceHeld {
      brushStartTime=event.timestamp;samples=[];store.beginBrush(brushSample(event),zoom:viewport.resolvedZoom);store.finishBrush();return
    }
    if store.tool == .gradient && !spaceHeld {
      if !store.editingComponent && event.modifierFlags.intersection([.option, .shift, .command, .control]) == .option {
        store.beginTemporaryEyedropper(at: p)
        needsDisplay = true
        return
      }
      store.beginGradient(at: PathPoint(p.x, p.y), zoom: scale, clickCount: event.clickCount)
      needsDisplay = true
      return
    }
    if beginRemoveGesture(event,at:p) { return }
    if store.tool.usesRetouchStroke && !spaceHeld {
      cloneHover = p
      if store.tool.samplesRetouchSource && event.modifierFlags.contains(.option) {
        store.setCloneSource(at: PathPoint(p.x, p.y))
      } else {
        start = p
        let tablet = event.subtype == .tabletPoint
        store.beginClone(
          StrokePoint(
            x: p.x, y: p.y, pressure: tablet ? unit(event.pressure) : 1,
            tiltX: tablet ? Double(event.tilt.x) * 90 : nil,
            tiltY: tablet ? Double(event.tilt.y) * 90 : nil,
            rotation: tablet ? Double(event.rotation) : nil),
          alternate: event.modifierFlags.contains(.option), eventTimestamp: event.timestamp)
        if store.cloneDraft != nil { drawingEvents.begin(); synchronizeFrameProbe() }
      }
      needsDisplay = true
      return
    }
    if store.usesPathTool && !spaceHeld {
      store.beginPath(
        at: PathPoint(p.x, p.y), tolerance: 6 / scale,
        option: event.modifierFlags.contains(.option), clickCount:event.clickCount,
        extending: event.modifierFlags.contains(.shift), allowsMarquee: true)
      needsDisplay = true
      return
    }
    dragModifiers = event.modifierFlags
    if store.tool != .polygonLasso { polygonPoints = [] }
    if !spaceHeld && store.tool == .polygonLasso {
      if polygonPoints.isEmpty {
        selectionDragMode = store.selectionMode(modifiers: event.modifierFlags)
      }
      let closesPath =
        polygonPoints.count >= 3
        && polygonPoints.first.map {
          hypot($0.x - p.x, $0.y - p.y) * scale < 6
        } == true
      if event.clickCount >= 2 || closesPath {
        finishPolygon()
      } else {
        polygonPoints.append(SelectionPoint(p.x, p.y))
      }
      needsDisplay = true
      return
    }
    selectionStartModifiers =
      store.document.selection != nil ? event.modifierFlags.intersection([.shift, .option]) : []
    selectionDragMode = store.selectionMode(modifiers: selectionStartModifiers)
    lassoPoints = []
    if (store.tool == .lasso || (store.tool == .objectSelection && store.objectSelectionMode == .lasso)) && !spaceHeld { lassoPoints.append(SelectionPoint(p.x, p.y)) }
    panningGesture = spaceHeld || store.tool == .hand
    if store.tool == .move,store.document.selection != nil,!store.editingMask,!store.editingComponent,!panningGesture,p.x>=0,p.y>=0,p.x<Double(store.document.width),p.y<Double(store.document.height),store.document.selectionCoverage(x:Int(p.x),y:Int(p.y))>0 {
      pendingPixelMove = true
      start = p
      end = p
      return
    }
    if store.tool == .move && store.autoSelect && !store.editingMask && !panningGesture {
      store.autoSelectLayer(at: p)
    }
    start = p
    end = p
    samples = []
    dragPanOrigin = store.pan
    if let l = store.activeLayer { dragLayerOrigin = CGPoint(x: l.x, y: l.y) }
    if panningGesture { return }
    beginMarqueeCreation(at: p)
    if store.tool.singlePixelMarquee != nil { singlePixelMarqueeFeather = store.selectionFeather }
    if store.tool.usesPaintingStroke {
      if (store.tool == .brush || store.tool == .pencil) && !store.editingComponent
        && event.modifierFlags.intersection([.option, .shift, .command, .control]) == .option
      {
        store.beginTemporaryEyedropper(at: p)
        needsDisplay = true
        return
      }
      brushStartTime=event.timestamp
      let point = brushSample(event)
      store.beginBrush(point,zoom:viewport.resolvedZoom,alternate:event.modifierFlags.contains(.option),
        selectionMode:store.selectionToolMode(modifiers:event.modifierFlags),eventTimestamp:event.timestamp,
        connectToPrevious:ToolCursor.connectsBrushStroke(event.modifierFlags),temporaryClear:holdsTemporaryClear)
      samples = store.brushGesture?.points ?? [point]
      if store.brushGesture != nil { drawingEvents.begin(); synchronizeFrameProbe() }
      synchronizeBrushClock()
    }
    if store.tool == .eyedropper {store.beginEyedropper(at:p,modifiers:event.modifierFlags)}
    needsDisplay = true
  }
  func brushSample(_ e:NSEvent)->StrokePoint {
    let p=docPoint(e),tablet=e.subtype == .tabletPoint
    return .init(x:p.x,y:p.y,pressure:tablet ? unit(e.pressure):1,
      tiltX:tablet ? Double(e.tilt.x)*90:nil,tiltY:tablet ? Double(e.tilt.y)*90:nil,
      rotation:tablet ? Double(e.rotation):nil,wheel:tablet ? (Double(e.tangentialPressure)+1)/2:nil,
      time:max(samples.last?.time ?? 0,(e.timestamp-brushStartTime)*1000))
  }
  func addSample(_ e:NSEvent) {
    guard store.brushGesture != nil,samples.count<100_000 else { return }
    let point=brushSample(e);samples.append(point);store.extendBrush(point,eventTimestamp:e.timestamp)
    if e.type == .leftMouseDragged { synchronizeBrushClock() }
  }
  func synchronizeBrushClock() {
    guard store.brushGesture?.needsStationarySample == true else {
      airbrushTimer?.invalidate(); airbrushTimer = nil; return
    }
    guard airbrushTimer == nil else { return }
    let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.advanceBrushClock() }
    }
    airbrushTimer = timer
    RunLoop.main.add(timer, forMode: .common)
  }
  func advanceBrushClock() {
    guard window?.isVisible == true, store.selectedTool.id == gestureToolID,
      samples.count < 100_000 else {
      airbrushTimer?.invalidate(); airbrushTimer = nil; store.cancelBrush(); return
    }
    let time = (ProcessInfo.processInfo.systemUptime - brushStartTime) * 1000
    guard time <= 3_600_000 else { airbrushTimer?.invalidate(); airbrushTimer = nil; return }
    if let point = store.advanceStationaryBrush(time: time) { samples.append(point) }
    synchronizeBrushClock()
  }
  override func mouseDragged(with event: NSEvent) {
    cursorLocationInView = convert(event.locationInWindow,from:nil); updateCursorModifiers(event.modifierFlags)
    if let anchor = brushHUDAnchor {
      let loc = convert(event.locationInWindow, from: nil)
      let dx = Double(loc.x - anchor.x)
      let dy = Double(loc.y - anchor.y)
      let nextSize = max(1.0, min(5000.0, brushHUDStartSize * exp(dx * 0.008)))
      let nextHard = max(0.0, min(1.0, brushHUDStartHardness + dy * 0.005))
      store.brush.size = nextSize
      store.brush.hardness = Float(nextHard)
      store.retouchSettings.brush.size = nextSize
      store.retouchSettings.brush.hardness = Float(nextHard)
      store.status = String(format: "Brush: %.0f px · Hardness: %.0f%%", nextSize, nextHard * 100.0)
      needsDisplay = true
      return
    }
    if tempZoomGesture {
      let loc = convert(event.locationInWindow, from: nil)
      let dx = loc.x - tempZoomStartView.x
      if abs(dx) >= 3 { tempZoomDragged = true }
      if tempZoomDragged {
        let factor = exp(dx * 0.008)
        store.setZoom(tempZoomStartZoom * factor, anchoredAt: tempZoomStartView)
        needsDisplay = true
      }
      return
    }
    if tempMoveGesture, let start {
      if transformStart == nil, hypot(docPoint(event).x - start.x, docPoint(event).y - start.y) * scale >= 2 {
        if store.beginWholeLayerMove(modifiers: event.modifierFlags) {
          transformStart = store.transformDraft
          transformHandle = -1
        }
      }
      if let original = transformStart {
        store.updateWholeLayerMove(original, from: start, to: docPoint(event), modifiers: event.modifierFlags, zoom: Double(scale))
        needsDisplay = true
      }
      return
    }
    if store.pathWarp != nil {
      if panningGesture { store.pan.width += event.deltaX; store.pan.height += event.deltaY }
      else { updatePathWarpGesture(event) }
      needsDisplay = true
      return
    }
    if store.pathMarquee != nil {
      let point = docPoint(event)
      store.updatePathMarquee(to: .init(point.x, point.y), scale: scale)
      needsDisplay = true
      return
    }
    if selectionBorderGesture {
      store.updateSelectionBorderDrag(to: docPoint(event), modifiers: event.modifierFlags); needsDisplay = true; return
    }
    if advanceMarqueeCreation(to: docPoint(event), modifiers: event.modifierFlags) { return }
    if store.eyedropperGesture != nil {store.requestEyedropper(at:docPoint(event));needsDisplay=true;return}
    if dragTransformReference(event) { return }
    if store.artboardNeighborPress != nil { needsDisplay = true; return }
    if magneticMotion(event,dragging:true) {return}
    if dragGuideGesture(event) {return}
    if dragShapeGesture(event) { return }
    if dragFrameGesture(event) { return }
    if dragArtboardGesture(event) { return }
    if dragCropGesture(event) { return }
    if dragPhase1ToolGesture(event) { return }
    if dragRegionRetouchGesture(event) { return }
    if dragRemoveGesture(event) { return }
    if store.gradientGesture != nil {
      let p = docPoint(event)
      store.dragGradient(to: PathPoint(p.x, p.y), shift: event.modifierFlags.contains(.shift))
      needsDisplay = true
      return
    }
    if store.gradientFillDraft != nil {
      if let initial = gradientDragStart, let start {
        let p = docPoint(event)
        store.dragGradientFill(from: initial, x: p.x - start.x, y: p.y - start.y)
      }
      return
    }
    if store.patternFillDraft != nil {
      if let initial = patternDragStart, let start {
        let p = docPoint(event)
        store.dragPatternFill(from: initial, x: p.x - start.x, y: p.y - start.y)
      }
      return
    }
    if store.cloneDraft != nil {
      let previous = cloneHover
      let p = docPoint(event)
      cloneHover = p
      let tablet = event.subtype == .tabletPoint
      store.extendClone(
        StrokePoint(
          x: p.x, y: p.y, pressure: tablet ? unit(event.pressure) : 1,
          tiltX: tablet ? Double(event.tilt.x) * 90 : nil,
          tiltY: tablet ? Double(event.tilt.y) * 90 : nil,
          rotation: tablet ? Double(event.rotation) : nil), eventTimestamp: event.timestamp)
      invalidateRetouchFeedback(from: previous)
      return
    }
    if store.freeformGesture != nil {let p=docPoint(event);store.extendFreeform(to:.init(p.x,p.y));needsDisplay=true;return}
    if store.pathGesture != nil {
      let p = docPoint(event)
      store.dragPath(to: PathPoint(p.x, p.y), option: event.modifierFlags.contains(.option))
      needsDisplay = true
      return
    }
    if store.tool == .move, !panningGesture, let start {
      if beginArtworkDrag(with: event, origin: start) { return }
      if transformStart == nil, hypot(docPoint(event).x - start.x, docPoint(event).y - start.y) * scale >= 2 {
        if pendingPixelMove {
          if store.beginSelectedPixelMove(at: start, modifiers: dragModifiers) {
            transformStart = store.transformDraft
          }
        } else if store.beginWholeLayerMove(modifiers: dragModifiers) {
          transformStart = store.transformDraft
          transformHandle = -1
        }
      }
    }
    if let original = transformStart, let start {
      if original.movingLayers{store.updateWholeLayerMove(original,from:start,to:docPoint(event),modifiers:event.modifierFlags,zoom:Double(scale));needsDisplay=true;return}
      if original.movingPixels {store.updateSelectedPixelMove(original,from:start,to:docPoint(event),modifiers:event.modifierFlags,zoom:Double(scale));needsDisplay=true;return}
      if original.selection {guard original.supportsSelectionMode(selectionTransformGestureMode ?? .free) else{return};store.updateTransform(original.selectionDragging(handle:transformHandle,from:start,to:docPoint(event),mode:selectionTransformGestureMode ?? .free,shift:event.modifierFlags.contains(.shift),option:event.modifierFlags.contains(.option)));needsDisplay=true;return}
      store.updateTransform(
        original.dragging(
          handle: transformHandle, from: start, to: docPoint(event),
          shift: event.modifierFlags.contains(.shift), option: event.modifierFlags.contains(.option)
        ))
      needsDisplay = true
      return
    }
    guard store.unavailableToolID == nil else { return }
    end = docPoint(event)
    dragModifiers = event.modifierFlags
    if !panningGesture && store.tool.usesPaintingStroke {
      addSample(event)
      // The canvas invalidates when a prepared preview is published. Input alone
      // does not change the displayed pixels or a painting gesture overlay.
      return
    }
    if !panningGesture && (store.tool == .lasso || (store.tool == .objectSelection && store.objectSelectionMode == .lasso)), let end, lassoPoints.count < 100_000 {
      lassoPoints.append(SelectionPoint(end.x, end.y))
    }
    if panningGesture {
      store.pan.width += event.deltaX
      store.pan.height += event.deltaY
    }
    needsDisplay = true
  }
  override func mouseUp(with event: NSEvent) {
    let wasTemporaryEyedropper = store.eyedropperGesture?.temporary == true
    if store.eyedropperGesture != nil {store.requestEyedropper(at:docPoint(event),finishing:true)}
    defer { endCursorGesture(event) }
    defer { synchronizeFrameProbe() }
    drawingEvents.end()
    airbrushTimer?.invalidate();airbrushTimer=nil
    defer {
      start = nil
      end = nil
      pendingPixelMove = false
      samples = []
      lassoPoints = []
      panningGesture = false
      tempZoomGesture = false
      tempZoomDragged = false
      tempMoveGesture = false
      brushHUDAnchor = nil
      transformStart = nil;selectionTransformGestureMode=nil
      cropStart = nil; cropLineGesture = false
      patternDragStart = nil
      gradientDragStart = nil
      needsDisplay = true
    }
    if wasTemporaryEyedropper { return }
    if brushHUDAnchor != nil { return }
    if tempZoomGesture {
      if !tempZoomDragged {
        let factor = event.modifierFlags.contains(.option) ? (1.0 / 1.25) : 1.25
        store.setZoom(store.effectiveZoom * factor, anchoredAt: tempZoomStartView)
      }
      return
    }
    if tempMoveGesture {
      if transformStart != nil { store.commitTransform() }
      return
    }
    if store.pathWarp != nil {
      if let gesture = pathWarpGesture {
        let point = docPoint(event)
        if point != gesture.documentStart { updatePathWarpGesture(event) }
      }
      finishPathWarpGesture()
      return
    }
    if store.pathMarquee != nil {
      let point = docPoint(event)
      store.updatePathMarquee(to: .init(point.x, point.y), scale: scale)
      store.finishPathMarquee()
      return
    }
    if selectionBorderGesture {
      selectionBorderGesture = false
      store.updateSelectionBorderDrag(to: docPoint(event), modifiers: event.modifierFlags)
      store.finishSelectionBorderDrag(); return
    }
    if finishMarqueeCreation(at: docPoint(event), modifiers: event.modifierFlags) { return }
    if store.tool == .magneticLasso,store.magneticDraft != nil,!panningGesture {return}
    if endPathTypePress(event){return}
    if endTransformReference(event) { return }
    if endArtboardNeighbor(event) { return }
    if endGuideGesture(event) {return}
    if endShapeGesture(event) { return }
    if endFrameGesture(event) { return }
    if endArtboardGesture(event) { return }
    if endCropGesture(event) { return }
    if endPhase1ToolGesture(event) { return }
    if endRegionRetouchGesture(event) { return }
    if endRemoveGesture(event) { return }
    if store.gradientGesture != nil {
      let p = docPoint(event)
      store.dragGradient(to: PathPoint(p.x, p.y), shift: event.modifierFlags.contains(.shift))
      store.finishGradient()
      return
    }
    if store.gradientFillDraft != nil {
      if let initial = gradientDragStart, let start {
        let p = docPoint(event)
        store.dragGradientFill(from: initial, x: p.x - start.x, y: p.y - start.y)
      }
      return
    }
    if store.patternFillDraft != nil {
      if let initial = patternDragStart, let start {
        let p = docPoint(event)
        store.dragPatternFill(from: initial, x: p.x - start.x, y: p.y - start.y)
      }
      return
    }
    if store.cloneDraft != nil {
      let p = docPoint(event)
      cloneHover = p
      let tablet = event.subtype == .tabletPoint
      store.extendClone(
        StrokePoint(
          x: p.x, y: p.y, pressure: tablet ? unit(event.pressure) : 1,
          tiltX: tablet ? Double(event.tilt.x) * 90 : nil,
          tiltY: tablet ? Double(event.tilt.y) * 90 : nil,
          rotation: tablet ? Double(event.rotation) : nil), eventTimestamp: event.timestamp)
      store.finishClone()
      return
    }
    if store.freeformGesture != nil {let p=docPoint(event);store.extendFreeform(to:.init(p.x,p.y));store.finishFreeform();return}
    if store.pathGesture != nil {
      store.endPathGesture()
      return
    }
    if let original=transformStart,original.movingLayers,let start{store.updateWholeLayerMove(original,from:start,to:docPoint(event),modifiers:event.modifierFlags,zoom:Double(scale));store.commitTransform();return}
    if let original=transformStart,original.movingPixels,let start {store.updateSelectedPixelMove(original,from:start,to:docPoint(event),modifiers:event.modifierFlags,zoom:Double(scale));store.commitTransform();return}
    if transformStart != nil { return }
    guard let a = start, store.unavailableToolID == nil, !panningGesture else { return }
    let b = docPoint(event)
    switch store.tool {
    case .quickSelection,.selectionBrush,.adjustmentBrush, .brush, .eraser, .pencil, .colorReplacement, .mixerBrush, .patternStamp, .backgroundEraser:
      addSample(event);store.finishBrush()
    case .move:
      guard hypot(b.x - a.x, b.y - a.y) * scale >= 2 else { return }
      if pendingPixelMove {
        store.error = "Selected pixel movement requires an editable RGB raster or Background layer."
        return
      }
      if let l = store.activeLayer {
        if store.editingMask && !l.effectiveMaskProperties.linked {
          let delta = Transform2D.translation((b.x - a.x).rounded(), (b.y - a.y).rounded())
          if let inverse = try? l.coordinateTransform.inverted() {
            store.updateMask(l.id) { $0.transform = inverse * delta * l.maskCoordinateTransform }
          }
        } else {
          var dx=Double(b.x-a.x),dy=Double(b.y-a.y)
          if let bounds=store.activeLayerBounds {
            (dx,dy)=store.guideMoveOffset(bounds,dx:dx,dy:dy,zoom:Double(scale),modifiers:event.modifierFlags)
          }
          store.perform(.move(l.id,Int(Double(dragLayerOrigin.x)+dx),Int(Double(dragLayerOrigin.y)+dy)))
        }
      }
    case .objectSelection:
      if hypot(b.x-a.x,b.y-a.y)*scale<3 {store.selectObject(point:.init(b.x,b.y),mode:selectionDragMode)}
      else if store.objectSelectionMode == .lasso {
        lassoPoints.append(.init(b.x,b.y));if lassoPoints.count>=3{store.selectObject(shape:.polygon(lassoPoints),mode:selectionDragMode)}
      } else if let rect=Self.dragRect(from:a,to:b,flags:[],width:store.document.width,height:store.document.height) {store.selectObject(shape:.rectangle(rect),mode:selectionDragMode)}
    case .lasso:
      lassoPoints.append(SelectionPoint(b.x, b.y))
      if lassoPoints.count >= 3 {
        store.selectShape(.polygon(lassoPoints), mode: selectionDragMode)
      }
    case .rowMarquee, .columnMarquee:
      if let axis = store.tool.singlePixelMarquee,
         let rect = axis.rectangle(at: axis == .row ? b.y : b.x,
           width: store.document.width, height: store.document.height) {
        store.performGeometry(.selectShape(.rectangle(rect), selectionDragMode, false, singlePixelMarqueeFeather))
      }
    case .marquee, .ellipticalMarquee:
      if let rect = Self.dragRect(
        from: a, to: b,
        flags: event.modifierFlags.subtracting(selectionStartModifiers),
        width: store.document.width, height: store.document.height, clipToCanvas: false)
      {
        store.selectShape(
          store.tool == .ellipticalMarquee ? .ellipse(rect) : .rectangle(rect),
          mode: selectionDragMode)
      } else if selectionDragMode == .replace {
        store.perform(.selection(nil))
      }
    case .crop: break
    case .text, .verticalText:
      store.beginType(at: a, end: b)
      synchronizeTypeEditor()
    case .zoom:
      synchronizeViewport()
      store.stepZoom(
        inward: !event.modifierFlags.contains(.option),
        anchoredAt: convert(event.locationInWindow, from: nil))
    default: break
    }
  }
  override func scrollWheel(with event: NSEvent) {
    guard activateDocument() else { return }
    synchronizeViewport()
    if event.modifierFlags.contains(.command) || event.modifierFlags.contains(.option) {
      store.setZoom(
        store.effectiveZoom * exp(-event.scrollingDeltaY * 0.015),
        anchoredAt: convert(event.locationInWindow, from: nil))
    } else {
      // The viewport stores the content offset in flipped coordinates.
      // AppKit has already applied the user's scroll-direction preference.
      store.pan.width += event.scrollingDeltaX
      store.pan.height += event.scrollingDeltaY
    }
    needsDisplay = true
  }
  override func magnify(with event: NSEvent) {
    guard activateDocument() else { return }
    synchronizeViewport()
    store.setZoom(
      store.effectiveZoom * (1 + event.magnification),
      anchoredAt: convert(event.locationInWindow, from: nil))
    needsDisplay = true
  }
  func finishPolygon() {
    if polygonPoints.count >= 3 {
      store.selectShape(.polygon(polygonPoints), mode: selectionDragMode)
    }
    polygonPoints = []
    start = nil
    end = nil
    needsDisplay = true
  }
  override func keyDown(with event: NSEvent) {
    let prefix = brushNumberPrefix
    brushNumberPrefix = nil
    updateCursorModifiers(event.modifierFlags); defer { refreshToolCursor() }
    guard activateDocument() else { return }
    if let warp = store.pathWarp {
      if event.keyCode == 53 { finishPathWarpGesture(); store.cancelWarp() }
      else if [36, 76].contains(event.keyCode) { finishPathWarpGesture(); store.commitPathWarp() }
      else if event.keyCode == 49 { spaceHeld = true }
      else if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "z" {
        if event.modifierFlags.contains(.shift) { warp.redo() } else { warp.undo() }
      }
      return
    }
    if event.keyCode == 53, store.pathMarquee != nil {
      store.cancelPathMarquee()
      needsDisplay = true
      return
    }
    if event.keyCode == 49, creatingMarquee { spaceHeld = true; needsDisplay = true; return }
    if event.keyCode == 53, marqueeCreation != nil { cancelMarqueeCreation(); return }
    if event.keyCode == 53, selectionBorderGesture || store.selectionBorderNudgeTask != nil {
      store.cancelSelectionBorderInteraction(); selectionBorderGesture = false; start = nil; end = nil; needsDisplay = true; return
    }
    if event.keyCode == 53, store.eyedropperGesture != nil {store.cancelEyedropper(restore:true);needsDisplay=true;return}
    if event.keyCode == 53, transformReferenceGesture != nil { cancelTransformReference(); return }
    if store.transformDraft?.movingPixels == true || store.transformDraft?.movingLayers == true {if event.keyCode==53{store.cancelTransform()}else if [36,76].contains(event.keyCode){store.commitTransform()};return}
    if event.keyCode == 53, store.artboardNeighborPress != nil { store.artboardNeighborPress = nil; needsDisplay = true; return }
    if event.keyCode==53,store.guideGesture != nil {store.guideGesture=nil;needsDisplay=true;return}
    if [51,117].contains(event.keyCode),store.tool == .move,!store.selectedGuides.isEmpty,!event.modifierFlags.contains(.command) {store.clearCanvasGuides(selected:true);needsDisplay=true;return}
    if magneticKey(event) {return}
    if store.handleWorkspaceKey(event) { return }
    if store.gradientFillDraft != nil {
      if event.keyCode == 53 {
        store.cancelGradientFill()
      } else if [36, 76].contains(event.keyCode) {
        store.commitGradientFill()
      } else {
        super.keyDown(with: event)
      }
      return
    }
    if store.patternFillDraft != nil {
      if event.keyCode == 53 {
        store.cancelPatternFill()
      } else if [36, 76].contains(event.keyCode) {
        store.commitPatternFill()
      } else {
        super.keyDown(with: event)
      }
      return
    }
    synchronizeTool()
    if cropKey(event) { needsDisplay = true; return }
    if regionRetouchKey(event) { needsDisplay = true; return }
    if removeKey(event) { needsDisplay = true; return }
    if event.keyCode == 53 && store.shapeGesture != nil { store.shapeGesture=nil;needsDisplay=true;return }
    if event.keyCode == 53 && store.frameGesture != nil { store.frameGesture = nil; needsDisplay = true; return }
    if event.keyCode == 53 && store.artboardGesture != nil { store.artboardGesture = nil; needsDisplay = true; return }
    if event.keyCode == 53 && store.gradientGesture != nil {
      store.cancelGradientGesture()
      needsDisplay = true
      return
    }
    if [51, 117].contains(event.keyCode), !event.modifierFlags.contains(.command),
      store.deleteGradientStop()
    {
      needsDisplay = true
      return
    }
    if event.keyCode == 53 && store.brushGesture != nil {
      drawingEvents.end()
      airbrushTimer?.invalidate();airbrushTimer=nil;store.cancelBrush();start=nil;samples=[];needsDisplay=true;return
    }
    if event.keyCode == 53 && (store.peopleWorkspace.busy || store.peopleWorkspace.presented) {
      store.peopleWorkspace.close(); needsDisplay = true; return
    }
    if event.keyCode == 53 && store.objectFinder.busy {
      store.stopObjectFinder(); needsDisplay = true; return
    }
    if event.keyCode == 53 && store.geometryBusy {
      store.cancelActiveOperation()
      return
    }
    if event.keyCode == 53 && store.cloneDraft != nil {
      drawingEvents.end()
      store.cancelClone()
      start = nil
      needsDisplay = true
      return
    }
    if store.usesPathTool && store.transformDraft?.pathTarget == nil && !event.modifierFlags.contains(.command) {
      switch event.keyCode {
      case 36, 76:
        store.finishPath()
        needsDisplay = true
        return
      case 53:
        store.finishPath(cancelGesture: true)
        needsDisplay = true
        return
      case 51:
        store.deletePathAnchor()
        needsDisplay = true
        return
      default: break
      }
    }
    if event.keyCode == 53, start != nil,
      [.lasso, .marquee, .ellipticalMarquee, .rowMarquee, .columnMarquee, .crop].contains(store.tool)
    {
      lassoPoints = []
      start = nil
      end = nil
      needsDisplay = true
      return
    }
    if store.tool == .polygonLasso && !polygonPoints.isEmpty {
      switch event.keyCode {
      case 36, 76:
        finishPolygon()
        return
      case 53:
        polygonPoints = []
        needsDisplay = true
        return
      case 51:
        polygonPoints.removeLast()
        needsDisplay = true
        return
      default: break
      }
    }
    if store.transformDraft != nil {
      switch event.keyCode {
      case 36, 76:
        store.commitTransform()
        return
      case 53:
        store.cancelTransform()
        return
      case 123, 124, 125, 126:
        if var draft = store.transformDraft {
          let step = event.modifierFlags.contains(.shift) ? 10.0 : 1.0
          if draft.selection {let dx=event.keyCode==123 ? -step:event.keyCode==124 ? step:0,dy=event.keyCode==125 ? step:event.keyCode==126 ? -step:0;store.updateTransform(draft.selectionApplying(.translation(dx,dy)));return}
          if event.keyCode == 123 { draft.centerX -= step }
          if event.keyCode == 124 { draft.centerX += step }
          if event.keyCode == 125 { draft.centerY += step }
          if event.keyCode == 126 { draft.centerY -= step }
          store.updateTransform(draft)
        }
        return
      default: break
      }
    }
    if window.map({ $0.firstResponder === self && $0.attachedSheet == nil }) != false {
      if store.tool == .brush, store.canConfigureCanvasBrush, store.unavailableToolID == nil,
        event.modifierFlags.intersection([.command,.control,.option,.function]).isEmpty,
        event.characters == "`" || event.characters == "~" {
        temporaryClearKey = event.keyCode
        return
      }
      if store.applyBrushModeKey(event) || store.applyBrushTipKey(event) { return }
      let result = store.applyBrushNumber(event, following: prefix)
      brushNumberPrefix = result.prefix
      if result.handled { return }
    }
    if store.nudgeSelectionBorder(keyCode:event.keyCode,modifiers:event.modifierFlags){return}
    if store.nudgeSelectedPixels(keyCode:event.keyCode,modifiers:event.modifierFlags){return}
    if store.nudgeWholeLayersLive(keyCode:event.keyCode,modifiers:event.modifierFlags){needsDisplay=true;return}
    // Photoshop Fill Foreground (Option+Delete) / Fill Background (Command+Delete),
    // plus Shift to Preserve Transparency.
    if [51, 117].contains(event.keyCode),
      event.modifierFlags.intersection([.control, .function]).isEmpty {
      let hasOption = event.modifierFlags.contains(.option)
      let hasCommand = event.modifierFlags.contains(.command)
      if hasOption != hasCommand {
        if store.fillWithColorShortcut(
          background: hasCommand,
          preserveTransparency: event.modifierFlags.contains(.shift))
        {
          needsDisplay = true
          return
        }
      }
    }
    // A mode chord passed through by a focused field or an unavailable mode
    // command must never act as an unmodified tool-selection or color key.
    guard !event.modifierFlags.contains(.command), BrushModeChoice.directChoice(event) == nil,
      let key = event.charactersIgnoringModifiers?.lowercased()
    else {
      super.keyDown(with: event)
      return
    }
    if event.modifierFlags.intersection([.control, .option, .function]).isEmpty {
      if store.chooseShortcut(key, cycle: event.modifierFlags.contains(.shift)) || store.handleSwatchShortcut(key) {
        return
      }
    }
    switch key {
    case " ":
      spaceHeld = true
      window?.invalidateCursorRects(for: self)
    case "\r": if store.tool == .crop && store.unavailableToolID == nil { store.cropToSelection() }
    case "[":
      let mods = event.modifierFlags.intersection([.command, .control, .option, .shift, .function])
      if mods == [.shift] {
        if store.tool.usesRetouchStroke {
          store.retouchSettings.brush.hardness = max(0, store.retouchSettings.brush.hardness - 0.25)
        } else {
          store.brush.hardness = max(0, store.brush.hardness - 0.25)
        }
      } else if mods.isEmpty {
        if store.tool.usesRetouchStroke {
          store.retouchSettings.brush.size = max(1, store.retouchSettings.brush.size - max(1, store.retouchSettings.brush.size * 0.15))
        } else {
          store.setBrushDiameter(max(1, store.brush.size - max(1, store.brush.size * 0.15)))
        }
      } else { super.keyDown(with: event); return }
      needsDisplay = true
    case "]":
      let mods = event.modifierFlags.intersection([.command, .control, .option, .shift, .function])
      if mods == [.shift] {
        if store.tool.usesRetouchStroke {
          store.retouchSettings.brush.hardness = min(1, store.retouchSettings.brush.hardness + 0.25)
        } else {
          store.brush.hardness = min(1, store.brush.hardness + 0.25)
        }
      } else if mods.isEmpty {
        if store.tool.usesRetouchStroke {
          store.retouchSettings.brush.size = min(2048, store.retouchSettings.brush.size + max(1, store.retouchSettings.brush.size * 0.15))
        } else {
          store.setBrushDiameter(min(2048, store.brush.size + max(1, store.brush.size * 0.15)))
        }
      } else { super.keyDown(with: event); return }
      needsDisplay = true
    case "{":
      if store.tool.usesRetouchStroke {
        store.retouchSettings.brush.hardness = max(0, store.retouchSettings.brush.hardness - 0.25)
      } else {
        store.brush.hardness = max(0, store.brush.hardness - 0.25)
      }
      needsDisplay = true
    case "}":
      if store.tool.usesRetouchStroke {
        store.retouchSettings.brush.hardness = min(1, store.retouchSettings.brush.hardness + 0.25)
      } else {
        store.brush.hardness = min(1, store.brush.hardness + 0.25)
      }
      needsDisplay = true
    case "\u{1b}": store.perform(.selection(nil))
    case "\u{7f}": store.clear()
    default: super.keyDown(with: event)
    }
  }
  override func keyUp(with event: NSEvent) {
    if temporaryClearKey == event.keyCode {
      temporaryClearKey = nil
      refreshToolCursor()
      return
    }
    if [123, 124, 125, 126].contains(event.keyCode), store.liveLayerNudgeActive {
      store.flushLiveLayerNudge()
      return
    }
    if event.keyCode == 49 || event.charactersIgnoringModifiers == " " {
      updateCursorModifiers(event.modifierFlags)
      spaceHeld = false
      needsDisplay = true
      window?.invalidateCursorRects(for: self)
    } else {
      super.keyUp(with: event)
    }
  }
  static func dragRect(
    from a: CGPoint, to b: CGPoint, flags: NSEvent.ModifierFlags, width: Int, height: Int,
    clipToCanvas: Bool = true
  ) -> IntRect? {
    var dx = b.x - a.x
    var dy = b.y - a.y
    if flags.contains(.shift) {
      let side = max(abs(dx), abs(dy))
      dx = dx < 0 ? -side : side
      dy = dy < 0 ? -side : side
    }
    let opposite = flags.contains(.option) ? CGPoint(x: a.x - dx, y: a.y - dy) : a
    let end = CGPoint(x: a.x + dx, y: a.y + dy)
    if !clipToCanvas {
      let x = Int(floor(min(opposite.x, end.x)))
      let y = Int(floor(min(opposite.y, end.y)))
      let w = Int(ceil(max(opposite.x, end.x))) - x
      let h = Int(ceil(max(opposite.y, end.y))) - y
      return w > 0 && h > 0 ? IntRect(x: x, y: y, width: w, height: h) : nil
    }
    let x = max(0, min(width, Int(floor(min(opposite.x, end.x)))))
    let y = max(0, min(height, Int(floor(min(opposite.y, end.y)))))
    let x1 = max(x, min(width, Int(ceil(max(opposite.x, end.x)))))
    let y1 = max(y, min(height, Int(ceil(max(opposite.y, end.y)))))
    return x1 > x && y1 > y ? IntRect(x: x, y: y, width: x1 - x, height: y1 - y) : nil
  }
}
