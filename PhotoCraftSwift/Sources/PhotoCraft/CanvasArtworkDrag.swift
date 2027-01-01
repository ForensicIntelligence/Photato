import AppKit
import PhotoCraftCore
import PhotoCraftImaging

/// An in-process drag carries the immutable source snapshot, not a system clipboard item.
@MainActor final class CanvasArtworkDrag: NSObject, NSDraggingSource {
  static let pasteboardType = NSPasteboard.PasteboardType("local.photato.canvas-artwork")

  let sourceID: UUID
  let document: CraftDocument
  let layerIDs: Set<UUID>
  let origin: CGPoint
  var didEnd: (() -> Void)?

  init(store: EditorStore, origin: CGPoint) {
    sourceID = store.identity
    document = store.document
    layerIDs = store.clipboardLayerIDs
    self.origin = origin
  }

  static func payload(_ sender: any NSDraggingInfo) -> CanvasArtworkDrag? {
    guard sender.draggingPasteboard.availableType(from: [pasteboardType]) != nil else { return nil }
    return sender.draggingSource as? CanvasArtworkDrag
  }

  func canCopy(to store: EditorStore) -> Bool {
    sourceID != store.identity && store.clipboardTargetAvailable
      && store.clipboardPlaneTarget == nil && store.error == nil
  }

  @discardableResult func copy(to store: EditorStore, at point: CGPoint?, centered: Bool) -> Bool {
    guard canCopy(to: store) else { return false }
    let source = document
    let ids = layerIDs
    let origin = origin
    let settings = store.workingColorSettings
    let reviewer = store.colorPolicyReviewer
    let oldIDs = Set(store.document.layers.map(\.id))
    store.performGeometry(label: "Copy Artwork", prepare: { destination in
      let content = try ClipboardRenderer.copy(source, layerIDs: ids)
      let assessment = try ColorPolicyInput.pasteAssessment(content, into: destination, settings: settings)
      let choice = assessment.requiresReview ? try await reviewer(assessment, destination.colorMode, destination.depth) : nil
      let center = (!centered ? point : nil).map {
        PathPoint(
          $0.x + Double(content.bounds.x) + Double(content.bounds.width) / 2 - origin.x,
          $0.y + Double(content.bounds.y) + Double(content.bounds.height) / 2 - origin.y)
      }
      return try ColorPolicyInput.pasteCommand(content, into: destination, settings: settings, choice: choice,
        placement: center == nil ? .centered : .atPoint, center: center)
    }, onSuccess: { [weak store] in
      guard let store else { return }
      let added = Set(store.document.layers.map(\.id)).subtracting(oldIDs)
      store.selectedLayerIDs = Set((try? LayerDuplication.roots(in: store.document, selected: added).map(\.id)) ?? [])
      store.maskEditingLayerID = nil
    })
    return true
  }

  func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
    context == .withinApplication ? .copy : []
  }

  func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
    didEnd?()
  }

  func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }
}

extension CraftCanvas {
  func beginArtworkDrag(with event: NSEvent, origin: CGPoint) -> Bool {
    let isMovePreview = transformStart?.movingLayers == true || transformStart?.movingPixels == true
    guard store.tool == .move, !panningGesture, !store.editingMask, !store.editingComponent,
      (store.transformDraft == nil || isMovePreview),
      origin.x >= 0, origin.y >= 0, origin.x < Double(store.document.width), origin.y < Double(store.document.height),
      !visibleRect.contains(convert(event.locationInWindow, from: nil))
    else { return false }
    if isMovePreview { store.cancelTransform() }
    guard store.canCopy(), store.clipboardPlaneTarget == nil else { return false }

    let payload = CanvasArtworkDrag(store: store, origin: origin)
    artworkDrag = payload
    payload.didEnd = { [weak self] in self?.artworkDrag = nil }
    let pasteboard = NSPasteboardItem()
    pasteboard.setString(store.identity.uuidString, forType: CanvasArtworkDrag.pasteboardType)
    let item = NSDraggingItem(pasteboardWriter: pasteboard)
    let (dragImage, dragSize) = makeDragGhostThumbnail()
    let location = convert(event.locationInWindow, from: nil)
    item.setDraggingFrame(
      NSRect(
        x: location.x - dragSize.width * 0.5,
        y: location.y - dragSize.height * 0.5,
        width: dragSize.width,
        height: dragSize.height),
      contents: dragImage)
    start = nil
    end = nil
    transformStart = nil
    pendingPixelMove = false
    endCursorGesture(event)
    beginDraggingSession(with: [item], event: event, source: payload)
    return true
  }

  /// Renders a translucent Photoshop-style drag ghost thumbnail with a crisp white outline
  /// and green `+` copy badge for cross-document Move drag feedback.
  private func makeDragGhostThumbnail() -> (NSImage, NSSize) {
    let sourceCG: CGImage? = {
      if let active = store.activeLayer, case .raster(let pixels) = active.content,
         let cg = try? ColorManagement.displayImage(pixels, in: store.document) {
        return cg
      }
      return store.image
    }()
    guard let cg = sourceCG, cg.width > 0, cg.height > 0 else {
      let fallback = NSImage(systemSymbolName: "square.on.square", accessibilityDescription: "Copy artwork")
        ?? NSImage(size: NSSize(width: 24, height: 24))
      return (fallback, NSSize(width: 24, height: 24))
    }
    let maxSide: CGFloat = 136
    let aspect = CGFloat(cg.width) / CGFloat(cg.height)
    let thumbW = aspect >= 1 ? maxSide : max(36, maxSide * aspect)
    let thumbH = aspect >= 1 ? max(36, maxSide / aspect) : maxSide
    let canvasSize = NSSize(width: thumbW + 14, height: thumbH + 14)
    let ghost = NSImage(size: canvasSize, flipped: false) { _ in
      let rect = NSRect(x: 4, y: 8, width: thumbW, height: thumbH)
      let clip = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
      NSGraphicsContext.saveGraphicsState()
      clip.addClip()
      NSImage(cgImage: cg, size: rect.size).draw(
        in: rect, from: .zero, operation: .sourceOver, fraction: 0.65)
      NSGraphicsContext.restoreGraphicsState()

      NSColor.white.withAlphaComponent(0.88).setStroke()
      clip.lineWidth = 1.5
      clip.stroke()

      // Green `+` copy badge in bottom-right corner
      let badgeRect = NSRect(x: rect.maxX - 11, y: rect.minY - 6, width: 16, height: 16)
      let badgePath = NSBezierPath(ovalIn: badgeRect)
      NSColor(calibratedRed: 0.16, green: 0.72, blue: 0.34, alpha: 0.96).setFill()
      badgePath.fill()
      NSColor.white.setStroke()
      badgePath.lineWidth = 1.2
      badgePath.stroke()
      let plus = NSBezierPath()
      plus.lineWidth = 1.8
      plus.move(to: NSPoint(x: badgeRect.midX - 4, y: badgeRect.midY))
      plus.line(to: NSPoint(x: badgeRect.midX + 4, y: badgeRect.midY))
      plus.move(to: NSPoint(x: badgeRect.midX, y: badgeRect.midY - 4))
      plus.line(to: NSPoint(x: badgeRect.midX, y: badgeRect.midY + 4))
      plus.stroke()
      return true
    }
    return (ghost, canvasSize)
  }
}
