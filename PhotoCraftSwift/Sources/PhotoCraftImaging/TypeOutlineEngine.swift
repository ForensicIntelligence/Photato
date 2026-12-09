import AppKit
import CoreGraphics
import CoreText
import Foundation
import PhotoCraftCore

/// CoreText glyph outline extraction, missing font resolution, Anti-Alias,
/// Update All Text Layers, and Paste Lorem Ipsum (Steps 1027 & 1028).
public enum TypeOutlineEngine {
  public static let loremIpsum = "Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua."

  /// Converts a CGPath (e.g., from CTFontCreatePathForGlyph) into Photato VectorPath components.
  public static func vectorPath(from cgPath: CGPath, offsetX: Double, offsetY: Double, flipYAt baselineY: Double) -> VectorPath {
    var components: [PathComponent] = []
    var currentKnots: [PathKnot] = []
    var currentPoint = PathPoint(0, 0)

    func map(_ pt: CGPoint) -> PathPoint {
      PathPoint(Double(pt.x) + offsetX, baselineY - Double(pt.y) + offsetY)
    }

    func flush(closed: Bool) {
      if currentKnots.count >= 2 {
        components.append(PathComponent(knots: currentKnots, closed: closed))
      }
      currentKnots = []
    }

    cgPath.applyWithBlock { elementPtr in
      let el = elementPtr.pointee
      switch el.type {
      case .moveToPoint:
        flush(closed: false)
        let p = map(el.points[0])
        currentKnots = [PathKnot(p)]
        currentPoint = p
      case .addLineToPoint:
        let p = map(el.points[0])
        if currentKnots.isEmpty { currentKnots.append(PathKnot(currentPoint)) }
        currentKnots.append(PathKnot(p))
        currentPoint = p
      case .addQuadCurveToPoint:
        let ctrl = map(el.points[0])
        let end = map(el.points[1])
        let c1 = PathPoint(currentPoint.x + (2.0 / 3.0) * (ctrl.x - currentPoint.x),
                           currentPoint.y + (2.0 / 3.0) * (ctrl.y - currentPoint.y))
        let c2 = PathPoint(end.x + (2.0 / 3.0) * (ctrl.x - end.x),
                           end.y + (2.0 / 3.0) * (ctrl.y - end.y))
        if !currentKnots.isEmpty {
          currentKnots[currentKnots.count - 1].outgoing = c1
        }
        currentKnots.append(PathKnot(end, incoming: c2, outgoing: end))
        currentPoint = end
      case .addCurveToPoint:
        let c1 = map(el.points[0])
        let c2 = map(el.points[1])
        let end = map(el.points[2])
        if !currentKnots.isEmpty {
          currentKnots[currentKnots.count - 1].outgoing = c1
        }
        currentKnots.append(PathKnot(end, incoming: c2, outgoing: end))
        currentPoint = end
      case .closeSubpath:
        flush(closed: true)
      @unknown default:
        break
      }
    }
    flush(closed: false)
    return VectorPath(components: components, fillRule: .nonZero, inverted: false)
  }

  /// Extracts combined glyph outlines for a text layer in document coordinates.
  public static func glyphVectorPath(for layer: Layer, in document: CraftDocument) throws -> VectorPath {
    guard case .text(let rawText) = layer.content else {
      throw CraftError.invalid("Select a type layer first.")
    }
    let text = rawText.promoted(dpi: document.pixelsPerInch)
    let fontName = text.typography?.defaultStyle.font ?? text.fontName
    let ptSize = max(4.0, (text.typography?.defaultStyle.size ?? text.size) * document.pixelsPerInch / 72.0)
    let ctFont = CTFontCreateWithName(fontName as CFString, CGFloat(ptSize), nil)
    let lines = text.text.components(separatedBy: .newlines)
    let lineHeight = ptSize * 1.25
    let combined = CGMutablePath()
    for (lineIndex, lineStr) in lines.enumerated() where !lineStr.isEmpty {
      let attr = NSAttributedString(string: lineStr, attributes: [.font: ctFont])
      let ctLine = CTLineCreateWithAttributedString(attr)
      let runs = CTLineGetGlyphRuns(ctLine) as? [CTRun] ?? []
      let yShift = CGFloat(-Double(lineIndex) * lineHeight)
      for run in runs {
        let count = CTRunGetGlyphCount(run)
        guard count > 0 else { continue }
        var glyphs = [CGGlyph](repeating: 0, count: count)
        var positions = [CGPoint](repeating: .zero, count: count)
        CTRunGetGlyphs(run, CFRangeMake(0, count), &glyphs)
        CTRunGetPositions(run, CFRangeMake(0, count), &positions)
        let attrs = CTRunGetAttributes(run) as NSDictionary
        let runFont = (attrs[kCTFontAttributeName as String] as! CTFont?) ?? ctFont
        for i in 0..<count {
          if let glyphPath = CTFontCreatePathForGlyph(runFont, glyphs[i], nil) {
            var tx = CGAffineTransform(translationX: positions[i].x, y: positions[i].y + yShift)
            combined.addPath(glyphPath, transform: tx)
          }
        }
      }
    }
    let baselineY = Double(layer.y) + ptSize
    var path = vectorPath(from: combined, offsetX: Double(layer.x), offsetY: 0, flipYAt: baselineY)
    if let affine = layer.affine, affine != .identity {
      path = path.transformed(affine)
    }
    if path.components.isEmpty {
      // Fallback rectangular outline for whitespace-only text layers
      let w = max(12.0, Double(text.layoutWidth ?? Int(ptSize)))
      let h = max(12.0, Double(text.layoutHeight ?? Int(ptSize)))
      let x0 = Double(layer.x), y0 = Double(layer.y)
      path = VectorPath(components: [
        PathComponent(knots: [
          PathKnot(PathPoint(x0, y0)),
          PathKnot(PathPoint(x0 + w, y0)),
          PathKnot(PathPoint(x0 + w, y0 + h)),
          PathKnot(PathPoint(x0, y0 + h)),
        ], closed: true),
      ])
    }
    return path
  }

  /// Type > Create Work Path
  public static func prepareCreateWorkPath(_ document: CraftDocument, layerID: UUID) throws -> Command {
    try document.validate()
    guard let layer = document.layers.first(where: { $0.id == layerID }),
      case .text = layer.content
    else {
      throw CraftError.invalid("Select a type layer to create a work path.")
    }
    let path = try glyphVectorPath(for: layer, in: document)
    var result = document
    var existing = result.paths ?? []
    existing.removeAll { $0.isWorkPath }
    existing.insert(NamedPath(name: "Work Path", path: path, isWorkPath: true), at: 0)
    result.paths = existing
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: "Create Work Path from Type"))
  }

  /// Type > Convert to Shape
  public static func prepareConvertToShape(_ document: CraftDocument, layerID: UUID) throws -> Command {
    try document.validate()
    guard let idx = document.layers.firstIndex(where: { $0.id == layerID }),
      !document.isLocked(layerID), !document.isImageLocked(layerID),
      case .text(let tc) = document.layers[idx].content
    else {
      throw CraftError.invalid("Select an unlocked type layer to convert to shape.")
    }
    let layer = document.layers[idx]
    let path = try glyphVectorPath(for: layer, in: document)
    let pts = path.components.flatMap(\.knots).map(\.anchor)
    let minX = pts.map(\.x).min() ?? Double(layer.x)
    let minY = pts.map(\.y).min() ?? Double(layer.y)
    let maxX = pts.map(\.x).max() ?? (minX + 10)
    let maxY = pts.map(\.y).max() ?? (minY + 10)
    let bw = max(1.0, maxX - minX)
    let bh = max(1.0, maxY - minY)
    let norm = Transform2D.scale(1.0 / bw, 1.0 / bh) * Transform2D.translation(-minX, -minY)
    var geom = ShapeGeometry(kind: .custom, width: bw, height: bh)
    geom.customPath = path.transformed(norm)
    let fillColor = tc.typography?.defaultStyle.color ?? tc.color
    var def = ShapeDefinition(geometry: geom, fill: ShapePaint(color: fillColor), stroke: ShapeStroke())
    def.components[0].transform = Transform2D.translation(minX, minY)
    try def.validate(in: document)
    let shapeContent = try ShapeContent(definition: def)
    let rb = try def.renderBounds()

    var result = document
    result.layers[idx].content = .shape(shapeContent)
    result.layers[idx].x = rb.x
    result.layers[idx].y = rb.y
    result.layers[idx].affine = nil
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: "Convert Type to Shape"))
  }

  /// Type > Anti-Alias > ...
  public static func prepareSetAntiAlias(
    _ document: CraftDocument, layerID: UUID, mode: TypeAntialias
  ) throws -> Command {
    try document.validate()
    guard let idx = document.layers.firstIndex(where: { $0.id == layerID }),
      !document.isLocked(layerID), !document.isImageLocked(layerID),
      case .text(let raw) = document.layers[idx].content
    else {
      throw CraftError.invalid("Select an unlocked type layer.")
    }
    var updated = raw.promoted(dpi: document.pixelsPerInch)
    updated.typography?.antialiasMode = mode
    updated.typography?.antialias = (mode != .none)
    var result = document
    result.layers[idx].content = .text(updated)
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: "Type Anti-Alias"))
  }

  /// Type > Update All Text Layers
  public static func prepareUpdateAllTextLayers(_ document: CraftDocument) throws -> Command {
    try document.validate()
    var result = document
    var changed = false
    for idx in result.layers.indices {
      guard !result.isLocked(result.layers[idx].id), !result.isImageLocked(result.layers[idx].id),
        case .text(let raw) = result.layers[idx].content
      else { continue }
      let promoted = raw.promoted(dpi: result.pixelsPerInch)
      if promoted != raw {
        result.layers[idx].content = .text(promoted)
        changed = true
      }
    }
    try result.validate()
    _ = changed
    return .preparedAction(.init(source: document, result: result, title: "Update All Text Layers"))
  }

  /// Detects font names referenced by text layers that are not installed on this Mac.
  public static func missingFonts(in document: CraftDocument, available: Set<String>) -> [String] {
    var missing = Set<String>()
    for layer in document.layers {
      guard case .text(let tc) = layer.content else { continue }
      if !available.contains(tc.fontName) && NSFont(name: tc.fontName, size: 12) == nil {
        missing.insert(tc.fontName)
      }
      if let typ = tc.typography {
        if !available.contains(typ.defaultStyle.font) && NSFont(name: typ.defaultStyle.font, size: 12) == nil {
          missing.insert(typ.defaultStyle.font)
        }
        for run in typ.runs {
          if !available.contains(run.style.font) && NSFont(name: run.style.font, size: 12) == nil {
            missing.insert(run.style.font)
          }
        }
      }
    }
    return missing.sorted()
  }

  /// Type > Replace All Missing Fonts / Resolve Missing Fonts
  public static func prepareResolveMissingFonts(
    _ document: CraftDocument, fallbackFont: String = "HelveticaNeue", available: Set<String>
  ) throws -> Command {
    try document.validate()
    let missing = Set(missingFonts(in: document, available: available))
    var result = document
    for idx in result.layers.indices {
      guard !result.isLocked(result.layers[idx].id), !result.isImageLocked(result.layers[idx].id),
        case .text(var tc) = result.layers[idx].content
      else { continue }
      var modified = false
      if missing.contains(tc.fontName) {
        tc.fontName = fallbackFont
        modified = true
      }
      if var typ = tc.typography {
        if missing.contains(typ.defaultStyle.font) {
          typ.defaultStyle.font = fallbackFont
          modified = true
        }
        for r in typ.runs.indices where missing.contains(typ.runs[r].style.font) {
          typ.runs[r].style.font = fallbackFont
          modified = true
        }
        tc.typography = typ
      }
      if modified {
        result.layers[idx].content = .text(tc)
      }
    }
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: "Resolve Missing Fonts"))
  }

  /// Type > Paste Lorem Ipsum
  public static func preparePasteLoremIpsum(
    _ document: CraftDocument, layerID: UUID?, fontName: String = "HelveticaNeue", fontSize: Double = 24, color: Pixel = .black
  ) throws -> Command {
    try document.validate()
    var result = document
    if let layerID,
      let idx = result.layers.firstIndex(where: { $0.id == layerID }),
      !result.isLocked(layerID), !result.isImageLocked(layerID),
      case .text(var tc) = result.layers[idx].content
    {
      let separator = tc.text.isEmpty ? "" : " "
      tc.text += separator + loremIpsum
      if var typ = tc.typography, !typ.runs.isEmpty {
        let addedLen = (separator + loremIpsum).utf16.count
        typ.runs[typ.runs.count - 1].length += addedLen
        tc.typography = typ
      }
      result.layers[idx].content = .text(tc)
      try result.validate()
      return .preparedAction(.init(source: document, result: result, title: "Paste Lorem Ipsum"))
    }
    var tc = TextContent(text: loremIpsum, fontName: fontName, size: fontSize, color: color)
    tc = tc.promoted(dpi: document.pixelsPerInch)
    var layer = Layer(name: "Lorem Ipsum", content: .text(tc))
    layer.x = max(8, document.width / 10)
    layer.y = max(8, document.height / 10)
    try Command.addLayer(layer).apply(to: &result)
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: "Paste Lorem Ipsum"))
  }
}
