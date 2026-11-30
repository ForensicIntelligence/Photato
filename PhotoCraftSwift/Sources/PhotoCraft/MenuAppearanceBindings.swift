import AppKit

@MainActor final class MenuAppearanceBindings {
  private struct Item {
    let target: MenuAppearanceTarget
    let native: NSMenuItem
    let allowsHiddenShortcut: Bool
  }

  private struct Group {
    let menu: NSMenu
    let items: [Item]
    let separators: [NSMenuItem]
    let reveal: NSMenuItem
  }

  private var groups: [ObjectIdentifier: Group] = [:]
  private(set) var targets: [MenuAppearanceTarget] = []
  private var requestedReveal = Set<ObjectIdentifier>()
  private var openingPoints: [ObjectIdentifier: NSPoint] = [:]

  init(menu: NSMenu, owner: AppDelegate) {
    for item in menu.items {
      if let submenu = item.submenu { register(submenu, owner: owner) }
    }
  }

  private func register(_ menu: NSMenu, owner: AppDelegate) {
    guard menu !== NSApp.servicesMenu else { return }
    let rows: [Item] = menu.items.compactMap { item in
      guard let id = item.identifier?.rawValue, id.contains(" > "),
        !item.isHidden, !item.isAlternate, !item.isSeparatorItem,
        !id.hasPrefix("shortcut-alias:"), !id.hasPrefix("stamp:")
      else { return nil }
      let path = id.components(separatedBy: " > ")
      let target = MenuAppearanceTarget(id: id, title: path.last ?? item.title,
        group: path.dropLast().joined(separator: " › "))
      return Item(target: target, native: item, allowsHiddenShortcut: item.allowsKeyEquivalentWhenHidden)
    }
    if let first = rows.first {
      let reveal = NSMenuItem(title: "Show All Menu Items", action: #selector(AppDelegate.showAllMenuItems(_:)),
        keyEquivalent: "")
      reveal.target = owner
      // AppKit derives an identifier from the selector unless one is assigned.
      reveal.identifier = NSUserInterfaceItemIdentifier("menu-appearance:show-all:" + first.target.id)
      reveal.isHidden = true
      menu.addItem(reveal)
      groups[ObjectIdentifier(menu)] = Group(menu: menu, items: rows,
        separators: menu.items.filter(\.isSeparatorItem), reveal: reveal)
      targets += rows.map(\.target)
    }
    for item in rows {
      if let submenu = item.native.submenu { register(submenu, owner: owner) }
    }
  }

  func apply(_ settings: MenuAppearanceSettings) {
    for group in groups.values { apply(settings, to: group.menu) }
  }

  func apply(_ settings: MenuAppearanceSettings, to menu: NSMenu) {
    let id = ObjectIdentifier(menu)
    guard let group = groups[id] else { return }
    let expanded = requestedReveal.contains(id)
    let styles = settings.selectedSet?.items ?? [:]
    var hasHidden = false
    for row in group.items {
      let style = styles[row.target.id]
      let hidden = style?.hidden == true
      hasHidden = hasHidden || hidden
      row.native.isHidden = hidden && !expanded
      row.native.allowsKeyEquivalentWhenHidden = row.allowsHiddenShortcut
        || (hidden && row.native.action != nil && row.native.submenu == nil)
      if settings.showColors, let color = style?.color {
        row.native.attributedTitle = NSAttributedString(string: row.native.title,
          attributes: [.foregroundColor: color.color])
      } else if row.native.attributedTitle != nil {
        row.native.attributedTitle = nil
      }
    }
    group.reveal.isHidden = !hasHidden || expanded
    for separator in group.separators { separator.isHidden = false }
    guard hasHidden && !expanded else { return }
    var seenRow = false
    var separator: NSMenuItem?
    for item in menu.items where !item.isHidden && !item.isAlternate && item !== group.reveal {
      if item.isSeparatorItem {
        item.isHidden = true
        if seenRow && separator == nil { separator = item }
      } else {
        separator?.isHidden = false
        separator = nil
        seenRow = true
      }
    }
  }

  func update(_ menu: NSMenu, settings: MenuAppearanceSettings, revealWithCommand: Bool) {
    let id = ObjectIdentifier(menu)
    guard groups[id] != nil else { return }
    if revealWithCommand { requestedReveal.insert(id) }
    apply(settings, to: menu)
  }

  func willOpen(_ menu: NSMenu) {
    let id = ObjectIdentifier(menu)
    if groups[id] != nil { openingPoints[id] = NSEvent.mouseLocation }
  }

  func closeTracking(_ menu: NSMenu) -> Bool {
    requestedReveal.remove(ObjectIdentifier(menu)) != nil
  }

  func temporaryReveal(_ menu: NSMenu, settings: MenuAppearanceSettings)
    -> (menu: NSMenu, location: NSPoint)? {
    let id = ObjectIdentifier(menu)
    guard let group = groups[id], !group.reveal.isHidden else { return nil }
    requestedReveal.insert(id)
    apply(settings, to: menu)
    defer {
      _ = closeTracking(menu)
      apply(settings, to: menu)
    }
    // Use a detached menu so showing it does not restart menu-bar tracking.
    guard let copy = menu.copy() as? NSMenu else { return nil }
    copy.delegate = nil
    return (copy, openingPoints[id] ?? NSEvent.mouseLocation)
  }
}

@MainActor extension AppDelegate {
  func bindMenuAppearance(to menu: NSMenu) {
    let binding = MenuAppearanceBindings(menu: menu, owner: self)
    menuAppearanceBindings = binding
    let preferences = controller.menuAppearance
    preferences.targets = binding.targets
    binding.apply(preferences.settings)
    preferences.didChange = { [weak self] in
      guard let self else { return }
      self.menuAppearanceBindings?.apply(self.controller.menuAppearance.settings)
    }
  }

  @objc func showAllMenuItems(_ item: NSMenuItem) {
    guard let menu = item.menu else { return }
    DispatchQueue.main.async { [weak self, weak menu] in
      guard let self, let menu, NSApp.modalWindow == nil else { return }
      guard let reveal = self.menuAppearanceBindings?.temporaryReveal(
        menu, settings: self.controller.menuAppearance.settings)
      else { return }
      reveal.menu.popUp(positioning: nil, at: reveal.location, in: nil)
    }
  }
}
