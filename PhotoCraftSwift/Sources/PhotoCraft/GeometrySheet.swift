import PhotoCraftCore
import SwiftUI

enum GeometrySheetKind: String, Identifiable {
  case imageSize, canvasSize, fitImage, arbitraryRotation
  var id: String { rawValue }
}
enum DimensionUnit: String, CaseIterable {
  case pixels = "Pixels"
  case percent = "Percent"
  case inches = "Inches"
  case centimeters = "Centimeters"
  case millimeters = "Millimeters"
  case points = "Points"
  case picas = "Picas"
  static let absoluteUnits: [Self] = [.pixels, .inches, .centimeters, .millimeters, .points, .picas]
  func rulerSpacing(at scale: Double, resolution: Double) -> Double {
    let pixelsPerUnit = pixels(1, original: 100, resolution: resolution)
    let candidate = 72 / scale / pixelsPerUnit
    let magnitude = pow(10, floor(log10(candidate)))
    let multiple = [1.0, 2, 5, 10].first { $0 * magnitude >= candidate } ?? 10
    return max(self == .pixels ? 1 : 0.000001, magnitude * multiple) * pixelsPerUnit
  }

  func pixels(_ value: Double, original: Int, resolution: Double) -> Double {
    switch self {
    case .pixels: value
    case .percent: Double(original) * value / 100
    case .inches: value * resolution
    case .centimeters: value * resolution / 2.54
    case .millimeters: value * resolution / 25.4
    case .points: value * resolution / 72.0
    case .picas: value * resolution / 6.0
    }
  }
  func value(_ pixels: Double, original: Int, resolution: Double) -> Double {
    switch self {
    case .pixels: pixels
    case .percent: pixels / Double(original) * 100
    case .inches: pixels / resolution
    case .centimeters: pixels / resolution * 2.54
    case .millimeters: pixels / resolution * 25.4
    case .points: pixels / resolution * 72.0
    case .picas: pixels / resolution * 6.0
    }
  }
}

extension EditorStore {
  var dimensionUnit: DimensionUnit { documentController?.documentWindows.dimensionUnit ?? .pixels }
  var formattedDimensions: String {
    let unit = dimensionUnit
    let resolution = document.pixelsPerInch
    let w = unit.value(Double(document.width), original: document.width, resolution: resolution)
    let h = unit.value(Double(document.height), original: document.height, resolution: resolution)
    let suffix: String = switch unit {
    case .inches: "in"
    case .centimeters: "cm"
    case .millimeters: "mm"
    case .points: "pt"
    case .picas: "pc"
    case .percent: "%"
    case .pixels: "px"
    }
    let format = FloatingPointFormatStyle<Double>().precision(.fractionLength(0...3)).grouping(.never)
    return "\(w.formatted(format)) × \(h.formatted(format)) \(suffix)"
  }
}

struct GeometrySheet: View {
  @Bindable var store: EditorStore
  let kind: GeometrySheetKind
  @State private var width = ""
  @State private var height = ""
  @State private var resolution = "72"
  @State private var unit = DimensionUnit.pixels
  @State private var resample = true
  @State private var linked = true
  @State private var relative = false
  @State private var anchor = CanvasAnchor.center
  @State private var extensionChoice = "Transparent"
  @State private var interpolation = Resampling.bicubic
  @State private var fitToPreset = "Original Size"
  @State private var resolutionUnit = NewDocumentResolutionUnit.pixelsPerInch
  @State private var validation: String?
  private var isCanvas: Bool { kind == .canvasSize }
  private var ppi: Double {
    guard let value = Double(resolution), value.isFinite, value > 0 else {
      return store.document.pixelsPerInch
    }
    return resolutionUnit.toPPI(value)
  }
  private func anchorSymbol(row: Int, column: Int) -> String {
    let selectedIndex = CanvasAnchor.allCases.firstIndex(of: anchor) ?? 4
    let selRow = selectedIndex / 3
    let selCol = selectedIndex % 3
    if row == selRow && column == selCol { return "circle.fill" }
    let dr = row - selRow
    let dc = column - selCol
    if abs(dr) > 1 || abs(dc) > 1 { return "" }
    switch (dr, dc) {
    case (-1, 0): return "arrow.up"
    case (1, 0): return "arrow.down"
    case (0, -1): return "arrow.left"
    case (0, 1): return "arrow.right"
    case (-1, -1): return "arrow.up.left"
    case (-1, 1): return "arrow.up.right"
    case (1, -1): return "arrow.down.left"
    case (1, 1): return "arrow.down.right"
    default: return ""
    }
  }
  private func applyFitToPreset(_ name: String) {
    fitToPreset = name
    switch name {
    case "Original Size":
      resolutionUnit = .pixelsPerInch
      resolution = number(store.document.pixelsPerInch)
      resetDimensions(relative: false)
    case "Default Photoshop Size":
      unit = .inches; resolutionUnit = .pixelsPerInch; resolution = "300"; width = "7"; height = "5"
    case "1920 × 1080 px (Full HD)":
      unit = .pixels; resolutionUnit = .pixelsPerInch; resolution = "72"; width = "1920"; height = "1080"
    case "3840 × 2160 px (4K UHD)":
      unit = .pixels; resolutionUnit = .pixelsPerInch; resolution = "72"; width = "3840"; height = "2160"
    case "1080 × 1080 px (Square)":
      unit = .pixels; resolutionUnit = .pixelsPerInch; resolution = "72"; width = "1080"; height = "1080"
    case "8 × 10 in (300 ppi)":
      unit = .inches; resolutionUnit = .pixelsPerInch; resolution = "300"; width = "8"; height = "10"
    case "4 × 6 in (300 ppi)":
      unit = .inches; resolutionUnit = .pixelsPerInch; resolution = "300"; width = "4"; height = "6"
    default: break
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      Text(isCanvas ? "Canvas Size" : "Image Size").font(.title2.bold())
      Text(
        "Current: \(store.document.width) × \(store.document.height) pixels · \(store.document.pixelsPerInch.formatted()) ppi"
      ).foregroundStyle(.secondary)
      if !isCanvas {
        HStack {
          Text("Fit To:")
          Picker("Fit To", selection: Binding(get: { fitToPreset }, set: applyFitToPreset)) {
            ForEach([
              "Original Size", "Default Photoshop Size", "1920 × 1080 px (Full HD)",
              "3840 × 2160 px (4K UHD)", "1080 × 1080 px (Square)",
              "8 × 10 in (300 ppi)", "4 × 6 in (300 ppi)",
            ], id: \.self) { Text($0).tag($0) }
          }.labelsHidden()
        }
      }
      Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
        GridRow {
          Text("Width:")
          TextField(
            "Width",
            text: Binding(
              get: { width },
              set: {
                width = $0
                dimensionChanged($0, horizontal: true)
              }))
          Picker("Units", selection: Binding(get: { unit }, set: changeUnit)) {
            ForEach(
              DimensionUnit.allCases.filter {
                isCanvas || resample || ($0 != .pixels && $0 != .percent)
              }, id: \.self
            ) { Text($0.rawValue).tag($0) }
          }.labelsHidden().frame(width: 130)
        }
        GridRow {
          Text("Height:")
          TextField(
            "Height",
            text: Binding(
              get: { height },
              set: {
                height = $0
                dimensionChanged($0, horizontal: false)
              }))
          if !isCanvas {
            Toggle("Constrain proportions", isOn: $linked).toggleStyle(.checkbox).disabled(
              !resample)
          }
        }
        if !isCanvas {
          GridRow {
            Text("Resolution:")
            TextField(
              "Resolution",
              text: Binding(
                get: { resolution },
                set: {
                  resolution = $0
                  if !resample { resetDimensions(relative: false) }
                }))
            Picker("Resolution Units", selection: Binding(
              get: { resolutionUnit },
              set: { next in
                let currentPPI = ppi
                resolutionUnit = next
                resolution = number(next.fromPPI(currentPPI))
              })) {
              ForEach(NewDocumentResolutionUnit.allCases, id: \.self) { Text($0.title).tag($0) }
            }.labelsHidden().frame(width: 145)
          }
        }
      }.textFieldStyle(.roundedBorder)
      if isCanvas {
        Toggle("Relative", isOn: $relative).onChange(of: relative) { _, v in
          resetDimensions(relative: v)
        }
        HStack(spacing: 20) {
          Text("Anchor:")
          Grid(horizontalSpacing: 3, verticalSpacing: 3) {
            ForEach(0..<3) { row in
              GridRow {
                ForEach(0..<3) { column in
                  let item = CanvasAnchor.allCases[row * 3 + column]
                  let sym = anchorSymbol(row: row, column: column)
                  Button {
                    anchor = item
                  } label: {
                    Group {
                      if sym.isEmpty {
                        Color.clear
                      } else {
                        Image(systemName: sym).font(.system(size: anchor == item ? 10 : 11, weight: .semibold))
                      }
                    }.frame(width: 26, height: 26)
                  }.buttonStyle(.bordered).tint(anchor == item ? .accentColor : .secondary).accessibilityLabel(
                    "Anchor \(item.rawValue)")
                }
              }
            }
          }
          Text(store.document.colorMode.isRestricted ? "Existing pixels retain their indices or bits. Pixels outside the new canvas are discarded; Undo restores them." : "Existing pixels stay at their original size. Off-canvas content is retained.").font(
            .caption
          ).foregroundStyle(.secondary).frame(width: 220)
        }
        Picker("Canvas extension color:", selection: $extensionChoice) {
          ForEach(["Transparent", "Background Color", "Foreground Color", "White", "Black", "Gray"], id: \.self) {
            Text($0)
          }
        }
        if extensionChoice != "Transparent" {
          Text("Colored extension is added on a separate layer.").font(.caption).foregroundStyle(
            .secondary)
        }
      } else {
        HStack {
          Toggle(
            "Resample",
            isOn: Binding(
              get: { resample },
              set: { v in
                resample = v
                if !v {
                  linked = true
                  if unit == .pixels || unit == .percent { unit = .inches }
                }
                resetDimensions(relative: false)
              }))
          Picker("Interpolation", selection: $interpolation) {
            ForEach(Resampling.allCases, id: \.self) { Text($0.rawValue).tag($0) }
          }.labelsHidden().disabled(!resample)
        }
        if !resample {
          Text("Pixel dimensions stay unchanged. Physical size and resolution are linked.").font(
            .caption
          ).foregroundStyle(.secondary)
        }
      }
      if let validation { Text(validation).font(.caption).foregroundStyle(.orange) }
      HStack {
        Spacer()
        Button("Cancel") { store.geometrySheet = nil }.keyboardShortcut(.cancelAction)
        Button("OK", action: apply).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
      }
    }.padding(24).frame(width: 520).preferredColorScheme(.dark)
      .onAppear {
        unit = store.dimensionUnit
        resolution = String(store.document.pixelsPerInch)
        if store.document.colorMode.isRestricted { interpolation = .nearest }
        resetDimensions(relative: false)
      }
  }
  // User-input bindings update dependent fields once. Observing dependent fields with onChange
  // caused unit/resolution changes to feed back into each other and rescale repeatedly.
  private func changeUnit(_ new: DimensionUnit) {
    let w = unit.pixels(Double(width) ?? 0, original: store.document.width, resolution: ppi)
    let h = unit.pixels(Double(height) ?? 0, original: store.document.height, resolution: ppi)
    unit = new
    width = number(new.value(w, original: store.document.width, resolution: ppi))
    height = number(new.value(h, original: store.document.height, resolution: ppi))
  }
  private func number(_ n: Double) -> String {
    n.formatted(.number.precision(.fractionLength(0...4)).grouping(.never))
  }
  private func resetDimensions(relative: Bool) {
    width = number(
      unit.value(
        relative ? 0 : Double(store.document.width), original: store.document.width, resolution: ppi
      ))
    height = number(
      unit.value(
        relative ? 0 : Double(store.document.height), original: store.document.height,
        resolution: ppi))
  }
  private func dimensionChanged(_ value: String, horizontal: Bool) {
    guard let v = Double(value), v > 0, !isCanvas else { return }
    let original = horizontal ? store.document.width : store.document.height
    if !resample && (unit == .inches || unit == .centimeters || unit == .millimeters || unit == .points || unit == .picas) {
      let inches: Double = switch unit {
      case .inches: v
      case .centimeters: v / 2.54
      case .millimeters: v / 25.4
      case .points: v / 72.0
      case .picas: v / 6.0
      default: v
      }
      let newPPI = Double(original) / inches
      if abs(newPPI - ppi) > 0.01 { resolution = number(resolutionUnit.fromPPI(newPPI)) }
      let other = horizontal ? store.document.height : store.document.width
      let value = number(unit.value(Double(other), original: other, resolution: newPPI))
      if horizontal { height = value } else { width = value }
    } else if linked {
      let otherOriginal = horizontal ? store.document.height : store.document.width
      let pixels = unit.pixels(v, original: original, resolution: ppi)
      let other = number(
        unit.value(
          pixels * Double(otherOriginal) / Double(original), original: otherOriginal,
          resolution: ppi))
      if horizontal {
        if Double(height) != Double(other) { height = other }
      } else if Double(width) != Double(other) {
        width = other
      }
    }
  }
  private func apply() {
    do {
      guard let w = Double(width), let h = Double(height), let rawRes = Double(resolution),
        rawRes.isFinite, rawRes > 0
      else { throw CraftError.invalid("Enter valid dimensions and resolution.") }
      let ppi = resolutionUnit.toPPI(rawRes)
      guard ppi.isFinite, (1...100_000).contains(ppi)
      else { throw CraftError.invalid("Enter valid dimensions and resolution.") }
      var px = unit.pixels(w, original: store.document.width, resolution: ppi)
      var py = unit.pixels(h, original: store.document.height, resolution: ppi)
      if isCanvas && relative {
        px += Double(store.document.width)
        py += Double(store.document.height)
      }
      guard px.isFinite, py.isFinite, px >= 1, py >= 1, px <= Double(Surface.maxDimension),
        py <= Double(Surface.maxDimension), px * py <= Double(Surface.maxPixels)
      else { throw CraftError.invalid("Enter dimensions from 1 to 300,000 pixels per side (maximum 90 gigapixels).") }
      let command: Command
      if isCanvas {
        let color: Pixel? =
          switch extensionChoice {
          case "White": .white
          case "Black": .black
          case "Gray": Pixel(0.5, 0.5, 0.5, 1)
          case "Foreground Color": store.brush.color
          case "Background Color": store.backgroundColor
          default: nil
          }
        command = .canvasSize(Int(px.rounded()), Int(py.rounded()), anchor, color)
      } else if resample {
        command = .imageSize(Int(px.rounded()), Int(py.rounded()), ppi, interpolation)
      } else {
        command = .resolution(ppi)
      }
      store.applyGeometrySheetCommand(command)
    } catch { validation = error.localizedDescription }
  }
}

@MainActor extension EditorStore {
  func applyGeometrySheetCommand(_ command: Command) {
    // Canvas dimensions change the workspace extent, not the user's magnification.
    if case .canvasSize = command, zoom == 0 { zoom = effectiveZoom }
    geometrySheet = nil
    performGeometry(command)
    if case .canvasSize = command { return }
    fit()
  }
}
