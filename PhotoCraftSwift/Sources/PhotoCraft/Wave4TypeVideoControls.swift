import AppKit
import Observation
import PhotoCraftCore
import PhotoCraftImaging

// MARK: - Step 1027 Preferences: Font Preview Size & Type Language Options

enum FontPreviewSize: String, Codable, CaseIterable, Sendable {
  case none = "None"
  case small = "Small"
  case medium = "Medium"
  case large = "Large"
  case extraLarge = "Extra Large"
  case huge = "Huge"

  var pointSize: Double {
    switch self {
    case .none: 0
    case .small: 12
    case .medium: 16
    case .large: 22
    case .extraLarge: 28
    case .huge: 36
    }
  }
}

enum TypeLanguageOption: String, Codable, CaseIterable, Sendable {
  case defaultFeatures = "Default Features"
  case eastAsianFeatures = "East Asian Features"
  case middleEasternFeatures = "Middle Eastern Features"
  case middleEasternAndSouthAsianComposer = "Middle Eastern & South Asian Composer"
}

@MainActor @Observable final class TypeMenuPreferences {
  static let shared = TypeMenuPreferences()
  var fontPreviewSize: FontPreviewSize = .medium {
    didSet { UserDefaults.standard.set(fontPreviewSize.rawValue, forKey: "photato.type.fontPreviewSize") }
  }
  var languageOption: TypeLanguageOption = .defaultFeatures {
    didSet { UserDefaults.standard.set(languageOption.rawValue, forKey: "photato.type.languageOption") }
  }
  var showAlteredVideo = true

  init() {
    if let raw = UserDefaults.standard.string(forKey: "photato.type.fontPreviewSize"),
       let parsed = FontPreviewSize(rawValue: raw) {
      fontPreviewSize = parsed
    }
    if let raw = UserDefaults.standard.string(forKey: "photato.type.languageOption"),
       let parsed = TypeLanguageOption(rawValue: raw) {
      languageOption = parsed
    }
  }
}

// MARK: - EditorStore Typography & Video Layer Operations (Steps 1027–1029)

extension EditorStore {
  var activeTypeAntiAlias: TypeAntialias {
    guard let tc = editableType else { return .sharp }
    if let mode = tc.typography?.antialiasMode { return mode }
    return (tc.typography?.antialias ?? true) ? .sharp : .none
  }

  func setTypeAntiAlias(_ mode: TypeAntialias) {
    finishLayerName()
    guard canEditType, let id = activeLayer?.id else { return }
    performGeometry(label: "Type Anti-Alias") { source in
      try TypeOutlineEngine.prepareSetAntiAlias(source, layerID: id, mode: mode)
    }
  }

  func createWorkPathFromType() {
    finishLayerName()
    guard canEditType, let id = activeLayer?.id, editableType != nil else { return }
    performGeometry(label: "Create Work Path from Type") { source in
      try TypeOutlineEngine.prepareCreateWorkPath(source, layerID: id)
    }
  }

  func convertTypeToShape() {
    finishLayerName()
    guard canEditType, let id = activeLayer?.id, editableType != nil else { return }
    performGeometry(label: "Convert Type to Shape") { source in
      try TypeOutlineEngine.prepareConvertToShape(source, layerID: id)
    }
  }

  func updateAllTextLayers() {
    finishLayerName()
    guard canBeginLayerCreation, historyOperation == nil else { return }
    performGeometry(label: "Update All Text Layers") { source in
      try TypeOutlineEngine.prepareUpdateAllTextLayers(source)
    }
  }

  func resolveMissingFonts(fallbackFont: String = "HelveticaNeue") {
    finishLayerName()
    guard canBeginLayerCreation, historyOperation == nil else { return }
    let available = Set(NSFontManager.shared.availableFonts)
    performGeometry(label: "Resolve Missing Fonts") { source in
      try TypeOutlineEngine.prepareResolveMissingFonts(source, fallbackFont: fallbackFont, available: available)
    }
  }

  func pasteLoremIpsum() {
    finishLayerName()
    guard canBeginLayerCreation, historyOperation == nil else { return }
    let targetID = editableType != nil ? activeLayer?.id : nil
    let font = fontName
    let size = fontSize
    let col = brush.color
    performGeometry(label: "Paste Lorem Ipsum") { source in
      try TypeOutlineEngine.preparePasteLoremIpsum(source, layerID: targetID, fontName: font, fontSize: size, color: col)
    }
  }

  // MARK: - Step 1029 Video Layer Operations

  var canEditActiveVideoLayer: Bool {
    guard canBeginLayerCreation, historyOperation == nil,
      let layer = activeLayer, layer.video != nil,
      !document.isLocked(layer.id), !document.isImageLocked(layer.id)
    else { return false }
    return true
  }

  func insertBlankVideoFrame() {
    guard canEditActiveVideoLayer, let id = activeLayer?.id else { return }
    performGeometry(label: "Insert Blank Frame") { source in
      try VideoLayerOperations.prepareInsertBlankFrame(source, layerID: id)
    }
  }

  func duplicateVideoFrame() {
    guard canEditActiveVideoLayer, let id = activeLayer?.id else { return }
    performGeometry(label: "Duplicate Frame") { source in
      try VideoLayerOperations.prepareDuplicateFrame(source, layerID: id)
    }
  }

  func deleteVideoFrame() {
    guard canEditActiveVideoLayer, let id = activeLayer?.id else { return }
    performGeometry(label: "Delete Frame") { source in
      try VideoLayerOperations.prepareDeleteFrame(source, layerID: id)
    }
  }

  func interpretVideoFootage(frameRate: Double) {
    guard canEditActiveVideoLayer, let id = activeLayer?.id else { return }
    performGeometry(label: "Interpret Footage") { source in
      try VideoLayerOperations.prepareInterpretFootage(source, layerID: id, frameRate: frameRate)
    }
  }

  func restoreVideoFrames(all: Bool) {
    guard canEditActiveVideoLayer, let id = activeLayer?.id else { return }
    performGeometry(label: all ? "Restore All Frames" : "Restore Frame") { source in
      try VideoLayerOperations.prepareRestoreFrames(source, layerID: id, all: all)
    }
  }

  func reloadVideoFrame() {
    guard let id = activeLayer?.id, activeLayer?.video != nil else { return }
    performGeometry(label: "Reload Frame") { source in
      try VideoLayerOperations.prepareReloadFrame(source, layerID: id)
    }
  }

  func rasterizeVideoLayer() {
    guard canEditActiveVideoLayer, let id = activeLayer?.id else { return }
    performGeometry(label: "Rasterize Video Layer") { source in
      try VideoLayerOperations.prepareRasterizeVideo(source, layerID: id)
    }
  }
}

// MARK: - AppDelegate Actions & Menu Validation (Wave 4: Steps 1027–1029)

@MainActor extension AppDelegate {
  static let antiAliasMenus: [String: TypeAntialias] = [
    "Type > Anti-Alias > None": .none,
    "Type > Anti-Alias > Sharp": .sharp,
    "Type > Anti-Alias > Crisp": .crisp,
    "Type > Anti-Alias > Strong": .strong,
    "Type > Anti-Alias > Smooth": .smooth,
    "Type > Anti-Alias > Mac LCD": .windowsLCD,
    "Type > Anti-Alias > Mac": .windows,
  ]

  static let fontPreviewSizeMenus: [String: FontPreviewSize] = [
    "Type > Font Preview Size > None": .none,
    "Type > Font Preview Size > Small": .small,
    "Type > Font Preview Size > Medium": .medium,
    "Type > Font Preview Size > Large": .large,
    "Type > Font Preview Size > Extra Large": .extraLarge,
    "Type > Font Preview Size > Huge": .huge,
  ]

  static let typeLanguageMenus: [String: TypeLanguageOption] = [
    "Type > Language Options > Default Features": .defaultFeatures,
    "Type > Language Options > East Asian Features": .eastAsianFeatures,
    "Type > Language Options > Middle Eastern Features": .middleEasternFeatures,
  ]

  @objc func selectTypeAntiAlias(_ sender: NSMenuItem) {
    guard let id = sender.identifier?.rawValue, let mode = Self.antiAliasMenus[id] else { return }
    store?.setTypeAntiAlias(mode)
  }

  @objc func selectFontPreviewSize(_ sender: NSMenuItem) {
    guard let id = sender.identifier?.rawValue, let size = Self.fontPreviewSizeMenus[id] else { return }
    TypeMenuPreferences.shared.fontPreviewSize = size
    store?.status = "Font Preview Size: \(size.rawValue)"
  }

  @objc func selectTypeLanguageOption(_ sender: NSMenuItem) {
    guard let id = sender.identifier?.rawValue, let opt = Self.typeLanguageMenus[id] else { return }
    TypeMenuPreferences.shared.languageOption = opt
    store?.status = "Type Language Options: \(opt.rawValue)"
  }

  @objc func createWorkPathFromType() { store?.createWorkPathFromType() }
  @objc func convertTypeToShape() { store?.convertTypeToShape() }
  @objc func updateAllTextLayers() { store?.updateAllTextLayers() }

  @objc func manageMissingFontsDialog() {
    guard let store else { return }
    let available = Set(NSFontManager.shared.availableFonts)
    let missing = TypeOutlineEngine.missingFonts(in: store.document, available: available)
    if missing.isEmpty {
      let msg = NSTextField(wrappingLabelWithString: "All fonts used by text layers in this document are available on this Mac.")
      let dialog = PhotoshopModalDialog(title: "Resolve Missing Fonts", content: msg, okTitle: "OK", cancelTitle: nil, minWidth: 360)
      _ = dialog.runModal()
      return
    }
    let popup = NSPopUpButton()
    popup.addItems(withTitles: ["HelveticaNeue", "ArialMT", "Georgia", "TimesNewRomanPSMT", "Menlo-Regular"])
    popup.translatesAutoresizingMaskIntoConstraints = false
    popup.widthAnchor.constraint(equalToConstant: 220).isActive = true
    let row = PhotoshopDialogChrome.row(label: "Replacement:", labelWidth: 96, control: popup)
    let dialog = PhotoshopModalDialog(
      title: "Resolve Missing Fonts",
      subtitle: "Missing fonts: \(missing.joined(separator: ", "))",
      content: row,
      okTitle: "Replace All",
      minWidth: 380
    )
    guard dialog.runModal() == .OK else { return }
    store.resolveMissingFonts(fallbackFont: popup.titleOfSelectedItem ?? "HelveticaNeue")
  }

  @objc func pasteLoremIpsum() { store?.pasteLoremIpsum() }

  @objc func loadDefaultTypeStyles() {
    TypeStylePresetStore.shared.loadDefaults()
    store?.status = "Loaded default type styles"
  }

  @objc func saveDefaultTypeStyles() {
    do {
      try TypeStylePresetStore.shared.saveDefaults()
      store?.status = "Saved default type styles"
    } catch {
      store?.error = error.localizedDescription
    }
  }

  @objc func insertBlankVideoFrame() { store?.insertBlankVideoFrame() }
  @objc func duplicateVideoFrame() { store?.duplicateVideoFrame() }
  @objc func deleteVideoFrame() { store?.deleteVideoFrame() }

  @objc func replaceVideoFootageDialog() {
    guard let store, store.canEditActiveVideoLayer, let id = store.activeLayer?.id else { return }
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = false
    panel.allowedContentTypes = [.movie, .mpeg4Movie, .quickTimeMovie, .image]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    store.performGeometry(label: "Replace Footage") { source in
      if let movieDoc = try? MovieIO.read(url), let clip = movieDoc.layers.first?.video {
        return try VideoLayerOperations.prepareReplaceFootage(
          source, layerID: id, frames: Array(clip.frames), frameRate: clip.frameRate)
      }
      let imgDoc = try RasterIO.read(url)
      if case .raster(let surf) = imgDoc.layers.first?.content {
        return try VideoLayerOperations.prepareReplaceFootage(
          source, layerID: id, frames: [surf], frameRate: source.videoTimeline?.frameRate ?? 24)
      }
      throw CraftError.invalid("Selected file does not contain video or image frames.")
    }
  }

  @objc func interpretVideoFootageDialog() {
    guard let store, store.canEditActiveVideoLayer, let clip = store.activeLayer?.video else { return }
    let field = NSTextField(string: String(format: "%.2f", clip.frameRate))
    field.translatesAutoresizingMaskIntoConstraints = false
    field.widthAnchor.constraint(equalToConstant: 96).isActive = true
    let row = PhotoshopDialogChrome.row(label: "Assume Frame Rate:", labelWidth: 132, control: field, unit: "fps")
    let dialog = PhotoshopModalDialog(
      title: "Interpret Footage",
      subtitle: "Specify the assumed frame rate (1–240 fps) for this video layer.",
      content: row,
      minWidth: 340,
      initialFirstResponder: field
    )
    guard dialog.runModal() == .OK else { return }
    guard let fps = Double(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)),
      fps.isFinite, (1...240).contains(fps)
    else {
      store.error = "Enter a frame rate between 1 and 240 fps."
      return
    }
    store.interpretVideoFootage(frameRate: fps)
  }

  @objc func toggleShowAlteredVideo() {
    TypeMenuPreferences.shared.showAlteredVideo.toggle()
    store?.status = TypeMenuPreferences.shared.showAlteredVideo ? "Show Altered Video enabled" : "Show Altered Video disabled"
  }

  @objc func restoreVideoFrame() { store?.restoreVideoFrames(all: false) }
  @objc func restoreAllVideoFrames() { store?.restoreVideoFrames(all: true) }
  @objc func reloadVideoFrame() { store?.reloadVideoFrame() }
  @objc func rasterizeVideoLayer() { store?.rasterizeVideoLayer() }

  func validateWave4Menu(_ item: NSMenuItem) -> Bool? {
    switch item.action {
    case #selector(selectTypeAntiAlias(_:)):
      if let id = item.identifier?.rawValue, let mode = Self.antiAliasMenus[id] {
        item.state = store?.activeTypeAntiAlias == mode ? .on : .off
      }
      return store?.canEditType == true && store?.editableType != nil
    case #selector(selectFontPreviewSize(_:)):
      if let id = item.identifier?.rawValue, let sz = Self.fontPreviewSizeMenus[id] {
        item.state = TypeMenuPreferences.shared.fontPreviewSize == sz ? .on : .off
      }
      return true
    case #selector(selectTypeLanguageOption(_:)):
      if let id = item.identifier?.rawValue, let opt = Self.typeLanguageMenus[id] {
        item.state = TypeMenuPreferences.shared.languageOption == opt ? .on : .off
      }
      return true
    case #selector(createWorkPathFromType), #selector(convertTypeToShape):
      return store?.canEditType == true && store?.editableType != nil
    case #selector(updateAllTextLayers), #selector(manageMissingFontsDialog), #selector(pasteLoremIpsum):
      return store?.canBeginLayerCreation == true
    case #selector(loadDefaultTypeStyles), #selector(saveDefaultTypeStyles):
      return true
    case #selector(insertBlankVideoFrame), #selector(duplicateVideoFrame), #selector(deleteVideoFrame),
      #selector(replaceVideoFootageDialog), #selector(interpretVideoFootageDialog),
      #selector(restoreVideoFrame), #selector(restoreAllVideoFrames), #selector(rasterizeVideoLayer):
      return store?.canEditActiveVideoLayer == true
    case #selector(reloadVideoFrame):
      return store?.activeLayer?.video != nil
    case #selector(toggleShowAlteredVideo):
      item.state = TypeMenuPreferences.shared.showAlteredVideo ? .on : .off
      return store?.activeLayer?.video != nil
    default:
      return nil
    }
  }
}
