import Foundation
import PhotoCraftAI
import PhotoCraftCore
import PhotoCraftImaging

extension DocumentIO {
  private static let appleGenerationTags = GeneratedVariations.resultKeys + [GeneratedVariations.key]
  private static let generatedCopyTags = appleGenerationTags + [PSDCodec.fillVariationTag, PSDCodec.fillContextTag]

  static func hasGeneratedImageRecords(_ document: CraftDocument, appleOnly: Bool = false) -> Bool {
    let keys = appleOnly ? appleGenerationTags : generatedCopyTags
    return document.layers.contains { layer in keys.contains { layer.sourceTags?[$0] != nil } }
  }

  /// Package generated alternatives in a Photoshop-readable Smart Object for derived PSD/PSB output.
  /// Keep the original Photato document and its generation session intact.
  static func generatedPhotoshopCopy(_ document: CraftDocument) throws -> CraftDocument {
    guard hasGeneratedImageRecords(document) else { return document }
    var copy = document
    var sources: [UUID: SmartObject] = [:]
    for layer in document.layers
      where layer.sourceTags?[GeneratedVariations.key] != nil || layer.sourceTags?[PSDCodec.fillVariationTag] != nil
    {
      try Task.checkCancellation()
      guard let object = layer.smartObject, sources[object.sourceID] == nil else { continue }
      var inner = try SmartObjectIO.sourceDocument(object)
      for index in inner.layers.indices {
        for key in generatedCopyTags { inner.layers[index].sourceTags?.removeValue(forKey: key) }
      }
      let format: PSDFileFormat =
        object.mediaType == "application/x-photoshop" || max(inner.width, inner.height) > PSDFileFormat.psd.maximumDimension
        || inner.estimatedResidentBytes > 256 * 1_024 * 1_024 ? .psb : .psd
      let bytes = try PSDCodec.writeRasterLayers(inner, format: format)
      var exported = object
      let stem = (object.fileName as NSString).deletingPathExtension
      exported.fileName = stem + (format == .psd ? ".psd" : ".psb")
      exported.mediaType = format == .psd ? "image/vnd.adobe.photoshop" : "application/x-photoshop"
      exported.data = bytes
      try exported.validate()
      sources[object.sourceID] = exported
    }
    for index in copy.layers.indices {
      for key in generatedCopyTags { copy.layers[index].sourceTags?.removeValue(forKey: key) }
      if let object = copy.layers[index].smartObject, var exported = sources[object.sourceID] {
        exported.layerComps?.selectedID = object.layerComps?.selectedID
        copy.layers[index].smartObject = exported
      }
    }
    return copy
  }
}
