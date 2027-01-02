import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

enum PhotatoFlowchartPrefs {
  static let suggestionsEnabledKey = "Photato.Flowchart.SmartSuggestionsEnabled"
  static let aiBuilderEnabledKey = "Photato.Flowchart.AIBuilderEnabled"
  static let walkthroughSeenKey = "Photato.Flowchart.WalkthroughSeen"

  static func suggestionsEnabled(defaults: UserDefaults = .standard) -> Bool {
    if defaults.object(forKey: suggestionsEnabledKey) == nil { return true }
    return defaults.bool(forKey: suggestionsEnabledKey)
  }

  static func setSuggestionsEnabled(_ enabled: Bool, defaults: UserDefaults = .standard) {
    defaults.set(enabled, forKey: suggestionsEnabledKey)
  }

  static func aiBuilderEnabled(defaults: UserDefaults = .standard) -> Bool {
    if defaults.object(forKey: aiBuilderEnabledKey) == nil { return true }
    return defaults.bool(forKey: aiBuilderEnabledKey)
  }

  static func setAIBuilderEnabled(_ enabled: Bool, defaults: UserDefaults = .standard) {
    defaults.set(enabled, forKey: aiBuilderEnabledKey)
  }

  static func shouldOfferWalkthrough(defaults: UserDefaults = .standard) -> Bool {
    !defaults.bool(forKey: walkthroughSeenKey)
  }

  static func markWalkthroughSeen(defaults: UserDefaults = .standard) {
    defaults.set(true, forKey: walkthroughSeenKey)
  }
}

@MainActor @Observable final class WorkflowFlowchartController {
  var graph: WorkflowFlowchartGraph
  var selectedPort: FlowPortSelection?
  var selectedNodeID: UUID?
  var suggestionsEnabled: Bool {
    didSet { PhotatoFlowchartPrefs.setSuggestionsEnabled(suggestionsEnabled) }
  }
  var aiBuilderEnabled: Bool {
    didSet {
      PhotatoFlowchartPrefs.setAIBuilderEnabled(aiBuilderEnabled)
      if !aiBuilderEnabled {
        voiceDictator.stopListening()
      }
    }
  }
  var aiPromptText: String = ""
  var isRefiningWithCloudAI = false
  var isCreatingAxon = false
  var pendingAxon: AxonProgram?
  var pendingAxonPreview: NSImage?
  var selectedAxonPreview: NSImage?
  let voiceDictator = WorkflowVoiceDictator()
  var showFirstTimePrompt: Bool
  var walkthroughCaption: String?
  var isPlayingWalkthrough = false
  var isRunning = false
  var activeRunningNodeID: UUID?
  var completedNodeIDs: Set<UUID> = []
  var statusText: String = "Type or speak a workflow, or click any Output/Input port for Top-3 Smart Suggestions."

  private var walkthroughTask: Task<Void, Never>?

  init() {
    self.suggestionsEnabled = PhotatoFlowchartPrefs.suggestionsEnabled()
    self.aiBuilderEnabled = PhotatoFlowchartPrefs.aiBuilderEnabled()
    self.showFirstTimePrompt = PhotatoFlowchartPrefs.shouldOfferWalkthrough()
    let src = FlowNode(kind: .activeImage, x: 44, y: 140)
    self.graph = WorkflowFlowchartGraph(name: "My Action Flowchart", nodes: [src], edges: [])
    self.selectedPort = FlowPortSelection(nodeID: src.id, isOutput: true)
    self.selectedNodeID = src.id
  }

  /// Rebuilds the live flowchart graph in real time as the user types or speaks a description.
  /// When an out-of-band artistic/procedural request is detected (`AxonSynthesizer.requiresAxon`),
  /// preserves existing workflow nodes (including prior Axons) so the user can compile & add a new Axon step.
  func applyAIPromptLive(_ text: String) {
    aiPromptText = text
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    let lower = trimmed.lowercased()
    let hasExistingAxon = graph.nodes.contains { $0.kind == .axon }
    let artisticPrefix = lower.hasPrefix("make ") || lower.hasPrefix("turn ")
      || lower.hasPrefix("change ") || lower.hasPrefix("paint ")
      || lower.hasPrefix("style ") || lower.hasPrefix("render ")
    if AxonSynthesizer.requiresAxon(for: trimmed) || hasExistingAxon || artisticPrefix {
      statusText = "Click 'Create Axon' to derive compiled algorithm and live Preview (0 AI calls on run)."
      return
    }
    let plan = AIWorkflowPlanner.planLocal(from: trimmed)
    graph = plan.graph
    completedNodeIDs = []
    if let lastNonOutput = graph.nodes.last(where: { $0.kind.hasOutputPort }) {
      selectedNodeID = lastNonOutput.id
      selectedPort = FlowPortSelection(nodeID: lastNonOutput.id, isOutput: true)
    }
    statusText = plan.explanation
  }

  /// Derives a self-contained compiled `AxonProgram` ONCE using configured AI Settings (or local AI compiler),
  /// stores ONLY the compiled algorithm (NEVER the prompt), and renders a real live Preview on the active image.
  func createAxonFromPrompt(storeProvider: () -> EditorStore?) async {
    let request = aiPromptText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !request.isEmpty, !isCreatingAxon else { return }
    isCreatingAxon = true
    defer { isCreatingAxon = false }

    let program: AxonProgram
    if let conn = OpenRouterPreferences.shared.textWorkflowConnection() {
      statusText = "Axon deriving compiled algorithm once via \(conn.providerName) (\(conn.model))…"
      if let cloudProg = await WorkflowCloudAIBuilder.deriveAxonWithConfiguredAI(request: request, connection: conn) {
        program = cloudProg
      } else {
        program = AxonSynthesizer.deriveLocal(from: request)
      }
    } else {
      statusText = "Axon deriving compiled algorithm once via Axon Local AI Compiler…"
      program = AxonSynthesizer.deriveLocal(from: request)
    }

    pendingAxon = program
    pendingAxonPreview = renderAxonPreviewImage(program: program, strength: 1.0, storeProvider: storeProvider)
    let shortHash = String(program.algorithmHash.prefix(8))
    statusText = "Axon compiled once: \(program.algorithmName) (\(program.ops.count) ops, #\(shortHash)) · Preview ready. Click '+ Add to Workflow'."
  }

  /// Inserts the compiled pending Axon object into the flowchart (multiple Axons supported per workflow!).
  func addPendingAxonToWorkflow() {
    guard let prog = pendingAxon else { return }
    let node = graph.insertAxonNode(program: prog)
    selectedNodeID = node.id
    selectedPort = FlowPortSelection(nodeID: node.id, isOutput: true)
    selectedAxonPreview = pendingAxonPreview
    pendingAxon = nil
    pendingAxonPreview = nil
    completedNodeIDs = []
    let axonCount = graph.nodes.filter { $0.kind == .axon }.count
    statusText = "Added Axon '\(prog.algorithmName)' to workflow (\(axonCount) Axon step\(axonCount == 1 ? "" : "s") · 0 AI calls on run)."
  }

  func dismissPendingAxon() {
    pendingAxon = nil
    pendingAxonPreview = nil
  }

  func refreshSelectedAxonPreview(storeProvider: () -> EditorStore?) {
    guard let selID = selectedNodeID,
          let node = graph.nodes.first(where: { $0.id == selID }),
          node.kind == .axon,
          let prog = node.axonProgram
    else {
      selectedAxonPreview = nil
      return
    }
    let resolved = graph.resolvedParameters(for: node.id)
    let strength = resolved["strength"] ?? node.params["strength"] ?? 1.0
    selectedAxonPreview = renderAxonPreviewImage(program: prog, strength: strength, storeProvider: storeProvider)
  }

  /// Runs ONLY the currently selected compiled Axon node natively on the active document (0 AI calls).
  func runSelectedAxonLive(on storeProvider: () -> EditorStore?) async {
    guard !isRunning else { return }
    guard let selID = selectedNodeID,
          let node = graph.nodes.first(where: { $0.id == selID }),
          node.kind == .axon,
          let prog = node.axonProgram
    else { return }
    guard let store = storeProvider() else {
      statusText = "Open a document to run the Axon step."
      return
    }
    let sourceSurface: Surface
    let targetLayerID: UUID?
    if let layer = store.activeLayer, case .raster(let s) = layer.content {
      sourceSurface = s
      targetLayerID = layer.id
    } else if let rendered = try? Renderer.composite(store.document) {
      sourceSurface = rendered
      targetLayerID = nil
    } else {
      return
    }

    isRunning = true
    activeRunningNodeID = node.id
    let resolved = graph.resolvedParameters(for: node.id)
    let strength = resolved["strength"] ?? node.params["strength"] ?? 1.0
    let resultSurface = await Task.detached(priority: .userInitiated) {
      try? AxonVirtualMachine.execute(program: prog, on: sourceSurface, strengthOverride: strength)
    }.value
    activeRunningNodeID = nil
    if let resultSurface {
      completedNodeIDs.insert(node.id)
      let actionTitle = "Axon: \(prog.algorithmName)"
      store.performGeometry(label: actionTitle) { doc in
        var updated = doc
        if let lid = targetLayerID, let idx = updated.layers.firstIndex(where: { $0.id == lid }) {
          updated.layers[idx].content = .raster(resultSurface)
        } else {
          let stamped = Layer(name: actionTitle, content: .raster(resultSurface))
          updated.layers.append(stamped)
          updated.activeLayerID = stamped.id
        }
        return .preparedAction(.init(source: doc, result: updated, title: actionTitle))
      }
      statusText = "Executed compiled Axon '\(prog.algorithmName)' natively (0 AI calls)."
      store.status = "Axon applied: \(prog.algorithmName)"
    } else {
      statusText = "Axon execution failed."
    }
    isRunning = false
  }

  private func renderAxonPreviewImage(
    program: AxonProgram,
    strength: Double,
    storeProvider: () -> EditorStore?
  ) -> NSImage? {
    let sourceSurface: Surface
    if let store = storeProvider() {
      if let layer = store.activeLayer, case .raster(let s) = layer.content {
        sourceSurface = s
      } else if let rendered = try? Renderer.composite(store.document) {
        sourceSurface = rendered
      } else {
        return nil
      }
    } else {
      return nil
    }
    guard let previewSurface = try? AxonVirtualMachine.renderPreview(
      program: program,
      on: sourceSurface,
      strengthOverride: strength,
      maxSide: 360
    ) else { return nil }
    return Self.surfaceToNSImage(previewSurface)
  }

  static func surfaceToNSImage(_ surface: Surface) -> NSImage? {
    let w = surface.width, h = surface.height
    guard w > 0, h > 0 else { return nil }
    var rgba = [UInt8](repeating: 255, count: w * h * 4)
    for y in 0..<h {
      let row = y * w * 4
      for x in 0..<w {
        let p = surface.pixel(x: x, y: y)
        let o = row + x * 4
        rgba[o] = UInt8(min(255, max(0, Int((p.r * 255.0).rounded()))))
        rgba[o + 1] = UInt8(min(255, max(0, Int((p.g * 255.0).rounded()))))
        rgba[o + 2] = UInt8(min(255, max(0, Int((p.b * 255.0).rounded()))))
        rgba[o + 3] = UInt8(min(255, max(0, Int((p.a * 255.0).rounded()))))
      }
    }
    let data = Data(rgba)
    guard let provider = CGDataProvider(data: data as CFData),
          let cg = CGImage(
            width: w,
            height: h,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: w * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
          )
    else { return nil }
    return NSImage(cgImage: cg, size: NSSize(width: w, height: h))
  }

  /// Optionally refines the typed/spoken workflow using the configured app AI Settings (`OpenRouterPreferences`).
  func refineWithCloudAI() async {
    let prompt = aiPromptText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !prompt.isEmpty, !isRefiningWithCloudAI else { return }
    guard let conn = OpenRouterPreferences.shared.textWorkflowConnection() else {
      applyAIPromptLive(prompt)
      statusText = "Built with Local AI Planner (configure AI Settings… for cloud LLM refinement)."
      return
    }
    isRefiningWithCloudAI = true
    statusText = "Refining workflow via \(conn.providerName) (\(conn.model))…"
    if let cloudPlan = await WorkflowCloudAIBuilder.refineWithConfiguredAI(prompt: prompt, connection: conn) {
      graph = cloudPlan.graph
      completedNodeIDs = []
      if let lastNonOutput = graph.nodes.last(where: { $0.kind.hasOutputPort }) {
        selectedNodeID = lastNonOutput.id
        selectedPort = FlowPortSelection(nodeID: lastNonOutput.id, isOutput: true)
      }
      statusText = "\(conn.providerName): \(cloudPlan.explanation)"
    } else {
      applyAIPromptLive(prompt)
      statusText = "Built with Local AI Planner (\(conn.providerName) returned non-JSON or timed out)."
    }
    isRefiningWithCloudAI = false
  }

  func resetToStarterGraph() {
    aiPromptText = ""
    let src = FlowNode(kind: .activeImage, x: 44, y: 140)
    graph = WorkflowFlowchartGraph(name: "My Action Flowchart", nodes: [src], edges: [])
    selectedPort = FlowPortSelection(nodeID: src.id, isOutput: true)
    selectedNodeID = src.id
    completedNodeIDs = []
    statusText = "Cleared workflow."
  }

  var currentSuggestions: [FlowPathSuggestion] {
    guard suggestionsEnabled, let port = selectedPort else { return [] }
    return FlowchartSuggester.topThree(for: port, in: graph)
  }

  func selectPort(_ port: FlowPortSelection) {
    // If user clicks a compatible opposite port while another port is selected, connect them directly!
    if let prev = selectedPort, prev.nodeID != port.nodeID, prev.isOutput != port.isOutput {
      let from = prev.isOutput ? prev.nodeID : port.nodeID
      let to = prev.isOutput ? port.nodeID : prev.nodeID
      if graph.connect(from: from, to: to) {
        statusText = "Connected flow wire."
        selectedPort = FlowPortSelection(nodeID: to, isOutput: true)
        selectedNodeID = to
        return
      }
    }
    selectedPort = port
    selectedNodeID = port.nodeID
  }

  func applySuggestion(_ suggestion: FlowPathSuggestion) {
    guard let anchor = selectedPort else { return }
    if let created = graph.applySuggestion(suggestion, to: anchor) {
      selectedNodeID = created.id
      if created.kind.hasOutputPort {
        selectedPort = FlowPortSelection(nodeID: created.id, isOutput: true)
      } else {
        selectedPort = nil
      }
      statusText = "Added \(created.title) (\(suggestion.confidencePct)% match)."
    }
  }

  func addStandaloneNode(_ kind: FlowNodeKind) {
    let offset = Double(graph.nodes.count) * 28.0
    let node = FlowNode(kind: kind, x: 60.0 + offset.truncatingRemainder(dividingBy: 420.0), y: 240.0 + Double((graph.nodes.count % 3) * 40))
    graph.addNode(node)
    selectedNodeID = node.id
    if node.kind.hasOutputPort {
      selectedPort = FlowPortSelection(nodeID: node.id, isOutput: true)
    }
    statusText = "Added \(node.title)."
  }

  func dismissWalkthroughPrompt() {
    PhotatoFlowchartPrefs.markWalkthroughSeen()
    showFirstTimePrompt = false
  }

  func startAnimatedWalkthrough(onRunFlow: @escaping @MainActor () async -> Void) {
    PhotatoFlowchartPrefs.markWalkthroughSeen()
    showFirstTimePrompt = false
    walkthroughTask?.cancel()
    isPlayingWalkthrough = true
    completedNodeIDs = []
    activeRunningNodeID = nil

    walkthroughTask = Task { @MainActor in
      let src = FlowNode(kind: .activeImage, title: "Active Image", x: 36, y: 110)
      graph = WorkflowFlowchartGraph(name: "Walkthrough: Studio Glow & Contrast", nodes: [src], edges: [])
      selectedNodeID = src.id
      selectedPort = FlowPortSelection(nodeID: src.id, isOutput: true)
      walkthroughCaption = "Step 1/6: Start with the Active Image source node."
      try? await Task.sleep(for: .milliseconds(900))
      if Task.isCancelled { return }

      let variable = FlowNode(
        kind: .variable,
        title: "Variable: contrast_boost",
        x: 36,
        y: 255,
        variableName: "contrast_boost",
        variableValue: 42.0
      )
      graph.addNode(variable)
      selectedNodeID = variable.id
      walkthroughCaption = "Step 2/6: Add a live Variable (contrast_boost = +42) to parameterize your action."
      try? await Task.sleep(for: .milliseconds(1050))
      if Task.isCancelled { return }

      selectedPort = FlowPortSelection(nodeID: src.id, isOutput: true)
      walkthroughCaption = "Step 3/6: Select Active Image output -> Smart Suggestions propose Soft Glow Blur (95%)."
      try? await Task.sleep(for: .milliseconds(950))
      if Task.isCancelled { return }

      let blur = FlowNode(kind: .gaussianBlur, title: "Soft Glow Blur", x: 255, y: 110, params: ["radius": 1.8])
      graph.addNode(blur)
      _ = graph.connect(from: src.id, to: blur.id)
      selectedNodeID = blur.id
      selectedPort = FlowPortSelection(nodeID: blur.id, isOutput: true)
      walkthroughCaption = "Step 4/6: Wire Gaussian Blur -> Brightness/Contrast and bind Variable: contrast_boost (+42)."
      try? await Task.sleep(for: .milliseconds(1050))
      if Task.isCancelled { return }

      let bc = FlowNode(kind: .brightnessContrast, title: "Brightness / Contrast", x: 475, y: 165, params: ["brightness": 16.0, "contrast": 42.0])
      graph.addNode(bc)
      _ = graph.connect(from: blur.id, to: bc.id)
      _ = graph.connect(from: variable.id, to: bc.id, bindParamKey: "contrast")
      selectedNodeID = bc.id
      selectedPort = FlowPortSelection(nodeID: bc.id, isOutput: true)
      try? await Task.sleep(for: .milliseconds(950))
      if Task.isCancelled { return }

      let sat = FlowNode(kind: .hueSaturation, title: "Vivid Color Grade", x: 695, y: 165, params: ["hue": 6.0, "saturation": 32.0, "lightness": 4.0])
      let commit = FlowNode(kind: .commitOutput, title: "Commit to Canvas", x: 915, y: 165)
      graph.addNode(sat)
      graph.addNode(commit)
      _ = graph.connect(from: bc.id, to: sat.id)
      _ = graph.connect(from: sat.id, to: commit.id)
      selectedNodeID = commit.id
      selectedPort = nil
      walkthroughCaption = "Step 5/6: Connect Vivid Color Grade -> Commit to Canvas."
      try? await Task.sleep(for: .milliseconds(950))
      if Task.isCancelled { return }

      walkthroughCaption = "Step 6/6: Running the complete workflow live on your canvas with Variable contrast_boost = +42!"
      await onRunFlow()
      isPlayingWalkthrough = false
    }
  }

  /// Executes the flowchart step-by-step, immediately rendering each step's pixel change onto the
  /// live document canvas and waiting for the rendered frame to display before starting the next step.
  func runGraphLive(on storeProvider: () -> EditorStore?) async {
    guard !isRunning else { return }
    guard let store = storeProvider() else {
      statusText = "Open a document (or click Play Walkthrough) to execute the workflow."
      return
    }
    guard let order = graph.topologicalOrder(), !order.isEmpty else {
      statusText = "Flowchart has no executable nodes or contains a cycle."
      return
    }

    let sourceSurface: Surface
    let targetLayerID: UUID?
    if let layer = store.activeLayer, case .raster(let s) = layer.content {
      sourceSurface = s
      targetLayerID = layer.id
    } else if let rendered = try? Renderer.composite(store.document) {
      sourceSurface = rendered
      targetLayerID = nil
    } else {
      statusText = "Open a document with visible artwork to run the flowchart."
      return
    }

    isRunning = true
    completedNodeIDs = []
    activeRunningNodeID = nil
    defer {
      store.localAIFilterPreviewDocument = nil
      activeRunningNodeID = nil
      isRunning = false
    }

    let currentGraph = graph
    let baseDoc = store.document
    var currentSurface = sourceSurface
    var executed: [UUID] = []
    var resolvedVars: [String: Double] = [:]

    do {
      for (idx, id) in order.enumerated() {
        guard let node = currentGraph.nodes.first(where: { $0.id == id }) else { continue }
        activeRunningNodeID = id
        let stepPrefix = "Step \(idx + 1)/\(order.count)"
        statusText = "\(stepPrefix): Running \(node.title)…"
        store.status = statusText

        let stepInput = currentSurface
        let varsSnapshot = resolvedVars
        let (nextSurface, didModifyPixels, nextVars) = try await Task.detached(priority: .userInitiated) {
          var v = varsSnapshot
          let (out, modified) = try FlowchartExecutor.executeNode(node, in: currentGraph, on: stepInput, resolvedVars: &v)
          return (out, modified, v)
        }.value

        currentSurface = nextSurface
        resolvedVars = nextVars
        executed.append(id)
        completedNodeIDs.insert(id)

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
          statusText = "\(stepPrefix): Applied \(node.title) (live on canvas)"
          store.status = statusText
          // Hold a crisp visual beat after the rendered frame lands on screen before starting the next step.
          try? await Task.sleep(for: .milliseconds(450))
        } else {
          statusText = "\(stepPrefix): \(node.title)"
          try? await Task.sleep(for: .milliseconds(180))
        }
      }

      activeRunningNodeID = nil
      let finalSurface = currentSurface
      let report = await Task.detached(priority: .userInitiated) {
        FlowchartExecutor.summarizeReport(
          source: sourceSurface,
          result: finalSurface,
          executed: executed,
          resolvedVars: resolvedVars
        )
      }.value

      store.localAIFilterPreviewDocument = nil
      let actionTitle = "Workflow Flowchart: \(currentGraph.name)"
      store.performGeometry(label: actionTitle) { doc in
        var updated = doc
        if let lid = targetLayerID, let idx = updated.layers.firstIndex(where: { $0.id == lid }) {
          updated.layers[idx].content = .raster(finalSurface)
        } else {
          let stamped = Layer(name: "Flowchart Output", content: .raster(finalSurface))
          updated.layers.append(stamped)
          updated.activeLayerID = stamped.id
        }
        return .preparedAction(.init(source: doc, result: updated, title: actionTitle))
      }
      statusText = report.summary
      store.status = "Flowchart applied: \(report.summary)"
    } catch {
      store.localAIFilterPreviewDocument = nil
      store.render(startWorkerImmediately: true)
      statusText = "Flowchart error: \(error.localizedDescription)"
    }
  }
}

struct WorkflowFlowchartStudioView: View {
  @Bindable var controller: WorkflowFlowchartController
  let resolveStore: () -> EditorStore?
  let ensureDemoDocument: () -> Void
  let openAISettings: () -> Void
  let openScriptStudio: () -> Void
  let openLookDNA: () -> Void
  let onClose: () -> Void

  private let nodeWidth: CGFloat = 178
  private let nodeHeight: CGFloat = 78

  var body: some View {
    VStack(spacing: 0) {
      toolbar
      Divider().overlay(Color.white.opacity(0.10))

      if controller.aiBuilderEnabled {
        aiWorkflowBuilderBar
        Divider().overlay(Color.white.opacity(0.10))
      }

      if controller.showFirstTimePrompt {
        firstTimeWalkthroughBanner
      }

      if let caption = controller.walkthroughCaption {
        HStack(spacing: 10) {
          Image(systemName: "play.circle.fill")
            .foregroundStyle(Color(red: 0.22, green: 0.68, blue: 1.0))
          Text(caption)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
          Spacer()
          if !controller.isPlayingWalkthrough {
            Button("Hide") { controller.walkthroughCaption = nil }
              .buttonStyle(.bordered)
              .controlSize(.mini)
          }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(red: 0.11, green: 0.20, blue: 0.34))
      }

      HStack(spacing: 0) {
        graphCanvas
        Divider().overlay(Color.white.opacity(0.10))
        inspectorSidebar
      }

      Divider().overlay(Color.white.opacity(0.10))
      HStack {
        Image(systemName: controller.isRunning ? "bolt.fill" : "checkmark.circle.fill")
          .foregroundStyle(controller.isRunning ? Color.yellow : Color(red: 0.24, green: 0.80, blue: 0.48))
        Text(controller.statusText)
          .font(.system(size: 11.5))
          .foregroundStyle(Color(white: 0.82))
          .lineLimit(1)
        Spacer()
        Text("\(controller.graph.nodes.count) nodes · \(controller.graph.edges.count) wires")
          .font(.system(size: 11, design: .monospaced))
          .foregroundStyle(Color(white: 0.58))
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 8)
      .background(Color(red: 0.08, green: 0.10, blue: 0.14))
    }
    .frame(minWidth: 1040, minHeight: 620)
    .background(Color(red: 0.09, green: 0.11, blue: 0.15))
    .preferredColorScheme(.dark)
  }

  private var toolbar: some View {
    HStack(spacing: 10) {
      Image(systemName: "point.3.connected.trianglepath.dotted")
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(Color(red: 0.25, green: 0.68, blue: 1.0))
      Text("Workflow Flowchart Builder")
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(.white)

      Menu("+ Add Node") {
        ForEach(FlowNodeKind.allCases, id: \.self) { kind in
          Button(kind.defaultTitle) { controller.addStandaloneNode(kind) }
        }
      }
      .menuStyle(.borderedButton)
      .controlSize(.small)

      Toggle("Smart Suggestions (Top 3)", isOn: $controller.suggestionsEnabled)
        .toggleStyle(.switch)
        .controlSize(.mini)
        .font(.system(size: 11.5, weight: .medium))

      Toggle("AI Builder", isOn: $controller.aiBuilderEnabled)
        .toggleStyle(.switch)
        .controlSize(.mini)
        .font(.system(size: 11.5, weight: .medium))

      Spacer()

      Button {
        ensureDemoDocument()
        controller.startAnimatedWalkthrough {
          await controller.runGraphLive(on: resolveStore)
        }
      } label: {
        Label("Animated Walkthrough", systemImage: "sparkles")
      }
      .buttonStyle(.bordered)
      .controlSize(.small)
      .disabled(controller.isPlayingWalkthrough || controller.isRunning)

      Button {
        openScriptStudio()
      } label: {
        Label("Script GUI…", systemImage: "play.square.stack")
      }
      .buttonStyle(.bordered)
      .controlSize(.small)

      Button {
        openLookDNA()
      } label: {
        Label("Look DNA…", systemImage: "sparkles.rectangle.stack")
      }
      .buttonStyle(.bordered)
      .controlSize(.small)

      Button {
        let jsx = controller.graph.toMacroRecorder().exportExtendScript(appName: "Photato")
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(jsx, forType: .string)
        controller.statusText = "Copied flowchart ExtendScript (.jsx) to clipboard."
      } label: {
        Label("Copy .jsx", systemImage: "doc.on.clipboard")
      }
      .buttonStyle(.bordered)
      .controlSize(.small)

      Button {
        if resolveStore() == nil { ensureDemoDocument() }
        Task { await controller.runGraphLive(on: resolveStore) }
      } label: {
        Label(controller.isRunning ? "Running…" : "Run Flow", systemImage: "play.fill")
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.small)
      .disabled(controller.isRunning)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .background(Color(red: 0.11, green: 0.13, blue: 0.18))
  }

  private var aiWorkflowBuilderBar: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 10) {
        Image(systemName: "wand.and.stars")
          .foregroundStyle(Color(red: 0.56, green: 0.78, blue: 1.0))
          .font(.system(size: 13.5, weight: .semibold))
        Text("AI Workflow Builder")
          .font(.system(size: 12, weight: .bold))
          .foregroundStyle(.white)

        TextField(
          "Describe a workflow or custom Axon style: e.g. 'Make this look like Van Gogh' or 'soft glow blur 2, vivid colors'",
          text: Binding(
            get: { controller.aiPromptText },
            set: { controller.applyAIPromptLive($0) }
          )
        )
        .textFieldStyle(.roundedBorder)
        .font(.system(size: 12))
        .onSubmit {
          if AxonSynthesizer.requiresAxon(for: controller.aiPromptText) {
            if resolveStore() == nil { ensureDemoDocument() }
            Task { await controller.createAxonFromPrompt(storeProvider: resolveStore) }
          } else {
            Task { await controller.refineWithCloudAI() }
          }
        }

        // Axon Compiled Algorithm Creator (derives code once, shows live Preview, never stores prompt!)
        Button {
          if resolveStore() == nil { ensureDemoDocument() }
          Task { await controller.createAxonFromPrompt(storeProvider: resolveStore) }
        } label: {
          Label(
            controller.isCreatingAxon ? "Compiling Axon…" : "Create Axon",
            systemImage: "cpu.fill"
          )
        }
        .buttonStyle(.borderedProminent)
        .tint(
          AxonSynthesizer.requiresAxon(for: controller.aiPromptText)
            ? Color(red: 0.78, green: 0.24, blue: 0.90)
            : Color(red: 0.44, green: 0.26, blue: 0.62)
        )
        .controlSize(.small)
        .disabled(controller.aiPromptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || controller.isCreatingAxon)
        .help("Derive a compiled algorithmic Axon step once via AI, inspect its live Preview & kernel code, and add it to the workflow.")

        // Voice Microphone Button (STRICT lazy permissions: requests mic/speech ONLY when clicked!)
        Button {
          controller.voiceDictator.toggleListening(
            onTranscript: { spoken in
              controller.applyAIPromptLive(spoken)
            },
            onCommand: { cmd in
              switch cmd {
              case .runFlow:
                if resolveStore() == nil { ensureDemoDocument() }
                Task { await controller.runGraphLive(on: resolveStore) }
              case .clearFlow:
                controller.resetToStarterGraph()
              case .exportScript:
                let jsx = controller.graph.toMacroRecorder().exportExtendScript(appName: "Photato")
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(jsx, forType: .string)
                controller.statusText = "Voice exported ExtendScript (.jsx) to clipboard."
              case .stopListening:
                break
              }
            }
          )
        } label: {
          Label(
            controller.voiceDictator.isListening ? "Listening…" : "Voice",
            systemImage: controller.voiceDictator.isListening ? "mic.fill" : "mic"
          )
        }
        .buttonStyle(.borderedProminent)
        .tint(controller.voiceDictator.isListening ? .red : Color(red: 0.22, green: 0.45, blue: 0.78))
        .controlSize(.small)
        .help("Click to dictate or control workflows by voice (microphone permission is requested only when clicked).")

        Button {
          Task { await controller.refineWithCloudAI() }
        } label: {
          Label(controller.isRefiningWithCloudAI ? "Refining…" : "Refine AI", systemImage: "sparkles")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .disabled(controller.aiPromptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || controller.isRefiningWithCloudAI)
        .help("Optionally refine this workflow using your configured AI provider from Application Settings.")

        Button("AI Settings…") {
          openAISettings()
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
      }

      if let voiceStatus = controller.voiceDictator.statusMessage {
        HStack(spacing: 6) {
          Circle()
            .fill(controller.voiceDictator.isListening ? Color.red : Color.orange)
            .frame(width: 7, height: 7)
          Text(voiceStatus)
            .font(.system(size: 10.5))
            .foregroundStyle(Color(white: 0.82))
        }
      }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 9)
    .background(Color(red: 0.11, green: 0.145, blue: 0.22))
  }

  private var firstTimeWalkthroughBanner: some View {
    HStack(spacing: 12) {
      Image(systemName: "wand.and.stars")
        .font(.system(size: 16))
        .foregroundStyle(Color(red: 0.30, green: 0.74, blue: 1.0))
      VStack(alignment: .leading, spacing: 2) {
        Text("First time in Workflow Flowchart?")
          .font(.system(size: 12.5, weight: .bold))
          .foregroundStyle(.white)
        Text("Play a quick animated walkthrough that wires a live Variable, shows Top-3 Smart Path Suggestions, and runs a tangible image transformation on your canvas.")
          .font(.system(size: 11.5))
          .foregroundStyle(Color(white: 0.80))
      }
      Spacer()
      Button("Play Animated Walkthrough") {
        ensureDemoDocument()
        controller.startAnimatedWalkthrough {
          await controller.runGraphLive(on: resolveStore)
        }
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.small)
      Button("Skip") {
        controller.dismissWalkthroughPrompt()
      }
      .buttonStyle(.bordered)
      .controlSize(.small)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .background(Color(red: 0.12, green: 0.18, blue: 0.28))
  }

  private var graphCanvas: some View {
    ScrollView([.horizontal, .vertical]) {
      ZStack(alignment: .topLeading) {
        // Subtle studio dot grid
        Canvas { ctx, size in
          let step: CGFloat = 24
          for x in stride(from: step, to: size.width, by: step) {
            for y in stride(from: step, to: size.height, by: step) {
              ctx.fill(Path(ellipseIn: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6)), with: .color(.white.opacity(0.08)))
            }
          }
          // Cubic Bezier wires with directional arrows
          for edge in controller.graph.edges {
            guard let src = controller.graph.nodes.first(where: { $0.id == edge.fromNodeID }),
                  let dst = controller.graph.nodes.first(where: { $0.id == edge.toNodeID })
            else { continue }
            let start = CGPoint(x: src.x + nodeWidth, y: src.y + nodeHeight * 0.5)
            let end = CGPoint(x: dst.x, y: dst.y + nodeHeight * 0.5)
            let dx = max(48, abs(end.x - start.x) * 0.5)
            var path = Path()
            path.move(to: start)
            path.addCurve(
              to: end,
              control1: CGPoint(x: start.x + dx, y: start.y),
              control2: CGPoint(x: end.x - dx, y: end.y)
            )
            let isVar = src.kind == .variable
            let wireColor = isVar
              ? Color(red: 0.96, green: 0.72, blue: 0.22)
              : (controller.completedNodeIDs.contains(dst.id)
                ? Color(red: 0.24, green: 0.84, blue: 0.52)
                : Color(red: 0.30, green: 0.66, blue: 1.0))
            ctx.stroke(path, with: .color(wireColor.opacity(0.92)), style: StrokeStyle(lineWidth: 2.5, dash: isVar ? [6, 4] : []))
          }
        }
        .frame(width: 1180, height: 520)

        ForEach(controller.graph.nodes) { node in
          nodeCard(node)
            .position(x: node.x + nodeWidth * 0.5, y: node.y + nodeHeight * 0.5)
        }
      }
      .frame(width: 1180, height: 520)
    }
    .background(Color(red: 0.075, green: 0.090, blue: 0.125))
  }

  private func nodeCard(_ node: FlowNode) -> some View {
    let isSelected = controller.selectedNodeID == node.id
    let isRunningNow = controller.activeRunningNodeID == node.id
    let isDone = controller.completedNodeIDs.contains(node.id)
    let accent = categoryColor(node.kind.category)

    return ZStack {
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 6) {
          Text(node.kind.category.rawValue.uppercased())
            .font(.system(size: 8.5, weight: .bold))
            .foregroundStyle(accent)
          Spacer()
          if isRunningNow {
            ProgressView().controlSize(.mini)
          } else if isDone {
            Image(systemName: "checkmark.circle.fill")
              .font(.system(size: 11))
              .foregroundStyle(Color(red: 0.24, green: 0.84, blue: 0.52))
          }
        }
        Text(node.title)
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(.white)
          .lineLimit(1)
        Text(nodeSummary(node))
          .font(.system(size: 10, design: .monospaced))
          .foregroundStyle(Color(white: 0.72))
          .lineLimit(1)
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
      .frame(width: nodeWidth, height: nodeHeight)
      .background(Color(red: 0.13, green: 0.155, blue: 0.21), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 10, style: .continuous)
          .stroke(
            isRunningNow ? Color.yellow : (isSelected ? accent : Color.white.opacity(0.14)),
            lineWidth: isSelected || isRunningNow ? 2.0 : 1.0
          )
      )
      .onTapGesture {
        controller.selectedNodeID = node.id
        if node.kind.hasOutputPort {
          controller.selectedPort = FlowPortSelection(nodeID: node.id, isOutput: true)
        } else if node.kind.hasInputPort {
          controller.selectedPort = FlowPortSelection(nodeID: node.id, isOutput: false)
        }
        if node.kind == .axon {
          controller.refreshSelectedAxonPreview(storeProvider: resolveStore)
        }
      }
      .gesture(
        DragGesture()
          .onChanged { value in
            if let idx = controller.graph.nodes.firstIndex(where: { $0.id == node.id }) {
              controller.graph.nodes[idx].x = max(12, min(980, value.location.x - nodeWidth * 0.5))
              controller.graph.nodes[idx].y = max(12, min(420, value.location.y - nodeHeight * 0.5))
            }
          }
      )

      // Left Input Port
      if node.kind.hasInputPort {
        let active = controller.selectedPort == FlowPortSelection(nodeID: node.id, isOutput: false)
        Circle()
          .fill(active ? Color.white : accent)
          .frame(width: 13, height: 13)
          .overlay(Circle().stroke(Color.black.opacity(0.75), lineWidth: 1.5))
          .offset(x: -nodeWidth * 0.5)
          .onTapGesture {
            controller.selectPort(FlowPortSelection(nodeID: node.id, isOutput: false))
          }
      }

      // Right Output Port
      if node.kind.hasOutputPort {
        let active = controller.selectedPort == FlowPortSelection(nodeID: node.id, isOutput: true)
        Circle()
          .fill(active ? Color.white : accent)
          .frame(width: 13, height: 13)
          .overlay(Circle().stroke(Color.black.opacity(0.75), lineWidth: 1.5))
          .offset(x: nodeWidth * 0.5)
          .onTapGesture {
            controller.selectPort(FlowPortSelection(nodeID: node.id, isOutput: true))
          }
      }
    }
  }

  private var inspectorSidebar: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        if let pending = controller.pendingAxon {
          axonPreviewCard(
            title: "AXON COMPILED STEP (PREVIEW)",
            program: pending,
            previewImage: controller.pendingAxonPreview,
            isPending: true,
            strengthBinding: nil
          )
          Divider().overlay(Color.white.opacity(0.10))
        }

        if controller.suggestionsEnabled {
          VStack(alignment: .leading, spacing: 8) {
            HStack {
              Image(systemName: "sparkles")
                .foregroundStyle(Color(red: 0.30, green: 0.72, blue: 1.0))
              Text("SMART PATH SUGGESTIONS")
                .font(.system(size: 10.5, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(Color(white: 0.85))
            }
            if controller.currentSuggestions.isEmpty {
              Text("Click any Output (right) or Input (left) node port to get 3 intelligent next-step recommendations.")
                .font(.system(size: 11))
                .foregroundStyle(Color(white: 0.60))
            } else {
              ForEach(controller.currentSuggestions) { suggestion in
                Button {
                  controller.applySuggestion(suggestion)
                } label: {
                  VStack(alignment: .leading, spacing: 3) {
                    HStack {
                      Text(suggestion.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                      Spacer()
                      Text("\(suggestion.confidencePct)%")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(red: 0.30, green: 0.78, blue: 1.0))
                    }
                    Text(suggestion.reason)
                      .font(.system(size: 10.5))
                      .foregroundStyle(Color(white: 0.70))
                      .multilineTextAlignment(.leading)
                  }
                  .padding(9)
                  .frame(maxWidth: .infinity, alignment: .leading)
                  .background(Color(red: 0.14, green: 0.17, blue: 0.24), in: RoundedRectangle(cornerRadius: 8))
                  .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.10), lineWidth: 1))
                }
                .buttonStyle(.plain)
              }
            }
          }
        } else {
          Text("Smart Suggestions are toggled off. Re-enable anytime in the top bar.")
            .font(.system(size: 11))
            .foregroundStyle(Color(white: 0.56))
        }

        Divider().overlay(Color.white.opacity(0.10))

        if let selID = controller.selectedNodeID,
           let idx = controller.graph.nodes.firstIndex(where: { $0.id == selID }) {
          let node = controller.graph.nodes[idx]
          VStack(alignment: .leading, spacing: 8) {
            Text("SELECTED NODE")
              .font(.system(size: 10.5, weight: .bold))
              .tracking(0.6)
              .foregroundStyle(Color(white: 0.75))
            Text(node.title)
              .font(.system(size: 13, weight: .bold))
              .foregroundStyle(.white)

            if node.kind == .axon, let prog = node.axonProgram {
              axonPreviewCard(
                title: "COMPILED AXON NODE",
                program: prog,
                previewImage: controller.selectedAxonPreview,
                isPending: false,
                strengthBinding: Binding(
                  get: {
                    controller.graph.nodes.first(where: { $0.id == selID })?.params["strength"] ?? 1.0
                  },
                  set: { newVal in
                    if let i = controller.graph.nodes.firstIndex(where: { $0.id == selID }) {
                      controller.graph.nodes[i].params["strength"] = newVal
                      controller.refreshSelectedAxonPreview(storeProvider: resolveStore)
                    }
                  }
                )
              )
            } else if node.kind == .variable {
              TextField("Variable Name", text: Binding(
                get: { controller.graph.nodes.first(where: { $0.id == selID })?.variableName ?? "var_1" },
                set: { newName in
                  if let i = controller.graph.nodes.firstIndex(where: { $0.id == selID }) {
                    controller.graph.nodes[i].variableName = newName
                    controller.graph.nodes[i].title = "Variable: \(newName)"
                  }
                }
              ))
              .textFieldStyle(.roundedBorder)
              HStack {
                Text("Value:")
                  .font(.system(size: 11))
                Slider(value: Binding(
                  get: { controller.graph.nodes.first(where: { $0.id == selID })?.variableValue ?? 38.0 },
                  set: { newVal in
                    if let i = controller.graph.nodes.firstIndex(where: { $0.id == selID }) {
                      controller.graph.nodes[i].variableValue = newVal
                    }
                  }
                ), in: -100...100)
                Text(String(format: "%.0f", controller.graph.nodes.first(where: { $0.id == selID })?.variableValue ?? 38.0))
                  .font(.system(size: 11, design: .monospaced))
                  .frame(width: 34, alignment: .trailing)
              }
            } else {
              ForEach(node.params.keys.sorted(), id: \.self) { key in
                HStack {
                  Text(key)
                    .font(.system(size: 11))
                    .foregroundStyle(Color(white: 0.78))
                  Spacer()
                  Slider(value: Binding(
                    get: { controller.graph.nodes.first(where: { $0.id == selID })?.params[key] ?? 0 },
                    set: { newVal in
                      if let i = controller.graph.nodes.firstIndex(where: { $0.id == selID }) {
                        controller.graph.nodes[i].params[key] = newVal
                      }
                    }
                  ), in: key == "radius" ? 0.5...20 : (key == "gamma" ? 0.2...3.0 : -100...255))
                  .frame(width: 110)
                  Text(String(format: "%.1f", controller.graph.nodes.first(where: { $0.id == selID })?.params[key] ?? 0))
                    .font(.system(size: 10.5, design: .monospaced))
                    .frame(width: 40, alignment: .trailing)
                }
              }
            }

            if node.kind != .activeImage {
              Button("Remove Node", role: .destructive) {
                controller.graph.removeNode(selID)
                controller.selectedNodeID = nil
                controller.selectedPort = nil
              }
              .controlSize(.small)
              .padding(.top, 4)
            }
          }
        }
      }
      .padding(14)
    }
    .frame(width: 325)
    .background(Color(red: 0.10, green: 0.12, blue: 0.165))
  }

  private func axonPreviewCard(
    title: String,
    program: AxonProgram,
    previewImage: NSImage?,
    isPending: Bool,
    strengthBinding: Binding<Double>?
  ) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        Image(systemName: "cpu.fill")
          .foregroundStyle(Color(red: 0.88, green: 0.36, blue: 0.98))
        Text(title)
          .font(.system(size: 10.5, weight: .bold))
          .tracking(0.6)
          .foregroundStyle(Color(red: 0.94, green: 0.72, blue: 1.0))
      }

      Text(program.algorithmName)
        .font(.system(size: 12.5, weight: .bold))
        .foregroundStyle(.white)
        .lineLimit(1)

      Text("Compiled once by \(program.compiledBy) · #\(program.algorithmHash.prefix(8)) · 0 AI calls on run")
        .font(.system(size: 9.5, design: .monospaced))
        .foregroundStyle(Color(white: 0.68))

      if let img = previewImage {
        Image(nsImage: img)
          .resizable()
          .aspectRatio(contentMode: .fit)
          .frame(maxWidth: .infinity, maxHeight: 205)
          .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
          .clipShape(RoundedRectangle(cornerRadius: 8))
          .overlay(
            RoundedRectangle(cornerRadius: 8)
              .stroke(Color(red: 0.84, green: 0.34, blue: 0.96).opacity(0.65), lineWidth: 1.5)
          )
      } else {
        Text("Open an image to see the live Axon Preview.")
          .font(.system(size: 10.5))
          .foregroundStyle(Color(white: 0.58))
      }

      if let strengthBinding {
        HStack {
          Text("Strength")
            .font(.system(size: 11))
            .foregroundStyle(Color(white: 0.78))
          Slider(value: strengthBinding, in: 0.0...1.0)
          Text(String(format: "%.0f%%", strengthBinding.wrappedValue * 100))
            .font(.system(size: 10.5, design: .monospaced))
            .frame(width: 38, alignment: .trailing)
        }
      }

      VStack(alignment: .leading, spacing: 3) {
        Text("COMPILED ALGORITHM (NO PROMPT STORED)")
          .font(.system(size: 9, weight: .bold))
          .foregroundStyle(Color(white: 0.60))
        ScrollView {
          Text(program.algorithmSource)
            .font(.system(size: 9.5, design: .monospaced))
            .foregroundStyle(Color(red: 0.76, green: 0.92, blue: 1.0))
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
        }
        .frame(height: 92)
        .padding(7)
        .background(Color(red: 0.06, green: 0.075, blue: 0.11), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.10), lineWidth: 1))
      }

      if isPending {
        HStack(spacing: 8) {
          Button {
            controller.addPendingAxonToWorkflow()
          } label: {
            Label("Add to Workflow", systemImage: "plus.circle.fill")
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.borderedProminent)
          .tint(Color(red: 0.78, green: 0.24, blue: 0.90))
          .controlSize(.small)

          Button("Dismiss") {
            controller.dismissPendingAxon()
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
        }
      } else {
        Button {
          if resolveStore() == nil { ensureDemoDocument() }
          Task { await controller.runSelectedAxonLive(on: resolveStore) }
        } label: {
          Label("Run This Axon Only", systemImage: "play.circle.fill")
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .disabled(controller.isRunning)
      }
    }
    .padding(10)
    .background(Color(red: 0.145, green: 0.125, blue: 0.21), in: RoundedRectangle(cornerRadius: 10))
    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(red: 0.84, green: 0.34, blue: 0.96).opacity(0.42), lineWidth: 1))
  }

  private func categoryColor(_ cat: FlowNodeCategory) -> Color {
    switch cat {
    case .source: return Color(red: 0.24, green: 0.76, blue: 0.98)
    case .variable: return Color(red: 0.96, green: 0.72, blue: 0.22)
    case .adjust: return Color(red: 0.62, green: 0.48, blue: 0.98)
    case .filter: return Color(red: 0.22, green: 0.80, blue: 0.68)
    case .layerAI: return Color(red: 0.96, green: 0.44, blue: 0.58)
    case .axon: return Color(red: 0.88, green: 0.34, blue: 0.98)
    case .output: return Color(red: 0.28, green: 0.84, blue: 0.46)
    }
  }

  private func nodeSummary(_ node: FlowNode) -> String {
    if node.kind == .axon, let prog = node.axonProgram {
      return "\(prog.ops.count) ops · #\(prog.algorithmHash.prefix(6))"
    }
    if node.kind == .variable {
      return "\(node.variableName ?? "var") = \(String(format: "%.1f", node.variableValue ?? 0))"
    }
    let resolved = controller.graph.resolvedParameters(for: node.id)
    if resolved.isEmpty { return node.kind.category.rawValue }
    return resolved.keys.sorted().prefix(2).map { "\($0): \(String(format: "%.1f", resolved[$0] ?? 0))" }.joined(separator: " · ")
  }
}

@MainActor extension AppDelegate {
  @objc func showWorkflowFlowchart() {
    if let existing = workflowFlowchartWindow, existing.isVisible {
      existing.makeKeyAndOrderFront(nil)
      return
    }
    let ctrl = workflowFlowchartController ?? WorkflowFlowchartController()
    workflowFlowchartController = ctrl
    let view = WorkflowFlowchartStudioView(
      controller: ctrl,
      resolveStore: { [weak self] in
        guard let self else { return nil }
        return self.store ?? (self.controller.documents.first as? CraftNSDocument)?.store
      },
      ensureDemoDocument: { [weak self] in
        guard let self else { return }
        if self.controller.documents.isEmpty {
          try? self.controller.showDemo()
        }
        // Keep the document window and Flowchart Builder side-by-side so the live pixel
        // transformation is clearly visible while the Animated Walkthrough runs!
        if let flowWin = self.workflowFlowchartWindow,
           let screen = flowWin.screen ?? NSScreen.main {
          let vf = screen.visibleFrame
          let docWin = (self.controller.currentDocument as? CraftNSDocument)?.windowControllers.first?.window
            ?? (self.controller.documents.first as? CraftNSDocument)?.windowControllers.first?.window
          if let docWin {
            let dw = min(docWin.frame.width, max(680, vf.width * 0.42))
            let dh = min(docWin.frame.height, vf.height - 60)
            let dx = vf.minX + 36
            let dy = vf.midY - dh * 0.5
            docWin.setFrame(NSRect(x: dx, y: dy, width: dw, height: dh), display: true)
            let fx = min(vf.maxX - flowWin.frame.width - 24, dx + dw + 18)
            let fy = vf.midY - flowWin.frame.height * 0.5
            flowWin.setFrameOrigin(NSPoint(x: max(vf.minX + 24, fx), y: max(vf.minY + 24, fy)))
          }
          flowWin.makeKeyAndOrderFront(nil)
        }
      },
      openAISettings: { [weak self] in self?.showOpenRouterSettings() },
      openScriptStudio: { [weak self] in self?.showScriptActionStudio() },
      openLookDNA: { [weak self] in self?.showLookDNAStudio() },
      onClose: { [weak self] in self?.workflowFlowchartWindow?.close() }
    )
    let host = NSHostingController(rootView: view)
    let win = PhotatoWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1180, height: 700),
      styleMask: [.titled, .closable, .resizable, .miniaturizable],
      backing: .buffered,
      defer: false
    )
    win.title = "Workflow Flowchart Builder"
    win.contentViewController = host
    win.setContentSize(NSSize(width: 1180, height: 700))
    win.center()
    win.isReleasedWhenClosed = false
    workflowFlowchartWindow = win
    win.makeKeyAndOrderFront(nil)
  }
}
