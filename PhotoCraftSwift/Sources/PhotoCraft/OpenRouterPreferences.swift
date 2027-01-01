import AppKit
import Observation
import PhotoCraftAI
import Security
import SwiftUI

@MainActor @Observable final class OpenRouterPreferences {
  static let shared = OpenRouterPreferences()

  struct Connection: Sendable {
    let provider: CloudImageProvider
    let baseURL: URL?
    let key: String
    let model: String
    let acceptsReference: Bool

    init(
      key: String,
      model: String,
      acceptsReference: Bool,
      provider: CloudImageProvider = .openRouter,
      baseURL: URL? = nil
    ) {
      self.provider = provider
      self.baseURL = baseURL
      self.key = key
      self.model = model
      self.acceptsReference = acceptsReference
    }
  }

  private let defaults = UserDefaults.standard
  private let service = (Bundle.main.bundleIdentifier ?? "ca.forensicintelligence.photato") + ".openrouter"

  var provider: CloudImageProvider {
    didSet {
      defaults.set(provider.rawValue, forKey: "cloudImageProvider")
      loadProviderState()
      revision = UUID()
    }
  }
  var customBaseURL: String {
    didSet {
      defaults.set(customBaseURL, forKey: "cloudImageCustomBaseURL")
      revision = UUID()
    }
  }
  private(set) var hasKey = false
  private(set) var models: [OpenRouterModel] = []
  private(set) var modelID = ""
  private(set) var acceptsReference = false
  private(set) var loading = false
  private(set) var revision = UUID()
  var error: String?
  var preferred: Bool {
    didSet { defaults.set(preferred, forKey: "openRouterPreferred"); revision = UUID() }
  }
  var allowAutomation: Bool {
    didSet { defaults.set(allowAutomation, forKey: "openRouterAutomation"); revision = UUID() }
  }

  var resolvedBaseURLString: String {
    provider == .custom ? customBaseURL.trimmingCharacters(in: .whitespacesAndNewlines) : provider.defaultBaseURLString
  }

  var configured: Bool {
    hasKey && !modelID.isEmpty && (provider != .custom || (try? OpenRouterClient.validatedBaseURL(provider: .custom, customURL: customBaseURL)) != nil)
  }

  private init() {
    provider = CloudImageProvider(rawValue: defaults.string(forKey: "cloudImageProvider") ?? "") ?? .openRouter
    customBaseURL = defaults.string(forKey: "cloudImageCustomBaseURL") ?? ""
    preferred = defaults.bool(forKey: "openRouterPreferred")
    allowAutomation = defaults.bool(forKey: "openRouterAutomation")
    loadProviderState()
  }

  private func modelDefaultsKey(for target: CloudImageProvider) -> String {
    target == .openRouter ? "openRouterModelID" : "cloudImageModelID.\(target.rawValue)"
  }

  private func refDefaultsKey(for target: CloudImageProvider) -> String {
    target == .openRouter ? "openRouterReferenceCapable" : "cloudImageReferenceCapable.\(target.rawValue)"
  }

  private func loadProviderState() {
    modelID = defaults.string(forKey: modelDefaultsKey(for: provider)) ?? ""
    if defaults.object(forKey: refDefaultsKey(for: provider)) != nil {
      acceptsReference = defaults.bool(forKey: refDefaultsKey(for: provider))
    } else {
      acceptsReference = provider != .openRouter
    }
    models = []
    error = nil
    loadKeyStatus()
  }

  private func keychainQuery(for target: CloudImageProvider) -> [String: Any] {
    [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
      kSecAttrAccount as String: target.keychainAccount]
  }

  func loadKeyStatus() {
    hasKey = (try? readKey(for: provider)) != nil
  }

  private func readKey(for target: CloudImageProvider) throws -> String {
    var query = keychainQuery(for: target)
    query[kSecReturnData as String] = true
    var value: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &value)
    guard status == errSecSuccess, let data = value as? Data, let key = String(data: data, encoding: .utf8),
      !key.isEmpty else { throw OpenRouterClient.Failure.invalidKey }
    return key
  }

  func storeKey(_ value: String) {
    let key = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard (1...1024).contains(key.utf8.count), key.utf8.allSatisfy({ (33...126).contains($0) }) else {
      error = "Enter a valid \(provider.displayName) API key."
      return
    }
    let query = keychainQuery(for: provider)
    let payload = [kSecValueData as String: Data(key.utf8)]
    var status = SecItemUpdate(query as CFDictionary, payload as CFDictionary)
    if status == errSecItemNotFound {
      status = SecItemAdd(query.merging(payload) { _, value in value } as CFDictionary, nil)
    }
    if status == errSecSuccess {
      hasKey = true
      revision = UUID()
      error = nil
    } else {
      error = "Couldn’t save the key in Keychain (\(status))."
    }
  }

  func removeKey() {
    let status = SecItemDelete(keychainQuery(for: provider) as CFDictionary)
    if status == errSecSuccess || status == errSecItemNotFound {
      hasKey = false
      allowAutomation = false
      revision = UUID()
      error = nil
    } else {
      error = "Couldn’t remove the key from Keychain (\(status))."
    }
  }

  func refreshModels() async {
    guard !loading else { return }
    loading = true
    defer { loading = false }
    let activeProvider = provider
    do {
      let base = try OpenRouterClient.validatedBaseURL(provider: activeProvider, customURL: customBaseURL)
      let key = try? readKey(for: activeProvider)
      let options = try await OpenRouterClient().models(provider: activeProvider, baseURL: base, key: key)
      guard provider == activeProvider else { return }
      models = options
      if !modelID.isEmpty, let matched = options.first(where: { $0.id == modelID }) {
        chooseModel(matched.id)
      }
      error = options.isEmpty ? "\(activeProvider.displayName) returned no image models." : nil
    } catch is CancellationError {
    } catch {
      guard provider == activeProvider else { return }
      self.error = error.localizedDescription
    }
  }

  func chooseModel(_ id: String) {
    let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
    let choice = models.first { $0.id == trimmed }
    let canEdit = choice?.acceptsReference ?? (provider != .openRouter ? true : acceptsReference)
    guard modelID != trimmed || acceptsReference != canEdit else { return }
    modelID = trimmed
    acceptsReference = canEdit
    defaults.set(modelID, forKey: modelDefaultsKey(for: provider))
    defaults.set(acceptsReference, forKey: refDefaultsKey(for: provider))
    revision = UUID()
  }

  func connection(for action: OpenRouterImageAction) throws -> Connection {
    guard !modelID.isEmpty else { throw OpenRouterClient.Failure.invalidModel }
    if (action == .edit || action == .fill), !acceptsReference {
      throw OpenRouterClient.Failure.invalidModel
    }
    let base = try OpenRouterClient.validatedBaseURL(provider: provider, customURL: customBaseURL)
    let key = try readKey(for: provider)
    return Connection(key: key, model: modelID, acceptsReference: acceptsReference, provider: provider, baseURL: base)
  }

  /// Returns active AI provider credentials for text/workflow planning without requiring an image-edit model.
  func textWorkflowConnection() -> (baseURL: URL, key: String, model: String, providerName: String)? {
    guard hasKey,
          let base = try? OpenRouterClient.validatedBaseURL(provider: provider, customURL: customBaseURL),
          let key = try? readKey(for: provider) else {
      return nil
    }
    let fallbackModel = provider == .openRouter ? "openai/gpt-4o-mini" : (modelID.isEmpty ? "default" : modelID)
    let chosenModel = modelID.isEmpty ? fallbackModel : modelID
    return (base, key, chosenModel, provider.displayName)
  }
}

struct OpenRouterPreferencesView: View {
  @Bindable var settings: OpenRouterPreferences
  @State private var key = ""
  @State private var search = ""
  @State private var manualModel = ""

  private var choices: [OpenRouterModel] {
    settings.models.filter { model in
      search.isEmpty || model.id == settings.modelID || model.name.localizedCaseInsensitiveContains(search)
        || model.id.localizedCaseInsensitiveContains(search)
    }
  }

  var body: some View {
    Form {
      Section("AI Provider") {
        Picker("Provider", selection: $settings.provider) {
          ForEach(CloudImageProvider.allCases) { p in
            Text(p.displayName).tag(p)
          }
        }.pickerStyle(.segmented)
        if settings.provider == .custom {
          TextField("Base URL (e.g. https://api.example.com/v1)", text: $settings.customBaseURL)
            .textFieldStyle(.roundedBorder)
        } else {
          LabeledContent("Endpoint", value: settings.provider.defaultBaseURLString)
        }
      }
      Section("Connection (\(settings.provider.shortName))") {
        LabeledContent("API key") {
          HStack {
            SecureField(
              settings.hasKey ? "Enter a replacement key" : settings.provider.keyPlaceholder,
              text: $key)
              .textFieldStyle(.roundedBorder)
            Button("Save Key") {
              settings.storeKey(key)
              if settings.error == nil { key = "" }
            }.disabled(key.isEmpty)
          }
        }
        HStack {
          if settings.hasKey {
            Label("\(settings.provider.shortName) key stored in Keychain", systemImage: "checkmark.circle")
            Spacer()
            Button("Remove Key", role: .destructive) { settings.removeKey() }
          } else if let linkURL = settings.provider.apiKeysURL {
            Link("Get a \(settings.provider.shortName) API key", destination: linkURL)
          } else {
            Text("Store an API key in Keychain for your custom OpenAI-compatible server.")
              .foregroundStyle(.secondary)
          }
        }
      }
      Section("Image Model") {
        HStack {
          TextField("Find a model", text: $search)
          Button("Refresh Models") { Task { await settings.refreshModels() } }.disabled(settings.loading)
        }
        Picker("Model", selection: Binding(get: { settings.modelID }, set: settings.chooseModel)) {
          Text("Choose a model").tag("")
          if !settings.modelID.isEmpty && !choices.contains(where: { $0.id == settings.modelID }) {
            Text(settings.modelID).tag(settings.modelID)
          }
          ForEach(choices) { model in
            Text(model.acceptsReference ? "\(model.name) · can edit" : model.name).tag(model.id)
          }
        }
        HStack {
          TextField("Or enter model ID directly (e.g. qwen-edit-uncensored)", text: $manualModel)
            .textFieldStyle(.roundedBorder)
          Button("Use Model") {
            settings.chooseModel(manualModel)
            manualModel = ""
          }.disabled(manualModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        if settings.loading { ProgressView("Loading models…").controlSize(.small) }
        Toggle("Use \(settings.provider.shortName) for Generate Image, Prompt to Edit & Generative Fill", isOn: $settings.preferred)
        Toggle("Allow authenticated Photato API clients to use cloud image generation", isOn: $settings.allowAutomation)
          .disabled(!settings.configured)
      }
      Text("\(settings.provider.displayName) receives the prompt and, for Prompt to Edit or Generative Fill, an image (and selection mask) of the visible canvas. Model charges go to your \(settings.provider.shortName) account.")
        .foregroundStyle(.secondary)
      if let error = settings.error { Text(error).foregroundStyle(.red) }
    }
    .formStyle(.grouped)
    .frame(width: 640, height: 540)
    .task(id: settings.provider) {
      settings.loadKeyStatus()
      if settings.models.isEmpty, (settings.provider == .openRouter || settings.hasKey) {
        await settings.refreshModels()
      }
    }
  }
}

extension AppDelegate {
  @objc func showOpenRouterSettings() {
    let key = NSUserInterfaceItemIdentifier("photato.openRouter.settings")
    if let existing = NSApp.windows.first(where: { $0.identifier == key }) {
      existing.makeKeyAndOrderFront(nil)
      return
    }
    let window = PhotatoWindow(contentViewController: NSHostingController(
      rootView: OpenRouterPreferencesView(settings: .shared)))
    window.identifier = key
    window.title = "AI Providers — OpenRouter & OpenUncensored"
    window.styleMask = [.titled, .closable]
    window.isReleasedWhenClosed = false
    window.center()
    openRouterSettingsWindow = NSWindowController(window: window)
    openRouterSettingsWindow?.showWindow(nil)
    window.makeKeyAndOrderFront(nil)
  }
}
