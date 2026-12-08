import Foundation

/// Removes all hidden layers (and descendants of hidden groups) in a single atomic edit.
public enum HiddenLayerDeletion {
  public static let title = "Delete Hidden Layers"

  public static func unavailableReason(_ document: CraftDocument) -> String? {
    if document.animation != nil || document.videoTimeline != nil {
      return "Delete Hidden Layers in Timeline documents is not qualified."
    }
    if document.isChannelOnly || document.inkMode != nil || document.restrictedMode != nil {
      return "Delete Hidden Layers requires a layered image document."
    }
    return nil
  }

  public static func layerIDs(in document: CraftDocument) throws -> Set<UUID> {
    if let reason = unavailableReason(document) { throw CraftError.unsupported(reason) }
    let index = LayerHierarchyIndex(document)
    var removed = Set<UUID>()
    for layer in document.layers {
      try Task.checkCancellation()
      guard !layer.isBackground, !index.effectiveProtection(layer.id).fullyLocks else { continue }
      let effectivelyHidden = !layer.visible
        || index.ancestors(of: layer.id).contains { !$0.visible }
      if effectivelyHidden {
        removed.insert(layer.id)
      }
    }
    // Keep at least one editable layer (and its ancestors) so document invariants stay valid.
    if !document.layers.isEmpty, removed.count == document.layers.count {
      let survivor = document.layers[0]
      removed.remove(survivor.id)
      for parent in index.ancestors(of: survivor.id) { removed.remove(parent.id) }
    }
    return removed
  }

  public static func hasHiddenLayers(in document: CraftDocument) -> Bool {
    guard unavailableReason(document) == nil else { return false }
    return (try? !layerIDs(in: document).isEmpty) ?? false
  }

  public static func prepare(_ document: CraftDocument) throws -> Command {
    let ids = try layerIDs(in: document)
    var result = document
    if !ids.isEmpty {
      try Command.deleteLayers(ids).apply(to: &result)
      if let active = document.activeLayerID, !ids.contains(active) {
        result.activeLayerID = active
      }
    }
    let targets = document.layers.filter { ids.contains($0.id) }.map {
      ActionLayerTarget($0.id, in: document)
    }
    return .preparedAction(.init(
      source: document, result: result, title: title,
      recording: targets.isEmpty ? nil : .delete(targets)))
  }
}
