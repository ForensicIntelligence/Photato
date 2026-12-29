import AppKit
import PhotoCraftCore
import SwiftUI

struct LayerStyleDraft: Identifiable, Sendable {
  let id: UUID
  let sessionID=UUID()
  let original: CraftDocument
  var style: LayerStyle
  var globalLight:GlobalLight?
  var globalLightOnly=false
  var blendingOnly=false
  var selected: Int = 0
  var preview = true
}

extension EditorStore {
  var requiresRegionalLayerEffects: Bool { LayerStyle.requiresRegionalEffects(in: document) }

  private var layerStyleTarget: Layer? {
    guard canBeginLayerCreation, !editingComponent, !editingMask,
      let layer = activeLayer, !document.isLocked(layer.id) else { return nil }
    if case .adjustment = layer.content { return nil }
    return layer
  }

  var canBeginLayerStyle: Bool {
    guard let layer = layerStyleTarget else { return false }
    if !requiresRegionalLayerEffects { return true }
    let style = layer.style ?? LayerStyle()
    return style.supportsLayerCanvas(document) && document.colorMode == .rgb
      && document.inkMode == nil && document.restrictedMode == nil
  }

  func canAddLayerEffect(_ kind: LayerEffect.Kind) -> Bool {
    if layerStyleDraft?.style.knockout != nil { return false }
    if requiresRegionalLayerEffects && kind != .patternOverlay && kind != .dropShadow { return false }
    return kind != .patternOverlay || document.patterns?.isEmpty == false
  }
  var canBeginBlendingOptions:Bool {canBeginBlendingOptions(for:document.activeLayerID)}
  func canBeginBlendingOptions(for id:UUID?)->Bool {
    guard canBeginLayerCreation,!editingComponent,!editingMask,let id,let layer=document.layers.first(where:{$0.id==id}),!document.isLocked(id)else{return false}
    if case .adjustment = layer.content {
      return document.colorMode == .rgb && (layer.style == nil || layer.style?.isAdjustmentBlendingOnly == true)
    }
    return (layer.style ?? LayerStyle()).supportsLayerCanvas(document)
  }
  func beginBlendingOptions() {
    guard canBeginBlendingOptions,let layer=activeLayer else{return}
    var style=layer.style ?? LayerStyle()
    let only: Bool
    if case .adjustment = layer.content { only = true }
    else { only = requiresRegionalLayerEffects && !canBeginLayerStyle }
    if only,style.restrictedChannels==nil{style.restrictedChannels=[]}
    layerStyleDraft = .init(id:layer.id,original:document,style:style,globalLight:document.globalLight,blendingOnly:only)
    render()
  }
  func setBlendingChannel(_ channel:Int,enabled:Bool) {
    guard (0...2).contains(channel),document.colorMode == .rgb,var draft=layerStyleDraft,!draft.globalLightOnly else{return}
    var excluded=Set(draft.style.restrictedChannels ?? [])
    if enabled{excluded.remove(channel)}else{excluded.insert(channel)}
    draft.style.restrictedChannels=excluded.sorted();layerStyleDraft=draft;render()
  }
  var canEditKnockout: Bool {
    guard let draft = layerStyleDraft, !draft.globalLightOnly,
      let layer = draft.original.layers.first(where: { $0.id == draft.id }) else { return false }
    return draft.style.supportsKnockout(on: layer, in: draft.original)
  }

  func setLayerKnockout(_ mode: LayerKnockout?) {
    guard canEditKnockout, var draft = layerStyleDraft, draft.style.knockout != mode else { return }
    draft.style.knockout = mode
    layerStyleDraft = draft
    render()
  }

  var canEditBlendIf: Bool {
    guard let draft = layerStyleDraft, !draft.globalLightOnly,
      let target = document.layers.first(where: { $0.id == draft.id }) else { return false }
    return draft.style.supportsBlendIf(on: target, in: document)
  }
  func setBlendIf(_ channel: BlendIfChannel, band: BlendIfBand) {
    guard canEditBlendIf, var draft = layerStyleDraft else { return }
    var settings = draft.style.blendIf ?? BlendIfSettings()
    settings[channel] = band
    draft.style.blendIf = settings.isDefault ? nil : settings
    layerStyleDraft = draft
    render()
  }
  var canCopyLayerStyle: Bool {(canBeginLayerStyle || (canBeginBlendingOptions && activeLayer?.style?.isAdjustmentBlendingOnly==true)) && activeLayer?.style != nil }
  var canPasteLayerStyle: Bool {
    guard let style = Self.copiedLayerStyle, style.restrictedChannels == nil || document.colorMode == .rgb,
      style.supportsLayerCanvas(document) else { return false }
    return layerStyleTarget != nil || (style.isAdjustmentBlendingOnly && canBeginBlendingOptions)
  }
  var canClearLayerStyle: Bool {
    let targets=document.layers.filter{groupSelectionIDs.contains($0.id) && $0.style != nil}
    return !targets.isEmpty && (canBeginLayerStyle || (canBeginBlendingOptions && targets.allSatisfy{$0.style?.isAdjustmentBlendingOnly==true}))
  }
  func beginLayerStyle(_ kind: LayerEffect.Kind? = nil) {
    guard canBeginLayerStyle, let layer = activeLayer else { return }
    if let kind, !canAddLayerEffect(kind) { return }
    layerStyleDraft = .init(id: layer.id, original: document, style: layer.style ?? LayerStyle(),globalLight:document.globalLight)
    if let kind {
      if let index = layerStyleDraft?.style.effects.firstIndex(where: { $0.kind == kind }) {
        layerStyleDraft?.selected = index
      } else { addLayerEffect(kind) }
    }
    render()
  }
  func editLayerEffect(_ layerID: UUID, index: Int) {
    guard canChangeLayerSelection,
      let layer = document.layers.first(where: { $0.id == layerID }),
      layer.style?.effects.indices.contains(index) == true else { return }
    select(layerID)
    guard document.activeLayerID == layerID, canBeginLayerStyle, layerStyleDraft == nil else { return }
    beginLayerStyle()
    layerStyleDraft?.selected = index
  }

  func beginGlobalLight() {
    guard canBeginLayerCreation else{return}
    let style=activeLayer?.style ?? LayerStyle(),light=document.globalLight ?? GlobalLight(angle:style.lightAngle,altitude:style.lightAltitude)
    layerStyleDraft=LayerStyleDraft(id:activeLayer?.id ?? UUID(),original:document,style:style,globalLight:light,globalLightOnly:true)
    render()
  }
  func addLayerEffect(_ kind: LayerEffect.Kind) {
    guard var draft = layerStyleDraft, !draft.blendingOnly, !draft.globalLightOnly,
      draft.style.effects.count < 32, canAddLayerEffect(kind) else { return }
    var effect = LayerEffect(kind)
    if kind == .gradientOverlay { effect.gradient = GradientFill(gradient: .blackToWhite) }
    if kind == .patternOverlay {
      guard let pattern = document.patterns?.first else { return }
      effect.pattern = PatternFill(patternID: pattern.id)
      if draft.style.referenceOffset == nil { draft.style.referenceOffset = PathPoint(0, 0) }
    }
    draft.style.effects.append(effect); draft.selected = draft.style.effects.count - 1
    layerStyleDraft = draft; render()
  }
  func updateLayerEffect(_ index: Int, _ change: (inout LayerEffect) -> Void) {
    guard var draft = layerStyleDraft, draft.style.effects.indices.contains(index) else { return }
    change(&draft.style.effects[index])
    layerStyleDraft = draft; render()
  }
  func setPatternOverlayLinked(_ index: Int, linked: Bool) {
    guard var draft = layerStyleDraft, draft.style.effects.indices.contains(index),
          var fill = draft.style.effects[index].pattern, fill.linked != linked,
          let layer = document.layers.first(where: { $0.id == draft.id }) else { return }
    if linked, draft.style.referenceOffset == nil { draft.style.referenceOffset = PathPoint(0, 0) }
    let reference = draft.style.patternReference(in: layer)
    let sign: Double = linked ? -1 : 1
    // Changing which coordinate system owns the phase leaves it in place.
    if var geometry = fill.geometry {
      geometry.tx += sign * reference.x
      geometry.ty += sign * reference.y
      fill.geometry = geometry
    } else {
      fill.placement.phaseX += Float(sign * reference.x)
      fill.placement.phaseY += Float(sign * reference.y)
    }
    fill.linked = linked
    draft.style.effects[index].pattern = fill
    layerStyleDraft = draft
    render()
  }
  func removeLayerEffect() {
    guard var draft = layerStyleDraft, draft.style.effects.indices.contains(draft.selected) else { return }
    draft.style.effects.remove(at: draft.selected)
    draft.selected = max(0, draft.selected - 1)
    layerStyleDraft = draft; render()
  }
  func cancelLayerStyle() { layerStyleDraft = nil; render() }
  func commitLayerStyle() {
    guard let draft = layerStyleDraft else { return }
    do {
      guard draft.original == document else { throw CraftError.invalid("The document changed. Cancel and reopen Layer Style.") }
      if draft.globalLightOnly {
        guard let light=draft.globalLight else {throw CraftError.invalid("Missing shared light.")};try light.validate();layerStyleDraft=nil;perform(.globalLight(light));return
      }
      try draft.style.validate(in: document)
      guard draft.style.supportsLayerCanvas(document) else {
        throw CraftError.unsupported("This layer style requires a whole-canvas effect map of at most 8,388,608 pixels.")
      }
      layerStyleDraft = nil
      if draft.globalLight != draft.original.globalLight {perform(.layerStyles(LayerStyleEdit(layerIDs:[draft.id],style:draft.style,globalLight:draft.globalLight)))}
      else {perform(.layerStyle([draft.id], draft.style))}
    } catch { self.error = error.localizedDescription }
  }
  func expandLayerEffect(_ index:Int) {
    guard var draft=layerStyleDraft,
      draft.style.effects.indices.contains(index),draft.style.effects[index].advanced==nil else{return}
    guard !requiresRegionalLayerEffects || draft.style.effects[index].kind == .dropShadow else { return }
    var effect=draft.style.effects[index],advanced=LayerEffectAdvanced()
    if let fill=effect.gradient {
      let stops=fill.gradient.colors.map{EffectGradientStop($0.position,$0.color.resolved(foreground:.black,background:.white))}
      advanced.paint=EffectPaint(.gradient,gradient:EffectGradient(stops:stops,opacityStops:fill.gradient.opacity.map{[$0.position,$0.opacity]},placement:fill.placement,aligned:fill.aligned,dither:fill.dither))
    }
    if let fill=effect.pattern,let placement=try? fill.flattenedPlacement(){advanced.paint=EffectPaint(.pattern,pattern:EffectPattern(patternID:fill.patternID,scale:placement.scale/100,angle:placement.angle,linked:fill.linked,phase:PathPoint(Double(placement.phaseX),Double(placement.phaseY))))}
    effect.advanced=advanced;draft.style.effects[index]=effect;layerStyleDraft=draft;render()
  }
  func copyLayerStyle() { if canCopyLayerStyle { Self.copiedLayerStyle = activeLayer?.style } }
  func pasteLayerStyle() {
    guard canPasteLayerStyle, let style = Self.copiedLayerStyle else { return }
    perform(.layerStyle(groupSelectionIDs, style))
  }
  func clearLayerStyle() { if canClearLayerStyle { perform(.layerStyle(groupSelectionIDs, nil)) } }
  func validateLayerStyleMenu(_ path: String) -> Bool {
    if path.hasSuffix("Blending Options…"){return canBeginBlendingOptions}
    if path.hasSuffix("Global Light…"){return canBeginLayerCreation}
    if path.hasSuffix("Copy Layer Style") { return canCopyLayerStyle }
    if path.hasSuffix("Paste Layer Style") { return canPasteLayerStyle }
    if path.hasSuffix("Clear Layer Style") { return canClearLayerStyle }
    if let kind = LayerEffect.Kind.allCases.first(where: { path.hasSuffix($0.title + "…") }) {
      return canBeginLayerStyle && canAddLayerEffect(kind)
    }
    return canBeginLayerStyle
  }
}

struct LayerStyleSheet: View {
  @Bindable var store: EditorStore
  @State private var blendIfChannel = BlendIfChannel.gray
  @State private var showsBlendIf = false
  private var draft: LayerStyleDraft? { store.layerStyleDraft }
  private var selected: Int { draft?.selected ?? 0 }
  private var effect: LayerEffect? {
    guard let draft, draft.style.effects.indices.contains(selected) else { return nil }
    return draft.style.effects[selected]
  }
  private func style<T>(_ key: WritableKeyPath<LayerStyle, T>, _ fallback: T) -> Binding<T> {
    Binding(get: { draft?.style[keyPath: key] ?? fallback }, set: {
      store.layerStyleDraft?.style[keyPath: key] = $0; store.render()
    })
  }
  func value<T>(_ key: WritableKeyPath<LayerEffect, T>, _ fallback: T) -> Binding<T> {
    Binding(get: { effect?[keyPath: key] ?? fallback }, set: {
      guard effect != nil else { return }
      let index = selected, newValue = $0
      store.updateLayerEffect(index) { $0[keyPath: key] = newValue }
    })
  }
  func overlayPatternValue(_ key: WritableKeyPath<PatternPlacement, Float>, _ fallback: Float) -> Binding<Double> {
    Binding(get: { Double(effect?.pattern?.placement[keyPath: key] ?? fallback) }, set: { value in
      store.updateLayerEffect(selected) { $0.pattern?.placement[keyPath: key] = Float(value) }
    })
  }
  func sharedLight(_ key:WritableKeyPath<GlobalLight,Double>)->Binding<Double> {
    Binding(get:{(draft?.globalLight ?? GlobalLight(angle:draft?.style.lightAngle ?? 120,altitude:draft?.style.lightAltitude ?? 30))[keyPath:key]},set:{value in
      guard var d=store.layerStyleDraft else{return};var light=d.globalLight ?? GlobalLight(angle:d.style.lightAngle,altitude:d.style.lightAltitude);light[keyPath:key]=value;d.globalLight=light;d.style.lightAngle=light.angle;d.style.lightAltitude=light.altitude;store.layerStyleDraft=d;store.render()
    })
  }
  private func numeric(_ label: String, _ binding: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
    HStack {
      Text(label).frame(width: 115, alignment: .leading)
      Slider(value: binding, in: range).accessibilityLabel(label)
      TextField(label, value: binding, format: .number.precision(.fractionLength(0...4)))
        .frame(width: 65).textFieldStyle(.roundedBorder)
    }
  }
  private func blendIfRange(_ label: String, _ side: WritableKeyPath<BlendIfBand, BlendIfRange>) -> some View {
    let band = draft?.style.blendIf?[blendIfChannel] ?? .full
    let range = band[keyPath: side]
    func endpoint(_ name: String, _ key: WritableKeyPath<BlendIfRange, UInt8>,
      _ minimum: UInt8, _ maximum: UInt8) -> some View {
      let binding = Binding<Double>(get: { Double(range[keyPath: key]) }, set: { value in
        guard value.isFinite else { return }
        var next = draft?.style.blendIf?[blendIfChannel] ?? .full
        next[keyPath: side][keyPath: key] = UInt8(min(Double(maximum), max(Double(minimum), value.rounded())))
        store.setBlendIf(blendIfChannel, band: next)
      })
      return HStack {
        Text(name).frame(width: 115, alignment: .leading)
        Slider(value: binding, in: 0...255, step: 1)
          .accessibilityLabel(label + " " + name)
        TextField(label + " " + name, value: binding, format: .number.precision(.fractionLength(0)))
          .frame(width: 65).textFieldStyle(.roundedBorder)
      }
    }
    return VStack(alignment: .leading, spacing: 4) {
      Text(label).font(.subheadline.weight(.semibold)).accessibilityAddTraits(.isHeader)
      endpoint("Black Start", \.blackStart, 0, range.blackEnd)
      endpoint("Black End", \.blackEnd, range.blackStart, range.whiteStart)
      endpoint("White Start", \.whiteStart, range.blackEnd, range.whiteEnd)
      endpoint("White End", \.whiteEnd, range.whiteStart, 255)
    }
  }
  private func scalar(_ binding: Binding<Float>) -> Binding<Double> {
    Binding(get: { Double(binding.wrappedValue) * 100 }, set: { binding.wrappedValue = Float($0 / 100) })
  }
  private func colour(_ binding: Binding<Pixel>) -> Binding<Color> {
    Binding(get: { let p = binding.wrappedValue; return Color(red: Double(p.r), green: Double(p.g), blue: Double(p.b)) }, set: {
      guard let c = NSColor($0).usingColorSpace(.sRGB) else { return }
      binding.wrappedValue = Pixel(Float(c.redComponent), Float(c.greenComponent), Float(c.blueComponent))
    })
  }
  func gradientColor(_ end: Bool) -> Binding<Pixel> {
    Binding(get: {
      let colors = effect?.gradient?.gradient.colors ?? []
      return (end ? colors.last : colors.first)?.color.resolved(foreground: .black, background: .white) ?? .black
    }, set: { p in
      guard let count = effect?.gradient?.gradient.colors.count, count > 0 else { return }
      store.updateLayerEffect(selected) { $0.gradient?.gradient.colors[end ? count-1 : 0].color = .rgb(p) }
    })
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(draft?.globalLightOnly == true ? "Global Light":"Layer Style").font(.title2.bold())
      if draft?.globalLightOnly == true {
        VStack(spacing:12){numeric("Angle",sharedLight(\.angle),-360...360);numeric("Altitude",sharedLight(\.altitude),0...90)}.frame(width:360)
      }else{
      HStack(alignment: .top, spacing: 20) {
        VStack(alignment: .leading) {
          Toggle("Enable Effects", isOn: style(\.enabled, true)).disabled(draft?.blendingOnly==true)
          List(selection: Binding(get: { Optional(selected) }, set: { if let i = $0 { store.layerStyleDraft?.selected = i } })) {
            ForEach(Array((draft?.style.effects ?? []).enumerated()), id: \.offset) { index, item in
              HStack {
                Toggle("", isOn: Binding(get: { draft?.style.effects.indices.contains(index) == true ? draft!.style.effects[index].enabled : false }, set: {
                  let enabled = $0; store.updateLayerEffect(index) { $0.enabled = enabled }
                })).labelsHidden().accessibilityLabel("Enable \(item.kind.title)")
                Text(item.kind.title)
              }.tag(index)
            }
          }.frame(width: 185, height: 270).disabled(draft?.blendingOnly==true)
          HStack {
            Menu("Add Effect") {
              ForEach(LayerEffect.Kind.allCases, id: \.self) { kind in
                Button(kind.title) { store.addLayerEffect(kind) }
                  .disabled(!store.canAddLayerEffect(kind))
              }
            }.disabled(draft?.blendingOnly==true || (draft?.style.effects.count ?? 0) >= 32)
            Button("Remove") {
              guard effect != nil else { return }
              store.removeLayerEffect()
            }.disabled(effect == nil)
          }
        }
        ScrollView {
          VStack(alignment: .leading, spacing: 10) {
            GroupBox("Advanced Blending") {
              if store.document.colorMode == .rgb {
                HStack {
                  Text("Channels:")
                  ForEach(0..<3,id:\.self){channel in
                    Toggle(["R","G","B"][channel],isOn:Binding(get:{!(draft?.style.restrictedChannels ?? []).contains(channel)},set:{store.setBlendingChannel(channel,enabled:$0)}))
                      .toggleStyle(.checkbox).accessibilityLabel("Blend "+["Red","Green","Blue"][channel]+" channel")
                  }
                }.padding(4)
              }else{Text("Channel-specific blending is not available for this color mode.").font(.caption).foregroundStyle(.secondary)}
            }
            if store.document.colorMode == .rgb {
              Picker("Knockout", selection: Binding(
                get: { draft?.style.knockout }, set: { store.setLayerKnockout($0) }
              )) {
                Text("None").tag(LayerKnockout?.none)
                ForEach(LayerKnockout.allCases, id: \.self) { mode in
                  Text(mode.rawValue.capitalized).tag(Optional(mode))
                }
              }
              .pickerStyle(.menu)
              .disabled(!store.canEditKnockout)
              .help("Reveal lower artwork through the layer. Lower Fill Opacity to expose more of the result.")
            }
            if store.canEditBlendIf {
              DisclosureGroup("Blend If", isExpanded: $showsBlendIf) {
                VStack(alignment: .leading, spacing: 10) {
                  Picker("Channel", selection: $blendIfChannel) {
                    ForEach(BlendIfChannel.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                  }
                  blendIfRange("This Layer", \.thisLayer)
                  blendIfRange("Underlying Layer", \.underlyingLayer)
                  Button("Reset Channel") { store.setBlendIf(blendIfChannel, band: .full) }
                    .disabled(draft?.style.blendIf?[blendIfChannel] == nil || draft?.style.blendIf?[blendIfChannel] == .full)
                }.padding(.vertical, 6)
              }.onAppear { showsBlendIf = draft?.style.blendIf?.isDefault == false }
            }
            if draft?.blendingOnly==true {
              Text("Effect editing is not available for this document. Channel blending remains editable.").font(.caption).foregroundStyle(.secondary)
            }else{
            numeric("Fill Opacity (%)", scalar(style(\.fillOpacity, 1)), 0...100)
            numeric("Effects Scale (%)", style(\.scale, 100), 1...1000)
            numeric("Shared Light Angle", sharedLight(\.angle), -360...360)
            numeric("Light Altitude", sharedLight(\.altitude), 0...90)
            if let bytes=draft?.style.sourcePSDData?.count {Text("Original effects data retained (\(bytes.formatted()) bytes). Editable PSD export is unavailable for this style.").font(.caption).foregroundStyle(.secondary)}
            Divider()
            if let effect {
              Text(effect.kind.title).font(.headline)
              if !(effect.kind == .bevelEmboss && effect.advanced != nil) {
              Picker("Blend Mode", selection: value(\.blendMode, .normal)) {
                ForEach(BlendMode.allCases, id: \.self) { mode in Text(mode.rawValue).tag(mode) }
              }
              numeric("Opacity (%)", scalar(value(\.opacity, 1)), 0...100)
              }
              effectControls(effect)
              if effect.advanced != nil {
                AdvancedLayerEffectControls(effect:Binding(get:{self.effect ?? effect},set:{value in store.updateLayerEffect(selected){$0=value}}),document:store.document)
              } else if !store.requiresRegionalLayerEffects || effect.kind == .dropShadow {
                Button("Expanded Effect Controls…") { store.expandLayerEffect(selected) }
                Text("Expanded controls can change the existing appearance. Review Preview before applying.")
                  .font(.caption).foregroundStyle(.secondary)
              }
            } else { Text("Choose Add Effect to style this layer.").foregroundStyle(.secondary) }
            }
          }.padding(.trailing, 8)
        }.frame(width: 400).frame(minHeight: 140, idealHeight: 330, maxHeight: .infinity)
      }
      }
      if let validationError { Text(validationError).foregroundStyle(.red).font(.caption) }
      Divider()
      HStack {
        Toggle("Preview", isOn: Binding(get: { draft?.preview ?? false }, set: { store.layerStyleDraft?.preview = $0; store.render() }))
        if store.rendering { ProgressView().controlSize(.small) }
        Button("New Style…") {store.beginNewStylePreset()}.disabled(store.styles.busy || draft?.globalLightOnly==true)
        Spacer()
        Button("Cancel") { store.cancelLayerStyle() }.keyboardShortcut(.cancelAction)
        Button("OK") { store.commitLayerStyle() }.keyboardShortcut(.defaultAction).disabled(validationError != nil)
      }
    }
    .padding(20)
    .frame(width: draft?.globalLightOnly == true ? 400 : 645)
  }
  @ViewBuilder private func effectControls(_ effect: LayerEffect) -> some View {
    if ![.gradientOverlay, .patternOverlay, .bevelEmboss].contains(effect.kind) && (effect.advanced?.paint?.kind == nil || effect.advanced?.paint?.kind == .color) {
      ColorPicker("Color", selection: colour(value(\.color, .black)), supportsOpacity: false)
    }
    if [.stroke, .innerShadow, .innerGlow, .outerGlow, .dropShadow, .satin, .bevelEmboss].contains(effect.kind) {
      numeric("Size (pixels)", value(\.size, 5), 0...250)
    }
    if [.innerShadow, .dropShadow, .satin].contains(effect.kind) {
      numeric("Distance (pixels)", value(\.distance, 5), 0...1000)
    }
    if [.innerShadow, .dropShadow, .bevelEmboss, .satin].contains(effect.kind) {
      Toggle("Use Shared Light", isOn: value(\.useGlobalLight, true))
      if !effect.useGlobalLight { numeric("Angle", value(\.angle, 120), -180...180) }
    }
    if [.innerShadow, .innerGlow, .outerGlow, .dropShadow].contains(effect.kind) {
      numeric("Spread / Choke (%)", value(\.spread, 0), 0...100)
    }
    if effect.kind == .stroke {
      Picker("Position", selection: value(\.position, .outside)) {
        ForEach(LayerEffect.StrokePosition.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
      }
    }
    if effect.kind == .bevelEmboss {
      Text("Inner Bevel · Smooth").foregroundStyle(.secondary)
      numeric("Depth (%)", value(\.depth, 100), 1...1000)
      numeric("Soften", value(\.soften, 0), 0...16)
      ColorPicker("Highlight", selection: colour(value(\.highlightColor, .white)), supportsOpacity: false)
      numeric("Highlight (%)", scalar(value(\.highlightOpacity, 0.5)), 0...100)
      ColorPicker("Shadow", selection: colour(value(\.shadowColor, .black)), supportsOpacity: false)
      numeric("Shadow (%)", scalar(value(\.shadowOpacity, 0.5)), 0...100)
    }
    if effect.kind == .gradientOverlay && effect.advanced == nil {
      ColorPicker("Start Color", selection: colour(gradientColor(false)), supportsOpacity: false)
      ColorPicker("End Color", selection: colour(gradientColor(true)), supportsOpacity: false)
      numeric("Gradient Angle", Binding(get: { Double(effect.gradient?.placement.angle ?? 90) }, set: {
        let angle = Float($0); store.updateLayerEffect(selected) { $0.gradient?.placement.angle = angle }
      }), -180...180)
    }
    if effect.kind == .patternOverlay && effect.advanced == nil {
      Picker("Pattern", selection: Binding(get: { effect.pattern?.patternID ?? "" }, set: {
        let id = $0; store.updateLayerEffect(selected) { $0.pattern?.patternID = id }
      })) { ForEach(store.document.patterns ?? [], id: \.id) { Text($0.name).tag($0.id) } }
      numeric("Pattern Scale (%)", overlayPatternValue(\.scale, 100), 1...1000)
      numeric("Pattern Angle", overlayPatternValue(\.angle, 0), -180...180)
      Toggle("Link with Layer", isOn: Binding(get: { self.effect?.pattern?.linked ?? false }, set: {
        store.setPatternOverlayLinked(selected, linked: $0)
      }))
    }
  }
  private var validationError: String? {
    do { try draft?.style.validate(in: store.document);try draft?.globalLight?.validate(); return nil } catch { return error.localizedDescription }
  }
}

@MainActor extension AppDelegate {
  static var layerStyleMenuPaths: [String] {
    (["Blending Options…", "Global Light…"] + LayerEffect.Kind.allCases.map { $0.title + "…" }
      + ["Copy Layer Style", "Paste Layer Style", "Clear Layer Style"]).map { "Layer > Layer Style > " + $0 }
  }
  @objc func layerStyleMenu(_ sender: NSMenuItem) {
    switch sender.identifier?.rawValue.components(separatedBy: " > ").last {
    case "Blending Options…":store?.beginBlendingOptions()
    case "Global Light…": store?.beginGlobalLight()
    case "Copy Layer Style": store?.copyLayerStyle()
    case "Paste Layer Style": store?.pasteLayerStyle()
    case "Clear Layer Style": store?.clearLayerStyle()
    default:
      store?.beginLayerStyle(LayerEffect.Kind.allCases.first { $0.title + "…" == sender.title })
    }
  }
}
