import Foundation
import PhotoCraftCore

public enum MaskViewMode: String, Sendable { case gray, overlay }
public enum MaskThumbnailKind: Sendable { case pixel, vector }

extension Renderer {
  /// The editable channel, independent of enablement, density, feather and layer opacity.
  /// Geometry, outside coverage and inversion still belong to the stored mask.
  private static func rawMaskSampler(_ layer: Layer) throws -> MaskSampler {
    var raw = layer
    var properties = layer.effectiveMaskProperties
    properties.enabled = true
    properties.density = 1
    properties.feather = 0
    raw.maskProperties = properties
    return try MaskSampler(layer: raw, feather: false)
  }

  public static func maskSelection(
    _ layer: Layer, kind: MaskThumbnailKind, width: Int, height: Int
  ) throws -> SelectionMask {
    _ = try Surface(width: width, height: height)
    if kind == .vector {
      guard let mask = layer.vectorMask else {
        throw CraftError.invalid("Layer has no vector mask.")
      }
      return try VectorRasterizer.coverage(
        mask.path, width: width, height: height, emptyRevealsAll: true)
    }
    let sampler = try rawMaskSampler(layer)
    var bytes = [UInt8](repeating: 0, count: width * height)
    for y in 0..<height {
      try Task.checkCancellation()
      for x in 0..<width {
        bytes[y * width + x] = UInt8(
          (sampler.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) * 255).rounded())
      }
    }
    return try SelectionMask(width: width, height: height, bytes: bytes)
  }

  /// Photoshop Command-click on a layer content thumbnail: loads the layer's
  /// document-space alpha coverage as a selection (independent of layer opacity and masks).
  public static func layerTransparencySelection(
    _ layer: Layer, in document: CraftDocument
  ) throws -> SelectionMask {
    let width = document.width, height = document.height
    _ = try Surface(width: width, height: height)
    if case .adjustment = layer.content {
      if layer.mask != nil {
        return try maskSelection(layer, kind: .pixel, width: width, height: height)
      }
      if layer.vectorMask != nil {
        return try maskSelection(layer, kind: .vector, width: width, height: height)
      }
      return try SelectionMask(width: width, height: height, bytes: [UInt8](repeating: 255, count: width * height))
    }
    let surface = try layerSurface(layer, in: document)
    var bytes = [UInt8](repeating: 0, count: width * height)
    if layer.isCanvasFill {
      for y in 0..<height {
        try Task.checkCancellation()
        for x in 0..<width {
          let a = (x < surface.width && y < surface.height) ? unit(surface.pixel(x: x, y: y).a) : 0
          bytes[y * width + x] = UInt8((a * 255).rounded())
        }
      }
      return try SelectionMask(width: width, height: height, bytes: bytes)
    }
    let transform = layer.coordinateTransform
    guard let inverse = try? transform.inverted() else {
      return try SelectionMask(width: width, height: height, bytes: bytes)
    }
    let isPureTranslation = layer.affine == nil
    let offsetX = layer.x, offsetY = layer.y
    for y in 0..<height {
      try Task.checkCancellation()
      for x in 0..<width {
        let a: Float
        if isPureTranslation {
          let sx = x - offsetX, sy = y - offsetY
          guard sx >= 0, sy >= 0, sx < surface.width, sy < surface.height else { continue }
          a = unit(surface.pixel(x: sx, y: sy).a)
        } else {
          let src = inverse.point(Double(x) + 0.5, Double(y) + 0.5)
          let sx = Int(floor(src.x)), sy = Int(floor(src.y))
          guard sx >= 0, sy >= 0, sx < surface.width, sy < surface.height else { continue }
          a = unit(surface.pixel(x: sx, y: sy).a)
        }
        bytes[y * width + x] = UInt8((a * 255).rounded())
      }
    }
    return try SelectionMask(width: width, height: height, bytes: bytes)
  }

  /// Canvas-only image. Overlay is composited by the view, never into the document surface.
  public static func maskPresentation(
    _ layer: Layer, mode: MaskViewMode, width: Int, height: Int
  ) throws -> Surface {
    let sampler = try rawMaskSampler(layer)
    var output = try Surface(width: width, height: height, depth: .f32)
    for y in 0..<height {
      try Task.checkCancellation()
      for x in 0..<width {
        let value = sampler.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5)
        output.setPixel(
          x: x, y: y,
          mode == .gray ? Pixel(value, value, value) : Pixel(1, 0, 0, 0.5 * (1 - value)))
      }
    }
    return output
  }

  /// Viewport-only projection of the raw editable mask. Exact at native pixel centers;
  /// reduced views sample their document-space centers, without materializing the canvas.
  public static func maskPresentation(
    _ layer: Layer, mode: MaskViewMode, request: RasterPreviewRequest
  ) throws -> Surface {
    try Task.checkCancellation()
    let sampler = try rawMaskSampler(layer)
    var output = try Surface(width: request.width, height: request.height, depth: .f32)
    let sx = Double(request.region.width) / Double(request.width)
    let sy = Double(request.region.height) / Double(request.height)
    for y in 0..<request.height {
      try Task.checkCancellation()
      for x in 0..<request.width {
        let value = sampler.coverage(
          x: Double(request.region.x) + (Double(x) + 0.5) * sx,
          y: Double(request.region.y) + (Double(y) + 0.5) * sy)
        output.setPixel(x: x, y: y,
          mode == .gray ? Pixel(value, value, value) : Pixel(1, 0, 0, 0.5 * (1 - value)))
      }
    }
    return output
  }
}
