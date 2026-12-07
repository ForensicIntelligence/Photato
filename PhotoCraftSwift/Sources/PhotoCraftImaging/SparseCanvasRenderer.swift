import Foundation
import PhotoCraftCore

/// Exact coordinate-independent raster stacks. Logical extent does not determine
/// the working set: missing source and composite tiles retain an implicit value.
enum SparseCanvasRenderer {
  static func composite(_ d: CraftDocument, alphaFacts: RGB32NormalRenderer.AlphaFacts? = nil,
    permitsSingleOpaqueCopy: Bool = true) throws -> Surface?
  {
    guard d.inkMode == nil, d.restrictedMode == nil, d.videoTimeline == nil,
      d.layers.allSatisfy({ !$0.isGroup && $0.parentID == nil && !$0.isClipped }) else { return nil }
    let layers = d.layers.filter { $0.visible && $0.opacity > 0 && $0.style?.restrictedChannels?.count != 3 }
    let hasBlendIf = layers.contains { $0.style?.blendIf?.isDefault == false }
    if hasBlendIf {
      guard d.colorMode == .rgb, layers.allSatisfy({ layer in
        guard case .raster(let source) = layer.content else { return false }
        return source.depth == d.depth && source.width == d.width && source.height == d.height
          && layer.coordinateTransform == .identity && layer.blendMode == .normal
          && (layer.mask == nil || !layer.effectiveMaskProperties.enabled) && layer.sourceProjection == nil
          && layer.importedSmartAppearance == nil
      }) else { return nil }
    }
    guard layers.allSatisfy({ layer in
      let t=layer.coordinateTransform
      let pointwiseTone = layer.style?.blendIf?.isDefault == false && layer.style?.hasEffects == false
      guard t.a==1,t.b==0,t.c==0,t.d==1,t.tx==t.tx.rounded(),t.ty==t.ty.rounded(),layer.vectorMask == nil,
        (layer.style == nil || layer.style?.isChannelBlendingOnly==true || pointwiseTone), layer.smartObject?.pdfSource == nil, layer.smartFilters == nil,
        layer.warp == nil, layer.blendMode != .dissolve else { return false }
      if let mask=layer.mask,layer.effectiveMaskProperties.enabled {
        guard mask.width==d.width,mask.height==d.height,
          layer.maskCoordinateTransform == .identity,layer.effectiveMaskProperties.feather==0 else {return false}
      }
      switch layer.content {
      case .raster: return true
      case .fill: return true
      case .shape(let shape):
        return shape.definition.map(ShapeRenderer.hasImplicitExterior) == true && t == .identity
          && shape.width == d.width && shape.height == d.height
      default: return false
      }
    }) else { return nil }
    let linearNormal = d.depth == .f32 && layers.allSatisfy {
      if case .raster = $0.content { return $0.blendMode == .normal }; return false
    }
    let whitePadding = linearNormal && RGB32NormalRenderer.usesWhitePadding(d)
    let integerNormalRaster = Renderer.usesIntegerNormalRasterForFlatStack(d)
    // An ordinary unfiltered Smart Object draws its validated raster cache.
    // Its retained source metadata does not change pointwise pixel composition.
    // PDF sources retain their independent preparation path.
    let sources=try layers.enumerated().map {index, layer -> Surface in
      var source=try Renderer.layerSurface(layer,in:d)
      if !layer.isCanvasFill && (layer.coordinateTransform != .identity || source.width != d.width || source.height != d.height) {
        if index == 0, whitePadding, let offset = layer.coordinateTransform.integralTranslation {
          source = try source.reframedExactly(bounds: .init(x: -offset.x, y: -offset.y,
            width: d.width, height: d.height), fill: RGB32NormalRenderer.transparentWhite)
        } else {
          source=try RasterGeometry.render(source,transform:layer.coordinateTransform,
            bounds:IntRect(x:0,y:0,width:d.width,height:d.height),method:.nearest)
        }
      }
      let properties=layer.effectiveMaskProperties
      guard let mask=layer.mask,properties.enabled else {return source}
      let encodedMask = mask.colorEncoding == .linearRGB
        ? try mask.mappedStoredSamples(encoding:.sRGB) { SRGBTransfer.encoded($0) } : mask
      let numeric=try encodedMask.floatingStorageView().interpretingSamples(as:source.colorEncoding)
      let integer16 = integerNormalRaster && d.depth == .u16
      let roundsDensity = integer16 && mask.depth == .u16
      return try source.combiningStoredSamples(with: numeric) { pixel, sample in
        var coverage = unit(sample.r)
        if properties.inverted { coverage = 1 - coverage }
        if properties.density != 1 {
          coverage = roundsDensity ? MaskSampler.rgb16MaskDensity(coverage, density: properties.density)
            : 1 - properties.density * (1 - coverage)
        }
        var pixel = pixel
        pixel.a = integer16 ? NormalLayerComposite.applyClippedPixelMask(coverage, to: pixel.a, depth: .u16)
          : pixel.a * coverage
        return pixel
      }
    }
    if permitsSingleOpaqueCopy, !hasBlendIf, !(integerNormalRaster && d.depth == .u16),
      layers.count == 1, let layer = layers.first, layer.opacity == 1, layer.blendMode == .normal,
      case .raster = layer.content,
      let source=sources.first,source.colorEncoding == (d.depth == .f32 ? .linearRGB : .sRGB) {
      let share = try source.allStoredSamplesSatisfy { $0.a == 1 }
      if share,layer.style?.restrictedChannels?.isEmpty != false { return try source.floatingStorageView() }
    }
    let arithmetic = RGB32NormalRenderer.Arithmetic.observed(in: d) ?? .platform
    let opaque: Bool
    if let alphaFacts {
      opaque = alphaFacts.opaqueBase
    } else if linearNormal, let first = layers.first, first.opacity == 1, let s = sources.first,
      first.style == nil || first.style?.isChannelBlendingOnly == true
    {
      opaque = try s.allStoredSamplesSatisfy { $0.a == 1 }
    } else { opaque = false }
    var output = try Renderer.emptyCanvas(d, fill: whitePadding ? RGB32NormalRenderer.transparentWhite : .clear)
    var backdropAlpha: Float? = 0
    for (index, layer) in layers.enumerated() {
      try Task.checkCancellation()
      var source = sources[index]
      let encoding: SurfaceColorEncoding = d.depth == .f32 ? .linearRGB : .sRGB
      if source.colorEncoding != encoding {
        source = try source.mappedStoredSamples(encoding: encoding) {
          encoding == .linearRGB ? SRGBTransfer.linear($0) : SRGBTransfer.encoded($0)
        }
      }
      if let style = layer.style, let settings = style.blendIf, !settings.isDefault {
        let blend = BlendIfRenderer(settings, depth: d.depth, opacity: layer.opacity, fill: style.fillOpacity,
          opaqueFloatBackdrop: opaque && index > 0)
        backdropAlpha = opaque && index > 0 ? 1 : nil
        output = try output.combiningStoredSamples(with: source) { backdrop, pixel in
          guard let result = blend.composite(pixel, over: backdrop, mode: .normal, x: 0, y: 0,
            includesTransparentSource: d.depth == .f32) else { return backdrop }
          return BlendChannelRestrictions.applying(style.restrictedChannels, after: result, before: backdrop)
        }
      } else if linearNormal {
        let opacity = RGB32NormalRenderer.expandedOpacity(layer.opacity, opaque: opaque)
        let unmasked = alphaFacts.map { !$0.maskedLayers.contains(layer.id) }
          ?? (layer.mask == nil || !layer.effectiveMaskProperties.enabled)
        let copiesSource: Bool
        if index > 0, backdropAlpha != nil, unmasked,
          case .raster(let original) = layer.content,
          RGB32NormalRenderer.canCopyOpaqueRaster(layer, source: original, in: d) {
          if let alphaFacts {
            copiesSource = alphaFacts.uniformAlpha[layer.id] == 1
          } else {
            copiesSource = try source.isOpaque()
          }
        } else {
          copiesSource = false
        }
        let sourceAlpha: Float?
        if opaque || copiesSource || !unmasked {
          sourceAlpha = nil
        } else if let alphaFacts {
          sourceAlpha = alphaFacts.uniformAlpha[layer.id]
        } else {
          sourceAlpha = try RGB32NormalRenderer.uniformAlpha(layer, source: source, in: d, facts: nil)
        }
        backdropAlpha = RGB32NormalRenderer.compositeUniformAlpha(backdrop: backdropAlpha,
          source: sourceAlpha.map { unit($0 * opacity) }, seeded: index > 0,
          opaque: opaque, copiesSource: copiesSource, arithmetic: arithmetic)
        output = try output.combiningStoredSamples(with: source) { backdrop, source in
          var pixel = source; pixel.a = unit(pixel.a * opacity)
          let mixed = try index == 0 ? pixel : RGB32NormalRenderer.blend(backdrop, pixel, opaque: opaque,
            copiesSource: copiesSource, arithmetic: arithmetic)
          return BlendChannelRestrictions.applying(layer.style?.restrictedChannels,after:mixed,before:backdrop)
        }
      } else {
        output = try output.combiningStoredSamples(with: source) { backdrop, pixel in
          guard pixel.a > 0 else { return backdrop }
          if integerNormalRaster, case .raster = layer.content {
            return Renderer.compositeIntegerNormalRaster(backdrop: backdrop, source: pixel, opacity: layer.opacity, depth: d.depth)
          }
          let mixed = d.depth == .f32
            ? Renderer.compositeLinearPixel(layer.blendMode, backdrop: backdrop, source: pixel, opacity: layer.opacity, x: 0, y: 0)
            : Renderer.compositePixel(layer.blendMode, backdrop: backdrop, source: pixel, opacity: layer.opacity, depth: d.depth, x: 0, y: 0)
          return BlendChannelRestrictions.applying(layer.style?.restrictedChannels,after:mixed,before:backdrop)
        }
      }
    }
    return output
  }
}
