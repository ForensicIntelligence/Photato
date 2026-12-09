import AppKit
import PhotoCraftCore
import PhotoCraftImaging

extension EditorStore {
  // MARK: - View > Extras & View > Show

  var effectiveExtrasVisible: Bool { viewOverlays.extrasVisible }

  func toggleExtras() {
    viewOverlays.extrasVisible.toggle()
    status = viewOverlays.extrasVisible ? "Extras shown" : "Extras hidden"
  }

  func setShowOverlay(_ keyPath: WritableKeyPath<ViewOverlayOptions, Bool>, _ value: Bool? = nil) {
    let next = value ?? !viewOverlays[keyPath: keyPath]
    viewOverlays[keyPath: keyPath] = next
    if next { viewOverlays.extrasVisible = true }
  }

  func showAllOverlays() {
    viewOverlays.setAll(true)
    showCanvasGuides = true
    showArtboardGuides = true
    showArtboardNames = true
    status = "All extras shown"
  }

  func hideAllOverlays() {
    viewOverlays.setAll(false)
    showCanvasGuides = false
    showArtboardGuides = false
    showArtboardNames = false
    status = "All extras hidden"
  }

  // MARK: - View > Snap To

  func toggleSnapTarget(_ keyPath: WritableKeyPath<SnapToOptions, Bool>) {
    snapToOptions[keyPath: keyPath].toggle()
  }

  var allSnapTargetsEnabled: Bool {
    snapToGuides && snapToOptions.allEnabled
  }

  func setAllSnapTargets(_ enabled: Bool) {
    snapToGuides = enabled
    snapToOptions.setAll(enabled)
  }

  // MARK: - Slices (Layer > New Layer Based Slice, View > Lock Slices, View > Clear Slices)

  var canCreateLayerBasedSlice: Bool {
    activeLayerBounds != nil && !slicesLocked
  }

  @discardableResult func newLayerBasedSlice() -> DocumentSlice? {
    guard let layer = activeLayer, let bounds = activeLayerBounds, !slicesLocked else { return nil }
    let slice = DocumentSlice(
      name: layer.name, bounds: bounds, layerID: layer.id)
    documentSlices.append(slice)
    viewOverlays.slices = true
    viewOverlays.extrasVisible = true
    status = "Created slice for \(layer.name)"
    return slice
  }

  func toggleLockSlices() {
    slicesLocked.toggle()
    status = slicesLocked ? "Slices locked" : "Slices unlocked"
  }

  func clearSlices() {
    guard !slicesLocked else { return }
    documentSlices.removeAll()
    status = "Slices cleared"
  }

  // MARK: - Pixel Aspect Ratio

  func setPixelAspectRatio(preset: PixelAspectRatioPreset, customFactor: Double? = nil) {
    pixelAspectRatioPreset = preset
    if preset == .custom, let f = customFactor, f.isFinite, (0.1...10.0).contains(f) {
      pixelAspectRatioFactor = f
    } else {
      pixelAspectRatioFactor = preset.factor
    }
    if abs(pixelAspectRatioFactor - 1.0) > 0.001 {
      pixelAspectRatioCorrection = true
    }
    status = "Pixel Aspect Ratio: \(preset.rawValue)"
  }

  func addCustomPixelAspectRatio(name: String, factor: Double) throws {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, factor.isFinite, (0.1...10.0).contains(factor) else {
      throw CraftError.invalid("Enter a valid name and pixel aspect ratio between 0.1 and 10.")
    }
    customPixelAspectRatios.removeAll { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }
    customPixelAspectRatios.append(CustomPixelAspectRatio(name: trimmed, factor: factor))
    setPixelAspectRatio(preset: .custom, customFactor: factor)
  }

  func deleteCustomPixelAspectRatio(name: String) {
    customPixelAspectRatios.removeAll { $0.name == name }
    if pixelAspectRatioPreset == .custom {
      setPixelAspectRatio(preset: .square)
    }
  }

  func resetPixelAspectRatios() {
    customPixelAspectRatios.removeAll()
    pixelAspectRatioPreset = .square
    pixelAspectRatioFactor = 1.0
    pixelAspectRatioCorrection = false
    status = "Pixel Aspect Ratios reset"
  }

  func togglePixelAspectRatioCorrection() {
    pixelAspectRatioCorrection.toggle()
    status = pixelAspectRatioCorrection
      ? "Pixel Aspect Ratio Correction On (\(String(format: "%.2f", pixelAspectRatioFactor)))"
      : "Pixel Aspect Ratio Correction Off"
  }

  // MARK: - 32-bit Preview Options, Pattern Preview, Pixel Art Preview

  func setThirtyTwoBitPreview(exposure: Double, gamma: Double) throws {
    let opts = ThirtyTwoBitPreviewOptions(exposure: exposure, gamma: gamma)
    try opts.validate()
    thirtyTwoBitPreview = opts
    status = String(format: "32-bit Preview: Exposure %+.2f, Gamma %.2f", exposure, gamma)
    render()
  }

  func togglePatternPreview() {
    patternPreview.toggle()
    if patternPreview { viewOverlays.extrasVisible = true }
    status = patternPreview ? "Pattern Preview enabled" : "Pattern Preview disabled"
  }

  func togglePixelArtPreview() {
    pixelArtPreview.toggle()
    if pixelArtPreview { viewOverlays.pixelGrid = true }
    status = pixelArtPreview ? "Pixel Art Preview enabled" : "Pixel Art Preview disabled"
  }
}

// MARK: - Canvas Overlay Rendering for Wave 2

extension CraftCanvas {
  func drawWave2Overlays(in c: CGContext, imageRect r: CGRect) {
    guard store.effectiveExtrasVisible else { return }
    let ov = store.viewOverlays
    c.saveGState()
    defer { c.restoreGState() }

    // 1. View > Show > Grid
    if ov.grid {
      let gridStep = max(8.0, 64.0)
      let subStep = gridStep / 4.0
      c.saveGState()
      c.clip(to: r)
      let strokeUnit = 1.0 / max(window?.backingScaleFactor ?? 1, 1)
      if Double(scale) * subStep >= 4.0 {
        c.setStrokeColor(NSColor(srgbRed: 0.55, green: 0.55, blue: 0.55, alpha: 0.25).cgColor)
        c.setLineWidth(strokeUnit)
        c.setLineDash(phase: 0, lengths: [2, 2])
        var gx = subStep
        while gx < Double(store.document.width) {
          let vx = r.minX + CGFloat(gx) * scale
          c.move(to: CGPoint(x: vx, y: r.minY))
          c.addLine(to: CGPoint(x: vx, y: r.maxY))
          gx += subStep
        }
        var gy = subStep
        while gy < Double(store.document.height) {
          let vy = r.minY + CGFloat(gy) * scale
          c.move(to: CGPoint(x: r.minX, y: vy))
          c.addLine(to: CGPoint(x: r.maxX, y: vy))
          gy += subStep
        }
        c.strokePath()
      }
      c.setLineDash(phase: 0, lengths: [])
      c.setStrokeColor(NSColor(srgbRed: 0.6, green: 0.6, blue: 0.6, alpha: 0.5).cgColor)
      c.setLineWidth(strokeUnit)
      var mx = gridStep
      while mx < Double(store.document.width) {
        let vx = r.minX + CGFloat(mx) * scale
        c.move(to: CGPoint(x: vx, y: r.minY))
        c.addLine(to: CGPoint(x: vx, y: r.maxY))
        mx += gridStep
      }
      var my = gridStep
      while my < Double(store.document.height) {
        let vy = r.minY + CGFloat(my) * scale
        c.move(to: CGPoint(x: r.minX, y: vy))
        c.addLine(to: CGPoint(x: r.maxX, y: vy))
        my += gridStep
      }
      c.strokePath()
      c.restoreGState()
    }

    // 2. View > Show > Pixel Grid (appears at >= 600% zoom or in Pixel Art Preview at >= 400%)
    if ov.pixelGrid && (viewport.resolvedZoom >= 6.0 || (store.pixelArtPreview && viewport.resolvedZoom >= 4.0)) {
      c.saveGState()
      c.clip(to: r)
      c.setStrokeColor(NSColor(white: 0.85, alpha: 0.35).cgColor)
      c.setLineWidth(1.0 / max(window?.backingScaleFactor ?? 1, 1))
      let minDocX = max(0, Int(floor((bounds.minX - r.minX) / scale)))
      let maxDocX = min(store.document.width, Int(ceil((bounds.maxX - r.minX) / scale)))
      let minDocY = max(0, Int(floor((bounds.minY - r.minY) / scale)))
      let maxDocY = min(store.document.height, Int(ceil((bounds.maxY - r.minY) / scale)))
      if maxDocX - minDocX <= 512 && maxDocY - minDocY <= 512 {
        for x in minDocX...maxDocX {
          let vx = r.minX + CGFloat(x) * scale
          c.move(to: CGPoint(x: vx, y: r.minY))
          c.addLine(to: CGPoint(x: vx, y: r.maxY))
        }
        for y in minDocY...maxDocY {
          let vy = r.minY + CGFloat(y) * scale
          c.move(to: CGPoint(x: r.minX, y: vy))
          c.addLine(to: CGPoint(x: r.maxX, y: vy))
        }
        c.strokePath()
      }
      c.restoreGState()
    }

    // 3. View > Show > Layer Edges
    if ov.layerEdges, let boxInDoc = store.activeLayerBounds {
      let box = CGRect(
        x: r.minX + CGFloat(boxInDoc.x) * scale,
        y: r.minY + CGFloat(boxInDoc.y) * scale,
        width: CGFloat(boxInDoc.width) * scale,
        height: CGFloat(boxInDoc.height) * scale)
      c.setStrokeColor(NSColor.systemCyan.cgColor)
      c.setLineWidth(1)
      c.stroke(box)
    }

    // 4. View > Pattern Preview tile boundary
    if store.patternPreview && ov.patternPreviewTileBounds {
      c.setStrokeColor(NSColor.systemBlue.withAlphaComponent(0.85).cgColor)
      c.setLineWidth(1.5)
      c.setLineDash(phase: 0, lengths: [6, 4])
      c.stroke(r)
      c.setLineDash(phase: 0, lengths: [])
    }

    // 5. View > Show > Slices
    if ov.slices && !store.documentSlices.isEmpty {
      for (idx, slice) in store.documentSlices.enumerated() {
        let rect = CGRect(
          x: r.minX + CGFloat(slice.bounds.x) * scale,
          y: r.minY + CGFloat(slice.bounds.y) * scale,
          width: CGFloat(slice.bounds.width) * scale,
          height: CGFloat(slice.bounds.height) * scale)
        c.setStrokeColor(NSColor.systemBlue.cgColor)
        c.setLineWidth(1)
        c.stroke(rect)
        let badge = CGRect(x: rect.minX, y: rect.minY, width: 22, height: 14)
        c.setFillColor(NSColor.systemBlue.withAlphaComponent(0.85).cgColor)
        c.fill(badge)
        let label = NSAttributedString(
          string: String(format: "%02d", idx + 1),
          attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .bold), .foregroundColor: NSColor.white])
        label.draw(at: CGPoint(x: badge.minX + 3, y: badge.minY + 1))
      }
    }

    // 6. View > Show > Notes
    if ov.notes && !store.documentNotes.isEmpty {
      for note in store.documentNotes {
        let p = viewPoint(CGPoint(x: note.x, y: note.y))
        let iconRect = CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14)
        c.setFillColor(NSColor.systemYellow.cgColor)
        c.fill(iconRect)
        c.setStrokeColor(NSColor.black.withAlphaComponent(0.7).cgColor)
        c.setLineWidth(1)
        c.stroke(iconRect)
      }
    }

    // 7. View > Show > Count
    if ov.count && !store.countMarkers.isEmpty {
      for marker in store.countMarkers {
        let p = viewPoint(CGPoint(x: marker.x, y: marker.y))
        let dot = CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)
        c.setFillColor(NSColor.systemBlue.cgColor)
        c.fillEllipse(in: dot)
        let label = NSAttributedString(
          string: "\(marker.number)",
          attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .bold), .foregroundColor: NSColor.systemBlue])
        label.draw(at: CGPoint(x: p.x + 6, y: p.y - 6))
      }
    }
  }
}

// MARK: - AppDelegate Actions & Menu Validation (Wave 2: Steps 1023 & 1024)

@MainActor extension AppDelegate {
  static let viewShowKeyPaths: [String: WritableKeyPath<ViewOverlayOptions, Bool>] = [
    "View > Show > Layer Edges": \.layerEdges,
    "View > Show > Selection Edges": \.selectionEdges,
    "View > Show > Target Path": \.targetPath,
    "View > Show > Grid": \.grid,
    "View > Show > Count": \.count,
    "View > Show > Smart Guides": \.smartGuides,
    "View > Show > Slices": \.slices,
    "View > Show > Notes": \.notes,
    "View > Show > Pixel Grid": \.pixelGrid,
    "View > Show > Pattern Preview Tile Bounds": \.patternPreviewTileBounds,
    "View > Show > Mesh": \.mesh,
    "View > Show > Edit Pins": \.editPins,
  ]

  static let snapToKeyPaths: [String: WritableKeyPath<SnapToOptions, Bool>] = [
    "View > Snap To > Grid": \.grid,
    "View > Snap To > Layers": \.layers,
    "View > Snap To > Slices": \.slices,
    "View > Snap To > Document Bounds": \.documentBounds,
  ]

  static let parMenuPresets: [String: PixelAspectRatioPreset] = [
    "View > Pixel Aspect Ratio > Square": .square,
    "View > Pixel Aspect Ratio > D1/DV NTSC (0.91)": .d1DvNtsc,
    "View > Pixel Aspect Ratio > D1/DV PAL (1.09)": .d1DvPal,
    "View > Pixel Aspect Ratio > D1/DV NTSC Widescreen (1.21)": .d1DvNtscWidescreen,
    "View > Pixel Aspect Ratio > HDV 1080/DVCPRO HD 720 (1.33)": .hdv1080,
    "View > Pixel Aspect Ratio > D1/DV PAL Widescreen (1.46)": .d1DvPalWidescreen,
    "View > Pixel Aspect Ratio > DVCPRO HD 1080 (1.5)": .dvcproHd1080,
    "View > Pixel Aspect Ratio > Anamorphic 2:1 (2)": .anamorphic2To1,
  ]

  @objc func toggleViewExtras() { store?.toggleExtras() }

  @objc func toggleViewShowOverlay(_ sender: NSMenuItem) {
    guard let id = sender.identifier?.rawValue, let kp = Self.viewShowKeyPaths[id] else { return }
    store?.setShowOverlay(kp)
  }

  @objc func viewShowAll() { store?.showAllOverlays() }
  @objc func viewShowNone() { store?.hideAllOverlays() }

  @objc func showExtrasOptionsDialog() {
    guard let store else { return }
    let alert = NSAlert()
    alert.messageText = "Show Extras Options"
    alert.informativeText = "Choose which canvas overlays appear when View > Extras is enabled."
    alert.addButton(withTitle: "OK")
    alert.addButton(withTitle: "Cancel")
    let toggles: [(String, WritableKeyPath<ViewOverlayOptions, Bool>)] = [
      ("Selection Edges", \.selectionEdges),
      ("Target Path", \.targetPath),
      ("Grid", \.grid),
      ("Slices", \.slices),
      ("Smart Guides", \.smartGuides),
      ("Layer Edges", \.layerEdges),
      ("Pixel Grid", \.pixelGrid),
      ("Notes", \.notes),
      ("Count", \.count),
      ("Brush Preview", \.brushPreview),
      ("Mesh", \.mesh),
      ("Edit Pins", \.editPins),
    ]
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 4
    var buttons: [(NSButton, WritableKeyPath<ViewOverlayOptions, Bool>)] = []
    for (title, kp) in toggles {
      let btn = NSButton(checkboxWithTitle: title, target: nil, action: nil)
      btn.state = store.viewOverlays[keyPath: kp] ? .on : .off
      stack.addArrangedSubview(btn)
      buttons.append((btn, kp))
    }
    stack.frame = NSRect(x: 0, y: 0, width: 240, height: CGFloat(toggles.count * 22 + 8))
    alert.accessoryView = stack
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    for (btn, kp) in buttons {
      store.viewOverlays[keyPath: kp] = btn.state == .on
    }
    store.status = "Updated Extras options"
  }

  @objc func toggleSnapToTarget(_ sender: NSMenuItem) {
    guard let id = sender.identifier?.rawValue, let kp = Self.snapToKeyPaths[id] else { return }
    store?.toggleSnapTarget(kp)
  }

  @objc func snapToAll() { store?.setAllSnapTargets(true) }
  @objc func snapToNone() { store?.setAllSnapTargets(false) }

  @objc func newLayerBasedSlice() { _ = store?.newLayerBasedSlice() }
  @objc func toggleLockSlices() { store?.toggleLockSlices() }
  @objc func clearSlices() { store?.clearSlices() }

  @objc func selectPixelAspectRatio(_ sender: NSMenuItem) {
    guard let id = sender.identifier?.rawValue, let preset = Self.parMenuPresets[id] else { return }
    store?.setPixelAspectRatio(preset: preset)
  }

  @objc func customPixelAspectRatioDialog() {
    guard let store else { return }
    let alert = NSAlert()
    alert.messageText = "Custom Pixel Aspect Ratio"
    alert.informativeText = "Enter a name and pixel aspect ratio factor (0.1 to 10.0)."
    alert.addButton(withTitle: "OK")
    alert.addButton(withTitle: "Cancel")
    let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 250, height: 64))
    let nameLabel = NSTextField(labelWithString: "Name:")
    nameLabel.frame = NSRect(x: 0, y: 36, width: 70, height: 24)
    let nameField = NSTextField(string: "Custom PAR")
    nameField.frame = NSRect(x: 76, y: 36, width: 170, height: 24)
    let factorLabel = NSTextField(labelWithString: "Factor:")
    factorLabel.frame = NSRect(x: 0, y: 4, width: 70, height: 24)
    let factorField = NSTextField(string: String(format: "%.2f", store.pixelAspectRatioFactor))
    factorField.frame = NSRect(x: 76, y: 4, width: 170, height: 24)
    accessory.addSubview(nameLabel); accessory.addSubview(nameField)
    accessory.addSubview(factorLabel); accessory.addSubview(factorField)
    alert.accessoryView = accessory
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    guard let f = Double(factorField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)) else {
      store.error = "Enter a valid numeric pixel aspect ratio."
      return
    }
    do { try store.addCustomPixelAspectRatio(name: nameField.stringValue, factor: f) }
    catch { store.error = error.localizedDescription }
  }

  @objc func deletePixelAspectRatioDialog() {
    guard let store, !store.customPixelAspectRatios.isEmpty else { return }
    let alert = NSAlert()
    alert.messageText = "Delete Pixel Aspect Ratio"
    alert.addButton(withTitle: "Delete")
    alert.addButton(withTitle: "Cancel")
    let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 240, height: 28))
    popup.addItems(withTitles: store.customPixelAspectRatios.map(\.name))
    alert.accessoryView = popup
    guard alert.runModal() == .alertFirstButtonReturn, let name = popup.titleOfSelectedItem else { return }
    store.deleteCustomPixelAspectRatio(name: name)
  }

  @objc func resetPixelAspectRatios() { store?.resetPixelAspectRatios() }
  @objc func togglePixelAspectRatioCorrection() { store?.togglePixelAspectRatioCorrection() }

  @objc func thirtyTwoBitPreviewOptionsDialog() {
    guard let store else { return }
    let alert = NSAlert()
    alert.messageText = "32-bit Preview Options"
    alert.informativeText = "Adjust display-only Exposure (-20 to +20) and Gamma (0.1 to 9.99) for 32-bit HDR previews."
    alert.addButton(withTitle: "OK")
    alert.addButton(withTitle: "Cancel")
    let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 250, height: 64))
    let expLabel = NSTextField(labelWithString: "Exposure:")
    expLabel.frame = NSRect(x: 0, y: 36, width: 78, height: 24)
    let expField = NSTextField(string: String(format: "%.2f", store.thirtyTwoBitPreview.exposure))
    expField.frame = NSRect(x: 84, y: 36, width: 160, height: 24)
    let gamLabel = NSTextField(labelWithString: "Gamma:")
    gamLabel.frame = NSRect(x: 0, y: 4, width: 78, height: 24)
    let gamField = NSTextField(string: String(format: "%.2f", store.thirtyTwoBitPreview.gamma))
    gamField.frame = NSRect(x: 84, y: 4, width: 160, height: 24)
    accessory.addSubview(expLabel); accessory.addSubview(expField)
    accessory.addSubview(gamLabel); accessory.addSubview(gamField)
    alert.accessoryView = accessory
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    guard let exp = Double(expField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)),
      let gam = Double(gamField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines))
    else {
      store.error = "Enter numeric Exposure and Gamma values."
      return
    }
    do { try store.setThirtyTwoBitPreview(exposure: exp, gamma: gam) }
    catch { store.error = error.localizedDescription }
  }

  @objc func togglePatternPreview() { store?.togglePatternPreview() }

  func validateWave2Menu(_ item: NSMenuItem) -> Bool? {
    guard let store else {
      switch item.action {
      case #selector(toggleViewExtras), #selector(toggleViewShowOverlay(_:)),
        #selector(viewShowAll), #selector(viewShowNone), #selector(showExtrasOptionsDialog),
        #selector(toggleSnapToTarget(_:)), #selector(snapToAll), #selector(snapToNone),
        #selector(newLayerBasedSlice), #selector(toggleLockSlices), #selector(clearSlices),
        #selector(selectPixelAspectRatio(_:)), #selector(customPixelAspectRatioDialog),
        #selector(deletePixelAspectRatioDialog), #selector(resetPixelAspectRatios),
        #selector(togglePixelAspectRatioCorrection), #selector(thirtyTwoBitPreviewOptionsDialog),
        #selector(togglePatternPreview):
        return false
      default:
        return nil
      }
    }
    switch item.action {
    case #selector(toggleViewExtras):
      item.state = store.viewOverlays.extrasVisible ? .on : .off
      return true
    case #selector(toggleViewShowOverlay(_:)):
      if let id = item.identifier?.rawValue, let kp = Self.viewShowKeyPaths[id] {
        item.state = store.viewOverlays[keyPath: kp] ? .on : .off
      }
      return true
    case #selector(viewShowAll), #selector(viewShowNone), #selector(showExtrasOptionsDialog):
      return true
    case #selector(toggleSnapToTarget(_:)):
      if let id = item.identifier?.rawValue, let kp = Self.snapToKeyPaths[id] {
        item.state = store.snapToOptions[keyPath: kp] ? .on : .off
      }
      return true
    case #selector(snapToAll):
      item.state = store.allSnapTargetsEnabled ? .on : .off
      return true
    case #selector(snapToNone):
      item.state = (!store.snapToGuides && !store.snapToOptions.grid && !store.snapToOptions.layers
        && !store.snapToOptions.slices && !store.snapToOptions.documentBounds) ? .on : .off
      return true
    case #selector(newLayerBasedSlice):
      return store.canCreateLayerBasedSlice
    case #selector(toggleLockSlices):
      item.state = store.slicesLocked ? .on : .off
      return true
    case #selector(clearSlices):
      return !store.slicesLocked && !store.documentSlices.isEmpty
    case #selector(selectPixelAspectRatio(_:)):
      if let id = item.identifier?.rawValue, let preset = Self.parMenuPresets[id] {
        item.state = store.pixelAspectRatioPreset == preset ? .on : .off
      }
      return true
    case #selector(customPixelAspectRatioDialog), #selector(resetPixelAspectRatios):
      return true
    case #selector(deletePixelAspectRatioDialog):
      return !store.customPixelAspectRatios.isEmpty
    case #selector(togglePixelAspectRatioCorrection):
      item.state = store.pixelAspectRatioCorrection ? .on : .off
      return true
    case #selector(thirtyTwoBitPreviewOptionsDialog):
      return true
    case #selector(togglePatternPreview):
      item.state = store.patternPreview ? .on : .off
      return true
    default:
      return nil
    }
  }
}
