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

  static let commandNames: Set<String> = [
    deleteHidden, rasterizeAll, flattenAllMasks,
    hideAllEffects, scaleEffects, purge,
    selectionGrow, selectionSimilar, viewFlipHorizontal,
  ]

  static var capabilities: [String: Any] {
    [
      "commands": [
        deleteHidden, rasterizeAll, flattenAllMasks,
        hideAllEffects, scaleEffects, purge,
        selectionGrow, selectionSimilar, viewFlipHorizontal,
      ],
      "purgeTargets": PurgeTarget.allCases.map(\.rawValue),
      "scaleEffectsRange": [1, 1000],
      "selectionExpandModes": SelectionColorExpand.Mode.allCases.map(\.rawValue),
      "transaction": "Document-mutating commands execute through the shared native engine with revision checks, busy guards, and one Undo step; view.flipHorizontal and document.purge leave document pixels unchanged.",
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

    default:
      throw AutomationFailure(status: 400, message: "Unknown command.")
    }
  }
}
