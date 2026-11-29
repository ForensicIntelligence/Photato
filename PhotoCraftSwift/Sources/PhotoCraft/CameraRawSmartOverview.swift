import Foundation
import PhotoCraftCore
import PhotoCraftImaging

/// Session-local display buffers for a large Camera Raw Smart Filter draft.
struct CameraRawSmartOverview: Sendable {
  let bounds: IntRect
  let original: Surface
  private let base: Surface
  private let prefix: Surface
  private let tail: SmartFilterStack

  private static func placedRaster(_ draft: FilterDraft, in document: CraftDocument)
    throws -> (layer: Layer, source: Surface, bounds: IntRect, placement: Transform2D)? {
    guard let layer = document.layers.first(where: { $0.id == draft.id }),
      let object = layer.smartObject, object.pdfSource == nil, layer.warp == nil,
      layer.importedSmartAppearance == nil, case .raster(let source) = layer.content,
      try layer.linkedSmartObjectPreview() == nil else { return nil }
    let bounds = try SmartFilterEngine.renderBounds(layer, in: document)
    let previewsLensBlur = (draft.filter.cameraRaw?.lensBlur?.amount ?? 0) > 0 && max(bounds.width, bounds.height) > 1280
    guard bounds.width > RasterFilterEngine.maximumPixels / bounds.height || previewsLensBlur else { return nil }
    let placement: Transform2D
    if let projection = layer.sourceProjection {
      guard let affine = try projection.affineValue() else { return nil }
      placement = layer.coordinateTransform * affine
    } else { placement = layer.coordinateTransform }

    return (layer, source, bounds, placement)
  }

  static func placedBounds(_ draft: FilterDraft, in document: CraftDocument) throws -> IntRect? {
    try placedRaster(draft, in: document)?.bounds
  }

  static func prepare(_ draft: FilterDraft, in document: CraftDocument) throws -> Self? {
    guard let (layer, source, bounds, placement) = try placedRaster(draft, in: document) else { return nil }
    let output = try RasterPreviewRequest.overview(width: bounds.width, height: bounds.height, maximumSide: 1280)
    let sourceOverview = try RasterPreviewRequest.overview(width: source.width, height: source.height, maximumSide: 1280)
    let reduced = try sourceOverview.reducing(source).converted(to: source.depth)
    let sx = Double(output.width) / Double(bounds.width), sy = Double(output.height) / Double(bounds.height)
    let local = Transform2D.scale(sx, sy) * .translation(-Double(bounds.x), -Double(bounds.y)) * placement
      * .scale(Double(source.width) / Double(reduced.width), Double(source.height) / Double(reduced.height))
    let viewport = IntRect(x: 0, y: 0, width: output.width, height: output.height)
    let base: Surface
    if abs(local.a - 1) < 1e-9, abs(local.d - 1) < 1e-9, local.b == 0, local.c == 0,
      local.tx == 0, local.ty == 0, reduced.width == viewport.width, reduced.height == viewport.height {
      base = reduced
    } else {
      base = try RasterGeometry.render(reduced, transform: local, bounds: viewport, method: .bicubic, clampEdges: true)
    }
    var stack = layer.smartFilters ?? SmartFilterStack()
    let selectNewMask = draft.filterID == nil && stack.filters.isEmpty && stack.mask == nil && document.selection != nil
    let editIndex: Int
    if let id = draft.filterID {
      guard let index = stack.filters.firstIndex(where: { $0.id == id }) else {
        throw CraftError.invalid("The Smart Filter is no longer available.")
      }
      editIndex = index
      stack.filters[index].opacity = draft.opacity
      stack.filters[index].blendMode = draft.blendMode
    } else {
      editIndex = stack.filters.count
      stack.filters.append(SmartFilter(filter: draft.filter))
    }
    try stack.validate()
    stack.mask = try overviewMask(for: layer, in: document, over: bounds,
      viewport: viewport, scale: (sx, sy), selection: selectNewMask)
    let scale = sqrt(sx * sy)
    stack.maskProperties = SmartFilterStack().maskProperties
    if stack.mask != nil { stack.maskProperties.feather = (layer.smartFilters?.maskProperties.feather ?? 0) * scale }
    for index in stack.filters.indices where index != editIndex {
      if let scaled = scaledFilter(stack.filters[index].filter, scale: scale) {
        stack.filters[index].filter = scaled
      } else { stack.filters[index].enabled = false }
    }
    var beforeStack = stack
    beforeStack.filters = Array(stack.filters.prefix(editIndex))
    beforeStack.mask = nil
    let prefix = beforeStack.filters.isEmpty ? base : try SmartFilterEngine.renderOverviewStack(beforeStack, over: base)
    beforeStack.filters = []
    beforeStack.mask = stack.mask
    let original = stack.mask == nil ? prefix
      : try SmartFilterEngine.renderOverviewStack(beforeStack, over: base, startingWith: prefix)
    stack.filters = Array(stack.filters.dropFirst(editIndex))
    return Self(bounds: bounds, original: original, base: base, prefix: prefix, tail: stack)
  }

  func applying(_ filter: RasterFilter) throws -> Surface {
    var changed = tail
    changed.filters[0].filter = filter
    return try SmartFilterEngine.renderOverviewStack(changed, over: base, startingWith: prefix)
  }

  private static func overviewMask(for layer: Layer, in document: CraftDocument, over bounds: IntRect,
    viewport: IntRect, scale: (x: Double, y: Double), selection: Bool) throws -> Surface? {
    let sampler: MaskSampler?
    var isUniform = false
    if let stack = layer.smartFilters, let mask = stack.mask {
      guard stack.maskProperties.enabled, stack.maskProperties.density > 0 else { return nil }
      sampler = try MaskSampler(layer: layer.filterMaskProjection(), feather: false,
        canvasSize: (document.width, document.height), usesLayerFeather: false)
      if stack.maskProperties.feather == 0, sampler?.isIdentity(over: bounds) == true { return nil }
      isUniform = mask.tileCount == 0 && mask.width == bounds.width && mask.height == bounds.height
        && stack.maskProperties.transform == .translation(Double(bounds.x), Double(bounds.y))
    } else {
      guard selection else { return nil }
      sampler = nil
    }
    func coverage(_ x: Int, _ y: Int) -> Float {
      let dx = Double(bounds.x) + (Double(x) + 0.5) / scale.x
      let dy = Double(bounds.y) + (Double(y) + 0.5) / scale.y
      return sampler?.coverage(x: dx, y: dy) ?? document.selectionCoverage(x: Int(floor(dx)), y: Int(floor(dy)))
    }
    let fill = coverage(0, 0)
    let mask = try Surface(width: viewport.width, height: viewport.height, depth: .f32,
      fill: Pixel(fill, fill, fill, 1), colorEncoding: .sRGB)
    if isUniform { return mask }
    return try mask.compositingPixels(in: viewport) { x, y, _ in
      let value = coverage(x, y)
      return value == fill ? nil : Pixel(value, value, value, 1)
    }
  }

  private static func scaledFilter(_ filter: RasterFilter, scale: Double) -> RasterFilter? {
    var result = filter
    switch filter.kind {
    case .gaussianBlur, .highPass, .unsharpMask:
      result.radius = max(0.1, filter.radius * scale)
    case .boxBlur:
      result.radius = (filter.radius * scale).rounded()
      if result.radius < 1 { return nil }
    case .motionBlur:
      result.distance = max(1, (filter.distance * scale).rounded())
    case .mosaic:
      result.cellSize = (filter.cellSize * scale).rounded()
      if result.cellSize < 2 { return nil }
    case .addNoise:
      result.amount = max(0.1, filter.amount * scale)
    default: break
    }
    return result
  }
}
