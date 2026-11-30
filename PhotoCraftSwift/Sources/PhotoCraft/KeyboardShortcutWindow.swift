import AppKit
import Observation
import PhotoCraftCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable final class KeyboardShortcutEditor {
  typealias Target = KeyboardShortcutTarget

  struct Change {
    let id: String
    let assignment: KeyboardShortcutAssignment?
    let conflicts: [Target]
  }

  let targets: [Target]
  let preferences: KeyboardShortcutPreferences
  var draft: KeyboardShortcutSettings
  var loadedRevision: UUID
  var scope: Target.Scope = .menus
  var search = ""
  var selectedID: String?
  var recordingID: String?
  var conflict: Change?
  var message: String?
  var newSetName = ""
  var namingSet = false

  init(targets: [Target], preferences: KeyboardShortcutPreferences) {
    self.targets = targets
    self.preferences = preferences
    draft = preferences.settings
    loadedRevision = preferences.revision
  }

  var visibleTargets: [Target] {
    targets.filter {
      $0.scope == scope && (
        search.isEmpty || $0.title.localizedCaseInsensitiveContains(search)
          || $0.group.localizedCaseInsensitiveContains(search)
          || shortcut($0).localizedCaseInsensitiveContains(search))
    }
  }

  var selection: Target? { visibleTargets.first { $0.id == selectedID } }

  func shortcut(_ target: Target) -> String {
    let bindings = (draft.selectedSet ?? .init(name: "")).bindings(for: target)
    return bindings.first?.title ?? ""
  }

  func beginRecording() {
    guard let selection else { return }
    recordingID = selection.id
    message = nil
    conflict = nil
  }

  func capture(_ event: NSEvent) -> Bool {
    guard let id = recordingID, let target = targets.first(where: { $0.id == id }) else { return false }
    if event.keyCode == 53 {
      recordingID = nil
      return true
    }
    let key = EditorKeyEquivalent(event: event)
    guard let key, target.accepts(key) else {
      message = target.recordingInstruction
      return true
    }
    recordingID = nil
    propose(.key(key), on: target)
    return true
  }

  func propose(_ assignment: KeyboardShortcutAssignment?, on target: Target) {
    let set = draft.selectedSet ?? .init(name: "")
    guard set.assignments[target.assignmentID] != assignment else { return }
    var updated = set
    updated.assignments[target.assignmentID] = assignment
    let collisions = updated.bindings(for: target).flatMap {
      set.conflicts(for: $0, assigning: target, among: targets)
    }
    var seen = Set<String>()
    let change = Change(id: target.assignmentID, assignment: assignment,
      conflicts: collisions.filter { seen.insert($0.assignmentID).inserted })
    message = nil
    if change.conflicts.isEmpty {
      apply(change)
    } else {
      conflict = change
    }
  }

  func apply(_ change: Change) {
    editSet { set in
      set.assignments[change.id] = change.assignment
      for entry in change.conflicts { set.assignments[entry.assignmentID] = .clear }
    }
    conflict = nil
  }

  func editSet(_ edit: (inout KeyboardShortcutSet) -> Void) {
    if let index = draft.sets.firstIndex(where: { $0.id == draft.selectedSetID }) {
      edit(&draft.sets[index])
    } else {
      var set = KeyboardShortcutSet(name: uniqueName("Custom"))
      edit(&set)
      draft.sets.append(set)
      draft.selectedSetID = set.id
    }
  }

  private func uniqueName(_ base: String) -> String {
    let names = Set(draft.sets.map { $0.name.lowercased() } + ["defaults"])
    if !names.contains(base.lowercased()) { return base }
    return (2...(names.count + 1)).lazy.map { "\(base) \($0)" }
      .first { !names.contains($0.lowercased()) } ?? base
  }

  func addSet() {
    let name = newSetName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, uniqueName(name) == name else {
      message = "Choose a different name for the shortcut set."
      return
    }
    var set = draft.selectedSet ?? .init(name: name)
    set.id = UUID()
    set.name = name
    draft.sets.append(set)
    draft.selectedSetID = set.id
    namingSet = false
    message = nil
  }

  func removeSet() {
    guard let id = draft.selectedSetID else { return }
    draft.sets.removeAll { $0.id == id }
    draft.selectedSetID = nil
    conflict = nil
    recordingID = nil
  }

  func reload() {
    draft = preferences.settings
    loadedRevision = preferences.revision
  }

  func commit() throws {
    guard loadedRevision == preferences.revision else {
      throw CraftError.invalid("The shortcut settings changed. Reopen this window to load the latest sets.")
    }
    try preferences.replace(draft, targets: targets)
  }

  func htmlSummary() -> String {
    func escape(_ value: String) -> String {
      value.replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;")
    }
    let title = escape(draft.selectedSet?.name ?? "Defaults")
    let set = draft.selectedSet ?? .init(name: "")
    let rows = targets.map { target in
      let keys = set.bindings(for: target).map(\.title).joined(separator: ", ")
      return "<tr><td>\(escape(target.group))</td><td>\(escape(target.title))</td><td>\(escape(keys))</td></tr>"
    }.joined(separator: "\n")
    return """
      <!doctype html>
      <meta charset="utf-8">
      <title>Photato Keyboard Shortcuts</title>
      <h1>Photato Keyboard Shortcuts</h1>
      <p>\(title)</p>
      <table><thead><tr><th>Group</th><th>Command</th><th>Shortcut</th></tr></thead>
      <tbody>\(rows)</tbody></table>
      """
  }
}

struct KeyboardShortcutEditorView: View {
  @Bindable var model: KeyboardShortcutEditor
  let done: () -> Void
  let cancel: () -> Void
  let summarize: () -> Void
  var showMenus: (() -> Void)? = nil

  var body: some View {
    VStack(spacing: 12) {
      HStack {
        Picker("Shortcut Set", selection: $model.draft.selectedSetID) {
          Text("Defaults").tag(nil as UUID?)
          ForEach(model.draft.sets) { set in Text(set.name).tag(set.id as UUID?) }
        }
        .fixedSize()
        Button("Save As…") {
          model.newSetName = ""
          model.message = nil
          model.namingSet = true
        }
        Button("Delete Set", role: .destructive) { model.removeSet() }
          .disabled(model.draft.selectedSetID == nil)
        Spacer()
        Picker("Shortcuts For", selection: $model.scope) {
          ForEach(KeyboardShortcutTarget.Scope.allCases, id: \.self) { scope in
            Text(scope.rawValue).tag(scope)
          }
        }
        .fixedSize()
      }
      TextField("Search shortcuts", text: $model.search)
        .textFieldStyle(.roundedBorder)
        .accessibilityLabel("Search shortcuts")
      Table(model.visibleTargets, selection: $model.selectedID) {
        TableColumn("Command") { entry in Text(entry.title) }.width(min: 210, ideal: 280)
        TableColumn("Group") { entry in Text(entry.group) }.width(min: 150, ideal: 205)
        TableColumn("Shortcut") { entry in
          let shortcut = model.shortcut(entry)
          Text(shortcut.isEmpty ? "—" : shortcut).monospaced()
        }.width(min: 90, ideal: 130)
      }
      if let recordingID = model.recordingID,
        let entry = model.targets.first(where: { $0.id == recordingID }) {
        HStack {
          Text("Press a shortcut for \(entry.title).")
          Spacer()
          Button("Stop Recording") { model.recordingID = nil }
        }
      }
      if let change = model.conflict {
        HStack {
          Text("Already assigned to \(change.conflicts.map(\.title).joined(separator: ", ")).")
          Spacer()
          Button("Keep Existing") { model.conflict = nil }
          Button("Reassign") { model.apply(change) }
        }
      }
      if let message = model.message {
        Text(message).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
          .accessibilityAddTraits(.updatesFrequently)
      }
      HStack {
        Button("Record Shortcut") { model.beginRecording() }.disabled(model.selection == nil)
        Button("Clear Shortcut") {
          if let selection = model.selection { model.propose(.clear, on: selection) }
        }.disabled(model.selection == nil)
        Button("Use Default") {
          if let selection = model.selection { model.propose(nil, on: selection) }
        }.disabled(model.selection == nil)
        Spacer()
        if model.scope == .tools {
          Toggle("Use Shift to Cycle Tools", isOn: Binding(
            get: { model.draft.selectedSet?.shiftCyclesTools ?? true },
            set: { enabled in model.editSet { $0.shiftCyclesTools = enabled } }))
        }
      }
      Divider()
      HStack {
        Button("Summarize…", action: summarize)
        if let showMenus { Button("Menus…", action: showMenus) }
        Spacer()
        Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
        Button("OK", action: done).keyboardShortcut(.defaultAction)
          .disabled(model.recordingID != nil || model.conflict != nil)
      }
    }
    .padding(16)
    .frame(minWidth: 670, idealWidth: 790, minHeight: 430, idealHeight: 550)
    .onChange(of: model.scope) { _, _ in resetInteraction() }
    .onChange(of: model.draft.selectedSetID) { _, _ in resetInteraction() }
    .onChange(of: model.selectedID) { _, _ in resetInteraction() }
    .sheet(isPresented: $model.namingSet) {
      VStack(alignment: .leading, spacing: 13) {
        TextField("Set Name", text: $model.newSetName)
        if let message = model.message { Text(message).foregroundStyle(.secondary) }
        HStack {
          Spacer()
          Button("Cancel") { model.namingSet = false; model.message = nil }.keyboardShortcut(.cancelAction)
          Button("Save") { model.addSet() }.keyboardShortcut(.defaultAction)
            .disabled(model.newSetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }.padding(20).frame(width: 390)
    }
  }

  private func resetInteraction() {
    model.recordingID = nil
    model.conflict = nil
    model.message = nil
  }
}

@MainActor final class KeyboardShortcutWindow: NSWindowController, NSWindowDelegate {
  private let editor: KeyboardShortcutEditor
  private var monitor: Any?
  private var capturedKeyCode: UInt16?

  init(targets: [KeyboardShortcutTarget], preferences: KeyboardShortcutPreferences, showMenus: (() -> Void)? = nil) {
    editor = KeyboardShortcutEditor(targets: targets, preferences: preferences)
    let window = PhotatoWindow(contentRect: NSRect(x: 0, y: 0, width: 790, height: 550),
      styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
    super.init(window: window)
    window.title = "Keyboard Shortcuts"
    window.contentMinSize = NSSize(width: 670, height: 430)
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.contentViewController = NSHostingController(rootView: KeyboardShortcutEditorView(
      model: editor, done: { [weak self] in self?.accept() }, cancel: { [weak self] in self?.close() },
      summarize: { [weak self] in self?.saveSummary() }, showMenus: showMenus))
    window.setContentSize(NSSize(width: 790, height: 550))
    window.center()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  override func showWindow(_ sender: Any?) {
    if window?.isVisible != true { editor.reload() }
    if monitor == nil {
      monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
        guard let self, event.window === self.window else { return event }
        if self.capturedKeyCode == event.keyCode {
          if event.type == .keyUp { self.capturedKeyCode = nil }
          return nil
        }
        guard event.type == .keyDown, self.editor.capture(event) else { return event }
        self.capturedKeyCode = event.keyCode
        return nil
      }
    }
    window?.makeKeyAndOrderFront(sender)
  }

  func windowWillClose(_ notification: Notification) {
    editor.recordingID = nil
    editor.conflict = nil
    capturedKeyCode = nil
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
  }

  func windowDidResignKey(_ notification: Notification) {
    editor.recordingID = nil
    capturedKeyCode = nil
  }

  private func accept() {
    do { try editor.commit(); close() }
    catch { editor.message = error.localizedDescription }
  }

  private func saveSummary() {
    guard let window else { return }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.html]
    panel.nameFieldStringValue = "Photato Keyboard Shortcuts.html"
    panel.beginSheetModal(for: window) { [weak self] response in
      guard response == .OK, let self, let url = panel.url else { return }
      do { try self.editor.htmlSummary().write(to: url, atomically: true, encoding: .utf8) }
      catch { self.editor.message = error.localizedDescription }
    }
  }
}
