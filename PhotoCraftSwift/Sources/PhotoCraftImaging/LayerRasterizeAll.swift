import Foundation
import PhotoCraftCore

/// Rasterizes every eligible unlocked non-raster layer across the document in one atomic Undo step.
public enum LayerRasterizeAll {
  public static let title = "Rasterize All Layers"

  public static func isRasterizable(_ layer: Layer, in document: CraftDocument) -> Bool {
    guard !document.isLocked(layer.id), !document.isImageLocked(layer.id) else { return false }
    if layer.smartObject != nil { return true }
    switch layer.content {
    case .text, .shape, .fill, .gradientFill, .patternFill:
      return true
    case .raster, .group, .adjustment:
      return false
    }
  }

  public static func hasRasterizableLayers(in document: CraftDocument) -> Bool {
    guard document.animation == nil, document.videoTimeline == nil,
      !document.isChannelOnly, document.inkMode == nil, document.restrictedMode == nil
    else { return false }
    return document.layers.contains { isRasterizable($0, in: document) }
  }

  public static func prepare(_ document: CraftDocument) throws -> Command {
    try document.validate()
    guard document.animation == nil, document.videoTimeline == nil else {
      throw CraftError.unsupported("Rasterize All Layers in Timeline documents is not qualified.")
    }
    guard !document.isChannelOnly, document.inkMode == nil, document.restrictedMode == nil else {
      throw CraftError.unsupported("Rasterize All Layers requires a layered image document.")
    }
    var result = document
    for id in document.layers.map(\.id) {
      try Task.checkCancellation()
      guard let layer = result.layers.first(where: { $0.id == id }),
        isRasterizable(layer, in: result)
      else { continue }
      let command = try SmartObjectIO.rasterizationCommand(layer, in: result)
      try command.apply(to: &result)
    }
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: title))
  }
}

/// Prepares Select > Grow and Select > Similar from document/layer pixels.
public struct SelectionColorExpandRequest: Sendable {
  public var layerID: UUID
  public var mode: SelectionColorExpand.Mode
  public var options: ColorMatchOptions
  public var sampleAllLayers: Bool
  public var mask: Bool

  public init(
    layerID: UUID,
    mode: SelectionColorExpand.Mode,
    options: ColorMatchOptions,
    sampleAllLayers: Bool,
    mask: Bool = false
  ) {
    self.layerID = layerID
    self.mode = mode
    self.options = options
    self.sampleAllLayers = sampleAllLayers
    self.mask = mask
  }

  public func command(in document: CraftDocument) throws -> Command {
    try options.validate()
    try Task.checkCancellation()
    guard document.colorMode == .rgb else {
      throw CraftError.unsupported("Select \(mode.title) currently requires an RGB document.")
    }
    guard document.selection != nil else {
      throw CraftError.invalid("Make a selection first.")
    }
    let source = try Renderer.cloneSample(
      in: document, layerID: layerID,
      sampling: sampleAllLayers && !mask ? .all : .current,
      mask: mask)
    return try SelectionColorExpand.prepare(
      document, source: source, mode: mode, options: options, mask: mask)
  }
}
