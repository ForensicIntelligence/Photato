import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

/// The same detached recipe can be carried on the Mac pasteboard or passed to raw.synchronize.
struct RawSettingsRecipe: Codable, Sendable {
  struct SourceSize: Codable, Sendable {
    let width: Int
    let height: Int

    var isValid: Bool {
      (1...RawSourceIO.maximumDimension).contains(width)
        && (1...RawSourceIO.maximumDimension).contains(height)
        && width * height <= RawSourceIO.maximumPixels
    }
  }

  let settings: RawDevelopment
  let groups: [RawSettingsGroup]
  let sourceSize: SourceSize?
  static let maximumBytes = RawDevelopment.maximumSettingsJSONBytes
  private static let standardRecipeBytes = 32_768

  init(from source: RawDevelopment, groups requested: Set<RawSettingsGroup>, sensor: RawSourceIO.Info?) throws {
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
    } else { sourceSize = nil }
    try recipe.validate()
    settings = recipe
    groups = RawSettingsGroup.allCases.filter(requested.contains)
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
      recipe.sourceSize.map({ $0.isValid && (recipe.groups.contains(.masking)
        || (recipe.groups.contains(.cropAndGeometry) && recipe.settings.crop != nil)) }) ?? true else {
      throw CraftError.invalid("The Camera Raw clipboard contains an invalid recipe.")
    }
    try recipe.settings.validate()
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
  let capture: (Set<RawSettingsGroup>) throws -> RawSettingsRecipe?
  let apply: (RawSettingsRecipe, RawMaskSyncMode) throws -> Void
  let requiresMaskDecision: (RawSettingsRecipe) -> Bool
  let showError: (String?) -> Void
  @State private var showingGroups = false
  @State private var draft = Set<RawSettingsGroup>()
  @State private var pendingMasks: RawSettingsRecipe?

  private var defaults: Set<RawSettingsGroup> {
    RawSettingsGroup.filmstripDefaults.intersection(groups)
  }

  var body: some View {
    Menu("Edit Settings", systemImage: "clipboard") {
      Button("Copy Settings") { copy(defaults) }
      Button("Copy Selected Settings…", action: chooseGroups)
      Button("Paste Settings") { paste() }
    }
    .labelStyle(.iconOnly)
    .help("Copy or paste Camera Raw adjustments.")
    .accessibilityLabel("Edit Settings")
    .disabled(!enabled)
    .popover(isPresented: $showingGroups) {
      VStack(alignment: .leading, spacing: 9) {
        Text("Copy Edit Settings").font(.headline)
        RawSettingsGroupPicker(groups: groups, selected: $draft)
        Divider()
        HStack {
          Button("Cancel") { showingGroups = false }.keyboardShortcut(.cancelAction)
          Button("Copy") {
            copy(draft)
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
    showingGroups = true
  }

  private func copy(_ chosen: Set<RawSettingsGroup>) {
    do {
      if let recipe = try capture(chosen) {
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
