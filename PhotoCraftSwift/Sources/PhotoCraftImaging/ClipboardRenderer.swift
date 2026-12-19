import CoreGraphics
import Foundation
import ImageIO
import PhotoCraftCore
import UniformTypeIdentifiers

public enum ClipboardRenderer {
  public static func copy(_ document: CraftDocument, layerIDs: Set<UUID>, merged: Bool = false)
    throws -> ClipboardContent
  {
    try document.validate()
    if document.restrictedMode != nil { return try copyRestricted(document, layerIDs: layerIDs, merged: merged) }
    if !merged && document.selection == nil {
      guard !layerIDs.isEmpty,
        layerIDs.allSatisfy({ id in document.layers.contains { $0.id == id } })
      else {
        throw CraftError.invalid("Select a layer to copy.")
      }
      let ids = layerIDs.reduce(into: Set<UUID>()) { $0.formUnion(document.subtreeIDs($1)) }
      var copied = document
      copied.layers = document.layers.filter { ids.contains($0.id) };LayerLinks.prune(in:&copied)
      copied.selection = nil
      copied.selectionMask = nil
      copied.paths = nil
      copied.sourceMetadata = nil
      copied.activeLayerID =
        ids.contains(document.activeLayerID ?? UUID())
        ? document.activeLayerID : copied.layers.last?.id
      var bounds: IntRect?
      for index in copied.layers.indices {
        if let parent = copied.layers[index].parentID, !ids.contains(parent) {
          copied.layers[index].parentID = nil
        }
        if case .text(var text) = copied.layers[index].content {
          text.layoutWidth = text.layoutWidth ?? document.width
          text.layoutHeight = text.layoutHeight ?? document.height
          copied.layers[index].content = .text(text)
        }
        let layer = try SmartObjectIO.renderedLayer(copied.layers[index], in: document)
        if layer.isGroup { continue }
        let area: IntRect
        switch layer.content {
        case .fill, .patternFill, .gradientFill, .adjustment:
          area = IntRect(x: 0, y: 0, width: document.width, height: document.height)
        default:
          let pixels = try Renderer.layerSurface(layer, in: document)
          area = try layer.coordinateTransform.bounds(width: pixels.width, height: pixels.height)
        }
        if let old = bounds {
          let x = min(old.x, area.x)
          let y = min(old.y, area.y)
          bounds = IntRect(
            x: x, y: y,
            width: max(old.x + old.width, area.x + area.width) - x,
            height: max(old.y + old.height, area.y + area.height) - y)
        } else {
          bounds = area
        }
      }
      return try ClipboardContent(
        kind: .layers, document: copied,
        bounds: bounds ?? IntRect(x: 0, y: 0, width: document.width, height: document.height))
    }
    let pixels: Surface
    let inverse: Transform2D
    if merged {
      pixels = try Renderer.composite(document)
      inverse = .identity
    } else {
      guard layerIDs.count == 1, let id = layerIDs.first,
        let originalLayer = document.layers.first(where: { $0.id == id })
      else {
        throw CraftError.unsupported("Copy a pixel selection from one layer, or use Copy Merged.")
      }
      let layer = try SmartObjectIO.renderedLayer(originalLayer, in: document)
      pixels = try Renderer.layerSurface(layer, in: document)
      if layer.isGroup {
        inverse = .identity
      } else if layer.isCanvasFill {
        inverse = .identity
      } else {
        inverse = try layer.coordinateTransform.inverted()
      }
    }
    let area =
      document.selection ?? IntRect(x: 0, y: 0, width: document.width, height: document.height)
    // Fast parallel path for aligned 8-bit sRGB layers / merged selection copies.
    if document.depth == .u8, pixels.colorEncoding == .sRGB,
      inverse.a == 1, inverse.b == 0, inverse.c == 0, inverse.d == 1,
      inverse.tx == inverse.tx.rounded(), inverse.ty == inverse.ty.rounded(),
      abs(inverse.tx) < 10_000_000, abs(inverse.ty) < 10_000_000,
      area.width <= Surface.maximumDensePixels / max(1, area.height),
      pixels.width <= Surface.maximumDensePixels / max(1, pixels.height)
    {
      let ox = Int(inverse.tx)
      let oy = Int(inverse.ty)
      let pw = pixels.width, ph = pixels.height
      var srcBuf = [UInt8](repeating: 0, count: pw * ph * 4)
      srcBuf.withUnsafeMutableBufferPointer { sb in
        pixels.packRGBA8Parallel(into: sb.baseAddress!)
      }
      let aw = area.width, ah = area.height
      let selMask = document.selectionMask
      let selRect = document.selection
      var extBuf = [UInt8](repeating: 0, count: aw * ah * 4)
      var rowX0 = [Int](repeating: aw, count: ah)
      var rowX1 = [Int](repeating: -1, count: ah)
      srcBuf.withUnsafeBufferPointer { sb in
        extBuf.withUnsafeMutableBufferPointer { eb in
          rowX0.withUnsafeMutableBufferPointer { r0 in
            rowX1.withUnsafeMutableBufferPointer { r1 in
              nonisolated(unsafe) let sp = sb.baseAddress!
              nonisolated(unsafe) let ep = eb.baseAddress!
              nonisolated(unsafe) let p0 = r0.baseAddress!
              nonisolated(unsafe) let p1 = r1.baseAddress!
              DispatchQueue.concurrentPerform(iterations: ah) { y in
                let py = y + area.y
                let sy = py + oy
                guard sy >= 0, sy < ph else { return }
                let dstRow = ep.advanced(by: y * aw * 4)
                let srcRow = sp.advanced(by: sy * pw * 4)
                var lx0 = aw
                var lx1 = -1
                for x in 0..<aw {
                  let px = x + area.x
                  let sx = px + ox
                  guard sx >= 0, sx < pw else { continue }
                  let cov: Float
                  if let selMask {
                    cov = selMask.coverage(x: px, y: py)
                  } else if let selRect {
                    cov = (px >= selRect.x && px < selRect.x + selRect.width && py >= selRect.y && py < selRect.y + selRect.height) ? 1 : 0
                  } else {
                    cov = 1
                  }
                  if cov <= 0 { continue }
                  let si = sx * 4
                  let sa = srcRow[si + 3]
                  let outA: UInt8 = cov >= 1 ? sa : UInt8(min(255, max(0, Int((Float(sa) * cov).rounded()))))
                  if outA > 0 {
                    if x < lx0 { lx0 = x }
                    if x > lx1 { lx1 = x }
                    let di = x * 4
                    dstRow[di] = srcRow[si]
                    dstRow[di + 1] = srcRow[si + 1]
                    dstRow[di + 2] = srcRow[si + 2]
                    dstRow[di + 3] = outA
                  }
                }
                p0[y] = lx0
                p1[y] = lx1
              }
            }
          }
        }
      }
      var x0 = aw, y0 = ah, x1 = -1, y1 = -1
      for y in 0..<ah {
        if rowX1[y] >= rowX0[y] {
          if rowX0[y] < x0 { x0 = rowX0[y] }
          if rowX1[y] > x1 { x1 = rowX1[y] }
          if y < y0 { y0 = y }
          if y > y1 { y1 = y }
        }
      }
      guard x1 >= x0, y1 >= y0 else {
        throw CraftError.invalid("Could not copy because the selected area is empty.")
      }
      let tw = x1 - x0 + 1, th = y1 - y0 + 1
      let trimmed: Surface
      if x0 == 0 && y0 == 0 && tw == aw && th == ah {
        trimmed = extBuf.withUnsafeBufferPointer { eb in
          Surface.fromPackedRGBA8Parallel(eb.baseAddress!, width: tw, height: th, colorEncoding: .sRGB)
        }
      } else {
        var trimBuf = [UInt8](repeating: 0, count: tw * th * 4)
        extBuf.withUnsafeBufferPointer { eb in
          trimBuf.withUnsafeMutableBufferPointer { tb in
            let rowBytes = tw * 4
            for y in 0..<th {
              memcpy(tb.baseAddress!.advanced(by: y * rowBytes),
                eb.baseAddress!.advanced(by: ((y + y0) * aw + x0) * 4), rowBytes)
            }
          }
        }
        trimmed = trimBuf.withUnsafeBufferPointer { tb in
          Surface.fromPackedRGBA8Parallel(tb.baseAddress!, width: tw, height: th, colorEncoding: .sRGB)
        }
      }
      return try .pixels(
        trimmed, x: area.x + x0, y: area.y + y0,
        resolution: document.pixelsPerInch, workingICC: document.workingICC, untagged: document.profileIsUntagged == true)
    }
    var extracted = try Surface(width: area.width, height: area.height, depth: document.depth)
    var x0 = area.width
    var y0 = area.height
    var x1 = -1
    var y1 = -1
    for y in 0..<area.height {
      try Task.checkCancellation()
      for x in 0..<area.width {
        let px = x + area.x
        let py = y + area.y
        let local = inverse.point(Double(px) + 0.5, Double(py) + 0.5)
        // Copy aligned pixels directly: even a zero-weight premultiply/unpremultiply
        // interpolation round-trip can change Float bits and discard hidden colors.
        let alignedX = local.x - 0.5
        let alignedY = local.y - 0.5
        var value =
          abs(alignedX) < 10_000_000 && abs(alignedY) < 10_000_000
            && alignedX == alignedX.rounded() && alignedY == alignedY.rounded()
          ? pixels.pixel(x: Int(alignedX), y: Int(alignedY))
          : RasterGeometry.sample(pixels, x: local.x, y: local.y, method: .bilinear)
        value.a *= document.selectionCoverage(x: px, y: py)
        value = value.quantized(document.depth)
        if value.a > 0 {
          x0 = min(x0, x)
          x1 = max(x1, x)
          y0 = min(y0, y)
          y1 = max(y1, y)
        }
        if value != .clear { extracted.setPixel(x: x, y: y, value) }
      }
    }
    guard x1 >= x0, y1 >= y0 else {
      throw CraftError.invalid("Could not copy because the selected area is empty.")
    }
    var trimmed = try Surface(width: x1 - x0 + 1, height: y1 - y0 + 1, depth: document.depth)
    for y in 0..<trimmed.height {
      try Task.checkCancellation()
      for x in 0..<trimmed.width {
        let value = extracted.pixel(x: x + x0, y: y + y0)
        if value != .clear { trimmed.setPixel(x: x, y: y, value) }
      }
    }
    return try .pixels(
      trimmed, x: area.x + x0, y: area.y + y0,
      resolution: document.pixelsPerInch, workingICC: document.workingICC, untagged: document.profileIsUntagged == true)
  }
  public static func preview(_ content: ClipboardContent) throws -> Surface {
    if content.kind == .pixels, case .raster(let pixels) = content.document.layers[0].content {
      return pixels
    }
    if content.document.layers.count == 1, let layer = content.document.layers.first,
      layer.visible, layer.opacity == 1, layer.blendMode == .normal, !layer.isClipped,
      layer.mask == nil, layer.vectorMask == nil, layer.affine == nil, layer.smartFilters == nil,
      case .raster(let pixels) = layer.content,
      pixels.width == content.bounds.width, pixels.height == content.bounds.height,
      layer.x == content.bounds.x, layer.y == content.bounds.y
    {
      return try pixels.converted(to: content.document.depth)
    }
    return try Renderer.composite(content.newDocument(name: "Clipboard"))
      .converted(to: content.document.depth)
  }
  public static func flattened(_ content: ClipboardContent) throws -> ClipboardContent {
    if content.kind == .pixels { return content }
    return try .pixels(
      preview(content), x: content.bounds.x, y: content.bounds.y,
      resolution: content.document.pixelsPerInch, workingICC: content.document.workingICC,
      restrictedSamples: content.restrictedSamples ?? content.document.restrictedMode, untagged: content.document.profileIsUntagged == true)
  }
  /// TIFF retains source component precision; PNG is an SDR fallback.
  /// The private native representation remains authoritative for lossless layer/sample transfer.
  public static func imageData(_ surface: Surface, type: UTType, document: CraftDocument? = nil)
    throws -> Data
  {
    guard type == .tiff || type == .png else {
      throw CraftError.invalid("Unsupported clipboard format.")
    }
    let image: CGImage
    if type == .tiff {
      image = try tiffImage(surface, document: document)
    } else {
      image =
        try document.map { try ColorManagement.displayImage(surface, in: $0) }
        ?? RasterIO.displayImage(surface)
    }
    let data = NSMutableData()
    guard
      let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)
    else { throw CraftError.invalid("Clipboard image encoder unavailable.") }
    let dpi = document?.pixelsPerInch ?? 72
    let resolvedDPI = dpi.isFinite && dpi > 0 ? dpi : 72
    let props: [CFString: Any] = [
      kCGImagePropertyDPIWidth: resolvedDPI,
      kCGImagePropertyDPIHeight: resolvedDPI,
    ]
    CGImageDestinationAddImage(destination, image, props as CFDictionary)
    guard CGImageDestinationFinalize(destination) else {
      throw CraftError.invalid("Could not encode the clipboard image.")
    }
    return data as Data
  }
  private static func tiffImage(_ surface: Surface, document: CraftDocument?) throws -> CGImage {
    if surface.depth == .f32 {
      return try document.map { try ColorManagement.image(surface, in: $0) }
        ?? RasterIO.cgImage(surface)
    }
    let bits = surface.depth == .u8 ? 8 : 16
    let data = try surface.rgbaData(depth: surface.depth)
    guard let provider = CGDataProvider(data: data as CFData),
      let image = CGImage(
        width: surface.width, height: surface.height,
        bitsPerComponent: bits, bitsPerPixel: bits * 4, bytesPerRow: surface.width * bits / 2,
        space: try document.map { try ColorManagement.space(for: $0) } ?? RasterIO.colorSpace(),
        bitmapInfo: CGBitmapInfo(
          rawValue: CGImageAlphaInfo.last.rawValue
            | (bits == 16 ? CGBitmapInfo.byteOrder16Little.rawValue : 0)),
        provider: provider, decode: nil, shouldInterpolate: true, intent: .relativeColorimetric)
    else { throw CraftError.invalid("Could not create the 16-bit clipboard image.") }
    return image
  }

  public static func readImage(_ data: Data) throws -> ClipboardContent {
    let document = try RasterIO.read(data)
    guard document.layers.count == 1, case .raster(let pixels) = document.layers[0].content else {
      throw CraftError.unsupported("Clipboard image must contain one raster layer.")
    }
    return try .pixels(pixels, resolution: document.pixelsPerInch, workingICC: document.workingICC, restrictedSamples: document.restrictedMode, untagged: document.profileIsUntagged == true)
  }
}
