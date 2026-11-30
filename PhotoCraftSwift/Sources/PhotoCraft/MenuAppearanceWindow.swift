import AppKit
import PhotoCraftCore
import SwiftUI

@MainActor @Observable final class MenuAppearanceEditor {
  let preferences: MenuAppearancePreferences
  var draft: MenuAppearanceSettings
  var search = ""
  var setName = ""
  var naming = false
  var message: String?
  let revision: UUID

  init(preferences: MenuAppearancePreferences) {
    self.preferences = preferences
    draft = preferences.settings
    revision = preferences.revision
  }

  var shownItems: [MenuAppearanceTarget] {
    preferences.targets.filter {
      search.isEmpty || $0.title.localizedCaseInsensitiveContains(search)
        || $0.group.localizedCaseInsensitiveContains(search)
    }
  }

  func item(_ id: String) -> MenuItemAppearance {
    draft.selectedSet?.items[id] ?? .init()
  }

  func edit(_ id: String, _ update: (inout MenuItemAppearance) -> Void) {
    var replacement = item(id)
    update(&replacement)
    guard replacement != item(id) else { return }
    if let index = draft.sets.firstIndex(where: { $0.id == draft.selectedSetID }) {
      draft.sets[index].items[id] = replacement
    } else if draft.sets.count < 64 {
      let names = Set(draft.sets.map { $0.name.lowercased() })
      let name = (["Custom"] + (2...65).map { "Custom \($0)" })
        .first { !names.contains($0.lowercased()) } ?? "Custom"
      let set = MenuAppearanceSet(name: name, items: [id: replacement])
      draft.sets.append(set)
      draft.selectedSetID = set.id
    } else {
      message = "Delete a menu set before creating another."
    }
  }

  func saveAs() {
    let name = setName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard draft.sets.count < 64, !name.isEmpty, name.count <= 128,
      name.lowercased() != "defaults",
      !draft.sets.contains(where: { $0.name.lowercased() == name.lowercased() })
    else { message = "Choose an unused name for the new menu set."; return }
    let set = MenuAppearanceSet(name: name, items: draft.selectedSet?.items ?? [:])
    draft.sets.append(set)
    draft.selectedSetID = set.id
    naming = false
    message = nil
  }

  func deleteSet() {
    draft.sets.removeAll { $0.id == draft.selectedSetID }
    draft.selectedSetID = nil
  }

  func commit() throws {
    guard revision == preferences.revision else {
      throw CraftError.invalid("Menu settings changed. Reopen this window to load the latest sets.")
    }
    try preferences.replace(draft)
  }
}

struct MenuAppearanceEditorView: View {
  @Bindable var model: MenuAppearanceEditor
  var accept: () -> Void
  var cancel: () -> Void
  var keyboardShortcuts: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Picker("Menu Set", selection: $model.draft.selectedSetID) {
          Text("Defaults").tag(nil as UUID?)
          ForEach(model.draft.sets) { set in Text(set.name).tag(set.id as UUID?) }
        }.fixedSize()
        Button("Save As…") { model.setName = ""; model.message = nil; model.naming = true }
          .disabled(model.draft.sets.count >= 64)
        Button("Delete Set", role: .destructive) { model.deleteSet() }
          .disabled(model.draft.selectedSetID == nil)
        Spacer()
        Toggle("Show Menu Colors", isOn: $model.draft.showColors)
      }
      TextField("Search application menus", text: $model.search)
        .textFieldStyle(.roundedBorder)
        .accessibilityLabel("Search application menus")
      Table(model.shownItems) {
        TableColumn("Command", value: \.title).width(min: 160, ideal: 210)
        TableColumn("Menu", value: \.group).width(min: 140, ideal: 200)
        TableColumn("Visible") { row in
          Toggle("Show \(row.title)", isOn: Binding(
            get: { !model.item(row.id).hidden },
            set: { visible in model.edit(row.id) { $0.hidden = !visible } }))
            .labelsHidden()
        }.width(65)
        TableColumn("Color") { row in
          Picker("Color for \(row.title)", selection: Binding(
            get: { model.item(row.id).color },
            set: { color in model.edit(row.id) { $0.color = color } }
          )) {
            Text("None").tag(nil as MenuItemColor?)
            ForEach(MenuItemColor.allCases, id: \.self) { color in
              Text(color.title).foregroundStyle(Color(nsColor: color.color))
                .tag(color as MenuItemColor?)
            }
          }.labelsHidden()
        }.width(min: 85, ideal: 110)
      }
      if let message = model.message { Text(message).foregroundStyle(.secondary) }
      HStack {
        Button("Keyboard Shortcuts…", action: keyboardShortcuts)
        Spacer()
        Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
        Button("OK", action: accept).keyboardShortcut(.defaultAction)
      }
    }.padding(16)
      .frame(minWidth: 675, minHeight: 430)
      .sheet(isPresented: $model.naming) {
        VStack(alignment: .leading, spacing: 12) {
          TextField("Menu Set Name", text: $model.setName)
          if let message = model.message { Text(message).foregroundStyle(.secondary) }
          HStack {
            Spacer()
            Button("Cancel") { model.naming = false; model.message = nil }.keyboardShortcut(.cancelAction)
            Button("Save") { model.saveAs() }.keyboardShortcut(.defaultAction)
          }
        }.padding(20).frame(width: 375)
      }
  }
}

@MainActor final class MenuAppearanceWindow: NSWindowController {
  private let editor: MenuAppearanceEditor

  init(preferences: MenuAppearancePreferences, keyboardShortcuts: @escaping () -> Void) {
    editor = MenuAppearanceEditor(preferences: preferences)
    let window = PhotatoWindow(contentRect: NSRect(x: 0, y: 0, width: 770, height: 530),
      styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
    super.init(window: window)
    window.title = "Menus"
    window.contentMinSize = NSSize(width: 675, height: 430)
    window.isReleasedWhenClosed = false
    window.contentViewController = NSHostingController(rootView: MenuAppearanceEditorView(
      model: editor, accept: { [weak self] in self?.accept() }, cancel: { [weak self] in self?.close() },
      keyboardShortcuts: keyboardShortcuts))
    window.setContentSize(NSSize(width: 770, height: 530))
    window.center()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  private func accept() {
    do { try editor.commit(); close() }
    catch { editor.message = error.localizedDescription }
  }
}

@MainActor extension AppDelegate {
  @objc func showMenuAppearance() {
    guard NSApp.modalWindow == nil else { return }
    if menuAppearanceWindow?.window?.isVisible != true {
      menuAppearanceWindow = MenuAppearanceWindow(preferences: controller.menuAppearance) { [weak self] in
        self?.showKeyboardShortcuts()
      }
    }
    menuAppearanceWindow?.window?.makeKeyAndOrderFront(nil)
  }
}
