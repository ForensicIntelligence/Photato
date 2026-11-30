import Foundation

private struct KeyboardShortcutsUpdate: Decodable {
  let revision: UUID
  let settings: KeyboardShortcutSettings
}

extension AutomationService {
  static let keyboardShortcutsPath = "/v1/preferences/keyboard-shortcuts"

  static let keyboardShortcutsCapabilities: [String: Any] = [
    "path": keyboardShortcutsPath,
    "readMethod": "GET",
    "updateMethod": "POST",
    "nativeMenu": "Edit > Keyboard Shortcuts…",
    "scopes": KeyboardShortcutTarget.Scope.allCases.map(\.rawValue),
    "panelMenus": ["Layers", "Channels"],
    "panelBindings": "Targets with the same assignmentID share one shortcut.",
    "taskspaces": ["Select and Mask", "Content-Aware Fill"],
    "taskspaceBindings": "Scoped to the focused workspace canvas",
    "permission": "Allow editing preference changes in the native API window.",
    "modifiers": ["command": 1048576, "option": 524288, "shift": 131072, "control": 262144],
  ]

  func handleKeyboardShortcuts(_ request: AutomationRequest) throws -> AutomationResponse? {
    guard request.path == Self.keyboardShortcutsPath else { return nil }
    let preferences = controller.keyboardShortcuts
    if request.method != "GET" {
      guard request.method == "POST" else {
        throw AutomationFailure(status: 405, message: "Use GET or POST for keyboard shortcuts.")
      }
      guard preferenceChangesEnabled else {
        throw AutomationFailure(status: 403, message: "Allow editing preference changes in the native API window first.")
      }
      guard request.headers["content-type"]?.lowercased().split(separator: ";").first == "application/json" else {
        throw AutomationFailure(status: 415, message: "Content-Type must be application/json.")
      }
      guard request.body.count <= 1_048_576,
        let update = try? JSONDecoder().decode(KeyboardShortcutsUpdate.self, from: request.body)
      else { throw AutomationFailure(status: 400, message: "Provide the current revision and shortcut settings.") }
      guard update.revision == preferences.revision else {
        throw AutomationFailure(status: 409, message: "Shortcut settings changed. Read their latest revision.")
      }
      try preferences.replace(update.settings, targets: preferences.targets)
    }

    let encoder = JSONEncoder()
    let settings = try JSONSerialization.jsonObject(with: encoder.encode(preferences.settings))
    let targets: [[String: Any]] = preferences.targets.map { target in
      [
        "id": target.id, "assignmentID": target.assignmentID, "title": target.title, "group": target.group, "scope": target.scope.rawValue,
        "default": [target.factory].compactMap { $0 }.map { ["key": $0.key, "modifierBits": $0.modifierBits] },
        "aliases": target.factoryAliases.map { ["key": $0.key, "modifierBits": $0.modifierBits] },
      ]
    }
    return .json(["revision": preferences.revision.uuidString, "settings": settings,
                  "targets": targets, "canUpdate": preferenceChangesEnabled])
  }
}
