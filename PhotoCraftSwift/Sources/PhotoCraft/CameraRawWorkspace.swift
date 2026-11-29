import AppKit
import CoreImage
import Observation
import PhotoCraftCore
import PhotoCraftImaging

@MainActor @Observable final class CameraRawWorkspace {
  struct Snapshot { var rgb: CameraRawSettings; var sensor: RawDevelopment? }
  var settings = CameraRawSettings()
  var sensorSettings: RawDevelopment?
  var sensorInfo: RawSourceIO.Info?
  var onSensorChange: ((RawDevelopment) -> Void)?
  @ObservationIgnored var onThumbnail: ((CGImage, RawDevelopment) -> Void)?
  private var snapshot: Snapshot { Snapshot(rgb:settings,sensor:sensorSettings) }
  var image: CGImage?
  var originalImage: CGImage?
  private(set) var guideLayout: RawGeometryLayout?
  private(set) var cropPreview: CGImage?
  private(set) var cropPreviewSize: CGSize = .zero
  private(set) var preparingCropPreview = false
  private(set) var cropPreviewError: String?
  private var cropEditorVisible = false
  @ObservationIgnored private var cropPreviewTask: Task<Void, Never>?
  @ObservationIgnored private var cropPreviewSettings: RawDevelopment?
  var histogram = [[Float]](repeating:[Float](repeating:0,count:256),count:3)
  var undoStates: [Snapshot] = []
  var redoStates: [Snapshot] = []
  var rendering = false
  var preview = true
  var zoom = 1.0
  var error: String?
  var task: Task<Void,Never>?
  var onChange: ((CameraRawSettings) -> Void)?
  @ObservationIgnored private(set) var sensorRaster: RawSourceIO.SensorRaster?
  private(set) var supportsRenderedMasking = false
  private(set) var usesReducedPreview = false
  @ObservationIgnored private var renderedMaskInput: Surface?
  @ObservationIgnored private var reducedRenderedMaskInput: Surface?
  @ObservationIgnored private var smartOverview: CameraRawSmartOverview?
  @ObservationIgnored private var renderedMaskSamples: RenderedCameraRawMaskSamples?
  @ObservationIgnored private(set) var developedRawPreview: CraftDocument?
  private var document: CraftDocument?
  private var draft: FilterDraft?
  private var retainRawOutput = false
  private var generation = 0
  private var closed = false
  private var sliderStart: Snapshot?
  @ObservationIgnored private var exposureDrag: CameraRawExposureDrag?
  @ObservationIgnored private var exposureFrameTask: Task<Void, Never>?
  @ObservationIgnored private var pendingExposure: Float?
  @ObservationIgnored private var automaticMaskTask: Task<Void, Never>?
  private(set) var automaticMaskRegion: RawAutomaticMask.Region?
  private(set) var automaticMaskError: String?
  @ObservationIgnored private var landscapeAnalysis: RawLandscapeAnalysis?
  private(set) var landscapeFeatures: Set<RawLandscapeFeature>?
  @ObservationIgnored private var peopleAnalysis: RawPeopleAnalysis?
  private(set) var peopleChoices: [RawPeopleChoice]?
  private(set) var peopleOptions: RawPeopleOptions?
  private(set) var pastingMasks = false
  @ObservationIgnored private var lensDepthTask: Task<Void, Never>?
  private(set) var preparingLensDepth = false
  private(set) var findingLensSubject = false
  private(set) var lensDepthError: String?
  var lensBlur: CameraRawLensBlurSettings? { (sensorSettings?.adjustments ?? settings).lensBlur }
  var supportsLensBlur: Bool { sensorSettings != nil || supportsRenderedMasking }
  var ready: Bool { !closed && image != nil && !rendering && error == nil && automaticMaskRegion == nil && !pastingMasks && !preparingLensDepth }
  var supportsMasking: Bool { sensorSettings != nil || supportsRenderedMasking }
  var maskLuminance: CameraRawScalarPlane? { sensorRaster?.luminance ?? renderedMaskSamples?.luminance }
  var maskColors: RawColorSamplePlane? { sensorRaster?.colorRangeSamples ?? renderedMaskSamples?.color }

  var maskRecipe: RawDevelopment {
    if let sensorSettings { return sensorSettings }
    var recipe = RawDevelopment()
    recipe.localMasks = settings.renderedMasks
    return recipe
  }

  func changeMaskRecipe(_ recipe: RawDevelopment) {
    if sensorSettings != nil {
      changeSensor(recipe)
    } else if supportsRenderedMasking {
      var rendered = settings
      rendered.renderedMasks = recipe.localMasks
      change(rendered)
    }
  }

  func prepare(document: CraftDocument, draft: FilterDraft, retainRawOutput: Bool = false) async {
    self.retainRawOutput = retainRawOutput
    cancelLensDepth()
    cancelAutomaticMask()
    endExposurePreview()
    sliderStart = nil
    task?.cancel()
    generation += 1
    let token = generation
    self.document = document
    self.draft = draft
    closed = false
    settings = draft.filter.cameraRaw ?? .init()
    sensorSettings = draft.rawDevelopment
    supportsRenderedMasking = draft.rawDevelopment == nil && document.colorMode == .rgb
      && draft.channelTarget == nil && draft.maskTarget == nil && draft.modeComponents.isEmpty && draft.inkTargets.isEmpty
    renderedMaskInput = nil
    reducedRenderedMaskInput = nil
    smartOverview = nil
    usesReducedPreview = false
    renderedMaskSamples = nil
    sensorInfo = nil
    sensorRaster = nil
    developedRawPreview = nil
    image = nil
    originalImage = nil
    guideLayout = nil
    cropPreviewTask?.cancel()
    cropPreviewSettings = nil
    cropPreview = nil
    cropPreviewSize = .zero
    preparingCropPreview = false
    cropPreviewError = nil
    if let object = document.layers.first(where: { $0.id == draft.id })?.smartObject,
      object.rawDevelopment != nil {
      do {
        let worker = Task.detached { try RawSourceIO.inspect(object.data, decoderVersion: object.rawDevelopment?.decoderVersion) }
        let info = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
        try Task.checkCancellation()
        guard !closed, token == generation else { return }
        sensorInfo = info
      } catch {
        guard !closed, token == generation, !Task.isCancelled else { return }
        self.error = error.localizedDescription
        rendering = false
        return
      }
    }
    refresh()
    await task?.value
  }
  func change(_ value: CameraRawSettings,remember: Bool = true) {
    do { try value.validate() } catch { self.error = error.localizedDescription; return }
    guard value.renderedMasks?.isEmpty != false || supportsRenderedMasking else {
      error = "Camera Raw masks require an RGB image layer."
      return
    }
    if value == settings { return }
    cancelAutomaticMask()
    if remember && sliderStart == nil { rememberUndo(snapshot) }
    settings = value; sensorSettings?.adjustments = value; error = nil; notify()
    if !previewExposure(value) { refresh() }
  }
  func loadSettings(_ data: Data, xmp: Bool,
    detector: any ForegroundDetecting = VisionForegroundDetector()) throws {
    if let sensorSettings {
      let value = try xmp ? CameraRawXMP.read(data, into: sensorSettings) : RawDevelopment.decodeJSON(data)
      error = nil
      changeSensor(value)
    } else if xmp, supportsRenderedMasking {
      let recipe = try CameraRawXMP.renderedRecipe(data, into: settings)
      error = nil
      if recipe.requiresDetection {
        guard ready, sliderStart == nil, hasRenderedMaskInput else {
          throw CraftError.invalid("Finish the current Camera Raw edit before loading automatic masks.")
        }
        beginMaskPaste { [weak self] in
          guard let self else { throw CancellationError() }
          let input = try await self.fullRenderedMaskInput()
          return try await recipe.resolving(on: input, detector: detector)
        } apply: { self.change($0) }
      } else {
        change(recipe.settings)
      }
    } else {
      let value = try xmp ? CameraRawXMP.read(data, into: settings) : CameraRawSettings.decodeJSON(data)
      error = nil
      change(value)
    }
  }
  var clipboardGroups: [RawSettingsGroup] {
    if sensorSettings != nil { return RawSettingsGroup.filmstripGroups }
    return RawSettingsRecipe.renderedGroups.filter {
      ($0 != .masking || supportsRenderedMasking) && ($0 != .lensBlur || supportsLensBlur)
    }
  }

  func copySettings(_ groups: Set<RawSettingsGroup>, focusOnSubject: Bool = false) throws -> RawSettingsRecipe? {
    guard !closed else { return nil }
    let selected = groups.intersection(clipboardGroups)
    if var sensorSettings {
      sensorSettings.adjustments = settings
      return try RawSettingsRecipe(from: sensorSettings, groups: selected, sensor: sensorInfo, focusOnSubject: focusOnSubject)
    }
    if let bounds = smartOverview?.bounds {
      return try RawSettingsRecipe(rendered: settings, groups: selected,
        renderedSize: .init(width: bounds.width, height: bounds.height), focusOnSubject: focusOnSubject)
    }
    return try RawSettingsRecipe(rendered: settings, groups: selected, image: renderedMaskInput, focusOnSubject: focusOnSubject)
  }

  func hasMaskPasteConflict(_ recipe: RawSettingsRecipe) -> Bool {
    recipe.groups.contains(.masking) && maskRecipe.localMasks?.isEmpty == false
  }

  func pasteSettings(_ recipe: RawSettingsRecipe, maskMode: RawMaskSyncMode = .merge,
    detector: any ForegroundDetecting = VisionForegroundDetector()) throws {
    guard !closed else { return }
    let transfersMasks = recipe.groups.contains(.masking)
    let transfersLens = recipe.groups.contains(.lensBlur)
    if let sensorSettings {
      let target = try recipe.applying(to: sensorSettings, sensor: sensorInfo)
      guard transfersMasks || transfersLens else { changeSensor(target); return }
      guard let document, let draft,
        let source = document.layers.first(where: { $0.id == draft.id })?.smartObject else { return }
      let model = transfersLens ? CameraRawDepthAPI.configuredModel : nil
      beginMaskPaste {
        var result = target
        if transfersLens {
          result = try await RawSourceIO.synchronizingLensBlur(recipe.lensBlur, into: result,
            data: source.data, depth: document.depth, model: model, detector: detector)
        }
        if transfersMasks {
          result = try await RawSourceIO.synchronizingMasks(from: recipe.settings,
            sourceSize: recipe.sourceFrame?.geometrySize(for: recipe.settings.orientation), into: result,
            data: source.data, depth: document.depth, mode: maskMode, detector: detector)
        }
        return result
      } apply: { self.changeSensor($0) }
    } else if transfersMasks && hasRenderedMaskInput || transfersLens && supportsLensBlur {
      let base = settings
      beginMaskPaste { [weak self] in
        guard let self else { throw CancellationError() }
        let input = try await self.fullRenderedMaskInput()
        return try await recipe.applying(toRendered: base, input: input, mode: maskMode, detector: detector)
      } apply: { self.change($0) }
    } else {
      if transfersLens {
        throw CraftError.invalid("Lens Blur settings require a compatible Camera Raw image.")
      }
      change(try recipe.applyingRenderedAdjustments(to: settings, mayMask: false))
    }
  }

  private func beginMaskPaste<Value: Sendable>(_ operation: @escaping @Sendable () async throws -> Value,
    apply: @escaping @MainActor (Value) -> Void) {
    guard ready, sliderStart == nil else { return }
    let token = generation
    pastingMasks = true
    automaticMaskError = nil
    automaticMaskTask = Task {
      let worker = Task.detached(priority: .userInitiated, operation: operation)
      do {
        let result = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
        try Task.checkCancellation()
        guard !closed, generation == token else { return }
        automaticMaskTask = nil
        pastingMasks = false
        apply(result)
      } catch {
        guard !closed, generation == token, !Task.isCancelled else { return }
        automaticMaskError = error.localizedDescription
        automaticMaskTask = nil
        pastingMasks = false
      }
    }
  }

  func settingsData(xmp: Bool, portableDetectorRecipes: Bool = false) throws -> Data {
    if portableDetectorRecipes {
      guard xmp, supportsRenderedMasking else {
        throw CraftError.unsupported("Adobe detector presets require a rendered RGB layer.")
      }
      return try CameraRawXMP.writeRenderedPreset(settings)
    }
    if let sensorSettings {
      guard xmp else { return try JSONEncoder().encode(sensorSettings) }
      let dimensions: (width: Int, height: Int)?
      if let sensorRaster { dimensions = (sensorRaster.width, sensorRaster.height) }
      else if let guideLayout { dimensions = (guideLayout.width, guideLayout.height) }
      else { dimensions = sensorInfo.map { ($0.nativeWidth, $0.nativeHeight) } }
      return try CameraRawXMP.write(sensorSettings, sourceDimensions: dimensions)
    }
    return try xmp ? CameraRawXMP.write(settings) : JSONEncoder().encode(settings)
  }
  var dngSource: SmartObject? {
    guard let draft, let document,
      let object = document.layers.first(where: { $0.id == draft.id })?.smartObject,
      object.mediaType == "image/x-adobe-dng", !object.data.isEmpty else { return nil }
    return object
  }

  func rememberUndo(_ value: Snapshot) {
    undoStates.append(value); if undoStates.count > 100 { undoStates.removeFirst() }; redoStates.removeAll()
  }
  func slider(_ editing: Bool, liveExposure: Bool = false) {
    if editing {
      sliderStart = snapshot
      if liveExposure, sensorSettings != nil, ready, preview, let image {
        exposureDrag = CameraRawExposureDrag(image: image, originalExposure: settings.exposure)
      }
    } else if let before = sliderStart {
      sliderStart = nil
      let usedQuickPreview = exposureDrag != nil && rendering
      if before.rgb != settings || before.sensor != sensorSettings { rememberUndo(before) }
      if usedQuickPreview { refresh(keepingExposurePreview: true) }
      else { endExposurePreview() }
    }
  }

  private func previewExposure(_ value: CameraRawSettings) -> Bool {
    guard let exposureDrag, let original = sliderStart?.rgb, preview else { return false }
    var revised = value
    revised.exposure = original.exposure
    guard revised == original else { return false }
    rendering = true
    developedRawPreview = nil
    pendingExposure = value.exposure
    if exposureFrameTask == nil {
      exposureFrameTask = Task { [weak self] in
        guard let self else { return }
        while let exposure = self.pendingExposure {
          self.pendingExposure = nil
          let frame = await exposureDrag.render(exposure)
          guard !Task.isCancelled, self.exposureDrag === exposureDrag else { return }
          if let frame { self.image = frame }
        }
        self.exposureFrameTask = nil
      }
    }
    return true
  }

  private func endExposurePreview() {
    exposureFrameTask?.cancel()
    exposureFrameTask = nil
    pendingExposure = nil
    exposureDrag = nil
  }

  private func notify() { onChange?(settings); if let sensorSettings { onSensorChange?(sensorSettings) } }

  func changeLensBlur(_ lens: CameraRawLensBlurSettings?) {
    if var sensor = sensorSettings {
      sensor.adjustments.lensBlur = lens
      changeSensor(sensor)
    } else if supportsRenderedMasking {
      var rendered = settings
      rendered.lensBlur = lens
      change(rendered)
    }
  }

  func focusLens(in area: CGRect) {
    guard let lensBlur, let guideLayout else { return }
    do {
      let focused = try lensBlur.focused(in: area) { try? guideLayout.source($0) }
      changeLensBlur(focused)
      lensDepthError = nil
    } catch {
      lensDepthError = error.localizedDescription
    }
  }

  func focusLensSubject(using detector: any ForegroundDetecting) {
    guard ready, let lens = lensBlur, let layout = guideLayout else { return }
    let token = generation
    preparingLensDepth = true
    findingLensSubject = true
    lensDepthError = nil
    lensDepthTask = Task {
      defer {
        if !Task.isCancelled {
          preparingLensDepth = false
          findingLensSubject = false
          lensDepthTask = nil
        }
      }
      do {
        let source = try await maskDetectionSource()
        let focused = try await RawSourceIO.lensSubjectFocus(lens, in: source, layout: layout, detector: detector)
        try Task.checkCancellation()
        guard !closed, generation == token, lensBlur == lens else { return }
        changeLensBlur(focused)
      } catch {
        if !Task.isCancelled, generation == token { lensDepthError = error.localizedDescription }
      }
    }
  }

  func refineLens(_ stroke: RawBrushMask.Stroke, mode: CameraRawLensRefinement.Mode) {
    guard var lens = lensBlur, !preparingLensDepth else { return }
    var strokes = lens.refinements ?? []
    strokes.append(CameraRawLensRefinement(mode: mode, stroke: stroke))
    lens.refinements = strokes
    do {
      try lens.validate()
      changeLensBlur(lens)
      lensDepthError = nil
    } catch {
      lensDepthError = error.localizedDescription
    }
  }

  func clearLensRefinements() {
    guard var lens = lensBlur, lens.refinements?.isEmpty == false else { return }
    lens.refinements = nil
    changeLensBlur(lens)
  }

  var hasImportedDeviceDepth: Bool { draft?.renderedDeviceDepth != nil }

  func useImportedDeviceDepth() {
    guard ready, let depth = draft?.renderedDeviceDepth else { return }
    do {
      try activateLensDepth(depth)
      lensDepthError = nil
    } catch {
      lensDepthError = error.localizedDescription
    }
  }

  private func activateLensDepth(_ depth: CameraRawDepthMap) throws {
    var lens = CameraRawLensBlurSettings(depth: depth)
    if depth.depth(at: PathPoint(0.5, 0.5)) != nil {
      lens = try lens.focused(at: PathPoint(0.5, 0.5))
    }
    changeLensBlur(lens)
  }

  func importLensDepth(from url: URL, estimate: Bool) {
    guard supportsLensBlur, ready, !preparingLensDepth else { return }
    let token = generation
    let sensor = sensorRaster
    preparingLensDepth = true
    lensDepthError = nil
    lensDepthTask = Task {
      defer {
        if !Task.isCancelled {
          preparingLensDepth = false
          lensDepthTask = nil
        }
      }
      do {
        let input: Surface? = sensor == nil ? try await fullRenderedMaskInput() : nil
        guard !closed, generation == token else { return }
        let worker = Task.detached(priority: .userInitiated) {
          let accessed = url.startAccessingSecurityScopedResource()
          defer { if accessed { url.stopAccessingSecurityScopedResource() } }
          try Task.checkCancellation()
          if estimate {
            if let sensor { return try RawSourceIO.estimateLensDepth(in: sensor, using: url) }
            guard let input else { throw CraftError.invalid("Camera Raw has no depth estimation input.") }
            return try CameraRawDepthIO.estimate(input, using: url)
          }
          guard let fileBytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
            fileBytes > 0, fileBytes <= CameraRawDepthIO.maximumImageBytes else {
            throw CraftError.invalid("Choose a depth image within the 96 MiB import limit.")
          }
          let decoded = try CameraRawDepthIO.embedded(in: Data(contentsOf: url, options: .mappedIfSafe))
          guard let width = sensor?.width ?? input?.width, let height = sensor?.height ?? input?.height,
                abs(Double(width * decoded.height) / Double(height * decoded.width) - 1) < 0.02 else {
            throw CraftError.invalid("Choose the depth image for this photo, with matching orientation and proportions.")
          }
          return decoded.map
        }
        let depth = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
        try Task.checkCancellation()
        guard !closed, generation == token else { return }
        try activateLensDepth(depth)
      } catch {
        if !Task.isCancelled, generation == token { lensDepthError = error.localizedDescription }
      }
    }
  }

  func cancelLensDepth() {
    lensDepthTask?.cancel()
    lensDepthTask = nil
    preparingLensDepth = false
    findingLensSubject = false
    lensDepthError = nil
  }
  private var hasRenderedMaskInput: Bool { renderedMaskInput != nil || smartOverview != nil }
  private var hasMaskDetectionSource: Bool { sensorRaster != nil || hasRenderedMaskInput }

  private func fullRenderedMaskInput() async throws -> Surface {
    if let renderedMaskInput { return renderedMaskInput }
    guard let smartOverview, let draft, let document else {
      throw CraftError.invalid("Camera Raw has no rendered mask source.")
    }
    let token = generation, bounds = smartOverview.bounds
    let worker = Task.detached(priority: .userInitiated) {
      guard case .raster(let pixels) = try draft.inputLayer(in: document).content,
        pixels.width == bounds.width, pixels.height == bounds.height else {
        throw CraftError.invalid("The Smart Filter mask source has changed dimensions.")
      }
      return pixels
    }
    let input = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
    try Task.checkCancellation()
    guard !closed, token == generation else { throw CancellationError() }
    renderedMaskInput = input
    return input
  }

  private func maskDetectionSource() async throws -> RawSourceIO.MaskDetectionSource {
    if let sensorRaster, let sensorSettings {
      return .sensor(sensorRaster, orientation: sensorSettings.orientation)
    }
    return .rendered(try await fullRenderedMaskInput())
  }

  func addAutomaticMask(_ edit: RawAutomaticMaskEdit, detector: any ForegroundDetecting = VisionForegroundDetector(),
    didAdd: @escaping @MainActor (UUID, UUID) -> Void) {
    guard ready, sliderStart == nil, hasMaskDetectionSource else { return }
    automaticMaskError = nil
    let current = maskRecipe
    let token = generation
    automaticMaskRegion = edit.region
    automaticMaskTask = Task {
      do {
        try edit.validate(in: current)
        let source = try await maskDetectionSource()
        let coverage = try await RawSourceIO.automaticMask(edit.region, in: source, objectGuide: edit.objectGuide, detector: detector)
        try Task.checkCancellation()
        guard !closed, generation == token, maskRecipe == current else { return }
        let updated = try edit.applying(coverage, to: current)
        automaticMaskTask = nil
        automaticMaskRegion = nil
        changeMaskRecipe(updated.settings)
        didAdd(updated.group, updated.component)
      } catch {
        guard !closed, generation == token, !Task.isCancelled else { return }
        automaticMaskError = error.localizedDescription
        automaticMaskRegion = nil
        automaticMaskTask = nil
      }
    }
  }

  func analyzeLandscape() {
    guard ready, sliderStart == nil, hasMaskDetectionSource else { return }
    cancelAutomaticMask()
    let current = maskRecipe
    let token = generation
    automaticMaskRegion = .landscape
    automaticMaskTask = Task {
      do {
        let source = try await maskDetectionSource()
        let analysis = try await RawSourceIO.analyzeLandscape(in: source)
        try Task.checkCancellation()
        guard !closed, generation == token, maskRecipe == current else { return }
        guard !analysis.features.isEmpty else { throw CraftError.invalid("No Landscape features were detected in this photo.") }
        landscapeAnalysis = analysis
        landscapeFeatures = analysis.features
        automaticMaskRegion = nil
        automaticMaskTask = nil
      } catch {
        guard !closed, generation == token, !Task.isCancelled else { return }
        cancelAutomaticMask()
        automaticMaskError = error.localizedDescription
      }
    }
  }

  func landscapePreview(_ features: Set<RawLandscapeFeature>) -> RawLocalMask? {
    try? landscapeAnalysis?.preview(for: features)
  }

  func addLandscapeMask(_ edit: RawLandscapeMaskEdit, didAdd: @escaping @MainActor (UUID, UUID) -> Void) {
    guard ready, let analysis = landscapeAnalysis else { return }
    automaticMaskError = nil
    let current = maskRecipe
    let token = generation
    automaticMaskRegion = .landscape
    automaticMaskTask = Task {
      do {
        try edit.validate(in: current)
        let masks = try await analysis.coverage(for: edit.componentFeatures)
        try Task.checkCancellation()
        guard !closed, generation == token, maskRecipe == current else { return }
        let result = try edit.applying(masks, to: current)
        automaticMaskTask = nil
        automaticMaskRegion = nil
        changeMaskRecipe(result.settings)
        didAdd(result.group, result.component)
      } catch {
        guard !closed, generation == token, !Task.isCancelled else { return }
        automaticMaskError = error.localizedDescription
        automaticMaskRegion = nil
        automaticMaskTask = nil
      }
    }
  }

  func analyzePeople(didFind: (@MainActor ([RawPeopleChoice]) -> Void)? = nil) {
    guard ready, sliderStart == nil, hasMaskDetectionSource else { return }
    cancelAutomaticMask()
    let current = maskRecipe
    let token = generation
    automaticMaskRegion = .people
    automaticMaskTask = Task {
      do {
        let source = try await maskDetectionSource()
        let analysis = try await RawSourceIO.analyzePeople(in: source)
        try Task.checkCancellation()
        guard !closed, generation == token, maskRecipe == current else { return }
        guard !analysis.choices.isEmpty else { throw CraftError.invalid("No people were detected in this photo.") }
        peopleAnalysis = analysis
        peopleChoices = analysis.choices
        automaticMaskRegion = nil
        automaticMaskTask = nil
        didFind?(analysis.choices)
      } catch {
        guard !closed, generation == token, !Task.isCancelled else { return }
        cancelAutomaticMask()
        automaticMaskError = error.localizedDescription
      }
    }
  }

  func choosePeople(_ choice: RawPeopleChoice, didPrepare: @escaping @MainActor () -> Void) {
    guard let analysis = peopleAnalysis, !closed, !rendering else { return }
    automaticMaskTask?.cancel()
    automaticMaskError = nil
    peopleOptions = nil
    let current = maskRecipe
    let token = generation
    automaticMaskRegion = .people
    automaticMaskTask = Task {
      do {
        let options = try await analysis.options(personIndex: choice.personIndex)
        try Task.checkCancellation()
        guard !closed, generation == token, maskRecipe == current else { return }
        peopleOptions = options
        automaticMaskRegion = nil
        automaticMaskTask = nil
        didPrepare()
      } catch {
        guard !closed, generation == token, !Task.isCancelled else { return }
        automaticMaskError = error.localizedDescription
        automaticMaskRegion = nil
        automaticMaskTask = nil
      }
    }
  }

  func addPeopleMask(_ edit: RawPeopleMaskEdit, didAdd: @escaping @MainActor (UUID, UUID) -> Void) {
    guard ready, let analysis = peopleAnalysis else { return }
    automaticMaskError = nil
    let current = maskRecipe
    let token = generation
    automaticMaskRegion = .people
    automaticMaskTask = Task {
      do {
        let result = try await analysis.apply(edit, to: current)
        try Task.checkCancellation()
        guard !closed, generation == token, maskRecipe == current else { return }
        automaticMaskTask = nil
        automaticMaskRegion = nil
        changeMaskRecipe(result.settings)
        didAdd(result.group, result.component)
      } catch {
        guard !closed, generation == token, !Task.isCancelled else { return }
        automaticMaskError = error.localizedDescription
        automaticMaskRegion = nil
        automaticMaskTask = nil
      }
    }
  }

  func cancelAutomaticMask() {
    automaticMaskTask?.cancel()
    automaticMaskTask = nil
    automaticMaskRegion = nil
    pastingMasks = false
    automaticMaskError = nil
    landscapeAnalysis = nil
    landscapeFeatures = nil
    peopleAnalysis = nil
    peopleChoices = nil
    peopleOptions = nil
  }

  func changeSensor(_ value: RawDevelopment,remember: Bool = true) {
    do { try value.validate() } catch { self.error = error.localizedDescription; return }
    guard sensorSettings != value else { return }
    if remember && sliderStart == nil { rememberUndo(snapshot) }
    sensorSettings = value; settings = value.adjustments; error = nil; notify(); refresh()
  }
  func reset() { if sensorSettings != nil { changeSensor(.init()) } else { change(.init()) } }
  private func restore(_ state: Snapshot) { settings = state.rgb; sensorSettings = state.sensor; error = nil; notify(); refresh() }
  func undo() { guard let value = undoStates.popLast() else { return }; redoStates.append(snapshot); restore(value) }
  func redo() { guard let value = redoStates.popLast() else { return }; undoStates.append(snapshot); restore(value) }
  func showCropEditor(_ visible: Bool) {
    guard cropEditorVisible != visible else { return }
    cropEditorVisible = visible
    if visible { refreshCropPreview() }
    else {
      cropPreviewTask?.cancel()
      cropPreviewTask = nil
      cropPreviewSettings = nil
      cropPreview = nil
      cropPreviewSize = .zero
      preparingCropPreview = false
      cropPreviewError = nil
    }
  }

  func turn(_ turn: CanvasTurn) {
    guard let settings = sensorSettings, let info = sensorInfo else { return }
    let extent = sensorRaster.map { CGSize(width: $0.width, height: $0.height) }
    do {
      changeSensor(try RawSourceIO.turning(turn, settings: settings, sensor: info, displayedSensorSize: extent))
    } catch {
      self.error = error.localizedDescription
    }
  }

  func changeCrop(_ value: RawCropBounds?) {
    guard var settings = sensorSettings else { return }
    if value == nil, settings.geometry?.constrainCrop == true {
      settings.geometry?.constrainCrop = false
    }
    settings.crop = value
    changeSensor(settings)
  }

  private func refreshCropPreview() {
    guard cropEditorVisible, !closed, let document, var draft, var settings = sensorSettings else { return }
    settings.crop = nil
    settings.geometry?.constrainCrop = false
    guard cropPreviewSettings != settings else { return }
    cropPreviewTask?.cancel()
    cropPreviewSettings = settings
    cropPreviewError = nil

    // When the ordinary preview is already the full frame, reuse it.
    if settings == sensorSettings, !rendering, let image, let guideLayout {
      cropPreview = image
      cropPreviewSize = guideLayout.outputSize
      preparingCropPreview = false
      return
    }

    cropPreview = nil
    preparingCropPreview = true
    draft.rawDevelopment = settings
    draft.filter.cameraRaw = settings.adjustments
    let request = draft
    let requestedSettings = settings
    let sensor = sensorRaster
    cropPreviewTask = Task {
      do {
        let worker = Task.detached(priority: .userInitiated) {
          let prepared = try request.preparedCommand(in: document, reusing: sensor)
          var updated = document
          try prepared.command.apply(to: &updated)
          guard let layer = updated.layers.first(where: { $0.id == request.id }),
            case .raster(let pixels) = layer.content else { throw CraftError.invalid("The RAW crop preview is unavailable.") }
          let overview = try RasterPreviewRequest.overview(width: pixels.width, height: pixels.height)
          let preview = try ColorManagement.displayImage(overview.reducing(pixels), in: document)
          return (image: preview, size: CGSize(width: pixels.width, height: pixels.height))
        }
        let result = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
        try Task.checkCancellation()
        guard cropEditorVisible, !closed, cropPreviewSettings == requestedSettings else { return }
        cropPreview = result.image
        cropPreviewSize = result.size
        preparingCropPreview = false
      } catch {
        guard !Task.isCancelled, cropEditorVisible, !closed, cropPreviewSettings == requestedSettings else { return }
        cropPreviewSettings = nil
        cropPreviewError = error.localizedDescription
        preparingCropPreview = false
      }
    }
  }

  private nonisolated static func renderedFilterLayerPreview(_ draft: FilterDraft,
    in document: CraftDocument, edited: CraftDocument, enabled: Bool, cachedInput: Surface?)
    throws -> (original: Surface, edited: Surface)? {
    guard enabled, let target = edited.layers.first(where: { $0.id == draft.id }) else { return nil }
    let input: Surface
    if let cachedInput {
      input = cachedInput
    } else {
      guard case .raster(let raster) = try draft.inputLayer(in: document).content else { return nil }
      input = raster
    }
    let rendered = target.smartObject == nil ? target : try SmartObjectIO.renderedLayer(target, in: edited)
    guard case .raster(let output) = rendered.content,
      input.width == output.width, input.height == output.height else { return nil }
    return (input, output)
  }

  func refresh(keepingExposurePreview: Bool = false) {
    guard !closed, let document, var draft else { return }
    if !keepingExposurePreview { endExposurePreview() }
    cancelAutomaticMask()
    refreshCropPreview()
    task?.cancel(); generation += 1; let token = generation
    draft.filter.cameraRaw = settings; draft.rawDevelopment = sensorSettings
    let request = draft, needsOriginal = originalImage == nil
    let cachedSensor = sensorRaster
    let inspectedSensor = sensorInfo
    let usesRenderedMaskPreview = supportsRenderedMasking
    let cachedMaskInput = renderedMaskInput
    let cachedReducedInput = reducedRenderedMaskInput
    let cachedSmartOverview = smartOverview
    let cachedMaskSamples = renderedMaskSamples
    let retainRawOutput = self.retainRawOutput
    let includesThumbnail = onThumbnail != nil
    developedRawPreview = nil
    rendering = true; error = nil
    task = Task {
      do {
        try await Task.sleep(for:.milliseconds(80))
        let worker = Task.detached(priority: .userInitiated) {
          let hasDevelopedOriginal = retainRawOutput && needsOriginal && request.rawDevelopment != nil
            && document.width * document.height > Surface.maximumDensePixels && document.layers.count == 1
            && document.layers[0].id == request.id && document.layers[0].smartObject?.rawDevelopment == request.rawDevelopment
          var edited = document
          let renderedSensor: RawSourceIO.SensorRaster?
          let layerPreview: (original: Surface, edited: Surface)?
          let previewSource: Surface?
          let smartPreview: CameraRawSmartOverview?
          if usesRenderedMaskPreview,
            let overview = try cachedSmartOverview ?? CameraRawSmartOverview.prepare(request, in: document) {
            layerPreview = (original: overview.original, edited: try overview.applying(request.filter))
            smartPreview = overview
            previewSource = nil
            renderedSensor = nil
          } else if usesRenderedMaskPreview, let layer = document.layers.first(where: { $0.id == request.id }),
            layer.smartObject == nil, case .raster(let input) = layer.content,
            input.width > RasterFilterEngine.maximumPixels / input.height
              || ((request.filter.cameraRaw?.lensBlur?.amount ?? 0) > 0 && max(input.width, input.height) > 1280) {
            let reduced: Surface
            if let cachedReducedInput {
              reduced = cachedReducedInput
            } else {
              let overview = try RasterPreviewRequest.overview(width: input.width, height: input.height,
                maximumSide: 1280)
              reduced = try overview.reducing(input).converted(to: input.depth)
            }
            let sx = Double(input.width) / Double(reduced.width)
            let sy = Double(input.height) / Double(reduced.height)
            let mapping = Transform2D(a: sx, b: 0, c: 0, d: sy, tx: 0, ty: 0)
            let developed = try CameraRawEngine.develop(reduced, settings: request.filter.cameraRaw ?? .init())
            let applied = try RasterFilterEngine.composeCameraRaw(developed, over: reduced, layer: layer,
              in: document, sampleToLayer: mapping)
            layerPreview = (original: reduced, edited: applied)
            previewSource = input
            smartPreview = nil
            renderedSensor = nil
          } else {
            smartPreview = nil
            if hasDevelopedOriginal {
              renderedSensor = nil
            } else {
              let prepared = try request.preparedCommand(in: document, reusing: cachedSensor)
              try prepared.command.apply(to: &edited)
              if retainRawOutput, request.rawDevelopment != nil, edited.layers.count == 1,
                case .raster(let raster) = edited.layers[0].content,
                raster.width != edited.width || raster.height != edited.height {
                edited.width = raster.width
                edited.height = raster.height
                edited.layers[0].x = 0
                edited.layers[0].y = 0
                edited.layers[0].affine = nil
                try edited.validate()
              }
              renderedSensor = prepared.sensor
            }
            layerPreview = try Self.renderedFilterLayerPreview(request, in: document, edited: edited,
              enabled: usesRenderedMaskPreview, cachedInput: cachedMaskInput)
            previewSource = nil
          }
          let pixels = try layerPreview?.edited ?? Renderer.composite(edited)
          func display(_ surface: Surface) throws -> CGImage {
            guard surface.width * surface.height > Surface.maximumDensePixels else {
              return try ColorManagement.displayImage(surface, in: document)
            }
            let preview = try RasterPreviewRequest.overview(width: surface.width, height: surface.height)
            return try ColorManagement.displayImage(preview.reducing(surface), in: document)
          }
          let before = needsOriginal
            ? try display(layerPreview?.original ?? (hasDevelopedOriginal ? pixels : Renderer.composite(document))) : nil
          var bins = [[Float]](repeating:[Float](repeating:0,count:256),count:3)
          if pixels.tileCount == 0 {
            let sample = pixels.pixel(x: 0, y: 0)
            for channel in 0..<3 { bins[channel][Int(unit(sample.rgb[channel]) * 255)] = sample.a }
          } else {
            let step = max(1, Int(sqrt(Double(pixels.width * pixels.height) / 262144)))
            for y in stride(from: 0, to: pixels.height, by: step) {
              try Task.checkCancellation()
              for x in stride(from: 0, to: pixels.width, by: step) {
                let sample = pixels.pixel(x: x, y: y)
                for channel in 0..<3 { bins[channel][Int(unit(sample.rgb[channel]) * 255)] += sample.a }
              }
            }
          }
          let maximum = max(1,bins.flatMap { $0 }.max() ?? 1)
          bins = bins.map { $0.map { $0/maximum } }
          let image = try display(pixels)
          let guideLayout: RawGeometryLayout?
          if retainRawOutput, let settings = edited.layers.first?.smartObject?.rawDevelopment,
            let width = renderedSensor?.width ?? inspectedSensor?.nativeWidth,
            let height = renderedSensor?.height ?? inspectedSensor?.nativeHeight {
            guideLayout = try RawGeometryRenderer.layout(width: width, height: height,
              geometry: settings.geometry, crop: settings.crop).oriented(settings.orientation)
          } else if let bounds = smartPreview?.bounds {
            guideLayout = try RawGeometryRenderer.layout(width: bounds.width,
              height: bounds.height, geometry: nil, crop: nil)
          } else if let source = previewSource ?? layerPreview?.original {
            guideLayout = try RawGeometryRenderer.layout(width: source.width,
              height: source.height, geometry: nil, crop: nil)
          } else { guideLayout = nil }
          var maskSamples = cachedMaskSamples
          if let input = layerPreview?.original, let masks = request.filter.cameraRaw?.renderedMasks {
            let needsLight = masks.contains(where: \.requiresLuminance)
            let needsColors = masks.contains(where: \.requiresColorSamples)
            if (needsLight && maskSamples?.luminance == nil) || (needsColors && maskSamples?.color == nil) {
              maskSamples = try RenderedCameraRawMaskSamples(input,
                needsLuminance: needsLight || maskSamples?.luminance != nil,
                needsColor: needsColors || maskSamples?.color != nil)
            }
          }
          let thumbnail = includesThumbnail ? Self.thumbnail(from: image) : nil
          return (image: image, thumbnail: thumbnail, guideLayout: guideLayout,
            original: before, histogram: bins, sensor: renderedSensor,
            upright: edited.layers.first(where: { $0.id == request.id })?.smartObject?.rawDevelopment?.geometry?.upright,
            rawOutput: retainRawOutput && request.rawDevelopment != nil ? edited : nil,
            maskInput: smartPreview == nil ? (previewSource ?? layerPreview?.original) : cachedMaskInput,
            maskSamples: maskSamples, reducedInput: previewSource == nil ? nil : layerPreview?.original,
            smartOverview: smartPreview)
        }
        let result = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
        try Task.checkCancellation(); guard !closed, token == generation else { return }
        endExposurePreview()
        image = result.image
        guideLayout = result.guideLayout
        if let thumbnail = result.thumbnail, let settings = request.rawDevelopment {
          onThumbnail?(thumbnail, settings)
        }
        if let before = result.original { originalImage = before }
        histogram = result.histogram
        sensorRaster = result.sensor
        renderedMaskInput = result.maskInput
        renderedMaskSamples = result.maskSamples
        reducedRenderedMaskInput = result.reducedInput
        smartOverview = result.smartOverview
        usesReducedPreview = result.reducedInput != nil || result.smartOverview != nil
        developedRawPreview = result.rawOutput
        if let upright = result.upright, sensorSettings?.geometry?.upright?.projection == nil,
          sensorSettings?.geometry?.upright?.mode == upright.mode {
          sensorSettings?.geometry?.upright = upright
          notify()
        }
        if let sensor = result.sensor { sensorInfo = sensor.info }
        rendering = false
      } catch {
        guard !closed, token == generation else { return }
        endExposurePreview()
        rendering = false
        if !Task.isCancelled { self.error = error.localizedDescription }
      }
    }
  }
  private nonisolated static func thumbnail(from image: CGImage) -> CGImage? {
    let longest = max(image.width, image.height)
    guard longest > 288 else { return image }
    let width = max(1, image.width * 288 / longest)
    let height = max(1, image.height * 288 / longest)
    guard let color = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: 0, space: color, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()
  }

  func canOpen(in current: CraftDocument) -> Bool {
    ready && developedRawPreview != nil && document == current
  }

  func close() {
    cancelLensDepth()
    cancelAutomaticMask()
    endExposurePreview()
    sliderStart = nil
    showCropEditor(false)
    closed = true; generation += 1; task?.cancel(); task = nil; sensorRaster = nil; developedRawPreview = nil
    renderedMaskInput = nil
    reducedRenderedMaskInput = nil
    smartOverview = nil
    usesReducedPreview = false
    renderedMaskSamples = nil
    rendering = false; onChange = nil; onSensorChange = nil; onThumbnail = nil
  }
}
