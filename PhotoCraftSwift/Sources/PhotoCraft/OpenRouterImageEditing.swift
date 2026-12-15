import AppKit
import ImageIO
import PhotoCraftAI
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI
import UniformTypeIdentifiers

enum OpenRouterImageAction: String, CaseIterable, Sendable {
  case generate, edit, fill

  var title: String {
    switch self {
    case .generate: "Generate Image"
    case .edit: "Prompt to Edit"
    case .fill: "Generative Fill"
    }
  }

  func supports(_ document: CraftDocument) -> Bool {
    guard LocalGeneratedImage.supports(document) else { return false }
    switch self {
    case .generate:
      return true
    case .edit:
      return !document.layers.isEmpty && document.width <= 16_777_216 / document.height
    case .fill:
      return !document.layers.isEmpty
        && document.width <= 16_777_216 / document.height
        && (document.selection != nil || document.selectionMask != nil)
    }
  }

  func prepare(_ original: CraftDocument, prompt: String, connection: OpenRouterPreferences.Connection,
    client: OpenRouterClient = .init()) async throws -> Command {
    guard supports(original) else {
      throw CraftError.invalid(self == .fill
        ? "Make a selection on a still RGB canvas (up to 16 megapixels) before using Cloud Generative Fill."
        : "Choose a still RGB canvas with room for a new layer. Prompt to Edit supports canvases up to 16 megapixels.")
    }
    guard self == .generate || connection.acceptsReference else {
      throw CraftError.invalid("Choose a \(connection.provider.shortName) model that supports image input.")
    }
    let reference = (self == .edit || self == .fill) ? try referencePNG(original) : nil
    let maskPNG = self == .fill ? try selectionMaskPNG(original) : nil
    let image = try await client.image(
      provider: connection.provider,
      baseURL: connection.baseURL,
      model: connection.model,
      prompt: prompt,
      key: connection.key,
      referencePNG: reference,
      maskPNG: maskPNG)
    try Task.checkCancellation()
    return try layerCommand(image, connection: connection, in: original)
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

  /// Exports an OpenAI `/v1/images/edits`-compatible RGBA mask PNG where transparent pixels
  /// (`alpha == 0`) mark the selected area to regenerate and opaque white (`alpha == 255`) preserves the rest.
  private func selectionMaskPNG(_ original: CraftDocument) throws -> Data {
    let w = original.width, h = original.height
    let scale = min(1, 1536.0 / Double(max(w, h)))
    let mw = max(1, Int((Double(w) * scale).rounded()))
    let mh = max(1, Int((Double(h) * scale).rounded()))
    var maskSurface = try Surface(width: mw, height: mh, depth: .u8, fill: .white)
    for y in 0..<mh {
      let sy = min(h - 1, Int((Double(y) / scale).rounded(.down)))
      for x in 0..<mw {
        let sx = min(w - 1, Int((Double(x) / scale).rounded(.down)))
        let cov = original.selectionCoverage(x: sx, y: sy)
        if cov > 0 {
          let keepAlpha = max(0, min(1, 1 - cov))
          maskSurface.setPixel(x: x, y: y, Pixel(1, 1, 1, keepAlpha))
        }
      }
    }
    let working = try CraftDocument(width: mw, height: mh)
    return try ClipboardRenderer.imageData(maskSurface, type: .png, document: working)
  }

  private func layerCommand(_ data: Data, connection: OpenRouterPreferences.Connection, in original: CraftDocument) throws -> Command {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) == 1,
      let format = CGImageSourceGetType(source) as String?,
      [UTType.png.identifier, UTType.jpeg.identifier, UTType.webP.identifier].contains(format),
      let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = props[kCGImagePropertyPixelWidth] as? Int, let height = props[kCGImagePropertyPixelHeight] as? Int,
      width > 0, height > 0, width <= 16_777_216 / height else {
      throw CraftError.invalid("Choose a model that returns a PNG, JPEG or WebP image up to 16 megapixels.")
    }
    let imported = try RasterIO.read(data)
    let pixels = try ColorManagement.converted(Renderer.composite(imported), from: imported, to: original).converted(to: original.depth)
    let providerLabel = connection.provider.shortName
    let layerName: String
    switch self {
    case .generate: layerName = "\(providerLabel) Image"
    case .edit: layerName = "\(providerLabel) Edit"
    case .fill: layerName = "\(providerLabel) Generative Fill"
    }
    var layer = Layer(name: layerName, content: .raster(pixels))
    let fit = min(Double(original.width) / Double(pixels.width), Double(original.height) / Double(pixels.height))
    let scale = (self == .edit || self == .fill) ? fit : min(1, fit)
    layer.affine = .translation((Double(original.width) - Double(pixels.width) * scale) / 2,
      (Double(original.height) - Double(pixels.height) * scale) / 2) * .scale(scale, scale)
    if self == .fill {
      // Attach the active selection as a non-destructive Layer Mask so only selected elements change.
      var layerMask = try Surface(width: original.width, height: original.height, depth: .u8, fill: .black)
      for y in 0..<original.height {
        for x in 0..<original.width {
          let cov = original.selectionCoverage(x: x, y: y)
          if cov > 0 {
            layerMask.setPixel(x: x, y: y, Pixel(cov, cov, cov, 1))
          }
        }
      }
      layer.mask = layerMask
    }
    let tagKey = connection.provider == .openRouter ? "PtOR" : "PtAI"
    layer.sourceTags = [tagKey: Data(connection.model.utf8)]
    var result = original
    result.layers.append(layer)
    result.activeLayerID = layer.id
    try result.validate()
    return .regionRetouch(.init(source: original, result: result, label: "\(title) with \(providerLabel)"))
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
      performPreparedGeometry(label: "\(action.title) with \(connection.provider.shortName)", prepare: { original in
        let command = try await action.prepare(original, prompt: prompt, connection: connection)
        return try PreparedEdit(command: command, document: original)
      }, validateCommit: {
        guard preferences.revision == revision else { throw CraftError.invalid("AI provider settings changed during the request.") }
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
        Text("Cloud AI (\(preferences.provider.shortName))").font(.title2.weight(.semibold))
        Spacer()
        Button("AI Provider Settings…") { NSApp.sendAction(#selector(AppDelegate.showOpenRouterSettings), to: nil, from: nil) }
      }
      Picker("Provider", selection: $preferences.provider) {
        ForEach(CloudImageProvider.allCases) { p in
          Text(p.shortName).tag(p)
        }
      }.pickerStyle(.segmented).disabled(store.geometryBusy)
      Picker("Action", selection: $store.openRouterImageAction) {
        ForEach(OpenRouterImageAction.allCases, id: \.self) { Text($0.title).tag($0) }
      }.disabled(store.geometryBusy)
      LabeledContent("Model", value: preferences.modelID.isEmpty ? "Choose a model in Settings" : preferences.modelID)
      Text(actionHint)
        .foregroundStyle(.secondary)
      if (store.openRouterImageAction == .edit || store.openRouterImageAction == .fill),
         preferences.configured, !preferences.acceptsReference {
        Text("Choose a model marked “can edit” in AI Provider Settings.").foregroundStyle(.secondary)
      }
      if store.openRouterImageAction == .fill, !store.canUseOpenRouter(.fill) {
        Text("Make a selection on the canvas first to target Generative Fill.").foregroundStyle(.orange)
      }
      TextEditor(text: $prompt)
        .font(.body).frame(minHeight: 100).padding(6)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
        .accessibilityLabel("Cloud AI prompt")
        .disabled(store.geometryBusy)
      if let error = store.error {
        Text(error).foregroundStyle(.red).textSelection(.enabled)
      }
      Text("Charges may apply to your \(preferences.provider.shortName) account.").font(.caption).foregroundStyle(.secondary)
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
              || ((store.openRouterImageAction == .edit || store.openRouterImageAction == .fill) && !preferences.acceptsReference)
              || (try? OpenRouterClient.checkedPrompt(prompt)) == nil)
        }
      }
    }.padding(26)
      .onAppear { preferences.loadKeyStatus() }
      .onDisappear { if store.geometryBusy { store.cancelActiveOperation() } }
  }

  private var actionHint: String {
    let name = preferences.provider.displayName
    switch store.openRouterImageAction {
    case .generate:
      return "\(name) receives the prompt. The result is added as a new editable layer."
    case .edit:
      return "\(name) receives the prompt and a merged image of the visible canvas. The result is added as a new layer."
    case .fill:
      return "\(name) receives the prompt, the visible canvas, and your selection mask. The result is added as a masked layer."
    }
  }
}
