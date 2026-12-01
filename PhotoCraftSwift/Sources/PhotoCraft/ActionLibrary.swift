import Foundation
import Observation
import PhotoCraftCore

struct ActionLibraryFile: Codable {
  var version = 1
  var actions: [RecordedAction] = []
  static let maximumVersion = LayerKnockout.actionsVersion
  static let maximumBytes = 16 * 1024 * 1024
  var requiredVersion:Int {
    let paintVersion = actions.lazy.flatMap(\.steps).compactMap { step -> Int? in
      let mode: BrushPaintMode?, profile: BrushSettings.RoundTipProfile?
      switch step.operation {
      case .style(_, let style) where style?.knockout != nil: return LayerKnockout.actionsVersion
      case .layerStyles(let edit) where edit.styles.contains(where: { $0?.knockout != nil }): return LayerKnockout.actionsVersion
      case .style(_, let style) where style?.blendIf != nil: return 83
      case .layerStyles(let edit) where edit.styles.contains(where: { $0?.blendIf != nil }): return 83
      case .rotateAngle: return 82
      case .editPathComponents: return 81
      case .layoutPathComponents: return 80
      case .warpPathsWithFollowUp: return 79
      case .warpPaths: return 78
      case .transformPaths: return 77
      case .transformPath: return 76
      case .processChannelDeletion: return 75
      case .mergeSpotChannel: return 74
      case .merge(_, .stampDown), .merge(_, .stampGroup): return 73
      case .merge(_, .clippingMask): return 72
      case .merge(_, let operation) where operation.preservesSources: return 71
      case .colorChannelBrushStroke: return 70
      case .quickMaskEdit: return 69
      case .targetedBrushStroke: return step.operation.quickMaskVisibilityError == nil ? 68 : 69
      case .paintBucket: return 67
      case .pixelPaint(_, _, let settings), .patternPixelPaint(_, _, _, let settings):
        return settings.clearsAlpha == true ? 66 : nil
      case .stroke(_, _, let brush, _): (mode, profile) = (brush.settings?.paintMode, brush.settings?.roundTipProfile)
      case .pencilStroke(let value):
        if value.paintsQuickMask { return 69 }
        (mode, profile) = (value.paintMode, value.roundTipProfile)
      case .adjustmentBrush(let value):
        let settings = value.request.brush.settings
        (mode, profile) = (settings?.paintMode, settings?.roundTipProfile)
      default: return nil
      }
      if mode != nil { return 65 }
      return profile.map { $0 == .calibratedRound ? 64 : 63 }
    }.max()
    if let paintVersion { return paintVersion }
    if actions.contains(where: { $0.steps.contains { if case .pencilStroke = $0.operation { return true }; return false } }) { return 62 }
    if actions.contains(where:{$0.steps.contains{if case .adjustmentBrush(let value)=$0.operation,case .modern=value.request.adjustment{return true};return false}}){return 61}
    if actions.contains(where: { $0.steps.contains { step in
      switch step.operation {
      case .adjustment(_,let value),.replaceAdjustment(_,let value),.addContent(_, .adjustment(let value)):
        return value.hasHueRangeDisplayColors
      case .adjustmentBrush(let value): return value.request.adjustment.hasHueRangeDisplayColors
      default: return false
      }
    } }) { return 60 }
    if actions.contains(where:{$0.steps.contains{if case .adjustmentBrush(let value)=$0.operation,case .colorLookup=value.request.adjustment{return true};return false}}){return 59}
    if actions.contains(where: { $0.steps.contains { if case .smartFilterTransfer = $0.operation { return true }; return false } }) { return 58 }
    if actions.contains(where:{$0.steps.contains{if case .layerStyles(let edit)=$0.operation{return edit.patterns != nil || edit.blending != nil};return false}}){return 57}

    if actions.contains(where:{$0.steps.contains{step in
      switch step.operation {case .style(_,let style):return style?.restrictedChannels != nil;case .layerStyles(let edit):return edit.styles.contains{$0?.restrictedChannels != nil};default:return false}
    }}){return 56}

    if actions.contains(where: { $0.steps.contains {
      if case .retouch(let request) = $0.operation {
        return request.tool.focus != nil && request.brush.mode != .normal
      }
      return false
    } }) { return 55 }
    if actions.contains(where:{$0.steps.contains{step in
      switch step.operation {case .filter(_,let f):return f.artistic?.effects.contains{$0.texture != nil} == true;case .filters(_,let stack):return stack?.filters.contains{$0.filter.artistic?.effects.contains{$0.texture != nil} == true} == true;default:return false}
    }}){return 54}
    if actions.contains(where:{$0.steps.contains{if case .blurGalleryMask=$0.operation{return true};return false}}){return 53}
    if actions.contains(where:{$0.steps.contains{step in
      switch step.operation {case .filter(_,let f):return f.classicDetail?.kernel != nil;case .filters(_,let stack):return stack?.filters.contains{$0.filter.classicDetail?.kernel != nil} == true;default:return false}
    }}){return 52}
    if actions.contains(where:{$0.steps.contains{switch $0.operation{case .createGradientFill,.paintGradient:return true;default:return false}}}){return 51}
    if actions.contains(where:{$0.steps.contains{if case .pathPixelPaint=$0.operation{return true};return false}}){return 50}
    if actions.contains(where: { $0.steps.contains { if case .deselectLayers = $0.operation { return true }; return false } }) { return 49 }
    if actions.contains(where: { $0.steps.contains { if case .stackLayers = $0.operation { return true }; return false } }) { return 48 }
    if actions.contains(where: { $0.steps.contains { if case .gradientFill = $0.operation { return true }; return false } }) { return 47 }
    if actions.contains(where:{$0.steps.contains{if case .replaceText=$0.operation{return true};return false}}){return 46}
    if actions.contains(where:{$0.steps.contains{if case .fitImage=$0.operation{return true};return false}}){return 45}
    if actions.contains(where:{$0.steps.contains{if case .canvasEdges=$0.operation{return true};return false}}){return 44}
    if actions.contains(where:{$0.steps.contains{if case .flattenImage=$0.operation{return true};return false}}){return 43}
    if actions.contains(where:{$0.steps.contains{if case .patternPixelPaint=$0.operation{return true};return false}}){return 42}
    if actions.contains(where:{$0.steps.contains{if case .pixelPaint=$0.operation{return true};return false}}){return 41}
    if actions.contains(where:{$0.steps.contains{if case .moveLayers=$0.operation{return true};return false}}){return 40}
    if actions.contains(where:{$0.steps.contains{if case .layerLinks=$0.operation{return true};return false}}){return 39}
    if actions.contains(where:{$0.steps.contains{if case .projectLayers=$0.operation{return true};return false}}){return 38}
    if actions.contains(where:{$0.steps.contains{if case .transformLayers=$0.operation{return true};return false}}){return 37}
    if actions.contains(where:{$0.steps.contains{if case .transformChannel=$0.operation{return true};return false}}){return 36}
    if actions.contains(where:{$0.steps.contains{if case .transformPixelMask=$0.operation{return true};return false}}){return 35}
    if actions.contains(where:{$0.steps.contains{switch $0.operation{case .movePixels,.transformCopyPixels:return true;default:return false}}}){return 34}
    if actions.contains(where:{$0.steps.contains{if case .transformBackgroundPixels=$0.operation{return true};return false}}){return 33}
    if actions.contains(where:{$0.steps.contains{if case .backgroundLayer=$0.operation{return true};return false}}){return 32}
    if actions.contains(where:{$0.steps.contains{if case .transformPixels=$0.operation{return true};return false}}){return 31}
    if actions.contains(where:{$0.steps.contains{step in
      switch step.operation {case .globalLight,.layerStyles:return true;case .style(_,let style):return style?.requiresAdvancedArchive==true;default:return false}
    }}) {return 30}
    if actions.contains(where:{$0.steps.contains{step in
      switch step.operation {case .adjustment(_, .source),.replaceAdjustment(_, .source),.addContent(_, .adjustment(.source)):return true;default:return false}
    }}) {return 29}
    if actions.contains(where:{$0.steps.contains{step in
      switch step.operation{case .filter(_,let f):return f.distortion?.requiresSourceDisplacementArchive == true;case .filters(_,let stack):return stack?.filters.contains(where:{$0.filter.distortion?.requiresSourceDisplacementArchive == true}) == true;default:return false}
    }}){return 28}
    if actions.contains(where:{$0.steps.contains{step in
      switch step.operation{case .filter(_,let f):return f.lighting != nil;case .filters(_,let stack):return stack?.filters.contains(where:{$0.filter.lighting != nil}) == true;default:return false}
    }}){return 27}
    if actions.contains(where:{$0.steps.contains {step in
      switch step.operation {case .filter(_,let f):return f.relight != nil;case .filters(_,let stack):return stack?.filters.contains(where:{$0.filter.relight != nil}) == true;default:return false}
    }}){return 26}
    if actions.contains(where:{$0.steps.contains{step in
      switch step.operation {case .editType:return true;case .addContent(_, .text(let text)):return text.requiresRichTypeArchive;default:return false}
    }}){return 25}
    if actions.contains(where:{$0.steps.contains{step in
      switch step.operation {
      case .createShape(_,let definition,_,_),.setShape(_,let definition,_):return definition.requiresExtendedShapeArchive
      case .appendShape(_,let component):return component.requiresExtendedShapeArchive
      case .addContent(_, .shape(let shape)):return shape.importedAppearance != nil || shape.definition?.requiresExtendedShapeArchive == true
      default:return false
      }
    }}){return 24}
    if actions.contains(where:{$0.steps.contains { step in
      switch step.operation {
      case .adjustment(_, .classic(let value)), .replaceAdjustment(_, .classic(let value)), .addContent(_, .adjustment(.classic(let value))): return value.kind == .exposure
      case .adjustmentBrush(let value): if case .classic(let settings)=value.request.adjustment {return settings.kind == .exposure};return false
      default:return false
      }
    }}) {return 23}
    if actions.contains(where:{$0.steps.contains {step in
      switch step.operation {
      case .adjustment(_, .modern), .replaceAdjustment(_, .modern), .addContent(_, .adjustment(.modern)):return true
      default:return false
      }
    }}) {return 22}

    if actions.contains(where: { $0.steps.contains { if case .retouch = $0.operation { return true }; return false } }) { return 21 }
    if actions.contains(where: { $0.steps.contains { if case .inkMode = $0.operation { return true }; return false } }) { return 20 }
    if actions.contains(where: { $0.steps.contains { switch $0.operation { case .documentMode, .restrictedMode, .clipboardCopy, .clipboardCut, .clipboardPaste: true; default: false } } }) { return 19 }
    if actions.contains(where:{$0.steps.contains{switch $0.operation{case .toneAdjustment:return true;case .filter(_,let f):return f.kind == .shadowsHighlights;case .filters(_,let s):return s?.filters.contains{$0.filter.kind == .shadowsHighlights} == true;default:return false}}}){return 18}
    if actions.contains(where:{$0.steps.contains{switch $0.operation{case .filter(_,let f):return f.kind.isClassicDetail;case .filters(_,let s):return s?.filters.contains{$0.filter.kind.isClassicDetail} == true;default:return false}}}){return 17}
    if actions.contains(where:{$0.steps.contains{switch $0.operation{case .filter(_,let f):return f.kind.isOtherVideo;case .filters(_,let s):return s?.filters.contains{$0.filter.kind.isOtherVideo} == true;default:return false}}}){return 16}
    if actions.contains(where:{$0.steps.contains{if case .proceduralRender=$0.operation{return true};return false}}){return 15}
    if actions.contains(where:{$0.steps.contains{switch $0.operation{case .filter(_,let f):return f.kind.isRender;case .filters(_,let s):return s?.filters.contains{$0.filter.kind.isRender} == true;default:return false}}}){return 14}
    if actions.contains(where:{$0.steps.contains{switch $0.operation{case .filter(_,let f):return f.kind.isStylize;case .filters(_,let s):return s?.filters.contains{$0.filter.kind.isStylize} == true;default:return false}}}){return 13}
    if actions.contains(where:{$0.steps.contains{switch $0.operation{case .filter(_,let f):return f.kind.isPixelate;case .filters(_,let s):return s?.filters.contains{$0.filter.kind.isPixelate} == true;default:return false}}}){return 12}
    if actions.contains(where:{$0.steps.contains{switch $0.operation{case .filter(_,let f):return f.kind.isDistortion;case .filters(_,let s):return s?.filters.contains{$0.filter.kind.isDistortion} == true;default:return false}}}){return 11}
    if actions.contains(where:{$0.steps.contains{switch $0.operation{case .filter(_,let f):return f.kind == .lensBlur;case .filters(_,let s):return s?.filters.contains{$0.filter.kind == .lensBlur} == true;default:return false}}}){return 10}
    if actions.contains(where:{$0.steps.contains{switch $0.operation{case .filter(_,let f):return f.kind == .smartSharpen || f.kind == .reduceNoise;case .filters(_,let s):return s?.filters.contains{$0.filter.kind == .smartSharpen || $0.filter.kind == .reduceNoise} == true;default:return false}}}){return 9}
    if actions.contains(where:{$0.steps.contains{switch $0.operation{case .filter(_,let f):return f.kind == .filterGallery;case .filters(_,let s):return s?.filters.contains{$0.filter.kind == .filterGallery} == true;default:return false}}}){return 8}
    if actions.contains(where:{$0.steps.contains{if case .addContent(_,let content)=$0.operation,case .text(let text)=content{return text.typography?.requiresShapedText==true};return false}}){return 7}
    if actions.contains(where:{$0.steps.contains{switch $0.operation{case .addContent(_,let content):if case .text(let text)=content{return text.typography?.requiresAdvancedTypography==true};return false;default:return false}}}){return 6}
    if actions.contains(where:{$0.steps.contains{switch $0.operation{case .createShape,.setShape,.appendShape:return true;default:return false}}}){return 5}
    if actions.contains(where:{$0.steps.contains{if case .selectionCoverage=$0.operation{return true};return false}}){return 4}
    if actions.contains(where:{a in a.steps.contains{step in switch step.operation {case .adjustmentBrush,.replaceAdjustment:return true;default:return false}}}) {return 3}
    return actions.contains { action in action.steps.contains { step in
      if case .stroke(_,let points,let brush,_) = step.operation { return brush.settings != nil || points.contains{$0.tiltX != nil || $0.tiltY != nil || $0.rotation != nil || $0.wheel != nil || $0.time != nil} };return false
    } } ? 2:1
  }
  func encoded() throws -> Data {
    guard (1...Self.maximumVersion).contains(version), actions.count <= 128, Set(actions.map(\.id)).count == actions.count else {
      throw CraftError.invalid("Invalid action library (versions 1–\(Self.maximumVersion), maximum 128 actions).")
    }
    for action in actions { try action.validate() }
    let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
    var value=self;value.version=max(version,requiredVersion)
    let data = try encoder.encode(value)
    guard data.count <= Self.maximumBytes else { throw CraftError.invalid("Action library exceeds 16 MiB.") }
    return data
  }
  static func decode(_ data: Data) throws -> Self {
    guard data.count <= maximumBytes else { throw CraftError.invalid("Action library exceeds 16 MiB.") }
    let value = try JSONDecoder().decode(Self.self, from: data)
    guard value.version>=value.requiredVersion else { throw CraftError.invalid("Action library version is older than its recorded operations require.") }
    _ = try value.encoded()
    return value
  }
}

@MainActor @Observable final class ActionLibrary {
  static let toolRecordingKey = "Photato.actions.allowToolRecording"
  static let shared: ActionLibrary = {
    let isolated = ProcessInfo.processInfo.environment["PHOTATO_ISOLATED_UI_SESSION"] == "1"
      || CommandLine.arguments.contains { $0.hasPrefix("--snapshot") }
    return ActionLibrary(persistenceURL: isolated ? nil : FileManager.default.urls(for: .applicationSupportDirectory,
      in: .userDomainMask).first?.appendingPathComponent("Photato/Actions.photatoactions"),
      defaults: isolated ? nil : .standard)
  }()
  private(set) var file = ActionLibraryFile()
  private(set) var revision = 0
  private(set) var loadError: String?
  private(set) var allowToolRecording: Bool
  @ObservationIgnored let persistenceURL: URL?
  @ObservationIgnored private let defaults: UserDefaults?
  init(persistenceURL: URL? = nil, defaults: UserDefaults? = nil) {
    self.persistenceURL = persistenceURL
    self.defaults = defaults
    self.allowToolRecording = defaults?.bool(forKey: Self.toolRecordingKey) ?? false
    if let url = persistenceURL, FileManager.default.fileExists(atPath: url.path) {
      do { file = try .decode(Self.read(url)) }
      catch { loadError = "Saved actions could not be read; the file is preserved. \(error.localizedDescription)" }
    }
  }
  func setAllowToolRecording(_ enabled: Bool) {
    guard enabled != allowToolRecording else { return }
    allowToolRecording = enabled
    defaults?.set(enabled, forKey: Self.toolRecordingKey)
    revision += 1
  }
  static func read(_ url: URL) throws -> Data {
    guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= ActionLibraryFile.maximumBytes else { throw CraftError.invalid("Action file exceeds 16 MiB.") }
    return try Data(contentsOf: url)
  }
  func update(_ edit: (inout ActionLibraryFile) throws -> Void) throws {
    guard loadError == nil else { throw CraftError.invalid(loadError!) }
    var next = file; try edit(&next); let data = try next.encoded()
    if let url = persistenceURL {
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try data.write(to: url, options: .atomic)
    }
    file = try .decode(data); revision += 1
  }
  func save(_ action: RecordedAction) throws {
    try update { file in
      if let i = file.actions.firstIndex(where: { $0.id == action.id }) { file.actions[i] = action }
      else { file.actions.append(action) }
    }
  }
  func action(_ id: UUID) throws -> RecordedAction {
    guard let action = file.actions.first(where: { $0.id == id }) else { throw CraftError.invalid("Action no longer exists.") }; return action
  }
  @discardableResult func duplicate(_ id: UUID, name: String? = nil, set: String? = nil) throws -> RecordedAction {
    let source = try action(id)
    var copy = source
    copy.id = UUID()
    copy.set = set ?? source.set
    copy.name = name ?? duplicateName(source.name, set: copy.set)
    copy.steps = source.steps.map { step in
      var copy = step; copy.id = UUID(); return copy
    }
    try update { file in
      guard let index = file.actions.firstIndex(where: { $0.id == id }) else { throw CraftError.invalid("Action no longer exists.") }
      file.actions.insert(copy, at: index + 1)
    }
    return copy
  }
  private func duplicateName(_ source: String, set: String) -> String {
    var number = 1
    while true {
      let suffix = number == 1 ? " copy" : " copy \(number)"
      var stem = source
      while (stem + suffix).utf8.count > 256 { stem.removeLast() }
      let name = stem + suffix
      if !file.actions.contains(where: { $0.set == set && $0.name == name }) { return name }
      number += 1
    }
  }
  func remove(_ id: UUID) throws { _ = try action(id); try update { $0.actions.removeAll { $0.id == id } } }
  func importFile(_ data: Data) throws {
    let imported = try ActionLibraryFile.decode(data)
    try update { file in
      // Import makes independent copies, never overwrites an existing user's action.
      for var action in imported.actions { action.id = UUID(); file.actions.append(action) }
    }
  }
  func exportFile(_ id: UUID? = nil) throws -> Data {
    try ActionLibraryFile(version:file.version,actions: id.map { [try action($0)] } ?? file.actions).encoded()
  }
}

@MainActor extension EditorStore {
  var canDuplicateAction: Bool {
    canSelectComponentTarget && session.actionRecording == nil && actions.loadError == nil && actions.file.actions.count < 128
  }
  @discardableResult func duplicateAction(_ id: UUID, name: String? = nil, set: String? = nil) throws -> RecordedAction {
    guard canSelectComponentTarget, session.actionRecording == nil else {
      throw CraftError.invalid("Stop recording and finish the current interaction before duplicating an action.")
    }
    return try actions.duplicate(id, name: name, set: set)
  }
  private var actionControlsAvailable: Bool {
    !geometryBusy && !hasToneDraft && transformDraft == nil && !coalescingChanges && numericEditor == nil && layerNameDraft == nil
  }
  var canUseActions: Bool { actionControlsAvailable && clipboardTargetAvailable }
  private var canUseCompositeActions: Bool { canUseActions && !hasExplicitInkActionTarget }
  var hasQuickMaskActionTarget: Bool {
    editingChannel == .quickMask && isCompositeColorTarget && !editingMask && pathTarget == nil
  }
  var canUseQuickMaskActions: Bool { actionControlsAvailable && hasQuickMaskActionTarget && canEditChannels }
  var hasExplicitInkActionTarget: Bool { document.inkMode != nil && !inkTargets.isEmpty }
  var colorChannelActionTarget: ColorChannelActionTarget? {
    guard editingChannel == nil, !editingMask, !smartFilterMaskEditing, pathTarget == nil else { return nil }
    if hasExplicitInkActionTarget { return .ink(Set(effectiveInkTargets)) }
    let components = effectiveComponentTargets
    guard let id = document.activeLayerID, !components.isEmpty else { return nil }
    return .components(id, document.colorMode, components)
  }
  var canUseColorChannelActions: Bool {
    actionControlsAvailable && colorChannelActionTarget != nil && (hasExplicitInkActionTarget ? canEditInkChannels : canEditModeComponents)
  }
  var canStartRecordingAction: Bool {
    canUseCompositeActions || canUseQuickMaskActions || canUseColorChannelActions
      || (document.activeLayerID == nil && canChangeLayerSelection && !editingComponent && !editingMask)
  }
  var canStopRecordingAction: Bool { canChangeLayerSelection && session.actionRecording != nil }
  var canConfigureToolRecording: Bool { actionControlsAvailable && session.actionRecording == nil }
  func setAllowToolRecording(_ enabled: Bool) throws {
    guard canConfigureToolRecording else {
      throw CraftError.invalid("Stop recording and finish the current edit before changing Allow Tool Recording.")
    }
    actions.setAllowToolRecording(enabled)
  }
  func canPlayAction(_ action: RecordedAction?) -> Bool {
    guard let action, session.actionRecording == nil else { return false }
    if action.isLayerSelectionOnly { return canChangeLayerSelection }
    return canUseCompositeActions || (canUseQuickMaskActions && action.canStartInQuickMask)
      || matchingColorChannelActionTarget(for: action) != nil
  }
  func matchingColorChannelActionTarget(for action: RecordedAction) -> ColorChannelActionTarget? {
    guard canUseColorChannelActions, let target = colorChannelActionTarget,
      action.canPlay(on: target, in: document) else { return nil }
    return target
  }
  func startRecordingAction(name: String, set: String) throws {
    guard canStartRecordingAction else { throw CraftError.invalid("Finish the current edit and choose the composite image or a supported channel before recording.") }
    guard actions.loadError == nil else { throw CraftError.invalid(actions.loadError!) }
    let previousSession = sessionGeneration
    defer { retainBrushEndpointAfterRecordingChange(previousSession: previousSession) }
    try session.startActionRecording(name: name, set: set, allowToolRecording: actions.allowToolRecording)
    actionRevision += 1
  }
  @discardableResult func stopRecordingAction(save: Bool = true) throws -> RecordedAction {
    guard canStopRecordingAction, let action = session.actionRecording?.snapshot else { throw CraftError.invalid("There is no finished recording to stop.") }
    if save { try actions.save(action) }
    let previousSession = sessionGeneration
    session.stopActionRecording()
    retainBrushEndpointAfterRecordingChange(previousSession: previousSession)
    actionRevision += 1
    return action
  }
  func playAction(_ action: RecordedAction) {
    guard canPlayAction(action) else { error = "Stop recording and finish the current edit before playback."; return }
    playPreparedAction(action)
  }
  var actionState: [String: Any] {
    ["format": "photatoactions", "version": actions.file.version, "supportedVersions": Array(1...ActionLibraryFile.maximumVersion), "libraryRevision": actions.revision,
     "playback": ["semanticColorModes": true, "semanticClipboard": true, "semanticRetouch": true, "semanticPencil": true, "semanticPaintBucket": true, "semanticTargetedBrush": true, "quickMask": ActionPlaybackAPI.quickMaskCapabilities, "colorChannelBrush": ActionPlaybackAPI.colorChannelBrushCapabilities, "retouchSources": "Retouch strokes store settings and sampling recipes. External sources must be open on desktop or explicitly shared with revisions through the API; Batch uses its explicit sources.", "resultSchema": ActionPlaybackAPI.resultSchema, "masterSources": "Desktop uses eligible open documents; API uses explicit shared sources; Batch uses its source snapshots.", "clipboard": "Desktop reads an initial image only when required and publishes Copy/Cut after successful playback. API and Batch use a private clipboard; API returns copied data up to2MiB. Action files contain commands, not clipboard images.", "previousPalette": "Explicit palette saved with the conversion settings.", "selectionOnly": "Select/deselect-only recipes validate every target, then publish final view selection without document history or dirty events; mixed recipes retain the existing prepared transaction.", "adobeATN": false],
     "canRecord": canStartRecordingAction && session.actionRecording == nil && actions.loadError == nil,
     "allowToolRecording": actions.allowToolRecording,
     "recordingAllowsTools": session.actionRecording.map { $0.allowsTools } as Any? ?? NSNull(),
     "canConfigureToolRecording": canConfigureToolRecording,
     "canPlay": canUseCompositeActions && session.actionRecording == nil,
     "canPlayQuickMask": canUseQuickMaskActions && session.actionRecording == nil,
     "canPlayColorChannelBrush": canUseColorChannelActions && session.actionRecording == nil,
     "canPlaySelectionOnly": canChangeLayerSelection && session.actionRecording == nil,
     "canStopRecording": canStopRecordingAction,
     "canDuplicate": canDuplicateAction, "duplication": ActionDuplicationAPI.capabilities,
     "recording": session.actionRecording.map { Self.actionInfo($0.snapshot) } as Any? ?? NSNull(),
     "library": actions.file.actions.map(Self.actionInfo),
     "loadError": actions.loadError as Any? ?? NSNull()]
  }
  static func actionInfo(_ action: RecordedAction) -> [String: Any] {
    ["id": action.id.uuidString, "name": action.name, "set": action.set, "canStartInQuickMask": action.canStartInQuickMask,
     "steps": action.steps.map { ["id": $0.id.uuidString, "name": $0.name, "enabled": $0.enabled, "unsupportedReason": $0.operation.unsupportedReason as Any? ?? NSNull()] }]
  }
}
