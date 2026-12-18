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
    // Allow isolated Normal groups (including nested) and unmasked/unstyled Pass-Through groups at 100% opacity.
    for l in document.layers where l.visible {
      if case .group(let g) = l.content {
        if l.mask != nil || l.vectorMask != nil || l.style != nil {
          return false
        }
        if g.passThrough && (l.opacity < 1 || l.blendMode != .normal) {
          return false
        }
      }
    }
    let hasUnsupportedStyleOption = document.layers.contains { l in
      guard l.visible, let s = l.style else { return false }
      let hasActiveEffects = s.enabled && !s.effects.filter(\.enabled).isEmpty
      if s.knockout != nil || s.blendIf != nil { return true }
      // Calibrated Layer Styles handles `fillOpacity < 1` directly when active effects exist.
      return s.fillOpacity < 1 && !hasActiveEffects
    }
    guard !hasUnsupportedStyleOption else { return false }

    var visibleBaseCount = 0
    for l in document.layers where l.visible {
      let hasActiveStyle = (l.style?.enabled == true) && !(l.style?.effects.filter(\.enabled).isEmpty ?? true)
      if hasActiveStyle { return true }
      if l.style?.restrictedChannels != nil { return true }
      if l.isClipped { return true }
      if case .group = l.content { return true }
      if l.mask != nil, let mp = l.maskProperties, (mp.density < 1 || mp.feather > 0) {
        return true
      }
      if case .adjustment(let adj) = l.content {
        if PhotoshopCalibratedEngine.supportsCalibratedAdjustment(adj, depth: document.depth)
          || l.opacity < 1 || l.blendMode != .normal
        {
          return true
        }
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

    func renderCalibratedPixelMask(_ layer: Layer) throws -> Surface? {
      guard let mask = layer.mask, layer.vectorMask == nil else { return nil }
      let mp = layer.effectiveMaskProperties
      guard mp.enabled, mp.transform == .identity,
        layer.coordinateTransform == .identity,
        mask.width == w, mask.height == h,
        mp.density < 1 || mp.feather > 0
      else { return nil }
      var workMask = try mask.converted(to: depth)
      if mp.inverted {
        for y in 0..<h {
          for x in 0..<w {
            let p = workMask.pixel(x: x, y: y)
            let inv = 1 - p.r
            workMask.setPixel(x: x, y: y, Pixel(inv, inv, inv, 1))
          }
        }
      }
      if mp.feather > 0 {
        workMask = try PhotoshopCalibratedEngine.featherMask(workMask, radius: mp.feather)
      }
      if mp.density < 1 {
        let maxInt = depth == .u8 ? 255 : 32_768
        let d8 = min(255, max(0, Int(floor(Double(unit(mp.density)) * 255.0 + 0.5 + 1e-5))))
        let dWork = depth == .u8 ? d8 : (d8 * 32_768 + 127) / 255
        let half = maxInt / 2
        for y in 0..<h {
          for x in 0..<w {
            let p = workMask.pixel(x: x, y: y)
            let m = depth == .u8 ? Int((unit(p.r) * 255).rounded()) : NormalLayerComposite.working(p.r, depth: .u16)
            // Photoshop mask density: effective = maxInt - ((maxInt - m) * dWork + half) / maxInt
            let eff = maxInt - ((maxInt - m) * dWork + half) / maxInt
            let f = depth == .u8 ? Float(eff) / 255 : NormalLayerComposite.normalized(eff, depth: .u16)
            workMask.setPixel(x: x, y: y, Pixel(f, f, f, f))
          }
        }
      }
      return workMask
    }

    func renderSingle(_ layer: Layer, strippedStyle: Bool = false) throws -> Surface {
      // Fast zero-copy path for ordinary full-canvas raster layers with no masks, transforms, or styles.
      if case .raster(let s) = layer.content,
        s.width == w, s.height == h, s.depth == depth,
        layer.x == 0, layer.y == 0,
        layer.mask == nil, layer.vectorMask == nil,
        layer.coordinateTransform == .identity,
        layer.sourceProjection == nil,
        layer.smartObject == nil,
        layer.smartFilters == nil,
        layer.nativeMode == nil,
        strippedStyle || layer.style == nil || layer.style?.enabled == false
      {
        return s
      }
      if case .fill(let color) = layer.content,
        layer.mask == nil, layer.vectorMask == nil,
        strippedStyle || layer.style == nil || layer.style?.enabled == false
      {
        return try Surface(width: w, height: h, depth: depth, fill: color)
      }
      if case .gradientFill = layer.content,
        layer.mask == nil, layer.vectorMask == nil,
        strippedStyle || layer.style == nil || layer.style?.enabled == false
      {
        var d = document
        var copy = layer
        copy.clipped = false
        copy.parentID = nil
        copy.blendMode = .normal
        copy.opacity = 1
        if strippedStyle { copy.style = nil }
        d.layers = [copy]
        d.activeLayerID = copy.id
        let rendered = try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
          try Renderer.composite(d)
        }
        return try rendered.converted(to: depth)
      }
      if let calMask = try renderCalibratedPixelMask(layer) {
        var d = document
        var copy = layer
        copy.clipped = false
        copy.parentID = nil
        copy.blendMode = .normal
        copy.opacity = 1
        copy.mask = nil
        copy.maskProperties = nil
        if strippedStyle { copy.style = nil }
        d.layers = [copy]
        d.activeLayerID = copy.id
        var rendered = try renderLegacy(d)
        let maxInt = depth == .u8 ? 255 : 32_768
        let half = maxInt / 2
        for y in 0..<h {
          for x in 0..<w {
            let sp = rendered.pixel(x: x, y: y)
            let mp = calMask.pixel(x: x, y: y)
            let sa = depth == .u8 ? Int((unit(sp.a) * 255).rounded()) : NormalLayerComposite.working(sp.a, depth: .u16)
            let ma = depth == .u8 ? Int((unit(mp.r) * 255).rounded()) : NormalLayerComposite.working(mp.r, depth: .u16)
            let outA = (sa * ma + half) / maxInt
            let fa = depth == .u8 ? Float(outA) / 255 : NormalLayerComposite.normalized(outA, depth: .u16)
            rendered.setPixel(x: x, y: y, Pixel(sp.r, sp.g, sp.b, fa))
          }
        }
        return rendered
      }
      var d = document
      var copy = layer
      copy.clipped = false
      copy.parentID = nil
      copy.blendMode = .normal
      copy.opacity = 1
      if strippedStyle { copy.style = nil }
      d.layers = [copy]
      d.activeLayerID = copy.id
      return try renderLegacy(d)
    }

    func renderMaskCoverage(_ layer: Layer) throws -> Surface? {
      if let calMask = try renderCalibratedPixelMask(layer) { return calMask }
      guard layer.mask != nil || layer.vectorMask != nil else { return nil }
      var d = document
      var probe = Layer(name: "MaskProbe", content: .fill(.white))
      probe.mask = layer.mask
      probe.maskProperties = layer.maskProperties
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

    func renderAdjustmentFull(_ adj: Adjustment, baseLayer: Layer, over source: Surface) throws -> Surface {
      if let calibrated = try PhotoshopCalibratedEngine.applyCalibratedAdjustment(adj, to: source) {
        return calibrated
      }
      var d = document
      let base = Layer(name: "Canvas", content: .raster(source))
      var adjCopy = baseLayer
      adjCopy.parentID = nil
      adjCopy.clipped = false
      adjCopy.blendMode = .normal
      adjCopy.opacity = 1
      adjCopy.mask = nil
      adjCopy.maskProperties = nil
      adjCopy.vectorMask = nil
      d.layers = [base, adjCopy]
      d.activeLayerID = adjCopy.id
      return try renderLegacy(d)
    }

    func compositeLayerList(_ list: [Layer], into target: inout Surface, targetIsClear initialClear: Bool = false) throws {
      var targetIsClear = initialClear
      var i = 0
      while i < list.count {
        let base = list[i]
        if !base.visible || base.isClipped {
          i += 1
          continue
        }
        var clipped: [Layer] = []
        var j = i + 1
        while j < list.count && list[j].isClipped {
          if list[j].visible { clipped.append(list[j]) }
          j += 1
        }
        i = j

        if case .adjustment(let adj) = base.content {
          let adjusted = try renderAdjustmentFull(adj, baseLayer: base, over: target)
          try blendAdjusted(adjusted, over: &target, layer: base, preserveBaseAlpha: false)
          targetIsClear = false
          continue
        }

        if case .group(let g) = base.content, g.passThrough {
          let children = document.layers.filter { $0.parentID == base.id }
          try compositeLayerList(children, into: &target, targetIsClear: targetIsClear)
          targetIsClear = false
          continue
        }

        let hasActiveStyle = (base.style?.enabled == true) && !(base.style?.effects.filter(\.enabled).isEmpty ?? true)
        var layerSurf: Surface
        if case .group = base.content {
          var subCanvas = try Surface(width: w, height: h, depth: depth, fill: .clear)
          let children = document.layers.filter { $0.parentID == base.id }
          try compositeLayerList(children, into: &subCanvas, targetIsClear: true)
          layerSurf = subCanvas
        } else {
          layerSurf = try renderSingle(base, strippedStyle: hasActiveStyle)
        }

        if !clipped.isEmpty {
          for child in clipped {
            if case .adjustment(let adj) = child.content {
              let adjusted = try renderAdjustmentFull(adj, baseLayer: child, over: layerSurf)
              try blendAdjusted(adjusted, over: &layerSurf, layer: child, preserveBaseAlpha: true)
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
          let blendInterior = base.sourceTags?["infx"]?.first == 1
          target = PhotoshopCalibratedEngine.renderLayerStyle(
            layer: layerSurf, over: target, style: style,
            blendInteriorAsGroup: blendInterior,
            layerBlendMode: base.blendMode,
            layerOpacity: base.opacity)
          targetIsClear = false
        } else {
          let opWork = opacityWorking(base.opacity)
          let isGroupTwoStep: Bool
          if case .group = base.content, base.blendMode == .normal, base.opacity < 1 {
            isGroupTwoStep = true
          } else {
            isGroupTwoStep = false
          }
          let fullWork = depth == .u8 ? 255 : 32_768
          let restricted = base.style?.restrictedChannels ?? []
          let keepR = restricted.contains(0), keepG = restricted.contains(1), keepB = restricted.contains(2)
          // Fast zero-copy path when compositing the bottom opaque/full-opacity layer over a clear canvas.
          if targetIsClear && !isGroupTwoStep && opWork == fullWork && !(keepR || keepG || keepB) {
            target = layerSurf
            targetIsClear = false
          } else if depth == .u8 && !isGroupTwoStep && w * h >= 4_096 {
            // Parallel packed-RGBA8 integer composite (bit-exact to `Phase2CompositingEngine.blendIntegerPixel`).
            let count = w * h
            var dstBytes = [UInt8](unsafeUninitializedCapacity: count * 4) { buf, initCount in
              target.packRGBA8Parallel(into: buf.baseAddress!)
              initCount = count * 4
            }
            let srcBytes = [UInt8](unsafeUninitializedCapacity: count * 4) { buf, initCount in
              layerSurf.packRGBA8Parallel(into: buf.baseAddress!)
              initCount = count * 4
            }
            let blendMode = base.blendMode
            let rowsPerChunk = max(16, (h + 31) / 32)
            let chunks = (h + rowsPerChunk - 1) / rowsPerChunk
            dstBytes.withUnsafeMutableBufferPointer { dstBuf in
              srcBytes.withUnsafeBufferPointer { srcBuf in
                nonisolated(unsafe) let dstP = dstBuf.baseAddress!
                nonisolated(unsafe) let srcP = srcBuf.baseAddress!
                DispatchQueue.concurrentPerform(iterations: chunks) { chunk in
                  let yStart = chunk * rowsPerChunk
                  let yEnd = min(h, yStart + rowsPerChunk)
                  let startIdx = yStart * w * 4
                  let endIdx = yEnd * w * 4
                  var off = startIdx
                  while off < endIdx {
                    let saRaw = Int(srcP[off + 3])
                    if saRaw > 0 {
                      let sa = (saRaw * opWork + 127) / 255
                      if sa > 0 {
                        let ba = Int(dstP[off + 3])
                        let sr = Int(srcP[off])
                        let sg = Int(srcP[off + 1])
                        let sb = Int(srcP[off + 2])
                        let outR: Int
                        let outG: Int
                        let outB: Int
                        let outA: Int
                        if ba == 0 {
                          outR = sr; outG = sg; outB = sb; outA = sa
                        } else {
                          let dr = Int(dstP[off])
                          let dg = Int(dstP[off + 1])
                          let db = Int(dstP[off + 2])
                          let bl = Phase2CompositingEngine.blendIntegerRGB(
                            blendMode, backdrop: (dr, dg, db), source: (sr, sg, sb), maximum: 255)
                          if ba == 255 {
                            let invSa = 255 - sa
                            outR = (bl.0 * sa + dr * invSa + 127) / 255
                            outG = (bl.1 * sa + dg * invSa + 127) / 255
                            outB = (bl.2 * sa + db * invSa + 127) / 255
                            outA = 255
                          } else {
                            let oa = sa + ba - (ba * sa + 127) / 255
                            if oa <= 0 {
                              outR = 0; outG = 0; outB = 0; outA = 0
                            } else {
                              let invSa = 255 - sa
                              let ratio = (ba * 255 + oa / 2) / oa
                              let invRatio = 255 - ratio
                              let c1r = (dr * invSa + bl.0 * sa + 127) / 255
                              let c1g = (dg * invSa + bl.1 * sa + 127) / 255
                              let c1b = (db * invSa + bl.2 * sa + 127) / 255
                              outR = min(255, max(0, (sr * invRatio + c1r * ratio + 127) / 255))
                              outG = min(255, max(0, (sg * invRatio + c1g * ratio + 127) / 255))
                              outB = min(255, max(0, (sb * invRatio + c1b * ratio + 127) / 255))
                              outA = oa
                            }
                          }
                        }
                        if !keepR { dstP[off] = UInt8(outR) }
                        if !keepG { dstP[off + 1] = UInt8(outG) }
                        if !keepB { dstP[off + 2] = UInt8(outB) }
                        dstP[off + 3] = UInt8(outA)
                      }
                    }
                    off += 4
                  }
                }
              }
            }
            target = dstBytes.withUnsafeBufferPointer {
              Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: target.colorEncoding)
            }
            targetIsClear = false
          } else {
            for y in 0..<h {
              for x in 0..<w {
                let sp = layerSurf.pixel(x: x, y: y)
                if sp.a <= 0 { continue }
                let dp = target.pixel(x: x, y: y)
                var out: Pixel
                if isGroupTwoStep && dp.a >= 1 {
                  // Photoshop Normal groups composite the isolated group over backdrop at 100% alpha,
                  // then apply group opacity as a second integer lerp against the backdrop.
                  let overFull = Phase2CompositingEngine.blendIntegerPixel(
                    backdrop: dp,
                    source: sp,
                    mode: .normal,
                    opacityWork: fullWork,
                    depth: depth)
                  out = Phase2CompositingEngine.blendIntegerPixel(
                    backdrop: dp,
                    source: Pixel(overFull.r, overFull.g, overFull.b, 1),
                    mode: .normal,
                    opacityWork: opWork,
                    depth: depth)
                } else {
                  out = Phase2CompositingEngine.blendIntegerPixel(
                    backdrop: dp,
                    source: sp,
                    mode: base.blendMode,
                    opacityWork: opWork,
                    depth: depth)
                }
                if keepR || keepG || keepB {
                  out = Pixel(keepR ? dp.r : out.r, keepG ? dp.g : out.g, keepB ? dp.b : out.b, out.a)
                }
                target.setPixel(x: x, y: y, out)
              }
            }
            targetIsClear = false
          }
        }
      }
    }

    let topLevel = document.layers.filter { $0.parentID == nil }
    try compositeLayerList(topLevel, into: &canvas, targetIsClear: true)
    return canvas
  }
}
