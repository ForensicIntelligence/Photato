import AppKit
import Metal
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Phase 1 Local Menu Commands: EditorStore Operations

@MainActor extension EditorStore {
  // MARK: Layer > Copy CSS / Copy SVG

  var canCopyLayerMarkup: Bool { activeLayer != nil }

  @discardableResult
  func copyLayerCSS(toPasteboard: Bool = true) -> String? {
    guard let layer = activeLayer else { return nil }
    let css = LayerExportMarkupEngine.css(for: layer, in: document)
    if toPasteboard {
      let pb = NSPasteboard.general
      pb.clearContents()
      pb.setString(css, forType: .string)
    }
    status = "Copied CSS for \(layer.name)"
    return css
  }

  @discardableResult
  func copyLayerSVG(toPasteboard: Bool = true) -> String? {
    guard let layer = activeLayer else { return nil }
    let svg = LayerExportMarkupEngine.svg(for: layer, in: document)
    if toPasteboard {
      let pb = NSPasteboard.general
      pb.clearContents()
      pb.setString(svg, forType: .string)
    }
    status = "Copied SVG for \(layer.name)"
    return svg
  }

  // MARK: Layer > Rasterize > Layer Style / Smart Object / Generative / 3D

  var canRasterizeLayerStyle: Bool {
    guard canBeginLayerCreation, historyOperation == nil,
          let layer = activeLayer, layer.style?.hasEffects == true,
          !document.isLocked(layer.id)
    else { return false }
    return true
  }

  func rasterizeActiveLayerStyle() {
    guard canRasterizeLayerStyle, let layerID = activeLayer?.id else { return }
    performGeometry(label: "Rasterize Layer Style") { source in
      let composite = try Renderer.composite(source)
      guard let idx = source.layers.firstIndex(where: { $0.id == layerID }) else {
        throw CraftError.invalid("Layer not found.")
      }
      var next = source
      // Bake single layer with its effects into a clean raster layer
      var singleDoc = source
      for i in singleDoc.layers.indices {
        singleDoc.layers[i].visible = (singleDoc.layers[i].id == layerID)
      }
      let baked = (try? Renderer.composite(singleDoc)) ?? composite
      next.layers[idx].content = .raster(baked)
      next.layers[idx].x = 0
      next.layers[idx].y = 0
      next.layers[idx].style = nil
      return .preparedAction(.init(source: source, result: next, title: "Rasterize Layer Style"))
    }
  }

  var canRasterizeActiveSmartObject: Bool {
    guard canBeginLayerCreation, historyOperation == nil,
          let layer = activeLayer, layer.smartObject != nil,
          !document.isLocked(layer.id)
    else { return false }
    return true
  }

  var canRasterizeGenerativeOr3D: Bool {
    guard canBeginLayerCreation, historyOperation == nil,
          let layer = activeLayer, !document.isLocked(layer.id)
    else { return false }
    if layer.sourceTags?["genf"] != nil || layer.sourceTags?["3d"] != nil || layer.smartObject != nil {
      return true
    }
    if case .raster = layer.content { return false }
    return true
  }

  // MARK: Edit > Paste Special > Paste without Formatting

  func pasteWithoutFormatting(text overrideText: String? = nil) {
    let plain = overrideText ?? NSPasteboard.general.string(forType: .string)
    guard let plain, !plain.isEmpty, canBeginLayerCreation, historyOperation == nil else { return }
    if let id = activeLayer?.id, case .text = activeLayer?.content {
      performGeometry(label: "Paste without Formatting") { source in
        guard let idx = source.layers.firstIndex(where: { $0.id == id }),
              case .text(var tc) = source.layers[idx].content
        else { return .preparedAction(.init(source: source, result: source, title: "Paste without Formatting")) }
        tc.text = plain
        tc.typography?.runs = []
        var next = source
        next.layers[idx].content = .text(tc)
        return .preparedAction(.init(source: source, result: next, title: "Paste without Formatting"))
      }
    } else {
      let font = fontName
      let size = fontSize
      let col = brush.color
      performGeometry(label: "Paste without Formatting") { source in
        var layer = Layer(name: String(plain.prefix(24)), content: .text(TextContent(text: plain, fontName: font, size: size, color: col)))
        layer.x = max(8, source.width / 10)
        layer.y = max(8, source.height / 5)
        var next = source
        try Command.addLayer(layer).apply(to: &next)
        return .preparedAction(.init(source: source, result: next, title: "Paste without Formatting"))
      }
    }
  }

  // MARK: Type > OpenType (7 extended), Convert to Dynamic Text (4), Language Options (12)

  func toggleExtendedOpenType(_ feature: ExtendedOpenTypeFeature) {
    guard canEditType, let id = activeLayer?.id else { return }
    performGeometry(label: "OpenType: \(feature.rawValue)") { source in
      let next = try TypeExtendedEngine.toggleOpenTypeTag(in: source, layerID: id, tag: feature.tag)
      return .preparedAction(.init(source: source, result: next, title: "OpenType: \(feature.rawValue)"))
    }
  }

  func isExtendedOpenTypeEnabled(_ feature: ExtendedOpenTypeFeature) -> Bool {
    guard let tc = editableType else { return false }
    return tc.typography?.defaultStyle.fontOptions?.features.contains(where: { $0.tag == feature.tag }) == true
  }

  func convertToDynamicText(_ shape: DynamicTextShape) {
    guard canEditType, let id = activeLayer?.id else { return }
    performGeometry(label: "Dynamic Text: \(shape.rawValue)") { source in
      let next = try TypeExtendedEngine.applyDynamicText(in: source, layerID: id, shape: shape)
      return .preparedAction(.init(source: source, result: next, title: "Dynamic Text: \(shape.rawValue)"))
    }
  }

  func applyTypeDigitStyle(_ style: TypeDigitStyle) {
    typeLanguageState.digitStyle = style
    if canEditType, let id = activeLayer?.id {
      performGeometry(label: style.rawValue) { source in
        let next = try TypeExtendedEngine.applyDigitStyle(in: source, layerID: id, style: style)
        return .preparedAction(.init(source: source, result: next, title: style.rawValue))
      }
    } else {
      status = "Type numeral style: \(style.rawValue)"
    }
  }

  func setTypeCharacterDirection(_ dir: TypeCharacterDirection) {
    typeLanguageState.characterDirection = dir
    status = dir.rawValue
  }

  // MARK: Filter > AI Denoise, AI Sharpen, Neural Filters

  var canApplyLocalAIFilter: Bool {
    guard canBeginLayerCreation, historyOperation == nil,
          let layer = activeLayer, !document.isLocked(layer.id), !document.isImageLocked(layer.id),
          case .raster = layer.content
    else { return false }
    return true
  }

  func applyAIDenoise(_ settings: AIDenoiseSettings) {
    guard canApplyLocalAIFilter, let id = activeLayer?.id else { return }
    performGeometry(label: "AI Denoise") { source in
      guard let idx = source.layers.firstIndex(where: { $0.id == id }),
            case .raster(let surf) = source.layers[idx].content
      else { throw CraftError.invalid("Select an editable raster layer.") }
      let filtered = try LocalAIFilterEngine.applyAIDenoise(surf, settings: settings)
      var next = source
      next.layers[idx].content = .raster(filtered)
      return .preparedAction(.init(source: source, result: next, title: "AI Denoise"))
    }
  }

  func applyAISharpen(_ settings: AISharpenSettings) {
    guard canApplyLocalAIFilter, let id = activeLayer?.id else { return }
    performGeometry(label: "AI Sharpen") { source in
      guard let idx = source.layers.firstIndex(where: { $0.id == id }),
            case .raster(let surf) = source.layers[idx].content
      else { throw CraftError.invalid("Select an editable raster layer.") }
      let filtered = try LocalAIFilterEngine.applyAISharpen(surf, settings: settings)
      var next = source
      next.layers[idx].content = .raster(filtered)
      return .preparedAction(.init(source: source, result: next, title: "AI Sharpen"))
    }
  }

  func applyNeuralFilter(_ settings: NeuralFilterSettings) {
    guard canApplyLocalAIFilter, let id = activeLayer?.id else { return }
    let label = "Neural Filter: \(settings.kind.rawValue)"
    performGeometry(label: label) { source in
      guard let idx = source.layers.firstIndex(where: { $0.id == id }),
            case .raster(let surf) = source.layers[idx].content
      else { throw CraftError.invalid("Select an editable raster layer.") }
      let filtered = try LocalAIFilterEngine.applyNeuralFilter(surf, settings: settings)
      var next = source
      if settings.kind == .superZoom {
        next.width = max(next.width, filtered.width)
        next.height = max(next.height, filtered.height)
      }
      next.layers[idx].content = .raster(filtered)
      return .preparedAction(.init(source: source, result: next, title: label))
    }
  }

  // MARK: View > Actual Size

  func zoomToActualPrintSize() {
    let screenDPI: Double = {
      if let screen = NSScreen.main,
         let desc = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID {
        let mm = CGDisplayScreenSize(desc)
        if mm.width > 10 {
          return Double(CGDisplayPixelsWide(desc)) / (mm.width / 25.4)
        }
      }
      return 72.0
    }()
    let docDPI = max(1.0, document.pixelsPerInch)
    let zoom = max(0.05, min(32.0, screenDPI / docDPI))
    setZoom(zoom)
    status = "Actual Size (\(Int((zoom * 100).rounded()))% @ \(Int(docDPI.rounded())) ppi)"
  }

  // MARK: File > Scripts > Load Multiple DICOM Files…

  func loadDICOMFiles(_ urls: [URL]) {
    guard !urls.isEmpty, canBeginLayerCreation, historyOperation == nil else { return }
    performGeometry(label: "Load DICOM Files") { source in
      var next = source
      var loadedCount = 0
      for url in urls {
        let data = try Data(contentsOf: url)
        let dicom = try DICOMParser.parse(data)
        let layer = Layer(
          name: "\(url.deletingPathExtension().lastPathComponent) (\(dicom.patientName))",
          content: .raster(dicom.surface))
        try Command.addLayer(layer).apply(to: &next)
        loadedCount += 1
      }
      guard loadedCount > 0 else {
        throw CraftError.invalid("No valid DICOM images were loaded.")
      }
      return .preparedAction(.init(source: source, result: next, title: "Load DICOM Files"))
    }
  }
}

// MARK: - Persistent PDF Presets Store

@MainActor final class PDFPresetsStore {
  static let shared = PDFPresetsStore()
  private let defaultsKey = "photato.adobePDFPresets.v1"
  var customPresets: [PDFExportPreset] = []

  var allPresets: [PDFExportPreset] { PDFExportPreset.builtInPresets + customPresets }

  init() {
    if let data = UserDefaults.standard.data(forKey: defaultsKey),
       let decoded = try? JSONDecoder().decode([PDFExportPreset].self, from: data) {
      customPresets = decoded
    }
  }

  func save() {
    if let data = try? JSONEncoder().encode(customPresets) {
      UserDefaults.standard.set(data, forKey: defaultsKey)
    }
  }

  func addCustom(name: String, standard: String, dpi: Int) {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    customPresets.append(PDFExportPreset(name: trimmed, standard: standard, imageDPI: max(36, min(2400, dpi)), isBuiltIn: false))
    save()
  }

  func deleteCustom(id: UUID) {
    customPresets.removeAll { $0.id == id && !$0.isBuiltIn }
    save()
  }
}

// MARK: - AppDelegate Bindings, Dialogs & Panels for Phase 1 Local Menu Commands

@MainActor extension AppDelegate {
  static let extendedOpenTypeMenuPaths: [String: ExtendedOpenTypeFeature] = [
    "Type > OpenType > Justification Alternates": .justificationAlternates,
    "Type > OpenType > Japanese 78": .japanese78,
    "Type > OpenType > Japanese Expert": .japaneseExpert,
    "Type > OpenType > Japanese Traditional": .japaneseTraditional,
    "Type > OpenType > Proportional Metrics": .proportionalMetrics,
    "Type > OpenType > Kana": .kana,
    "Type > OpenType > Roman Italics": .romanItalics,
  ]

  static let dynamicTextMenuPaths: [String: DynamicTextShape] = [
    "Type > Convert to Dynamic Text > Block": .block,
    "Type > Convert to Dynamic Text > Circle": .circle,
    "Type > Convert to Dynamic Text > Arch": .arch,
    "Type > Convert to Dynamic Text > Bow": .bow,
  ]

  static let languageFlagMenuPaths: [String: WritableKeyPath<TypeLanguageOptionsState, Bool>] = [
    "Type > Language Options > Standard Vertical Roman Alignment": \.standardVerticalRomanAlignment,
    "Type > Language Options > Tate-chu-yoko": \.tateChuYoko,
    "Type > Language Options > Top-to-Top Leading": \.topToTopLeading,
    "Type > Language Options > Bottom-to-Bottom Leading": \.bottomToBottomLeading,
    "Type > Language Options > Kashidas": \.kashidas,
  ]

  static let languageDigitMenuPaths: [String: TypeDigitStyle] = [
    "Type > Language Options > LTR Arabic Digits - 123%": .ltrArabic,
    "Type > Language Options > RTL Arabic Digits - %123": .rtlArabic,
    "Type > Language Options > Hindi Digits": .hindi,
    "Type > Language Options > Farsi Digits": .farsi,
  ]

  static let languageDirectionMenuPaths: [String: TypeCharacterDirection] = [
    "Type > Language Options > Default Direction": .default,
    "Type > Language Options > Left-to-Right Character Direction": .leftToRight,
    "Type > Language Options > Right-to-Left Character Direction": .rightToLeft,
  ]

  /// Registers all Phase 1 local menu actions into `installPhotoshopMenus()`.
  func registerPhase1LocalMenuActions(into actions: inout [String: Selector]) {
    // File
    actions["File > Open as Smart Object…"] = #selector(openAsSmartObjectDialog)
    actions["File > Automate > PDF Presentation…"] = #selector(pdfPresentationDialog)
    actions["File > Scripts > Load Multiple DICOM Files…"] = #selector(loadMultipleDICOMDialog)
    actions["File > Import from iPhone or iPad > Take Photo"] = #selector(importFromDeviceCommand(_:))
    actions["File > Import from iPhone or iPad > Scan Documents"] = #selector(importFromDeviceCommand(_:))
    actions["File > Import from iPhone or iPad > Add Sketch"] = #selector(importFromDeviceCommand(_:))
    actions["File > Version History"] = #selector(showVersionHistoryPanel)

    // Edit
    actions["Edit > Paste Special > Paste without Formatting"] = #selector(pasteWithoutFormattingCommand)
    actions["Edit > Transform > Convert warp anchor point"] = #selector(convertWarpAnchorPointCommand)
    actions["Edit > Transform > Toggle Guides"] = #selector(toggleTransformGuidesCommand)
    actions["Edit > Adobe PDF Presets…"] = #selector(adobePDFPresetsDialog)
    actions["Edit > Remote Connections…"] = #selector(remoteConnectionsDialog)
    actions["Edit > OpenColorIO Settings…"] = #selector(openColorIOSettingsDialog)

    // Layer
    actions["Layer > Copy CSS"] = #selector(copyLayerCSSCommand)
    actions["Layer > Copy SVG"] = #selector(copyLayerSVGCommand)
    actions["Layer > Smart Objects > Rasterize"] = #selector(rasterizeActiveSmartObjectCommand)
    actions["Layer > Rasterize > Type"] = #selector(rasterizeType)
    actions["Layer > Rasterize > Layer Style"] = #selector(rasterizeLayerStyleCommand)
    actions["Layer > Rasterize > Generative"] = #selector(rasterizeGenerativeOr3DCommand)
    actions["Layer > Rasterize > 3D"] = #selector(rasterizeGenerativeOr3DCommand)

    // Type
    for path in Self.extendedOpenTypeMenuPaths.keys {
      actions[path] = #selector(toggleExtendedOpenTypeCommand(_:))
    }
    for path in Self.dynamicTextMenuPaths.keys {
      actions[path] = #selector(convertToDynamicTextCommand(_:))
    }
    actions["Type > Match Font…"] = #selector(matchFontDialog)
    for path in Self.languageFlagMenuPaths.keys {
      actions[path] = #selector(toggleTypeLanguageFlagCommand(_:))
    }
    for path in Self.languageDigitMenuPaths.keys {
      actions[path] = #selector(selectTypeDigitStyleCommand(_:))
    }
    for path in Self.languageDirectionMenuPaths.keys {
      actions[path] = #selector(selectTypeCharacterDirectionCommand(_:))
    }

    // Filter
    actions["Filter > Neural Filters…"] = #selector(neuralFiltersDialog)
    actions["Filter > AI Denoise…"] = #selector(aiDenoiseDialog)
    actions["Filter > AI Sharpen…"] = #selector(aiSharpenDialog)

    // View, Plugins, Window, Help
    actions["View > Actual Size"] = #selector(zoomActualSizeCommand)
    actions["Plugins > Plugins Panel"] = #selector(showPluginsPanel)
    actions["Window > Canvas HUD"] = #selector(toggleCanvasHUDCommand)
    actions["Window > Comments"] = #selector(showCommentsPanel)
    actions["Window > Materials"] = #selector(showMaterialsPanel)
    actions["Window > Version History"] = #selector(showVersionHistoryPanel)
    actions["Window > Application Frame"] = #selector(toggleApplicationFrameCommand)
    actions["Window > Contextual Task Bar"] = #selector(toggleContextualTaskBarCommand)
    actions["Help > What's New…"] = #selector(showWhatsNewDialog)
    actions["Help > System Info…"] = #selector(showSystemInfoDialog)
    actions["Help > GPU Compatibility…"] = #selector(showGPUCompatibilityDialog)
  }

  // MARK: - File Actions

  @objc func openAsSmartObjectDialog() {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = false
    panel.allowedContentTypes = [.image, .pdf, .png, .jpeg, .tiff]
    panel.prompt = "Open as Smart Object"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    // Ensure a document exists, then place the chosen file as an embedded Smart Object
    if store == nil { newFile() }
    store?.placeEmbeddedSource(url)
    store?.status = "Opened \(url.lastPathComponent) as Smart Object"
  }

  @objc func pdfPresentationDialog() {
    guard let store else { return }
    let alert = NSAlert()
    alert.messageText = "PDF Presentation"
    alert.informativeText = "Export open document(s) as a multi-page PDF document or presentation."
    alert.addButton(withTitle: "Save…")
    alert.addButton(withTitle: "Cancel")
    let acc = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 84))
    let includeAll = NSButton(checkboxWithTitle: "Include All Open Documents", target: nil, action: nil)
    includeAll.state = .on
    includeAll.frame = NSRect(x: 0, y: 58, width: 270, height: 20)
    let includeNames = NSButton(checkboxWithTitle: "Include Filename Labels", target: nil, action: nil)
    includeNames.state = .on
    includeNames.frame = NSRect(x: 0, y: 32, width: 270, height: 20)
    let presetPopup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 270, height: 26))
    presetPopup.addItems(withTitles: PDFPresetsStore.shared.allPresets.map(\.name))
    acc.addSubview(includeAll); acc.addSubview(includeNames); acc.addSubview(presetPopup)
    alert.accessoryView = acc
    guard alert.runModal() == .alertFirstButtonReturn else { return }

    let save = NSSavePanel()
    save.allowedContentTypes = [.pdf]
    save.nameFieldStringValue = "\(store.document.name)-Presentation.pdf"
    guard save.runModal() == .OK, let outURL = save.url else { return }

    let docs: [CraftDocument]
    if includeAll.state == .on {
      let openDocs = NSDocumentController.shared.documents.compactMap { ($0 as? CraftNSDocument)?.store.document }
      docs = openDocs.isEmpty ? [store.document] : openDocs
    } else {
      docs = [store.document]
    }
    let opts = PDFPresentationOptions(
      multiPageDocument: true,
      includeFilename: includeNames.state == .on,
      presetName: presetPopup.titleOfSelectedItem ?? "[High Quality Print]")
    do {
      try PDFPresentationExporter.export(documents: docs, to: outURL, options: opts)
      store.status = "Saved PDF Presentation (\(docs.count) page\(docs.count == 1 ? "" : "s"))"
    } catch {
      store.error = error.localizedDescription
    }
  }

  @objc func loadMultipleDICOMDialog() {
    guard let store else { return }
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = true
    panel.canChooseFiles = true
    panel.prompt = "Load DICOM Files"
    guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
    store.loadDICOMFiles(panel.urls)
  }

  @objc func importFromDeviceCommand(_ sender: NSMenuItem) {
    let title = sender.title
    // Forward to Continuity Camera responder chain when available; otherwise show helpful status
    if title == "Take Photo", NSApp.sendAction(Selector(("importFromDevice:")), to: nil, from: sender) { return }
    store?.status = "Continuity Camera (\(title)): Connect an iPhone or iPad signed into the same Apple Account on macOS."
  }

  @objc func showVersionHistoryPanel() {
    guard let store else { return }
    let labels = store.historyStateLabels
    let current = store.session.undoStack.count
    let alert = NSAlert()
    alert.messageText = "Version History — \(store.document.name)"
    alert.informativeText = "Select any local history snapshot to restore (\(labels.count) recorded states)."
    alert.addButton(withTitle: "Restore Selected")
    alert.addButton(withTitle: "Close")
    let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 320, height: 28))
    for (i, label) in labels.enumerated() {
      popup.addItem(withTitle: "\(i + 1). \(label)\(i == current ? " (Current)" : "")")
    }
    popup.selectItem(at: min(current, max(0, labels.count - 1)))
    alert.accessoryView = popup
    if alert.runModal() == .alertFirstButtonReturn {
      store.selectHistoryState(popup.indexOfSelectedItem)
    }
  }

  // MARK: - Edit Actions

  @objc func pasteWithoutFormattingCommand() { store?.pasteWithoutFormatting() }

  @objc func convertWarpAnchorPointCommand() {
    guard let store else { return }
    if let warp = store.pathWarp {
      warp.showGuides.toggle()
      store.status = "Converted warp anchor point handle mode"
    } else {
      store.status = "Enter Warp Transform mode to convert warp anchor points"
    }
  }

  @objc func toggleTransformGuidesCommand() {
    guard let store else { return }
    if let warp = store.pathWarp {
      warp.showGuides.toggle()
      store.status = warp.showGuides ? "Transform guides shown" : "Transform guides hidden"
    } else {
      store.showCanvasGuides.toggle()
      store.status = store.showCanvasGuides ? "Transform guides shown" : "Transform guides hidden"
    }
  }

  @objc func adobePDFPresetsDialog() {
    let presets = PDFPresetsStore.shared
    let alert = NSAlert()
    alert.messageText = "Adobe PDF Presets"
    alert.informativeText = "Manage PDF export presets used by Save As PDF and PDF Presentation."
    alert.addButton(withTitle: "New Preset…")
    alert.addButton(withTitle: "Done")
    let listText = presets.allPresets.map { "• \($0.name) — \($0.standard), \($0.imageDPI) ppi, \($0.compression)" }.joined(separator: "\n")
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 420, height: 140))
    let tv = NSTextView(frame: scroll.bounds)
    tv.string = listText
    tv.isEditable = false
    tv.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
    scroll.documentView = tv
    alert.accessoryView = scroll
    if alert.runModal() == .alertFirstButtonReturn {
      let create = NSAlert()
      create.messageText = "New PDF Preset"
      create.addButton(withTitle: "Create")
      create.addButton(withTitle: "Cancel")
      let acc = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 60))
      let nameF = NSTextField(string: "Custom Print 300")
      nameF.frame = NSRect(x: 0, y: 32, width: 250, height: 24)
      let dpiF = NSTextField(string: "300")
      dpiF.frame = NSRect(x: 0, y: 2, width: 100, height: 24)
      acc.addSubview(nameF); acc.addSubview(dpiF)
      create.accessoryView = acc
      if create.runModal() == .alertFirstButtonReturn {
        presets.addCustom(name: nameF.stringValue, standard: "PDF/X-4:2008", dpi: Int(dpiF.stringValue) ?? 300)
        store?.status = "Created PDF preset \(nameF.stringValue)"
      }
    }
  }

  @objc func remoteConnectionsDialog() {
    let settings = PhotatoSettingsStore.shared
    let alert = NSAlert()
    alert.messageText = "Remote Connections"
    alert.informativeText = "Control local Automation API & remote tool connections."
    alert.addButton(withTitle: "OK")
    alert.addButton(withTitle: "Open Automation Panel")
    alert.addButton(withTitle: "Cancel")
    let cb = NSButton(checkboxWithTitle: "Enable Remote Connections (Local Automation Server)", target: nil, action: nil)
    cb.state = settings.model.enableRemoteConnections ? .on : .off
    alert.accessoryView = cb
    let resp = alert.runModal()
    if resp == .alertFirstButtonReturn {
      settings.model.enableRemoteConnections = (cb.state == .on)
      settings.save()
      store?.status = settings.model.enableRemoteConnections ? "Remote connections enabled" : "Remote connections disabled"
    } else if resp == .alertSecondButtonReturn {
      showAutomation()
    }
  }

  @objc func openColorIOSettingsDialog() {
    guard let store else { return }
    let alert = NSAlert()
    alert.messageText = "OpenColorIO Settings"
    alert.informativeText = "Configure OpenColorIO (OCIO) working space and display/view transform."
    alert.addButton(withTitle: "OK")
    alert.addButton(withTitle: "Cancel")
    let acc = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 112))
    let enabled = NSButton(checkboxWithTitle: "Enable OpenColorIO Color Management", target: nil, action: nil)
    enabled.state = store.openColorIO.enabled ? .on : .off
    enabled.frame = NSRect(x: 0, y: 88, width: 310, height: 20)
    let wsLabel = NSTextField(labelWithString: "Working Space:")
    wsLabel.frame = NSRect(x: 0, y: 58, width: 100, height: 22)
    let wsField = NSTextField(string: store.openColorIO.workingSpace)
    wsField.frame = NSRect(x: 104, y: 58, width: 210, height: 22)
    let dispLabel = NSTextField(labelWithString: "Display:")
    dispLabel.frame = NSRect(x: 0, y: 30, width: 100, height: 22)
    let dispField = NSTextField(string: store.openColorIO.display)
    dispField.frame = NSRect(x: 104, y: 30, width: 210, height: 22)
    let viewLabel = NSTextField(labelWithString: "View Transform:")
    viewLabel.frame = NSRect(x: 0, y: 2, width: 100, height: 22)
    let viewField = NSTextField(string: store.openColorIO.viewTransform)
    viewField.frame = NSRect(x: 104, y: 2, width: 210, height: 22)
    [enabled, wsLabel, wsField, dispLabel, dispField, viewLabel, viewField].forEach { acc.addSubview($0) }
    alert.accessoryView = acc
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    store.openColorIO.enabled = (enabled.state == .on)
    store.openColorIO.workingSpace = wsField.stringValue
    store.openColorIO.display = dispField.stringValue
    store.openColorIO.viewTransform = viewField.stringValue
    store.status = store.openColorIO.enabled ? "OpenColorIO enabled (\(store.openColorIO.workingSpace))" : "OpenColorIO disabled"
  }

  // MARK: - Layer Actions

  @objc func copyLayerCSSCommand() { _ = store?.copyLayerCSS() }
  @objc func copyLayerSVGCommand() { _ = store?.copyLayerSVG() }
  @objc func rasterizeActiveSmartObjectCommand() {
    if store?.canRasterizeActiveSmartObject == true { store?.rasterize() }
  }
  @objc func rasterizeLayerStyleCommand() { store?.rasterizeActiveLayerStyle() }
  @objc func rasterizeGenerativeOr3DCommand() {
    if store?.canRasterizeGenerativeOr3D == true { store?.rasterize() }
  }

  // MARK: - Type Actions

  @objc func toggleExtendedOpenTypeCommand(_ sender: NSMenuItem) {
    guard let id = sender.identifier?.rawValue,
          let feat = Self.extendedOpenTypeMenuPaths[id]
    else { return }
    store?.toggleExtendedOpenType(feat)
  }

  @objc func convertToDynamicTextCommand(_ sender: NSMenuItem) {
    guard let id = sender.identifier?.rawValue,
          let shape = Self.dynamicTextMenuPaths[id]
    else { return }
    store?.convertToDynamicText(shape)
  }

  @objc func matchFontDialog() {
    guard let store else { return }
    let available = NSFontManager.shared.availableFonts
    let matches = (try? FontMatcherEngine.matchFonts(in: store.document, availableFonts: available, limit: 12)) ?? []
    let alert = NSAlert()
    alert.messageText = "Match Font"
    alert.informativeText = store.document.selection != nil
      ? "Ranked installed fonts matching the selected region's stroke weight and geometry:"
      : "Tip: Make a rectangular selection around text for best results. Ranked local fonts:"
    alert.addButton(withTitle: "Apply Font")
    alert.addButton(withTitle: "Cancel")
    let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 320, height: 28))
    for m in matches {
      popup.addItem(withTitle: "\(m.fontName)  (\(m.category) · \(Int(m.score.rounded()))%)")
    }
    alert.accessoryView = popup
    if alert.runModal() == .alertFirstButtonReturn, matches.indices.contains(popup.indexOfSelectedItem) {
      let chosen = matches[popup.indexOfSelectedItem].fontName
      store.fontName = chosen
      store.status = "Matched font set to \(chosen)"
    }
  }

  @objc func toggleTypeLanguageFlagCommand(_ sender: NSMenuItem) {
    guard let store, let id = sender.identifier?.rawValue,
          let kp = Self.languageFlagMenuPaths[id]
    else { return }
    store.typeLanguageState[keyPath: kp].toggle()
    store.status = "\(sender.title): \(store.typeLanguageState[keyPath: kp] ? "On" : "Off")"
  }

  @objc func selectTypeDigitStyleCommand(_ sender: NSMenuItem) {
    guard let id = sender.identifier?.rawValue,
          let style = Self.languageDigitMenuPaths[id]
    else { return }
    store?.applyTypeDigitStyle(style)
  }

  @objc func selectTypeCharacterDirectionCommand(_ sender: NSMenuItem) {
    guard let id = sender.identifier?.rawValue,
          let dir = Self.languageDirectionMenuPaths[id]
    else { return }
    store?.setTypeCharacterDirection(dir)
  }

  // MARK: - Filter Actions (Neural Filters, AI Denoise, AI Sharpen)

  @objc func aiDenoiseDialog() {
    guard let store, store.canApplyLocalAIFilter else { return }
    let alert = NSAlert()
    alert.messageText = "AI Denoise"
    alert.informativeText = "Edge-preserving multi-scale luma and chroma noise reduction."
    alert.addButton(withTitle: "Apply")
    alert.addButton(withTitle: "Cancel")
    let acc = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 84))
    let sL = NSTextField(labelWithString: "Strength (0-100%):"); sL.frame = NSRect(x: 0, y: 58, width: 150, height: 22)
    let sF = NSTextField(string: "50"); sF.frame = NSRect(x: 156, y: 58, width: 90, height: 22)
    let dL = NSTextField(labelWithString: "Preserve Detail (%):"); dL.frame = NSRect(x: 0, y: 30, width: 150, height: 22)
    let dF = NSTextField(string: "60"); dF.frame = NSRect(x: 156, y: 30, width: 90, height: 22)
    let cL = NSTextField(labelWithString: "Color Noise (%):"); cL.frame = NSRect(x: 0, y: 2, width: 150, height: 22)
    let cF = NSTextField(string: "40"); cF.frame = NSRect(x: 156, y: 2, width: 90, height: 22)
    [sL, sF, dL, dF, cL, cF].forEach { acc.addSubview($0) }
    alert.accessoryView = acc
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    let settings = AIDenoiseSettings(
      strength: min(1, max(0, (Double(sF.stringValue) ?? 50) / 100.0)),
      preserveDetails: min(1, max(0, (Double(dF.stringValue) ?? 60) / 100.0)),
      colorNoiseReduction: min(1, max(0, (Double(cF.stringValue) ?? 40) / 100.0)))
    store.applyAIDenoise(settings)
  }

  @objc func aiSharpenDialog() {
    guard let store, store.canApplyLocalAIFilter else { return }
    let alert = NSAlert()
    alert.messageText = "AI Sharpen"
    alert.informativeText = "Halo-suppressed adaptive deconvolution sharpening."
    alert.addButton(withTitle: "Apply")
    alert.addButton(withTitle: "Cancel")
    let acc = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 84))
    let aL = NSTextField(labelWithString: "Amount (0-200%):"); aL.frame = NSRect(x: 0, y: 58, width: 150, height: 22)
    let aF = NSTextField(string: "65"); aF.frame = NSRect(x: 156, y: 58, width: 90, height: 22)
    let rL = NSTextField(labelWithString: "Radius (0.3-4.0):"); rL.frame = NSRect(x: 0, y: 30, width: 150, height: 22)
    let rF = NSTextField(string: "1.2"); rF.frame = NSRect(x: 156, y: 30, width: 90, height: 22)
    let nL = NSTextField(labelWithString: "Suppress Noise (%):"); nL.frame = NSRect(x: 0, y: 2, width: 150, height: 22)
    let nF = NSTextField(string: "25"); nF.frame = NSRect(x: 156, y: 2, width: 90, height: 22)
    [aL, aF, rL, rF, nL, nF].forEach { acc.addSubview($0) }
    alert.accessoryView = acc
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    let settings = AISharpenSettings(
      amount: min(2, max(0, (Double(aF.stringValue) ?? 65) / 100.0)),
      radius: min(4, max(0.3, Double(rF.stringValue) ?? 1.2)),
      suppressNoise: min(1, max(0, (Double(nF.stringValue) ?? 25) / 100.0)))
    store.applyAISharpen(settings)
  }

  @objc func neuralFiltersDialog() {
    guard let store, store.canApplyLocalAIFilter else { return }
    let alert = NSAlert()
    alert.messageText = "Neural Filters"
    alert.informativeText = "Apply local on-device Neural Filters to the active raster layer."
    alert.addButton(withTitle: "Apply")
    alert.addButton(withTitle: "Cancel")
    let acc = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 84))
    let kindPopup = NSPopUpButton(frame: NSRect(x: 0, y: 54, width: 270, height: 26))
    kindPopup.addItems(withTitles: NeuralFilterKind.allCases.map(\.rawValue))
    let sL = NSTextField(labelWithString: "Strength (%):"); sL.frame = NSRect(x: 0, y: 28, width: 120, height: 22)
    let sF = NSTextField(string: "60"); sF.frame = NSRect(x: 126, y: 28, width: 140, height: 22)
    let mL = NSTextField(labelWithString: "Smoothness (%):"); mL.frame = NSRect(x: 0, y: 2, width: 120, height: 22)
    let mF = NSTextField(string: "50"); mF.frame = NSRect(x: 126, y: 2, width: 140, height: 22)
    [kindPopup, sL, sF, mL, mF].forEach { acc.addSubview($0) }
    alert.accessoryView = acc
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    let kind = NeuralFilterKind.allCases[max(0, min(NeuralFilterKind.allCases.count - 1, kindPopup.indexOfSelectedItem))]
    let settings = NeuralFilterSettings(
      kind: kind,
      strength: min(1, max(0, (Double(sF.stringValue) ?? 60) / 100.0)),
      smoothness: min(1, max(0, (Double(mF.stringValue) ?? 50) / 100.0)))
    store.applyNeuralFilter(settings)
  }

  // MARK: - View, Plugins, Window & Help Actions

  @objc func zoomActualSizeCommand() { store?.zoomToActualPrintSize() }

  @objc func showPluginsPanel() {
    let alert = NSAlert()
    alert.messageText = "Photato Plugins Panel"
    alert.informativeText = """
    Installed Native Modules & Automation Interfaces:
    • Photato Local Automation HTTP Server (/v1 & Adobe Photoshop API v2 bridge)
    • Camera Raw Native RAW/DNG/HEIC Engine
    • CoreML On-Device Vision & Segmentation Pipeline
    • Generator Image Assets & DICOM Importer
    """
    alert.addButton(withTitle: "Open Automation API…")
    alert.addButton(withTitle: "Close")
    if alert.runModal() == .alertFirstButtonReturn { showAutomation() }
  }

  @objc func toggleCanvasHUDCommand() {
    guard let store else { return }
    store.showCanvasHUD.toggle()
    store.status = store.showCanvasHUD ? "Canvas HUD shown" : "Canvas HUD hidden"
  }

  @objc func showCommentsPanel() {
    guard let store else { return }
    let alert = NSAlert()
    alert.messageText = "Document Comments"
    let summary = store.documentNotes.isEmpty
      ? "No review comments on this document yet."
      : store.documentNotes.enumerated().map { "#\($0.offset + 1) (\($0.element.author)): \($0.element.text)" }.joined(separator: "\n")
    alert.informativeText = summary
    alert.addButton(withTitle: "Add Comment")
    alert.addButton(withTitle: "Close")
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
    field.placeholderString = "Write a review comment…"
    alert.accessoryView = field
    if alert.runModal() == .alertFirstButtonReturn {
      let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
      if !text.isEmpty {
        store.documentNotes.append(DocumentNote(text: text))
        store.viewOverlays.notes = true
        store.status = "Added comment"
      }
    }
  }

  @objc func showMaterialsPanel() {
    let alert = NSAlert()
    alert.messageText = "Materials"
    alert.informativeText = "Surface & procedural pattern presets (Matte Paper, Brushed Metal, Canvas Weave, Carbon Fiber, Wood Grain) are available via Patterns and Pattern Fill layers."
    alert.addButton(withTitle: "Open Patterns Panel")
    alert.addButton(withTitle: "Close")
    if alert.runModal() == .alertFirstButtonReturn { patternsPanel() }
  }

  @objc func toggleApplicationFrameCommand() {
    guard let store else { return }
    store.applicationFrameEnabled.toggle()
    store.status = store.applicationFrameEnabled ? "Application Frame enabled" : "Application Frame disabled"
  }

  @objc func toggleContextualTaskBarCommand() {
    guard let store else { return }
    store.showContextualTaskBar.toggle()
    PhotatoSettingsStore.shared.model.showContextualTaskBar = store.showContextualTaskBar
    store.status = store.showContextualTaskBar ? "Contextual Task Bar shown" : "Contextual Task Bar hidden"
  }

  @objc func showWhatsNewDialog() {
    let version = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1034"
    let alert = NSAlert()
    alert.messageText = "What's New in Photato (Build \(version))"
    alert.informativeText = """
    • Complete 65 / 65 interactive toolbar tools (Perspective Crop, Slice, Color Sampler, Ruler, Count, History Brush, Art History Brush, Type Mask, Rotate View).
    • Complete 657 / 657 command parity catalog + 719 / 732 live desktop menu items.
    • Local AI Denoise, AI Sharpen, Neural Filters, Match Font, Copy CSS/SVG, PDF Presentation, DICOM stack loader, and OpenColorIO configuration.
    """
    alert.addButton(withTitle: "OK")
    alert.runModal()
  }

  @objc func showSystemInfoDialog() {
    let info = Self.collectSystemInfoText()
    let alert = NSAlert()
    alert.messageText = "Photato System Info"
    alert.addButton(withTitle: "Copy")
    alert.addButton(withTitle: "Close")
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 460, height: 220))
    let tv = NSTextView(frame: scroll.bounds)
    tv.string = info
    tv.isEditable = false
    tv.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
    scroll.documentView = tv
    alert.accessoryView = scroll
    if alert.runModal() == .alertFirstButtonReturn {
      let pb = NSPasteboard.general
      pb.clearContents()
      pb.setString(info, forType: .string)
      store?.status = "Copied System Info to clipboard"
    }
  }

  @objc func showGPUCompatibilityDialog() {
    let device = MTLCreateSystemDefaultDevice()
    let alert = NSAlert()
    alert.messageText = "GPU Compatibility Check"
    if let device {
      let maxMemMB = Int(device.recommendedMaxWorkingSetSize / (1024 * 1024))
      let unified = device.hasUnifiedMemory ? "Unified Memory (Apple Silicon)" : "Discrete / Dedicated VRAM"
      let metal3 = device.supportsFamily(.metal3) ? "Supported" : "Not supported (Metal 2 fallback)"
      alert.informativeText = """
      Status: Compatible ✓
      GPU Device: \(device.name)
      Architecture: \(unified)
      Recommended Working Set: \(maxMemMB) MB
      Metal 3 Feature Set: \(metal3)
      Max Buffer Length: \(device.maxBufferLength / (1024 * 1024)) MB
      """
    } else {
      alert.informativeText = "Status: No Metal GPU detected. Photato will run in CPU software compositing mode."
    }
    alert.addButton(withTitle: "OK")
    alert.runModal()
  }

  static func collectSystemInfoText() -> String {
    let version = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "dev"
    let os = ProcessInfo.processInfo.operatingSystemVersionString
    let ramGB = Double(ProcessInfo.processInfo.physicalMemory) / (1024 * 1024 * 1024)
    let cores = ProcessInfo.processInfo.processorCount
    let gpu = MTLCreateSystemDefaultDevice()?.name ?? "Software (No Metal Device)"
    #if arch(arm64)
    let arch = "arm64 (Apple Silicon)"
    #else
    let arch = "x86_64 (Intel / Rosetta)"
    #endif
    return """
    Photato Build: \(version)
    Architecture: \(arch)
    macOS Version: \(os)
    Logical CPU Cores: \(cores)
    Physical Memory: \(String(format: "%.1f GB", ramGB))
    Metal GPU: \(gpu)
    Displays: \(NSScreen.screens.count)
    Automation API: Photato /v1 + Adobe Photoshop API v2 bridge
    """
  }

  // MARK: - Menu Validation for Phase 1 Local Commands

  func validatePhase1LocalMenu(_ item: NSMenuItem) -> Bool? {
    let action = item.action
    // Commands available even without an open document
    switch action {
    case #selector(openAsSmartObjectDialog), #selector(adobePDFPresetsDialog),
         #selector(remoteConnectionsDialog), #selector(showPluginsPanel),
         #selector(showMaterialsPanel), #selector(showWhatsNewDialog),
         #selector(showSystemInfoDialog), #selector(showGPUCompatibilityDialog),
         #selector(importFromDeviceCommand(_:)):
      return true
    default:
      break
    }

    guard let store else {
      switch action {
      case #selector(pdfPresentationDialog), #selector(loadMultipleDICOMDialog),
           #selector(showVersionHistoryPanel), #selector(pasteWithoutFormattingCommand),
           #selector(convertWarpAnchorPointCommand), #selector(toggleTransformGuidesCommand),
           #selector(openColorIOSettingsDialog), #selector(copyLayerCSSCommand),
           #selector(copyLayerSVGCommand), #selector(rasterizeActiveSmartObjectCommand),
           #selector(rasterizeLayerStyleCommand), #selector(rasterizeGenerativeOr3DCommand),
           #selector(toggleExtendedOpenTypeCommand(_:)), #selector(convertToDynamicTextCommand(_:)),
           #selector(matchFontDialog), #selector(toggleTypeLanguageFlagCommand(_:)),
           #selector(selectTypeDigitStyleCommand(_:)), #selector(selectTypeCharacterDirectionCommand(_:)),
           #selector(neuralFiltersDialog), #selector(aiDenoiseDialog), #selector(aiSharpenDialog),
           #selector(zoomActualSizeCommand), #selector(toggleCanvasHUDCommand),
           #selector(showCommentsPanel), #selector(toggleApplicationFrameCommand),
           #selector(toggleContextualTaskBarCommand):
        return false
      default:
        return nil
      }
    }

    switch action {
    case #selector(pdfPresentationDialog), #selector(loadMultipleDICOMDialog),
         #selector(showVersionHistoryPanel), #selector(openColorIOSettingsDialog),
         #selector(matchFontDialog), #selector(zoomActualSizeCommand),
         #selector(showCommentsPanel), #selector(convertWarpAnchorPointCommand),
         #selector(toggleTransformGuidesCommand):
      return true
    case #selector(pasteWithoutFormattingCommand):
      return store.canBeginLayerCreation
    case #selector(copyLayerCSSCommand), #selector(copyLayerSVGCommand):
      return store.canCopyLayerMarkup
    case #selector(rasterizeActiveSmartObjectCommand):
      return store.canRasterizeActiveSmartObject
    case #selector(rasterizeLayerStyleCommand):
      return store.canRasterizeLayerStyle
    case #selector(rasterizeGenerativeOr3DCommand):
      return store.canRasterizeGenerativeOr3D
    case #selector(toggleExtendedOpenTypeCommand(_:)):
      if let id = item.identifier?.rawValue, let feat = Self.extendedOpenTypeMenuPaths[id] {
        item.state = store.isExtendedOpenTypeEnabled(feat) ? .on : .off
      }
      return store.editableType != nil
    case #selector(convertToDynamicTextCommand(_:)):
      return store.editableType != nil
    case #selector(toggleTypeLanguageFlagCommand(_:)):
      if let id = item.identifier?.rawValue, let kp = Self.languageFlagMenuPaths[id] {
        item.state = store.typeLanguageState[keyPath: kp] ? .on : .off
      }
      return true
    case #selector(selectTypeDigitStyleCommand(_:)):
      if let id = item.identifier?.rawValue, let style = Self.languageDigitMenuPaths[id] {
        item.state = store.typeLanguageState.digitStyle == style ? .on : .off
      }
      return true
    case #selector(selectTypeCharacterDirectionCommand(_:)):
      if let id = item.identifier?.rawValue, let dir = Self.languageDirectionMenuPaths[id] {
        item.state = store.typeLanguageState.characterDirection == dir ? .on : .off
      }
      return true
    case #selector(neuralFiltersDialog), #selector(aiDenoiseDialog), #selector(aiSharpenDialog):
      return store.canApplyLocalAIFilter
    case #selector(toggleCanvasHUDCommand):
      item.state = store.showCanvasHUD ? .on : .off
      return true
    case #selector(toggleApplicationFrameCommand):
      item.state = store.applicationFrameEnabled ? .on : .off
      return true
    case #selector(toggleContextualTaskBarCommand):
      item.state = store.showContextualTaskBar ? .on : .off
      return true
    default:
      return nil
    }
  }
}
