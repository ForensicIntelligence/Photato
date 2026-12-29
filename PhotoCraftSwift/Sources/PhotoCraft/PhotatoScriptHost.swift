import AppKit
import Foundation
import PhotoCraftCore
import PhotoCraftImaging

/// Desktop macOS host bridge connecting `PhotoshopScriptingEngine` (`.jsx` / UXP) to native
/// AppKit dialogs (`NSAlert`, `NSOpenPanel`, `NSSavePanel`, live interactive `ScriptUI`),
/// `DocumentIO` (`app.open` / `doc.saveAs`), and multi-document `CraftDocumentController` sessions.
enum PhotatoScriptHost {
  private static func onMain<T: Sendable>(_ work: @MainActor @Sendable () -> T) -> T {
    if Thread.isMainThread {
      return MainActor.assumeIsolated(work)
    }
    return DispatchQueue.main.sync {
      MainActor.assumeIsolated(work)
    }
  }

  static func makeDesktopBridge() -> PhotoshopScriptHostBridge {
    PhotoshopScriptHostBridge(
      onAlert: { msg in
        onMain {
          let alert = NSAlert()
          alert.messageText = "Photato Script"
          alert.informativeText = msg
          alert.addButton(withTitle: "OK")
          _ = alert.runModal()
        }
      },
      onConfirm: { msg in
        onMain {
          let alert = NSAlert()
          alert.messageText = "Photato Script"
          alert.informativeText = msg
          alert.addButton(withTitle: "OK")
          alert.addButton(withTitle: "Cancel")
          return alert.runModal() == .alertFirstButtonReturn
        }
      },
      onPrompt: { msg, def in
        onMain {
          let alert = NSAlert()
          alert.messageText = "Photato Script"
          alert.informativeText = msg
          let field = NSTextField(string: def)
          field.frame = NSRect(x: 0, y: 0, width: 320, height: 24)
          alert.accessoryView = field
          alert.addButton(withTitle: "OK")
          alert.addButton(withTitle: "Cancel")
          guard alert.runModal() == .alertFirstButtonReturn else { return nil }
          return field.stringValue
        }
      },
      onOpenFileDialog: { prompt, multi in
        onMain {
          let panel = NSOpenPanel()
          panel.message = prompt
          panel.canChooseFiles = true
          panel.canChooseDirectories = false
          panel.allowsMultipleSelection = multi
          guard panel.runModal() == .OK else { return nil }
          return panel.urls.map(\.path)
        }
      },
      onSaveFileDialog: { prompt in
        onMain {
          let panel = NSSavePanel()
          panel.message = prompt
          panel.canCreateDirectories = true
          guard panel.runModal() == .OK else { return nil }
          return panel.url?.path
        }
      },
      onSelectFolderDialog: { prompt in
        onMain {
          let panel = NSOpenPanel()
          panel.message = prompt
          panel.canChooseFiles = false
          panel.canChooseDirectories = true
          panel.allowsMultipleSelection = false
          guard panel.runModal() == .OK else { return nil }
          return panel.url?.path
        }
      },
      onShowScriptUI: { title, widgets in
        onMain { presentNativeScriptUIDialog(title: title, widgets: widgets) }
      },
      onOpenDocument: { url in
        try DocumentIO.read(url)
      },
      onSaveDocument: { doc, url, fmtHint, quality in
        let ext = fmtHint.isEmpty ? url.pathExtension.lowercased() : fmtHint.lowercased()
        let fmt = DocumentIO.Format(fileExtension: ext) ?? .png
        var opts = RasterEncodingOptions()
        if fmt == .jpeg {
          // Photoshop JPEGSaveOptions.quality is 0..12; SaveForWeb is 0..100
          opts.jpegQuality = quality <= 12
            ? max(1, min(100, Int((Double(max(0, min(12, quality))) / 12.0 * 100.0).rounded())))
            : max(1, min(100, quality))
        }
        let data = try DocumentIO.encode(doc, format: fmt, options: opts)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
      },
      onFlattenDocument: { doc in
        try Renderer.composite(doc)
      },
      onSelectSubject: { doc, layerID, sampleAll in
        try selectSubjectSynchronously(document: doc, layerID: layerID, sampleAllLayers: sampleAll)
      }
    )
  }

  /// Runs Photato's real Apple Vision / BiRefNet subject detector synchronously for ExtendScript `autoCutout`,
  /// smoothly handling large > 8 MP studio images (e.g. 12.2 MP & 16.4 MP) by scaling to Vision's optimal window
  /// and projecting the resulting mask back to full document dimensions.
  private static func selectSubjectSynchronously(
    document: CraftDocument,
    layerID: UUID,
    sampleAllLayers: Bool
  ) throws -> SelectionMask {
    let w = document.width, h = document.height
    guard let layer = document.layers.first(where: { $0.id == layerID }),
      case .raster(let srcSurf) = layer.content
    else {
      throw CraftError.invalid("Select Subject requires a raster or Smart Object layer.")
    }
    let maxDim = max(w, h)
    let workSurf: Surface
    if maxDim > 1280 {
      let scale = 1280.0 / Double(maxDim)
      let nw = max(16, Int((Double(srcSurf.width) * scale).rounded()))
      let nh = max(16, Int((Double(srcSurf.height) * scale).rounded()))
      workSurf = (try? PhotoshopCalibratedEngine.resize(srcSurf, width: nw, height: nh, method: .bilinear)) ?? srcSurf
    } else if sampleAllLayers {
      workSurf = (try? Renderer.composite(document)) ?? srcSurf
    } else {
      workSurf = srcSurf
    }
    final class MaskBox: @unchecked Sendable {
      var mask: SelectionMask?
      var error: Error?
    }
    let box = MaskBox()
    let sema = DispatchSemaphore(value: 0)
    Task.detached(priority: .userInitiated) {
      defer { sema.signal() }
      do {
        let detector = VisionForegroundDetector()
        box.mask = try await detector.mask(for: workSurf)
      } catch {
        box.error = error
      }
    }
    sema.wait()
    if let err = box.error { throw err }
    guard let smallMask = box.mask else {
      throw CraftError.invalid("Subject detection returned no mask.")
    }
    if smallMask.width == w && smallMask.height == h {
      return smallMask
    }
    // Bilinear-upscale subject mask cleanly to full document dimensions
    let sb = try smallMask.bytes
    let sw = smallMask.width, sh = smallMask.height
    var out = [UInt8](repeating: 0, count: w * h)
    let sx = Float(sw - 1) / Float(max(1, w - 1))
    let sy = Float(sh - 1) / Float(max(1, h - 1))
    sb.withUnsafeBufferPointer { sBuf in
      out.withUnsafeMutableBufferPointer { oBuf in
        nonisolated(unsafe) let sBase = sBuf.baseAddress!
        nonisolated(unsafe) let oBase = oBuf.baseAddress!
        DispatchQueue.concurrentPerform(iterations: h) { y in
          let fy = Float(y) * sy
          let y0 = min(sh - 1, Int(fy)), y1 = min(sh - 1, y0 + 1), ty = fy - Float(y0)
          let oRow = oBase + y * w
          for x in 0..<w {
            let fx = Float(x) * sx
            let x0 = min(sw - 1, Int(fx)), x1 = min(sw - 1, x0 + 1), tx = fx - Float(x0)
            let v00 = Float(sBase[y0 * sw + x0]), v10 = Float(sBase[y0 * sw + x1])
            let v01 = Float(sBase[y1 * sw + x0]), v11 = Float(sBase[y1 * sw + x1])
            let v = (v00 + (v10 - v00) * tx) * (1 - ty) + (v01 + (v11 - v01) * tx) * ty
            oRow[x] = UInt8(max(0, min(255, Int(v + 0.5))))
          }
        }
      }
    }
    return try SelectionMask(width: w, height: h, bytes: out)
  }

  /// Dynamically renders an ExtendScript `ScriptUI` widget tree as a native macOS AppKit dialog
  /// and extracts every user-edited value back into `ScriptUIResult`.
  @MainActor
  private static func presentNativeScriptUIDialog(title: String, widgets: [ScriptUIWidget]) -> ScriptUIResult {
    var textFields: [String: NSTextField] = [:]
    var checkButtons: [String: NSButton] = [:]
    var sliders: [String: NSSlider] = [:]
    var popups: [String: NSPopUpButton] = [:]

    func buildView(for widget: ScriptUIWidget) -> NSView? {
      switch widget.type {
      case "statictext":
        let lbl = NSTextField(labelWithString: widget.text)
        lbl.font = .systemFont(ofSize: 12.5)
        lbl.lineBreakMode = .byWordWrapping
        return lbl
      case "edittext":
        let tf = NSTextField(string: widget.text)
        tf.widthAnchor.constraint(greaterThanOrEqualToConstant: 240).isActive = true
        textFields[widget.id] = tf
        return tf
      case "checkbox":
        let cb = NSButton(checkboxWithTitle: widget.text, target: nil, action: nil)
        cb.state = widget.boolValue ? .on : .off
        checkButtons[widget.id] = cb
        return cb
      case "radiobutton":
        let rb = NSButton(radioButtonWithTitle: widget.text, target: nil, action: nil)
        rb.state = widget.boolValue ? .on : .off
        checkButtons[widget.id] = rb
        return rb
      case "slider":
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 8
        let s = NSSlider(value: widget.value, minValue: widget.minValue, maxValue: widget.maxValue, target: nil, action: nil)
        s.widthAnchor.constraint(greaterThanOrEqualToConstant: 200).isActive = true
        let valLbl = NSTextField(labelWithString: String(format: "%.1f", widget.value))
        valLbl.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        valLbl.widthAnchor.constraint(greaterThanOrEqualToConstant: 42).isActive = true
        row.addArrangedSubview(s)
        row.addArrangedSubview(valLbl)
        sliders[widget.id] = s
        return row
      case "dropdownlist", "listbox":
        let pop = NSPopUpButton(frame: .zero, pullsDown: false)
        pop.addItems(withTitles: widget.items.isEmpty ? ["(Empty)"] : widget.items)
        if widget.selectedIndex >= 0 && widget.selectedIndex < pop.numberOfItems {
          pop.selectItem(at: widget.selectedIndex)
        }
        pop.widthAnchor.constraint(greaterThanOrEqualToConstant: 200).isActive = true
        popups[widget.id] = pop
        return pop
      case "panel":
        let box = NSBox()
        box.title = widget.text
        let inner = NSStackView()
        inner.orientation = .vertical
        inner.alignment = .leading
        inner.spacing = 8
        inner.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
        for child in widget.children {
          if let v = buildView(for: child) { inner.addArrangedSubview(v) }
        }
        box.contentView = inner
        return box
      case "group":
        let grp = NSStackView()
        grp.orientation = .vertical
        grp.alignment = .leading
        grp.spacing = 8
        for child in widget.children {
          if let v = buildView(for: child) { grp.addArrangedSubview(v) }
        }
        return grp
      case "button":
        // OK / Cancel buttons are provided natively by the modal chrome
        return nil
      default:
        return nil
      }
    }

    let root = NSStackView()
    root.orientation = .vertical
    root.alignment = .leading
    root.spacing = 10
    for w in widgets {
      if let v = buildView(for: w) {
        root.addArrangedSubview(v)
      }
    }
    let dialog = PhotoshopModalDialog(
      title: title,
      subtitle: nil,
      content: root,
      okTitle: "OK",
      cancelTitle: "Cancel",
      minWidth: 360
    )
    let resp = dialog.runModal()
    var res = ScriptUIResult(code: resp == .OK ? 1 : 2)
    for (k, tf) in textFields { res.textValues[k] = tf.stringValue }
    for (k, cb) in checkButtons { res.boolValues[k] = cb.state == .on }
    for (k, s) in sliders { res.numValues[k] = s.doubleValue }
    for (k, pop) in popups { res.selectionIndices[k] = max(0, pop.indexOfSelectedItem) }
    return res
  }

  /// Runs a `.jsx` / `.js` file against the full live Photato multi-document workspace.
  @MainActor
  static func runScriptFile(_ url: URL, controller: CraftDocumentController) {
    do {
      let source = try String(contentsOf: url, encoding: .utf8)
      runScriptSource(source, title: "Script: \(url.lastPathComponent)", scriptURL: url, controller: controller)
    } catch {
      NSApp.presentError(error)
    }
  }

  /// Runs an ExtendScript / UXP script source string against ALL open documents in `controller`
  /// (and supports `app.open`, `app.documents.add`, `doc.saveAs`, `doc.close`, `#include`, `ScriptUI`).
  @MainActor
  static func runScriptSource(
    _ scriptSource: String,
    title: String,
    scriptURL: URL? = nil,
    controller: CraftDocumentController
  ) {
    let openDocs = controller.documents.compactMap { $0 as? CraftNSDocument }
    let activeDoc = controller.documentWindows.activeDocument ?? openDocs.first
    var initialEntries: [PhotoshopScriptDocumentEntry] = []
    var entryToDoc: [UUID: CraftNSDocument] = [:]
    var activeIndex = 0
    for (i, nsDoc) in openDocs.enumerated() {
      let entryID = UUID()
      initialEntries.append(PhotoshopScriptDocumentEntry(
        id: entryID,
        document: nsDoc.store.document,
        fileURL: nsDoc.fileURL ?? nsDoc.importedSourceURL,
        modified: false
      ))
      entryToDoc[entryID] = nsDoc
      if nsDoc === activeDoc { activeIndex = i }
    }
    let bridge = makeDesktopBridge()
    let snapshot = initialEntries
    let startActive = activeIndex

    Task { @MainActor in
      let (report, finalEntries, finalActive) = await Task.detached(priority: .userInitiated) {
        var entries = snapshot
        var cur = startActive
        let rep = PhotoshopScriptingEngine.run(
          script: scriptSource,
          scriptURL: scriptURL,
          documents: &entries,
          activeIndex: &cur,
          bridge: bridge
        )
        return (rep, entries, cur)
      }.value

      guard report.ok else {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "\(title) Failed"
        alert.informativeText = report.error ?? "ExtendScript execution failed."
        alert.addButton(withTitle: "OK")
        _ = alert.runModal()
        return
      }

      let survivingIDs = Set(finalEntries.map(\.id))
      // 1. Close any existing documents closed by `doc.close()`
      for (id, nsDoc) in entryToDoc where !survivingIDs.contains(id) {
        nsDoc.close()
      }
      // 2. Apply edits to modified existing documents (each as a single undoable transaction)
      //    and open any newly created or `app.open()`ed documents in real Photato windows/tabs.
      var docByEntryID: [UUID: CraftNSDocument] = [:]
      for entry in finalEntries {
        if let existing = entryToDoc[entry.id] {
          docByEntryID[entry.id] = existing
          if entry.modified {
            let orig = existing.store.document
            let updated = entry.document
            existing.store.performGeometry(label: title) { _ in
              .preparedAction(.init(source: orig, result: updated, title: title))
            }
          }
        } else {
          let newDoc = CraftNSDocument(model: entry.document)
          if let u = entry.fileURL { newDoc.importedSourceURL = u }
          controller.addDocument(newDoc)
          newDoc.makeWindowControllers()
          newDoc.showWindows()
          if entry.modified { newDoc.updateChangeCount(.changeDone) }
          docByEntryID[entry.id] = newDoc
        }
      }
      if finalEntries.indices.contains(finalActive),
        let activeTarget = docByEntryID[finalEntries[finalActive].id]
      {
        activeTarget.showWindows()
        let outSummary = report.stdout.last.map { " | \($0)" } ?? ""
        activeTarget.store.status = "\(title) OK (\(report.actionsExecuted) ops)\(outSummary)"
      }
    }
  }
}
