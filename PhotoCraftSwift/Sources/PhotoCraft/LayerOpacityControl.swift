import AppKit
import Observation
import PhotoCraftCore
import SwiftUI

@MainActor @Observable final class LayerOpacityDraft: Identifiable {
  let id = UUID()
  let layerID: UUID
  let lifecycle: UUID
  let session: UUID
  var value: Float

  init(store: EditorStore, layer: Layer) {
    layerID = layer.id
    lifecycle = store.layerPanelGeneration
    session = store.sessionGeneration
    value = layer.opacity
  }

  func matches(_ store: EditorStore) -> Bool {
    lifecycle == store.layerPanelGeneration && session == store.sessionGeneration
      && layerID == store.document.activeLayerID && !store.document.isLocked(layerID) && store.activeLayer?.isBackground != true
  }
}

extension EditorStore {
  var canBeginLayerOpacity: Bool {
    !geometryBusy && !aiBusy && !hasToneDraft && !coalescingChanges
      && historyOperation == nil && transformDraft == nil
      && activeLayer.map { !document.isLocked($0.id) && !$0.isBackground } == true
  }

  func beginLayerOpacity() {
    finishNumericField()
    finishLayerName()
    finishLayerFillOpacity()
    guard canBeginLayerOpacity, let layer = activeLayer else { return }
    stopTimelinePlayback(render: false)
    layerOpacityDraft = LayerOpacityDraft(store: self, layer: layer)
  }

  func previewLayerOpacity(_ value: Double, draftID: UUID) {
    guard let draft = layerOpacityDraft, draft.id == draftID, draft.matches(self),
      value.isFinite, (0...100).contains(value), !geometryBusy, !aiBusy
    else { return }
    let opacity = Float(value / 100)
    guard draft.value != opacity else { return }
    draft.value = opacity
    render()
  }

  func finishLayerOpacity(_ expected: UUID? = nil, cancel: Bool = false) {
    guard let draft = layerOpacityDraft, expected == nil || expected == draft.id else { return }
    layerOpacityDraft = nil
    if !cancel, draft.matches(self), canBeginLayerOpacity,
      activeLayer?.opacity != draft.value {
      perform(.opacity(draft.layerID, draft.value))
    } else {
      render()
    }
  }
}

/// Numeric entry and the pop-up share the existing opacity command. The slider
/// previews a draft so Escape leaves both the document and its history intact.
struct LayerOpacityControl: View {
  @Bindable var store: EditorStore
  var body: some View {
    HStack(spacing: 4) {
      ScrubbyOpacityLabel(
        title: "Opacity:",
        enabled: store.canBeginLayerOpacity,
        initialValue: { Double((store.layerOpacityDraft?.value ?? store.activeLayer?.opacity ?? 1) * 100) },
        onBegin: { store.beginLayerOpacity(); return store.layerOpacityDraft?.id },
        onChange: { value, id in store.previewLayerOpacity(value, draftID: id) },
        onEnd: { id, cancel in store.finishLayerOpacity(id, cancel: cancel) }
      ).fixedSize()
      HStack(spacing: 1) {
        NativeNumericField(
          store: store, label: "Layer opacity",
          value: Binding(
            get: { Double((store.layerOpacityDraft?.value ?? store.activeLayer?.opacity ?? 1) * 100) },
            set: { value in
              guard value.isFinite, store.canBeginLayerOpacity, let layer = store.activeLayer else { return }
              store.perform(.opacity(layer.id, Float(min(100, max(0, value)) / 100)))
            }), range: 0...100, alignment: .right
        ).frame(width: 30, height: 13).padding(3)
          .disabled(!store.canBeginLayerOpacity)
        Text("%")
        LayerOpacityPopup(store: store).frame(width: 15, height: 19)
      }.background(StudioTheme.field)
    }
    .onDisappear { store.finishLayerOpacity(cancel: true) }
  }
}

struct LayerOpacityPopup: NSViewRepresentable {
  let store: EditorStore
  func makeCoordinator() -> Coordinator { Coordinator(store: store) }
  func makeNSView(context: Context) -> NSButton {
    let button = NSButton()
    button.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)
    button.imageScaling = .scaleProportionallyDown
    button.isEnabled = context.environment.isEnabled && (store.canBeginLayerOpacity || store.layerOpacityDraft != nil)
    button.isBordered = false
    button.toolTip = "Show layer opacity slider"
    button.setAccessibilityLabel("Layer opacity slider")
    button.target = context.coordinator
    button.action = #selector(Coordinator.toggle(_:))
    return button
  }
  func updateNSView(_ button: NSButton, context: Context) {
    let coordinator = context.coordinator
    if coordinator.store !== store {
      coordinator.close(cancel: true)
      coordinator.store = store
    }
    button.isEnabled = context.environment.isEnabled
      && (store.canBeginLayerOpacity || store.layerOpacityDraft != nil)
    button.needsDisplay = true
    if let draft = store.layerOpacityDraft, draft.id == coordinator.draftID {
      coordinator.slider?.doubleValue = Double(draft.value * 100)
    } else if coordinator.popover.isShown { coordinator.close(cancel: true) }
  }
  static func dismantleNSView(_ button: NSButton, coordinator: Coordinator) {
    coordinator.close(cancel: true)
    button.target = nil
  }

  @MainActor final class Coordinator: NSObject, NSPopoverDelegate {
    var store: EditorStore
    let popover = NSPopover()
    var draftID: UUID?
    var slider: LayerOpacitySlider.OpacitySlider?
    var sliderCoordinator: LayerOpacitySlider.Coordinator?
    init(store: EditorStore) {
      self.store = store
      super.init()
      popover.behavior = .transient
      popover.animates = false
      popover.delegate = self
      popover.appearance = NSAppearance(named: .darkAqua)
    }
    @objc func toggle(_ button: NSButton) {
      if popover.isShown { close(cancel: false); return }
      store.beginLayerOpacity()
      guard let draft = store.layerOpacityDraft else { return }
      draftID = draft.id
      let slider = LayerOpacitySlider.OpacitySlider(frame: NSRect(x: 10, y: 10, width: 180, height: 22))
      slider.minValue = 0; slider.maxValue = 100
      slider.doubleValue = Double(draft.value * 100)
      slider.isContinuous = true
      slider.controlSize = .small
      slider.setAccessibilityLabel("Layer opacity")
      let target = LayerOpacitySlider.Coordinator(store: store, draft: draft)
      slider.target = target
      slider.action = #selector(LayerOpacitySlider.Coordinator.change(_:))
      slider.finish = { [weak self] cancel in self?.close(cancel: cancel) }
      self.slider = slider; sliderCoordinator = target
      let controller = NSViewController()
      controller.view = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 42))
      controller.view.addSubview(slider)
      popover.contentViewController = controller
      popover.contentSize = controller.view.frame.size
      popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }
    func popoverDidShow(_ notification: Notification) {
      guard let slider, let window = slider.window else { return }
      window.makeKey()
      window.makeFirstResponder(slider)
    }
    func close(cancel: Bool) {
      if let draftID { store.finishLayerOpacity(draftID, cancel: cancel) }
      popover.performClose(nil)
    }
    func popoverWillClose(_ notification: Notification) {
      if let draftID { store.finishLayerOpacity(draftID) }
      draftID = nil
    }
  }
}

struct LayerOpacitySlider: NSViewRepresentable {
  let store: EditorStore
  let draft: LayerOpacityDraft
  func makeCoordinator() -> Coordinator { Coordinator(store: store, draft: draft) }
  func makeNSView(context: Context) -> OpacitySlider {
    let slider = OpacitySlider()
    slider.minValue = 0
    slider.maxValue = 100
    slider.isContinuous = true
    slider.controlSize = .small
    slider.setAccessibilityLabel("Layer opacity")
    slider.target = context.coordinator
    slider.action = #selector(Coordinator.change(_:))
    slider.finish = { [weak store] cancel in store?.finishLayerOpacity(draft.id, cancel: cancel) }
    return slider
  }
  func updateNSView(_ slider: OpacitySlider, context: Context) {
    slider.doubleValue = Double(draft.value * 100)
    slider.isEnabled = draft.matches(store)
  }
  @MainActor final class Coordinator: NSObject {
    let store: EditorStore
    let draft: LayerOpacityDraft
    init(store: EditorStore, draft: LayerOpacityDraft) { self.store = store; self.draft = draft }
    @objc func change(_ slider: NSSlider) {
      store.previewLayerOpacity(slider.doubleValue.rounded(), draftID: draft.id)
    }
  }
  final class OpacitySlider: NSSlider {
    var finish: ((Bool) -> Void)?
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      window?.makeFirstResponder(self)
    }
    override func keyDown(with event: NSEvent) {
      switch event.keyCode {
      case 53: finish?(true)
      case 36, 76: finish?(false)
      case 123, 124, 125, 126:
        let direction = event.keyCode == 123 || event.keyCode == 125 ? -1.0 : 1.0
        let step = event.modifierFlags.contains(.shift) ? 10.0 : 1.0
        doubleValue = min(maxValue, max(minValue, doubleValue + direction * step))
        sendAction(action, to: target)
      default: super.keyDown(with: event)
      }
    }
  }
}

// MARK: - Inline Layer Fill Opacity & Photoshop Scrubby Slider Labels

@MainActor @Observable final class LayerFillOpacityDraft: Identifiable {
  let id = UUID()
  let layerID: UUID
  let lifecycle: UUID
  let session: UUID
  var value: Float

  init(store: EditorStore, layer: Layer) {
    layerID = layer.id
    lifecycle = store.layerPanelGeneration
    session = store.sessionGeneration
    value = layer.style?.fillOpacity ?? 1
  }

  func matches(_ store: EditorStore) -> Bool {
    guard lifecycle == store.layerPanelGeneration, session == store.sessionGeneration,
      layerID == store.document.activeLayerID, !store.document.isLocked(layerID),
      let layer = store.activeLayer, !layer.isBackground
    else { return false }
    if case .adjustment = layer.content { return false }
    return true
  }
}

extension EditorStore {
  var canBeginLayerFillOpacity: Bool {
    guard canBeginLayerOpacity, let layer = activeLayer else { return false }
    if case .adjustment = layer.content { return false }
    return true
  }

  func setLayerFillOpacity(_ value: Float) {
    guard value.isFinite, canBeginLayerFillOpacity, let layer = activeLayer else { return }
    let clamped = min(1, max(0, value))
    let current = layer.style?.fillOpacity ?? 1
    guard current != clamped else { return }
    var style = layer.style ?? LayerStyle()
    style.fillOpacity = clamped
    let normalized: LayerStyle? = (style == LayerStyle()) ? nil : style
    perform(.layerStyle([layer.id], normalized))
  }

  func beginLayerFillOpacity() {
    finishNumericField()
    finishLayerName()
    finishLayerOpacity()
    guard canBeginLayerFillOpacity, let layer = activeLayer else { return }
    stopTimelinePlayback(render: false)
    layerFillOpacityDraft = LayerFillOpacityDraft(store: self, layer: layer)
  }

  func previewLayerFillOpacity(_ value: Double, draftID: UUID) {
    guard let draft = layerFillOpacityDraft, draft.id == draftID, draft.matches(self),
      value.isFinite, (0...100).contains(value), !geometryBusy, !aiBusy
    else { return }
    let fillOpacity = Float(value / 100)
    guard draft.value != fillOpacity else { return }
    draft.value = fillOpacity
    render()
  }

  func finishLayerFillOpacity(_ expected: UUID? = nil, cancel: Bool = false) {
    guard let draft = layerFillOpacityDraft, expected == nil || expected == draft.id else { return }
    layerFillOpacityDraft = nil
    if !cancel, draft.matches(self), canBeginLayerFillOpacity,
      let layer = activeLayer, (layer.style?.fillOpacity ?? 1) != draft.value {
      var style = layer.style ?? LayerStyle()
      style.fillOpacity = draft.value
      let normalized: LayerStyle? = (style == LayerStyle()) ? nil : style
      perform(.layerStyle([draft.layerID], normalized))
    } else {
      render()
    }
  }
}

struct LayerFillOpacityControl: View {
  @Bindable var store: EditorStore
  var body: some View {
    HStack(spacing: 4) {
      ScrubbyOpacityLabel(
        title: "Fill:",
        enabled: store.canBeginLayerFillOpacity,
        initialValue: { Double((store.layerFillOpacityDraft?.value ?? store.activeLayer?.style?.fillOpacity ?? 1) * 100) },
        onBegin: { store.beginLayerFillOpacity(); return store.layerFillOpacityDraft?.id },
        onChange: { value, id in store.previewLayerFillOpacity(value, draftID: id) },
        onEnd: { id, cancel in store.finishLayerFillOpacity(id, cancel: cancel) }
      ).fixedSize()
      HStack(spacing: 1) {
        NativeNumericField(
          store: store, label: "Layer fill opacity",
          value: Binding(
            get: { Double((store.layerFillOpacityDraft?.value ?? store.activeLayer?.style?.fillOpacity ?? 1) * 100) },
            set: { value in
              guard value.isFinite else { return }
              store.setLayerFillOpacity(Float(min(100, max(0, value)) / 100))
            }), range: 0...100, alignment: .right
        ).frame(width: 30, height: 13).padding(3)
          .disabled(!store.canBeginLayerFillOpacity)
        Text("%")
        LayerFillOpacityPopup(store: store).frame(width: 15, height: 19)
      }.background(StudioTheme.field)
    }
    .onDisappear { store.finishLayerFillOpacity(cancel: true) }
  }
}

struct LayerFillOpacityPopup: NSViewRepresentable {
  let store: EditorStore
  func makeCoordinator() -> Coordinator { Coordinator(store: store) }
  func makeNSView(context: Context) -> NSButton {
    let button = NSButton()
    button.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)
    button.imageScaling = .scaleProportionallyDown
    button.isEnabled = context.environment.isEnabled && (store.canBeginLayerFillOpacity || store.layerFillOpacityDraft != nil)
    button.isBordered = false
    button.toolTip = "Show layer fill opacity slider"
    button.setAccessibilityLabel("Layer fill opacity slider")
    button.target = context.coordinator
    button.action = #selector(Coordinator.toggle(_:))
    return button
  }
  func updateNSView(_ button: NSButton, context: Context) {
    let coordinator = context.coordinator
    if coordinator.store !== store {
      coordinator.close(cancel: true)
      coordinator.store = store
    }
    button.isEnabled = context.environment.isEnabled
      && (store.canBeginLayerFillOpacity || store.layerFillOpacityDraft != nil)
    button.needsDisplay = true
    if let draft = store.layerFillOpacityDraft, draft.id == coordinator.draftID {
      coordinator.slider?.doubleValue = Double(draft.value * 100)
    } else if coordinator.popover.isShown { coordinator.close(cancel: true) }
  }
  static func dismantleNSView(_ button: NSButton, coordinator: Coordinator) {
    coordinator.close(cancel: true)
    button.target = nil
  }

  @MainActor final class Coordinator: NSObject, NSPopoverDelegate {
    var store: EditorStore
    let popover = NSPopover()
    var draftID: UUID?
    var slider: LayerOpacitySlider.OpacitySlider?
    var sliderTarget: SliderTarget?
    init(store: EditorStore) {
      self.store = store
      super.init()
      popover.behavior = .transient
      popover.animates = false
      popover.delegate = self
      popover.appearance = NSAppearance(named: .darkAqua)
    }
    @objc func toggle(_ button: NSButton) {
      if popover.isShown { close(cancel: false); return }
      store.beginLayerFillOpacity()
      guard let draft = store.layerFillOpacityDraft else { return }
      draftID = draft.id
      let slider = LayerOpacitySlider.OpacitySlider(frame: NSRect(x: 10, y: 10, width: 180, height: 22))
      slider.minValue = 0; slider.maxValue = 100
      slider.doubleValue = Double(draft.value * 100)
      slider.isContinuous = true
      slider.controlSize = .small
      slider.setAccessibilityLabel("Layer fill opacity")
      let target = SliderTarget(store: store, draft: draft)
      slider.target = target
      slider.action = #selector(SliderTarget.change(_:))
      slider.finish = { [weak self] cancel in self?.close(cancel: cancel) }
      self.slider = slider; sliderTarget = target
      let controller = NSViewController()
      controller.view = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 42))
      controller.view.addSubview(slider)
      popover.contentViewController = controller
      popover.contentSize = controller.view.frame.size
      popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }
    func popoverDidShow(_ notification: Notification) {
      guard let slider, let window = slider.window else { return }
      window.makeKey()
      window.makeFirstResponder(slider)
    }
    func close(cancel: Bool) {
      if let draftID { store.finishLayerFillOpacity(draftID, cancel: cancel) }
      popover.performClose(nil)
    }
    func popoverWillClose(_ notification: Notification) {
      if let draftID { store.finishLayerFillOpacity(draftID) }
      draftID = nil
    }
    @MainActor final class SliderTarget: NSObject {
      let store: EditorStore
      let draft: LayerFillOpacityDraft
      init(store: EditorStore, draft: LayerFillOpacityDraft) { self.store = store; self.draft = draft }
      @objc func change(_ slider: NSSlider) {
        store.previewLayerFillOpacity(slider.doubleValue.rounded(), draftID: draft.id)
      }
    }
  }
}

/// Photoshop-style scrubby slider label: drag horizontally over "Opacity:" or "Fill:"
/// to scrub 0...100% live (Shift = faster, Option = finer, Escape = cancel).
struct ScrubbyOpacityLabel: NSViewRepresentable {
  let title: String
  let enabled: Bool
  let initialValue: () -> Double
  let onBegin: () -> UUID?
  let onChange: (Double, UUID) -> Void
  let onEnd: (UUID, Bool) -> Void

  func makeNSView(context: Context) -> ScrubbyLabelView { ScrubbyLabelView() }
  func sizeThatFits(_ proposal: ProposedViewSize, nsView: ScrubbyLabelView, context: Context) -> CGSize? {
    nsView.intrinsicContentSize
  }
  func updateNSView(_ view: ScrubbyLabelView, context: Context) {
    view.title = title
    view.isEnabled = enabled
    view.initialValue = initialValue
    view.onBegin = onBegin
    view.onChange = onChange
    view.onEnd = onEnd
    view.invalidateIntrinsicContentSize()
    view.needsDisplay = true
  }

  @MainActor final class ScrubbyLabelView: NSView {
    var title: String = "" { didSet { label.stringValue = title } }
    var isEnabled = true { didSet { label.alphaValue = isEnabled ? 1 : 0.45 } }
    var initialValue: (() -> Double)?
    var onBegin: (() -> UUID?)?
    var onChange: ((Double, UUID) -> Void)?
    var onEnd: ((UUID, Bool) -> Void)?

    private let label = NSTextField(labelWithString: "")
    private var drag: (draftID: UUID, startX: CGFloat, startValue: Double)?

    override init(frame frameRect: NSRect) {
      super.init(frame: frameRect)
      label.font = NSFont.systemFont(ofSize: 11)
      label.textColor = NSColor.labelColor
      label.translatesAutoresizingMaskIntoConstraints = false
      addSubview(label)
      NSLayoutConstraint.activate([
        label.leadingAnchor.constraint(equalTo: leadingAnchor),
        label.trailingAnchor.constraint(equalTo: trailingAnchor),
        label.centerYAnchor.constraint(equalTo: centerYAnchor),
      ])
      toolTip = "Drag left or right to scrub value (Hold Shift for faster, Option for finer)"
    }
    required init?(coder: NSCoder) { nil }
    override var intrinsicContentSize: NSSize { label.intrinsicContentSize }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() {
      super.resetCursorRects()
      if isEnabled { addCursorRect(bounds, cursor: .resizeLeftRight) }
    }
    override func mouseDown(with event: NSEvent) {
      guard isEnabled, let startValue = initialValue?(), let draftID = onBegin?() else { return }
      drag = (draftID, event.locationInWindow.x, startValue)
      NSCursor.resizeLeftRight.push()
    }
    override func mouseDragged(with event: NSEvent) {
      guard let drag else { return }
      let dx = Double(event.locationInWindow.x - drag.startX)
      let scale: Double = event.modifierFlags.contains(.shift) ? 2.0 : (event.modifierFlags.contains(.option) ? 0.25 : 1.0)
      let next = min(100, max(0, (drag.startValue + dx * scale).rounded()))
      onChange?(next, drag.draftID)
    }
    override func mouseUp(with event: NSEvent) {
      guard let drag else { return }
      self.drag = nil
      NSCursor.pop()
      onEnd?(drag.draftID, false)
    }
    override func cancelOperation(_ sender: Any?) {
      guard let drag else { return }
      self.drag = nil
      NSCursor.pop()
      onEnd?(drag.draftID, true)
    }
  }
}
