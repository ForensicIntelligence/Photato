import Foundation

/// Document-wide Layer Style batch operations (Hide/Show All Effects, Scale Effects)
/// and document-wide pixel mask flattening (File > Scripts > Flatten All Masks).
public enum LayerStyleBatch {
  public static let hideEffectsTitle = "Hide All Effects"
  public static let showEffectsTitle = "Show All Effects"
  public static let scaleEffectsTitle = "Scale Effects"
  public static let flattenMasksTitle = "Flatten All Masks"

  public static func hasAnyStyledLayers(in document: CraftDocument) -> Bool {
    document.layers.contains {
      !document.isLocked($0.id) && $0.style?.effects.isEmpty == false
    }
  }

  public static func areAllEffectsHidden(in document: CraftDocument) -> Bool {
    let styled = document.layers.filter {
      !document.isLocked($0.id) && $0.style?.effects.isEmpty == false
    }
    return !styled.isEmpty && styled.allSatisfy { $0.style?.enabled == false }
  }

  public static func toggleAllEffectsTitle(in document: CraftDocument) -> String {
    areAllEffectsHidden(in: document) ? showEffectsTitle : hideEffectsTitle
  }

  /// Toggles `style.enabled` across all unlocked layers that have effects.
  /// Pass `hide: true` to force hide, `hide: false` to force show, or `nil` to toggle.
  public static func prepareToggleAllEffects(
    _ document: CraftDocument, hide: Bool? = nil
  ) throws -> Command {
    try document.validate()
    guard hasAnyStyledLayers(in: document) else {
      throw CraftError.invalid("There are no editable layer effects in this document.")
    }
    let shouldHide = hide ?? !areAllEffectsHidden(in: document)
    let targetEnabled = !shouldHide
    var result = document
    for index in result.layers.indices {
      try Task.checkCancellation()
      guard !document.isLocked(result.layers[index].id),
        var style = result.layers[index].style, !style.effects.isEmpty
      else { continue }
      if style.enabled != targetEnabled {
        style.enabled = targetEnabled
        result.layers[index].style = style
      }
    }
    try result.validate()
    return .preparedAction(.init(
      source: document, result: result,
      title: shouldHide ? hideEffectsTitle : showEffectsTitle))
  }

  /// Scales dimensional parameters on a LayerStyle by `percent` (1% to 1000%).
  public static func scaled(
    _ style: LayerStyle, percent: Double, in document: CraftDocument? = nil
  ) throws -> LayerStyle {
    guard percent.isFinite, (1...1000).contains(percent) else {
      throw CraftError.invalid("Scale Effects percentage must be between 1% and 1000%.")
    }
    let factor = percent / 100.0
    var updated = style
    for i in updated.effects.indices {
      var effect = updated.effects[i]
      effect.size = min(250, max(0, effect.size * factor))
      let minDist = effect.advanced == nil ? 0.0 : -30000.0
      effect.distance = min(30000, max(minDist, effect.distance * factor))
      effect.soften = min(16, max(0, effect.soften * factor))
      if var pat = effect.pattern {
        pat.placement.scale = Float(min(1000, max(1, Double(pat.placement.scale) * factor)))
        effect.pattern = pat
      }
      if var grad = effect.gradient {
        grad.placement.scale = Float(min(100, max(0.01, Double(grad.placement.scale) * factor)))
        effect.gradient = grad
      }
      if var adv = effect.advanced {
        if var tex = adv.texture {
          tex.pattern.scale = Float(min(100, max(0.01, Double(tex.pattern.scale) * factor)))
          adv.texture = tex
        }
        if var paint = adv.paint {
          if var pat = paint.pattern {
            pat.scale = Float(min(100, max(0.01, Double(pat.scale) * factor)))
            paint.pattern = pat
          }
          if var grad = paint.gradient {
            grad.placement.scale = Float(min(100, max(0.01, Double(grad.placement.scale) * factor)))
            paint.gradient = grad
          }
          adv.paint = paint
        }
        effect.advanced = adv
      }
      updated.effects[i] = effect
    }
    try updated.validate(in: document)
    return updated
  }

  public static func prepareScaleEffects(
    _ document: CraftDocument, layerID: UUID, percent: Double
  ) throws -> Command {
    try document.validate()
    guard let index = document.layers.firstIndex(where: { $0.id == layerID }) else {
      throw CraftError.invalid("Layer not found.")
    }
    guard !document.isLocked(layerID), let style = document.layers[index].style,
      !style.effects.isEmpty
    else {
      throw CraftError.invalid("Select an unlocked layer with layer effects to scale.")
    }
    var result = document
    result.layers[index].style = try scaled(style, percent: percent, in: document)
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: scaleEffectsTitle))
  }

  public static func hasFlattenableMasks(in document: CraftDocument) -> Bool {
    guard document.animation == nil, document.videoTimeline == nil,
      !document.isChannelOnly, document.inkMode == nil, document.restrictedMode == nil
    else { return false }
    return document.layers.contains {
      $0.canApplyPixelMask && !document.isLocked($0.id) && !document.isImageLocked($0.id)
    }
  }

  /// Applies all unlocked raster layer masks across the document in one atomic Undo step.
  public static func prepareFlattenAllMasks(_ document: CraftDocument) throws -> Command {
    try document.validate()
    guard document.animation == nil, document.videoTimeline == nil else {
      throw CraftError.unsupported("Flatten All Masks in Timeline documents is not qualified.")
    }
    guard !document.isChannelOnly, document.inkMode == nil, document.restrictedMode == nil else {
      throw CraftError.unsupported("Flatten All Masks requires a layered image document.")
    }
    var result = document
    for index in result.layers.indices {
      try Task.checkCancellation()
      let layer = result.layers[index]
      guard layer.canApplyPixelMask, !result.isLocked(layer.id), !result.isImageLocked(layer.id)
      else { continue }
      result.layers[index] = try layer.applyingPixelMask(in: result)
    }
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: flattenMasksTitle))
  }
}
