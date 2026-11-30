import AppKit

enum PanelShortcutCommand {
  case layer(LayerPanelAction)
  case channel(ChannelPanelAction)

  static var all: [Self] {
    LayerPanelAction.allCases.map(Self.layer) + ChannelPanelAction.allCases.map(Self.channel)
  }

  var id: String {
    switch self {
    case .layer(let action): "panel:layers:" + action.rawValue
    case .channel(let action): "panel:channels:" + action.rawValue
    }
  }

  func shortcutTarget(applicationTargets: [String: KeyboardShortcutTarget]) -> KeyboardShortcutTarget {
    switch self {
    case .layer(let action):
      let shared = action.applicationShortcutID.flatMap { applicationTargets[$0] }
      return .init(id: id, title: action.shortcutTitle, group: "Layers", scope: .panelMenus,
        factory: shared?.factory, factoryAliases: shared?.factoryAliases ?? [], sharedAssignmentID: shared?.id)
    case .channel(let action):
      return .init(id: id, title: action.title, group: "Channels", scope: .panelMenus, factory: nil)
    }
  }

  @MainActor func isEnabled(in store: EditorStore) -> Bool {
    switch self {
    case .layer(let action): store.canPerformLayerPanel(action)
    case .channel(let action): store.canPerformChannelPanel(action)
    }
  }

  @MainActor func perform(in store: EditorStore) {
    switch self {
    case .layer(let action): store.performLayerPanel(action)
    case .channel(let action): store.performChannelPanel(action)
    }
  }
}

extension EditorStore {
  func panelMenuTitle(_ title: String, shortcut command: PanelShortcutCommand) -> String {
    guard let preferences = documentController?.keyboardShortcuts,
      let target = preferences.targets.first(where: { $0.id == command.id }),
      let key = (preferences.settings.selectedSet ?? .init(name: "")).bindings(for: target).first
    else { return title }
    return title + "  " + key.title
  }
}

@MainActor extension AppDelegate {
  func panelShortcutStore(_ item: NSMenuItem) -> EditorStore? {
    guard NSApp.modalWindow == nil, NSApp.keyWindow?.attachedSheet == nil,
      let command = item.representedObject as? PanelShortcutCommand,
      let store, command.isEnabled(in: store)
    else { return nil }
    if let window = keyboardShortcutWindow?.window, NSApp.keyWindow === window { return nil }
    return store
  }

  @objc func runPanelShortcut(_ item: NSMenuItem) {
    guard let store = panelShortcutStore(item),
      let command = item.representedObject as? PanelShortcutCommand
    else { return }
    command.perform(in: store)
  }
}
