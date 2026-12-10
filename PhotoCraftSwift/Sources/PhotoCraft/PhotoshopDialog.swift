import AppKit

/// Shared Photoshop 2026–styled dark modal dialog chrome and compact form builders.
/// Keeps every Photoshop-counterpart dialog consistent without bare macOS NSAlert icons.
@MainActor enum PhotoshopDialogChrome {
  static let windowBackground = NSColor(srgbRed: 0.165, green: 0.165, blue: 0.165, alpha: 1) // #2A2A2A
  static let surfaceBackground = NSColor(srgbRed: 0.125, green: 0.125, blue: 0.125, alpha: 1) // #202020
  static let cardBackground = NSColor(srgbRed: 0.195, green: 0.195, blue: 0.195, alpha: 1) // #323232
  static let dividerColor = NSColor(srgbRed: 0.255, green: 0.255, blue: 0.255, alpha: 1) // #414141
  static let accentBlue = NSColor(srgbRed: 0.078, green: 0.451, blue: 0.902, alpha: 1) // #1473E6
  static let mutedText = NSColor(srgbRed: 0.66, green: 0.66, blue: 0.66, alpha: 1)

  static func applyAppAppearance(theme: String? = nil) {
    let resolved = theme ?? PhotatoSettingsStore.shared.model.themeBrightness
    let name: NSAppearance.Name = resolved == "Light" ? .aqua : .darkAqua
    NSApp.appearance = NSAppearance(named: name)
  }

  static func sectionHeader(_ title: String) -> NSView {
    let box = NSStackView()
    box.orientation = .vertical
    box.alignment = .leading
    box.spacing = 4
    let label = NSTextField(labelWithString: title)
    label.font = .systemFont(ofSize: 11, weight: .semibold)
    label.textColor = mutedText
    let line = NSBox()
    line.boxType = .separator
    line.translatesAutoresizingMaskIntoConstraints = false
    box.addArrangedSubview(label)
    box.addArrangedSubview(line)
    line.widthAnchor.constraint(equalTo: box.widthAnchor).isActive = true
    return box
  }

  static func label(_ text: String, width: CGFloat? = nil, rightAligned: Bool = false) -> NSTextField {
    let field = NSTextField(labelWithString: text)
    field.font = .systemFont(ofSize: 12)
    field.alignment = rightAligned ? .right : .left
    if let width {
      field.translatesAutoresizingMaskIntoConstraints = false
      field.widthAnchor.constraint(equalToConstant: width).isActive = true
    }
    return field
  }

  static func row(label text: String, labelWidth: CGFloat = 110, control: NSView, unit: String? = nil) -> NSStackView {
    let stack = NSStackView()
    stack.orientation = .horizontal
    stack.alignment = .centerY
    stack.spacing = 8
    stack.addArrangedSubview(label(text, width: labelWidth, rightAligned: true))
    stack.addArrangedSubview(control)
    if let unit {
      let u = NSTextField(labelWithString: unit)
      u.font = .systemFont(ofSize: 12)
      u.textColor = mutedText
      stack.addArrangedSubview(u)
    }
    return stack
  }
}

/// Linked numeric text field + slider pair matching Photoshop adjustment/filter dialog controls.
@MainActor final class PhotoshopSliderControl: NSObject, NSTextFieldDelegate {
  let slider: NSSlider
  let field: NSTextField
  let view: NSStackView
  let range: ClosedRange<Double>
  let decimals: Int
  var onChange: ((Double) -> Void)?

  var doubleValue: Double {
    get { slider.doubleValue }
    set { setValue(newValue, notify: false) }
  }

  var intValue: Int { Int(slider.doubleValue.rounded()) }

  init(
    title: String,
    value: Double,
    range: ClosedRange<Double>,
    decimals: Int = 0,
    unit: String? = nil,
    labelWidth: CGFloat = 100
  ) {
    self.range = range
    self.decimals = decimals
    self.slider = NSSlider(value: value, minValue: range.lowerBound, maxValue: range.upperBound, target: nil, action: nil)
    self.field = NSTextField(string: "")
    self.view = NSStackView()
    super.init()

    slider.isContinuous = true
    slider.controlSize = .small
    slider.target = self
    slider.action = #selector(sliderMoved)

    field.alignment = .right
    field.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    field.delegate = self
    field.translatesAutoresizingMaskIntoConstraints = false
    field.widthAnchor.constraint(equalToConstant: decimals > 0 ? 64 : 54).isActive = true
    field.setAccessibilityLabel(title)

    let top = NSStackView()
    top.orientation = .horizontal
    top.alignment = .centerY
    top.spacing = 6
    let lbl = PhotoshopDialogChrome.label(title, width: labelWidth, rightAligned: false)
    let spacer = NSView()
    spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
    top.addArrangedSubview(lbl)
    top.addArrangedSubview(spacer)
    top.addArrangedSubview(field)
    if let unit {
      let u = NSTextField(labelWithString: unit)
      u.font = .systemFont(ofSize: 11)
      u.textColor = PhotoshopDialogChrome.mutedText
      top.addArrangedSubview(u)
    }

    view.orientation = .vertical
    view.alignment = .leading
    view.spacing = 4
    view.addArrangedSubview(top)
    view.addArrangedSubview(slider)
    top.translatesAutoresizingMaskIntoConstraints = false
    slider.translatesAutoresizingMaskIntoConstraints = false
    top.widthAnchor.constraint(equalTo: view.widthAnchor).isActive = true
    slider.widthAnchor.constraint(equalTo: view.widthAnchor).isActive = true

    setValue(value, notify: false)
  }

  func setValue(_ raw: Double, notify: Bool = true) {
    guard raw.isFinite else { return }
    let clamped = min(range.upperBound, max(range.lowerBound, raw))
    slider.doubleValue = clamped
    field.stringValue = decimals == 0
      ? String(Int(clamped.rounded()))
      : String(format: "%.\(decimals)f", clamped)
    if notify { onChange?(clamped) }
  }

  @objc private func sliderMoved() {
    setValue(slider.doubleValue, notify: true)
  }

  func controlTextDidChange(_ obj: Notification) {
    if let parsed = Double(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)), parsed.isFinite {
      let clamped = min(range.upperBound, max(range.lowerBound, parsed))
      slider.doubleValue = clamped
      onChange?(clamped)
    }
  }

  func controlTextDidEndEditing(_ obj: Notification) {
    let parsed = Double(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)) ?? slider.doubleValue
    setValue(parsed, notify: true)
  }
}

/// Reusable dark Photoshop 2026 modal panel presenter replacing bare NSAlert form popups.
@MainActor final class PhotoshopModalDialog: NSObject, NSWindowDelegate {
  let panel: PhotatoPanel
  private var result: NSApplication.ModalResponse = .cancel
  private var onSheetEnd: ((NSApplication.ModalResponse) -> Void)?
  private var customActions: [Int: () -> Void] = [:]
  private let primaryButton: NSButton

  init(
    title: String,
    subtitle: String? = nil,
    content: NSView,
    okTitle: String = "OK",
    cancelTitle: String? = "Cancel",
    extraButtons: [(title: String, action: () -> Void)] = [],
    minWidth: CGFloat = 340,
    initialFirstResponder: NSView? = nil
  ) {
    let panel = PhotatoPanel(
      contentRect: NSRect(x: 0, y: 0, width: max(minWidth, content.frame.width + 40), height: 220),
      styleMask: [.titled, .closable],
      backing: .buffered,
      defer: false
    )
    panel.title = title
    panel.appearance = NSApp.appearance ?? NSAppearance(named: .darkAqua)
    panel.backgroundColor = PhotoshopDialogChrome.windowBackground
    panel.isReleasedWhenClosed = false
    panel.tabbingMode = .disallowed
    self.panel = panel

    let okBtn = NSButton(title: okTitle, target: nil, action: nil)
    okBtn.bezelStyle = .rounded
    okBtn.keyEquivalent = "\r"
    okBtn.bezelColor = PhotoshopDialogChrome.accentBlue
    self.primaryButton = okBtn

    super.init()
    panel.delegate = self
    okBtn.target = self
    okBtn.action = #selector(confirm)

    let root = NSView()
    root.translatesAutoresizingMaskIntoConstraints = false

    let mainStack = NSStackView()
    mainStack.orientation = .vertical
    mainStack.alignment = .leading
    mainStack.spacing = 12
    mainStack.translatesAutoresizingMaskIntoConstraints = false

    if let subtitle, !subtitle.isEmpty {
      let sub = NSTextField(wrappingLabelWithString: subtitle)
      sub.font = .systemFont(ofSize: 11.5)
      sub.textColor = PhotoshopDialogChrome.mutedText
      sub.translatesAutoresizingMaskIntoConstraints = false
      mainStack.addArrangedSubview(sub)
      sub.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true
    }

    content.translatesAutoresizingMaskIntoConstraints = false
    mainStack.addArrangedSubview(content)
    if content.frame.width > 0 && content.constraints.isEmpty {
      content.widthAnchor.constraint(greaterThanOrEqualToConstant: content.frame.width).isActive = true
      content.heightAnchor.constraint(greaterThanOrEqualToConstant: content.frame.height).isActive = true
    }
    content.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true

    let sep = NSBox()
    sep.boxType = .separator
    sep.translatesAutoresizingMaskIntoConstraints = false
    mainStack.addArrangedSubview(sep)
    sep.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true

    let footer = NSStackView()
    footer.orientation = .horizontal
    footer.alignment = .centerY
    footer.spacing = 8
    footer.translatesAutoresizingMaskIntoConstraints = false

    for (idx, extra) in extraButtons.enumerated() {
      let btn = NSButton(title: extra.title, target: self, action: #selector(extraClicked(_:)))
      btn.tag = idx
      btn.bezelStyle = .rounded
      customActions[idx] = extra.action
      footer.addArrangedSubview(btn)
    }

    let spacer = NSView()
    spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
    footer.addArrangedSubview(spacer)

    if let cancelTitle {
      let cancelBtn = NSButton(title: cancelTitle, target: self, action: #selector(cancel))
      cancelBtn.bezelStyle = .rounded
      cancelBtn.keyEquivalent = "\u{1b}"
      footer.addArrangedSubview(cancelBtn)
    }
    footer.addArrangedSubview(okBtn)

    mainStack.addArrangedSubview(footer)
    footer.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true

    root.addSubview(mainStack)
    NSLayoutConstraint.activate([
      mainStack.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
      mainStack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -14),
      mainStack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
      mainStack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
      mainStack.widthAnchor.constraint(greaterThanOrEqualToConstant: minWidth - 36),
    ])

    panel.contentView = root
    root.layoutSubtreeIfNeeded()
    let fit = root.fittingSize
    panel.setContentSize(NSSize(width: max(minWidth, fit.width), height: fit.height))
    if let initialFirstResponder {
      panel.initialFirstResponder = initialFirstResponder
    }
  }

  var isPrimaryEnabled: Bool {
    get { primaryButton.isEnabled }
    set { primaryButton.isEnabled = newValue }
  }

  @discardableResult
  func runModal() -> NSApplication.ModalResponse {
    panel.center()
    let response = NSApp.runModal(for: panel)
    panel.orderOut(nil)
    return response
  }

  func beginSheet(for window: NSWindow, completion: @escaping (NSApplication.ModalResponse) -> Void) {
    onSheetEnd = completion
    window.beginSheet(panel) { [weak self] response in
      self?.panel.orderOut(nil)
      self?.onSheetEnd?(response)
      self?.onSheetEnd = nil
    }
  }

  private func finish(_ response: NSApplication.ModalResponse) {
    result = response
    if let parent = panel.sheetParent {
      parent.endSheet(panel, returnCode: response)
    } else if NSApp.modalWindow === panel {
      NSApp.stopModal(withCode: response)
    } else {
      panel.close()
    }
  }

  @objc private func confirm() { finish(.OK) }
  @objc private func cancel() { finish(.cancel) }
  @objc private func extraClicked(_ sender: NSButton) { customActions[sender.tag]?() }

  func windowWillClose(_ notification: Notification) {
    if NSApp.modalWindow === panel {
      NSApp.stopModal(withCode: .cancel)
    }
  }
}
