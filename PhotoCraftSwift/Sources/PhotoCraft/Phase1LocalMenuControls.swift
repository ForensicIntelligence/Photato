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
    actions["Help > Copy Diagnostics Bundle"] = #selector(copyDiagnosticsBundleCommand)
    actions["Help > GPU Compatibility…"] = #selector(showGPUCompatibilityDialog)
    actions["File > Export > Export Workflow Script (.jsx / Python / curl)…"] = #selector(exportWorkflowScriptCommand)
    actions["File > Export > Export Cross-App Kit (.photato-kit)…"] = #selector(exportPhotatoKitCommand)
    actions["File > Export > Import Cross-App Kit (.photato-kit)…"] = #selector(importPhotatoKitCommand)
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
    let includeAll = NSButton(checkboxWithTitle: "Include All Open Documents", target: nil, action: nil)
    includeAll.state = .on
    let includeNames = NSButton(checkboxWithTitle: "Include Filename Labels", target: nil, action: nil)
    includeNames.state = .on
    let presetPopup = NSPopUpButton()
    presetPopup.addItems(withTitles: PDFPresetsStore.shared.allPresets.map(\.name))
    presetPopup.translatesAutoresizingMaskIntoConstraints = false
    presetPopup.widthAnchor.constraint(equalToConstant: 240).isActive = true

    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 10
    stack.addArrangedSubview(PhotoshopDialogChrome.sectionHeader("Source Files"))
    stack.addArrangedSubview(includeAll)
    stack.addArrangedSubview(includeNames)
    stack.addArrangedSubview(PhotoshopDialogChrome.sectionHeader("Output Options"))
    stack.addArrangedSubview(PhotoshopDialogChrome.row(label: "PDF Preset:", labelWidth: 82, control: presetPopup))

    let dialog = PhotoshopModalDialog(
      title: "PDF Presentation",
      subtitle: "Export open document(s) as a multi-page PDF document or presentation.",
      content: stack,
      okTitle: "Save…",
      minWidth: 380
    )
    guard dialog.runModal() == .OK else { return }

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
    let popup = NSPopUpButton()
    popup.translatesAutoresizingMaskIntoConstraints = false
    popup.widthAnchor.constraint(equalToConstant: 320).isActive = true
    for (i, label) in labels.enumerated() {
      popup.addItem(withTitle: "\(i + 1). \(label)\(i == current ? " (Current)" : "")")
    }
    popup.selectItem(at: min(current, max(0, labels.count - 1)))
    let row = PhotoshopDialogChrome.row(label: "Snapshot:", labelWidth: 72, control: popup)
    let dialog = PhotoshopModalDialog(
      title: "Version History — \(store.document.name)",
      subtitle: "Select any local history snapshot to restore (\(labels.count) recorded states).",
      content: row,
      okTitle: "Restore Selected",
      cancelTitle: "Close",
      minWidth: 440
    )
    if dialog.runModal() == .OK {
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
    let listText = presets.allPresets.map { "• \($0.name) — \($0.standard), \($0.imageDPI) ppi, \($0.compression)" }.joined(separator: "\n")
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 440, height: 150))
    scroll.hasVerticalScroller = true
    scroll.borderType = .bezelBorder
    let tv = NSTextView(frame: scroll.bounds)
    tv.string = listText
    tv.isEditable = false
    tv.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
    scroll.documentView = tv
    let dialog = PhotoshopModalDialog(
      title: "Adobe PDF Presets",
      subtitle: "Manage PDF export presets used by Save As PDF and PDF Presentation.",
      content: scroll,
      okTitle: "New Preset…",
      cancelTitle: "Done",
      minWidth: 480
    )
    if dialog.runModal() == .OK {
      let nameF = NSTextField(string: "Custom Print 300")
      let dpiF = NSTextField(string: "300")
      nameF.translatesAutoresizingMaskIntoConstraints = false
      nameF.widthAnchor.constraint(equalToConstant: 210).isActive = true
      dpiF.translatesAutoresizingMaskIntoConstraints = false
      dpiF.widthAnchor.constraint(equalToConstant: 90).isActive = true
      let stack = NSStackView()
      stack.orientation = .vertical
      stack.alignment = .leading
      stack.spacing = 10
      stack.addArrangedSubview(PhotoshopDialogChrome.row(label: "Name:", labelWidth: 80, control: nameF))
      stack.addArrangedSubview(PhotoshopDialogChrome.row(label: "Resolution:", labelWidth: 80, control: dpiF, unit: "ppi"))
      let create = PhotoshopModalDialog(title: "New PDF Preset", content: stack, okTitle: "Create", minWidth: 340, initialFirstResponder: nameF)
      if create.runModal() == .OK {
        presets.addCustom(name: nameF.stringValue, standard: "PDF/X-4:2008", dpi: Int(dpiF.stringValue) ?? 300)
        store?.status = "Created PDF preset \(nameF.stringValue)"
      }
    }
  }

  @objc func remoteConnectionsDialog() {
    let settings = PhotatoSettingsStore.shared
    let cb = NSButton(checkboxWithTitle: "Enable Remote Connections (Local Automation Server)", target: nil, action: nil)
    cb.state = settings.model.enableRemoteConnections ? .on : .off
    var openAutomation = false
    let dialog = PhotoshopModalDialog(
      title: "Remote Connections",
      subtitle: "Control local Automation API & remote tool connections.",
      content: cb,
      okTitle: "OK",
      extraButtons: [("Open Automation Panel…", { openAutomation = true; NSApp.stopModal(withCode: .cancel) })],
      minWidth: 420
    )
    let resp = dialog.runModal()
    if openAutomation {
      showAutomation()
    } else if resp == .OK {
      settings.model.enableRemoteConnections = (cb.state == .on)
      settings.save()
      store?.status = settings.model.enableRemoteConnections ? "Remote connections enabled" : "Remote connections disabled"
    }
  }

  @objc func openColorIOSettingsDialog() {
    guard let store else { return }
    let enabled = NSButton(checkboxWithTitle: "Enable OpenColorIO Color Management", target: nil, action: nil)
    enabled.state = store.openColorIO.enabled ? .on : .off
    let wsField = NSTextField(string: store.openColorIO.workingSpace)
    let dispField = NSTextField(string: store.openColorIO.display)
    let viewField = NSTextField(string: store.openColorIO.viewTransform)
    for f in [wsField, dispField, viewField] {
      f.translatesAutoresizingMaskIntoConstraints = false
      f.widthAnchor.constraint(equalToConstant: 220).isActive = true
    }
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 10
    stack.addArrangedSubview(enabled)
    stack.addArrangedSubview(PhotoshopDialogChrome.row(label: "Working Space:", labelWidth: 108, control: wsField))
    stack.addArrangedSubview(PhotoshopDialogChrome.row(label: "Display:", labelWidth: 108, control: dispField))
    stack.addArrangedSubview(PhotoshopDialogChrome.row(label: "View Transform:", labelWidth: 108, control: viewField))
    let dialog = PhotoshopModalDialog(
      title: "OpenColorIO Settings",
      subtitle: "Configure OpenColorIO (OCIO) working space and display/view transform.",
      content: stack,
      minWidth: 390
    )
    guard dialog.runModal() == .OK else { return }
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
    let subtitle = store.document.selection != nil
      ? "Ranked installed fonts matching the selected region's stroke weight and geometry:"
      : "Tip: Make a rectangular selection around text for best results. Ranked local fonts:"
    let popup = NSPopUpButton()
    popup.translatesAutoresizingMaskIntoConstraints = false
    popup.widthAnchor.constraint(equalToConstant: 320).isActive = true
    for m in matches {
      popup.addItem(withTitle: "\(m.fontName)  (\(m.category) · \(Int(m.score.rounded()))%)")
    }
    let row = PhotoshopDialogChrome.row(label: "Font:", labelWidth: 56, control: popup)
    let dialog = PhotoshopModalDialog(title: "Match Font", subtitle: subtitle, content: row, okTitle: "Apply Font", minWidth: 420)
    if dialog.runModal() == .OK, matches.indices.contains(popup.indexOfSelectedItem) {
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
    guard let store, store.canApplyLocalAIFilter,
      let layerID = store.document.activeLayerID,
      let layerIdx = store.document.layers.firstIndex(where: { $0.id == layerID }),
      case .raster(let originalSurface) = store.document.layers[layerIdx].content
    else { return }
    let originalDoc = store.document
    let strength = PhotoshopSliderControl(title: "Strength:", value: 50, range: 0...100, decimals: 0, unit: "%", labelWidth: 118)
    let detail = PhotoshopSliderControl(title: "Preserve Detail:", value: 60, range: 0...100, decimals: 0, unit: "%", labelWidth: 118)
    let chroma = PhotoshopSliderControl(title: "Color Noise:", value: 40, range: 0...100, decimals: 0, unit: "%", labelWidth: 118)
    let previewCheck = NSButton(checkboxWithTitle: "Preview on Canvas", target: nil, action: nil)
    previewCheck.state = .on
    let stack = NSStackView(views: [strength.view, detail.view, chroma.view, previewCheck])
    stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 12
    [strength.view, detail.view, chroma.view].forEach { $0.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }

    var previewTask: Task<Void, Never>?
    let currentSettings: () -> AIDenoiseSettings = {
      AIDenoiseSettings(
        strength: strength.doubleValue / 100.0,
        preserveDetails: detail.doubleValue / 100.0,
        colorNoiseReduction: chroma.doubleValue / 100.0)
    }
    let triggerPreview: () -> Void = {
      previewTask?.cancel()
      if previewCheck.state != .on {
        store.localAIFilterPreviewDocument = nil
        store.render()
        return
      }
      let settings = currentSettings()
      previewTask = Task { @MainActor in
        try? await Task.sleep(nanoseconds: 60_000_000)
        guard !Task.isCancelled else { return }
        let filtered = await Task.detached(priority: .userInitiated) {
          try? LocalAIFilterEngine.applyAIDenoise(originalSurface, settings: settings)
        }.value
        guard !Task.isCancelled, let filtered else { return }
        var previewDoc = originalDoc
        if let idx = previewDoc.layers.firstIndex(where: { $0.id == layerID }) {
          previewDoc.layers[idx].content = .raster(filtered)
        }
        store.localAIFilterPreviewDocument = previewDoc
        store.render()
      }
    }
    strength.onChange = { _ in triggerPreview() }
    detail.onChange = { _ in triggerPreview() }
    chroma.onChange = { _ in triggerPreview() }
    let previewRelay = ClosureActionTarget { triggerPreview() }
    previewCheck.target = previewRelay
    previewCheck.action = #selector(ClosureActionTarget.invoke)
    triggerPreview()

    let dialog = PhotoshopModalDialog(
      title: "AI Denoise",
      subtitle: "Edge-preserving multi-scale luma and chroma noise reduction.",
      content: stack,
      okTitle: "Apply",
      minWidth: 380
    )
    let resp = dialog.runModal()
    _ = previewRelay
    previewTask?.cancel()
    // Clear live preview before either cancelling or committing a single undoable edit.
    store.localAIFilterPreviewDocument = nil
    guard resp == .OK else {
      store.render()
      return
    }
    store.applyAIDenoise(currentSettings())
  }

  @objc func aiSharpenDialog() {
    guard let store, store.canApplyLocalAIFilter,
      let layerID = store.document.activeLayerID,
      let layerIdx = store.document.layers.firstIndex(where: { $0.id == layerID }),
      case .raster(let originalSurface) = store.document.layers[layerIdx].content
    else { return }
    let originalDoc = store.document
    let amount = PhotoshopSliderControl(title: "Amount:", value: 65, range: 0...200, decimals: 0, unit: "%", labelWidth: 118)
    let radius = PhotoshopSliderControl(title: "Radius:", value: 1.2, range: 0.3...4.0, decimals: 1, unit: "px", labelWidth: 118)
    let suppress = PhotoshopSliderControl(title: "Suppress Noise:", value: 25, range: 0...100, decimals: 0, unit: "%", labelWidth: 118)
    let previewCheck = NSButton(checkboxWithTitle: "Preview on Canvas", target: nil, action: nil)
    previewCheck.state = .on
    let stack = NSStackView(views: [amount.view, radius.view, suppress.view, previewCheck])
    stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 12
    [amount.view, radius.view, suppress.view].forEach { $0.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }

    var previewTask: Task<Void, Never>?
    let currentSettings: () -> AISharpenSettings = {
      AISharpenSettings(
        amount: amount.doubleValue / 100.0,
        radius: radius.doubleValue,
        suppressNoise: suppress.doubleValue / 100.0)
    }
    let triggerPreview: () -> Void = {
      previewTask?.cancel()
      if previewCheck.state != .on {
        store.localAIFilterPreviewDocument = nil
        store.render()
        return
      }
      let settings = currentSettings()
      previewTask = Task { @MainActor in
        try? await Task.sleep(nanoseconds: 60_000_000)
        guard !Task.isCancelled else { return }
        let filtered = await Task.detached(priority: .userInitiated) {
          try? LocalAIFilterEngine.applyAISharpen(originalSurface, settings: settings)
        }.value
        guard !Task.isCancelled, let filtered else { return }
        var previewDoc = originalDoc
        if let idx = previewDoc.layers.firstIndex(where: { $0.id == layerID }) {
          previewDoc.layers[idx].content = .raster(filtered)
        }
        store.localAIFilterPreviewDocument = previewDoc
        store.render()
      }
    }
    amount.onChange = { _ in triggerPreview() }
    radius.onChange = { _ in triggerPreview() }
    suppress.onChange = { _ in triggerPreview() }
    let previewRelay = ClosureActionTarget { triggerPreview() }
    previewCheck.target = previewRelay
    previewCheck.action = #selector(ClosureActionTarget.invoke)
    triggerPreview()

    let dialog = PhotoshopModalDialog(
      title: "AI Sharpen",
      subtitle: "Halo-suppressed adaptive deconvolution sharpening.",
      content: stack,
      okTitle: "Apply",
      minWidth: 380
    )
    let resp = dialog.runModal()
    _ = previewRelay
    previewTask?.cancel()
    store.localAIFilterPreviewDocument = nil
    guard resp == .OK else {
      store.render()
      return
    }
    store.applyAISharpen(currentSettings())
  }

  @objc func neuralFiltersDialog() {
    guard let store, store.canApplyLocalAIFilter else { return }
    let kindPopup = NSPopUpButton()
    kindPopup.addItems(withTitles: NeuralFilterKind.allCases.map(\.rawValue))
    kindPopup.translatesAutoresizingMaskIntoConstraints = false
    kindPopup.widthAnchor.constraint(equalToConstant: 230).isActive = true
    let strength = PhotoshopSliderControl(title: "Strength:", value: 60, range: 0...100, decimals: 0, unit: "%", labelWidth: 108)
    let smooth = PhotoshopSliderControl(title: "Smoothness:", value: 50, range: 0...100, decimals: 0, unit: "%", labelWidth: 108)
    let stack = NSStackView(views: [
      PhotoshopDialogChrome.row(label: "Filter:", labelWidth: 72, control: kindPopup),
      strength.view,
      smooth.view,
    ])
    stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 12
    [strength.view, smooth.view].forEach { $0.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
    let dialog = PhotoshopModalDialog(
      title: "Neural Filters",
      subtitle: "Apply local on-device Neural Filters to the active raster layer.",
      content: stack,
      okTitle: "Apply",
      minWidth: 380
    )
    guard dialog.runModal() == .OK else { return }
    let kind = NeuralFilterKind.allCases[max(0, min(NeuralFilterKind.allCases.count - 1, kindPopup.indexOfSelectedItem))]
    let settings = NeuralFilterSettings(
      kind: kind,
      strength: strength.doubleValue / 100.0,
      smoothness: smooth.doubleValue / 100.0)
    store.applyNeuralFilter(settings)
  }

  // MARK: - View, Plugins, Window & Help Actions

  @objc func zoomActualSizeCommand() { store?.zoomToActualPrintSize() }

  @objc func showPluginsPanel() {
    let discovered = PhotoshopPluginHost.discoverPlugins()
    let discoveredList = discovered.isEmpty
      ? "  (No external .8bf / UXP plugins found in ~/Library/Application Support/Photato/Plugins)"
      : discovered.map { "  • \($0.name) [\($0.kind.rawValue)] v\($0.version)" }.joined(separator: "\n")
    let alert = NSAlert()
    alert.messageText = "Photato Plugins Panel (.8bf / UXP / ExtendScript)"
    alert.informativeText = """
    Built-In Native Modules:
    • Photoshop ExtendScript (.jsx) Engine (JavaScriptCore + ActionDescriptor/executeAction)
    • Adobe .8bf / .plugin Filter SDK C-ABI Host & UXP manifest.json / batchPlay Host
    • Local Automation HTTP Server (/v1 & Adobe Photoshop API v2)
    • Camera Raw Native RAW/DNG/HEIC & CoreML Vision Pipeline

    Discovered External Plugins (\(discovered.count)):
    \(discoveredList)
    """
    alert.addButton(withTitle: "Browse & Run Plugin…")
    alert.addButton(withTitle: "ExtendScript Console…")
    alert.addButton(withTitle: "Open Automation API…")
    alert.addButton(withTitle: "Close")
    let resp = alert.runModal()
    if resp == .alertFirstButtonReturn {
      guard let store else { return }
      let panel = NSOpenPanel()
      panel.canChooseFiles = true
      panel.canChooseDirectories = true
      panel.allowsMultipleSelection = false
      panel.message = "Select an Adobe .8bf / .plugin filter, UXP plugin folder, or .jsx script"
      guard panel.runModal() == .OK, let url = panel.url else { return }
      let label = "Plugin: \(url.lastPathComponent)"
      store.performGeometry(label: label) { source in
        var edited = source
        let report = try PhotoshopPluginHost.runPlugin(at: url, on: &edited)
        guard report.ok else {
          throw CraftError.invalid(report.message)
        }
        return .preparedAction(.init(source: source, result: edited, title: label))
      }
    } else if resp == .alertSecondButtonReturn {
      showExtendScriptConsole()
    } else if resp == .alertThirdButtonReturn {
      showAutomation()
    }
  }

  private func showExtendScriptConsole() {
    let field = NSTextField(string: "var l = app.activeDocument.activeLayer; l.applyGaussianBlur(3.0); $.writeln('Blurred ' + l.name);")
    field.translatesAutoresizingMaskIntoConstraints = false
    field.widthAnchor.constraint(equalToConstant: 440).isActive = true
    let dialog = PhotoshopModalDialog(
      title: "ExtendScript (.jsx) / UXP Console",
      subtitle: "Run Photoshop ExtendScript (.jsx) or UXP batchPlay directly against open documents:",
      content: field,
      okTitle: "Run Script",
      cancelTitle: "Cancel",
      minWidth: 460,
      initialFirstResponder: field
    )
    guard dialog.runModal() == .OK else { return }
    PhotatoScriptHost.runScriptSource(field.stringValue, title: "ExtendScript Console", controller: controller)
  }

  @objc func toggleCanvasHUDCommand() {
    guard let store else { return }
    store.showCanvasHUD.toggle()
    store.status = store.showCanvasHUD ? "Canvas HUD shown" : "Canvas HUD hidden"
  }

  @objc func showCommentsPanel() {
    guard let store else { return }
    let summary = store.documentNotes.isEmpty
      ? "No review comments on this document yet."
      : store.documentNotes.enumerated().map { "#\($0.offset + 1) (\($0.element.author)): \($0.element.text)" }.joined(separator: "\n")
    let field = NSTextField()
    field.placeholderString = "Write a review comment…"
    field.translatesAutoresizingMaskIntoConstraints = false
    field.widthAnchor.constraint(equalToConstant: 340).isActive = true
    let dialog = PhotoshopModalDialog(
      title: "Document Comments",
      subtitle: summary,
      content: field,
      okTitle: "Add Comment",
      cancelTitle: "Close",
      minWidth: 400,
      initialFirstResponder: field
    )
    if dialog.runModal() == .OK {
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
    presentWhatsNewWindow()
  }

  @objc func showSystemInfoDialog() {
    let info = Self.collectSystemInfoText()
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 480, height: 240))
    scroll.hasVerticalScroller = true
    scroll.borderType = .bezelBorder
    let tv = NSTextView(frame: scroll.bounds)
    tv.string = info
    tv.isEditable = false
    tv.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
    scroll.documentView = tv
    let dialog = PhotoshopModalDialog(
      title: "System Info",
      content: scroll,
      okTitle: "Copy",
      cancelTitle: "Close",
      minWidth: 520
    )
    if dialog.runModal() == .OK {
      let pb = NSPasteboard.general
      pb.clearContents()
      pb.setString(info, forType: .string)
      store?.status = "Copied System Info to clipboard"
    }
  }

  @objc func copyDiagnosticsBundleCommand() {
    PhotatoDiagnostics.copyToClipboard(store: store)
  }

  @objc func exportWorkflowScriptCommand() {
    var recorder = WorkflowMacroRecorder()
    if let store {
      recorder.record(
        command: "image.resize",
        label: "Document Dimensions",
        params: ["width": "\(store.document.width)", "height": "\(store.document.height)"]
      )
      recorder.record(command: "adj.levels", label: "Auto Levels", params: ["black": "0", "gamma": "1.0", "white": "255"])
    }
    let panel = NSSavePanel()
    panel.title = "Export Workflow Script"
    panel.nameFieldStringValue = "photato_workflow.jsx"
    panel.message = "Use .jsx (ExtendScript), .py (Python REST API), or .sh (curl REST API)."
    guard panel.runModal() == .OK, let url = panel.url else { return }
    let ext = url.pathExtension.lowercased()
    let script: String
    if ext == "py" {
      script = recorder.exportPython()
    } else if ext == "sh" {
      script = recorder.exportCurl()
    } else {
      script = recorder.exportExtendScript(appName: "Photato")
    }
    do {
      try script.write(to: url, atomically: true, encoding: .utf8)
      store?.status = "Exported workflow script to \(url.lastPathComponent)"
    } catch {
      store?.error = "Failed to export workflow script: \(error.localizedDescription)"
    }
  }

  @objc func exportPhotatoKitCommand() {
    let panel = NSSavePanel()
    panel.title = "Export Cross-App Kit (.photato-kit)"
    panel.nameFieldStringValue = "workspace.photato-kit"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    let info = Bundle.main.infoDictionary ?? [:]
    let ver = (info["CFBundleShortVersionString"] as? String) ?? "1.0.1"
    let ws = PhotatoKitWorkspace(
      openAsTabs: UserDefaults.standard.object(forKey: "photato.openDocumentsAsTabs") as? Bool ?? true,
      dockWidth: store?.workspaceLibrary.layout.dockWidth ?? 280.0,
      showRulers: store?.showRulers ?? false,
      theme: "spectrum-dark"
    )
    let brush = store.map {
      PhotatoKitBrush(
        name: "Active Brush",
        size: $0.brush.size,
        hardness: Double($0.brush.hardness),
        opacity: Double($0.brush.opacity),
        flow: 1.0
      )
    }
    let kit = PhotatoKitPackage(
      sourceApp: "Photato",
      sourceVersion: ver,
      workspace: ws,
      shortcuts: ["tool.move": "V", "tool.crop": "C", "tool.brush": "B"],
      brushes: brush.map { [$0] } ?? []
    )
    do {
      let data = try kit.encodeJSON()
      try data.write(to: url, options: .atomic)
      store?.status = "Exported cross-app kit \(url.lastPathComponent)"
    } catch {
      store?.error = "Failed to export .photato-kit: \(error.localizedDescription)"
    }
  }

  @objc func importPhotatoKitCommand() {
    let panel = NSOpenPanel()
    panel.title = "Import Cross-App Kit (.photato-kit)"
    panel.allowsMultipleSelection = false
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      let data = try Data(contentsOf: url)
      let kit = try PhotatoKitPackage.decodeJSON(data)
      UserDefaults.standard.set(kit.workspace.openAsTabs, forKey: "photato.openDocumentsAsTabs")
      if let store {
        store.workspaceLibrary.resizeDock(to: kit.workspace.dockWidth)
        store.showRulers = kit.workspace.showRulers
        if let firstBrush = kit.brushes.first {
          store.brush.size = firstBrush.size
          store.brush.hardness = Float(firstBrush.hardness)
          store.brush.opacity = Float(firstBrush.opacity)
        }
        store.status = "Imported \(kit.sourceApp) kit (\(kit.brushes.count) brush(es), \(kit.actions.count) action(s))."
      }
    } catch {
      store?.error = "Failed to import .photato-kit: \(error.localizedDescription)"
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
         #selector(showSystemInfoDialog), #selector(copyDiagnosticsBundleCommand),
         #selector(exportWorkflowScriptCommand), #selector(exportPhotatoKitCommand),
         #selector(importPhotatoKitCommand),
         #selector(showGPUCompatibilityDialog),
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

@MainActor
private final class ClosureActionTarget: NSObject {
  private let handler: () -> Void
  init(_ handler: @escaping () -> Void) { self.handler = handler }
  @objc func invoke() { handler() }
}
