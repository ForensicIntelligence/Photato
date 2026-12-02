import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

struct LevelsDraft: Identifiable, Sendable {
  let id: UUID
  var levels = LevelsAdjustment()
  var preview = true
}

struct LevelsControls: View {
  @Binding var levels: LevelsAdjustment
  var coalesce: (Bool) -> Void = { _ in }
  var histogram: RGBHistogram?
  var analysisBusy = false
  var analysisError: String?
  @State private var channel = LevelsAdjustment.Channel.rgb
  @State private var importing = false
  @State private var exporting = false
  @State private var presetFile: LevelsPresetFile?
  @State private var loadedPreset: LevelsPresetFile?
  @State private var presetError: String?
  @State private var autoOptions = false
  @State private var shadowClip = 0.1
  @State private var highlightClip = 0.1
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Menu {
          ForEach(BuiltInLevelsPreset.allCases, id: \.self) { preset in
            Button(preset.rawValue) { levels = preset.levels }
          }
          Divider()
          Button("Load Levels Preset…") { importing = true }
          Button("Save Levels Preset…") {
            presetFile = .init(levels: levels, original: loadedPreset?.original)
            exporting = true
          }
        } label: {
          Text(
            "Preset: \(BuiltInLevelsPreset.allCases.first(where: { $0.levels == levels })?.rawValue ?? "Custom")"
          )
        }
        Menu("Auto") {
          ForEach(AutoCorrection.allCases, id: \.self) { kind in
            Button(kind.rawValue) { autoCorrect(kind) }.disabled(histogram?.samples ?? 0 == 0)
          }
          Divider()
          Button("Clipping Options…") { autoOptions = true }
        }.fixedSize()
          .popover(isPresented: $autoOptions) {
            VStack(alignment: .leading, spacing: 12) {
              Text("Automatic Clipping").fontWeight(.semibold)
              TextField(
                "Shadows (%)", value: $shadowClip, format: .number.precision(.fractionLength(2)))
              TextField(
                "Highlights (%)", value: $highlightClip,
                format: .number.precision(.fractionLength(2)))
              Text("0–9.99% at each end; default 0.10%.").font(.caption).foregroundStyle(.secondary)
              Button("Done") { autoOptions = false }
            }.textFieldStyle(.roundedBorder).padding().frame(width: 245)
          }
      }
      Picker("Channel", selection: $channel) {
        ForEach(LevelsAdjustment.Channel.allCases, id: \.self) { Text($0.rawValue).tag($0) }
      }
      Text("Input Levels").fontWeight(.medium)
      ZStack {
        Rectangle().fill(.black.opacity(0.15))
        if let histogram {
          HistogramChart(histogram: histogram, channel: channel)
        } else if analysisBusy {
          ProgressView("Calculating histogram…").controlSize(.small)
        } else if let analysisError {
          Text(analysisError).font(.caption).foregroundStyle(.secondary).padding(6)
        }
      }
      .frame(height: 88)
      .padding(.horizontal, LevelsHandleTrack.inset)
      .padding(.bottom, -8)
      LevelsHandleTrack(handles: inputHandles, coalesce: coalesce)
      HStack {
        field("Black", binding: inputHandles[0].value)
        field("Midtones", binding: gamma, precision: 2)
        field("White", binding: inputHandles[2].value)
      }
      Text("Output Levels").fontWeight(.medium)
      LinearGradient(colors: [.black, .white], startPoint: .leading, endPoint: .trailing)
        .frame(height: 12).padding(.horizontal, LevelsHandleTrack.inset)
        .padding(.bottom, -8).accessibilityHidden(true)
      LevelsHandleTrack(handles: outputHandles, coalesce: coalesce)
      HStack {
        field("Black", binding: outputHandles[0].value)
        field("White", binding: outputHandles[1].value)
      }
      Button("Reset") { levels = LevelsAdjustment() }.help("Reset all four channels")
    }.controlSize(.small)
      .fileImporter(isPresented: $importing, allowedContentTypes: [LevelsPresetFile.type]) {
        result in
        do {
          let preset = try LevelsPresetFile.load(result.get())
          loadedPreset = preset
          levels = preset.levels
        } catch { presetError = error.localizedDescription }
      }
      .fileExporter(
        isPresented: $exporting, document: presetFile, contentType: LevelsPresetFile.type,
        defaultFilename: "Levels.alv"
      ) { result in
        if case .failure(let error) = result { presetError = error.localizedDescription }
      }
      .alert(
        "Levels",
        isPresented: Binding(get: { presetError != nil }, set: { if !$0 { presetError = nil } })
      ) {
        Button("OK") { presetError = nil }
      } message: {
        Text(presetError ?? "")
      }
  }
  func autoCorrect(_ kind: AutoCorrection) {
    guard let histogram else { return }
    do {
      var adjusted = try kind.levels(
        from: histogram, shadowClip: shadowClip, highlightClip: highlightClip)
      // Editable controls/ALV use hundredths; pixel Auto Color retains the Rust
      // estimator's full precision through its separate transactional command.
      for channel in LevelsAdjustment.Channel.allCases {
        adjusted[channel].gamma = (adjusted[channel].gamma * 100).rounded() / 100
      }
      levels = adjusted
    } catch { presetError = error.localizedDescription }
  }
  private func value(_ key: WritableKeyPath<LevelsChannel, Int>, range: ClosedRange<Double> = 0...255) -> Binding<Double> {
    Binding(
      get: { Double(levels[channel][keyPath: key]) },
      set: { value in
        guard value.isFinite else { return }
        var record = levels[channel]
        record[keyPath: key] = Int(min(range.upperBound, max(range.lowerBound, value)).rounded())
        levels[channel] = record
      })
  }

  private var gamma: Binding<Double> {
    Binding(
      get: { Double(levels[channel].gamma) },
      set: { value in
        guard value.isFinite else { return }
        var record = levels[channel]
        record.gamma = Float((min(9.99, max(0.1, value)) * 100).rounded()) / 100
        levels[channel] = record
      })
  }

  private var inputHandles: [LevelsHandleTrack.Handle] {
    let record = levels[channel]
    let middle = Binding<Double>(
      get: { LevelsHandleTrack.midtonePosition(levels[channel]) },
      set: {
        let value = LevelsHandleTrack.gamma(at: $0, in: levels[channel])
        gamma.wrappedValue = value
      })
    return [
      .init(label: "Input black", color: .black, value: value(\.inputBlack, range: 0...Double(min(253, record.inputWhite - 1)))),
      .init(label: "Midtone gamma", color: .gray, value: middle, accessibleValue: gamma, step: 0.01),
      .init(label: "Input white", color: .white, value: value(\.inputWhite, range: Double(max(2, record.inputBlack + 1))...255)),
    ]
  }

  private var outputHandles: [LevelsHandleTrack.Handle] {
    [
      .init(label: "Output black", color: .black, value: value(\.outputBlack)),
      .init(label: "Output white", color: .white, value: value(\.outputWhite)),
    ]
  }

  private func field(_ title: String, binding: Binding<Double>, precision: Int = 0) -> some View {
    VStack(spacing: 4) {
      Text(title).foregroundStyle(.secondary)
      TextField(title, value: binding, format: .number.precision(.fractionLength(precision)))
        .textFieldStyle(.roundedBorder).monospacedDigit()
    }
  }
}

struct LevelsHandleTrack: View {
  struct Handle {
    let label: String
    let color: Color
    let value: Binding<Double>
    var accessibleValue: Binding<Double>?
    var step = 1.0
  }

  static let inset: CGFloat = 8
  let handles: [Handle]
  let coalesce: (Bool) -> Void
  @GestureState private var dragging = false
  @State private var active: Int?

  static func midtonePosition(_ level: LevelsChannel) -> Double {
    Double(level.inputBlack) + Double(level.inputWhite - level.inputBlack) * pow(0.5, Double(level.gamma))
  }

  static func gamma(at position: Double, in level: LevelsChannel) -> Double {
    let fraction = (position - Double(level.inputBlack)) / Double(level.inputWhite - level.inputBlack)
    return log(min(pow(0.5, 0.1), max(pow(0.5, 9.99), fraction))) / log(0.5)
  }

  var body: some View {
    GeometryReader { geometry in
      let width = max(1, geometry.size.width - 2 * Self.inset)
      ZStack(alignment: .topLeading) {
        Rectangle().fill(.clear).contentShape(Rectangle())
        ForEach(handles.indices, id: \.self) { index in
          let handle = handles[index]
          let adjustable = handle.accessibleValue ?? handle.value
          Image(systemName: "triangle.fill")
            .font(.system(size: 13))
            .foregroundStyle(handle.color)
            .shadow(color: .white.opacity(0.8), radius: 0.8)
            .frame(width: 16, height: 18)
            .position(x: Self.inset + handle.value.wrappedValue * width / 255, y: 9)
            .zIndex(active == index ? 1 : 0)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(handle.label)
            .accessibilityValue(adjustable.wrappedValue.formatted(.number.precision(.fractionLength(0...2))))
            .accessibilityAdjustableAction { direction in
              switch direction {
              case .increment: adjustable.wrappedValue += handle.step
              case .decrement: adjustable.wrappedValue -= handle.step
              @unknown default: break
              }
            }
        }
      }
      .gesture(DragGesture(minimumDistance: 0)
        .updating($dragging) { _, state, _ in state = true }
        .onChanged { gesture in
          if active == nil {
            let start = (gesture.startLocation.x - Self.inset) * 255 / width
            active = handles.indices.min {
              let a = handles[$0].value.wrappedValue
              let b = handles[$1].value.wrappedValue
              if a == b { return start <= a ? $0 < $1 : $0 > $1 }
              return abs(a - start) < abs(b - start)
            }
            coalesce(true)
          }
          if let active {
            handles[active].value.wrappedValue = min(255, max(0, (gesture.location.x - Self.inset) * 255 / width))
          }
        })
      .onChange(of: dragging) { _, pressed in
        if !pressed, active != nil { active = nil; coalesce(false) }
      }
      .onDisappear {
        if active != nil { coalesce(false) }
      }
    }.frame(height: 22)
  }
}

struct LevelsSheet: View {
  @Bindable var store: EditorStore
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      Text("Levels").font(.title2.bold())
      if let draft = store.levelsDraft {
        LevelsEditor(store: store, layerID: draft.id, pixelLayer: true)
      }
      HStack {
        Toggle(
          "Preview",
          isOn: Binding(
            get: { store.levelsDraft?.preview ?? false },
            set: {
              store.levelsDraft?.preview = $0
              store.render()
            }))
        Spacer()
        Button("Cancel") { store.cancelLevels() }.keyboardShortcut(.cancelAction)
        Button("OK") { store.commitLevels() }.keyboardShortcut(.defaultAction)
      }
    }.padding(20).frame(width: 380)
  }
}

extension EditorStore {
  func autoCorrect(_ kind: AutoCorrection) {
    guard canBeginLevels, let id = activeLayer?.id else { return }
    performGeometry(.autoCorrection(id, kind))
  }
  var canBeginLevels: Bool {
    guard !editingComponent, !geometryBusy, transformDraft == nil, !hasToneDraft, !editingMask,
      let layer = activeLayer, layer.smartObject == nil, !document.isImageLocked(layer.id),
      selectedLayerIDs.isEmpty || selectedLayerIDs == [layer.id], case .raster = layer.content
    else { return false }
    return true
  }
  func beginLevels() {
    guard canBeginLevels, let layer = activeLayer else { return }
    levelsDraft = LevelsDraft(id: layer.id)
  }
  func cancelLevels() {
    levelsDraft = nil
    render()
  }
  func commitLevels() {
    guard let draft = levelsDraft else { return }
    levelsDraft = nil
    performGeometry(.applyAdjustment(draft.id, .levels(draft.levels)))
  }
  func addLevelsLayer() { addToneLayer(.levels(.init()), name: "Levels") }
  func addToneLayer(_ adjustment: Adjustment, name: String) {
    guard !geometryBusy, transformDraft == nil, !hasToneDraft else { return }
    do {
      var layer = Layer(name: name, content: .adjustment(adjustment))
      var mask = try Surface(
        width: document.width, height: document.height,
        depth: document.depth, fill: .white)
      if document.selection != nil {
        let doc = document
        mask.mapPixels { x, y, _ in
          let value = doc.selectionCoverage(x: x, y: y)
          return Pixel(value, value, value)
        }
      }
      layer.mask = mask
      perform(.addLayer(layer))
      propertiesTab = .properties
    } catch { self.error = error.localizedDescription }
  }
  func setLevels(_ id: UUID, _ levels: LevelsAdjustment) {
    guard let layer = document.layers.first(where: { $0.id == id }),
      case .adjustment(.levels) = layer.content
    else { return }
    perform(.replaceContent(id, .adjustment(.levels(levels))))
  }
}
