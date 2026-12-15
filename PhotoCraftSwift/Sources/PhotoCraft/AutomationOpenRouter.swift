import Foundation
import PhotoCraftAI

enum OpenRouterAutomation {
  static let name = "openRouter.image"

  static var schema: [String: Any] { BrushAPI.object([
    "action": ["type": "string", "enum": OpenRouterImageAction.allCases.map(\.rawValue)],
    "prompt": ["type": "string", "minLength": 1, "maxLength": 4000],
  ], required: ["action", "prompt"]) }

  static var capabilities: [String: Any] { [
    "command": name, "parameters": schema,
    "providers": CloudImageProvider.allCases.map(\.rawValue),
    "authorization": "Requires explicit permission in Photato’s AI Provider Settings (OpenRouter / OpenUncensored / Custom) and the current shared document revision. The saved Keychain credential is used only for the configured provider request.",
    "output": "An editable RGB pixel layer (masked to the active selection for fill) and one destination Undo step. Edit sends a reduced visible composite. Fill sends the composite plus selection mask. Generate sends only the prompt.",
    "adobe": "No corresponding published Firefly v2 OpenRouter/OpenUncensored operation.",
  ] }

  static func request(_ command: AutomationCommand) throws -> (OpenRouterImageAction, String) {
    guard Set(command.parameters.keys) == ["action", "prompt"],
      let action = OpenRouterImageAction(rawValue: try command.string("action")) else {
      throw AutomationFailure(status: 400, message: "Choose an OpenRouter action of generate or edit and supply a prompt.")
    }
    let prompt = try command.string("prompt")
    do { return (action, try OpenRouterClient.checkedPrompt(prompt)) }
    catch { throw AutomationFailure(status: 400, message: error.localizedDescription) }
  }

  @MainActor static func state(_ store: EditorStore) -> [String: Any] {
    let settings = OpenRouterPreferences.shared
    return [
      "provider": settings.provider.rawValue,
      "providerName": settings.provider.displayName,
      "baseURL": settings.resolvedBaseURLString,
      "configured": settings.configured, "enabled": settings.allowAutomation,
      "model": settings.modelID.isEmpty ? NSNull() as Any : settings.modelID,
      "canGenerate": settings.configured && settings.allowAutomation && store.canUseOpenRouter(.generate),
      "canEdit": settings.configured && settings.allowAutomation && settings.acceptsReference && store.canUseOpenRouter(.edit),
      "canFill": settings.configured && settings.allowAutomation && settings.acceptsReference && store.canUseOpenRouter(.fill),
    ]
  }
}

extension AutomationService {
  func executeOpenRouter(_ command: AutomationCommand, document: CraftNSDocument, share: Share) async throws -> AutomationResponse {
    let (action, prompt) = try OpenRouterAutomation.request(command)
    let settings = OpenRouterPreferences.shared
    guard settings.allowAutomation else { throw AutomationFailure(status: 403, message: "Enable Photato API access in OpenRouter Settings.") }
    guard document.store.canUseOpenRouter(action) else {
      throw AutomationFailure(status: 422, message: "Finish the current edit and choose a still RGB canvas.")
    }
    let connection = try settings.connection(for: action)
    let settingsRevision = settings.revision
    try await executePreparedOperation(document: document, shareID: share.id, revision: command.revision, validateCommit: {
      guard settings.allowAutomation, settings.revision == settingsRevision else {
        throw AutomationFailure(status: 409, message: "OpenRouter settings changed during the request.")
      }
    }) { original in
      try await action.prepare(original, prompt: prompt, connection: connection)
    }
    return .json(state(share, document: document))
  }
}
