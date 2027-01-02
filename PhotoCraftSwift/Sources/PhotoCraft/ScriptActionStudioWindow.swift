import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable final class ScriptActionStudioController {
  var items: [ScriptStudioItem] = ScriptStudioLibrary.builtInItems()
  var filter: ScriptStudioFilter = .all
  var selectedItemID: String = "builtin.jsx.soft_glow"
  var editableSource: String = ""
  var parameters: [ScriptParameter] = []
  var showCodeEditor: Bool = true
  var isRunning: Bool = false
  var previewImage: NSImage?
  var consoleLog: String = "Ready. Pick any Action (.atn), ExtendScript (.jsx), Axon (.axon), or Flowchart (.flow.json), tune parameters with the GUI, and click Run with GUI Settings."

  init() {
    if let first = items.first(where: { $0.id == selectedItemID }) ?? items.first {
      selectItem(first, storeProvider: { nil })
    }
  }

  var filteredItems: [ScriptStudioItem] {
    items.filter { filter.matches($0.kind) }
  }

  var selectedItem: ScriptStudioItem? {
    items.first { $0.id == selectedItemID }
  }

  /// Syncs live recorded / loaded `.atn` actions from `EditorStore.actions` into the Studio library.
  func syncLiveActions(from store: EditorStore?) {
    guard let store else { return }
    let existingActionIDs = Set(items.compactMap(\.recordedActionID))
    for action in store.actions.file.actions where !existingActionIDs.contains(action.id) {
      let stepSummary = action.steps.prefix(4).map(\.name).joined(separator: " -> ")
      items.insert(
        ScriptStudioItem(
          id: "recorded.action.\(action.id.uuidString)",
          name: "Action: \(action.name)",
          kind: .photoshopAction,
          subtitle: "\(action.set) · \(action.steps.count) steps\(stepSummary.isEmpty ? "" : " (\(stepSummary))")",
          source: "// Loaded Photoshop Action: \(action.name)\n// Set: \(action.set) · \(action.steps.count) steps\n"
            + action.steps.enumerated().map { "// \($0.offset + 1). \($0.element.name)" }.joined(separator: "\n"),
          recordedActionID: action.id,
          isBuiltIn: false
        ),
        at: 0
      )
    }
  }

  func selectItem(_ item: ScriptStudioItem, storeProvider: () -> EditorStore?) {
    selectedItemID = item.id
    editableSource = item.source
    parameters = ScriptParameterEngine.extractParameters(from: item.source, kind: item.kind)
    refreshLivePreview(storeProvider: storeProvider)
  }

  func updateSourceText(_ newSource: String, storeProvider: () -> EditorStore?) {
    editableSource = newSource
    if let idx = items.firstIndex(where: { $0.id == selectedItemID }) {
      items[idx].source = newSource
      parameters = ScriptParameterEngine.extractParameters(from: newSource, kind: items[idx].kind)
      refreshLivePreview(storeProvider: storeProvider)
    }
  }

  func updateParameter(_ updated: ScriptParameter, storeProvider: () -> EditorStore?) {
    guard let pIdx = parameters.firstIndex(where: { $0.key == updated.key }) else { return }
    parameters[pIdx] = updated
    guard let item = selectedItem else { return }
    let rewritten = ScriptParameterEngine.applyParameters(parameters, to: editableSource, kind: item.kind)
    editableSource = rewritten
    if let iIdx = items.firstIndex(where: { $0.id == item.id }) {
      items[iIdx].source = rewritten
    }
    refreshLivePreview(storeProvider: storeProvider)
  }

  func refreshLivePreview(storeProvider: () -> EditorStore?) {
    guard let item = selectedItem else { previewImage = nil; return }
    guard let store = storeProvider() else { previewImage = nil; return }
    let sourceSurface: Surface
    if let layer = store.activeLayer, case .raster(let s) = layer.content {
      sourceSurface = s
    } else if let comp = try? Renderer.composite(store.document) {
      sourceSurface = comp
    } else {
      previewImage = nil
      return
    }

    switch item.kind {
    case .axonKernel:
      if let prog = AxonCompiler.compile(source: editableSource, fallbackName: item.name, compiledBy: "Script Studio GUI"),
         let prev = try? AxonVirtualMachine.renderPreview(program: prog, on: sourceSurface, maxSide: 320) {
        previewImage = WorkflowFlowchartController.surfaceToNSImage(prev)
      }
    case .workflowFlow:
      if let data = editableSource.data(using: .utf8),
         let graph = try? JSONDecoder().decode(WorkflowFlowchartGraph.self, from: data),
         let small = try? Self.downscale(sourceSurface, maxSide: 320),
         let (res, _) = try? FlowchartExecutor.execute(graph: graph, on: small) {
        previewImage = WorkflowFlowchartController.surfaceToNSImage(res)
      }
    case .extendScript, .photoshopAction:
      // Show a crisp live preview thumbnail of the active target canvas
      if let small = try? Self.downscale(sourceSurface, maxSide: 320) {
        previewImage = WorkflowFlowchartController.surfaceToNSImage(small)
      }
    }
  }

  func openFileFromDisk(storeProvider: () -> EditorStore?) {
    let panel = NSOpenPanel()
    panel.title = "Open Script or Action (.jsx, .js, .atn, .axon, .flow.json)"
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = false
    guard panel.runModal() == .OK, let url = panel.url else { return }
    let ext = url.pathExtension.lowercased()
    if ext == "atn" || ext == "photatoactions", let store = storeProvider() {
      do {
        let data = try Data(contentsOf: url)
        let beforeCount = store.actions.file.actions.count
        try store.actions.importFile(data)
        syncLiveActions(from: store)
        let addedCount = max(0, store.actions.file.actions.count - beforeCount)
        if let last = store.actions.file.actions.last,
           let item = items.first(where: { $0.recordedActionID == last.id }) {
          selectItem(item, storeProvider: storeProvider)
        }
        consoleLog = "Loaded \(addedCount) Photoshop Action(s) from \(url.lastPathComponent)."
      } catch {
        consoleLog = "ATN load error: \(error.localizedDescription)"
      }
      return
    }
    guard let text = try? String(contentsOf: url, encoding: .utf8) else {
      consoleLog = "Could not read UTF-8 text from \(url.lastPathComponent)."
      return
    }
    let kind: ScriptStudioKind
    if ext == "axon" {
      kind = .axonKernel
    } else if ext == "json" || url.lastPathComponent.hasSuffix(".flow.json") {
      kind = .workflowFlow
    } else {
      kind = .extendScript
    }
    let item = ScriptStudioItem(
      name: url.lastPathComponent,
      kind: kind,
      subtitle: url.path,
      source: text,
      filePath: url.path,
      isBuiltIn: false
    )
    items.insert(item, at: 0)
    selectItem(item, storeProvider: storeProvider)
    consoleLog = "Opened \(url.lastPathComponent) (\(parameters.count) GUI parameters detected)."
  }

  func saveCurrentScriptToDisk() {
    guard let item = selectedItem else { return }
    let panel = NSSavePanel()
    panel.title = "Save Script"
    let base = item.name.replacingOccurrences(of: ":", with: "").replacingOccurrences(of: " ", with: "_")
    panel.nameFieldStringValue = base.hasSuffix(".\(item.kind.fileExtension)") ? base : "\(base).\(item.kind.fileExtension)"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      try editableSource.write(to: url, atomically: true, encoding: .utf8)
      consoleLog = "Saved script to \(url.lastPathComponent)."
    } catch {
      consoleLog = "Save failed: \(error.localizedDescription)"
    }
  }

  func runSelected(
    storeProvider: () -> EditorStore?,
    documentController: CraftDocumentController,
    ensureDemoDocument: () -> Void
  ) async {
    guard !isRunning, let item = selectedItem else { return }
    if storeProvider() == nil { ensureDemoDocument() }
    guard let store = storeProvider() else {
      consoleLog = "Open a document before running scripts or actions."
      return
    }

    isRunning = true
    let start = Date()
    let finalSource = ScriptParameterEngine.applyParameters(parameters, to: editableSource, kind: item.kind)
    editableSource = finalSource

    switch item.kind {
    case .photoshopAction:
      if let recID = item.recordedActionID,
         let action = store.actions.file.actions.first(where: { $0.id == recID }) {
        store.playAction(action)
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        consoleLog = "Played Photoshop Action '\(action.name)' (\(action.steps.count) steps) in \(ms) ms (Cmd+Z to undo)."
      } else {
        PhotatoScriptHost.runScriptSource(finalSource, title: item.name, controller: documentController)
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        consoleLog = "Executed Interactive Action '\(item.name)' with \(parameters.count) GUI parameters in \(ms) ms."
      }

    case .extendScript:
      let url = item.filePath.map { URL(fileURLWithPath: $0) }
      PhotatoScriptHost.runScriptSource(finalSource, title: item.name, scriptURL: url, controller: documentController)
      let ms = Int(Date().timeIntervalSince(start) * 1000)
      consoleLog = "Executed ExtendScript '\(item.name)' with \(parameters.count) GUI parameters in \(ms) ms."

    case .axonKernel:
      guard let prog = AxonCompiler.compile(source: finalSource, fallbackName: item.name, compiledBy: "Script Studio GUI") else {
        consoleLog = "Axon syntax error: could not compile kernel ops."
        isRunning = false
        return
      }
      let (srcSurface, targetLayerID) = Self.extractTargetSurface(from: store)
      if let srcSurface {
        let outSurface = await Task.detached(priority: .userInitiated) {
          try? AxonVirtualMachine.execute(program: prog, on: srcSurface)
        }.value
        if let outSurface {
          Self.commitSurface(outSurface, targetLayerID: targetLayerID, title: "Axon Script: \(prog.algorithmName)", to: store)
          let ms = Int(Date().timeIntervalSince(start) * 1000)
          consoleLog = "Executed compiled Axon '\(prog.algorithmName)' (\(prog.ops.count) ops, 0 AI calls) in \(ms) ms."
        } else {
          consoleLog = "Axon execution failed."
        }
      }

    case .workflowFlow:
      guard let data = finalSource.data(using: .utf8),
            let graph = try? JSONDecoder().decode(WorkflowFlowchartGraph.self, from: data),
            let order = graph.topologicalOrder(), !order.isEmpty
      else {
        consoleLog = "Flowchart JSON parse error."
        isRunning = false
        return
      }
      let (srcSurface, targetLayerID) = Self.extractTargetSurface(from: store)
      if let srcSurface {
        let baseDoc = store.document
        var currentSurface = srcSurface
        var executed: [UUID] = []
        var resolvedVars: [String: Double] = [:]
        defer { store.localAIFilterPreviewDocument = nil }
        do {
          for (idx, id) in order.enumerated() {
            guard let node = graph.nodes.first(where: { $0.id == id }) else { continue }
            let stepInput = currentSurface
            let varsSnapshot = resolvedVars
            consoleLog = "Step \(idx + 1)/\(order.count): Running \(node.title)…"
            let (nextSurface, didModifyPixels, nextVars) = try await Task.detached(priority: .userInitiated) {
              var v = varsSnapshot
              let (out, modified) = try FlowchartExecutor.executeNode(node, in: graph, on: stepInput, resolvedVars: &v)
              return (out, modified, v)
            }.value
            currentSurface = nextSurface
            resolvedVars = nextVars
            executed.append(id)
            if didModifyPixels {
              var previewDoc = baseDoc
              if let lid = targetLayerID, let layerIdx = previewDoc.layers.firstIndex(where: { $0.id == lid }) {
                previewDoc.layers[layerIdx].content = .raster(currentSurface)
              } else {
                let stamped = Layer(name: "Flowchart Output", content: .raster(currentSurface))
                previewDoc.layers.append(stamped)
                previewDoc.activeLayerID = stamped.id
              }
              store.localAIFilterPreviewDocument = previewDoc
              store.render(startWorkerImmediately: true)
              await store.renderTask?.value
              if let small = try? Self.downscale(currentSurface, maxSide: 320) {
                previewImage = WorkflowFlowchartController.surfaceToNSImage(small)
              }
              consoleLog = "Step \(idx + 1)/\(order.count): Applied \(node.title) (live on canvas)"
              try? await Task.sleep(for: .milliseconds(450))
            } else {
              consoleLog = "Step \(idx + 1)/\(order.count): \(node.title)"
              try? await Task.sleep(for: .milliseconds(160))
            }
          }
          let finalSurface = currentSurface
          let report = await Task.detached(priority: .userInitiated) {
            FlowchartExecutor.summarizeReport(
              source: srcSurface,
              result: finalSurface,
              executed: executed,
              resolvedVars: resolvedVars
            )
          }.value
          store.localAIFilterPreviewDocument = nil
          Self.commitSurface(finalSurface, targetLayerID: targetLayerID, title: "Flowchart Script: \(graph.name)", to: store)
          let ms = Int(Date().timeIntervalSince(start) * 1000)
          consoleLog = "Executed Flowchart '\(graph.name)': \(report.summary) (\(ms) ms)."
        } catch {
          store.localAIFilterPreviewDocument = nil
          store.render(startWorkerImmediately: true)
          consoleLog = "Flowchart error: \(error.localizedDescription)"
        }
      }
    }

    refreshLivePreview(storeProvider: storeProvider)
    isRunning = false
  }

  private static func extractTargetSurface(from store: EditorStore) -> (Surface?, UUID?) {
    if let layer = store.activeLayer, case .raster(let s) = layer.content {
      return (s, layer.id)
    }
    if let rendered = try? Renderer.composite(store.document) {
      return (rendered, nil)
    }
    return (nil, nil)
  }

  private static func commitSurface(_ surface: Surface, targetLayerID: UUID?, title: String, to store: EditorStore) {
    store.performGeometry(label: title) { doc in
      var updated = doc
      if let lid = targetLayerID, let idx = updated.layers.firstIndex(where: { $0.id == lid }) {
        updated.layers[idx].content = .raster(surface)
      } else {
        let stamped = Layer(name: title, content: .raster(surface))
        updated.layers.append(stamped)
        updated.activeLayerID = stamped.id
      }
      return .preparedAction(.init(source: doc, result: updated, title: title))
    }
    store.status = title
  }

  private static func downscale(_ source: Surface, maxSide: Int) throws -> Surface {
    let w = source.width, h = source.height
    let scale = min(1.0, Double(maxSide) / Double(max(1, max(w, h))))
    let pw = max(16, Int((Double(w) * scale).rounded()))
    let ph = max(16, Int((Double(h) * scale).rounded()))
    if pw == w && ph == h { return source }
    var ds = try Surface(width: pw, height: ph, depth: .u8, fill: .clear)
    for y in 0..<ph {
      let sy = min(h - 1, (y * h) / ph)
      for x in 0..<pw {
        let sx = min(w - 1, (x * w) / pw)
        ds.setPixel(x: x, y: y, source.pixel(x: sx, y: sy))
      }
    }
    return ds
  }
}

struct ScriptActionStudioView: View {
  @Bindable var controller: ScriptActionStudioController
  let resolveStore: () -> EditorStore?
  let documentController: CraftDocumentController
  let ensureDemoDocument: () -> Void
  let openInFlowchart: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      topBar
      Divider().overlay(Color.white.opacity(0.10))

      HStack(spacing: 0) {
        libraryList
        Divider().overlay(Color.white.opacity(0.10))
        detailPane
      }

      Divider().overlay(Color.white.opacity(0.10))
      HStack(spacing: 8) {
        Image(systemName: controller.isRunning ? "bolt.fill" : "terminal.fill")
          .foregroundStyle(controller.isRunning ? Color.yellow : Color(red: 0.30, green: 0.80, blue: 0.56))
        Text(controller.consoleLog)
          .font(.system(size: 11, design: .monospaced))
          .foregroundStyle(Color(white: 0.84))
          .lineLimit(2)
        Spacer()
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 8)
      .background(Color(red: 0.075, green: 0.095, blue: 0.135))
    }
    .frame(minWidth: 1020, minHeight: 620)
    .background(Color(red: 0.09, green: 0.11, blue: 0.15))
    .preferredColorScheme(.dark)
  }

  private var topBar: some View {
    HStack(spacing: 10) {
      Image(systemName: "play.square.stack.fill")
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(Color(red: 0.34, green: 0.78, blue: 1.0))
      Text("Script & Action Runner Studio")
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(.white)

      Picker("", selection: $controller.filter) {
        ForEach(ScriptStudioFilter.allCases, id: \.self) { f in
          Text(f.rawValue).tag(f)
        }
      }
      .pickerStyle(.segmented)
      .frame(width: 430)

      Spacer()

      Button {
        controller.openFileFromDisk(storeProvider: resolveStore)
      } label: {
        Label("Open Script / .atn…", systemImage: "folder.badge.plus")
      }
      .buttonStyle(.bordered)
      .controlSize(.small)

      Button {
        controller.saveCurrentScriptToDisk()
      } label: {
        Label("Save…", systemImage: "square.and.arrow.down")
      }
      .buttonStyle(.bordered)
      .controlSize(.small)

      Button {
        openInFlowchart()
      } label: {
        Label("Flowchart", systemImage: "point.3.connected.trianglepath.dotted")
      }
      .buttonStyle(.bordered)
      .controlSize(.small)

      Button {
        Task {
          await controller.runSelected(
            storeProvider: resolveStore,
            documentController: documentController,
            ensureDemoDocument: ensureDemoDocument
          )
        }
      } label: {
        Label(controller.isRunning ? "Running…" : "Run with GUI Settings", systemImage: "play.fill")
      }
      .buttonStyle(.borderedProminent)
      .tint(Color(red: 0.24, green: 0.62, blue: 0.98))
      .controlSize(.small)
      .disabled(controller.isRunning || controller.selectedItem == nil)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .background(Color(red: 0.11, green: 0.13, blue: 0.18))
  }

  private var libraryList: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 6) {
        Text("SCRIPTS & ACTIONS LIBRARY")
          .font(.system(size: 10, weight: .bold))
          .tracking(0.6)
          .foregroundStyle(Color(white: 0.65))
          .padding(.horizontal, 6)
          .padding(.bottom, 2)

        ForEach(controller.filteredItems) { item in
          let isSelected = controller.selectedItemID == item.id
          Button {
            controller.selectItem(item, storeProvider: resolveStore)
          } label: {
            VStack(alignment: .leading, spacing: 3) {
              HStack {
                Text(item.kind.displayName.uppercased())
                  .font(.system(size: 8.5, weight: .bold))
                  .foregroundStyle(kindColor(item.kind))
                Spacer()
              }
              Text(item.name)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
              Text(item.subtitle)
                .font(.system(size: 10))
                .foregroundStyle(Color(white: 0.66))
                .lineLimit(2)
            }
            .padding(9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
              isSelected ? Color(red: 0.17, green: 0.22, blue: 0.34) : Color(red: 0.125, green: 0.145, blue: 0.195),
              in: RoundedRectangle(cornerRadius: 8)
            )
            .overlay(
              RoundedRectangle(cornerRadius: 8)
                .stroke(isSelected ? kindColor(item.kind) : Color.white.opacity(0.08), lineWidth: isSelected ? 1.5 : 1)
            )
          }
          .buttonStyle(.plain)
        }
      }
      .padding(12)
    }
    .frame(width: 280)
    .background(Color(red: 0.085, green: 0.105, blue: 0.145))
  }

  private var detailPane: some View {
    HStack(spacing: 0) {
      // Center: Interactive Auto-Generated Parameter GUI + Live Preview
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          if let item = controller.selectedItem {
            HStack {
              VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                  .font(.system(size: 15, weight: .bold))
                  .foregroundStyle(.white)
                Text(item.subtitle)
                  .font(.system(size: 11))
                  .foregroundStyle(Color(white: 0.68))
              }
              Spacer()
              Toggle("Show Code", isOn: $controller.showCodeEditor)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .font(.system(size: 11))
            }

            if let img = controller.previewImage {
              VStack(alignment: .leading, spacing: 4) {
                Text("LIVE GUI PREVIEW")
                  .font(.system(size: 9.5, weight: .bold))
                  .tracking(0.5)
                  .foregroundStyle(Color(red: 0.48, green: 0.82, blue: 1.0))
                Image(nsImage: img)
                  .resizable()
                  .aspectRatio(contentMode: .fit)
                  .frame(maxWidth: .infinity, maxHeight: 200)
                  .background(Color.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 8))
                  .clipShape(RoundedRectangle(cornerRadius: 8))
                  .overlay(RoundedRectangle(cornerRadius: 8).stroke(kindColor(item.kind).opacity(0.55), lineWidth: 1.2))
              }
            }

            VStack(alignment: .leading, spacing: 10) {
              HStack {
                Image(systemName: "slider.horizontal.3")
                  .foregroundStyle(kindColor(item.kind))
                Text("INTERACTIVE PARAMETER GUI (\(controller.parameters.count) CONTROLS)")
                  .font(.system(size: 10.5, weight: .bold))
                  .tracking(0.6)
                  .foregroundStyle(.white)
              }

              if controller.parameters.isEmpty {
                Text("No tunable variables found in this script yet. Add `// @param amount: number = 50 (0..100)` or `var amount = 50;` in the code editor to generate live GUI controls automatically.")
                  .font(.system(size: 11))
                  .foregroundStyle(Color(white: 0.62))
              } else {
                ForEach(controller.parameters) { param in
                  parameterRow(param)
                }
              }
            }
            .padding(12)
            .background(Color(red: 0.125, green: 0.145, blue: 0.20), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.10), lineWidth: 1))
          }
        }
        .padding(16)
      }
      .frame(minWidth: 360)

      if controller.showCodeEditor {
        Divider().overlay(Color.white.opacity(0.10))
        VStack(alignment: .leading, spacing: 6) {
          HStack {
            Text("LIVE SCRIPT SOURCE (EDITS SYNC WITH GUI)")
              .font(.system(size: 9.5, weight: .bold))
              .tracking(0.5)
              .foregroundStyle(Color(white: 0.65))
            Spacer()
            Text(controller.selectedItem?.kind.fileExtension.uppercased() ?? "")
              .font(.system(size: 9.5, weight: .bold, design: .monospaced))
              .foregroundStyle(Color(red: 0.56, green: 0.86, blue: 1.0))
          }
          TextEditor(text: Binding(
            get: { controller.editableSource },
            set: { controller.updateSourceText($0, storeProvider: resolveStore) }
          ))
          .font(.system(size: 11, design: .monospaced))
          .scrollContentBackground(.hidden)
          .padding(8)
          .background(Color(red: 0.06, green: 0.075, blue: 0.11), in: RoundedRectangle(cornerRadius: 8))
          .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.10), lineWidth: 1))
        }
        .padding(14)
        .frame(width: 360)
      }
    }
  }

  @ViewBuilder
  private func parameterRow(_ param: ScriptParameter) -> some View {
    switch param.control {
    case .slider(let lo, let hi, let val, let step):
      VStack(alignment: .leading, spacing: 3) {
        HStack {
          Text(param.label)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(Color(white: 0.88))
          Spacer()
          Text(step < 1.0 ? String(format: "%.2f", val) : String(format: "%.0f", val))
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .foregroundStyle(Color(red: 0.45, green: 0.82, blue: 1.0))
        }
        Slider(
          value: Binding(
            get: {
              if case .slider(_, _, let cur, _) = controller.parameters.first(where: { $0.key == param.key })?.control {
                return cur
              }
              return val
            },
            set: { newVal in
              var copy = param
              copy.control = .slider(min: lo, max: hi, value: newVal, step: step)
              controller.updateParameter(copy, storeProvider: resolveStore)
            }
          ),
          in: lo...hi
        )
      }
    case .toggle(let val):
      Toggle(param.label, isOn: Binding(
        get: {
          if case .toggle(let cur) = controller.parameters.first(where: { $0.key == param.key })?.control {
            return cur
          }
          return val
        },
        set: { newVal in
          var copy = param
          copy.control = .toggle(value: newVal)
          controller.updateParameter(copy, storeProvider: resolveStore)
        }
      ))
      .toggleStyle(.switch)
      .font(.system(size: 11.5, weight: .medium))
    case .choice(let options, let selected):
      HStack {
        Text(param.label)
          .font(.system(size: 11.5, weight: .medium))
          .foregroundStyle(Color(white: 0.88))
        Spacer()
        Picker("", selection: Binding(
          get: {
            if case .choice(_, let cur) = controller.parameters.first(where: { $0.key == param.key })?.control {
              return cur
            }
            return selected
          },
          set: { newIdx in
            var copy = param
            copy.control = .choice(options: options, selected: newIdx)
            controller.updateParameter(copy, storeProvider: resolveStore)
          }
        )) {
          ForEach(Array(options.enumerated()), id: \.offset) { idx, opt in
            Text(opt).tag(idx)
          }
        }
        .frame(width: 175)
      }
    }
  }

  private func kindColor(_ kind: ScriptStudioKind) -> Color {
    switch kind {
    case .photoshopAction: return Color(red: 0.96, green: 0.62, blue: 0.24)
    case .extendScript: return Color(red: 0.28, green: 0.76, blue: 1.0)
    case .axonKernel: return Color(red: 0.88, green: 0.36, blue: 0.98)
    case .workflowFlow: return Color(red: 0.28, green: 0.84, blue: 0.56)
    }
  }
}

@MainActor extension AppDelegate {
  @objc func showScriptActionStudio() {
    let ctrl = scriptActionStudioController ?? ScriptActionStudioController()
    scriptActionStudioController = ctrl
    let activeStore = store ?? (controller.documents.first as? CraftNSDocument)?.store
    ctrl.syncLiveActions(from: activeStore)
    ctrl.refreshLivePreview { [weak self] in
      guard let self else { return nil }
      return self.store ?? (self.controller.documents.first as? CraftNSDocument)?.store
    }

    if let existing = scriptActionStudioWindow, existing.isVisible {
      existing.makeKeyAndOrderFront(nil)
      return
    }

    let view = ScriptActionStudioView(
      controller: ctrl,
      resolveStore: { [weak self] in
        guard let self else { return nil }
        return self.store ?? (self.controller.documents.first as? CraftNSDocument)?.store
      },
      documentController: controller,
      ensureDemoDocument: { [weak self] in
        guard let self else { return }
        if self.controller.documents.isEmpty {
          try? self.controller.showDemo()
        }
      },
      openInFlowchart: { [weak self] in
        self?.showWorkflowFlowchart()
      }
    )
    let host = NSHostingController(rootView: view)
    let win = PhotatoWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1080, height: 660),
      styleMask: [.titled, .closable, .resizable, .miniaturizable],
      backing: .buffered,
      defer: false
    )
    win.title = "Script & Action Runner Studio"
    win.contentViewController = host
    win.setContentSize(NSSize(width: 1080, height: 660))
    win.center()
    win.isReleasedWhenClosed = false
    scriptActionStudioWindow = win
    win.makeKeyAndOrderFront(nil)
  }
}
