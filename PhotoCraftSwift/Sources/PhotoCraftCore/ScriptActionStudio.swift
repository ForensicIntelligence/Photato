import Foundation

// MARK: - Unified Script & Action Runner Studio Core Engine
//
// Powers the interactive GUI runner for:
// - Adobe Photoshop Actions (`.atn` / Recorded Actions)
// - Adobe ExtendScript (`.jsx` / `.js`)
// - Photato / Russet Native Axon Kernel Scripts (`.axon`)
// - Photato / Russet Workflow Flowchart Scripts (`.flow.json`)
//
// Automatically parses script variables (`// @param`, top-level JS `var`/`let`/`const`,
// Axon Kernel DSL op arguments, and Flowchart Variables) into live native GUI sliders,
// toggles, and dropdowns, and rewrites the script cleanly with user-tuned values before execution.

public enum ScriptStudioKind: String, Codable, CaseIterable, Equatable, Sendable {
  case photoshopAction = "action"
  case extendScript = "extendscript"
  case axonKernel = "axon"
  case workflowFlow = "flowchart"

  public var displayName: String {
    switch self {
    case .photoshopAction: return "Action (.atn)"
    case .extendScript: return "ExtendScript (.jsx)"
    case .axonKernel: return "Axon Script (.axon)"
    case .workflowFlow: return "Flowchart (.flow.json)"
    }
  }

  public var fileExtension: String {
    switch self {
    case .photoshopAction: return "atn"
    case .extendScript: return "jsx"
    case .axonKernel: return "axon"
    case .workflowFlow: return "flow.json"
    }
  }
}

public enum ScriptStudioFilter: String, CaseIterable, Equatable, Sendable {
  case all = "All"
  case actions = "Actions (.atn)"
  case extendScript = "ExtendScript (.jsx)"
  case ours = "Our Scripts (.axon / .flow)"

  public func matches(_ kind: ScriptStudioKind) -> Bool {
    switch self {
    case .all: return true
    case .actions: return kind == .photoshopAction
    case .extendScript: return kind == .extendScript
    case .ours: return kind == .axonKernel || kind == .workflowFlow
    }
  }
}

public enum ScriptParamControl: Codable, Equatable, Sendable {
  case slider(min: Double, max: Double, value: Double, step: Double)
  case toggle(value: Bool)
  case choice(options: [String], selected: Int)
}

public struct ScriptParameter: Identifiable, Codable, Equatable, Sendable {
  public var id: String { key }
  public var key: String
  public var label: String
  public var control: ScriptParamControl
  public var sourceTag: String

  public init(key: String, label: String, control: ScriptParamControl, sourceTag: String) {
    self.key = key
    self.label = label
    self.control = control
    self.sourceTag = sourceTag
  }
}

public struct ScriptStudioItem: Identifiable, Codable, Equatable, Sendable {
  public var id: String
  public var name: String
  public var kind: ScriptStudioKind
  public var subtitle: String
  public var source: String
  public var filePath: String?
  public var recordedActionID: UUID?
  public var isBuiltIn: Bool

  public init(
    id: String = UUID().uuidString,
    name: String,
    kind: ScriptStudioKind,
    subtitle: String,
    source: String,
    filePath: String? = nil,
    recordedActionID: UUID? = nil,
    isBuiltIn: Bool = false
  ) {
    self.id = id
    self.name = name
    self.kind = kind
    self.subtitle = subtitle
    self.source = source
    self.filePath = filePath
    self.recordedActionID = recordedActionID
    self.isBuiltIn = isBuiltIn
  }
}

public enum ScriptParameterEngine {
  /// Extracts tunable GUI parameters from `.jsx`, `.axon`, `.flow.json`, or Action scripts.
  public static func extractParameters(from source: String, kind: ScriptStudioKind) -> [ScriptParameter] {
    switch kind {
    case .extendScript:
      return extractExtendScriptParams(source)
    case .axonKernel:
      return extractAxonParams(source)
    case .workflowFlow:
      return extractFlowchartParams(source)
    case .photoshopAction:
      return extractExtendScriptParams(source)
    }
  }

  /// Rewrites tuned GUI parameter values back into the script source cleanly.
  public static func applyParameters(_ params: [ScriptParameter], to source: String, kind: ScriptStudioKind) -> String {
    guard !params.isEmpty else { return source }
    switch kind {
    case .extendScript, .photoshopAction:
      return applyExtendScriptParams(params, to: source)
    case .axonKernel:
      return applyAxonParams(params, to: source)
    case .workflowFlow:
      return applyFlowchartParams(params, to: source)
    }
  }

  // MARK: ExtendScript / Action parameter extraction & rewriting

  private static func extractExtendScriptParams(_ source: String) -> [ScriptParameter] {
    var out: [ScriptParameter] = []
    var seen: Set<String> = []
    let lines = source.components(separatedBy: .newlines)

    // 1. Explicit `// @param key: number = 2.5 (0.5..20)` or `// @param key: bool = true`
    for raw in lines {
      let line = raw.trimmingCharacters(in: .whitespaces)
      guard line.hasPrefix("// @param ") || line.hasPrefix("//@param ") else { continue }
      let body = line
        .replacingOccurrences(of: "// @param ", with: "")
        .replacingOccurrences(of: "//@param ", with: "")
        .trimmingCharacters(in: .whitespaces)
      guard let colon = body.firstIndex(of: ":") else { continue }
      let key = body[..<colon].trimmingCharacters(in: .whitespaces)
      guard !key.isEmpty, !seen.contains(key) else { continue }
      let rest = body[body.index(after: colon)...].trimmingCharacters(in: .whitespaces)
      if rest.lowercased().hasPrefix("bool") {
        let val = rest.lowercased().contains("true")
        out.append(ScriptParameter(key: key, label: humanLabel(key), control: .toggle(value: val), sourceTag: "@param"))
        seen.insert(key)
      } else if rest.lowercased().hasPrefix("number") || rest.lowercased().hasPrefix("float") || rest.lowercased().hasPrefix("int") {
        let eqVal = extractNumberAfterEquals(rest) ?? 0.0
        let (lo, hi) = extractRangeParens(rest) ?? defaultRange(for: key, value: eqVal)
        let step = (hi - lo) <= 5.0 ? 0.05 : ((hi - lo) <= 30.0 ? 0.5 : 1.0)
        out.append(ScriptParameter(
          key: key,
          label: humanLabel(key),
          control: .slider(min: lo, max: hi, value: min(hi, max(lo, eqVal)), step: step),
          sourceTag: "@param"
        ))
        seen.insert(key)
      }
    }

    // 2. Auto-detect top-level `var name = 12.5;` / `let name = true;` declarations
    for raw in lines {
      let line = raw.trimmingCharacters(in: .whitespaces)
      guard line.hasPrefix("var ") || line.hasPrefix("let ") || line.hasPrefix("const ") else { continue }
      let dropped = line
        .replacingOccurrences(of: "var ", with: "")
        .replacingOccurrences(of: "let ", with: "")
        .replacingOccurrences(of: "const ", with: "")
      guard let eq = dropped.firstIndex(of: "=") else { continue }
      let key = dropped[..<eq].trimmingCharacters(in: .whitespaces)
      guard !key.isEmpty, !seen.contains(key), key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) else { continue }
      var rhs = dropped[dropped.index(after: eq)...].trimmingCharacters(in: .whitespaces)
      if let semi = rhs.firstIndex(of: ";") { rhs = String(rhs[..<semi]).trimmingCharacters(in: .whitespaces) }
      if let comment = rhs.range(of: "//") { rhs = String(rhs[..<comment.lowerBound]).trimmingCharacters(in: .whitespaces) }
      if rhs == "true" || rhs == "false" {
        out.append(ScriptParameter(key: key, label: humanLabel(key), control: .toggle(value: rhs == "true"), sourceTag: "jsVar"))
        seen.insert(key)
      } else if let num = Double(rhs) {
        let (lo, hi) = defaultRange(for: key, value: num)
        let step = (hi - lo) <= 5.0 ? 0.05 : ((hi - lo) <= 30.0 ? 0.5 : 1.0)
        out.append(ScriptParameter(
          key: key,
          label: humanLabel(key),
          control: .slider(min: lo, max: hi, value: min(hi, max(lo, num)), step: step),
          sourceTag: "jsVar"
        ))
        seen.insert(key)
      }
      if out.count >= 8 { break }
    }

    return out
  }

  private static func applyExtendScriptParams(_ params: [ScriptParameter], to source: String) -> String {
    var map: [String: String] = [:]
    for p in params {
      switch p.control {
      case .slider(_, _, let v, let step):
        map[p.key] = step < 1.0 ? String(format: "%.2f", v) : String(format: "%.0f", v)
      case .toggle(let b):
        map[p.key] = b ? "true" : "false"
      case .choice(let opts, let sel):
        let val = (sel >= 0 && sel < opts.count) ? opts[sel] : ""
        map[p.key] = "\"\(val)\""
      }
    }

    var replacedKeys: Set<String> = []
    var newLines: [String] = []
    for raw in source.components(separatedBy: .newlines) {
      let trimmed = raw.trimmingCharacters(in: .whitespaces)
      var updated = raw
      for prefix in ["var ", "let ", "const "] {
        if trimmed.hasPrefix(prefix), let eq = trimmed.firstIndex(of: "=") {
          let afterPrefix = trimmed.dropFirst(prefix.count)
          if let localEq = afterPrefix.firstIndex(of: "=") {
            let key = afterPrefix[..<localEq].trimmingCharacters(in: .whitespaces)
            if let replacement = map[key] {
              let indent = String(raw.prefix(while: { $0 == " " || $0 == "\t" }))
              updated = "\(indent)\(prefix)\(key) = \(replacement);"
              replacedKeys.insert(key)
            }
          }
          _ = eq
        }
      }
      newLines.append(updated)
    }

    // Prepend any @param variables that did not yet have a `var` declaration
    var prepend: [String] = []
    for p in params where !replacedKeys.contains(p.key) {
      if let val = map[p.key] {
        prepend.append("var \(p.key) = \(val);")
      }
    }
    if prepend.isEmpty {
      return newLines.joined(separator: "\n")
    }
    return (prepend + newLines).joined(separator: "\n")
  }

  // MARK: Axon Kernel DSL parameter extraction & rewriting

  private static func extractAxonParams(_ source: String) -> [ScriptParameter] {
    var out: [ScriptParameter] = []
    var seen: Set<String> = []
    for raw in source.components(separatedBy: .newlines) {
      let line = raw.trimmingCharacters(in: .whitespaces)
      if line.isEmpty || line.hasPrefix("//") || line.hasPrefix("kernel ") || line == "}" { continue }
      guard let open = line.firstIndex(of: "("), let close = line.lastIndex(of: ")"), open < close else { continue }
      let argBody = String(line[line.index(after: open)..<close])
      for part in argBody.split(separator: ",") {
        let kv = part.split(separator: "=", maxSplits: 1)
        guard kv.count == 2 else { continue }
        let k = kv[0].trimmingCharacters(in: .whitespaces).lowercased()
        let v = kv[1].trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\"'")))
        guard !k.isEmpty, !seen.contains(k) else { continue }
        if k == "mode" {
          let allModes = AxonPaletteMode.allCases.map(\.rawValue)
          let idx = allModes.firstIndex(of: v) ?? 0
          out.append(ScriptParameter(key: k, label: "Palette Mode", control: .choice(options: allModes, selected: idx), sourceTag: "axonOp"))
          seen.insert(k)
        } else if let num = Double(v) {
          let (lo, hi) = axonRange(for: k, value: num)
          let step = (hi - lo) <= 3.0 ? 0.05 : 0.5
          out.append(ScriptParameter(
            key: k,
            label: humanLabel(k),
            control: .slider(min: lo, max: hi, value: min(hi, max(lo, num)), step: step),
            sourceTag: "axonOp"
          ))
          seen.insert(k)
        }
      }
      if out.count >= 8 { break }
    }
    return out
  }

  private static func applyAxonParams(_ params: [ScriptParameter], to source: String) -> String {
    var map: [String: String] = [:]
    for p in params {
      switch p.control {
      case .slider(_, _, let v, _):
        map[p.key] = String(format: "%.2f", v)
      case .toggle(let b):
        map[p.key] = b ? "1.0" : "0.0"
      case .choice(let opts, let sel):
        if sel >= 0 && sel < opts.count {
          map[p.key] = opts[sel]
        }
      }
    }

    var newLines: [String] = []
    for raw in source.components(separatedBy: .newlines) {
      let trimmed = raw.trimmingCharacters(in: .whitespaces)
      if trimmed.isEmpty || trimmed.hasPrefix("//") || trimmed.hasPrefix("kernel ") || trimmed == "}" {
        newLines.append(raw)
        continue
      }
      guard let open = raw.firstIndex(of: "("), let close = raw.lastIndex(of: ")"), open < close else {
        newLines.append(raw)
        continue
      }
      let prefix = raw[...open]
      let suffix = raw[close...]
      let argBody = String(raw[raw.index(after: open)..<close])
      let parts = argBody.split(separator: ",").map { part -> String in
        let kv = part.split(separator: "=", maxSplits: 1)
        guard kv.count == 2 else { return String(part) }
        let k = kv[0].trimmingCharacters(in: .whitespaces)
        if let newVal = map[k.lowercased()] {
          return "\(k)=\(newVal)"
        }
        return String(part).trimmingCharacters(in: .whitespaces)
      }
      newLines.append("\(prefix)\(parts.joined(separator: ", "))\(suffix)")
    }
    return newLines.joined(separator: "\n")
  }

  // MARK: Flowchart JSON parameter extraction & rewriting

  private static func extractFlowchartParams(_ source: String) -> [ScriptParameter] {
    guard let data = source.data(using: .utf8),
          let graph = try? JSONDecoder().decode(WorkflowFlowchartGraph.self, from: data)
    else { return [] }
    var out: [ScriptParameter] = []
    for node in graph.nodes {
      if node.kind == .variable, let vn = node.variableName, let vv = node.variableValue {
        out.append(ScriptParameter(
          key: "var:\(vn)",
          label: "Variable: \(vn)",
          control: .slider(min: -100, max: 100, value: vv, step: 1),
          sourceTag: "flowVar"
        ))
      } else {
        for (k, v) in node.params.sorted(by: { $0.key < $1.key }) {
          let pkey = "\(node.id.uuidString.prefix(6)):\(k)"
          let (lo, hi) = defaultRange(for: k, value: v)
          let step = (hi - lo) <= 5.0 ? 0.05 : 0.5
          out.append(ScriptParameter(
            key: pkey,
            label: "\(node.title) · \(humanLabel(k))",
            control: .slider(min: lo, max: hi, value: min(hi, max(lo, v)), step: step),
            sourceTag: "flowParam"
          ))
        }
      }
      if out.count >= 8 { break }
    }
    return out
  }

  private static func applyFlowchartParams(_ params: [ScriptParameter], to source: String) -> String {
    guard let data = source.data(using: .utf8),
          var graph = try? JSONDecoder().decode(WorkflowFlowchartGraph.self, from: data)
    else { return source }
    for p in params {
      guard case .slider(_, _, let v, _) = p.control else { continue }
      if p.key.hasPrefix("var:") {
        let vn = String(p.key.dropFirst(4))
        for i in graph.nodes.indices where graph.nodes[i].kind == .variable && graph.nodes[i].variableName == vn {
          graph.nodes[i].variableValue = v
        }
      } else if let colon = p.key.firstIndex(of: ":") {
        let idPrefix = String(p.key[..<colon])
        let paramName = String(p.key[p.key.index(after: colon)...])
        for i in graph.nodes.indices where graph.nodes[i].id.uuidString.hasPrefix(idPrefix) {
          graph.nodes[i].params[paramName] = v
        }
      }
    }
    let enc = JSONEncoder()
    enc.outputFormatting = [.prettyPrinted, .sortedKeys]
    guard let outData = try? enc.encode(graph), let str = String(data: outData, encoding: .utf8) else { return source }
    return str
  }

  // MARK: Helpers

  private static func extractNumberAfterEquals(_ text: String) -> Double? {
    guard let eq = text.firstIndex(of: "=") else { return nil }
    let tail = text[text.index(after: eq)...].trimmingCharacters(in: .whitespaces)
    let token = tail.prefix(while: { $0.isNumber || $0 == "." || $0 == "-" })
    return Double(token)
  }

  private static func extractRangeParens(_ text: String) -> (Double, Double)? {
    guard let open = text.firstIndex(of: "("), let close = text.lastIndex(of: ")"), open < close else { return nil }
    let inside = String(text[text.index(after: open)..<close])
    let parts = inside.components(separatedBy: "..")
    guard parts.count == 2, let lo = Double(parts[0].trimmingCharacters(in: .whitespaces)),
          let hi = Double(parts[1].trimmingCharacters(in: .whitespaces)), hi > lo else { return nil }
    return (lo, hi)
  }

  private static func defaultRange(for key: String, value: Double) -> (Double, Double) {
    let k = key.lowercased()
    if k.contains("radius") || k.contains("blur") { return (0.5, 25.0) }
    if k.contains("gamma") { return (0.2, 3.0) }
    if k.contains("strength") { return value <= 1.0 ? (0.0, 1.0) : (0.0, 10.0) }
    if k.contains("amount") { return (0.0, 250.0) }
    if k.contains("brightness") || k.contains("contrast") || k.contains("hue") || k.contains("saturation") || k.contains("lightness") {
      return (-100.0, 100.0)
    }
    if k.contains("black") || k.contains("white") { return (0.0, 255.0) }
    let span = max(10.0, abs(value) * 2.0)
    return (min(0.0, value - span), max(span, value + span))
  }

  private static func axonRange(for key: String, value: Double) -> (Double, Double) {
    switch key {
    case "paper_suppress", "line_dissolve", "metallic_tint", "strength": return (0.0, 1.0)
    case "amplitude": return (0.0, 48.0)
    case "frequency", "rib_freq", "cycles", "rings": return (0.4, 8.0)
    case "swirl", "bristle_freq": return (0.2, 3.5)
    case "stroke_len": return (4.0, 28.0)
    case "ridge", "emboss", "chroma_shift", "specular", "amount": return (0.0, 1.4)
    case "warmth": return (-0.6, 1.5)
    case "saturation": return (0.4, 2.2)
    case "prism": return (0.0, 16.0)
    case "contrast": return (-0.3, 0.8)
    default: return defaultRange(for: key, value: value)
    }
  }

  private static func humanLabel(_ key: String) -> String {
    var spaced = ""
    for (idx, ch) in key.enumerated() {
      if ch == "_" {
        spaced.append(" ")
      } else if idx > 0 && ch.isUppercase && !spaced.hasSuffix(" ") {
        spaced.append(" ")
        spaced.append(ch)
      } else {
        spaced.append(ch)
      }
    }
    return spaced.split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
  }
}

public enum ScriptStudioLibrary {
  public static func builtInItems() -> [ScriptStudioItem] {
    let vgSource = AxonSynthesizer.deriveLocal(from: "Make this look like Van Gogh").algorithmSource
    let lsdSource = AxonSynthesizer.deriveLocal(from: "Make this look like Van Gogh on LSD").algorithmSource
    let gigerSource = AxonSynthesizer.deriveLocal(from: "Change this to look like a combination of Van Gogh and Giger").algorithmSource

    let flowJSON: String = {
      let enc = JSONEncoder()
      enc.outputFormatting = [.prettyPrinted, .sortedKeys]
      let g = WorkflowFlowchartGraph.walkthroughCompleteGraph()
      return (try? enc.encode(g)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }()

    return [
      ScriptStudioItem(
        id: "builtin.action.vintage_glow",
        name: "Action: Vintage Warm Glow (.atn)",
        kind: .photoshopAction,
        subtitle: "Interactive Action with GUI sliders for blur, contrast & warm tone",
        source: """
        // @param blurRadius: number = 1.8 (0.5..12)
        // @param brightness: number = 14 (-60..80)
        // @param contrast: number = 28 (-50..100)
        var blurRadius = 1.8;
        var brightness = 14;
        var contrast = 28;
        var doc = app.activeDocument;
        doc.activeLayer.applyGaussianBlur(blurRadius);
        doc.activeLayer.adjustBrightnessContrast(brightness, contrast);
        """,
        isBuiltIn: true
      ),
      ScriptStudioItem(
        id: "builtin.action.crisp_portrait",
        name: "Action: Crisp Editorial Punch (.atn)",
        kind: .photoshopAction,
        subtitle: "Interactive Action: Levels polish + crisp Unsharp Mask",
        source: """
        // @param blackPoint: number = 10 (0..80)
        // @param gamma: number = 1.12 (0.4..2.4)
        // @param sharpenAmount: number = 85 (0..250)
        var blackPoint = 10;
        var gamma = 1.12;
        var sharpenAmount = 85;
        var doc = app.activeDocument;
        doc.activeLayer.adjustLevels(blackPoint, 245, gamma, 0, 255);
        doc.activeLayer.applyUnSharpMask(sharpenAmount, 1.4, 2);
        """,
        isBuiltIn: true
      ),
      ScriptStudioItem(
        id: "builtin.jsx.soft_glow",
        name: "ExtendScript: Soft Glow & Contrast (.jsx)",
        kind: .extendScript,
        subtitle: "Adobe Photoshop ExtendScript with auto-generated parameter GUI",
        source: """
        // @param blurRadius: number = 2.5 (0.5..20)
        // @param brightness: number = 12 (-80..80)
        // @param contrast: number = 34 (-80..100)
        // @param sharpenAmount: number = 65 (0..200)
        var blurRadius = 2.5;
        var brightness = 12;
        var contrast = 34;
        var sharpenAmount = 65;

        var doc = app.activeDocument;
        doc.activeLayer.applyGaussianBlur(blurRadius);
        doc.activeLayer.adjustBrightnessContrast(brightness, contrast);
        doc.activeLayer.applyUnSharpMask(sharpenAmount, 1.5, 2);
        """,
        isBuiltIn: true
      ),
      ScriptStudioItem(
        id: "builtin.jsx.monochrome",
        name: "ExtendScript: High-Contrast Monochrome (.jsx)",
        kind: .extendScript,
        subtitle: "Desaturate, boost film contrast, and optional invert toggle",
        source: """
        // @param brightness: number = 6 (-80..80)
        // @param contrast: number = 48 (-50..100)
        // @param invertOutput: bool = false
        var brightness = 6;
        var contrast = 48;
        var invertOutput = false;

        var doc = app.activeDocument;
        doc.activeLayer.desaturate();
        doc.activeLayer.adjustBrightnessContrast(brightness, contrast);
        if (invertOutput) {
          doc.activeLayer.invert();
        }
        """,
        isBuiltIn: true
      ),
      ScriptStudioItem(
        id: "builtin.axon.vangogh",
        name: "Axon Script: Van Gogh Starry Impasto (.axon)",
        kind: .axonKernel,
        subtitle: "Our compiled Axon pixel kernel with live impasto & palette GUI",
        source: vgSource,
        isBuiltIn: true
      ),
      ScriptStudioItem(
        id: "builtin.axon.vangogh_lsd",
        name: "Axon Script: Van Gogh on LSD (.axon)",
        kind: .axonKernel,
        subtitle: "Our compiled psychedelic Axon kernel with live warp & prism GUI",
        source: lsdSource,
        isBuiltIn: true
      ),
      ScriptStudioItem(
        id: "builtin.axon.vangogh_giger",
        name: "Axon Script: Van Gogh + Giger Biomech (.axon)",
        kind: .axonKernel,
        subtitle: "Hybrid biomechanical chrome relief + Starry Night gold sparks",
        source: gigerSource,
        isBuiltIn: true
      ),
      ScriptStudioItem(
        id: "builtin.flow.studio_glow",
        name: "Flowchart Script: Studio Glow + Variable (.flow.json)",
        kind: .workflowFlow,
        subtitle: "Our native Flowchart workflow with live Variable contrast_boost",
        source: flowJSON,
        isBuiltIn: true
      ),
    ]
  }
}
