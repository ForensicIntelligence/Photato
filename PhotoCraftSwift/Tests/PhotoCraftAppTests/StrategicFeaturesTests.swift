import AppKit
import Foundation
import PhotoCraftCore
import Testing
@testable import PhotoCraft

@Suite("Roadmap Section 3 & 4 Strategic Features")
struct StrategicFeaturesTests {
  @Test("What's New defaults to auto-show on new build and honors don't-show-again")
  func whatsNewDefaultAndSuppression() {
    let suiteName = "photato.test.whatsnew.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    #expect(defaults.bool(forKey: PhotatoWhatsNew.suppressKey) == false)
    #expect(PhotatoWhatsNew.shouldShowAutomatically(defaults: defaults) == true)

    PhotatoWhatsNew.markSeen(defaults: defaults)
    #expect(PhotatoWhatsNew.shouldShowAutomatically(defaults: defaults) == false)

    // Simulating an update to a newer build re-triggers What's New when not suppressed
    defaults.set("1.0.0-1107", forKey: PhotatoWhatsNew.lastSeenBuildKey)
    #expect(PhotatoWhatsNew.shouldShowAutomatically(defaults: defaults) == true)

    // Checking "Don't show this again" suppresses future auto-presentation
    PhotatoWhatsNew.setSuppressed(true, defaults: defaults)
    #expect(PhotatoWhatsNew.shouldShowAutomatically(defaults: defaults) == false)
  }

  @Test("Diagnostics bundle reports system metadata with zero pixel data")
  @MainActor func diagnosticsBundleHasNoPixels() {
    let bundle = PhotatoDiagnostics.buildBundle(store: nil)
    #expect(bundle.contains("Zero Pixel Data"))
    #expect(bundle.contains("Metal GPU:"))
  }

  @Test("WorkflowMacroRecorder exports valid ExtendScript, Python, and curl scripts")
  func workflowMacroExportAllFormats() {
    var rec = WorkflowMacroRecorder()
    rec.record(command: "filter.gaussian_blur", label: "Gaussian Blur", params: ["radius": "3.5"])
    rec.record(command: "adj.levels", label: "Levels", params: ["black": "10", "gamma": "1.1", "white": "245"])

    let jsx = rec.exportExtendScript(appName: "Photato")
    #expect(jsx.contains("applyGaussianBlur(3.5)"))
    #expect(jsx.contains("adjustLevels(10, 245, 1.1, 0, 255)"))

    let py = rec.exportPython()
    #expect(py.contains("requests.post"))
    #expect(py.contains("filter.gaussian_blur"))

    let sh = rec.exportCurl()
    #expect(sh.contains("curl -fsS -X POST"))
    #expect(sh.contains("adj.levels"))
  }

  @Test("Non-destructive RAW and AI Mask Smart Layer recipes preserve source surface")
  func rawAndAiSmartLayersNonDestructive() throws {
    let src = try Surface(width: 8, height: 8, depth: .u8, fill: Pixel(0.4, 0.4, 0.4, 1.0))
    let brighter = try SmartLayerRecipeEngine.developRaw(
      source: src,
      params: RawSmartParameters(exposure: 1.0, contrast: 10.0)
    )
    #expect(brighter.pixel(x: 4, y: 4).r > src.pixel(x: 4, y: 4).r)
    #expect(abs(src.pixel(x: 4, y: 4).r - 0.4) < 0.01)

    let rawMask = try Surface(width: 8, height: 8, depth: .u8, fill: Pixel(0.75, 0.75, 0.75, 1.0))
    let normalMask = try SmartLayerRecipeEngine.refineAiMask(
      rawMask: rawMask,
      params: AiMaskSmartParameters(modelKind: "BiRefNet", threshold: 0.5, invert: false)
    )
    let invertedMask = try SmartLayerRecipeEngine.refineAiMask(
      rawMask: rawMask,
      params: AiMaskSmartParameters(modelKind: "BiRefNet", threshold: 0.5, invert: true)
    )
    #expect(normalMask.pixel(x: 2, y: 2).r > 0.9)
    #expect(invertedMask.pixel(x: 2, y: 2).r < 0.1)
  }

  @Test("Portable .photato-kit round-trips cross-app JSON payloads from Russet")
  func photatoKitCrossAppRoundTrip() throws {
    let russetJSON = """
    {
      "format": "photato-kit",
      "version": 1,
      "sourceApp": "Russet",
      "sourceVersion": "1.0.1",
      "exportedAt": "2027-01-01T00:00:00Z",
      "workspace": { "openAsTabs": false, "dockWidth": 310.0, "showRulers": true, "theme": "spectrum-dark" },
      "shortcuts": { "tool.move": "V", "tool.crop": "C" },
      "brushes": [{ "name": "Ink Pen", "size": 18.0, "hardness": 0.95, "opacity": 1.0, "flow": 0.9 }],
      "actions": [],
      "luts": [{ "name": "Kodak 2383", "path": "/luts/kodak2383.cube" }]
    }
    """.data(using: .utf8)!
    let decoded = try PhotatoKitPackage.decodeJSON(russetJSON)
    #expect(decoded.sourceApp == "Russet")
    #expect(decoded.workspace.openAsTabs == false)
    #expect(decoded.brushes.first?.name == "Ink Pen")

    let reencoded = try decoded.encodeJSON()
    let again = try PhotatoKitPackage.decodeJSON(reencoded)
    #expect(again == decoded)
  }

  @Test("Workflow Flowchart suggests Top-3 forward and backward paths and honors toggle-off")
  @MainActor func workflowFlowchartSuggestionsAndPrefs() {
    let suiteName = "photato.test.flowchart.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    #expect(PhotatoFlowchartPrefs.suggestionsEnabled(defaults: defaults) == true)
    #expect(PhotatoFlowchartPrefs.shouldOfferWalkthrough(defaults: defaults) == true)

    PhotatoFlowchartPrefs.setSuggestionsEnabled(false, defaults: defaults)
    PhotatoFlowchartPrefs.markWalkthroughSeen(defaults: defaults)
    #expect(PhotatoFlowchartPrefs.suggestionsEnabled(defaults: defaults) == false)
    #expect(PhotatoFlowchartPrefs.shouldOfferWalkthrough(defaults: defaults) == false)

    let src = FlowNode(kind: .activeImage, x: 40, y: 120)
    let bc = FlowNode(kind: .brightnessContrast, x: 260, y: 120)
    var graph = WorkflowFlowchartGraph(name: "Test Flow", nodes: [src, bc], edges: [])

    let forward = FlowchartSuggester.topThree(
      for: FlowPortSelection(nodeID: src.id, isOutput: true), in: graph)
    #expect(forward.count == 3)
    #expect(forward[0].confidencePct >= forward[1].confidencePct)

    let backward = FlowchartSuggester.topThree(
      for: FlowPortSelection(nodeID: bc.id, isOutput: false), in: graph)
    #expect(backward.count == 3)
    #expect(backward.contains { $0.kind == .variable })

    let added = graph.applySuggestion(forward[0], to: FlowPortSelection(nodeID: src.id, isOutput: true))
    #expect(added != nil)
    #expect(graph.edges.count == 1)
  }

  @Test("Workflow Flowchart walkthrough binds live Variable, transforms pixels, and exports JSX")
  func workflowFlowchartWalkthroughExecutionAndExport() throws {
    let graph = WorkflowFlowchartGraph.walkthroughCompleteGraph()
    let variableNode = graph.nodes.first { $0.kind == .variable }
    let bcNode = graph.nodes.first { $0.kind == .brightnessContrast }
    #expect(variableNode?.variableName == "contrast_boost")
    #expect(variableNode?.variableValue == 42.0)

    let resolved = graph.resolvedParameters(for: bcNode!.id)
    #expect(resolved["contrast"] == 42.0)

    // Create a colorful mid-tone gradient surface to verify real, tangible pixel change
    var src = try Surface(width: 24, height: 24, depth: .u8, fill: Pixel(0.35, 0.55, 0.72, 1.0))
    for y in 0..<24 {
      for x in 0..<24 {
        src.setPixel(
          x: x, y: y,
          Pixel(Float(x) / 24.0, Float(y) / 24.0, 0.5, 1.0)
        )
      }
    }

    let (result, report) = try FlowchartExecutor.execute(graph: graph, on: src)
    #expect(report.executedNodeIDs.count >= 4)
    #expect(report.resolvedVariables["contrast_boost"] == 42.0)
    #expect(report.changedPixels > 100)
    #expect(report.meanAbsDelta > 0.02)
    #expect(result.width == src.width && result.height == src.height)

    let jsx = graph.toMacroRecorder().exportExtendScript(appName: "Photato")
    #expect(jsx.contains("Photato"))
    #expect(jsx.contains("adjustBrightnessContrast"))
  }

  @Test("AI Workflow Builder builds live DAGs from text, binds variables, parses cloud JSON, and honors toggle-off + lazy mic")
  @MainActor func aiWorkflowBuilderLivePlanningAndLazyMic() {
    let suiteName = "photato.test.aibuilder.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    #expect(PhotatoFlowchartPrefs.aiBuilderEnabled(defaults: defaults) == true)
    PhotatoFlowchartPrefs.setAIBuilderEnabled(false, defaults: defaults)
    #expect(PhotatoFlowchartPrefs.aiBuilderEnabled(defaults: defaults) == false)

    // Lazy mic invariant: initializing dictator never starts listening or prompts mic permissions
    let dictator = WorkflowVoiceDictator()
    #expect(dictator.isListening == false)
    #expect(dictator.statusMessage == nil)

    // Real-time text description builds nodes + golden variable wire + export script
    let plan = AIWorkflowPlanner.planLocal(
      from: "remove background, soft glow blur 2.5, variable contrast 48, vivid saturation, sharpen and export jsx"
    )
    #expect(plan.graph.nodes.contains { $0.kind == .removeBackground })
    #expect(plan.graph.nodes.contains { $0.kind == .gaussianBlur })
    #expect(plan.graph.nodes.contains { $0.kind == .variable })
    #expect(plan.graph.nodes.contains { $0.kind == .brightnessContrast })
    #expect(plan.graph.nodes.contains { $0.kind == .unsharpMask })
    #expect(plan.graph.nodes.contains { $0.kind == .exportScript })
    #expect(plan.graph.topologicalOrder() != nil)

    // Voice commands
    #expect(AIWorkflowPlanner.voiceCommand(from: "soft glow blur run workflow") == .runFlow)
    #expect(AIWorkflowPlanner.cleanVoicePrompt("soft glow blur run workflow") == "soft glow blur")
    #expect(AIWorkflowPlanner.voiceCommand(from: "clear workflow") == .clearFlow)
    #expect(AIWorkflowPlanner.voiceCommand(from: "stop listening") == .stopListening)

    // Cloud LLM structured JSON parser
    let json = """
    ```json
    {"name":"Portrait Glow","variables":[{"name":"glow_boost","value":36,"bindNodeIndex":1,"bindParam":"contrast"}],"steps":[{"kind":"gaussianBlur","title":"Soft Blur","params":{"radius":2.0}},{"kind":"brightnessContrast","title":"Punch","params":{"brightness":12,"contrast":36}}]}
    ```
    """
    let cloud = AIWorkflowPlanner.parseCloudJSON(json, fallbackPrompt: "portrait glow")
    #expect(cloud != nil)
    #expect(cloud?.usedCloudAI == true)
    #expect(cloud?.graph.nodes.contains { $0.kind == .variable && $0.variableName == "glow_boost" } == true)
  }

  @Test("Axon derives compiled algorithm once without storing prompt, supports multiple Axons, and transforms Starry Night")
  @MainActor func axonCompiledAlgorithmMultiNodeAndPreview() throws {
    // 1. Out-of-band detection
    #expect(AxonSynthesizer.requiresAxon(for: "Make this look like Van Gogh") == true)
    #expect(AxonSynthesizer.requiresAxon(for: "Make this look like Van Gogh on LSD") == true)
    #expect(AxonSynthesizer.requiresAxon(for: "Change this to look like a combination of Van Gogh and Giger") == true)
    #expect(AxonSynthesizer.requiresAxon(for: "gaussian blur 2.0") == false)

    // 2. Compiled algorithm invariant: ONLY algorithmSource + ops + hash exist, NEVER the raw prompt!
    let vanGoghPrompt = "Make this look like Van Gogh"
    let lsdPrompt = "Make this look like Van Gogh on LSD"
    let gigerHybridPrompt = "Change this to look like a combination of Van Gogh and Giger"

    let progVG = AxonSynthesizer.deriveLocal(from: vanGoghPrompt)
    let progLSD = AxonSynthesizer.deriveLocal(from: lsdPrompt)
    let progHybrid = AxonSynthesizer.deriveLocal(from: gigerHybridPrompt)

    #expect(progVG.aiCompilationCount == 1)
    #expect(progVG.ops.count >= 4)
    #expect(!progVG.algorithmSource.contains(vanGoghPrompt))
    #expect(!progLSD.algorithmSource.contains(lsdPrompt))
    #expect(progVG.algorithmHash != progLSD.algorithmHash)
    #expect(progHybrid.ops.contains { if case .biomechRelief = $0 { return true }; return false })

    // Verify JSON serialization of AxonProgram never contains the prompt string
    let encoded = try JSONEncoder().encode(progVG)
    let encodedStr = String(data: encoded, encoding: .utf8)!
    #expect(!encodedStr.contains(vanGoghPrompt))
    #expect(encodedStr.contains("flow_field_impasto"))

    // 3. Multiple Axon steps in one workflow graph
    var graph = WorkflowFlowchartGraph(name: "Multi-Axon Flow", nodes: [FlowNode(kind: .activeImage, x: 40, y: 120)], edges: [])
    let node1 = graph.insertAxonNode(program: progVG)
    let node2 = graph.insertAxonNode(program: progLSD)
    #expect(node1.kind == .axon && node2.kind == .axon)
    #expect(graph.nodes.filter { $0.kind == .axon }.count == 2)
    #expect(graph.topologicalOrder() != nil)

    // 4. Native deterministic pixel preview + full execution (0 AI calls)
    var sketch = try Surface(width: 48, height: 48, depth: .u8, fill: Pixel(0.92, 0.90, 0.84, 1.0))
    for y in 6..<42 {
      for x in 6..<42 {
        let dx = Double(x - 24), dy = Double(y - 24)
        let r = sqrt(dx * dx + dy * dy)
        if abs(r - 12.0) < 1.5 || abs(r - 6.0) < 1.2 {
          sketch.setPixel(x: x, y: y, Pixel(0.12, 0.14, 0.24, 1.0))
        }
      }
    }
    let vgPrev = try AxonVirtualMachine.renderPreview(program: progVG, on: sketch, maxSide: 48)
    let lsdPrev = try AxonVirtualMachine.renderPreview(program: progLSD, on: sketch, maxSide: 48)
    #expect(vgPrev.width == 48 && lsdPrev.width == 48)

    // Full multi-Axon workflow execution transforms pixels cleanly
    let (multiOut, report) = try FlowchartExecutor.execute(graph: graph, on: sketch)
    #expect(report.changedPixels > 1000)
    #expect(report.meanAbsDelta > 0.15)
    #expect(multiOut.width == 48)

    // Optional visual inspection dump when AXON_DUMP_DIR is set (never runs in CI)
    if let dumpDir = ProcessInfo.processInfo.environment["AXON_DUMP_DIR"],
       let nsImg = NSImage(contentsOfFile: "/Users/johnczlonka/Developer/notadobe/starrynight-original pen.png"),
       let cg = nsImg.cgImage(forProposedRect: nil, context: nil, hints: nil) {
      try FileManager.default.createDirectory(atPath: dumpDir, withIntermediateDirectories: true)
      let w = cg.width, h = cg.height
      var rgba = [UInt8](repeating: 255, count: w * h * 4)
      let ctx = CGContext(
        data: &rgba, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      )!
      ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
      var rawSurf = try Surface(width: w, height: h, depth: .u8, fill: .clear)
      for y in 0..<h {
        let row = y * w * 4
        for x in 0..<w {
          let o = row + x * 4
          rawSurf.setPixel(x: x, y: y, Pixel(Float(rgba[o]) / 255, Float(rgba[o + 1]) / 255, Float(rgba[o + 2]) / 255, 1.0))
        }
      }
      func writePNG(_ surf: Surface, _ name: String) throws {
        guard let outImg = WorkflowFlowchartController.surfaceToNSImage(surf),
              let tiff = outImg.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:])
        else { return }
        try png.write(to: URL(fileURLWithPath: dumpDir).appendingPathComponent(name))
      }
      let t0 = Date()
      let vg = try AxonVirtualMachine.renderPreview(program: progVG, on: rawSurf, maxSide: 900)
      let t1 = Date()
      let lsdDirect = try AxonVirtualMachine.renderPreview(program: progLSD, on: rawSurf, maxSide: 900)
      let lsdAfterVG = try AxonVirtualMachine.renderPreview(program: progLSD, on: vg, maxSide: 900)
      let lsdMultiOnVG = try FlowchartExecutor.execute(graph: graph, on: vg).0
      let hybrid = try AxonVirtualMachine.renderPreview(program: progHybrid, on: rawSurf, maxSide: 900)
      try writePNG(vg, "01_van_gogh.png")
      try writePNG(lsdDirect, "02_van_gogh_lsd_direct.png")
      try writePNG(lsdAfterVG, "03_van_gogh_lsd_after_vg.png")
      try writePNG(lsdMultiOnVG, "04_multi_axon_after_vg.png")
      try writePNG(hybrid, "05_van_gogh_giger.png")
      print("AXON_RENDER_MS: \(Int(t1.timeIntervalSince(t0) * 1000))ms")
    }
  }

  @Test("Script & Action Runner Studio extracts & rewrites GUI parameters for .jsx, .atn, .axon, and .flow.json")
  func scriptActionStudioAutoParamGUI() {
    let items = ScriptStudioLibrary.builtInItems()
    #expect(items.contains { $0.kind == .photoshopAction })
    #expect(items.contains { $0.kind == .extendScript })
    #expect(items.contains { $0.kind == .axonKernel })
    #expect(items.contains { $0.kind == .workflowFlow })

    // 1. ExtendScript @param + bool toggle extraction and rewriting
    let mono = items.first { $0.id == "builtin.jsx.monochrome" }!
    var params = ScriptParameterEngine.extractParameters(from: mono.source, kind: .extendScript)
    #expect(params.contains { $0.key == "contrast" })
    #expect(params.contains { $0.key == "invertOutput" })
    if let i = params.firstIndex(where: { $0.key == "contrast" }) {
      params[i].control = .slider(min: -50, max: 100, value: 77, step: 1)
    }
    if let j = params.firstIndex(where: { $0.key == "invertOutput" }) {
      params[j].control = .toggle(value: true)
    }
    let rewrittenJSX = ScriptParameterEngine.applyParameters(params, to: mono.source, kind: .extendScript)
    #expect(rewrittenJSX.contains("var contrast = 77;"))
    #expect(rewrittenJSX.contains("var invertOutput = true;"))

    // 2. Axon Kernel DSL parameter extraction, palette choice, and rewriting
    let vg = items.first { $0.id == "builtin.axon.vangogh" }!
    var axonParams = ScriptParameterEngine.extractParameters(from: vg.source, kind: .axonKernel)
    #expect(axonParams.contains { $0.key == "mode" })
    #expect(axonParams.contains { $0.key == "stroke_len" })
    if let sIdx = axonParams.firstIndex(where: { $0.key == "stroke_len" }) {
      axonParams[sIdx].control = .slider(min: 4, max: 28, value: 21.5, step: 0.5)
    }
    let rewrittenAxon = ScriptParameterEngine.applyParameters(axonParams, to: vg.source, kind: .axonKernel)
    #expect(rewrittenAxon.contains("stroke_len=21.50"))
    #expect(AxonCompiler.compile(source: rewrittenAxon) != nil)

    // 3. Flowchart JSON Variable extraction and rewriting
    let flow = items.first { $0.id == "builtin.flow.studio_glow" }!
    var flowParams = ScriptParameterEngine.extractParameters(from: flow.source, kind: .workflowFlow)
    #expect(flowParams.contains { $0.key == "var:contrast_boost" })
    if let vIdx = flowParams.firstIndex(where: { $0.key == "var:contrast_boost" }) {
      flowParams[vIdx].control = .slider(min: -100, max: 100, value: 68, step: 1)
    }
    let rewrittenFlow = ScriptParameterEngine.applyParameters(flowParams, to: flow.source, kind: .workflowFlow)
    #expect(rewrittenFlow.contains("68"))
  }

  @Test("Flowchart step-by-step execution produces visible intermediate images after each step and matches batch output")
  func workflowStepByStepVisibleExecution() throws {
    let graph = WorkflowFlowchartGraph.walkthroughCompleteGraph()
    let order = try #require(graph.topologicalOrder())
    var src = try Surface(width: 32, height: 32, depth: .u8, fill: .clear)
    for y in 0..<32 {
      for x in 0..<32 {
        let checker: Float = ((x / 4 + y / 4) % 2 == 0) ? 0.72 : 0.28
        src.setPixel(x: x, y: y, Pixel(checker, Float(x) / 31.0, Float(y) / 31.0, 1.0))
      }
    }

    var current = src
    var vars: [String: Double] = [:]
    var executed: [UUID] = []
    var visibleIntermediateSteps = 0

    for id in order {
      let node = try #require(graph.nodes.first(where: { $0.id == id }))
      let prev = current
      let (next, didModify) = try FlowchartExecutor.executeNode(node, in: graph, on: current, resolvedVars: &vars)
      if didModify {
        visibleIntermediateSteps += 1
        #expect(next != prev)
      }
      current = next
      executed.append(id)
    }

    // Walkthrough has 3 pixel-modifying steps: Gaussian Blur -> Brightness/Contrast -> Vivid Color Grade
    #expect(visibleIntermediateSteps == 3)
    #expect(vars["contrast_boost"] == 42.0)

    let (batchSurface, batchReport) = try FlowchartExecutor.execute(graph: graph, on: src)
    let steppedReport = FlowchartExecutor.summarizeReport(source: src, result: current, executed: executed, resolvedVars: vars)
    #expect(current == batchSurface)
    #expect(steppedReport.changedPixels == batchReport.changedPixels)
    #expect(steppedReport.executedNodeIDs == batchReport.executedNodeIDs)
  }

  @Test("Look DNA reverse-engineers reference images into swatches, editable Flowchart, applied pixels, and 17x17x17 .cube LUT")
  func lookDNAReverseEngineExtractsSwatchesFlowchartAndCubeLUT() throws {
    let ref = try LookDNAEngine.makePresetReferenceSurface(id: "cinema_2049")
    var target = try Surface(width: 48, height: 48, depth: .u8, fill: .clear)
    for y in 0..<48 {
      for x in 0..<48 {
        let v = Float(x + y) / 94.0
        target.setPixel(x: x, y: y, Pixel(v, v * 0.9, v * 0.8, 1.0))
      }
    }

    let recipe = LookDNAEngine.analyze(reference: ref, referenceName: "Cinema 2049", target: target)
    #expect(recipe.swatches.count == 5)
    #expect(recipe.shadowTint.count == 3)
    #expect(recipe.highlightTint.count == 3)

    // Real pixel grade visibly transforms target
    let graded = try LookDNAEngine.apply(recipe: recipe, to: target)
    #expect(graded != target)

    // Split preview works cleanly
    let split = try LookDNAEngine.renderSplitPreview(recipe: recipe, on: target, splitFraction: 0.5, maxSide: 48)
    #expect(split.width == 48 && split.height == 48)

    // Synthesizes valid DAG Flowchart with golden live Variable
    let graph = LookDNAEngine.toFlowchartGraph(recipe: recipe)
    #expect(graph.topologicalOrder() != nil)
    #expect(graph.nodes.contains { $0.kind == .variable && $0.variableName == "dna_contrast" })
    #expect(graph.nodes.contains { $0.kind == .levels })
    #expect(graph.nodes.contains { $0.kind == .hueSaturation })

    // Exports industry-standard 17x17x17 .cube 3D LUT (4,913 triplet entries)
    let cube = LookDNAEngine.exportCubeLUT(recipe: recipe, size: 17)
    #expect(cube.contains("LUT_3D_SIZE 17"))
    let dataLines = cube.split(separator: "\n").filter { !$0.hasPrefix("#") && !$0.hasPrefix("TITLE") && !$0.hasPrefix("LUT_") && !$0.hasPrefix("DOMAIN_") }
    #expect(dataLines.count == 17 * 17 * 17)
  }
}
