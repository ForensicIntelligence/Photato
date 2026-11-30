import AppKit
import Foundation
import PhotoCraftCore
import XCTest
@testable import PhotoCraft

final class TaskspaceKeyboardShortcutTests: XCTestCase {
  @MainActor func testTaskspaceHTTPUsesFocusedWorkspaceWithoutChangingDocumentOrFactoryTools() async throws {
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, document in
      let preferences = service.controller.keyboardShortcuts
      preferences.targets = KeyboardShortcutPreferences.toolTargets + TaskspaceShortcutContext.targets
      let path = AutomationService.keyboardShortcutsPath
      let config = try await helper.request(service, path: path)
      XCTAssertEqual(config.0.statusCode, 200)
      let response = try XCTUnwrap(JSONSerialization.jsonObject(with: config.1) as? [String: Any])
      let revision = try XCTUnwrap(response["revision"] as? String)
      let targets = try XCTUnwrap(response["targets"] as? [[String: Any]])
      XCTAssertEqual(Set(targets.filter { $0["scope"] as? String == "Taskspaces" }.compactMap {
        $0["group"] as? String
      }), ["Select and Mask", "Content-Aware Fill"])
      let editor = KeyboardShortcutEditor(targets: preferences.targets, preferences: preferences)
      editor.scope = .taskspaces
      editor.search = "sampling brush"
      XCTAssertEqual(editor.visibleTargets.map(\.id), [
        "taskspace:contentAwareFill:brush", "taskspace:contentAwareFill:swapBrushMode",
      ])

      document.store.beginSelectMask()
      let selectState = try XCTUnwrap(document.store.selectMaskDraft)
      defer { document.store.cancelSelectMask() }
      XCTAssertTrue(selectState.shortcutPreferences === preferences)
      let fillState = ContentAwareWorkspace(shortcutPreferences: preferences)
      let select = SelectMaskCanvasView()
      let fill = ContentAwareCanvasView()
      select.model = selectState
      fill.model = fillState
      let before = document.store.document
      select.keyDown(with: try event("h", code: 4))
      XCTAssertTrue(selectState.panTool)
      fill.keyDown(with: try event("l", code: 37))
      XCTAssertEqual(fillState.kind, .lasso)

      let id = UUID().uuidString
      let body: [String: Any] = [
        "revision": revision,
        "settings": ["selectedSetID": id, "sets": [[
          "id": id, "name": "Mask and retouch", "shiftCyclesTools": true,
          "assignments": [
            "taskspace:selectMask:hand": ["key": "j", "modifierBits": 0],
            "taskspace:contentAwareFill:lasso": ["key": "j", "modifierBits": 0],
            "taskspace:selectMask:brush": NSNull(),
          ],
        ]]],
      ]
      let denied = try await helper.request(service, path: path, body: body)
      XCTAssertEqual(denied.0.statusCode, 403)
      service.setPreferenceChangesEnabled(true)
      let saved = try await helper.request(service, path: path, body: body)
      XCTAssertEqual(saved.0.statusCode, 200, String(decoding: saved.1, as: UTF8.self))

      selectState.panTool = false
      selectState.tool = .refine
      select.keyDown(with: try event("h", code: 4))
      XCTAssertFalse(selectState.panTool)
      select.keyDown(with: try event("b", code: 11))
      XCTAssertEqual(selectState.tool, .refine)
      let flags: [NSEvent.ModifierFlags] = [.control, .command, .option, .shift]
      for combination in 1..<16 {
        let modifiers = flags.enumerated().reduce(into: NSEvent.ModifierFlags()) { value, pair in
          if combination & (1 << pair.offset) != 0 { value.insert(pair.element) }
        }
        select.keyDown(with: try event("j", code: 38, modifiers: modifiers))
        XCTAssertFalse(selectState.panTool)
      }
      select.keyDown(with: try event("j", code: 38))
      XCTAssertTrue(selectState.panTool)

      fillState.tool = .sampling
      fillState.kind = .brush
      fill.keyDown(with: try event("j", code: 38))
      XCTAssertEqual(fillState.tool, .selection)
      XCTAssertEqual(fillState.kind, .lasso)
      XCTAssertFalse(fillState.panTool)
      XCTAssertTrue(document.store.chooseShortcut("j", cycle: false))
      XCTAssertEqual(document.store.tool, .spotHealing)
      XCTAssertEqual(document.store.document, before)
      XCTAssertTrue(document.store.session.undoStack.isEmpty)
      let stale = try await helper.request(service, path: path, body: body)
      XCTAssertEqual(stale.0.statusCode, 409)
    }
  }

  @MainActor func testTaskspacePreviewRestoresExistingStateOnReleaseOrFocusLoss() throws {
    let preferences = KeyboardShortcutPreferences()
    let state = SelectMaskWorkspace(shortcutPreferences: preferences)
    let canvas = SelectMaskCanvasView()
    canvas.model = state
    canvas.keyDown(with: try event("x", code: 7))
    XCTAssertTrue(state.showOriginal)

    let key = try XCTUnwrap(EditorKeyEquivalent(key: "i", modifiers: []))
    let set = KeyboardShortcutSet(name: "Review", assignments: [
      "taskspace:selectMask:showOriginal": .key(key),
      "taskspace:selectMask:smallerBrush": .clear,
    ])
    try preferences.replace(.init(selectedSetID: set.id, sets: [set]), targets: TaskspaceShortcutContext.targets)
    let select = TaskspaceShortcutContext.selectMask
    XCTAssertEqual(select.help("Show Original", command: .showOriginal, set: set), "Show Original (I)")
    XCTAssertNil(select.shortcut(for: .smallerBrush, set: set))
    XCTAssertEqual(select.shortcut(for: .largerBrush, set: set)?.key, "]")
    canvas.keyUp(with: try event("x", code: 7, type: .keyUp))
    XCTAssertFalse(state.showOriginal)

    canvas.keyDown(with: try event("i", code: 34))
    XCTAssertTrue(state.showOriginal)
    canvas.clearCursorInput()
    XCTAssertFalse(state.showOriginal)
    state.showOriginal = true
    canvas.keyDown(with: try event("i", code: 34))
    canvas.keyUp(with: try event("i", code: 34, type: .keyUp))
    XCTAssertTrue(state.showOriginal)
  }

  @MainActor func testTaskspaceUndoChordRequiresCanvasFocusAndConflictsOnlyWithinItsWorkspace() throws {
    _ = NSApplication.shared
    let preferences = KeyboardShortcutPreferences()
    let state = SelectMaskWorkspace(shortcutPreferences: preferences)
    let canvas = SelectMaskCanvasView()
    canvas.model = state
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 360),
      styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = canvas
    defer { window.close() }

    let key = try XCTUnwrap(EditorKeyEquivalent(key: "z", modifiers: .command))
    let targets = TaskspaceShortcutContext.targets
    let conflict = KeyboardShortcutSet(name: "Conflicting", assignments: [
      "taskspace:selectMask:hand": .key(key),
    ])
    XCTAssertThrowsError(try preferences.replace(.init(selectedSetID: conflict.id, sets: [conflict]), targets: targets))
    let chord = try event("z", code: 6, modifiers: .command, windowNumber: window.windowNumber)
    XCTAssertTrue(window.makeFirstResponder(canvas))
    let initial = state.state
    state.update(\.shiftEdge, 20)
    XCTAssertNotEqual(state.state, initial)
    XCTAssertTrue(canvas.performKeyEquivalent(with: chord))
    XCTAssertEqual(state.state, initial)
    XCTAssertEqual(state.redoStates.count, 1)

    let updated = KeyboardShortcutSet(name: "Local", assignments: [
      "taskspace:selectMask:hand": .key(key),
      "taskspace:selectMask:undo": .clear,
    ])
    try preferences.replace(.init(selectedSetID: updated.id, sets: [updated]), targets: targets)
    XCTAssertTrue(canvas.performKeyEquivalent(with: chord))
    XCTAssertTrue(state.panTool)
    XCTAssertEqual(state.redoStates.count, 1)

    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 160, height: 40))
    canvas.addSubview(field)
    XCTAssertTrue(window.makeFirstResponder(field))
    state.panTool = false
    _ = canvas.performKeyEquivalent(with: chord)
    XCTAssertFalse(state.panTool)
  }

  @MainActor private func event(_ key: String, code: UInt16, modifiers: NSEvent.ModifierFlags = [],
    type: NSEvent.EventType = .keyDown, windowNumber: Int = 0) throws -> NSEvent {
    try XCTUnwrap(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: modifiers, timestamp: 0,
      windowNumber: windowNumber, context: nil, characters: key, charactersIgnoringModifiers: key,
      isARepeat: false, keyCode: code))
  }
}
