import AppKit
import ImageIO
import PhotoCraftCore
import PhotoCraftImaging
import UniformTypeIdentifiers

// MARK: - New Document Preset Model & Clipboard Probe

enum NewDocumentCategory: String, CaseIterable, Sendable {
  case recent = "Recent"
  case saved = "Saved"
  case photo = "Photo"
  case print = "Print"
  case art = "Art & Illustration"
  case web = "Web"
  case mobile = "Mobile"
  case film = "Film & Video"
}

enum NewDocumentResolutionUnit: Int, CaseIterable, Sendable {
  case pixelsPerInch = 0
  case pixelsPerCentimeter = 1

  var title: String {
    switch self {
    case .pixelsPerInch: "Pixels/Inch"
    case .pixelsPerCentimeter: "Pixels/Centimeter"
    }
  }

  func toPPI(_ value: Double) -> Double {
    switch self {
    case .pixelsPerInch: value
    case .pixelsPerCentimeter: value * 2.54
    }
  }

  func fromPPI(_ ppi: Double) -> Double {
    switch self {
    case .pixelsPerInch: ppi
    case .pixelsPerCentimeter: ppi / 2.54
    }
  }
}

struct NewDocumentPreset: Codable, Equatable, Identifiable, Sendable {
  var id: String
  var name: String
  var width: Double
  var height: Double
  var unit: String // DimensionUnit.rawValue
  var resolutionPPI: Double
  var colorMode: String // DocumentColorMode.rawValue
  var depthBits: Int // 8, 16, 32
  var artboards: Bool
  var isClipboard: Bool
  var isCustom: Bool

  init(
    id: String = UUID().uuidString,
    name: String,
    width: Double,
    height: Double,
    unit: DimensionUnit = .pixels,
    resolutionPPI: Double = 72,
    colorMode: DocumentColorMode = .rgb,
    depth: PixelDepth = .u8,
    artboards: Bool = false,
    isClipboard: Bool = false,
    isCustom: Bool = false
  ) {
    self.id = id
    self.name = name
    self.width = width
    self.height = height
    self.unit = unit.rawValue
    self.resolutionPPI = resolutionPPI
    self.colorMode = colorMode.rawValue
    self.depthBits = depth == .u8 ? 8 : depth == .u16 ? 16 : 32
    self.artboards = artboards
    self.isClipboard = isClipboard
    self.isCustom = isCustom
  }

  var dimensionUnit: DimensionUnit { DimensionUnit(rawValue: unit) ?? .pixels }
  var resolvedColorMode: DocumentColorMode { DocumentColorMode(rawValue: colorMode) ?? .rgb }
  var resolvedDepth: PixelDepth {
    switch depthBits {
    case 16: .u16
    case 32: .f32
    default: .u8
    }
  }

  var subtitle: String {
    let w = Self.formatDim(width)
    let h = Self.formatDim(height)
    let unitShort: String = switch dimensionUnit {
    case .pixels: "px"
    case .inches: "in"
    case .centimeters: "cm"
    case .millimeters: "mm"
    case .points: "pt"
    case .picas: "pc"
    case .percent: "%"
    }
    let ppi = Int(resolutionPPI.rounded())
    return "\(w) × \(h) \(unitShort) @ \(ppi) ppi"
  }

  var aspectRatio: CGFloat {
    let w = max(1, width)
    let h = max(1, height)
    return CGFloat(w / h)
  }

  static func formatDim(_ value: Double) -> String {
    if abs(value.rounded() - value) < 0.001 {
      return String(Int(value.rounded()))
    }
    return value.formatted(
      .number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "en_US_POSIX"))
    )
  }
}

/// Fast, lossless inspection of system or native clipboard image metadata for the New Document Clipboard preset.
struct ClipboardDocumentProbe: Equatable, Sendable {
  let width: Int
  let height: Int
  let resolutionPPI: Double
  let colorMode: DocumentColorMode
  let depth: PixelDepth

  var preset: NewDocumentPreset {
    NewDocumentPreset(
      id: "clipboard",
      name: "Clipboard",
      width: Double(width),
      height: Double(height),
      unit: .pixels,
      resolutionPPI: resolutionPPI,
      colorMode: colorMode,
      depth: depth,
      isClipboard: true
    )
  }

  @MainActor static func detect(from clipboard: any ClipboardAccess = SystemClipboard.shared) -> ClipboardDocumentProbe? {
    guard clipboard.hasImage, let input = try? clipboard.read() else { return nil }
    return detect(from: input)
  }

  static func detect(from input: ClipboardInput) -> ClipboardDocumentProbe? {
    switch input {
    case .cached(let content):
      guard content.bounds.width > 0, content.bounds.height > 0 else { return nil }
      let ppi = content.document.pixelsPerInch
      return ClipboardDocumentProbe(
        width: content.bounds.width,
        height: content.bounds.height,
        resolutionPPI: ppi.isFinite && ppi > 0 ? ppi : 72,
        colorMode: content.document.colorMode,
        depth: content.document.depth
      )
    case .native(let data):
      if let content = try? ClipboardContent.decode(data),
         content.bounds.width > 0, content.bounds.height > 0 {
        let ppi = content.document.pixelsPerInch
        return ClipboardDocumentProbe(
          width: content.bounds.width,
          height: content.bounds.height,
          resolutionPPI: ppi.isFinite && ppi > 0 ? ppi : 72,
          colorMode: content.document.colorMode,
          depth: content.document.depth
        )
      }
      guard let bounds = ClipboardContent.probeBounds(data) else { return nil }
      return ClipboardDocumentProbe(
        width: bounds.width, height: bounds.height, resolutionPPI: 72, colorMode: .rgb, depth: .u8
      )
    case .image(let data):
      if let fast = probeImageHeader(data) { return fast }
      guard let content = try? ClipboardRenderer.readImage(data),
            content.bounds.width > 0, content.bounds.height > 0
      else { return nil }
      let ppi = content.document.pixelsPerInch
      return ClipboardDocumentProbe(
        width: content.bounds.width,
        height: content.bounds.height,
        resolutionPPI: ppi.isFinite && ppi > 0 ? ppi : 72,
        colorMode: content.document.colorMode,
        depth: content.document.depth
      )
    }
  }

  private static func probeImageHeader(_ data: Data) -> ClipboardDocumentProbe? {
    guard let src = CGImageSourceCreateWithData(data as CFData, nil),
          let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
          let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
          let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
          w > 0, h > 0
    else { return nil }
    let dpi = (props[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue ?? 72
    let ppi = dpi.isFinite && dpi > 0 ? dpi : 72
    let model = props[kCGImagePropertyColorModel] as? String
    let mode: DocumentColorMode
    if model == (kCGImagePropertyColorModelGray as String) { mode = .grayscale }
    else if model == (kCGImagePropertyColorModelCMYK as String) { mode = .cmyk }
    else if model == (kCGImagePropertyColorModelLab as String) { mode = .lab }
    else { mode = .rgb }
    let bpc = (props[kCGImagePropertyDepth] as? NSNumber)?.intValue ?? 8
    let isFloat = (props[kCGImagePropertyIsFloat] as? NSNumber)?.boolValue ?? false
    let depth: PixelDepth = (isFloat || bpc >= 32) && mode.depths.contains(.f32)
      ? .f32
      : (bpc >= 16 && mode.depths.contains(.u16) ? .u16 : .u8)
    return ClipboardDocumentProbe(width: w, height: h, resolutionPPI: ppi, colorMode: mode, depth: depth)
  }
}

/// Built-in Photoshop 2026 preset catalog plus persisted Recent & Saved user presets.
@MainActor final class NewDocumentPresetCatalog {
  static let recentDefaultsKey = "photato.newDocument.recentPresets.v1"
  static let savedDefaultsKey = "photato.newDocument.savedPresets.v1"
  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  static let defaultPhotoshopSize = NewDocumentPreset(
    id: "ps-default", name: "Default Photoshop Size", width: 7, height: 5, unit: .inches, resolutionPPI: 300
  )

  static let defaultWebCanvas = NewDocumentPreset(
    id: "photato-default", name: "1200 × 800", width: 1200, height: 800, unit: .pixels, resolutionPPI: 72
  )

  func recentPresets(clipboard: ClipboardDocumentProbe?) -> [NewDocumentPreset] {
    var list: [NewDocumentPreset] = []
    if let clipboard { list.append(clipboard.preset) }
    list.append(contentsOf: load(key: Self.recentDefaultsKey))
    if !list.contains(where: { $0.id == Self.defaultPhotoshopSize.id }) {
      list.append(Self.defaultPhotoshopSize)
    }
    if !list.contains(where: { $0.id == Self.defaultWebCanvas.id }) {
      list.append(Self.defaultWebCanvas)
    }
    return list
  }

  func savedPresets() -> [NewDocumentPreset] {
    load(key: Self.savedDefaultsKey)
  }

  func recordRecent(_ preset: NewDocumentPreset) {
    guard !preset.isClipboard else { return }
    var list = load(key: Self.recentDefaultsKey)
    list.removeAll {
      abs($0.width - preset.width) < 0.001 && abs($0.height - preset.height) < 0.001
        && $0.unit == preset.unit && abs($0.resolutionPPI - preset.resolutionPPI) < 0.5
        && $0.colorMode == preset.colorMode && $0.depthBits == preset.depthBits
    }
    var item = preset
    item.id = "recent-\(UUID().uuidString)"
    item.isClipboard = false
    list.insert(item, at: 0)
    if list.count > 12 { list = Array(list.prefix(12)) }
    save(list, key: Self.recentDefaultsKey)
  }

  func saveCustomPreset(_ preset: NewDocumentPreset) {
    var list = load(key: Self.savedDefaultsKey)
    var item = preset
    item.id = "saved-\(UUID().uuidString)"
    item.isCustom = true
    item.isClipboard = false
    list.insert(item, at: 0)
    save(list, key: Self.savedDefaultsKey)
  }

  func deleteSavedPreset(id: String) {
    var list = load(key: Self.savedDefaultsKey)
    list.removeAll { $0.id == id }
    save(list, key: Self.savedDefaultsKey)
  }

  func presets(for category: NewDocumentCategory, clipboard: ClipboardDocumentProbe?) -> [NewDocumentPreset] {
    switch category {
    case .recent: return recentPresets(clipboard: clipboard)
    case .saved: return savedPresets()
    case .photo: return Self.photoPresets
    case .print: return Self.printPresets
    case .art: return Self.artPresets
    case .web: return Self.webPresets
    case .mobile: return Self.mobilePresets
    case .film: return Self.filmPresets
    }
  }

  private func load(key: String) -> [NewDocumentPreset] {
    guard let data = defaults.data(forKey: key),
          let decoded = try? JSONDecoder().decode([NewDocumentPreset].self, from: data)
    else { return [] }
    return decoded
  }

  private func save(_ list: [NewDocumentPreset], key: String) {
    if let data = try? JSONEncoder().encode(list) {
      defaults.set(data, forKey: key)
    }
  }

  static let photoPresets: [NewDocumentPreset] = [
    defaultPhotoshopSize,
    .init(id: "photo-l-2x3", name: "Landscape, 2×3", width: 3, height: 2, unit: .inches, resolutionPPI: 300),
    .init(id: "photo-l-4x6", name: "Landscape, 4×6", width: 6, height: 4, unit: .inches, resolutionPPI: 300),
    .init(id: "photo-l-5x7", name: "Landscape, 5×7", width: 7, height: 5, unit: .inches, resolutionPPI: 300),
    .init(id: "photo-l-8x10", name: "Landscape, 8×10", width: 10, height: 8, unit: .inches, resolutionPPI: 300),
    .init(id: "photo-p-2x3", name: "Portrait, 2×3", width: 2, height: 3, unit: .inches, resolutionPPI: 300),
    .init(id: "photo-p-4x6", name: "Portrait, 4×6", width: 4, height: 6, unit: .inches, resolutionPPI: 300),
    .init(id: "photo-p-5x7", name: "Portrait, 5×7", width: 5, height: 7, unit: .inches, resolutionPPI: 300),
    .init(id: "photo-p-8x10", name: "Portrait, 8×10", width: 8, height: 10, unit: .inches, resolutionPPI: 300),
  ]

  static let printPresets: [NewDocumentPreset] = [
    .init(id: "print-letter", name: "Letter", width: 8.5, height: 11, unit: .inches, resolutionPPI: 300),
    .init(id: "print-legal", name: "Legal", width: 8.5, height: 14, unit: .inches, resolutionPPI: 300),
    .init(id: "print-tabloid", name: "Tabloid", width: 11, height: 17, unit: .inches, resolutionPPI: 300),
    .init(id: "print-a4", name: "A4", width: 210, height: 297, unit: .millimeters, resolutionPPI: 300),
    .init(id: "print-a3", name: "A3", width: 297, height: 420, unit: .millimeters, resolutionPPI: 300),
    .init(id: "print-a5", name: "A5", width: 148, height: 210, unit: .millimeters, resolutionPPI: 300),
    .init(id: "print-a6", name: "A6", width: 105, height: 148, unit: .millimeters, resolutionPPI: 300),
    .init(id: "print-b5", name: "B5", width: 176, height: 250, unit: .millimeters, resolutionPPI: 300),
  ]

  static let artPresets: [NewDocumentPreset] = [
    .init(id: "art-1000", name: "1000 Pixel Grid", width: 1000, height: 1000, unit: .pixels, resolutionPPI: 300),
    .init(id: "art-2000", name: "2000 Pixel Grid", width: 2000, height: 2000, unit: .pixels, resolutionPPI: 300),
    .init(id: "art-poster", name: "Poster 18×24 in", width: 18, height: 24, unit: .inches, resolutionPPI: 300),
    .init(id: "art-postcard", name: "Postcard 4×6 in", width: 6, height: 4, unit: .inches, resolutionPPI: 300),
    .init(id: "art-1080", name: "1080p Painting", width: 1920, height: 1080, unit: .pixels, resolutionPPI: 300),
    .init(id: "art-4k", name: "4K Illustration", width: 3840, height: 2160, unit: .pixels, resolutionPPI: 300),
  ]

  static let webPresets: [NewDocumentPreset] = [
    .init(id: "web-common", name: "Web Most Common", width: 1366, height: 768, unit: .pixels, resolutionPPI: 72, artboards: true),
    .init(id: "web-large", name: "Web Large", width: 1920, height: 1080, unit: .pixels, resolutionPPI: 72, artboards: true),
    .init(id: "web-medium", name: "Web Medium", width: 1440, height: 900, unit: .pixels, resolutionPPI: 72, artboards: true),
    .init(id: "web-min", name: "Web Minimum", width: 1024, height: 768, unit: .pixels, resolutionPPI: 72, artboards: true),
    .init(id: "web-mbp14", name: "MacBook Pro 14", width: 3024, height: 1964, unit: .pixels, resolutionPPI: 72, artboards: true),
    .init(id: "web-mbp16", name: "MacBook Pro 16", width: 3456, height: 2234, unit: .pixels, resolutionPPI: 72, artboards: true),
    .init(id: "web-imac24", name: "iMac 24", width: 4480, height: 2520, unit: .pixels, resolutionPPI: 72, artboards: true),
  ]

  static let mobilePresets: [NewDocumentPreset] = [
    .init(id: "mob-16pro", name: "iPhone 16 Pro", width: 1206, height: 2622, unit: .pixels, resolutionPPI: 72, artboards: true),
    .init(id: "mob-16", name: "iPhone 16", width: 1179, height: 2556, unit: .pixels, resolutionPPI: 72, artboards: true),
    .init(id: "mob-se", name: "iPhone SE", width: 750, height: 1334, unit: .pixels, resolutionPPI: 72, artboards: true),
    .init(id: "mob-ipad13", name: "iPad Pro 13\"", width: 2064, height: 2752, unit: .pixels, resolutionPPI: 72, artboards: true),
    .init(id: "mob-ipadair", name: "iPad Air", width: 1640, height: 2360, unit: .pixels, resolutionPPI: 72, artboards: true),
    .init(id: "mob-android", name: "Android 1080p", width: 1080, height: 1920, unit: .pixels, resolutionPPI: 72, artboards: true),
    .init(id: "mob-watch", name: "Apple Watch Ultra", width: 410, height: 502, unit: .pixels, resolutionPPI: 72, artboards: true),
  ]

  static let filmPresets: [NewDocumentPreset] = [
    .init(id: "film-1080", name: "HDTV 1080p", width: 1920, height: 1080, unit: .pixels, resolutionPPI: 72),
    .init(id: "film-720", name: "HDV/HDTV 720p", width: 1280, height: 720, unit: .pixels, resolutionPPI: 72),
    .init(id: "film-4k", name: "UHDTV / 4K", width: 3840, height: 2160, unit: .pixels, resolutionPPI: 72),
    .init(id: "film-dci4k", name: "DCI 4K", width: 4096, height: 2160, unit: .pixels, resolutionPPI: 72),
    .init(id: "film-dci2k", name: "DCI 2K", width: 2048, height: 1080, unit: .pixels, resolutionPPI: 72),
    .init(id: "film-vertical", name: "Social Vertical 9:16", width: 1080, height: 1920, unit: .pixels, resolutionPPI: 72),
    .init(id: "film-square", name: "Social Square 1:1", width: 1080, height: 1080, unit: .pixels, resolutionPPI: 72),
  ]
}

// MARK: - Preset Tile Card View

@MainActor private final class NewDocumentPresetTileView: NSView {
  let preset: NewDocumentPreset
  var isSelected: Bool { didSet { needsDisplay = true } }
  var onSelect: (() -> Void)?
  var onDoubleClick: (() -> Void)?
  var onDelete: (() -> Void)?

  init(preset: NewDocumentPreset, isSelected: Bool) {
    self.preset = preset
    self.isSelected = isSelected
    super.init(frame: NSRect(x: 0, y: 0, width: 164, height: 132))
    wantsLayer = true
    setAccessibilityRole(.button)
    setAccessibilityLabel("\(preset.name), \(preset.subtitle)")

    if preset.isCustom {
      let del = NSButton(title: "×", target: self, action: #selector(deletePressed))
      del.bezelStyle = .inline
      del.isBordered = false
      del.font = .systemFont(ofSize: 13, weight: .bold)
      del.contentTintColor = PhotoshopDialogChrome.mutedText
      del.frame = NSRect(x: 140, y: 108, width: 18, height: 18)
      del.toolTip = "Delete saved preset"
      addSubview(del)
    }
  }
  required init?(coder: NSCoder) { nil }

  @objc private func deletePressed() { onDelete?() }

  override func mouseDown(with event: NSEvent) {
    onSelect?()
    if event.clickCount >= 2 {
      onDoubleClick?()
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    let bounds = self.bounds.insetBy(dx: 1.5, dy: 1.5)
    let cardPath = NSBezierPath(roundedRect: bounds, xRadius: 2, yRadius: 2)
    (isSelected ? NSColor(srgbRed: 0.145, green: 0.157, blue: 0.176, alpha: 1) : NSColor(srgbRed: 0.118, green: 0.118, blue: 0.118, alpha: 1)).setFill()
    cardPath.fill()

    if isSelected {
      PhotoshopDialogChrome.accentBlue.setStroke()
      cardPath.lineWidth = 2.0
      cardPath.stroke()

      let inner = NSBezierPath(rect: bounds.insetBy(dx: 2.5, dy: 2.5))
      NSColor(srgbRed: 0.45, green: 0.72, blue: 1.0, alpha: 0.55).setStroke()
      inner.lineWidth = 0.75
      let dash: [CGFloat] = [2, 2]
      inner.setLineDash(dash, count: 2, phase: 0)
      inner.stroke()
    }

    // Draw authentic Photoshop 2026 vector icon: Clipboard OR Folded-Corner + Top-Left Crosshair Crop Marks.
    let thumbBox = NSRect(x: 14, y: 48, width: bounds.width - 28, height: 70)
    NSColor(white: 0.68, alpha: 1).setStroke()

    if preset.isClipboard {
      let bw: CGFloat = 44
      let bh: CGFloat = 54
      let bx = thumbBox.midX - bw / 2
      let by = thumbBox.midY - bh / 2 - 2
      let board = NSBezierPath(roundedRect: NSRect(x: bx, y: by, width: bw, height: bh), xRadius: 3, yRadius: 3)
      board.lineWidth = 1.4
      board.stroke()
      let clip = NSBezierPath(roundedRect: NSRect(x: thumbBox.midX - 10, y: by + bh - 4, width: 20, height: 8), xRadius: 2.5, yRadius: 2.5)
      (isSelected ? NSColor(srgbRed: 0.145, green: 0.157, blue: 0.176, alpha: 1) : NSColor(srgbRed: 0.118, green: 0.118, blue: 0.118, alpha: 1)).setFill()
      clip.fill()
      clip.lineWidth = 1.4
      clip.stroke()
    } else {
      let aspect = max(0.32, min(2.6, preset.aspectRatio))
      let maxW: CGFloat = 54
      let maxH: CGFloat = 50
      let w: CGFloat
      let h: CGFloat
      if aspect >= maxW / maxH {
        w = maxW
        h = max(22, min(maxH, maxW / aspect))
      } else {
        h = maxH
        w = max(24, min(maxW, maxH * aspect))
      }
      let px = thumbBox.midX - w / 2
      let py = thumbBox.midY - h / 2 - 2
      let fold = min(10, min(w, h) * 0.3)

      // Top-left crosshair crop marks (AppKit non-flipped: top is py + h)
      let topY = py + h
      let crop = NSBezierPath()
      crop.lineWidth = 1.4
      crop.move(to: NSPoint(x: px - 9, y: topY))
      crop.line(to: NSPoint(x: px - 3, y: topY))
      crop.move(to: NSPoint(x: px, y: topY + 9))
      crop.line(to: NSPoint(x: px, y: topY + 3))
      crop.stroke()

      // Folded-corner page outline (top-right corner folded)
      let page = NSBezierPath()
      page.lineWidth = 1.4
      page.move(to: NSPoint(x: px, y: py))
      page.line(to: NSPoint(x: px + w, y: py))
      page.line(to: NSPoint(x: px + w, y: topY - fold))
      page.line(to: NSPoint(x: px + w - fold, y: topY))
      page.line(to: NSPoint(x: px, y: topY))
      page.close()
      page.stroke()

      let crease = NSBezierPath()
      crease.lineWidth = 1.2
      crease.move(to: NSPoint(x: px + w - fold, y: topY))
      crease.line(to: NSPoint(x: px + w - fold, y: topY - fold))
      crease.line(to: NSPoint(x: px + w, y: topY - fold))
      crease.stroke()
    }

    let titleStyle = NSMutableParagraphStyle()
    titleStyle.alignment = .center
    titleStyle.lineBreakMode = .byTruncatingTail
    let titleAttrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 11.5, weight: .semibold),
      .foregroundColor: NSColor.white,
      .paragraphStyle: titleStyle,
    ]
    let subAttrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular),
      .foregroundColor: PhotoshopDialogChrome.mutedText,
      .paragraphStyle: titleStyle,
    ]
    (preset.name as NSString).draw(in: NSRect(x: 8, y: 26, width: bounds.width - 16, height: 18), withAttributes: titleAttrs)
    (preset.subtitle as NSString).draw(in: NSRect(x: 8, y: 9, width: bounds.width - 16, height: 15), withAttributes: subAttrs)
  }
}

// MARK: - Authentic Photoshop 2026 New Document Dialog

@MainActor final class NewDocumentDialog: NSObject, NSWindowDelegate {
  let panel: PhotatoPanel
  let catalog: NewDocumentPresetCatalog
  let clipboardProbe: ClipboardDocumentProbe?
  let settings: ColorSettings
  let backgroundColor: Pixel

  // Publicly inspectable controls for unit tests and UI state.
  private(set) var selectedCategory: NewDocumentCategory = .recent
  private(set) var selectedPresetID: String?
  let nameField: NSTextField
  let widthField = NSTextField(string: "1200")
  let heightField = NSTextField(string: "800")
  let unitMenu = NSPopUpButton()
  let orientationControl = NSSegmentedControl(labels: ["Portrait", "Landscape"], trackingMode: .selectOne, target: nil, action: nil)
  let artboardsCheck = NSButton(checkboxWithTitle: "Artboards", target: nil, action: nil)
  let resolutionField = NSTextField(string: "72")
  let resolutionUnitMenu = NSPopUpButton()
  let modeMenu = NSPopUpButton()
  let depthMenu = NSPopUpButton()
  let backgroundMenu = NSPopUpButton()
  let customColorWell = NSColorWell()
  let profileLabel = NSTextField(labelWithString: "")
  let parMenu = NSPopUpButton()

  private var currentUnit: DimensionUnit = .pixels
  private var currentResUnit: NewDocumentResolutionUnit = .pixelsPerInch
  private(set) var customProfile: Data?
  private var advancedExpanded = false
  private let advancedBody = NSStackView()
  private let advancedToggle = NSButton(title: "▸ Advanced Options", target: nil, action: nil)
  private let tabButtons: [NewDocumentCategory: NSButton]
  private let gridDocumentView = FlippedDocumentView()
  private var tileViews: [NewDocumentPresetTileView] = []
  private let emptySavedLabel = NSTextField(labelWithString: "No saved presets yet. Click “Save Preset…” on the right to save the current dimensions.")

  private static let parOptions: [(String, Double)] = [
    ("Square Pixels", 1.0),
    ("D1/DV NTSC (0.91)", 0.91),
    ("D1/DV PAL (1.09)", 1.09),
    ("D1/DV NTSC Widescreen (1.21)", 1.21),
    ("HD Anamorphic 1080 (1.33)", 1.33),
    ("D1/DV PAL Widescreen (1.46)", 1.46),
    ("Anamorphic 2:1 (2.0)", 2.0),
  ]

  init(
    defaultName: String,
    settings: ColorSettings = .init(),
    dimensionUnit: DimensionUnit = .pixels,
    backgroundColor: Pixel = .white,
    clipboard: any ClipboardAccess = SystemClipboard.shared,
    defaults: UserDefaults = .standard
  ) {
    self.settings = settings
    self.backgroundColor = backgroundColor
    self.catalog = NewDocumentPresetCatalog(defaults: defaults)
    self.clipboardProbe = ClipboardDocumentProbe.detect(from: clipboard)
    self.nameField = NSTextField(string: defaultName)

    let panel = PhotatoPanel(
      contentRect: NSRect(x: 0, y: 0, width: 900, height: 610),
      styleMask: [.titled, .closable],
      backing: .buffered,
      defer: false
    )
    panel.title = "New Document"
    panel.appearance = NSApp.appearance ?? NSAppearance(named: .darkAqua)
    panel.backgroundColor = PhotoshopDialogChrome.windowBackground
    panel.isReleasedWhenClosed = false
    panel.tabbingMode = .disallowed
    self.panel = panel

    var tabs: [NewDocumentCategory: NSButton] = [:]
    for cat in NewDocumentCategory.allCases {
      let title = cat == .recent ? "◷ \(cat.rawValue)" : cat.rawValue
      let btn = NSButton(title: title, target: nil, action: nil)
      btn.isBordered = false
      btn.font = .systemFont(ofSize: 12, weight: .medium)
      tabs[cat] = btn
    }
    self.tabButtons = tabs

    super.init()
    panel.delegate = self

    configureControls(defaultUnit: dimensionUnit)
    buildLayout()

    // Select Clipboard preset automatically if an image is on the clipboard (exact Photoshop 2026 behavior),
    // otherwise fall back to the first Recent preset.
    selectCategory(.recent)
    if let probe = clipboardProbe {
      applyPreset(probe.preset)
    } else if let first = catalog.recentPresets(clipboard: nil).first {
      applyPreset(first)
    }
  }

  private func configureControls(defaultUnit: DimensionUnit) {
    nameField.placeholderString = "Untitled-1"
    nameField.font = .systemFont(ofSize: 13, weight: .medium)
    nameField.setAccessibilityLabel("Document Name")

    widthField.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    heightField.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    resolutionField.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    widthField.setAccessibilityLabel("Width")
    heightField.setAccessibilityLabel("Height")
    resolutionField.setAccessibilityLabel("Resolution")

    unitMenu.addItems(withTitles: DimensionUnit.absoluteUnits.map(\.rawValue))
    unitMenu.selectItem(withTitle: defaultUnit.rawValue)
    currentUnit = defaultUnit
    unitMenu.target = self
    unitMenu.action = #selector(unitChanged)

    orientationControl.segmentStyle = .rounded
    orientationControl.selectedSegment = 1
    orientationControl.target = self
    orientationControl.action = #selector(orientationChanged)

    resolutionUnitMenu.addItems(withTitles: NewDocumentResolutionUnit.allCases.map(\.title))
    resolutionUnitMenu.selectItem(at: 0)
    resolutionUnitMenu.target = self
    resolutionUnitMenu.action = #selector(resolutionUnitChanged)

    modeMenu.addItems(withTitles: DocumentColorMode.componentModes.map(\.title))
    modeMenu.target = self
    modeMenu.action = #selector(modeChanged)

    depthMenu.addItems(withTitles: ["8 bit", "16 bit", "32 bit"])
    depthMenu.menu?.autoenablesItems = false
    depthMenu.target = self
    depthMenu.action = #selector(depthChanged)

    backgroundMenu.addItems(withTitles: ["White", "Black", "Background Color", "Transparent", "Custom…"])
    backgroundMenu.target = self
    backgroundMenu.action = #selector(backgroundChanged)

    customColorWell.color = .white
    customColorWell.target = self
    customColorWell.action = #selector(customColorChanged)

    parMenu.addItems(withTitles: Self.parOptions.map(\.0))
    parMenu.selectItem(at: 0)

    profileLabel.font = .systemFont(ofSize: 11)
    profileLabel.textColor = PhotoshopDialogChrome.mutedText
    profileLabel.lineBreakMode = .byTruncatingMiddle

    advancedToggle.isBordered = false
    advancedToggle.font = .systemFont(ofSize: 11.5, weight: .semibold)
    advancedToggle.contentTintColor = PhotoshopDialogChrome.mutedText
    advancedToggle.target = self
    advancedToggle.action = #selector(toggleAdvanced)

    for (cat, btn) in tabButtons {
      btn.tag = NewDocumentCategory.allCases.firstIndex(of: cat) ?? 0
      btn.target = self
      btn.action = #selector(tabClicked(_:))
    }
    resetProfile()
  }

  private func buildLayout() {
    let root = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 610))

    // 1. Top Category Tab Bar (Photoshop 2026 horizontal category strip)
    let tabBar = NSView(frame: NSRect(x: 0, y: 566, width: 900, height: 44))
    tabBar.wantsLayer = true
    tabBar.layer?.backgroundColor = NSColor(srgbRed: 0.145, green: 0.145, blue: 0.145, alpha: 1).cgColor
    let tabStack = NSStackView()
    tabStack.orientation = .horizontal
    tabStack.alignment = .centerY
    tabStack.spacing = 18
    tabStack.frame = NSRect(x: 18, y: 6, width: 864, height: 32)
    for cat in NewDocumentCategory.allCases {
      if let btn = tabButtons[cat] { tabStack.addArrangedSubview(btn) }
    }
    tabBar.addSubview(tabStack)
    let tabLine = NSBox(frame: NSRect(x: 0, y: 565, width: 900, height: 1))
    tabLine.boxType = .separator

    // 2. Left Preset Browser Scroll Grid (568pt wide)
    let leftPane = NSView(frame: NSRect(x: 0, y: 52, width: 572, height: 513))
    leftPane.wantsLayer = true
    leftPane.layer?.backgroundColor = PhotoshopDialogChrome.surfaceBackground.cgColor

    let scroll = NSScrollView(frame: leftPane.bounds)
    scroll.hasVerticalScroller = true
    scroll.drawsBackground = false
    scroll.borderType = .noBorder
    gridDocumentView.frame = NSRect(x: 0, y: 0, width: 556, height: 500)
    scroll.documentView = gridDocumentView
    leftPane.addSubview(scroll)

    emptySavedLabel.font = .systemFont(ofSize: 12.5)
    emptySavedLabel.textColor = PhotoshopDialogChrome.mutedText
    emptySavedLabel.alignment = .center
    emptySavedLabel.lineBreakMode = .byWordWrapping
    emptySavedLabel.maximumNumberOfLines = 3
    emptySavedLabel.frame = NSRect(x: 60, y: 230, width: 452, height: 56)
    emptySavedLabel.isHidden = true
    leftPane.addSubview(emptySavedLabel)

    let verticalSep = NSBox(frame: NSRect(x: 572, y: 52, width: 1, height: 513))
    verticalSep.boxType = .separator

    // 3. Right Preset Details Inspector (327pt wide)
    let rightPane = NSView(frame: NSRect(x: 573, y: 52, width: 327, height: 513))
    rightPane.wantsLayer = true
    rightPane.layer?.backgroundColor = PhotoshopDialogChrome.windowBackground.cgColor

    let inspector = NSStackView()
    inspector.orientation = .vertical
    inspector.alignment = .leading
    inspector.spacing = 10
    inspector.translatesAutoresizingMaskIntoConstraints = false

    // Header row: PRESET DETAILS + Save Preset
    let headerRow = NSStackView()
    headerRow.orientation = .horizontal
    headerRow.alignment = .centerY
    let hdr = NSTextField(labelWithString: "PRESET DETAILS")
    hdr.font = .systemFont(ofSize: 11, weight: .bold)
    hdr.textColor = PhotoshopDialogChrome.mutedText
    let saveBtn = NSButton(title: "Save Preset…", target: self, action: #selector(savePresetClicked))
    saveBtn.bezelStyle = .rounded
    saveBtn.controlSize = .small
    let hdrSpacer = NSView()
    hdrSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
    headerRow.addArrangedSubview(hdr)
    headerRow.addArrangedSubview(hdrSpacer)
    headerRow.addArrangedSubview(saveBtn)
    inspector.addArrangedSubview(headerRow)
    headerRow.widthAnchor.constraint(equalTo: inspector.widthAnchor).isActive = true

    // Editable document name
    inspector.addArrangedSubview(nameField)
    nameField.widthAnchor.constraint(equalTo: inspector.widthAnchor).isActive = true

    // Width + Units row
    let wRow = NSStackView()
    wRow.orientation = .horizontal
    wRow.alignment = .centerY
    wRow.spacing = 8
    let wCol = labelledField("Width", widthField, width: 118)
    let uCol = labelledField("Units", unitMenu, width: 162)
    wRow.addArrangedSubview(wCol)
    wRow.addArrangedSubview(uCol)
    inspector.addArrangedSubview(wRow)

    // Height + Orientation row
    let hRow = NSStackView()
    hRow.orientation = .horizontal
    hRow.alignment = .centerY
    hRow.spacing = 8
    let hCol = labelledField("Height", heightField, width: 118)
    let oCol = labelledField("Orientation", orientationControl, width: 162)
    hRow.addArrangedSubview(hCol)
    hRow.addArrangedSubview(oCol)
    inspector.addArrangedSubview(hRow)

    // Artboards checkbox
    inspector.addArrangedSubview(artboardsCheck)

    // Resolution + unit row
    let resRow = NSStackView()
    resRow.orientation = .horizontal
    resRow.alignment = .centerY
    resRow.spacing = 8
    resRow.addArrangedSubview(labelledField("Resolution", resolutionField, width: 118))
    resRow.addArrangedSubview(labelledField(" ", resolutionUnitMenu, width: 162))
    inspector.addArrangedSubview(resRow)

    // Color Mode + Bit Depth row
    let modeRow = NSStackView()
    modeRow.orientation = .horizontal
    modeRow.alignment = .centerY
    modeRow.spacing = 8
    modeRow.addArrangedSubview(labelledField("Color Mode", modeMenu, width: 174))
    modeRow.addArrangedSubview(labelledField("Bit Depth", depthMenu, width: 106))
    inspector.addArrangedSubview(modeRow)

    // Background Contents + color swatch row
    let bgRow = NSStackView()
    bgRow.orientation = .horizontal
    bgRow.alignment = .bottom
    bgRow.spacing = 8
    bgRow.addArrangedSubview(labelledField("Background Contents", backgroundMenu, width: 224))
    customColorWell.translatesAutoresizingMaskIntoConstraints = false
    customColorWell.widthAnchor.constraint(equalToConstant: 56).isActive = true
    customColorWell.heightAnchor.constraint(equalToConstant: 24).isActive = true
    bgRow.addArrangedSubview(customColorWell)
    inspector.addArrangedSubview(bgRow)

    // Collapsible Advanced Options (Color Profile + Pixel Aspect Ratio)
    let advSep = NSBox()
    advSep.boxType = .separator
    inspector.addArrangedSubview(advSep)
    advSep.widthAnchor.constraint(equalTo: inspector.widthAnchor).isActive = true

    inspector.addArrangedSubview(advancedToggle)

    advancedBody.orientation = .vertical
    advancedBody.alignment = .leading
    advancedBody.spacing = 6
    advancedBody.addArrangedSubview(PhotoshopDialogChrome.label("Color Profile"))
    advancedBody.addArrangedSubview(profileLabel)
    profileLabel.widthAnchor.constraint(equalToConstant: 288).isActive = true
    let iccBtns = NSStackView(views: [
      { let b = NSButton(title: "Choose ICC…", target: self, action: #selector(chooseProfile)); b.controlSize = .small; return b }(),
      { let b = NSButton(title: "Reset", target: self, action: #selector(resetProfile)); b.controlSize = .small; return b }(),
    ])
    iccBtns.spacing = 8
    advancedBody.addArrangedSubview(iccBtns)
    advancedBody.addArrangedSubview(labelledField("Pixel Aspect Ratio", parMenu, width: 288))
    advancedBody.isHidden = true
    inspector.addArrangedSubview(advancedBody)

    rightPane.addSubview(inspector)
    NSLayoutConstraint.activate([
      inspector.topAnchor.constraint(equalTo: rightPane.topAnchor, constant: 16),
      inspector.leadingAnchor.constraint(equalTo: rightPane.leadingAnchor, constant: 18),
      inspector.trailingAnchor.constraint(equalTo: rightPane.trailingAnchor, constant: -18),
    ])

    // 4. Bottom Action Bar (Close / Create)
    let bottomSep = NSBox(frame: NSRect(x: 0, y: 51, width: 900, height: 1))
    bottomSep.boxType = .separator
    let footer = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 51))
    footer.wantsLayer = true
    footer.layer?.backgroundColor = NSColor(srgbRed: 0.145, green: 0.145, blue: 0.145, alpha: 1).cgColor

    let clipHint = NSTextField(labelWithString: clipboardProbe.map {
      "Clipboard image detected: \($0.width) × \($0.height) px @ \(Int($0.resolutionPPI.rounded())) ppi"
    } ?? "Select a preset or customize dimensions in Preset Details.")
    clipHint.font = .systemFont(ofSize: 11.5)
    clipHint.textColor = clipboardProbe != nil ? NSColor(srgbRed: 0.45, green: 0.72, blue: 1.0, alpha: 1) : PhotoshopDialogChrome.mutedText
    clipHint.frame = NSRect(x: 18, y: 17, width: 540, height: 18)
    footer.addSubview(clipHint)

    let closeBtn = NSButton(title: "Close", target: self, action: #selector(closeClicked))
    closeBtn.bezelStyle = .rounded
    closeBtn.keyEquivalent = "\u{1b}"
    closeBtn.frame = NSRect(x: 716, y: 11, width: 80, height: 28)

    let createBtn = NSButton(title: "Create", target: self, action: #selector(createClicked))
    createBtn.bezelStyle = .rounded
    createBtn.keyEquivalent = "\r"
    createBtn.bezelColor = PhotoshopDialogChrome.accentBlue
    createBtn.frame = NSRect(x: 804, y: 11, width: 80, height: 28)

    footer.addSubview(closeBtn)
    footer.addSubview(createBtn)

    root.addSubview(tabBar)
    root.addSubview(tabLine)
    root.addSubview(leftPane)
    root.addSubview(verticalSep)
    root.addSubview(rightPane)
    root.addSubview(bottomSep)
    root.addSubview(footer)

    panel.contentView = root
    panel.initialFirstResponder = createBtn
  }

  private func labelledField(_ title: String, _ control: NSView, width: CGFloat) -> NSStackView {
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 3
    let lbl = NSTextField(labelWithString: title)
    lbl.font = .systemFont(ofSize: 11)
    lbl.textColor = PhotoshopDialogChrome.mutedText
    control.translatesAutoresizingMaskIntoConstraints = false
    control.widthAnchor.constraint(equalToConstant: width).isActive = true
    stack.addArrangedSubview(lbl)
    stack.addArrangedSubview(control)
    return stack
  }

  // MARK: - Category & Preset Grid Management

  func selectCategory(_ category: NewDocumentCategory) {
    selectedCategory = category
    for (cat, btn) in tabButtons {
      let active = cat == category
      btn.contentTintColor = active ? .white : PhotoshopDialogChrome.mutedText
      btn.font = .systemFont(ofSize: 12, weight: active ? .bold : .medium)
    }
    rebuildGrid()
  }

  private func rebuildGrid() {
    gridDocumentView.subviews.forEach { $0.removeFromSuperview() }
    tileViews.removeAll()

    let presets = catalog.presets(for: selectedCategory, clipboard: clipboardProbe)
    emptySavedLabel.isHidden = !(selectedCategory == .saved && presets.isEmpty)

    let sectionTitle: String = switch selectedCategory {
    case .recent: "YOUR RECENT ITEMS (\(presets.count))"
    case .saved: "SAVED PRESETS (\(presets.count))"
    default: "BLANK DOCUMENT PRESETS (\(presets.count))"
    }
    let headerLabel = NSTextField(labelWithString: sectionTitle)
    headerLabel.font = .systemFont(ofSize: 10.5, weight: .semibold)
    headerLabel.textColor = PhotoshopDialogChrome.mutedText
    headerLabel.frame = NSRect(x: 16, y: 12, width: 520, height: 16)
    gridDocumentView.addSubview(headerLabel)

    let cols = 4
    let tileW: CGFloat = 128
    let tileH: CGFloat = 132
    let gap: CGFloat = 10
    let padX: CGFloat = 16
    let padTop: CGFloat = 36
    let rows = max(1, (presets.count + cols - 1) / cols)
    let totalH = max(513, padTop + 18 + CGFloat(rows) * tileH + CGFloat(max(0, rows - 1)) * gap)
    gridDocumentView.frame = NSRect(x: 0, y: 0, width: 556, height: totalH)

    for (idx, preset) in presets.enumerated() {
      let r = idx / cols
      let c = idx % cols
      let tile = NewDocumentPresetTileView(preset: preset, isSelected: preset.id == selectedPresetID)
      tile.frame = NSRect(
        x: padX + CGFloat(c) * (tileW + gap),
        y: padTop + CGFloat(r) * (tileH + gap),
        width: tileW,
        height: tileH
      )
      tile.onSelect = { [weak self] in self?.applyPreset(preset) }
      tile.onDoubleClick = { [weak self] in
        self?.applyPreset(preset)
        self?.createClicked()
      }
      tile.onDelete = { [weak self] in
        self?.catalog.deleteSavedPreset(id: preset.id)
        self?.rebuildGrid()
      }
      gridDocumentView.addSubview(tile)
      tileViews.append(tile)
    }
  }

  func applyPreset(_ preset: NewDocumentPreset) {
    selectedPresetID = preset.id
    for tile in tileViews {
      tile.isSelected = tile.preset.id == preset.id
    }

    currentUnit = preset.dimensionUnit
    unitMenu.selectItem(withTitle: preset.dimensionUnit.rawValue)
    widthField.stringValue = NewDocumentPreset.formatDim(preset.width)
    heightField.stringValue = NewDocumentPreset.formatDim(preset.height)
    orientationControl.selectedSegment = preset.width >= preset.height ? 1 : 0
    artboardsCheck.state = preset.artboards ? .on : .off

    let resDisplay = currentResUnit.fromPPI(preset.resolutionPPI)
    resolutionField.stringValue = NewDocumentPreset.formatDim(resDisplay)

    if let modeIndex = DocumentColorMode.componentModes.firstIndex(of: preset.resolvedColorMode) {
      modeMenu.selectItem(at: modeIndex)
    }
    let depthIdx = preset.resolvedDepth == .u8 ? 0 : preset.resolvedDepth == .u16 ? 1 : 2
    depthMenu.selectItem(at: depthIdx)
    modeChanged()
  }

  // MARK: - Control Actions

  @objc private func tabClicked(_ sender: NSButton) {
    let cats = NewDocumentCategory.allCases
    guard cats.indices.contains(sender.tag) else { return }
    selectCategory(cats[sender.tag])
  }

  @objc func unitChanged() {
    let next = DimensionUnit.absoluteUnits[max(0, unitMenu.indexOfSelectedItem)]
    let ppi = currentResolutionPPI()
    for field in [widthField, heightField] {
      guard let value = Double(field.stringValue), value.isFinite else { continue }
      let pixels = currentUnit.pixels(value, original: 1, resolution: ppi)
      field.stringValue = next.value(pixels, original: 1, resolution: ppi)
        .formatted(.number.precision(.fractionLength(0...4)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }
    currentUnit = next
  }

  @objc func orientationChanged() {
    let w = Double(widthField.stringValue) ?? 0
    let h = Double(heightField.stringValue) ?? 0
    let wantLandscape = orientationControl.selectedSegment == 1
    if (wantLandscape && h > w) || (!wantLandscape && w > h) {
      let tmp = widthField.stringValue
      widthField.stringValue = heightField.stringValue
      heightField.stringValue = tmp
    }
  }

  @objc private func resolutionUnitChanged() {
    let next = NewDocumentResolutionUnit(rawValue: resolutionUnitMenu.indexOfSelectedItem) ?? .pixelsPerInch
    let ppi = currentResolutionPPI()
    currentResUnit = next
    resolutionField.stringValue = NewDocumentPreset.formatDim(next.fromPPI(ppi))
  }

  @objc func modeChanged() {
    let m = selectedColorMode
    depthMenu.item(at: 2)?.isEnabled = m.depths.contains(.f32)
    if !m.depths.contains(selectedDepth) { depthMenu.selectItem(at: 1) }
    resetProfile()
  }

  @objc private func depthChanged() { resetProfile() }

  @objc private func backgroundChanged() {
    switch backgroundMenu.indexOfSelectedItem {
    case 0: customColorWell.color = .white
    case 1: customColorWell.color = .black
    case 2: customColorWell.color = NSColor(srgbRed: CGFloat(backgroundColor.r), green: CGFloat(backgroundColor.g), blue: CGFloat(backgroundColor.b), alpha: 1)
    case 3: customColorWell.color = .clear
    default: break
    }
  }

  @objc private func customColorChanged() {
    backgroundMenu.selectItem(at: 4)
  }

  @objc private func toggleAdvanced() {
    advancedExpanded.toggle()
    advancedBody.isHidden = !advancedExpanded
    advancedToggle.title = advancedExpanded ? "▾ Advanced Options" : "▸ Advanced Options"
  }

  @objc func resetProfile() {
    customProfile = nil
    let m = selectedColorMode
    let d = selectedDepth
    let space = (try? settings.profile(m, depth: d)).flatMap { CGColorSpace(iccData: $0 as CFData) }
    profileLabel.stringValue = "Working: "
      + (space.flatMap { NSColorSpace(cgColorSpace: $0)?.localizedName } ?? m.title)
      + (settings.policy(m) == .off ? " (untagged)" : "")
  }

  @objc private func chooseProfile() {
    let open = NSOpenPanel()
    open.canChooseDirectories = false
    open.allowsMultipleSelection = false
    open.allowedContentTypes = [UTType(filenameExtension: "icc"), UTType(filenameExtension: "icm")].compactMap { $0 }
    guard open.runModal() == .OK, let url = open.url else { return }
    do {
      let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max
      guard size <= ICCProfile.maximumBytes else { throw CraftError.invalid("ICC profiles are limited to 4 MiB.") }
      let data = try Data(contentsOf: url)
      try NativeModeProfile.validate(data, mode: selectedColorMode, depth: selectedDepth)
      customProfile = data
      profileLabel.stringValue = url.lastPathComponent
    } catch {
      NSApp.presentError(error)
    }
  }

  @objc private func savePresetClicked() {
    guard let w = Double(widthField.stringValue), let h = Double(heightField.stringValue),
          w.isFinite, h.isFinite, w > 0, h > 0
    else { return }
    let titleField = NSTextField(string: nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      ? "Custom \(NewDocumentPreset.formatDim(w))×\(NewDocumentPreset.formatDim(h))"
      : nameField.stringValue)
    titleField.translatesAutoresizingMaskIntoConstraints = false
    titleField.widthAnchor.constraint(equalToConstant: 240).isActive = true
    let row = PhotoshopDialogChrome.row(label: "Preset Name:", labelWidth: 90, control: titleField)
    let dlg = PhotoshopModalDialog(
      title: "Save Document Preset",
      content: row,
      okTitle: "Save Preset",
      minWidth: 360,
      initialFirstResponder: titleField
    )
    guard dlg.runModal() == .OK else { return }
    let presetName = titleField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    let preset = NewDocumentPreset(
      name: presetName.isEmpty ? "Custom Preset" : presetName,
      width: w,
      height: h,
      unit: currentUnit,
      resolutionPPI: currentResolutionPPI(),
      colorMode: selectedColorMode,
      depth: selectedDepth,
      artboards: artboardsCheck.state == .on,
      isCustom: true
    )
    catalog.saveCustomPreset(preset)
    selectCategory(.saved)
    applyPreset(preset)
  }

  @objc private func createClicked() {
    if NSApp.modalWindow === panel {
      NSApp.stopModal(withCode: .OK)
    } else {
      panel.close()
    }
  }

  @objc private func closeClicked() {
    if NSApp.modalWindow === panel {
      NSApp.stopModal(withCode: .cancel)
    } else {
      panel.close()
    }
  }

  func windowWillClose(_ notification: Notification) {
    if NSApp.modalWindow === panel {
      NSApp.stopModal(withCode: .cancel)
    }
  }

  // MARK: - Document Construction

  var selectedColorMode: DocumentColorMode {
    DocumentColorMode.componentModes[max(0, modeMenu.indexOfSelectedItem)]
  }

  var selectedDepth: PixelDepth {
    PixelDepth.allCases[max(0, depthMenu.indexOfSelectedItem)]
  }

  var selectedPixelAspectRatio: Double {
    let idx = max(0, min(Self.parOptions.count - 1, parMenu.indexOfSelectedItem))
    return Self.parOptions[idx].1
  }

  private func currentResolutionPPI() -> Double {
    let entered = Double(resolutionField.stringValue) ?? 72
    let valid = entered.isFinite && entered > 0 ? entered : 72
    return currentResUnit.toPPI(valid)
  }

  func buildDocument(fallbackName: String) throws -> CraftDocument {
    guard let widthValue = Double(widthField.stringValue),
          let heightValue = Double(heightField.stringValue),
          let resEntered = Double(resolutionField.stringValue),
          resEntered.isFinite, resEntered > 0
    else {
      throw CraftError.invalid("Enter valid dimensions and resolution.")
    }
    let resolution = currentResUnit.toPPI(resEntered)
    let widthPixels = currentUnit.pixels(widthValue, original: 1, resolution: resolution)
    let heightPixels = currentUnit.pixels(heightValue, original: 1, resolution: resolution)
    if currentUnit == .pixels, widthPixels.rounded() != widthPixels || heightPixels.rounded() != heightPixels {
      throw CraftError.invalid("Enter whole-number pixel dimensions.")
    }
    guard (1...Double(Surface.maxDimension)).contains(widthPixels.rounded()),
          (1...Double(Surface.maxDimension)).contains(heightPixels.rounded())
    else {
      throw CraftError.invalid("Enter dimensions up to \(Surface.maxDimension) pixels per side.")
    }
    let width = Int(widthPixels.rounded())
    let height = Int(heightPixels.rounded())
    let rawName = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    let docName = rawName.isEmpty ? fallbackName : rawName

    let fill: Pixel = switch backgroundMenu.indexOfSelectedItem {
    case 0: .white
    case 1: .black
    case 2: backgroundColor
    case 3: .clear
    default:
      if let c = customColorWell.color.usingColorSpace(.sRGB) {
        Pixel(Float(c.redComponent), Float(c.greenComponent), Float(c.blueComponent), 1)
      } else {
        .white
      }
    }

    let isArtboard = artboardsCheck.state == .on
    var result = try CraftNSDocument.blankModel(
      width: width,
      height: height,
      depth: selectedDepth,
      background: isArtboard ? .clear : fill,
      name: docName,
      mode: selectedColorMode,
      profile: customProfile ?? settings.profile(selectedColorMode, depth: selectedDepth),
      resolution: resolution
    )
    if customProfile == nil, settings.policy(selectedColorMode) == .off {
      result.profileIsUntagged = true
    }
    if isArtboard {
      let existingIDs = result.layers.map(\.id)
      var boardDoc = result
      try Command.artboard(.create(
        name: "Artboard 1",
        bounds: IntRect(x: 0, y: 0, width: width, height: height),
        background: fill,
        children: existingIDs
      )).apply(to: &boardDoc)
      result = boardDoc
    }

    // Record custom/preset dimensions in Recent tab (skipping ephemeral Clipboard preset).
    if selectedPresetID != "clipboard" {
      catalog.recordRecent(NewDocumentPreset(
        name: "\(NewDocumentPreset.formatDim(widthValue)) × \(NewDocumentPreset.formatDim(heightValue))",
        width: widthValue,
        height: heightValue,
        unit: currentUnit,
        resolutionPPI: resolution,
        colorMode: selectedColorMode,
        depth: selectedDepth,
        artboards: artboardsCheck.state == .on
      ))
    }
    return result
  }

  func runModal() -> NSApplication.ModalResponse {
    panel.center()
    let resp = NSApp.runModal(for: panel)
    panel.orderOut(nil)
    return resp
  }
}

/// Top-left flipped NSView so preset grid rows lay out top-to-bottom inside NSScrollView.
private final class FlippedDocumentView: NSView {
  override var isFlipped: Bool { true }
}
