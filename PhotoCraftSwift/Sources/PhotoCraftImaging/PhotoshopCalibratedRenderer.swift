import Foundation
import PhotoCraftCore

/// Photoshop 2026 (27.2.0)-calibrated document compositor for integer RGB8 / RGB16 documents
/// carrying Layer Styles (`lfx2`) and/or Clipping Masks. Delegates masks, shapes, groups,
/// adjustments, and non-RGB/HDR32 documents cleanly to `Renderer` while applying calibrated
/// integer blending (`Phase2CompositingEngine.blendIntegerPixel`) and calibrated Layer Styles
/// (`PhotoshopCalibratedEngine.renderLayerStyle`) without altering legacy `Renderer` fingerprints.
public enum PhotoshopCalibratedRenderer {
  public static func composite(_ document: CraftDocument) throws -> Surface {
    guard document.colorMode == .rgb, document.depth != .f32 else {
      return try Renderer.composite(document)
    }
    let hasStyled = document.layers.contains { l in
      l.visible && (l.style?.enabled == true) && !(l.style?.effects.filter(\.enabled).isEmpty ?? true)
    }
    let hasClipped = document.layers.contains { $0.visible && $0.isClipped }
    guard hasStyled || hasClipped else {
      return try Renderer.composite(document)
    }
    // Check that all visible clipped/styled layers are top-level (no nested group interactions).
    guard !document.layers.contains(where: { $0.isGroup }) else {
      return try Renderer.composite(document)
    }

    let w = document.width, h = document.height
    let depth = document.depth
    var canvas = try Surface(width: w, height: h, depth: depth, fill: .clear)

    func renderSingle(_ layer: Layer, strippedStyle: Bool = false) throws -> Surface {
      var d = document
      var copy = layer
      copy.clipped = false
      copy.blendMode = .normal
      copy.opacity = 1
      if strippedStyle { copy.style = nil }
      d.layers = [copy]
      d.activeLayerID = copy.id
      let rendered = try Renderer.composite(d)
      return depth == .u16 ? try rendered.converted(to: .u16) : rendered
    }

    func opacityWorking(_ opacity: Float) -> Int {
      let op8 = min(255, max(0, Int(floor(Double(unit(opacity)) * 255.0 + 0.5 + 1e-5))))
      return depth == .u8 ? op8 : (op8 * 32_768 + 127) / 255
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

      if case .adjustment = base.content {
        var d = document
        let baseLayer = Layer(name: "Canvas", content: .raster(canvas))
        d.layers = [baseLayer, base]
        d.activeLayerID = base.id
        let next = try Renderer.composite(d)
        canvas = depth == .u16 ? try next.converted(to: .u16) : next
        continue
      }

      let hasActiveStyle = (base.style?.enabled == true) && !(base.style?.effects.filter(\.enabled).isEmpty ?? true)
      var layerSurf = try renderSingle(base, strippedStyle: hasActiveStyle)

      if !clipped.isEmpty {
        // Composite each clipped layer onto `layerSurf` using exact Photoshop integer blending,
        // preserving `layerSurf`'s base alpha mask.
        for child in clipped {
          if case .adjustment = child.content {
            var d = document
            let tmp = Layer(name: "Base", content: .raster(layerSurf))
            var adjCopy = child
            adjCopy.clipped = true
            d.layers = [tmp, adjCopy]
            d.activeLayerID = adjCopy.id
            let next = try Renderer.composite(d)
            layerSurf = depth == .u16 ? try next.converted(to: .u16) : next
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
