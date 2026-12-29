import Foundation
import JavaScriptCore

public struct PhotoshopScriptReport: Codable, Sendable {
  public var ok: Bool
  public var returnValue: String
  public var stdout: [String]
  public var alerts: [String]
  public var actionsExecuted: Int
  public var error: String?
}

public struct ScriptUIWidget: Codable, Sendable {
  public var id: String
  public var type: String
  public var text: String
  public var value: Double
  public var boolValue: Bool
  public var minValue: Double
  public var maxValue: Double
  public var items: [String]
  public var selectedIndex: Int
  public var children: [ScriptUIWidget]

  public init(
    id: String, type: String, text: String = "", value: Double = 0, boolValue: Bool = false,
    minValue: Double = 0, maxValue: Double = 100, items: [String] = [], selectedIndex: Int = 0,
    children: [ScriptUIWidget] = []
  ) {
    self.id = id; self.type = type; self.text = text; self.value = value
    self.boolValue = boolValue; self.minValue = minValue; self.maxValue = maxValue
    self.items = items; self.selectedIndex = selectedIndex; self.children = children
  }
}

public struct ScriptUIResult: Sendable {
  public var code: Int
  public var textValues: [String: String]
  public var numValues: [String: Double]
  public var boolValues: [String: Bool]
  public var selectionIndices: [String: Int]

  public init(
    code: Int = 1, textValues: [String: String] = [:], numValues: [String: Double] = [:],
    boolValues: [String: Bool] = [:], selectionIndices: [String: Int] = [:]
  ) {
    self.code = code; self.textValues = textValues; self.numValues = numValues
    self.boolValues = boolValues; self.selectionIndices = selectionIndices
  }
}

public struct PhotoshopScriptHostBridge: Sendable {
  public var onAlert: (@Sendable (String) -> Void)?
  public var onConfirm: (@Sendable (String) -> Bool)?
  public var onPrompt: (@Sendable (String, String) -> String?)?
  public var onOpenFileDialog: (@Sendable (String, Bool) -> [String]?)?
  public var onSaveFileDialog: (@Sendable (String) -> String?)?
  public var onSelectFolderDialog: (@Sendable (String) -> String?)?
  public var onShowScriptUI: (@Sendable (String, [ScriptUIWidget]) -> ScriptUIResult)?
  public var onOpenDocument: (@Sendable (URL) throws -> CraftDocument)?
  public var onSaveDocument: (@Sendable (CraftDocument, URL, String, Int) throws -> Void)?
  public var onFlattenDocument: (@Sendable (CraftDocument) throws -> Surface)?

  public init(
    onAlert: (@Sendable (String) -> Void)? = nil,
    onConfirm: (@Sendable (String) -> Bool)? = nil,
    onPrompt: (@Sendable (String, String) -> String?)? = nil,
    onOpenFileDialog: (@Sendable (String, Bool) -> [String]?)? = nil,
    onSaveFileDialog: (@Sendable (String) -> String?)? = nil,
    onSelectFolderDialog: (@Sendable (String) -> String?)? = nil,
    onShowScriptUI: (@Sendable (String, [ScriptUIWidget]) -> ScriptUIResult)? = nil,
    onOpenDocument: (@Sendable (URL) throws -> CraftDocument)? = nil,
    onSaveDocument: (@Sendable (CraftDocument, URL, String, Int) throws -> Void)? = nil,
    onFlattenDocument: (@Sendable (CraftDocument) throws -> Surface)? = nil
  ) {
    self.onAlert = onAlert; self.onConfirm = onConfirm; self.onPrompt = onPrompt
    self.onOpenFileDialog = onOpenFileDialog; self.onSaveFileDialog = onSaveFileDialog
    self.onSelectFolderDialog = onSelectFolderDialog; self.onShowScriptUI = onShowScriptUI
    self.onOpenDocument = onOpenDocument; self.onSaveDocument = onSaveDocument
    self.onFlattenDocument = onFlattenDocument
  }
}

public struct PhotoshopScriptDocumentEntry: Sendable {
  public var id: UUID
  public var document: CraftDocument
  public var fileURL: URL?
  public var modified: Bool = false

  public init(id: UUID = UUID(), document: CraftDocument, fileURL: URL? = nil, modified: Bool = false) {
    self.id = id; self.document = document; self.fileURL = fileURL; self.modified = modified
  }
}

public enum PhotoshopScriptingEngine {
  public static func charIDToTypeID(_ s: String) -> Int32 {
    var bytes: [UInt8] = [0x20, 0x20, 0x20, 0x20]
    for (i, b) in s.utf8.prefix(4).enumerated() { bytes[i] = b }
    let u =
      (UInt32(bytes[0]) << 24)
      | (UInt32(bytes[1]) << 16)
      | (UInt32(bytes[2]) << 8)
      | UInt32(bytes[3])
    return Int32(bitPattern: u)
  }

  public static func typeIDToCharID(_ id: Int32) -> String {
    let u = UInt32(bitPattern: id)
    let bytes: [UInt8] = [
      UInt8((u >> 24) & 0xFF),
      UInt8((u >> 16) & 0xFF),
      UInt8((u >> 8) & 0xFF),
      UInt8(u & 0xFF),
    ]
    return String(bytes: bytes, encoding: .isoLatin1) ?? "    "
  }

  /// Resolves ExtendScript `#include`, `//@include`, and `#includepath` directives recursively
  /// with cycle protection, matching Adobe Photoshop ExtendScript preprocessor semantics.
  public static func preprocessIncludes(
    _ rawSource: String,
    baseDirectory: URL? = nil,
    extraSearchDirs: [URL] = [],
    visited: inout Set<String>
  ) throws -> String {
    var searchDirs = extraSearchDirs
    if let baseDirectory { searchDirs.insert(baseDirectory, at: 0) }
    var outLines: [String] = []
    let lines = rawSource.split(separator: "\n", omittingEmptySubsequences: false)
    for rawLine in lines {
      let line = String(rawLine)
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      if trimmed.hasPrefix("#includepath") || trimmed.hasPrefix("//@includepath") {
        let rest = trimmed
          .replacingOccurrences(of: "//@includepath", with: "")
          .replacingOccurrences(of: "#includepath", with: "")
          .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\"';")))
        for part in rest.split(separator: ";") {
          let p = String(part).trimmingCharacters(in: .whitespaces)
          if !p.isEmpty {
            let expanded = (p as NSString).expandingTildeInPath
            let url = expanded.hasPrefix("/")
              ? URL(fileURLWithPath: expanded)
              : (baseDirectory?.appendingPathComponent(expanded) ?? URL(fileURLWithPath: expanded))
            searchDirs.append(url)
          }
        }
        outLines.append("")
        continue
      }
      if trimmed.hasPrefix("#include") || trimmed.hasPrefix("//@include") {
        let rest = trimmed
          .replacingOccurrences(of: "//@include", with: "")
          .replacingOccurrences(of: "#include", with: "")
          .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\"';")))
        if let resolved = resolveScriptPath(rest, searchDirs: searchDirs) {
          let canonical = resolved.standardizedFileURL.path
          if !visited.contains(canonical) {
            visited.insert(canonical)
            let included = try String(contentsOf: resolved, encoding: .utf8)
            let expanded = try preprocessIncludes(
              included,
              baseDirectory: resolved.deletingLastPathComponent(),
              extraSearchDirs: searchDirs,
              visited: &visited
            )
            outLines.append(expanded)
          } else {
            outLines.append("")
          }
          continue
        } else {
          throw CraftError.invalid("ExtendScript #include file not found: \(rest)")
        }
      }
      if trimmed.hasPrefix("#") {
        // Strip `#target photoshop`, `#strict on`, `#script`, etc.
        outLines.append("")
      } else {
        outLines.append(line)
      }
    }
    return outLines.joined(separator: "\n")
  }

  private static func resolveScriptPath(_ rawPath: String, searchDirs: [URL]) -> URL? {
    let cleaned = (rawPath as NSString).expandingTildeInPath
    if cleaned.hasPrefix("/") {
      let url = URL(fileURLWithPath: cleaned)
      if FileManager.default.fileExists(atPath: url.path) { return url }
    }
    for dir in searchDirs {
      let candidate = dir.appendingPathComponent(cleaned)
      if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
    }
    let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(cleaned)
    if FileManager.default.fileExists(atPath: cwd.path) { return cwd }
    return nil
  }

  /// Convenience single-document entry point (100% backwards-compatible with existing callers).
  public static func run(
    script rawSource: String,
    scriptURL: URL? = nil,
    on document: inout CraftDocument,
    bridge: PhotoshopScriptHostBridge? = nil
  ) -> PhotoshopScriptReport {
    var entries = [PhotoshopScriptDocumentEntry(document: document)]
    var activeIndex = 0
    let report = run(
      script: rawSource,
      scriptURL: scriptURL,
      documents: &entries,
      activeIndex: &activeIndex,
      bridge: bridge
    )
    if !entries.isEmpty {
      document = entries[0].document
    }
    return report
  }

  /// Executes Photoshop ExtendScript (`.jsx`) or UXP (`require("photoshop")` / `batchPlay`)
  /// against a live multi-document workspace using Apple's JIT-compiled JavaScriptCore runtime.
  public static func run(
    script rawSource: String,
    scriptURL: URL? = nil,
    documents: inout [PhotoshopScriptDocumentEntry],
    activeIndex: inout Int,
    bridge: PhotoshopScriptHostBridge? = nil
  ) -> PhotoshopScriptReport {
    let baseDir = scriptURL?.deletingLastPathComponent()
    var visited: Set<String> = []
    if let scriptURL { visited.insert(scriptURL.standardizedFileURL.path) }
    let source: String
    do {
      source = try preprocessIncludes(rawSource, baseDirectory: baseDir, visited: &visited)
    } catch {
      return PhotoshopScriptReport(
        ok: false, returnValue: "", stdout: [], alerts: [], actionsExecuted: 0,
        error: error.localizedDescription
      )
    }

    guard let ctx = JSContext() else {
      return PhotoshopScriptReport(
        ok: false, returnValue: "", stdout: [], alerts: [], actionsExecuted: 0,
        error: "Failed to initialize JavaScriptCore context."
      )
    }

    var workingDocs = documents
    var curDocIdx = workingDocs.isEmpty ? -1 : min(max(0, activeIndex), workingDocs.count - 1)
    for i in workingDocs.indices where workingDocs[i].document.activeLayerID == nil {
      workingDocs[i].document.activeLayerID = workingDocs[i].document.layers.last?.id
    }

    var stdout: [String] = []
    var alerts: [String] = []
    var actionsExecuted = 0
    var jsError: String?
    var stringIDTable: [Int32: String] = [:]
    var reverseStringIDTable: [String: Int32] = [:]
    var nextStringID: Int32 = 0x0100_0000
    var openFileHandles: [Int: (url: URL, mode: String, lines: [String], cursor: Int, outText: String)] = [:]
    var nextFileHandle = 1

    ctx.exceptionHandler = { _, exception in
      jsError = exception?.toString() ?? "Unknown JavaScript exception"
    }

    func resolveTypeID(_ id: Int32) -> String {
      if let s = stringIDTable[id] { return s }
      return typeIDToCharID(id)
    }

    func docIndex(for idStr: String) -> Int? {
      if let uuid = UUID(uuidString: idStr),
        let idx = workingDocs.firstIndex(where: { $0.id == uuid })
      {
        return idx
      }
      if workingDocs.indices.contains(curDocIdx) { return curDocIdx }
      return nil
    }

    func markModified(_ idx: Int) {
      if workingDocs.indices.contains(idx) {
        workingDocs[idx].modified = true
      }
    }

    // ── Host bridge closures ──────────────────────────────────────────────────────────────
    let hostLog: @convention(block) (String) -> Void = { msg in
      stdout.append(msg)
    }
    let hostAlert: @convention(block) (String) -> Void = { msg in
      alerts.append(msg)
      stdout.append("[alert] \(msg)")
      bridge?.onAlert?(msg)
    }
    let hostConfirm: @convention(block) (String) -> Bool = { msg in
      stdout.append("[confirm] \(msg)")
      return bridge?.onConfirm?(msg) ?? true
    }
    let hostPrompt: @convention(block) (String, String) -> Any = { msg, def in
      stdout.append("[prompt] \(msg)")
      if let fn = bridge?.onPrompt {
        if let res = fn(msg, def) { return res }
        return NSNull()
      }
      return def
    }
    let hostEvalFile: @convention(block) (String) -> String = { rawPath in
      guard let url = resolveScriptPath(rawPath, searchDirs: baseDir.map { [$0] } ?? []),
        let text = try? String(contentsOf: url, encoding: .utf8)
      else {
        jsError = "$.evalFile: file not found: \(rawPath)"
        return ""
      }
      var nestedVisited = visited
      nestedVisited.insert(url.standardizedFileURL.path)
      let expanded = (try? preprocessIncludes(text, baseDirectory: url.deletingLastPathComponent(), visited: &nestedVisited)) ?? text
      let val = ctx.evaluateScript(expanded)
      return val?.toString() ?? ""
    }
    let hostCharID: @convention(block) (String) -> Int32 = { s in charIDToTypeID(s) }
    let hostStringID: @convention(block) (String) -> Int32 = { s in
      if s.utf8.count == 4 && s.allSatisfy({ $0.isASCII }) { return charIDToTypeID(s) }
      if let existing = reverseStringIDTable[s] { return existing }
      let id = nextStringID
      nextStringID += 1
      reverseStringIDTable[s] = id
      stringIDTable[id] = s
      return id
    }
    let hostTypeToChar: @convention(block) (Int32) -> String = { id in typeIDToCharID(id) }
    let hostTypeToString: @convention(block) (Int32) -> String = { id in resolveTypeID(id) }

    // ── Multi-document & layer inspection/mutation ────────────────────────────────────────
    let hostAllDocs: @convention(block) () -> [String: Any] = {
      let ids = workingDocs.map { $0.id.uuidString }
      let activeID = workingDocs.indices.contains(curDocIdx) ? workingDocs[curDocIdx].id.uuidString : ""
      return ["ids": ids, "activeID": activeID]
    }
    let hostSetActiveDoc: @convention(block) (String) -> Void = { idStr in
      if let idx = docIndex(for: idStr) { curDocIdx = idx }
    }
    let hostDocInfo: @convention(block) (String) -> [String: Any] = { idStr in
      guard let idx = docIndex(for: idStr) else {
        return ["id": "", "name": "", "width": 0, "height": 0, "resolution": 72.0, "activeLayerID": "", "layers": [], "fullName": ""]
      }
      let doc = workingDocs[idx].document
      let activeIdx =
        doc.activeLayerID.flatMap { aid in doc.layers.firstIndex(where: { $0.id == aid }) }
        ?? max(0, doc.layers.count - 1)
      let layers: [[String: Any]] = doc.layers.reversed().map { l in
        let isText: Bool
        let textContents: String
        let textSize: Double
        let textFont: String
        if case .text(let tc) = l.content {
          isText = true; textContents = tc.text; textSize = tc.size; textFont = tc.fontName
        } else {
          isText = false; textContents = ""; textSize = 24; textFont = "Helvetica"
        }
        let bw: Int
        let bh: Int
        if case .raster(let s) = l.content { bw = s.width; bh = s.height }
        else { bw = doc.width; bh = doc.height }
        return [
          "id": l.id.uuidString,
          "name": l.name,
          "visible": l.visible,
          "opacity": Double(l.opacity * 100.0),
          "blendMode": "\(l.blendMode)".uppercased(),
          "isBackgroundLayer": l.background == true,
          "isText": isText,
          "textContents": textContents,
          "textSize": textSize,
          "textFont": textFont,
          "bounds": [l.x, l.y, l.x + bw, l.y + bh],
        ]
      }
      return [
        "id": workingDocs[idx].id.uuidString,
        "name": doc.name,
        "width": doc.width,
        "height": doc.height,
        "resolution": doc.pixelsPerInch,
        "fullName": workingDocs[idx].fileURL?.path ?? "",
        "activeLayerID": doc.layers.indices.contains(activeIdx) ? doc.layers[activeIdx].id.uuidString : "",
        "layers": layers,
      ]
    }
    let hostAddDoc: @convention(block) (Double, Double, Double, String) -> String = { w, h, res, name in
      let iw = max(1, Int(w.rounded()))
      let ih = max(1, Int(h.rounded()))
      let docName = name.isEmpty ? "Untitled-\(workingDocs.count + 1)" : name
      if var doc = try? CraftDocument(width: iw, height: ih, depth: .u8, name: docName) {
        doc.resolution = max(1, res)
        let entry = PhotoshopScriptDocumentEntry(document: doc, modified: true)
        workingDocs.append(entry)
        curDocIdx = workingDocs.count - 1
        actionsExecuted += 1
        return entry.id.uuidString
      }
      return ""
    }
    let hostOpenDoc: @convention(block) (String) -> String = { path in
      let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
      do {
        let doc: CraftDocument
        if let loader = bridge?.onOpenDocument {
          doc = try loader(url)
        } else {
          let data = try Data(contentsOf: url)
          doc = try NativeArchive.decode(data)
        }
        let entry = PhotoshopScriptDocumentEntry(document: doc, fileURL: url, modified: false)
        workingDocs.append(entry)
        curDocIdx = workingDocs.count - 1
        actionsExecuted += 1
        return entry.id.uuidString
      } catch {
        jsError = "app.open(\(path)) failed: \(error.localizedDescription)"
        return ""
      }
    }
    let hostSaveDoc: @convention(block) (String, String, String, Int) -> Bool = { idStr, path, fmt, quality in
      guard let idx = docIndex(for: idStr) else { return false }
      let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
      do {
        if let saver = bridge?.onSaveDocument {
          try saver(workingDocs[idx].document, url, fmt, quality)
        } else {
          let data = try NativeArchive.encode(workingDocs[idx].document)
          try data.write(to: url)
        }
        workingDocs[idx].fileURL = url
        actionsExecuted += 1
        return true
      } catch {
        jsError = "doc.saveAs(\(path)) failed: \(error.localizedDescription)"
        return false
      }
    }
    let hostCloseDoc: @convention(block) (String) -> Void = { idStr in
      guard let idx = docIndex(for: idStr) else { return }
      workingDocs.remove(at: idx)
      curDocIdx = workingDocs.isEmpty ? -1 : min(curDocIdx, workingDocs.count - 1)
      actionsExecuted += 1
    }
    let hostDuplicateDoc: @convention(block) (String, String) -> String = { idStr, name in
      guard let idx = docIndex(for: idStr) else { return "" }
      var copyDoc = workingDocs[idx].document
      copyDoc.name = name.isEmpty ? "\(copyDoc.name) copy" : name
      let entry = PhotoshopScriptDocumentEntry(document: copyDoc, modified: true)
      workingDocs.append(entry)
      curDocIdx = workingDocs.count - 1
      actionsExecuted += 1
      return entry.id.uuidString
    }
    let hostDocOp: @convention(block) (String, String, [Any]) -> Bool = { idStr, op, args in
      guard let idx = docIndex(for: idStr) else { return false }
      switch op {
      case "flatten", "mergeVisibleLayers":
        let flat: Surface?
        if let flattenFn = bridge?.onFlattenDocument {
          flat = try? flattenFn(workingDocs[idx].document)
        } else {
          flat = fallbackFlatten(workingDocs[idx].document)
        }
        if let flat {
          var bg = Layer(name: "Background", content: .raster(flat))
          bg.background = true
          workingDocs[idx].document.layers = [bg]
          workingDocs[idx].document.activeLayerID = bg.id
          markModified(idx)
          actionsExecuted += 1
          return true
        }
      case "resizeImage":
        let doc = workingDocs[idx].document
        let reqW = (args.first as? Double).map { max(1, Int($0.rounded())) }
        let reqH = (args.dropFirst().first as? Double).map { max(1, Int($0.rounded())) }
        let tw: Int
        let th: Int
        switch (reqW, reqH) {
        case (let w?, let h?): tw = w; th = h
        case (let w?, nil): tw = w; th = max(1, Int((Double(doc.height) * Double(w) / Double(max(1, doc.width))).rounded()))
        case (nil, let h?): th = h; tw = max(1, Int((Double(doc.width) * Double(h) / Double(max(1, doc.height))).rounded()))
        default: tw = doc.width; th = doc.height
        }
        if let res = args.dropFirst(2).first as? Double, res > 0 {
          workingDocs[idx].document.resolution = res
        }
        for li in workingDocs[idx].document.layers.indices {
          if case .raster(let s) = workingDocs[idx].document.layers[li].content,
            let scaled = try? PhotoshopCalibratedEngine.resize(s, width: tw, height: th, method: .bicubic)
          {
            workingDocs[idx].document.layers[li].content = .raster(scaled)
          }
        }
        workingDocs[idx].document.width = tw
        workingDocs[idx].document.height = th
        workingDocs[idx].document.selection = nil
        workingDocs[idx].document.selectionMask = nil
        markModified(idx)
        actionsExecuted += 1
        return true
      case "resizeCanvas":
        let tw = max(1, Int((args.first as? Double ?? Double(workingDocs[idx].document.width)).rounded()))
        let th = max(1, Int((args.dropFirst().first as? Double ?? Double(workingDocs[idx].document.height)).rounded()))
        let dx = (tw - workingDocs[idx].document.width) / 2
        let dy = (th - workingDocs[idx].document.height) / 2
        for li in workingDocs[idx].document.layers.indices {
          workingDocs[idx].document.layers[li].x += dx
          workingDocs[idx].document.layers[li].y += dy
        }
        workingDocs[idx].document.width = tw
        workingDocs[idx].document.height = th
        markModified(idx)
        actionsExecuted += 1
        return true
      case "selectAll":
        let d = workingDocs[idx].document
        workingDocs[idx].document.selection = IntRect(x: 0, y: 0, width: d.width, height: d.height)
        workingDocs[idx].document.selectionMask = nil
        markModified(idx)
        return true
      case "deselect":
        workingDocs[idx].document.selection = nil
        workingDocs[idx].document.selectionMask = nil
        markModified(idx)
        return true
      case "selectRect":
        let x0 = Int((args.first as? Double ?? 0).rounded())
        let y0 = Int((args.dropFirst().first as? Double ?? 0).rounded())
        let x1 = Int((args.dropFirst(2).first as? Double ?? 0).rounded())
        let y1 = Int((args.dropFirst(3).first as? Double ?? 0).rounded())
        let rw = max(1, x1 - x0), rh = max(1, y1 - y0)
        workingDocs[idx].document.selection = IntRect(x: x0, y: y0, width: rw, height: rh)
        workingDocs[idx].document.selectionMask = nil
        markModified(idx)
        return true
      case "fillSelection":
        let r = Float((args.first as? Double ?? 0) / 255.0)
        let g = Float((args.dropFirst().first as? Double ?? 0) / 255.0)
        let b = Float((args.dropFirst(2).first as? Double ?? 0) / 255.0)
        let op = Float((args.dropFirst(3).first as? Double ?? 100.0) / 100.0)
        let fillColor = Pixel(r, g, b, op)
        if let lid = workingDocs[idx].document.activeLayerID,
          let lpos = workingDocs[idx].document.layers.firstIndex(where: { $0.id == lid })
        {
          let rect = workingDocs[idx].document.selection
            ?? IntRect(x: 0, y: 0, width: workingDocs[idx].document.width, height: workingDocs[idx].document.height)
          let lx = workingDocs[idx].document.layers[lpos].x
          let ly = workingDocs[idx].document.layers[lpos].y
          applyRasterInPlace(at: lpos, in: &workingDocs[idx].document) { s in
            let local = IntRect(x: rect.x - lx, y: rect.y - ly, width: rect.width, height: rect.height)
              .clipped(toWidth: s.width, height: s.height)
            guard local.width > 0, local.height > 0 else { return }
            try s.mapPixels(in: local) { _, _, cur in
              if op >= 1 { return Pixel(r, g, b, 1) }
              return Pixel(cur.r * (1 - op) + r * op, cur.g * (1 - op) + g * op, cur.b * (1 - op) + b * op, max(cur.a, fillColor.a))
            }
          }
          markModified(idx)
          actionsExecuted += 1
          return true
        }
      default: break
      }
      return false
    }

    let hostLayerMutate: @convention(block) (String, String, String, Any) -> Void = { docIDStr, idStr, prop, val in
      guard let didx = docIndex(for: docIDStr),
        let uuid = UUID(uuidString: idStr),
        let idx = workingDocs[didx].document.layers.firstIndex(where: { $0.id == uuid })
      else { return }
      switch prop {
      case "name":
        if let s = val as? String { workingDocs[didx].document.layers[idx].name = s; markModified(didx) }
      case "visible":
        if let b = val as? Bool { workingDocs[didx].document.layers[idx].visible = b; markModified(didx) }
      case "opacity":
        if let n = val as? Double {
          workingDocs[didx].document.layers[idx].opacity = Float(min(100.0, max(0.0, n)) / 100.0)
          markModified(didx)
        }
      case "blendMode":
        if let s = val as? String, let bm = mapScriptBlendMode(s) {
          workingDocs[didx].document.layers[idx].blendMode = bm
          markModified(didx)
        }
      case "kind":
        if let s = val as? String, s.uppercased().contains("TEXT") {
          var tc = TextContent(text: "Text")
          tc.layoutWidth = workingDocs[didx].document.width
          tc.layoutHeight = workingDocs[didx].document.height
          workingDocs[didx].document.layers[idx].content = .text(tc)
          markModified(didx)
        }
      case "textContents":
        if let s = val as? String, case .text(var tc) = workingDocs[didx].document.layers[idx].content {
          tc.text = s
          workingDocs[didx].document.layers[idx].content = .text(tc)
          markModified(didx)
        }
      case "textSize":
        if let n = val as? Double, case .text(var tc) = workingDocs[didx].document.layers[idx].content {
          tc.size = max(1, n)
          workingDocs[didx].document.layers[idx].content = .text(tc)
          markModified(didx)
        }
      case "textFont":
        if let s = val as? String, case .text(var tc) = workingDocs[didx].document.layers[idx].content {
          tc.fontName = s
          workingDocs[didx].document.layers[idx].content = .text(tc)
          markModified(didx)
        }
      case "setActive":
        workingDocs[didx].document.activeLayerID = uuid
      default: break
      }
    }

    let hostLayerOp: @convention(block) (String, String, String, [Any]) -> String = { docIDStr, idStr, op, args in
      guard let didx = docIndex(for: docIDStr) else { return "" }
      if op == "addLayer" {
        let d = workingDocs[didx].document
        if let surf = try? Surface(width: d.width, height: d.height, depth: d.depth) {
          let layer = Layer(name: "Layer \(d.layers.count + 1)", content: .raster(surf))
          workingDocs[didx].document.layers.append(layer)
          workingDocs[didx].document.activeLayerID = layer.id
          markModified(didx)
          actionsExecuted += 1
          return layer.id.uuidString
        }
        return ""
      }
      if op == "addGroup" {
        let d = workingDocs[didx].document
        let group = Layer(name: "Group \(d.layers.count + 1)", content: .group(.init()))
        workingDocs[didx].document.layers.append(group)
        workingDocs[didx].document.activeLayerID = group.id
        markModified(didx)
        actionsExecuted += 1
        return group.id.uuidString
      }

      let targetID = UUID(uuidString: idStr) ?? workingDocs[didx].document.activeLayerID
      guard let lid = targetID,
        let pos = workingDocs[didx].document.layers.firstIndex(where: { $0.id == lid })
      else { return "" }
      workingDocs[didx].document.activeLayerID = lid

      switch op {
      case "duplicate":
        var copy = workingDocs[didx].document.layers[pos]
        copy.id = UUID()
        copy.background = false
        copy.name = "\(copy.name) copy"
        workingDocs[didx].document.layers.insert(copy, at: pos + 1)
        workingDocs[didx].document.activeLayerID = copy.id
        markModified(didx)
        return copy.id.uuidString
      case "remove":
        if workingDocs[didx].document.layers.count > 1 {
          workingDocs[didx].document.layers.remove(at: pos)
          workingDocs[didx].document.activeLayerID = workingDocs[didx].document.layers.last?.id
          markModified(didx)
        }
        return ""
      case "translate":
        let dx = Int((args.first as? Double ?? 0).rounded())
        let dy = Int((args.dropFirst().first as? Double ?? 0).rounded())
        workingDocs[didx].document.layers[pos].x += dx
        workingDocs[didx].document.layers[pos].y += dy
        markModified(didx)
        return lid.uuidString
      case "invert":
        fastInvertLayer(at: pos, in: &workingDocs[didx].document)
        markModified(didx)
        return lid.uuidString
      case "desaturate":
        fastDesaturateLayer(at: pos, in: &workingDocs[didx].document)
        markModified(didx)
        return lid.uuidString
      case "applyGaussianBlur":
        var f = RasterFilter(.gaussianBlur)
        f.radius = max(0.1, args.first as? Double ?? 2.0)
        try? RasterFilterEngine.apply(f, to: lid, in: &workingDocs[didx].document)
        markModified(didx)
        return lid.uuidString
      case "applyUnSharpMask":
        var f = RasterFilter(.unsharpMask)
        f.amount = args.first as? Double ?? 100.0
        f.radius = max(0.1, args.dropFirst().first as? Double ?? 1.5)
        f.threshold = max(0.0, args.dropFirst(2).first as? Double ?? 0.0)
        try? RasterFilterEngine.apply(f, to: lid, in: &workingDocs[didx].document)
        markModified(didx)
        return lid.uuidString
      case "applyHighPass":
        var f = RasterFilter(.highPass)
        f.radius = max(0.1, args.first as? Double ?? 4.0)
        try? RasterFilterEngine.apply(f, to: lid, in: &workingDocs[didx].document)
        markModified(didx)
        return lid.uuidString
      case "applySharpen":
        try? RasterFilterEngine.apply(RasterFilter(.sharpen), to: lid, in: &workingDocs[didx].document)
        markModified(didx)
        return lid.uuidString
      case "applySharpenMore":
        try? RasterFilterEngine.apply(RasterFilter(.sharpenMore), to: lid, in: &workingDocs[didx].document)
        markModified(didx)
        return lid.uuidString
      case "applyMedianNoise":
        var f = RasterFilter(.median)
        f.radius = max(1.0, args.first as? Double ?? 2.0)
        try? RasterFilterEngine.apply(f, to: lid, in: &workingDocs[didx].document)
        markModified(didx)
        return lid.uuidString
      case "applyMotionBlur":
        var f = RasterFilter(.motionBlur)
        f.angle = args.first as? Double ?? 0.0
        f.distance = max(1.0, args.dropFirst().first as? Double ?? 10.0)
        try? RasterFilterEngine.apply(f, to: lid, in: &workingDocs[didx].document)
        markModified(didx)
        return lid.uuidString
      case "adjustBrightnessContrast":
        let br = Float((args.first as? Double ?? 0.0) / 100.0)
        let ct = Float((args.dropFirst().first as? Double ?? 0.0) / 100.0)
        try? PixelCommandEngine.adjust(lid, .brightnessContrast(br, ct), in: &workingDocs[didx].document)
        markModified(didx)
        return lid.uuidString
      default:
        return lid.uuidString
      }
    }

    let hostExecAction: @convention(block) (String, String) -> Int = { eventName, fieldsJSON in
      guard workingDocs.indices.contains(curDocIdx) else { return 0 }
      let eventID = normalizeEventID(eventName)
      var fields: [String: PsActionValue] = [:]
      if let data = fieldsJSON.data(using: .utf8),
        let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
      {
        for (k, v) in obj { fields[normalizeFieldKey(k)] = jsonToPsValue(v) }
      }
      if eventID == "Invr" || eventID == "invert" {
        if let lid = workingDocs[curDocIdx].document.activeLayerID,
          let pos = workingDocs[curDocIdx].document.layers.firstIndex(where: { $0.id == lid })
        {
          fastInvertLayer(at: pos, in: &workingDocs[curDocIdx].document)
          markModified(curDocIdx)
          actionsExecuted += 1
          return 1
        }
      } else if eventID == "Dstt" || eventID == "desaturate" {
        if let lid = workingDocs[curDocIdx].document.activeLayerID,
          let pos = workingDocs[curDocIdx].document.layers.firstIndex(where: { $0.id == lid })
        {
          fastDesaturateLayer(at: pos, in: &workingDocs[curDocIdx].document)
          markModified(curDocIdx)
          actionsExecuted += 1
          return 1
        }
      }
      let desc = PsActionDescriptor(name: "", classID: eventID, fields: fields)
      let step = AdobeATNStep(
        expanded: false, enabled: true, withDialog: false, dialogOptions: 0,
        eventID: eventID, displayName: eventName, descriptor: desc
      )
      let action = AdobeATNAction(
        functionKey: 0, shiftKey: false, commandKey: false, colorIndex: 0,
        name: "ExtendScript Action", expanded: false, steps: [step]
      )
      let rep = AdobeATNPlayer.play(action, on: &workingDocs[curDocIdx].document)
      markModified(curDocIdx)
      actionsExecuted += 1
      return rep.executedSteps
    }

    // ── File / Folder Disk I/O & Native Dialog Bridge ─────────────────────────────────────
    let hostFileOp: @convention(block) (String, [Any]) -> Any = { op, args in
      let fm = FileManager.default
      switch op {
      case "exists":
        let p = ((args.first as? String ?? "") as NSString).expandingTildeInPath
        return fm.fileExists(atPath: p)
      case "length":
        let p = ((args.first as? String ?? "") as NSString).expandingTildeInPath
        return (try? fm.attributesOfItem(atPath: p)[.size] as? Int) ?? 0
      case "open":
        let p = ((args.first as? String ?? "") as NSString).expandingTildeInPath
        let mode = (args.dropFirst().first as? String ?? "r").lowercased()
        let url = URL(fileURLWithPath: p)
        var lines: [String] = []
        if mode.hasPrefix("r") {
          guard let txt = try? String(contentsOf: url, encoding: .utf8) else { return 0 }
          lines = txt.components(separatedBy: .newlines)
        } else if mode.hasPrefix("a") {
          let existing = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
          let h = nextFileHandle; nextFileHandle += 1
          openFileHandles[h] = (url, mode, [], 0, existing)
          return h
        }
        let h = nextFileHandle; nextFileHandle += 1
        openFileHandles[h] = (url, mode, lines, 0, "")
        return h
      case "read":
        let h = args.first as? Int ?? 0
        guard var entry = openFileHandles[h] else { return "" }
        let full = entry.lines.dropFirst(entry.cursor).joined(separator: "\n")
        entry.cursor = entry.lines.count
        openFileHandles[h] = entry
        return full
      case "readln":
        let h = args.first as? Int ?? 0
        guard var entry = openFileHandles[h], entry.cursor < entry.lines.count else { return "" }
        let line = entry.lines[entry.cursor]
        entry.cursor += 1
        openFileHandles[h] = entry
        return line
      case "eof":
        let h = args.first as? Int ?? 0
        guard let entry = openFileHandles[h] else { return true }
        return entry.cursor >= entry.lines.count
      case "write":
        let h = args.first as? Int ?? 0
        let txt = args.dropFirst().first as? String ?? ""
        if var entry = openFileHandles[h] {
          entry.outText.append(txt)
          openFileHandles[h] = entry
          return true
        }
        return false
      case "close":
        let h = args.first as? Int ?? 0
        guard let entry = openFileHandles.removeValue(forKey: h) else { return false }
        if entry.mode.hasPrefix("w") || entry.mode.hasPrefix("a") {
          try? fm.createDirectory(at: entry.url.deletingLastPathComponent(), withIntermediateDirectories: true)
          return (try? entry.outText.write(to: entry.url, atomically: true, encoding: .utf8)) != nil
        }
        return true
      case "remove":
        let p = ((args.first as? String ?? "") as NSString).expandingTildeInPath
        return (try? fm.removeItem(atPath: p)) != nil
      case "copy":
        let src = ((args.first as? String ?? "") as NSString).expandingTildeInPath
        let dst = ((args.dropFirst().first as? String ?? "") as NSString).expandingTildeInPath
        try? fm.removeItem(atPath: dst)
        return (try? fm.copyItem(atPath: src, toPath: dst)) != nil
      case "mkdir":
        let p = ((args.first as? String ?? "") as NSString).expandingTildeInPath
        return (try? fm.createDirectory(atPath: p, withIntermediateDirectories: true)) != nil
      case "getFiles":
        let p = ((args.first as? String ?? "") as NSString).expandingTildeInPath
        let mask = args.dropFirst().first as? String ?? "*"
        guard let items = try? fm.contentsOfDirectory(atPath: p) else { return [] }
        let matched = items.sorted().compactMap { name -> [String: Any]? in
          guard !name.hasPrefix("."), globMatches(name, pattern: mask) else { return nil }
          let full = (p as NSString).appendingPathComponent(name)
          var isDir: ObjCBool = false
          fm.fileExists(atPath: full, isDirectory: &isDir)
          return ["path": full, "isFolder": isDir.boolValue]
        }
        return matched
      case "openDialog":
        let prompt = args.first as? String ?? "Open File"
        let multi = args.dropFirst().first as? Bool ?? false
        if let paths = bridge?.onOpenFileDialog?(prompt, multi) { return paths }
        return NSNull()
      case "saveDialog":
        let prompt = args.first as? String ?? "Save File"
        if let path = bridge?.onSaveFileDialog?(prompt) { return path }
        return NSNull()
      case "selectFolder":
        let prompt = args.first as? String ?? "Select Folder"
        if let path = bridge?.onSelectFolderDialog?(prompt) { return path }
        return NSNull()
      case "specialFolder":
        let kind = args.first as? String ?? "desktop"
        switch kind {
        case "desktop": return (NSHomeDirectory() as NSString).appendingPathComponent("Desktop")
        case "documents": return (NSHomeDirectory() as NSString).appendingPathComponent("Documents")
        case "temp": return NSTemporaryDirectory()
        case "current": return baseDir?.path ?? fm.currentDirectoryPath
        default: return NSHomeDirectory()
        }
      default:
        return NSNull()
      }
    }

    // ── Interactive ScriptUI Native Dialog Bridge ─────────────────────────────────────────
    let hostShowScriptUI: @convention(block) (String, String) -> [String: Any] = { title, treeJSON in
      guard let show = bridge?.onShowScriptUI,
        let data = treeJSON.data(using: .utf8),
        let widgets = try? JSONDecoder().decode([ScriptUIWidget].self, from: data)
      else {
        return ["code": 1, "text": [:], "num": [:], "bool": [:], "sel": [:]]
      }
      let res = show(title, widgets)
      return [
        "code": res.code,
        "text": res.textValues,
        "num": res.numValues,
        "bool": res.boolValues,
        "sel": res.selectionIndices,
      ]
    }

    ctx.setObject(hostLog, forKeyedSubscript: "__psLog" as NSString)
    ctx.setObject(hostAlert, forKeyedSubscript: "__psAlert" as NSString)
    ctx.setObject(hostConfirm, forKeyedSubscript: "__psConfirm" as NSString)
    ctx.setObject(hostPrompt, forKeyedSubscript: "__psPrompt" as NSString)
    ctx.setObject(hostEvalFile, forKeyedSubscript: "__psEvalFile" as NSString)
    ctx.setObject(hostCharID, forKeyedSubscript: "__psCharID" as NSString)
    ctx.setObject(hostStringID, forKeyedSubscript: "__psStringID" as NSString)
    ctx.setObject(hostTypeToChar, forKeyedSubscript: "__psTypeToChar" as NSString)
    ctx.setObject(hostTypeToString, forKeyedSubscript: "__psTypeToString" as NSString)
    ctx.setObject(hostAllDocs, forKeyedSubscript: "__psAllDocs" as NSString)
    ctx.setObject(hostSetActiveDoc, forKeyedSubscript: "__psSetActiveDoc" as NSString)
    ctx.setObject(hostDocInfo, forKeyedSubscript: "__psDocInfo" as NSString)
    ctx.setObject(hostAddDoc, forKeyedSubscript: "__psAddDoc" as NSString)
    ctx.setObject(hostOpenDoc, forKeyedSubscript: "__psOpenDoc" as NSString)
    ctx.setObject(hostSaveDoc, forKeyedSubscript: "__psSaveDoc" as NSString)
    ctx.setObject(hostCloseDoc, forKeyedSubscript: "__psCloseDoc" as NSString)
    ctx.setObject(hostDuplicateDoc, forKeyedSubscript: "__psDuplicateDoc" as NSString)
    ctx.setObject(hostDocOp, forKeyedSubscript: "__psDocOp" as NSString)
    ctx.setObject(hostLayerMutate, forKeyedSubscript: "__psLayerMutate" as NSString)
    ctx.setObject(hostLayerOp, forKeyedSubscript: "__psLayerOp" as NSString)
    ctx.setObject(hostExecAction, forKeyedSubscript: "__psExecAction" as NSString)
    ctx.setObject(hostFileOp, forKeyedSubscript: "__psFileOp" as NSString)
    ctx.setObject(hostShowScriptUI, forKeyedSubscript: "__psShowScriptUI" as NSString)
    ctx.setObject(scriptURL?.path ?? "", forKeyedSubscript: "__psScriptFile" as NSString)

    ctx.evaluateScript(photoshopDOMBootstrapJS)
    let evalSource: String
    if source.contains("require(\"photoshop\")") || source.contains("require('photoshop')") {
      evalSource = "(function(module, exports) {\n\(source)\n})({ exports: {} }, {});"
    } else {
      evalSource = source
    }
    let result = ctx.evaluateScript(evalSource)

    if let err = jsError {
      return PhotoshopScriptReport(
        ok: false, returnValue: "", stdout: stdout, alerts: alerts,
        actionsExecuted: actionsExecuted, error: err
      )
    }

    documents = workingDocs
    activeIndex = curDocIdx >= 0 ? curDocIdx : 0
    let retStr = result?.isUndefined == true ? "undefined" : (result?.toString() ?? "")
    return PhotoshopScriptReport(
      ok: true, returnValue: retStr, stdout: stdout, alerts: alerts,
      actionsExecuted: actionsExecuted, error: nil
    )
  }

  private static func globMatches(_ name: String, pattern: String) -> Bool {
    if pattern.isEmpty || pattern == "*" || pattern == "*.*" { return true }
    let escaped = NSRegularExpression.escapedPattern(for: pattern)
      .replacingOccurrences(of: "\\*", with: ".*")
      .replacingOccurrences(of: "\\?", with: ".")
    guard let re = try? NSRegularExpression(pattern: "^\(escaped)$", options: [.caseInsensitive]) else {
      return true
    }
    return re.firstMatch(in: name, range: NSRange(location: 0, length: name.utf16.count)) != nil
  }

  private static func fastInvertLayer(at index: Int, in doc: inout CraftDocument) {
    guard case .raster(let s) = doc.layers[index].content else { return }
    if s.depth == .u8, s.colorEncoding == .sRGB, s.width <= Surface.maximumDensePixels / max(1, s.height) {
      let w = s.width, h = s.height, total = w * h
      var rgba = [UInt8](repeating: 0, count: total * 4)
      rgba.withUnsafeMutableBufferPointer { buf in
        s.packRGBA8Parallel(into: buf.baseAddress!)
        nonisolated(unsafe) let ptr = buf.baseAddress!
        DispatchQueue.concurrentPerform(iterations: h) { y in
          let row = ptr.advanced(by: y * w * 4)
          for x in 0..<w {
            let o = x * 4
            row[o] = 255 &- row[o]
            row[o + 1] = 255 &- row[o + 1]
            row[o + 2] = 255 &- row[o + 2]
          }
        }
      }
      doc.layers[index].content = .raster(rgba.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: .sRGB)
      })
      return
    }
    applyRasterInPlace(at: index, in: &doc) { surf in
      surf.mapPixels { _, _, p in Pixel(1 - p.r, 1 - p.g, 1 - p.b, p.a) }
    }
  }

  private static func fastDesaturateLayer(at index: Int, in doc: inout CraftDocument) {
    guard case .raster(let s) = doc.layers[index].content else { return }
    if s.depth == .u8, s.colorEncoding == .sRGB, s.width <= Surface.maximumDensePixels / max(1, s.height) {
      let w = s.width, h = s.height, total = w * h
      var rgba = [UInt8](repeating: 0, count: total * 4)
      rgba.withUnsafeMutableBufferPointer { buf in
        s.packRGBA8Parallel(into: buf.baseAddress!)
        nonisolated(unsafe) let ptr = buf.baseAddress!
        DispatchQueue.concurrentPerform(iterations: h) { y in
          let row = ptr.advanced(by: y * w * 4)
          for x in 0..<w {
            let o = x * 4
            let r = Int(row[o]), g = Int(row[o + 1]), b = Int(row[o + 2])
            let gray = UInt8((max(r, max(g, b)) + min(r, min(g, b))) >> 1)
            row[o] = gray; row[o + 1] = gray; row[o + 2] = gray
          }
        }
      }
      doc.layers[index].content = .raster(rgba.withUnsafeBufferPointer {
        Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: .sRGB)
      })
      return
    }
    applyRasterInPlace(at: index, in: &doc) { surf in
      surf.mapPixels { _, _, p in
        let g = (max(p.r, max(p.g, p.b)) + min(p.r, min(p.g, p.b))) * 0.5
        return Pixel(g, g, g, p.a)
      }
    }
  }

  private static func fallbackFlatten(_ doc: CraftDocument) -> Surface? {
    guard var out = try? Surface(width: doc.width, height: doc.height, depth: doc.depth, fill: .clear) else {
      return nil
    }
    for layer in doc.layers where layer.visible {
      if case .raster(let s) = layer.content {
        let local = IntRect(x: layer.x, y: layer.y, width: s.width, height: s.height)
          .clipped(toWidth: doc.width, height: doc.height)
        guard local.width > 0, local.height > 0 else { continue }
        let op = layer.opacity
        try? out.mapPixels(in: local) { x, y, bg in
          let src = s.pixel(x: x - layer.x, y: y - layer.y)
          let sa = src.a * op
          if sa <= 0 { return bg }
          if sa >= 1 { return Pixel(src.r, src.g, src.b, 1) }
          let outA = sa + bg.a * (1 - sa)
          guard outA > 0 else { return .clear }
          let inv = 1 / outA
          return Pixel(
            (src.r * sa + bg.r * bg.a * (1 - sa)) * inv,
            (src.g * sa + bg.g * bg.a * (1 - sa)) * inv,
            (src.b * sa + bg.b * bg.a * (1 - sa)) * inv,
            outA
          )
        }
      }
    }
    return out
  }

  private static func applyRasterInPlace(
    at index: Int,
    in doc: inout CraftDocument,
    transform: (inout Surface) throws -> Void
  ) {
    if case .raster(var s) = doc.layers[index].content {
      if (try? transform(&s)) != nil { doc.layers[index].content = .raster(s) }
    }
  }

  private static func mapScriptBlendMode(_ name: String) -> BlendMode? {
    switch name.uppercased() {
    case "NORMAL": return .normal
    case "DISSOLVE": return .dissolve
    case "DARKEN": return .darken
    case "MULTIPLY": return .multiply
    case "COLORBURN": return .colorBurn
    case "LINEARBURN": return .linearBurn
    case "LIGHTEN": return .lighten
    case "SCREEN": return .screen
    case "COLORDODGE": return .colorDodge
    case "LINEARDODGE": return .linearDodge
    case "OVERLAY": return .overlay
    case "SOFTLIGHT": return .softLight
    case "HARDLIGHT": return .hardLight
    case "VIVIDLIGHT": return .vividLight
    case "LINEARLIGHT": return .linearLight
    case "PINLIGHT": return .pinLight
    case "HARDMIX": return .hardMix
    case "DIFFERENCE": return .difference
    case "EXCLUSION": return .exclusion
    case "SUBTRACT": return .subtract
    case "DIVIDE": return .divide
    case "HUE": return .hue
    case "SATURATION": return .saturation
    case "COLOR": return .color
    case "LUMINOSITY": return .luminosity
    default: return AdobeATNPlayer.mapBlendMode(name)
    }
  }

  private static func normalizeEventID(_ name: String) -> String {
    switch name {
    case "gaussianBlur": return "GsnB"
    case "unsharpMask": return "UnsM"
    case "highPass": return "HghP"
    case "boxBlur": return "boxBlur"
    case "invert": return "Invr"
    case "desaturate": return "Dstt"
    case "duplicate": return "Dplc"
    case "delete": return "Dlt "
    default: return name
    }
  }

  private static func normalizeFieldKey(_ key: String) -> String {
    switch key {
    case "radius": return "Rds "
    case "amount": return "Amnt"
    case "threshold": return "Thsh"
    case "name": return "Nm  "
    default: return key
    }
  }

  private static func jsonToPsValue(_ val: Any) -> PsActionValue {
    if let b = val as? Bool { return .bool(b) }
    if let n = val as? NSNumber { return .double(n.doubleValue) }
    if let s = val as? String { return .string(s) }
    if let dict = val as? [String: Any] {
      if let u = dict["_unit"] as? String, let v = dict["_value"] as? Double {
        let unit = u == "pixelsUnit" ? "#Pxl" : (u == "percentUnit" ? "#Prc" : u)
        return .unitFloat(unit: unit, value: v)
      }
      if let e = dict["_enum"] as? String, let v = dict["_value"] as? String {
        return .enumValue(typeID: e, value: v)
      }
      var fields: [String: PsActionValue] = [:]
      for (k, fv) in dict where k != "_obj" { fields[normalizeFieldKey(k)] = jsonToPsValue(fv) }
      return .descriptor(PsActionDescriptor(name: "", classID: dict["_obj"] as? String ?? "", fields: fields))
    }
    if let arr = val as? [Any] { return .list(arr.map(jsonToPsValue)) }
    return .bool(false)
  }

  private static let photoshopDOMBootstrapJS = """
  var $ = {
    version: "4.5.6",
    os: "Macintosh",
    fileName: __psScriptFile,
    writeln: function() { __psLog(Array.prototype.slice.call(arguments).join(" ")); },
    write: function() { __psLog(Array.prototype.slice.call(arguments).join(" ")); },
    evalFile: function(fileOrPath) {
      var p = (fileOrPath && fileOrPath.fsName) ? fileOrPath.fsName : String(fileOrPath);
      return __psEvalFile(p);
    },
    gc: function() {}
  };
  function alert(msg) { __psAlert(String(msg)); }
  function confirm(msg) { return !!__psConfirm(String(msg || "")); }
  function prompt(m, def) { return __psPrompt(String(m || ""), String(def || "")); }
  function charIDToTypeID(s) { return __psCharID(String(s)); }
  function stringIDToTypeID(s) { return __psStringID(String(s)); }
  function typeIDToCharID(id) { return __psTypeToChar(id | 0); }
  function typeIDToStringID(id) { return __psTypeToString(id | 0); }

  var DialogModes = { ALL: 1, ERROR: 2, NO: 3 };
  var Units = { PIXELS: 1, INCHES: 2, CM: 3, MM: 4, POINTS: 5, PICAS: 6, PERCENT: 7 };
  var NewDocumentMode = { RGB: "RGB", CMYK: "CMYK", GRAYSCALE: "GRAYSCALE", LAB: "LAB", BITMAP: "BITMAP" };
  var DocumentFill = { WHITE: "WHITE", BACKGROUNDCOLOR: "BACKGROUNDCOLOR", TRANSPARENT: "TRANSPARENT" };
  var SaveOptions = { SAVECHANGES: 1, DONOTSAVECHANGES: 2, PROMPTTOSAVECHANGES: 3 };
  var Extension = { NONE: 1, LOWERCASE: 2, UPPERCASE: 3 };
  var AnchorPosition = { TOPLEFT: 1, TOPCENTER: 2, TOPRIGHT: 3, MIDDLELEFT: 4, MIDDLECENTER: 5, MIDDLERIGHT: 6, BOTTOMLEFT: 7, BOTTOMCENTER: 8, BOTTOMRIGHT: 9 };
  var ResampleMethod = { NONE: 0, NEARESTNEIGHBOR: 1, BILINEAR: 2, BICUBIC: 3, BICUBICSMOOTHER: 4, BICUBICSHARPER: 5, AUTOMATIC: 6 };
  var LayerKind = { NORMAL: "NORMAL", TEXT: "TEXT", SOLIDFILL: "SOLIDFILL", GRADIENTFILL: "GRADIENTFILL", PATTERNFILL: "PATTERNFILL", SMARTOBJECT: "SMARTOBJECT" };
  var ElementPlacement = { INSIDE: 1, PLACEATBEGINNING: 2, PLACEATEND: 3, PLACEBEFORE: 4, PLACEAFTER: 5 };
  var BlendMode = {
    NORMAL: "NORMAL", DISSOLVE: "DISSOLVE", DARKEN: "DARKEN", MULTIPLY: "MULTIPLY",
    COLORBURN: "COLORBURN", LINEARBURN: "LINEARBURN", LIGHTEN: "LIGHTEN", SCREEN: "SCREEN",
    COLORDODGE: "COLORDODGE", LINEARDODGE: "LINEARDODGE", OVERLAY: "OVERLAY",
    SOFTLIGHT: "SOFTLIGHT", HARDLIGHT: "HARDLIGHT", VIVIDLIGHT: "VIVIDLIGHT",
    LINEARLIGHT: "LINEARLIGHT", PINLIGHT: "PINLIGHT", HARDMIX: "HARDMIX",
    DIFFERENCE: "DIFFERENCE", EXCLUSION: "EXCLUSION", SUBTRACT: "SUBTRACT",
    DIVIDE: "DIVIDE", HUE: "HUE", SATURATION: "SATURATION", COLOR: "COLOR", LUMINOSITY: "LUMINOSITY"
  };

  function UnitValue(v, u) {
    if (!(this instanceof UnitValue)) return new UnitValue(v, u);
    this.value = Number(v) || 0;
    this.type = u || "px";
  }
  UnitValue.prototype.as = function() { return this.value; };
  UnitValue.prototype.valueOf = function() { return this.value; };
  UnitValue.prototype.toString = function() { return this.value + " " + this.type; };

  function JPEGSaveOptions() { this._format = "jpg"; this.quality = 10; this.embedColorProfile = true; }
  function PNGSaveOptions() { this._format = "png"; this.compression = 6; this.interlaced = false; }
  function PhotoshopSaveOptions() { this._format = "psd"; this.layers = true; this.embedColorProfile = true; }
  function TiffSaveOptions() { this._format = "tiff"; this.layers = true; }
  function ExportOptionsSaveForWeb() { this._format = "jpg"; this.quality = 85; }

  // ── Full ExtendScript File & Folder Classes ─────────────────────────────────────────────
  function File(path) {
    if (!(this instanceof File)) return new File(path);
    var p = (path && path.fsName) ? path.fsName : String(path || "");
    this.fsName = p;
    this.fullName = p;
    this.encoding = "UTF-8";
    this._handle = 0;
    var parts = p.split("/");
    this.name = parts[parts.length - 1] || "";
    this.displayName = this.name;
    this.path = parts.slice(0, -1).join("/") || "/";
  }
  Object.defineProperties(File.prototype, {
    exists: { get: function() { return !!__psFileOp("exists", [this.fsName]); } },
    length: { get: function() { return Number(__psFileOp("length", [this.fsName]) || 0); } },
    parent: { get: function() { return new Folder(this.path); } },
    eof: { get: function() { return !!__psFileOp("eof", [this._handle]); } }
  });
  File.prototype.open = function(mode) {
    this._handle = Number(__psFileOp("open", [this.fsName, String(mode || "r")]) || 0);
    return this._handle > 0;
  };
  File.prototype.read = function() { return String(__psFileOp("read", [this._handle]) || ""); };
  File.prototype.readln = function() { return String(__psFileOp("readln", [this._handle]) || ""); };
  File.prototype.write = function(s) { return !!__psFileOp("write", [this._handle, String(s)]); };
  File.prototype.writeln = function(s) { return !!__psFileOp("write", [this._handle, String(s) + "\\n"]); };
  File.prototype.close = function() { var ok = !!__psFileOp("close", [this._handle]); this._handle = 0; return ok; };
  File.prototype.remove = function() { return !!__psFileOp("remove", [this.fsName]); };
  File.prototype.copy = function(dest) {
    var d = (dest && dest.fsName) ? dest.fsName : String(dest);
    return !!__psFileOp("copy", [this.fsName, d]);
  };
  File.prototype.toString = function() { return this.fsName; };
  File.encode = function(s) { return encodeURIComponent(String(s)); };
  File.decode = function(s) { return decodeURIComponent(String(s)); };
  File.openDialog = function(prompt, filter, multi) {
    var res = __psFileOp("openDialog", [String(prompt || "Open File"), !!multi]);
    if (!res) return null;
    if (multi) return res.map(function(p) { return new File(p); });
    return res.length > 0 ? new File(res[0]) : null;
  };
  File.saveDialog = function(prompt) {
    var res = __psFileOp("saveDialog", [String(prompt || "Save File")]);
    return res ? new File(res) : null;
  };

  function Folder(path) {
    if (!(this instanceof Folder)) return new Folder(path);
    var p = (path && path.fsName) ? path.fsName : String(path || "");
    this.fsName = p;
    this.fullName = p;
    var parts = p.split("/").filter(Boolean);
    this.name = parts[parts.length - 1] || "/";
    this.displayName = this.name;
  }
  Object.defineProperties(Folder.prototype, {
    exists: { get: function() { return !!__psFileOp("exists", [this.fsName]); } }
  });
  Folder.prototype.create = function() { return !!__psFileOp("mkdir", [this.fsName]); };
  Folder.prototype.getFiles = function(mask) {
    var strMask = (typeof mask === "string") ? mask : "*";
    var raw = __psFileOp("getFiles", [this.fsName, strMask]) || [];
    var out = [];
    for (var i = 0; i < raw.length; i++) {
      var item = raw[i].isFolder ? new Folder(raw[i].path) : new File(raw[i].path);
      if (typeof mask === "function") { if (mask(item)) out.push(item); }
      else if (mask instanceof RegExp) { if (mask.test(item.name)) out.push(item); }
      else out.push(item);
    }
    return out;
  };
  Folder.prototype.selectDlg = function(prompt) { return Folder.selectDialog(prompt); };
  Folder.prototype.toString = function() { return this.fsName; };
  Folder.selectDialog = function(prompt) {
    var res = __psFileOp("selectFolder", [String(prompt || "Select Folder")]);
    return res ? new Folder(res) : null;
  };
  Object.defineProperties(Folder, {
    desktop: { get: function() { return new Folder(__psFileOp("specialFolder", ["desktop"])); } },
    myDocuments: { get: function() { return new Folder(__psFileOp("specialFolder", ["documents"])); } },
    temp: { get: function() { return new Folder(__psFileOp("specialFolder", ["temp"])); } },
    current: { get: function() { return new Folder(__psFileOp("specialFolder", ["current"])); } }
  });

  // ── ActionManager ───────────────────────────────────────────────────────────────────────
  function ActionDescriptor() { this._fields = {}; }
  ActionDescriptor.prototype.putDouble = function(k, v) { this._fields[typeIDToStringID(k)] = v; };
  ActionDescriptor.prototype.putUnitDouble = function(k, u, v) {
    this._fields[typeIDToStringID(k)] = { _unit: typeIDToStringID(u), _value: v };
  };
  ActionDescriptor.prototype.putInteger = function(k, v) { this._fields[typeIDToStringID(k)] = v | 0; };
  ActionDescriptor.prototype.putBoolean = function(k, v) { this._fields[typeIDToStringID(k)] = !!v; };
  ActionDescriptor.prototype.putString = function(k, v) { this._fields[typeIDToStringID(k)] = String(v); };
  ActionDescriptor.prototype.putEnumerated = function(k, t, v) {
    this._fields[typeIDToStringID(k)] = { _enum: typeIDToStringID(t), _value: typeIDToStringID(v) };
  };
  ActionDescriptor.prototype.putObject = function(k, c, d) {
    var obj = Object.assign({ _obj: typeIDToStringID(c) }, d ? d._fields : {});
    this._fields[typeIDToStringID(k)] = obj;
  };
  ActionDescriptor.prototype.putReference = function() {};
  ActionDescriptor.prototype.putList = function() {};

  function ActionReference() { this._items = []; }
  ActionReference.prototype.putName = function(c, n) { this._items.push({ c: c, n: n }); };
  ActionReference.prototype.putEnumerated = function(c, t, v) { this._items.push({ c: c, t: t, v: v }); };
  ActionReference.prototype.putIndex = function(c, i) { this._items.push({ c: c, i: i }); };

  function ActionList() { this._items = []; }
  ActionList.prototype.putDouble = function(v) { this._items.push(v); };
  ActionList.prototype.putInteger = function(v) { this._items.push(v | 0); };

  function executeAction(eventID, desc, mode) {
    var ev = typeIDToStringID(eventID);
    var json = JSON.stringify(desc && desc._fields ? desc._fields : {});
    __psExecAction(ev, json);
  }

  function SolidColor() {
    this.rgb = { red: 0, green: 0, blue: 0, hexValue: "000000" };
  }

  // ── Photoshop Multi-Document & Layer DOM ────────────────────────────────────────────────
  function makeLayerProxy(docID, layerID) {
    var proxy = { _docID: docID, _id: layerID };
    var textItem = {};
    Object.defineProperties(textItem, {
      contents: {
        get: function() {
          var ls = __psDocInfo(docID).layers;
          for (var i = 0; i < ls.length; i++) if (ls[i].id === layerID) return ls[i].textContents;
          return "";
        },
        set: function(v) { __psLayerMutate(docID, layerID, "textContents", String(v)); }
      },
      size: {
        get: function() {
          var ls = __psDocInfo(docID).layers;
          for (var i = 0; i < ls.length; i++) if (ls[i].id === layerID) return ls[i].textSize;
          return 24;
        },
        set: function(v) { __psLayerMutate(docID, layerID, "textSize", Number(v)); }
      },
      font: {
        get: function() {
          var ls = __psDocInfo(docID).layers;
          for (var i = 0; i < ls.length; i++) if (ls[i].id === layerID) return ls[i].textFont;
          return "Helvetica";
        },
        set: function(v) { __psLayerMutate(docID, layerID, "textFont", String(v)); }
      }
    });
    Object.defineProperties(proxy, {
      name: {
        get: function() {
          var ls = __psDocInfo(docID).layers;
          for (var i = 0; i < ls.length; i++) if (ls[i].id === layerID) return ls[i].name;
          return "";
        },
        set: function(v) { __psLayerMutate(docID, layerID, "name", String(v)); }
      },
      visible: {
        get: function() {
          var ls = __psDocInfo(docID).layers;
          for (var i = 0; i < ls.length; i++) if (ls[i].id === layerID) return ls[i].visible;
          return true;
        },
        set: function(v) { __psLayerMutate(docID, layerID, "visible", !!v); }
      },
      opacity: {
        get: function() {
          var ls = __psDocInfo(docID).layers;
          for (var i = 0; i < ls.length; i++) if (ls[i].id === layerID) return ls[i].opacity;
          return 100;
        },
        set: function(v) { __psLayerMutate(docID, layerID, "opacity", Number(v)); }
      },
      blendMode: {
        get: function() {
          var ls = __psDocInfo(docID).layers;
          for (var i = 0; i < ls.length; i++) if (ls[i].id === layerID) return ls[i].blendMode;
          return "NORMAL";
        },
        set: function(v) { __psLayerMutate(docID, layerID, "blendMode", String(v)); }
      },
      kind: {
        get: function() {
          var ls = __psDocInfo(docID).layers;
          for (var i = 0; i < ls.length; i++) if (ls[i].id === layerID) return ls[i].isText ? "TEXT" : "NORMAL";
          return "NORMAL";
        },
        set: function(v) { __psLayerMutate(docID, layerID, "kind", String(v)); }
      },
      isBackgroundLayer: {
        get: function() {
          var ls = __psDocInfo(docID).layers;
          for (var i = 0; i < ls.length; i++) if (ls[i].id === layerID) return !!ls[i].isBackgroundLayer;
          return false;
        }
      },
      bounds: {
        get: function() {
          var ls = __psDocInfo(docID).layers;
          for (var i = 0; i < ls.length; i++) if (ls[i].id === layerID) return ls[i].bounds;
          return [0, 0, 0, 0];
        }
      },
      textItem: { get: function() { return textItem; } }
    });
    proxy.duplicate = function() { return makeLayerProxy(docID, __psLayerOp(docID, layerID, "duplicate", [])); };
    proxy.remove = function() { __psLayerOp(docID, layerID, "remove", []); };
    proxy.translate = function(dx, dy) { __psLayerOp(docID, layerID, "translate", [Number(dx) || 0, Number(dy) || 0]); };
    proxy.invert = function() { __psLayerOp(docID, layerID, "invert", []); };
    proxy.desaturate = function() { __psLayerOp(docID, layerID, "desaturate", []); };
    proxy.applyGaussianBlur = function(r) { __psLayerOp(docID, layerID, "applyGaussianBlur", [Number(r) || 2.0]); };
    proxy.applyUnSharpMask = function(a, r, t) { __psLayerOp(docID, layerID, "applyUnSharpMask", [Number(a) || 100, Number(r) || 1.5, Number(t) || 0]); };
    proxy.applyHighPass = function(r) { __psLayerOp(docID, layerID, "applyHighPass", [Number(r) || 4.0]); };
    proxy.applySharpen = function() { __psLayerOp(docID, layerID, "applySharpen", []); };
    proxy.applySharpenMore = function() { __psLayerOp(docID, layerID, "applySharpenMore", []); };
    proxy.applyMedianNoise = function(r) { __psLayerOp(docID, layerID, "applyMedianNoise", [Number(r) || 2]); };
    proxy.applyMotionBlur = function(a, d) { __psLayerOp(docID, layerID, "applyMotionBlur", [Number(a) || 0, Number(d) || 10]); };
    proxy.adjustBrightnessContrast = function(b, c) { __psLayerOp(docID, layerID, "adjustBrightnessContrast", [Number(b) || 0, Number(c) || 0]); };
    return proxy;
  }

  function makeLayersCollection(docID, isGroups) {
    var base = {
      add: function() {
        var id = __psLayerOp(docID, "", isGroups ? "addGroup" : "addLayer", []);
        return makeLayerProxy(docID, id);
      },
      getByName: function(name) {
        var ls = __psDocInfo(docID).layers;
        for (var i = 0; i < ls.length; i++) if (ls[i].name === name) return makeLayerProxy(docID, ls[i].id);
        return null;
      }
    };
    return new Proxy(base, {
      get: function(target, prop) {
        if (prop === "length") return __psDocInfo(docID).layers.length;
        if (typeof prop === "string" && /^\\d+$/.test(prop)) {
          var ls = __psDocInfo(docID).layers;
          var idx = parseInt(prop, 10);
          return (idx >= 0 && idx < ls.length) ? makeLayerProxy(docID, ls[idx].id) : undefined;
        }
        return target[prop];
      }
    });
  }

  function makeDocumentProxy(docID) {
    var doc = { _id: docID };
    var sel = {
      selectAll: function() { __psDocOp(docID, "selectAll", []); },
      deselect: function() { __psDocOp(docID, "deselect", []); },
      select: function(region) {
        if (!Array.isArray(region) || region.length < 2) return;
        var minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
        for (var i = 0; i < region.length; i++) {
          var pt = region[i];
          if (pt[0] < minX) minX = pt[0]; if (pt[0] > maxX) maxX = pt[0];
          if (pt[1] < minY) minY = pt[1]; if (pt[1] > maxY) maxY = pt[1];
        }
        __psDocOp(docID, "selectRect", [minX, minY, maxX, maxY]);
      },
      fill: function(color, mode, opacity) {
        var rgb = (color && color.rgb) ? color.rgb : { red: 0, green: 0, blue: 0 };
        __psDocOp(docID, "fillSelection", [Number(rgb.red) || 0, Number(rgb.green) || 0, Number(rgb.blue) || 0, opacity !== undefined ? Number(opacity) : 100]);
      }
    };
    Object.defineProperties(doc, {
      name: { get: function() { return __psDocInfo(docID).name; } },
      width: { get: function() { return __psDocInfo(docID).width; } },
      height: { get: function() { return __psDocInfo(docID).height; } },
      resolution: { get: function() { return __psDocInfo(docID).resolution; } },
      fullName: { get: function() { return new File(__psDocInfo(docID).fullName); } },
      selection: { get: function() { return sel; } },
      activeLayer: {
        get: function() { return makeLayerProxy(docID, __psDocInfo(docID).activeLayerID); },
        set: function(layer) { if (layer && layer._id) __psLayerMutate(docID, layer._id, "setActive", true); }
      },
      artLayers: { get: function() { return makeLayersCollection(docID, false); } },
      layerSets: { get: function() { return makeLayersCollection(docID, true); } },
      layers: { get: function() { return makeLayersCollection(docID, false); } }
    });
    doc.flatten = function() { __psDocOp(docID, "flatten", []); };
    doc.mergeVisibleLayers = function() { __psDocOp(docID, "mergeVisibleLayers", []); };
    doc.resizeImage = function(w, h, res) { __psDocOp(docID, "resizeImage", [w != null ? Number(w) : null, h != null ? Number(h) : null, res != null ? Number(res) : null]); };
    doc.resizeCanvas = function(w, h) { __psDocOp(docID, "resizeCanvas", [Number(w) || doc.width, Number(h) || doc.height]); };
    doc.duplicate = function(name) { return makeDocumentProxy(__psDuplicateDoc(docID, String(name || ""))); };
    doc.close = function() { __psCloseDoc(docID); };
    doc.saveAs = function(file, opts) {
      var p = (file && file.fsName) ? file.fsName : String(file);
      var fmt = (opts && opts._format) ? opts._format : "";
      var q = (opts && opts.quality) ? Number(opts.quality) : 10;
      return !!__psSaveDoc(docID, p, fmt, q);
    };
    return doc;
  }

  var documentsCollection = new Proxy({
    add: function(w, h, res, name) {
      var id = __psAddDoc(Number(w) || 800, Number(h) || 600, Number(res) || 72, String(name || ""));
      return makeDocumentProxy(id);
    },
    getByName: function(name) {
      var ids = __psAllDocs().ids;
      for (var i = 0; i < ids.length; i++) {
        if (__psDocInfo(ids[i]).name === name) return makeDocumentProxy(ids[i]);
      }
      return null;
    }
  }, {
    get: function(target, prop) {
      if (prop === "length") return __psAllDocs().ids.length;
      if (typeof prop === "string" && /^\\d+$/.test(prop)) {
        var ids = __psAllDocs().ids;
        var idx = parseInt(prop, 10);
        return (idx >= 0 && idx < ids.length) ? makeDocumentProxy(ids[idx]) : undefined;
      }
      return target[prop];
    }
  });

  var app = {
    name: "Photato (Adobe Photoshop 27.2.0 Compatible)",
    version: "27.2.0",
    preferences: { rulerUnits: Units.PIXELS, typeUnits: Units.POINTS },
    displayDialogs: DialogModes.ALL,
    foregroundColor: new SolidColor(),
    backgroundColor: new SolidColor(),
    documents: documentsCollection,
    open: function(file) {
      var p = (file && file.fsName) ? file.fsName : String(file);
      var id = __psOpenDoc(p);
      return id ? makeDocumentProxy(id) : null;
    },
    charIDToTypeID: charIDToTypeID,
    stringIDToTypeID: stringIDToTypeID,
    typeIDToCharID: typeIDToCharID,
    typeIDToStringID: typeIDToStringID,
    executeAction: executeAction
  };
  Object.defineProperty(app, "activeDocument", {
    get: function() {
      var activeID = __psAllDocs().activeID;
      return activeID ? makeDocumentProxy(activeID) : null;
    },
    set: function(doc) {
      if (doc && doc._id) __psSetActiveDoc(doc._id);
    }
  });

  // ── Real Interactive ScriptUI (Window + Nested Containers + Live Sync) ──────────────────
  var __suiSeq = 1;
  function makeScriptUIWidget(kind, label, extra1, extra2) {
    var id = "w" + (__suiSeq++);
    var t = String(kind || "statictext").toLowerCase();
    var ctrl = {
      _id: id,
      type: t,
      text: (typeof label === "string") ? label : "",
      value: (t === "slider") ? (Number(label) || 0) : (t === "checkbox" || t === "radiobutton" ? false : 0),
      minvalue: (t === "slider" && extra1 !== undefined) ? Number(extra1) : 0,
      maxvalue: (t === "slider" && extra2 !== undefined) ? Number(extra2) : 100,
      items: Array.isArray(label) ? label.map(function(s, i) { return { text: String(s), index: i }; }) : [],
      selection: null,
      children: [],
      orientation: "column",
      alignChildren: "left",
      onClick: null,
      onChange: null
    };
    if (ctrl.items.length > 0) ctrl.selection = ctrl.items[0];
    ctrl.add = function(childKind, bounds, childLabel, a1, a2) {
      var c = makeScriptUIWidget(childKind, childLabel, a1, a2);
      this.children.push(c);
      return c;
    };
    return ctrl;
  }
  function serializeWidgetTree(children) {
    return children.map(function(c) {
      var selIdx = (c.selection && typeof c.selection.index === "number") ? c.selection.index : (typeof c.selection === "number" ? c.selection : 0);
      return {
        id: c._id,
        type: c.type,
        text: String(c.text || ""),
        value: typeof c.value === "number" ? c.value : 0,
        boolValue: typeof c.value === "boolean" ? c.value : false,
        minValue: Number(c.minvalue || 0),
        maxValue: Number(c.maxvalue || 100),
        items: (c.items || []).map(function(it) { return it.text; }),
        selectedIndex: selIdx,
        children: serializeWidgetTree(c.children || [])
      };
    });
  }
  function syncWidgetTree(children, res) {
    for (var i = 0; i < children.length; i++) {
      var c = children[i];
      if (res.text && res.text[c._id] !== undefined) c.text = res.text[c._id];
      if (c.type === "checkbox" || c.type === "radiobutton") {
        if (res.bool && res.bool[c._id] !== undefined) c.value = !!res.bool[c._id];
      } else if (c.type === "slider") {
        if (res.num && res.num[c._id] !== undefined) c.value = Number(res.num[c._id]);
      } else if (c.type === "dropdownlist" || c.type === "listbox") {
        if (res.sel && res.sel[c._id] !== undefined) {
          var idx = Number(res.sel[c._id]);
          c.selection = (c.items && c.items[idx]) ? c.items[idx] : { text: "", index: idx };
        }
      }
      if (c.children && c.children.length > 0) syncWidgetTree(c.children, res);
    }
  }
  function Window(type, title) {
    this.type = type || "dialog";
    this.text = title || "Script Dialog";
    this.children = [];
    this.orientation = "column";
    this.alignChildren = "left";
    this.add = function(kind, bounds, label, a1, a2) {
      var ctrl = makeScriptUIWidget(kind, label, a1, a2);
      this.children.push(ctrl);
      return ctrl;
    };
    this.show = function() {
      var treeJSON = JSON.stringify(serializeWidgetTree(this.children));
      var res = __psShowScriptUI(String(this.text || "Script Dialog"), treeJSON);
      syncWidgetTree(this.children, res || {});
      return (res && typeof res.code === "number") ? res.code : 1;
    };
    this.close = function() {};
    this.center = function() {};
  }

  function require(mod) {
    if (mod === "photoshop") {
      return {
        app: app,
        core: { executeAsModal: function(fn) { return fn(); } },
        imaging: {
          getPixels: function() {
            var d = app.activeDocument;
            return { imageData: { width: d ? d.width : 0, height: d ? d.height : 0, components: 4 } };
          },
          putPixels: function() {}
        },
        action: {
          batchPlay: function(descs) {
            var out = [];
            for (var i = 0; i < descs.length; i++) {
              var d = descs[i] || {};
              var obj = d._obj || "";
              var executed = __psExecAction(obj, JSON.stringify(d));
              out.push({ _obj: obj, executed: executed });
            }
            return out;
          }
        }
      };
    }
    if (mod === "uxp") {
      return {
        storage: {
          localFileSystem: {
            getTemporaryFolder: function() {
              return { nativePath: "/tmp", isFolder: true, createFile: function(n) { return { nativePath: "/tmp/" + n, isFile: true, write: function(s) { var f = new File("/tmp/" + n); f.open("w"); f.write(s); f.close(); }, read: function() { var f = new File("/tmp/" + n); f.open("r"); var s = f.read(); f.close(); return s; } }; } };
            },
            getEntryWithUrl: function(u) {
              var p = String(u).replace("file://", "");
              return { nativePath: p, isFile: true, write: function(s) { var f = new File(p); f.open("w"); f.write(s); f.close(); }, read: function() { var f = new File(p); f.open("r"); var s = f.read(); f.close(); return s; } };
            }
          }
        }
      };
    }
    return {};
  }
  """
}
