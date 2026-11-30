import AppKit
import Foundation
import PhotoCraftCore
import XCTest
@testable import PhotoCraft

final class PanelKeyboardShortcutTests: XCTestCase {
  @MainActor func testLayersUseOneAssignmentAcrossBothShortcutScopes() throws {
    try PhotoshopMenuTests().withMenus { delegate, menu in
      let preferences = delegate.controller.keyboardShortcuts
      let id = PanelShortcutCommand.layer(.newLayer).id
      let panel = try XCTUnwrap(preferences.targets.first { $0.id == id })
      let application = try XCTUnwrap(preferences.targets.first { $0.id == panel.assignmentID })
      XCTAssertEqual(panel.scope, .panelMenus)
      XCTAssertEqual(panel.group, "Layers")
      XCTAssertEqual(application.scope, .menus)
      XCTAssertEqual(application.id, "Layer > New > Layer…")
      XCTAssertEqual(panel.factory?.title, "⇧⌘N")
      XCTAssertEqual(panel.factory, application.factory)
      let menuItems = PhotoshopMenuTests().allItems(menu)
      let item = try XCTUnwrap(menuItems.first { $0.identifier?.rawValue == application.id })
      XCTAssertFalse(menuItems.contains { $0.identifier?.rawValue == id })

      let editor = KeyboardShortcutEditor(targets: preferences.targets, preferences: preferences)
      editor.scope = .panelMenus
      editor.search = "new layer"
      XCTAssertEqual(editor.visibleTargets.map(\.id), [id])
      let custom = try XCTUnwrap(EditorKeyEquivalent(key: "y", modifiers: [.control, .shift, .command]))
      editor.propose(.key(custom), on: panel)
      XCTAssertNil(editor.conflict)
      XCTAssertEqual(editor.shortcut(application), "⌃⇧⌘Y")
      XCTAssertEqual(editor.shortcut(panel), editor.shortcut(application))
      XCTAssertEqual(item.keyEquivalent, "n")

      try editor.commit()
      XCTAssertEqual(item.keyEquivalent, "y")
      XCTAssertEqual(item.keyEquivalentModifierMask, custom.modifiers)
      XCTAssertEqual(preferences.settings.selectedSet?.assignments, [application.id: .key(custom)])
      XCTAssertEqual((preferences.settings.selectedSet?.bindings(for: panel)), [custom])

      let independent = try XCTUnwrap(preferences.targets.first { $0.id == "panel:channels:newChannel" })
      editor.reload()
      editor.propose(.key(custom), on: independent)
      let conflict = try XCTUnwrap(editor.conflict)
      XCTAssertEqual(conflict.conflicts.map(\.id), [application.id])
      editor.apply(conflict)
      try editor.commit()
      XCTAssertTrue(preferences.settings.selectedSet?.bindings(for: panel).isEmpty == true)
      XCTAssertTrue(preferences.settings.selectedSet?.bindings(for: application).isEmpty == true)
      XCTAssertEqual(item.keyEquivalent, "")

      editor.reload()
      editor.propose(nil, on: panel)
      try editor.commit()
      XCTAssertEqual(item.keyEquivalent, "n")
      XCTAssertEqual(item.keyEquivalentModifierMask, [.shift, .command])
    }
  }

  @MainActor func testIndependentPanelKeyEquivalentUsesOneCurrentDocumentOperation() throws {
    try PhotoshopMenuTests().withMenus { delegate, menu in
      let documents = try (0..<2).map { _ in
        CraftNSDocument(model: try CraftNSDocument.blankModel(width: 4, height: 3, background: .clear))
      }
      for document in documents {
        delegate.controller.addDocument(document)
        document.makeWindowControllers()
      }
      defer {
        for document in documents.reversed() {
          document.store.renderTask?.cancel()
          document.close()
        }
      }
      let current = documents[0], other = documents[1]
      XCTAssertTrue(delegate.controller.documentWindows.activate(current))
      let preferences = delegate.controller.keyboardShortcuts
      let id = PanelShortcutCommand.channel(.newChannel).id
      let target = try XCTUnwrap(preferences.targets.first { $0.id == id })
      XCTAssertEqual(target.assignmentID, id)
      XCTAssertNil(target.factory)
      let nativeItem = try XCTUnwrap(PhotoshopMenuTests().allItems(menu).first { $0.identifier?.rawValue == id })
      XCTAssertTrue(nativeItem.isHidden)
      XCTAssertFalse(nativeItem.allowsKeyEquivalentWhenHidden)
      XCTAssertEqual(nativeItem.keyEquivalent, "")

      let flags: NSEvent.ModifierFlags = [.control, .command]
      let key = try XCTUnwrap(EditorKeyEquivalent(key: "u", modifiers: flags))
      let set = KeyboardShortcutSet(name: "Channels", assignments: [id: .key(key)])
      try preferences.replace(.init(selectedSetID: set.id, sets: [set]), targets: preferences.targets)
      XCTAssertTrue(nativeItem.allowsKeyEquivalentWhenHidden)
      XCTAssertEqual(nativeItem.keyEquivalent, "u")
      XCTAssertEqual(nativeItem.keyEquivalentModifierMask, flags)
      XCTAssertEqual(current.store.panelMenuTitle("New Channel…", shortcut: .channel(.newChannel)), "New Channel…  ⌃⌘U")

      let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
        modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
        characters: "u", charactersIgnoringModifiers: "u", isARepeat: false, keyCode: 32))
      XCTAssertTrue(delegate.validateMenuItem(nativeItem))
      XCTAssertTrue(menu.performKeyEquivalent(with: event))
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
      XCTAssertEqual(current.store.document.alphaChannels?.count, 1)
      XCTAssertEqual(current.store.session.undoStack.count, 1)
      XCTAssertEqual(other.store.document.alphaChannels?.count ?? 0, 0)

      current.store.beginChannelDialog(.newSpot)
      XCTAssertNotNil(current.store.channelDialog)
      XCTAssertFalse(delegate.validateMenuItem(nativeItem))
      delegate.runPanelShortcut(nativeItem)
      XCTAssertEqual(current.store.document.alphaChannels?.count, 1)
      current.store.channelDialog = nil

      XCTAssertTrue(delegate.controller.documentWindows.activate(other))
      delegate.runPanelShortcut(nativeItem)
      XCTAssertEqual(other.store.document.alphaChannels?.count, 1)
      XCTAssertEqual(current.store.document.alphaChannels?.count, 1)

      try preferences.replace(.init(sets: [set]), targets: preferences.targets)
      XCTAssertFalse(nativeItem.allowsKeyEquivalentWhenHidden)
      XCTAssertEqual(nativeItem.keyEquivalent, "")
      XCTAssertEqual(current.store.panelMenuTitle("New Channel…", shortcut: .channel(.newChannel)), "New Channel…")
    }
  }

  @MainActor func testNativeAPIValidatesAndCanonicalizesPanelTargets() async throws {
    var menuTargets: [KeyboardShortcutTarget] = []
    try PhotoshopMenuTests().withMenus { delegate, _ in
      menuTargets = delegate.controller.keyboardShortcuts.targets
    }
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, document in
      let preferences = service.controller.keyboardShortcuts
      preferences.targets = menuTargets
      let path = AutomationService.keyboardShortcutsPath
      let response = try await helper.request(service, path: path)
      let body = try XCTUnwrap(JSONSerialization.jsonObject(with: response.1) as? [String: Any])
      let revision = try XCTUnwrap(body["revision"] as? String)
      let targets = try XCTUnwrap(body["targets"] as? [[String: Any]])
      let alias = "panel:layers:newLayer"
      let canonical = "Layer > New > Layer…"
      let listed = try XCTUnwrap(targets.first { $0["id"] as? String == alias })
      XCTAssertEqual(listed["assignmentID"] as? String, canonical)
      let id = UUID().uuidString
      let binding: [String: Any] = ["key": "y", "modifierBits": 1048576 + 262144 + 131072]
      let blockedBinding: [String: Any] = ["key": "j", "modifierBits": 0]
      func update(_ assignments: [String: Any]) -> [String: Any] {
        ["revision": revision, "settings": ["selectedSetID": id, "sets": [[
          "id": id, "name": "Layers", "shiftCyclesTools": true, "assignments": assignments,
        ]]]]
      }
      let before = document.store.document
      let denied = try await helper.request(service, path: path, body: update([alias: binding]))
      XCTAssertEqual(denied.0.statusCode, 403)
      service.setPreferenceChangesEnabled(true)
      let contradictory = try await helper.request(service, path: path, body: update([alias: binding, canonical: NSNull()]))
      XCTAssertEqual(contradictory.0.statusCode, 422)
      let invalid = try await helper.request(service, path: path, body: update(["panel:channels:newChannel": blockedBinding]))
      XCTAssertEqual(invalid.0.statusCode, 422)
      XCTAssertEqual(preferences.revision.uuidString, revision)
      let saved = try await helper.request(service, path: path, body: update([alias: binding, canonical: binding]))
      XCTAssertEqual(saved.0.statusCode, 200, String(decoding: saved.1, as: UTF8.self))
      XCTAssertNil(preferences.settings.selectedSet?.assignments[alias])
      XCTAssertNotNil(preferences.settings.selectedSet?.assignments[canonical])
      XCTAssertEqual(document.store.document, before)
      XCTAssertTrue(document.store.session.undoStack.isEmpty)
      let stale = try await helper.request(service, path: path, body: update([alias: NSNull()]))
      XCTAssertEqual(stale.0.statusCode, 409)
    }
  }
}
