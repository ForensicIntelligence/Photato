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
    let image = NSImage(systemSymbolName: "square.on.square", accessibilityDescription: "Copy artwork")
    let location = convert(event.locationInWindow, from: nil)
    item.setDraggingFrame(NSRect(x: location.x - 12, y: location.y - 12, width: 24, height: 24), contents: image)
    start = nil
    end = nil
    transformStart = nil
    pendingPixelMove = false
    endCursorGesture(event)
    beginDraggingSession(with: [item], event: event, source: payload)
    return true
  }
}
