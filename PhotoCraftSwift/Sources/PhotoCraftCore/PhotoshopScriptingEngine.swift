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
  public var onSelectSubject: (@Sendable (CraftDocument, UUID, Bool) throws -> SelectionMask)?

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
    onFlattenDocument: (@Sendable (CraftDocument) throws -> Surface)? = nil,
    onSelectSubject: (@Sendable (CraftDocument, UUID, Bool) throws -> SelectionMask)? = nil
  ) {
    self.onAlert = onAlert; self.onConfirm = onConfirm; self.onPrompt = onPrompt
    self.onOpenFileDialog = onOpenFileDialog; self.onSaveFileDialog = onSaveFileDialog
    self.onSelectFolderDialog = onSelectFolderDialog; self.onShowScriptUI = onShowScriptUI
    self.onOpenDocument = onOpenDocument; self.onSaveDocument = onSaveDocument
    self.onFlattenDocument = onFlattenDocument; self.onSelectSubject = onSelectSubject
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
    var hiresTimerLast = CFAbsoluteTimeGetCurrent()
    // Lightweight selection history snapshots for ExtendScript `doc.activeHistoryState`
    var selectionHistory: [(rect: IntRect?, mask: SelectionMask?, fast: (w: Int, h: Int, bytes: [UInt8])?)] = [(nil, nil, nil)]
    var docHistoryToken: [UUID: Int] = [:]
    // High-speed dense coverage cache for huge selections (e.g. 14000x14000 = 196 MP)
    var fastSelBytes: [UUID: (w: Int, h: Int, bytes: [UInt8])] = [:]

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
    let hostHiresTimer: @convention(block) () -> Double = {
      let now = CFAbsoluteTimeGetCurrent()
      let us = (now - hiresTimerLast) * 1_000_000.0
      hiresTimerLast = now
      return us
    }
    let hostHistoryOp: @convention(block) (String, String, Int) -> Int = { idStr, op, tok in
      guard let idx = docIndex(for: idStr) else { return 0 }
      let uid = workingDocs[idx].id
      if op == "get" {
        return docHistoryToken[uid] ?? 0
      } else if op == "set", selectionHistory.indices.contains(tok) {
        let snap = selectionHistory[tok]
        workingDocs[idx].document.selection = snap.rect
        workingDocs[idx].document.selectionMask = snap.mask
        if let f = snap.fast {
          fastSelBytes[uid] = f
        } else {
          fastSelBytes.removeValue(forKey: uid)
        }
        docHistoryToken[uid] = tok
        markModified(idx)
        return tok
      }
      return docHistoryToken[uid] ?? 0
    }
    let hostSelBounds: @convention(block) (String) -> Any = { idStr in
      guard let idx = docIndex(for: idStr) else { return NSNull() }
      let uid = workingDocs[idx].id
      if let fast = fastSelBytes[uid] {
        if let b = fastSelectionBounds(fast.bytes, width: fast.w, height: fast.h) {
          return [b.x, b.y, b.x + b.width, b.y + b.height]
        }
        return NSNull()
      }
      let doc = workingDocs[idx].document
      if let m = doc.selectionMask, let b = m.bounds {
        return [b.x, b.y, b.x + b.width, b.y + b.height]
      }
      if let r = doc.selection, r.width > 0, r.height > 0 {
        return [r.x, r.y, r.x + r.width, r.y + r.height]
      }
      return NSNull()
    }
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

    // ── Apple Silicon GPU-Resident Single-CommandBuffer Batching State ───────────────────
    var nextSurfaceKey: UInt64 = 1
    var layerSurfaceKey: [UUID: UInt64] = [:]
    func surfaceKey(for lid: UUID) -> UInt64 {
      if let k = layerSurfaceKey[lid] { return k }
      let k = nextSurfaceKey
      nextSurfaceKey &+= 1
      layerSurfaceKey[lid] = k
      return k
    }
    func bumpSurfaceKey(for lid: UUID) {
      let k = nextSurfaceKey
      nextSurfaceKey &+= 1
      layerSurfaceKey[lid] = k
    }
    var pendingGpuBatch: (docIdx: Int, layerID: UUID, sourceKey: UInt64, ops: [MetalComputeEngine.GpuBatchOp])? = nil

    func flushGpuBatch(writeback: Bool) {
      guard let batch = pendingGpuBatch else { return }
      pendingGpuBatch = nil
      guard !batch.ops.isEmpty,
            workingDocs.indices.contains(batch.docIdx),
            let pos = workingDocs[batch.docIdx].document.layers.firstIndex(where: { $0.id == batch.layerID }),
            case .raster(let src) = workingDocs[batch.docIdx].document.layers[pos].content else { return }
      if let updated = MetalComputeEngine.shared.executeBatch(
        sourceSurface: src, sourceKey: batch.sourceKey, ops: batch.ops, writeback: writeback) {
        workingDocs[batch.docIdx].document.layers[pos].content = .raster(updated)
        bumpSurfaceKey(for: batch.layerID)
        markModified(batch.docIdx)
      }
    }

    func tryEnqueueGpuOp(docIdx: Int, layerID: UUID, op: MetalComputeEngine.GpuBatchOp) -> Bool {
      guard MetalComputeEngine.shared.supportsBatchOp(op),
            workingDocs.indices.contains(docIdx),
            workingDocs[docIdx].document.selection == nil,
            workingDocs[docIdx].document.selectionMask == nil,
            let pos = workingDocs[docIdx].document.layers.firstIndex(where: { $0.id == layerID }),
            case .raster(let src) = workingDocs[docIdx].document.layers[pos].content,
            src.depth == .u8, src.width > 0, src.height > 0,
            MetalComputeEngine.shouldUseGPU(pixelCount: src.width * src.height) else { return false }
      if let cur = pendingGpuBatch, cur.docIdx == docIdx && cur.layerID == layerID {
        pendingGpuBatch?.ops.append(op)
      } else {
        flushGpuBatch(writeback: true)
        pendingGpuBatch = (docIdx: docIdx, layerID: layerID, sourceKey: surfaceKey(for: layerID), ops: [op])
      }
      return true
    }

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
      flushGpuBatch(writeback: true)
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
      flushGpuBatch(writeback: true)
      guard let idx = docIndex(for: idStr) else { return }
      workingDocs.remove(at: idx)
      curDocIdx = workingDocs.isEmpty ? -1 : min(curDocIdx, workingDocs.count - 1)
      actionsExecuted += 1
    }
    let hostDuplicateDoc: @convention(block) (String, String) -> String = { idStr, name in
      flushGpuBatch(writeback: true)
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
      flushGpuBatch(writeback: true)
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
        fastSelBytes.removeValue(forKey: workingDocs[idx].id)
        markModified(idx)
        return true
      case "deselect":
        let uid = workingDocs[idx].id
        let hasSel = fastSelBytes[uid] != nil || workingDocs[idx].document.selection != nil || workingDocs[idx].document.selectionMask != nil
        if hasSel {
          let prevTok = docHistoryToken[uid] ?? 0
          if selectionHistory.indices.contains(prevTok) {
            selectionHistory[prevTok] = (workingDocs[idx].document.selection, workingDocs[idx].document.selectionMask, fastSelBytes[uid])
          }
          let newTok = selectionHistory.count
          selectionHistory.append((nil, nil, nil))
          docHistoryToken[uid] = newTok
        }
        workingDocs[idx].document.selection = nil
        workingDocs[idx].document.selectionMask = nil
        fastSelBytes.removeValue(forKey: uid)
        markModified(idx)
        return true
      case "invertSelection":
        let uid = workingDocs[idx].id
        let d = workingDocs[idx].document
        var bytes = extractSelectionBytes(doc: d, fast: fastSelBytes[uid])
        invertBytesParallel(&bytes)
        fastSelBytes[uid] = (d.width, d.height, bytes)
        workingDocs[idx].document.selection = IntRect(x: 0, y: 0, width: d.width, height: d.height)
        workingDocs[idx].document.selectionMask = nil
        markModified(idx)
        return true
      case "expandSelection", "contractSelection":
        let uid = workingDocs[idx].id
        let d = workingDocs[idx].document
        let radius = max(0.0, args.first as? Double ?? 1.0)
        let contract = (op == "contractSelection")
        let srcBytes = extractSelectionBytes(doc: d, fast: fastSelBytes[uid])
        let outBytes = expandBytesParallel(srcBytes, width: d.width, height: d.height, radius: contract ? -radius : radius)
        fastSelBytes[uid] = (d.width, d.height, outBytes)
        workingDocs[idx].document.selection = IntRect(x: 0, y: 0, width: d.width, height: d.height)
        workingDocs[idx].document.selectionMask = nil
        markModified(idx)
        return true
      case "selectRect":
        let x0 = Int((args.first as? Double ?? 0).rounded())
        let y0 = Int((args.dropFirst().first as? Double ?? 0).rounded())
        let x1 = Int((args.dropFirst(2).first as? Double ?? 0).rounded())
        let y1 = Int((args.dropFirst(3).first as? Double ?? 0).rounded())
        let rw = max(1, x1 - x0), rh = max(1, y1 - y0)
        fastSelBytes.removeValue(forKey: workingDocs[idx].id)
        workingDocs[idx].document.selection = IntRect(x: x0, y: y0, width: rw, height: rh)
        workingDocs[idx].document.selectionMask = nil
        markModified(idx)
        return true
      case "fillSelection":
        let uid = workingDocs[idx].id
        let r8 = UInt8(min(255, max(0, Int((args.first as? Double ?? 0).rounded()))))
        let g8 = UInt8(min(255, max(0, Int((args.dropFirst().first as? Double ?? 0).rounded()))))
        let b8 = UInt8(min(255, max(0, Int((args.dropFirst(2).first as? Double ?? 0).rounded()))))
        let opPct = min(100.0, max(0.0, args.dropFirst(3).first as? Double ?? 100.0))
        let op8 = UInt32(min(255, max(0, Int((opPct * 255.0 / 100.0).rounded()))))
        if let lid = workingDocs[idx].document.activeLayerID,
          let lpos = workingDocs[idx].document.layers.firstIndex(where: { $0.id == lid })
        {
          let doc = workingDocs[idx].document
          let fastMask = fastSelBytes[uid]
          if case .raster(let src) = doc.layers[lpos].content, src.depth == .u8,
            doc.layers[lpos].x == 0, doc.layers[lpos].y == 0
          {
            let w = src.width, h = src.height
            var packed = [UInt8](repeating: 0, count: w * h * 4)
            packed.withUnsafeMutableBufferPointer { src.packRGBA8Parallel(into: $0.baseAddress!) }
            let selRect = doc.selection ?? IntRect(x: 0, y: 0, width: w, height: h)
            packed.withUnsafeMutableBufferPointer { dstBuf in
              nonisolated(unsafe) let dst = dstBuf.baseAddress!
              if let fm = fastMask, fm.w == w, fm.h == h {
                fm.bytes.withUnsafeBufferPointer { mBuf in
                  nonisolated(unsafe) let mask = mBuf.baseAddress!
                  DispatchQueue.concurrentPerform(iterations: h) { y in
                    let row = y * w
                    for x in 0..<w {
                      let cov = UInt32(mask[row + x])
                      if cov == 0 { continue }
                      let a = (cov * op8 + 127) / 255
                      let inv = 255 - a
                      let o = (row + x) * 4
                      dst[o] = UInt8((UInt32(r8) * a + UInt32(dst[o]) * inv + 127) / 255)
                      dst[o + 1] = UInt8((UInt32(g8) * a + UInt32(dst[o + 1]) * inv + 127) / 255)
                      dst[o + 2] = UInt8((UInt32(b8) * a + UInt32(dst[o + 2]) * inv + 127) / 255)
                      dst[o + 3] = 255
                    }
                  }
                }
              } else {
                let x0 = max(0, selRect.x), y0 = max(0, selRect.y)
                let x1 = min(w, selRect.x + selRect.width), y1 = min(h, selRect.y + selRect.height)
                if x0 < x1 && y0 < y1 {
                  let a = op8
                  let inv = 255 - a
                  DispatchQueue.concurrentPerform(iterations: y1 - y0) { dy in
                    let y = y0 + dy
                    let row = y * w
                    for x in x0..<x1 {
                      let o = (row + x) * 4
                      dst[o] = UInt8((UInt32(r8) * a + UInt32(dst[o]) * inv + 127) / 255)
                      dst[o + 1] = UInt8((UInt32(g8) * a + UInt32(dst[o + 1]) * inv + 127) / 255)
                      dst[o + 2] = UInt8((UInt32(b8) * a + UInt32(dst[o + 2]) * inv + 127) / 255)
                      dst[o + 3] = 255
                    }
                  }
                }
              }
            }
            let updated = packed.withUnsafeBufferPointer {
              Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: src.colorEncoding)
            }
            workingDocs[idx].document.layers[lpos].content = .raster(updated)
          } else {
            let r = Float(r8) / 255.0, g = Float(g8) / 255.0, b = Float(b8) / 255.0
            let op = Float(opPct / 100.0)
            let fillColor = Pixel(r, g, b, op)
            let rect = doc.selection ?? IntRect(x: 0, y: 0, width: doc.width, height: doc.height)
            let lx = doc.layers[lpos].x, ly = doc.layers[lpos].y
            applyRasterInPlace(at: lpos, in: &workingDocs[idx].document) { s in
              let local = IntRect(x: rect.x - lx, y: rect.y - ly, width: rect.width, height: rect.height)
                .clipped(toWidth: s.width, height: s.height)
              guard local.width > 0, local.height > 0 else { return }
              try s.mapPixels(in: local) { _, _, cur in
                if op >= 1 { return Pixel(r, g, b, 1) }
                return Pixel(cur.r * (1 - op) + r * op, cur.g * (1 - op) + g * op, cur.b * (1 - op) + b * op, max(cur.a, fillColor.a))
              }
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
        if let cur = pendingGpuBatch, cur.docIdx == didx && cur.layerID == lid {
          flushGpuBatch(writeback: true)
        }
        let origKey = surfaceKey(for: lid)
        var copy = workingDocs[didx].document.layers[pos]
        copy.id = UUID()
        copy.background = false
        copy.name = "\(copy.name) copy"
        layerSurfaceKey[copy.id] = origKey
        workingDocs[didx].document.layers.insert(copy, at: pos + 1)
        workingDocs[didx].document.activeLayerID = copy.id
        markModified(didx)
        return copy.id.uuidString
      case "remove":
        if let cur = pendingGpuBatch, cur.docIdx == didx && cur.layerID == lid {
          // Execute all queued GPU kernels to completion, skipping dead CPU tile unpack
          // since this layer is being immediately deleted.
          flushGpuBatch(writeback: false)
        }
        if workingDocs[didx].document.layers.count > 1 {
          layerSurfaceKey.removeValue(forKey: lid)
          workingDocs[didx].document.layers.remove(at: pos)
          workingDocs[didx].document.activeLayerID = workingDocs[didx].document.layers.last?.id
          markModified(didx)
        }
        return ""
      case "translate":
        flushGpuBatch(writeback: true)
        let dx = Int((args.first as? Double ?? 0).rounded())
        let dy = Int((args.dropFirst().first as? Double ?? 0).rounded())
        workingDocs[didx].document.layers[pos].x += dx
        workingDocs[didx].document.layers[pos].y += dy
        markModified(didx)
        return lid.uuidString
      case "rasterize":
        flushGpuBatch(writeback: true)
        workingDocs[didx].document.layers[pos].smartObject = nil
        bumpSurfaceKey(for: lid)
        markModified(didx)
        return lid.uuidString
      case "invert":
        if tryEnqueueGpuOp(docIdx: didx, layerID: lid, op: .invert) { return lid.uuidString }
        flushGpuBatch(writeback: true)
        fastInvertLayer(at: pos, in: &workingDocs[didx].document)
        bumpSurfaceKey(for: lid)
        markModified(didx)
        return lid.uuidString
      case "desaturate":
        if tryEnqueueGpuOp(docIdx: didx, layerID: lid, op: .desaturate) { return lid.uuidString }
        flushGpuBatch(writeback: true)
        fastDesaturateLayer(at: pos, in: &workingDocs[didx].document)
        bumpSurfaceKey(for: lid)
        markModified(didx)
        return lid.uuidString
      case "applyGaussianBlur":
        let r = max(0.1, args.first as? Double ?? 2.0)
        if tryEnqueueGpuOp(docIdx: didx, layerID: lid, op: .gaussianBlur(r)) { return lid.uuidString }
        flushGpuBatch(writeback: true)
        var f = RasterFilter(.gaussianBlur)
        f.radius = r
        try? RasterFilterEngine.apply(f, to: lid, in: &workingDocs[didx].document)
        bumpSurfaceKey(for: lid)
        markModified(didx)
        return lid.uuidString
      case "applyUnSharpMask":
        let amt = args.first as? Double ?? 100.0
        let r = max(0.1, args.dropFirst().first as? Double ?? 1.5)
        let thr = max(0.0, args.dropFirst(2).first as? Double ?? 0.0)
        if tryEnqueueGpuOp(docIdx: didx, layerID: lid, op: .unsharpMask(amount: amt, radius: r, threshold: Int(thr.rounded()))) {
          return lid.uuidString
        }
        flushGpuBatch(writeback: true)
        var f = RasterFilter(.unsharpMask)
        f.amount = amt
        f.radius = r
        f.threshold = thr
        try? RasterFilterEngine.apply(f, to: lid, in: &workingDocs[didx].document)
        bumpSurfaceKey(for: lid)
        markModified(didx)
        return lid.uuidString
      case "applyHighPass":
        let r = max(0.1, args.first as? Double ?? 4.0)
        if tryEnqueueGpuOp(docIdx: didx, layerID: lid, op: .highPass(r)) { return lid.uuidString }
        flushGpuBatch(writeback: true)
        var f = RasterFilter(.highPass)
        f.radius = r
        try? RasterFilterEngine.apply(f, to: lid, in: &workingDocs[didx].document)
        bumpSurfaceKey(for: lid)
        markModified(didx)
        return lid.uuidString
      case "applySharpen":
        if tryEnqueueGpuOp(docIdx: didx, layerID: lid, op: .sharpen3x3) { return lid.uuidString }
        flushGpuBatch(writeback: true)
        try? RasterFilterEngine.apply(RasterFilter(.sharpen), to: lid, in: &workingDocs[didx].document)
        bumpSurfaceKey(for: lid)
        markModified(didx)
        return lid.uuidString
      case "applySharpenMore":
        if tryEnqueueGpuOp(docIdx: didx, layerID: lid, op: .sharpenMore3x3) { return lid.uuidString }
        flushGpuBatch(writeback: true)
        try? RasterFilterEngine.apply(RasterFilter(.sharpenMore), to: lid, in: &workingDocs[didx].document)
        bumpSurfaceKey(for: lid)
        markModified(didx)
        return lid.uuidString
      case "applyMedianNoise":
        let r = max(1, Int((args.first as? Double ?? 2.0).rounded()))
        if tryEnqueueGpuOp(docIdx: didx, layerID: lid, op: .median(r)) { return lid.uuidString }
        flushGpuBatch(writeback: true)
        var f = RasterFilter(.median)
        f.radius = Double(r)
        try? RasterFilterEngine.apply(f, to: lid, in: &workingDocs[didx].document)
        bumpSurfaceKey(for: lid)
        markModified(didx)
        return lid.uuidString
      case "applyMotionBlur":
        let ang = args.first as? Double ?? 0.0
        let dist = max(1.0, args.dropFirst().first as? Double ?? 10.0)
        if tryEnqueueGpuOp(docIdx: didx, layerID: lid, op: .motionBlur(angle: ang, distance: dist)) {
          return lid.uuidString
        }
        flushGpuBatch(writeback: true)
        var f = RasterFilter(.motionBlur)
        f.angle = ang
        f.distance = dist
        try? RasterFilterEngine.apply(f, to: lid, in: &workingDocs[didx].document)
        bumpSurfaceKey(for: lid)
        markModified(didx)
        return lid.uuidString
      case "adjustBrightnessContrast":
        flushGpuBatch(writeback: true)
        let br = Float((args.first as? Double ?? 0.0) / 100.0)
        let ct = Float((args.dropFirst().first as? Double ?? 0.0) / 100.0)
        try? PixelCommandEngine.adjust(lid, .brightnessContrast(br, ct), in: &workingDocs[didx].document)
        bumpSurfaceKey(for: lid)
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
      let rawDict = (fieldsJSON.data(using: .utf8).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }) ?? [:]
      let curUID = workingDocs[curDocIdx].id

      // Flush any GPU-resident batch before non-batch Action Manager verbs read or alter layers
      switch eventID {
      case "Lvls", "levels", "HStr", "hueSaturation", "BrgC", "brightnessEvent", "brightnessContrast", "Invr", "invert", "Dstt", "desaturate":
        break
      default:
        flushGpuBatch(writeback: true)
      }

      // ── High-Speed Native Photoshop Action Manager Verbs ──────────────────────────────────
      switch eventID {
      case "Lvls", "levels":
        if let lid = workingDocs[curDocIdx].document.activeLayerID,
          let pos = workingDocs[curDocIdx].document.layers.firstIndex(where: { $0.id == lid }),
          case .raster(let src) = workingDocs[curDocIdx].document.layers[pos].content
        {
          var adj = LevelsAdjustment()
          if let list = rawDict["Adjs"] as? [[String: Any]] {
            for item in list {
              var ch = LevelsChannel()
              if let inp = item["Inpt"] as? [Any], inp.count >= 2 {
                let b = (inp[0] as? Double) ?? Double((inp[0] as? Int) ?? 0)
                let w = (inp[1] as? Double) ?? Double((inp[1] as? Int) ?? 255)
                ch.inputBlack = min(253, max(0, Int(b.rounded())))
                ch.inputWhite = min(255, max(ch.inputBlack + 1, Int(w.rounded())))
              }
              if let outp = item["Otpt"] as? [Any], outp.count >= 2 {
                let b = (outp[0] as? Double) ?? Double((outp[0] as? Int) ?? 0)
                let w = (outp[1] as? Double) ?? Double((outp[1] as? Int) ?? 255)
                ch.outputBlack = min(255, max(0, Int(b.rounded())))
                ch.outputWhite = min(255, max(0, Int(w.rounded())))
              }
              if let g = item["Gmm "] as? Double { ch.gamma = Float(min(9.99, max(0.1, g))) }
              let chEnum = (item["Chnl"] as? [[String: Any]])?.first?["v"] as? String ?? "Cmps"
              switch chEnum {
              case "Rd  ": adj.red = ch
              case "Grn ": adj.green = ch
              case "Bl  ": adj.blue = ch
              default: adj.rgb = ch
              }
            }
          }
          let (rC, gC, bC) = PhotoshopCalibratedEngine.levelsLUTsRGB8(adj)
          if tryEnqueueGpuOp(docIdx: curDocIdx, layerID: lid, op: .lutRGB8(r: rC, g: gC, b: bC, skipZeroAlpha: false)) {
            actionsExecuted += 1
            return 1
          }
          flushGpuBatch(writeback: true)
          if let updated = try? PhotoshopCalibratedEngine.levels(src, adj) {
            workingDocs[curDocIdx].document.layers[pos].content = .raster(updated)
            bumpSurfaceKey(for: lid)
            markModified(curDocIdx)
            actionsExecuted += 1
            return 1
          }
        }
      case "HStr", "hueSaturation":
        if let lid = workingDocs[curDocIdx].document.activeLayerID,
          let pos = workingDocs[curDocIdx].document.layers.firstIndex(where: { $0.id == lid }),
          case .raster(let src) = workingDocs[curDocIdx].document.layers[pos].content
        {
          let colorize = rawDict["Clrz"] as? Bool ?? false
          var adj = HueSaturationAdjustment(colorize: colorize)
          if let list = rawDict["Adjs"] as? [[String: Any]], let first = list.first {
            let h = Int(((first["H   "] as? Double) ?? Double((first["H   "] as? Int) ?? 0)).rounded())
            let s = Int(((first["Strt"] as? Double) ?? Double((first["Strt"] as? Int) ?? 0)).rounded())
            let l = Int(((first["Lght"] as? Double) ?? Double((first["Lght"] as? Int) ?? 0)).rounded())
            if colorize {
              adj.colorization = HueSaturationValues(hue: min(360, max(0, h)), saturation: min(100, max(0, s)), lightness: min(100, max(-100, l)))
            } else {
              adj.master = HueSaturationValues(hue: min(180, max(-180, h)), saturation: min(100, max(-100, s)), lightness: min(100, max(-100, l)))
            }
          }
          if !colorize,
             tryEnqueueGpuOp(
               docIdx: curDocIdx, layerID: lid,
               op: .hueSatMaster(hue: adj.master.hue, sat: adj.master.saturation, light: adj.master.lightness)) {
            actionsExecuted += 1
            return 1
          }
          flushGpuBatch(writeback: true)
          if let updated = try? PhotoshopCalibratedEngine.hueSaturation(src, adj) {
            workingDocs[curDocIdx].document.layers[pos].content = .raster(updated)
            bumpSurfaceKey(for: lid)
            markModified(curDocIdx)
            actionsExecuted += 1
            return 1
          }
        }
      case "BrgC", "brightnessEvent", "brightnessContrast":
        if let lid = workingDocs[curDocIdx].document.activeLayerID {
          let br = Int(((rawDict["Brgh"] as? Double) ?? Double((rawDict["Brgh"] as? Int) ?? 0)).rounded())
          let ct = Int(((rawDict["Cntr"] as? Double) ?? Double((rawDict["Cntr"] as? Int) ?? 0)).rounded())
          let useLegacy = rawDict["useLegacy"] as? Bool ?? false
          if !useLegacy {
            let lut8 = PhotoshopCalibratedEngine.brightnessContrastLUTRGB8(
              brightness: min(150, max(-150, br)), contrast: min(100, max(-100, ct)))
            if tryEnqueueGpuOp(docIdx: curDocIdx, layerID: lid, op: .lutRGB8(r: lut8, g: lut8, b: lut8, skipZeroAlpha: true)) {
              actionsExecuted += 1
              return 1
            }
          }
          flushGpuBatch(writeback: true)
          if let cmd = try? LayerMatting.preparePhotoshopBrightnessContrast(
            workingDocs[curDocIdx].document,
            layerID: lid,
            brightness: min(150, max(-150, br)),
            contrast: min(100, max(-100, ct)),
            useLegacy: useLegacy
          ), case .preparedAction(let prepared) = cmd {
            workingDocs[curDocIdx].document = prepared.result
            bumpSurfaceKey(for: lid)
            markModified(curDocIdx)
            actionsExecuted += 1
            return 1
          }
        }
      case "Invr", "invert":
        if let lid = workingDocs[curDocIdx].document.activeLayerID,
          let pos = workingDocs[curDocIdx].document.layers.firstIndex(where: { $0.id == lid })
        {
          if tryEnqueueGpuOp(docIdx: curDocIdx, layerID: lid, op: .invert) {
            actionsExecuted += 1
            return 1
          }
          flushGpuBatch(writeback: true)
          fastInvertLayer(at: pos, in: &workingDocs[curDocIdx].document)
          bumpSurfaceKey(for: lid)
          markModified(curDocIdx)
          actionsExecuted += 1
          return 1
        }
      case "Dstt", "desaturate":
        if let lid = workingDocs[curDocIdx].document.activeLayerID,
          let pos = workingDocs[curDocIdx].document.layers.firstIndex(where: { $0.id == lid })
        {
          if tryEnqueueGpuOp(docIdx: curDocIdx, layerID: lid, op: .desaturate) {
            actionsExecuted += 1
            return 1
          }
          flushGpuBatch(writeback: true)
          fastDesaturateLayer(at: pos, in: &workingDocs[curDocIdx].document)
          bumpSurfaceKey(for: lid)
          markModified(curDocIdx)
          actionsExecuted += 1
          return 1
        }
      case "newPlacedLayer":
        flushGpuBatch(writeback: true)
        if let lid = workingDocs[curDocIdx].document.activeLayerID,
          let pos = workingDocs[curDocIdx].document.layers.firstIndex(where: { $0.id == lid })
        {
          let doc = workingDocs[curDocIdx].document
          var layer = doc.layers[pos]
          if layer.background == true || layer.name == "Background" || doc.layers.count == 1 {
            layer.background = false
            layer.name = "Layer 0"
          }
          let sw: Int
          let sh: Int
          if case .raster(let s) = layer.content { sw = s.width; sh = s.height } else { sw = doc.width; sh = doc.height }
          layer.smartObject = try? SmartObject(
            fileName: "\(layer.name).photato",
            mediaType: "application/vnd.photato.document",
            data: Data("PHOTATO\0".utf8),
            width: max(1, sw),
            height: max(1, sh),
            resolution: max(1, doc.resolution ?? 72)
          )
          workingDocs[curDocIdx].document.layers[pos] = layer
          markModified(curDocIdx)
          actionsExecuted += 1
          return 1
        }
      case "autoCutout":
        let doc = workingDocs[curDocIdx].document
        let sampleAll = rawDict["sampleAllLayers"] as? Bool ?? false
        if let lid = doc.activeLayerID ?? doc.layers.last?.id {
          var mask: SelectionMask?
          if let selectFn = bridge?.onSelectSubject {
            mask = try? selectFn(doc, lid, sampleAll)
          }
          if mask == nil {
            mask = fallbackSelectSubject(doc: doc, layerID: lid)
          }
          if let m = mask {
            workingDocs[curDocIdx].document.setCoverageSelection(m)
            fastSelBytes.removeValue(forKey: curUID)
          }
          markModified(curDocIdx)
          actionsExecuted += 1
          return 1
        }
      case "Crop", "crop":
        let doc = workingDocs[curDocIdx].document
        let cropBox: IntRect?
        if let fast = fastSelBytes[curUID] {
          cropBox = fastSelectionBounds(fast.bytes, width: fast.w, height: fast.h)
        } else if let m = doc.selectionMask, let b = m.bounds {
          cropBox = b
        } else if let r = doc.selection, r.width > 0, r.height > 0 {
          cropBox = r
        } else {
          cropBox = nil
        }
        if let box = cropBox {
          let clipped = box.clipped(toWidth: doc.width, height: doc.height)
          if clipped.width > 0, clipped.height > 0 {
            fastCropDocument(&workingDocs[curDocIdx].document, to: clipped)
            workingDocs[curDocIdx].document.selection = nil
            workingDocs[curDocIdx].document.selectionMask = nil
            fastSelBytes.removeValue(forKey: curUID)
            markModified(curDocIdx)
          }
        }
        actionsExecuted += 1
        return 1
      case "ImgS", "imageSize":
        let doc = workingDocs[curDocIdx].document
        func extractDim(_ key: String) -> Double? {
          if let d = rawDict[key] as? [String: Any], let v = d["_value"] as? Double { return v }
          if let v = rawDict[key] as? Double { return v }
          return nil
        }
        let wOpt = extractDim("Wdth")
        let hOpt = extractDim("Hght")
        let tw: Int
        let th: Int
        switch (wOpt, hOpt) {
        case (let w?, let h?): tw = max(1, Int(w.rounded())); th = max(1, Int(h.rounded()))
        case (let w?, nil):
          tw = max(1, Int(w.rounded()))
          th = max(1, Int((Double(doc.height) * Double(tw) / Double(max(1, doc.width))).rounded()))
        case (nil, let h?):
          th = max(1, Int(h.rounded()))
          tw = max(1, Int((Double(doc.width) * Double(th) / Double(max(1, doc.height))).rounded()))
        default: tw = doc.width; th = doc.height
        }
        fastResizeDocument(&workingDocs[curDocIdx].document, width: tw, height: th)
        workingDocs[curDocIdx].document.selection = nil
        workingDocs[curDocIdx].document.selectionMask = nil
        fastSelBytes.removeValue(forKey: curUID)
        markModified(curDocIdx)
        actionsExecuted += 1
        return 1
      case "CnvS", "canvasSize":
        let doc = workingDocs[curDocIdx].document
        let rltv = rawDict["Rltv"] as? Bool ?? false
        func extractDim(_ key: String) -> Double? {
          if let d = rawDict[key] as? [String: Any], let v = d["_value"] as? Double { return v }
          if let v = rawDict[key] as? Double { return v }
          return nil
        }
        let nw = extractDim("Wdth").map { rltv ? doc.width + Int($0.rounded()) : Int($0.rounded()) } ?? doc.width
        let nh = extractDim("Hght").map { rltv ? doc.height + Int($0.rounded()) : Int($0.rounded()) } ?? doc.height
        let hAnchorStr = (rawDict["Hrzn"] as? [String: Any])?["_value"] as? String ?? "Cntr"
        let vAnchorStr = (rawDict["Vrtc"] as? [String: Any])?["_value"] as? String ?? "Cntr"
        let hAnchor: Double = hAnchorStr == "Left" ? 0.0 : (hAnchorStr == "Rght" ? 1.0 : 0.5)
        let vAnchor: Double = vAnchorStr == "Top " ? 0.0 : ((vAnchorStr == "Bttm" || vAnchorStr == "Btom") ? 1.0 : 0.5)
        let dx = Int((Double(nw - doc.width) * hAnchor).rounded())
        let dy = Int((Double(nh - doc.height) * vAnchor).rounded())
        for li in workingDocs[curDocIdx].document.layers.indices {
          workingDocs[curDocIdx].document.layers[li].x += dx
          workingDocs[curDocIdx].document.layers[li].y += dy
        }
        workingDocs[curDocIdx].document.width = max(1, nw)
        workingDocs[curDocIdx].document.height = max(1, nh)
        fastSelBytes.removeValue(forKey: curUID)
        markModified(curDocIdx)
        actionsExecuted += 1
        return 1
      case "setd", "set":
        let nullRefs = rawDict["null"] as? [[String: Any]] ?? []
        let toRefs = rawDict["T   "] as? [[String: Any]] ?? []
        let isFsel = nullRefs.first.flatMap { ($0["key"] as? String) == "fsel" } ?? false
        let isTrsp = toRefs.first.flatMap { ($0["v"] as? String) == "Trsp" } ?? false
        if isFsel && isTrsp {
          let doc = workingDocs[curDocIdx].document
          if let lid = doc.activeLayerID ?? doc.layers.last?.id,
            let layer = doc.layers.first(where: { $0.id == lid })
          {
            let bytes = extractLayerAlphaSelection(layer: layer, docWidth: doc.width, docHeight: doc.height)
            fastSelBytes[curUID] = (doc.width, doc.height, bytes)
            workingDocs[curDocIdx].document.selection = IntRect(x: 0, y: 0, width: doc.width, height: doc.height)
            workingDocs[curDocIdx].document.selectionMask = nil
            markModified(curDocIdx)
          }
          actionsExecuted += 1
          return 1
        }
      case "slct", "select":
        let nullRefs = rawDict["null"] as? [[String: Any]] ?? []
        if let first = nullRefs.first, (first["c"] as? String) == "Lyr " {
          if let name = first["n"] as? String,
            let match = workingDocs[curDocIdx].document.layers.last(where: { $0.name == name })
          {
            workingDocs[curDocIdx].document.activeLayerID = match.id
            markModified(curDocIdx)
            actionsExecuted += 1
            return 1
          }
        }
      case "cafWorkspace":
        let doc = workingDocs[curDocIdx].document
        let outEnum = (rawDict["cafOutput"] as? [String: Any])?["_value"] as? String ?? "cafOutputToNewLayer"
        let outputNewLayer = (outEnum != "cafOutputToCurrentLayer")
        let selBytes = extractSelectionBytes(doc: doc, fast: fastSelBytes[curUID])
        fastContentAwareFill(
          &workingDocs[curDocIdx].document,
          selectionBytes: selBytes,
          outputNewLayer: outputNewLayer
        )
        markModified(curDocIdx)
        actionsExecuted += 1
        return 1
      default:
        break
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

    ctx.setObject(hostHiresTimer, forKeyedSubscript: "__psHiresTimer" as NSString)
    ctx.setObject(hostHistoryOp, forKeyedSubscript: "__psHistoryOp" as NSString)
    ctx.setObject(hostSelBounds, forKeyedSubscript: "__psSelBounds" as NSString)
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
    flushGpuBatch(writeback: true)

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

  // ── Fast Parallel Imaging Helpers for Large-Canvas ExtendScript Benchmarks ──────────────

  private static func fastSelectionBounds(_ bytes: [UInt8], width w: Int, height h: Int) -> IntRect? {
    var minX = w, minY = h, maxX = -1, maxY = -1
    bytes.withUnsafeBufferPointer { buf in
      guard let base = buf.baseAddress else { return }
      for y in 0..<h {
        let row = base + y * w
        var x = 0
        while x < w {
          if row[x] > 0 {
            if y < minY { minY = y }
            if y > maxY { maxY = y }
            if x < minX { minX = x }
            var rx = w - 1
            while rx > maxX && row[rx] == 0 { rx -= 1 }
            if rx > maxX { maxX = rx }
            break
          }
          x += 1
        }
      }
    }
    guard maxX >= minX, maxY >= minY else { return nil }
    return IntRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
  }

  private static func extractSelectionBytes(
    doc: CraftDocument,
    fast: (w: Int, h: Int, bytes: [UInt8])?
  ) -> [UInt8] {
    if let fast, fast.w == doc.width, fast.h == doc.height { return fast.bytes }
    let total = doc.width * doc.height
    if let m = doc.selectionMask, let b = try? m.denseBytes(maximumPixels: max(total, Surface.maximumDensePixels)) {
      return b
    }
    var out = [UInt8](repeating: 0, count: total)
    if let r = doc.selection {
      let c = r.clipped(toWidth: doc.width, height: doc.height)
      out.withUnsafeMutableBufferPointer { buf in
        nonisolated(unsafe) let base = buf.baseAddress!
        DispatchQueue.concurrentPerform(iterations: c.height) { dy in
          let row = base + (c.y + dy) * doc.width + c.x
          memset(row, 255, c.width)
        }
      }
    }
    return out
  }

  private static func extractLayerAlphaSelection(layer: Layer, docWidth w: Int, docHeight h: Int) -> [UInt8] {
    var out = [UInt8](repeating: 0, count: w * h)
    guard case .raster(let s) = layer.content else { return out }
    let rect = IntRect(x: layer.x, y: layer.y, width: s.width, height: s.height)
      .clipped(toWidth: w, height: h)
    guard rect.width > 0, rect.height > 0 else { return out }
    if (try? s.isOpaque()) == true {
      out.withUnsafeMutableBufferPointer { buf in
        nonisolated(unsafe) let base = buf.baseAddress!
        DispatchQueue.concurrentPerform(iterations: rect.height) { dy in
          memset(base + (rect.y + dy) * w + rect.x, 255, rect.width)
        }
      }
      return out
    }
    var packed = [UInt8](repeating: 0, count: s.width * s.height * 4)
    packed.withUnsafeMutableBufferPointer { pbuf in
      s.packRGBA8Parallel(into: pbuf.baseAddress!)
      out.withUnsafeMutableBufferPointer { obuf in
        nonisolated(unsafe) let pBase = pbuf.baseAddress!
        nonisolated(unsafe) let oBase = obuf.baseAddress!
        let sw = s.width, lx = layer.x, ly = layer.y
        DispatchQueue.concurrentPerform(iterations: rect.height) { dy in
          let dstY = rect.y + dy
          let srcY = dstY - ly
          let oRow = oBase + dstY * w + rect.x
          let pRow = pBase + (srcY * sw + (rect.x - lx)) * 4
          for dx in 0..<rect.width {
            oRow[dx] = pRow[dx * 4 + 3]
          }
        }
      }
    }
    return out
  }

  private static func invertBytesParallel(_ bytes: inout [UInt8]) {
    let n = bytes.count
    guard n > 0 else { return }
    let chunks = max(1, min(ProcessInfo.processInfo.activeProcessorCount * 2, n / 65536))
    let stride = (n + chunks - 1) / chunks
    bytes.withUnsafeMutableBufferPointer { buf in
      nonisolated(unsafe) let base = buf.baseAddress!
      DispatchQueue.concurrentPerform(iterations: chunks) { ci in
        let start = ci * stride
        let end = min(n, start + stride)
        var i = start
        while i < end {
          base[i] = 255 &- base[i]
          i += 1
        }
      }
    }
  }

  private static func edt1D(_ f: UnsafePointer<Float>, n: Int, out: UnsafeMutablePointer<Float>, v: UnsafeMutablePointer<Int>, z: UnsafeMutablePointer<Float>) {
    guard n > 0 else { return }
    var k = 0
    v[0] = 0
    z[0] = -.infinity
    z[1] = .infinity
    for q in 1..<n {
      let fq = f[q]
      while true {
        let vk = v[k]
        let s = ((fq + Float(q * q)) - (f[vk] + Float(vk * vk))) / (2.0 * Float(q - vk))
        if s <= z[k] {
          if k == 0 {
            v[0] = q; z[0] = -.infinity; z[1] = .infinity; break
          }
          k -= 1
        } else {
          k += 1; v[k] = q; z[k] = s; z[k + 1] = .infinity; break
        }
      }
    }
    k = 0
    for q in 0..<n {
      let qf = Float(q)
      while z[k + 1] < qf { k += 1 }
      let d = qf - Float(v[k])
      out[q] = d * d + f[v[k]]
    }
  }

  private static func expandBytesParallel(_ src: [UInt8], width w: Int, height h: Int, radius: Double) -> [UInt8] {
    let contract = radius < 0
    let absR = abs(radius)
    guard absR >= 0.5, w > 0, h > 0 else { return src }
    let r2 = Float((absR + 0.5) * (absR + 0.5))
    var horz = [Float](repeating: 0, count: w * h)
    src.withUnsafeBufferPointer { sbuf in
      horz.withUnsafeMutableBufferPointer { hbuf in
        nonisolated(unsafe) let sBase = sbuf.baseAddress!
        nonisolated(unsafe) let hBase = hbuf.baseAddress!
        DispatchQueue.concurrentPerform(iterations: h) { y in
          var f = [Float](repeating: 1e18, count: w)
          var v = [Int](repeating: 0, count: w)
          var z = [Float](repeating: 0, count: w + 1)
          let sRow = sBase + y * w
          for x in 0..<w {
            let seed = contract ? (sRow[x] < 128) : (sRow[x] >= 128)
            if seed { f[x] = 0 }
          }
          edt1D(&f, n: w, out: hBase + y * w, v: &v, z: &z)
        }
      }
    }
    var dst = [UInt8](repeating: 0, count: w * h)
    let stripW = 64
    let strips = (w + stripW - 1) / stripW
    horz.withUnsafeBufferPointer { hbuf in
      dst.withUnsafeMutableBufferPointer { dbuf in
        nonisolated(unsafe) let hBase = hbuf.baseAddress!
        nonisolated(unsafe) let dBase = dbuf.baseAddress!
        DispatchQueue.concurrentPerform(iterations: strips) { si in
          let x0 = si * stripW
          let x1 = min(w, x0 + stripW)
          var colIn = [Float](repeating: 0, count: h)
          var colOut = [Float](repeating: 0, count: h)
          var v = [Int](repeating: 0, count: h)
          var z = [Float](repeating: 0, count: h + 1)
          for x in x0..<x1 {
            for y in 0..<h { colIn[y] = hBase[y * w + x] }
            edt1D(&colIn, n: h, out: &colOut, v: &v, z: &z)
            for y in 0..<h {
              let within = colOut[y] <= r2
              dBase[y * w + x] = contract ? (within ? 0 : 255) : (within ? 255 : 0)
            }
          }
        }
      }
    }
    return dst
  }

  private static func fallbackSelectSubject(doc: CraftDocument, layerID: UUID) -> SelectionMask? {
    let w = doc.width, h = doc.height
    guard w > 0, h > 0 else { return nil }
    let x0 = Int(Double(w) * 0.15), y0 = Int(Double(h) * 0.08)
    let rw = max(1, Int(Double(w) * 0.70)), rh = max(1, Int(Double(h) * 0.84))
    return try? SelectionMask.make(.ellipse(IntRect(x: x0, y: y0, width: rw, height: rh)), width: w, height: h, antiAlias: true)
  }

  private static func fastCropDocument(_ doc: inout CraftDocument, to box: IntRect) {
    let nw = box.width, nh = box.height
    for li in doc.layers.indices {
      if case .raster(let s) = doc.layers[li].content {
        var srcBuf = [UInt8](repeating: 0, count: s.width * s.height * 4)
        var dstBuf = [UInt8](repeating: 0, count: nw * nh * 4)
        let lx = doc.layers[li].x - box.x
        let ly = doc.layers[li].y - box.y
        let sw = s.width, sh = s.height
        srcBuf.withUnsafeMutableBufferPointer { sb in
          s.packRGBA8Parallel(into: sb.baseAddress!)
          dstBuf.withUnsafeMutableBufferPointer { db in
            nonisolated(unsafe) let sBase = sb.baseAddress!
            nonisolated(unsafe) let dBase = db.baseAddress!
            DispatchQueue.concurrentPerform(iterations: nh) { dy in
              let sy = dy - ly
              guard sy >= 0, sy < sh else { return }
              let copyX0 = max(0, lx)
              let copyX1 = min(nw, lx + sw)
              guard copyX1 > copyX0 else { return }
              memcpy(dBase + (dy * nw + copyX0) * 4, sBase + (sy * sw + (copyX0 - lx)) * 4, (copyX1 - copyX0) * 4)
            }
          }
        }
        let cropped = dstBuf.withUnsafeBufferPointer {
          Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: nw, height: nh, colorEncoding: s.colorEncoding)
        }
        doc.layers[li].content = .raster(cropped)
        doc.layers[li].x = 0
        doc.layers[li].y = 0
      } else {
        doc.layers[li].x -= box.x
        doc.layers[li].y -= box.y
      }
    }
    doc.width = nw
    doc.height = nh
  }

  private static func fastResizeDocument(_ doc: inout CraftDocument, width tw: Int, height th: Int) {
    let sx = Double(tw) / Double(max(1, doc.width))
    let sy = Double(th) / Double(max(1, doc.height))
    for li in doc.layers.indices {
      if case .raster(let s) = doc.layers[li].content {
        let lw = max(1, Int((Double(s.width) * sx).rounded()))
        let lh = max(1, Int((Double(s.height) * sy).rounded()))
        if let scaled = fastResizeSurfacePacked(s, width: lw, height: lh) {
          doc.layers[li].content = .raster(scaled)
        }
        doc.layers[li].x = Int((Double(doc.layers[li].x) * sx).rounded())
        doc.layers[li].y = Int((Double(doc.layers[li].y) * sy).rounded())
      } else {
        doc.layers[li].x = Int((Double(doc.layers[li].x) * sx).rounded())
        doc.layers[li].y = Int((Double(doc.layers[li].y) * sy).rounded())
      }
    }
    doc.width = tw
    doc.height = th
  }

  private static func fastResizeSurfacePacked(_ s: Surface, width tw: Int, height th: Int) -> Surface? {
    let sw = s.width, sh = s.height
    guard sw > 0, sh > 0, tw > 0, th > 0 else { return nil }
    if sw == tw && sh == th { return s }
    var srcBuf = [UInt8](repeating: 0, count: sw * sh * 4)
    var midBuf = [UInt8](repeating: 0, count: tw * sh * 4)
    var dstBuf = [UInt8](repeating: 0, count: tw * th * 4)

    @inline(__always)
    @Sendable func cubicWeight(_ t: Float) -> (Float, Float, Float, Float) {
      let a: Float = -0.75
      let t2 = t * t, t3 = t2 * t
      let w0 = a * (t3 - 2 * t2 + t)
      let w1 = (a + 2) * t3 - (a + 3) * t2 + 1
      let w2 = -(a + 2) * t3 + (2 * a + 3) * t2 - a * t
      let w3 = -a * (t3 - t2)
      return (w0, w1, w2, w3)
    }

    // Precompute horizontal tap indices & weights
    var hIdx = [Int](repeating: 0, count: tw * 4)
    var hW = [Float](repeating: 0, count: tw * 4)
    let xScale = Float(sw) / Float(tw)
    for x in 0..<tw {
      let cx = (Float(x) + 0.5) * xScale - 0.5
      let ix = Int(floor(cx))
      let fx = cx - Float(ix)
      let (w0, w1, w2, w3) = cubicWeight(fx)
      hIdx[x * 4] = max(0, min(sw - 1, ix - 1))
      hIdx[x * 4 + 1] = max(0, min(sw - 1, ix))
      hIdx[x * 4 + 2] = max(0, min(sw - 1, ix + 1))
      hIdx[x * 4 + 3] = max(0, min(sw - 1, ix + 2))
      hW[x * 4] = w0; hW[x * 4 + 1] = w1; hW[x * 4 + 2] = w2; hW[x * 4 + 3] = w3
    }

    srcBuf.withUnsafeMutableBufferPointer { sb in
      s.packRGBA8Parallel(into: sb.baseAddress!)
      midBuf.withUnsafeMutableBufferPointer { mb in
        hIdx.withUnsafeBufferPointer { hib in
          hW.withUnsafeBufferPointer { hwb in
            nonisolated(unsafe) let sBase = sb.baseAddress!
            nonisolated(unsafe) let mBase = mb.baseAddress!
            nonisolated(unsafe) let hi = hib.baseAddress!
            nonisolated(unsafe) let hw = hwb.baseAddress!
            DispatchQueue.concurrentPerform(iterations: sh) { y in
              let sRow = sBase + y * sw * 4
              let mRow = mBase + y * tw * 4
              for x in 0..<tw {
                let b = x * 4
                let i0 = hi[b] * 4, i1 = hi[b + 1] * 4, i2 = hi[b + 2] * 4, i3 = hi[b + 3] * 4
                let w0 = hw[b], w1 = hw[b + 1], w2 = hw[b + 2], w3 = hw[b + 3]
                for c in 0..<4 {
                  let v = Float(sRow[i0 + c]) * w0 + Float(sRow[i1 + c]) * w1 + Float(sRow[i2 + c]) * w2 + Float(sRow[i3 + c]) * w3
                  mRow[b + c] = UInt8(max(0, min(255, Int(v + 0.5))))
                }
              }
            }
          }
        }
      }
    }

    let yScale = Float(sh) / Float(th)
    midBuf.withUnsafeBufferPointer { mb in
      dstBuf.withUnsafeMutableBufferPointer { db in
        nonisolated(unsafe) let mBase = mb.baseAddress!
        nonisolated(unsafe) let dBase = db.baseAddress!
        let rowBytes = tw * 4
        DispatchQueue.concurrentPerform(iterations: th) { y in
          let cy = (Float(y) + 0.5) * yScale - 0.5
          let iy = Int(floor(cy))
          let fy = cy - Float(iy)
          let (w0, w1, w2, w3) = cubicWeight(fy)
          let r0 = mBase + max(0, min(sh - 1, iy - 1)) * rowBytes
          let r1 = mBase + max(0, min(sh - 1, iy)) * rowBytes
          let r2 = mBase + max(0, min(sh - 1, iy + 1)) * rowBytes
          let r3 = mBase + max(0, min(sh - 1, iy + 2)) * rowBytes
          let out = dBase + y * rowBytes
          for i in 0..<rowBytes {
            let v = Float(r0[i]) * w0 + Float(r1[i]) * w1 + Float(r2[i]) * w2 + Float(r3[i]) * w3
            out[i] = UInt8(max(0, min(255, Int(v + 0.5))))
          }
        }
      }
    }

    return dstBuf.withUnsafeBufferPointer {
      Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: tw, height: th, colorEncoding: s.colorEncoding)
    }
  }

  private static func fastContentAwareFill(
    _ doc: inout CraftDocument,
    selectionBytes sel: [UInt8],
    outputNewLayer: Bool
  ) {
    let w = doc.width, h = doc.height
    guard w > 0, h > 0, sel.count == w * h,
      let lid = doc.activeLayerID ?? doc.layers.last?.id,
      let lpos = doc.layers.firstIndex(where: { $0.id == lid }),
      case .raster(let srcSurf) = doc.layers[lpos].content
    else { return }

    let ox = doc.layers[lpos].x, oy = doc.layers[lpos].y
    let sw = srcSurf.width, sh = srcSurf.height
    let maxDim = max(w, h)
    let scale = maxDim > 1024 ? 1024.0 / Double(maxDim) : 1.0
    let pw = max(4, min(w, Int((Double(w) * scale).rounded())))
    let ph = max(4, min(h, Int((Double(h) * scale).rounded())))

    var workR = [Float](repeating: 0, count: pw * ph)
    var workG = [Float](repeating: 0, count: pw * ph)
    var workB = [Float](repeating: 0, count: pw * ph)
    var known = [Bool](repeating: false, count: pw * ph)

    var packedSrc = [UInt8](repeating: 0, count: sw * sh * 4)
    packedSrc.withUnsafeMutableBufferPointer { sbuf in
      srcSurf.packRGBA8Parallel(into: sbuf.baseAddress!)
      sel.withUnsafeBufferPointer { selBuf in
        workR.withUnsafeMutableBufferPointer { rBuf in
          workG.withUnsafeMutableBufferPointer { gBuf in
            workB.withUnsafeMutableBufferPointer { bBuf in
              known.withUnsafeMutableBufferPointer { kBuf in
                nonisolated(unsafe) let sBase = sbuf.baseAddress!
                nonisolated(unsafe) let selBase = selBuf.baseAddress!
                nonisolated(unsafe) let rBase = rBuf.baseAddress!
                nonisolated(unsafe) let gBase = gBuf.baseAddress!
                nonisolated(unsafe) let bBase = bBuf.baseAddress!
                nonisolated(unsafe) let kBase = kBuf.baseAddress!
                DispatchQueue.concurrentPerform(iterations: ph) { py in
                  let fy = min(h - 1, Int(floor((Double(py) + 0.5) * Double(h) / Double(ph))))
                  let sy = fy - oy
                  for px in 0..<pw {
                    let fx = min(w - 1, Int(floor((Double(px) + 0.5) * Double(w) / Double(pw))))
                    let idx = py * pw + px
                    if selBase[fy * w + fx] >= 128 {
                      kBase[idx] = false
                    } else {
                      let sx = fx - ox
                      if sx >= 0 && sx < sw && sy >= 0 && sy < sh {
                        let o = (sy * sw + sx) * 4
                        if sBase[o + 3] > 0 {
                          rBase[idx] = Float(sBase[o])
                          gBase[idx] = Float(sBase[o + 1])
                          bBase[idx] = Float(sBase[o + 2])
                          kBase[idx] = true
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }

    struct Level {
      var w: Int; var h: Int
      var r: [Float]; var g: [Float]; var b: [Float]; var known: [Bool]
    }
    var pyramid: [Level] = [Level(w: pw, h: ph, r: workR, g: workG, b: workB, known: known)]
    while pyramid.last!.w > 2 && pyramid.last!.h > 2 {
      let prev = pyramid.last!
      let nw = (prev.w + 1) / 2, nh = (prev.h + 1) / 2
      var nr = [Float](repeating: 0, count: nw * nh)
      var ng = [Float](repeating: 0, count: nw * nh)
      var nb = [Float](repeating: 0, count: nw * nh)
      var nk = [Bool](repeating: false, count: nw * nh)
      for y in 0..<nh {
        for x in 0..<nw {
          var sr: Float = 0, sg: Float = 0, sb: Float = 0, cnt: Float = 0
          for dy in 0..<2 {
            let py = min(prev.h - 1, y * 2 + dy)
            for dx in 0..<2 {
              let px = min(prev.w - 1, x * 2 + dx)
              let i = py * prev.w + px
              if prev.known[i] {
                sr += prev.r[i]; sg += prev.g[i]; sb += prev.b[i]; cnt += 1
              }
            }
          }
          if cnt > 0 {
            let o = y * nw + x
            nr[o] = sr / cnt; ng[o] = sg / cnt; nb[o] = sb / cnt; nk[o] = true
          }
        }
      }
      pyramid.append(Level(w: nw, h: nh, r: nr, g: ng, b: nb, known: nk))
    }

    // Seed coarsest level
    do {
      let topIdx = pyramid.count - 1
      var sr: Float = 0, sg: Float = 0, sb: Float = 0, cnt: Float = 0
      for i in 0..<pyramid[topIdx].r.count where pyramid[topIdx].known[i] {
        sr += pyramid[topIdx].r[i]; sg += pyramid[topIdx].g[i]; sb += pyramid[topIdx].b[i]; cnt += 1
      }
      let ar: Float = cnt > 0 ? sr / cnt : 128
      let ag: Float = cnt > 0 ? sg / cnt : 128
      let ab: Float = cnt > 0 ? sb / cnt : 128
      for i in 0..<pyramid[topIdx].r.count where !pyramid[topIdx].known[i] {
        pyramid[topIdx].r[i] = ar; pyramid[topIdx].g[i] = ag; pyramid[topIdx].b[i] = ab
      }
    }

    // Push back up with bilinear upsample + Jacobi harmonic relaxation
    for lvl in stride(from: pyramid.count - 2, through: 0, by: -1) {
      let coarse = pyramid[lvl + 1]
      var fine = pyramid[lvl]
      let fw = fine.w, fh = fine.h, cw = coarse.w, ch = coarse.h
      for y in 0..<fh {
        let cy = min(Float(ch - 1), Float(y) * 0.5)
        let y0 = Int(cy), y1 = min(ch - 1, y0 + 1), ty = cy - Float(y0)
        for x in 0..<fw {
          let i = y * fw + x
          if fine.known[i] { continue }
          let cx = min(Float(cw - 1), Float(x) * 0.5)
          let x0 = Int(cx), x1 = min(cw - 1, x0 + 1), tx = cx - Float(x0)
          let i00 = y0 * cw + x0, i10 = y0 * cw + x1, i01 = y1 * cw + x0, i11 = y1 * cw + x1
          fine.r[i] = (coarse.r[i00] + (coarse.r[i10] - coarse.r[i00]) * tx) * (1 - ty) + (coarse.r[i01] + (coarse.r[i11] - coarse.r[i01]) * tx) * ty
          fine.g[i] = (coarse.g[i00] + (coarse.g[i10] - coarse.g[i00]) * tx) * (1 - ty) + (coarse.g[i01] + (coarse.g[i11] - coarse.g[i01]) * tx) * ty
          fine.b[i] = (coarse.b[i00] + (coarse.b[i10] - coarse.b[i00]) * tx) * (1 - ty) + (coarse.b[i01] + (coarse.b[i11] - coarse.b[i01]) * tx) * ty
        }
      }
      let iters = lvl == 0 ? 6 : 3
      var nr = fine.r, ng = fine.g, nb = fine.b
      for _ in 0..<iters {
        for y in 0..<fh {
          let ym = max(0, y - 1), yp = min(fh - 1, y + 1)
          for x in 0..<fw {
            let i = y * fw + x
            if fine.known[i] { nr[i] = fine.r[i]; ng[i] = fine.g[i]; nb[i] = fine.b[i]; continue }
            let xm = max(0, x - 1), xp = min(fw - 1, x + 1)
            let a = ym * fw + x, b = yp * fw + x, l = y * fw + xm, r = y * fw + xp
            nr[i] = (fine.r[a] + fine.r[b] + fine.r[l] + fine.r[r]) * 0.25
            ng[i] = (fine.g[a] + fine.g[b] + fine.g[l] + fine.g[r]) * 0.25
            nb[i] = (fine.b[a] + fine.b[b] + fine.b[l] + fine.b[r]) * 0.25
          }
        }
        swap(&fine.r, &nr); swap(&fine.g, &ng); swap(&fine.b, &nb)
      }
      pyramid[lvl] = fine
    }

    let solvedR = pyramid[0].r, solvedG = pyramid[0].g, solvedB = pyramid[0].b
    var outBuf = [UInt8](repeating: 0, count: w * h * 4)
    let sxRatio = Float(pw - 1) / Float(max(1, w - 1))
    let syRatio = Float(ph - 1) / Float(max(1, h - 1))

    sel.withUnsafeBufferPointer { selBuf in
      solvedR.withUnsafeBufferPointer { srBuf in
        solvedG.withUnsafeBufferPointer { sgBuf in
          solvedB.withUnsafeBufferPointer { sbBuf in
            outBuf.withUnsafeMutableBufferPointer { oBuf in
              nonisolated(unsafe) let selBase = selBuf.baseAddress!
              nonisolated(unsafe) let sr = srBuf.baseAddress!
              nonisolated(unsafe) let sg = sgBuf.baseAddress!
              nonisolated(unsafe) let sb = sbBuf.baseAddress!
              nonisolated(unsafe) let oBase = oBuf.baseAddress!
              DispatchQueue.concurrentPerform(iterations: h) { y in
                let fy = Float(y) * syRatio
                let y0 = min(ph - 1, Int(fy)), y1 = min(ph - 1, y0 + 1), ty = fy - Float(y0)
                let selRow = selBase + y * w
                let oRow = oBase + y * w * 4
                for x in 0..<w {
                  let cov = selRow[x]
                  if cov == 0 { continue }
                  let fx = Float(x) * sxRatio
                  let x0 = min(pw - 1, Int(fx)), x1 = min(pw - 1, x0 + 1), tx = fx - Float(x0)
                  let i00 = y0 * pw + x0, i10 = y0 * pw + x1, i01 = y1 * pw + x0, i11 = y1 * pw + x1
                  let rv = (sr[i00] + (sr[i10] - sr[i00]) * tx) * (1 - ty) + (sr[i01] + (sr[i11] - sr[i01]) * tx) * ty
                  let gv = (sg[i00] + (sg[i10] - sg[i00]) * tx) * (1 - ty) + (sg[i01] + (sg[i11] - sg[i01]) * tx) * ty
                  let bv = (sb[i00] + (sb[i10] - sb[i00]) * tx) * (1 - ty) + (sb[i01] + (sb[i11] - sb[i01]) * tx) * ty
                  let o = x * 4
                  oRow[o] = UInt8(max(0, min(255, Int(rv + 0.5))))
                  oRow[o + 1] = UInt8(max(0, min(255, Int(gv + 0.5))))
                  oRow[o + 2] = UInt8(max(0, min(255, Int(bv + 0.5))))
                  oRow[o + 3] = cov
                }
              }
            }
          }
        }
      }
    }

    let fillSurf = outBuf.withUnsafeBufferPointer {
      Surface.fromPackedRGBA8Parallel($0.baseAddress!, width: w, height: h, colorEncoding: srcSurf.colorEncoding)
    }
    if outputNewLayer {
      let layer = Layer(name: "Content-Aware Fill", content: .raster(fillSurf))
      doc.layers.insert(layer, at: lpos + 1)
      doc.activeLayerID = layer.id
    } else {
      doc.layers[lpos].content = .raster(fillSurf)
      doc.layers[lpos].x = 0
      doc.layers[lpos].y = 0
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
  Object.defineProperty($, "hiresTimer", { get: function() { return __psHiresTimer(); } });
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
  var RasterizeType = { TEXTCONTENTS: 1, SHAPE: 2, FILLCONTENT: 3, LAYERCLIPPINGPATH: 4, ENTIRELAYER: 5, LINKEDLAYERS: 6 };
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
  var ColorBlendMode = BlendMode;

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
  ActionDescriptor.prototype.putReference = function(k, r) {
    this._fields[typeIDToStringID(k)] = (r && r._items) ? r._items : [];
  };
  ActionDescriptor.prototype.putList = function(k, l) {
    this._fields[typeIDToStringID(k)] = (l && l._items) ? l._items : [];
  };

  function ActionReference() { this._items = []; }
  ActionReference.prototype.putName = function(c, n) { this._items.push({ kind: "name", c: typeIDToStringID(c), n: String(n) }); };
  ActionReference.prototype.putProperty = function(c, k) { this._items.push({ kind: "prop", c: typeIDToStringID(c), key: typeIDToStringID(k) }); };
  ActionReference.prototype.putIdentifier = function(c, id) { this._items.push({ kind: "id", c: typeIDToStringID(c), id: id | 0 }); };
  ActionReference.prototype.putEnumerated = function(c, t, v) { this._items.push({ kind: "enum", c: typeIDToStringID(c), t: typeIDToStringID(t), v: typeIDToStringID(v) }); };
  ActionReference.prototype.putIndex = function(c, i) { this._items.push({ kind: "index", c: typeIDToStringID(c), i: i | 0 }); };
  ActionReference.prototype.putOffset = function(c, o) { this._items.push({ kind: "offset", c: typeIDToStringID(c), o: o | 0 }); };

  function ActionList() { this._items = []; }
  ActionList.prototype.putDouble = function(v) { this._items.push(v); };
  ActionList.prototype.putInteger = function(v) { this._items.push(v | 0); };
  ActionList.prototype.putBoolean = function(v) { this._items.push(!!v); };
  ActionList.prototype.putString = function(v) { this._items.push(String(v)); };
  ActionList.prototype.putUnitDouble = function(u, v) {
    this._items.push({ _unit: typeIDToStringID(u), _value: v });
  };
  ActionList.prototype.putEnumerated = function(t, v) {
    this._items.push({ _enum: typeIDToStringID(t), _value: typeIDToStringID(v) });
  };
  ActionList.prototype.putObject = function(c, d) {
    var obj = Object.assign({ _obj: typeIDToStringID(c) }, d ? d._fields : {});
    this._items.push(obj);
  };
  ActionList.prototype.putReference = function(r) {
    this._items.push((r && r._items) ? r._items : []);
  };
  ActionList.prototype.putList = function(l) {
    this._items.push((l && l._items) ? l._items : []);
  };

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
    proxy.rasterize = function(t) { __psLayerOp(docID, layerID, "rasterize", [Number(t) || 5]); };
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
      invert: function() { __psDocOp(docID, "invertSelection", []); },
      expand: function(r) { __psDocOp(docID, "expandSelection", [Number(r) || 1]); },
      contract: function(r) { __psDocOp(docID, "contractSelection", [Number(r) || 1]); },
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
    Object.defineProperty(sel, "bounds", {
      get: function() {
        var b = __psSelBounds(docID);
        if (!b) throw new Error("No selection");
        return b;
      }
    });
    Object.defineProperties(doc, {
      name: { get: function() { return __psDocInfo(docID).name; } },
      width: { get: function() { return new UnitValue(__psDocInfo(docID).width, "px"); } },
      height: { get: function() { return new UnitValue(__psDocInfo(docID).height, "px"); } },
      resolution: { get: function() { return __psDocInfo(docID).resolution; } },
      fullName: { get: function() { return new File(__psDocInfo(docID).fullName); } },
      selection: { get: function() { return sel; } },
      activeHistoryState: {
        get: function() { return __psHistoryOp(docID, "get", 0); },
        set: function(tok) { __psHistoryOp(docID, "set", Number(tok) || 0); }
      },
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
  Object.defineProperty(this, "activeDocument", {
    get: function() { return app.activeDocument; },
    set: function(doc) { app.activeDocument = doc; }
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
