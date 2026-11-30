import AppKit

enum TaskspaceShortcutContext: String, CaseIterable {
  case selectMask
  case contentAwareFill

  enum Command: String {
    case hand, brush, refineEdge, eraseRefinement, lasso, swapBrushMode
    case smallerBrush, largerBrush, nextView, showOriginal, undo, redo
  }

  var title: String {
    switch self {
    case .selectMask: "Select and Mask"
    case .contentAwareFill: "Content-Aware Fill"
    }
  }

  struct Entry {
    let command: Command
    let target: KeyboardShortcutTarget

    fileprivate init(_ command: Command, _ title: String, in context: TaskspaceShortcutContext,
      key: String, modifiers: NSEvent.ModifierFlags = []) {
      self.command = command
      target = .init(id: "taskspace:\(context.rawValue):\(command.rawValue)",
        title: title, group: context.title, scope: .taskspaces,
        factory: EditorKeyEquivalent(key: key, modifiers: modifiers))
    }
  }

  var entries: [Entry] {
    let local: [Entry]
    switch self {
    case .selectMask:
      local = [
        .init(.brush, "Brush", in: self, key: "b"),
        .init(.refineEdge, "Refine Edge Brush", in: self, key: "r"),
        .init(.eraseRefinement, "Erase Refinement", in: self, key: "e"),
        .init(.lasso, "Lasso", in: self, key: "l"),
        .init(.nextView, "Next View Mode", in: self, key: "f"),
      ]
    case .contentAwareFill:
      local = [
        .init(.brush, "Sampling Brush", in: self, key: "b"),
        .init(.lasso, "Lasso", in: self, key: "l"),
        .init(.swapBrushMode, "Switch Sampling Brush Mode", in: self, key: "e"),
      ]
    }
    return local + [
      .init(.hand, "Hand", in: self, key: "h"),
      .init(.smallerBrush, "Decrease Brush Size", in: self, key: "["),
      .init(.largerBrush, "Increase Brush Size", in: self, key: "]"),
      .init(.showOriginal, "Show Original While Held", in: self, key: "x"),
      .init(.undo, "Undo", in: self, key: "z", modifiers: .command),
      .init(.redo, "Redo", in: self, key: "z", modifiers: [.command, .shift]),
    ]
  }

  static let targets = allCases.flatMap { $0.entries.map(\.target) }

  func action(for shortcut: EditorKeyEquivalent, set: KeyboardShortcutSet?) -> Command? {
    entries.first { entry in
      set?.bindings(for: entry.target).contains(shortcut) ?? (entry.target.factory == shortcut)
    }?.command
  }

  func shortcut(for command: Command, set: KeyboardShortcutSet?) -> EditorKeyEquivalent? {
    guard let target = entries.first(where: { $0.command == command })?.target else { return nil }
    if let set { return set.bindings(for: target).first }
    return target.factory
  }

  func help(_ title: String, command: Command, set: KeyboardShortcutSet?) -> String {
    guard let key = shortcut(for: command, set: set) else { return title }
    return "\(title) (\(key.title))"
  }
}

/// Dispatch taskspace shortcuts only to the focused editing canvas. Temporarily showing the
/// original records the physical key and restores the prior preview even if the set changes.
@MainActor class TaskspaceShortcutCanvas: ModifierCursorView {
  var shortcutContext: TaskspaceShortcutContext? { nil }
  var shortcutPreferences: KeyboardShortcutPreferences? { nil }
  var originalPreviewVisible: Bool { false }
  private var heldPreview: (keyCode: UInt16, wasVisible: Bool)?

  func changeOriginalPreview(_ visible: Bool) {}
  func performTaskspaceCommand(_ command: TaskspaceShortcutContext.Command) -> Bool { false }

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    guard window?.firstResponder === self, let key = EditorKeyEquivalent(event: event, allowRepeat: true),
      key.canAssignToMenu, dispatch(key, physicalKey: event.keyCode)
    else { return super.performKeyEquivalent(with: event) }
    return true
  }

  override func keyDown(with event: NSEvent) {
    updateCursorModifiers(event.modifierFlags)
    defer { refreshToolCursor() }
    guard let key = EditorKeyEquivalent(event: event, allowRepeat: true) else {
      super.keyDown(with: event)
      return
    }
    if key.key == " ", key.modifiers.isEmpty {
      spaceHeld = true
    } else if !dispatch(key, physicalKey: event.keyCode) {
      super.keyDown(with: event)
    }
  }

  override func keyUp(with event: NSEvent) {
    if event.keyCode == heldPreview?.keyCode {
      releasePreview()
    } else if event.keyCode == 49 {
      spaceHeld = false
    } else {
      super.keyUp(with: event)
    }
  }

  override func resignFirstResponder() -> Bool {
    guard super.resignFirstResponder() else { return false }
    releasePreview()
    return true
  }

  override func clearCursorInput() {
    super.clearCursorInput()
    releasePreview()
  }

  private func dispatch(_ key: EditorKeyEquivalent, physicalKey: UInt16) -> Bool {
    let set = shortcutPreferences?.settings.selectedSet
    guard let command = shortcutContext?.action(for: key, set: set) else { return false }
    if command == .showOriginal {
      if heldPreview == nil {
        heldPreview = (physicalKey, originalPreviewVisible)
        changeOriginalPreview(true)
      }
      return true
    }
    guard performTaskspaceCommand(command) else { return false }
    needsDisplay = true
    return true
  }

  private func releasePreview() {
    guard let previous = heldPreview else { return }
    heldPreview = nil
    changeOriginalPreview(previous.wasVisible)
  }
}
