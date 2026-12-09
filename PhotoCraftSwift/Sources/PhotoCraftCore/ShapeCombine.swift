import Foundation

/// Layer > Combine Shapes (Unite, Subtract Front, Intersect/Unite at Overlap,
/// Exclude/Subtract at Overlap, Merge Shape Components) and Select > Convert to Shape.
public enum ShapeCombine {
  public enum Operation: String, Codable, CaseIterable, Sendable {
    case unite = "Unite Shapes"
    case subtractFront = "Subtract Front Shape"
    case intersect = "Unite Shapes at Overlap"
    case exclude = "Subtract Shapes at Overlap"
    case mergeComponents = "Merge Shape Components"

    public var pathOperation: PathOperation {
      switch self {
      case .unite, .mergeComponents: .combine
      case .subtractFront: .subtract
      case .intersect: .intersect
      case .exclude: .exclude
      }
    }
  }

  /// Extracts a normalized ShapeDefinition from either a modern or legacy ShapeContent.
  public static func definition(for layer: Layer) throws -> ShapeDefinition {
    guard case .shape(let shape) = layer.content else {
      throw CraftError.invalid("Select shape layers to combine.")
    }
    if let def = shape.definition {
      return def
    }
    let kind: ShapeGeometry.Kind = shape.kind == .ellipse ? .ellipse : .rectangle
    let geom = ShapeGeometry(kind: kind, width: Double(max(1, shape.width)), height: Double(max(1, shape.height)))
    var def = ShapeDefinition(geometry: geom, fill: ShapePaint(color: shape.color), stroke: ShapeStroke())
    def.components[0].transform = layer.coordinateTransform
    return def
  }

  /// Combines 2+ selected shape layers into one editable ShapeDefinition layer,
  /// or updates/merges components on a single multi-component shape layer.
  public static func prepare(
    _ document: CraftDocument,
    layerIDs: Set<UUID>,
    operation: Operation
  ) throws -> Command {
    try document.validate()
    let ordered = document.layers.filter { layerIDs.contains($0.id) }
    guard !ordered.isEmpty else {
      throw CraftError.invalid("Select one or more unlocked shape layers.")
    }
    for layer in ordered {
      guard !document.isLocked(layer.id), !document.isImageLocked(layer.id),
        case .shape = layer.content
      else {
        throw CraftError.invalid("Combine Shapes requires unlocked shape layers.")
      }
    }

    if ordered.count == 1 {
      let layer = ordered[0]
      var def = try definition(for: layer)
      guard def.components.count >= 2 || operation == .mergeComponents else {
        throw CraftError.invalid("Select at least two shape layers or a multi-component shape.")
      }
      if operation == .mergeComponents {
        let mergedPath = try def.path()
        let bounds = try def.renderBounds()
        let bw = Double(max(1, bounds.width)), bh = Double(max(1, bounds.height))
        let normTransform = Transform2D.scale(1.0 / bw, 1.0 / bh)
          * Transform2D.translation(Double(-bounds.x), Double(-bounds.y))
        var geom = ShapeGeometry(kind: .custom, width: bw, height: bh)
        geom.customPath = mergedPath.transformed(normTransform)
        def.components = [ShapeComponent(geometry: geom, transform: .translation(Double(bounds.x), Double(bounds.y)), operation: .combine)]
      } else {
        for i in 1..<def.components.count {
          def.components[i].operation = operation.pathOperation
        }
      }
      try def.validate(in: document)
      let content = try ShapeContent(definition: def)
      let rb = try def.renderBounds()
      var result = document
      if let idx = result.layers.firstIndex(where: { $0.id == layer.id }) {
        result.layers[idx].content = .shape(content)
        result.layers[idx].x = rb.x
        result.layers[idx].y = rb.y
        result.layers[idx].affine = nil
      }
      try result.validate()
      return .preparedAction(.init(source: document, result: result, title: operation.rawValue))
    }

    // Multiple shape layers: bottom-most layer provides paint/stroke/position in stack.
    let base = ordered[0]
    var baseDef = try definition(for: base)
    if base.shape?.definition != nil {
      let baseLayerTransform = try base.shapeTransform()
      if baseLayerTransform != .identity {
        for i in baseDef.components.indices {
          baseDef.components[i].transform = baseLayerTransform * baseDef.components[i].transform
        }
      }
    }

    for upper in ordered.dropFirst() {
      let upperDef = try definition(for: upper)
      let upperTransform = upper.shape?.definition != nil ? try upper.shapeTransform() : .identity
      for var comp in upperDef.components {
        if upperTransform != .identity {
          comp.transform = upperTransform * comp.transform
        }
        comp.operation = operation.pathOperation
        baseDef.components.append(comp)
      }
    }

    if operation == .mergeComponents {
      let mergedPath = try baseDef.path()
      let bounds = try baseDef.renderBounds()
      let bw = Double(max(1, bounds.width)), bh = Double(max(1, bounds.height))
      let normTransform = Transform2D.scale(1.0 / bw, 1.0 / bh)
        * Transform2D.translation(Double(-bounds.x), Double(-bounds.y))
      var geom = ShapeGeometry(kind: .custom, width: bw, height: bh)
      geom.customPath = mergedPath.transformed(normTransform)
      baseDef.components = [ShapeComponent(geometry: geom, transform: .translation(Double(bounds.x), Double(bounds.y)), operation: .combine)]
    }

    try baseDef.validate(in: document)
    let combinedContent = try ShapeContent(definition: baseDef)
    let combinedBounds = try baseDef.renderBounds()
    var result = document
    let removeIDs = Set(ordered.dropFirst().map(\.id))
    if let baseIdx = result.layers.firstIndex(where: { $0.id == base.id }) {
      result.layers[baseIdx].content = .shape(combinedContent)
      result.layers[baseIdx].x = combinedBounds.x
      result.layers[baseIdx].y = combinedBounds.y
      result.layers[baseIdx].affine = nil
    }
    try Command.deleteLayers(removeIDs).apply(to: &result)
    result.activeLayerID = base.id
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: operation.rawValue))
  }

  /// Converts the active pixel selection into a new editable Shape layer (`Select > Convert to Shape`).
  public static func prepareConvertSelectionToShape(
    _ document: CraftDocument, color: Pixel = .black
  ) throws -> Command {
    try document.validate()
    guard let bounds = document.selection else {
      throw CraftError.invalid("Make a selection first.")
    }
    let w = Double(max(1, bounds.width))
    let h = Double(max(1, bounds.height))
    let geom: ShapeGeometry
    if let mask = document.selectionMask, !mask.isPaged,
       mask.width <= Surface.maximumDensePixels / mask.height {
      // Trace closed polygon approximation from selection rows (horizontal span hull or bounding rect if rectangular).
      var isFullRect = true
      for y in bounds.y..<(bounds.y + bounds.height) where isFullRect {
        for x in bounds.x..<(bounds.x + bounds.width) {
          if mask.coverage(x: x, y: y) < 0.5 { isFullRect = false; break }
        }
      }
      if isFullRect {
        geom = ShapeGeometry(kind: .rectangle, width: w, height: h)
      } else {
        // Build clean normalized polygon contour along left/right selected edges per row.
        var leftPts: [PathPoint] = []
        var rightPts: [PathPoint] = []
        for y in bounds.y..<(bounds.y + bounds.height) {
          var rowMin: Int?
          var rowMax: Int?
          for x in bounds.x..<(bounds.x + bounds.width) where mask.coverage(x: x, y: y) >= 0.5 {
            if rowMin == nil { rowMin = x }
            rowMax = x
          }
          if let lo = rowMin, let hi = rowMax {
            let ny = (Double(y - bounds.y) + 0.5) / h
            leftPts.append(PathPoint(Double(lo - bounds.x) / w, ny))
            rightPts.append(PathPoint(Double(hi - bounds.x + 1) / w, ny))
          }
        }
        let ring = leftPts + rightPts.reversed()
        if ring.count >= 3 {
          var g = ShapeGeometry(kind: .custom, width: w, height: h)
          g.customPath = VectorPath(components: [PathComponent(knots: ring.map { PathKnot($0) }, closed: true)])
          geom = g
        } else {
          geom = ShapeGeometry(kind: .rectangle, width: w, height: h)
        }
      }
    } else {
      geom = ShapeGeometry(kind: .rectangle, width: w, height: h)
    }

    var def = ShapeDefinition(geometry: geom, fill: ShapePaint(color: color), stroke: ShapeStroke())
    def.components[0].transform = Transform2D.translation(Double(bounds.x), Double(bounds.y))
    try def.validate(in: document)
    let content = try ShapeContent(definition: def)
    let rb = try def.renderBounds()
    var layer = Layer(name: "Shape from Selection", content: .shape(content))
    layer.x = rb.x
    layer.y = rb.y
    var result = document
    try Command.addLayer(layer).apply(to: &result)
    result.selection = nil
    result.selectionMask = nil
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: "Convert Selection to Shape"))
  }
}
