import AppKit
import PhotoCraftCore
import PhotoCraftImaging

enum PurgeTarget: String, CaseIterable, Sendable {
  case undo
  case clipboard
  case histories
  case videoCache
  case all

  var title: String {
    switch self {
    case .undo: "Undo"
    case .clipboard: "Clipboard"
    case .histories: "Histories"
    case .videoCache: "Video Cache"
    case .all: "All"
    }
  }
}

extension EditorStore {
  // MARK: - Layer Cleanup, Rasterize All, Flatten All Masks

  var canDeleteHiddenLayers: Bool {
    canBeginLayerCreation && historyOperation == nil && !editingComponent
      && !editingMask && !smartFilterMaskEditing && isCompositeColorTarget
      && HiddenLayerDeletion.hasHiddenLayers(in: document)
  }

  func deleteHiddenLayers() {
    finishLayerName()
    guard canDeleteHiddenLayers else { return }
    let selected = selectedLayerIDs
    performGeometry(label: HiddenLayerDeletion.title, prepare: { source in
      try HiddenLayerDeletion.prepare(source)
    }) { [weak self] in
      self?.restoreEmptyDeletionSelection(selected)
    }
  }

  var canRasterizeAllLayers: Bool {
    canBeginLayerCreation && historyOperation == nil && !editingComponent
      && !editingMask && !smartFilterMaskEditing && isCompositeColorTarget
      && LayerRasterizeAll.hasRasterizableLayers(in: document)
  }

  func rasterizeAllLayers() {
    finishLayerName()
    guard canRasterizeAllLayers else { return }
    performGeometry(label: LayerRasterizeAll.title, prepare: { source in
      try LayerRasterizeAll.prepare(source)
    })
  }

  var canFlattenAllMasks: Bool {
    canBeginLayerCreation && historyOperation == nil && !editingComponent
      && !editingMask && !smartFilterMaskEditing && isCompositeColorTarget
      && LayerStyleBatch.hasFlattenableMasks(in: document)
  }

  func flattenAllMasks() {
    finishLayerName()
    guard canFlattenAllMasks else { return }
    performGeometry(label: LayerStyleBatch.flattenMasksTitle, prepare: { source in
      try LayerStyleBatch.prepareFlattenAllMasks(source)
    })
  }

  // MARK: - Layer Style Batch (Hide All Effects / Scale Effects)

  var canToggleAllLayerEffects: Bool {
    canBeginLayerCreation && historyOperation == nil && !editingComponent
      && !editingMask && !smartFilterMaskEditing
      && LayerStyleBatch.hasAnyStyledLayers(in: document)
  }

  var toggleAllLayerEffectsTitle: String {
    LayerStyleBatch.toggleAllEffectsTitle(in: document)
  }

  func toggleAllLayerEffects(hide: Bool? = nil) {
    finishLayerName()
    guard canToggleAllLayerEffects else { return }
    let label = hide.map { $0 ? LayerStyleBatch.hideEffectsTitle : LayerStyleBatch.showEffectsTitle }
      ?? toggleAllLayerEffectsTitle
    performGeometry(label: label, prepare: { source in
      try LayerStyleBatch.prepareToggleAllEffects(source, hide: hide)
    })
  }

  var canScaleLayerEffects: Bool {
    guard canBeginLayerStyle, let layer = activeLayer,
      layer.style?.effects.isEmpty == false
    else { return false }
    return true
  }

  func scaleLayerEffects(percent: Double) {
    finishLayerName()
    guard canScaleLayerEffects, let id = activeLayer?.id else { return }
    performGeometry(label: LayerStyleBatch.scaleEffectsTitle, prepare: { source in
      try LayerStyleBatch.prepareScaleEffects(source, layerID: id, percent: percent)
    })
  }

  // MARK: - Edit > Toggle Last State & Edit > Purge

  var canToggleLastState: Bool {
    guard !geometryBusy, !hasToneDraft, transformDraft == nil, historyOperation == nil else {
      return false
    }
    return !session.undoStack.isEmpty || !session.redoStack.isEmpty
  }

  @discardableResult
  func toggleLastState() -> Task<Bool, Never>? {
    guard canToggleLastState else { return nil }
    let shouldRedo: Bool
    if lastHistoryActionWasUndo && !session.redoStack.isEmpty {
      shouldRedo = true
    } else if !session.undoStack.isEmpty {
      shouldRedo = false
    } else {
      shouldRedo = true
    }
    lastHistoryActionWasUndo = !shouldRedo
    return requestHistory(redo: shouldRedo)
  }

  func canPurge(_ target: PurgeTarget) -> Bool {
    guard !geometryBusy, !hasToneDraft, transformDraft == nil, historyOperation == nil else {
      return false
    }
    switch target {
    case .undo:
      return !session.undoStack.isEmpty
    case .histories:
      return !session.undoStack.isEmpty || !session.redoStack.isEmpty
    case .clipboard:
      return true
    case .videoCache:
      return true
    case .all:
      return true
    }
  }

  @discardableResult
  func purge(_ target: PurgeTarget) -> Bool {
    guard canPurge(target) else { return false }
    var purged = false
    switch target {
    case .undo:
      purged = session.purgeUndo()
      lastHistoryActionWasUndo = false
    case .histories:
      purged = session.purgeHistories()
      lastHistoryActionWasUndo = false
    case .clipboard:
      NSPasteboard.general.clearContents()
      purged = true
    case .videoCache:
      renderSnapshot = nil
      canvasRasterPreview = nil
      purged = true
    case .all:
      let h = session.purgeHistories()
      lastHistoryActionWasUndo = false
      NSPasteboard.general.clearContents()
      renderSnapshot = nil
      canvasRasterPreview = nil
      purged = h || true
    }
    if purged {
      // Refresh preview if visual caches were dropped without mutating document state.
      if target == .videoCache || target == .all { render() }
    }
    return purged
  }

  // MARK: - Select > Grow & Select > Similar

  var canExpandSelectionColor: Bool {
    guard canBeginLayerCreation, historyOperation == nil, !editingComponent,
      !editingMask, !smartFilterMaskEditing,
      document.colorMode == .rgb, document.selection != nil,
      let layer = activeLayer ?? document.layers.first
    else { return false }
    return wandSampleAllLayers || !layer.isGroup
  }

  func expandSelectionColor(
    _ mode: SelectionColorExpand.Mode,
    tolerance: Int? = nil,
    antiAlias: Bool? = nil,
    sampleAllLayers: Bool? = nil
  ) {
    finishLayerName()
    guard canExpandSelectionColor,
      let layerID = (activeLayer ?? document.layers.first)?.id
    else { return }
    var options = wandOptions
    if let tolerance { options.tolerance = tolerance }
    if let antiAlias { options.antiAlias = antiAlias }
    let allLayers = sampleAllLayers ?? wandSampleAllLayers
    let request = SelectionColorExpandRequest(
      layerID: layerID, mode: mode, options: options,
      sampleAllLayers: allLayers, mask: false)
    performGeometry(label: mode.title, prepare: { source in
      try request.command(in: source)
    })
  }

  // MARK: - View > 200%, Fit Layer(s) on Screen, Print Size, Flip Horizontal

  func setTwoHundredPercent() {
    setZoom(2)
  }

  func setPrintSize() {
    let ppi = document.pixelsPerInch
    let pointsPerInch = 72.0
    let targetZoom = CanvasViewport.bounded((pointsPerInch * viewport.backing) / max(1, ppi))
    setZoom(targetZoom, center: true)
  }

  var canFitLayersOnScreen: Bool {
    fitLayersBounds() != nil
  }

  func fitLayersBounds() -> IntRect? {
    let ids = groupSelectionIDs.isEmpty ? Set([activeLayer?.id].compactMap { $0 }) : groupSelectionIDs
    guard !ids.isEmpty else { return nil }
    var minX = Int.max, minY = Int.max, maxX = Int.min, maxY = Int.min
    var expanded = Set<UUID>()
    for id in ids {
      expanded.formUnion(document.subtreeIDs(id))
    }
    for layer in document.layers where expanded.contains(layer.id) {
      let rect: IntRect?
      if let board = layer.artboardBounds {
        rect = board
      } else {
        switch layer.content {
        case .raster(let pixels):
          rect = (try? layer.coordinateTransform.bounds(width: pixels.width, height: pixels.height))
            ?? IntRect(x: layer.x, y: layer.y, width: pixels.width, height: pixels.height)
        case .shape(let shape):
          if let def = shape.definition, let bounds = try? def.renderBounds() {
            rect = bounds
          } else {
            rect = (try? layer.coordinateTransform.bounds(width: max(1, shape.width), height: max(1, shape.height)))
              ?? IntRect(x: layer.x, y: layer.y, width: max(1, shape.width), height: max(1, shape.height))
          }
        case .text(let text):
          let estWidth = max(1, Int(ceil(Double(max(1, text.text.count)) * Double(text.size) * 0.6)))
          let estHeight = max(1, Int(ceil(Double(text.size) * 1.4)))
          rect = IntRect(x: layer.x, y: layer.y, width: estWidth, height: estHeight)
        case .fill, .gradientFill, .patternFill, .adjustment:
          rect = IntRect(x: 0, y: 0, width: document.width, height: document.height)
        case .group:
          rect = nil
        }
      }
      if let rect, rect.width > 0, rect.height > 0 {
        minX = min(minX, rect.x)
        minY = min(minY, rect.y)
        maxX = max(maxX, rect.x + rect.width)
        maxY = max(maxY, rect.y + rect.height)
      }
    }
    guard minX < maxX, minY < maxY else { return nil }
    return IntRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
  }

  func fitLayersOnScreen() {
    guard let rect = fitLayersBounds() else { return }
    fitArtboard(rect)
  }

  func toggleFlipHorizontal() {
    canvasFlippedHorizontal.toggle()
  }
}

@MainActor extension AppDelegate {
  @objc func deleteHiddenLayers() { store?.deleteHiddenLayers() }
  @objc func rasterizeAllLayers() { store?.rasterizeAllLayers() }
  @objc func flattenAllMasks() { store?.flattenAllMasks() }
  @objc func toggleAllLayerEffects() { store?.toggleAllLayerEffects() }

  @objc func scaleLayerEffectsDialog() {
    guard let store, store.canScaleLayerEffects else { return }
    let alert = NSAlert()
    alert.messageText = "Scale Effects"
    alert.informativeText = "Scale the spatial parameters of all layer effects on the active layer (1%–1000%)."
    alert.addButton(withTitle: "OK")
    alert.addButton(withTitle: "Cancel")
    let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 220, height: 32))
    let label = NSTextField(labelWithString: "Scale (%):")
    label.frame = NSRect(x: 0, y: 4, width: 80, height: 24)
    let field = NSTextField(string: "100")
    field.frame = NSRect(x: 88, y: 4, width: 100, height: 24)
    field.setAccessibilityLabel("Scale (%)")
    accessory.addSubview(label)
    accessory.addSubview(field)
    alert.accessoryView = accessory
    guard alert.runModal() == .alertFirstButtonReturn, store.canScaleLayerEffects else { return }
    guard let percent = Double(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)),
      percent.isFinite, (1...1000).contains(percent)
    else {
      store.error = "Enter a scale percentage from 1 to 1000."
      return
    }
    store.scaleLayerEffects(percent: percent)
  }

  @objc func toggleLastState() { _ = store?.toggleLastState() }

  @objc func purgeCommand(_ sender: NSMenuItem) {
    guard let store, let title = sender.identifier?.rawValue.components(separatedBy: " > ").last,
      let target = PurgeTarget.allCases.first(where: { $0.title == title })
    else { return }
    store.purge(target)
  }

  @objc func growSelection() { store?.expandSelectionColor(.grow) }
  @objc func similarSelection() { store?.expandSelectionColor(.similar) }

  @objc func twoHundredPercent() {
    if let sky = store?.skyWorkspace { sky.setZoom(2) } else { store?.setTwoHundredPercent() }
  }
  @objc func fitLayersOnScreen() { store?.fitLayersOnScreen() }
  @objc func printSize() { store?.setPrintSize() }
  @objc func toggleViewFlipHorizontal() { store?.toggleFlipHorizontal() }

  func validateCommandDeltaMenu(_ item: NSMenuItem) -> Bool? {
    switch item.action {
    case #selector(deleteHiddenLayers):
      return store?.canDeleteHiddenLayers == true
    case #selector(rasterizeAllLayers):
      return store?.canRasterizeAllLayers == true
    case #selector(flattenAllMasks):
      return store?.canFlattenAllMasks == true
    case #selector(toggleAllLayerEffects):
      item.title = store?.toggleAllLayerEffectsTitle ?? LayerStyleBatch.hideEffectsTitle
      return store?.canToggleAllLayerEffects == true
    case #selector(scaleLayerEffectsDialog):
      return store?.canScaleLayerEffects == true
    case #selector(toggleLastState):
      return store?.canToggleLastState == true
    case #selector(purgeCommand(_:)):
      guard let store, let title = item.identifier?.rawValue.components(separatedBy: " > ").last,
        let target = PurgeTarget.allCases.first(where: { $0.title == title })
      else { return false }
      return store.canPurge(target)
    case #selector(growSelection), #selector(similarSelection):
      return store?.canExpandSelectionColor == true
    case #selector(twoHundredPercent):
      if let sky = store?.skyWorkspace { return sky.canNavigate }
      return store != nil
    case #selector(fitLayersOnScreen):
      return store?.canFitLayersOnScreen == true
    case #selector(printSize):
      return store != nil
    case #selector(toggleViewFlipHorizontal):
      item.state = store?.canvasFlippedHorizontal == true ? .on : .off
      return store != nil
    default:
      return nil
    }
  }
}
