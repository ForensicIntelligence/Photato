import AppKit
import Foundation
import XCTest
@testable import PhotoCraft

final class MenuAppearanceTests: XCTestCase {
  @MainActor func testNamedSetsApplyVisibilityAndColorAndRestoreTemporaryReveal() throws {
    try PhotoshopMenuTests().withMenus { delegate, main in
      let prefs = delegate.controller.menuAppearance
      let view = try XCTUnwrap(main.item(withTitle: "View")?.submenu)
      let zoom = try XCTUnwrap(view.items.first { $0.identifier?.rawValue == "View > Zoom In" })
      let footer = try XCTUnwrap(view.items.first { $0.action == #selector(AppDelegate.showAllMenuItems(_:)) })
      let bindings = try XCTUnwrap(delegate.menuAppearanceBindings)
      let command = try XCTUnwrap(prefs.targets.first { $0.id == "View > Zoom In" })
      let editor = MenuAppearanceEditor(preferences: prefs)
      XCTAssertFalse(zoom.isHidden)
      XCTAssertTrue(footer.isHidden)
      XCTAssertFalse(prefs.targets.contains { $0.id.hasPrefix("shortcut-alias:") })
      XCTAssertFalse(prefs.targets.contains { $0.id.hasPrefix("Photato > Services > ") })
      editor.search = "Zoom In"
      XCTAssertTrue(editor.shownItems.contains(command))
      editor.edit(command.id) { $0.hidden = true; $0.color = .green }
      XCTAssertFalse(zoom.isHidden, "A draft edit must not change the open workspace")
      XCTAssertNil(zoom.attributedTitle)
      try editor.commit()
      let set = try XCTUnwrap(prefs.settings.selectedSet)
      XCTAssertEqual(set.name, "Custom")
      XCTAssertTrue(zoom.isHidden)
      XCTAssertFalse(footer.isHidden)
      XCTAssertTrue(zoom.allowsKeyEquivalentWhenHidden)
      XCTAssertEqual(zoom.attributedTitle?.string, "Zoom In")
      XCTAssertEqual(zoom.attributedTitle?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor,
        MenuItemColor.green.color)
      let revealed = try XCTUnwrap(bindings.temporaryReveal(view, settings: prefs.settings)?.menu)
      let revealedZoom = try XCTUnwrap(revealed.items.first { $0.identifier == zoom.identifier })
      let revealedFooter = try XCTUnwrap(revealed.items.first { $0.identifier == footer.identifier })
      XCTAssertNil(revealed.supermenu)
      XCTAssertFalse(revealedZoom.isHidden)
      XCTAssertTrue(revealedFooter.isHidden)
      XCTAssertEqual(revealedZoom.title, "Zoom In")
      XCTAssertEqual(revealedZoom.action, zoom.action)
      XCTAssertTrue(revealedZoom.target === zoom.target)
      XCTAssertTrue(zoom.isHidden)
      XCTAssertFalse(footer.isHidden)
      XCTAssertEqual(prefs.settings.selectedSet, set)

      var value = prefs.settings
      value.showColors = false
      try prefs.replace(value)
      XCTAssertNil(zoom.attributedTitle)
      XCTAssertTrue(zoom.isHidden)
      XCTAssertEqual(prefs.settings.selectedSet?.items[command.id]?.color, .green)
      bindings.update(view, settings: prefs.settings, revealWithCommand: true)
      XCTAssertFalse(zoom.isHidden)
      XCTAssertTrue(bindings.closeTracking(view))
      bindings.apply(prefs.settings, to: view)
      XCTAssertTrue(zoom.isHidden)

      delegate.selectEssentialsWorkspace()
      XCTAssertNil(prefs.settings.selectedSetID)
      XCTAssertEqual(prefs.settings.sets, [set])
      XCTAssertFalse(prefs.settings.showColors)
      XCTAssertFalse(zoom.isHidden)
      XCTAssertTrue(footer.isHidden)
      XCTAssertFalse(zoom.allowsKeyEquivalentWhenHidden)
    }
  }

  @MainActor func testHiddenEnabledMenuCommandStillDispatchesExactlyOnce() throws {
    final class Receiver: NSObject, NSMenuItemValidation {
      var calls = 0
      var available = true
      @objc func invoke(_ item: NSMenuItem) { calls += 1 }
      func validateMenuItem(_ item: NSMenuItem) -> Bool { available }
    }
    try PhotoshopMenuTests().withMenus { delegate, main in
      let preferences = delegate.controller.menuAppearance
      let view = try XCTUnwrap(main.item(withTitle: "View")?.submenu)
      let zoom = try XCTUnwrap(view.items.first { $0.identifier?.rawValue == "View > Zoom In" })
      let receiver = Receiver()
      zoom.target = receiver
      zoom.action = #selector(Receiver.invoke(_:))
      let set = MenuAppearanceSet(name: "Presentation", items: ["View > Zoom In": .init(hidden: true)])
      try preferences.replace(.init(selectedSetID: set.id, sets: [set]))
      XCTAssertTrue(zoom.isHidden)
      let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
        modifierFlags: zoom.keyEquivalentModifierMask, timestamp: 0, windowNumber: 0,
        context: nil, characters: zoom.keyEquivalent, charactersIgnoringModifiers: zoom.keyEquivalent,
        isARepeat: false, keyCode: 24))
      XCTAssertTrue(main.performKeyEquivalent(with: event))
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
      XCTAssertEqual(receiver.calls, 1)
      receiver.available = false
      _ = main.performKeyEquivalent(with: event)
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
      XCTAssertEqual(receiver.calls, 1)
    }
  }

  @MainActor func testPersistSetAndRejectOldDraftWithoutChangingLatestSettings() throws {
    let domain = "Photato.MenuAppearanceTests." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let prefs = MenuAppearancePreferences(defaults: defaults)
    let key = "View > Zoom In"
    prefs.targets = [MenuAppearanceTarget(id: key, title: "Zoom In", group: "View")]
    let current = MenuAppearanceEditor(preferences: prefs)
    let old = MenuAppearanceEditor(preferences: prefs)
    current.edit(key) { $0.color = .blue }
    current.setName = "Detail"
    current.saveAs()
    try current.commit()
    let reopened = MenuAppearancePreferences(defaults: defaults)
    XCTAssertEqual(reopened.settings, prefs.settings)
    XCTAssertEqual(reopened.settings.selectedSet?.name, "Detail")
    XCTAssertEqual(reopened.settings.selectedSet?.items[key]?.color, .blue)
    old.edit(key) { $0.hidden = true }
    XCTAssertThrowsError(try old.commit())
    XCTAssertFalse(prefs.settings.selectedSet?.items[key]?.hidden == true)
    let unchanged = prefs.revision
    try prefs.replace(prefs.settings)
    XCTAssertEqual(prefs.revision, unchanged)
  }

  @MainActor func testAuthenticatedMenuSettingsPermissionStaleValidationAndDocumentHistory() async throws {
    var targets: [MenuAppearanceTarget] = []
    try PhotoshopMenuTests().withMenus { delegate, _ in targets = delegate.controller.menuAppearance.targets }
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, document in
      let prefs = service.controller.menuAppearance
      prefs.targets = targets
      let path = AutomationService.menuAppearancePath
      let unauthenticated = try await helper.request(service, path: path, authenticate: false)
      XCTAssertEqual(unauthenticated.0.statusCode, 401)
      let status = try await helper.request(service, path: path)
      XCTAssertEqual(status.0.statusCode, 200)
      let settings = try XCTUnwrap(JSONSerialization.jsonObject(with: status.1) as? [String: Any])
      let revision = try XCTUnwrap(settings["revision"] as? String)
      XCTAssertEqual(settings["canUpdate"] as? Bool, false)
      let id = UUID().uuidString
      func update(_ command: String) -> [String: Any] {
        ["revision": revision, "settings": ["selectedSetID": id, "showColors": true, "sets": [[
          "id": id, "name": "Review", "items": [command: ["color": "indigo", "hidden": true]],
        ]]]]
      }
      let before = document.store.document
      let denied = try await helper.request(service, path: path, body: update("View > Zoom In"))
      XCTAssertEqual(denied.0.statusCode, 403)
      service.setPreferenceChangesEnabled(true)
      let invalid = try await helper.request(service, path: path, body: update("phony-menu-item"))
      XCTAssertEqual(invalid.0.statusCode, 422)
      XCTAssertEqual(prefs.revision.uuidString, revision)
      let saved = try await helper.request(service, path: path, body: update("View > Zoom In"))
      XCTAssertEqual(saved.0.statusCode, 200, String(decoding: saved.1, as: UTF8.self))
      XCTAssertEqual(prefs.settings.selectedSet?.items["View > Zoom In"], .init(hidden: true, color: .indigo))
      let stale = try await helper.request(service, path: path, body: update("View > Zoom In"))
      XCTAssertEqual(stale.0.statusCode, 409)
      XCTAssertEqual(document.store.document, before)
      XCTAssertTrue(document.store.session.undoStack.isEmpty)
      let caps = try await helper.request(service, path: "/v1/capabilities")
      let metadata = try XCTUnwrap(JSONSerialization.jsonObject(with: caps.1) as? [String: Any])
      XCTAssertEqual((metadata["menuAppearance"] as? [String: Any])?["scope"] as? String, "Application Menus")
    }
  }
}
