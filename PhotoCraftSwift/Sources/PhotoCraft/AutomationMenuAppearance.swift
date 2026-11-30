import Foundation

private struct MenuAppearanceUpdate: Decodable {
  let revision: UUID
  let settings: MenuAppearanceSettings
}

extension AutomationService {
  static let menuAppearancePath = "/v1/preferences/menus"
  static var menuAppearanceCapabilities: [String: Any] {
    [
      "path": menuAppearancePath,
      "readMethod": "GET",
      "updateMethod": "POST",
      "nativeMenu": "Edit > Menus…",
      "scope": "Application Menus",
      "colors": MenuItemColor.allCases.map(\.rawValue),
      "permission": "Allow editing preference changes in the native API window.",
    ]
  }

  func handleMenuAppearance(_ request: AutomationRequest) throws -> AutomationResponse? {
    guard request.path == Self.menuAppearancePath else { return nil }
    let preferences = controller.menuAppearance
    if request.method != "GET" {
      guard request.method == "POST" else {
        throw AutomationFailure(status: 405, message: "Use GET or POST for menu appearance.")
      }
      guard preferenceChangesEnabled else {
        throw AutomationFailure(status: 403, message: "Allow editing preference changes in the native API window first.")
      }
      guard request.headers["content-type"]?.lowercased().split(separator: ";").first == "application/json" else {
        throw AutomationFailure(status: 415, message: "Content-Type must be application/json.")
      }
      guard request.body.count <= 1_048_576,
        let update = try? JSONDecoder().decode(MenuAppearanceUpdate.self, from: request.body)
      else { throw AutomationFailure(status: 400, message: "Provide the current revision and menu settings.") }
      guard update.revision == preferences.revision else {
        throw AutomationFailure(status: 409, message: "Menu settings changed. Read their latest revision.")
      }
      try preferences.replace(update.settings)
    }
    let encoder = JSONEncoder()
    let settings = try JSONSerialization.jsonObject(with: encoder.encode(preferences.settings))
    let targets = try JSONSerialization.jsonObject(with: encoder.encode(preferences.targets))
    return .json(["revision": preferences.revision.uuidString, "settings": settings,
                  "targets": targets, "canUpdate": preferenceChangesEnabled])
  }
}
