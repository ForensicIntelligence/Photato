import AppKit
import Observation
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Step 1031: Unified Photato Settings Store & Multi-Tab Window (All 16 Settings Tabs)

enum PhotatoSettingsTab: String, CaseIterable, Identifiable, Sendable {
  case interface = "Interface"
  case workspace = "Workspace"
  case tools = "Tools"
  case historyLog = "History"
  case export = "Export"
  case performance = "Performance"
  case scratchDisks = "Scratch Disks"
  case cursors = "Cursors"
  case transparencyAndGamut = "Transparency & Gamut"
  case unitsAndRulers = "Units & Rulers"
  case guidesGridAndSlices = "Guides, Grid & Slices"
  case plugIns = "Plugins"
  case type = "Type"
  case enhancedControls = "Enhanced Controls"
  case notifications = "Notifications"
  case imageProcessing = "Image Processing"
  case technologyPreviews = "Technology Previews"
  case productImprovement = "Product Improvement"
  case integrations = "AI Integrations"
  case rawDefaults = "Raw Defaults"

  var id: String { rawValue }
  var symbol: String {
    switch self {
    case .interface: "paintpalette"
    case .workspace: "macwindow"
    case .tools: "wrench.and.screwdriver"
    case .historyLog: "clock.arrow.circlepath"
    case .export: "square.and.arrow.up"
    case .performance: "gauge.with.dots.needle.67percent"
    case .scratchDisks: "internaldrive"
    case .cursors: "cursorarrow"
    case .transparencyAndGamut: "checkerboard.rectangle"
    case .unitsAndRulers: "ruler"
    case .guidesGridAndSlices: "grid"
    case .plugIns: "puzzlepiece.extension"
    case .type: "textformat"
    case .enhancedControls: "slider.horizontal.3"
    case .notifications: "bell"
    case .imageProcessing: "cpu"
    case .technologyPreviews: "flask"
    case .productImprovement: "chart.bar"
    case .integrations: "sparkles"
    case .rawDefaults: "camera.aperture"
    }
  }
}

struct PhotatoSettingsModel: Codable, Equatable, Sendable {
  // Interface
  var themeBrightness: String = "Dark"
  var highlightColor: String = "Blue"
  var showToolTips: Bool = true
  // Workspace
  var autoCollapseIconicPanels: Bool = false
  var openDocumentsAsTabs: Bool = true
  var enableFloatingDocumentDocking: Bool = true
  // Tools
  var animatedZoom: Bool = true
  var zoomWithScrollWheel: Bool = false
  var springLoadedToolShortcuts: Bool = true
  var useShiftKeyForToolSwitch: Bool = true
  // History
  var historyStates: Int = 50
  var historyLogEnabled: Bool = false
  var historyLogDetail: String = "Concise"
  // Export
  var quickExportFormat: String = "PNG"
  var quickExportQuality: Int = 85
  var convertToSRGB: Bool = true
  // Performance
  var memoryUsagePercent: Int = 70
  var cacheLevels: Int = 4
  var useGPUProcessor: Bool = true
  // Scratch Disks
  var primaryScratchPath: String = "/private/tmp"
  // Cursors
  var paintingCursor: String = "Normal Brush Tip"
  var otherCursor: String = "Standard"
  var showCrosshairInBrushTip: Bool = false
  // Transparency & Gamut
  var gridSize: String = "Medium"
  var gridColors: String = "Light"
  var gamutWarningOpacity: Int = 100
  // Units & Rulers
  var rulerUnits: String = "Pixels"
  var typeUnits: String = "Points"
  var printResolutionPPI: Double = 300
  // Guides, Grid & Slices
  var guideColor: String = "Cyan"
  var gridlineEvery: Double = 64
  var gridSubdivisions: Int = 4
  var showSliceNumbers: Bool = true
  // Plugins
  var allowDeveloperPlugins: Bool = false
  var enableRemoteConnections: Bool = false
  // Type
  var useSmartQuotes: Bool = true
  var enableMissingGlyphProtection: Bool = true
  var textEngine: String = "World-Ready Layout"
  // Enhanced Controls
  var showContextualTaskBar: Bool = true
  var liveBrushTipPreview: Bool = true
  // Notifications, Image Processing, Technology Previews, Product Improvement
  var enableDesktopNotifications: Bool = true
  var selectionProcessingMode: String = ForegroundProcessingMode.automatic.rawValue
  var enginePrecisionMode: String = PhotoshopEngineMode.photoshop2026Calibrated.rawValue
  var enableNativeCanvasPreviews: Bool = true
  var shareAnonymousDiagnostics: Bool = false
  // AI Integrations & Raw Defaults
  var aiIntegrationProvider: String = "On-Device / OpenRouter"
  var rawDefaultProfile: String = "Camera Settings"

  init() {}

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let d = PhotatoSettingsModel()
    themeBrightness = try c.decodeIfPresent(String.self, forKey: .themeBrightness) ?? d.themeBrightness
    highlightColor = try c.decodeIfPresent(String.self, forKey: .highlightColor) ?? d.highlightColor
    showToolTips = try c.decodeIfPresent(Bool.self, forKey: .showToolTips) ?? d.showToolTips
    autoCollapseIconicPanels = try c.decodeIfPresent(Bool.self, forKey: .autoCollapseIconicPanels) ?? d.autoCollapseIconicPanels
    openDocumentsAsTabs = try c.decodeIfPresent(Bool.self, forKey: .openDocumentsAsTabs) ?? d.openDocumentsAsTabs
    enableFloatingDocumentDocking = try c.decodeIfPresent(Bool.self, forKey: .enableFloatingDocumentDocking) ?? d.enableFloatingDocumentDocking
    animatedZoom = try c.decodeIfPresent(Bool.self, forKey: .animatedZoom) ?? d.animatedZoom
    zoomWithScrollWheel = try c.decodeIfPresent(Bool.self, forKey: .zoomWithScrollWheel) ?? d.zoomWithScrollWheel
    springLoadedToolShortcuts = try c.decodeIfPresent(Bool.self, forKey: .springLoadedToolShortcuts) ?? d.springLoadedToolShortcuts
    useShiftKeyForToolSwitch = try c.decodeIfPresent(Bool.self, forKey: .useShiftKeyForToolSwitch) ?? d.useShiftKeyForToolSwitch
    historyStates = try c.decodeIfPresent(Int.self, forKey: .historyStates) ?? d.historyStates
    historyLogEnabled = try c.decodeIfPresent(Bool.self, forKey: .historyLogEnabled) ?? d.historyLogEnabled
    historyLogDetail = try c.decodeIfPresent(String.self, forKey: .historyLogDetail) ?? d.historyLogDetail
    quickExportFormat = try c.decodeIfPresent(String.self, forKey: .quickExportFormat) ?? d.quickExportFormat
    quickExportQuality = try c.decodeIfPresent(Int.self, forKey: .quickExportQuality) ?? d.quickExportQuality
    convertToSRGB = try c.decodeIfPresent(Bool.self, forKey: .convertToSRGB) ?? d.convertToSRGB
    memoryUsagePercent = try c.decodeIfPresent(Int.self, forKey: .memoryUsagePercent) ?? d.memoryUsagePercent
    cacheLevels = try c.decodeIfPresent(Int.self, forKey: .cacheLevels) ?? d.cacheLevels
    useGPUProcessor = try c.decodeIfPresent(Bool.self, forKey: .useGPUProcessor) ?? d.useGPUProcessor
    primaryScratchPath = try c.decodeIfPresent(String.self, forKey: .primaryScratchPath) ?? d.primaryScratchPath
    paintingCursor = try c.decodeIfPresent(String.self, forKey: .paintingCursor) ?? d.paintingCursor
    otherCursor = try c.decodeIfPresent(String.self, forKey: .otherCursor) ?? d.otherCursor
    showCrosshairInBrushTip = try c.decodeIfPresent(Bool.self, forKey: .showCrosshairInBrushTip) ?? d.showCrosshairInBrushTip
    gridSize = try c.decodeIfPresent(String.self, forKey: .gridSize) ?? d.gridSize
    gridColors = try c.decodeIfPresent(String.self, forKey: .gridColors) ?? d.gridColors
    gamutWarningOpacity = try c.decodeIfPresent(Int.self, forKey: .gamutWarningOpacity) ?? d.gamutWarningOpacity
    rulerUnits = try c.decodeIfPresent(String.self, forKey: .rulerUnits) ?? d.rulerUnits
    typeUnits = try c.decodeIfPresent(String.self, forKey: .typeUnits) ?? d.typeUnits
    printResolutionPPI = try c.decodeIfPresent(Double.self, forKey: .printResolutionPPI) ?? d.printResolutionPPI
    guideColor = try c.decodeIfPresent(String.self, forKey: .guideColor) ?? d.guideColor
    gridlineEvery = try c.decodeIfPresent(Double.self, forKey: .gridlineEvery) ?? d.gridlineEvery
    gridSubdivisions = try c.decodeIfPresent(Int.self, forKey: .gridSubdivisions) ?? d.gridSubdivisions
    showSliceNumbers = try c.decodeIfPresent(Bool.self, forKey: .showSliceNumbers) ?? d.showSliceNumbers
    allowDeveloperPlugins = try c.decodeIfPresent(Bool.self, forKey: .allowDeveloperPlugins) ?? d.allowDeveloperPlugins
    enableRemoteConnections = try c.decodeIfPresent(Bool.self, forKey: .enableRemoteConnections) ?? d.enableRemoteConnections
    useSmartQuotes = try c.decodeIfPresent(Bool.self, forKey: .useSmartQuotes) ?? d.useSmartQuotes
    enableMissingGlyphProtection = try c.decodeIfPresent(Bool.self, forKey: .enableMissingGlyphProtection) ?? d.enableMissingGlyphProtection
    textEngine = try c.decodeIfPresent(String.self, forKey: .textEngine) ?? d.textEngine
    showContextualTaskBar = try c.decodeIfPresent(Bool.self, forKey: .showContextualTaskBar) ?? d.showContextualTaskBar
    liveBrushTipPreview = try c.decodeIfPresent(Bool.self, forKey: .liveBrushTipPreview) ?? d.liveBrushTipPreview
    enableDesktopNotifications = try c.decodeIfPresent(Bool.self, forKey: .enableDesktopNotifications) ?? d.enableDesktopNotifications
    selectionProcessingMode = try c.decodeIfPresent(String.self, forKey: .selectionProcessingMode) ?? d.selectionProcessingMode
    enginePrecisionMode = try c.decodeIfPresent(String.self, forKey: .enginePrecisionMode) ?? d.enginePrecisionMode
    enableNativeCanvasPreviews = try c.decodeIfPresent(Bool.self, forKey: .enableNativeCanvasPreviews) ?? d.enableNativeCanvasPreviews
    shareAnonymousDiagnostics = try c.decodeIfPresent(Bool.self, forKey: .shareAnonymousDiagnostics) ?? d.shareAnonymousDiagnostics
    aiIntegrationProvider = try c.decodeIfPresent(String.self, forKey: .aiIntegrationProvider) ?? d.aiIntegrationProvider
    rawDefaultProfile = try c.decodeIfPresent(String.self, forKey: .rawDefaultProfile) ?? d.rawDefaultProfile
  }
}

@MainActor @Observable final class PhotatoSettingsStore {
  static let shared = PhotatoSettingsStore()
  var model = PhotatoSettingsModel()
  var selectedTab: PhotatoSettingsTab = .interface
  private let defaultsKey = "photato.unifiedSettings.v1"

  var engineMode: PhotoshopEngineMode {
    PhotoshopEngineMode(rawValue: model.enginePrecisionMode) ?? .photoshop2026Calibrated
  }

  init(defaults: UserDefaults = .standard) {
    if let data = defaults.data(forKey: defaultsKey),
       let decoded = try? JSONDecoder().decode(PhotatoSettingsModel.self, from: data) {
      model = decoded
    }
    syncCalibrationRuntime()
  }

  func syncCalibrationRuntime() {
    guard !PhotoshopCalibrationRuntime.isRunningUnderXCTest else { return }
    PhotoshopCalibrationRuntime.setDefaultMode(engineMode)
    ForegroundProcessingMode.setCurrent(model.selectionProcessingMode)
  }

  func save(to defaults: UserDefaults = .standard) {
    if let data = try? JSONEncoder().encode(model) {
      defaults.set(data, forKey: defaultsKey)
    }
    syncCalibrationRuntime()
  }

  func resetDefaults(to defaults: UserDefaults = .standard) {
    model = PhotatoSettingsModel()
    save(to: defaults)
  }
}

struct PhotatoSettingsView: View {
  @Bindable var settings = PhotatoSettingsStore.shared
  var onClose: () -> Void
  var body: some View {
    HStack(spacing: 0) {
      List(PhotatoSettingsTab.allCases, selection: $settings.selectedTab) { tab in
        Label(tab.rawValue, systemImage: tab.symbol).tag(tab)
      }
      .listStyle(.sidebar)
      .frame(width: 210)
      Divider()
      VStack(alignment: .leading, spacing: 12) {
        Text(settings.selectedTab.rawValue).font(.title2.weight(.semibold))
        ScrollView {
          Form {
            switch settings.selectedTab {
            case .interface:
              Picker("Color Theme", selection: $settings.model.themeBrightness) {
                Text("Darkest").tag("Darkest"); Text("Dark").tag("Dark"); Text("Medium").tag("Medium"); Text("Light").tag("Light")
              }
              Picker("Highlight Color", selection: $settings.model.highlightColor) {
                Text("Blue").tag("Blue"); Text("Default").tag("Default")
              }
              Toggle("Show Tool Tips", isOn: $settings.model.showToolTips)
            case .workspace:
              Toggle("Auto-Collapse Iconic Panels", isOn: $settings.model.autoCollapseIconicPanels)
              Toggle("Open Documents as Tabs", isOn: $settings.model.openDocumentsAsTabs)
              Toggle("Enable Floating Document Window Docking", isOn: $settings.model.enableFloatingDocumentDocking)
            case .tools:
              Toggle("Animated Zoom", isOn: $settings.model.animatedZoom)
              Toggle("Zoom with Scroll Wheel", isOn: $settings.model.zoomWithScrollWheel)
              Toggle("Spring-Loaded Tool Shortcuts", isOn: $settings.model.springLoadedToolShortcuts)
              Toggle("Use Shift Key for Tool Switch", isOn: $settings.model.useShiftKeyForToolSwitch)
            case .historyLog:
              Stepper("History States: \(settings.model.historyStates)", value: $settings.model.historyStates, in: 1...1000)
              Toggle("Enable History Log", isOn: $settings.model.historyLogEnabled)
              Picker("Edit Log Items", selection: $settings.model.historyLogDetail) {
                Text("Sessions Only").tag("Sessions Only"); Text("Concise").tag("Concise"); Text("Detailed").tag("Detailed")
              }
            case .export:
              Picker("Quick Export Format", selection: $settings.model.quickExportFormat) {
                Text("PNG").tag("PNG"); Text("JPG").tag("JPG"); Text("GIF").tag("GIF")
              }
              Stepper("Quality: \(settings.model.quickExportQuality)%", value: $settings.model.quickExportQuality, in: 1...100)
              Toggle("Convert to sRGB", isOn: $settings.model.convertToSRGB)
            case .performance:
              Stepper("Memory Usage: \(settings.model.memoryUsagePercent)%", value: $settings.model.memoryUsagePercent, in: 20...95, step: 5)
              Stepper("Cache Levels: \(settings.model.cacheLevels)", value: $settings.model.cacheLevels, in: 1...8)
              Toggle("Use Graphics Processor (Metal)", isOn: $settings.model.useGPUProcessor)
            case .scratchDisks:
              TextField("Primary Scratch Path", text: $settings.model.primaryScratchPath)
            case .cursors:
              Picker("Painting Cursors", selection: $settings.model.paintingCursor) {
                Text("Standard").tag("Standard"); Text("Precise").tag("Precise"); Text("Normal Brush Tip").tag("Normal Brush Tip"); Text("Full Size Brush Tip").tag("Full Size Brush Tip")
              }
              Picker("Other Cursors", selection: $settings.model.otherCursor) {
                Text("Standard").tag("Standard"); Text("Precise").tag("Precise")
              }
              Toggle("Show Crosshair in Brush Tip", isOn: $settings.model.showCrosshairInBrushTip)
            case .transparencyAndGamut:
              Picker("Grid Size", selection: $settings.model.gridSize) {
                Text("None").tag("None"); Text("Small").tag("Small"); Text("Medium").tag("Medium"); Text("Large").tag("Large")
              }
              Picker("Grid Colors", selection: $settings.model.gridColors) {
                Text("Light").tag("Light"); Text("Medium").tag("Medium"); Text("Dark").tag("Dark")
              }
              Stepper("Gamut Warning Opacity: \(settings.model.gamutWarningOpacity)%", value: $settings.model.gamutWarningOpacity, in: 10...100, step: 5)
            case .unitsAndRulers:
              Picker("Rulers", selection: $settings.model.rulerUnits) {
                Text("Pixels").tag("Pixels"); Text("Inches").tag("Inches"); Text("Centimeters").tag("Centimeters"); Text("Millimeters").tag("Millimeters"); Text("Points").tag("Points")
              }
              Picker("Type", selection: $settings.model.typeUnits) {
                Text("Pixels").tag("Pixels"); Text("Points").tag("Points"); Text("Millimeters").tag("Millimeters")
              }
              TextField("Print Resolution (ppi)", value: $settings.model.printResolutionPPI, format: .number)
            case .guidesGridAndSlices:
              Picker("Guide Color", selection: $settings.model.guideColor) {
                Text("Cyan").tag("Cyan"); Text("Light Blue").tag("Light Blue"); Text("Red").tag("Red"); Text("Green").tag("Green")
              }
              TextField("Gridline Every (px)", value: $settings.model.gridlineEvery, format: .number)
              Stepper("Subdivisions: \(settings.model.gridSubdivisions)", value: $settings.model.gridSubdivisions, in: 1...16)
              Toggle("Show Slice Numbers", isOn: $settings.model.showSliceNumbers)
            case .plugIns:
              Toggle("Allow Developer Mode Plugins", isOn: $settings.model.allowDeveloperPlugins)
              Toggle("Enable Remote Automation Connections", isOn: $settings.model.enableRemoteConnections)
            case .type:
              Toggle("Use Smart Quotes", isOn: $settings.model.useSmartQuotes)
              Toggle("Enable Missing Glyph Protection", isOn: $settings.model.enableMissingGlyphProtection)
              Picker("Text Engine", selection: $settings.model.textEngine) {
                Text("Latin and East Asian Layout").tag("Latin and East Asian Layout")
                Text("World-Ready Layout").tag("World-Ready Layout")
              }
            case .enhancedControls:
              Toggle("Show Contextual Task Bar", isOn: $settings.model.showContextualTaskBar)
              Toggle("Live Brush Tip Preview", isOn: $settings.model.liveBrushTipPreview)
            case .notifications:
              Toggle("Enable Desktop Notifications", isOn: $settings.model.enableDesktopNotifications)
            case .imageProcessing:
              Picker("Engine Precision", selection: $settings.model.enginePrecisionMode) {
                ForEach(PhotoshopEngineMode.allCases, id: \.rawValue) { mode in
                  Text(mode.title).tag(mode.rawValue)
                }
              }
              Text("Uses Photoshop 2026 (27.2.0)-calibrated integer engines for filters, adjustments, Smart Filters, Layer Styles, and compositing.")
                .font(.caption).foregroundStyle(.secondary)
              Picker("Select Subject / Remove Background", selection: $settings.model.selectionProcessingMode) {
                Text("Automatic (Hybrid + CoreML)").tag(ForegroundProcessingMode.automatic.rawValue)
                Text("High Precision Local CoreML").tag(ForegroundProcessingMode.highPrecisionCoreML.rawValue)
                Text("Device (Faster Results)").tag(ForegroundProcessingMode.deviceFast.rawValue)
              }
              BiRefNetModelStatusRow()
            case .technologyPreviews:
              Toggle("Enable Native Metal Canvas Previews", isOn: $settings.model.enableNativeCanvasPreviews)
            case .productImprovement:
              Toggle("Share Anonymous Local Diagnostics", isOn: $settings.model.shareAnonymousDiagnostics)
            case .integrations:
              TextField("Provider", text: $settings.model.aiIntegrationProvider)
              Text("Configure OpenRouter / OpenUncensored API keys in Photato → Settings… → OpenRouter / OpenUncensored…").font(.caption).foregroundStyle(.secondary)
            case .rawDefaults:
              Picker("Global RAW Default", selection: $settings.model.rawDefaultProfile) {
                Text("Adobe/Photato Default").tag("Photato Default")
                Text("Camera Settings").tag("Camera Settings")
              }
              Text("Configure per-camera adaptive RAW defaults in Photato → Settings… → Camera Raw…").font(.caption).foregroundStyle(.secondary)
              Divider()
              LensfunOpticsStatusRow()
              NeuralRawEnhanceStatusRow()
            }
          }.formStyle(.grouped)
        }
        Divider()
        HStack {
          Button("Reset Defaults") { settings.resetDefaults(); PhotoshopDialogChrome.applyAppAppearance(theme: settings.model.themeBrightness) }
          Spacer()
          Button("Cancel") { onClose() }.keyboardShortcut(.cancelAction)
          Button("OK") { settings.save(); PhotoshopDialogChrome.applyAppAppearance(theme: settings.model.themeBrightness); onClose() }.keyboardShortcut(.defaultAction)
        }
      }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity)
    }.frame(width: 660, height: 440)
  }
}

private struct BiRefNetModelStatusRow: View {
  @State private var installed = CoreMLBackgroundMatting.isModelInstalled
  @State private var installing = false
  @State private var statusText: String = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Image(systemName: installed ? "checkmark.circle.fill" : "arrow.down.circle")
          .foregroundStyle(installed ? .green : .secondary)
        Text(installed
             ? "BiRefNet-Lite (MIT) CoreML installed (on-device hair & photo matting active)"
             : "Optional BiRefNet-Lite (MIT) CoreML model not installed (using Apple Vision + Smart Backdrop)")
          .font(.caption)
          .foregroundStyle(.secondary)
        Spacer()
        if !installed {
          Button(installing ? "Installing…" : "Install (82 MB)") {
            guard !installing else { return }
            installing = true
            statusText = "Starting download…"
            Task {
              do {
                _ = try await CoreMLBackgroundMatting.downloadAndInstallModel { msg in
                  Task { @MainActor in statusText = msg }
                }
                await MainActor.run {
                  installed = CoreMLBackgroundMatting.isModelInstalled
                  installing = false
                  statusText = "Installed and ready."
                }
              } catch {
                await MainActor.run {
                  installing = false
                  statusText = "Install failed: \(error.localizedDescription)"
                }
              }
            }
          }
          .disabled(installing)
          .controlSize(.small)
        }
      }
      if !statusText.isEmpty {
        Text(statusText).font(.caption2).foregroundStyle(.secondary)
      }
    }
  }
}

private struct LensfunOpticsStatusRow: View {
  @State private var packCount = OpenRawEcosystemManager.installedLensfunXMLCount
  @State private var installing = false
  @State private var statusText: String = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Image(systemName: packCount > 0 ? "checkmark.circle.fill" : "arrow.down.circle")
          .foregroundStyle(packCount > 0 ? .green : .secondary)
        Text(packCount > 0
             ? "Open Lensfun Optics Database installed (\(packCount) XML camera/lens packs, shared with Russet)"
             : "Open Lensfun Camera & Lens Optics Database not installed (optional one-click download)")
          .font(.caption)
          .foregroundStyle(.secondary)
        Spacer()
        Button(installing ? "Installing…" : (packCount > 0 ? "Update" : "Install")) {
          guard !installing else { return }
          installing = true
          statusText = "Starting Lensfun download…"
          Task {
            do {
              let count = try await OpenRawEcosystemManager.downloadAndInstallLensfunDatabase { msg in
                Task { @MainActor in statusText = msg }
              }
              await MainActor.run {
                packCount = count
                installing = false
                statusText = "Installed \(count) Lensfun optics packs."
              }
            } catch {
              await MainActor.run {
                installing = false
                statusText = "Download failed: \(error.localizedDescription)"
              }
            }
          }
        }
        .disabled(installing)
        .controlSize(.small)
      }
      if !statusText.isEmpty {
        Text(statusText).font(.caption2).foregroundStyle(.secondary)
      }
    }
  }
}

private struct NeuralRawEnhanceStatusRow: View {
  @State private var installed = OpenRawEcosystemManager.areNeuralRawModelsInstalled
  @State private var installing = false
  @State private var statusText: String = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Image(systemName: installed ? "checkmark.circle.fill" : "arrow.down.circle")
          .foregroundStyle(installed ? .green : .secondary)
        Text(installed
             ? "Neural RAW Enhance installed: NAFNet (MIT) Denoise + Swin2SR 2x (Apache-2.0)"
             : "Optional Neural RAW Enhance models not installed (using Metal GPU linear-RAW wavelet + 2x SR)")
          .font(.caption)
          .foregroundStyle(.secondary)
        Spacer()
        if !installed {
          Button(installing ? "Installing…" : "Install") {
            guard !installing else { return }
            installing = true
            statusText = "Starting download…"
            Task {
              do {
                try await OpenRawEcosystemManager.downloadAndInstallNeuralRawModels { msg in
                  Task { @MainActor in statusText = msg }
                }
                await MainActor.run {
                  installed = OpenRawEcosystemManager.areNeuralRawModelsInstalled
                  installing = false
                  statusText = "Installed and shared with Russet."
                }
              } catch {
                await MainActor.run {
                  installing = false
                  statusText = "Install failed: \(error.localizedDescription)"
                }
              }
            }
          }
          .disabled(installing)
          .controlSize(.small)
        }
      }
      if !statusText.isEmpty {
        Text(statusText).font(.caption2).foregroundStyle(.secondary)
      }
    }
  }
}

// MARK: - Step 1032: Edit > Search Palette, Toolbar Editor & Preset Manager

struct SearchPaletteItem: Identifiable {
  let id = UUID()
  let category: String
  let title: String
  let subtitle: String
  let action: @MainActor () -> Void
}

struct PhotatoSearchView: View {
  let app: AppDelegate
  var onDismiss: () -> Void
  @State private var query = ""

  private func collectItems() -> [SearchPaletteItem] {
    var results: [SearchPaletteItem] = []
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    // 1. Layers in active document
    if let store = app.store {
      for layer in store.document.layers {
        if q.isEmpty || layer.name.lowercased().contains(q) {
          results.append(SearchPaletteItem(category: "Layer", title: layer.name, subtitle: layer.kindLabel) {
            store.select(layer.id)
          })
        }
      }
    }
    // 2. Menu commands
    func walk(_ menu: NSMenu, prefix: String) {
      for item in menu.items where !item.isSeparatorItem && !item.isHidden {
        let path = prefix.isEmpty ? item.title : "\(prefix) › \(item.title)"
        if let sub = item.submenu {
          walk(sub, prefix: path)
        } else if let action = item.action {
          if q.isEmpty || item.title.lowercased().contains(q) || path.lowercased().contains(q) {
            results.append(SearchPaletteItem(category: "Command", title: item.title, subtitle: path) {
              NSApp.sendAction(action, to: item.target, from: item)
            })
          }
        }
      }
    }
    if let main = NSApp.mainMenu { walk(main, prefix: "") }
    return Array(results.prefix(80))
  }

  var body: some View {
    let items = collectItems()
    VStack(spacing: 8) {
      TextField("Search commands, layers, and tools…", text: $query)
        .textFieldStyle(.roundedBorder)
      List(items) { item in
        Button {
          item.action()
          onDismiss()
        } label: {
          HStack {
            Text(item.category).font(.caption2).padding(.horizontal, 5).padding(.vertical, 2)
              .background(Color.accentColor.opacity(0.2), in: Capsule())
            VStack(alignment: .leading, spacing: 1) {
              Text(item.title).fontWeight(.medium)
              Text(item.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
          }
        }.buttonStyle(.plain)
      }
    }.padding(12).frame(width: 480, height: 360)
  }
}

@MainActor @Observable final class ToolbarCustomizationStore {
  static let shared = ToolbarCustomizationStore()
  var hiddenToolIDs: Set<String> = [] {
    didSet { UserDefaults.standard.set(Array(hiddenToolIDs), forKey: "photato.toolbar.hiddenToolIDs") }
  }
  init() {
    if let arr = UserDefaults.standard.stringArray(forKey: "photato.toolbar.hiddenToolIDs") {
      hiddenToolIDs = Set(arr)
    }
  }
  func resetDefaults() { hiddenToolIDs.removeAll() }
}

struct ToolbarCustomizationView: View {
  @Bindable var toolbar = ToolbarCustomizationStore.shared
  var onClose: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Customize Toolbar").font(.title3.weight(.semibold))
      List(WorkspaceCatalog.tools) { tool in
        Toggle(isOn: Binding(
          get: { !toolbar.hiddenToolIDs.contains(tool.id) },
          set: { visible in
            if visible { toolbar.hiddenToolIDs.remove(tool.id) } else { toolbar.hiddenToolIDs.insert(tool.id) }
          })) {
          HStack {
            Image(systemName: tool.symbol).frame(width: 18)
            Text(tool.title)
            Spacer()
            if !tool.shortcut.isEmpty { Text(tool.shortcut).font(.caption).foregroundStyle(.secondary) }
          }
        }
      }.frame(height: 300)
      HStack {
        Button("Restore Defaults") { toolbar.resetDefaults() }
        Spacer()
        Button("Done") { onClose() }.keyboardShortcut(.defaultAction)
      }
    }.padding(14).frame(width: 380)
  }
}

struct PresetExportBundle: Codable, Equatable, Sendable {
  var version: Int = 1
  var toolPresets: [ToolPresetItem]
  var characterStyles: [NamedCharacterStyle]
  var paragraphStyles: [NamedParagraphStyle]
}

struct PresetManagerView: View {
  @Bindable var toolPresets = ToolPresetStore.shared
  @Bindable var typeStyles = TypeStylePresetStore.shared
  @State private var category = 0
  @State private var statusMessage = ""
  var onClose: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("Preset Manager").font(.title3.weight(.semibold))
        Spacer()
        Picker("Preset Type", selection: $category) {
          Text("Tool Presets").tag(0)
          Text("Character Styles").tag(1)
          Text("Paragraph Styles").tag(2)
        }.frame(width: 200)
      }
      List {
        if category == 0 {
          ForEach(toolPresets.presets) { p in
            HStack { Text(p.name); Spacer(); Text(p.toolID).foregroundStyle(.secondary) }
          }
        } else if category == 1 {
          ForEach(typeStyles.characterStyles) { s in
            HStack { Text(s.name); Spacer(); Text("\(s.style.font) \(Int(s.style.size))pt").foregroundStyle(.secondary) }
          }
        } else {
          ForEach(typeStyles.paragraphStyles) { p in
            HStack { Text(p.name); Spacer(); Text(p.paragraph.alignment.rawValue).foregroundStyle(.secondary) }
          }
        }
      }.frame(height: 220)
      if !statusMessage.isEmpty { Text(statusMessage).font(.caption).foregroundStyle(.secondary) }
      HStack {
        Button("Export Presets…") {
          let panel = NSSavePanel(); panel.nameFieldStringValue = "PhotatoPresets.json"
          guard panel.runModal() == .OK, let url = panel.url else { return }
          do {
            let bundle = PresetExportBundle(
              toolPresets: toolPresets.presets,
              characterStyles: typeStyles.characterStyles,
              paragraphStyles: typeStyles.paragraphStyles)
            let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            try enc.encode(bundle).write(to: url, options: .atomic)
            statusMessage = "Exported presets to \(url.lastPathComponent)"
          } catch { statusMessage = error.localizedDescription }
        }
        Button("Import Presets…") {
          let panel = NSOpenPanel(); panel.allowedContentTypes = [.json]
          guard panel.runModal() == .OK, let url = panel.url else { return }
          do {
            let bundle = try JSONDecoder().decode(PresetExportBundle.self, from: Data(contentsOf: url))
            toolPresets.presets.append(contentsOf: bundle.toolPresets)
            typeStyles.characterStyles.append(contentsOf: bundle.characterStyles)
            typeStyles.paragraphStyles.append(contentsOf: bundle.paragraphStyles)
            statusMessage = "Imported \(bundle.toolPresets.count) tool preset(s) and \(bundle.characterStyles.count + bundle.paragraphStyles.count) type style(s)."
          } catch { statusMessage = error.localizedDescription }
        }
        Spacer()
        Button("Done") { onClose() }.keyboardShortcut(.defaultAction)
      }
    }.padding(14).frame(width: 480)
  }
}

// MARK: - EditorStore Wave 5 Methods (Analysis, Spelling, Conditional Mode, Image Assets)

extension EditorStore {
  @discardableResult func recordMeasurements() -> MeasurementRecord? {
    do {
      let rec = try ImageAnalysisEngine.measure(
        document, scale: measurementScale, countMarkers: countMarkers)
      measurementLog.append(rec)
      status = String(format: "Recorded measurement: Area %.1f %@²", rec.areaLogical, rec.scaleUnits)
      return rec
    } catch {
      self.error = error.localizedDescription
      return nil
    }
  }

  func placeScaleMarker(
    logicalLength: Double, position: ImageAnalysisEngine.ScaleMarkerPosition = .bottomLeft, white: Bool = false
  ) {
    finishLayerName()
    guard canBeginLayerCreation, historyOperation == nil else { return }
    let sc = measurementScale
    performGeometry(label: "Place Scale Marker") { source in
      try ImageAnalysisEngine.preparePlaceScaleMarker(source, logicalLength: logicalLength, scale: sc, position: position, white: white)
    }
  }

  func checkSpellingIssues() -> [(layerID: UUID, word: String, range: NSRange, suggestion: String?)] {
    let checker = NSSpellChecker.shared
    var issues: [(UUID, String, NSRange, String?)] = []
    for layer in document.layers {
      guard case .text(let tc) = layer.content else { continue }
      let ns = tc.text as NSString
      var offset = 0
      while offset < ns.length {
        let mis = checker.checkSpelling(of: tc.text, startingAt: offset)
        guard mis.location != NSNotFound && mis.length > 0 && mis.location >= offset else { break }
        let word = ns.substring(with: mis)
        let guess = checker.guesses(forWordRange: mis, in: tc.text, language: nil, inSpellDocumentWithTag: 0)?.first
        issues.append((layer.id, word, mis, guess))
        offset = mis.location + mis.length
      }
    }
    return issues
  }

  func applySpellingFix(layerID: UUID, range: NSRange, replacement: String) {
    guard canBeginLayerCreation, historyOperation == nil else { return }
    performGeometry(label: "Check Spelling") { source in
      var result = source
      guard let idx = result.layers.firstIndex(where: { $0.id == layerID }),
        !result.isLocked(layerID), !result.isImageLocked(layerID),
        case .text(var tc) = result.layers[idx].content
      else {
        throw CraftError.invalid("Text layer is unavailable.")
      }
      let ns = NSMutableString(string: tc.text)
      guard range.location + range.length <= ns.length else {
        throw CraftError.invalid("Text range out of bounds.")
      }
      ns.replaceCharacters(in: range, with: replacement)
      tc.text = ns as String
      if var typ = tc.typography {
        typ.runs = []
        tc.typography = typ
      }
      result.layers[idx].content = .text(tc)
      try result.validate()
      return .preparedAction(.init(source: source, result: result, title: "Check Spelling"))
    }
  }

  func conditionalModeChange(ifCurrentIn sources: Set<DocumentColorMode>, target: DocumentColorMode) {
    guard sources.contains(document.colorMode) else {
      status = "Conditional Mode Change: source mode \(document.colorMode.rawValue) did not match; skipped."
      return
    }
    if target == document.colorMode {
      status = "Document is already in \(target.rawValue) mode."
      return
    }
    do {
      let depth = target.depths.contains(document.depth) ? document.depth : .u16
      let profile = try workingColorSettings.conversionProfile(from: document, to: target, depth: depth)
      let req = DocumentModeRequest(.init(mode: target, depth: depth, profile: profile, intent: workingColorSettings.intent))
      let cmd = try DocumentModeInput.command(req, in: document)
      performGeometry(cmd)
    } catch {
      self.error = error.localizedDescription
    }
  }
}

// MARK: - AppDelegate Actions & Menu Validation (Wave 5: Steps 1030–1033)

@MainActor extension AppDelegate {
  static let settingsTabMenuPaths: [String: PhotatoSettingsTab] = [
    "Photato > Settings… > Interface…": .interface,
    "Photato > Settings… > Workspace…": .workspace,
    "Photato > Settings… > Tools…": .tools,
    "Photato > Settings… > History…": .historyLog,
    "Photato > Settings… > Export…": .export,
    "Photato > Settings… > Performance…": .performance,
    "Photato > Settings… > Scratch Disks…": .scratchDisks,
    "Photato > Settings… > Cursors…": .cursors,
    "Photato > Settings… > Transparency & Gamut…": .transparencyAndGamut,
    "Photato > Settings… > Units & Rulers…": .unitsAndRulers,
    "Photato > Settings… > Guides, Grid & Slices…": .guidesGridAndSlices,
    "Photato > Settings… > Plugins…": .plugIns,
    "Photato > Settings… > Type…": .type,
    "Photato > Settings… > Enhanced Controls…": .enhancedControls,
    "Photato > Settings… > Notifications…": .notifications,
    "Photato > Settings… > Image Processing…": .imageProcessing,
    "Photato > Settings… > Technology Previews…": .technologyPreviews,
    "Photato > Settings… > Product Improvement…": .productImprovement,
  ]

  // MARK: - Step 1030 Image > Analysis

  @objc func setDefaultMeasurementScale() {
    store?.measurementScale = MeasurementScale()
    store?.status = "Measurement scale reset to Default (1 px = 1 px)"
  }

  @objc func customMeasurementScaleDialog() {
    guard let store else { return }
    let pField = NSTextField(string: String(format: "%g", store.measurementScale.pixelLength))
    let lField = NSTextField(string: String(format: "%g", store.measurementScale.logicalLength))
    let uField = NSTextField(string: store.measurementScale.logicalUnits)
    for f in [pField, lField, uField] {
      f.translatesAutoresizingMaskIntoConstraints = false
      f.widthAnchor.constraint(equalToConstant: 160).isActive = true
    }
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 10
    stack.addArrangedSubview(PhotoshopDialogChrome.row(label: "Pixel Length:", labelWidth: 106, control: pField))
    stack.addArrangedSubview(PhotoshopDialogChrome.row(label: "Logical Length:", labelWidth: 106, control: lField))
    stack.addArrangedSubview(PhotoshopDialogChrome.row(label: "Logical Units:", labelWidth: 106, control: uField))
    let dialog = PhotoshopModalDialog(
      title: "Measurement Scale",
      subtitle: "Define how many pixels correspond to a logical unit.",
      content: stack,
      minWidth: 340,
      initialFirstResponder: pField
    )
    guard dialog.runModal() == .OK else { return }
    guard let px = Double(pField.stringValue), let lg = Double(lField.stringValue) else {
      store.error = "Enter valid numeric scale lengths."
      return
    }
    let scale = MeasurementScale(pixelLength: px, logicalLength: lg, logicalUnits: uField.stringValue)
    do {
      try scale.validate()
      store.measurementScale = scale
      store.status = "Measurement Scale: \(px) px = \(lg) \(scale.logicalUnits)"
    } catch { store.error = error.localizedDescription }
  }

  @objc func selectMeasurementDataPointsDialog() {
    guard let store else { return }
    let items: [(String, WritableKeyPath<MeasurementDataPoints, Bool>)] = [
      ("Area", \.area), ("Perimeter", \.perimeter), ("Width & Height", \.widthHeight),
      ("Count", \.count), ("Gray Value (Min/Max/Mean)", \.grayValueStats), ("Integrated Density", \.integratedDensity),
    ]
    let stack = NSStackView(); stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 6
    var checks: [(NSButton, WritableKeyPath<MeasurementDataPoints, Bool>)] = []
    for (title, kp) in items {
      let btn = NSButton(checkboxWithTitle: title, target: nil, action: nil)
      btn.state = store.measurementDataPoints[keyPath: kp] ? .on : .off
      stack.addArrangedSubview(btn); checks.append((btn, kp))
    }
    let dialog = PhotoshopModalDialog(
      title: "Select Data Points",
      subtitle: "Choose metrics recorded into the Measurement Log.",
      content: stack,
      minWidth: 320
    )
    guard dialog.runModal() == .OK else { return }
    for (btn, kp) in checks { store.measurementDataPoints[keyPath: kp] = btn.state == .on }
  }

  @objc func recordMeasurementsCommand() {
    guard let store else { return }
    if store.recordMeasurements() != nil {
      showMeasurementLogPanel()
    }
  }

  @objc func selectAnalysisRulerTool() {
    store?.chooseTool(WorkspaceCatalog.tool("ruler"))
    store?.status = "Ruler Tool selected"
  }

  @objc func selectAnalysisCountTool() {
    store?.chooseTool(WorkspaceCatalog.tool("count"))
    store?.viewOverlays.count = true
    store?.status = "Count Tool selected"
  }

  @objc func placeScaleMarkerDialog() {
    guard let store else { return }
    let lenField = NSTextField(string: "100")
    lenField.translatesAutoresizingMaskIntoConstraints = false
    lenField.widthAnchor.constraint(equalToConstant: 120).isActive = true
    let posPopup = NSPopUpButton()
    posPopup.addItems(withTitles: ImageAnalysisEngine.ScaleMarkerPosition.allCases.map(\.rawValue))
    posPopup.translatesAutoresizingMaskIntoConstraints = false
    posPopup.widthAnchor.constraint(equalToConstant: 170).isActive = true
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 10
    stack.addArrangedSubview(PhotoshopDialogChrome.row(label: "Length:", labelWidth: 72, control: lenField, unit: store.measurementScale.logicalUnits))
    stack.addArrangedSubview(PhotoshopDialogChrome.row(label: "Position:", labelWidth: 72, control: posPopup))
    let dialog = PhotoshopModalDialog(
      title: "Place Scale Marker",
      subtitle: "Specify marker length in \(store.measurementScale.logicalUnits).",
      content: stack,
      minWidth: 340,
      initialFirstResponder: lenField
    )
    guard dialog.runModal() == .OK else { return }
    guard let length = Double(lenField.stringValue), length.isFinite, length > 0 else {
      store.error = "Enter a positive marker length."
      return
    }
    let pos = ImageAnalysisEngine.ScaleMarkerPosition.allCases[max(0, posPopup.indexOfSelectedItem)]
    store.placeScaleMarker(logicalLength: length, position: pos)
  }

  // MARK: - Step 1031 Photato Settings Tabs

  @objc func showPhotatoSettingsTab(_ sender: NSMenuItem) {
    if let id = sender.identifier?.rawValue, let tab = Self.settingsTabMenuPaths[id] {
      PhotatoSettingsStore.shared.selectedTab = tab
    }
    openPhotatoSettingsWindow()
  }

  func openPhotatoSettingsWindow(tab: PhotatoSettingsTab? = nil) {
    if let tab { PhotatoSettingsStore.shared.selectedTab = tab }
    if unifiedSettingsWindow == nil {
      let win = NSWindow(
        contentRect: NSRect(x: 200, y: 200, width: 660, height: 440),
        styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
      win.title = "Photato Settings"
      win.isReleasedWhenClosed = false
      win.appearance = NSAppearance(named: .darkAqua)
      let wc = NSWindowController(window: win)
      win.contentView = NSHostingView(rootView: PhotatoSettingsView { wc.close() })
      unifiedSettingsWindow = wc
    }
    unifiedSettingsWindow?.showWindow(nil)
    unifiedSettingsWindow?.window?.makeKeyAndOrderFront(nil)
  }

  // MARK: - Step 1032 Edit Search, Check Spelling, Toolbar, Presets

  @objc func showPhotatoSearch() {
    if searchPaletteWindow == nil {
      let panel = NSPanel(
        contentRect: NSRect(x: 260, y: 260, width: 480, height: 360),
        styleMask: [.titled, .closable, .utilityWindow], backing: .buffered, defer: false)
      panel.title = "Search Photato"
      panel.isReleasedWhenClosed = false
      panel.isFloatingPanel = true
      panel.appearance = NSAppearance(named: .darkAqua)
      let wc = NSWindowController(window: panel)
      panel.contentView = NSHostingView(rootView: PhotatoSearchView(app: self) { wc.close() })
      searchPaletteWindow = wc
    }
    searchPaletteWindow?.showWindow(nil)
    searchPaletteWindow?.window?.makeKeyAndOrderFront(nil)
  }

  @objc func checkSpellingDialog() {
    guard let store else { return }
    let issues = store.checkSpellingIssues()
    let alert = NSAlert()
    alert.messageText = "Check Spelling"
    if let first = issues.first {
      let suggestion = first.suggestion ?? first.word
      alert.informativeText = "Found \(issues.count) possible spelling issue(s). Replace “\(first.word)” with “\(suggestion)”?"
      alert.addButton(withTitle: "Replace")
      alert.addButton(withTitle: "Cancel")
      if alert.runModal() == .alertFirstButtonReturn {
        store.applySpellingFix(layerID: first.layerID, range: first.range, replacement: suggestion)
      }
    } else {
      alert.informativeText = "Spell check complete. No spelling issues found in text layers."
      alert.addButton(withTitle: "OK")
      _ = alert.runModal()
    }
  }

  @objc func showToolbarCustomization() {
    if toolbarEditorWindow == nil {
      let win = NSWindow(
        contentRect: NSRect(x: 240, y: 240, width: 380, height: 390),
        styleMask: [.titled, .closable], backing: .buffered, defer: false)
      win.title = "Customize Toolbar"
      win.isReleasedWhenClosed = false
      win.appearance = NSAppearance(named: .darkAqua)
      let wc = NSWindowController(window: win)
      win.contentView = NSHostingView(rootView: ToolbarCustomizationView { wc.close() })
      toolbarEditorWindow = wc
    }
    toolbarEditorWindow?.showWindow(nil)
  }

  @objc func showPresetManager() {
    if presetManagerWindow == nil {
      let win = NSWindow(
        contentRect: NSRect(x: 240, y: 240, width: 480, height: 340),
        styleMask: [.titled, .closable], backing: .buffered, defer: false)
      win.title = "Preset Manager"
      win.isReleasedWhenClosed = false
      win.appearance = NSAppearance(named: .darkAqua)
      let wc = NSWindowController(window: win)
      win.contentView = NSHostingView(rootView: PresetManagerView { wc.close() })
      presetManagerWindow = wc
    }
    presetManagerWindow?.showWindow(nil)
  }

  @objc func migratePresetsCommand() {
    TypeStylePresetStore.shared.loadDefaults()
    store?.status = "Migrated available local presets"
  }

  // MARK: - Step 1033 File Automate, Save for Web, Import Notes/Device, Scripts Browse

  @objc func createDropletDialog() {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "PhotatoDroplet.photatodroplet.json"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      let recipe = DropletRecipe(actionName: "Default Action", outputFormat: "png", jpegQuality: 90)
      try recipe.encoded().write(to: url, options: .atomic)
      store?.status = "Created droplet \(url.lastPathComponent)"
    } catch {
      store?.error = error.localizedDescription
    }
  }

  @objc func conditionalModeChangeDialog() {
    guard let store else { return }
    let popup = NSPopUpButton()
    let targets: [DocumentColorMode] = [.rgb, .grayscale, .cmyk, .lab]
    popup.addItems(withTitles: targets.map(\.title))
    popup.translatesAutoresizingMaskIntoConstraints = false
    popup.widthAnchor.constraint(equalToConstant: 200).isActive = true
    let row = PhotoshopDialogChrome.row(label: "Target Mode:", labelWidth: 96, control: popup)
    let dialog = PhotoshopModalDialog(
      title: "Conditional Mode Change",
      subtitle: "Convert document to target color mode.",
      content: row,
      minWidth: 360
    )
    guard dialog.runModal() == .OK else { return }
    let target = targets[max(0, popup.indexOfSelectedItem)]
    store.conditionalModeChange(ifCurrentIn: Set(DocumentColorMode.allCases), target: target)
  }

  @objc func saveForWebDialog() {
    store?.beginImageExport(layers: false)
  }

  @objc func importNotesDialog() {
    guard let store else { return }
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.plainText, .json]
    panel.allowsMultipleSelection = false
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      let imported = try DocumentNotesIO.decodeNotes(from: Data(contentsOf: url))
      store.documentNotes.append(contentsOf: imported)
      store.viewOverlays.notes = true
      store.status = "Imported \(imported.count) note(s)"
      showNotesPanel()
    } catch {
      store.error = error.localizedDescription
    }
  }

  @objc func importImagesFromDeviceDialog() {
    let alert = NSAlert()
    alert.messageText = "Import Images from Device"
    alert.informativeText = "No tethered scanner or Image Capture device is currently connected. On macOS, connect a camera/scanner via USB or use Continuity Camera; WIA Support is Windows-only."
    alert.addButton(withTitle: "OK")
    _ = alert.runModal()
  }

  @objc func browseScriptsDialog() {
    let panel = NSOpenPanel()
    panel.message = "Select a Photoshop ExtendScript (.jsx / .js) or Action Library (.json) file"
    panel.allowedContentTypes = []
    panel.allowsMultipleSelection = false
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      let ext = url.pathExtension.lowercased()
      if ext == "jsx" || ext == "js" {
        PhotatoScriptHost.runScriptFile(url, controller: controller)
        return
      }
      guard let store else { return }
      let data = try Data(contentsOf: url)
      let file = try ActionLibraryFile.decode(data)
      guard let action = file.actions.first else {
        throw CraftError.invalid("Script file contains no actions.")
      }
      store.performGeometry(label: action.name) { source in
        var edited = source
        try action.apply(to: &edited)
        return .preparedAction(.init(source: source, result: edited, title: action.name))
      }
    } catch {
      store?.error = error.localizedDescription
    }
  }

  func validateWave5Menu(_ item: NSMenuItem) -> Bool? {
    switch item.action {
    case #selector(setDefaultMeasurementScale), #selector(customMeasurementScaleDialog),
      #selector(selectMeasurementDataPointsDialog), #selector(recordMeasurementsCommand),
      #selector(selectAnalysisRulerTool), #selector(selectAnalysisCountTool),
      #selector(placeScaleMarkerDialog), #selector(checkSpellingDialog),
      #selector(conditionalModeChangeDialog), #selector(importNotesDialog):
      return store != nil
    case #selector(saveForWebDialog):
      return store?.canExportImages == true
    case #selector(showPhotatoSettingsTab(_:)), #selector(showPhotatoSearch),
      #selector(showToolbarCustomization), #selector(showPresetManager),
      #selector(migratePresetsCommand), #selector(createDropletDialog),
      #selector(importImagesFromDeviceDialog), #selector(browseScriptsDialog):
      return true
    default:
      return nil
    }
  }
}
