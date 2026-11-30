import AppKit

@MainActor struct KeyboardShortcutMenuBindings {
  private struct Row {
    let target: KeyboardShortcutTarget
    let item: NSMenuItem
    let aliases: [NSMenuItem]
  }

  private let rows: [Row]
  let targets: [KeyboardShortcutTarget]

  init(menu: NSMenu, panelOwner: AppDelegate? = nil) {
    func leaves(_ menu: NSMenu) -> [NSMenuItem] {
      menu.items.flatMap { item -> [NSMenuItem] in
        if let submenu = item.submenu {
          return submenu === NSApp.servicesMenu ? [] : leaves(submenu)
        }
        return item.action == nil || item.identifier == nil || item.action == #selector(AppDelegate.runPanelShortcut(_:))
          ? [] : [item]
      }
    }
    let items = leaves(menu)
    let prefix = "shortcut-alias:"
    let aliases = Dictionary(grouping: items.filter { $0.identifier?.rawValue.hasPrefix(prefix) == true }) {
      String($0.identifier!.rawValue.dropFirst(prefix.count))
    }
    func key(_ item: NSMenuItem) -> EditorKeyEquivalent? {
      .init(key: item.keyEquivalent, modifiers: item.keyEquivalentModifierMask)
    }
    var registered = Set<String>()
    let applicationRows: [Row] = items.compactMap { item in
      guard let id = item.identifier?.rawValue, !id.hasPrefix(prefix), registered.insert(id).inserted
      else { return nil }
      let paths = id.replacingOccurrences(of: "stamp:", with: "").components(separatedBy: " > ")
      let title = id.hasPrefix("stamp:") ? item.title : paths.last ?? item.title
      let group = paths.dropLast().joined(separator: " › ")
      let alternateItems = aliases[id] ?? []
      let target = KeyboardShortcutTarget(id: id, title: title, group: group, scope: .menus,
        factory: key(item), factoryAliases: alternateItems.compactMap(key))
      return Row(target: target, item: item, aliases: alternateItems)
    }
    let applicationTargets = applicationRows.map(\.target)
    var panelTargets: [KeyboardShortcutTarget] = []
    var independentRows: [Row] = []
    if let panelOwner, let windowMenu = menu.item(withTitle: "Window")?.submenu {
      let applicationByID = Dictionary(uniqueKeysWithValues: applicationTargets.map { ($0.id, $0) })
      for command in PanelShortcutCommand.all {
        let target = command.shortcutTarget(applicationTargets: applicationByID)
        panelTargets.append(target)
        guard target.sharedAssignmentID == nil else { continue }
        let item = NSMenuItem(title: target.title, action: #selector(AppDelegate.runPanelShortcut(_:)),
          keyEquivalent: "")
        item.identifier = NSUserInterfaceItemIdentifier(target.id)
        item.target = panelOwner
        item.representedObject = command
        item.isHidden = true
        windowMenu.addItem(item)
        independentRows.append(Row(target: target, item: item, aliases: []))
      }
    }
    rows = applicationRows + independentRows
    targets = applicationTargets + panelTargets
  }

  func apply(_ profile: KeyboardShortcutSet?) {
    for row in rows {
      let assignment = profile?.assignments[row.target.assignmentID]
      if row.target.scope == .panelMenus {
        row.item.allowsKeyEquivalentWhenHidden = switch assignment {
        case .key: true
        default: false
        }
      }
      switch assignment {
      case .key(let key):
        install(key, on: row.item)
        for alias in row.aliases { install(nil, on: alias) }
      case .clear:
        install(nil, on: row.item)
        for alias in row.aliases { install(nil, on: alias) }
      case nil:
        install(row.target.factory, on: row.item)
        for (alias, chord) in zip(row.aliases, row.target.factoryAliases) {
          install(chord, on: alias)
        }
      }
    }
  }

  private func install(_ equivalent: EditorKeyEquivalent?, on item: NSMenuItem) {
    item.keyEquivalent = equivalent?.key ?? ""
    item.keyEquivalentModifierMask = equivalent?.modifiers ?? []
  }
}

extension KeyboardShortcutPreferences {
  func effectiveToolKey(id: String, factory: String) -> String {
    switch settings.selectedSet?.assignments["tool:" + id] {
    case .key(let key): return key.key
    case .clear: return ""
    case nil: return factory
    }
  }

  static var toolTargets: [KeyboardShortcutTarget] {
    let tools = WorkspaceCatalog.groups.flatMap { group in
      let name = group.first?.title ?? ""
      return group.compactMap { tool -> KeyboardShortcutTarget? in
        guard tool.native != nil else { return nil }
        return .init(id: "tool:" + tool.id, title: tool.title, group: name, scope: .tools,
          factory: .init(key: tool.shortcut.lowercased(), modifiers: []))
      }
    }
    return tools + [
      .init(id: "tool:quickMask", title: "Quick Mask Mode", group: "Selection", scope: .tools,
        factory: .init(key: "q", modifiers: [])),
      .init(id: "tool:resetColors", title: "Default Foreground and Background Colors",
        group: "Swatches", scope: .tools, factory: .init(key: "d", modifiers: [])),
      .init(id: "tool:swapColors", title: "Switch Foreground and Background Colors",
        group: "Swatches", scope: .tools, factory: .init(key: "x", modifiers: [])),
    ]
  }
}

@MainActor extension AppDelegate {
  func bindKeyboardShortcuts(to menu: NSMenu) {
    let preferences = controller.keyboardShortcuts
    let bindings = KeyboardShortcutMenuBindings(menu: menu, panelOwner: self)
    shortcutMenuBindings = bindings
    preferences.targets = bindings.targets + KeyboardShortcutPreferences.toolTargets + TaskspaceShortcutContext.targets
    bindings.apply(preferences.settings.selectedSet)
    preferences.didChange = { [weak self] in
      guard let self else { return }
      self.shortcutMenuBindings?.apply(self.controller.keyboardShortcuts.settings.selectedSet)
    }
  }

  @objc func showKeyboardShortcuts() {
    guard NSApp.modalWindow == nil else { return }
    let preferences = controller.keyboardShortcuts
    if keyboardShortcutWindow?.window?.isVisible != true {
      keyboardShortcutWindow = KeyboardShortcutWindow(targets: preferences.targets, preferences: preferences,
        showMenus: { [weak self] in self?.showMenuAppearance() })
    }
    keyboardShortcutWindow?.showWindow(nil)
  }
}
