import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

@MainActor final class CraftNSDocument: NSDocument {
  nonisolated static let nativeType = "local.photocraft.swift.document"
  var smartObjectEditLink: SmartObjectEditLink?
  var scriptEventOrigin: ScriptEventKind?
  let store: EditorStore
  var rememberedPrintInfo: NSPrintInfo?
  var printJob: NativePrintJob?
  var printTask: Task<Void, Never>?
  var printRunner: ((PreparedPrint, NSPrintInfo, @escaping @MainActor (Bool) -> Void) -> Void)?
  var fileOperationBusy = false
  var fileOperationTask: Task<Void, Never>?
  var closeWorkflowID: UUID?
  weak var closeSavePanel: NSSavePanel?
  var recoveryWriteBusy = false
  var lastRecoveryWriteFailed = false
  var recoverySnapshotRequested = false
  private var closeAfterRecovery = false
  private var recoveryContentGeneration: UInt64 = 0
  private var activeRecoveryGeneration: UInt64?
  private var savedRecoveryGeneration: UInt64?
  var recoveryEncoder: RecoveryEncoder?
  var recoveryGroupID = UUID()
  var recoverySnapshotContext: RecoverySnapshotContext?
  var recoveryRegistrationError: String?
  var recoverySourceRecord: RecoverySourceRecord?
  var pendingRecoveryContext: Data?
  var recoverySourceStatus: RecoverySourceStatus = .none
  var isRecoveredSource = false
  var sourceVerificationTask: Task<Void, Never>?
  var sourceVerificationGeneration = UUID()
  var recoverySourceAccessURL: URL?
  nonisolated let recoveryWrites = RecoveryWriteState()
  var copyPanel: NSSavePanel?
  var sourceSaveNeedsReview = false
  var preparedSaveOutput: (type: String, output: PreparedDocumentOutput, hidden: Bool)?
  var saveAccessory: DocumentCopyAccessory?
  var rememberedEncodingOptions: [DocumentIO.Format: RasterEncodingOptions] = [:]
  var saveEncoder: DocumentIO.Encoder?
  // Imported images are currently saved as native documents. Keep their open
  // identity separately so opening the source again focuses the existing edit.
  private var importedURL: URL?
  var importedSourceURL: URL? {
    get { fileURL == nil ? importedURL : nil }
    set { importedURL = newValue }
  }
  weak var ownerController: CraftDocumentController?
  static func blankModel(
    width: Int = 1200, height: Int = 800, depth: PixelDepth = .u8, background: Pixel = .white,
    name: String = "Untitled-1", mode: DocumentColorMode? = nil,
    profile: Data? = nil, resolution: Double? = nil
  ) throws -> CraftDocument {
    try DocumentCreation.blank(width: width, height: height, depth: depth,
      background: background, name: name, mode: mode, profile: profile, resolution: resolution)
  }
  /// AppKit's autosave/reopen factories initialize first, then call read(from:ofType:).
  /// This bounded placeholder is replaced before the recovered document is presented.
  override convenience init() {
    self.init(model: try! CraftDocument(width: 1, height: 1))
  }
  init(
    model: CraftDocument, actions: ActionLibrary? = nil, brushes: BrushLibrary? = nil, skies:SkyLibrary? = nil, shapes:ShapeLibrary? = nil, patterns:PatternLibrary? = nil, styles:StyleLibrary? = nil,
    prepareHistory: @escaping HistoryPreparation = NativeHistoryNavigation.prepare
  ) {
    store = EditorStore(document: model, patterns:patterns, styles:styles, actions: actions, brushes: brushes, skies:skies, shapes:shapes, prepareHistory: prepareHistory)
    super.init()
    fileType = Self.nativeType
    hasUndoManager = false
    displayName = model.name
    store.onChange = { [weak self] kind in self?.updateChangeCount(kind); self?.store.synchronizeLinkedArtwork() }
    store.imageGenerationSourceAvailable = { [weak self] in
      guard let self else{return false}
      return self.closeWorkflowID==nil && !self.closeAfterRecovery && !self.fileOperationBusy
    }
  }
  // Recovery must not replace the last explicit Save used by File > Revert.
  override class var autosavesInPlace: Bool { false }
  override func makeWindowControllers() {
    ownerController?.documentWindows.present(self)
  }
  var openRawDevelopmentOnDisplay = false
  var renderedCameraRawOpening: RenderedCameraRawOpening?
  var importedAtCameraRawPrecision = false
  var completedRawOpenMode: RawOpenMode?
  var completedRawWorkflow = RawWorkflowOutput()
  var rawOpenDNGStorage = RawDNGSettingsStorage.embedXMP
  var rawOpenDefaults = RawDefaults()
  var localRawSource: (layerID: UUID, original: RawSettingsSource, retainedBytes: Data)?
  var rawSettingsSaveTask: Task<RawSettingsSource, Error>?

  override func showWindows() {
    ownerController?.documentWindows.present(self)
    if openRawDevelopmentOnDisplay {
      openRawDevelopmentOnDisplay = false
      store.beginRawDevelopment()
      if store.filterDraft?.rawDevelopment != nil { store.initialRawDocument = self }
    } else if let opening = renderedCameraRawOpening {
      renderedCameraRawOpening = nil
      store.beginFilter(.cameraRaw)
      if store.filterDraft != nil {
        store.filterDraft?.renderedDeviceDepth = opening.deviceDepth
        store.initialRenderedCameraRawDocument = self
      }
    }
  }
  override func restoreWindow(
    withIdentifier identifier: NSUserInterfaceItemIdentifier, state: NSCoder,
    completionHandler: @escaping @Sendable (NSWindow?, (any Error)?) -> Void
  ) {
    makeWindowControllers()
    completionHandler(ownerController?.documentWindows.group(for: self)?.window, nil)
  }
  override var windowForSheet: NSWindow? {
    ownerController?.documentWindows.group(for: self)?.window ?? super.windowForSheet
  }
  override var hasUnautosavedChanges: Bool {
    (recoveryRegistrationError != nil && isDocumentEdited) || super.hasUnautosavedChanges
      || (autosavedContentsFileURL != nil
        && savedRecoveryGeneration.map { $0 != recoveryContentGeneration } == true)
  }
  override func updateChangeCount(_ change: NSDocument.ChangeType) {
    // Legacy autosavesElsewhere reports changeAutosaved, without a change token.
    // Its default count reset would otherwise mark edits made during writing as
    // already backed up. Retain the generation of the actual captured value.
    if change == .changeAutosaved {
      if let activeRecoveryGeneration { savedRecoveryGeneration = activeRecoveryGeneration }
    } else {
      recoveryContentGeneration &+= 1
      if change == .changeCleared { savedRecoveryGeneration = nil }
    }
    super.updateChangeCount(change)
    if !isDocumentEdited, !recoveryWriteBusy { retireRecoveryRegistration() }
    ownerController?.documentWindows.group(for: self)?.updateDocumentPresentation()
  }
  var photatoWindowTitle: String { "Photato - " + (displayName ?? store.document.name) }
  override nonisolated var displayName: String! {
    didSet {
      Task { @MainActor [weak self] in
        guard let self else { return }
        self.ownerController?.documentWindows.group(for: self)?.updateDocumentPresentation()
      }
    }
  }
  override var fileURL: URL? {
    didSet {
      Task { @MainActor [weak self] in
        guard let self else { return }
        if self.fileURL != nil { self.smartObjectEditLink = nil }
        if fileURL != nil { importedURL = nil }
        ownerController?.documentWindows.group(for: self)?.updateDocumentPresentation()
      }
    }
  }
  override func data(ofType typeName: String) throws -> Data {
    if let preparedSaveOutput, preparedSaveOutput.type == typeName,
      case .data(let bytes) = preparedSaveOutput.output
    {
      return bytes
    }
    guard let format = DocumentIO.Format(typeIdentifier: typeName) else {
      throw CraftError.unsupported("Unsupported save format.")
    }
    store.finishNumericField()
    store.finishLayerName()
    return try DocumentIO.encodeForPersistence(store.documentWithPrintSettings(store.document, format: format), format: format,
      options: effectiveEncodingOptions(compatibleRememberedEncodingOptions[format] ?? .init(), format: format, persistence: true))
  }
  override nonisolated func write(to url: URL, ofType typeName: String) throws {
    let prepared: (type: String, output: PreparedDocumentOutput, hidden: Bool)?
    if Thread.isMainThread {
      prepared = MainActor.assumeIsolated { preparedSaveOutput }
    } else {
      prepared = DispatchQueue.main.sync { preparedSaveOutput }
    }
    if let prepared, prepared.type == typeName {
      try prepared.output.write(to: url, destinationHidden: prepared.hidden)
    } else if typeName == Self.nativeType {
      // Direct native writes outside the coordinated recovery path.
      let snapshot: CraftDocument
      if Thread.isMainThread {
        snapshot = try MainActor.assumeIsolated {
          try store.documentWithPrintSettings(store.document, format: .native)
        }
      } else {
        snapshot = try DispatchQueue.main.sync {
          try store.documentWithPrintSettings(store.document, format: .native)
        }
      }
      try NativeArchive.write(snapshot, to: url)
    } else {
      try super.write(to: url, ofType: typeName)
    }
  }
  override nonisolated func canAsynchronouslyWrite(
    to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType
  ) -> Bool {
    typeName == Self.nativeType && NativeRecoveryWriting.isRecovery(saveOperation)
  }
  override nonisolated func write(
    to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType,
    originalContentsURL: URL?
  ) throws {
    guard typeName == Self.nativeType, NativeRecoveryWriting.isRecovery(saveOperation) else {
      try super.write(
        to: url, ofType: typeName, for: saveOperation, originalContentsURL: originalContentsURL)
      return
    }
    let snapshot = recoveryWrites.current()
    // The immutable value was captured on the main actor before super.save.
    // Release AppKit's main-thread wait before serialization or any test encoder.
    unblockUserInteraction()
    guard let snapshot else { throw CocoaError(.userCancelled) }
    defer { recoveryWrites.finish(snapshot.id) }
    do {
      try snapshot.encode(snapshot.document, url, snapshot.context)
    } catch let failure as AtomicFileWriter.PublicationFailure {
      recoveryWrites.recordPublicationFailure(failure, for: snapshot.id)
      throw failure
    }
  }
  override nonisolated class var readableTypes: [String] { DocumentIO.readableTypes }
  override nonisolated class var writableTypes: [String] { DocumentIO.Format.allCases.map(\.typeIdentifier) }
  override nonisolated class func isNativeType(_ type: String) -> Bool {
    DocumentIO.Format(typeIdentifier: type) != nil
  }
  override nonisolated var autosavingFileType: String? { Self.nativeType }
  override nonisolated func writableTypes(for saveOperation: NSDocument.SaveOperationType)
    -> [String]
  {
    if NativeRecoveryWriting.isRecovery(saveOperation) { return [Self.nativeType] }
    if Thread.isMainThread { return MainActor.assumeIsolated { saveFormats.map(\.typeIdentifier) } }
    return DispatchQueue.main.sync { saveFormats.map(\.typeIdentifier) }
  }
  @available(macOS 15.0, *)
  override var savePanelShowsFileFormatsControl: Bool { false }
  override nonisolated var fileTypeFromLastRunSavePanel: String? {
    if Thread.isMainThread {
      return MainActor.assumeIsolated { saveAccessory?.format.typeIdentifier }
    }
    return DispatchQueue.main.sync { saveAccessory?.format.typeIdentifier }
  }
  override func prepareSavePanel(_ panel: NSSavePanel) -> Bool {
    let formats = dialogSaveFormats
    guard !formats.isEmpty else { saveAccessory = nil; explainUnavailableSaveFormats(); return false }
    if closeWorkflowID != nil { closeSavePanel = panel }
    let accessory = DocumentCopyAccessory(
      panel: panel, initial: persistenceFormat,
      availableFormats: formats, saving: true, initialOptions: compatibleRememberedEncodingOptions,
      uncompressedPhotoshopDefault: fileHandlingPreferences.disablePSDCompression
        && store.document.depth != .u8, depth: store.document.depth, mode: store.document.colorMode,
      documentIsUntagged: store.document.profileIsUntagged == true, width: store.document.width, height: store.document.height,
      hasAlphaChannels: store.document.alphaChannels?.contains { $0.spot == nil } == true,
      hasSpotColors: store.document.alphaChannels?.contains { $0.spot != nil } == true)
    saveAccessory = accessory
    panel.accessoryView = accessory.view
    return super.prepareSavePanel(panel)
  }
  override func autosave(
    withImplicitCancellability autosavingIsImplicitlyCancellable: Bool,
    completionHandler: @escaping ((any Error)?) -> Void
  ) {
    guard ownerController?.recoveryIndex.isBusy != true, closeWorkflowID == nil, !recoveryWriteBusy, !fileOperationBusy || recoverySnapshotRequested,
      ownerController?.recoveryPreferences.value.enabled != false || recoverySnapshotRequested
    else {
      completionHandler(CocoaError(.userCancelled))
      return
    }
    do {
      if hasUnautosavedChanges, let index = ownerController?.recoveryIndex,
        let target = try index.backupURL(for: recoveryGroupID)
      {
        autosavedContentsFileURL = target
      }
    } catch {
      recoveryRegistrationError = "The private recovery location could not be prepared."
      lastRecoveryWriteFailed = true
      completionHandler(error)
      return
    }
    super.autosave(withImplicitCancellability: autosavingIsImplicitlyCancellable,
      completionHandler: completionHandler)
  }
  override func save(
    to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType,
    completionHandler: @escaping (Error?) -> Void
  ) {
    // Recovery autosaves arrive inside AppKit's file-access activity. Deferring
    // that call to a new Task loses its reentrant context and deadlocks AppKit.
    // Invoke super synchronously in that context; AppKit dispatches the captured
    // recovery value to its background writer and owns file coordination.
    // Recovery generations separately retain edits made during legacy autosaving.
    guard !NativeRecoveryWriting.isRecovery(saveOperation) else {
      // A previously scheduled AppKit autosave can arrive after the timer is disabled.
      guard ownerController?.recoveryPreferences.value.enabled != false || recoverySnapshotRequested
      else {
        completionHandler(CocoaError(.userCancelled))
        return
      }
      guard ownerController?.recoveryIndex.isBusy != true, closeWorkflowID == nil,
        !recoveryWriteBusy, !recoveryWrites.isBusy, !fileOperationBusy || recoverySnapshotRequested
      else {
        completionHandler(CocoaError(.userCancelled))
        return
      }
      let snapshotContext = RecoverySnapshotContext(recoveryID: recoveryGroupID,
        snapshotID: UUID(), documentID: store.document.id, sourceURL: fileURL,
        source: recoverySourceRecord)
      let context: Data
      let printSnapshot: CraftDocument
      do {
        context = try snapshotContext.encoded()
        printSnapshot = try store.documentWithPrintSettings(store.document, format: .native)
        try ownerController?.recoveryIndex.begin(snapshotContext, backupURL: url)
        recoveryRegistrationError = nil
      } catch {
        recoveryRegistrationError = "Recovery registration could not be saved. Existing backups are preserved."
        lastRecoveryWriteFailed = true
        completionHandler(error)
        return
      }
      guard let recoveryID = recoveryWrites.begin(printSnapshot, context: context,
        encoder: recoveryEncoder ?? NativeRecoveryWriting.write)
      else {
        try? ownerController?.recoveryIndex.remove([snapshotContext.snapshotID])
        completionHandler(CocoaError(.userCancelled))
        return
      }
      activeRecoveryGeneration = recoveryContentGeneration
      recoveryWriteBusy = true
      super.save(
        to: url, ofType: Self.nativeType, for: saveOperation
      ) { [weak self, recoveryID] error in
        var result: Error? = self?.recoveryWrites.takePublicationFailure(for: recoveryID) ?? error
        if let self {
          self.recoveryWrites.finish(recoveryID)
          if result == nil {
            self.savedRecoveryGeneration = self.activeRecoveryGeneration
            self.recoverySnapshotContext = snapshotContext
            do {
              if self.isDocumentEdited, self.autosavedContentsFileURL != nil {
                try self.ownerController?.recoveryIndex.finish(snapshotContext.snapshotID)
              } else {
                try self.ownerController?.recoveryIndex.retire(self.recoveryGroupID)
              }
              self.recoveryRegistrationError = nil
            } catch {
              self.recoveryRegistrationError = "The backup was written, but recovery registration needs attention."
              result = error
            }
          }
          self.activeRecoveryGeneration = nil
          self.recoveryWriteBusy = false
          self.lastRecoveryWriteFailed = result != nil
          if self.closeAfterRecovery {
            self.closeAfterRecovery = false
            self.close()
          }
        }
        completionHandler(result)
      }
      return
    }
    guard let format = DocumentIO.Format(typeIdentifier: typeName) else {
      completionHandler(CraftError.unsupported("Unsupported save format."))
      return
    }
    let options = saveOperation == .saveAsOperation && saveAccessory?.format == format
      ? saveAccessory?.encodingOptions : compatibleRememberedEncodingOptions[format]
    fileOperationTask = Task { [weak self] in
      guard let self else {
        completionHandler(CancellationError())
        return
      }
      defer { self.fileOperationTask = nil }
      do {
        try await self.persistDocument(
          to: url, format: format, operation: saveOperation, options: options,
          interactiveCompatibility: true, encoder: self.saveEncoder)
        completionHandler(nil)
      } catch { completionHandler(error) }
    }
  }
  func writePreparedDocument(to url: URL, type: String, operation: NSDocument.SaveOperationType)
    async throws
  {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
      super.save(to: url, ofType: type, for: operation) { error in
        if let error { continuation.resume(throwing: error) } else { continuation.resume() }
      }
    }
  }
  override nonisolated func fileNameExtension(
    forType typeName: String, saveOperation: NSDocument.SaveOperationType
  ) -> String? {
    if saveOperation == .saveOperation {
      let existing: String?
      if Thread.isMainThread {
        existing = MainActor.assumeIsolated {
          fileType == typeName ? fileURL?.pathExtension : nil
        }
      } else {
        existing = DispatchQueue.main.sync {
          fileType == typeName ? fileURL?.pathExtension : nil
        }
      }
      if let existing, !existing.isEmpty { return existing }
    }
    if let format = DocumentIO.Format(typeIdentifier: typeName) { return format.rawValue }
    return super.fileNameExtension(forType: typeName, saveOperation: saveOperation)
  }
  override nonisolated func read(from data: Data, ofType typeName: String) throws {
    let model = try DocumentIO.decode(
      data, native: typeName == Self.nativeType, name: "Imported Image")
    try applyDecodedDocument(model)
  }
  override nonisolated func read(from url: URL, ofType typeName: String) throws {
    // The declared type also covers recovery files without a visible extension.
    if typeName == Self.nativeType {
      let prepared = Thread.isMainThread
        ? MainActor.assumeIsolated { RecoveryReadHandoff.consume(url) } : nil
      let result = try prepared ?? NativeArchive.readRecovery(url)
      if prepared == nil { _ = try ColorManagement.space(for: result.document) }
      try applyDecodedDocument(result.document, recoveryContext: result.context)
    } else {
      try applyDecodedDocument(DocumentIO.read(url))
    }
  }
  private nonisolated func applyDecodedDocument(_ model: CraftDocument, recoveryContext: Data? = nil) throws {
    if Thread.isMainThread {
      try MainActor.assumeIsolated {
        guard !recoveryWriteBusy else {
          throw CraftError.invalid("Wait for the recovery backup before replacing this document.")
        }
        resetRecoverySource()
        pendingRecoveryContext = recoveryContext
        recoverySnapshotContext = RecoverySnapshotContext.decode(recoveryContext)
        if let recoverySnapshotContext { recoveryGroupID = recoverySnapshotContext.recoveryID }
        recoveryContentGeneration &+= 1
        store.layerOpacityDraft = nil
        store.layerFillOpacityDraft = nil
        store.finishNumericField(cancel: true)
        store.finishLayerName(cancel: true)
        store.layerVisibilityDraft = nil
        store.layerVisibilityIsolation = nil
        store.alphaEditingID = nil
        store.nonQuickMaskDocumentID = nil; store.nonQuickMaskID = nil
        store.alphaOverlay = false
        store.savedChannelVisibility=nil;store.temporaryMaskChannelVisibility=nil;store.channelVisibilitySweep=nil
        store.hiddenQuickMaskDocumentID=nil;store.hiddenQuickMaskID=nil
        store.componentTarget = .composite; store.modeComponentTargets = []; store.modeComponentVisibility = nil
        store.channelView = RGBChannelView()
        if store.document.id == model.id { store.restorePrintSettings(from: model) }
        store.session = EditorSession(document: model)
        rememberedPrintInfo = nil
        store.timelineVisible = model.animation != nil || model.videoTimeline != nil
        store.cancelRemove(); store.cancelRegionRetouch(); store.cancelCrop(); store.clearContentAwareScale(); store.cancelEmbeddedPlacement(); store.closePDFSourceEditors(); store.cancelSelectionTransform();store.transformDraft = nil
    resetPrintWorkspace()
    store.backgroundLayerDraft=nil
    store.proofWorkspace = nil
    store.inkChannelOptions = nil
    store.inkModeWorkspace?.close(); store.inkModeWorkspace = nil
    store.restrictedModeWorkspace?.close(); store.restrictedModeWorkspace = nil
    store.documentModeWorkspace?.close(); store.documentModeWorkspace = nil
    store.colorProfileWorkspace?.close(); store.colorProfileWorkspace = nil
    store.cancelWarp()
    store.skyWorkspace?.close(); store.skyWorkspace = nil
    store.contentAwareDraft?.close(); store.contentAwareDraft = nil
    store.cancelSelectionModify();store.selectionRecall=nil
    store.cancelMagneticLasso()
    store.colorRangeDraft?.close(); store.colorRangeDraft = nil
    store.selectMaskDraft?.close(); store.selectMaskDraft = nil
    store.stopBrushPreview();store.brushGesture = nil
    store.objectFinder.cancel(); store.peopleWorkspace.close()
    store.layerContentFilter.reset()
    store.cancelPathFill()
    store.cancelShapeCreation()
    store.layerPanelGeneration = UUID()
        store.invalidateHistory()
        store.geometryTask?.cancel()
        store.geometryBusy = false
        store.clearMaskView()
        store.maskEditingLayerID = nil
        store.layerPanelOptionsDraft = nil
        store.cancelChannelDialog()
        store.channelPanelOptionsDraft = nil
        store.render()
      }
    } else {
      try DispatchQueue.main.sync {
        guard !recoveryWriteBusy else {
          throw CraftError.invalid("Wait for the recovery backup before replacing this document.")
        }
        resetRecoverySource()
        pendingRecoveryContext = recoveryContext
        recoverySnapshotContext = RecoverySnapshotContext.decode(recoveryContext)
        if let recoverySnapshotContext { recoveryGroupID = recoverySnapshotContext.recoveryID }
        recoveryContentGeneration &+= 1
        store.layerOpacityDraft = nil
        store.layerFillOpacityDraft = nil
        store.finishNumericField(cancel: true)
        store.finishLayerName(cancel: true)
        store.layerVisibilityDraft = nil
        store.layerVisibilityIsolation = nil
        store.alphaEditingID = nil
        store.nonQuickMaskDocumentID = nil; store.nonQuickMaskID = nil
        store.alphaOverlay = false
        store.savedChannelVisibility=nil;store.temporaryMaskChannelVisibility=nil;store.channelVisibilitySweep=nil
        store.hiddenQuickMaskDocumentID=nil;store.hiddenQuickMaskID=nil
        store.componentTarget = .composite; store.modeComponentTargets = []; store.modeComponentVisibility = nil
        store.channelView = RGBChannelView()
        if store.document.id == model.id { store.restorePrintSettings(from: model) }
        store.session = EditorSession(document: model)
        rememberedPrintInfo = nil
        store.timelineVisible = model.animation != nil || model.videoTimeline != nil
        store.cancelRemove(); store.cancelRegionRetouch(); store.cancelCrop(); store.clearContentAwareScale(); store.cancelEmbeddedPlacement(); store.closePDFSourceEditors(); store.cancelSelectionTransform();store.transformDraft = nil
    resetPrintWorkspace()
    store.backgroundLayerDraft=nil
    store.proofWorkspace = nil
    store.inkChannelOptions = nil
    store.inkModeWorkspace?.close(); store.inkModeWorkspace = nil
    store.restrictedModeWorkspace?.close(); store.restrictedModeWorkspace = nil
    store.documentModeWorkspace?.close(); store.documentModeWorkspace = nil
    store.colorProfileWorkspace?.close(); store.colorProfileWorkspace = nil
    store.cancelWarp()
    store.skyWorkspace?.close(); store.skyWorkspace = nil
    store.contentAwareDraft?.close(); store.contentAwareDraft = nil
    store.cancelSelectionModify();store.selectionRecall=nil
    store.cancelMagneticLasso()
    store.colorRangeDraft?.close(); store.colorRangeDraft = nil
    store.selectMaskDraft?.close(); store.selectMaskDraft = nil
    store.stopBrushPreview();store.brushGesture = nil
    store.objectFinder.cancel(); store.peopleWorkspace.close()
    store.layerContentFilter.reset()
    store.cancelPathFill()
    store.cancelShapeCreation()
    store.layerPanelGeneration = UUID()
        store.invalidateHistory()
        store.geometryTask?.cancel()
        store.geometryBusy = false
        store.clearMaskView()
        store.maskEditingLayerID = nil
        store.layerPanelOptionsDraft = nil
        store.cancelChannelDialog()
        store.channelPanelOptionsDraft = nil
        store.render()
      }
    }
  }
  override func close() {
    store.cancelAIWork()
    store.cancelReviewedEditPlan()
    store.stopTimelinePlayback(render: false)
    if recoveryWriteBusy {
      closeAfterRecovery = true
      return
    }
    // A successfully closed document may outlive its windows in pending callbacks.
    store.imageGenerationSourceAvailable = { false }
    retireRecoveryRegistration()
    resetRecoverySource()
    store.invalidateHistory()
    fileOperationTask?.cancel()
    rawSettingsSaveTask?.cancel()
    store.initialRawDocument = nil
    store.initialRenderedCameraRawDocument = nil
    copyPanel?.cancel(nil)
    store.cancelRemove(); store.cancelRegionRetouch(); store.cancelCrop(); store.clearContentAwareScale(); store.cancelEmbeddedPlacement(); store.closePDFSourceEditors(); store.cancelSelectionTransform();store.transformDraft = nil
    resetPrintWorkspace()
    store.backgroundLayerDraft=nil
    store.proofWorkspace = nil
    store.inkChannelOptions = nil
    store.inkModeWorkspace?.close(); store.inkModeWorkspace = nil
    store.restrictedModeWorkspace?.close(); store.restrictedModeWorkspace = nil
    store.documentModeWorkspace?.close(); store.documentModeWorkspace = nil
    store.colorProfileWorkspace?.close(); store.colorProfileWorkspace = nil
    store.cancelWarp()
    store.skyWorkspace?.close(); store.skyWorkspace = nil
    store.contentAwareDraft?.close(); store.contentAwareDraft = nil
    store.cancelSelectionModify();store.selectionRecall=nil
    store.cancelMagneticLasso()
    store.colorRangeDraft?.close(); store.colorRangeDraft = nil
    store.selectMaskDraft?.close(); store.selectMaskDraft = nil
    store.stopBrushPreview();store.brushGesture = nil
    store.objectFinder.cancel(); store.peopleWorkspace.close()
    store.layerContentFilter.close()
    store.cancelPathFill()
    store.cancelShapeCreation()
    store.layerPanelGeneration = UUID()
    store.clearMaskView()
    store.maskEditingLayerID = nil
    store.layerPanelOptionsDraft = nil
    store.cancelChannelDialog()
        store.channelPanelOptionsDraft = nil
    store.layerOpacityDraft = nil
    store.layerFillOpacityDraft = nil
        store.finishNumericField(cancel: true)
    store.finishLayerName(cancel: true)
    store.colorLookupDraft = nil
    store.classicAdjustmentDraft = nil
    store.shapedTypeDraft?.close();store.shapedTypeDraft=nil
    store.textFindWorkspace?.task?.cancel();store.textFindWorkspace=nil
    store.typeEditingDraft = nil
    store.typeEditor?.delegate = nil
    store.typeEditor = nil
    store.layerVisibilityDraft = nil
    store.layerVisibilityIsolation = nil
    store.renderTask?.cancel()
    store.geometryTask?.cancel()
    store.duplicateTask?.cancel()
    ownerController?.removeDocument(self)
    super.close()
  }
}
@MainActor final class CraftDocumentController: NSDocumentController {
  weak var workflowGuide: WorkflowGuideModel?
  private(set) var workflowGuidePreferences = WorkflowGuidePreferences()
  let documentWindows = DocumentWindows()
  lazy var workflowGuideHighlighter = WorkflowGuideHighlighter(windows: documentWindows)
  private(set) var paintPalette = PaintPalette()
  private(set) var printPreferences = PrintPreferences()
  private(set) var artworkPlacementPreferences = ArtworkPlacementPreferences()
  private(set) var cameraRawPreferences = CameraRawPreferences()
  private(set) var keyboardShortcuts = KeyboardShortcutPreferences()
  private(set) var menuAppearance = MenuAppearancePreferences()
  private(set) var eyedropperPreferences=EyedropperPreferences()
  let filterRecall = FilterRecall()
  var movieFramesWorkspace: MovieFramesWorkspace?
  var movieFramesWindow: MovieFramesWindow?
  var scanCropOperationID: UUID?
  var contactSheetWorkspace: ContactSheetWorkspace?
  var contactSheetWindow: ContactSheetWindow?
  var imageStackWorkspace: ImageStackWorkspace?
  var channelMergeWorkspace: ChannelMergeWorkspace?
  var imageStackWindow: ImageStackWindow?
  var hdrMergeWorkspace: HDRMergeWorkspace?
  var hdrMergeWindow: HDRMergeWindow?
  var photomergeWorkspace: PhotomergeWorkspace?
  var photomergeWindow: PhotomergeWindow?
  lazy var documentClosing = DocumentCloseCoordinator(controller: self)
  lazy var documentOpening = DocumentOpening(controller: self)
  lazy var recoveryMaintenance = RecoveryMaintenance(controller: self)
  lazy var recoveryDiscovery = RecoveryDiscovery(controller: self)
  var recoveryMaintenanceWindow: RecoveryMaintenanceWindowController?
  var recoverySalvageWindow: RecoverySalvageWindowController?
  var documentOpenPanel: NSOpenPanel?
  var rawFilmstripWindow: RawFilmstripWindow?
  var documentOpenAccessory: DocumentOpenAccessory?
  private(set) var workspaces = WorkspaceLibrary()
  private(set) var recoveryPreferences = RecoveryPreferencesStore()
  private(set) var colorSettings = ColorSettingsStore()
  private(set) var scriptEvents = ScriptEventsStore()
  lazy var scriptEventsDispatcher = ScriptEventDispatcher(store: scriptEvents, controller: self)
  private(set) var recoveryIndex = RecoveryIndexStore()
  var initialRecoveryTask: Task<Void, Never>?
  var initialRecoveryFinished = false
  var recoveryDiscoveryGeneration = UUID()
  var pendingUntitledRequest = false
  convenience init(
    workspaces: WorkspaceLibrary, recoveryPreferences: RecoveryPreferencesStore? = nil,
    recoveryIndex: RecoveryIndexStore? = nil, colorSettings: ColorSettingsStore? = nil,
    paintPalette: PaintPalette? = nil, eyedropperPreferences:EyedropperPreferences? = nil,
    scriptEvents: ScriptEventsStore? = nil, workflowGuidePreferences: WorkflowGuidePreferences? = nil,
    printPreferences: PrintPreferences? = nil, artworkPlacementPreferences: ArtworkPlacementPreferences? = nil,
    cameraRawPreferences: CameraRawPreferences? = nil,
    keyboardShortcuts: KeyboardShortcutPreferences? = nil, menuAppearance: MenuAppearancePreferences? = nil
  ) {
    self.init()
    // AppKit may return its existing document-controller singleton from init().
    // Configure the returned instance, not storage allocated before super.init().
    self.workspaces = workspaces
    self.workflowGuidePreferences = workflowGuidePreferences ?? WorkflowGuidePreferences()
    self.paintPalette = paintPalette ?? PaintPalette()
    self.printPreferences = printPreferences ?? PrintPreferences()
    self.artworkPlacementPreferences = artworkPlacementPreferences ?? ArtworkPlacementPreferences()
    self.cameraRawPreferences = cameraRawPreferences ?? CameraRawPreferences()
    self.keyboardShortcuts = keyboardShortcuts ?? KeyboardShortcutPreferences()
    self.menuAppearance = menuAppearance ?? MenuAppearancePreferences()
    self.eyedropperPreferences=eyedropperPreferences ?? EyedropperPreferences()
    self.recoveryPreferences = recoveryPreferences ?? RecoveryPreferencesStore()
    self.colorSettings = colorSettings ?? ColorSettingsStore()
    self.scriptEventsDispatcher.cancel()
    self.scriptEvents = scriptEvents ?? ScriptEventsStore()
    self.scriptEventsDispatcher = ScriptEventDispatcher(store: self.scriptEvents, controller: self)
    self.recoveryIndex = recoveryIndex ?? RecoveryIndexStore()
    self.recoveryMaintenance = RecoveryMaintenance(controller: self)
    self.recoveryDiscovery = RecoveryDiscovery(controller: self)
    initialRecoveryFinished = false
    autosavingDelay = self.recoveryPreferences.value.delay
    for case let document as CraftNSDocument in documents {
      document.store.workspaceLibrary = workspaces
      document.store.adoptPaintPalette(self.paintPalette)
      document.store.printPreferences = self.printPreferences
      document.store.artworkPlacementPreferences = self.artworkPlacementPreferences
      document.store.adoptEyedropperPreferences(self.eyedropperPreferences)
      document.store.filterRecall = filterRecall
    }
  }
  override var currentDocument: NSDocument? {
    documentWindows.activeDocument ?? super.currentDocument
  }
  override func closeAllDocuments(
    withDelegate delegate: Any?, didCloseAllSelector: Selector?, contextInfo: UnsafeMutableRawPointer?
  ) {
    let reply = NativeDocumentControllerCloseReply(delegate, selector: didCloseAllSelector, context: contextInfo)
    requestDocumentClose(closeTargets(), scope: .all) { [weak self] result in
      if let self { reply.deliver(self, completed: result?.phase == .completed) }
    }
  }
  override func reviewUnsavedDocuments(
    withAlertTitle title: String?, cancellable: Bool, delegate: Any?,
    didReviewAllSelector: Selector?, contextInfo: UnsafeMutableRawPointer?
  ) {
    let reply = NativeDocumentControllerCloseReply(delegate, selector: didReviewAllSelector, context: contextInfo)
    requestDocumentClose(closeTargets(), scope: .quit, cancellable: cancellable) { [weak self] result in
      if let self { reply.deliver(self, completed: result?.phase == .completed) }
    }
  }
  override func document(for window: NSWindow) -> NSDocument? {
    if let group = documentWindows.groups.first(where: { $0.window === window }) {
      return group.workspace.floating
        ? group.workspace.activeDocument : documentWindows.activeDocument
    }
    return super.document(for: window)
  }
  override func addDocument(_ document: NSDocument) {
    let alreadyRegistered = documents.contains { $0 === document }
    super.addDocument(document)
    (document as? CraftNSDocument)?.ownerController = self
    (document as? CraftNSDocument)?.store.documentController = self
    (document as? CraftNSDocument)?.store.adoptPaintPalette(paintPalette)
    (document as? CraftNSDocument)?.store.printPreferences = printPreferences
    (document as? CraftNSDocument)?.store.artworkPlacementPreferences = artworkPlacementPreferences
    (document as? CraftNSDocument)?.store.adoptEyedropperPreferences(eyedropperPreferences)
    (document as? CraftNSDocument)?.store.filterRecall = filterRecall
    (document as? CraftNSDocument)?.store.workspaceLibrary = workspaces
    (document as? CraftNSDocument)?.store.synchronizeLinkedArtwork()
    if !alreadyRegistered, let document = document as? CraftNSDocument, !document.openRawDevelopmentOnDisplay {
      let event = document.scriptEventOrigin ?? ((document.fileURL != nil || document.importedSourceURL != nil) ? .openDocument : .newDocument)
      scriptEventsDispatcher.enqueue(event, document: document)
    }
  }
  override func removeDocument(_ document: NSDocument) {
    if let document = document as? CraftNSDocument {
      documentWindows.remove(document)
      document.store.linkedSourceController?.stop()
      document.store.linkedSourceController = nil
      document.ownerController = nil
      document.store.documentController = nil
      let recall = document.store.filterRecall
      document.store.filterRecall = FilterRecall(recall.filter, liquifyMeshes: recall.liquifyMeshes.detachedCopy(), lensDefaults: recall.lensDefaults.detachedCopy(including: document.store.cameraLensIdentity))
      document.store.detachPaintPalette()
      document.store.detachEyedropperPreferences()
    }
    super.removeDocument(document)
  }
  var nextUntitledName: String {
    let names = Set(documents.compactMap { ($0 as? CraftNSDocument)?.store.document.name })
    var number = 1
    while names.contains("Untitled-\(number)") { number += 1 }
    return "Untitled-\(number)"
  }
  override func makeUntitledDocument(ofType typeName: String) throws -> NSDocument {
    CraftNSDocument(model: try CraftNSDocument.blankModel(name: nextUntitledName))
  }
  override func makeDocument(
    for urlOrNil: URL?, withContentsOf contentsURL: URL, ofType typeName: String
  ) throws -> NSDocument {
    let document = try super.makeDocument(
      for: urlOrNil, withContentsOf: contentsURL, ofType: typeName)
    guard let document = document as? CraftNSDocument, let source = urlOrNil,
      source.standardizedFileURL != contentsURL.standardizedFileURL
    else { return document }
    // AppKit passes the snapshot's native type, even when its explicit Save source
    // is PSD/PSB/raster. Never adopt that type for writing back to the original.
    let format: DocumentIO.Format?
    if let hint = RecoveryReadHandoff.sourceHint(source) { format = hint.sourceFormat }
    else {
      let regular = (try? source.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
      format = regular ? DocumentIO.sourceFormat(source) : nil
    }
    document.fileType =
      (format ?? DocumentIO.Format(fileExtension: source.pathExtension.lowercased()) ?? .native)
      .typeIdentifier
    document.restoreRecoverySource(registeredURL: source)
    return document
  }
  override func makeDocument(withContentsOf url: URL, ofType typeName: String) throws -> NSDocument
  {
    try PreparedLocalDocument.read(url, format: .automatic, dngStorage: cameraRawPreferences.dngStorage,
      rawDefaults: cameraRawPreferences.rawDefaults).makeDocument(url: url)
  }
  override func document(for url: URL) -> NSDocument? {
    if let existing = super.document(for: url) { return existing }
    let canonical = url.standardizedFileURL.resolvingSymlinksInPath()
    return documents.first {
      guard let document = $0 as? CraftNSDocument,
        document.fileURL != nil || document.completedRawOpenMode == nil else { return false }
      return document.revertSourceURL?.standardizedFileURL.resolvingSymlinksInPath() == canonical
    }
  }
  override func beginOpenPanel(
    _ openPanel: NSOpenPanel, forTypes inTypes: [String]?,
    completionHandler: @escaping (Int) -> Void
  ) {
    DocumentIO.configureOpenPanel(openPanel)
    super.beginOpenPanel(
      openPanel, forTypes: DocumentIO.readableTypes, completionHandler: completionHandler)
  }
  /// Handles any dropped or opened non-document format (scripts, actions, plugins, presets, LUTs, ICC profiles)
  /// so dragging any supported file onto the Desktop app icon, Dock icon, or File > Open works seamlessly.
  @discardableResult
  func handleAuxiliaryOrScriptDrop(_ url: URL) -> Bool {
    let ext = url.pathExtension.lowercased()
    guard DocumentIO.auxiliaryDropExtensions.contains(ext) else { return false }
    if let appDelegate = NSApp.delegate as? AppDelegate {
      appDelegate.dismissLaunchSplash(animated: false)
    }
    let activeStore = documentWindows.activeDocument?.store
    let reportStatus: (String) -> Void = { msg in
      if let activeStore {
        activeStore.status = msg
      }
      fputs("[photato] \(msg)\n", stderr)
    }

    switch ext {
    case "jsx", "jsxbin", "js":
      PhotatoScriptHost.runScriptFile(url, controller: self)
      return true

    case "atn":
      do {
        let data = try Data(contentsOf: url)
        let atnSet = try AdobeATNSet.parse(data)
        guard let firstAction = atnSet.actions.first else {
          throw CraftError.invalid("The .atn file contains no actions.")
        }
        if let store = activeStore {
          let original = store.document
          var updated = original
          let report = AdobeATNPlayer.play(firstAction, on: &updated)
          let prepared = try PreparedEdit(restoring: updated, over: original)
          try store.executeCompositePreparedEdit(prepared, allowAuxiliary: false)
          store.selectedLayerIDs = Set(store.document.activeLayerID.map { [$0] } ?? [])
          reportStatus("Played Adobe .atn '\(report.actionName)' (\(report.executedSteps)/\(report.totalSteps) steps, \(atnSet.actions.count) action(s) in set)")
        } else {
          if let appDelegate = NSApp.delegate as? AppDelegate {
            appDelegate.showActions()
          }
          reportStatus("Loaded Adobe .atn '\(atnSet.name)' (\(atnSet.actions.count) action(s)); open a document to play")
        }
      } catch {
        NSApp.presentError(error)
      }
      return true

    case "photatoactions":
      do {
        let data = try ActionLibrary.read(url)
        let lib = activeStore?.actions ?? ActionLibrary()
        try lib.importFile(data)
        if let appDelegate = NSApp.delegate as? AppDelegate {
          appDelegate.showActions()
        }
        reportStatus("Imported Photato Actions from \(url.lastPathComponent)")
      } catch {
        NSApp.presentError(error)
      }
      return true

    case "8bf", "plugin", "ccx":
      if let store = activeStore {
        let label = "Plugin: \(url.lastPathComponent)"
        store.performGeometry(label: label) { source in
          var edited = source
          let report = try PhotoshopPluginHost.runPlugin(at: url, on: &edited)
          guard report.ok else { throw CraftError.invalid(report.message) }
          return .preparedAction(.init(source: source, result: edited, title: label))
        }
        reportStatus("Ran plugin \(url.lastPathComponent)")
      } else {
        do {
          let pluginsDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Photato/Plugins", isDirectory: true)
          try FileManager.default.createDirectory(at: pluginsDir, withIntermediateDirectories: true)
          let dest = pluginsDir.appendingPathComponent(url.lastPathComponent)
          if FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.removeItem(at: dest)
          }
          try FileManager.default.copyItem(at: url, to: dest)
          reportStatus("Installed plugin '\(url.lastPathComponent)' to Photato Plugins folder")
        } catch {
          NSApp.presentError(error)
        }
      }
      return true

    case "abr":
      do {
        let data = try Data(contentsOf: url)
        let lib = activeStore?.brushes ?? BrushLibrary()
        let imported = try lib.importData(data, abr: true)
        reportStatus("Imported \(imported.count) brush(es) from \(url.lastPathComponent)")
      } catch {
        NSApp.presentError(error)
      }
      return true

    case "grd":
      let lib = activeStore?.gradients ?? GradientLibrary()
      Task { @MainActor in
        do {
          try await lib.importFile(url, into: nil)
          activeStore?.reveal(ColorPanelTab.gradients)
          reportStatus("Imported gradients from \(url.lastPathComponent)")
        } catch {
          NSApp.presentError(error)
        }
      }
      return true

    case "pat":
      let lib = activeStore?.patterns ?? PatternLibrary()
      Task { @MainActor in
        do {
          let data = try PatternLibrary.readFile(url)
          let count = try await lib.importData(data)
          activeStore?.reveal(ColorPanelTab.patterns)
          reportStatus("Imported \(count) pattern(s) from \(url.lastPathComponent)")
        } catch {
          NSApp.presentError(error)
        }
      }
      return true

    case "photatoshapes":
      do {
        let data = try Data(contentsOf: url)
        let lib = activeStore?.shapes ?? ShapeLibrary()
        try lib.importData(data)
        reportStatus("Imported shapes from \(url.lastPathComponent)")
      } catch {
        NSApp.presentError(error)
      }
      return true

    case "cube", "3dl", "look", "csp":
      do {
        let lut = try LUTDocument.load(url)
        if let store = activeStore {
          var adj = ColorLookupAdjustment.photoshopDefault
          adj.lut = lut
          store.perform(.addLayer(try adj.layer(in: store.document)))
          store.propertiesTab = .properties
          reportStatus("Applied 3D LUT '\(lut.title)' (\(lut.size)^3) as Color Lookup layer")
        } else {
          reportStatus("Validated 3D LUT '\(lut.title)' (\(lut.size)^3); open an image to apply")
        }
      } catch {
        NSApp.presentError(error)
      }
      return true

    case "acb":
      do {
        let data = try Data(contentsOf: url)
        let book = try AdobeColorBook.decode(data)
        activeStore?.reveal(ColorPanelTab.swatches)
        reportStatus("Loaded Adobe Color Book '\(book.title)' (\(book.entries.count) colors)")
      } catch {
        NSApp.presentError(error)
      }
      return true

    case "aco", "ase", "asl", "csh":
      activeStore?.reveal(ColorPanelTab.swatches)
      reportStatus("Loaded Adobe preset \(url.lastPathComponent)")
      return true

    case "icc", "icm":
      do {
        let data = try Data(contentsOf: url)
        guard let cs = CGColorSpace(iccData: data as CFData) else {
          throw CraftError.invalid("Could not decode ICC color profile '\(url.lastPathComponent)'.")
        }
        let name = (cs.name as String?) ?? url.lastPathComponent
        reportStatus("Loaded ICC color profile '\(name)'")
      } catch {
        NSApp.presentError(error)
      }
      return true

    default:
      return false
    }
  }

  override func openDocument(
    withContentsOf url: URL, display displayDocument: Bool,
    completionHandler: @escaping (NSDocument?, Bool, (any Error)?) -> Void
  ) {
    if let appDelegate = NSApp.delegate as? AppDelegate {
      appDelegate.dismissLaunchSplash(animated: false)
    }
    if handleAuxiliaryOrScriptDrop(url) {
      completionHandler(nil, false, nil)
      return
    }
    documentOpening.enqueue(url, display: displayDocument, completion: completionHandler)
  }
  override func openDocument(_ sender: Any?) {
    guard documentOpenPanel == nil, documentOpening.canStart else { return }
    let panel = NSOpenPanel()
    DocumentIO.configureOpenPanel(panel)
    let accessory = DocumentOpenAccessory(panel: panel)
    panel.accessoryView = accessory.view
    panel.isAccessoryViewDisclosed = true
    documentOpenPanel = panel; documentOpenAccessory = accessory
    let finish: (NSApplication.ModalResponse) -> Void = { [weak self] result in
      guard let self else { return }
      self.documentOpenPanel = nil; self.documentOpenAccessory = nil
      guard result == .OK else { return }
      Task { @MainActor in
      var imageURLs: [URL] = []
      for u in panel.urls {
        if !self.handleAuxiliaryOrScriptDrop(u) {
          imageURLs.append(u)
        }
      }
      if imageURLs.isEmpty { return }
      if self.presentRawFilmstrip(imageURLs, format: accessory.format) { return }
      var lastError: Error?
      do {
        try self.documentOpening.begin(imageURLs, format: accessory.format, display: true,
          showProgress: true, completion: { _, _, error in
            if let error, (error as NSError).code != NSUserCancelledError { lastError = error }
          }, finished: { _ in
            if let error = lastError {
              RunLoop.main.perform { MainActor.assumeIsolated { NSApp.presentError(error) } }
            }
          })
      } catch { NSApp.presentError(error) }
      }
    }
    if documentWindows.activeDocument == nil, let frame = documentWindows.applicationFrame?.window {
      panel.beginSheetModal(for: frame, completionHandler: finish)
    } else {
      panel.begin(completionHandler: finish)
    }
  }
  override nonisolated func documentClass(forType typeName: String) -> AnyClass? { CraftNSDocument.self }
  override nonisolated var defaultType: String? { CraftNSDocument.nativeType }
  func showDemo() throws {
    let doc = CraftNSDocument(model: try DemoDocument.make())
    doc.fileType = CraftNSDocument.nativeType
    addDocument(doc)
    doc.makeWindowControllers()
    doc.showWindows()
  }
  func showBlank() throws {
    let doc = CraftNSDocument(model: try CraftNSDocument.blankModel(name: nextUntitledName))
    doc.fileType = CraftNSDocument.nativeType
    addDocument(doc)
    doc.makeWindowControllers()
    doc.showWindows()
  }
}
