import Foundation
import PhotoCraftCore

/// File > Scripts > Flatten All Layer Effects and Layer > Layer Style > Create Layer.
public enum LayerEffectsFlatten {
  public static let flattenAllTitle = "Flatten All Layer Effects"
  public static let createLayerTitle = "Create Layers from Style"

  public static func hasFlattenableEffects(in document: CraftDocument) -> Bool {
    guard document.animation == nil, document.videoTimeline == nil,
      !document.isChannelOnly, document.inkMode == nil, document.restrictedMode == nil
    else { return false }
    return document.layers.contains { layer in
      !document.isLocked(layer.id) && !document.isImageLocked(layer.id)
        && layer.style?.hasEffects == true && !layer.isGroup
    }
  }

  /// Renders each unlocked styled layer with its Layer Style baked into pixels and clears its style.
  public static func prepareFlattenAllEffects(_ document: CraftDocument) throws -> Command {
    try document.validate()
    guard document.animation == nil, document.videoTimeline == nil else {
      throw CraftError.unsupported("Flatten All Layer Effects in Timeline documents is not qualified.")
    }
    guard !document.isChannelOnly, document.inkMode == nil, document.restrictedMode == nil else {
      throw CraftError.unsupported("Flatten All Layer Effects requires a layered image document.")
    }
    var result = document
    for index in result.layers.indices {
      try Task.checkCancellation()
      let layer = result.layers[index]
      guard !result.isLocked(layer.id), !result.isImageLocked(layer.id),
        layer.style?.hasEffects == true, !layer.isGroup
      else { continue }
      let rendered = try renderIsolatedStyledLayer(layer, in: result)
      result.layers[index].content = .raster(rendered)
      if let nm = layer.nativeMode, let prevRGB = try? nm.surface(),
         let reconciled = try? nm.reconciled(with: rendered, previous: prevRGB) {
        result.layers[index].nativeMode = reconciled
      }
      result.layers[index].x = 0
      result.layers[index].y = 0
      result.layers[index].affine = nil
      result.layers[index].smartObject = nil
      result.layers[index].smartFilters = nil
      result.layers[index].style = nil
    }
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: flattenAllTitle))
  }

  /// Separates each enabled effect on `layerID` into its own raster layer (`Layer > Layer Style > Create Layer`).
  public static func prepareCreateStyleLayers(
    _ document: CraftDocument, layerID: UUID
  ) throws -> Command {
    try document.validate()
    guard let index = document.layers.firstIndex(where: { $0.id == layerID }) else {
      throw CraftError.invalid("Layer not found.")
    }
    let layer = document.layers[index]
    guard !document.isLocked(layerID), !document.isImageLocked(layerID),
      let style = layer.style, style.hasEffects, !layer.isGroup
    else {
      throw CraftError.invalid("Select an unlocked layer with active layer effects.")
    }
    let enabledEffects = style.effects.filter { $0.enabled && $0.opacity > 0 }
    guard !enabledEffects.isEmpty else {
      throw CraftError.invalid("Select a layer with visible effects.")
    }

    var baseNoEffects = layer
    baseNoEffects.style = nil
    let baseRendered = try renderIsolatedStyledLayer(baseNoEffects, in: document)

    var belowLayers: [Layer] = []
    var aboveLayers: [Layer] = []
    for effect in enabledEffects {
      try Task.checkCancellation()
      var singleStyle = style
      singleStyle.enabled = true
      singleStyle.effects = [effect]
      var probe = layer
      probe.style = singleStyle
      let withEffect = try renderIsolatedStyledLayer(probe, in: document)
      // Extract the effect's standalone raster contribution (outside-body effects keep pixels where base is clear or changed).
      let linear = withEffect.colorEncoding == .linearRGB
      var diff = try Surface(
        width: document.width, height: document.height,
        depth: document.depth, colorEncoding: withEffect.colorEncoding)
      let isBelow = effect.kind == .dropShadow || effect.kind == .outerGlow
      for y in 0..<document.height {
        for x in 0..<document.width {
          let a = linear ? baseRendered.linearPixel(x: x, y: y) : baseRendered.pixel(x: x, y: y)
          let b = linear ? withEffect.linearPixel(x: x, y: y) : withEffect.pixel(x: x, y: y)
          if isBelow {
            if a.a < 0.999 && b.a > 0 {
              if linear { diff.setLinearPixel(x: x, y: y, b) } else { diff.setPixel(x: x, y: y, b) }
            }
          } else {
            if b != a && b.a > 0 {
              if linear { diff.setLinearPixel(x: x, y: y, b) } else { diff.setPixel(x: x, y: y, b) }
            }
          }
        }
      }
      var fxLayer = Layer(name: "\(layer.name)'s \(effect.kind.title)", content: .raster(diff))
      fxLayer.parentID = layer.parentID
      fxLayer.blendMode = effect.blendMode
      fxLayer.opacity = 1
      if !isBelow { fxLayer.clipped = true }
      if isBelow { belowLayers.append(fxLayer) } else { aboveLayers.append(fxLayer) }
    }

    var result = document
    result.layers[index].style = nil
    // Insert belowLayers right before `index` and aboveLayers right after `index`.
    result.layers.insert(contentsOf: aboveLayers, at: index + 1)
    result.layers.insert(contentsOf: belowLayers, at: index)
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: createLayerTitle))
  }

  private static func renderIsolatedStyledLayer(_ layer: Layer, in document: CraftDocument) throws -> Surface {
    var solo = try CraftDocument(width: document.width, height: document.height, depth: document.depth)
    solo.modeDescriptor = document.modeDescriptor
    solo.workingICC = document.workingICC
    solo.patterns = document.patterns
    solo.globalLight = document.globalLight
    var copy = layer
    copy.parentID = nil
    copy.visible = true
    copy.blendMode = .normal
    copy.opacity = 1
    copy.clipped = nil
    solo.layers = [copy]
    solo.activeLayerID = copy.id
    return try Renderer.composite(solo)
  }
}
