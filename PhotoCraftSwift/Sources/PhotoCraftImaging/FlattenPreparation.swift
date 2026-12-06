import Foundation
import PhotoCraftCore

public enum FlattenPreparation {
  private static let bakedRGB16Record = PSDLayerComps.Metadata(
    signature: Data("8BIM".utf8), key: "PhFB", flags: Data(repeating: 0, count: 4),
    data: Data([1, 0, 0, 0]))
  private static let bakedRGB16Metadata: Data = {
    var writer = PSDWriter()
    writer.n(1, 4)
    writer.data.append(bakedRGB16Record.encoded)
    return writer.data
  }()

  static func preservesBakedRGB16Samples(_ layer: Layer) -> Bool {
    guard let metadata = layer.sourceTags?["shmd"] else { return false }
    if metadata == bakedRGB16Metadata { return true }
    return (try? PSDLayerComps.metadata(metadata))?.contains {
      $0.signature == bakedRGB16Record.signature && $0.key == bakedRGB16Record.key
        && $0.data == bakedRGB16Record.data
    } == true
  }

  public static func command(_ document: CraftDocument) throws -> Command {
    .flattenImage(try prepare(document))
  }
  public static func command(_ document: CraftDocument, using snapshot: RenderSnapshot?) throws -> Command {
    .flattenImage(try prepare(document, using: snapshot))
  }

  public static func prepare(_ document: CraftDocument, using snapshot: RenderSnapshot? = nil) throws -> FlattenImageEdit {
    try document.validate(); try Task.checkCancellation()
    if let reason = FlattenImageEdit.unavailableReason(document) { throw CraftError.unsupported(reason) }
    var result = document
    let layer: Layer
    if let descriptor = document.modeDescriptor {
      var retained: Layer
      if document.layers.count == 1, let first = document.layers.first,
        InkModeInput.isAlignedRaster(first, in: document), let native = first.nativeMode, native.isOpaque {
        retained = first
      } else if let native = try InkModeInput.retainedLayeredComponents(document,
        indices: Array(0..<descriptor.mode.componentCount), includeAlignedRaster: true) {
        retained = Layer(name: "Background", content: .raster(try native.surface()))
        retained.id = backgroundID(in: document)
        retained.nativeMode = native
      } else {
        throw CraftError.unsupported("This native component stack needs additional numerical composition support.")
      }
      retained.name = "Background"; retained.background = true; retained.protection = []
      retained.linkID = nil; retained.linkDisabled = nil
      retained.sourceTags = ["lyid": Data(repeating:0,count:4)]
      layer = retained
    } else {
      let composite: Surface
      // Compact RGB raster stacks can reuse the editor's full-resolution composite,
      // including the original linear Float32 samples in an HDR document.
      let compactRasterStack = document.width <= LayerStyleRenderer.maximumDirectRegionPixels / document.height
        && document.layers.allSatisfy { layer in
          guard case .raster = layer.content else { return false }
          return layer.parentID == nil && !layer.isClipped && layer.smartObject == nil
            && layer.smartFilters == nil && layer.warp == nil && layer.nativeMode == nil
        }
      if compactRasterStack {
        if let snapshot, snapshot.document == document {
          composite = snapshot.surface
        } else {
          composite = try Renderer.compositeValidated(document)
        }
      } else {
        composite = try Renderer.compositePaged(document)
      }
      let pixels = try BackgroundLayer.opaque(composite, over: .white, storing: document.depth)
      var background = Layer(name: "Background", content: .raster(pixels))
      background.id = backgroundID(in: document)
      background.background = true
      background.sourceTags = ["lyid": Data(repeating: 0, count: 4)]
      if document.depth == .u16 {
        // PSD and PSB already preserve entries in the layer metadata envelope.
        background.sourceTags?["shmd"] = bakedRGB16Metadata
      }
      layer = background
    }
    result.layers = [layer]; result.activeLayerID = layer.id; result.artboardOrigin = nil
    // Channels, guides, paths, working profiles, comps, metadata and libraries stay
    // document-owned. Removed layer references remain observable through their APIs.
    try result.validate(); try Task.checkCancellation()
    return FlattenImageEdit(source:document,result:result)
  }

  private static func backgroundID(in document: CraftDocument) -> UUID {
    document.layers.first(where: \.isBackground)?.id
      ?? (document.layers.count == 1 ? document.layers[0].id : UUID())
  }
}
