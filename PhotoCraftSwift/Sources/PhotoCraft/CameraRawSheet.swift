import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI
import UniformTypeIdentifiers

struct CameraRawSheet: View {
  @Bindable var store: EditorStore
  private var placement: RawPlacementWorkspace?
  private var filmstrip: RawFilmstripWorkspace?
  private let filmstripPhoto: UUID?
  private let gridInspectorOnly: Bool
  @State private var model = CameraRawWorkspace()
  @State private var group = "Light"
  @State private var drawingUprightGuides = false
  @State private var showUprightGuides = true
  @State private var cropLockedRatio: Double?
  @State private var showingCropRatio = false
  @State private var cropCustomWidth = 4.0
  @State private var cropCustomHeight = 3.0
  @State private var cropStraightening = false
  @State private var rawPreviewViewport = CGSize.zero
  @State private var maskComponentError: String?
  @State private var maskSelection: UUID?
  @State private var componentSelection: UUID?
  @State private var newComponent: (group: UUID, operation: RawMaskOperation)?
  @State private var objectTarget: (group: UUID?, operation: RawMaskOperation)?
  @State private var landscapeTarget: (group: UUID?, operation: RawMaskOperation)?
  @State private var landscapeSelection: Set<RawLandscapeFeature> = []
  @State private var landscapeHover: RawLandscapeFeature?
  @State private var landscapeSeparate = true
  @State private var landscapeOverlay: RawLocalMask?
  @State private var peopleTarget: (group: UUID?, operation: RawMaskOperation)?
  @State private var peopleSelection: Set<RawPeopleFeature> = []
  @State private var peopleChoice: Int?
  @State private var peopleSeparate = false
  @State private var peopleOverlay: RawLocalMask?
  @State private var objectGuideKind = RawObjectMaskGuide.Kind.brush
  @State private var objectDraft: RawBrushMask.Stroke?
  @AppStorage("photato.cameraRaw.objects.brushSize") private var objectBrushSize = 15.0
  private enum GradientTool: Equatable { case linear, radial }
  @State private var gradientTool: GradientTool?
  @AppStorage("photato.cameraRaw.radialFeather") private var radialFeather = 50.0
  @State private var showMaskOverlay = true
  @State private var localMaskOverlay = RawMaskOverlayAppearance()
  @State private var showingMaskOverlayOptions = false

  private var maskPreviewPreferences: CameraRawPreferences? {
    filmstrip?.cameraRawPreferences ?? store.documentController?.cameraRawPreferences
  }

  private var maskOverlaySettings: Binding<RawMaskOverlayAppearance> {
    Binding(get: { maskPreviewPreferences?.maskOverlay ?? localMaskOverlay }, set: { value in
      if let preferences = maskPreviewPreferences { preferences.maskOverlay = value }
      else { localMaskOverlay = value }
    })
  }

  private var maskOverlayAppearance: RawMaskOverlayAppearance { maskOverlaySettings.wrappedValue }
  private var showMaskGuides: Bool { maskOverlayAppearance.guides }
  private var automaticOverlaySelection: RawMaskOverlaySelection? {
    guard group == "Masking", maskOverlayAppearance.automaticToggleOverlay, let mask = selectedMask else { return nil }
    return RawMaskOverlaySelection(mask)
  }
  @State private var showLuminanceMap = false
  @State private var samplingLuminance = false
  private enum ColorSampling: Equatable { case newMask, component(UUID, RawMaskOperation), edit(UUID) }
  @State private var colorSampling: ColorSampling?
  private enum BrushTarget: Hashable {
    case newMask
    case component(UUID, RawMaskOperation)
    case edit(UUID, UUID)
  }
  @State private var brushTarget: BrushTarget?
  @State private var brushDraft: RawBrushMask.Stroke?
  @State private var brushErasing = false
  @State private var brushError: String?
  @AppStorage("photato.cameraRaw.brush.size") private var paintSize = RawBrushTip.paint.size
  @AppStorage("photato.cameraRaw.brush.feather") private var paintFeather = RawBrushTip.paint.feather
  @AppStorage("photato.cameraRaw.brush.flow") private var paintFlow = RawBrushTip.paint.flow
  @AppStorage("photato.cameraRaw.brush.density") private var paintDensity = RawBrushTip.paint.density
  @AppStorage("photato.cameraRaw.eraser.size") private var eraseSize = RawBrushTip.erase.size
  @AppStorage("photato.cameraRaw.eraser.feather") private var eraseFeather = RawBrushTip.erase.feather
  @AppStorage("photato.cameraRaw.eraser.flow") private var eraseFlow = RawBrushTip.erase.flow
  @AppStorage("photato.cameraRaw.brush.autoMask") private var brushAutoMask = false
  @State private var maskName = ""
  @FocusState private var editingMaskName: Bool
  @State private var componentName = ""
  @FocusState private var editingComponentName: Bool
  @State private var band = 0
  @State private var wheel = 0
  @State private var curveChannel = 0
  @State private var importing = false
  @State private var importingLensDepth = false
  @State private var estimatingLensDepth = false
  @State private var lensDepthImportError: String?
  @State private var pickingLensFocus = false
  @State private var visualizingLensDepth = false
  @State private var lensRefinement: CameraRawLensRefinement.Mode?
  @State private var lensDraft: RawBrushMask.Stroke?
  @State private var lensBrush = RawBrushTip(size: 10, feather: 50, flow: 50, density: 100, autoMask: false)
  @State private var exporting = false
  @State private var exportFile: LUTDocument?
  @State private var exportType = Self.xmpType
  @State private var exportName = "Camera Raw.xmp"
  @State private var dngTask: Task<Void, Never>?
  @State private var sourceTask: Task<Void, Never>?
  @State private var imageExportTask: Task<Void, Never>?
  @State private var imageExportPanel: NSSavePanel?
  @State private var imageExportStatus: String?
  @State private var imageExportFormat = DocumentIO.Format.tiff
  @State private var imageExportOptions: [DocumentIO.Format: RasterEncodingOptions] = [:]
  @State private var showingWorkflow = false
  @State private var openModifiers: NSEvent.ModifierFlags = []
  private var savingSource: Bool { sourceTask != nil }
  private var exportingImage: Bool { imageExportTask != nil || imageExportPanel != nil }
  @State private var sourceSaveError: String?
  @State private var clipboardError: String?
  @State private var sidecarAccessPanel: NSOpenPanel?
  private static let xmpType = UTType(filenameExtension: "xmp", conformingTo: .data) ?? .xml
  private static let dngType = UTType("com.adobe.raw-image") ?? .data
  private var defaultOpenAsObject: Bool { filmstrip?.defaultOpenAsObject ?? store.documentController?.cameraRawPreferences.openAsSmartObject ?? false }
  private var groups: [String] {
    let global = ["Light", "Color", "Effects", "Curve", "Color Mixer", "Color Grading", "Detail"]
      + (model.supportsLensBlur ? ["Lens Blur"] : [])
    if model.sensorSettings != nil { return ["Sensor"] + global + (gridInspectorOnly ? ["Geometry"] : ["Crop", "Geometry", "Masking"]) }
    return model.supportsRenderedMasking ? global + ["Masking"] : global
  }
  init(store: EditorStore, workspace: CameraRawWorkspace? = nil, placement: RawPlacementWorkspace? = nil,
    filmstrip: RawFilmstripWorkspace? = nil, filmstripPhoto: UUID? = nil, gridInspectorOnly: Bool = false) {
    self.store = store
    self.placement = placement
    self.filmstrip = filmstrip
    self.filmstripPhoto = filmstripPhoto
    self.gridInspectorOnly = gridInspectorOnly
    _model = State(initialValue: workspace ?? CameraRawWorkspace())
  }

  private func slider(_ editing: Bool, liveExposure: Bool = false) {
    filmstrip?.slider(editing)
    model.slider(editing, liveExposure: liveExposure)
  }
  private func binding(_ key: String) -> Binding<Double> { Binding(get:{ Double(model.settings[key]) },set:{ var value = model.settings; value[key] = Float($0); model.change(value) }) }
  private func control(_ title: String,_ value: Binding<Double>,_ range: ClosedRange<Double>,
    liveExposure: Bool = false) -> some View {
    VStack(alignment:.leading,spacing:3) {
      HStack { Text(title); Spacer(); TextField(title,value:value,format:.number.precision(.fractionLength(0...2))).frame(width:64).textFieldStyle(.roundedBorder) }
      Slider(value: value, in: range, onEditingChanged: { slider($0, liveExposure: liveExposure) })
        .accessibilityLabel(title)
    }.padding(.vertical,3)
  }
  private var loupe: some View {
    VStack(spacing:0) {
      HStack {
        Text(filmstrip?.activeName ?? (model.sensorSettings == nil ? "Camera Raw Filter" : "Camera Raw — Source")).font(.headline)
        Spacer()
        if model.sensorSettings != nil, !gridInspectorOnly {
          Button { group = "Crop"; model.preview = true } label: { Label("Crop", systemImage: "crop") }
            .keyboardShortcut("c", modifiers: [])
        }
        if model.supportsMasking, !gridInspectorOnly {
          Button { group = "Masking"; model.preview = true } label: {
            Label("Masking", systemImage: "circle.dashed")
          }
          .keyboardShortcut("m", modifiers: [])
          .help("Masking (M)")
          Button { beginBrush(.newMask) } label: {
            Label("New Brush Mask", systemImage: "paintbrush.pointed").labelStyle(.iconOnly)
          }
          .keyboardShortcut("k", modifiers: [])
          .help("New Brush Mask (K)")
          .disabled(localMasks.count >= RawLocalMask.maximumCount || model.guideLayout == nil)
        }
        if model.sensorSettings != nil, !gridInspectorOnly, group != "Crop" { rotationButtons }
        if savingSource {
          ProgressView().controlSize(.small).accessibilityLabel("Finishing Camera Raw")
        } else if imageExportTask != nil {
          ProgressView().controlSize(.small).accessibilityLabel("Preparing the developed image")
        } else if model.rendering || model.preparingCropPreview {
          ProgressView().controlSize(.small).accessibilityLabel("Rendering Camera Raw preview")
        }
        if let filmstrip {
          Button("Save Images…", action: filmstrip.chooseExportDestination)
            .help("Develop the selected photos and save TIFF, JPEG, PNG or Photoshop files.")
            .disabled(!filmstrip.canFinish)
        } else if let document = store.initialRawDocument {
          Button("Save Image…") { saveDevelopedImage(from: document) }
            .keyboardShortcut("s", modifiers: .command)
            .help("Save a TIFF, JPEG, PNG or Photoshop file using these Camera Raw settings.")
            .disabled(!model.ready || exportingImage || dngTask != nil || showingWorkflow)
        }
        settingsCommands
      }.padding(12)
      Divider()
      HStack(spacing:0) {
        GeometryReader { geo in
          ScrollView([.horizontal,.vertical]) {
            if group == "Crop", model.preview {
              if let image = model.cropPreview {
                cropPreview(image, in: geo.size)
              } else if let error = model.cropPreviewError {
                Text(error).font(.caption).frame(minWidth: geo.size.width, minHeight: geo.size.height)
              } else {
                ProgressView().accessibilityLabel("Preparing the full crop frame")
                  .frame(minWidth: geo.size.width, minHeight: geo.size.height)
              }
            } else if let image = model.preview ? model.image : model.originalImage {
              let displaySize = rawPreviewSize(image, viewport: geo.size)
              Image(decorative:image,scale:1).resizable().interpolation(.high)
                .frame(width: displaySize.width, height: displaySize.height)
                .overlay {
                  if group == "Masking", model.preview, let layout = model.guideLayout {
                    let combinedOverlay = selectedMask.map {
                      selectedMaskComponent == nil || $0.orderedComponents.count > 1 || $0.primaryOperation != nil || $0.requiresLuminance
                        || $0.requiresColorRange || $0.brush != nil || $0.automatic != nil
                    } ?? false
                    let plane = model.maskLuminance
                    let luminanceMap = showLuminanceMap && selectedMaskComponent?.luminance != nil
                    if peopleTarget != nil {
                      if let overlay = peopleOverlay, showMaskOverlay {
                        RawCompoundMaskOverlay(layout: layout, mask: overlay, luminance: nil, colorPlane: nil,
                          showCoverage: true, photo: image, appearance: maskOverlayAppearance, showLuminanceMap: false)
                      }
                    } else if landscapeTarget != nil, model.landscapeFeatures != nil {
                      if let overlay = landscapeOverlay, showMaskOverlay {
                        RawCompoundMaskOverlay(layout: layout, mask: overlay, luminance: nil, colorPlane: nil,
                          showCoverage: true, photo: image, appearance: maskOverlayAppearance, showLuminanceMap: false)
                      }
                    } else if let draft = brushDraft, let target = activeBrushTarget, showMaskOverlay,
                      let mask = paintedMask(draft, target: target), mask.enabled {
                      RawCompoundMaskOverlay(layout: layout, mask: mask, luminance: plane,
                        colorPlane: model.maskColors,
                        showCoverage: true, photo: image, appearance: maskOverlayAppearance,
                        showLuminanceMap: false, interactive: true)
                    } else if let mask = selectedMask, !mask.orderedComponents.isEmpty,
                      (showMaskOverlay && gradientTool == nil && combinedOverlay && mask.enabled) || luminanceMap {
                      RawCompoundMaskOverlay(layout: layout, mask: mask, luminance: plane,
                        colorPlane: model.maskColors,
                        showCoverage: showMaskOverlay && mask.enabled, photo: image, appearance: maskOverlayAppearance,
                        showLuminanceMap: luminanceMap)
                    }
                    if objectTarget != nil {
                      objectSelectionCanvas(layout)
                    } else if let target = activeBrushTarget {
                      RawBrushMaskCanvas(layout: layout, paint: brushTip(erasing: false), erase: brushTip(erasing: true),
                        erasing: brushErasing, canErase: canEraseBrush, onDraft: { brushDraft = $0 },
                        commit: { commitBrush($0, target: target) }, key: handleBrushShortcut, stop: cancelBrush,
                        showGuides: showMaskGuides)
                        .id(target)
                    } else if let colorSampling {
                      let samples = if case .edit = colorSampling { selectedMaskComponent?.colorRange?.samples ?? [] }
                        else { [] as [RawColorRange.Sample] }
                      RawColorRangeCanvas(layout: layout, samples: samples, change: commitColorSample,
                        cancel: { self.colorSampling = nil })
                    } else if samplingLuminance, let plane, selectedMaskComponent?.luminance != nil {
                      RawLuminanceSampleCanvas(layout: layout, plane: plane, commit: commitLuminanceSample,
                        cancel: { samplingLuminance = false })
                    } else if gradientTool == .radial || (gradientTool == nil && selectedMaskComponent?.radial != nil) {
                      RawRadialMaskCanvas(layout: layout, selection: gradientCanvasSelection,
                        drawing: gradientTool == .radial, showOverlay: showMaskOverlay && (gradientTool != nil || !combinedOverlay),
                        showGuides: showMaskGuides, photo: image, appearance: maskOverlayAppearance,
                        feather: radialFeather, focusCanvas: focusMaskCanvas, commit: commitGradientGeometry)
                        .id(selectedMask?.id)
                    } else if gradientTool == .linear || gradientCanvasSelection != nil {
                      RawLinearMaskCanvas(layout: layout, selection: gradientCanvasSelection,
                        drawing: gradientTool == .linear, showOverlay: showMaskOverlay && (gradientTool != nil || !combinedOverlay),
                        showGuides: showMaskGuides, photo: image, appearance: maskOverlayAppearance,
                        focusCanvas: focusMaskCanvas, commit: commitGradientGeometry)
                        .id(selectedMask?.id)
                    }
                    maskPins(layout)
                  }
                  if group == "Lens Blur", model.preview, let lens = model.lensBlur, let layout = model.guideLayout,
                    pickingLensFocus || visualizingLensDepth || lensRefinement != nil {
                    CameraRawLensDepthPreview(lens: lens, layout: layout, visualizeDepth: visualizingLensDepth,
                      pickingFocus: pickingLensFocus && lensRefinement == nil, focus: model.focusLens)
                    if let mode = lensRefinement {
                      if let lensDraft { CameraRawLensBrushGuide(stroke: lensDraft, layout: layout, mode: mode) }
                      RawBrushMaskCanvas(layout: layout, paint: lensBrush, erase: .erase, erasing: false,
                        canErase: false, onDraft: { lensDraft = $0 },
                        commit: { model.refineLens($0, mode: mode) }, key: lensBrushShortcut,
                        stop: { lensRefinement = nil; lensDraft = nil }, lensRefinement: true)
                    }
                  }
                  if group == "Geometry", model.preview, let layout = model.guideLayout,
                    model.sensorSettings?.geometry?.upright == nil, showUprightGuides || drawingUprightGuides {
                    RawUprightGuideOverlay(layout: layout, guides: model.sensorSettings?.geometry?.guided?.guides ?? [],
                      showGuides: showUprightGuides, editing: drawingUprightGuides && !model.rendering,
                      change: changeUprightGuides)
                  }
                }
                .simultaneousGesture(TapGesture().onEnded {
                  if group == "Masking" { focusMaskCanvas() }
                })
                .frame(minWidth:geo.size.width,minHeight:geo.size.height)
            }
          }.background(Color(white:0.12)).clipped()
        }
        .onGeometryChange(for: CGSize.self, of: \.size) { rawPreviewViewport = $0 }
        Divider()
        adjustmentPanel
      }
      Divider()
      if let error = sourceSaveError ?? clipboardError ?? (model.pastingMasks ? nil : model.automaticMaskError) ?? model.error {
        Text(error).font(.caption).foregroundStyle(.red).padding(6)
      } else if let imageExportStatus {
        Text(imageExportStatus).font(.caption).foregroundStyle(.secondary).padding(6)
      }
      HStack {
        Toggle("Preview",isOn:$model.preview)
        if model.usesReducedPreview {
          Text("Overview preview")
            .foregroundStyle(.secondary).font(.caption)
            .help("Apply processes the layer or Smart Filter stack at full resolution.")
        }
        Button("−") { model.zoom = max(0.25,model.zoom/1.25) }; Text("\(Int(model.zoom*100))% fit").monospacedDigit()
        Button("+") { model.zoom = min(8,model.zoom*1.25) }; Button("Fit") { model.zoom = 1 }
        if let filmstrip {
          Button("Output Settings…") { showingWorkflow = true }
            .popover(isPresented: $showingWorkflow, arrowEdge: .bottom) {
              RawWorkflowControls(output: filmstrip.workflowOutput, width: store.document.width,
                height: store.document.height, onApply: { filmstrip.setWorkflow($0); showingWorkflow = false },
                onCancel: { showingWorkflow = false })
            }
        } else if store.initialRawDocument != nil, let preferences = store.documentController?.cameraRawPreferences {
          Button("Output Settings…") { showingWorkflow = true }
            .help("Choose the color profile, bit depth, resolution and dimensions of the opened document.")
            .popover(isPresented: $showingWorkflow, arrowEdge: .bottom) {
              RawWorkflowControls(output: preferences.workflowOutput, width: store.document.width,
                height: store.document.height, onApply: {
                  preferences.workflowOutput = $0
                  showingWorkflow = false
                }, onCancel: { showingWorkflow = false })
            }
        }
        Spacer()
        Button("Reset") { model.reset() }
        if let filmstrip {
          RawFilmstripFinishControls(workspace: filmstrip, openingEnabled: !importing && !exporting && !showingWorkflow,
            showsSave: false)
        } else {
          Button("Undo") { model.undo() }.disabled(model.undoStates.isEmpty)
          Button("Redo") { model.redo() }.disabled(model.redoStates.isEmpty)
          Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
          openSourceControls
        }
      }.padding(12)
    }
    .background(sourceKeyboardMonitor)
  }

  private var sourceKeyboardMonitor: RawSourceKeyMonitor {
    var monitor = RawSourceKeyMonitor(onMaskingKey: handleMaskingShortcut)
    if filmstrip == nil { monitor.onTurn = performTurn }
    return monitor
  }

  @ViewBuilder private var openSourceControls: some View {
    if let document = store.initialRawDocument {
      if document.localRawSource != nil {
        Button("Done") { finishSource(document, mode: nil) }
          .help("Save these settings to the RAW file or its XMP sidecar and close Camera Raw.")
          .disabled(!model.ready || dngTask != nil || exportingImage)
      }
      let mode = RawOpenShortcuts.mode(for: openModifiers, defaultAsObject: defaultOpenAsObject)
      HStack(spacing: 4) {
        Button(mode.title) {
          let flags = NSApp.currentEvent?.modifierFlags ?? openModifiers
          finishSource(document, mode: RawOpenShortcuts.mode(for: flags, defaultAsObject: defaultOpenAsObject))
        }
          .keyboardShortcut(.defaultAction)
          .help(mode.openHelp)
        Menu {
          Button(RawOpenMode.image.title) { finishSource(document, mode: .image) }
            .keyboardShortcut("o", modifiers: defaultOpenAsObject ? [.command, .shift] : .command)
          Button(RawOpenMode.object.title) { finishSource(document, mode: .object) }
            .keyboardShortcut("o", modifiers: defaultOpenAsObject ? .command : [.command, .shift])
          Button(RawOpenMode.copy.title) { finishSource(document, mode: .copy) }
            .keyboardShortcut("o", modifiers: [.command, .option])
        } label: {
          Image(systemName: "chevron.down")
        }
        .accessibilityLabel("Camera Raw opening options")
        .help("Choose how to open this RAW image.")
        .fixedSize()
      }
      .disabled(!model.ready || dngTask != nil || exportingImage)
      .background(RawSourceKeyMonitor(onFlags: { openModifiers = $0 }, onOpen: { flags in
        let selected = RawOpenShortcuts.mode(for: flags, defaultAsObject: defaultOpenAsObject)
        finishSource(document, mode: selected)
      }, onSave: {
        saveDevelopedImage(from: document)
      }))
    } else {
      Button(store.initialRenderedCameraRawDocument == nil ? "OK" : "Open", action: commit)
        .keyboardShortcut(.defaultAction).disabled(!model.ready)
    }
  }

  private var settingsCommands: some View {
    HStack {
      if filmstrip == nil {
        RawSettingsClipboardControl(groups: model.clipboardGroups, enabled: model.ready && !exportingImage,
          hasLensBlur: model.lensBlur != nil, capture: model.copySettings, apply: { try model.pasteSettings($0, maskMode: $1) }, requiresMaskDecision: model.hasMaskPasteConflict,
          showError: { clipboardError = $0 })
      }
      if model.pastingMasks {
        ProgressView().controlSize(.small).accessibilityLabel("Synchronizing Camera Raw settings")
        Button("Cancel Synchronization", action: model.cancelAutomaticMask)
      }
      Button("Load Settings…") { importing = true }
        .help("Load Camera Raw XMP or Photato JSON settings.")
        .disabled(exportingImage)
      Menu("Save Settings") {
        Button("Camera Raw XMP…") { exportSettings(xmp: true) }
          .help("Share supported adjustments with Adobe Camera Raw.")
        if model.supportsRenderedMasking {
          Button("Adobe Camera Raw Mask Preset…") { exportSettings(xmp: true, portableDetectorRecipes: true) }
            .help("Save supported masks as editable recipes that Adobe can recalculate on another photo.")
        }
        Button("Photato JSON…") { exportSettings(xmp: false) }
          .help("Save all Photato Camera Raw settings.")
        if model.dngSource != nil {
          Divider()
          Button("DNG Copy…", action: exportDNG)
            .help("Save a copy of the RAW sensor data with embedded Camera Raw settings.")
        }
      }.disabled(dngTask != nil || exportingImage)
    }
  }

  private var adjustmentPanel: some View {
    VStack(spacing: 10) {
      if gridInspectorOnly {
        settingsCommands.controlSize(.small)
        if let error = sourceSaveError ?? clipboardError ?? model.error {
          Text(error).font(.caption).foregroundStyle(.red)
        }
      }
      histogram.frame(height:90).background(Color(white:0.1)).clipShape(RoundedRectangle(cornerRadius:5))
      Picker("Adjustments",selection:$group) { ForEach(groups,id:\.self) { Text($0) } }.labelsHidden()
      ScrollView { controls.padding(.trailing,5) }
    }
    .padding(14)
    .frame(width: 310)
  }

  var body: some View {
    Group {
      if gridInspectorOnly { adjustmentPanel }
      else { loupe }
    }
    .disabled(savingSource)
    .interactiveDismissDisabled(savingSource)
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
      openModifiers = NSEvent.modifierFlags
    }
    .frame(width: filmstrip == nil ? min(1180, (NSScreen.main?.visibleFrame.width ?? 1280) - 80) : nil,
      height: filmstrip == nil ? min(780, (NSScreen.main?.visibleFrame.height ?? 900) - 100) : nil)
    .task {
      guard let draft = store.filterDraft else { return }
      model.onChange = { store.filterDraft?.filter.cameraRaw = $0 }
      model.onSensorChange = { value in
        store.filterDraft?.rawDevelopment = value
        if let filmstripPhoto { filmstrip?.apply(value, to: filmstripPhoto) }
      }
      if let filmstrip, let filmstripPhoto {
        model.onThumbnail = { image, settings in
          filmstrip.updateThumbnail(image, settings: settings, photoID: filmstripPhoto)
        }
      }
      if draft.rawDevelopment != nil { group = "Sensor" }
      await model.prepare(document: store.document, draft: draft,
        retainRawOutput: store.initialRawDocument != nil || filmstrip != nil)
    }
    .onChange(of: model.landscapeFeatures) { previous, current in
      if previous != nil, current == nil {
        landscapeTarget = nil
        landscapeSelection = []
        landscapeHover = nil
        landscapeOverlay = nil
      }
    }
    .onChange(of: model.peopleChoices?.map(\.id)) { old, new in
      if old != nil, new == nil { clearPeopleSelection() }
    }
    .onChange(of: automaticOverlaySelection, initial: true) { _, selection in
      if let selection { showMaskOverlay = selection.showsCoverage }
    }
    .onChange(of: group) { _, selected in
      if selected != "Lens Blur" {
        pickingLensFocus = false
        lensRefinement = nil
        lensDraft = nil
      }
      if selected != "Masking", peopleTarget != nil { cancelPeople() }
      if selected != "Masking", landscapeTarget != nil { cancelLandscape() }
      if selected != "Masking" { model.cancelAutomaticMask() }
      if selected != "Masking" { cancelBrush() }
      cropStraightening = false
      model.showCropEditor(selected == "Crop")
      filmstrip?.editingLocalMask = selected == "Masking"
      if selected != "Masking" { cancelGradient() }
    }
    .onChange(of: filmstrip?.activeSettings) { _, current in
      if filmstrip?.activeID == filmstripPhoto, let current {
        if peopleTarget != nil, current != model.sensorSettings { cancelPeople() }
        model.changeSensor(current, remember: false)
      }
    }
    .onDisappear {
      filmstrip?.editingLocalMask = false
      imageExportTask?.cancel()
      imageExportTask = nil
      imageExportPanel?.cancel(nil)
      imageExportPanel = nil
      sourceTask?.cancel()
      sourceTask = nil
      dngTask?.cancel()
      dngTask = nil
      sidecarAccessPanel?.cancel(nil)
      sidecarAccessPanel = nil
      model.close()
    }
    .fileImporter(isPresented: $importingLensDepth, allowedContentTypes: CameraRawLensDepthPicker.imageTypes) { result in
      do { model.importLensDepth(from: try result.get(), estimate: false) }
      catch { lensDepthImportError = error.localizedDescription }
    }
    .fileImporter(isPresented: $estimatingLensDepth, allowedContentTypes: CameraRawLensDepthPicker.modelTypes) { result in
      do { model.importLensDepth(from: try result.get(), estimate: true) }
      catch { lensDepthImportError = error.localizedDescription }
    }
    .fileImporter(isPresented: $importing, allowedContentTypes: [Self.xmpType, .json, .data]) { result in
      do {
        let url = try result.get()
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let xmp = url.pathExtension.lowercased() == "xmp"
        let limit = xmp ? CameraRawXMP.maximumBytes : RawDevelopment.maximumSettingsJSONBytes
        let data = try file.read(upToCount: limit + 1) ?? Data()
        try model.loadSettings(data, xmp: xmp)
      } catch { model.error = error.localizedDescription }
    }
    .fileExporter(isPresented: $exporting, document: exportFile,
      contentType: exportType, defaultFilename: exportName) {
      if case .failure(let error) = $0 { model.error = error.localizedDescription }
    }
  }
  private func cancel() {
    if let filmstrip { filmstrip.close(); return }
    if let placement { placement.cancel(); return }
    let sourceDocument = store.initialRawDocument ?? store.initialRenderedCameraRawDocument
    store.initialRawDocument = nil
    store.initialRenderedCameraRawDocument = nil
    model.close()
    store.cancelFilter()
    sourceDocument?.close()
  }

  private func commit() {
    guard model.ready else { return }
    if let placement { placement.run(); return }
    store.initialRawDocument = nil
    store.initialRenderedCameraRawDocument = nil
    store.filterDraft?.filter.cameraRaw = model.settings
    store.filterDraft?.rawDevelopment = model.sensorSettings
    let sensor = model.sensorRaster
    model.close()
    store.commitFilter(reusingRawSensor: sensor)
  }

  private func finishSource(_ document: CraftNSDocument, mode: RawOpenMode?, authorizedFolder: URL? = nil) {
    guard !savingSource, !exportingImage, !showingWorkflow, sidecarAccessPanel == nil, dngTask == nil,
      store.initialRawDocument === document, let layerID = store.filterDraft?.id,
      let settings = model.sensorSettings, model.canOpen(in: store.document),
      let output = model.developedRawPreview else { return }
    sourceSaveError = nil
    let workflow = store.documentController?.cameraRawPreferences.workflowOutput ?? .init()
    sourceTask = Task {
      defer { sourceTask = nil }
      do {
        if let mode {
          try await document.finishRawOpen(mode, from: output, layerID: layerID, workflow: workflow,
            authorizedFolder: authorizedFolder)
        } else {
          try await document.saveRawSourceSettings(layerID: layerID, settings: settings,
            authorizedFolder: authorizedFolder)
          guard store.initialRawDocument === document else { return }
          store.initialRawDocument = nil
          store.cancelFilter()
          document.close()
        }
      } catch RawDNGSource.SaveError.sidecarAccessNeeded where authorizedFolder == nil {
        sourceSaveError = RawDNGSource.SaveError.sidecarAccessNeeded.localizedDescription
        if let source = document.localRawSource?.original {
          requestSourceFolderAccess(source, document: document, mode: mode)
        }
      } catch is CancellationError {
      } catch {
        sourceSaveError = error.localizedDescription
      }
    }
  }

  private func requestSourceFolderAccess(_ source: RawSettingsSource, document: CraftNSDocument, mode: RawOpenMode?) {
    let panel = NSOpenPanel()
    let folder = source.url.deletingLastPathComponent()
    panel.title = "Allow Access to the Source Folder"
    if source.savesInsideDNG, let sidecar = source.sidecarURL {
      panel.message = "Select \(folder.lastPathComponent) so Photato can retire \(sidecar.lastPathComponent) after embedding its settings in the DNG."
    } else {
      panel.message = "Select \(folder.lastPathComponent) so Photato can save the XMP sidecar beside \(source.url.lastPathComponent)."
    }
    panel.prompt = "Allow Access"
    panel.directoryURL = folder
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.canCreateDirectories = false
    panel.allowsMultipleSelection = false
    panel.resolvesAliases = false
    sidecarAccessPanel = panel
    let completion: (NSApplication.ModalResponse) -> Void = { response in
      sidecarAccessPanel = nil
      guard response == .OK, let selected = panel.url, store.initialRawDocument === document else { return }
      finishSource(document, mode: mode, authorizedFolder: selected)
    }
    if let window = document.windowForSheet?.attachedSheet {
      panel.beginSheetModal(for: window, completionHandler: completion)
    } else {
      panel.begin(completionHandler: completion)
    }
  }

  private func saveDevelopedImage(from document: CraftNSDocument) {
    guard !exportingImage, !savingSource, dngTask == nil, !showingWorkflow,
      store.initialRawDocument === document, model.canOpen(in: store.document),
      let developed = model.developedRawPreview else { return }
    let workflow = document.ownerController?.cameraRawPreferences.workflowOutput ?? .init()
    let original = document.importedSourceURL
    imageExportStatus = nil
    sourceSaveError = nil
    imageExportTask = Task {
      defer { imageExportTask = nil }
      let worker = Task.detached(priority: .userInitiated) {
        try RawOpenMode.copy.output(from: developed, workflow: workflow)
      }
      do {
        let output = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
        try Task.checkCancellation()
        guard store.initialRawDocument === document else { return }
        showDevelopedImageSavePanel(output, document: document, original: original)
      } catch is CancellationError {
      } catch { sourceSaveError = error.localizedDescription }
    }
  }

  private func showDevelopedImageSavePanel(_ output: CraftDocument, document: CraftNSDocument, original: URL?) {
    let panel = NSSavePanel()
    panel.title = "Save Developed Image"
    panel.nameFieldStringValue = output.name + "." + imageExportFormat.rawValue
    panel.directoryURL = original?.deletingLastPathComponent()
    panel.canCreateDirectories = true
    let accessory = DocumentCopyAccessory(panel: panel, initial: imageExportFormat,
      availableFormats: [.tiff, .jpeg, .png, .psd], initialOptions: imageExportOptions,
      depth: output.depth, mode: output.colorMode, documentIsUntagged: output.profileIsUntagged == true,
      width: output.width, height: output.height)
    panel.accessoryView = accessory.view
    imageExportPanel = panel
    let completion: (NSApplication.ModalResponse) -> Void = { response in
      imageExportPanel = nil
      guard response == .OK, let destination = panel.url, store.initialRawDocument === document else { return }
      let format = accessory.format
      let options = accessory.encodingOptions
      imageExportTask = Task {
        defer { imageExportTask = nil }
        let worker = Task.detached(priority: .userInitiated) {
          let access = destination.startAccessingSecurityScopedResource()
          defer { if access { destination.stopAccessingSecurityScopedResource() } }
          guard destination.standardizedFileURL.resolvingSymlinksInPath() != original else {
            throw CraftError.invalid("Choose a different destination to keep the original Camera Raw file.")
          }
          let file = try DocumentIO.prepareOutput(output, format: format, persistence: false, options: options)
          try file.write(to: destination)
        }
        do {
          try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
          try Task.checkCancellation()
          guard store.initialRawDocument === document else { return }
          imageExportFormat = format
          imageExportOptions[format] = options
          imageExportStatus = "Saved " + destination.lastPathComponent
        } catch is CancellationError {
        } catch { sourceSaveError = error.localizedDescription }
      }
    }
    if let parent = document.windowForSheet?.attachedSheet {
      panel.beginSheetModal(for: parent, completionHandler: completion)
    } else {
      panel.begin(completionHandler: completion)
    }
  }

  private func exportSettings(xmp: Bool, portableDetectorRecipes: Bool = false) {
    do {
      exportFile = LUTDocument(data: try model.settingsData(xmp: xmp, portableDetectorRecipes: portableDetectorRecipes))
      exportType = xmp ? Self.xmpType : .json
      exportName = xmp ? (portableDetectorRecipes ? "Camera Raw Mask Preset.xmp" : "Camera Raw.xmp") : "Camera Raw.photatoraw"
      exporting = true
    } catch { model.error = error.localizedDescription }
  }
  private func exportDNG() {
    guard dngTask == nil, let object = model.dngSource, let settings = model.sensorSettings else { return }
    dngTask = Task {
      defer { dngTask = nil }
      let worker = Task.detached(priority: .userInitiated) {
        try RawSourceIO.dngWithSettings(object.data, settings: settings)
      }
      do {
        let data = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
        try Task.checkCancellation()
        exportFile = LUTDocument(data: data)
        exportType = Self.dngType
        exportName = (object.fileName as NSString).deletingPathExtension + " Settings.dng"
        exporting = true
      } catch is CancellationError {
      } catch {
        model.error = error.localizedDescription
      }
    }
  }

  private var histogram: some View {
    Canvas { context,size in
      for channel in 0..<3 {
        var path = Path(); path.move(to:CGPoint(x:0,y:size.height))
        for i in 0..<256 { path.addLine(to:CGPoint(x:Double(i)/255*size.width,y:(1-Double(model.histogram[channel][i]))*size.height)) }
        path.addLine(to:CGPoint(x:size.width,y:size.height)); path.closeSubpath()
        context.fill(path,with:.color([Color.red,.green,.blue][channel].opacity(0.45)))
      }
    }.accessibilityLabel("RGB histogram")
  }
  @ViewBuilder private var controls: some View {
    VStack(alignment:.leading,spacing:8) {
      ForEach(CameraRawSettings.controls.filter { $0.group == group }) { c in
        control(c.title, binding(c.key), Double(c.minimum)...Double(c.maximum), liveExposure: c.key == "exposure")
      }
      if group == "Sensor" { sensorControls }
      if group == "Geometry" { geometryControls }
      if group == "Crop" { cropControls }
      if group == "Masking" { maskControls }
      if group == "Lens Blur" { lensBlurControls }
      if group == "Effects" {
        Picker("Vignette style",selection:Binding(get:{ model.settings.vignetteStyle },set:{ var v = model.settings; v.vignetteStyle = $0; model.change(v) })) {
          Text("Highlight Priority").tag("highlightPriority"); Text("Color Priority").tag("colorPriority"); Text("Paint Overlay").tag("paintOverlay")
        }
      }
      if group == "Color Mixer" { mixer }
      if group == "Color Grading" { grading }
      if group == "Curve" { curves }
      if group == "Detail" {
        Divider().padding(.vertical, 4)
        Text("On-Device RAW Enhance & Open Profiles").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        Button("Enhance: RAW AI Denoise + 2x Super-Res -> Linear DNG…") {
          let draft = ImageExportDraft(store.document, settings: .init())
          store.exportLinearDNG(draft, enhance2x: true)
        }
        Button("Load .dcp Camera Profile or .lcp / Lensfun Optics…") {
          let panel = NSOpenPanel()
          panel.title = "Load Camera (.dcp) or Lens (.lcp / .xml) Profile"
          panel.canChooseFiles = true
          panel.canChooseDirectories = false
          if panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) {
            let ext = url.pathExtension.lowercased()
            if ext == "dcp", let prof = try? DNGCameraProfile.parseDCP(data) {
              store.status = "Loaded DNG Camera Profile: \(prof.name)"
            } else if let xml = String(data: data, encoding: .utf8),
              let lp = OpenLensOpticsProfile.parseLCP(xml) ?? OpenLensOpticsProfile.parseLensfun(xml) {
              store.status = "Loaded Lens Optics Profile: \(lp.lensName)"
            } else {
              model.error = "Could not parse \(url.lastPathComponent) as a valid .dcp, .lcp, or Lensfun XML profile."
            }
          }
        }
        Button(OpenRawEcosystemManager.installedLensfunXMLCount > 0
          ? "Update Open Lensfun Optics Database (\(OpenRawEcosystemManager.installedLensfunXMLCount) packs)"
          : "Download Open Lensfun Optics Database…") {
          store.status = "Downloading Open Lensfun optics database…"
          Task {
            do {
              let count = try await OpenRawEcosystemManager.downloadAndInstallLensfunDatabase { _ in }
              await MainActor.run {
                store.status = "Installed \(count) Open Lensfun optics XML databases (shared with Russet)."
              }
            } catch {
              await MainActor.run {
                model.error = "Lensfun download failed: \(error.localizedDescription)"
              }
            }
          }
        }
      }
    }
  }
  private var lensBlurControls: some View {
    VStack(alignment: .leading, spacing: 8) {
      if model.hasImportedDeviceDepth, model.lensBlur?.depth.source != .embedded {
        Button("Use Device Depth") {
          lensDepthImportError = nil
          model.useImportedDeviceDepth()
        }.disabled(!model.ready)
      }
      Button("Load Device Depth…") { lensDepthImportError = nil; importingLensDepth = true }
        .disabled(!model.ready)
      if CameraRawDepthIO.supportsLocalEstimation {
        Button(CameraRawDepthAPI.configuredModel == nil ? "Estimate Depth with Core ML…" : "Estimate Depth") {
          lensDepthImportError = nil
          if let url = CameraRawDepthAPI.configuredModel { model.importLensDepth(from: url, estimate: true) }
          else { estimatingLensDepth = true }
        }.disabled(!model.ready)
        Link("Download Apple’s Depth Anything model", destination: CameraRawLensDepthPicker.modelGuide)
      }
      if model.preparingLensDepth {
        ProgressView(model.findingLensSubject ? "Finding Subject" : "Preparing Depth")
        Button(model.findingLensSubject ? "Cancel Subject Focus" : "Cancel Depth Preparation") { model.cancelLensDepth() }
      }
      if let error = lensDepthImportError ?? model.lensDepthError {
        Text(error).foregroundStyle(.secondary).textSelection(.enabled)
      }
      if let lens = model.lensBlur {
        Text(lens.depth.source == .embedded ? "Device Depth" : "Estimated Depth").font(.subheadline)
        control("Blur Amount", lensControl(\.amount), 0...100)
        control("Near Focus", lensControl(\.nearFocus, percent: true), 0...100)
        control("Far Focus", lensControl(\.farFocus, percent: true), 0...100)
        Picker("Bokeh", selection: Binding(get: { model.lensBlur?.bokeh ?? .circle }, set: { shape in
          guard var current = model.lensBlur else { return }
          current.bokeh = shape
          model.changeLensBlur(current)
        })) {
          ForEach(CameraRawLensBlurSettings.Bokeh.allCases, id: \.self) { shape in
            Text(shape == .fiveBlade ? "5-Blade" : shape.rawValue.capitalized).tag(shape)
          }
        }
        control("Cat Eye", lensControl(\.catEye), 0...100)
        control("Bokeh Boost", lensControl(\.highlightBoost), 0...100)
        Button("Subject Focus") {
          pickingLensFocus = false
          lensRefinement = nil
          model.focusLensSubject(using: store.foregroundDetector)
        }
        .disabled(!model.ready || !model.preview)
        .help("Find the prominent subject and set its focus range on this Mac.")
        Toggle("Point or Area Focus", isOn: $pickingLensFocus)
          .disabled(!model.preview || model.guideLayout == nil)
          .onChange(of: pickingLensFocus) { _, active in
            if active { lensRefinement = nil; lensDraft = nil }
          }
        if pickingLensFocus, model.preview {
          Text("Click the photo to choose a focus point, or drag to select an area.")
            .font(.caption).foregroundStyle(.secondary)
        }
        Toggle("Visualize Depth", isOn: $visualizingLensDepth).disabled(!model.preview)
        Picker("Refine", selection: $lensRefinement) {
          Text("Off").tag(nil as CameraRawLensRefinement.Mode?)
          Text("Focus").tag(CameraRawLensRefinement.Mode?.some(.focus))
          Text("Blur").tag(CameraRawLensRefinement.Mode?.some(.blur))
        }
        .pickerStyle(.segmented)
        .disabled(!model.preview || model.preparingLensDepth)
        .onChange(of: lensRefinement) { _, mode in
          lensDraft = nil
          if mode != nil { pickingLensFocus = false }
        }
        if lensRefinement != nil {
          control("Brush Amount", $lensBrush.density, 0...100)
          control("Brush Size", $lensBrush.size, 1...100)
          control("Feather", $lensBrush.feather, 0...100)
          control("Flow", $lensBrush.flow, 0...100)
          Toggle("Auto Mask", isOn: $lensBrush.autoMask)
        }
        if lens.refinements?.isEmpty == false {
          Button("Reset Refinements", action: model.clearLensRefinements)
        }
        Button("Clear Lens Blur", role: .destructive) {
          pickingLensFocus = false
          visualizingLensDepth = false
          lensRefinement = nil
          lensDraft = nil
          model.changeLensBlur(nil)
        }
      }
    }
  }

  private func lensBrushShortcut(_ event: NSEvent) -> Bool {
    guard let key = event.charactersIgnoringModifiers, key == "[" || key == "]",
      event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
    let direction = key == "[" ? -1.0 : 1.0
    if event.modifierFlags.contains(.shift) {
      lensBrush.feather = min(100, max(0, lensBrush.feather + direction * 25))
    } else {
      lensBrush.size = min(100, max(1, lensBrush.size + direction * 5))
    }
    return true
  }

  private func lensControl(_ path: WritableKeyPath<CameraRawLensBlurSettings, Float>, percent: Bool = false) -> Binding<Double> {
    let scale: Float = percent ? 100 : 1
    return Binding(get: { Double((model.lensBlur?[keyPath: path] ?? 0) * scale) }, set: { amount in
      guard var current = model.lensBlur else { return }
      let value = Float(amount) / scale
      let allowed: ClosedRange<Float> = path == \.nearFocus ? 0...current.farFocus
        : path == \.farFocus ? current.nearFocus...1 : 0...100
      current[keyPath: path] = min(allowed.upperBound, max(allowed.lowerBound, value))
      model.changeLensBlur(current)
    })
  }

  private var localMasks: [RawLinearMask] { model.maskRecipe.localMasks ?? [] }

  private var selectedMask: RawLinearMask? {
    guard gradientTool == nil, brushTarget != .newMask else { return nil }
    return localMasks.first { $0.id == maskSelection } ?? localMasks.last
  }

  private var selectedMaskComponent: RawMaskComponent? {
    selectedMask?.orderedComponents.first { $0.id == componentSelection }
  }

  private var gradientCanvasSelection: RawLocalMask? {
    guard gradientTool == nil, let mask = selectedMask, let gradient = selectedMaskComponent,
      gradient.luminance == nil, gradient.colorRange == nil, gradient.brush == nil, gradient.automatic == nil else { return nil }
    return RawLocalMask(id: gradient.id, gradientID: gradient.id, name: mask.name, gradientName: gradient.name,
      full: gradient.full, zero: gradient.zero, inverted: gradient.inverted,
      enabled: mask.enabled && gradient.enabled, radial: gradient.radial)
  }

  @ViewBuilder private var maskControls: some View {
    if let target = peopleTarget {
      RawPeopleMaskPanel(choices: model.peopleChoices ?? [], options: model.peopleOptions, selected: peopleChoice,
        busy: !model.ready, refining: target.group != nil, error: model.automaticMaskError,
        features: $peopleSelection, separateMasks: $peopleSeparate, choose: choosePerson,
        preview: previewPeople, cancel: cancelPeople, create: createPeopleMask)
    } else if let features = model.landscapeFeatures, landscapeTarget != nil {
      VStack(alignment: .leading, spacing: 9) {
        landscapeOptions(features)
        if model.automaticMaskRegion == .landscape {
          HStack {
            ProgressView().controlSize(.small)
            Text("Preparing the Landscape mask…").font(.caption)
            Button("Cancel", action: cancelLandscape)
          }
        }
        if let error = model.automaticMaskError { Text(error).font(.caption).foregroundStyle(.red) }
      }
    } else {
      standardMaskControls
    }
  }

  private var standardMaskControls: some View {
    VStack(alignment: .leading, spacing: 9) {
      if model.supportsMasking {
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 5) { automaticMaskButtons }
          VStack(alignment: .leading, spacing: 5) { automaticMaskButtons }
        }
        .disabled(localMasks.count >= RawLocalMask.maximumCount || model.guideLayout == nil || !model.ready)
      }
      if objectTarget != nil {
        Picker("Object Selection", selection: $objectGuideKind) {
          Text("Brush").tag(RawObjectMaskGuide.Kind.brush)
          Text("Rectangle Select").tag(RawObjectMaskGuide.Kind.rectangle)
        }
        if objectGuideKind == .brush { control("Size", $objectBrushSize, 1...100) }
        Button("Cancel Object Selection", action: cancelObjectSelection)
      }
      if let region = model.automaticMaskRegion {
        HStack(spacing: 8) {
          ProgressView().controlSize(.small)
          Text("Detecting \(region.rawValue)…").font(.caption)
          Button("Cancel Detection") {
            if region == .landscape { cancelLandscape() } else { model.cancelAutomaticMask() }
          }
        }
      }
      if let error = model.automaticMaskError { Text(error).font(.caption).foregroundStyle(.red) }
      HStack(spacing: 5) {
        Button("New Brush", systemImage: "paintbrush.pointed") { beginBrush(.newMask) }
          .help("Draw a new Brush mask (K).")
          .disabled(localMasks.count >= RawLocalMask.maximumCount || model.guideLayout == nil)
        if let mask = selectedMask {
          Button("Add Brush") { beginBrush(.component(mask.id, .add)) }
            .keyboardShortcut("k", modifiers: .shift)
            .help("Add a Brush component to the selected mask (Shift-K).")
            .disabled(model.guideLayout == nil)
        }
      }
      if let brushError { Text(brushError).font(.caption).foregroundStyle(.red) }
      if activeBrushTarget != nil { brushControls }
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 5) { gradientButtons }
        VStack(alignment: .leading, spacing: 5) { gradientButtons }
      }
      .disabled(localMasks.count >= RawLocalMask.maximumCount || model.guideLayout == nil)
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 5) { rangeButtons }
        VStack(alignment: .leading, spacing: 5) { rangeButtons }
      }
      .disabled(localMasks.count >= RawLocalMask.maximumCount || model.guideLayout == nil)
      if colorSampling != nil {
        Text("Click or drag to sample. Shift adds a sample. Option removes a sample.")
          .font(.caption).foregroundStyle(.secondary)
        Button("Stop Sampling") { colorSampling = nil }
      }
      if let gradientTool {
        Text(gradientTool == .radial ? "Drag from the center outward." : "Drag from full effect to no effect.")
          .font(.caption).foregroundStyle(.secondary)
        Button("Cancel Gradient", action: cancelGradient)
      }
      if !localMasks.isEmpty, let mask = selectedMask {
        Picker("Mask", selection: Binding(get: { selectedMask?.id }, set: {
          if let id = $0 { selectMask(id) }
        })) {
          ForEach(localMasks) { Text($0.name).tag(Optional($0.id)) }
        }
        TextField("Mask Name", text: $maskName)
          .textFieldStyle(.roundedBorder)
          .focused($editingMaskName)
          .onSubmit { renameMask(mask.id) }
          .onChange(of: editingMaskName) { _, editing in
            if !editing { renameMask(mask.id) }
          }
          .onChange(of: mask.id, initial: true) { _, _ in maskName = mask.name }
          .onChange(of: mask.name) { _, name in maskName = name }
        Menu("Mask Actions", systemImage: "ellipsis.circle") {
          Button("Invert Mask") { editMaskGroup(.invert) }
            .help("Invert the whole mask group (Option-X).")
            .disabled(!mask.canInvertGroup)
          Button("Duplicate Mask") { editMaskGroup(.duplicate) }
            .disabled(localMasks.count >= RawLocalMask.maximumCount)
          Button("Duplicate and Invert Mask") { editMaskGroup(.duplicateAndInvert) }
            .disabled(!mask.canInvertGroup || localMasks.count >= RawLocalMask.maximumCount)
          Divider()
          Button("Delete Mask", role: .destructive, action: deleteMask)
        }
        .disabled(!model.ready)
        maskOverlayControls
        Toggle("Enable Mask", isOn: Binding(get: { selectedMask?.enabled == true }, set: { value in
          updateMask { $0.enabled = value }
        }))
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 5) { componentMenus(for: mask) }
          VStack(alignment: .leading, spacing: 5) { componentMenus(for: mask) }
        }
        .controlSize(.small)
        .disabled(model.guideLayout == nil)
        if mask.orderedComponents.isEmpty {
          Text("This mask has no components.").font(.caption).foregroundStyle(.secondary)
        } else {
          Picker("Component", selection: Binding(get: { selectedMaskComponent?.id }, set: {
            selectMask(mask.id, component: $0)
          })) {
            Text("Entire Mask").tag(nil as UUID?)
            ForEach(mask.orderedComponents) { component in
              Text(component.name).tag(Optional(component.id))
            }
          }
        }
        ForEach(selectedMaskComponent.map { [$0] } ?? mask.orderedComponents) { part in
          if let automatic = part.automatic, automatic.unavailableCoverage == true {
            Label("No matching \(automatic.componentTitle) in this photo", systemImage: "exclamationmark.triangle")
              .font(.caption).foregroundStyle(.secondary)
          }
        }
        if let gradient = selectedMaskComponent {
          TextField("Component Name", text: $componentName)
            .textFieldStyle(.roundedBorder)
            .focused($editingComponentName)
            .onSubmit { renameComponent(gradient.id) }
            .onChange(of: editingComponentName) { _, editing in
              if !editing { renameComponent(gradient.id) }
            }
            .onChange(of: gradient.id, initial: true) { _, _ in componentName = gradient.name }
            .onChange(of: gradient.name) { _, name in componentName = name }
          Picker("Operation", selection: Binding(get: { selectedMaskComponent?.operation ?? .add }, set: { operation in
            updateComponent { $0.operation = operation }
          })) {
            ForEach(RawMaskOperation.allCases, id: \.self) { operation in
              Text(operation.rawValue.capitalized).tag(operation)
            }
          }
          Toggle("Enable Component", isOn: Binding(get: { selectedMaskComponent?.enabled == true }, set: { enabled in
            updateComponent { $0.enabled = enabled }
          }))
          Menu("Component Actions") {
            Button("Duplicate Component", action: duplicateMaskComponent)
            if mask.orderedComponents.count > 1 {
              Divider()
              Button("Move Earlier") { moveComponent(-1) }
                .disabled(mask.orderedComponents.first?.id == gradient.id)
              Button("Move Later") { moveComponent(1) }
                .disabled(mask.orderedComponents.last?.id == gradient.id)
            }
            Divider()
            Button("Delete Component", role: .destructive) { deleteComponent() }
          }
          .disabled(!model.ready)
          if let maskComponentError {
            Text(maskComponentError).font(.caption).foregroundStyle(.red)
          }
          let invertTitle = if let automatic = gradient.automatic { "Invert \(automatic.componentTitle)" }
            else if gradient.brush != nil { "Invert Brush" }
            else if gradient.luminance != nil || gradient.colorRange != nil { "Invert Range" }
            else { "Invert Gradient" }
          Toggle(invertTitle, isOn: Binding(get: {
            selectedMaskComponent?.inverted == true
          }, set: { inverted in
            updateComponent { $0.inverted = inverted }
          })).help("Invert the selected mask component (X).")
          if gradient.brush != nil, activeBrushTarget == nil {
            Button("Edit Brush", systemImage: "paintbrush.pointed") { beginBrush(.edit(mask.id, gradient.id)) }
              .help("Add or erase strokes in this Brush component.")
          } else if let range = gradient.colorRange {
            colorControls(range, component: gradient.id)
          } else if let range = gradient.luminance {
            luminanceControls(range)
          } else if let radial = gradient.radial {
            control("Feather", Binding(get: { selectedMaskComponent?.radial?.feather ?? radial.feather }, set: { feather in
              radialFeather = feather
              updateComponent { $0.radial?.feather = feather }
            }), 0...100)
          }
        }
        control("Amount", Binding(get: { Double(selectedMask?.amount ?? 1) * 100 }, set: { amount in
          updateMask { $0.amount = Float(amount / 100) }
        }), 0...200)
        ForEach(RawLinearMask.Adjustment.allCases, id: \.self) { field in
          control(field.title, Binding(get: { Double(selectedMask?[field] ?? 0) }, set: { value in
            updateMask { $0[field] = Float(value) }
          }), Double(field.range.lowerBound)...Double(field.range.upperBound))
        }
        Button("Reset Mask Adjustments") { updateMask { $0.adjustments = [:] } }
          .keyboardShortcut("r", modifiers: [.command, .option])
          .disabled(mask.adjustments.isEmpty)
      }
    }
  }

  private var maskOverlayControls: some View {
    HStack {
      Toggle(maskOverlayAppearance.automaticToggleOverlay ? "Show Overlay (auto)" : "Show Overlay",
        isOn: $showMaskOverlay)
        .help("Show or hide the mask coverage (Y).")
      Spacer()
      Button {
        showingMaskOverlayOptions.toggle()
      } label: {
        Label("Mask Overlay Options", systemImage: "slider.horizontal.3")
          .labelStyle(.iconOnly)
      }
      .help("Change how the selected mask appears on the preview.")
      .popover(isPresented: $showingMaskOverlayOptions, arrowEdge: .trailing) {
        VStack(alignment: .leading, spacing: 10) {
          Picker("Overlay Mode", selection: maskOverlaySettings.mode) {
            ForEach(RawMaskOverlayMode.allCases, id: \.self) { mode in Text(mode.title).tag(mode) }
          }
          ColorPicker("Overlay Color", selection: Binding(get: { maskOverlayAppearance.tint }, set: {
            if let rgb = RawMaskOverlayAppearance.rgb(for: $0) { maskOverlaySettings.rgb.wrappedValue = rgb }
          }), supportsOpacity: false)
          .disabled(!maskOverlayAppearance.mode.usesTint)
          Slider(value: maskOverlaySettings.opacity, in: 0...1) { Text("Opacity") }
            .accessibilityValue(maskOverlayAppearance.opacity.formatted(.percent.precision(.fractionLength(0))))
            .disabled(!maskOverlayAppearance.mode.usesTint)
          Toggle("Unaffected Areas", isOn: maskOverlaySettings.unaffected)
          Toggle("Automatically Toggle Overlay", isOn: maskOverlaySettings.automaticToggleOverlay)
            .help("Show coverage for a mask without adjustments and hide it when adjustments begin.")
          Toggle("Show Pins and Tools", isOn: maskOverlaySettings.guides)
            .help("Show or hide pins, gradient handles and brush outlines (V).")
          Toggle("Show Unselected Mask Pins", isOn: maskOverlaySettings.unselectedPins)
            .help("Show pins for components in other masks.")
            .disabled(!showMaskGuides)
        }
        .padding(14)
        .frame(width: 285)
      }
    }
  }

  @ViewBuilder private func maskPins(_ layout: RawGeometryLayout) -> some View {
    if showMaskGuides, gradientTool == nil, objectTarget == nil, peopleTarget == nil, landscapeTarget == nil,
      model.automaticMaskRegion == nil, colorSampling == nil, !samplingLuminance, brushDraft == nil,
      !drawingNewBrushComponent {
      let mask = selectedMask?.id
      let component = selectedMaskComponent?.id
      let pins = RawMaskPin.visible(in: localMasks, layout: layout, selectedMask: mask,
        selectedComponent: component, includeUnselected: maskOverlayAppearance.unselectedPins)
      RawMaskPins(pins: pins, selected: mask.flatMap { mask in component.map { .init(mask: mask, component: $0) } }) {
        selectMask($0.mask, component: $0.component)
      }
    }
  }

  private var drawingNewBrushComponent: Bool {
    switch activeBrushTarget {
    case .newMask, .component: true
    case nil, .edit: false
    }
  }

  @ViewBuilder private var automaticMaskButtons: some View {
    Button("Subject", systemImage: "person.crop.rectangle") { addAutomaticMask(.subject) }
      .help("Find the subject on this Mac and create an editable mask.")
      .fixedSize(horizontal: true, vertical: false)
    Button("Sky", systemImage: "cloud.sun") { addAutomaticMask(.sky) }
      .help("Find the sky on this Mac and create an editable mask.")
      .fixedSize(horizontal: true, vertical: false)
    Button("Background", systemImage: "rectangle.dashed") { addAutomaticMask(.background) }
      .help("Create an editable mask outside the detected subject.")
      .fixedSize(horizontal: true, vertical: false)
    Button("Landscape", systemImage: "mountain.2") { beginLandscape() }
      .help("Choose detected parts of the landscape.")
      .fixedSize(horizontal: true, vertical: false)
    Button("Objects", systemImage: "viewfinder") { beginObjectSelection() }
      .help("Brush over an object or draw a rectangle around it.")
      .fixedSize(horizontal: true, vertical: false)
    Button("People", systemImage: "person.2") { beginPeople() }
      .help("Select a person, all people, or specific features for local adjustments.")
      .fixedSize(horizontal: true, vertical: false)
  }

  private func beginPeople(to mask: RawLocalMask? = nil, operation: RawMaskOperation = .add,
    repeating choiceID: Int? = nil) {
    guard model.ready else { return }
    if landscapeTarget != nil { cancelLandscape() }
    cancelGradient()
    cancelBrush()
    cancelObjectSelection()
    samplingLuminance = false
    colorSampling = nil
    clearPeopleSelection()
    peopleTarget = (mask?.id, operation)
    group = "Masking"
    model.preview = true
    showMaskOverlay = true
    model.analyzePeople { choices in
      guard let choiceID else { return }
      if let choice = choices.first(where: { $0.id == choiceID }) ?? (choices.count == 1 ? choices.first : nil) {
        choosePerson(choice)
      }
    }
  }

  private func choosePerson(_ choice: RawPeopleChoice) {
    peopleChoice = choice.id
    peopleSelection = [.entirePerson]
    peopleSeparate = false
    peopleOverlay = nil
    model.choosePeople(choice) { previewPeople(peopleSelection) }
  }

  private func previewPeople(_ selection: Set<RawPeopleFeature>) {
    peopleOverlay = try? model.peopleOptions?.overlay(features: selection)
  }

  private func createPeopleMask() {
    guard let target = peopleTarget, let options = model.peopleOptions,
          let recipe = try? RawPeopleMaskRecipe(personIndex: options.personIndex, features: peopleSelection) else { return }
    model.addPeopleMask(.init(recipe: recipe, separateMasks: peopleSeparate, target: target.group,
      operation: target.operation)) { group, component in
      clearPeopleSelection()
      maskSelection = group
      componentSelection = component
      showMaskOverlay = true
      focusMaskCanvas()
    }
  }

  private func clearPeopleSelection() {
    peopleTarget = nil
    peopleChoice = nil
    peopleSelection = []
    peopleSeparate = false
    peopleOverlay = nil
  }

  private func cancelPeople() {
    clearPeopleSelection()
    model.cancelAutomaticMask()
  }

  private func beginLandscape(to mask: RawLocalMask? = nil, operation: RawMaskOperation = .add) {
    cancelGradient()
    cancelBrush()
    cancelObjectSelection()
    samplingLuminance = false
    colorSampling = nil
    landscapeTarget = (mask?.id, operation)
    landscapeSelection = []
    landscapeHover = nil
    landscapeOverlay = nil
    landscapeSeparate = true
    group = "Masking"
    model.preview = true
    model.analyzeLandscape()
  }

  private func cancelLandscape() {
    landscapeTarget = nil
    landscapeSelection = []
    landscapeHover = nil
    landscapeOverlay = nil
    model.cancelAutomaticMask()
  }

  private func landscapeOptions(_ available: Set<RawLandscapeFeature>) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("Landscape Mask Options").font(.subheadline.weight(.semibold))
      ForEach(RawLandscapeFeature.ordered(available)) { feature in
        Toggle(feature.title, isOn: Binding(get: { landscapeSelection.contains(feature) }, set: { selected in
          if selected { landscapeSelection.insert(feature) } else { landscapeSelection.remove(feature) }
          landscapeOverlay = model.landscapePreview(landscapeSelection)
        }))
        .onHover { hovering in
          landscapeHover = hovering ? feature : nil
          landscapeOverlay = model.landscapePreview(landscapeHover.map { [$0] } ?? landscapeSelection)
        }
      }
      if landscapeTarget?.group == nil, landscapeSelection.count > 1 {
        Toggle("Create \(landscapeSelection.count) separate masks", isOn: $landscapeSeparate)
      }
      HStack {
        Button("Cancel", action: cancelLandscape)
        Spacer()
        Button("Create") {
          guard let target = landscapeTarget else { return }
          model.addLandscapeMask(.init(features: landscapeSelection, separateMasks: landscapeSeparate,
            target: target.group, operation: target.operation)) { group, component in
            self.landscapeTarget = nil
            landscapeOverlay = nil
            maskSelection = group
            componentSelection = component
            showMaskOverlay = true
            focusMaskCanvas()
          }
        }
        .disabled(landscapeSelection.isEmpty || !model.ready)
      }
    }
    .disabled(model.automaticMaskRegion != nil)
  }

  private func beginObjectSelection(to mask: RawLocalMask? = nil, operation: RawMaskOperation = .add) {
    cancelGradient()
    cancelBrush()
    objectTarget = (mask?.id, operation)
    group = "Masking"
    model.preview = true
    focusMaskCanvas()
  }

  private func cancelObjectSelection() {
    objectTarget = nil
    objectDraft = nil
  }

  private func finishObjectSelection(_ guide: RawObjectMaskGuide) {
    guard let target = objectTarget else { return }
    let mask = target.group.flatMap { id in localMasks.first { $0.id == id } }
    guard target.group == nil || mask != nil else { cancelObjectSelection(); return }
    addAutomaticMask(.object, to: mask, operation: target.operation, objectGuide: guide)
  }

  @ViewBuilder private func objectSelectionCanvas(_ layout: RawGeometryLayout) -> some View {
    if objectGuideKind == .rectangle {
      RawObjectMaskRectangleCanvas(layout: layout, commit: finishObjectSelection, cancel: cancelObjectSelection)
    } else {
      let size = min(100, max(1, objectBrushSize))
      let guideTip = RawBrushTip(size: size, feather: 0, flow: 100, density: 100, autoMask: false,
        radiusOverride: size / 2000)
      if let objectDraft { RawObjectBrushGuideOverlay(layout: layout, stroke: objectDraft) }
      RawBrushMaskCanvas(layout: layout, paint: guideTip, erase: .erase, erasing: false, canErase: false,
        onDraft: { objectDraft = $0 },
        commit: { stroke in
          if let guide = try? RawObjectMaskGuide(kind: .brush, points: stroke.dabs.map(\.point), radius: stroke.radius) {
            finishObjectSelection(guide)
          }
        }, key: { _ in false }, stop: cancelObjectSelection, showGuides: showMaskGuides, objectGuide: true)
    }
  }

  private func addAutomaticMask(_ region: RawAutomaticMask.Region, to mask: RawLocalMask? = nil,
    operation: RawMaskOperation = .add, objectGuide: RawObjectMaskGuide? = nil) {
    cancelGradient()
    cancelBrush()
    colorSampling = nil
    samplingLuminance = false
    model.addAutomaticMask(.init(region: region, target: mask?.id, operation: operation, objectGuide: objectGuide)) { group, component in
      model.preview = true
      showMaskOverlay = true
      maskSelection = group
      componentSelection = component
    }
  }

  @ViewBuilder private var gradientButtons: some View {
    Button("Linear Gradient", systemImage: "rectangle.lefthalf.inset.filled") { beginGradient(.linear) }
      .help(model.supportsRenderedMasking ? "Draw a new Linear Gradient mask (G)." : "Draw a new Linear Gradient mask (L).")
      .fixedSize(horizontal: true, vertical: false)
    Button("Radial Gradient", systemImage: "circle.dotted") { beginGradient(.radial) }
      .help(model.supportsRenderedMasking ? "Draw a new Radial Gradient mask (J)." : "Draw a new Radial Gradient mask (R).")
      .fixedSize(horizontal: true, vertical: false)
  }

  @ViewBuilder private var rangeButtons: some View {
    Button("Color Range", systemImage: "eyedropper") { beginColorSampling(.newMask) }
      .keyboardShortcut("c", modifiers: .shift)
      .fixedSize(horizontal: true, vertical: false)
    Button("Luminance Range", systemImage: "circle.lefthalf.filled") { addLuminanceRange() }
      .fixedSize(horizontal: true, vertical: false)
  }

  @ViewBuilder private func componentMenus(for mask: RawLocalMask) -> some View {
    componentMenu("Add", operation: .add, mask: mask)
    componentMenu("Subtract", operation: .subtract, mask: mask)
    componentMenu("Intersect", operation: .intersect, mask: mask)
  }

  private func componentMenu(_ title: String, operation: RawMaskOperation, mask: RawLocalMask) -> some View {
    Menu(title) {
      if model.supportsMasking {
        Button("Subject") { addAutomaticMask(.subject, to: mask, operation: operation) }.disabled(!model.ready)
        Button("Sky") { addAutomaticMask(.sky, to: mask, operation: operation) }.disabled(!model.ready)
        Button("Background") { addAutomaticMask(.background, to: mask, operation: operation) }.disabled(!model.ready)
        Button("Landscape") { beginLandscape(to: mask, operation: operation) }.disabled(!model.ready)
        Button("People") { beginPeople(to: mask, operation: operation) }.disabled(!model.ready)
        Button("Objects") { beginObjectSelection(to: mask, operation: operation) }.disabled(!model.ready)
        Divider()
      }
      Button("Brush") { beginBrush(.component(mask.id, operation)) }
      Button("Linear Gradient") { beginGradient(.linear, for: (mask.id, operation)) }
      Button("Radial Gradient") { beginGradient(.radial, for: (mask.id, operation)) }
      Button("Color Range") { beginColorSampling(.component(mask.id, operation)) }
      Button("Luminance Range") { addLuminanceRange(to: mask, operation: operation) }
    }
    .accessibilityLabel("\(title) Mask Component")
    .fixedSize(horizontal: true, vertical: false)
  }

  private func colorControls(_ range: RawColorRange, component: UUID) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      if colorSampling == nil {
        Button("Sample Colors", systemImage: "eyedropper") { beginColorSampling(.edit(component)) }
          .help("Click a point or drag across an area. Hold Shift to add a sample or Option to remove one.")
      }
      LabeledContent("Samples", value: "\(range.samples.count) of \(RawColorRange.maximumSamples)")
        .font(.caption)
      control("Refine", Binding(get: { (selectedMaskComponent?.colorRange?.refine ?? range.refine) * 99 + 1 },
        set: { value in
          guard let current = selectedMaskComponent?.colorRange,
            let updated = try? RawColorRange(refine: min(1, max(0, (value - 1) / 99)), samples: current.samples),
            updated != current else { return }
          updateComponent { $0.colorRange = updated }
        }), 1...100)
    }
  }

  private func beginColorSampling(_ target: ColorSampling) {
    cancelBrush()
    cancelGradient()
    colorSampling = target
    model.preview = true
    showMaskOverlay = true
    focusMaskCanvas()
  }

  private func commitColorSample(_ change: RawColorRangeCanvas.Change) {
    guard let target = colorSampling else { return }
    switch target {
    case .edit(let id):
      guard let component = selectedMaskComponent, component.id == id, let range = component.colorRange else { return }
      var samples = range.samples
      switch change {
      case .replace(let sample): samples = [sample]
      case .add(let sample):
        guard samples.count < RawColorRange.maximumSamples else { return }
        samples.append(sample)
      case .remove(let index):
        guard samples.indices.contains(index) else { return }
        samples.remove(at: index)
      }
      if samples.isEmpty {
        deleteComponent()
        colorSampling = nil
        return
      }
      guard let updated = try? RawColorRange(refine: range.refine, samples: samples), updated != range else { return }
      updateComponent { $0.colorRange = updated }
      colorSampling = .edit(id)
    case .newMask, .component:
      let sample: RawColorRange.Sample
      switch change {
      case .replace(let value), .add(let value): sample = value
      case .remove: return
      }
      guard let range = try? RawColorRange(refine: 49 / 99, samples: [sample]) else { return }
      let start = PathPoint(0, 0), end = PathPoint(1, 1)
      if case let .component(groupID, operation) = target {
        guard let group = localMasks.first(where: { $0.id == groupID }) else { return }
        let component = RawMaskComponent(name: "Color Range \(group.orderedComponents.count + 1)",
          full: start, zero: end, operation: operation, colorRange: range)
        commitComponents(group.orderedComponents + [component], in: group, selection: component.id)
        colorSampling = .edit(component.id)
      } else {
        let mask = RawLocalMask(name: "Mask", gradientName: "Color Range 1", full: start, zero: end, colorRange: range)
        commitGradientMask(mask)
        componentSelection = mask.gradientID
        colorSampling = .edit(mask.gradientID)
      }
    }
  }

  private func luminanceControls(_ range: RawLuminanceRange) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Toggle("Show Luminance Map", isOn: $showLuminanceMap)
      Button(samplingLuminance ? "Cancel Sampling" : "Sample Brightness", systemImage: "eyedropper") {
        colorSampling = nil
        cancelBrush()
        samplingLuminance.toggle()
      }
      .disabled(model.maskLuminance == nil || model.rendering)
      .help("Click a point or drag across an area of the photo.")
      if samplingLuminance {
        Text("Click a point or drag across an area to sample brightness.").font(.caption).foregroundStyle(.secondary)
      }
      control("Shadows Fade", luminanceLimit(0, in: range), 0...100)
      control("Shadows Full", luminanceLimit(1, in: range), 0...100)
      control("Highlights Full", luminanceLimit(2, in: range), 0...100)
      control("Highlights Fade", luminanceLimit(3, in: range), 0...100)
    }
  }

  private func luminanceLimit(_ index: Int, in original: RawLuminanceRange) -> Binding<Double> {
    func handles(_ range: RawLuminanceRange) -> [Float] {
      [range.lowerFeather, range.lowerFull, range.upperFull, range.upperFeather]
    }
    return Binding(get: { Double(handles(selectedMaskComponent?.luminance ?? original)[index]) * 100 },
      set: { value in
        guard let current = selectedMaskComponent?.luminance else { return }
        var limits = handles(current)
        let lower = index == 0 ? 0 : limits[index - 1]
        let upper = index == 3 ? 1 : limits[index + 1]
        limits[index] = min(upper, max(lower, Float(value / 100)))
        guard let updated = try? RawLuminanceRange(lowerFeather: limits[0], lowerFull: limits[1],
          upperFull: limits[2], upperFeather: limits[3], samplePoints: current.samplePoints),
          updated != current else { return }
        updateComponent { $0.luminance = updated }
      })
  }

  private func addLuminanceRange(to mask: RawLocalMask? = nil, operation: RawMaskOperation = .add) {
    cancelBrush()
    guard let range = try? RawLuminanceRange(lowerFeather: 0, lowerFull: 0, upperFull: 1, upperFeather: 1)
    else { return }
    let number = (mask?.orderedComponents.count ?? 0) + 1
    let name = "Luminance Range \(number)"
    let start = PathPoint(0, 0), end = PathPoint(1, 1)
    model.preview = true
    showMaskOverlay = true
    if let mask {
      let component = RawMaskComponent(name: name, full: start, zero: end, operation: operation, luminance: range)
      commitComponents(mask.orderedComponents + [component], in: mask, selection: component.id)
    } else {
      let group = RawLocalMask(name: "Mask", gradientName: name, full: start, zero: end, luminance: range)
      commitGradientMask(group)
      componentSelection = group.gradientID
    }
  }

  private func commitLuminanceSample(_ range: RawLuminanceRange) {
    guard selectedMaskComponent?.luminance != nil else { samplingLuminance = false; return }
    updateComponent { $0.luminance = range }
  }

  private func beginGradient(_ tool: GradientTool, for component: (UUID, RawMaskOperation)? = nil) {
    cancelBrush()
    samplingLuminance = false
    colorSampling = nil
    newComponent = component
    gradientTool = tool
    group = "Masking"
    model.preview = true
    showMaskOverlay = true
  }

  private func cancelGradient() {
    cancelObjectSelection()
    gradientTool = nil
    newComponent = nil
    samplingLuminance = false
    colorSampling = nil
  }

  private func updateComponent(_ change: (inout RawMaskComponent) -> Void) {
    guard let gradient = selectedMaskComponent, let mask = selectedMask else { return }
    var components = mask.orderedComponents
    guard let index = components.firstIndex(where: { $0.id == gradient.id }) else { return }
    change(&components[index])
    commitComponents(components, in: mask, selection: gradient.id)
  }

  private func renameComponent(_ id: UUID) {
    guard let component = selectedMaskComponent, component.id == id else { return }
    let name = componentName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { componentName = component.name; return }
    guard name != component.name else { return }
    updateComponent { $0.name = name }
  }

  private func moveComponent(_ offset: Int) {
    guard let mask = selectedMask, let gradient = selectedMaskComponent else { return }
    var shapes = mask.orderedComponents
    guard let index = shapes.firstIndex(where: { $0.id == gradient.id }), shapes.indices.contains(index + offset) else { return }
    shapes.swapAt(index, index + offset)
    commitComponents(shapes, in: mask, selection: gradient.id)
  }

  private func deleteMask() {
    editMaskGroup(.delete)
  }

  @discardableResult private func deleteComponent() -> Bool {
    guard let mask = selectedMask, let component = selectedMaskComponent else { return false }
    var settings = model.maskRecipe
    do { try settings.deleteMaskComponent(in: mask.id, componentID: component.id) }
    catch { maskComponentError = error.localizedDescription; return false }
    cancelBrush()
    cancelGradient()
    componentSelection = nil
    maskComponentError = nil
    model.changeMaskRecipe(settings)
    return true
  }

  private func commitComponents(_ components: [RawMaskComponent], in group: RawLocalMask, selection: UUID?) {
    guard let primary = components.first else { return }
    let mask = group.replacingComponents(primary, remaining: components.dropFirst())
    commitGradientMask(mask)
    componentSelection = selection
  }

  private func rawPreviewSize(_ image: CGImage, viewport: CGSize) -> CGSize {
    let fit = min(viewport.width / CGFloat(image.width), viewport.height / CGFloat(image.height))
    return CGSize(width: CGFloat(image.width) * fit * model.zoom, height: CGFloat(image.height) * fit * model.zoom)
  }

  private func duplicateMaskComponent() {
    guard model.ready, let mask = selectedMask, let component = selectedMaskComponent,
      let layout = model.guideLayout, let image = model.image else { return }
    var settings = model.maskRecipe
    do {
      let size = rawPreviewSize(image, viewport: rawPreviewViewport)
      let copy = try settings.duplicateMaskComponent(in: mask.id, componentID: component.id) {
        try layout.componentCopyOffset($0, displaySize: size)
      }
      cancelBrush()
      cancelGradient()
      componentSelection = copy
      maskComponentError = nil
      model.changeMaskRecipe(settings)
      focusMaskCanvas()
    } catch {
      maskComponentError = error.localizedDescription
    }
  }

  @discardableResult private func editMaskGroup(_ action: RawMaskGroupAction) -> Bool {
    guard model.ready, let mask = selectedMask else { return false }
    var settings = model.maskRecipe
    guard let id = try? settings.editMaskGroup(mask.id, action: action) else { return false }
    cancelBrush()
    cancelGradient()
    if action.duplicates || action == .delete { componentSelection = nil }
    maskSelection = action == .delete ? settings.localMasks?.last?.id : id
    model.changeMaskRecipe(settings)
    return true
  }

  private func renameMask(_ id: UUID) {
    guard let mask = selectedMask, mask.id == id else { return }
    let name = maskName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { maskName = mask.name; return }
    guard name != mask.name else { return }
    updateMask { $0.name = name }
  }

  private func updateMask(_ change: (inout RawLinearMask) -> Void) {
    guard var mask = selectedMask else { return }
    change(&mask)
    commitGradientMask(mask)
  }

  private func focusMaskCanvas() {
    guard let window = NSApp.currentEvent?.window ?? NSApp.keyWindow, window.isKeyWindow,
      let editor = window.firstResponder as? NSTextView, editor.isFieldEditor
    else { return }
    window.makeFirstResponder(nil)
  }

  private func selectMask(_ id: UUID, component: UUID? = nil) {
    guard let mask = localMasks.first(where: { $0.id == id }) else { return }
    if let component, !mask.orderedComponents.contains(where: { $0.id == component }) { return }
    focusMaskCanvas()
    if maskSelection == id, componentSelection == component { return }
    cancelBrush()
    samplingLuminance = false
    colorSampling = nil
    showLuminanceMap = false
    maskComponentError = nil
    maskSelection = id
    componentSelection = component
  }

  private var activeBrushTarget: BrushTarget? {
    guard let target = brushTarget, model.preview else { return nil }
    switch target {
    case .newMask:
      return localMasks.count < RawLocalMask.maximumCount ? target : nil
    case .component(let group, _):
      return localMasks.contains { $0.id == group } ? target : nil
    case .edit(let group, let component):
      return localMasks.first { $0.id == group }?.orderedComponents
        .contains { $0.id == component && $0.brush != nil } == true ? target : nil
    }
  }

  private var canEraseBrush: Bool {
    if case .edit = activeBrushTarget { return true }
    return false
  }

  private func brushTip(erasing: Bool) -> RawBrushTip {
    RawBrushTip(size: min(100, max(1, erasing ? eraseSize : paintSize)),
      feather: min(100, max(0, erasing ? eraseFeather : paintFeather)),
      flow: min(100, max(0, erasing ? eraseFlow : paintFlow)),
      density: erasing ? 0 : min(100, max(0, paintDensity)), autoMask: brushAutoMask)
  }

  private var brushControls: some View {
    VStack(alignment: .leading, spacing: 7) {
      Picker("Brush Mode", selection: Binding(get: { brushErasing }, set: {
        brushErasing = $0 && canEraseBrush
      })) {
        Text("Paint").tag(false)
        Text("Erase").tag(true).disabled(!canEraseBrush)
      }
      .pickerStyle(.segmented)
      control("Size", brushErasing ? $eraseSize : $paintSize, 1...100)
      control("Feather", brushErasing ? $eraseFeather : $paintFeather, 0...100)
      control("Flow", brushErasing ? $eraseFlow : $paintFlow, 0...100)
      control("Density", brushErasing ? .constant(0) : $paintDensity, 0...100).disabled(brushErasing)
      Toggle("Auto Mask", isOn: $brushAutoMask)
        .help("Constrain the stroke to colors similar to each dab's center (W).")
      Button("Stop Painting", action: cancelBrush)
    }
  }

  private func beginBrush(_ target: BrushTarget) {
    cancelGradient()
    cancelBrush()
    brushTarget = target
    group = "Masking"
    model.preview = true
    showMaskOverlay = true
    showLuminanceMap = false
    focusMaskCanvas()
  }

  private func cancelBrush() {
    brushTarget = nil
    brushDraft = nil
    brushErasing = false
    brushError = nil
  }

  private func handleMaskingShortcut(_ event: NSEvent) -> Bool {
    guard model.supportsMasking, model.guideLayout != nil,
      !savingSource, !exportingImage, !importing, !exporting, !showingWorkflow, !event.isARepeat
    else { return false }
    if event.keyCode == 53 && peopleTarget != nil {
      cancelPeople()
      return true
    }
    if event.keyCode == 53 && landscapeTarget != nil {
      cancelLandscape()
      return true
    }
    if event.keyCode == 53 && objectTarget != nil {
      cancelObjectSelection()
      return true
    }
    if event.keyCode == 53 && model.automaticMaskRegion == .object {
      model.cancelAutomaticMask()
      return true
    }
    guard let action = RawMaskingShortcut.action(
      event.charactersIgnoringModifiers?.lowercased(), flags: event.modifierFlags,
      renderedFilter: model.supportsRenderedMasking) else { return false }
    if peopleTarget != nil, [.linear, .radial, .addLinear, .luminance, .autoMask].contains(action) {
      cancelPeople()
    }
    switch action {
    case .toggleOverlay:
      guard group == "Masking", selectedMask != nil || peopleTarget != nil || landscapeTarget != nil else { return false }
      showMaskOverlay.toggle()
    case .toggleGuides:
      guard group == "Masking" else { return false }
      maskOverlaySettings.guides.wrappedValue.toggle()
    case .invertGroup:
      guard group == "Masking", peopleTarget == nil, landscapeTarget == nil, objectTarget == nil else { return false }
      return editMaskGroup(.invert)
    case .invertComponent, .deleteSelection:
      guard group == "Masking", model.ready, peopleTarget == nil, landscapeTarget == nil,
        objectTarget == nil, colorSampling == nil, !samplingLuminance, brushDraft == nil else { return false }
      if action == .deleteSelection {
        return selectedMaskComponent == nil ? editMaskGroup(.delete) : deleteComponent()
      }
      guard selectedMaskComponent != nil else { return false }
      updateComponent { $0.inverted.toggle() }
    case .repeatComponent: return beginMaskUsingSelectedComponent()
    case .linear, .radial:
      guard localMasks.count < RawLocalMask.maximumCount else { return false }
      beginGradient(action == .linear ? .linear : .radial)
    case .addLinear:
      guard group == "Masking", let mask = selectedMask else { return false }
      beginGradient(.linear, for: (mask.id, .add))
    case .luminance:
      guard group == "Masking", localMasks.count < RawLocalMask.maximumCount else { return false }
      addLuminanceRange()
    case .autoMask:
      guard group == "Masking", activeBrushTarget != nil else { return false }
      brushAutoMask.toggle()
    }
    return true
  }

  private func beginMaskUsingSelectedComponent() -> Bool {
    guard group == "Masking", model.ready, localMasks.count < RawLocalMask.maximumCount,
          let component = selectedMaskComponent else { return false }
    if peopleTarget != nil { cancelPeople() }
    if landscapeTarget != nil { cancelLandscape() }
    cancelGradient()
    cancelBrush()
    if let automatic = component.automatic {
      guard model.supportsMasking else { return false }
      switch automatic.region {
      case .object:
        if let kind = automatic.objectGuide?.kind { objectGuideKind = kind }
        beginObjectSelection()
      case .landscape:
        beginLandscape()
      case .people:
        let recipe = automatic.peopleRecipe
        beginPeople(repeating: recipe?.matchedPersonIndex ?? recipe?.personIndex ?? 0)
      case .subject, .sky, .background:
        addAutomaticMask(automatic.region)
      }
    } else if component.brush != nil {
      beginBrush(.newMask)
    } else if component.colorRange != nil {
      beginColorSampling(.newMask)
    } else if component.luminance != nil {
      addLuminanceRange()
    } else {
      beginGradient(component.radial == nil ? .linear : .radial)
    }
    return true
  }

  private func handleBrushShortcut(_ event: NSEvent) -> Bool {
    let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
    guard !flags.contains(.command), !flags.contains(.control),
      let key = event.charactersIgnoringModifiers else { return false }
    if ["[", "{", "]", "}"].contains(key) {
      let direction = key == "[" || key == "{" ? -1.0 : 1.0
      if flags.contains(.shift) {
        if brushErasing { eraseFeather = min(100, max(0, eraseFeather + 10 * direction)) }
        else { paintFeather = min(100, max(0, paintFeather + 10 * direction)) }
      } else {
        if brushErasing { eraseSize = min(100, max(1, eraseSize + 2 * direction)) }
        else { paintSize = min(100, max(1, paintSize + 2 * direction)) }
      }
      return true
    }
    if flags.contains(.option), ["-", "=", "+"].contains(key) {
      let delta = key == "-" ? -10.0 : 10.0
      if brushErasing { eraseFlow = min(100, max(0, eraseFlow + delta)) }
      else { paintFlow = min(100, max(0, paintFlow + delta)) }
      return true
    }
    if flags.isEmpty, !brushErasing, key.count == 1, let digit = Int(key), (0...9).contains(digit) {
      paintDensity = Double(digit == 0 ? 100 : digit * 10)
      return true
    }
    if key.lowercased() == "k", flags == .shift, let mask = selectedMask {
      beginBrush(.component(mask.id, .add))
      return true
    }
    if flags.isEmpty, key == "n" {
      if localMasks.count < RawLocalMask.maximumCount { beginBrush(.newMask) }
      return true
    }
    return false
  }

  private func paintedMask(_ stroke: RawBrushMask.Stroke, target: BrushTarget) -> RawLocalMask? {
    let start = PathPoint(0, 0), end = PathPoint(1, 1)
    switch target {
    case .newMask:
      guard let brush = try? RawBrushMask(strokes: [stroke]) else { return nil }
      return RawLocalMask(name: "Mask", gradientName: "Brush 1", full: start, zero: end, brush: brush)
    case .component(let group, let operation):
      guard let mask = localMasks.first(where: { $0.id == group }),
        let brush = try? RawBrushMask(strokes: [stroke]) else { return nil }
      let component = RawMaskComponent(name: "Brush \(mask.orderedComponents.count + 1)", full: start, zero: end,
        operation: operation, brush: brush)
      let components = mask.orderedComponents + [component]
      return mask.replacingComponents(components[0], remaining: components.dropFirst())
    case .edit(let group, let component):
      guard var mask = localMasks.first(where: { $0.id == group }) else { return nil }
      var parts = mask.orderedComponents
      guard let index = parts.firstIndex(where: { $0.id == component }),
        let brush = parts[index].brush,
        let updated = try? RawBrushMask(strokes: brush.strokes + [stroke]) else { return nil }
      parts[index].brush = updated
      mask.primaryComponent = parts[0]
      mask.additionalComponents = parts.count > 1 ? Array(parts.dropFirst()) : nil
      return mask
    }
  }

  private func commitBrush(_ stroke: RawBrushMask.Stroke, target: BrushTarget) {
    guard activeBrushTarget == target else { return }
    guard let mask = paintedMask(stroke, target: target) else {
      brushError = "This Brush component is full. Add another Brush component to continue painting."
      return
    }
    let selection: UUID
    if case .edit(_, let component) = target { selection = component }
    else { selection = mask.orderedComponents.last?.id ?? mask.gradientID }
    commitGradientMask(mask)
    componentSelection = selection
    brushTarget = .edit(mask.id, selection)
    brushError = nil
  }

  private func commitGradientGeometry(_ incoming: RawLinearMask) {
    if let pending = newComponent {
      guard let group = localMasks.first(where: { $0.id == pending.group }) else { cancelGradient(); return }
      var component = incoming.primaryComponent
      component.operation = pending.operation
      let label = component.radial == nil ? "Linear Gradient" : "Radial Gradient"
      component.name = "\(label) \(group.orderedComponents.count + 1)"
      commitComponents(group.orderedComponents + [component], in: group, selection: component.id)
      return
    }
    if gradientTool != nil {
      commitGradientMask(incoming)
      componentSelection = incoming.gradientID
      return
    }
    guard incoming.id == selectedMaskComponent?.id else { return }
    // The adjustment controls can commit a draft before the editor releases the drag.
    updateComponent {
      $0.full = incoming.full
      $0.zero = incoming.zero
      $0.radial?.angleDegrees = incoming.radial?.angleDegrees ?? 0
    }
  }

  private func commitGradientMask(_ incoming: RawLinearMask) {
    var settings = model.maskRecipe
    var masks = localMasks
    var mask = incoming
    if let index = masks.firstIndex(where: { $0.id == mask.id }) {
      masks[index] = mask
    } else {
      guard masks.count < RawLinearMask.maximumCount else { return }
      let existing = Set(masks.map(\.name))
      let next = (1...RawLinearMask.maximumCount + 1).first { !existing.contains("Mask \($0)") } ?? 1
      mask.name = "Mask \(next)"
      masks.append(mask)
    }
    settings.localMasks = masks
    model.changeMaskRecipe(settings)
    maskSelection = mask.id
    cancelGradient()
  }

  private var displayedCrop: RawCropBounds? {
    guard let crop = model.sensorSettings?.crop else { return nil }
    let orientation = model.sensorSettings?.orientation ?? .up
    let size = orientation.inverse.size(model.cropPreviewSize)
    guard size.width > 0, size.height > 0 else { return nil }
    return try? orientation.converting(crop, in: size)
  }

  private var displayedAspectRatio: RawCropRatio? {
    let ratio = model.sensorSettings?.crop?.aspectRatio
    return model.sensorSettings?.orientation?.swapsAxes == true ? ratio?.swapped : ratio
  }

  private var cropAspect: RawCropAspect {
    if let ratio = displayedAspectRatio { return .matching(ratio, size: model.cropPreviewSize) }
    if cropLockedRatio != nil { return .locked }
    return model.sensorSettings?.crop == nil ? .full : .free
  }

  private func changeDisplayedCrop(_ value: RawCropBounds) {
    commitDisplayedCrop(value, aspect: displayedAspectRatio)
  }

  private func commitDisplayedCrop(_ value: RawCropBounds, aspect: RawCropRatio?) {
    let orientation = model.sensorSettings?.orientation ?? .up
    var edited = value
    edited.aspectRatio = aspect
    if let stored = try? orientation.inverse.converting(edited, in: model.cropPreviewSize) { model.changeCrop(stored) }
  }

  private func performTurn(_ turn: CanvasTurn) -> Bool {
    guard model.sensorInfo != nil, !savingSource, !exportingImage else { return false }
    if let filmstrip { return filmstrip.turn(turn) }
    model.turn(turn)
    return true
  }

  private var rotationButtons: some View {
    HStack(spacing: 4) {
      Button { _ = performTurn(.counterclockwise) } label: { Label("Rotate Left", systemImage: "rotate.left") }
        .help("Rotate left 90° (Command-[ or Shift-Command-Left Arrow)")
      Button { _ = performTurn(.clockwise) } label: { Label("Rotate Right", systemImage: "rotate.right") }
        .help("Rotate right 90° (Command-] or Shift-Command-Right Arrow)")
    }
    .labelStyle(.iconOnly)
    .disabled(model.sensorInfo == nil || savingSource || exportingImage)
  }

  private var cropAxesSwapped: Bool {
    (model.sensorSettings?.orientation ?? model.sensorInfo?.sourceOrientation)?.swapsAxes == true
  }

  private var selectedCropRatio: Double? {
    displayedAspectRatio?.value ?? cropLockedRatio.map { cropAxesSwapped ? 1 / $0 : $0 }
  }

  private var cropFrame: RawCropFraming? {
    let size = model.cropPreviewSize
    guard size.width > 0, size.height > 0 else { return nil }
    return RawCropFraming(size: size, angle: displayedCrop?.angleDegrees ?? 0)
  }

  private func cropPreview(_ image: CGImage, in available: CGSize) -> some View {
    let size = model.cropPreviewSize
    let fit = min(available.width / size.width, available.height / size.height) * model.zoom
    let crop = displayedCrop
    return Image(decorative: image, scale: 1).resizable().interpolation(.high)
      .frame(width: size.width * fit, height: size.height * fit)
      .rotationEffect(.degrees(Double(crop?.angleDegrees ?? 0)))
      .clipped()
      .overlay {
        RawCameraCropOverlay(sourceSize: size, crop: crop, ratio: selectedCropRatio,
          straightening: cropStraightening, change: changeDisplayedCrop, changeAngle: setCropAngle,
          endStraightening: { cropStraightening = false })
      }
      .frame(minWidth: available.width, minHeight: available.height)
  }

  private var cropControls: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 4) {
        rotationButtons
        Button { _ = performTurn(.horizontal) } label: { Label("Flip Horizontal", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right") }
          .help("Flip the developed RAW image horizontally.")
        Button { _ = performTurn(.vertical) } label: { Label("Flip Vertical", systemImage: "arrow.up.and.down.righttriangle.up.righttriangle.down") }
          .help("Flip the developed RAW image vertically.")
      }
      .labelStyle(.iconOnly)
      Picker("Preset", selection: Binding(get: { cropAspect }, set: selectCropAspect)) {
        ForEach(RawCropAspect.allCases, id: \.self) { Text($0.rawValue).tag($0) }
      }
      if cropAspect == .custom, let ratio = displayedAspectRatio {
        Button("Edit \(ratio.width.formatted()) × \(ratio.height.formatted())…") { selectCropAspect(.custom) }
          .accessibilityLabel("Edit custom crop ratio")
          .accessibilityValue("\(ratio.width.formatted()) × \(ratio.height.formatted())")
      }
      HStack {
        Button(selectedCropRatio == nil ? "Lock Aspect Ratio" : "Unlock Aspect Ratio") {
          selectCropAspect(selectedCropRatio == nil ? .locked : .free)
        }
        .keyboardShortcut("a", modifiers: .option)
        Button(action: swapCropAspect) {
          Label("Swap crop orientation", systemImage: "arrow.left.arrow.right")
        }
        .labelStyle(.iconOnly)
        .help("Swap portrait and landscape crop proportions")
        .keyboardShortcut("x", modifiers: [])
        .disabled(selectedCropRatio == nil)
      }
      control("Angle", Binding(get: { Double(displayedCrop?.angleDegrees ?? 0) },
        set: { setCropAngle(Float($0)) }), -45...45)
      Toggle("Straighten", isOn: $cropStraightening)
        .help("Drag along an edge that should be level.")
      if let framing = cropFrame {
        let rect = framing.current(displayedCrop)
        let size = framing.size
        LabeledContent("Crop size", value: "\(Int(rect.width.rounded())) × \(Int(rect.height.rounded())) px")
          .font(.caption)
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 5) {
          GridRow {
            cropCoordinate("Left", rect.minX, span: size.width) { setCropRect(CGRect(x: $0, y: rect.minY, width: rect.width, height: rect.height)) }
            cropCoordinate("Top", rect.minY, span: size.height) { setCropRect(CGRect(x: rect.minX, y: $0, width: rect.width, height: rect.height)) }
          }
          GridRow {
            cropCoordinate("Width", rect.width, span: size.width) { width in
              setCropRect(CGRect(x: rect.minX, y: rect.minY, width: width,
                height: selectedCropRatio.map { width / $0 } ?? rect.height))
            }
            cropCoordinate("Height", rect.height, span: size.height) { height in
              setCropRect(CGRect(x: rect.minX, y: rect.minY,
                width: selectedCropRatio.map { height * $0 } ?? rect.width, height: height))
            }
          }
        }
      }
      Button("Reset Crop") { selectCropAspect(.full) }
      .keyboardShortcut("r", modifiers: [.command, .option])
      .disabled(model.sensorSettings?.crop == nil && model.sensorSettings?.geometry?.constrainCrop != true)
    }
    .disabled(cropFrame == nil)
    .popover(isPresented: $showingCropRatio) { customCropRatioEditor }
  }

  private var customCropRatioEditor: some View {
    let ratio = try? RawCropRatio(width: Float(cropCustomWidth), height: Float(cropCustomHeight))
    return VStack(alignment: .leading, spacing: 12) {
      Text("Crop Aspect Ratio").font(.headline)
      TextField("Width", value: $cropCustomWidth, format: .number)
      TextField("Height", value: $cropCustomHeight, format: .number)
      HStack {
        Spacer()
        Button("Cancel") { showingCropRatio = false }.keyboardShortcut(.cancelAction)
        Button("Apply") {
          if let ratio { applyCropRatio(ratio) }
          showingCropRatio = false
        }
        .keyboardShortcut(.defaultAction)
        .disabled(ratio == nil)
      }
    }
    .textFieldStyle(.roundedBorder)
    .padding(16)
    .frame(width: 250)
  }

  private func selectCropAspect(_ aspect: RawCropAspect) {
    guard let cropFrame else { return }
    let frame = cropFrame.current(displayedCrop)
    switch aspect {
    case .full:
      cropLockedRatio = nil
      model.changeCrop(nil)
    case .free, .locked:
      let sourceRatio = cropAxesSwapped ? frame.height / frame.width : frame.width / frame.height
      cropLockedRatio = aspect == .locked ? sourceRatio : nil
      if let crop = displayedCrop, crop.aspectRatio != nil { commitDisplayedCrop(crop, aspect: nil) }
    case .custom:
      cropCustomWidth = displayedAspectRatio.map { Double($0.width) } ?? frame.width.rounded()
      cropCustomHeight = displayedAspectRatio.map { Double($0.height) } ?? frame.height.rounded()
      showingCropRatio = true
    default:
      if let ratio = aspect.preset(for: cropFrame.size) { applyCropRatio(ratio) }
    }
  }

  private func swapCropAspect() {
    guard let cropFrame, selectedCropRatio != nil else { return }
    let before = cropFrame.current(displayedCrop)
    let proposal = CGRect(x: before.midX - before.height / 2, y: before.midY - before.width / 2,
      width: before.height, height: before.width)
    guard let crop = try? cropFrame.fitting(proposal) else { return }
    if let locked = cropLockedRatio { cropLockedRatio = 1 / locked }
    commitDisplayedCrop(crop, aspect: displayedAspectRatio?.swapped)
  }

  private func cropCoordinate(_ title: String, _ value: Double, span: Double,
    set: @escaping (Double) -> Void) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title).font(.caption)
      TextField(title, value: Binding(get: { value / span * 100 }, set: { set($0 / 100 * span) }),
        format: .number.precision(.fractionLength(0...2)))
        .textFieldStyle(.roundedBorder)
        .accessibilityLabel("\(title) in percent")
    }
  }

  private func setCropRect(_ frame: CGRect) {
    guard let cropFrame, let crop = try? cropFrame.fitting(frame) else { return }
    changeDisplayedCrop(crop)
  }

  private func applyCropRatio(_ aspect: RawCropRatio) {
    guard let cropFrame else { return }
    let frame = RawCropFraming.aspect(aspect.value, in: cropFrame.current(displayedCrop))
    guard let crop = try? cropFrame.fitting(frame) else { return }
    cropLockedRatio = nil
    commitDisplayedCrop(crop, aspect: aspect)
  }

  private func setCropAngle(_ angle: Float) {
    guard angle.isFinite, let cropFrame else { return }
    let selected = min(45, max(-45, angle))
    let rect = cropFrame.current(displayedCrop)
    let framing = RawCropFraming(size: cropFrame.size, angle: selected)
    if let crop = try? framing.fitting(rect) { changeDisplayedCrop(crop) }
  }

  private var geometryControls: some View {
    let geometry = model.sensorSettings?.geometry ?? .init()
    return VStack(alignment: .leading, spacing: 8) {
      Picker("Upright", selection: Binding(get: {
        if let mode = geometry.upright?.mode { return mode.rawValue }
        return drawingUprightGuides || geometry.guided != nil ? "guided" : "off"
      }, set: selectUpright)) {
        Text("Off").tag("off")
        ForEach(RawAutomaticUpright.Mode.allCases, id: \.self) { mode in
          Text(mode.rawValue.capitalized).tag(mode.rawValue)
        }
        Text("Guided").tag("guided")
      }
      .disabled(model.rendering)
      if geometry.upright?.projection == .identity {
        Text("No Upright correction found.").font(.caption).foregroundStyle(.secondary)
      }
      if geometry.upright != nil {
        Button("Recalculate Upright") { changeGeometry { $0.upright?.projection = nil } }
          .disabled(model.rendering)
      }
      if geometry.upright == nil {
        RawUprightGuideControls(guides: geometry.guided?.guides ?? [],
          canDraw: !gridInspectorOnly && model.guideLayout != nil && model.preview,
          drawing: $drawingUprightGuides, showGuides: $showUprightGuides, change: changeUprightGuides)
      }
      Divider()
      ForEach(RawGeometrySettings.controls) { setting in
        control(setting.title, Binding(get: { Double(geometry[keyPath: setting.key]) }, set: { value in
          changeGeometry { $0[keyPath: setting.key] = Float(value) }
        }), Double(setting.range.lowerBound)...Double(setting.range.upperBound))
      }
      Toggle("Constrain Crop", isOn: Binding(get: { geometry.constrainCrop },
        set: { value in changeGeometry { $0.constrainCrop = value } }))
        .help("Trim transparent borders after the correction.")
      Button("Reset Geometry") {
        drawingUprightGuides = false
        changeGeometry { $0 = .init() }
      }
        .disabled(model.sensorSettings?.geometry == nil)
    }
  }

  private func selectUpright(_ value: String) {
    drawingUprightGuides = value == "guided"
    changeGeometry {
      if value != "guided" { $0.guided = nil }
      $0.upright = RawAutomaticUpright.Mode(rawValue: value).map { RawAutomaticUpright(mode: $0) }
    }
  }

  private func changeUprightGuides(_ guides: [RawUprightGuide]) {
    if guides.isEmpty {
      changeGeometry { $0.guided = nil }
      return
    }
    var settings = RawGuidedUpright(guides: guides)
    do {
      try settings.validate()
      if guides.count >= 2, let width = model.guideLayout?.width ?? model.sensorInfo?.nativeWidth,
        let height = model.guideLayout?.height ?? model.sensorInfo?.nativeHeight {
        settings.projection = try RawUprightProjection.normalized(settings, width: width, height: height)
      }
      changeGeometry {
        $0.guided = settings
        $0.upright = nil
      }
    } catch { model.error = error.localizedDescription }
  }

  private func changeGeometry(_ edit: (inout RawGeometrySettings) -> Void) {
    guard var settings = model.sensorSettings else { return }
    var geometry = settings.geometry ?? .init()
    edit(&geometry)
    settings.geometry = geometry.isIdentity && !geometry.constrainCrop ? nil : geometry
    model.changeSensor(settings)
  }

  private func sensorNumber(_ key: WritableKeyPath<RawDevelopment,Float>) -> Binding<Double> {
    Binding(get:{ Double((model.sensorSettings ?? .init())[keyPath:key]) },set:{ n in var v = model.sensorSettings ?? .init(); v[keyPath:key] = Float(n); model.changeSensor(v) })
  }
  @ViewBuilder private var sensorControls: some View {
    if let info = model.sensorInfo,let settings = model.sensorSettings {
      Text(info.model).font(.headline)
      Text("\(info.nativeWidth) × \(info.nativeHeight) sensor pixels").font(.caption).foregroundStyle(.secondary)
      if let iso = info.iso {
        LabeledContent("ISO", value: iso.formatted()).font(.caption)
      }
      Picker("Decoder",selection:Binding(get:{ settings.decoderVersion ?? info.decoderVersion },set:{ var v = settings; v.decoderVersion = $0; model.changeSensor(v) })) {
        ForEach(info.supportedDecoders,id:\.self) { Text($0).tag($0) }
      }
      control("Temperature (K)",Binding(get:{ Double(settings.temperature ?? info.temperature) },set:{ var v = settings; v.temperature = Float($0); model.changeSensor(v) }),2000...50000)
      control("Tint",Binding(get:{ Double(settings.tint ?? info.tint) },set:{ var v = settings; v.tint = Float($0); model.changeSensor(v) }),-150...150)
      Button("As Shot White Balance") { var v = settings; v.temperature = nil; v.tint = nil; model.changeSensor(v) }
      control("Sensor exposure",sensorNumber(\.exposure),-5...5)
      control("Tone boost",sensorNumber(\.boost),0...1)
      control("Shadow boost",sensorNumber(\.shadowBoost),0...2)
      control("Extended range",sensorNumber(\.extendedRange),0...2)
      Toggle("Lens correction",isOn:Binding(get:{ settings.lensCorrection ?? info.lensCorrectionEnabled },set:{ var v = settings; v.lensCorrection = $0; model.changeSensor(v) })).disabled(!info.lensCorrectionSupported)
      Toggle("Highlight recovery",isOn:Binding(get:{ settings.highlightRecovery ?? info.highlightRecoveryEnabled },set:{ var v = settings; v.highlightRecovery = $0; model.changeSensor(v) })).disabled(!info.highlightRecoverySupported)
      Text("Original RAW data is retained. Changes redevelop every shared instance; use New Smart Object via Copy for an independent version.").font(.caption).foregroundStyle(.secondary)
    }
  }
  private var mixer: some View {
    VStack {
      Picker("Color",selection:$band) { ForEach(Array(["Reds","Oranges","Yellows","Greens","Aquas","Blues","Purples","Magentas"].enumerated()),id:\.offset) { Text($0.element).tag($0.offset) } }
      ForEach(0..<3,id:\.self) { index in
        control(["Hue","Saturation","Luminance"][index],Binding(get:{ Double([model.settings.hslHue,model.settings.hslSat,model.settings.hslLum][index][band]) },set:{ n in
          var v = model.settings
          switch index { case 0: v.hslHue[band] = Float(n); case 1: v.hslSat[band] = Float(n); default: v.hslLum[band] = Float(n) }; model.change(v)
        }),-100...100)
      }
    }
  }
  private var grading: some View {
    VStack {
      Picker("Tone",selection:$wheel) { ForEach(Array(["Shadows","Midtones","Highlights","Global"].enumerated()),id:\.offset) { Text($0.element).tag($0.offset) } }
      ForEach(0..<3,id:\.self) { index in
        control(["Hue","Saturation","Luminance"][index],Binding(get:{ let w = [model.settings.gradeShadows,model.settings.gradeMidtones,model.settings.gradeHighlights,model.settings.gradeGlobal][wheel]; return Double([w.hue,w.sat,w.lum][index]) },set:{ n in
          var v = model.settings; var w = [v.gradeShadows,v.gradeMidtones,v.gradeHighlights,v.gradeGlobal][wheel]
          switch index { case 0: w.hue = Float(n); case 1: w.sat = Float(n); default: w.lum = Float(n) }
          switch wheel { case 0: v.gradeShadows = w; case 1: v.gradeMidtones = w; case 2: v.gradeHighlights = w; default: v.gradeGlobal = w }; model.change(v)
        }), index == 0 ? 0...360 : index == 1 ? 0...100 : -100...100)
      }
    }
  }
  private var curves: some View {
    VStack {
      Picker("Point curve",selection:$curveChannel) { ForEach(Array(["RGB","Red","Green","Blue"].enumerated()),id:\.offset) { Text($0.element).tag($0.offset) } }
      CameraRawCurve(points:Binding(get:{ [model.settings.pointCurve,model.settings.pointCurveRed,model.settings.pointCurveGreen,model.settings.pointCurveBlue][curveChannel] },set:{ points in
        var v = model.settings
        switch curveChannel { case 0: v.pointCurve = points; case 1: v.pointCurveRed = points; case 2: v.pointCurveGreen = points; default: v.pointCurveBlue = points }; model.change(v)
      }), editing: { slider($0) }).frame(height: 220)
      Text("Drag a point, or click the curve area to add one.").font(.caption).foregroundStyle(.secondary)
      Button("Reset point curve") { var v = model.settings; switch curveChannel { case 0: v.pointCurve = []; case 1: v.pointCurveRed = []; case 2: v.pointCurveGreen = []; default: v.pointCurveBlue = [] }; model.change(v) }
    }
  }
}

private struct CameraRawCurve: View {
  @Binding var points: [[Float]]
  var editing: (Bool) -> Void
  @State private var selected: Int?
  private var display: [[Float]] { points.isEmpty ? [[0,0],[255,255]] : points }
  var body: some View {
    GeometryReader { geo in
      Canvas { context,size in
        var grid = Path()
        for i in 0...4 { let t = Double(i)/4; grid.move(to:CGPoint(x:t*size.width,y:0)); grid.addLine(to:CGPoint(x:t*size.width,y:size.height)); grid.move(to:CGPoint(x:0,y:t*size.height)); grid.addLine(to:CGPoint(x:size.width,y:t*size.height)) }
        context.stroke(grid,with:.color(.gray.opacity(0.4)),lineWidth:1)
        var line = Path()
        for (i,p) in display.enumerated() { let q = CGPoint(x:Double(p[0])/255*size.width,y:(1-Double(p[1])/255)*size.height); if i == 0 { line.move(to:q) } else { line.addLine(to:q) }; context.fill(Path(ellipseIn:CGRect(x:q.x-4,y:q.y-4,width:8,height:8)),with:.color(.white)) }
        context.stroke(line,with:.color(.white),lineWidth:1.5)
      }.background(Color(white:0.15)).gesture(DragGesture(minimumDistance:0).onChanged { event in
        var values = display
        let x = Float(min(255,max(0,event.location.x/geo.size.width*255))), y = Float(min(255,max(0,(1-event.location.y/geo.size.height)*255)))
        if selected == nil {
          editing(true)
          let nearby = values.indices.min { abs(values[$0][0]-x) < abs(values[$1][0]-x) }!
          if abs(values[nearby][0]-x) < 12 || values.count >= 16 { selected = nearby }
          else { let index = values.firstIndex { $0[0] > x } ?? values.count; values.insert([x,y],at:index); selected = index }
        }
        if let i = selected { let lower: Float = i == 0 ? 0 : values[i-1][0]+1, upper: Float = i == values.count-1 ? 255 : values[i+1][0]-1; values[i] = [min(upper,max(lower,x)),y]; points = values }
      }.onEnded { _ in selected = nil; editing(false) })
    }.accessibilityLabel("Point curve editor")
  }
}


private extension RawOpenMode {
  var title: String {
    switch self {
    case .image: "Open Image"
    case .object: "Open Object"
    case .copy: "Open Copy"
    }
  }

  var openHelp: String {
    switch self {
    case .image: "Open as a Background layer and save Camera Raw settings to the source."
    case .object: "Open as a Smart Object and save Camera Raw settings to the source."
    case .copy: "Open as a Background layer without saving settings to the source."
    }
  }
}

enum RawOpenShortcuts {
  static func mode(for flags: NSEvent.ModifierFlags, defaultAsObject: Bool) -> RawOpenMode {
    if flags.contains(.option) { return .copy }
    return flags.contains(.shift) != defaultAsObject ? .object : .image
  }
}

struct RawFilmstripFinishControls: View {
  let workspace: RawFilmstripWorkspace
  var openingEnabled = true
  var showsSave = true
  @State private var modifiers: NSEvent.ModifierFlags = []

  var body: some View {
    HStack(spacing: 6) {
      if showsSave {
        Button("Save Images…", action: workspace.chooseExportDestination).disabled(!workspace.canFinish)
      }
      Button("Undo", action: workspace.undoEdit).keyboardShortcut("z", modifiers: .command).disabled(!workspace.canUndo)
      Button("Redo", action: workspace.redoEdit).keyboardShortcut("z", modifiers: [.command, .shift]).disabled(!workspace.canRedo)
      Button("Cancel", action: workspace.close).keyboardShortcut(.cancelAction).disabled(workspace.finishing)
      Button("Done") { workspace.finish(nil) }.disabled(!workspace.canWrite)
        .help("Save changes to the originals or their XMP sidecars and close Camera Raw.")
      let mode = RawOpenShortcuts.mode(for: modifiers, defaultAsObject: workspace.defaultOpenAsObject)
      HStack(spacing: 4) {
        Button(mode.title) { workspace.finish(mode) }.keyboardShortcut(.defaultAction)
          .help("Open the selected photos with their individual settings.")
        Menu {
          Button(RawOpenMode.image.title) { workspace.finish(.image) }
          Button(RawOpenMode.object.title) { workspace.finish(.object) }
          Button(RawOpenMode.copy.title) { workspace.finish(.copy) }
        } label: { Image(systemName: "chevron.down") }
        .menuIndicator(.hidden)
        .accessibilityLabel("Camera Raw opening options")
      }
      .disabled(!workspace.canFinish || !openingEnabled)
    }
    .background(RawSourceKeyMonitor(onFlags: { modifiers = $0 }, onOpen: { flags in
      guard openingEnabled else { return }
      workspace.finish(RawOpenShortcuts.mode(for: flags, defaultAsObject: workspace.defaultOpenAsObject))
    }, onSave: workspace.chooseExportDestination))
    .onAppear { modifiers = NSEvent.modifierFlags }
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
      modifiers = NSEvent.modifierFlags
    }
  }
}

enum RawOrientationShortcuts {
  static func turn(_ key: String?, flags: NSEvent.ModifierFlags) -> CanvasTurn? {
    switch (key, flags) {
    case ("[", .command), ("\u{F702}", [.command, .shift]): return .counterclockwise
    case ("]", .command), ("\u{F703}", [.command, .shift]): return .clockwise
    default: return nil
    }
  }
}

enum RawMaskingShortcut: Equatable {
  case linear, radial, addLinear, luminance, autoMask, repeatComponent, toggleOverlay, toggleGuides
  case invertGroup, invertComponent, deleteSelection

  static func action(_ key: String?, flags: NSEvent.ModifierFlags, renderedFilter: Bool = false) -> Self? {
    switch (key, flags.intersection([.command, .shift, .option, .control])) {
    case ("g", []) where renderedFilter, ("l", []) where !renderedFilter: .linear
    case ("j", []) where renderedFilter, ("r", []) where !renderedFilter: .radial
    case ("l", .shift): .addLinear
    case ("u", .shift): .luminance
    case ("w", []): .autoMask
    case ("n", []): .repeatComponent
    case ("y", []): .toggleOverlay
    case ("v", []): .toggleGuides
    case ("x", .option): .invertGroup
    case ("x", []): .invertComponent
    case ("\u{7f}", []), ("\u{8}", []): .deleteSelection
    default: nil
    }
  }
}

struct RawSourceKeyMonitor: NSViewRepresentable {
  var onFlags: ((NSEvent.ModifierFlags) -> Void)?
  var onOpen: ((NSEvent.ModifierFlags) -> Void)?
  var onSave: (() -> Void)?
  var onTurn: ((CanvasTurn) -> Bool)?
  var onSettingsKey: ((NSEvent) -> Bool)?
  var onMaskingKey: ((NSEvent) -> Bool)?

  func makeNSView(context: Context) -> MonitorView { MonitorView() }

  func updateNSView(_ view: MonitorView, context: Context) {
    view.onFlags = onFlags
    view.onOpen = onOpen
    view.onSave = onSave
    view.onTurn = onTurn
    view.onSettingsKey = onSettingsKey
    view.onMaskingKey = onMaskingKey
  }

  final class MonitorView: NSView {
    var onFlags: ((NSEvent.ModifierFlags) -> Void)?
    var onOpen: ((NSEvent.ModifierFlags) -> Void)?
    var onSave: (() -> Void)?
    var onTurn: ((CanvasTurn) -> Bool)?
    var onSettingsKey: ((NSEvent) -> Bool)?
    var onMaskingKey: ((NSEvent) -> Bool)?
    private var monitor: Any?

    override func viewWillMove(toWindow newWindow: NSWindow?) {
      if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
      if newWindow != nil {
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { [weak self] event in
          guard let self, let window, window.isKeyWindow, event.window === window else { return event }
          let modifiers: NSEvent.ModifierFlags = [.command, .shift, .option, .control]
          let flags = event.modifierFlags.intersection(modifiers)
          if event.type == .flagsChanged {
            onFlags?(flags)
          } else {
            let commandShortcut = flags.contains(.command) && !flags.contains(.control)
            if commandShortcut, onSettingsKey?(event) == true { return nil }
            let key = event.charactersIgnoringModifiers?.lowercased()
            let typing = window.firstResponder is NSTextView
            if !typing, onMaskingKey?(event) == true { return nil }
            if !event.isARepeat, let turn = RawOrientationShortcuts.turn(key, flags: flags), onTurn?(turn) == true {
              return nil
            }
            guard commandShortcut else { return event }
            switch key {
            case "o" where onOpen != nil:
              if !event.isARepeat { onOpen?(flags) }
              return nil
            case "s" where flags == .command && onSave != nil:
              if !event.isARepeat { onSave?() }
              return nil
            default:
              break
            }
          }
          return event
        }
      }
      super.viewWillMove(toWindow: newWindow)
    }
  }
}
