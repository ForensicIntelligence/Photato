import AppKit
import PhotoCraftCore
import PhotoCraftImaging

extension EditorStore {
  // MARK: - Layer > Matting

  var canRunLayerMatting: Bool {
    guard canBeginLayerCreation, historyOperation == nil, !editingComponent,
      !editingMask, !smartFilterMaskEditing,
      let layer = activeLayer, !document.isLocked(layer.id), !document.isImageLocked(layer.id),
      layer.smartObject == nil, case .raster = layer.content
    else { return false }
    return true
  }

  func removeBlackMatte() {
    finishLayerName()
    guard canRunLayerMatting, let id = activeLayer?.id else { return }
    performGeometry(label: LayerMatting.Mode.removeBlackMatte.title) { source in
      try LayerMatting.prepareRemoveMatte(source, layerID: id, white: false)
    }
  }

  func removeWhiteMatte() {
    finishLayerName()
    guard canRunLayerMatting, let id = activeLayer?.id else { return }
    performGeometry(label: LayerMatting.Mode.removeWhiteMatte.title) { source in
      try LayerMatting.prepareRemoveMatte(source, layerID: id, white: true)
    }
  }

  func defringeLayer(width: Int) {
    finishLayerName()
    guard canRunLayerMatting, let id = activeLayer?.id else { return }
    performGeometry(label: LayerMatting.Mode.defringe.title) { source in
      try LayerMatting.prepareDefringe(source, layerID: id, width: width)
    }
  }

  func colorDecontaminateLayer(amount: Float) {
    finishLayerName()
    guard canRunLayerMatting, let id = activeLayer?.id else { return }
    performGeometry(label: LayerMatting.Mode.colorDecontaminate.title) { source in
      try LayerMatting.prepareColorDecontaminate(source, layerID: id, amount: amount)
    }
  }

  // MARK: - Image > Trap & Edit > Fade & Brightness/Contrast

  var canRunImageTrap: Bool {
    guard canBeginLayerCreation, historyOperation == nil, !editingComponent,
      !editingMask, !smartFilterMaskEditing,
      document.layers.count == 1, let layer = document.layers.first,
      !document.isLocked(layer.id), !document.isImageLocked(layer.id),
      case .raster = layer.content
    else { return false }
    return true
  }

  func applyImageTrap(width: Int) {
    finishLayerName()
    guard canRunImageTrap else { return }
    performGeometry(label: "Trap") { source in
      try LayerMatting.prepareTrap(source, width: width)
    }
  }

  var canFadeLastEdit: Bool {
    guard canRunLayerMatting,
      let prevDoc = try? session.undoStack.last?.restoredDocument(),
      let id = activeLayer?.id,
      let curLayer = activeLayer,
      let prevLayer = prevDoc.layers.first(where: { $0.id == id }),
      case .raster(let curSurf) = curLayer.content,
      case .raster(let prevSurf) = prevLayer.content,
      curSurf.width == prevSurf.width, curSurf.height == prevSurf.height,
      curSurf.depth == prevSurf.depth
    else { return false }
    return true
  }

  func fadeLastEdit(opacity: Float, mode: BlendMode = .normal) {
    finishLayerName()
    guard canFadeLastEdit, let prevDoc = try? session.undoStack.last?.restoredDocument() else { return }
    performGeometry(label: "Fade") { current in
      try LayerMatting.prepareFade(previous: prevDoc, current: current, opacity: opacity, mode: mode)
    }
  }

  func applyBrightnessContrast(brightness: Float, contrast: Float) {
    finishLayerName()
    guard canRunLayerMatting, let id = activeLayer?.id else { return }
    performGeometry(label: "Brightness/Contrast") { source in
      try LayerMatting.prepareBrightnessContrast(source, layerID: id, brightness: brightness, contrast: contrast)
    }
  }

  func addBrightnessContrastAdjustmentLayer() {
    finishLayerName()
    guard canBeginLayerCreation else { return }
    adjustment(.brightnessContrast(0, 1), name: "Brightness/Contrast")
  }

  // MARK: - Flatten All Layer Effects & Layer Style > Create Layer

  var canFlattenAllLayerEffects: Bool {
    canBeginLayerCreation && historyOperation == nil && !editingComponent
      && !editingMask && !smartFilterMaskEditing && isCompositeColorTarget
      && LayerEffectsFlatten.hasFlattenableEffects(in: document)
  }

  func flattenAllLayerEffects() {
    finishLayerName()
    guard canFlattenAllLayerEffects else { return }
    performGeometry(label: LayerEffectsFlatten.flattenAllTitle) { source in
      try LayerEffectsFlatten.prepareFlattenAllEffects(source)
    }
  }

  var canCreateStyleLayers: Bool {
    guard canBeginLayerCreation, historyOperation == nil, !editingComponent,
      !editingMask, !smartFilterMaskEditing,
      let layer = activeLayer, !document.isLocked(layer.id), !document.isImageLocked(layer.id),
      !layer.isGroup, layer.style?.hasEffects == true
    else { return false }
    return true
  }

  func createStyleLayers() {
    finishLayerName()
    guard canCreateStyleLayers, let id = activeLayer?.id else { return }
    performGeometry(label: LayerEffectsFlatten.createLayerTitle) { source in
      try LayerEffectsFlatten.prepareCreateStyleLayers(source, layerID: id)
    }
  }

  // MARK: - Edit > Transform > Again & Warp Splits

  var canTransformAgain: Bool {
    guard canBeginLayerCreation, historyOperation == nil, transformDraft == nil,
      lastTransformDelta != nil,
      let layer = activeLayer, !document.isLocked(layer.id), !document.isPositionLocked(layer.id)
    else { return false }
    return true
  }

  func transformAgain() {
    finishLayerName()
    guard canTransformAgain, let layer = activeLayer, let (delta, interp) = lastTransformDelta else {
      return
    }
    performGeometry(.transform(layer.id, delta, interp))
  }

  var canSplitActiveWarp: Bool {
    warpDraft != nil && warpDraft?.settings.cylinder == nil
  }

  var canRemoveActiveWarpSplit: Bool {
    guard let mesh = warpDraft?.settings.mesh else { return false }
    return mesh.us.count > 2 || mesh.vs.count > 2
  }

  func splitWarpHorizontally() {
    warpDraft?.split(vertical: false, cross: false)
  }

  func splitWarpVertically() {
    warpDraft?.split(vertical: true, cross: false)
  }

  func splitWarpCrosswise() {
    warpDraft?.split(vertical: true, cross: true)
  }

  func removeWarpSplit() {
    guard let draft = warpDraft, let mesh = draft.settings.mesh else { return }
    if mesh.us.count > 2 {
      draft.remove(vertical: true)
    } else if mesh.vs.count > 2 {
      draft.remove(vertical: false)
    }
  }

  // MARK: - Layer > Combine Shapes & Select > Convert to Shape

  var canCombineShapes: Bool {
    guard canBeginLayerCreation, historyOperation == nil, !editingComponent,
      !editingMask, !smartFilterMaskEditing
    else { return false }
    let ids = groupSelectionIDs.isEmpty ? Set([activeLayer?.id].compactMap { $0 }) : groupSelectionIDs
    let selected = document.layers.filter { ids.contains($0.id) }
    guard !selected.isEmpty else { return false }
    guard selected.allSatisfy({
      !document.isLocked($0.id) && !document.isImageLocked($0.id) && $0.shape != nil
    }) else { return false }
    if selected.count >= 2 { return true }
    return (selected[0].shape?.definition?.components.count ?? 0) >= 2
  }

  func combineShapes(_ operation: ShapeCombine.Operation) {
    finishLayerName()
    guard canCombineShapes else { return }
    let ids = groupSelectionIDs.isEmpty ? Set([activeLayer?.id].compactMap { $0 }) : groupSelectionIDs
    performGeometry(label: operation.rawValue) { source in
      try ShapeCombine.prepare(source, layerIDs: ids, operation: operation)
    }
  }

  var canConvertSelectionToShape: Bool {
    canBeginLayerCreation && historyOperation == nil && document.selection != nil
  }

  func convertSelectionToShape() {
    finishLayerName()
    guard canConvertSelectionToShape else { return }
    let color = brush.color
    performGeometry(label: "Convert Selection to Shape") { source in
      try ShapeCombine.prepareConvertSelectionToShape(source, color: color)
    }
  }
}

@MainActor extension AppDelegate {
  @objc func removeBlackMatte() { store?.removeBlackMatte() }
  @objc func removeWhiteMatte() { store?.removeWhiteMatte() }

  @objc func defringeDialog() {
    guard let store, store.canRunLayerMatting else { return }
    let alert = NSAlert()
    alert.messageText = "Defringe"
    alert.informativeText = "Replace fringe colors around semi-transparent edges (1–200 pixels)."
    alert.addButton(withTitle: "OK")
    alert.addButton(withTitle: "Cancel")
    let field = NSTextField(string: "1")
    field.frame = NSRect(x: 0, y: 0, width: 120, height: 24)
    field.setAccessibilityLabel("Width (pixels)")
    alert.accessoryView = field
    guard alert.runModal() == .alertFirstButtonReturn, store.canRunLayerMatting else { return }
    guard let w = Int(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)),
      (1...200).contains(w)
    else {
      store.error = "Enter a defringe width between 1 and 200 pixels."
      return
    }
    store.defringeLayer(width: w)
  }

  @objc func colorDecontaminateDialog() {
    guard let store, store.canRunLayerMatting else { return }
    let alert = NSAlert()
    alert.messageText = "Color Decontaminate"
    alert.informativeText = "Blend semi-transparent fringe colors toward interior colors (0%–100%)."
    alert.addButton(withTitle: "OK")
    alert.addButton(withTitle: "Cancel")
    let field = NSTextField(string: "50")
    field.frame = NSRect(x: 0, y: 0, width: 120, height: 24)
    field.setAccessibilityLabel("Amount (%)")
    alert.accessoryView = field
    guard alert.runModal() == .alertFirstButtonReturn, store.canRunLayerMatting else { return }
    guard let pct = Float(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)),
      pct.isFinite, (0...100).contains(pct)
    else {
      store.error = "Enter an amount between 0 and 100 percent."
      return
    }
    store.colorDecontaminateLayer(amount: pct / 100)
  }

  @objc func trapDialog() {
    guard let store, store.canRunImageTrap else { return }
    let alert = NSAlert()
    alert.messageText = "Trap"
    alert.informativeText = "Specify trapping width (1–100 pixels) to reduce prepress misregistration gaps."
    alert.addButton(withTitle: "OK")
    alert.addButton(withTitle: "Cancel")
    let field = NSTextField(string: "1")
    field.frame = NSRect(x: 0, y: 0, width: 120, height: 24)
    field.setAccessibilityLabel("Width (pixels)")
    alert.accessoryView = field
    guard alert.runModal() == .alertFirstButtonReturn, store.canRunImageTrap else { return }
    guard let w = Int(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)),
      (1...100).contains(w)
    else {
      store.error = "Enter a trap width between 1 and 100 pixels."
      return
    }
    store.applyImageTrap(width: w)
  }

  @objc func fadeDialog() {
    guard let store, store.canFadeLastEdit else { return }
    let alert = NSAlert()
    alert.messageText = "Fade"
    alert.informativeText = "Blend the most recent pixel edit over the previous state."
    alert.addButton(withTitle: "OK")
    alert.addButton(withTitle: "Cancel")
    let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 64))
    let opLabel = NSTextField(labelWithString: "Opacity (%):")
    opLabel.frame = NSRect(x: 0, y: 36, width: 90, height: 24)
    let opField = NSTextField(string: "50")
    opField.frame = NSRect(x: 96, y: 36, width: 140, height: 24)
    opField.setAccessibilityLabel("Opacity (%)")
    let modeLabel = NSTextField(labelWithString: "Mode:")
    modeLabel.frame = NSRect(x: 0, y: 4, width: 90, height: 24)
    let modePopup = NSPopUpButton(frame: NSRect(x: 96, y: 2, width: 140, height: 28))
    modePopup.addItems(withTitles: BlendMode.allCases.map(\.rawValue))
    accessory.addSubview(opLabel); accessory.addSubview(opField)
    accessory.addSubview(modeLabel); accessory.addSubview(modePopup)
    alert.accessoryView = accessory
    guard alert.runModal() == .alertFirstButtonReturn, store.canFadeLastEdit else { return }
    guard let pct = Float(opField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)),
      pct.isFinite, (0...100).contains(pct)
    else {
      store.error = "Enter an opacity from 0 to 100 percent."
      return
    }
    let mode = BlendMode.allCases.indices.contains(modePopup.indexOfSelectedItem)
      ? BlendMode.allCases[modePopup.indexOfSelectedItem] : .normal
    store.fadeLastEdit(opacity: pct / 100, mode: mode)
  }

  @objc func brightnessContrastDialog() {
    guard let store, store.canRunLayerMatting else { return }
    let alert = NSAlert()
    alert.messageText = "Brightness/Contrast"
    alert.informativeText = "Adjust brightness (-100 to 100) and contrast (-100 to 100) on the active pixel layer."
    alert.addButton(withTitle: "OK")
    alert.addButton(withTitle: "Cancel")
    let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 64))
    let bLabel = NSTextField(labelWithString: "Brightness:")
    bLabel.frame = NSRect(x: 0, y: 36, width: 90, height: 24)
    let bField = NSTextField(string: "0")
    bField.frame = NSRect(x: 96, y: 36, width: 140, height: 24)
    let cLabel = NSTextField(labelWithString: "Contrast:")
    cLabel.frame = NSRect(x: 0, y: 4, width: 90, height: 24)
    let cField = NSTextField(string: "0")
    cField.frame = NSRect(x: 96, y: 4, width: 140, height: 24)
    accessory.addSubview(bLabel); accessory.addSubview(bField)
    accessory.addSubview(cLabel); accessory.addSubview(cField)
    alert.accessoryView = accessory
    guard alert.runModal() == .alertFirstButtonReturn, store.canRunLayerMatting else { return }
    guard let b = Float(bField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)),
      let c = Float(cField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)),
      b.isFinite, (-100...100).contains(b), c.isFinite, (-100...100).contains(c)
    else {
      store.error = "Enter Brightness and Contrast values from -100 to 100."
      return
    }
    store.applyBrightnessContrast(brightness: b / 100, contrast: max(0, 1 + c / 100))
  }

  @objc func newBrightnessContrastLayer() { store?.addBrightnessContrastAdjustmentLayer() }
  @objc func flattenAllLayerEffects() { store?.flattenAllLayerEffects() }
  @objc func createStyleLayer() { store?.createStyleLayers() }

  @objc func transformAgain() { store?.transformAgain() }
  @objc func splitWarpHorizontally() { store?.splitWarpHorizontally() }
  @objc func splitWarpVertically() { store?.splitWarpVertically() }
  @objc func splitWarpCrosswise() { store?.splitWarpCrosswise() }
  @objc func removeWarpSplit() { store?.removeWarpSplit() }

  @objc func combineShapesCommand(_ sender: NSMenuItem) {
    guard let title = sender.identifier?.rawValue.components(separatedBy: " > ").last,
      let op = ShapeCombine.Operation(rawValue: title)
    else { return }
    store?.combineShapes(op)
  }

  func validateWave1Menu(_ item: NSMenuItem) -> Bool? {
    switch item.action {
    case #selector(removeBlackMatte), #selector(removeWhiteMatte),
      #selector(defringeDialog), #selector(colorDecontaminateDialog),
      #selector(brightnessContrastDialog):
      return store?.canRunLayerMatting == true
    case #selector(newBrightnessContrastLayer):
      return store?.canBeginLayerCreation == true
    case #selector(trapDialog):
      return store?.canRunImageTrap == true
    case #selector(fadeDialog):
      return store?.canFadeLastEdit == true
    case #selector(flattenAllLayerEffects):
      return store?.canFlattenAllLayerEffects == true
    case #selector(createStyleLayer):
      return store?.canCreateStyleLayers == true
    case #selector(transformAgain):
      return store?.canTransformAgain == true
    case #selector(splitWarpHorizontally), #selector(splitWarpVertically), #selector(splitWarpCrosswise):
      return store?.canSplitActiveWarp == true
    case #selector(removeWarpSplit):
      return store?.canRemoveActiveWarpSplit == true
    case #selector(combineShapesCommand(_:)):
      return store?.canCombineShapes == true
    default:
      return nil
    }
  }
}
