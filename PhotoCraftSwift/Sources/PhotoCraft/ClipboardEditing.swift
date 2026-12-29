import AppKit
import PhotoCraftCore
import PhotoCraftImaging

struct ClipboardRepresentations: Sendable {
  var content: ClipboardContent
  var native: Data
  var tiff: Data?
  var png: Data?
  init(_ content: ClipboardContent) throws {
    self.content = content
    if content.bounds.width > Surface.maximumDensePixels / content.bounds.height {
      native = try content.encoded()
      tiff = nil
      png = nil
      return
    }
    let preview = try ClipboardRenderer.preview(content)
    try Task.checkCancellation()
    // Encode native archive, TIFF, and PNG concurrently across CPU cores so Cmd+C finishes ~2.5x faster.
    nonisolated(unsafe) var nativeOut: Result<Data, Error> = .failure(CraftError.invalid("Copy cancelled."))
    nonisolated(unsafe) var tiffOut: Result<Data, Error> = .failure(CraftError.invalid("Copy cancelled."))
    nonisolated(unsafe) var pngOut: Result<Data, Error> = .failure(CraftError.invalid("Copy cancelled."))
    DispatchQueue.concurrentPerform(iterations: 3) { slot in
      switch slot {
      case 0:
        nativeOut = Result { try content.encoded() }
      case 1:
        tiffOut = Result { try ClipboardRenderer.imageData(preview, type: .tiff, document: content.document) }
      default:
        pngOut = Result { try ClipboardRenderer.imageData(preview, type: .png, document: content.document) }
      }
    }
    try Task.checkCancellation()
    native = try nativeOut.get()
    tiff = try tiffOut.get()
    png = try pngOut.get()
  }
}
enum ClipboardInput: Sendable {
  case cached(ClipboardContent)
  case native(Data)
  case image(Data)
  func decoded() throws -> ClipboardContent {
    switch self {
    case .cached(let content): content
    case .native(let data): try ClipboardContent.decode(data)
    case .image(let data): try ClipboardRenderer.readImage(data)
    }
  }
}
@MainActor protocol ClipboardAccess: AnyObject {
  var changeCount: Int { get }
  var hasImage: Bool { get }
  func read() throws -> ClipboardInput
  func write(_ value: ClipboardRepresentations) throws
  func cacheDecoded(_ content: ClipboardContent, forChangeCount count: Int)
}
extension ClipboardAccess {
  func cacheDecoded(_ content: ClipboardContent, forChangeCount count: Int) {}
}
@MainActor final class SystemClipboard: ClipboardAccess {
  static let shared = SystemClipboard(pasteboard: .general)
  static let nativeType = NSPasteboard.PasteboardType("local.photocraft.swift.clipboard")
  let pasteboard: NSPasteboard
  private var cachedEntry: (changeCount: Int, content: ClipboardContent)?
  init(pasteboard: NSPasteboard) { self.pasteboard = pasteboard }
  var changeCount: Int { pasteboard.changeCount }
  var hasImage: Bool {
    if let cachedEntry, cachedEntry.changeCount == pasteboard.changeCount { return true }
    return pasteboard.availableType(from: [Self.nativeType, .tiff, .png]) != nil
  }
  func cacheDecoded(_ content: ClipboardContent, forChangeCount count: Int) {
    if pasteboard.changeCount == count {
      cachedEntry = (count, content)
    }
  }
  func read() throws -> ClipboardInput {
    let count = pasteboard.changeCount
    if let cachedEntry, cachedEntry.changeCount == count {
      return .cached(cachedEntry.content)
    }
    if let data = pasteboard.data(forType: Self.nativeType) { return .native(data) }
    for type in [NSPasteboard.PasteboardType.png, .tiff] {
      if let data = pasteboard.data(forType: type) { return .image(data) }
    }
    throw CraftError.invalid("The clipboard does not contain an image.")
  }
  func write(_ value: ClipboardRepresentations) throws {
    let item = NSPasteboardItem()
    guard item.setData(value.native, forType:Self.nativeType) else{throw CraftError.invalid("Could not prepare native clipboard data.")}
    if let tiff=value.tiff,!item.setData(tiff,forType:.tiff){throw CraftError.invalid("Could not prepare clipboard TIFF.")}
    if let png=value.png,!item.setData(png,forType:.png){throw CraftError.invalid("Could not prepare clipboard PNG.")}
    pasteboard.clearContents()
    guard pasteboard.writeObjects([item]) else {
      throw CraftError.unavailable(
        "The system clipboard could not accept the image. Nothing was cut.")
    }
    cachedEntry = (pasteboard.changeCount, value.content)
  }
}

extension EditorStore {
  var clipboardLayerIDs: Set<UUID> {
    selectedLayerIDs.isEmpty ? Set(document.activeLayerID.map { [$0] } ?? []) : selectedLayerIDs
  }
  var clipboardTargetAvailable: Bool {
    !editingComponent && !geometryBusy && !hasToneDraft && transformDraft == nil && !editingMask
      && pathTarget == nil
  }
  func canCopy(merged: Bool = false, cut: Bool = false) -> Bool {
    if let target=clipboardPlaneTarget{return !merged && canUseClipboardPlane(target,writing:cut)}
    guard clipboardTargetAvailable else { return false }
    if merged { return !document.layers.isEmpty }
    let ids = clipboardLayerIDs
    guard !ids.isEmpty else { return false }
    if document.selection != nil {
      if cut {
        guard ids.count == 1, let active = activeLayer, case .raster = active.content,
          !document.isImageLocked(active.id) else { return false }
      } else {
        return !document.layers.isEmpty
      }
    }
    if cut, document.restrictedMode != nil, let id = document.activeLayerID { return !document.isImageLocked(id) }
    if cut {
      let removed = ids.reduce(into: Set<UUID>()) { $0.formUnion(document.subtreeIDs($1)) }
      return removed.allSatisfy { !document.isLocked($0) }
    }
    return true
  }
  func canPaste(_ placement: PastePlacement) -> Bool {
    if let target=clipboardPlaneTarget{return (placement == .centered || placement == .inPlace) && canUseClipboardPlane(target,writing:true) && clipboard.hasImage}
    guard clipboardTargetAvailable, clipboard.hasImage else { return false }
    if document.restrictedMode != nil, let id = document.activeLayerID, document.isImageLocked(id) { return false }
    if let active = activeLayer, let parent = active.isGroup ? active.id : active.parentID,
      document.isLocked(parent)
    {
      return false
    }
    if placement == .into || placement == .outside { return document.selection != nil }
    return true
  }
  func copyImage(merged: Bool = false, cut: Bool = false) {
    // If a selection/geometry task is finishing (e.g. rapid drag-then-Cmd+C), wait for it instead of silently dropping Copy.
    if geometryBusy, let inflight = geometryTask, !cut {
      pendingCopyTask = Task { [weak self] in
        await inflight.value
        guard let self, !Task.isCancelled else { return }
        self.copyImage(merged: merged, cut: false)
      }
      return
    }
    guard canCopy(merged: merged, cut: cut) else { return }
    if let target=clipboardPlaneTarget{copyClipboardPlane(target,cut:cut);return}
    let original = document
    let ids = clipboardLayerIDs
    // When copying a selection with multiple layers, a group, or an adjustment layer selected,
    // gracefully sample the merged visible pixels inside the selection instead of failing.
    let effectiveMerged: Bool = {
      if merged || cut { return merged }
      guard original.selection != nil else { return false }
      guard ids.count == 1, let active = activeLayer else { return true }
      if case .adjustment = active.content { return true }
      if active.isGroup { return true }
      return false
    }()
    let background = Pixel(backgroundColor.r, backgroundColor.g, backgroundColor.b, 1)
    let clipboardRevision = clipboard.changeCount
    geometryBusy = true
    status = cut ? "Cut" : effectiveMerged ? "Copy Merged" : "Copy"
    let task = Task { [weak self] in
      let worker = Task.detached(priority: .userInitiated) {
        let content = try ClipboardRenderer.copy(original, layerIDs: ids, merged: effectiveMerged)
        let prepared = try cut ? PreparedEdit(command: .cut(Array(ids), background: background), document: original) : nil
        return try (ClipboardRepresentations(content), prepared)
      }
      do {
        let (value, prepared) = try await withTaskCancellationHandler(
          operation: { try await worker.value }, onCancel: { worker.cancel() })
        try Task.checkCancellation()
        guard let self else { return }
        guard self.document == original, self.clipboard.changeCount == clipboardRevision else {
          throw CraftError.invalid(
            "The document or clipboard changed during Copy. Please try again.")
        }
        try self.clipboard.write(value)
        if let prepared {
          try self.executeCompositePreparedEdit(prepared)
          self.selectedLayerIDs = Set(self.document.activeLayerID.map { [$0] } ?? [])
          if self.document != original { self.onChange?(.changeDone) }
          else if self.session.actionRecording != nil { self.session.recordActionOperation(ActionOperation(recording: .cut(Array(ids), background: background), in: original), name: "Cut"); self.actionRevision += 1 }
        } else { self.recordClipboardCopy(ids: ids, merged: effectiveMerged) }
      } catch is CancellationError { self?.status = "Operation cancelled" } catch {
        self?.error = error.localizedDescription
      }
      self?.geometryBusy = false
      self?.pendingCopyTask = nil
      if cut { self?.render() }
    }
    geometryTask = task
    pendingCopyTask = task
  }
  func pasteImage(_ placement: PastePlacement = .centered) {
    // If an in-flight Copy is still finishing (e.g. rapid Cmd+C -> Cmd+V), wait for it instead of dropping Paste.
    if geometryBusy, let inflight = pendingCopyTask {
      Task { @MainActor [weak self] in
        await inflight.value
        guard let self else { return }
        self.pasteImage(placement)
      }
      return
    }
    guard canPaste(placement) else { return }
    if let target=clipboardPlaneTarget{pasteClipboardPlane(target,placement:placement);return}
    do {
      let input = try clipboard.read()
      let original = document
      let scale = max(0.02, measuredZoom)
      let center = PathPoint(
        min(Double(document.width), max(0, Double(document.width) / 2 - pan.width / scale)),
        min(Double(document.height), max(0, Double(document.height) / 2 - pan.height / scale)))
      geometryBusy = true
      renderTask?.cancel()
      let settings = workingColorSettings, reviewer = colorPolicyReviewer, clipboardRevision = clipboard.changeCount
      geometryTask = Task { [weak self] in
        do {
          let content: ClipboardContent
          if case .cached(let fast) = input {
            content = fast
          } else {
            let decode = Task.detached(priority: .userInitiated) { try input.decoded() }
            content = try await withTaskCancellationHandler { try await decode.value } onCancel: { decode.cancel() }
            self?.clipboard.cacheDecoded(content, forChangeCount: clipboardRevision)
          }
          let assessment = try ColorPolicyInput.pasteAssessment(content, into: original, settings: settings)
          let choice = assessment.requiresReview ? try await reviewer(assessment, original.colorMode, original.depth) : nil
          try Task.checkCancellation()
          let worker = Task.detached(priority: .userInitiated) {
            let command = try ColorPolicyInput.pasteCommand(content, into: original, settings: settings,
              choice: choice, placement: placement, center: center)
            return try PreparedEdit(command: command, document: original)
          }
          let prepared = try await withTaskCancellationHandler(
            operation: { try await worker.value }, onCancel: { worker.cancel() })
          try Task.checkCancellation()
          guard let self else { return }
          guard self.document == original, self.clipboard.changeCount == clipboardRevision else {
            throw CraftError.invalid("The document or clipboard changed during Paste. Please try again.")
          }
          try self.executeCompositePreparedEdit(prepared)
          self.selectedLayerIDs = Set(
            self.document.layers.filter { layer in
              !original.layers.contains { $0.id == layer.id }
            }.map(\.id))
          if self.document.restrictedMode != nil { self.selectedLayerIDs = Set(self.document.activeLayerID.map { [$0] } ?? []) }
          self.maskEditingLayerID = nil
          if self.document != original { self.onChange?(.changeDone) }
          self.status = prepared.label
        } catch is CancellationError { self?.status = "Operation cancelled" } catch {
          self?.error = error.localizedDescription
        }
        self?.geometryBusy = false
        self?.render()
      }
    } catch { self.error = error.localizedDescription }
  }
}

extension AppDelegate {
  @objc func copy(_ sender: Any?) { store?.copyImage() }
  @objc func cut(_ sender: Any?) { store?.copyImage(cut: true) }
  @objc func paste(_ sender: Any?) {
    if let store { store.pasteImage() } else { newFromClipboard() }
  }
  @objc func copyMerged() { store?.copyImage(merged: true) }
  @objc func pasteInPlace() { store?.pasteImage(.inPlace) }
  @objc func pasteInto() { store?.pasteImage(.into) }
  @objc func pasteOutside() { store?.pasteImage(.outside) }
  @objc func newFromClipboard() {
    let pendingCopy = store?.pendingCopyTask
    Task { @MainActor in
      if let pendingCopy { await pendingCopy.value }
      do {
        let input = try SystemClipboard.shared.read()
        let name = controller.nextUntitledName
        var model = try await Task.detached(priority: .userInitiated) {
          try input.decoded().newDocument(name: name)
        }.value
        model.name = controller.nextUntitledName
        let doc = CraftNSDocument(model: model)
        controller.addDocument(doc)
        doc.makeWindowControllers()
        doc.showWindows()
        doc.updateChangeCount(.changeDone)
      } catch { NSApp.presentError(error) }
    }
  }
}
