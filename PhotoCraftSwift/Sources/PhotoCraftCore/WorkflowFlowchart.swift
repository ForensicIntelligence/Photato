import Foundation

// MARK: - Workflow Flowchart Core Graph, Top-3 Smart Path Suggester & Real Pixel Executor

public enum FlowNodeCategory: String, Codable, Equatable, Sendable {
  case source = "Source"
  case variable = "Variable"
  case adjust = "Adjust"
  case filter = "Filter"
  case layerAI = "Layer / AI"
  case output = "Output"
}

public enum FlowNodeKind: String, Codable, CaseIterable, Equatable, Sendable {
  case activeImage
  case variable
  case duplicateLayer
  case gaussianBlur
  case brightnessContrast
  case hueSaturation
  case levels
  case unsharpMask
  case reduceNoise
  case invert
  case desaturate
  case removeBackground
  case commitOutput
  case exportScript

  public var category: FlowNodeCategory {
    switch self {
    case .activeImage: return .source
    case .variable: return .variable
    case .brightnessContrast, .hueSaturation, .levels, .invert, .desaturate: return .adjust
    case .gaussianBlur, .unsharpMask, .reduceNoise: return .filter
    case .duplicateLayer, .removeBackground: return .layerAI
    case .commitOutput, .exportScript: return .output
    }
  }

  public var defaultTitle: String {
    switch self {
    case .activeImage: return "Active Image"
    case .variable: return "Variable"
    case .duplicateLayer: return "Duplicate Layer"
    case .gaussianBlur: return "Gaussian Blur"
    case .brightnessContrast: return "Brightness / Contrast"
    case .hueSaturation: return "Hue / Saturation"
    case .levels: return "Levels"
    case .unsharpMask: return "Unsharp Mask"
    case .reduceNoise: return "Reduce Noise"
    case .invert: return "Invert"
    case .desaturate: return "Desaturate"
    case .removeBackground: return "Remove Background (AI)"
    case .commitOutput: return "Commit to Canvas"
    case .exportScript: return "Export Script (.jsx)"
    }
  }

  public var hasInputPort: Bool {
    self != .activeImage && self != .variable
  }

  public var hasOutputPort: Bool {
    self != .commitOutput && self != .exportScript
  }

  public var defaultParams: [String: Double] {
    switch self {
    case .gaussianBlur: return ["radius": 2.5]
    case .brightnessContrast: return ["brightness": 14.0, "contrast": 38.0]
    case .hueSaturation: return ["hue": 10.0, "saturation": 32.0, "lightness": 4.0]
    case .levels: return ["black": 12.0, "gamma": 1.12, "white": 240.0]
    case .unsharpMask: return ["amount": 85.0, "radius": 1.6]
    case .reduceNoise: return ["strength": 5.0]
    default: return [:]
    }
  }

  public var primaryVariableBindKey: String? {
    switch self {
    case .gaussianBlur: return "radius"
    case .brightnessContrast: return "contrast"
    case .hueSaturation: return "saturation"
    case .levels: return "gamma"
    case .unsharpMask: return "amount"
    case .reduceNoise: return "strength"
    default: return nil
    }
  }
}

public struct FlowNode: Identifiable, Codable, Equatable, Sendable {
  public var id: UUID
  public var kind: FlowNodeKind
  public var title: String
  public var x: Double
  public var y: Double
  public var params: [String: Double]
  public var variableName: String?
  public var variableValue: Double?

  public init(
    id: UUID = UUID(),
    kind: FlowNodeKind,
    title: String? = nil,
    x: Double,
    y: Double,
    params: [String: Double]? = nil,
    variableName: String? = nil,
    variableValue: Double? = nil
  ) {
    self.id = id
    self.kind = kind
    self.title = title ?? kind.defaultTitle
    self.x = x
    self.y = y
    self.params = params ?? kind.defaultParams
    self.variableName = variableName ?? (kind == .variable ? "contrast_boost" : nil)
    self.variableValue = variableValue ?? (kind == .variable ? 38.0 : nil)
  }
}

public struct FlowEdge: Identifiable, Codable, Equatable, Sendable {
  public var id: UUID
  public var fromNodeID: UUID
  public var toNodeID: UUID
  /// Optional target parameter key when wiring a `Variable` node into a downstream processing node.
  public var bindParamKey: String?

  public init(id: UUID = UUID(), fromNodeID: UUID, toNodeID: UUID, bindParamKey: String? = nil) {
    self.id = id
    self.fromNodeID = fromNodeID
    self.toNodeID = toNodeID
    self.bindParamKey = bindParamKey
  }
}

public struct FlowPortSelection: Equatable, Sendable {
  public var nodeID: UUID
  public var isOutput: Bool

  public init(nodeID: UUID, isOutput: Bool) {
    self.nodeID = nodeID
    self.isOutput = isOutput
  }
}

public struct FlowPathSuggestion: Identifiable, Equatable, Sendable {
  public var id: String { "\(kind.rawValue)-\(isDownstream ? "out" : "in")" }
  public var kind: FlowNodeKind
  public var title: String
  public var reason: String
  public var confidencePct: Int
  public var isDownstream: Bool
  public var bindParamKey: String?

  public init(
    kind: FlowNodeKind,
    title: String? = nil,
    reason: String,
    confidencePct: Int,
    isDownstream: Bool,
    bindParamKey: String? = nil
  ) {
    self.kind = kind
    self.title = title ?? kind.defaultTitle
    self.reason = reason
    self.confidencePct = confidencePct
    self.isDownstream = isDownstream
    self.bindParamKey = bindParamKey
  }
}

public struct WorkflowFlowchartGraph: Codable, Equatable, Sendable {
  public var name: String
  public var nodes: [FlowNode]
  public var edges: [FlowEdge]

  public init(name: String = "Untitled Workflow", nodes: [FlowNode] = [], edges: [FlowEdge] = []) {
    self.name = name
    self.nodes = nodes
    self.edges = edges
  }

  public mutating func addNode(_ node: FlowNode) {
    nodes.append(node)
  }

  public mutating func removeNode(_ id: UUID) {
    nodes.removeAll { $0.id == id }
    edges.removeAll { $0.fromNodeID == id || $0.toNodeID == id }
  }

  @discardableResult
  public mutating func connect(from: UUID, to: UUID, bindParamKey: String? = nil) -> Bool {
    guard from != to,
      let src = nodes.first(where: { $0.id == from }),
      let dst = nodes.first(where: { $0.id == to }),
      src.kind.hasOutputPort,
      dst.kind.hasInputPort
    else { return false }
    if edges.contains(where: { $0.fromNodeID == from && $0.toNodeID == to }) { return false }
    let resolvedKey = bindParamKey ?? (src.kind == .variable ? dst.kind.primaryVariableBindKey : nil)
    let candidate = FlowEdge(fromNodeID: from, toNodeID: to, bindParamKey: resolvedKey)
    edges.append(candidate)
    if topologicalOrder() == nil {
      edges.removeLast()
      return false
    }
    return true
  }

  /// Kahn topological sort returning node IDs in valid execution order, or `nil` if a cycle exists.
  public func topologicalOrder() -> [UUID]? {
    var inDegree: [UUID: Int] = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, 0) })
    var outgoing: [UUID: [UUID]] = [:]
    for e in edges {
      inDegree[e.toNodeID, default: 0] += 1
      outgoing[e.fromNodeID, default: []].append(e.toNodeID)
    }
    var queue = nodes.filter { inDegree[$0.id] == 0 }.map(\.id)
    var ordered: [UUID] = []
    while !queue.isEmpty {
      let cur = queue.removeFirst()
      ordered.append(cur)
      for nxt in outgoing[cur] ?? [] {
        inDegree[nxt, default: 0] -= 1
        if inDegree[nxt] == 0 {
          queue.append(nxt)
        }
      }
    }
    return ordered.count == nodes.count ? ordered : nil
  }

  /// Resolves a node's effective parameters after applying all incoming `Variable` edges.
  public func resolvedParameters(for nodeID: UUID) -> [String: Double] {
    guard let node = nodes.first(where: { $0.id == nodeID }) else { return [:] }
    var params = node.params
    for edge in edges where edge.toNodeID == nodeID {
      if let src = nodes.first(where: { $0.id == edge.fromNodeID }),
         src.kind == .variable,
         let val = src.variableValue
      {
        let key = edge.bindParamKey ?? node.kind.primaryVariableBindKey ?? "value"
        params[key] = val
      }
    }
    return params
  }

  /// Spawns a suggested node relative to `anchor` and wires the directional flow automatically.
  @discardableResult
  public mutating func applySuggestion(_ suggestion: FlowPathSuggestion, to anchor: FlowPortSelection) -> FlowNode? {
    guard let base = nodes.first(where: { $0.id == anchor.nodeID }) else { return nil }
    let dx = suggestion.isDownstream ? 220.0 : -220.0
    let siblingCount = edges.filter {
      suggestion.isDownstream ? ($0.fromNodeID == anchor.nodeID) : ($0.toNodeID == anchor.nodeID)
    }.count
    let dy = Double(siblingCount) * 92.0
    let newNode = FlowNode(
      kind: suggestion.kind,
      title: suggestion.title,
      x: max(24.0, base.x + dx),
      y: max(24.0, base.y + dy)
    )
    addNode(newNode)
    if suggestion.isDownstream {
      _ = connect(from: base.id, to: newNode.id, bindParamKey: suggestion.bindParamKey)
    } else {
      _ = connect(from: newNode.id, to: base.id, bindParamKey: suggestion.bindParamKey)
    }
    return newNode
  }

  /// Converts the flowchart DAG into a `WorkflowMacroRecorder` ready for `.jsx`, Python, or `curl` export.
  public func toMacroRecorder() -> WorkflowMacroRecorder {
    var rec = WorkflowMacroRecorder()
    guard let order = topologicalOrder() else { return rec }
    for id in order {
      guard let node = nodes.first(where: { $0.id == id }) else { continue }
      let p = resolvedParameters(for: id)
      let strParams = Dictionary(uniqueKeysWithValues: p.map { ($0.key, String(format: "%.2f", $0.value)) })
      switch node.kind {
      case .activeImage, .variable, .commitOutput, .exportScript:
        continue
      case .duplicateLayer:
        rec.record(command: "layer.duplicate", label: node.title)
      case .gaussianBlur:
        rec.record(command: "filter.gaussian_blur", label: node.title, params: strParams)
      case .brightnessContrast:
        rec.record(command: "adj.brightness_contrast", label: node.title, params: strParams)
      case .hueSaturation:
        rec.record(command: "adj.hue_saturation", label: node.title, params: strParams)
      case .levels:
        rec.record(command: "adj.levels", label: node.title, params: strParams)
      case .unsharpMask:
        rec.record(command: "filter.unsharp_mask", label: node.title, params: strParams)
      case .reduceNoise:
        rec.record(command: "filter.reduce_noise", label: node.title, params: strParams)
      case .invert:
        rec.record(command: "adj.invert", label: node.title)
      case .desaturate:
        rec.record(command: "adj.desaturate", label: node.title)
      case .removeBackground:
        rec.record(command: "ai.remove_background", label: node.title)
      }
    }
    return rec
  }

  /// Builds the complete showcase walkthrough graph featuring a live Variable (`contrast_boost`)
  /// wired into a multi-step pipeline that produces a dramatic, tangible pixel transformation.
  public static func walkthroughCompleteGraph() -> WorkflowFlowchartGraph {
    let src = FlowNode(kind: .activeImage, title: "Active Image", x: 36, y: 120)
    let variable = FlowNode(
      kind: .variable,
      title: "Variable: contrast_boost",
      x: 36,
      y: 265,
      variableName: "contrast_boost",
      variableValue: 42.0
    )
    let blur = FlowNode(kind: .gaussianBlur, title: "Soft Glow Blur", x: 260, y: 120, params: ["radius": 1.8])
    let bc = FlowNode(
      kind: .brightnessContrast,
      title: "Brightness / Contrast",
      x: 490,
      y: 170,
      params: ["brightness": 16.0, "contrast": 42.0]
    )
    let sat = FlowNode(
      kind: .hueSaturation,
      title: "Vivid Color Grade",
      x: 720,
      y: 170,
      params: ["hue": 6.0, "saturation": 32.0, "lightness": 4.0]
    )
    let commit = FlowNode(kind: .commitOutput, title: "Commit to Canvas", x: 950, y: 170)

    var g = WorkflowFlowchartGraph(
      name: "Walkthrough: Studio Glow & Vivid Contrast",
      nodes: [src, variable, blur, bc, sat, commit],
      edges: []
    )
    _ = g.connect(from: src.id, to: blur.id)
    _ = g.connect(from: blur.id, to: bc.id)
    _ = g.connect(from: variable.id, to: bc.id, bindParamKey: "contrast")
    _ = g.connect(from: bc.id, to: sat.id)
    _ = g.connect(from: sat.id, to: commit.id)
    return g
  }
}

/// Intelligent Top-3 path suggester for any selected Output or Input flow port.
public enum FlowchartSuggester {
  public static func topThree(
    for selection: FlowPortSelection,
    in graph: WorkflowFlowchartGraph
  ) -> [FlowPathSuggestion] {
    guard let node = graph.nodes.first(where: { $0.id == selection.nodeID }) else { return [] }
    if selection.isOutput {
      return forwardSuggestions(from: node)
    } else {
      return backwardSuggestions(to: node)
    }
  }

  private static func forwardSuggestions(from node: FlowNode) -> [FlowPathSuggestion] {
    switch node.kind {
    case .activeImage:
      return [
        FlowPathSuggestion(kind: .gaussianBlur, reason: "Create a soft base or glow pass from source pixels", confidencePct: 95, isDownstream: true),
        FlowPathSuggestion(kind: .levels, reason: "Set black/white tonal endpoints before grading", confidencePct: 92, isDownstream: true),
        FlowPathSuggestion(kind: .duplicateLayer, reason: "Keep original pixels safe on a non-destructive copy", confidencePct: 89, isDownstream: true),
      ]
    case .variable:
      return [
        FlowPathSuggestion(kind: .brightnessContrast, reason: "Drive Contrast dynamically from this variable", confidencePct: 96, isDownstream: true, bindParamKey: "contrast"),
        FlowPathSuggestion(kind: .gaussianBlur, reason: "Drive Blur Radius dynamically from this variable", confidencePct: 92, isDownstream: true, bindParamKey: "radius"),
        FlowPathSuggestion(kind: .hueSaturation, reason: "Drive Saturation boost from this variable", confidencePct: 88, isDownstream: true, bindParamKey: "saturation"),
      ]
    case .duplicateLayer:
      return [
        FlowPathSuggestion(kind: .gaussianBlur, reason: "Build an Orton Glow or frequency-separation blur layer", confidencePct: 94, isDownstream: true),
        FlowPathSuggestion(kind: .removeBackground, reason: "Isolate subject non-destructively on the copy", confidencePct: 91, isDownstream: true),
        FlowPathSuggestion(kind: .brightnessContrast, reason: "Boost punch and tonal clarity on the copy", confidencePct: 87, isDownstream: true),
      ]
    case .gaussianBlur:
      return [
        FlowPathSuggestion(kind: .brightnessContrast, reason: "Restore crisp contrast and highlights after blur", confidencePct: 95, isDownstream: true),
        FlowPathSuggestion(kind: .unsharpMask, reason: "Recover fine micro-contrast around key edges", confidencePct: 89, isDownstream: true),
        FlowPathSuggestion(kind: .commitOutput, reason: "Commit the softened result directly to the canvas", confidencePct: 84, isDownstream: true),
      ]
    case .brightnessContrast:
      return [
        FlowPathSuggestion(kind: .hueSaturation, reason: "Enhance color vibrancy after tonal punch", confidencePct: 94, isDownstream: true),
        FlowPathSuggestion(kind: .unsharpMask, reason: "Finish with crisp output sharpening", confidencePct: 91, isDownstream: true),
        FlowPathSuggestion(kind: .commitOutput, reason: "Commit the contrast-graded result to the canvas", confidencePct: 88, isDownstream: true),
      ]
    case .levels:
      return [
        FlowPathSuggestion(kind: .hueSaturation, reason: "Fine-tune color saturation after tonal balance", confidencePct: 93, isDownstream: true),
        FlowPathSuggestion(kind: .unsharpMask, reason: "Apply final clarity sharpening", confidencePct: 90, isDownstream: true),
        FlowPathSuggestion(kind: .commitOutput, reason: "Apply balanced levels to the active canvas", confidencePct: 86, isDownstream: true),
      ]
    case .hueSaturation:
      return [
        FlowPathSuggestion(kind: .commitOutput, reason: "Commit the finished color grade to the canvas", confidencePct: 96, isDownstream: true),
        FlowPathSuggestion(kind: .unsharpMask, reason: "Add final edge crispness before output", confidencePct: 90, isDownstream: true),
        FlowPathSuggestion(kind: .exportScript, reason: "Export this complete pipeline to .jsx / Python / curl", confidencePct: 85, isDownstream: true),
      ]
    case .unsharpMask, .reduceNoise, .invert, .desaturate, .removeBackground:
      return [
        FlowPathSuggestion(kind: .commitOutput, reason: "Commit processed pixels onto the active document", confidencePct: 96, isDownstream: true),
        FlowPathSuggestion(kind: .brightnessContrast, reason: "Add final contrast/exposure polish", confidencePct: 89, isDownstream: true),
        FlowPathSuggestion(kind: .exportScript, reason: "Export repeatable workflow script (.jsx / Python / curl)", confidencePct: 84, isDownstream: true),
      ]
    case .commitOutput, .exportScript:
      return []
    }
  }

  private static func backwardSuggestions(to node: FlowNode) -> [FlowPathSuggestion] {
    switch node.kind {
    case .commitOutput, .exportScript:
      return [
        FlowPathSuggestion(kind: .hueSaturation, reason: "Feed a vivid color grade into the final output", confidencePct: 94, isDownstream: false),
        FlowPathSuggestion(kind: .brightnessContrast, reason: "Feed contrast-enhanced pixels into output", confidencePct: 91, isDownstream: false),
        FlowPathSuggestion(kind: .unsharpMask, reason: "Feed sharpened detail directly into output", confidencePct: 88, isDownstream: false),
      ]
    case .brightnessContrast, .gaussianBlur, .hueSaturation, .levels, .unsharpMask, .reduceNoise:
      return [
        FlowPathSuggestion(kind: .activeImage, reason: "Feed the active document's live image into this node", confidencePct: 95, isDownstream: false),
        FlowPathSuggestion(kind: .variable, reason: "Attach a live editable Variable to control this node", confidencePct: 92, isDownstream: false, bindParamKey: node.kind.primaryVariableBindKey),
        FlowPathSuggestion(kind: .duplicateLayer, reason: "Start from a non-destructive layer copy", confidencePct: 87, isDownstream: false),
      ]
    default:
      return [
        FlowPathSuggestion(kind: .activeImage, reason: "Connect the active document pixels as input", confidencePct: 95, isDownstream: false),
        FlowPathSuggestion(kind: .duplicateLayer, reason: "Work on a duplicate layer safely", confidencePct: 90, isDownstream: false),
        FlowPathSuggestion(kind: .levels, reason: "Pre-balance tones upstream", confidencePct: 85, isDownstream: false),
      ]
    }
  }
}

public struct FlowchartExecutionReport: Equatable, Sendable {
  public var executedNodeIDs: [UUID]
  public var changedPixels: Int
  public var meanAbsDelta: Double
  public var resolvedVariables: [String: Double]
  public var summary: String
}

/// Real pixel executor for `WorkflowFlowchartGraph` operating directly on `Surface` pixels.
public enum FlowchartExecutor {
  public static func execute(
    graph: WorkflowFlowchartGraph,
    on source: Surface
  ) throws -> (Surface, FlowchartExecutionReport) {
    guard let order = graph.topologicalOrder() else {
      throw CraftError.invalid("Workflow Flowchart contains a cycle.")
    }
    var current = source
    var executed: [UUID] = []
    var resolvedVars: [String: Double] = [:]

    for id in order {
      guard let node = graph.nodes.first(where: { $0.id == id }) else { continue }
      let params = graph.resolvedParameters(for: id)
      switch node.kind {
      case .activeImage, .duplicateLayer, .commitOutput, .exportScript:
        executed.append(id)
      case .variable:
        if let name = node.variableName, let val = node.variableValue {
          resolvedVars[name] = val
        }
        executed.append(id)
      case .gaussianBlur:
        let r = max(0.5, min(25.0, params["radius"] ?? 2.5))
        current = try applyBoxBlur(current, radius: max(1, Int(r.rounded())))
        executed.append(id)
      case .brightnessContrast:
        let br = (params["brightness"] ?? 14.0) / 255.0
        let ct = 1.0 + (params["contrast"] ?? 38.0) / 100.0 * 0.85
        current = try mapPixels(current) { p in
          Pixel(
            min(1, max(0, (p.r + Float(br) - 0.5) * Float(ct) + 0.5)),
            min(1, max(0, (p.g + Float(br) - 0.5) * Float(ct) + 0.5)),
            min(1, max(0, (p.b + Float(br) - 0.5) * Float(ct) + 0.5)),
            p.a
          )
        }
        executed.append(id)
      case .hueSaturation:
        let satScale = Float(1.0 + (params["saturation"] ?? 32.0) / 100.0)
        let lightShift = Float((params["lightness"] ?? 4.0) / 100.0)
        let hueRad = Float((params["hue"] ?? 0.0) * .pi / 180.0)
        let cosH = cos(hueRad)
        let sinH = sin(hueRad)
        current = try mapPixels(current) { p in
          let lum = 0.2126 * p.r + 0.7152 * p.g + 0.0722 * p.b
          var r = lum + (p.r - lum) * satScale + lightShift
          var g = lum + (p.g - lum) * satScale + lightShift
          var b = lum + (p.b - lum) * satScale + lightShift
          if abs(hueRad) > 0.001 {
            let nr = r * (0.213 + cosH * 0.787 - sinH * 0.213) + g * (0.715 - cosH * 0.715 - sinH * 0.715) + b * (0.072 - cosH * 0.072 + sinH * 0.928)
            let ng = r * (0.213 - cosH * 0.213 + sinH * 0.143) + g * (0.715 + cosH * 0.285 + sinH * 0.140) + b * (0.072 - cosH * 0.072 - sinH * 0.283)
            let nb = r * (0.213 - cosH * 0.213 - sinH * 0.787) + g * (0.715 - cosH * 0.715 + sinH * 0.715) + b * (0.072 + cosH * 0.928 + sinH * 0.072)
            r = nr; g = ng; b = nb
          }
          return Pixel(min(1, max(0, r)), min(1, max(0, g)), min(1, max(0, b)), p.a)
        }
        executed.append(id)
      case .levels:
        let lo = Float((params["black"] ?? 12.0) / 255.0)
        let hi = Float(max(Double(lo * 255.0) + 1.0, params["white"] ?? 240.0) / 255.0)
        let invGamma = Float(1.0 / max(0.1, params["gamma"] ?? 1.12))
        let span = max(1e-4, hi - lo)
        current = try mapPixels(current) { p in
          let r = pow(min(1, max(0, (p.r - lo) / span)), invGamma)
          let g = pow(min(1, max(0, (p.g - lo) / span)), invGamma)
          let b = pow(min(1, max(0, (p.b - lo) / span)), invGamma)
          return Pixel(r, g, b, p.a)
        }
        executed.append(id)
      case .unsharpMask:
        let amount = Float((params["amount"] ?? 85.0) / 100.0)
        let r = max(1, Int((params["radius"] ?? 1.6).rounded()))
        let blurred = try applyBoxBlur(current, radius: r)
        var out = try Surface(width: current.width, height: current.height, depth: current.depth, fill: .clear)
        for y in 0..<current.height {
          for x in 0..<current.width {
            let p = current.pixel(x: x, y: y)
            let q = blurred.pixel(x: x, y: y)
            out.setPixel(
              x: x, y: y,
              Pixel(
                min(1, max(0, p.r + (p.r - q.r) * amount)),
                min(1, max(0, p.g + (p.g - q.g) * amount)),
                min(1, max(0, p.b + (p.b - q.b) * amount)),
                p.a
              )
            )
          }
        }
        current = out
        executed.append(id)
      case .reduceNoise:
        let strength = Float(min(1.0, max(0.0, (params["strength"] ?? 5.0) / 10.0)))
        let smooth = try applyBoxBlur(current, radius: 1)
        var out = try Surface(width: current.width, height: current.height, depth: current.depth, fill: .clear)
        for y in 0..<current.height {
          for x in 0..<current.width {
            let p = current.pixel(x: x, y: y)
            let q = smooth.pixel(x: x, y: y)
            out.setPixel(
              x: x, y: y,
              Pixel(
                p.r * (1 - strength) + q.r * strength,
                p.g * (1 - strength) + q.g * strength,
                p.b * (1 - strength) + q.b * strength,
                p.a
              )
            )
          }
        }
        current = out
        executed.append(id)
      case .invert:
        current = try mapPixels(current) { p in Pixel(1 - p.r, 1 - p.g, 1 - p.b, p.a) }
        executed.append(id)
      case .desaturate:
        current = try mapPixels(current) { p in
          let l = 0.2126 * p.r + 0.7152 * p.g + 0.0722 * p.b
          return Pixel(l, l, l, p.a)
        }
        executed.append(id)
      case .removeBackground:
        let corner = current.pixel(x: 0, y: 0)
        current = try mapPixels(current) { p in
          let dist = abs(p.r - corner.r) + abs(p.g - corner.g) + abs(p.b - corner.b)
          return Pixel(p.r, p.g, p.b, dist < 0.12 ? 0.0 : p.a)
        }
        executed.append(id)
      }
    }

    var changed = 0
    var sumDelta = 0.0
    let total = max(1, source.width * source.height)
    for y in 0..<source.height {
      for x in 0..<source.width {
        let a = source.pixel(x: x, y: y)
        let b = current.pixel(x: x, y: y)
        let d = (abs(Double(a.r - b.r)) + abs(Double(a.g - b.g)) + abs(Double(a.b - b.b)) + abs(Double(a.a - b.a))) / 4.0
        if d > 0.002 { changed += 1 }
        sumDelta += d
      }
    }
    let meanDelta = sumDelta / Double(total)
    let report = FlowchartExecutionReport(
      executedNodeIDs: executed,
      changedPixels: changed,
      meanAbsDelta: meanDelta,
      resolvedVariables: resolvedVars,
      summary: "Executed \(executed.count) nodes (\(changed) pixels updated, mean delta \(String(format: "%.1f%%", meanDelta * 100.0)))."
    )
    return (current, report)
  }

  private static func mapPixels(_ surface: Surface, _ fn: (Pixel) -> Pixel) throws -> Surface {
    var out = try Surface(width: surface.width, height: surface.height, depth: surface.depth, fill: .clear)
    for y in 0..<surface.height {
      for x in 0..<surface.width {
        out.setPixel(x: x, y: y, fn(surface.pixel(x: x, y: y)))
      }
    }
    return out
  }

  private static func applyBoxBlur(_ surface: Surface, radius: Int) throws -> Surface {
    let w = surface.width
    let h = surface.height
    let r = max(1, min(12, radius))
    var horiz = try Surface(width: w, height: h, depth: surface.depth, fill: .clear)
    for y in 0..<h {
      for x in 0..<w {
        var sr: Float = 0, sg: Float = 0, sb: Float = 0, sa: Float = 0
        var count: Float = 0
        let x0 = max(0, x - r)
        let x1 = min(w - 1, x + r)
        for sx in x0...x1 {
          let p = surface.pixel(x: sx, y: y)
          sr += p.r; sg += p.g; sb += p.b; sa += p.a; count += 1
        }
        horiz.setPixel(x: x, y: y, Pixel(sr / count, sg / count, sb / count, sa / count))
      }
    }
    var out = try Surface(width: w, height: h, depth: surface.depth, fill: .clear)
    for y in 0..<h {
      for x in 0..<w {
        var sr: Float = 0, sg: Float = 0, sb: Float = 0, sa: Float = 0
        var count: Float = 0
        let y0 = max(0, y - r)
        let y1 = min(h - 1, y + r)
        for sy in y0...y1 {
          let p = horiz.pixel(x: x, y: sy)
          sr += p.r; sg += p.g; sb += p.b; sa += p.a; count += 1
        }
        out.setPixel(x: x, y: y, Pixel(sr / count, sg / count, sb / count, sa / count))
      }
    }
    return out
  }
}
