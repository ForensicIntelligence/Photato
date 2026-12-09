import Foundation

/// View > Extras & View > Show visibility state (presentation only, never modifies document pixels or undo).
public struct ViewOverlayOptions: Codable, Equatable, Sendable {
  public var extrasVisible = true
  public var layerEdges = false
  public var selectionEdges = true
  public var targetPath = true
  public var grid = false
  public var count = true
  public var smartGuides = true
  public var slices = true
  public var notes = true
  public var pixelGrid = true
  public var brushPreview = true
  public var mesh = true
  public var editPins = true
  public var patternPreviewTileBounds = true

  public init() {}

  public mutating func setAll(_ visible: Bool) {
    layerEdges = visible
    selectionEdges = visible
    targetPath = visible
    grid = visible
    count = visible
    smartGuides = visible
    slices = visible
    notes = visible
    pixelGrid = visible
    brushPreview = visible
    mesh = visible
    editPins = visible
    patternPreviewTileBounds = visible
    if visible { extrasVisible = true }
  }
}

/// View > Snap To targets (extends existing Guides snapping).
public struct SnapToOptions: Codable, Equatable, Sendable {
  public var grid = true
  public var layers = true
  public var slices = true
  public var documentBounds = true

  public init() {}

  public var allEnabled: Bool { grid && layers && slices && documentBounds }

  public mutating func setAll(_ enabled: Bool) {
    grid = enabled
    layers = enabled
    slices = enabled
    documentBounds = enabled
  }
}

/// Slice region for web/asset slicing (Layer > New Layer Based Slice, View > Lock/Clear Slices).
public struct DocumentSlice: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var bounds: IntRect
  public var layerID: UUID?
  public var url: String
  public var altText: String

  public init(
    id: UUID = UUID(), name: String, bounds: IntRect,
    layerID: UUID? = nil, url: String = "", altText: String = ""
  ) {
    self.id = id
    self.name = name
    self.bounds = bounds
    self.layerID = layerID
    self.url = url
    self.altText = altText
  }
}

/// View > Pixel Aspect Ratio presets matching Photoshop 2026.
public enum PixelAspectRatioPreset: String, Codable, CaseIterable, Sendable {
  case square = "Square"
  case d1DvNtsc = "D1/DV NTSC (0.91)"
  case d1DvPal = "D1/DV PAL (1.09)"
  case d1DvNtscWidescreen = "D1/DV NTSC Widescreen (1.21)"
  case hdv1080 = "HDV 1080/DVCPRO HD 720 (1.33)"
  case d1DvPalWidescreen = "D1/DV PAL Widescreen (1.46)"
  case dvcproHd1080 = "DVCPRO HD 1080 (1.5)"
  case anamorphic2To1 = "Anamorphic 2:1 (2)"
  case custom = "Custom"

  public var factor: Double {
    switch self {
    case .square: 1.0
    case .d1DvNtsc: 0.91
    case .d1DvPal: 1.09
    case .d1DvNtscWidescreen: 1.21
    case .hdv1080: 1.3333333333
    case .d1DvPalWidescreen: 1.46
    case .dvcproHd1080: 1.5
    case .anamorphic2To1: 2.0
    case .custom: 1.0
    }
  }
}

/// Named custom pixel aspect ratio entry.
public struct CustomPixelAspectRatio: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var factor: Double

  public init(id: UUID = UUID(), name: String, factor: Double) {
    self.id = id
    self.name = name
    self.factor = factor
  }
}

/// View > 32-bit Preview Options (display-only HDR exposure and gamma).
public struct ThirtyTwoBitPreviewOptions: Codable, Equatable, Sendable {
  public var exposure: Double = 0.0   // -20.0 ... +20.0 EV
  public var gamma: Double = 1.0      // 0.1 ... 9.99

  public init(exposure: Double = 0.0, gamma: Double = 1.0) {
    self.exposure = exposure
    self.gamma = gamma
  }

  public var isNeutral: Bool {
    abs(exposure) < 1e-6 && abs(gamma - 1.0) < 1e-6
  }

  public func validate() throws {
    guard exposure.isFinite, (-20.0...20.0).contains(exposure),
      gamma.isFinite, (0.1...9.99).contains(gamma)
    else {
      throw CraftError.invalid("32-bit Preview exposure must be -20..20 and gamma 0.1..9.99.")
    }
  }
}

/// Document annotation note (Window > Notes, File > Import > Notes…).
public struct DocumentNote: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var author: String
  public var text: String
  public var x: Double
  public var y: Double
  public var createdAt: Date

  public init(
    id: UUID = UUID(), author: String = NSUserName(), text: String,
    x: Double = 24, y: Double = 24, createdAt: Date = Date()
  ) {
    self.id = id
    self.author = author
    self.text = text
    self.x = x
    self.y = y
    self.createdAt = createdAt
  }
}

/// Image > Analysis > Set Measurement Scale.
public struct MeasurementScale: Codable, Equatable, Sendable {
  public var pixelLength: Double = 1.0
  public var logicalLength: Double = 1.0
  public var logicalUnits: String = "px"

  public init(pixelLength: Double = 1.0, logicalLength: Double = 1.0, logicalUnits: String = "px") {
    self.pixelLength = pixelLength
    self.logicalLength = logicalLength
    self.logicalUnits = logicalUnits
  }

  public var unitsPerPixel: Double {
    guard pixelLength > 0 else { return 1.0 }
    return logicalLength / pixelLength
  }

  public func validate() throws {
    guard pixelLength.isFinite, pixelLength > 0, logicalLength.isFinite, logicalLength > 0,
      !logicalUnits.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else {
      throw CraftError.invalid("Enter positive pixel/logical lengths and a non-empty unit.")
    }
  }
}

/// Single row recorded into Window > Measurement Log via Image > Analysis > Record Measurements.
public struct MeasurementRecord: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var label: String
  public var date: Date
  public var scaleUnits: String
  public var scaleFactor: Double
  public var areaPixels: Int
  public var areaLogical: Double
  public var perimeterLogical: Double
  public var widthLogical: Double
  public var heightLogical: Double
  public var count: Int
  public var grayMin: Double
  public var grayMax: Double
  public var grayMean: Double
  public var integratedDensity: Double

  public init(
    id: UUID = UUID(), label: String, date: Date = Date(),
    scaleUnits: String, scaleFactor: Double,
    areaPixels: Int, areaLogical: Double, perimeterLogical: Double,
    widthLogical: Double, heightLogical: Double, count: Int,
    grayMin: Double, grayMax: Double, grayMean: Double, integratedDensity: Double
  ) {
    self.id = id
    self.label = label
    self.date = date
    self.scaleUnits = scaleUnits
    self.scaleFactor = scaleFactor
    self.areaPixels = areaPixels
    self.areaLogical = areaLogical
    self.perimeterLogical = perimeterLogical
    self.widthLogical = widthLogical
    self.heightLogical = heightLogical
    self.count = count
    self.grayMin = grayMin
    self.grayMax = grayMax
    self.grayMean = grayMean
    self.integratedDensity = integratedDensity
  }

  public static func csvHeader() -> String {
    "Label,Units,AreaPixels,Area,Perimeter,Width,Height,Count,GrayMin,GrayMax,GrayMean,IntegratedDensity"
  }

  public func csvRow() -> String {
    let escaped = label.replacingOccurrences(of: "\"", with: "\"\"")
    return "\"\(escaped)\",\(scaleUnits),\(areaPixels),\(String(format: "%.3f", areaLogical)),\(String(format: "%.3f", perimeterLogical)),\(String(format: "%.3f", widthLogical)),\(String(format: "%.3f", heightLogical)),\(count),\(String(format: "%.2f", grayMin)),\(String(format: "%.2f", grayMax)),\(String(format: "%.2f", grayMean)),\(String(format: "%.2f", integratedDensity))"
  }
}

/// Image > Analysis > Select Data Points toggles.
public struct MeasurementDataPoints: Codable, Equatable, Sendable {
  public var area = true
  public var perimeter = true
  public var widthHeight = true
  public var count = true
  public var grayValueStats = true
  public var integratedDensity = true

  public init() {}
}

/// Count Tool marker (View > Show > Count & Image > Analysis > Count Tool).
public struct CountMarker: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var number: Int
  public var x: Double
  public var y: Double

  public init(id: UUID = UUID(), number: Int, x: Double, y: Double) {
    self.id = id
    self.number = number
    self.x = x
    self.y = y
  }
}

/// Saved tool preset entry (Window > Tool Presets).
public struct ToolPresetItem: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var toolID: String
  public var brushSize: Double
  public var brushOpacity: Double
  public var brushHardness: Double
  public var color: Pixel?

  public init(
    id: UUID = UUID(), name: String, toolID: String,
    brushSize: Double = 24, brushOpacity: Double = 1.0,
    brushHardness: Double = 0.8, color: Pixel? = nil
  ) {
    self.id = id
    self.name = name
    self.toolID = toolID
    self.brushSize = brushSize
    self.brushOpacity = brushOpacity
    self.brushHardness = brushHardness
    self.color = color
  }
}

/// Named Character / Paragraph Style (Window > Character Styles / Paragraph Styles, Type > Load/Save Default Type Styles).
public struct NamedCharacterStyle: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var style: TypeStyle

  public init(id: UUID = UUID(), name: String, style: TypeStyle = TypeStyle()) {
    self.id = id
    self.name = name
    self.style = style
  }
}

public struct NamedParagraphStyle: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var paragraph: TypeParagraph

  public init(id: UUID = UUID(), name: String, paragraph: TypeParagraph = TypeParagraph()) {
    self.id = id
    self.name = name
    self.paragraph = paragraph
  }
}
