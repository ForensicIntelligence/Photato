import AppKit
import ImageIO
import PhotoCraftAI
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI
import UniformTypeIdentifiers

enum OpenRouterImageAction: String, CaseIterable, Sendable {
  case generate, edit

  var title: String { self == .generate ? "Generate Image" : "Prompt to Edit" }

  func supports(_ document: CraftDocument) -> Bool {
    LocalGeneratedImage.supports(document) && (self == .generate
      || (!document.layers.isEmpty && document.width <= 16_777_216 / document.height))
  }

  func prepare(_ original: CraftDocument, prompt: String, connection: OpenRouterPreferences.Connection,
    client: OpenRouterClient = .init()) async throws -> Command {
    guard supports(original) else {
      throw CraftError.invalid("Choose a still RGB canvas with room for a new layer. Prompt to Edit supports canvases up to 16 megapixels.")
    }
    guard self == .generate || connection.acceptsReference else {
      throw CraftError.invalid("Choose an OpenRouter model that supports image input.")
    }
    let reference = self == .edit ? try referencePNG(original) : nil
    let image = try await client.image(model: connection.model, prompt: prompt, key: connection.key, referencePNG: reference)
    try Task.checkCancellation()
    return try layerCommand(image, model: connection.model, in: original)
  }

  private func referencePNG(_ original: CraftDocument) throws -> Data {
    let pixels = try Renderer.composite(original)
    let working = try CraftDocument(width: 1, height: 1)
    let rgb = try ColorManagement.converted(pixels, from: original, to: working)
    let scale = min(1, 1536.0 / Double(max(original.width, original.height)))
    let area = IntRect(x: 0, y: 0, width: max(1, Int((Double(original.width) * scale).rounded())),
      height: max(1, Int((Double(original.height) * scale).rounded())))
    let reference = scale == 1 ? rgb : try RasterGeometry.render(rgb, transform: .scale(scale, scale),
      bounds: area, method: .bicubic, clampEdges: true)
    return try ClipboardRenderer.imageData(reference.converted(to: .u8), type: .png, document: working)
  }

  private func layerCommand(_ data: Data, model: String, in original: CraftDocument) throws -> Command {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) == 1,
      let format = CGImageSourceGetType(source) as String?,
      [UTType.png.identifier, UTType.jpeg.identifier, UTType.webP.identifier].contains(format),
      let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = props[kCGImagePropertyPixelWidth] as? Int, let height = props[kCGImagePropertyPixelHeight] as? Int,
      width > 0, height > 0, width <= 16_777_216 / height else {
      throw CraftError.invalid("Choose an OpenRouter model that returns a PNG, JPEG or WebP image up to 16 megapixels.")
    }
    let imported = try RasterIO.read(data)
    let pixels = try ColorManagement.converted(Renderer.composite(imported), from: imported, to: original).converted(to: original.depth)
    var layer = Layer(name: self == .generate ? "OpenRouter Image" : "OpenRouter Edit", content: .raster(pixels))
    let fit = min(Double(original.width) / Double(pixels.width), Double(original.height) / Double(pixels.height))
    let scale = self == .edit ? fit : min(1, fit)
    layer.affine = .translation((Double(original.width) - Double(pixels.width) * scale) / 2,
      (Double(original.height) - Double(pixels.height) * scale) / 2) * .scale(scale, scale)
    layer.sourceTags = ["PtOR": Data(model.utf8)]
    var result = original
    result.layers.append(layer)
    result.activeLayerID = layer.id
    try result.validate()
    return .regionRetouch(.init(source: original, result: result, label: title + " with OpenRouter"))
  }
}

extension EditorStore {
  func canUseOpenRouter(_ action: OpenRouterImageAction) -> Bool {
    clipboardTargetAvailable && !printBusy && !aiBusy && historyOperation == nil && geometrySheet == nil
      && cropDraft == nil && generativeFillDraft == nil && action.supports(document)
  }

  func openOpenRouter(_ action: OpenRouterImageAction) {
    guard canUseOpenRouter(action) else { return }
    openRouterImageAction = action
    aiWorkspaceSection = .openRouter
    showAI = true
  }

  func generateWithOpenRouter(_ prompt: String, action: OpenRouterImageAction) {
    guard canUseOpenRouter(action) else { return }
    let preferences = OpenRouterPreferences.shared
    do {
      let connection = try preferences.connection(for: action)
      let revision = preferences.revision
      performPreparedGeometry(label: action.title + " with OpenRouter", prepare: { original in
        let command = try await action.prepare(original, prompt: prompt, connection: connection)
        return try PreparedEdit(command: command, document: original)
      }, validateCommit: {
        guard preferences.revision == revision else { throw CraftError.invalid("OpenRouter settings changed during the request.") }
      }, onSuccess: { [weak self] in self?.showAI = false })
    } catch { self.error = error.localizedDescription }
  }
}

struct OpenRouterActionsView: View {
  @Bindable var store: EditorStore
  @Bindable var preferences = OpenRouterPreferences.shared
  @State private var prompt = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Text("OpenRouter").font(.title2.weight(.semibold))
        Spacer()
        Button("OpenRouter Settings…") { NSApp.sendAction(#selector(AppDelegate.showOpenRouterSettings), to: nil, from: nil) }
      }
      Picker("Action", selection: $store.openRouterImageAction) {
        ForEach(OpenRouterImageAction.allCases, id: \.self) { Text($0.title).tag($0) }
      }.disabled(store.geometryBusy)
      LabeledContent("Model", value: preferences.modelID.isEmpty ? "Choose a model in Settings" : preferences.modelID)
      Text(store.openRouterImageAction == .edit
        ? "OpenRouter receives the prompt and a merged image of the visible canvas. The result is added as a new layer."
        : "OpenRouter receives the prompt. The result is added as a new layer.")
        .foregroundStyle(.secondary)
      if store.openRouterImageAction == .edit, preferences.configured, !preferences.acceptsReference {
        Text("Choose a model marked “can edit” in OpenRouter Settings.").foregroundStyle(.secondary)
      }
      TextEditor(text: $prompt)
        .font(.body).frame(minHeight: 100).padding(6)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
        .accessibilityLabel("OpenRouter prompt")
        .disabled(store.geometryBusy)
      if let error = store.error {
        Text(error).foregroundStyle(.red).textSelection(.enabled)
      }
      Text("Charges may apply to your OpenRouter account.").font(.caption).foregroundStyle(.secondary)
      HStack {
        Spacer()
        if store.geometryBusy {
          ProgressView().controlSize(.small)
          Button("Cancel") { store.cancelActiveOperation() }
        } else {
          Button("Done") { store.showAI = false }
          Button(store.openRouterImageAction.title) { store.generateWithOpenRouter(prompt, action: store.openRouterImageAction) }
            .buttonStyle(.borderedProminent)
            .disabled(!preferences.configured || !store.canUseOpenRouter(store.openRouterImageAction)
              || (store.openRouterImageAction == .edit && !preferences.acceptsReference)
              || (try? OpenRouterClient.checkedPrompt(prompt)) == nil)
        }
      }
    }.padding(26)
      .onAppear { preferences.loadKeyStatus() }
      .onDisappear { if store.geometryBusy { store.cancelActiveOperation() } }
  }
}
