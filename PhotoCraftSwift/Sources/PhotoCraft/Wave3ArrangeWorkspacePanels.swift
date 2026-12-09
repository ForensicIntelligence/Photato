import AppKit
import Observation
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

// MARK: - Step 1025: Window > Arrange Multi-Document Layouts & Match View

enum DocumentWindowArrangeLayout: String, CaseIterable, Sendable {
  case tileAllVertically = "Tile All Vertically"
  case tileAllHorizontally = "Tile All Horizontally"
  case twoUpHorizontal = "2-up Horizontal"
  case twoUpVertical = "2-up Vertical"
  case threeUpHorizontal = "3-up Horizontal"
  case threeUpVertical = "3-up Vertical"
  case threeUpStacked = "3-up Stacked"
  case fourUp = "4-up"
  case sixUp = "6-up"
  case cascade = "Cascade"
  case tile = "Tile"

  /// Pure deterministic layout geometry for `count` document windows within `area`.
  static func frames(for layout: Self, count: Int, in area: NSRect) -> [NSRect] {
    guard count > 0, area.width > 0, area.height > 0 else { return [] }
    switch layout {
    case .tileAllVertically:
      return gridFrames(rows: 1, cols: count, count: count, in: area)
    case .tileAllHorizontally:
      return gridFrames(rows: count, cols: 1, count: count, in: area)
    case .twoUpVertical:
      return gridFrames(rows: 1, cols: min(2, count), count: count, in: area)
    case .twoUpHorizontal:
      return gridFrames(rows: min(2, count), cols: 1, count: count, in: area)
    case .threeUpVertical:
      return gridFrames(rows: 1, cols: min(3, count), count: count, in: area)
    case .threeUpHorizontal:
      return gridFrames(rows: min(3, count), cols: 1, count: count, in: area)
    case .threeUpStacked:
      if count == 1 { return [area] }
      let leftW = floor(area.width * 0.5)
      let rightW = area.width - leftW
      let topH = floor(area.height * 0.5)
      let botH = area.height - topH
      var rects = [
        NSRect(x: area.minX, y: area.minY, width: leftW, height: area.height),
        NSRect(x: area.minX + leftW, y: area.minY + botH, width: rightW, height: topH),
      ]
      if count >= 3 {
        rects.append(NSRect(x: area.minX + leftW, y: area.minY, width: rightW, height: botH))
      }
      while rects.count < count { rects.append(rects[rects.count % 3]) }
      return rects
    case .fourUp:
      return gridFrames(rows: 2, cols: 2, count: count, in: area)
    case .sixUp:
      return gridFrames(rows: 2, cols: 3, count: count, in: area)
    case .tile:
      let cols = max(1, Int(ceil(sqrt(Double(count)))))
      let rows = max(1, Int(ceil(Double(count) / Double(cols))))
      return gridFrames(rows: rows, cols: cols, count: count, in: area)
    case .cascade:
      let step: CGFloat = 28
      let w = max(320, area.width * 0.72)
      let h = max(240, area.height * 0.72)
      return (0..<count).map { i in
        let dx = CGFloat(i % 8) * step
        let dy = CGFloat(i % 8) * step
        return NSRect(
          x: min(area.maxX - w, area.minX + dx),
          y: max(area.minY, area.maxY - h - dy),
          width: w, height: h)
      }
    }
  }

  private static func gridFrames(rows: Int, cols: Int, count: Int, in area: NSRect) -> [NSRect] {
    let r = max(1, rows)
    let c = max(1, cols)
    let cellW = floor(area.width / CGFloat(c))
    let cellH = floor(area.height / CGFloat(r))
    var result: [NSRect] = []
    for i in 0..<count {
      let slot = i % (r * c)
      let row = slot / c
      let col = slot % c
      let x = area.minX + CGFloat(col) * cellW
      let y = area.maxY - CGFloat(row + 1) * cellH
      let w = col == c - 1 ? area.maxX - x : cellW
      let h = row == r - 1 ? (y - area.minY + cellH) : cellH
      result.append(NSRect(x: x, y: row == r - 1 ? area.minY : y, width: w, height: h))
    }
    return result
  }
}

@MainActor extension DocumentWindows {
  func arrange(_ layout: DocumentWindowArrangeLayout) {
    guard canChangeDocument else { return }
    let docs = groups.flatMap { $0.workspace.documents }
    guard !docs.isEmpty else { return }
    floatAll()
    let floatingGroups = groups.filter { $0.workspace.floating }
    let screenArea = (applicationFrame?.window?.screen ?? NSScreen.main)?.visibleFrame
      ?? NSRect(x: 40, y: 40, width: 1360, height: 860)
    let frames = DocumentWindowArrangeLayout.frames(for: layout, count: floatingGroups.count, in: screenArea)
    for (group, rect) in zip(floatingGroups, frames) {
      group.window?.setFrame(rect, display: true)
      group.window?.orderFront(nil)
    }
    if let active = activeDocument {
      group(for: active)?.window?.makeKeyAndOrderFront(nil)
    }
  }

  func matchView(zoom: Bool, location: Bool, rotation: Bool) {
    guard let source = activeDocument?.store else { return }
    let allDocs = groups.flatMap { $0.workspace.documents }
    for doc in allDocs where doc.store !== source {
      if zoom {
        doc.store.setZoom(source.effectiveZoom, center: false, resizeFloatingWindow: false)
      }
      if location {
        doc.store.pan = source.pan
      }
      if rotation {
        doc.store.canvasRotationDegrees = source.canvasRotationDegrees
      }
    }
  }
}

// MARK: - Shared Style & Tool Preset Stores (Step 1026)

@MainActor @Observable final class TypeStylePresetStore {
  static let shared = TypeStylePresetStore()
  var characterStyles: [NamedCharacterStyle] = [
    NamedCharacterStyle(name: "Basic Paragraph", style: TypeStyle()),
    NamedCharacterStyle(name: "Heading", style: {
      var s = TypeStyle(); s.size = 48; s.tracking = -10; return s
    }()),
    NamedCharacterStyle(name: "Caption", style: {
      var s = TypeStyle(); s.size = 14; return s
    }()),
  ]
  var paragraphStyles: [NamedParagraphStyle] = [
    NamedParagraphStyle(name: "Basic Paragraph", paragraph: TypeParagraph()),
    NamedParagraphStyle(name: "Centered Title", paragraph: {
      var p = TypeParagraph(); p.alignment = .center; p.spaceAfter = 12; return p
    }()),
  ]
  private let defaultsKey = "photato.defaultTypeStyles.v1"

  struct Bundle: Codable {
    var characterStyles: [NamedCharacterStyle]
    var paragraphStyles: [NamedParagraphStyle]
  }

  func saveDefaults(to defaults: UserDefaults = .standard) throws {
    let data = try JSONEncoder().encode(Bundle(characterStyles: characterStyles, paragraphStyles: paragraphStyles))
    defaults.set(data, forKey: defaultsKey)
  }

  func loadDefaults(from defaults: UserDefaults = .standard) {
    guard let data = defaults.data(forKey: defaultsKey),
      let decoded = try? JSONDecoder().decode(Bundle.self, from: data)
    else { return }
    if !decoded.characterStyles.isEmpty { characterStyles = decoded.characterStyles }
    if !decoded.paragraphStyles.isEmpty { paragraphStyles = decoded.paragraphStyles }
  }
}

@MainActor @Observable final class ToolPresetStore {
  static let shared = ToolPresetStore()
  var presets: [ToolPresetItem] = [
    ToolPresetItem(name: "Soft Round Brush 24px", toolID: EditorTool.brush.rawValue, brushSize: 24, brushOpacity: 1.0, brushHardness: 0.2),
    ToolPresetItem(name: "Hard Sketch Pencil 6px", toolID: EditorTool.pencil.rawValue, brushSize: 6, brushOpacity: 1.0, brushHardness: 1.0),
    ToolPresetItem(name: "Soft Eraser 40px", toolID: EditorTool.eraser.rawValue, brushSize: 40, brushOpacity: 0.85, brushHardness: 0.15),
  ]

  func capture(from store: EditorStore, name: String) -> ToolPresetItem {
    let item = ToolPresetItem(
      name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "\(store.tool.rawValue) Preset" : name,
      toolID: store.tool.rawValue,
      brushSize: store.brush.size,
      brushOpacity: Double(store.brush.opacity),
      brushHardness: Double(store.brush.hardness),
      color: store.brush.color)
    presets.append(item)
    return item
  }

  func apply(_ preset: ToolPresetItem, to store: EditorStore) {
    if let tool = EditorTool(rawValue: preset.toolID) {
      store.tool = tool
      store.unavailableToolID = nil
    }
    store.brush.size = max(0.5, min(5000.0, preset.brushSize))
    store.brush.opacity = max(0.01, min(1.0, Float(preset.brushOpacity)))
    store.brush.hardness = max(0, min(1, Float(preset.brushHardness)))
    if let color = preset.color {
      store.brush.color = color
    }
    store.status = "Applied tool preset “\(preset.name)”"
  }
}

// MARK: - Histogram Math

struct HistogramData: Equatable, Sendable {
  var red: [Int]
  var green: [Int]
  var blue: [Int]
  var lum: [Int]
  var pixelCount: Int
  var meanLum: Double
  var stdDevLum: Double
  var medianLum: Int

  static func compute(from image: CGImage?) -> HistogramData {
    var r = [Int](repeating: 0, count: 256)
    var g = [Int](repeating: 0, count: 256)
    var b = [Int](repeating: 0, count: 256)
    var l = [Int](repeating: 0, count: 256)
    guard let image, image.width > 0, image.height > 0 else {
      return HistogramData(red: r, green: g, blue: b, lum: l, pixelCount: 0, meanLum: 0, stdDevLum: 0, medianLum: 0)
    }
    let w = min(image.width, 256)
    let h = min(image.height, 256)
    var buf = [UInt8](repeating: 0, count: w * h * 4)
    let cs = CGColorSpaceCreateDeviceRGB()
    if let ctx = CGContext(
      data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
      space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    {
      ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    }
    let total = w * h
    var sum = 0.0
    var sumSq = 0.0
    for i in 0..<total {
      let rv = Int(buf[i * 4])
      let gv = Int(buf[i * 4 + 1])
      let bv = Int(buf[i * 4 + 2])
      let lv = min(255, max(0, Int((0.2126 * Double(rv) + 0.7152 * Double(gv) + 0.0722 * Double(bv)).rounded())))
      r[rv] += 1; g[gv] += 1; b[bv] += 1; l[lv] += 1
      sum += Double(lv)
      sumSq += Double(lv * lv)
    }
    let mean = total > 0 ? sum / Double(total) : 0
    let variance = total > 0 ? max(0, sumSq / Double(total) - mean * mean) : 0
    var cum = 0
    var median = 0
    for i in 0..<256 {
      cum += l[i]
      if cum * 2 >= total { median = i; break }
    }
    return HistogramData(red: r, green: g, blue: b, lum: l, pixelCount: image.width * image.height, meanLum: mean, stdDevLum: sqrt(variance), medianLum: median)
  }
}

// MARK: - Step 1026 Floating Utility Panels

struct HistogramPanelView: View {
  @Bindable var documents: DocumentWindows
  @State private var channel = 0 // 0=RGB, 1=Red, 2=Green, 3=Blue, 4=Luminosity
  var body: some View {
    if let store = documents.activeDocument?.store {
      let data = HistogramData.compute(from: store.image)
      VStack(alignment: .leading, spacing: 8) {
        Picker("Channel", selection: $channel) {
          Text("RGB").tag(0); Text("Red").tag(1); Text("Green").tag(2); Text("Blue").tag(3); Text("Luminosity").tag(4)
        }.pickerStyle(.menu).controlSize(.small)
        Canvas { ctx, size in
          let bins: [Int] = switch channel {
          case 1: data.red
          case 2: data.green
          case 3: data.blue
          case 4: data.lum
          default: (0..<256).map { max(data.red[$0], max(data.green[$0], data.blue[$0])) }
          }
          let peak = max(1, bins.max() ?? 1)
          let barColor: Color = switch channel {
          case 1: .red
          case 2: .green
          case 3: .blue
          default: .white.opacity(0.85)
          }
          var path = Path()
          path.move(to: CGPoint(x: 0, y: size.height))
          for i in 0..<256 {
            let x = CGFloat(i) / 255.0 * size.width
            let y = size.height * (1.0 - CGFloat(bins[i]) / CGFloat(peak))
            path.addLine(to: CGPoint(x: x, y: y))
          }
          path.addLine(to: CGPoint(x: size.width, y: size.height))
          path.closeSubpath()
          ctx.fill(path, with: .color(barColor))
        }
        .frame(height: 110)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 4))
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 3) {
          GridRow {
            Text(String(format: "Mean: %.1f", data.meanLum))
            Text("Median: \(data.medianLum)")
          }
          GridRow {
            Text(String(format: "Std Dev: %.1f", data.stdDevLum))
            Text("Pixels: \(data.pixelCount)")
          }
        }.font(.system(size: 10, design: .monospaced))
      }.padding(12).frame(minWidth: 260, minHeight: 200)
    } else {
      Text("Open an image to inspect its Histogram.").padding(24)
    }
  }
}

struct InfoPanelView: View {
  @Bindable var documents: DocumentWindows
  var body: some View {
    if let store = documents.activeDocument?.store {
      let px = store.hoverSampledPixel ?? store.brush.color
      let r = Int((unit(px.r) * 255).rounded())
      let g = Int((unit(px.g) * 255).rounded())
      let b = Int((unit(px.b) * 255).rounded())
      let k = 1.0 - max(Double(unit(px.r)), max(Double(unit(px.g)), Double(unit(px.b))))
      let denom = max(1e-5, 1.0 - k)
      let c = Int(((1.0 - Double(unit(px.r)) - k) / denom * 100).rounded())
      let m = Int(((1.0 - Double(unit(px.g)) - k) / denom * 100).rounded())
      let y = Int(((1.0 - Double(unit(px.b)) - k) / denom * 100).rounded())
      let kp = Int((k * 100).rounded())
      let pt = store.hoverDocumentPoint ?? .zero
      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 16) {
          VStack(alignment: .leading, spacing: 2) {
            Text("RGB").font(.caption.weight(.semibold))
            Text("R: \(r)   G: \(g)   B: \(b)").font(.system(size: 11, design: .monospaced))
          }
          Divider().frame(height: 30)
          VStack(alignment: .leading, spacing: 2) {
            Text("CMYK").font(.caption.weight(.semibold))
            Text("C:\(c)% M:\(m)% Y:\(y)% K:\(kp)%").font(.system(size: 11, design: .monospaced))
          }
        }
        Divider()
        HStack(spacing: 16) {
          Text(String(format: "X: %.1f px  Y: %.1f px", pt.x, pt.y))
          Text("W: \(store.document.width)  H: \(store.document.height)")
        }.font(.system(size: 11, design: .monospaced))
        Divider()
        Text("Doc: \(store.document.colorMode.rawValue.uppercased()) · \(store.document.layers.count) layer(s) · \(Int(store.document.pixelsPerInch)) ppi · \(CanvasViewport.percentage(store.effectiveZoom))")
          .font(.caption).foregroundStyle(.secondary)
      }.padding(12).frame(minWidth: 280, minHeight: 150)
    } else {
      Text("Open an image to view Info.").padding(24)
    }
  }
}

struct NavigatorPanelView: View {
  @Bindable var documents: DocumentWindows
  var body: some View {
    if let store = documents.activeDocument?.store {
      VStack(spacing: 10) {
        ZStack {
          Color.black.opacity(0.35)
          if let cg = store.image {
            Image(nsImage: NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
              .resizable().aspectRatio(contentMode: .fit).padding(6)
          }
        }.frame(minHeight: 130).clipShape(RoundedRectangle(cornerRadius: 4))
        HStack(spacing: 8) {
          Text(CanvasViewport.percentage(store.effectiveZoom))
            .font(.system(size: 11, design: .monospaced)).frame(width: 56, alignment: .leading)
          Button("-") { store.setZoom(max(0.05, store.effectiveZoom * 0.5), center: false, resizeFloatingWindow: false) }.controlSize(.small)
          Slider(
            value: Binding(
              get: { log2(max(0.05, min(32.0, store.effectiveZoom))) },
              set: { store.setZoom(pow(2.0, $0), center: false, resizeFloatingWindow: false) }),
            in: -4...5)
          Button("+") { store.setZoom(min(32.0, store.effectiveZoom * 2.0), center: false, resizeFloatingWindow: false) }.controlSize(.small)
        }
      }.padding(12).frame(minWidth: 240, minHeight: 200)
    } else {
      Text("Open an image to use Navigator.").padding(24)
    }
  }
}

struct NotesPanelView: View {
  @Bindable var documents: DocumentWindows
  @State private var draftText = ""
  @State private var selectedID: UUID?
  var body: some View {
    if let store = documents.activeDocument?.store {
      VStack(alignment: .leading, spacing: 8) {
        List(selection: $selectedID) {
          ForEach(store.documentNotes) { note in
            VStack(alignment: .leading, spacing: 2) {
              Text("\(note.author) (\(Int(note.x)), \(Int(note.y)))").font(.caption).foregroundStyle(.secondary)
              Text(note.text).lineLimit(3)
            }.tag(note.id)
          }
        }.frame(minHeight: 120)
        TextField("New note text…", text: $draftText)
        HStack {
          Button("Add Note") {
            let trimmed = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            store.documentNotes.append(DocumentNote(text: trimmed))
            store.viewOverlays.notes = true
            draftText = ""
          }
          Button("Delete") {
            if let id = selectedID { store.documentNotes.removeAll { $0.id == id }; selectedID = nil }
          }.disabled(selectedID == nil)
          Spacer()
          Button("Clear All") { store.documentNotes.removeAll(); selectedID = nil }
            .disabled(store.documentNotes.isEmpty)
        }.controlSize(.small)
      }.padding(12).frame(minWidth: 280, minHeight: 240)
    } else {
      Text("Open an image to manage Notes.").padding(24)
    }
  }
}

struct MeasurementLogPanelView: View {
  @Bindable var documents: DocumentWindows
  @State private var selectedID: UUID?
  var body: some View {
    if let store = documents.activeDocument?.store {
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Text("Scale: \(String(format: "%.2f", store.measurementScale.pixelLength)) px = \(String(format: "%.2f", store.measurementScale.logicalLength)) \(store.measurementScale.logicalUnits)")
            .font(.caption).foregroundStyle(.secondary)
          Spacer()
          Button("Export CSV…") {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "MeasurementLog.csv"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            let lines = [MeasurementRecord.csvHeader()] + store.measurementLog.map { $0.csvRow() }
            try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
          }.disabled(store.measurementLog.isEmpty)
          Button("Clear") { store.measurementLog.removeAll() }.disabled(store.measurementLog.isEmpty)
        }.controlSize(.small)
        List(selection: $selectedID) {
          ForEach(store.measurementLog) { rec in
            HStack {
              Text(rec.label).frame(width: 110, alignment: .leading)
              Text(String(format: "Area: %.1f %@", rec.areaLogical, rec.scaleUnits))
              Text(String(format: "Perim: %.1f", rec.perimeterLogical))
              Text(String(format: "Mean: %.1f", rec.grayMean))
              Text("Count: \(rec.count)")
            }.font(.system(size: 10, design: .monospaced)).tag(rec.id)
          }
        }.frame(minHeight: 130)
      }.padding(12).frame(minWidth: 460, minHeight: 220)
    } else {
      Text("Open an image to record measurements.").padding(24)
    }
  }
}

struct CharacterStylesPanelView: View {
  @Bindable var documents: DocumentWindows
  @Bindable var styles = TypeStylePresetStore.shared
  @State private var newName = "Character Style"
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      List {
        ForEach(styles.characterStyles) { item in
          HStack {
            VStack(alignment: .leading) {
              Text(item.name).fontWeight(.medium)
              Text("\(item.style.font) · \(Int(item.style.size)) pt").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Apply") {
              if let store = documents.activeDocument?.store {
                store.fontName = item.style.font
                store.fontSize = item.style.size
                store.status = "Applied character style “\(item.name)”"
              }
            }.controlSize(.small)
          }
        }
      }.frame(minHeight: 130)
      HStack {
        TextField("Style name", text: $newName)
        Button("Save") {
          var s = TypeStyle()
          if let store = documents.activeDocument?.store {
            s.font = store.fontName
            s.size = store.fontSize
            s.color = store.brush.color
          }
          styles.characterStyles.append(NamedCharacterStyle(name: newName, style: s))
        }.controlSize(.small)
      }
    }.padding(12).frame(minWidth: 270, minHeight: 230)
  }
}

struct ParagraphStylesPanelView: View {
  @Bindable var documents: DocumentWindows
  @Bindable var styles = TypeStylePresetStore.shared
  @State private var newName = "Paragraph Style"
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      List {
        ForEach(styles.paragraphStyles) { item in
          HStack {
            VStack(alignment: .leading) {
              Text(item.name).fontWeight(.medium)
              Text("Align: \(item.paragraph.alignment.rawValue) · Space After: \(Int(item.paragraph.spaceAfter))").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Apply") {
              if let store = documents.activeDocument?.store {
                store.status = "Applied paragraph style “\(item.name)”"
              }
            }.controlSize(.small)
          }
        }
      }.frame(minHeight: 130)
      HStack {
        TextField("Style name", text: $newName)
        Button("Save") {
          styles.paragraphStyles.append(NamedParagraphStyle(name: newName, paragraph: TypeParagraph()))
        }.controlSize(.small)
      }
    }.padding(12).frame(minWidth: 270, minHeight: 230)
  }
}

struct ToolPresetsPanelView: View {
  @Bindable var documents: DocumentWindows
  @Bindable var storePresets = ToolPresetStore.shared
  @State private var presetName = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      List {
        ForEach(storePresets.presets) { preset in
          HStack {
            VStack(alignment: .leading) {
              Text(preset.name).fontWeight(.medium)
              Text("\(preset.toolID) · \(Int(preset.brushSize)) px · \(Int(preset.brushOpacity * 100))%").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Apply") {
              if let store = documents.activeDocument?.store {
                storePresets.apply(preset, to: store)
              }
            }.controlSize(.small)
          }
        }
      }.frame(minHeight: 130)
      HStack {
        TextField("Preset name", text: $presetName)
        Button("New Preset") {
          if let store = documents.activeDocument?.store {
            _ = storePresets.capture(from: store, name: presetName)
            presetName = ""
          }
        }.controlSize(.small)
      }
    }.padding(12).frame(minWidth: 280, minHeight: 230)
  }
}

struct ModifierKeysPanelView: View {
  @State private var shiftOn = false
  @State private var optionOn = false
  @State private var commandOn = false
  @State private var controlOn = false
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Modifier Keys").font(.headline)
      Text("Quick reference and touch toggles for canvas tool modifiers.").font(.caption).foregroundStyle(.secondary)
      HStack(spacing: 6) {
        Toggle("⇧ Shift", isOn: $shiftOn).toggleStyle(.button)
        Toggle("⌥ Option", isOn: $optionOn).toggleStyle(.button)
        Toggle("⌘ Cmd", isOn: $commandOn).toggleStyle(.button)
        Toggle("⌃ Ctrl", isOn: $controlOn).toggleStyle(.button)
      }.controlSize(.small)
      Text("Shift: Constrain/Add · Option: Subtract/Sample · Cmd: Move/Unsnap")
        .font(.caption2).foregroundStyle(.secondary)
    }.padding(12).frame(minWidth: 300, minHeight: 120)
  }
}

// MARK: - AppDelegate Actions & Menu Validation (Wave 3: Steps 1025 & 1026)

@MainActor extension AppDelegate {
  private func makeUtilityPanel<V: View>(
    title: String, size: NSSize, origin: NSPoint, rootView: V
  ) -> NSWindowController {
    let panel = FloatingPanelWindow(
      contentRect: NSRect(origin: origin, size: size),
      styleMask: [.titled, .closable, .resizable, .utilityWindow],
      backing: .buffered, defer: false)
    panel.title = title
    panel.isReleasedWhenClosed = false
    panel.isFloatingPanel = true
    panel.hidesOnDeactivate = true
    panel.documents = controller.documentWindows
    panel.contentView = NSHostingView(rootView: rootView)
    panel.appearance = NSAppearance(named: .darkAqua)
    panel.tabbingMode = .disallowed
    return NSWindowController(window: panel)
  }

  @objc func arrangeDocumentWindows(_ sender: NSMenuItem) {
    guard let layout = DocumentWindowArrangeLayout(rawValue: sender.title) else { return }
    controller.documentWindows.arrange(layout)
  }

  @objc func newWindowForActiveDocument() {
    guard let doc = controller.currentDocument as? CraftNSDocument else { return }
    let copyDoc = CraftNSDocument(model: doc.store.document)
    copyDoc.displayName = doc.displayName + " (View)"
    copyDoc.store.zoom = doc.store.zoom
    copyDoc.store.pan = doc.store.pan
    controller.addDocument(copyDoc)
    controller.documentWindows.present(copyDoc)
  }

  @objc func matchZoomWindows() { controller.documentWindows.matchView(zoom: true, location: false, rotation: false) }
  @objc func matchLocationWindows() { controller.documentWindows.matchView(zoom: false, location: true, rotation: false) }
  @objc func matchRotationWindows() { controller.documentWindows.matchView(zoom: false, location: false, rotation: true) }
  @objc func matchAllWindows() { controller.documentWindows.matchView(zoom: true, location: true, rotation: true) }

  @objc func showHistogramPanel() {
    if histogramWindow == nil {
      histogramWindow = makeUtilityPanel(
        title: "Histogram", size: NSSize(width: 290, height: 220), origin: NSPoint(x: 200, y: 420),
        rootView: HistogramPanelView(documents: controller.documentWindows))
    }
    toggleFloatingWindow(histogramWindow)
  }

  @objc func showInfoPanel() {
    if infoWindow == nil {
      infoWindow = makeUtilityPanel(
        title: "Info", size: NSSize(width: 300, height: 170), origin: NSPoint(x: 220, y: 380),
        rootView: InfoPanelView(documents: controller.documentWindows))
    }
    toggleFloatingWindow(infoWindow)
  }

  @objc func showNavigatorPanel() {
    if navigatorWindow == nil {
      navigatorWindow = makeUtilityPanel(
        title: "Navigator", size: NSSize(width: 270, height: 230), origin: NSPoint(x: 240, y: 340),
        rootView: NavigatorPanelView(documents: controller.documentWindows))
    }
    toggleFloatingWindow(navigatorWindow)
  }

  @objc func showNotesPanel() {
    if notesWindow == nil {
      notesWindow = makeUtilityPanel(
        title: "Notes", size: NSSize(width: 310, height: 270), origin: NSPoint(x: 260, y: 300),
        rootView: NotesPanelView(documents: controller.documentWindows))
    }
    toggleFloatingWindow(notesWindow)
  }

  @objc func showMeasurementLogPanel() {
    if measurementLogWindow == nil {
      measurementLogWindow = makeUtilityPanel(
        title: "Measurement Log", size: NSSize(width: 520, height: 260), origin: NSPoint(x: 180, y: 180),
        rootView: MeasurementLogPanelView(documents: controller.documentWindows))
    }
    toggleFloatingWindow(measurementLogWindow)
  }

  @objc func showCharacterStylesPanel() {
    if characterStylesWindow == nil {
      characterStylesWindow = makeUtilityPanel(
        title: "Character Styles", size: NSSize(width: 290, height: 260), origin: NSPoint(x: 280, y: 320),
        rootView: CharacterStylesPanelView(documents: controller.documentWindows))
    }
    toggleFloatingWindow(characterStylesWindow)
  }

  @objc func showParagraphStylesPanel() {
    if paragraphStylesWindow == nil {
      paragraphStylesWindow = makeUtilityPanel(
        title: "Paragraph Styles", size: NSSize(width: 290, height: 260), origin: NSPoint(x: 300, y: 280),
        rootView: ParagraphStylesPanelView(documents: controller.documentWindows))
    }
    toggleFloatingWindow(paragraphStylesWindow)
  }

  @objc func showToolPresetsPanel() {
    if toolPresetsWindow == nil {
      toolPresetsWindow = makeUtilityPanel(
        title: "Tool Presets", size: NSSize(width: 300, height: 260), origin: NSPoint(x: 320, y: 240),
        rootView: ToolPresetsPanelView(documents: controller.documentWindows))
    }
    toggleFloatingWindow(toolPresetsWindow)
  }

  @objc func showModifierKeysPanel() {
    if modifierKeysWindow == nil {
      modifierKeysWindow = makeUtilityPanel(
        title: "Modifier Keys", size: NSSize(width: 330, height: 140), origin: NSPoint(x: 160, y: 140),
        rootView: ModifierKeysPanelView())
    }
    toggleFloatingWindow(modifierKeysWindow)
  }

  @objc func toggleOptionsBar() {
    controller.workspaces.layout.visibility.options.toggle()
  }

  @objc func toggleToolsBar() {
    controller.workspaces.layout.visibility.tools.toggle()
  }

  private func toggleFloatingWindow(_ windowController: NSWindowController?) {
    guard let wc = windowController, let win = wc.window else { return }
    if win.isVisible {
      win.orderOut(nil)
    } else {
      wc.showWindow(nil)
    }
  }

  func validateWave3Menu(_ item: NSMenuItem) -> Bool? {
    let windows = controller.documentWindows
    let docCount = windows.groups.flatMap { $0.workspace.documents }.count
    switch item.action {
    case #selector(arrangeDocumentWindows(_:)):
      return docCount > 0 && windows.canChangeDocument
    case #selector(newWindowForActiveDocument):
      return store != nil && windows.canChangeDocument
    case #selector(matchZoomWindows), #selector(matchLocationWindows),
      #selector(matchRotationWindows), #selector(matchAllWindows):
      return docCount > 1 && windows.canChangeDocument
    case #selector(showHistogramPanel):
      item.state = histogramWindow?.window?.isVisible == true ? .on : .off
      return true
    case #selector(showInfoPanel):
      item.state = infoWindow?.window?.isVisible == true ? .on : .off
      return true
    case #selector(showNavigatorPanel):
      item.state = navigatorWindow?.window?.isVisible == true ? .on : .off
      return true
    case #selector(showNotesPanel):
      item.state = notesWindow?.window?.isVisible == true ? .on : .off
      return true
    case #selector(showMeasurementLogPanel):
      item.state = measurementLogWindow?.window?.isVisible == true ? .on : .off
      return true
    case #selector(showCharacterStylesPanel):
      item.state = characterStylesWindow?.window?.isVisible == true ? .on : .off
      return true
    case #selector(showParagraphStylesPanel):
      item.state = paragraphStylesWindow?.window?.isVisible == true ? .on : .off
      return true
    case #selector(showToolPresetsPanel):
      item.state = toolPresetsWindow?.window?.isVisible == true ? .on : .off
      return true
    case #selector(showModifierKeysPanel):
      item.state = modifierKeysWindow?.window?.isVisible == true ? .on : .off
      return true
    case #selector(toggleOptionsBar):
      item.state = controller.workspaces.layout.visibility.options ? .on : .off
      return true
    case #selector(toggleToolsBar):
      item.state = controller.workspaces.layout.visibility.tools ? .on : .off
      return true
    default:
      return nil
    }
  }
}
