import CoreGraphics
import CoreText
import Foundation
import PhotoCraftCore

// MARK: - Step 1030: Image > Analysis Engine

public enum ImageAnalysisEngine {
  /// Computes quantitative pixel & logical measurements over the active selection (or whole canvas).
  public static func measure(
    _ document: CraftDocument,
    scale: MeasurementScale,
    countMarkers: [CountMarker] = [],
    label: String? = nil
  ) throws -> MeasurementRecord {
    try document.validate()
    try scale.validate()
    // For paged/large documents or non-RGB native modes, stream directly through Phase2PagedEngine
    if document.width > Surface.maximumDensePixels / max(1, document.height)
       || document.layers.contains(where: { $0.nativeMode != nil })
       || document.depth == .f32 {
      return try Phase2PagedEngine.measureDocument(
        document, scale: scale, countMarkers: countMarkers, label: label)
    }
    let composite = try Renderer.composite(document)
    let bounds = document.selection ?? IntRect(x: 0, y: 0, width: document.width, height: document.height)
    let mask = document.selectionMask

    var areaPx = 0
    var perimeterPx = 0
    var minGray = 255.0
    var maxGray = 0.0
    var sumGray = 0.0

    let x0 = max(0, bounds.x)
    let y0 = max(0, bounds.y)
    let x1 = min(document.width, bounds.x + bounds.width)
    let y1 = min(document.height, bounds.y + bounds.height)

    func inside(_ x: Int, _ y: Int) -> Bool {
      guard x >= x0, x < x1, y >= y0, y < y1 else { return false }
      if let mask, !mask.isPaged {
        return mask.coverage(x: x, y: y) >= 0.5
      }
      return true
    }

    for y in y0..<y1 {
      for x in x0..<x1 {
        guard inside(x, y) else { continue }
        areaPx += 1
        if !inside(x - 1, y) || !inside(x + 1, y) || !inside(x, y - 1) || !inside(x, y + 1) {
          perimeterPx += 1
        }
        let p = composite.pixel(x: x, y: y)
        let gray = (0.2126 * Double(unit(p.r)) + 0.7152 * Double(unit(p.g)) + 0.0722 * Double(unit(p.b))) * 255.0
        minGray = min(minGray, gray)
        maxGray = max(maxGray, gray)
        sumGray += gray
      }
    }
    if areaPx == 0 { minGray = 0; maxGray = 0 }
    let meanGray = areaPx > 0 ? sumGray / Double(areaPx) : 0.0
    let upp = scale.unitsPerPixel
    let areaLogical = Double(areaPx) * upp * upp
    let perimeterLogical = Double(perimeterPx) * upp
    let widthLogical = Double(max(0, x1 - x0)) * upp
    let heightLogical = Double(max(0, y1 - y0)) * upp
    let integratedDensity = areaLogical * meanGray

    return MeasurementRecord(
      label: label ?? (document.selection != nil ? "Selection" : document.name),
      scaleUnits: scale.logicalUnits,
      scaleFactor: upp,
      areaPixels: areaPx,
      areaLogical: areaLogical,
      perimeterLogical: perimeterLogical,
      widthLogical: widthLogical,
      heightLogical: heightLogical,
      count: countMarkers.count,
      grayMin: minGray,
      grayMax: maxGray,
      grayMean: meanGray,
      integratedDensity: integratedDensity)
  }

  public enum ScaleMarkerPosition: String, Codable, CaseIterable, Sendable {
    case bottomLeft = "Bottom Left"
    case bottomRight = "Bottom Right"
    case topLeft = "Top Left"
    case topRight = "Top Right"
  }

  /// Creates a crisp Scale Marker bar + unit label overlay layer (`Image > Analysis > Place Scale Marker…`).
  public static func preparePlaceScaleMarker(
    _ document: CraftDocument,
    logicalLength: Double,
    scale: MeasurementScale,
    position: ScaleMarkerPosition = .bottomLeft,
    white: Bool = false
  ) throws -> Command {
    try document.validate()
    try scale.validate()
    guard logicalLength.isFinite, logicalLength > 0 else {
      throw CraftError.invalid("Scale marker length must be positive.")
    }
    let barWidth = max(4, min(document.width - 16, Int((logicalLength / scale.unitsPerPixel).rounded())))
    let barHeight = max(3, min(12, document.height / 80 + 3))
    let surfW = min(document.width, max(barWidth + 24, 96))
    let surfH = min(document.height, barHeight + 28)

    var rgba = [UInt8](repeating: 0, count: surfW * surfH * 4)
    let cs = CGColorSpaceCreateDeviceRGB()
    if let ctx = CGContext(
      data: &rgba, width: surfW, height: surfH, bitsPerComponent: 8, bytesPerRow: surfW * 4,
      space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    {
      let color = white ? CGColor(red: 1, green: 1, blue: 1, alpha: 1) : CGColor(red: 0, green: 0, blue: 0, alpha: 1)
      ctx.setFillColor(color)
      ctx.fill(CGRect(x: 8, y: 6, width: CGFloat(barWidth), height: CGFloat(barHeight)))
      let textStr = String(format: "%g %@", logicalLength, scale.logicalUnits)
      let font = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, 11, nil)
      let attr = CFAttributedStringCreate(nil, textStr as CFString, [
        kCTFontAttributeName: font,
        kCTForegroundColorAttributeName: color,
      ] as CFDictionary)!
      let line = CTLineCreateWithAttributedString(attr)
      ctx.textPosition = CGPoint(x: 8, y: CGFloat(barHeight + 10))
      CTLineDraw(line, ctx)
    }

    var surface = try Surface(width: surfW, height: surfH, depth: document.depth)
    for y in 0..<surfH {
      let srcY = surfH - 1 - y
      for x in 0..<surfW {
        let off = (srcY * surfW + x) * 4
        let a = Float(rgba[off + 3]) / 255.0
        if a > 0 {
          let r = min(1, Float(rgba[off]) / 255.0 / a)
          let g = min(1, Float(rgba[off + 1]) / 255.0 / a)
          let b = min(1, Float(rgba[off + 2]) / 255.0 / a)
          surface.setPixel(x: x, y: y, Pixel(r, g, b, a))
        }
      }
    }

    var layer = Layer(name: "Scale Marker (\(String(format: "%g", logicalLength)) \(scale.logicalUnits))", content: .raster(surface))
    let margin = 12
    switch position {
    case .bottomLeft:
      layer.x = margin; layer.y = max(0, document.height - surfH - margin)
    case .bottomRight:
      layer.x = max(0, document.width - surfW - margin); layer.y = max(0, document.height - surfH - margin)
    case .topLeft:
      layer.x = margin; layer.y = margin
    case .topRight:
      layer.x = max(0, document.width - surfW - margin); layer.y = margin
    }
    var result = document
    try Command.addLayer(layer).apply(to: &result)
    try result.validate()
    return .preparedAction(.init(source: document, result: result, title: "Place Scale Marker"))
  }
}

// MARK: - Step 1033: File > Generate > Image Assets Engine

public enum ImageAssetsGenerator {
  public struct AssetSpec: Equatable, Sendable {
    public var layerID: UUID
    public var filename: String
    public var format: ImageExportSettings.Format
    public var scaleFactor: Double
    public var quality: Int
  }

  /// Parses Photoshop Generator syntax from layer names: e.g. `icon.png`, `200% hero.jpg80`, `badge.gif`.
  public static func specs(in document: CraftDocument) -> [AssetSpec] {
    var result: [AssetSpec] = []
    for layer in document.layers where layer.visible {
      let parts = layer.name.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      for raw in parts {
        guard let spec = parsePart(raw, layerID: layer.id) else { continue }
        result.append(spec)
      }
    }
    return result
  }

  private static func parsePart(_ part: String, layerID: UUID) -> AssetSpec? {
    var working = part
    var scale = 1.0
    if let pctIdx = working.firstIndex(of: "%"),
       let pct = Double(working[..<pctIdx].trimmingCharacters(in: .whitespaces)),
       pct > 0 && pct <= 1000 {
      scale = pct / 100.0
      working = String(working[working.index(after: pctIdx)...]).trimmingCharacters(in: .whitespaces)
    }
    let lower = working.lowercased()
    var format: ImageExportSettings.Format?
    var quality = 85
    var filename = working

    if lower.hasSuffix(".png") || lower.hasSuffix(".png32") || lower.hasSuffix(".png24") || lower.hasSuffix(".png8") {
      format = .png
      if let dot = working.lastIndex(of: ".") {
        filename = String(working[..<dot]) + ".png"
      }
    } else if lower.hasSuffix(".gif") {
      format = .gif
    } else if let dot = lower.lastIndex(of: ".") {
      let ext = String(lower[lower.index(after: dot)...])
      if ext.hasPrefix("jpg") || ext.hasPrefix("jpeg") {
        format = .jpeg
        let digits = ext.drop(while: { !$0.isNumber })
        if let q = Int(digits), (1...100).contains(q) { quality = q }
        filename = String(working[..<dot]) + ".jpg"
      }
    }
    guard let resolvedFormat = format, !filename.isEmpty,
      !filename.contains("/"), !filename.contains("\\")
    else { return nil }
    return AssetSpec(layerID: layerID, filename: filename, format: resolvedFormat, scaleFactor: scale, quality: quality)
  }

  /// Generates all matching layer assets into `directory` and returns written file URLs.
  public static func generate(in document: CraftDocument, to directory: URL) throws -> [URL] {
    try document.validate()
    let items = specs(in: document)
    guard !items.isEmpty else { return [] }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var written: [URL] = []
    for item in items {
      var settings = ImageExportSettings()
      settings.target = .layers
      settings.ids = [item.layerID]
      settings.format = item.format
      settings.quality = item.quality
      settings.scales = [ImageExportSettings.Scale(item.scaleFactor, suffix: "")]
      let outputs = try ImageAssetExport.render(document, settings: settings)
      if let first = outputs.first {
        let dest = directory.appendingPathComponent(item.filename)
        try first.data.write(to: dest, options: .atomic)
        written.append(dest)
      }
    }
    return written
  }
}

// MARK: - Step 1033: Droplet Recipe & Notes Import/Export

public struct DropletRecipe: Codable, Equatable, Sendable {
  public var version: Int = 1
  public var actionName: String
  public var actionSet: String
  public var outputFormat: String
  public var jpegQuality: Int
  public var destinationFolder: String?

  public init(
    actionName: String, actionSet: String = "Default Actions",
    outputFormat: String = "png", jpegQuality: Int = 90, destinationFolder: String? = nil
  ) {
    self.actionName = actionName
    self.actionSet = actionSet
    self.outputFormat = outputFormat
    self.jpegQuality = jpegQuality
    self.destinationFolder = destinationFolder
  }

  public func encoded() throws -> Data {
    let enc = JSONEncoder()
    enc.outputFormatting = [.prettyPrinted, .sortedKeys]
    return try enc.encode(self)
  }
}

public enum DocumentNotesIO {
  /// Imports notes from either JSON (`[DocumentNote]`) or plain text (paragraphs separated by blank lines).
  public static func decodeNotes(from data: Data, defaultAuthor: String = NSUserName()) throws -> [DocumentNote] {
    if let decoded = try? JSONDecoder().decode([DocumentNote].self, from: data), !decoded.isEmpty {
      return decoded
    }
    guard let text = String(data: data, encoding: .utf8) else {
      throw CraftError.invalid("Unsupported notes file encoding.")
    }
    let blocks = text.components(separatedBy: "\n\n")
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
    guard !blocks.isEmpty else {
      throw CraftError.invalid("Notes file is empty.")
    }
    return blocks.enumerated().map { idx, body in
      DocumentNote(author: defaultAuthor, text: body, x: Double(24 + idx * 28), y: Double(24 + idx * 20))
    }
  }
}
