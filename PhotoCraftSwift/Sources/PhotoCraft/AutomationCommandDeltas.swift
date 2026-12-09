import AppKit
import Foundation
import PhotoCraftCore
import PhotoCraftImaging

enum CommandDeltaAPI {
  static let deleteHidden = "layers.deleteHidden"
  static let rasterizeAll = "layers.rasterizeAll"
  static let flattenAllMasks = "layers.flattenAllMasks"
  static let hideAllEffects = "layerStyle.hideAllEffects"
  static let scaleEffects = "layerStyle.scaleEffects"
  static let purge = "document.purge"
  static let selectionGrow = "selection.grow"
  static let selectionSimilar = "selection.similar"
  static let viewFlipHorizontal = "view.flipHorizontal"
  static let layerMatting = "layer.matting"
  static let imageTrap = "image.trap"
  static let editFade = "edit.fade"
  static let brightnessContrast = "layer.brightnessContrast"
  static let flattenAllEffects = "layers.flattenAllEffects"
  static let createStyleLayers = "layerStyle.createLayers"
  static let combineShapes = "shapes.combine"
  static let convertSelectionToShape = "selection.convertToShape"
  static let viewOverlays = "view.overlays"
  static let viewSnapTo = "view.snapTo"
  static let slicesManage = "slices.manage"
  static let viewPixelAspectRatio = "view.pixelAspectRatio"
  static let viewThirtyTwoBitPreview = "view.thirtyTwoBitPreview"
  static let viewPreviewMode = "view.previewMode"
  static let windowArrange = "window.arrange"
  static let windowMatchView = "window.matchView"
  static let workspacePreset = "workspace.preset"
  static let windowPanel = "window.panel"
  static let typeAntiAlias = "type.antiAlias"
  static let typeCreateWorkPath = "type.createWorkPath"
  static let typeConvertToShape = "type.convertToShape"
  static let typeUpdateAll = "type.updateAll"
  static let typeResolveMissingFonts = "type.resolveMissingFonts"
  static let typePasteLoremIpsum = "type.pasteLoremIpsum"
  static let videoFrameOp = "video.frameOp"
  static let analysisMeasure = "analysis.measure"
  static let analysisScaleMarker = "analysis.scaleMarker"
  static let settingsConfigure = "settings.configure"
  static let generateImageAssets = "generate.imageAssets"
  static let notesImport = "notes.import"

  static let commandNames: Set<String> = [
    deleteHidden, rasterizeAll, flattenAllMasks,
    hideAllEffects, scaleEffects, purge,
    selectionGrow, selectionSimilar, viewFlipHorizontal,
    layerMatting, imageTrap, editFade, brightnessContrast,
    flattenAllEffects, createStyleLayers, combineShapes, convertSelectionToShape,
    viewOverlays, viewSnapTo, slicesManage, viewPixelAspectRatio,
    viewThirtyTwoBitPreview, viewPreviewMode, windowArrange, windowMatchView,
    workspacePreset, windowPanel,
    typeAntiAlias, typeCreateWorkPath, typeConvertToShape, typeUpdateAll,
    typeResolveMissingFonts, typePasteLoremIpsum, videoFrameOp,
    analysisMeasure, analysisScaleMarker, settingsConfigure, generateImageAssets, notesImport,
  ]

  static var capabilities: [String: Any] {
    [
      "commands": [
        deleteHidden, rasterizeAll, flattenAllMasks,
        hideAllEffects, scaleEffects, purge,
        selectionGrow, selectionSimilar, viewFlipHorizontal,
        layerMatting, imageTrap, editFade, brightnessContrast,
        flattenAllEffects, createStyleLayers, combineShapes, convertSelectionToShape,
        viewOverlays, viewSnapTo, slicesManage, viewPixelAspectRatio,
        viewThirtyTwoBitPreview, viewPreviewMode, windowArrange, windowMatchView,
        workspacePreset, windowPanel,
        typeAntiAlias, typeCreateWorkPath, typeConvertToShape, typeUpdateAll,
        typeResolveMissingFonts, typePasteLoremIpsum, videoFrameOp,
        analysisMeasure, analysisScaleMarker, settingsConfigure, generateImageAssets, notesImport,
      ],
      "purgeTargets": PurgeTarget.allCases.map(\.rawValue),
      "scaleEffectsRange": [1, 1000],
      "selectionExpandModes": SelectionColorExpand.Mode.allCases.map(\.rawValue),
      "mattingModes": LayerMatting.Mode.allCases.map(\.rawValue),
      "combineShapeOperations": ShapeCombine.Operation.allCases.map(\.rawValue),
      "pixelAspectRatioPresets": PixelAspectRatioPreset.allCases.map(\.rawValue),
      "arrangeLayouts": DocumentWindowArrangeLayout.allCases.map(\.rawValue),
      "builtInWorkspaces": WorkspaceState.builtInPresetNames,
      "typeAntiAliasModes": TypeAntialias.allCases.map(\.rawValue),
      "videoFrameOperations": VideoLayerOperations.Operation.allCases.map(\.rawValue),
      "settingsTabs": PhotatoSettingsTab.allCases.map(\.rawValue),
      "transaction": "Document-mutating commands execute through the shared native engine with revision checks, busy guards, and one Undo step; view, window, settings, and workspace commands leave document pixels unchanged.",
    ]
  }
}

extension AutomationService {
  func executeCommandDelta(
    _ command: AutomationCommand,
    share: Share,
    document: CraftNSDocument
  ) async throws -> AutomationResponse {
    let store = document.store
    let id = share.id

    func requireFreshRevision() throws {
      guard command.revision == revision(store) else {
        throw AutomationFailure(status: 409, message: "Stale revision. Refresh the document before retrying.")
      }
    }

    func optionalBool(_ key: String) throws -> Bool? {
      guard let raw = command.parameters[key] else { return nil }
      guard case .bool(let flag) = raw else {
        throw AutomationFailure(status: 400, message: "\(key) must be a boolean.")
      }
      return flag
    }

    func optionalLayerID(_ key: String = "layerID") throws -> UUID? {
      guard let raw = command.parameters[key] else { return nil }
      guard case .string(let str) = raw, let parsed = UUID(uuidString: str) else {
        throw AutomationFailure(status: 400, message: "Invalid \(key).")
      }
      return parsed
    }

    switch command.name {
    case CommandDeltaAPI.deleteHidden:
      guard HiddenLayerDeletion.unavailableReason(store.document) == nil else {
        throw AutomationFailure(status: 422, message: HiddenLayerDeletion.unavailableReason(store.document) ?? "Unavailable.")
      }
      let selected = store.selectedLayerIDs
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try HiddenLayerDeletion.prepare(source)
      }
      store.restoreEmptyDeletionSelection(selected)
      return .json(state(share, document: document))

    case CommandDeltaAPI.rasterizeAll:
      guard store.canBeginLayerCreation, !store.editingComponent, !store.editingMask,
        !store.smartFilterMaskEditing, store.isCompositeColorTarget
      else {
        throw AutomationFailure(status: 422, message: "Choose an available whole-layer image document.")
      }
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try LayerRasterizeAll.prepare(source)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.flattenAllMasks:
      guard store.canBeginLayerCreation, !store.editingComponent, !store.editingMask,
        !store.smartFilterMaskEditing, store.isCompositeColorTarget
      else {
        throw AutomationFailure(status: 422, message: "Choose an available whole-layer image document.")
      }
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try LayerStyleBatch.prepareFlattenAllMasks(source)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.hideAllEffects:
      let hide = try optionalBool("hide")
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try LayerStyleBatch.prepareToggleAllEffects(source, hide: hide)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.scaleEffects:
      guard case .number(let percent) = command.parameters["percent"] else {
        throw AutomationFailure(status: 400, message: "Provide a numeric percent between 1 and 1000.")
      }
      let layerID: UUID
      if let parsed = try optionalLayerID() {
        layerID = parsed
      } else if let active = store.activeLayer?.id {
        layerID = active
      } else {
        throw AutomationFailure(status: 422, message: "Select a layer with effects to scale.")
      }
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try LayerStyleBatch.prepareScaleEffects(source, layerID: layerID, percent: percent)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.purge:
      try requireFreshRevision()
      guard case .string(let rawTarget) = command.parameters["target"],
        let target = PurgeTarget(rawValue: rawTarget)
      else {
        throw AutomationFailure(
          status: 400,
          message: "target must be one of: \(PurgeTarget.allCases.map(\.rawValue).joined(separator: ", ")).")
      }
      let purged = store.purge(target)
      var response = state(share, document: document)
      response["purged"] = purged
      response["purgeTarget"] = target.rawValue
      return .json(response)

    case CommandDeltaAPI.selectionGrow, CommandDeltaAPI.selectionSimilar:
      let mode: SelectionColorExpand.Mode = command.name == CommandDeltaAPI.selectionGrow ? .grow : .similar
      var options = store.wandOptions
      if command.parameters["tolerance"] != nil {
        options.tolerance = try command.integer("tolerance", range: 0...255)
      }
      if let aa = try optionalBool("antiAlias") {
        options.antiAlias = aa
      }
      let sampleAllLayers = try optionalBool("sampleAllLayers") ?? store.wandSampleAllLayers
      let layerID: UUID
      if let parsed = try optionalLayerID() {
        layerID = parsed
      } else if let active = (store.activeLayer ?? store.document.layers.first)?.id {
        layerID = active
      } else {
        throw AutomationFailure(status: 422, message: "No layer available to sample.")
      }
      let request = SelectionColorExpandRequest(
        layerID: layerID, mode: mode, options: options,
        sampleAllLayers: sampleAllLayers, mask: false)
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try request.command(in: source)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.viewFlipHorizontal:
      try requireFreshRevision()
      if let flag = try optionalBool("flipped") {
        store.canvasFlippedHorizontal = flag
      } else {
        store.toggleFlipHorizontal()
      }
      var response = state(share, document: document)
      response["viewFlippedHorizontal"] = store.canvasFlippedHorizontal
      return .json(response)

    case CommandDeltaAPI.layerMatting:
      guard case .string(let rawMode) = command.parameters["mode"],
        let mode = LayerMatting.Mode(rawValue: rawMode)
      else {
        throw AutomationFailure(status: 400, message: "Invalid matting mode.")
      }
      let layerID = try optionalLayerID() ?? store.activeLayer?.id
      guard let layerID else { throw AutomationFailure(status: 422, message: "Select a pixel layer.") }
      let width = command.parameters["width"] != nil ? try command.integer("width", range: 1...200) : 1
      let amount = command.parameters["amount"] != nil ? Float(try command.number("amount", range: 0...1)) : 0.5
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        switch mode {
        case .removeBlackMatte: try LayerMatting.prepareRemoveMatte(source, layerID: layerID, white: false)
        case .removeWhiteMatte: try LayerMatting.prepareRemoveMatte(source, layerID: layerID, white: true)
        case .defringe: try LayerMatting.prepareDefringe(source, layerID: layerID, width: width)
        case .colorDecontaminate: try LayerMatting.prepareColorDecontaminate(source, layerID: layerID, amount: amount)
        }
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.imageTrap:
      let width = try command.integer("width", range: 1...100)
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try LayerMatting.prepareTrap(source, width: width)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.editFade:
      let opacity = Float(try command.number("opacity", range: 0...1))
      let mode: BlendMode
      if let raw = command.parameters["blendMode"] {
        guard case .string(let str) = raw, let parsed = BlendMode(rawValue: str) else {
          throw AutomationFailure(status: 400, message: "Invalid blendMode.")
        }
        mode = parsed
      } else {
        mode = .normal
      }
      guard let prevDoc = try? store.session.undoStack.last?.restoredDocument() else {
        throw AutomationFailure(status: 422, message: "No previous edit state available to fade.")
      }
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { current in
        try LayerMatting.prepareFade(previous: prevDoc, current: current, opacity: opacity, mode: mode)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.brightnessContrast:
      let brightness = Float(try command.number("brightness", range: -1...1))
      let contrast = Float(try command.number("contrast", range: 0...10))
      let layerID = try optionalLayerID() ?? store.activeLayer?.id
      guard let layerID else { throw AutomationFailure(status: 422, message: "Select a pixel layer.") }
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try LayerMatting.prepareBrightnessContrast(source, layerID: layerID, brightness: brightness, contrast: contrast)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.flattenAllEffects:
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try LayerEffectsFlatten.prepareFlattenAllEffects(source)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.createStyleLayers:
      let layerID = try optionalLayerID() ?? store.activeLayer?.id
      guard let layerID else { throw AutomationFailure(status: 422, message: "Select a styled layer.") }
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try LayerEffectsFlatten.prepareCreateStyleLayers(source, layerID: layerID)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.combineShapes:
      guard case .string(let rawOp) = command.parameters["operation"],
        let op = ShapeCombine.Operation(rawValue: rawOp)
      else {
        throw AutomationFailure(status: 400, message: "Invalid combineShapes operation.")
      }
      let targetIDs: Set<UUID>
      if let rawIDs = command.parameters["layerIDs"] {
        guard case .array(let arr) = rawIDs else {
          throw AutomationFailure(status: 400, message: "layerIDs must be an array of UUIDs.")
        }
        targetIDs = Set(try arr.map { elem -> UUID in
          guard case .string(let s) = elem, let u = UUID(uuidString: s) else {
            throw AutomationFailure(status: 400, message: "Invalid UUID in layerIDs.")
          }
          return u
        })
      } else {
        targetIDs = store.groupSelectionIDs.isEmpty ? Set([store.activeLayer?.id].compactMap { $0 }) : store.groupSelectionIDs
      }
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try ShapeCombine.prepare(source, layerIDs: targetIDs, operation: op)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.convertSelectionToShape:
      let color = store.brush.color
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try ShapeCombine.prepareConvertSelectionToShape(source, color: color)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.viewOverlays:
      try requireFreshRevision()
      if let all = try optionalBool("all") {
        if all { store.showAllOverlays() } else { store.hideAllOverlays() }
      }
      if let v = try optionalBool("extras") { store.viewOverlays.extrasVisible = v }
      if let v = try optionalBool("layerEdges") { store.viewOverlays.layerEdges = v }
      if let v = try optionalBool("selectionEdges") { store.viewOverlays.selectionEdges = v }
      if let v = try optionalBool("targetPath") { store.viewOverlays.targetPath = v }
      if let v = try optionalBool("grid") { store.viewOverlays.grid = v }
      if let v = try optionalBool("count") { store.viewOverlays.count = v }
      if let v = try optionalBool("smartGuides") { store.viewOverlays.smartGuides = v }
      if let v = try optionalBool("slices") { store.viewOverlays.slices = v }
      if let v = try optionalBool("notes") { store.viewOverlays.notes = v }
      if let v = try optionalBool("pixelGrid") { store.viewOverlays.pixelGrid = v }
      if let v = try optionalBool("brushPreview") { store.viewOverlays.brushPreview = v }
      if let v = try optionalBool("mesh") { store.viewOverlays.mesh = v }
      if let v = try optionalBool("editPins") { store.viewOverlays.editPins = v }
      var resp = state(share, document: document)
      resp["extrasVisible"] = store.viewOverlays.extrasVisible
      resp["grid"] = store.viewOverlays.grid
      resp["pixelGrid"] = store.viewOverlays.pixelGrid
      return .json(resp)

    case CommandDeltaAPI.viewSnapTo:
      try requireFreshRevision()
      if let all = try optionalBool("all") { store.setAllSnapTargets(all) }
      if let v = try optionalBool("guides") { store.snapToGuides = v }
      if let v = try optionalBool("grid") { store.snapToOptions.grid = v }
      if let v = try optionalBool("layers") { store.snapToOptions.layers = v }
      if let v = try optionalBool("slices") { store.snapToOptions.slices = v }
      if let v = try optionalBool("documentBounds") { store.snapToOptions.documentBounds = v }
      var resp = state(share, document: document)
      resp["snapAll"] = store.allSnapTargetsEnabled
      return .json(resp)

    case CommandDeltaAPI.slicesManage:
      try requireFreshRevision()
      let op = try command.string("operation")
      switch op {
      case "newFromLayer":
        guard store.newLayerBasedSlice() != nil else {
          throw AutomationFailure(status: 422, message: "Cannot create layer-based slice (locked or no active layer bounds).")
        }
      case "lock":
        store.slicesLocked = try optionalBool("locked") ?? !store.slicesLocked
      case "clear":
        guard !store.slicesLocked else { throw AutomationFailure(status: 422, message: "Slices are locked.") }
        store.clearSlices()
      default:
        throw AutomationFailure(status: 400, message: "operation must be newFromLayer, lock, or clear.")
      }
      var resp = state(share, document: document)
      resp["sliceCount"] = store.documentSlices.count
      resp["slicesLocked"] = store.slicesLocked
      return .json(resp)

    case CommandDeltaAPI.viewPixelAspectRatio:
      try requireFreshRevision()
      if case .string(let raw) = command.parameters["preset"] {
        guard let preset = PixelAspectRatioPreset(rawValue: raw) else {
          throw AutomationFailure(status: 400, message: "Unknown Pixel Aspect Ratio preset.")
        }
        let customFactor = command.parameters["factor"] != nil ? try command.number("factor", range: 0.1...10.0) : nil
        store.setPixelAspectRatio(preset: preset, customFactor: customFactor)
      }
      if let corr = try optionalBool("correction") {
        store.pixelAspectRatioCorrection = corr
      }
      var resp = state(share, document: document)
      resp["pixelAspectRatioPreset"] = store.pixelAspectRatioPreset.rawValue
      resp["pixelAspectRatioFactor"] = store.pixelAspectRatioFactor
      resp["pixelAspectRatioCorrection"] = store.pixelAspectRatioCorrection
      return .json(resp)

    case CommandDeltaAPI.viewThirtyTwoBitPreview:
      try requireFreshRevision()
      let exp = command.parameters["exposure"] != nil ? try command.number("exposure", range: -20...20) : store.thirtyTwoBitPreview.exposure
      let gam = command.parameters["gamma"] != nil ? try command.number("gamma", range: 0.1...9.99) : store.thirtyTwoBitPreview.gamma
      try store.setThirtyTwoBitPreview(exposure: exp, gamma: gam)
      var resp = state(share, document: document)
      resp["exposure"] = store.thirtyTwoBitPreview.exposure
      resp["gamma"] = store.thirtyTwoBitPreview.gamma
      return .json(resp)

    case CommandDeltaAPI.viewPreviewMode:
      try requireFreshRevision()
      if let pat = try optionalBool("patternPreview") { store.patternPreview = pat }
      if let pix = try optionalBool("pixelArtPreview") { store.pixelArtPreview = pix }
      var resp = state(share, document: document)
      resp["patternPreview"] = store.patternPreview
      resp["pixelArtPreview"] = store.pixelArtPreview
      return .json(resp)

    case CommandDeltaAPI.windowArrange:
      try requireFreshRevision()
      let layoutName = try command.string("layout")
      guard let layout = DocumentWindowArrangeLayout(rawValue: layoutName) else {
        throw AutomationFailure(status: 400, message: "Unknown arrange layout.")
      }
      controller.documentWindows.arrange(layout)
      var resp = state(share, document: document)
      resp["arranged"] = layout.rawValue
      return .json(resp)

    case CommandDeltaAPI.windowMatchView:
      try requireFreshRevision()
      let mode = try command.string("mode")
      switch mode {
      case "zoom": controller.documentWindows.matchView(zoom: true, location: false, rotation: false)
      case "location": controller.documentWindows.matchView(zoom: false, location: true, rotation: false)
      case "rotation": controller.documentWindows.matchView(zoom: false, location: false, rotation: true)
      case "all": controller.documentWindows.matchView(zoom: true, location: true, rotation: true)
      default: throw AutomationFailure(status: 400, message: "mode must be zoom, location, rotation, or all.")
      }
      var resp = state(share, document: document)
      resp["matched"] = mode
      return .json(resp)

    case CommandDeltaAPI.workspacePreset:
      try requireFreshRevision()
      let name = try command.string("name")
      try controller.workspaces.select(name)
      var resp = state(share, document: document)
      resp["workspace"] = controller.workspaces.activeName
      return .json(resp)

    case CommandDeltaAPI.windowPanel:
      try requireFreshRevision()
      let panel = try command.string("panel")
      let visible = try optionalBool("visible")
      switch panel {
      case "options":
        controller.workspaces.layout.visibility.options = visible ?? !controller.workspaces.layout.visibility.options
      case "tools":
        controller.workspaces.layout.visibility.tools = visible ?? !controller.workspaces.layout.visibility.tools
      default:
        break
      }
      var resp = state(share, document: document)
      resp["panel"] = panel
      resp["optionsVisible"] = controller.workspaces.layout.visibility.options
      resp["toolsVisible"] = controller.workspaces.layout.visibility.tools
      return .json(resp)

    case CommandDeltaAPI.typeAntiAlias:
      let rawMode = try command.string("mode")
      guard let mode = TypeAntialias(rawValue: rawMode) else {
        throw AutomationFailure(status: 400, message: "Invalid TypeAntialias mode.")
      }
      let layerID = try optionalLayerID() ?? store.activeLayer?.id
      guard let layerID else { throw AutomationFailure(status: 422, message: "Select a type layer.") }
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try TypeOutlineEngine.prepareSetAntiAlias(source, layerID: layerID, mode: mode)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.typeCreateWorkPath:
      let layerID = try optionalLayerID() ?? store.activeLayer?.id
      guard let layerID else { throw AutomationFailure(status: 422, message: "Select a type layer.") }
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try TypeOutlineEngine.prepareCreateWorkPath(source, layerID: layerID)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.typeConvertToShape:
      let layerID = try optionalLayerID() ?? store.activeLayer?.id
      guard let layerID else { throw AutomationFailure(status: 422, message: "Select a type layer.") }
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try TypeOutlineEngine.prepareConvertToShape(source, layerID: layerID)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.typeUpdateAll:
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try TypeOutlineEngine.prepareUpdateAllTextLayers(source)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.typeResolveMissingFonts:
      let fallback: String
      if case .string(let s) = command.parameters["fallbackFont"], !s.isEmpty { fallback = s } else { fallback = "HelveticaNeue" }
      let available = Set(NSFontManager.shared.availableFonts)
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try TypeOutlineEngine.prepareResolveMissingFonts(source, fallbackFont: fallback, available: available)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.typePasteLoremIpsum:
      let layerID = try optionalLayerID() ?? (store.editableType != nil ? store.activeLayer?.id : nil)
      let font = store.fontName, size = store.fontSize, color = store.brush.color
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try TypeOutlineEngine.preparePasteLoremIpsum(source, layerID: layerID, fontName: font, fontSize: size, color: color)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.videoFrameOp:
      let rawOp = try command.string("operation")
      guard let op = VideoLayerOperations.Operation(rawValue: rawOp) else {
        throw AutomationFailure(status: 400, message: "Invalid video frame operation.")
      }
      let layerID = try optionalLayerID() ?? store.activeLayer?.id
      guard let layerID else { throw AutomationFailure(status: 422, message: "Select a video layer.") }
      let fps = command.parameters["frameRate"] != nil ? try command.number("frameRate", range: 1...240) : 24.0
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        switch op {
        case .insertBlankFrame: try VideoLayerOperations.prepareInsertBlankFrame(source, layerID: layerID)
        case .duplicateFrame: try VideoLayerOperations.prepareDuplicateFrame(source, layerID: layerID)
        case .deleteFrame: try VideoLayerOperations.prepareDeleteFrame(source, layerID: layerID)
        case .interpretFootage: try VideoLayerOperations.prepareInterpretFootage(source, layerID: layerID, frameRate: fps)
        case .restoreFrame: try VideoLayerOperations.prepareRestoreFrames(source, layerID: layerID, all: false)
        case .restoreAllFrames: try VideoLayerOperations.prepareRestoreFrames(source, layerID: layerID, all: true)
        case .reloadFrame: try VideoLayerOperations.prepareReloadFrame(source, layerID: layerID)
        case .rasterize: try VideoLayerOperations.prepareRasterizeVideo(source, layerID: layerID)
        }
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.analysisMeasure:
      try requireFreshRevision()
      if command.parameters["pixelLength"] != nil || command.parameters["logicalLength"] != nil {
        let px = command.parameters["pixelLength"] != nil ? try command.number("pixelLength", range: 0.0001...1e6) : store.measurementScale.pixelLength
        let lg = command.parameters["logicalLength"] != nil ? try command.number("logicalLength", range: 0.0001...1e6) : store.measurementScale.logicalLength
        let units: String = { if case .string(let s) = command.parameters["units"], !s.isEmpty { return s }; return store.measurementScale.logicalUnits }()
        let sc = MeasurementScale(pixelLength: px, logicalLength: lg, logicalUnits: units)
        try sc.validate()
        store.measurementScale = sc
      }
      guard let rec = store.recordMeasurements() else {
        throw AutomationFailure(status: 422, message: store.error ?? "Measurement failed.")
      }
      var resp = state(share, document: document)
      resp["areaPixels"] = rec.areaPixels
      resp["areaLogical"] = rec.areaLogical
      resp["perimeterLogical"] = rec.perimeterLogical
      resp["grayMean"] = rec.grayMean
      resp["logCount"] = store.measurementLog.count
      return .json(resp)

    case CommandDeltaAPI.analysisScaleMarker:
      let length = try command.number("length", range: 0.0001...1e6)
      let sc = store.measurementScale
      let white = try optionalBool("white") ?? false
      try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
        try ImageAnalysisEngine.preparePlaceScaleMarker(source, logicalLength: length, scale: sc, position: .bottomLeft, white: white)
      }
      return .json(state(share, document: document))

    case CommandDeltaAPI.settingsConfigure:
      try requireFreshRevision()
      if case .string(let tabRaw) = command.parameters["tab"], let tab = PhotatoSettingsTab(rawValue: tabRaw) {
        PhotatoSettingsStore.shared.selectedTab = tab
      }
      if command.parameters["historyStates"] != nil {
        PhotatoSettingsStore.shared.model.historyStates = try command.integer("historyStates", range: 1...1000)
      }
      if let v = try optionalBool("useGPUProcessor") { PhotatoSettingsStore.shared.model.useGPUProcessor = v }
      if let v = try optionalBool("useSmartQuotes") { PhotatoSettingsStore.shared.model.useSmartQuotes = v }
      PhotatoSettingsStore.shared.save()
      var resp = state(share, document: document)
      resp["selectedTab"] = PhotatoSettingsStore.shared.selectedTab.rawValue
      resp["historyStates"] = PhotatoSettingsStore.shared.model.historyStates
      return .json(resp)

    case CommandDeltaAPI.generateImageAssets:
      try requireFreshRevision()
      let specs = ImageAssetsGenerator.specs(in: store.document)
      var resp = state(share, document: document)
      resp["assetCount"] = specs.count
      resp["assets"] = specs.map { ["filename": $0.filename, "format": $0.format.rawValue, "scale": $0.scaleFactor] }
      return .json(resp)

    case CommandDeltaAPI.notesImport:
      try requireFreshRevision()
      guard case .string(let text) = command.parameters["text"], !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        throw AutomationFailure(status: 400, message: "text must be a non-empty string.")
      }
      let notes = try DocumentNotesIO.decodeNotes(from: Data(text.utf8))
      store.documentNotes.append(contentsOf: notes)
      var resp = state(share, document: document)
      resp["noteCount"] = store.documentNotes.count
      return .json(resp)

    default:
      throw AutomationFailure(status: 400, message: "Unknown command.")
    }
  }
}
