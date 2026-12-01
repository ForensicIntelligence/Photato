import AppKit
import Observation
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

/// The modal preview uses the same document-to-backing-pixel geometry as the canvas.
@MainActor @Observable final class ShapeBlurPreview {
  struct Detail {
    let request: RasterPreviewRequest
    let image: CGImage
    let regional: Bool
  }

  private struct RasterInput: Sendable {
    let pixels: Surface
    let settings: ClassicDetailSettings
    let layer: Layer
    let composesLayers: Bool

    init?(document: CraftDocument, draft: FilterDraft) {
      guard draft.filter.kind == .shapeBlur, draft.channelTarget == nil, draft.maskTarget == nil,
        draft.modeComponents.isEmpty, draft.inkTargets.isEmpty, draft.filterID == nil,
        draft.rawDevelopment == nil, !draft.saveMaskToChannels,
        document.colorMode == .rgb, document.inkMode == nil, document.restrictedMode == nil,
        document.videoTimeline == nil, !document.isChannelOnly,
        document.width > RasterFilterEngine.maximumPixels / document.height,
        let layer = document.layers.first(where: { $0.id == draft.id }),
        layer.visible, layer.opacity > 0, layer.blendMode != .dissolve, !layer.isClipped,
        !document.isImageLocked(layer.id), !layer.isGroup, layer.parentID == nil,
        layer.coordinateTransform == .identity, layer.affine == nil,
        layer.sourceProjection == nil, layer.nativeMode == nil,
        layer.warp == nil, layer.shape == nil, layer.smartObject == nil, layer.smartFilters == nil,
        layer.importedSmartAppearance == nil, layer.vectorMask == nil, layer.style == nil,
        case let .raster(pixels) = layer.content,
        pixels.width == document.width, pixels.height == document.height, pixels.depth == document.depth,
        pixels.colorEncoding == (document.depth == .f32 ? .linearRGB : .sRGB),
        let settings = draft.filter.classicDetail else { return nil }
      let composesLayers = layer.mask != nil || layer.blendMode != .normal ||
        document.layers.filter { $0.visible && $0.opacity > 0 }.count > 1
      guard (document.layers.count == 1 && !composesLayers) ||
        RasterStackPreview.supports(document) else { return nil }
      self.pixels = pixels
      self.settings = settings
      self.layer = layer
      self.composesLayers = composesLayers
    }

    func render(_ request: RasterPreviewRequest, in document: CraftDocument, filtered: Bool) throws -> CGImage? {
      try settings.validate(kind: .shapeBlur)
      let region = request.region
      let protectedAlpha = document.isTransparencyLocked(layer.id)
      let edited = filtered ? try PagedShapeBlur.preview(pixels, settings: settings, region: region,
        selection: document.selection, selectionMask: document.selectionMask,
        preserveTransparency: protectedAlpha) : nil
      let composed: Surface?
      if composesLayers {
        composed = try RasterStackPreview.composite(document, region: region, replacing: layer.id, with: edited)
      } else {
        let view = try edited ?? pixels.cropped(to: region)
        composed = try composite(view, layer: layer, in: document, filtered: filtered, protectedAlpha: protectedAlpha)
      }
      guard let composite = composed else { return nil }
      let local = try RasterPreviewRequest(region: IntRect(x: 0, y: 0, width: region.width, height: region.height),
        width: request.width, height: request.height)
      return try ColorManagement.displayImage(local.reducing(composite), in: document)
    }

    private func composite(_ view: Surface, layer: Layer, in document: CraftDocument,
      filtered: Bool, protectedAlpha: Bool) throws -> Surface?
    {
      let paged = document.width > Surface.maximumDensePixels / document.height
      // In paged RGB16, an opaque full layer bypasses the Normal working grid.
      // For RGB8 and RGB32 the opaque samples also survive Normal unchanged.
      let opaqueViewport = try paged && layer.opacity == 1 && view.isOpaque()
      if try opaqueViewport && (document.depth != .u16 || pixels.isOpaque()) {
        return try view.floatingStorageView()
      }

      var patch = try CraftDocument(width: view.width, height: view.height, depth: document.depth)
      var localLayer = layer
      localLayer.content = .raster(view)
      patch.layers = [localLayer]
      patch.activeLayerID = localLayer.id
      let blended = try Renderer.composite(patch)
      if opaqueViewport && filtered && !protectedAlpha {
        // Filtering may round remote alpha to one. Use the patch before the
        // full render only when either full-layer outcome produces these bits.
        guard blended == (try view.floatingStorageView()) else { return nil }
      }
      return blended
    }
  }

  private(set) var detail: Detail?
  private(set) var detailBusy = false
  private(set) var detailError: String?
  private(set) var fit = false
  private(set) var zoom = 1.0
  private(set) var pan = CGSize.zero
  private var size = CGSize.zero
  private var backing = 1.0
  private var documentSize = CGSize(width: 1, height: 1)
  private var showFiltered = true
  @ObservationIgnored private var document: CraftDocument?
  @ObservationIgnored private var original: Surface?
  @ObservationIgnored private var filtered: Surface?
  @ObservationIgnored private var rasterInput: RasterInput?
  @ObservationIgnored private var requested: RasterPreviewRequest?
  @ObservationIgnored private var sequence = 0
  @ObservationIgnored private(set) var task: Task<Void, Never>?

  var canNavigate: Bool { size.width > 0 && size.height > 0 }
  var viewport: CanvasViewport {
    var view = CanvasViewport(documentSize: documentSize, size: size, backingScale: backing, zoom: zoom, pan: pan)
    if fit { view.zoom = view.fitZoom }
    if view.resolvedZoom >= 1 {
      // Align actual-pixel drawing to the same origin as the requested crop.
      let origin = view.imageRect.origin
      view.pan.width += (origin.x * view.backing).rounded() / view.backing - origin.x
      view.pan.height += (origin.y * view.backing).rounded() / view.backing - origin.y
    }
    return view
  }

  var apiState: [String: Any] {
    let view = viewport
    var state: [String: Any] = [
      "zoom": view.resolvedZoom, "fit": fit, "panX": pan.width, "panY": pan.height,
      "backingScale": view.backing, "detailBusy": detailBusy,
      "detailError": detailError as Any? ?? NSNull(),
      "detailSource": detail.map { $0.regional ? "region" : "composite" } as Any? ?? NSNull()
    ]
    if let r = detail?.request {
      state["detail"] = ["x": r.region.x, "y": r.region.y, "width": r.region.width, "height": r.region.height,
        "pixelWidth": r.width, "pixelHeight": r.height]
    } else {
      state["detail"] = NSNull()
    }
    return state
  }

  func prepare(_ document: CraftDocument, showFiltered: Bool) {
    close()
    documentSize = CGSize(width: document.width, height: document.height)
    self.showFiltered = showFiltered
    zoom = 1
    fit = false
    pan = .zero
  }

  func updateViewport(size: CGSize, backingScale: Double) {
    guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return }
    let scale = backingScale.isFinite && backingScale > 0 ? backingScale : 1
    guard self.size != size || backing != scale else { return }
    let ratio = backing / scale
    self.size = size
    backing = scale
    pan = clampedPan(CGSize(width: pan.width * ratio, height: pan.height * ratio))
    schedule()
  }

  func setZoom(_ value: Double, anchoredAt point: CGPoint? = nil) {
    let next = CanvasViewport.bounded(value)
    let adjusted = viewport.pan(for: next, anchoredAt: point ?? CGPoint(x: size.width / 2, y: size.height / 2))
    zoom = next
    fit = false
    pan = clampedPan(adjusted)
    schedule()
  }

  func stepZoom(inward: Bool) { setZoom(CanvasViewport.step(from: viewport.resolvedZoom, inward: inward)) }

  func fitImage() {
    fit = true
    pan = .zero
    schedule()
  }

  func move(by delta: CGSize) {
    guard !fit, delta.width.isFinite, delta.height.isFinite else { return }
    let next = clampedPan(CGSize(width: pan.width + delta.width, height: pan.height + delta.height))
    guard next != pan else { return }
    pan = next
    schedule()
  }

  func rect(for region: IntRect) -> CGRect {
    let view = viewport
    let r = view.imageRect
    return CGRect(x: r.minX + Double(region.x) * view.scale, y: r.minY + Double(region.y) * view.scale,
      width: Double(region.width) * view.scale, height: Double(region.height) * view.scale)
  }

  func show(_ filtered: Bool) {
    guard showFiltered != filtered else { return }
    showFiltered = filtered
    invalidate()
    schedule()
  }

  func beginRender(document: CraftDocument, draft: FilterDraft) {
    self.document = document
    rasterInput = RasterInput(document: document, draft: draft)
    filtered = nil
    if showFiltered { invalidate() }
    schedule()
  }

  func updateSources(document: CraftDocument, edited: Surface?, original: Surface?) {
    self.document = document
    self.filtered = edited
    if let original { self.original = original }
    if showFiltered || original != nil {
      invalidate()
      schedule()
    }
  }

  func close() {
    invalidate()
    document = nil
    original = nil
    filtered = nil
    rasterInput = nil
  }

  private func clampedPan(_ value: CGSize) -> CGSize {
    let scale = viewport.scale
    let x = max(0, (documentSize.width * scale - size.width) / 2)
    let y = max(0, (documentSize.height * scale - size.height) / 2)
    return CGSize(width: max(-x, min(x, value.width)), height: max(-y, min(y, value.height)))
  }

  private func invalidate() {
    sequence += 1
    task?.cancel()
    task = nil
    requested = nil
    detail = nil
    detailBusy = false
    detailError = nil
  }

  private func schedule() {
    let view = viewport
    let baseDensity = min(1, 2048 / max(documentSize.width, documentSize.height))
    let displayFiltered = showFiltered
    let source = displayFiltered ? filtered : original
    let raster = rasterInput
    guard canNavigate, let document, source != nil || raster != nil, view.resolvedZoom > baseDensity else {
      if requested != nil { invalidate() }
      return
    }
    let geometry = view.largeCanvasRequest
    if source == nil, geometry.region.width > RasterPreviewRequest.maximumPixels / geometry.region.height {
      if requested != nil { invalidate() }
      return
    }
    guard let request = try? RasterPreviewRequest(region: geometry.region, width: geometry.width, height: geometry.height),
      requested != request else { return }
    sequence += 1
    let current = sequence
    task?.cancel()
    requested = request
    detailBusy = true
    detailError = nil
    task = Task { [weak self] in
      // Keep panning responsive and coalesce requests while the pointer moves.
      do {
        try await Task.sleep(for: .milliseconds(35))
        let worker = Task.detached(priority: .userInitiated) { () throws -> CGImage? in
          if let source { return try ColorManagement.displayImage(request.reducing(source), in: document) }
          return try raster?.render(request, in: document, filtered: displayFiltered)
        }
        let image = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
        try Task.checkCancellation()
        guard let self, self.sequence == current else { return }
        if let image { self.detail = Detail(request: request, image: image, regional: source == nil) }
        self.detailBusy = false
      } catch {
        guard let self, self.sequence == current, !Task.isCancelled else { return }
        // A full render may succeed even when the early detail cannot be prepared.
        if source != nil { self.detailError = error.localizedDescription }
        self.detailBusy = false
      }
    }
  }
}

struct ShapeBlurPreviewCanvas: NSViewRepresentable {
  @Bindable var workspace: ClassicDetailWorkspace

  func makeNSView(context: Context) -> ShapeBlurPreviewView {
    let view = ShapeBlurPreviewView()
    view.workspace = workspace
    return view
  }

  func updateNSView(_ view: ShapeBlurPreviewView, context: Context) {
    _ = workspace.preview
    _ = workspace.image
    _ = workspace.originalImage
    _ = workspace.shapePreview.detail
    _ = workspace.shapePreview.viewport
    view.workspace = workspace
    view.needsDisplay = true
    view.refreshToolCursor()
  }

  func sizeThatFits(_ proposal: ProposedViewSize, nsView: ShapeBlurPreviewView, context: Context) -> CGSize? {
    guard let width = proposal.width, let height = proposal.height, width.isFinite, height.isFinite else { return nil }
    return CGSize(width: max(0, width), height: max(0, height))
  }
}

@MainActor final class ShapeBlurPreviewView: ModifierCursorView {
  weak var workspace: ClassicDetailWorkspace? { didSet { synchronizeViewport() } }
  private var lastDrag: CGPoint?

  override init(frame: NSRect) {
    super.init(frame: frame)
    configure()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    configure()
  }

  private func configure() {
    wantsLayer = true
    clipsToBounds = true
    layer?.masksToBounds = true
    setAccessibilityElement(true)
    setAccessibilityRole(.image)
    setAccessibilityLabel("Shape Blur preview")
    setAccessibilityHelp("Drag the image or use the arrow keys to pan.")
  }

  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  override var toolCursor: ToolCursor {
    workspace?.shapePreview.fit == true ? .arrow : (lastDrag == nil ? .openHand : .closedHand)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    synchronizeViewport()
  }
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    synchronizeViewport()
  }
  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    synchronizeViewport()
    needsDisplay = true
  }

  private func synchronizeViewport() {
    workspace?.shapePreview.updateViewport(size: bounds.size, backingScale: Double(window?.backingScaleFactor ?? 1))
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    context.saveGState()
    defer { context.restoreGState() }
    context.clip(to: bounds)
    let background = NSColor(calibratedWhite: 0.12, alpha: 1)
    background.setFill()
    bounds.fill()
    guard let workspace else { return }
    let preview = workspace.shapePreview
    let viewport = preview.viewport
    context.interpolationQuality = viewport.resolvedZoom >= 1 ? .none : .high
    func draw(_ image: CGImage, in rect: CGRect) {
      context.saveGState()
      context.translateBy(x: rect.minX, y: rect.maxY)
      context.scaleBy(x: 1, y: -1)
      context.draw(image, in: CGRect(origin: .zero, size: rect.size))
      context.restoreGState()
    }
    if let image = workspace.preview ? workspace.image : workspace.originalImage {
      draw(image, in: viewport.imageRect)
    }
    if let detail = preview.detail {
      let rect = preview.rect(for: detail.request.region)
      if rect.intersects(bounds) {
        // Clear the overview here before drawing the detail's transparency.
        background.setFill()
        rect.fill()
        draw(detail.image, in: rect)
      }
    }
  }

  override func mouseDown(with event: NSEvent) {
    window?.makeFirstResponder(self)
    guard let preview = workspace?.shapePreview, !preview.fit else { return }
    let point = convert(event.locationInWindow, from: nil)
    guard preview.viewport.imageRect.contains(point) else { return }
    lastDrag = point
    beginCursorGesture(event)
  }

  override func mouseDragged(with event: NSEvent) {
    guard let prior = lastDrag, let preview = workspace?.shapePreview else { return }
    let point = convert(event.locationInWindow, from: nil)
    preview.move(by: CGSize(width: point.x - prior.x, height: point.y - prior.y))
    lastDrag = point
    needsDisplay = true
  }

  override func mouseUp(with event: NSEvent) {
    lastDrag = nil
    endCursorGesture(event)
  }

  override func scrollWheel(with event: NSEvent) {
    guard let preview = workspace?.shapePreview else { return }
    if event.modifierFlags.contains(.option) {
      let point = convert(event.locationInWindow, from: nil)
      preview.setZoom(preview.viewport.resolvedZoom * exp(-event.scrollingDeltaY * 0.01), anchoredAt: point)
    } else {
      preview.move(by: CGSize(width: -event.scrollingDeltaX, height: -event.scrollingDeltaY))
    }
    needsDisplay = true
  }

  override func keyDown(with event: NSEvent) {
    guard let preview = workspace?.shapePreview else { return super.keyDown(with: event) }
    let delta: CGSize
    switch event.specialKey {
    case .leftArrow: delta = CGSize(width: 24, height: 0)
    case .rightArrow: delta = CGSize(width: -24, height: 0)
    case .upArrow: delta = CGSize(width: 0, height: 24)
    case .downArrow: delta = CGSize(width: 0, height: -24)
    default: return super.keyDown(with: event)
    }
    preview.move(by: delta)
    needsDisplay = true
  }
}
