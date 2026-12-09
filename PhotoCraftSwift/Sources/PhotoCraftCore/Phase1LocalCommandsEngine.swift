import Foundation

// MARK: - 1. Layer > Copy CSS & Layer > Copy SVG Engine

public enum LayerExportMarkupEngine {
  /// Generates standards-compliant CSS rules describing `layer` inside `document`.
  public static func css(for layer: Layer, in document: CraftDocument) -> String {
    let safeClass = layer.name
      .replacingOccurrences(of: "[^A-Za-z0-9_-]+", with: "_", options: .regularExpression)
      .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    let selector = ".\(safeClass.isEmpty ? "layer" : safeClass)"
    var rules: [String] = []
    rules.append("position: absolute;")
    rules.append("left: \(layer.x)px;")
    rules.append("top: \(layer.y)px;")

    switch layer.content {
    case .raster(let s):
      rules.append("width: \(s.width)px;")
      rules.append("height: \(s.height)px;")
    case .fill(let color):
      rules.append("width: \(document.width)px;")
      rules.append("height: \(document.height)px;")
      rules.append("background-color: \(cssColor(color));")
    case .gradientFill(let g):
      rules.append("width: \(document.width)px;")
      rules.append("height: \(document.height)px;")
      let stops = g.gradient.colors.map {
        let px = $0.color.resolved(foreground: .black, background: .white)
        return "\(cssColor(px)) \(Int(($0.position * 100).rounded()))%"
      }.joined(separator: ", ")
      let angle = Int((90 - g.placement.angle).rounded())
      rules.append("background-image: linear-gradient(\(angle)deg, \(stops));")
    case .patternFill:
      rules.append("width: \(document.width)px;")
      rules.append("height: \(document.height)px;")
      rules.append("background-repeat: repeat;")
    case .shape(let shape):
      rules.append("width: \(shape.width)px;")
      rules.append("height: \(shape.height)px;")
      rules.append("background-color: \(cssColor(shape.color));")
      if shape.kind == .ellipse {
        rules.append("border-radius: 50%;")
      } else if let corner = shape.definition?.components.first?.geometry.cornerRadius, corner > 0 {
        rules.append("border-radius: \(formatNumber(corner))px;")
      }
      if let stroke = shape.definition?.stroke, stroke.paint.kind == .solid, stroke.width > 0 {
        rules.append("border: \(formatNumber(stroke.width))px solid \(cssColor(stroke.paint.color));")
      }
    case .text(let tc):
      if let w = tc.layoutWidth { rules.append("width: \(w)px;") }
      if let h = tc.layoutHeight { rules.append("height: \(h)px;") }
      rules.append("font-family: \"\(tc.fontName)\", sans-serif;")
      rules.append("font-size: \(formatNumber(tc.size))px;")
      rules.append("color: \(cssColor(tc.color));")
      if let typo = tc.typography {
        if typo.defaultStyle.leading > 0 {
          rules.append("line-height: \(formatNumber(typo.defaultStyle.leading))px;")
        }
        if typo.defaultStyle.tracking != 0 {
          rules.append("letter-spacing: \(formatNumber(typo.defaultStyle.tracking / 1000.0))em;")
        }
      }
    case .adjustment, .group:
      rules.append("width: \(document.width)px;")
      rules.append("height: \(document.height)px;")
    }

    if layer.opacity < 0.999 {
      rules.append("opacity: \(String(format: "%.3f", layer.opacity));")
    }
    if layer.blendMode != .normal {
      rules.append("mix-blend-mode: \(cssBlendMode(layer.blendMode));")
    }
    if let shadow = layer.style?.effects.first(where: { $0.kind == .dropShadow && $0.enabled }), layer.style?.enabled == true {
      let rad = shadow.angle * .pi / 180.0
      let ox = Int((cos(rad) * shadow.distance).rounded())
      let oy = Int((sin(rad) * shadow.distance).rounded())
      let blur = Int(shadow.size.rounded())
      let col = Pixel(shadow.color.r, shadow.color.g, shadow.color.b, shadow.opacity)
      rules.append("box-shadow: \(ox)px \(oy)px \(blur)px \(cssColor(col));")
    }

    let body = rules.map { "  \($0)" }.joined(separator: "\n")
    return "\(selector) {\n\(body)\n}"
  }

  /// Generates standalone SVG markup for `layer` inside `document`.
  public static func svg(for layer: Layer, in document: CraftDocument) -> String {
    let w = document.width
    let h = document.height
    let opAttr = layer.opacity < 0.999 ? " opacity=\"\(String(format: "%.3f", layer.opacity))\"" : ""
    var element: String

    switch layer.content {
    case .shape(let shape):
      let fill = svgHex(shape.color)
      if let def = shape.definition, let builtPath = try? def.path(), !builtPath.components.isEmpty {
        let d = svgPathData(builtPath, offsetX: Double(layer.x), offsetY: Double(layer.y))
        var strokeAttr = ""
        if def.stroke.paint.kind == .solid, def.stroke.width > 0 {
          strokeAttr = " stroke=\"\(svgHex(def.stroke.paint.color))\" stroke-width=\"\(formatNumber(def.stroke.width))\""
        }
        element = "  <path id=\"\(xmlEscape(layer.name))\" d=\"\(d)\" fill=\"\(fill)\"\(strokeAttr)\(opAttr) />"
      } else if shape.kind == .ellipse {
        let cx = Double(layer.x) + Double(shape.width) * 0.5
        let cy = Double(layer.y) + Double(shape.height) * 0.5
        let rx = Double(shape.width) * 0.5
        let ry = Double(shape.height) * 0.5
        element = "  <ellipse id=\"\(xmlEscape(layer.name))\" cx=\"\(formatNumber(cx))\" cy=\"\(formatNumber(cy))\" rx=\"\(formatNumber(rx))\" ry=\"\(formatNumber(ry))\" fill=\"\(fill)\"\(opAttr) />"
      } else {
        element = "  <rect id=\"\(xmlEscape(layer.name))\" x=\"\(layer.x)\" y=\"\(layer.y)\" width=\"\(shape.width)\" height=\"\(shape.height)\" fill=\"\(fill)\"\(opAttr) />"
      }
    case .text(let tc):
      let escaped = xmlEscape(tc.text)
      element = "  <text id=\"\(xmlEscape(layer.name))\" x=\"\(layer.x)\" y=\"\(Double(layer.y) + tc.size)\" font-family=\"\(xmlEscape(tc.fontName))\" font-size=\"\(formatNumber(tc.size))\" fill=\"\(svgHex(tc.color))\"\(opAttr)>\(escaped)</text>"
    case .fill(let color):
      element = "  <rect id=\"\(xmlEscape(layer.name))\" x=\"0\" y=\"0\" width=\"\(w)\" height=\"\(h)\" fill=\"\(svgHex(color))\"\(opAttr) />"
    case .gradientFill(let g):
      let stops = g.gradient.colors.map { stop in
        let px = stop.color.resolved(foreground: .black, background: .white)
        return "      <stop offset=\"\(Int((stop.position * 100).rounded()))%\" stop-color=\"\(svgHex(px))\" stop-opacity=\"\(String(format: "%.3f", px.a))\" />"
      }.joined(separator: "\n")
      element = """
        <defs>
          <linearGradient id="grad_\(layer.id.uuidString.prefix(8))">
      \(stops)
          </linearGradient>
        </defs>
        <rect id="\(xmlEscape(layer.name))" x="0" y="0" width="\(w)" height="\(h)" fill="url(#grad_\(layer.id.uuidString.prefix(8)))"\(opAttr) />
      """
    case .raster(let s):
      element = "  <rect id=\"\(xmlEscape(layer.name))\" x=\"\(layer.x)\" y=\"\(layer.y)\" width=\"\(s.width)\" height=\"\(s.height)\" fill=\"none\" data-photato-raster=\"\(s.width)x\(s.height)\"\(opAttr) />"
    case .patternFill, .adjustment, .group:
      element = "  <g id=\"\(xmlEscape(layer.name))\"\(opAttr) />"
    }

    return """
    <svg xmlns="http://www.w3.org/2000/svg" width="\(w)" height="\(h)" viewBox="0 0 \(w) \(h)">
    \(element)
    </svg>
    """
  }

  private static func svgPathData(_ path: VectorPath, offsetX: Double, offsetY: Double) -> String {
    var parts: [String] = []
    for comp in path.components where !comp.knots.isEmpty {
      let k0 = comp.knots[0]
      parts.append("M \(formatNumber(k0.anchor.x + offsetX)) \(formatNumber(k0.anchor.y + offsetY))")
      let count = comp.knots.count
      let segs = comp.closed ? count : (count - 1)
      for i in 0..<segs {
        let a = comp.knots[i]
        let b = comp.knots[(i + 1) % count]
        let c1 = a.outgoing
        let c2 = b.incoming
        if c1 == a.anchor && c2 == b.anchor {
          parts.append("L \(formatNumber(b.anchor.x + offsetX)) \(formatNumber(b.anchor.y + offsetY))")
        } else {
          parts.append("C \(formatNumber(c1.x + offsetX)) \(formatNumber(c1.y + offsetY)), \(formatNumber(c2.x + offsetX)) \(formatNumber(c2.y + offsetY)), \(formatNumber(b.anchor.x + offsetX)) \(formatNumber(b.anchor.y + offsetY))")
        }
      }
      if comp.closed { parts.append("Z") }
    }
    return parts.joined(separator: " ")
  }

  private static func cssColor(_ p: Pixel) -> String {
    let r = Int((unit(p.r) * 255).rounded())
    let g = Int((unit(p.g) * 255).rounded())
    let b = Int((unit(p.b) * 255).rounded())
    if p.a >= 0.999 { return "rgb(\(r), \(g), \(b))" }
    return String(format: "rgba(%d, %d, %d, %.3f)", r, g, b, unit(p.a))
  }

  private static func svgHex(_ p: Pixel) -> String {
    let r = Int((unit(p.r) * 255).rounded())
    let g = Int((unit(p.g) * 255).rounded())
    let b = Int((unit(p.b) * 255).rounded())
    return String(format: "#%02X%02X%02X", r, g, b)
  }

  private static func cssBlendMode(_ mode: BlendMode) -> String {
    mode.rawValue.lowercased().replacingOccurrences(of: " ", with: "-")
  }

  private static func formatNumber(_ v: Double) -> String {
    abs(v - v.rounded()) < 1e-4 ? "\(Int(v.rounded()))" : String(format: "%.2f", v)
  }

  private static func xmlEscape(_ s: String) -> String {
    s.replacingOccurrences(of: "&", with: "&amp;")
     .replacingOccurrences(of: "<", with: "&lt;")
     .replacingOccurrences(of: ">", with: "&gt;")
     .replacingOccurrences(of: "\"", with: "&quot;")
  }
}

// MARK: - 2. Extended OpenType, Dynamic Text & Language Options

/// The 7 additional OpenType features from Type > OpenType.
public enum ExtendedOpenTypeFeature: String, Codable, CaseIterable, Sendable {
  case justificationAlternates = "Justification Alternates"
  case japanese78 = "Japanese 78"
  case japaneseExpert = "Japanese Expert"
  case japaneseTraditional = "Japanese Traditional"
  case proportionalMetrics = "Proportional Metrics"
  case kana = "Kana"
  case romanItalics = "Roman Italics"

  public var tag: String {
    switch self {
    case .justificationAlternates: "jalt"
    case .japanese78: "jp78"
    case .japaneseExpert: "expt"
    case .japaneseTraditional: "trad"
    case .proportionalMetrics: "palt"
    case .kana: "hkna"
    case .romanItalics: "ital"
    }
  }
}

/// Type > Convert to Dynamic Text presets.
public enum DynamicTextShape: String, Codable, CaseIterable, Sendable {
  case block = "Block"
  case circle = "Circle"
  case arch = "Arch"
  case bow = "Bow"
}

/// Type > Language Options digit numeral transformations.
public enum TypeDigitStyle: String, Codable, CaseIterable, Sendable {
  case defaultDigits = "Default"
  case ltrArabic = "LTR Arabic Digits - 123%"
  case rtlArabic = "RTL Arabic Digits - %123"
  case hindi = "Hindi Digits"
  case farsi = "Farsi Digits"

  /// Transforms ASCII 0-9 numerals according to the selected script/direction.
  public func apply(to text: String) -> String {
    switch self {
    case .defaultDigits, .ltrArabic:
      return text
    case .rtlArabic:
      return "\u{202B}\(text)\u{202C}"
    case .hindi:
      // Eastern Arabic-Indic digits (called "Hindi Digits" in Adobe Middle Eastern layout)
      let map: [Character: Character] = [
        "0": "٠", "1": "١", "2": "٢", "3": "٣", "4": "٤",
        "5": "٥", "6": "٦", "7": "٧", "8": "٨", "9": "٩",
      ]
      return String(text.map { map[$0] ?? $0 })
    case .farsi:
      let map: [Character: Character] = [
        "0": "۰", "1": "۱", "2": "۲", "3": "۳", "4": "۴",
        "5": "۵", "6": "۶", "7": "۷", "8": "۸", "9": "۹",
      ]
      return String(text.map { map[$0] ?? $0 })
    }
  }
}

/// Type > Language Options character direction settings.
public enum TypeCharacterDirection: String, Codable, CaseIterable, Sendable {
  case `default` = "Default Direction"
  case leftToRight = "Left-to-Right Character Direction"
  case rightToLeft = "Right-to-Left Character Direction"
}

/// Type > Language Options vertical/CJK/Middle-Eastern toggles.
public struct TypeLanguageOptionsState: Codable, Equatable, Sendable {
  public var standardVerticalRomanAlignment = false
  public var tateChuYoko = false
  public var topToTopLeading = false
  public var bottomToBottomLeading = false
  public var kashidas = false
  public var digitStyle: TypeDigitStyle = .defaultDigits
  public var characterDirection: TypeCharacterDirection = .default

  public init() {}
}

public enum TypeExtendedEngine {
  /// Toggles an OpenType 4-char tag on the active text layer's typography `fontOptions`.
  public static func toggleOpenTypeTag(
    in document: CraftDocument,
    layerID: UUID,
    tag: String
  ) throws -> CraftDocument {
    guard let idx = document.layers.firstIndex(where: { $0.id == layerID }),
          case .text(var tc) = document.layers[idx].content
    else {
      throw CraftError.invalid("Select a type layer to toggle OpenType features.")
    }
    var typo = tc.typography ?? TextTypography()
    var opts = typo.defaultStyle.fontOptions ?? TypeFontOptions()
    if let existingIdx = opts.features.firstIndex(where: { $0.tag == tag }) {
      opts.features.remove(at: existingIdx)
    } else {
      opts.features.append(TypeFontFeature(tag, 1))
    }
    typo.defaultStyle.fontOptions = opts.isEmpty ? nil : opts
    tc.typography = typo
    var next = document
    next.layers[idx].content = .text(tc)
    return next
  }

  /// Applies a Dynamic Text shape preset (`Block`, `Circle`, `Arch`, `Bow`) onto the active Type layer.
  public static func applyDynamicText(
    in document: CraftDocument,
    layerID: UUID,
    shape: DynamicTextShape
  ) throws -> CraftDocument {
    guard let idx = document.layers.firstIndex(where: { $0.id == layerID }),
          case .text(var tc) = document.layers[idx].content
    else {
      throw CraftError.invalid("Select a type layer to convert to Dynamic Text.")
    }
    var next = document
    var typo = tc.typography ?? TextTypography()
    var geo = typo.geometry ?? TextGeometry()
    geo.warp = TypeWarp()
    switch shape {
    case .block:
      geo.mode = .block
      geo.width = max(Double(tc.layoutWidth ?? Int(tc.size * 8)), 120)
      geo.height = max(Double(tc.layoutHeight ?? Int(tc.size * 3)), 60)
    case .circle:
      geo.mode = .circle
    case .arch:
      geo.mode = .arch
    case .bow:
      geo.mode = .bow
    }
    typo.geometry = geo
    tc.typography = typo
    next.layers[idx].content = .text(tc)
    return next
  }

  /// Applies digit style transformation to the active text layer.
  public static func applyDigitStyle(
    in document: CraftDocument,
    layerID: UUID,
    style: TypeDigitStyle
  ) throws -> CraftDocument {
    guard let idx = document.layers.firstIndex(where: { $0.id == layerID }),
          case .text(var tc) = document.layers[idx].content
    else {
      throw CraftError.invalid("Select a type layer to apply numeral style.")
    }
    tc.text = style.apply(to: tc.text)
    if var typo = tc.typography, !typo.runs.isEmpty {
      typo.runs = []
      tc.typography = typo
    }
    var next = document
    next.layers[idx].content = .text(tc)
    return next
  }
}

// MARK: - 3. Local AI Denoise, AI Sharpen & Neural Filters Engine

public struct AIDenoiseSettings: Codable, Equatable, Sendable {
  public var strength: Double = 0.5          // 0...1
  public var preserveDetails: Double = 0.6   // 0...1
  public var colorNoiseReduction: Double = 0.4 // 0...1
  public var radius: Int = 2                 // 1...5

  public init(strength: Double = 0.5, preserveDetails: Double = 0.6, colorNoiseReduction: Double = 0.4, radius: Int = 2) {
    self.strength = strength
    self.preserveDetails = preserveDetails
    self.colorNoiseReduction = colorNoiseReduction
    self.radius = radius
  }

  public func validate() throws {
    guard strength.isFinite, (0...1).contains(strength),
          preserveDetails.isFinite, (0...1).contains(preserveDetails),
          colorNoiseReduction.isFinite, (0...1).contains(colorNoiseReduction),
          (1...5).contains(radius)
    else {
      throw CraftError.invalid("AI Denoise parameters are out of range.")
    }
  }
}

public struct AISharpenSettings: Codable, Equatable, Sendable {
  public var amount: Double = 0.65           // 0...2
  public var radius: Double = 1.2            // 0.3...4.0
  public var suppressNoise: Double = 0.25    // 0...1
  public var iterations: Int = 3             // 1...6

  public init(amount: Double = 0.65, radius: Double = 1.2, suppressNoise: Double = 0.25, iterations: Int = 3) {
    self.amount = amount
    self.radius = radius
    self.suppressNoise = suppressNoise
    self.iterations = iterations
  }

  public func validate() throws {
    guard amount.isFinite, (0...2).contains(amount),
          radius.isFinite, (0.3...4.0).contains(radius),
          suppressNoise.isFinite, (0...1).contains(suppressNoise),
          (1...6).contains(iterations)
    else {
      throw CraftError.invalid("AI Sharpen parameters are out of range.")
    }
  }
}

public enum NeuralFilterKind: String, Codable, CaseIterable, Identifiable, Sendable {
  case skinSmoothing = "Skin Smoothing"
  case colorize = "Colorize"
  case superZoom = "Super Zoom (2×)"
  case styleTransfer = "Style Transfer"
  case depthBlur = "Depth Blur"
  case jpegArtifactsRemoval = "JPEG Artifacts Removal"

  public var id: String { rawValue }
}

public struct NeuralFilterSettings: Codable, Equatable, Sendable {
  public var kind: NeuralFilterKind = .skinSmoothing
  public var strength: Double = 0.6   // 0...1
  public var smoothness: Double = 0.5 // 0...1
  public var warmth: Double = 0.15    // -1...1

  public init(kind: NeuralFilterKind = .skinSmoothing, strength: Double = 0.6, smoothness: Double = 0.5, warmth: Double = 0.15) {
    self.kind = kind
    self.strength = strength
    self.smoothness = smoothness
    self.warmth = warmth
  }

  public func validate() throws {
    guard strength.isFinite, (0...1).contains(strength),
          smoothness.isFinite, (0...1).contains(smoothness),
          warmth.isFinite, (-1...1).contains(warmth)
    else {
      throw CraftError.invalid("Neural Filter parameters are out of range.")
    }
  }
}

public enum LocalAIFilterEngine {
  /// Edge-preserving bilateral luma/chroma noise reduction.
  /// Preserves `colorEncoding` (unclamped linear RGB32 HDR) and supports paged/sparse tiles.
  public static func applyAIDenoise(_ surface: Surface, settings: AIDenoiseSettings) throws -> Surface {
    try settings.validate()
    guard settings.strength > 0.001 || settings.colorNoiseReduction > 0.001 else { return surface }
    let linearHDR = surface.depth == .f32 && surface.colorEncoding == .linearRGB
    let w = surface.width, h = surface.height
    var out = surface
    let r = settings.radius
    let sigmaS = max(0.8, Double(r) * 0.85)
    let sigmaLuma = max(0.02, (1.0 - settings.preserveDetails * 0.8) * 0.25 * max(0.15, settings.strength))
    let sigmaChroma = max(0.04, 0.35 * max(0.15, settings.colorNoiseReduction))
    let inv2S = 1.0 / (2.0 * sigmaS * sigmaS)
    let inv2L = 1.0 / (2.0 * sigmaLuma * sigmaLuma)
    let inv2C = 1.0 / (2.0 * sigmaChroma * sigmaChroma)

    func readPx(_ x: Int, _ y: Int) -> Pixel {
      linearHDR ? surface.linearPixel(x: x, y: y) : surface.pixel(x: x, y: y)
    }
    func toneGuide(_ v: Double) -> Double {
      linearHDR ? (v / (1.0 + abs(v))) : v
    }

    let windows: [IntRect]
    if surface.isPagedSurface {
      let side = Surface.tileSide
      let cols = max(1, (w + side - 1) / side)
      windows = surface.storedTileKeys.map { key in
        let x0 = (key % cols) * side, y0 = (key / cols) * side
        return IntRect(x: x0, y: y0, width: min(side, w - x0), height: min(side, h - y0))
      }
    } else {
      windows = [IntRect(x: 0, y: 0, width: w, height: h)]
    }

    for window in windows {
      try Task.checkCancellation()
      for y in window.y..<(window.y + window.height) {
        for x in window.x..<(window.x + window.width) {
          let c = readPx(x, y)
          let cY = 0.299 * Double(c.r) + 0.587 * Double(c.g) + 0.114 * Double(c.b)
          let cCb = Double(c.b) - cY
          let cCr = Double(c.r) - cY
          let gCY = toneGuide(cY), gCCb = toneGuide(cCb), gCCr = toneGuide(cCr)

          var sumY = 0.0, wY = 0.0
          var sumCb = 0.0, sumCr = 0.0, wC = 0.0
          for dy in -r...r {
            let sy = max(0, min(h - 1, y + dy))
            for dx in -r...r {
              let sx = max(0, min(w - 1, x + dx))
              let p = readPx(sx, sy)
              let pY = 0.299 * Double(p.r) + 0.587 * Double(p.g) + 0.114 * Double(p.b)
              let pCb = Double(p.b) - pY
              let pCr = Double(p.r) - pY

              let spatial = exp(-Double(dx * dx + dy * dy) * inv2S)
              let dY = toneGuide(pY) - gCY
              let wl = spatial * exp(-(dY * dY) * inv2L)
              sumY += pY * wl
              wY += wl

              let dCb = toneGuide(pCb) - gCCb
              let dCr = toneGuide(pCr) - gCCr
              let wc = spatial * exp(-(dCb * dCb + dCr * dCr) * inv2C)
              sumCb += pCb * wc
              sumCr += pCr * wc
              wC += wc
            }
          }
          let filtY = wY > 0 ? sumY / wY : cY
          let filtCb = wC > 0 ? sumCb / wC : cCb
          let filtCr = wC > 0 ? sumCr / wC : cCr

          let outY = cY + (filtY - cY) * settings.strength
          let outCb = cCb + (filtCb - cCb) * settings.colorNoiseReduction
          let outCr = cCr + (filtCr - cCr) * settings.colorNoiseReduction

          let rRaw = outY + outCr
          let bRaw = outY + outCb
          let gRaw = (outY - 0.299 * rRaw - 0.114 * bRaw) / 0.587
          let rr = Float(linearHDR ? rRaw : max(0, min(1, rRaw)))
          let gg = Float(linearHDR ? gRaw : max(0, min(1, gRaw)))
          let bb = Float(linearHDR ? bRaw : max(0, min(1, bRaw)))
          if linearHDR { out.setLinearPixel(x: x, y: y, Pixel(rr, gg, bb, c.a)) }
          else { out.setPixel(x: x, y: y, Pixel(rr, gg, bb, c.a)) }
        }
      }
    }
    return out
  }

  /// Halo-suppressed iterative adaptive deconvolution sharpening.
  /// Preserves `colorEncoding` (unclamped linear RGB32 HDR) and supports paged/sparse tiles.
  public static func applyAISharpen(_ surface: Surface, settings: AISharpenSettings) throws -> Surface {
    try settings.validate()
    guard settings.amount > 0.001 else { return surface }
    let linearHDR = surface.depth == .f32 && surface.colorEncoding == .linearRGB
    let w = surface.width, h = surface.height
    var current = surface
    let rad = max(1, Int(settings.radius.rounded()))
    let stepGain = Float(settings.amount / Double(settings.iterations)) * 0.6
    let noiseGate = Float(settings.suppressNoise * 0.08)

    let windows: [IntRect]
    if surface.isPagedSurface {
      let side = Surface.tileSide
      let cols = max(1, (w + side - 1) / side)
      windows = surface.storedTileKeys.map { key in
        let x0 = (key % cols) * side, y0 = (key / cols) * side
        return IntRect(x: x0, y: y0, width: min(side, w - x0), height: min(side, h - y0))
      }
    } else {
      windows = [IntRect(x: 0, y: 0, width: w, height: h)]
    }

    for _ in 0..<settings.iterations {
      var next = current
      for window in windows {
        try Task.checkCancellation()
        for y in window.y..<(window.y + window.height) {
          for x in window.x..<(window.x + window.width) {
            let c = linearHDR ? current.linearPixel(x: x, y: y) : current.pixel(x: x, y: y)
            var br: Float = 0, bg: Float = 0, bb: Float = 0, wSum: Float = 0
            for dy in -rad...rad {
              let sy = max(0, min(h - 1, y + dy))
              for dx in -rad...rad {
                let sx = max(0, min(w - 1, x + dx))
                let wt = Float(exp(-Double(dx * dx + dy * dy) / max(0.5, 2.0 * settings.radius * settings.radius)))
                let p = linearHDR ? current.linearPixel(x: sx, y: sy) : current.pixel(x: sx, y: sy)
                br += p.r * wt; bg += p.g * wt; bb += p.b * wt; wSum += wt
              }
            }
            let mr = br / wSum, mg = bg / wSum, mb = bb / wSum
            func detail(_ v: Float, _ m: Float) -> Float {
              let d = v - m
              let scale = linearHDR ? max(1.0, abs(m)) : 1.0
              if abs(d) < noiseGate * scale { return 0 }
              return max(-0.25 * scale, min(0.25 * scale, d))
            }
            let rOut = c.r + detail(c.r, mr) * stepGain
            let gOut = c.g + detail(c.g, mg) * stepGain
            let bOut = c.b + detail(c.b, mb) * stepGain
            if linearHDR {
              next.setLinearPixel(x: x, y: y, Pixel(rOut, gOut, bOut, c.a))
            } else {
              next.setPixel(x: x, y: y, Pixel(max(0, min(1, rOut)), max(0, min(1, gOut)), max(0, min(1, bOut)), c.a))
            }
          }
        }
      }
      current = next
    }
    return current
  }

  /// Local Neural Filters processing across all 6 studio modes.
  public static func applyNeuralFilter(_ surface: Surface, settings: NeuralFilterSettings) throws -> Surface {
    try settings.validate()
    switch settings.kind {
    case .skinSmoothing:
      let denoised = try applyAIDenoise(surface, settings: AIDenoiseSettings(
        strength: settings.strength * 0.85,
        preserveDetails: max(0.15, 1.0 - settings.smoothness * 0.7),
        colorNoiseReduction: settings.smoothness * 0.6,
        radius: 2))
      // Blend predominantly on skin-tone hues while preserving non-skin detail
      var out = surface
      for y in 0..<surface.height {
        for x in 0..<surface.width {
          let orig = surface.pixel(x: x, y: y)
          let sm = denoised.pixel(x: x, y: y)
          let skinLikelihood: Float = (orig.r > orig.g && orig.g > orig.b && orig.r > 0.25) ? 1.0 : 0.25
          let mix = Float(settings.strength) * skinLikelihood
          out.setPixel(x: x, y: y, Pixel(
            orig.r + (sm.r - orig.r) * mix,
            orig.g + (sm.g - orig.g) * mix,
            orig.b + (sm.b - orig.b) * mix,
            orig.a))
        }
      }
      return out
    case .colorize:
      var out = try Surface(width: surface.width, height: surface.height, depth: surface.depth, fill: .clear)
      let s = Float(settings.strength)
      let warm = Float(settings.warmth)
      for y in 0..<surface.height {
        for x in 0..<surface.width {
          let p = surface.pixel(x: x, y: y)
          let lum = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b
          // Natural photographic tint curve: warm highlights, cool shadows
          let rTarget = max(0, min(1, lum * (1.08 + warm * 0.18)))
          let gTarget = max(0, min(1, lum * (1.02 + warm * 0.05)))
          let bTarget = max(0, min(1, lum * (0.90 - warm * 0.14) + (1 - lum) * 0.08))
          out.setPixel(x: x, y: y, Pixel(
            p.r + (rTarget - p.r) * s,
            p.g + (gTarget - p.g) * s,
            p.b + (bTarget - p.b) * s,
            p.a))
        }
      }
      return out
    case .superZoom:
      // 2x bilinear upscale + edge-adaptive AI sharpen
      let outW = min(8192, surface.width * 2)
      let outH = min(8192, surface.height * 2)
      let quad = PerspectiveCropQuad.fromRect(IntRect(x: 0, y: 0, width: surface.width, height: surface.height))
      let up = try PerspectiveCropEngine.rectifySurface(surface, quad: quad, outputWidth: outW, outputHeight: outH)
      return try applyAISharpen(up, settings: AISharpenSettings(amount: 0.4 + settings.strength * 0.5, radius: 1.0, suppressNoise: 0.2, iterations: 2))
    case .styleTransfer:
      // Painterly posterized bilateral stylization
      let smooth = try applyAIDenoise(surface, settings: AIDenoiseSettings(strength: 0.9, preserveDetails: 0.35, colorNoiseReduction: 0.9, radius: 2))
      var out = try Surface(width: surface.width, height: surface.height, depth: surface.depth, fill: .clear)
      let levels = max(3.0, 12.0 - settings.smoothness * 7.0)
      let mix = Float(settings.strength)
      for y in 0..<surface.height {
        for x in 0..<surface.width {
          let orig = surface.pixel(x: x, y: y)
          let p = smooth.pixel(x: x, y: y)
          let qr = Float((Double(p.r) * levels).rounded() / levels)
          let qg = Float((Double(p.g) * levels).rounded() / levels)
          let qb = Float((Double(p.b) * levels).rounded() / levels)
          out.setPixel(x: x, y: y, Pixel(
            orig.r + (qr - orig.r) * mix,
            orig.g + (qg - orig.g) * mix,
            orig.b + (qb - orig.b) * mix,
            orig.a))
        }
      }
      return out
    case .depthBlur:
      // Center-focused radial shallow-depth bokeh blur
      let w = surface.width, h = surface.height
      let blurred = try applyAIDenoise(surface, settings: AIDenoiseSettings(strength: 1.0, preserveDetails: 0.05, colorNoiseReduction: 0.8, radius: 3))
      var out = try Surface(width: w, height: h, depth: surface.depth, fill: .clear)
      let cx = Double(w) * 0.5, cy = Double(h) * 0.5
      let maxD = max(1.0, hypot(cx, cy))
      for y in 0..<h {
        for x in 0..<w {
          let d = hypot(Double(x) - cx, Double(y) - cy) / maxD
          let blurFactor = Float(min(1.0, max(0.0, (d - 0.25) / 0.65) * settings.strength))
          let a = surface.pixel(x: x, y: y)
          let b = blurred.pixel(x: x, y: y)
          out.setPixel(x: x, y: y, Pixel(
            a.r + (b.r - a.r) * blurFactor,
            a.g + (b.g - a.g) * blurFactor,
            a.b + (b.b - a.b) * blurFactor,
            a.a))
        }
      }
      return out
    case .jpegArtifactsRemoval:
      return try applyAIDenoise(surface, settings: AIDenoiseSettings(
        strength: settings.strength * 0.75,
        preserveDetails: 0.7,
        colorNoiseReduction: max(0.65, settings.strength),
        radius: 2))
    }
  }
}

// MARK: - 4. DICOM File Parser (File > Scripts > Load Multiple DICOM Files…)

public struct DICOMImage: Equatable, Sendable {
  public var width: Int
  public var height: Int
  public var samplesPerPixel: Int
  public var bitsAllocated: Int
  public var patientName: String
  public var surface: Surface
}

public enum DICOMParser {
  /// Parses an uncompressed little-endian DICOM Part 10 (.dcm) file into a Photato `Surface`.
  public static func parse(_ data: Data) throws -> DICOMImage {
    guard data.count > 132 else {
      throw CraftError.invalid("File is too small to be a valid DICOM file.")
    }
    let magic = String(data: data.subdata(in: 128..<132), encoding: .ascii)
    guard magic == "DICM" else {
      throw CraftError.invalid("Missing DICM header magic.")
    }

    func u16(_ offset: Int) -> UInt16 {
      UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }
    func u32(_ offset: Int) -> UInt32 {
      UInt32(data[offset]) | (UInt32(data[offset + 1]) << 8) | (UInt32(data[offset + 2]) << 16) | (UInt32(data[offset + 3]) << 24)
    }

    var offset = 132
    var rows = 0
    var cols = 0
    var samplesPerPixel = 1
    var bitsAllocated = 8
    var bitsStored = 8
    var windowCenter: Double?
    var windowWidth: Double?
    var patientName = "DICOM"
    var pixelRange: Range<Int>?

    let explicitLongVRs: Set<String> = ["OB", "OW", "OF", "SQ", "UT", "UN", "OD", "OL"]
    let allKnownVRs: Set<String> = [
      "AE", "AS", "AT", "CS", "DA", "DS", "DT", "FL", "FD", "IS", "LO", "LT",
      "OB", "OD", "OF", "OL", "OW", "PN", "SH", "SL", "SQ", "SS", "ST", "TM",
      "UC", "UI", "UL", "UN", "UR", "US", "UT",
    ]

    while offset + 8 <= data.count {
      let group = u16(offset)
      let elem = u16(offset + 2)
      offset += 4
      let vrStr = String(data: data.subdata(in: offset..<(offset + 2)), encoding: .ascii) ?? ""
      let length: Int
      if allKnownVRs.contains(vrStr) {
        offset += 2
        if explicitLongVRs.contains(vrStr) {
          guard offset + 6 <= data.count else { break }
          offset += 2 // reserved
          length = Int(u32(offset))
          offset += 4
        } else {
          guard offset + 2 <= data.count else { break }
          length = Int(u16(offset))
          offset += 2
        }
      } else {
        // Implicit VR little-endian
        length = Int(u32(offset))
        offset += 4
      }
      if length < 0 || offset + length > data.count { break }
      let valStart = offset
      let valEnd = offset + length

      if group == 0x0010 && elem == 0x0010 {
        patientName = (String(data: data.subdata(in: valStart..<valEnd), encoding: .utf8) ?? "DICOM")
          .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\0")))
      } else if group == 0x0028 && elem == 0x0002 && length >= 2 {
        samplesPerPixel = Int(u16(valStart))
      } else if group == 0x0028 && elem == 0x0010 && length >= 2 {
        rows = Int(u16(valStart))
      } else if group == 0x0028 && elem == 0x0011 && length >= 2 {
        cols = Int(u16(valStart))
      } else if group == 0x0028 && elem == 0x0100 && length >= 2 {
        bitsAllocated = Int(u16(valStart))
      } else if group == 0x0028 && elem == 0x0101 && length >= 2 {
        bitsStored = Int(u16(valStart))
      } else if group == 0x0028 && elem == 0x1050 {
        if let str = String(data: data.subdata(in: valStart..<valEnd), encoding: .ascii)?.split(separator: "\\").first {
          windowCenter = Double(str.trimmingCharacters(in: .whitespacesAndNewlines))
        }
      } else if group == 0x0028 && elem == 0x1051 {
        if let str = String(data: data.subdata(in: valStart..<valEnd), encoding: .ascii)?.split(separator: "\\").first {
          windowWidth = Double(str.trimmingCharacters(in: .whitespacesAndNewlines))
        }
      } else if group == 0x7FE0 && elem == 0x0010 {
        pixelRange = valStart..<valEnd
        break
      }
      offset = valEnd
    }

    guard rows > 0, cols > 0, rows <= 8192, cols <= 8192, let range = pixelRange else {
      throw CraftError.invalid("DICOM image metadata or PixelData tag (7FE0,0010) is missing.")
    }
    let depth: PixelDepth = bitsAllocated > 8 ? .u16 : .u8
    var surface = try Surface(width: cols, height: rows, depth: depth, fill: .black)
    let bytesPerSample = bitsAllocated > 8 ? 2 : 1
    let maxVal = Double((1 << min(16, max(1, bitsStored))) - 1)
    let wc = windowCenter ?? (maxVal * 0.5)
    let ww = max(1.0, windowWidth ?? maxVal)
    let low = wc - ww * 0.5

    var pOff = range.lowerBound
    for y in 0..<rows {
      for x in 0..<cols {
        if samplesPerPixel >= 3 && pOff + 3 * bytesPerSample <= range.upperBound {
          let r = bytesPerSample == 2 ? Double(u16(pOff)) / maxVal : Double(data[pOff]) / 255.0
          let g = bytesPerSample == 2 ? Double(u16(pOff + 2)) / maxVal : Double(data[pOff + 1]) / 255.0
          let b = bytesPerSample == 2 ? Double(u16(pOff + 4)) / maxVal : Double(data[pOff + 2]) / 255.0
          surface.setPixel(x: x, y: y, Pixel(Float(r), Float(g), Float(b), 1))
          pOff += 3 * bytesPerSample
        } else if pOff + bytesPerSample <= range.upperBound {
          let raw = bytesPerSample == 2 ? Double(u16(pOff)) : Double(data[pOff])
          let norm = Float(max(0.0, min(1.0, (raw - low) / ww)))
          surface.setPixel(x: x, y: y, Pixel(norm, norm, norm, 1))
          pOff += bytesPerSample
        }
      }
    }

    return DICOMImage(
      width: cols, height: rows,
      samplesPerPixel: samplesPerPixel, bitsAllocated: bitsAllocated,
      patientName: patientName.isEmpty ? "DICOM" : patientName,
      surface: surface)
  }

  /// Creates a minimal valid Part 10 DICOM byte stream from a `Surface` (useful for export & tests).
  public static func encodeGrayscale(_ surface: Surface, patientName: String = "Photato") -> Data {
    var out = Data(repeating: 0, count: 128)
    out.append(contentsOf: "DICM".utf8)
    func writeUS(_ group: UInt16, _ elem: UInt16, _ value: UInt16) {
      out.append(contentsOf: [UInt8(group & 0xFF), UInt8(group >> 8), UInt8(elem & 0xFF), UInt8(elem >> 8)])
      out.append(contentsOf: "US".utf8)
      out.append(contentsOf: [2, 0, UInt8(value & 0xFF), UInt8(value >> 8)])
    }
    func writeStr(_ group: UInt16, _ elem: UInt16, _ vr: String, _ str: String) {
      var bytes = Array(str.utf8)
      if bytes.count % 2 == 1 { bytes.append(0x20) }
      out.append(contentsOf: [UInt8(group & 0xFF), UInt8(group >> 8), UInt8(elem & 0xFF), UInt8(elem >> 8)])
      out.append(contentsOf: vr.utf8)
      let len = UInt16(bytes.count)
      out.append(contentsOf: [UInt8(len & 0xFF), UInt8(len >> 8)])
      out.append(contentsOf: bytes)
    }
    writeStr(0x0010, 0x0010, "PN", patientName)
    writeUS(0x0028, 0x0002, 1)
    writeUS(0x0028, 0x0010, UInt16(surface.height))
    writeUS(0x0028, 0x0011, UInt16(surface.width))
    writeUS(0x0028, 0x0100, 8)
    writeUS(0x0028, 0x0101, 8)
    var pixels = Data(capacity: surface.width * surface.height)
    for y in 0..<surface.height {
      for x in 0..<surface.width {
        let p = surface.pixel(x: x, y: y)
        let gray = 0.299 * unit(p.r) + 0.587 * unit(p.g) + 0.114 * unit(p.b)
        pixels.append(UInt8((gray * 255).rounded()))
      }
    }
    if pixels.count % 2 == 1 { pixels.append(0) }
    out.append(contentsOf: [0xE0, 0x7F, 0x10, 0x00])
    out.append(contentsOf: "OB".utf8)
    out.append(contentsOf: [0, 0])
    let len = UInt32(pixels.count)
    out.append(contentsOf: [UInt8(len & 0xFF), UInt8((len >> 8) & 0xFF), UInt8((len >> 16) & 0xFF), UInt8((len >> 24) & 0xFF)])
    out.append(pixels)
    return out
  }
}

// MARK: - 5. Adobe PDF Presets & OpenColorIO Settings

public struct PDFExportPreset: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var standard: String          // "None", "PDF/X-1a:2001", "PDF/X-4:2008"
  public var compatibility: String     // "Acrobat 7 (PDF 1.6)", "Acrobat 8 (PDF 1.7)"
  public var compression: String       // "ZIP", "JPEG (Maximum)", "JPEG (High)", "JPEG (Medium)"
  public var imageDPI: Int
  public var preserveEditingCapabilities: Bool
  public var embedColorProfile: Bool
  public var isBuiltIn: Bool

  public init(
    id: UUID = UUID(),
    name: String,
    standard: String = "None",
    compatibility: String = "Acrobat 7 (PDF 1.6)",
    compression: String = "ZIP",
    imageDPI: Int = 300,
    preserveEditingCapabilities: Bool = false,
    embedColorProfile: Bool = true,
    isBuiltIn: Bool = false
  ) {
    self.id = id
    self.name = name
    self.standard = standard
    self.compatibility = compatibility
    self.compression = compression
    self.imageDPI = imageDPI
    self.preserveEditingCapabilities = preserveEditingCapabilities
    self.embedColorProfile = embedColorProfile
    self.isBuiltIn = isBuiltIn
  }

  public static let builtInPresets: [PDFExportPreset] = [
    PDFExportPreset(name: "[High Quality Print]", standard: "None", compatibility: "Acrobat 7 (PDF 1.6)", compression: "JPEG (Maximum)", imageDPI: 300, preserveEditingCapabilities: true, embedColorProfile: true, isBuiltIn: true),
    PDFExportPreset(name: "[Press Quality]", standard: "None", compatibility: "Acrobat 7 (PDF 1.6)", compression: "JPEG (Maximum)", imageDPI: 300, preserveEditingCapabilities: false, embedColorProfile: true, isBuiltIn: true),
    PDFExportPreset(name: "[Smallest File Size]", standard: "None", compatibility: "Acrobat 7 (PDF 1.6)", compression: "JPEG (Medium)", imageDPI: 100, preserveEditingCapabilities: false, embedColorProfile: false, isBuiltIn: true),
    PDFExportPreset(name: "[PDF/X-1a:2001]", standard: "PDF/X-1a:2001", compatibility: "Acrobat 4 (PDF 1.3)", compression: "ZIP", imageDPI: 300, preserveEditingCapabilities: false, embedColorProfile: true, isBuiltIn: true),
    PDFExportPreset(name: "[PDF/X-4:2008]", standard: "PDF/X-4:2008", compatibility: "Acrobat 7 (PDF 1.6)", compression: "ZIP", imageDPI: 300, preserveEditingCapabilities: false, embedColorProfile: true, isBuiltIn: true),
  ]
}

public struct OpenColorIOSettings: Codable, Equatable, Sendable {
  public var enabled: Bool = false
  public var configPath: String = ""
  public var workingSpace: String = "ACEScg"
  public var display: String = "sRGB - Display"
  public var viewTransform: String = "ACES 1.0 - SDR Video"
  public var applyTo32BitOnly: Bool = true

  public init() {}
}
