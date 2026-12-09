import CoreGraphics
import CoreText
import Foundation
import ImageIO
import PhotoCraftCore

// MARK: - 1. Type Mask Rasterizer (Horizontal & Vertical Type Mask Tool)

public enum TypeMaskRasterizer {
  /// Rasterizes crisp antialiased text glyphs into a document-sized `SelectionMask`
  /// and applies `mode` against `document`'s existing selection.
  public static func applyTypeMask(
    to document: CraftDocument,
    text: String,
    fontName: String,
    fontSize: Double,
    origin: PathPoint,
    orientation: TypeMaskOrientation = .horizontal,
    mode: SelectionMode = .replace,
    antiAlias: Bool = true
  ) throws -> CraftDocument {
    try document.validate()
    let trimmed = text.trimmingCharacters(in: .newlines)
    guard !trimmed.isEmpty else {
      throw CraftError.invalid("Enter text to create a Type Mask selection.")
    }
    let w = document.width
    let h = document.height
    var alphaBytes = [UInt8](repeating: 0, count: w * h)
    let cs = CGColorSpaceCreateDeviceGray()
    guard let ctx = CGContext(
      data: &alphaBytes, width: w, height: h,
      bitsPerComponent: 8, bytesPerRow: w,
      space: cs, bitmapInfo: CGImageAlphaInfo.none.rawValue)
    else {
      throw CraftError.invalid("Unable to allocate Type Mask raster context.")
    }
    ctx.setAllowsAntialiasing(antiAlias)
    ctx.setShouldAntialias(antiAlias)
    ctx.setFillColor(gray: 0, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

    let resolvedSize = max(4.0, min(4096.0, fontSize))
    let font = CTFontCreateWithName(fontName as CFString, CGFloat(resolvedSize), nil)
    let ascent = CTFontGetAscent(font)
    let descent = CTFontGetDescent(font)
    let lineStep = max(resolvedSize * 1.15, Double(ascent + descent) * 1.1)

    let white = CGColor(gray: 1, alpha: 1)
    let lines = trimmed.components(separatedBy: .newlines)

    if orientation == .horizontal {
      for (idx, lineText) in lines.enumerated() {
        let attr = CFAttributedStringCreate(nil, lineText as CFString, [
          kCTFontAttributeName: font,
          kCTForegroundColorAttributeName: white,
        ] as CFDictionary)!
        let ctLine = CTLineCreateWithAttributedString(attr)
        // CoreGraphics origin is bottom-left; document origin is top-left.
        let docBaselineY = origin.y + Double(ascent) + Double(idx) * lineStep
        let cgY = Double(h) - docBaselineY
        ctx.textPosition = CGPoint(x: origin.x, y: cgY)
        CTLineDraw(ctLine, ctx)
      }
    } else {
      // Vertical column-by-column stack (top-to-bottom per line, columns step right-to-left)
      let colStep = resolvedSize * 1.15
      for (colIdx, lineText) in lines.enumerated() {
        let colX = origin.x - Double(colIdx) * colStep
        for (rowIdx, ch) in lineText.enumerated() {
          let s = String(ch)
          let attr = CFAttributedStringCreate(nil, s as CFString, [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: white,
          ] as CFDictionary)!
          let ctLine = CTLineCreateWithAttributedString(attr)
          let docBaselineY = origin.y + Double(ascent) + Double(rowIdx) * lineStep
          let cgY = Double(h) - docBaselineY
          ctx.textPosition = CGPoint(x: colX, y: cgY)
          CTLineDraw(ctLine, ctx)
        }
      }
    }

    var surface = try Surface(width: w, height: h, depth: .u8, fill: .clear)
    for y in 0..<h {
      // Flip CG bottom-up row into document top-down row
      let srcRow = (h - 1 - y) * w
      for x in 0..<w {
        let v = alphaBytes[srcRow + x]
        if v > 0 {
          let a = Float(v) / 255.0
          surface.setPixel(x: x, y: y, Pixel(1, 1, 1, a))
        }
      }
    }

    let glyphMask = try SelectionMask(coverage: surface)
    return try TypeMaskSelectionCombiner.apply(mask: glyphMask, to: document, mode: mode)
  }
}

// MARK: - 1b. Imaging Convenience Bridges for Perspective Crop & History Brush

public enum Phase1DocumentImaging {
  /// Applies perspective crop using `Phase2ColorModeEngine` for native CMYK/Lab/Grayscale layers
  /// or `Renderer.composite(document)` for RGB (preserving RGB16 & unclamped linear RGB32 HDR).
  public static func applyPerspectiveCrop(
    to document: CraftDocument,
    quad: PerspectiveCropQuad,
    outputWidth: Int? = nil,
    outputHeight: Int? = nil,
    resolution: Double? = nil,
    resampling: Resampling = .bilinear
  ) throws -> CraftDocument {
    if document.layers.count == 1, let first = document.layers.first, let nm = first.nativeMode {
      let rectifiedNM = try Phase2ColorModeEngine.rectifyNativeMode(
        nm, quad: quad, outputWidth: outputWidth, outputHeight: outputHeight, resampling: resampling)
      let rgbSurf = try rectifiedNM.surface()
      var next = document
      next.width = rectifiedNM.width
      next.height = rectifiedNM.height
      if let resolution, resolution.isFinite, resolution >= 1 { next.resolution = resolution }
      var layer = Layer(name: first.name, content: .raster(rgbSurf))
      layer.nativeMode = rectifiedNM
      layer.background = first.background
      next.layers = [layer]
      next.activeLayerID = layer.id
      next.selection = nil
      next.selectionMask = nil
      next.guides = nil
      return next
    }
    let composite = try Renderer.composite(document)
    return try PerspectiveCropEngine.apply(
      to: document, composite: composite, quad: quad,
      outputWidth: outputWidth, outputHeight: outputHeight, resolution: resolution)
  }

  /// Paints a History Brush stroke across RGB8/RGB16/linear RGB32 OR native CMYK/Lab/Grayscale layers.
  public static func paintHistoryStroke(
    onto targetDocument: CraftDocument,
    layerID: UUID,
    sourceDocument: CraftDocument,
    points: [StrokePoint],
    brush: Brush,
    blendMode: BlendMode = .normal
  ) throws -> CraftDocument {
    if let layer = targetDocument.layers.first(where: { $0.id == layerID }),
       layer.nativeMode != nil,
       sourceDocument.layers.first(where: { $0.id == layerID })?.nativeMode != nil {
      return try Phase2ColorModeEngine.paintNativeModeHistoryStroke(
        onto: targetDocument, layerID: layerID, sourceDocument: sourceDocument,
        points: points, brush: brush)
    }
    let layer = targetDocument.layers.first(where: { $0.id == layerID })
    let srcSurface: Surface
    let inLayerCoords: Bool
    if let layer, case .raster(let destSurf) = layer.content,
       let srcLayer = sourceDocument.layers.first(where: { $0.id == layerID }),
       case .raster(let s) = srcLayer.content,
       s.width == destSurf.width, s.height == destSurf.height,
       srcLayer.x == layer.x, srcLayer.y == layer.y {
      srcSurface = s
      inLayerCoords = true
    } else {
      srcSurface = try Renderer.composite(sourceDocument)
      inLayerCoords = false
    }
    return try HistoryBrushEngine.paintHistoryStroke(
      onto: targetDocument, layerID: layerID,
      sourceSurface: srcSurface, sourceInLayerCoords: inLayerCoords,
      points: points, brush: brush, blendMode: blendMode)
  }

  /// Paints an Art History Brush stroke sampling from `Renderer.composite(sourceDocument)`.
  public static func paintArtHistoryStroke(
    onto targetDocument: CraftDocument,
    layerID: UUID,
    sourceDocument: CraftDocument,
    points: [StrokePoint],
    brush: Brush,
    options: ArtHistoryBrushOptions
  ) throws -> CraftDocument {
    let composite = try Renderer.composite(sourceDocument)
    return try HistoryBrushEngine.paintArtHistoryStroke(
      onto: targetDocument, layerID: layerID,
      sourceSurface: composite, points: points, brush: brush, options: options)
  }
}

// MARK: - 2. Match Font Engine (Type > Match Font…)

public struct FontMatchCandidate: Equatable, Identifiable, Sendable {
  public var id: String { fontName }
  public var fontName: String
  public var familyName: String
  public var score: Double      // 0...100
  public var category: String   // "Sans-Serif", "Serif", "Monospace", "Display / Script"

  public init(fontName: String, familyName: String, score: Double, category: String) {
    self.fontName = fontName
    self.familyName = familyName
    self.score = score
    self.category = category
  }
}

public enum FontMatcherEngine {
  /// Analyzes visual glyph contrast, stroke weight, and serif energy in `region` (or active selection)
  /// and ranks installed macOS fonts.
  public static func matchFonts(
    in document: CraftDocument,
    region: IntRect? = nil,
    availableFonts: [String],
    limit: Int = 12
  ) throws -> [FontMatchCandidate] {
    let composite = try Renderer.composite(document)
    let box = region ?? document.selection ?? IntRect(x: 0, y: 0, width: document.width, height: document.height)
    let x0 = max(0, box.x), y0 = max(0, box.y)
    let x1 = min(composite.width, box.x + box.width)
    let y1 = min(composite.height, box.y + box.height)
    guard x1 > x0, y1 > y0 else { return [] }

    // Estimate ink density & edge/serif energy
    var sumLum = 0.0
    var count = 0.0
    var horizEdges = 0.0
    var vertEdges = 0.0
    let step = max(1, min((x1 - x0) / 96, (y1 - y0) / 96))
    for y in stride(from: y0, to: y1, by: step) {
      for x in stride(from: x0, to: x1, by: step) {
        let p = composite.pixel(x: x, y: y)
        let l = 0.299 * Double(p.r) + 0.587 * Double(p.g) + 0.114 * Double(p.b)
        sumLum += l
        count += 1
        if x + step < x1 {
          let pr = composite.pixel(x: x + step, y: y)
          let lr = 0.299 * Double(pr.r) + 0.587 * Double(pr.g) + 0.114 * Double(pr.b)
          vertEdges += abs(l - lr)
        }
        if y + step < y1 {
          let pb = composite.pixel(x: x, y: y + step)
          let lb = 0.299 * Double(pb.r) + 0.587 * Double(pb.g) + 0.114 * Double(pb.b)
          horizEdges += abs(l - lb)
        }
      }
    }
    let avgLum = count > 0 ? sumLum / count : 0.5
    let serifRatio = vertEdges > 1e-6 ? horizEdges / vertEdges : 1.0
    let prefersSerif = serifRatio > 1.08
    let prefersBold = avgLum < 0.42 || avgLum > 0.72
    let prefersMono = Double(x1 - x0) / Double(max(1, y1 - y0)) > 4.5

    var candidates: [FontMatchCandidate] = []
    let uniqueFonts = Array(Set(availableFonts)).sorted()
    for name in uniqueFonts {
      let lower = name.lowercased()
      let isBold = lower.contains("bold") || lower.contains("heavy") || lower.contains("black") || lower.contains("semibold")
      let isItalic = lower.contains("italic") || lower.contains("oblique")
      let isMono = lower.contains("mono") || lower.contains("courier") || lower.contains("menlo") || lower.contains("consolas")
      let isSerif = lower.contains("times") || lower.contains("georgia") || lower.contains("baskerville")
        || lower.contains("garamond") || lower.contains("palatino") || lower.contains("didot") || lower.contains("serif")
      let isScript = lower.contains("script") || lower.contains("brush") || lower.contains("snell") || lower.contains("zapfino")
      let isCommonSans = lower.contains("helvetica") || lower.contains("avenir") || lower.contains("futura")
        || lower.contains("sfpro") || lower.contains("arial") || lower.contains("gill") || lower.contains("optima")

      var score = 55.0
      if prefersSerif && isSerif { score += 26 }
      else if !prefersSerif && isCommonSans { score += 26 }
      if prefersMono && isMono { score += 16 }
      if prefersBold == isBold { score += 10 }
      if !isItalic { score += 4 }
      if isScript { score -= 8 }

      let category: String = isMono ? "Monospace" : (isSerif ? "Serif" : (isScript ? "Display / Script" : "Sans-Serif"))
      let family = name.split(separator: "-").first.map(String.init) ?? name
      candidates.append(FontMatchCandidate(fontName: name, familyName: family, score: min(99.5, max(10, score)), category: category))
    }

    candidates.sort { lhs, rhs in
      if abs(lhs.score - rhs.score) > 0.01 { return lhs.score > rhs.score }
      return lhs.fontName < rhs.fontName
    }
    return Array(candidates.prefix(max(1, limit)))
  }
}

// MARK: - 3. PDF Presentation Exporter (File > Automate > PDF Presentation…)

public struct PDFPresentationOptions: Codable, Equatable, Sendable {
  public var multiPageDocument: Bool = true
  public var includeFilename: Bool = false
  public var backgroundColor: Pixel = .white
  public var marginPoints: Double = 24
  public var title: String = "Photato Presentation"
  public var presetName: String = "[High Quality Print]"

  public init(
    multiPageDocument: Bool = true,
    includeFilename: Bool = false,
    backgroundColor: Pixel = .white,
    marginPoints: Double = 24,
    title: String = "Photato Presentation",
    presetName: String = "[High Quality Print]"
  ) {
    self.multiPageDocument = multiPageDocument
    self.includeFilename = includeFilename
    self.backgroundColor = backgroundColor
    self.marginPoints = marginPoints
    self.title = title
    self.presetName = presetName
  }
}

public enum PDFPresentationExporter {
  /// Exports one or more `CraftDocument` instances into a real multi-page PDF at `outputURL`.
  public static func export(
    documents: [CraftDocument],
    to outputURL: URL,
    options: PDFPresentationOptions = PDFPresentationOptions()
  ) throws {
    guard !documents.isEmpty else {
      throw CraftError.invalid("Select at least one document for PDF Presentation.")
    }
    let metadata: [CFString: Any] = [
      kCGPDFContextTitle: options.title,
      kCGPDFContextCreator: "Photato (\(options.presetName))",
    ]
    var defaultBox = CGRect(x: 0, y: 0, width: 612, height: 792)
    guard let consumer = CGDataConsumer(url: outputURL as CFURL),
          let pdf = CGContext(consumer: consumer, mediaBox: &defaultBox, metadata as CFDictionary)
    else {
      throw CraftError.invalid("Unable to create PDF context at \(outputURL.path).")
    }

    for doc in documents {
      let composite = try Renderer.composite(doc)
      let cgImage = try cgImageFromSurface(composite)
      let margin = max(0, CGFloat(options.marginPoints))
      let labelHeight: CGFloat = options.includeFilename ? 22 : 0
      let pageW = CGFloat(doc.width) + margin * 2
      let pageH = CGFloat(doc.height) + margin * 2 + labelHeight
      var mediaBox = CGRect(x: 0, y: 0, width: pageW, height: pageH)
      pdf.beginPage(mediaBox: &mediaBox)

      let bg = options.backgroundColor
      pdf.setFillColor(red: CGFloat(unit(bg.r)), green: CGFloat(unit(bg.g)), blue: CGFloat(unit(bg.b)), alpha: 1)
      pdf.fill(mediaBox)

      let imgRect = CGRect(x: margin, y: margin + labelHeight, width: CGFloat(doc.width), height: CGFloat(doc.height))
      pdf.draw(cgImage, in: imgRect)

      if options.includeFilename {
        let font = CTFontCreateWithName("HelveticaNeue" as CFString, 11, nil)
        let isDarkBg = (0.299 * bg.r + 0.587 * bg.g + 0.114 * bg.b) < 0.5
        let fg = isDarkBg ? CGColor(gray: 0.95, alpha: 1) : CGColor(gray: 0.12, alpha: 1)
        let attr = CFAttributedStringCreate(nil, doc.name as CFString, [
          kCTFontAttributeName: font,
          kCTForegroundColorAttributeName: fg,
        ] as CFDictionary)!
        let line = CTLineCreateWithAttributedString(attr)
        pdf.textPosition = CGPoint(x: margin, y: margin * 0.5 + 4)
        CTLineDraw(line, pdf)
      }
      pdf.endPage()
    }
    pdf.closePDF()
  }

  /// Helper converting a `Surface` to a `CGImage`.
  public static func cgImageFromSurface(_ surface: Surface) throws -> CGImage {
    let w = surface.width, h = surface.height
    var rgba = [UInt8](repeating: 0, count: w * h * 4)
    for y in 0..<h {
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        let a = unit(p.a)
        let off = (y * w + x) * 4
        rgba[off] = UInt8((unit(p.r) * a * 255).rounded())
        rgba[off + 1] = UInt8((unit(p.g) * a * 255).rounded())
        rgba[off + 2] = UInt8((unit(p.b) * a * 255).rounded())
        rgba[off + 3] = UInt8((a * 255).rounded())
      }
    }
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let provider = CGDataProvider(data: Data(rgba) as CFData),
          let img = CGImage(
            width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
            space: cs, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    else {
      throw CraftError.invalid("Unable to convert surface to CGImage.")
    }
    return img
  }
}

// MARK: - 4. Slice Asset Exporter (Exports DocumentSlices to PNG/JPEG files)

public enum SliceAssetExporter {
  public static func exportSlices(
    from document: CraftDocument,
    slices: [DocumentSlice],
    to directory: URL
  ) throws -> [URL] {
    guard !slices.isEmpty else {
      throw CraftError.invalid("There are no slices to export.")
    }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let composite = try Renderer.composite(document)
    var written: [URL] = []
    for (idx, slice) in slices.enumerated() {
      let cropped = try SliceToolEngine.cropSurface(composite, to: slice)
      let cgImage = try PDFPresentationExporter.cgImageFromSurface(cropped)
      let safeName = slice.name
        .replacingOccurrences(of: "[^A-Za-z0-9._-]+", with: "_", options: .regularExpression)
        .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
      let base = safeName.isEmpty ? "slice_\(idx + 1)" : safeName
      let url = directory.appendingPathComponent("\(base).png")
      guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
        throw CraftError.invalid("Unable to write slice image \(url.lastPathComponent).")
      }
      CGImageDestinationAddImage(dest, cgImage, nil)
      guard CGImageDestinationFinalize(dest) else {
        throw CraftError.invalid("Failed to finalize slice PNG \(url.lastPathComponent).")
      }
      written.append(url)
    }
    return written
  }
}
