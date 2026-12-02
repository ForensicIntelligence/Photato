import AppKit
import Observation
import PhotoCraftAI
import Security
import SwiftUI

@MainActor @Observable final class OpenRouterPreferences {
  static let shared = OpenRouterPreferences()

  struct Connection: Sendable {
    let key: String
    let model: String
    let acceptsReference: Bool
  }

  private let defaults = UserDefaults.standard
  private let service = (Bundle.main.bundleIdentifier ?? "ca.forensicintelligence.photato") + ".openrouter"
  private let account = "api-key"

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
  var configured: Bool { hasKey && !modelID.isEmpty }

  private init() {
    modelID = defaults.string(forKey: "openRouterModelID") ?? ""
    acceptsReference = defaults.bool(forKey: "openRouterReferenceCapable")
    preferred = defaults.bool(forKey: "openRouterPreferred")
    allowAutomation = defaults.bool(forKey: "openRouterAutomation")
    if !modelID.isEmpty { loadKeyStatus() }
  }

  private var query: [String: Any] {
    [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
      kSecAttrAccount as String: account]
  }

  func loadKeyStatus() {
    hasKey = (try? readKey()) != nil
  }

  private func readKey() throws -> String {
    var query = query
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
      error = "Enter a valid OpenRouter API key."
      return
    }
    let value = [kSecValueData as String: Data(key.utf8)]
    var status = SecItemUpdate(query as CFDictionary, value as CFDictionary)
    if status == errSecItemNotFound {
      status = SecItemAdd(query.merging(value) { _, value in value } as CFDictionary, nil)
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
    let status = SecItemDelete(query as CFDictionary)
    if status == errSecSuccess || status == errSecItemNotFound {
      hasKey = false
      allowAutomation = false
      error = nil
    } else {
      error = "Couldn’t remove the key from Keychain (\(status))."
    }
  }

  func refreshModels() async {
    guard !loading else { return }
    loading = true
    defer { loading = false }
    do {
      let options = try await OpenRouterClient().models()
      models = options
      if !modelID.isEmpty { chooseModel(modelID) }
      error = options.isEmpty ? "OpenRouter returned no image models." : nil
    } catch is CancellationError {
    } catch {
      self.error = error.localizedDescription
    }
  }

  func chooseModel(_ id: String) {
    let choice = models.first { $0.id == id }
    let id = choice?.id ?? ""
    let canEdit = choice?.acceptsReference == true
    guard modelID != id || acceptsReference != canEdit else { return }
    modelID = id
    acceptsReference = canEdit
    defaults.set(modelID, forKey: "openRouterModelID")
    defaults.set(acceptsReference, forKey: "openRouterReferenceCapable")
    revision = UUID()
  }

  func connection(for action: OpenRouterImageAction) throws -> Connection {
    guard !modelID.isEmpty else { throw OpenRouterClient.Failure.invalidModel }
    if action == .edit, !acceptsReference {
      throw OpenRouterClient.Failure.invalidModel
    }
    let key = try readKey()
    return Connection(key: key, model: modelID, acceptsReference: acceptsReference)
  }
}

struct OpenRouterPreferencesView: View {
  @Bindable var settings: OpenRouterPreferences
  @State private var key = ""
  @State private var search = ""

  private var choices: [OpenRouterModel] {
    settings.models.filter { model in
      search.isEmpty || model.id == settings.modelID || model.name.localizedCaseInsensitiveContains(search)
        || model.id.localizedCaseInsensitiveContains(search)
    }
  }

  var body: some View {
    Form {
      Section("Connection") {
        LabeledContent("API key") {
          HStack {
            SecureField(settings.hasKey ? "Enter a replacement key" : "Enter your OpenRouter API key", text: $key)
              .textFieldStyle(.roundedBorder)
            Button("Save Key") {
              settings.storeKey(key)
              if settings.error == nil { key = "" }
            }.disabled(key.isEmpty)
          }
        }
        HStack {
          if settings.hasKey {
            Label("Key stored in Keychain", systemImage: "checkmark.circle")
            Spacer()
            Button("Remove Key", role: .destructive) { settings.removeKey() }
          } else {
            Link("Get an OpenRouter API key", destination: URL(string: "https://openrouter.ai/keys")!)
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
        if settings.loading { ProgressView("Loading models…").controlSize(.small) }
        Toggle("Use OpenRouter for Generate Image and Prompt to Edit", isOn: $settings.preferred)
        Toggle("Allow authenticated Photato API clients to use OpenRouter", isOn: $settings.allowAutomation)
          .disabled(!settings.configured)
      }
      Text("OpenRouter receives the prompt and, for Prompt to Edit, an image of the visible canvas. Model charges go to your OpenRouter account.")
        .foregroundStyle(.secondary)
      if let error = settings.error { Text(error).foregroundStyle(.red) }
    }
    .formStyle(.grouped)
    .frame(width: 600, height: 420)
    .task {
      settings.loadKeyStatus()
      if settings.models.isEmpty { await settings.refreshModels() }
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
    window.title = "OpenRouter Settings"
    window.styleMask = [.titled, .closable]
    window.isReleasedWhenClosed = false
    window.center()
    openRouterSettingsWindow = NSWindowController(window: window)
    openRouterSettingsWindow?.showWindow(nil)
    window.makeKeyAndOrderFront(nil)
  }
}
