import Foundation
import PhotoCraftCore

/// Per-composition facts for one immutable prepared document. Reused across output
/// patches; never retained as mutable document state or shared between workers.
final class CompositionFacts {
  private struct MaskKey: Hashable {
    let layerID: UUID
    let regional: Bool
  }
  static let maximumDerivedMaskCacheBytes=512*1024*1024
  let document: CraftDocument
  let patternPreparation = PatternFillSampler.PreparationCache()
  private let vectorViewport: IntRect?
  private let originals: [UUID:Layer]
  private var masks: [MaskKey:LayerMaskSampler] = [:]
  private var preparedMasks = Set<MaskKey>()
  private var opaqueBases: [UUID:Bool] = [:]
  private var opaqueGroups: [UUID:Bool] = [:]
  private var uniformRasterAlphas: [UUID: Float?] = [:]
  private var retainedDerivedMaskBytes = 0

  init(_ document: CraftDocument, vectorViewport: IntRect? = nil) {
    self.document = document
    let canvas = IntRect(x: 0, y: 0, width: document.width, height: document.height)
    self.vectorViewport = vectorViewport == canvas ? nil : vectorViewport
    originals = Dictionary(uniqueKeysWithValues: document.layers.map { ($0.id, $0) })
  }
  func mask(_ layer: Layer, region: IntRect? = nil) throws -> LayerMaskSampler? {
    var viewport: IntRect?
    if let bounds = vectorViewport, let region, region.width > 0, region.height > 0,
      layer.vectorMask.map({ vector in
        vector.enabled && (vector.feather > 0 || VectorRasterizer.usesRGB32RasterVectorMath(layer, in: document))
      }) == true,
      bounds.contains(region.x, region.y), bounds.contains(region.x + region.width - 1, region.y + region.height - 1)
    {
      viewport = bounds
    }
    guard let original=originals[layer.id], original.maskProperties==layer.maskProperties,
      original.vectorMask==layer.vectorMask, original.maskCoordinateTransform==layer.maskCoordinateTransform
    else {return try LayerMaskSampler.make(layer: layer, document: document, pixelRegion: region, vectorViewport: viewport)}
    let same: Bool
    switch (original.mask,layer.mask) {
    case (nil,nil):same=true
    case let(a?,b?):same=try a.changedTileBounds(comparedTo:b)==nil
    default:same=false
    }
    guard same else {return try LayerMaskSampler.make(layer: layer, document: document, pixelRegion: region, vectorViewport: viewport)}
    let globalKey = MaskKey(layerID: layer.id, regional: false)
    if preparedMasks.contains(globalKey) { return masks[globalKey] }
    let key = MaskKey(layerID: layer.id, regional: viewport != nil)
    if !preparedMasks.contains(key) {
      let sampler=try LayerMaskSampler.make(layer:layer,document:document,
        pixelRegion:.init(x:0,y:0,width:document.width,height:document.height), vectorViewport: viewport)
      let cost=derivedMaskBytes(layer,sampler:sampler)
      if cost <= Self.maximumDerivedMaskCacheBytes-retainedDerivedMaskBytes {
        masks[key]=sampler;preparedMasks.insert(key);retainedDerivedMaskBytes += cost
      }
      return sampler
    }
    return masks[key]
  }
  private func derivedMaskBytes(_ layer: Layer,sampler:LayerMaskSampler?) -> Int {
    var total=0
    func tiled(_ w:Int,_ h:Int)->Int {((w+63)/64)*((h+63)/64)*64*64*16}
    let properties=layer.effectiveMaskProperties
    if layer.mask != nil,properties.enabled,properties.feather>0 {
      total += MaskSampler.maximumFeatherCacheBytes
    }
    if let vector=layer.vectorMask,vector.enabled {
      if vector.rawCoverage(in: document) != nil {
        if vector.feather > 0 { total += MaskSampler.maximumFeatherCacheBytes }
      }
      else if let bytes = sampler?.vectorFeatherBytes { total += bytes }
      else if let source=sampler?.vectorTileSource {total += source.allocatedBytes}
      else if document.width<=Surface.maximumDensePixels/document.height {
        let pad=2*Int(ceil(vector.feather*3))
        total += tiled(document.width+pad,document.height+pad)
        if vector.feather > 0 {total += MaskSampler.maximumFeatherCacheBytes}
      }
    }
    return total
  }
  func opaqueBase(_ layer: Layer?) throws -> Bool {
    guard let layer else {return false}
    if let cached=opaqueBases[layer.id] {return cached}
    let value: Bool
    if layer.opacity==1, layer.x==0, layer.y==0, layer.affine==nil,
      case .raster(let source)=layer.content,
      source.width==document.width, source.height==document.height,
      let maskUnit=try unitMask(layer) {
      value=try maskUnit && source.isOpaque()
    } else {value=try RGB32NormalRenderer.hasOpaqueBase(layer,document:document)}
    opaqueBases[layer.id]=value;return value
  }
  func opaqueGroup(_ layer: Layer, firstChildOpaque: Bool) throws -> Bool {
    if let cached=opaqueGroups[layer.id] {return cached}
    var value=layer.opacity==1 && firstChildOpaque
    if value {
      if let proved=try unitMask(layer) {value=proved}
      else if let sampler=try mask(layer) {
        scan:for y in 0..<document.height {
          try Task.checkCancellation()
          for x in 0..<document.width where sampler.coverage(x:Double(x)+0.5,y:Double(y)+0.5) != 1 {
            value=false;break scan
          }
        }
      }
    }
    opaqueGroups[layer.id]=value;return value
  }

  func uniformRasterAlpha(_ source: Surface, layerID: UUID) throws -> Float? {
    if let result = uniformRasterAlphas[layerID] { return result }
    let result = try RGB32NormalRenderer.uniformRasterAlpha(source)
    uniformRasterAlphas.updateValue(result, forKey: layerID)
    return result
  }

  /// Exact at aligned integer sample centers, including cropped masks with an
  /// independent outside value. Unknown geometries use the existing global test.
  private func unitMask(_ layer: Layer) throws -> Bool? {
    if let vector=layer.vectorMask,vector.enabled,vector.density != 0 {
      if vector.feather > 0 {
        // A real viewport sample can disprove global opacity. Use the full
        // mask for affirmative proofs, including clipping and copy paths.
        if let viewport = vectorViewport, viewport.width > 0, viewport.height > 0,
          let sampler = try mask(layer, region: viewport),
          sampler.coverage(x: Double(viewport.x + viewport.width / 2) + 0.5,
            y: Double(viewport.y + viewport.height / 2) + 0.5) != 1
        { return false }
        if let sampler = try mask(layer) {
          if let vectorUnit = try sampler.rectangleFeatherIsUnit(width: document.width, height: document.height) {
            if !vectorUnit { return false }
          } else {
            guard let rectangles = sampler.vectorFeatherSupport, sampler.vectorFeatherOutside == 1
            else { return nil }
            for patch in GeometryPatchRegions(width: document.width, height: document.height, rectangles: rectangles) {
              if let coverage = sampler.constantFeatheredVectorCoverage(in: patch) {
                if coverage != 1 { return false }
                continue
              }
              for y in patch.y..<(patch.y + patch.height) {
                try Task.checkCancellation()
                for x in patch.x..<(patch.x + patch.width) where sampler.featheredVectorCoverage(x: x, y: y) != 1 {
                  return false
                }
              }
            }
          }
        }
      } else {
        guard document.width > Surface.maximumDensePixels / document.height else { return nil }
        let regeneration = try VectorRasterizer.usesRGB32RasterVectorMath(layer, in: document)
          ? VectorRasterizer.makeRGB32RasterVectorCoverage(vector.path) : nil
        let vectorUnit = regeneration?.unitCoverageInCanvas(width: document.width, height: document.height, density: vector.density)
        if let vectorUnit {
          if !vectorUnit { return false }
        } else if let source = try mask(layer)?.vectorTileSource {
          func adjusted(_ sample: Float) -> Float {
            let value = unit(sample)
            return regeneration != nil ? MaskSampler.rgb32MaskDensity(value, density: vector.density)
              : (vector.density == 1 ? value : 1 - vector.density * (1 - value))
          }
          let side = Surface.tileSide
          let columns = (source.width + side - 1) / side, rows = (source.height + side - 1) / side
          if source.tileCount < columns * rows && adjusted(source.defaultPixel.r) != 1 { return false }
          guard try source.allStoredSamplesSatisfy({ adjusted($0.r) == 1 }) else { return false }
        }
      }
    }
    guard let source=layer.mask else {return true}
    let p=layer.effectiveMaskProperties
    if !p.enabled || p.density==0 {return true}
    let t=layer.maskCoordinateTransform
    if p.feather > 0, layer.vectorMask == nil {
      guard let sampler = try mask(layer) else { return true }
      return try sampler.unitCoverageOfFeatheredPixelMask(
        in: IntRect(x: 0, y: 0, width: document.width, height: document.height))
    }
    guard p.feather==0,t.a==1,t.b==0,t.c==0,t.d==1,
      t.tx==t.tx.rounded(),t.ty==t.ty.rounded(),t.tx>=0,t.ty>=0,
      t.tx+Double(source.width)<=Double(document.width),
      t.ty+Double(source.height)<=Double(document.height) else {return nil}
    func unitCoverage(_ raw: Float) -> Bool {
      var value=unit(raw);if p.inverted {value=1-value}
      return (p.density==1 ? value:1-p.density*(1-value))==1
    }
    if source.width != document.width || source.height != document.height,
      !unitCoverage(p.outside) {return false}
    return try source.allStoredSamplesSatisfy { stored in
      unitCoverage(source.colorEncoding == .linearRGB ? SRGBTransfer.encoded(stored).r:stored.r)
    }
  }
}
