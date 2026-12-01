import Foundation
import PhotoCraftCore

enum PSDMaskExport {
  /// Older Photato documents can store a feathered mask's quarter turn
  /// as a transform. Export both the editable channel and the composite
  /// from the same normalized copy.
  static func preparingFeatheredGridMasks(_ source: CraftDocument) throws -> CraftDocument {
    var document = source
    for i in source.layers.indices {
      let layer = source.layers[i]
      guard let mask = layer.mask, var properties = layer.maskProperties, properties.feather > 0,
        layer.coordinateTransform.mapsPixelGrid, layer.warp == nil, layer.sourceProjection == nil,
        let grid = try DocumentGeometry.rasterMaskOnPixelGrid(mask, worldTransform: layer.maskCoordinateTransform,
          properties: properties)
      else { continue }
      properties.transform = try layer.coordinateTransform.inverted() * grid.placement
      document.layers[i].mask = grid.mask
      document.layers[i].maskProperties = properties
    }
    return document
  }

  /// PSD raster masks have integer document-space rectangles. Project only the
  /// export copy into that representation; never overwrite the native source mask.
  static func prepared(_ layer: Layer) throws -> Layer {
    guard let mask = layer.mask else {return layer}
    let transform = layer.maskCoordinateTransform
    if transform.a == 1,transform.b == 0,transform.c == 0,transform.d == 1,
      transform.tx == transform.tx.rounded(),transform.ty == transform.ty.rounded() {return layer}
    var properties = layer.effectiveMaskProperties
    guard properties.feather == 0 else {throw CraftError.unsupported("Transformed feathered masks require native Photato saving until PSD feather-space interchange is qualified.")}
    // Bilinear mask coverage extends half a source pixel past the stored bounds.
    // A full source-pixel border also bounds rotations and fractional translations.
    let bounds = try (transform * .translation(-1,-1)).bounds(width:mask.width+2,height:mask.height+2)
    let inverse = try transform.inverted()
    var result = try Surface(width:bounds.width,height:bounds.height,depth:mask.depth,
      fill:Pixel(properties.outside,properties.outside,properties.outside))
    for y in 0..<bounds.height {
      try Task.checkCancellation()
      for x in 0..<bounds.width {
        let point = inverse.point(Double(bounds.x+x)+0.5,Double(bounds.y+y)+0.5)
        let value = MaskSampler.sample(mask,x:point.x,y:point.y,outside:properties.outside)
        result.setPixel(x:x,y:y,Pixel(value,value,value))
      }
    }
    var output = layer;output.mask = result
    properties.transform = try layer.coordinateTransform.inverted() * .translation(Double(bounds.x),Double(bounds.y))
    output.maskProperties = properties;return output
  }
}

extension PSDMaskExport {
  struct Channel {
    let id: Int
    /// A declared channel with no samples still has its compression word.
    let samples: Surface?
  }

  struct Plan {
    let data: Data
    let channels: [Channel]
  }

  static func plan(for layer: Layer, in document: CraftDocument, preservePartialInMergedAlpha: Bool = false)
    throws -> Plan
  {
    let vector = layer.vectorMask
    let mask = layer.mask
    // Preserve the incomplete mask in the same editable layout Photoshop saves.
    if preservePartialInMergedAlpha { return Plan(data: Data(), channels: []) }
    var record = PSDWriter()
    let deepRGBFolder = layer.group?.passThrough == true && document.depth != .u8 && document.colorMode == .rgb
    let floatFolder = vector.map { VectorRasterizer.usesRGB32FolderMath($0, on: layer, in: document) } ?? false
    let floatGenerated = floatFolder && (vector?.density != 1 || vector?.feather != 0)
    let rectangle: ImportedVectorMaskCoverage? = try vector.flatMap { vector in
      guard layer.group?.passThrough == true, !deepRGBFolder || mask == nil || floatGenerated,
        vector.rawCoverage(in: document) == nil else { return nil }
      return try VectorRasterizer.folderRectangleCoverage(vector.path, in: document)
    }

    let completed = try (mask == nil ? vector : nil).flatMap { vector in
      try vector.savedCoverage(in: document).flatMap {
        try VectorRasterizer.completePartialRGB32Mask($0, vector: vector, document: document)
      }
    }
    if mask == nil, let vector, let generated = vector.rawCoverage(in: document) ?? completed ?? rectangle {
      // RGB16 and RGB32 vector-only folders omit the generated plane at default
      // settings. Edited Density or Feather retains the unfiltered plane.
      if deepRGBFolder && vector.density == 1 && vector.feather == 0 {
        return Plan(data: Data(), channels: [])
      }
      record.n(generated.y, 4)
      record.n(generated.x, 4)
      record.n(generated.y + generated.samples.height, 4)
      record.n(generated.x + generated.samples.width, 4)
      record.n(generated.outside == 0 ? 0 : 255, 1)
      if layer.group?.passThrough == true && vector.density == 1 && vector.feather == 0 {
        record.n(8, 1)
        record.n(0, 2)
      } else {
        record.n(24, 1)
        let parameters = deepRGBFolder
          ? (vector.density == 1 ? 0 : 4) | (vector.feather == 0 ? 0 : 8)
          : 12
        record.n(parameters, 1)
        if parameters & 4 != 0 { record.n(Int((vector.density * 255).rounded()), 1) }
        if parameters & 8 != 0 { record.n(Int(truncatingIfNeeded: vector.feather.bitPattern), 8) }
        if parameters == 8 { record.n(0, 1) }
      }
      return Plan(data: record.data, channels: [Channel(id: -2, samples: generated.samples)])
    }

    guard mask != nil || vector != nil else { return Plan(data: Data(), channels: []) }
    let properties = layer.effectiveMaskProperties
    let transform = layer.maskCoordinateTransform
    guard transform.a == 1, transform.b == 0, transform.c == 0, transform.d == 1,
      transform.tx == transform.tx.rounded(), transform.ty == transform.ty.rounded(),
      properties.outside == 0 || properties.outside == 1
    else {
      throw CraftError.unsupported(
        "PSD export of resampled or transformed mask bounds is not ported yet. Save the editable .photato original."
      )
    }

    let flags = (properties.linked ? 0 : 1) | (properties.enabled ? 0 : 2) | (properties.inverted ? 4 : 0)
    let outside = properties.outside == 0 ? 0 : 255
    let emptyUserMask = layer.hasEmptyPSDUserMask
    let userSamples = emptyUserMask ? nil : mask
    let x = Int(transform.tx)
    let y = Int(transform.ty)
    let bounds = [y, x, y + (userSamples?.height ?? 0), x + (userSamples?.width ?? 0)]

    let isRaster: Bool
    if case .raster = layer.content { isRaster = true } else { isRaster = false }
    if (isRaster || layer.group?.passThrough == true), let vector, vector.enabled, vector.linked,
      let generated = vector.savedCoverage(in: document) ?? rectangle,
      !isRaster || generated.outside == 0, let mask, mask.depth == .u8 || floatGenerated,
      flags == 0, !isRaster || (properties.density == 1 && properties.feather == 0),
      let combined = try (isRaster
        ? userSamples.flatMap { try rectangularSelectionCoverage($0, atX: x, y: y,
          outside: properties.outside, vector: generated) }
        : folderSelectionCoverage(userSamples, atX: x, y: y, outside: properties.outside, vector: generated))
    {
      let rectangle = combined.bounds
      for coordinate in [rectangle.y, rectangle.x, rectangle.y + rectangle.height, rectangle.x + rectangle.width] {
        record.n(coordinate, 4)
      }
      record.n(generated.outside == 0 ? 0 : outside, 1)
      let parameters = (properties.density == 1 ? 0 : 1) | (properties.feather == 0 ? 0 : 2)
        | (vector.density == 1 ? 0 : 4) | (vector.feather == 0 ? 0 : 8)
      record.n(parameters == 0 ? 8 : 24, 1)
      record.n(flags, 1)
      record.n(outside, 1)
      for coordinate in bounds { record.n(coordinate, 4) }
      if parameters != 0 && !isRaster {
        record.n(parameters, 1)
        if parameters & 1 != 0 { record.n(Int((properties.density * 255).rounded()), 1) }
        if parameters & 2 != 0 { record.n(Int(truncatingIfNeeded: properties.feather.bitPattern), 8) }
        if parameters & 4 != 0 { record.n(Int((vector.density * 255).rounded()), 1) }
        if parameters & 8 != 0 { record.n(Int(truncatingIfNeeded: vector.feather.bitPattern), 8) }
        while record.data.count % 4 != 0 { record.n(0, 1) }
      } else if parameters != 0 {
        record.n(12, 1)
        record.n(Int((vector.density * 255).rounded()), 1)
        record.n(Int(truncatingIfNeeded: vector.feather.bitPattern), 8)
        record.n(0, 2)
      }
      return Plan(data: record.data, channels: [
        Channel(id: -2, samples: combined.samples), Channel(id: -3, samples: userSamples),
      ])
    }

    if mask != nil, case .raster = layer.content, let vector,
      vector.path.isEmpty, !vector.path.inverted, vector.enabled, vector.linked, vector.density == 1, vector.feather == 0,
      outside == 255, flags == 0, properties.density == 1, properties.feather == 0
    {
      // A linked Reveal All vector mask leaves the raster user mask unchanged.
      // Photoshop stores that coverage in both channels and retains the real
      // rectangle independently. A generated empty rectangle starts at zero.
      for coordinate in emptyUserMask ? [0, 0, 0, 0] : bounds { record.n(coordinate, 4) }
      record.n(outside, 1)
      record.n(8, 1)
      record.n(flags, 1)
      record.n(outside, 1)
      for coordinate in bounds { record.n(coordinate, 4) }
      return Plan(data: record.data, channels: [
        Channel(id: -2, samples: userSamples), Channel(id: -3, samples: userSamples),
      ])
    }

    for coordinate in bounds { record.n(coordinate, 4) }
    record.n(outside, 1)
    let density = Int((properties.density * 255).rounded())
    let rasterParametersOnly = vector == nil || (floatFolder && !floatGenerated)
    let parameterFlags = rasterParametersOnly
      ? (density == 255 ? 0 : 1) | (properties.feather == 0 ? 0 : 2)
      : 15
    record.n(flags | (parameterFlags == 0 ? 0 : 16), 1)
    if parameterFlags != 0 {
      record.n(parameterFlags, 1)
      if parameterFlags & 1 != 0 { record.n(density, 1) }
      if parameterFlags & 2 != 0 { record.n(Int(truncatingIfNeeded: properties.feather.bitPattern), 8) }
      if !rasterParametersOnly, let vector {
        record.n(Int((vector.density * 255).rounded()), 1)
        record.n(Int(truncatingIfNeeded: vector.feather.bitPattern), 8)
      } else if record.data.count % 2 != 0 {
        record.n(0, 1)
      }
    } else {
      record.n(0, 2)
    }
    let channels = mask == nil ? [] : [Channel(id: -2, samples: userSamples)]
    return Plan(data: record.data, channels: channels)
  }

  private static func folderSelectionCoverage(_ user: Surface?, atX x: Int, y: Int,
    outside: Float, vector: ImportedVectorMaskCoverage) throws -> (bounds: IntRect, samples: Surface?)?
  {
    let width = vector.samples.width, height = vector.samples.height
    guard vector.extent == nil, width <= Surface.maximumDensePixels / height else { return nil }
    let empty = IntRect(x: 0, y: 0, width: 0, height: 0)
    let vectorBounds = IntRect(x: vector.x, y: vector.y, width: width, height: height)
    guard let user else {
      return outside == 0 ? (empty, nil) : (vectorBounds, vector.samples)
    }
    if vector.outside == 1 {
      let rasterBounds = IntRect(x: x, y: y, width: user.width, height: user.height)
      if outside == 1 {
        // Both masks reveal the area outside their own samples. Retain the
        // complete rectangle enclosing both dark regions in the product.
        guard let bounds = try LayerLayout.union([vectorBounds, rasterBounds]),
          bounds.width <= Surface.maxDimension, bounds.height <= Surface.maxDimension,
          bounds.width <= Surface.maximumDensePixels / bounds.height
        else { return nil }
        let expanded = try vector.samples.expanded(to: IntRect(x: bounds.x - vector.x,
          y: bounds.y - vector.y, width: bounds.width, height: bounds.height), fill: .white)
        let raster = IntRect(x: x - bounds.x, y: y - bounds.y, width: user.width, height: user.height)
        let samples = try expanded.compositingPixels(in: raster) { column, row, sample in
          guard sample.r != 0 else { return nil }
          let factor = user.pixel(x: column - raster.x, y: row - raster.y).r
          guard factor != 1 else { return nil }
          let value = vector.samples.depth.quantize(sample.r * factor)
          return Pixel(value, value, value)
        }
        return (bounds, samples)
      }
      // The black raster exterior limits the product to its own rectangle.
      let bounds = rasterBounds
      let overlap = IntRect(x: vector.x - x, y: vector.y - y, width: width, height: height)
        .clipped(toWidth: user.width, height: user.height)
      let result = try user.compositingPixels(in: overlap) { column, row, sample in
        guard sample.r != 0 else { return nil }
        let v = vector.samples.pixel(x: x + column - vector.x, y: y + row - vector.y).r
        let coverage = vector.samples.depth.quantize(sample.r * v)
        return Pixel(coverage, coverage, coverage)
      }
      return (bounds, result)
    }
    let whole = IntRect(x: 0, y: 0, width: width, height: height)
    let stored: IntRect
    if outside == 0 {
      let left = max(0, x - vector.x), right = min(width, x - vector.x + user.width)
      let top = max(0, y - vector.y), bottom = min(height, y - vector.y + user.height)
      guard left <= right, top <= bottom else { return (empty, nil) }
      stored = IntRect(x: left, y: top, width: right - left, height: bottom - top)
    } else {
      stored = whole
    }
    let bounds = IntRect(x: vector.x + stored.x, y: vector.y + stored.y, width: stored.width, height: stored.height)
    // A touching rectangle can keep one nonzero extent, with no channel bytes.
    guard stored.width > 0, stored.height > 0 else { return (bounds, nil) }
    let result = try vector.samples.compositingPixels(in: stored) { column, row, sample in
      guard sample.r != 0 else { return nil }
      let ux = vector.x + column - x, uy = vector.y + row - y
      let coverage = ux >= 0 && uy >= 0 && ux < user.width && uy < user.height
        ? user.pixel(x: ux, y: uy).r : outside
      guard coverage != 1 else { return nil }
      let value = vector.samples.depth.quantize(coverage * sample.r)
      return Pixel(value, value, value)
    }
    return (bounds, stored == whole ? result : try result.cropped(to: stored))
  }

  /// The generated channel combines unmodulated vector coverage with the binary selection mask.
  /// Keep the independent pixel mask and its original rectangle in channel -3.
  private static func rectangularSelectionCoverage(_ user: Surface, atX x: Int, y: Int,
    outside: Float, vector: ImportedVectorMaskCoverage) throws -> (bounds: IntRect, samples: Surface?)?
  {
    let value = 1 - outside
    guard try user.allStoredSamplesSatisfy({ $0.r == value }) else { return nil }
    let full = IntRect(x: 0, y: 0, width: vector.samples.width, height: vector.samples.height)
    let local = IntRect(x: x - vector.x, y: y - vector.y, width: user.width, height: user.height)
    let affected = local.clipped(toWidth: full.width, height: full.height)
    if outside == 0 {
      guard affected == local else { return nil }
      if case .excluding(let hole) = vector.extent {
        let overlap = IntRect(x: hole.x - local.x, y: hole.y - local.y,
          width: hole.width, height: hole.height).clipped(toWidth: local.width, height: local.height)
        if overlap.width > 0 && overlap.height > 0 { return nil }
      }
      return (IntRect(x: x, y: y, width: user.width, height: user.height),
        try vector.samples.cropped(to: local))
    }
    guard affected.width > 0, affected.height > 0, affected != full else { return nil }
    switch vector.extent {
    case .cropped:
      return nil
    case .excluding(let hole):
      guard affected.contains(hole.x, hole.y),
        affected.contains(hole.x + hole.width - 1, hole.y + hole.height - 1)
      else { return nil }
    case nil:
      break
    }
    let hidden = try vector.samples.compositingPixels(in: affected) { _, _, sample in
      sample.r == 0 ? nil : .black
    }
    return (IntRect(x: vector.x, y: vector.y, width: full.width, height: full.height), hidden)
  }
}
