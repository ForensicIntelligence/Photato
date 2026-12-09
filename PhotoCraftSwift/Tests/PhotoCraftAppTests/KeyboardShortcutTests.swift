import AppKit
import Foundation
import PhotoCraftCore
import XCTest
@testable import PhotoCraft

final class KeyboardShortcutTests: XCTestCase {
  @MainActor func testFactoryMenuBindingsRestoreAliasesAndKeepFirstResponderDispatch() throws {
    let app = NSApplication.shared
    let originalMenu = app.mainMenu, services = app.servicesMenu, help = app.helpMenu, windows = app.windowsMenu
    defer {
      app.mainMenu = originalMenu
      app.servicesMenu = services
      app.helpMenu = help
      app.windowsMenu = windows
    }
    let delegate = AppDelegate(workspaces: WorkspaceLibrary())
    delegate.installPhotoshopMenus()
    let edit = try XCTUnwrap(app.mainMenu?.item(withTitle: "Edit")?.submenu)
    let preferences = delegate.controller.keyboardShortcuts
    let copy = try XCTUnwrap(edit.item(withTitle: "Copy"))
    let alias = try XCTUnwrap(edit.items.first { $0.identifier?.rawValue == "shortcut-alias:Edit > Copy" })
    let editor = try XCTUnwrap(edit.item(withTitle: "Keyboard Shortcuts…"))
    XCTAssertEqual(editor.keyEquivalent, "k")
    XCTAssertEqual(editor.keyEquivalentModifierMask, [.command, .shift, .option])
    XCTAssertEqual(editor.action, #selector(AppDelegate.showKeyboardShortcuts))
    let copyAction = try XCTUnwrap(copy.action)
    XCTAssertNil(copy.target)
    XCTAssertEqual(copy.keyEquivalent, "c")
    XCTAssertEqual(copy.keyEquivalentModifierMask, [.command])
    XCTAssertEqual(alias.keyEquivalent, "\u{f706}")
    XCTAssertTrue(alias.allowsKeyEquivalentWhenHidden)

    let key = try XCTUnwrap(EditorKeyEquivalent(key: "c", modifiers: [.command, .control]))
    let set = KeyboardShortcutSet(name: "Proofing", assignments: ["Edit > Copy": .key(key)])
    try preferences.replace(.init(selectedSetID: set.id, sets: [set]), targets: preferences.targets)
    XCTAssertEqual(copy.keyEquivalentModifierMask, [.command, .control])
    XCTAssertEqual(alias.keyEquivalent, "")
    XCTAssertNil(copy.target)
    XCTAssertEqual(copy.action, copyAction)

    try preferences.replace(.init(sets: [set]), targets: preferences.targets)
    XCTAssertEqual(copy.keyEquivalentModifierMask, [.command])
    XCTAssertEqual(alias.keyEquivalent, "\u{f706}")
  }

  @MainActor func testReassignConflictAsOneChangeAndPersistExplicitClear() throws {
    let suite = "Photato.KeyboardShortcutTests." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let preferences = KeyboardShortcutPreferences(defaults: defaults)
    let key = try XCTUnwrap(EditorKeyEquivalent(key: "c", modifiers: .command))
    let copy = KeyboardShortcutTarget(id: "copy", title: "Copy", group: "Edit", scope: .menus, factory: key)
    let other = KeyboardShortcutTarget(id: "other", title: "Proof", group: "View", scope: .menus, factory: nil)
    let targets = [copy, other]
    let editor = KeyboardShortcutEditor(targets: targets, preferences: preferences)
    editor.propose(.key(key), on: other)
    XCTAssertEqual(editor.conflict?.conflicts, [copy])
    XCTAssertEqual(preferences.settings, .init())
    let bad = KeyboardShortcutSet(name: "Conflict", assignments: [other.id: .key(key)])
    XCTAssertThrowsError(try preferences.replace(.init(selectedSetID: bad.id, sets: [bad]), targets: targets))
    editor.apply(try XCTUnwrap(editor.conflict))
    XCTAssertEqual(preferences.settings, .init())
    try editor.commit()
    let reapplied = KeyboardShortcutPreferences(defaults: defaults)
    XCTAssertEqual(reapplied.settings, preferences.settings)
    XCTAssertEqual(reapplied.settings.selectedSet?.assignments[copy.id], .clear)
    XCTAssertEqual(reapplied.settings.selectedSet?.assignments[other.id], .key(key))

    let revision = preferences.revision
    try preferences.replace(preferences.settings, targets: targets)
    XCTAssertEqual(preferences.revision, revision)
    let stale = KeyboardShortcutEditor(targets: targets, preferences: preferences)
    try preferences.replace(.init(), targets: targets)
    XCTAssertThrowsError(try stale.commit())
  }

  @MainActor func testNormalStartupRestoresShortcutsAndIsolatedStartupUsesDefaults() throws {
    let suite = "Photato.KeyboardShortcutTests." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let first = PhotatoApp.makeDelegate(isolatedSession: false, shortcutDefaults: defaults)
    let brush = try XCTUnwrap(KeyboardShortcutPreferences.toolTargets.first { $0.id == "tool:brush" })
    let set = KeyboardShortcutSet(name: "Painting", assignments: [brush.id: .clear])
    let settings = KeyboardShortcutSettings(selectedSetID: set.id, sets: [set])
    try first.controller.keyboardShortcuts.replace(settings, targets: [brush])
    let reopened = PhotatoApp.makeDelegate(isolatedSession: false, shortcutDefaults: defaults)
    XCTAssertEqual(reopened.controller.keyboardShortcuts.settings, settings)
    let isolated = PhotatoApp.makeDelegate(isolatedSession: true, shortcutDefaults: defaults)
    XCTAssertEqual(isolated.controller.keyboardShortcuts.settings, .init())
  }

  @MainActor func testNativeHTTPUpdatesToolDispatchAndLeavesDocumentHistoryAlone() async throws {
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, document in
      let preferences = service.controller.keyboardShortcuts
      preferences.targets = KeyboardShortcutPreferences.toolTargets
      let path = AutomationService.keyboardShortcutsPath
      let initial = try await helper.request(service, path: path)
      XCTAssertEqual(initial.0.statusCode, 200)
      let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: initial.1) as? [String: Any])
      let revision = try XCTUnwrap(fields["revision"] as? String)
      XCTAssertEqual(fields["canUpdate"] as? Bool, false)
      let targets = try XCTUnwrap(fields["targets"] as? [[String: Any]])
      XCTAssertTrue(targets.contains { $0["id"] as? String == "tool:brush" })
      let unauthenticated = try await helper.request(service, path: path, authenticate: false)
      XCTAssertEqual(unauthenticated.0.statusCode, 401)

      let set = UUID().uuidString
      let body: [String: Any] = [
        "revision": revision,
        "settings": [
          "selectedSetID": set,
          "sets": [[
            "id": set, "name": "Painting",
            "shiftCyclesTools": false,
            "assignments": [
              "tool:brush": ["key": "h", "modifierBits": 0],
              "tool:quickMask": ["key": "z", "modifierBits": 0],
              "tool:zoom": ["key": "y", "modifierBits": 0],
              "tool:historyBrush": NSNull(),
              "tool:artHistoryBrush": NSNull(),
              "tool:hand": NSNull(),
              "tool:swapColors": NSNull(),
            ],
          ]],
        ],
      ]
      let blocked = try await helper.request(service, path: path, body: body)
      XCTAssertEqual(blocked.0.statusCode, 403)
      service.setPreferenceChangesEnabled(true)

      let store = document.store
      let previous = store.document
      XCTAssertTrue(store.chooseShortcut("h", cycle: false))
      XCTAssertEqual(store.tool, .hand)
      let changed = try await helper.request(service, path: path, body: body)
      XCTAssertEqual(changed.0.statusCode, 200, String(decoding: changed.1, as: UTF8.self))
      XCTAssertTrue(store.chooseShortcut("h", cycle: false))
      XCTAssertEqual(store.tool, .brush)
      XCTAssertEqual(store.shortcut(for: WorkspaceCatalog.tool("brush")), "h")
      XCTAssertFalse(store.handleSwatchShortcut("x"))
      XCTAssertTrue(store.handleSwatchShortcut("d"))
      XCTAssertTrue(store.chooseShortcut("l", cycle: true))
      XCTAssertEqual(store.tool, .lasso)
      XCTAssertTrue(store.chooseShortcut("l", cycle: false))
      XCTAssertEqual(store.tool, .polygonLasso)
      XCTAssertTrue(store.chooseShortcut("y", cycle: false))
      XCTAssertEqual(store.tool, .zoom)
      XCTAssertEqual(store.document, previous)
      XCTAssertTrue(store.session.undoStack.isEmpty)
      XCTAssertEqual(store.canvasControlLabel("Quick Mask Mode", id: "quickMask", factory: "q"), "Quick Mask Mode (Z)")
      XCTAssertEqual(store.canvasControlLabel("Swap Colors", id: "swapColors", factory: "x"), "Swap Colors")
      let q = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: 0, context: nil, characters: "q", charactersIgnoringModifiers: "q", isARepeat: false, keyCode: 12))
      let z = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: 0, context: nil, characters: "z", charactersIgnoringModifiers: "z", isARepeat: false, keyCode: 6))
      XCTAssertFalse(store.handleComponentShortcut(q))
      XCTAssertNil(store.document.quickMask)
      XCTAssertTrue(store.handleComponentShortcut(z))
      XCTAssertNotNil(store.document.quickMask)
      let stale = try await helper.request(service, path: path, body: body)
      XCTAssertEqual(stale.0.statusCode, 409)
      let capabilities = try await helper.request(service, path: "/v1/capabilities")
      let contract = try XCTUnwrap(JSONSerialization.jsonObject(with: capabilities.1) as? [String: Any])
      XCTAssertEqual((contract["keyboardShortcuts"] as? [String: Any])?["path"] as? String, path)
    }
  }
}
