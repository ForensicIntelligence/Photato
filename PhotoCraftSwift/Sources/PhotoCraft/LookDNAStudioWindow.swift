import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

@MainActor @Observable final class LookDNAStudioController {
  var selectedPresetID: String = "cinema_2049"
  var referenceSurface: Surface?
  var referencePreview: NSImage?
  var splitPreview: NSImage?
  var splitFraction: Double = 0.50
  var recipe: LookDNARecipe
  var isApplying: Bool = false
  var statusText: String = "Pick a reference look or load any image to extract its editable Look DNA."

  init() {
    let defaultRef = try? LookDNAEngine.makePresetReferenceSurface(id: "cinema_2049")
    self.referenceSurface = defaultRef
    if let defaultRef {
      self.referencePreview = WorkflowFlowchartController.surfaceToNSImage(defaultRef)
      self.recipe = LookDNAEngine.analyze(reference: defaultRef, referenceName: "Cinema: Neon Teal & Amber (2049)")
    } else {
      self.recipe = LookDNARecipe(
        referenceName: "Neutral",
        shadowTint: [0, 0, 0], midtoneTint: [0, 0, 0], highlightTint: [0, 0, 0],
        blackPoint: 0, whitePoint: 255, gamma: 1.0,
        contrastBoost: 0, brightnessShift: 0, saturationDelta: 0,
        warmthShift: 0, halationGlow: 0, filmGrain: 0,
        swatches: [], summary: "Ready."
      )
    }
  }

  func selectPreset(_ preset: LookDNAPreset, storeProvider: () -> EditorStore?) {
    selectedPresetID = preset.id
    guard let ref = try? LookDNAEngine.makePresetReferenceSurface(id: preset.id) else { return }
    loadReferenceSurface(ref, name: preset.title, storeProvider: storeProvider)
  }

  func loadReferenceSurface(_ ref: Surface, name: String, storeProvider: () -> EditorStore?) {
    referenceSurface = ref
    referencePreview = WorkflowFlowchartController.surfaceToNSImage(ref)
    let target = extractTargetSurface(from: storeProvider())
    recipe = LookDNAEngine.analyze(reference: ref, referenceName: name, target: target)
    statusText = recipe.summary
    refreshSplitPreview(storeProvider: storeProvider)
  }

  func loadReferenceFromDisk(storeProvider: () -> EditorStore?) {
    let panel = NSOpenPanel()
    panel.title = "Choose Reference Image for Look DNA"
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = false
    guard panel.runModal() == .OK, let url = panel.url else { return }
    guard let nsImg = NSImage(contentsOf: url), let surf = Self.nsImageToSurface(nsImg, maxSide: 320) else {
      statusText = "Could not decode image from \(url.lastPathComponent)."
      return
    }
    selectedPresetID = "custom:\(url.lastPathComponent)"
    loadReferenceSurface(surf, name: url.lastPathComponent, storeProvider: storeProvider)
  }

  func pasteReferenceFromClipboard(storeProvider: () -> EditorStore?) {
    let pb = NSPasteboard.general
    guard let nsImg = NSImage(pasteboard: pb), let surf = Self.nsImageToSurface(nsImg, maxSide: 320) else {
      statusText = "Clipboard does not contain an image."
      return
    }
    selectedPresetID = "clipboard"
    loadReferenceSurface(surf, name: "Clipboard Reference", storeProvider: storeProvider)
  }

  func refreshSplitPreview(storeProvider: () -> EditorStore?) {
    guard let target = extractTargetSurface(from: storeProvider()) else {
      splitPreview = nil
      return
    }
    if let prev = try? LookDNAEngine.renderSplitPreview(
      recipe: recipe,
      on: target,
      splitFraction: splitFraction,
      maxSide: 420
    ) {
      splitPreview = WorkflowFlowchartController.surfaceToNSImage(prev)
    }
  }

  func exportCubeLUTToDisk() {
    let panel = NSSavePanel()
    panel.title = "Export Look DNA as 3D .cube LUT"
    let stem = recipe.referenceName
      .replacingOccurrences(of: ":", with: "")
      .replacingOccurrences(of: " ", with: "_")
    panel.nameFieldStringValue = "LookDNA_\(stem).cube"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    let cube = LookDNAEngine.exportCubeLUT(recipe: recipe, size: 17)
    do {
      try cube.write(to: url, atomically: true, encoding: .utf8)
      statusText = "Exported 17x17x17 3D LUT (4,913 points) to \(url.lastPathComponent)."
    } catch {
      statusText = "LUT export failed: \(error.localizedDescription)"
    }
  }

  func applyLive(storeProvider: () -> EditorStore?, ensureDemoDocument: () -> Void) async {
    guard !isApplying else { return }
    if storeProvider() == nil { ensureDemoDocument() }
    guard let store = storeProvider() else {
      statusText = "Open a document to apply Look DNA."
      return
    }
    let sourceSurface: Surface
    let targetLayerID: UUID?
    if let layer = store.activeLayer, case .raster(let s) = layer.content {
      sourceSurface = s
      targetLayerID = layer.id
    } else if let comp = try? Renderer.composite(store.document) {
      sourceSurface = comp
      targetLayerID = nil
    } else {
      statusText = "Open a document with visible artwork to apply Look DNA."
      return
    }

    isApplying = true
    let start = Date()
    let currentRecipe = recipe
    let outSurface = await Task.detached(priority: .userInitiated) {
      try? LookDNAEngine.apply(recipe: currentRecipe, to: sourceSurface)
    }.value

    if let outSurface {
      let title = "Look DNA: \(currentRecipe.referenceName)"
      store.performGeometry(label: title) { doc in
        var updated = doc
        if let lid = targetLayerID, let idx = updated.layers.firstIndex(where: { $0.id == lid }) {
          updated.layers[idx].content = .raster(outSurface)
        } else {
          let stamped = Layer(name: title, content: .raster(outSurface))
          updated.layers.append(stamped)
          updated.activeLayerID = stamped.id
        }
        return .preparedAction(.init(source: doc, result: updated, title: title))
      }
      let ms = Int(Date().timeIntervalSince(start) * 1000)
      statusText = "Applied Look DNA '\(currentRecipe.referenceName)' in \(ms) ms (Cmd+Z to undo)."
      store.status = statusText
      refreshSplitPreview(storeProvider: storeProvider)
    } else {
      statusText = "Look DNA execution failed."
    }
    isApplying = false
  }

  private func extractTargetSurface(from store: EditorStore?) -> Surface? {
    guard let store else { return nil }
    if let layer = store.activeLayer, case .raster(let s) = layer.content {
      return s
    }
    return try? Renderer.composite(store.document)
  }

  static func nsImageToSurface(_ image: NSImage, maxSide: Int = 320) -> Surface? {
    guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
    let scale = min(1.0, Double(maxSide) / Double(max(1, max(cg.width, cg.height))))
    let w = max(16, Int((Double(cg.width) * scale).rounded()))
    let h = max(16, Int((Double(cg.height) * scale).rounded()))
    var rgba = [UInt8](repeating: 255, count: w * h * 4)
    guard let ctx = CGContext(
      data: &rgba, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    guard var surf = try? Surface(width: w, height: h, depth: .u8, fill: .clear) else { return nil }
    for y in 0..<h {
      let row = y * w * 4
      for x in 0..<w {
        let o = row + x * 4
        let a = max(1, Int(rgba[o + 3]))
        let r = min(255, Int(rgba[o]) * 255 / a)
        let g = min(255, Int(rgba[o + 1]) * 255 / a)
        let b = min(255, Int(rgba[o + 2]) * 255 / a)
        surf.setPixel(x: x, y: y, Pixel(Float(r) / 255, Float(g) / 255, Float(b) / 255, Float(a) / 255))
      }
    }
    return surf
  }
}

struct LookDNAStudioView: View {
  @Bindable var controller: LookDNAStudioController
  let resolveStore: () -> EditorStore?
  let ensureDemoDocument: () -> Void
  let openInFlowchart: (WorkflowFlowchartGraph) -> Void

  var body: some View {
    VStack(spacing: 0) {
      topBar
      Divider().overlay(Color.white.opacity(0.10))

      HStack(spacing: 0) {
        referenceSidebar
        Divider().overlay(Color.white.opacity(0.10))
        previewAndSliders
      }

      Divider().overlay(Color.white.opacity(0.10))
      HStack(spacing: 8) {
        Image(systemName: "waveform.path.ecg")
          .foregroundStyle(Color(red: 0.22, green: 0.74, blue: 0.97))
        Text(controller.statusText)
          .font(.system(size: 11.5, design: .monospaced))
          .foregroundStyle(Color(white: 0.86))
          .lineLimit(1)
        Spacer()
        Text("100% Local · Zero Cloud · Non-Destructive")
          .font(.system(size: 10.5))
          .foregroundStyle(Color(white: 0.56))
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 8)
      .background(Color(red: 0.06, green: 0.08, blue: 0.12))
    }
    .frame(minWidth: 1060, minHeight: 660)
    .background(Color(red: 0.08, green: 0.10, blue: 0.15))
    .preferredColorScheme(.dark)
    .onAppear {
      controller.refreshSplitPreview(storeProvider: resolveStore)
    }
  }

  private var topBar: some View {
    HStack(spacing: 10) {
      Image(systemName: "sparkles.rectangle.stack.fill")
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(Color(red: 0.22, green: 0.74, blue: 0.97))
      VStack(alignment: .leading, spacing: 1) {
        Text("Look DNA Studio")
          .font(.system(size: 14, weight: .bold))
          .foregroundStyle(.white)
        Text("Reverse-Engineer Any Reference Into Editable Nodes & .cube LUT")
          .font(.system(size: 10.5))
          .foregroundStyle(Color(white: 0.64))
      }

      Spacer()

      Button {
        controller.loadReferenceFromDisk(storeProvider: resolveStore)
      } label: {
        Label("Load Reference…", systemImage: "photo.badge.plus")
      }
      .buttonStyle(.bordered)
      .controlSize(.small)

      Button {
        controller.pasteReferenceFromClipboard(storeProvider: resolveStore)
      } label: {
        Label("Paste", systemImage: "doc.on.clipboard")
      }
      .buttonStyle(.bordered)
      .controlSize(.small)

      Button {
        let graph = LookDNAEngine.toFlowchartGraph(recipe: controller.recipe)
        openInFlowchart(graph)
      } label: {
        Label("Open in Flowchart", systemImage: "point.3.connected.trianglepath.dotted")
      }
      .buttonStyle(.bordered)
      .controlSize(.small)

      Button {
        controller.exportCubeLUTToDisk()
      } label: {
        Label("Export .cube LUT…", systemImage: "cube.transparent")
      }
      .buttonStyle(.bordered)
      .controlSize(.small)

      Button {
        Task {
          await controller.applyLive(storeProvider: resolveStore, ensureDemoDocument: ensureDemoDocument)
        }
      } label: {
        Label(controller.isApplying ? "Applying…" : "Apply Look DNA", systemImage: "wand.and.stars")
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.small)
      .disabled(controller.isApplying)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .background(Color(red: 0.11, green: 0.13, blue: 0.19))
  }

  private var referenceSidebar: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text("REFERENCE LOOKS")
          .font(.system(size: 10.5, weight: .bold))
          .foregroundStyle(Color(white: 0.58))

        ForEach(LookDNAEngine.builtInPresets) { preset in
          let selected = controller.selectedPresetID == preset.id
          Button {
            controller.selectPreset(preset, storeProvider: resolveStore)
          } label: {
            VStack(alignment: .leading, spacing: 4) {
              Text(preset.paletteHint.uppercased())
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(Color(red: 0.98, green: 0.65, blue: 0.25))
              Text(preset.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
              Text(preset.subtitle)
                .font(.system(size: 10.5))
                .foregroundStyle(Color(white: 0.65))
                .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(9)
            .background(
              RoundedRectangle(cornerRadius: 9)
                .fill(selected ? Color(red: 0.15, green: 0.22, blue: 0.34) : Color(red: 0.11, green: 0.13, blue: 0.18))
            )
            .overlay(
              RoundedRectangle(cornerRadius: 9)
                .strokeBorder(selected ? Color(red: 0.22, green: 0.74, blue: 0.97) : Color.white.opacity(0.08), lineWidth: selected ? 1.5 : 1)
            )
          }
          .buttonStyle(.plain)
        }

        Divider().overlay(Color.white.opacity(0.10))

        Text("REFERENCE SAMPLE")
          .font(.system(size: 10.5, weight: .bold))
          .foregroundStyle(Color(white: 0.58))

        if let refImg = controller.referencePreview {
          Image(nsImage: refImg)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(maxWidth: .infinity, maxHeight: 112)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        }

        Text("EXTRACTED 5-ZONE HARMONY PALETTE")
          .font(.system(size: 10.5, weight: .bold))
          .foregroundStyle(Color(white: 0.58))

        HStack(spacing: 6) {
          ForEach(controller.recipe.swatches) { sw in
            VStack(spacing: 4) {
              RoundedRectangle(cornerRadius: 6)
                .fill(Color(red: sw.r, green: sw.g, blue: sw.b))
                .frame(height: 36)
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
              Text(sw.hex)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(Color(white: 0.72))
            }
          }
        }
      }
      .padding(12)
    }
    .frame(width: 310)
    .background(Color(red: 0.08, green: 0.095, blue: 0.135))
  }

  private var previewAndSliders: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        // Live Split Before/After Preview Card
        VStack(alignment: .leading, spacing: 8) {
          HStack {
            Text("LIVE BEFORE / AFTER SPLIT PREVIEW")
              .font(.system(size: 10.5, weight: .bold))
              .foregroundStyle(Color(red: 0.22, green: 0.74, blue: 0.97))
            Spacer()
            Text("Left: Original · Right: Look DNA (\(Int((controller.splitFraction * 100).rounded()))%)")
              .font(.system(size: 10.5, design: .monospaced))
              .foregroundStyle(Color(white: 0.68))
          }

          ZStack {
            RoundedRectangle(cornerRadius: 10)
              .fill(Color(red: 0.05, green: 0.07, blue: 0.10))
              .frame(height: 256)
            if let img = controller.splitPreview {
              Image(nsImage: img)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxHeight: 244)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
              Text("Open any document to preview Look DNA live.")
                .font(.system(size: 12))
                .foregroundStyle(Color(white: 0.55))
            }
          }

          HStack(spacing: 10) {
            Text("Split Wipe")
              .font(.system(size: 11, weight: .semibold))
              .foregroundStyle(Color(white: 0.78))
            Slider(
              value: Binding(
                get: { controller.splitFraction },
                set: {
                  controller.splitFraction = $0
                  controller.refreshSplitPreview(storeProvider: resolveStore)
                }
              ),
              in: 0.0...1.0
            )
          }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(red: 0.095, green: 0.115, blue: 0.165)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))

        // Extracted Editable DNA Sliders
        VStack(alignment: .leading, spacing: 10) {
          Text("EDITABLE LOOK DNA PARAMETERS")
            .font(.system(size: 10.5, weight: .bold))
            .foregroundStyle(Color(red: 0.98, green: 0.65, blue: 0.25))

          dnaSlider("Overall Strength", value: \.strength, range: 0...1, fmt: { "\(Int(($0 * 100).rounded()))%" })
          dnaSlider("Tone & Contrast Match", value: \.toneMatchAmount, range: 0...1.5, fmt: { "\(Int(($0 * 100).rounded()))%" })
          dnaSlider("Split-Toning Intensity", value: \.splitToneAmount, range: 0...1.5, fmt: { "\(Int(($0 * 100).rounded()))%" })
          dnaSlider("Contrast Boost", value: \.contrastBoost, range: -40...80, fmt: { String(format: "%+.0f", $0) })
          dnaSlider("Saturation Match", value: \.saturationDelta, range: -95...80, fmt: { String(format: "%+.0f%%", $0) })
          dnaSlider("Warmth Shift", value: \.warmthShift, range: -50...50, fmt: { String(format: "%+.0f", $0) })
          dnaSlider("Halation Glow", value: \.halationGlow, range: 0...1, fmt: { "\(Int(($0 * 100).rounded()))%" })
          dnaSlider("Organic Film Grain", value: \.filmGrain, range: 0...1, fmt: { "\(Int(($0 * 100).rounded()))%" })
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(red: 0.095, green: 0.115, blue: 0.165)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
      }
      .padding(14)
    }
  }

  private func dnaSlider(
    _ label: String,
    value keyPath: WritableKeyPath<LookDNARecipe, Double>,
    range: ClosedRange<Double>,
    fmt: @escaping (Double) -> String
  ) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      HStack {
        Text(label)
          .font(.system(size: 11.5, weight: .medium))
          .foregroundStyle(.white)
        Spacer()
        Text(fmt(controller.recipe[keyPath: keyPath]))
          .font(.system(size: 11, weight: .semibold, design: .monospaced))
          .foregroundStyle(Color(red: 0.22, green: 0.74, blue: 0.97))
      }
      Slider(
        value: Binding(
          get: { controller.recipe[keyPath: keyPath] },
          set: {
            controller.recipe[keyPath: keyPath] = $0
            controller.refreshSplitPreview(storeProvider: resolveStore)
          }
        ),
        in: range
      )
    }
  }
}

@MainActor extension AppDelegate {
  @objc func showLookDNAStudio() {
    let resolveStore: () -> EditorStore? = { [weak self] in
      guard let self else { return nil }
      return self.store ?? (self.controller.documents.first as? CraftNSDocument)?.store
    }
    let ctrl = lookDNAStudioController ?? LookDNAStudioController()
    lookDNAStudioController = ctrl
    ctrl.refreshSplitPreview(storeProvider: resolveStore)

    if let existing = lookDNAStudioWindow, existing.isVisible {
      existing.makeKeyAndOrderFront(nil)
      return
    }

    let view = LookDNAStudioView(
      controller: ctrl,
      resolveStore: resolveStore,
      ensureDemoDocument: { [weak self] in
        guard let self else { return }
        if self.controller.documents.isEmpty {
          try? self.controller.showDemo()
        }
      },
      openInFlowchart: { [weak self] graph in
        guard let self else { return }
        let fc = self.workflowFlowchartController ?? WorkflowFlowchartController()
        self.workflowFlowchartController = fc
        fc.graph = graph
        fc.completedNodeIDs = []
        fc.statusText = "Loaded editable Look DNA flowchart (\(graph.nodes.count) nodes + live Variable)."
        self.showWorkflowFlowchart()
      }
    )

    let host = NSHostingController(rootView: view)
    let win = PhotatoWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1080, height: 680),
      styleMask: [.titled, .closable, .resizable, .miniaturizable],
      backing: .buffered,
      defer: false
    )
    win.title = "Look DNA Studio"
    win.contentViewController = host
    win.setContentSize(NSSize(width: 1080, height: 680))
    win.center()
    win.isReleasedWhenClosed = false
    lookDNAStudioWindow = win
    win.makeKeyAndOrderFront(nil)
  }
}
