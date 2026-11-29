import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

/// The same detached recipe can be carried on the Mac pasteboard or passed to raw.synchronize.
struct RawSettingsRecipe: Codable, Sendable {
  struct SourceSize: Codable, Sendable {
    let width: Int
    let height: Int

    func isValid(forCrop: Bool) -> Bool {
      let dimensions = forCrop ? RawSourceIO.maximumDimension : Surface.maxDimension
      let pixels = forCrop ? RawSourceIO.maximumPixels : Surface.maxPixels
      return (1...dimensions).contains(width) && (1...dimensions).contains(height) && width <= pixels / height
    }
  }

  let settings: RawDevelopment
  let groups: [RawSettingsGroup]
  let sourceSize: SourceSize?
  let lensBlur: CameraRawLensBlurTransfer?
  static let maximumBytes = RawDevelopment.maximumSettingsJSONBytes
  private static let standardRecipeBytes = 32_768
  static let renderedGroups = RawSettingsGroup.filmstripGroups.filter { $0 != .sensor && $0 != .cropAndGeometry }

  init(from source: RawDevelopment, groups requested: Set<RawSettingsGroup>, sensor: RawSourceIO.Info?,
    renderedSize: SourceSize? = nil, focusOnSubject: Bool = false) throws {
    guard !requested.isEmpty else { throw CraftError.invalid("Select at least one Camera Raw settings group.") }
    var recipe = RawDevelopment().synchronizing(source, groups: requested)
    if recipe.geometry?.guided != nil { recipe.orientation = source.orientation }
    if let crop = recipe.crop, let sensor {
      let frame = RawCropSyncFrame(sensor)
      if source.orientation == nil {
        let orientation = frame.implicitOrientation
        recipe.crop = try orientation.inverse.converting(crop, in: orientation.size(frame.size))
        if let guides = recipe.geometry?.guided {
          recipe.geometry?.guided = try guides.reoriented(by: orientation.inverse.transform(width: 1, height: 1))
          recipe.orientation = orientation
        }
      }
    }
    if requested.contains(.masking) {
      let orientation = source.orientation ?? sensor?.sourceOrientation
      recipe.orientation = orientation ?? recipe.orientation
      if source.orientation == nil, let orientation, orientation != .up, let sensor {
        let frame = RawCropSyncFrame(sensor)
        let scale = orientation.size(frame.size).width / frame.size.width
        let transform = orientation.inverse.transform(width: 1, height: 1)
        recipe.localMasks = try recipe.localMasks?.map { try $0.transformed(transform, widthScale: scale) }
      }
    }
    if let sensor, recipe.crop != nil || requested.contains(.masking) {
      sourceSize = SourceSize(width: sensor.nativeWidth, height: sensor.nativeHeight)
    } else { sourceSize = requested.contains(.masking) ? renderedSize : nil }
    try recipe.validate()
    var optics = requested.contains(.lensBlur) ? source.adjustments.lensBlur.map(CameraRawLensBlurTransfer.init) : nil
    if focusOnSubject {
      guard optics != nil else { throw CraftError.invalid("Apply Lens Blur to the source photo before copying Subject Focus.") }
      optics?.focusOnSubject = true
    }
    try optics?.validate()
    lensBlur = optics
    settings = recipe
    groups = RawSettingsGroup.allCases.filter(requested.contains)
  }

  init(rendered settings: CameraRawSettings, groups: Set<RawSettingsGroup>, image: Surface?,
    focusOnSubject: Bool = false) throws {
    try self.init(rendered: settings, groups: groups,
      renderedSize: image.map { SourceSize(width: $0.width, height: $0.height) }, focusOnSubject: focusOnSubject)
  }

  init(rendered settings: CameraRawSettings, groups: Set<RawSettingsGroup>, renderedSize: SourceSize?,
    focusOnSubject: Bool = false) throws {
    try self.init(from: Self.renderedRecipe(settings), groups: groups.intersection(Self.renderedGroups),
      sensor: nil, renderedSize: renderedSize, focusOnSubject: focusOnSubject)
  }

  private static func renderedRecipe(_ settings: CameraRawSettings) -> RawDevelopment {
    var source = RawDevelopment()
    source.adjustments = settings
    source.adjustments.renderedMasks = nil
    source.localMasks = settings.renderedMasks
    return source
  }

  func applyingRenderedAdjustments(to base: CameraRawSettings, mayMask: Bool) throws -> CameraRawSettings {
    var supported = Set(groups).intersection(Self.renderedGroups)
    if !mayMask { supported.remove(.masking) }
    guard !supported.isEmpty else {
      throw CraftError.invalid("These settings require a compatible Camera Raw layer.")
    }
    var adjusted = Self.renderedRecipe(base).synchronizing(settings, groups: supported.subtracting([.masking])).adjustments
    adjusted.renderedMasks = base.renderedMasks
    return adjusted
  }

  func applying(toRendered base: CameraRawSettings, input: Surface, mode: RawMaskSyncMode,
    detector: any ForegroundDetecting = VisionForegroundDetector(),
    depthModel: URL? = CameraRawDepthAPI.configuredModel) async throws -> CameraRawSettings {
    var adjusted = try applyingRenderedAdjustments(to: base, mayMask: true)
    if groups.contains(.lensBlur) {
      adjusted.lensBlur = try lensBlur?.applying(to: base.lensBlur) {
        try Task.checkCancellation()
        guard let depthModel else {
          throw CraftError.invalid("This photo needs its own depth map. Import device depth or configure local depth estimation.")
        }
        return try CameraRawDepthIO.estimate(input, using: depthModel)
      }
      if lensBlur?.focusOnSubject == true, let lens = adjusted.lensBlur {
        adjusted.lensBlur = try await RawSourceIO.lensSubjectFocus(lens, in: .rendered(input), detector: detector)
      }
    }
    guard groups.contains(.masking) else { return adjusted }
    let target = Self.renderedRecipe(adjusted)
    let synchronized = try await RawSourceIO.synchronizingMasks(from: settings,
      sourceSize: sourceFrame?.geometrySize(for: settings.orientation), into: target,
      rendered: input, mode: mode, detector: detector)
    var result = synchronized.adjustments
    result.renderedMasks = synchronized.localMasks
    try result.validate()
    return result
  }

  var sourceFrame: RawCropSyncFrame? {
    sourceSize.map { RawCropSyncFrame(size: CGSize(width: $0.width, height: $0.height)) }
  }

  func applying(to target: RawDevelopment, sensor: RawSourceIO.Info?) throws -> RawDevelopment {
    try target.synchronizing(settings, groups: Set(groups), sensor: sensor, sourceFrame: sourceFrame)
  }

  static func decode(_ data: Data) throws -> Self {
    guard !data.isEmpty, data.count <= maximumBytes else {
      throw CraftError.invalid("Camera Raw clipboard settings exceed the settings size limit.")
    }
    let recipe = try JSONDecoder().decode(Self.self, from: data)
    try recipe.checkSize(data.count)
    guard !recipe.groups.isEmpty, Set(recipe.groups).count == recipe.groups.count,
      recipe.settings.adjustments.lensBlur == nil, recipe.lensBlur == nil || recipe.groups.contains(.lensBlur),
      recipe.sourceSize.map({ $0.isValid(forCrop: recipe.settings.crop != nil) && (recipe.groups.contains(.masking)
        || (recipe.groups.contains(.cropAndGeometry) && recipe.settings.crop != nil)) }) ?? true else {
      throw CraftError.invalid("The Camera Raw clipboard contains an invalid recipe.")
    }
    try recipe.settings.validate()
    try recipe.lensBlur?.validate()
    return recipe
  }

  func checkSize(_ bytes: Int) throws {
    let limit = groups.contains(.masking) ? Self.maximumBytes : Self.standardRecipeBytes
    guard (1...limit).contains(bytes) else {
      throw CraftError.invalid("Camera Raw clipboard settings exceed the settings size limit.")
    }
  }
}

@MainActor enum RawSettingsClipboard {
  static let type = NSPasteboard.PasteboardType("ca.forensicintelligence.photato.camera-raw-settings")

  static func write(_ recipe: RawSettingsRecipe, to pasteboard: NSPasteboard = .general) throws {
    let data = try JSONEncoder().encode(recipe)
    try recipe.checkSize(data.count)
    pasteboard.clearContents()
    guard pasteboard.setData(data, forType: type) else {
      throw CraftError.invalid("Camera Raw settings could not be written to the clipboard.")
    }
  }

  static func containsSettings(_ pasteboard: NSPasteboard = .general) -> Bool {
    pasteboard.availableType(from: [type]) != nil
  }

  static func read(from pasteboard: NSPasteboard = .general) throws -> RawSettingsRecipe? {
    guard let data = pasteboard.data(forType: type) else { return nil }
    return try RawSettingsRecipe.decode(data)
  }
}

struct RawSettingsClipboardControl: View {
  let groups: [RawSettingsGroup]
  let enabled: Bool
  let hasLensBlur: Bool
  let capture: (Set<RawSettingsGroup>, Bool) throws -> RawSettingsRecipe?
  let apply: (RawSettingsRecipe, RawMaskSyncMode) throws -> Void
  let requiresMaskDecision: (RawSettingsRecipe) -> Bool
  let showError: (String?) -> Void
  @State private var showingGroups = false
  @State private var draft = Set<RawSettingsGroup>()
  @State private var focusOnSubject = false
  @State private var pendingMasks: RawSettingsRecipe?

  private var defaults: Set<RawSettingsGroup> {
    RawSettingsGroup.filmstripDefaults.intersection(groups)
  }

  var body: some View {
    Menu("Edit Settings", systemImage: "clipboard") {
      Button("Copy Edit Settings") { copy(defaults) }
      Button("Copy Selected Edit Settings…", action: chooseGroups)
      Button("Paste Edit Settings") { paste() }
    }
    .labelStyle(.iconOnly)
    .help("Copy or paste Camera Raw adjustments.")
    .accessibilityLabel("Edit Settings")
    .disabled(!enabled)
    .popover(isPresented: $showingGroups) {
      VStack(alignment: .leading, spacing: 9) {
        Text("Copy Edit Settings").font(.headline)
        RawSettingsGroupPicker(groups: groups, selected: $draft)
        if draft.contains(.lensBlur) {
          Toggle("Focus on Subject", isOn: $focusOnSubject)
            .disabled(!hasLensBlur)
            .help("Detect the subject in each photo when the settings are pasted.")
        }
        Divider()
        HStack {
          Button("Cancel") { showingGroups = false }.keyboardShortcut(.cancelAction)
          Button("Copy") {
            copy(draft, focusOnSubject: draft.contains(.lensBlur) && hasLensBlur && focusOnSubject)
            showingGroups = false
          }
          .keyboardShortcut(.defaultAction)
          .disabled(draft.isEmpty || !enabled)
        }
      }
      .padding(15)
    }
    .alert("Mask Sync Options", isPresented: Binding(get: { pendingMasks != nil },
      set: { if !$0 { pendingMasks = nil } }), presenting: pendingMasks) { recipe in
        Button("Merge") { applyPasted(recipe, mode: .merge) }
        Button("Replace") { applyPasted(recipe, mode: .replace) }
        Button("Cancel", role: .cancel) {}
      } message: { _ in Text("The destination already has Camera Raw masks.") }
    .background(RawSourceKeyMonitor(onSettingsKey: handle))
  }

  private func chooseGroups() {
    draft = defaults
    focusOnSubject = false
    showingGroups = true
  }

  private func copy(_ chosen: Set<RawSettingsGroup>, focusOnSubject: Bool = false) {
    do {
      if let recipe = try capture(chosen, focusOnSubject) {
        try RawSettingsClipboard.write(recipe)
        showError(nil)
      }
    } catch { showError(error.localizedDescription) }
  }

  private func paste() {
    do {
      guard let recipe = try RawSettingsClipboard.read() else {
        throw CraftError.invalid("The clipboard has no Photato Camera Raw settings.")
      }
      if requiresMaskDecision(recipe) { pendingMasks = recipe }
      else { applyPasted(recipe, mode: .merge) }
    } catch { showError(error.localizedDescription) }
  }

  private func applyPasted(_ recipe: RawSettingsRecipe, mode: RawMaskSyncMode) {
    do {
      showError(nil)
      try apply(recipe, mode)
    } catch { showError(error.localizedDescription) }
  }

  private func handle(_ event: NSEvent) -> Bool {
    guard enabled, !showingGroups, !(event.window?.firstResponder is NSTextView) else { return false }
    let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
    let key = event.charactersIgnoringModifiers?.lowercased()
    switch (key, flags) {
    case ("c", .command):
      if !event.isARepeat { copy(defaults) }
    case ("c", [.command, .option]):
      if !event.isARepeat { chooseGroups() }
    case ("v", .command) where RawSettingsClipboard.containsSettings():
      if !event.isARepeat { paste() }
    default:
      return false
    }
    return true
  }
}

struct RawSettingsGroupPicker: View {
  let groups: [RawSettingsGroup]
  @Binding var selected: Set<RawSettingsGroup>

  var body: some View {
    ForEach(groups, id: \.self) { group in
      Toggle(group.rawValue, isOn: Binding(get: { selected.contains(group) }, set: { enabled in
        if enabled { selected.insert(group) } else { selected.remove(group) }
      }))
    }
    HStack {
      Button("Check All") { selected = Set(groups) }
      Button("Check None") { selected.removeAll() }
    }
  }
}
