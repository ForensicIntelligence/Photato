import AppKit

@MainActor extension AppDelegate: NSMenuDelegate {
  func menuWillOpen(_ menu: NSMenu) {
    menuAppearanceBindings?.willOpen(menu)
    workflowGuideWindow?.menuWillOpen(menu)
  }

  func menuDidClose(_ menu: NSMenu) {
    workflowGuideWindow?.menuDidClose(menu)
    if menuAppearanceBindings?.closeTracking(menu) == true {
      DispatchQueue.main.async { [weak self, weak menu] in
        guard let self, let menu else { return }
        self.menuAppearanceBindings?.apply(self.controller.menuAppearance.settings, to: menu)
      }
    }
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    defer {
      let commandClick = NSApp.currentEvent.map { event in
        // System menu-bar tracking can deliver an AppKit-defined event.
        [.leftMouseDown, .leftMouseUp, .appKitDefined].contains(event.type)
          && (event.modifierFlags.contains(.command) || NSEvent.modifierFlags.contains(.command))
      } ?? false
      menuAppearanceBindings?.update(menu, settings: controller.menuAppearance.settings, revealWithCommand: commandClick)
    }
    if let transform = menu.items.first(where: { $0.identifier?.rawValue == "Edit > Transform" }) {
      let title = store.flatMap {
        $0.pathTarget == nil ? nil : ($0.transformDraft?.pathTransformTitle ??
          $0.pathChoicesForTransform.transformTitle ?? $0.pathTransformSelection.transformTitle)
      } ?? "Transform"
      transform.title = title
      transform.submenu?.title = title
    }
    if menu === recentDocumentsMenu { updateRecentDocumentsMenu(menu); return }
    if menu === workspaceMenu {
      updateWorkspaceMenu(menu)
      return
    }
    guard menu === documentWindowMenu else { return }
    for item in menu.items where item.identifier?.rawValue.hasPrefix("document-window:") == true {
      menu.removeItem(item)
    }
    let documents = controller.documents.compactMap { $0 as? CraftNSDocument }
    guard !documents.isEmpty else { return }
    let separator = NSMenuItem.separator()
    separator.identifier = NSUserInterfaceItemIdentifier("document-window:separator")
    menu.addItem(separator)
    for document in documents {
      let item = NSMenuItem(
        title: document.displayName, action: #selector(selectDocumentWindow(_:)), keyEquivalent: "")
      item.identifier = NSUserInterfaceItemIdentifier(
        "document-window:" + document.store.identity.uuidString)
      item.representedObject = document.store.identity
      item.target = self
      item.state = controller.currentDocument === document ? .on : .off
      menu.addItem(item)
    }
  }

  @objc func selectDocumentWindow(_ item: NSMenuItem) {
    guard let id = item.representedObject as? UUID,
      let document = controller.documents.compactMap({ $0 as? CraftNSDocument }).first(where: {
        $0.store.identity == id
      })
    else { return }
    document.showWindows()
  }

  @objc func consolidateDocumentWindows() { controller.documentWindows.consolidate() }
  @objc func floatDocumentWindow() {
    if let document = controller.currentDocument as? CraftNSDocument {
      controller.documentWindows.float(document)
    }
  }
  @objc func floatAllDocumentWindows() { controller.documentWindows.floatAll() }
  @objc func minimizeDocumentWindow() {
    controller.documentWindows.current?.window?.miniaturize(nil)
  }
  @objc func bringDocumentWindowsToFront() {
    let windows = controller.documentWindows
    let active = windows.current
    for group in windows.groups { group.window?.orderFront(nil) }
    active?.window?.makeKeyAndOrderFront(nil)
  }

  func validateDocumentWindowMenuItem(_ item: NSMenuItem) -> Bool? {
    let windows = controller.documentWindows
    let available =
      !windows.groups.isEmpty && windows.canChangeDocument
    switch item.action {
    case #selector(selectDocumentWindow(_:)):
      guard let id = item.representedObject as? UUID else { return false }
      return available
        && controller.documents.compactMap { $0 as? CraftNSDocument }.contains {
          $0.store.identity == id
        }
    case #selector(consolidateDocumentWindows), #selector(bringDocumentWindowsToFront):
      return available
    case #selector(floatDocumentWindow):
      return available && windows.current?.workspace.floating == false
        && windows.activeDocument != nil
    case #selector(floatAllDocumentWindows):
      return available && windows.applicationFrame?.workspace.documents.isEmpty == false
    case #selector(minimizeDocumentWindow):
      return available && windows.current?.window?.isMiniaturized == false
    default: return nil
    }
  }
}
