import Foundation
import PhotoCraftCore

/// Photoshop 2026 (27.2.0)-calibrated document compositor for integer RGB8 / RGB16 documents
/// carrying calibrated Adjustment Layers, Layer Styles (`lfx2`), Clipping Masks, and/or
/// non-Normal blend modes. Delegates masks, shapes, groups, unsupported styles, and
/// non-RGB/HDR32 documents cleanly to `Renderer` while applying calibrated integer blending
/// (`Phase2CompositingEngine.blendIntegerPixel`), calibrated Adjustment Layers
/// (`PhotoshopCalibratedEngine.applyCalibratedAdjustment`), and calibrated Layer Styles
/// (`PhotoshopCalibratedEngine.renderLayerStyle`) without altering legacy `Renderer` fingerprints.
public enum PhotoshopCalibratedRenderer {
  /// Returns `true` when `document` benefits from the calibrated Photoshop 2026 (`27.2.0`)
  /// integer compositor and does not require legacy-only features (nested groups, Knockout,
  /// Blend-If, channel restrictions, or fillOpacity < 1).
  public static func canComposite(_ document: CraftDocument) -> Bool {
    guard document.colorMode == .rgb, document.depth != .f32,
      document.inkMode == nil, document.restrictedMode == nil,
      document.width > 0, document.height > 0,
      document.width <= Surface.maximumDensePixels / document.height
    else { return false }
    guard !document.layers.contains(where: { $0.isGroup }) else { return false }
    let hasUnsupportedStyleOption = document.layers.contains { l in
      guard l.visible, let s = l.style else { return false }
      return s.knockout != nil || s.blendIf != nil || s.restrictedChannels != nil || s.fillOpacity < 1
    }
    guard !hasUnsupportedStyleOption else { return false }

    var visibleBaseCount = 0
    for l in document.layers where l.visible {
      let hasActiveStyle = (l.style?.enabled == true) && !(l.style?.effects.filter(\.enabled).isEmpty ?? true)
      if hasActiveStyle { return true }
      if l.isClipped { return true }
      if case .adjustment(let adj) = l.content,
        PhotoshopCalibratedEngine.supportsCalibratedAdjustment(adj, depth: document.depth) {
        return true
      }
      if visibleBaseCount > 0 && l.blendMode != .normal && l.blendMode != .dissolve {
        return true
      }
      visibleBaseCount += 1
    }
    return false
  }

  public static func composite(_ document: CraftDocument) throws -> Surface {
    guard canComposite(document) else {
      return try PhotoshopCalibrationRuntime.withMode(.legacyCompatible) {
        try Renderer.composite(document)
      }
    }

    let w = document.width, h = document.height
    let depth = document.depth
    var canvas = try Surface(width: w, height: h, depth: depth, fill: .clear)

    func renderLegacy(_ doc: CraftDocument) throws -> Surface {
      let rendered = try PhotoshopCalibrationRuntime.withMode(.legacyCompatible) {
        try Renderer.composite(doc)
      }
      return try rendered.converted(to: depth)
    }

    func renderSingle(_ layer: Layer, strippedStyle: Bool = false) throws -> Surface {
      var d = document
      var copy = layer
      copy.clipped = false
      copy.blendMode = .normal
      copy.opacity = 1
      if strippedStyle { copy.style = nil }
      d.layers = [copy]
      d.activeLayerID = copy.id
      return try renderLegacy(d)
    }

    func renderMaskCoverage(_ layer: Layer) throws -> Surface? {
      guard layer.mask != nil || layer.vectorMask != nil else { return nil }
      var d = document
      var probe = Layer(name: "MaskProbe", content: .fill(.white))
      probe.mask = layer.mask
      probe.vectorMask = layer.vectorMask
      d.layers = [probe]
      d.activeLayerID = probe.id
      return try renderLegacy(d)
    }

    func opacityWorking(_ opacity: Float) -> Int {
      let op8 = min(255, max(0, Int(floor(Double(unit(opacity)) * 255.0 + 0.5 + 1e-5))))
      return depth == .u8 ? op8 : (op8 * 32_768 + 127) / 255
    }

    func blendAdjusted(
      _ adjusted: Surface,
      over target: inout Surface,
      layer: Layer,
      preserveBaseAlpha: Bool
    ) throws {
      let maskSurf = try renderMaskCoverage(layer)
      let opWork = opacityWorking(layer.opacity)
      if !preserveBaseAlpha && maskSurf == nil && layer.blendMode == .normal && layer.opacity >= 1 {
        target = adjusted
        return
      }
      for y in 0..<h {
        for x in 0..<w {
          let dp = target.pixel(x: x, y: y)
          if preserveBaseAlpha && dp.a <= 0 { continue }
          let maskAlpha = maskSurf?.pixel(x: x, y: y).a ?? 1
          if maskAlpha <= 0 { continue }
          let ap = adjusted.pixel(x: x, y: y)
          let out = Phase2CompositingEngine.blendIntegerPixel(
            backdrop: Pixel(dp.r, dp.g, dp.b, 1),
            source: Pixel(ap.r, ap.g, ap.b, maskAlpha),
            mode: layer.blendMode,
            opacityWork: opWork,
            depth: depth)
          target.setPixel(x: x, y: y, Pixel(out.r, out.g, out.b, dp.a))
        }
      }
    }

    let layers = document.layers
    var i = 0
    while i < layers.count {
      let base = layers[i]
      if !base.visible || base.isClipped {
        i += 1
        continue
      }
      var clipped: [Layer] = []
      var j = i + 1
      while j < layers.count && layers[j].isClipped {
        if layers[j].visible { clipped.append(layers[j]) }
        j += 1
      }
      i = j

      if case .adjustment(let adj) = base.content {
        if let calibrated = try PhotoshopCalibratedEngine.applyCalibratedAdjustment(adj, to: canvas) {
          try blendAdjusted(calibrated, over: &canvas, layer: base, preserveBaseAlpha: false)
        } else {
          var d = document
          let baseLayer = Layer(name: "Canvas", content: .raster(canvas))
          d.layers = [baseLayer, base]
          d.activeLayerID = base.id
          canvas = try renderLegacy(d)
        }
        continue
      }

      let hasActiveStyle = (base.style?.enabled == true) && !(base.style?.effects.filter(\.enabled).isEmpty ?? true)
      var layerSurf = try renderSingle(base, strippedStyle: hasActiveStyle)

      if !clipped.isEmpty {
        // Composite each clipped layer onto `layerSurf` using exact Photoshop integer blending,
        // preserving `layerSurf`'s base alpha mask.
        for child in clipped {
          if case .adjustment(let adj) = child.content {
            if let calibrated = try PhotoshopCalibratedEngine.applyCalibratedAdjustment(adj, to: layerSurf) {
              try blendAdjusted(calibrated, over: &layerSurf, layer: child, preserveBaseAlpha: true)
            } else {
              var d = document
              let tmp = Layer(name: "Base", content: .raster(layerSurf))
              var adjCopy = child
              adjCopy.clipped = true
              d.layers = [tmp, adjCopy]
              d.activeLayerID = adjCopy.id
              layerSurf = try renderLegacy(d)
            }
            continue
          }
          let childSurf = try renderSingle(child)
          let opWork = opacityWorking(child.opacity)
          for y in 0..<h {
            for x in 0..<w {
              let bp = layerSurf.pixel(x: x, y: y)
              if bp.a <= 0 { continue }
              let cp = childSurf.pixel(x: x, y: y)
              if cp.a <= 0 { continue }
              let blended = Phase2CompositingEngine.blendIntegerPixel(
                backdrop: Pixel(bp.r, bp.g, bp.b, 1),
                source: cp,
                mode: child.blendMode,
                opacityWork: opWork,
                depth: depth)
              layerSurf.setPixel(x: x, y: y, Pixel(blended.r, blended.g, blended.b, bp.a))
            }
          }
        }
      }

      if hasActiveStyle, let style = base.style {
        canvas = PhotoshopCalibratedEngine.renderLayerStyle(layer: layerSurf, over: canvas, style: style)
      } else {
        let opWork = opacityWorking(base.opacity)
        for y in 0..<h {
          for x in 0..<w {
            let sp = layerSurf.pixel(x: x, y: y)
            if sp.a <= 0 { continue }
            let dp = canvas.pixel(x: x, y: y)
            let out = Phase2CompositingEngine.blendIntegerPixel(
              backdrop: dp,
              source: sp,
              mode: base.blendMode,
              opacityWork: opWork,
              depth: depth)
            canvas.setPixel(x: x, y: y, out)
          }
        }
      }
    }
    return canvas
  }
}
