import AppKit
import CryptoKit
import ImageIO
import Observation
import PhotoCraftCore
import PhotoCraftImaging
import Security
import UniformTypeIdentifiers

@MainActor @Observable final class AutomationService {
  var liquifyFaceDetector: any LiquifyFaceDetecting = VisionLiquifyFaces()
  @ObservationIgnored var channelArithmeticPrepare: @Sendable (ChannelArithmeticRequest,ChannelArithmeticTarget?,CraftDocument,[CraftDocument]) async throws -> PreparedChannelArithmetic = {request,target,document,sources in
    try ChannelArithmeticPreparation.prepare(request,target:target,document:document,sources:sources)
  }
  @ObservationIgnored var selectionChannelPrepare:@Sendable (AutomationCommand,CraftDocument,ChannelDisplayOptions,CraftDocument?,ColorSettings) async throws->Command = {command,target,defaults,source,settings in
    try SelectionChannelPreparation.prepare(command,target:target,defaults:defaults,source:source,colorSettings:settings)
  }
  @ObservationIgnored var mergeChannelsTask: Task<PreparedChannelMerge,Error>?
  @ObservationIgnored var mergeChannelsShareIDs = Set<UUID>()
  struct Share: Identifiable {
    let id = UUID()
    weak var document: CraftNSDocument?
    let generation: UUID
  }
  let controller: CraftDocumentController
  private let server = AutomationHTTPServer()
  @ObservationIgnored let actionJobs: AdobeActionJobs
  private(set) var resourceJobsEnabled = false
  var videoSequenceTask: Task<CraftDocument,Error>?
  var videoSequenceOperationID: UUID?
  var videoSequenceSourceIDs = Set<UUID>()
  @ObservationIgnored var videoRenderShares = Set<UUID>()
  @ObservationIgnored var variableExportShares = Set<UUID>()
  @ObservationIgnored var layerFileExportShares = Set<UUID>()
  @ObservationIgnored var imageExportShares = Set<UUID>()
  @ObservationIgnored var colorLookupExportShares = Set<UUID>()
  @ObservationIgnored var illustratorExportShares = Set<UUID>()
  @ObservationIgnored var layerCompExportShares = Set<UUID>()
  @ObservationIgnored var layerCompEditShares = Set<UUID>()
  @ObservationIgnored var layerCompFileShares = Set<UUID>()
  @ObservationIgnored var parentLayerCompPreparation: @Sendable (LayerCompCommand, CraftDocument, [UUID: EmbeddedSourceBytes]) async throws -> Command = { operation, original, originals in try LayerCompIO.command(operation, in: original, approvedOriginals: originals) }
  @ObservationIgnored var smartObjectCompShares = Set<UUID>()
  @ObservationIgnored var smartObjectCompFileShares = Set<UUID>()
  @ObservationIgnored var smartObjectCompPreparation: @Sendable (CraftDocument, UUID, UUID?, EmbeddedSourceBytes?) async throws -> Command = { original, layerID, compID, bytes in
    try SmartObjectLayerCompIO.selection(in: original, layerID: layerID, compID: compID, original: bytes)
  }
  @ObservationIgnored var sequenceExportShares = Set<UUID>()
  private(set) var documentTransfersEnabled = false
  private(set) var documentSavesEnabled = false
  @ObservationIgnored var linkedArtworkRegistries:[UUID:LinkedSourceRegistry]=[:]
  var linkedArtworkAssets:[UUID:LinkedArtworkGrant]=[:]
  var linkedArtworkWritableAssets=Set<UUID>()
  @ObservationIgnored var linkedSourceWriteGeneration=UUID()
  @ObservationIgnored var linkedSourceWriteLeases:[UUID:UUID]=[:]
  var linkedSourceWriteOperations:[UUID:LinkedSourceWriteOperation]=[:]
  @ObservationIgnored var linkedSourceWriteTasks:[UUID:Task<Void,Never>]=[:]
  @ObservationIgnored var rawSourceSaveTasks: [UUID: Task<Void, Error>] = [:]
  @ObservationIgnored var linkedSourceWritePreparation: @Sendable (Data,CraftDocument,[UUID:LinkedArtworkGrant],LinkedArtworkGrant,String) async throws -> PreparedLinkedSourceWrite = {
    try PreparedLinkedSourceWrite.prepare($0,in:$1,grants:$2,target:$3,expectedFingerprint:$4)
  }
  @ObservationIgnored var linkedSourceWriteAfterPublication: @Sendable () async throws -> Void = {}

  var printingEnabled = false
  @ObservationIgnored var printingGeneration = UUID()
  @ObservationIgnored var ownedPrints: [UUID: UUID] = [:]
  private(set) var preferenceChangesEnabled = false
  private(set) var scriptEventChangesEnabled = false
  private(set) var workspacePanelChangesEnabled = false
  private(set) var photoshopPreferenceChangesEnabled = false
  private(set) var placementPreferenceChangesEnabled = false
  private(set) var colorSettingsChangesEnabled = false
  private(set) var recoveryManagementEnabled = false
  private(set) var recoveryBackupsEnabled = false
  @ObservationIgnored var recoveryBackupsGeneration = UUID()
  private(set) var documentClosingEnabled = false
  private(set) var recentFilesEnabled = false
  @ObservationIgnored var recentFilesGeneration = UUID()
  @ObservationIgnored var ownedRecentOpening: UUID?
  @ObservationIgnored var documentClosingGeneration = UUID()
  @ObservationIgnored var ownedCloseOperation: UUID?
  @ObservationIgnored let applicationTerminator: @MainActor () -> Void
  @ObservationIgnored var recoveryManagementGeneration = UUID()
  @ObservationIgnored var ownedRecoveryDiscovery: UUID?
  private(set) var saveDirectoryURL: URL?
  @ObservationIgnored var documentSaveGeneration = UUID()
  @ObservationIgnored private var saveDirectoryScoped = false
  @ObservationIgnored var documentTransferGeneration = UUID()
  @ObservationIgnored var documentTransferBusy = false
  @ObservationIgnored var movieFramesImportTask: Task<CraftDocument,Error>?
  @ObservationIgnored var movieFramesImportOperationID: UUID?
  @ObservationIgnored var pdfSmartObjectPreparation: @Sendable (Data,String,CraftDocument,PDFSmartObjectOptions) async throws -> Command = {data,name,document,options in
    try PDFSmartObjectAPI.prepare(data,name,document,options)
  }
  @ObservationIgnored var pdfSmartObjectOperations: [UUID:UUID] = [:]
  @ObservationIgnored var embeddedSourcePreparation: @Sendable (Data,String,CraftDocument,EmbeddedSourceOptions) async throws -> Command = {data,name,document,options in
    try EmbeddedSourceAPI.prepare(data,name,document,options)
  }
  @ObservationIgnored var linkedArtworkPlacementPreparation: @Sendable (LinkedArtworkRead,CraftDocument,LinkedArtworkPlacementOptions) async throws -> Command = {file,document,options in
    try LinkedArtworkPlacementAPI.prepare(file,in:document,options:options)
  }
  @ObservationIgnored var pdfSourceUpdatePreparation: @Sendable (Data,CraftDocument,UUID,String) async throws -> Command = {
    try PDFSmartObjectIO.sourceUpdate($0,in:$1,layerID:$2,expectedRevision:$3)
  }
  @ObservationIgnored var pdfSourceUpdateOperations: [UUID:(id:UUID,layerID:UUID)] = [:]
  @ObservationIgnored var embeddedSourceOperations: [UUID:UUID] = [:]
  @ObservationIgnored var pdfImportTask: Task<PDFImportAPI.Prepared,Error>?
  @ObservationIgnored var pdfImportOperationID: UUID?
  @ObservationIgnored var pdfImageDecoder: @Sendable (Data,String,PDFImageImportSettings,String?) throws -> [CraftDocument] = {data,name,settings,password in
    try PDFImages.documents(data,name:name,settings:settings,password:password,maximumPixels:4_194_304,maximumBytes:128*1024*1024)
  }
  @ObservationIgnored var pdfPageDecoder: @Sendable (Data,String,PDFImportSettings,String?) throws -> [CraftDocument] = {data,name,settings,password in
    try PDFImport.pages(data,name:name,settings:settings,password:password,maximumPixels:4_194_304,maximumBytes:128*1024*1024)
  }
  @ObservationIgnored var imageProcessorTask: Task<Data,Error>?
  @ObservationIgnored var imageProcessorOperationID: UUID?
  @ObservationIgnored var imageProcessorSourceIDs = Set<UUID>()
  @ObservationIgnored var scanCropTask: Task<ScanCropAPI.Prepared,Error>?
  @ObservationIgnored var scanCropOperationID: UUID?
  @ObservationIgnored var scanCropSourceID: UUID?
  @ObservationIgnored var contactSheetTask: Task<ContactSheet.Result,Error>?
  @ObservationIgnored var contactSheetOperationID: UUID?
  @ObservationIgnored var contactSheetSourceIDs = Set<UUID>()
  @ObservationIgnored var imageStackTask: Task<ImageStack.Result,Error>?
  @ObservationIgnored var actionBatchTask: Task<[ActionBatchResult], Error>?
  var actionBatchNaming: BatchFileNaming?
  var actionBatchOperationID: UUID?
  var actionBatchSourceIDs = Set<UUID>()
  var actionBatchResults: [ActionBatchResult] = []
  @ObservationIgnored var imageStackOperationID: UUID?
  @ObservationIgnored var imageStackSourceIDs = Set<UUID>()
  @ObservationIgnored var hdrMergeTask: Task<HDRMerge.Result,Error>?
  @ObservationIgnored var rawHDRMergeTask: Task<Data, Error>?
  @ObservationIgnored var hdrMergeOperationID: UUID?
  @ObservationIgnored var hdrMergeSourceIDs = Set<UUID>()
  @ObservationIgnored var photomergePreparation: @Sendable ([CraftDocument], PhotomergeSettings, String) throws -> Photomerge.Result = {
    try Photomerge.prepare($0, settings: $1, name: $2)
  }
  @ObservationIgnored var photomergeTask: Task<Photomerge.Result,Error>?
  @ObservationIgnored var photomergeOperationID: UUID?
  @ObservationIgnored var photomergeSourceIDs = Set<UUID>()
  @ObservationIgnored var luts: [UUID: ColorLUT] = [:]
  @ObservationIgnored var lutCacheGeneration = UUID()
  @ObservationIgnored let documentDecoder: @Sendable (Data, Bool, String) throws -> CraftDocument
  @ObservationIgnored private let pressedMouseButtons: @MainActor () -> Int
  @ObservationIgnored private(set) var token: String?
  var generation = UUID()
  var previewBusy = false
  @ObservationIgnored var audioImportOperations: [UUID:UUID] = [:]
  @ObservationIgnored var audioPreviewWorkers: [UUID:Task<Data?,Error>] = [:]
  private(set) var shares: [Share] = []
  private(set) var endpoint: String?
  private(set) var starting = false
  var message = "Stopped. Start the API and explicitly share a document to connect a client."
  var isRunning: Bool { endpoint != nil }
  init(
    controller: CraftDocumentController,
    pressedMouseButtons: @escaping @MainActor () -> Int = { NSEvent.pressedMouseButtons },
    resourceTransport: any AdobeResourceTransport = NativeAdobeResourceTransport(),
    foregroundDetector: any ForegroundDetecting = VisionForegroundDetector(),
    documentDecoder: @escaping @Sendable (Data, Bool, String) throws -> CraftDocument = {
      try DocumentIO.decodeUpload($0, native: $1, name: $2)
    },
    applicationTerminator: @escaping @MainActor () -> Void = { NSApp.terminate(nil) }
  ) {
    self.actionJobs = AdobeActionJobs(transport: resourceTransport, detector: foregroundDetector)
    self.controller = controller
    self.pressedMouseButtons = pressedMouseButtons
    self.documentDecoder = documentDecoder
    self.applicationTerminator = applicationTerminator
  }

  func start() {
    stop()
    var bytes = [UInt8](repeating: 0, count: 32)
    guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
      message = "Could not create an authentication token."
      return
    }
    token = Data(bytes).base64EncodedString()
    let expected = generation
    starting = true
    do {
      try server.start(
        onState: { [weak self] port, error in
          guard let self, self.generation == expected else { return }
          self.starting = false
          if let port {
            self.endpoint = "http://127.0.0.1:\(port)"
            self.message = "Running on this Mac. Only shared documents are accessible."
          } else {
            self.stop()
            self.message = error ?? "Stopped."
          }
        },
        handler: { [weak self] request in
          guard let self, self.generation == expected, !Task.isCancelled else {
            return .failure(.init(status: 503, message: "Session ended."))
          }
          return await self.handle(request)
        })
    } catch {
      stop()
      message = "Could not start the local API."
    }
  }
  func stop() {
    clearLinkedArtwork()
    for share in shares { cancelSharedHistory(share); cancelSharedPrint(share); cancelSharedSmartObjectComp(share); cancelSharedLayerCompEdit(share) }
    setDocumentTransfersEnabled(false)
    setDocumentSavesEnabled(false)
    setPrintingEnabled(false)
    setPreferenceChangesEnabled(false)
    setScriptEventChangesEnabled(false)
    setWorkspacePanelChangesEnabled(false)
    setPhotoshopPreferenceChangesEnabled(false)
    setPlacementPreferenceChangesEnabled(false)
    setColorSettingsChangesEnabled(false)
    setRecoveryManagementEnabled(false)
    setRecoveryBackupsEnabled(false)
    setDocumentClosingEnabled(false)
    setRecentFilesEnabled(false)
    setSaveDirectory(nil)
    resourceJobsEnabled = false
    actionJobs.revoke()
    generation = UUID()
    token = nil
    endpoint = nil
    starting = false
    shares.removeAll()
    server.stop()
    message = "Stopped. All tokens and document shares have been revoked."
  }
  func setResourceJobsEnabled(_ enabled: Bool) {
    resourceJobsEnabled = enabled && isRunning
    if !resourceJobsEnabled { actionJobs.revoke() }
  }
  func setRecentFilesEnabled(_ enabled: Bool) {
    recentFilesGeneration = UUID()
    recentFilesEnabled = enabled && isRunning
    if !recentFilesEnabled, let id = ownedRecentOpening {
      controller.documentOpening.cancel(id); ownedRecentOpening = nil
    }
  }
  func setDocumentTransfersEnabled(_ enabled: Bool) {
    documentTransferGeneration = UUID()
    documentTransfersEnabled = enabled && isRunning
    if !documentTransfersEnabled { mergeChannelsTask?.cancel();pdfImportTask?.cancel();movieFramesImportTask?.cancel();imageProcessorTask?.cancel();scanCropTask?.cancel();contactSheetTask?.cancel();photomergeTask?.cancel();hdrMergeTask?.cancel();rawHDRMergeTask?.cancel();imageStackTask?.cancel();videoSequenceTask?.cancel();for share in shares {cancelSharedVideoRender(share);cancelSharedSequenceExport(share);cancelSharedVariableExport(share);cancelSharedLayerCompExport(share);cancelSharedImageExport(share);cancelSharedIllustratorPaths(share);cancelSharedLayerFiles(share);cancelSharedAudio(share)};luts.removeAll(); lutCacheGeneration = UUID() }
  }
  func setDocumentSavesEnabled(_ enabled: Bool) {
    documentSaveGeneration = UUID()
    documentSavesEnabled = enabled && isRunning
    if !documentSavesEnabled {
      actionBatchTask?.cancel()
      for task in rawSourceSaveTasks.values { task.cancel() }
    }
  }
  func setWorkspacePanelChangesEnabled(_ enabled: Bool) {
    workspacePanelChangesEnabled = enabled && isRunning
  }
  func setPreferenceChangesEnabled(_ enabled: Bool) {
    preferenceChangesEnabled = enabled && isRunning
  }
  func setScriptEventChangesEnabled(_ enabled: Bool) { scriptEventChangesEnabled = enabled && isRunning }
  func setPhotoshopPreferenceChangesEnabled(_ enabled: Bool) {
    photoshopPreferenceChangesEnabled = enabled && isRunning
  }
  func setPlacementPreferenceChangesEnabled(_ enabled: Bool) {
    placementPreferenceChangesEnabled = enabled && isRunning
  }
  func setColorSettingsChangesEnabled(_ enabled: Bool) {
    colorSettingsChangesEnabled = enabled && isRunning
  }
  func setRecoveryManagementEnabled(_ enabled: Bool) {
    recoveryManagementGeneration = UUID()
    recoveryManagementEnabled = enabled && isRunning
    if !recoveryManagementEnabled, let ownedRecoveryDiscovery {
      controller.recoveryDiscovery.cancel(ownedRecoveryDiscovery)
      self.ownedRecoveryDiscovery = nil
    }
  }
  func setRecoveryBackupsEnabled(_ enabled: Bool) {
    recoveryBackupsGeneration = UUID()
    recoveryBackupsEnabled = enabled && isRunning
  }
  func setDocumentClosingEnabled(_ enabled: Bool) {
    documentClosingGeneration = UUID()
    documentClosingEnabled = enabled && isRunning
    if !documentClosingEnabled { mergeChannelsTask?.cancel() }
    if !documentClosingEnabled, let ownedCloseOperation {
      controller.documentClosing.cancel(ownedCloseOperation)
    }
  }
  func setSaveDirectory(_ url: URL?) {
    documentSaveGeneration = UUID()
    if saveDirectoryScoped { saveDirectoryURL?.stopAccessingSecurityScopedResource() }
    saveDirectoryURL = isRunning ? url?.standardizedFileURL.resolvingSymlinksInPath() : nil
    saveDirectoryScoped = saveDirectoryURL?.startAccessingSecurityScopedResource() ?? false
  }
  func copyToken() {
    guard let token, isRunning else { return }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(token, forType: .string)
    message = "Token copied. Treat it as a password; stopping the API invalidates it."
  }
  func share(_ document: CraftNSDocument) throws {
    guard isRunning, controller.documents.contains(where: { $0 === document }) else {
      throw AutomationFailure(
        status: 409, message: "Start the API and select an open document first.")
    }
    try Self.checkLimits(document.store.document)
    prune()
    guard !shares.contains(where: { $0.document === document }) else { return }
    guard shares.count < 8 else {
      throw AutomationFailure(status: 429, message: "Share up to eight documents at once.")
    }
    shares.append(Share(document: document, generation: document.store.layerPanelGeneration))
    message =
      "Shared \(document.displayName ?? "Untitled"). Clients may read and edit this document."
  }
  private func cancelSharedHistory(_ share: Share) {
    guard let store = share.document?.store,
      store.historyOperation?.authorizationID == share.id
    else { return }
    store.cancelHistory()
  }
  func revoke(_ id: UUID) {
    if mergeChannelsShareIDs.contains(id) { mergeChannelsTask?.cancel() }
    linkedSourceWriteTasks[id]?.cancel()
    rawSourceSaveTasks[id]?.cancel()
    if imageProcessorSourceIDs.contains(id) {imageProcessorTask?.cancel()}
    if scanCropSourceID == id {scanCropTask?.cancel()}
    if contactSheetSourceIDs.contains(id) {contactSheetTask?.cancel()}
    for share in shares where share.id == id { cancelSharedHistory(share); cancelSharedPrint(share);cancelSharedVideoRender(share);cancelSharedSequenceExport(share);cancelSharedVariableExport(share);cancelSharedLayerCompExport(share);cancelSharedImageExport(share);cancelSharedIllustratorPaths(share);cancelSharedLayerFiles(share);cancelSharedSmartObjectComp(share);cancelSharedLayerCompEdit(share);cancelSharedAudio(share) }
    shares.removeAll { $0.id == id }
  }
  func prune() {
    shares.removeAll { share in
      guard let document = share.document else { return true }
      let expired =
        !controller.documents.contains(where: { $0 === document })
        || document.store.layerPanelGeneration != share.generation
      if expired { rawSourceSaveTasks[share.id]?.cancel(); linkedSourceWriteTasks[share.id]?.cancel();cancelSharedHistory(share); cancelSharedPrint(share);cancelSharedVideoRender(share);cancelSharedSequenceExport(share);cancelSharedVariableExport(share);cancelSharedLayerCompExport(share);cancelSharedImageExport(share);cancelSharedIllustratorPaths(share);cancelSharedLayerFiles(share);cancelSharedSmartObjectComp(share);cancelSharedLayerCompEdit(share);cancelSharedAudio(share) }
      return expired
    }
  }
  nonisolated static func checkLimits(_ document: CraftDocument) throws {
    let mappedSourceBytes = document.layers.reduce(0) { total, layer in
      guard let source = layer.smartObject, source.sourceBytes.isFileBacked,
        source.linkedSource != nil || source.rawDevelopment != nil else { return total }
      return total + source.data.count
    }
    guard document.width > 0, document.height > 0,
      document.width <= Surface.maxDimension, document.height <= Surface.maxDimension, document.layers.count <= LayerLimits.maximumLayers,
      document.estimatedBytes - mappedSourceBytes <= 128 * 1024 * 1024
    else {
      throw AutomationFailure(
        status: 413,
        message:
          "API v1 supports canvases up to300,000 pixels per side,8,000 layers and128MiB of estimated owned heap data. Mapped-page residency, decoder and transfer budgets are separate."
      )
    }
  }
  var prepareColorSample:@Sendable (ColorSamplingInput,Double,Double,ColorSampleSettings,UUID?)throws->ColorSampleResult = {try $0.sample(x:$1,y:$2,settings:$3,layerID:$4)}
  func revision(_ store: EditorStore, includeBrush:Bool=true, includeFilterEvaluation:Bool=true, includeEditPlan:Bool=true) -> String {
    let document="\(store.printRevision):\(store.inheritedPrintRevision?.uuidString ?? "none"):\(store.layerPanelGeneration.uuidString):\(store.revision - store.timelinePlaybackRenderCount):\(store.timelinePlaybackRevision):\(store.timelineVisible):\(store.document.activeLayerID?.uuidString ?? "none"):\(store.actionRevision):\(store.actions.revision)"
    let view=document+":\(store.filterRecall.revision):\(store.filterRecall.liquifyMeshes.revision):\(store.filterRecall.lensDefaults.revision)"+":\(store.videoTimelinePixelsPerSecond):\(store.videoSelectedTransitionID?.uuidString ?? "none"):\(store.videoTransitionEditorVisible):\(store.timelineAudioViewRevision)"+":\(store.layerFilterRevisionToken)"
    let aiView = view + ":\(store.aiBusy):\(store.showAI):\(store.showImagePlayground):\(store.promptRefinementID?.uuidString ?? "none"):\(store.imageGenerationJob?.id.uuidString ?? "none"):\(store.imageGenerationJob?.phase.rawValue ?? "none"):\(store.imageGenerationIntent.rawValue):\(store.imageReferenceUse.rawValue):\(store.imageReference?.id.uuidString ?? "none"):\(store.imageReferenceImportID?.uuidString ?? "none")"
    let planView = aiView + ":\(store.aiWorkspaceSection.rawValue)" + (includeEditPlan ? ":\(store.editPlanReview?.id.uuidString ?? "none"):\(store.editPlanReview?.phase ?? "idle")" : "")
    let evaluated = planView + (includeFilterEvaluation ? ":\(store.layerContentFilter.revision)" : "")
    let opaque = includeBrush ? evaluated+":\(store.brushRevision):\(store.brushes.revision):\(store.skies.revision):\(store.shapes.revision):\(store.shapeRevision):\(store.pathSettingsRevision):\(store.gradientOptionsRevision):\(store.patterns.revision):\(store.focusBlendModeRevisionToken):\(store.eyedropperPreferences.revision):\(store.removeRevision)":evaluated
    // Multi-document source contracts accept at most256characters. Keep revision
    // components private and bounded as view-state tracking grows.
    return SHA256.hash(data: Data(opaque.utf8)).map { String(format: "%02x", $0) }.joined()
  }
  func state(_ share: Share, document: CraftNSDocument) -> [String: Any] {
    let store = document.store
    let saveFormats = document.saveFormats
    let hierarchy = LayerHierarchyIndex(store.document)
    return [
      "id": share.id.uuidString, "name": document.displayName ?? "Untitled",
      "windowTitle": document.photatoWindowTitle,
      "rasterStorage": RasterStorageAPI.state(store.document),
      "canvasEdges":store.canvasEdgesState,
      "documentDuplicate":store.documentDuplicateState,
      "upscale":UpscaleAPI.state(store),
      "channelSeparation":store.channelSeparationState,
      "channelMerge":channelMergeState(document),
      "flattenImage":store.flattenImageState,
      "layerMerge":store.layerMergeState,
      "video": videoState(shareID:share.id,store:store),
      "audio": TimelineAudioAPI.state(store),
      "videoSequenceCreation": videoSequenceCreationState,
      "videoRender": ["operationID":store.videoRenderID?.uuidString as Any? ?? NSNull()],
      "layerFiles": LayerFilesAPI.state(store),
      "imageExport": ImageExportAPI.state(store),
      "colorLookupExport": colorLookupExportState(store),
      "layerComps": LayerCompsAPI.state(store.document, operationID: store.layerCompExportID),
      "variables": VariablesAPI.state(store.document, exportID: store.variableExportID),
      "sequenceExport": ["operationID":store.sequenceExportID?.uuidString as Any? ?? NSNull()],
      "animation": store.animationState,
      "colorProfile": store.colorProfileState,
      "proofing": store.proofState,
      "printing": store.printState,
      "revision": revision(store),
      "brush":store.brushState,
      "eyedropper":ColorSamplingAPI.state(store),
      "retouchPreview":store.retouchPreviewState,
      "retouchTools":store.retouchToolState,
      "removeTool":RemoveToolAPI.state(store),
      "sky":store.skyState,
      "peopleSelection":store.peopleState,
      "objectFinder":store.objectFinderState,
      "maskAllObjects":store.maskAllObjectsState,
      "channelArithmetic":store.channelArithmeticState,
      "selectionTransform":store.selectionTransformState,
      "pixelPaint":store.pixelPaintState,
      "styleLibrary":StyleLibraryAPI.state(store.styles),
      "patternLibrary":PatternLibraryAPI.state(store.patterns),
      "layerLinks":store.layerLinkState,
      "layerSelection":store.layerSelectionState,
      "layerFilter":store.layerFilterState,
      "layerStackOrder":store.layerStackOrderState,
      "layerCollectionTransform":store.layerCollectionTransformState,
      "channelTransform":store.channelTransformState,
      "pixelMaskTransform":store.pixelMaskTransformState,
      "selectedPixelMove":store.selectedPixelMoveState,
      "selectedPixelTransform":store.selectedPixelTransformState,
      "backgroundLayer":store.backgroundLayerState,
      "selectionModify":store.selectionModifyState,
      "selectionDisplay":store.selectionAntsState,
      "textGeometry":PointTextAPI.state(store),
      "pathTypeEditing":PathTypeAPI.state(store),
      "lightPreview": LightPreviewAPI.state(store),
      "workspacePanels":WorkspacePanelsAPI.state(store.workspaceLibrary, allowed: workspacePanelChangesEnabled),
      "transformReference":store.transformReferenceState,
      "magneticLasso":store.magneticLassoState,
      "colorRange":store.colorRangeState,
      "magicWand":MagicWandAPI.state(store),
      "paintBucket":PaintBucketAPI.state(store),
      "focusArea":store.focusAreaState,
      "actions": store.actionState, "batch": actionBatchState,
      "width": store.document.width, "height": store.document.height,
      "depth": store.document.colorMode == .bitmap ? "1-bit" : store.document.depth.rawValue,
      "workingProfile": [
        "name": ColorManagement.name(store.document),
        "embedded": store.document.workingICC != nil,
        "sampleEncoding": store.document.depth == .f32 ? "linearRGB" : "profileRGB",
        "iccSHA256": store.document.workingICC.map {
          SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined()
        } as Any? ?? NSNull(),
      ],
      "activeLayerID": store.document.activeLayerID?.uuidString as Any? ?? NSNull(),
      "selectedLayerIDs": store.clipboardLayerIDs.map(\.uuidString).sorted(),
      "mergeAvailability": [
        "down": store.canMerge(.down), "selected": store.canMerge(.selected),
        "visible": store.canMerge(.visible),
      ],
      "canUndo": !store.session.undoStack.isEmpty, "canRedo": !store.session.redoStack.isEmpty,
      "historyOperation": [
        "active": store.historyOperation != nil,
        "id": store.historyOperation?.id.uuidString as Any? ?? NSNull(),
        "direction": store.historyOperation.map { $0.redo ? "redo" : "undo" } as Any? ?? NSNull(),
        "cancellationRequested": store.historyOperation?.cancellationRequested ?? false,
      ],
      "historyStorage": store.historyStorageState,
      "isModified": document.isDocumentEdited,
      "persistenceFormat": document.persistenceFormat.rawValue,
      "saveFormats": saveFormats.map(\.rawValue),
      "saveDialogFormats": document.dialogSaveFormats(eligible: saveFormats).map(\.rawValue),
      "copyDialogFormats": document.dialogCopyFormats.map(\.rawValue),
      "fileHandlingPreferencesRevision": document.ownerController?.recoveryPreferences.revision.uuidString as Any? ?? NSNull(),
      "saveEncodingOptions": Dictionary(uniqueKeysWithValues: DocumentIO.Format.allCases.map {
        ($0.rawValue, DocumentEncodingOptions.json(document.rememberedEncodingOptions[$0] ?? .init()))
      }),
      "effectiveSaveEncodingOptions": Dictionary(uniqueKeysWithValues: DocumentIO.Format.allCases.map {
        ($0.rawValue, DocumentEncodingOptions.json(document.effectiveEncodingOptions(
          document.rememberedEncodingOptions[$0] ?? .init(), format: $0, persistence: true)))
      }),
      "sourceSaveNeedsReview": document.sourceSaveNeedsReview,
      "canSave": documentSavesEnabled && document.fileURL != nil && !document.sourceSaveNeedsReview
        && saveFormats.contains(document.persistenceFormat) && document.canRunFileCommand
        && document.closeWorkflowID == nil,
      "canSaveAs": documentSavesEnabled && saveDirectoryURL != nil && document.canRunFileCommand
        && document.closeWorkflowID == nil,
      "hasRevertSource": document.hasRevertSource,
      "fileOperationBusy": document.fileOperationBusy,
      "recovery": document.recoveryState,
      "recoverySource": document.recoverySourceState,
      "recoveryRegistration": document.recoveryRegistrationState,
      "closeOperationID": document.closeWorkflowID?.uuidString as Any? ?? NSNull(),
      "canRevert": documentTransfersEnabled && document.canRevertDocument && document.closeWorkflowID == nil,
      "selection": store.document.selection.map { ["x": $0.x, "y": $0.y, "width": $0.width, "height": $0.height] } as Any? ?? NSNull(),
      "selectionHasSoftCoverage": store.document.selectionMask != nil,
      "aiImageLifecycle": AIImageAPI.state(store),
      "editPlan": EditPlanAPI.state(store),
      "filterRecall": FilterRecallAPI.state(store),
      "gradientFills":store.gradientFillState,
      "gradientTool":GradientToolAPI.state(store),
      "shapes":store.shapeState,
      "paths":store.pathState,
      "frames": ["available": store.canEditFrames, "target": store.frameTarget.rawValue, "shape": store.frameShape.rawValue, "sides": store.frameSides],
      "fileInfo": FileInfoAPI.state(store),
      "guides": ["items":BrushAPI.json(store.document.guides ?? []),"selectedIDs":store.selectedGuides.map{$0.id.uuidString},"visible":store.showCanvasGuides,"locked":store.guidesLocked,"snap":store.snapToGuides,"enabled":store.snappingEnabled,"editable":store.canEditGuides],
      "artboards": ["available": store.canEditArtboards, "originX": store.document.artboardOrigin?.x ?? 0, "originY": store.document.artboardOrigin?.y ?? 0, "showNames": store.showArtboardNames, "showGuides": store.showArtboardGuides],
      "crop":store.cropState,
      "photomerge": ["operationID":photomergeOperationID?.uuidString as Any? ?? NSNull(),"source":photomergeSourceIDs.contains(share.id)],
      "imageProcessor": ["operationID":imageProcessorOperationID?.uuidString as Any? ?? NSNull(),"source":imageProcessorSourceIDs.contains(share.id)],
      "textFind":TextFindAPI.state(store),
      "fitImage": GeometryAPI.fitImageState(store),
      "cropStraighten": ["operationID":scanCropOperationID?.uuidString as Any? ?? NSNull(),"source":scanCropSourceID == share.id],
      "contactSheet": ["operationID":contactSheetOperationID?.uuidString as Any? ?? NSNull(),"source":contactSheetSourceIDs.contains(share.id)],
      "imageStack": ["operationID":imageStackOperationID?.uuidString as Any? ?? NSNull(),"source":imageStackSourceIDs.contains(share.id)],
      "hdrMerge": ["operationID":hdrMergeOperationID?.uuidString as Any? ?? NSNull(),"source":hdrMergeSourceIDs.contains(share.id)],
      "vanishingPoint": ["available":store.canBeginVanishingPoint,"settings":store.document.vanishingPoint?.apiValue ?? NSNull(),"scene":(try? VanishingScene(store.document.vanishingPoint ?? .init(),width:store.document.width,height:store.document.height).apiValue(settings:store.document.vanishingPoint ?? .init())) as Any? ?? NSNull(),"workspaceOpen":store.vanishingWorkspace != nil,"exportAvailable":!(store.document.vanishingPoint?.planes.isEmpty ?? true),"workspace":store.vanishingWorkspace?.apiState as Any? ?? NSNull()],
      "adaptiveWideAngle": ["available":store.canBeginFilterKind(.adaptiveWideAngle),"workspaceOpen":store.filterDraft?.filter.kind == .adaptiveWideAngle,"previewBusy":store.wideAngleWorkspace?.rendering ?? false,"workspace":store.wideAngleWorkspace?.apiState as Any? ?? NSNull()],
      "lensCorrection": ["available":store.canBeginFilterKind(.lensCorrection),"workspaceOpen":store.filterDraft?.filter.kind == .lensCorrection,"previewBusy":store.lensCorrectionWorkspace?.rendering ?? false,"workspace":store.lensCorrectionWorkspace?.apiState as Any? ?? NSNull(),"defaults":LensDefaultsAPI.state(store)],
      "clipboard": store.clipboardAPIState,
      "openRouter": OpenRouterAutomation.state(store),
      "documentMode": store.documentModeState,
      "inkMode": store.inkModeState,
      "classicTone":store.classicToneState,
      "proceduralRender":store.proceduralState,
      "classicDetail":["available":store.canBeginFilterKind(.radialBlur),"availableKinds":RasterFilter.Kind.allCases.filter{$0.isClassicDetail && store.canBeginFilterKind($0)}.map(\.rawValue),"workspaceOpen":store.filterDraft?.filter.kind.isClassicDetail == true,"previewBusy":store.classicDetailWorkspace?.rendering ?? false,"workspace":store.classicDetailWorkspace?.apiState as Any? ?? NSNull()],
      "otherVideo":["available":store.canBeginFilterKind(.customFilter),"workspaceOpen":store.filterDraft?.filter.kind.isOtherVideo == true,"previewBusy":store.otherVideoWorkspace?.rendering ?? false,"workspace":store.otherVideoWorkspace?.apiState as Any? ?? NSNull()],
      "render":["available":store.canBeginFilterKind(.fibers),"workspaceOpen":store.renderWorkspace != nil,"previewBusy":store.renderWorkspace?.rendering ?? false,"workspace":store.renderWorkspace?.apiState as Any? ?? NSNull()],
      "stylize":["available":store.canBeginFilterKind(.diffuse),"workspaceOpen":store.stylizeWorkspace != nil,"previewBusy":store.stylizeWorkspace?.rendering ?? false,"workspace":store.stylizeWorkspace?.apiState as Any? ?? NSNull()],
      "pixelate": ["available":store.canBeginFilterKind(.crystallize),"workspaceOpen":store.pixelateWorkspace != nil,"previewBusy":store.pixelateWorkspace?.rendering ?? false,"workspace":store.pixelateWorkspace?.apiState as Any? ?? NSNull()],
      "distortion": ["available":store.canBeginFilterKind(.wave),"workspaceOpen":store.distortionWorkspace != nil,"previewBusy":store.distortionWorkspace?.rendering ?? false,"workspace":store.distortionWorkspace?.apiState as Any? ?? NSNull()],
      "lensBlur": ["available":store.canBeginFilterKind(.lensBlur),"workspaceOpen":store.lensBlurWorkspace != nil,"previewBusy":store.lensBlurWorkspace?.rendering ?? false,"workspace":store.lensBlurWorkspace?.apiState as Any? ?? NSNull()],
      "lightingEffects":["available":store.canBeginFilterKind(.lightingEffects),"workspaceOpen":store.lightingWorkspace != nil,"previewBusy":store.lightingWorkspace?.rendering ?? false,"workspace":store.lightingWorkspace?.apiState as Any? ?? NSNull()],
      "relight":["available":store.canBeginFilterKind(.relight),"workspaceOpen":store.relightWorkspace != nil,"previewBusy":store.relightWorkspace?.rendering ?? false,"workspace":store.relightWorkspace?.apiState as Any? ?? NSNull()],
      "photoDetail": ["available":store.canBeginFilterKind(.smartSharpen),"workspaceOpen":store.photoDetailWorkspace != nil,"previewBusy":store.photoDetailWorkspace?.rendering ?? false,"workspace":store.photoDetailWorkspace?.apiState as Any? ?? NSNull()],
      "filterGallery": ["available":store.canBeginFilterKind(.filterGallery),"workspaceOpen":store.filterDraft?.filter.kind == .filterGallery,"previewBusy":store.artisticGalleryWorkspace?.rendering ?? false,"workspace":store.artisticGalleryWorkspace?.apiState as Any? ?? NSNull()],
      "blurGallery": ["available":store.canBeginFilterKind(.blurGallery),"workspaceOpen":store.filterDraft?.filter.kind == .blurGallery,"previewBusy":store.blurGalleryWorkspace?.rendering ?? false,"saveMaskToChannels":store.blurGalleryWorkspace?.saveMaskToChannels ?? false,"maskOutputAvailable":store.blurGalleryWorkspace?.canSaveMask ?? (store.canBeginFilterKind(.blurGallery) && (store.document.alphaChannels?.count ?? 0)<CraftDocument.maximumAlphaChannels),"maskError":store.blurGalleryWorkspace?.maskError as Any],
      "perspectiveWarp": ["available":store.canBeginFilterKind(.perspectiveWarp),"workspaceOpen":store.filterDraft?.filter.kind == .perspectiveWarp,"previewBusy":store.perspectiveWorkspace?.rendering ?? false],
      "puppetWarp": ["available":store.canBeginFilterKind(.puppetWarp),"workspaceOpen":store.filterDraft?.filter.kind == .puppetWarp,"previewBusy":store.puppetWorkspace?.rendering ?? false],
      "warp": ["available":store.canBeginWarp,"previewOpen":store.warpDraft != nil,"previewBusy":store.warpDraft?.rendering ?? false],
      "pathWarp": store.pathWarpState,
      "pathIsolation": store.pathIsolationState,
      "pathComponentLayout": store.pathComponentLayoutState,
      "photoAlign": ["available":store.canBeginPhotoAlign,"previewOpen":store.photoAlignDraft != nil,"previewBusy":store.photoAlignDraft?.rendering ?? false],
      "photoBlend": ["available":store.canBeginPhotoBlend,"previewOpen":store.photoBlendDraft != nil,"previewBusy":store.photoBlendDraft?.rendering ?? false],
      "selectionTools":store.selectionToolsState,
      "maskManagement":store.maskManagementState,
      "adjustmentBrush":store.adjustmentBrushState,
      "paintingTools":store.paintingState,
      "regionRetouch": ["available":store.canBeginRegionRetouch,"hasSelection":store.document.selection != nil,"previewOpen":store.regionRetouchDraft != nil,"previewBusy":store.regionRetouchBusy,"previewError":store.regionRetouchError as Any? ?? NSNull(),
        "canUsePattern":store.canUsePatternPatch,"selectedPatternID":store.selectedPatchPattern?.id as Any? ?? NSNull(),
        "patternCaptured":store.regionRetouchDraft?.pattern?.id as Any? ?? NSNull(),
        "patterns":store.patchPatterns.map{["id":$0.id,"name":$0.displayName,"width":$0.surface.width,"height":$0.surface.height,"depth":$0.surface.depth.rawValue] as [String:Any]}],
      "pdfPlacement":store.pdfPlacementState,
      "embeddedPlacement":store.embeddedPlacementState,
      "pdfSourceEditing":store.pdfSourceEditingState,
      "contentAwareScale": ["available":store.canBeginContentAwareScale,"transformOpen":store.transformDraft?.contentAware == true,"previewBusy":store.contentAwareScaleBusy,"previewError":store.contentAwareScaleError as Any? ?? NSNull()],
      "contentAwareFill": store.contentAwareFillState,
      "generativeFill": GenerativeFillAPI.state(store),
      "backgroundReplacement": BackgroundReplacementAPI.state(store, transfersEnabled: documentTransfersEnabled),
      "harmonize": HarmonizeAPI.state(store),
      "selectionRefinement": ["available": store.canBeginSelectMask, "workspaceOpen": store.selectMaskDraft != nil && store.selectMaskDraft?.isFocus != true],
      "subjectDetection": ["canSelectSubject": store.canDetectSubject(),
        "canRemoveBackground": store.canDetectSubject(removeBackground: true),
        "sampleAllLayers": store.subjectSampleAllLayers],
      "channelTarget": store.document.inkMode != nil ? store.effectiveInkTargets.map { store.inkChannelName($0) }.joined(separator: ", ") : store.document.colorMode.isRestricted ? store.document.colorMode.componentNames[0] : store.colorComponentTargetTitle,
      "alphaChannelTarget": store.alphaEditingID?.uuidString ?? (store.editingChannel == .quickMask ? "quickMask":"RGB"),
      "alphaChannelOverlay": store.alphaOverlay,
      "auxiliaryVisibility":store.channelVisibilityState,
      "maskEditingTarget":store.maskEditingTargetState,
      "quickMaskVisible": store.isQuickMaskVisible,
      "channels": (store.document.alphaChannels ?? []).map(ChannelAPI.state),
      "channelOnly":store.document.isChannelOnly,
      "selectionChannels":store.selectionChannelState,
      "emptyLayerDeletion":["canRun":store.canDeleteEmptyLayers],
      "quickMaskOptions": ChannelAPI.optionsState(store.quickMaskOptions),
      "quickMask": store.document.quickMask.map { ["id":$0.id.uuidString,"opacity":$0.options.opacity,"indicates":$0.options.indicates.rawValue,"color":[$0.options.color.r,$0.options.color.g,$0.options.color.b]] as [String:Any] } ?? NSNull(),
      "channelView": [
        "preview": store.document.inkMode != nil ? store.document.inkChannelTargets.filter { store.visibleInkTargets.contains($0) }.map { store.inkChannelName($0) }.joined(separator: ", ") : store.document.colorMode.isRestricted ? store.document.colorMode.componentNames[0] : store.usesModeChannels ? (store.modeVisibleComponents.count == 1 ? store.document.colorMode.componentNames[store.modeVisibleComponents.first!] : store.document.colorMode.title) : store.channelView.preview.title,
        "visible": store.document.inkMode != nil ? store.document.inkChannelTargets.filter { store.visibleInkTargets.contains($0) }.map { store.inkChannelName($0) } : store.document.colorMode.isRestricted ? store.document.colorMode.componentNames : store.usesModeChannels ? store.modeVisibleComponents.sorted().map { store.document.colorMode.componentNames[$0] } : RGBChannelPreview.allCases.filter {
          $0 != .composite && store.colorChannelsVisible && store.channelView.isVisible($0)
        }.map(\.title),
        "componentEditing": store.editingComponent,
      ],
      "linkedArtwork": ["hasLinks":store.hasLinkedArtwork,"canUpdateSelected":store.canUpdateLinkedArtwork,"canUpdateAll":store.canUpdateAllLinkedArtwork,"canEmbedAll":store.canEmbedAllLinkedArtwork,"canPackage":store.canPackageLinkedArtwork,"hasRelativePackageLinks":store.hasRelativePackageLinks,
        "sources":store.document.layers.compactMap {layer -> [String:Any]? in
          guard let source=layer.smartObject,source.linkedSource != nil else{return nil}
          let state=store.linkedArtworkState(source)
          return ["layerID":layer.id.uuidString,"sourceID":source.sourceID.uuidString,"status":state.status.rawValue,"originalAvailable":!source.data.isEmpty]
        }],
      "globalLight": ["angle":store.document.globalLight?.angle ?? 120,"altitude":store.document.globalLight?.altitude ?? 30,"explicit":store.document.globalLight != nil,"workspaceOpen":store.layerStyleDraft?.globalLightOnly == true],
      "layers": store.document.layers.map { layer in
        let protection = hierarchy.effectiveProtection(layer.id)
        return [
          "id": layer.id.uuidString, "name": layer.name, "opacity": layer.opacity, "isBackground":layer.isBackground,
          "blendMode": layer.blendMode.rawValue, "clipped": layer.isClipped,
          "visible": layer.visible, "x": layer.x, "y": layer.y,
          "transform": ["a": layer.coordinateTransform.a, "b": layer.coordinateTransform.b,
            "c": layer.coordinateTransform.c, "d": layer.coordinateTransform.d,
            "tx": layer.coordinateTransform.tx, "ty": layer.coordinateTransform.ty],
          "kind": layer.kindLabel, "smartObject": layer.smartObjectAPIState ?? NSNull(),
          "sourceSmartObject":layer.sourceSmartAPIState ?? NSNull(),
          "style": layer.style?.apiObject ?? NSNull(),
          "colorLookup": { () -> Any in if case .adjustment(.colorLookup(let a)) = layer.content { return a.apiObject }; return NSNull() }(),
          "modernAdjustment": { () -> Any in if case .adjustment(.modern(let a)) = layer.content { return a.apiObject }; return NSNull() }(),
          "sourceAdjustment": { () -> Any in if case .adjustment(.source(let a))=layer.content {return a.apiObject};return NSNull() }(),
          "classicAdjustment": { () -> Any in if case .adjustment(.classic(let a)) = layer.content { return a.apiObject }; return NSNull() }(),
          "smartFilters": layer.smartFilters?.apiState ?? NSNull(),
          "shape":layer.shapeAPIState,
          "shapeSource":layer.shapeSourceAPIState,
          "textSource":layer.textSourceAPIState ?? NSNull(),
          "shapeTransform":layer.shapeTransformAPIState,
          "frame": layer.frame?.apiState ?? NSNull(),
          "artboard": layer.artboard?.apiState ?? NSNull(),
          "warp": (layer.warp ?? (try? layer.linkedSmartObjectPreview())?.warp)?.apiState ?? NSNull(),
          "text": { () -> Any in if case .text(let t) = layer.content { return t.promoted(dpi: store.document.pixelsPerInch).apiType }; return NSNull() }(),
          "hasMask": layer.mask != nil,
          "maskEnabled": layer.mask != nil && layer.effectiveMaskProperties.enabled,
          "maskDensity": layer.effectiveMaskProperties.density,
          "maskFeather": layer.effectiveMaskProperties.feather,
          "vectorMask": layer.vectorMask?.apiProperties ?? NSNull(),
          "protection": layer.protection.apiNames,
          "effectiveProtection": protection.apiNames,
          "imageLocked": protection.locksImage,
          "positionLocked": protection.locksPosition,
          "transparencyLocked": protection.locksTransparency,
        ] as [String: Any]
      },
    ]
  }
  func preflight(_ document: CraftNSDocument, allowTransformReference: Bool = false, allowTypeEditing: Bool = false, allowRemove: Bool = false) throws {
    let store = document.store
    // NSEvent reports buttons across the whole Mac. A click in another app or document
    // cannot be an in-progress pointer edit of this shared document. Gesture/draft guards
    // below continue to protect edits even after its window loses focus.
    let documentPointerActive =
      pressedMouseButtons() != 0 && NSApp?.isActive == true
      && document.windowForSheet?.isKeyWindow == true
    guard document.closeWorkflowID == nil, document.recoverySourceStatus != .checking,
      !document.fileOperationBusy, !document.recoveryWriteBusy, document.copyPanel == nil,
      !store.geometryBusy, !store.aiBusy, !(allowRemove ? store.hasToneDraftExceptRemove : allowTypeEditing ? store.hasToneDraftExceptTypeEditing : store.hasToneDraft), store.channelVisibilitySweep == nil, store.transformDraft == nil || allowTransformReference,
      store.numericEditor == nil, store.layerNameDraft == nil, store.layerProtectionDraft == nil, !store.coalescingChanges,
      store.pathGesture == nil, store.pathMarquee == nil, store.eyedropperGesture == nil, store.geometrySheet == nil, !store.showFeatherSelection,
      store.patternNameDraft == nil, store.gradientNameDraft == nil, !store.showAI,
      !store.showImagePlayground, store.error == nil, document.windowForSheet?.attachedSheet == nil,
      NSApp?.modalWindow == nil, !documentPointerActive
    else {
      throw AutomationFailure(
        status: 409,
        message: "Finish or cancel the current desktop interaction before editing through the API.")
    }
    try Self.checkLimits(store.document)
  }
  func handle(_ request: AutomationRequest) async -> AutomationResponse {
    if let rawMode = request.headers["x-photato-engine-mode"]?
      .trimmingCharacters(in: .whitespacesAndNewlines), !rawMode.isEmpty {
      guard let mode = PhotoshopEngineMode(rawValue: rawMode) else {
        return .failure(.init(
          status: 400,
          message: "Unknown X-Photato-Engine-Mode '\(rawMode)'. Expected one of: \(PhotoshopEngineMode.allCases.map(\.rawValue).joined(separator: ", "))."
        ))
      }
      return await PhotoshopCalibrationRuntime.withMode(mode) {
        await self.handleRequestBody(request)
      }
    }
    return await handleRequestBody(request)
  }

  private func handleRequestBody(_ request: AutomationRequest) async -> AutomationResponse {
    if request.method == "GET", let asset = AutomationBrowser.asset(request.path) { return asset }
    guard let token, isRunning, request.headers["authorization"] == "Bearer \(token)" else {
      if request.path.hasPrefix("/v2/") {
        return AdobeAPIError(
          status: 401, code: "401013", message: "A current local bearer token is required."
        ).response
      }
      return .failure(.init(status: 401, message: "A current bearer token is required."))
    }
    do {
      guard !Task.isCancelled else {
        throw AutomationFailure(status: 503, message: "Request cancelled.")
      }
      prune()
      if let response = try handleScriptEvents(request) { return response }
      if let response = try await handleLinkedArtwork(request) {return response}
      if let response = try await handleLinkedSourceFile(request) {return response}
      if let response = try handleRecoveryPreferences(request) { return response }
      if let response = try handlePhotoshopFilePreferences(request) { return response }
      if let response = try handleCameraRawPreferences(request) { return response }
      if let response = try handlePlacementPreferences(request) { return response }
      if let response = try handleKeyboardShortcuts(request) { return response }
      if let response = try handleMenuAppearance(request) { return response }
      if let response = try handleColorSettings(request) { return response }
      if let response = try await handleRecoveryDiscovery(request) { return response }
      if let response = try await handleRecoveryBackups(request) { return response }
      if let response = try await handleRecoverySalvage(request) { return response }
      if let response = try handleDocumentOpening(request) { return response }
      if let response = try handleRecentDocuments(request) { return response }
      if let response = try handleDocumentClosing(request) { return response }
      if let response = try handleActionJobRequest(request) { return response }
      if let response = try await handleLUTTransfer(request) { return response }
      if let response = try cancelMovieFramesImport(request) {return response}
      if let response = try await handlePDFSourceUpdate(request) {return response}
      if let response = try await handleEmbeddedSource(request) {return response}
      if let response = try await handlePDFSmartObject(request) {return response}
      if let response = try await handlePDFImport(request) {return response}
      if let response = try await handleDocumentTransfer(request) { return response }
      if request.method == "GET", request.path == "/v1/capabilities" {
        var result = Self.capabilities
        if var guide = result["workflowGuide"] as? [String: Any] {
          guide["preferences"] = controller.workflowGuidePreferences.capability
          result["workflowGuide"] = guide
        }
        var desktop = Self.desktopPresentationCapabilities
        desktop["dimensionUnit"] = controller.documentWindows.dimensionUnit.rawValue
        if let build = PhotatoBuildIdentity(information: Bundle.main.infoDictionary ?? [:]) {
          desktop["installedVersion"] = build.version
          desktop["installedBuild"] = String(build.build)
        }
        result["desktopPresentation"] = desktop
        result["printingEnabled"] = printingEnabled
        result["printers"] = printingEnabled ? NSPrinter.printerNames : []
        result["photomergeState"] = ["open":controller.photomergeWorkspace != nil,"loading":controller.photomergeWorkspace?.loading ?? false,"rendering":controller.photomergeWorkspace?.rendering ?? false,"creatingFromAPI":photomergeOperationID != nil]
        result["movieFramesImportState"] = ["open":controller.movieFramesWorkspace != nil,"loading":controller.movieFramesWorkspace?.loading ?? false,"importing":controller.movieFramesWorkspace?.busy ?? false,"uploadOperationID":movieFramesImportOperationID?.uuidString as Any? ?? NSNull()]
        result["pdfImportState"] = pdfImportState
        result["pdfSmartObjectOperations"] = Dictionary(uniqueKeysWithValues:pdfSmartObjectOperations.map {($0.key.uuidString,$0.value.uuidString)})
        result["linkedSourceWriteOperations"]=Dictionary(uniqueKeysWithValues:linkedSourceWriteOperations.map{($0.key.uuidString,["operationID":$0.value.id.uuidString,"layerID":$0.value.layerID.uuidString,"stage":$0.value.stage])})
        result["pdfSourceUpdateOperations"] = Dictionary(uniqueKeysWithValues:pdfSourceUpdateOperations.map {($0.key.uuidString,["operationID":$0.value.id.uuidString,"layerID":$0.value.layerID.uuidString])})
        result["embeddedSourceOperations"] = Dictionary(uniqueKeysWithValues:embeddedSourceOperations.map {($0.key.uuidString,$0.value.uuidString)})
        result["imageProcessorState"] = ["exportingFromAPI":imageProcessorOperationID != nil]
        result["cropStraightenState"] = ["busy":controller.scanCropOperationID != nil,"creatingFromAPI":scanCropOperationID != nil]
        result["contactSheetState"] = ["open":controller.contactSheetWorkspace != nil,"loading":controller.contactSheetWorkspace?.loading ?? false,"rendering":controller.contactSheetWorkspace?.rendering ?? false,"creatingFromAPI":contactSheetOperationID != nil,"sourceCount":controller.contactSheetWorkspace?.sources.count ?? 0,"ready":controller.contactSheetWorkspace?.ready ?? false]
        result["imageStackState"] = ["open":controller.imageStackWorkspace != nil,"loading":controller.imageStackWorkspace?.loading ?? false,"rendering":controller.imageStackWorkspace?.rendering ?? false,"creatingFromAPI":imageStackOperationID != nil,"sourceCount":controller.imageStackWorkspace?.sources.count ?? 0,"ready":controller.imageStackWorkspace?.ready ?? false]
        result["hdrMergeState"] = ["open":controller.hdrMergeWorkspace != nil,"loading":controller.hdrMergeWorkspace?.loading ?? false,"rendering":controller.hdrMergeWorkspace?.rendering ?? false,"creatingFromAPI":hdrMergeOperationID != nil,"previewExposure":controller.hdrMergeWorkspace?.previewExposure ?? 0,"sourceCount":controller.hdrMergeWorkspace?.sources.count ?? 0,"ready":controller.hdrMergeWorkspace?.ready ?? false]
        result["resourceJobsEnabled"] = resourceJobsEnabled
        result["documentTransfersEnabled"] = documentTransfersEnabled
        result["documentSavesEnabled"] = documentSavesEnabled
        result["saveAsFolderSelected"] = saveDirectoryURL != nil
        result["preferenceChangesEnabled"] = preferenceChangesEnabled
        result["scriptEventChangesEnabled"] = scriptEventChangesEnabled
        result["photoshopPreferenceChangesEnabled"] = photoshopPreferenceChangesEnabled
        result["placementPreferenceChangesEnabled"] = placementPreferenceChangesEnabled
        result["colorSettingsChangesEnabled"] = colorSettingsChangesEnabled
        result["recentFilesEnabled"] = recentFilesEnabled
        result["recoveryBackupsEnabled"] = recoveryBackupsEnabled
        result["documentClosingEnabled"] = documentClosingEnabled
        result["enginePrecision"] = [
          "mode": PhotoshopCalibrationRuntime.effectiveMode.rawValue,
          "defaultMode": PhotoshopCalibrationRuntime.defaultMode.rawValue,
          "availableModes": PhotoshopEngineMode.allCases.map(\.rawValue),
          "requestHeader": "X-Photato-Engine-Mode",
          "calibratedSurfaceCount": PhotoshopCalibrationRuntime.calibratedSurfaces.count,
          "calibratedSurfaces": PhotoshopCalibrationRuntime.calibratedSurfaces,
        ]
        return .json(result)
      }
      if request.method == "GET", request.path == "/v1/documents" {
        return .json([
          "documents": shares.compactMap { share in
            share.document.map { state(share, document: $0) }
          }
        ])
      }
      let parts = request.path.split(separator: "/", omittingEmptySubsequences: false)
      guard parts.count == 4 || parts.count == 5 || parts.count == 7, parts[0] == "", parts[1] == "v1",
        parts[2] == "documents",
        let id = UUID(uuidString: String(parts[3])),
        let share = shares.first(where: { $0.id == id }),
        let document = share.document
      else { throw AutomationFailure(status: 404, message: "Shared document or route not found.") }
      let store = document.store
      if parts.count == 5, parts[4] == "edit-plan" {
        if request.method == "GET" { var value = EditPlanAPI.state(store); value["revision"] = revision(store); return .json(value) }
        if request.method == "POST" { return try await controlEditPlan(request, share: share, document: document) }
      }
      if request.method == "GET", parts.count == 7, parts[4] == "edit-plan", parts[5] == "previews" {
        return try await editPlanPreview(String(parts[6]), request: request, share: share, document: document)
      }
      if parts.count==5,parts[4]=="ai" {
        if request.method=="GET" {var value=AIImageAPI.state(store);value["revision"]=revision(store);return .json(value)}
        if request.method=="POST" {return try await controlAIImage(request,share:share,document:document)}
      }
      if request.method=="GET",parts.count==7,parts[4]=="ai",let layerID=UUID(uuidString:String(parts[6])) {
        if parts[5]=="saved-results" || parts[5]=="saved-records" {return try await savedAIResult(layerID,request:request,share:share,document:document,metadata:parts[5]=="saved-records")}
        if parts[5]=="results" {return try await originalAIImage(layerID,share:share,document:document,requestedRevision:request.headers["x-photato-revision"])}
        if parts[5]=="records" {
          guard let layer=store.document.layers.first(where:{$0.id==layerID}),let record=try GeneratedImageStorage.record(layer)else{throw AutomationFailure(status:404,message:"Generated record not found.")}
          return .json(AIImageAPI.record(record,layerID:layerID))
        }
      }
      if request.method == "POST", parts.count == 5, parts[4] == "audio" { return try await importTimelineAudio(request,share:share,document:document) }
      if request.method == "GET", parts.count == 5, parts[4] == "audio.wav" { return try await timelineAudioPreview(share,document:document) }
      if request.method == "GET", parts.count == 4 {
        return .json(state(share, document: document))
      }
      if request.method == "GET", parts.count == 7, parts[4] == "smart-objects",
        parts[6] == "source" || parts[6] == "source.dng" {
        guard let layerID = UUID(uuidString: String(parts[5])),
          let source = store.document.layers.first(where: { $0.id == layerID })?.smartObject else {
          throw AutomationFailure(status: 404, message: "Smart Object not found.")
        }
        if parts[6] == "source.dng" {
          return try await downloadDevelopedDNG(source, request: request, document: document, shareID: id)
        }
        guard !source.data.isEmpty else{throw AutomationFailure(status:422,message:"The original linked source is unavailable. Authorize and update or relink it first.")}
        if source.linkedSource != nil, source.data.count > SmartObject.maximumSourceBytes {
          throw AutomationFailure(status: 413, message: "Linked original transfers are limited to 64 MiB.")
        }
        return .init(status: 200, contentType: source.mediaType, body: source.data)
      }
      if request.method == "GET", parts.count == 5, parts[4] == "paths.ai" { return try await exportIllustratorPaths(request, share: share, document: document) }
      if request.method == "GET", parts.count == 5, parts[4] == "print.pdf" { return try await printPDF(share, document: document) }
      if request.method == "GET", parts.count == 7, parts[4] == "layers",
        parts[6] == "mask-gray.png" || parts[6] == "mask-overlay.png" {
        guard let layerID = UUID(uuidString: String(parts[5])) else {
          throw AutomationFailure(status: 400, message: "Invalid mask layer UUID.")
        }
        return try await maskPreview(document, shareID: id, layerID: layerID,
          mode: parts[6] == "mask-gray.png" ? .gray : .overlay)
      }
      if request.method == "GET", parts.count == 5,
        parts[4] == "preview.png" || parts[4] == "channel-preview.png" || parts[4] == "proof-preview.png" || parts[4] == "onion-preview.png"
      {
        try Self.checkLimits(store.document)
        let viewport = try AutomationViewport.parse(request.headers["x-photato-viewport"], document: store.document)
        guard !previewBusy else {
          throw AutomationFailure(
            status: 429, message: "A preview is already rendering. Retry shortly.")
        }
        previewBusy = true
        defer { previewBusy = false }
        let snapshot = store.document
        let channelView = parts[4] == "channel-preview.png" ? store.channelView : RGBChannelView()
        let modeVisibility = parts[4] == "channel-preview.png" && store.usesModeChannels ? store.modeComponentVisibility : nil
        let inkVisibility = parts[4] == "channel-preview.png" && store.document.inkMode != nil ? store.effectiveInkVisibility : nil
        let auxiliaryView = parts[4] == "channel-preview.png" ? store.channelPreviewView:nil
        let onion = parts[4] == "onion-preview.png"
        let proof = parts[4] == "proof-preview.png" ? store.proofSettings : nil
        let expectedRevision = revision(store)
        let expectedGeneration = generation
        if viewport != nil, let requested = request.headers["x-photato-revision"], requested != expectedRevision {
          throw AutomationFailure(status: 409, message: "Document revision changed before viewport rendering.")
        }
        let engineMode = PhotoshopCalibrationRuntime.effectiveMode
        let worker = Task.detached(priority: .utility) {
          try PhotoshopCalibrationRuntime.withMode(engineMode) {
            try Self.png(snapshot, onionSkin: onion, proof: proof, channelView: channelView,
              modeVisibility: modeVisibility, inkVisibility: inkVisibility, auxiliaryView: auxiliaryView, viewport: viewport)
          }
        }
        let bytes = try await withTaskCancellationHandler(
          operation: { try await worker.value }, onCancel: { worker.cancel() })
        prune()
        guard !Task.isCancelled, generation == expectedGeneration,
          revision(store) == expectedRevision,
          shares.contains(where: { $0.id == id })
        else {
          throw AutomationFailure(
            status: 409, message: "Document changed or sharing ended during rendering.")
        }
        return .init(status: 200, contentType: "image/png", body: bytes)
      }
      guard request.method == "POST", parts.count == 5, parts[4] == "commands" else {
        throw AutomationFailure(status: 404, message: "Route not found.")
      }
      guard
        request.headers["content-type"]?.lowercased().split(separator: ";").first
          == "application/json"
      else {
        throw AutomationFailure(status: 415, message: "Content-Type must be application/json.")
      }
      let command = try AutomationCommand(data: request.body)
      guard command.revision == revision(store) else {
        throw AutomationFailure(
          status: 409, message: "Stale revision. Refresh the document before retrying.")
      }
      if command.name == GenerativeFillAPI.cancel {
        let operation = try command.actionUUID("operationID")
        guard store.generativeFillOperationID == operation else {
          throw AutomationFailure(status: 409, message: "That local generation operation is no longer active.")
        }
        store.geometryTask?.cancel()
        return .json(state(share, document: document))
      }
      if command.name == ChannelMergeAPI.cancel {
        guard documentTransfersEnabled, documentClosingEnabled else { throw AutomationFailure(status:403,message:"Enable document transfers and document closing before cancelling Merge Channels.") }
        guard mergeChannelsTask != nil, mergeChannelsShareIDs.contains(id) else { throw AutomationFailure(status:409,message:"No API Merge Channels operation is active for this share.") }
        mergeChannelsTask?.cancel(); return .json(state(share,document:document))
      }
      if command.name == UpscaleAPI.cancel {
        guard documentTransfersEnabled else {throw AutomationFailure(status:403,message:"Enable document transfers before cancelling an upscale operation.")}
        let operation=try command.actionUUID("operationID")
        guard store.upscaleOperationID == operation else {throw AutomationFailure(status:409,message:"That upscale operation is no longer active.")}
        store.geometryTask?.cancel();return .json(["operationID":operation.uuidString,"cancellationRequested":true])
      }
      if command.name == "audio.import.cancel" {
        let operation=try command.actionUUID("operationID")
        guard store.timelineAudioImportID==operation else{throw AutomationFailure(status:409,message:"That audio import is no longer active.")}
        store.geometryTask?.cancel();return .json(["operationID":operation.uuidString,"cancellationRequested":true])
      }
      if command.name == "history.cancel" {
        guard case .string(let rawID) = command.parameters["operationID"],
          let operationID = UUID(uuidString: rawID)
        else { throw AutomationFailure(status: 400, message: "operationID must be a UUID.") }
        guard store.historyOperation?.id == operationID else {
          throw AutomationFailure(
            status: 409, message: "That history operation is no longer active.")
        }
        store.cancelHistory()
        return .json(state(share, document: document))
      }
      if command.name == "document.photomerge.cancel" {
        guard let operationID = UUID(uuidString:try command.string("operationID")),photomergeOperationID == operationID,photomergeSourceIDs.contains(id) else { throw AutomationFailure(status:409,message:"That panorama operation is no longer active for this source.") }
        photomergeTask?.cancel();return .json(["operationID":operationID.uuidString,"cancellationRequested":true])
      }
      if command.name == "document.imageProcessor.cancel" {
        let operation = try command.actionUUID("operationID")
        guard imageProcessorOperationID == operation,imageProcessorSourceIDs.contains(id) else {throw AutomationFailure(status:409,message:"That Image Processor operation is no longer active for this source.")}
        imageProcessorTask?.cancel();return .json(["operationID":operation.uuidString,"cancellationRequested":true])
      }
      if command.name == "document.cropStraighten.cancel" {
        let operation = try command.actionUUID("operationID")
        guard scanCropOperationID == operation,scanCropSourceID == id else {throw AutomationFailure(status:409,message:"That scan operation is no longer active for this source.")}
        scanCropTask?.cancel();return .json(["operationID":operation.uuidString,"cancellationRequested":true])
      }
      if command.name == "document.contactSheet.cancel" {
        guard let operationID = UUID(uuidString:try command.string("operationID")),contactSheetOperationID == operationID,contactSheetSourceIDs.contains(id) else {throw AutomationFailure(status:409,message:"That contact sheet operation is no longer active for this source.")}
        contactSheetTask?.cancel();return .json(["operationID":operationID.uuidString,"cancellationRequested":true])
      }
      if command.name == "document.imageStack.cancel" {
        guard let operationID = UUID(uuidString:try command.string("operationID")),imageStackOperationID == operationID,imageStackSourceIDs.contains(id) else { throw AutomationFailure(status:409,message:"That image stack operation is no longer active for this source.") }
        imageStackTask?.cancel();return .json(["operationID":operationID.uuidString,"cancellationRequested":true])
      }
      if command.name == "document.hdrMerge.cancel" {
        guard let operationID = UUID(uuidString:try command.string("operationID")),hdrMergeOperationID == operationID,hdrMergeSourceIDs.contains(id) else { throw AutomationFailure(status:409,message:"That HDR merge operation is no longer active for this source.") }
        hdrMergeTask?.cancel();return .json(["operationID":operationID.uuidString,"cancellationRequested":true])
      }
      if command.name == "actions.batch.cancel" {
        let operationID = try command.actionUUID("operationID")
        guard actionBatchOperationID == operationID, actionBatchSourceIDs.contains(id) else { throw AutomationFailure(status:409,message:"No matching batch operation for this source.") }
        actionBatchTask?.cancel(); return .json(["operationID":operationID.uuidString,"cancellationRequested":true])
      }
      if command.name == "video.sequence.cancel" {
        let operation = try command.actionUUID("operationID")
        guard videoSequenceOperationID == operation, videoSequenceSourceIDs.contains(id) else { throw AutomationFailure(status:409,message:"No matching video sequence creation is active.") }
        videoSequenceTask?.cancel();return .json(["operationID":operation.uuidString,"cancellationRequested":true])
      }
      if command.name == "video.place.cancel" {
        let operation=try command.actionUUID("operationID")
        guard store.moviePlacementID==operation else{throw AutomationFailure(status:409,message:"No matching video placement is active.")}
        store.geometryTask?.cancel();return .json(["cancelled":true,"operationID":operation.uuidString])
      }
      if command.name == "video.render.cancel" {
        let operation = try command.actionUUID("operationID")
        guard store.videoRenderID == operation else { throw AutomationFailure(status:409,message:"No matching video render is active.") }
        store.videoRenderWorker?.cancel();return .json(["operationID":operation.uuidString,"cancellationRequested":true])
      }
      if command.name == "variables.export.cancel" {
        let operation = try command.actionUUID("operationID")
        guard store.variableExportID == operation else { throw AutomationFailure(status: 409, message: "No matching data-set export is active.") }
        store.variableExportWorker?.cancel(); return .json(["operationID": operation.uuidString, "cancellationRequested": true])
      }
      if command.name == "sequence.export.cancel" {
        let operation = try command.actionUUID("operationID")
        guard store.sequenceExportID == operation else { throw AutomationFailure(status:409,message:"No matching sequence export is active.") }
        store.sequenceExportWorker?.cancel();return .json(["operationID":operation.uuidString,"cancellationRequested":true])
      }
      if command.name == "animation.export.cancel" {
        let operation = try command.actionUUID("operationID")
        guard store.animationExportID == operation else { throw AutomationFailure(status:409,message:"No matching animation export is active.") }
        store.animationExportWorker?.cancel()
        return .json(["operationID":operation.uuidString,"cancellationRequested":true])
      }
      if command.name == "print.cancel" { return try executePrint(command, share: share, document: document) }
      if command.name == "layers.export.cancel" {
        let operation = try command.actionUUID("operationID")
        guard store.layerFilesID == operation else { throw AutomationFailure(status:409,message:"No matching layer-file export is active.") }
        store.layerFilesWorker?.cancel(); return .json(["operationID":operation.uuidString,"cancellationRequested":true])
      }
      if command.name == "image.export.cancel" {
        let operation = try command.actionUUID("operationID")
        if store.illustratorExportID == operation { store.illustratorExportWorker?.cancel() }
        else if store.colorLookupExportID == operation { store.colorLookupExportWorker?.cancel(); store.colorLookupFilesWorker?.cancel() }
        else {
          guard store.imageExportID == operation else { throw AutomationFailure(status: 409, message: "No matching image or color lookup export is active.") }
          store.imageExportWorker?.cancel()
        }
        return .json(["operationID": operation.uuidString, "cancellationRequested": true])
      }
      if command.name == "layerComps.export.cancel" {
        let operation = try command.actionUUID("operationID")
        guard store.layerCompExportID == operation else { throw AutomationFailure(status:409,message:"No matching comp export is active.") }
        store.layerCompExportWorker?.cancel(); return .json(["operationID":operation.uuidString,"cancellationRequested":true])
      }
      if command.name == WorkspacePanelsAPI.name {
        guard workspacePanelChangesEnabled else { throw AutomationFailure(status: 403, message: "Allow workspace panel changes in the native API window first.") }
        let typePanel = WorkspacePanelsAPI.isTypographyVisibility(command)
        try preflight(document, allowTypeEditing: typePanel)
        guard typePanel ? controller.documentWindows.canUseTypographyPanels : controller.documentWindows.canChangeDocument else { throw AutomationFailure(status: 409, message: "Finish the active document interaction first.") }
        try WorkspacePanelsAPI.apply(command, library: store.workspaceLibrary)
        return .json(state(share, document: document))
      }
      if command.name == TransformReferenceAPI.name {
        try preflight(document, allowTransformReference: true)
        try command.applyTransformReference(store)
        return .json(state(share, document: document))
      }
      if command.name == RemoveToolAPI.name { return try await executeRemove(command,document:document,shareID:id) }
      try preflight(document)
      if command.name == MagicWandAPI.name { return try await executeMagicWand(command,document:document,shareID:id) }
      if command.name == PaintBucketAPI.name { return try await executePaintBucket(command,document:document,shareID:id) }
      if command.name == ColorSamplingAPI.name {return try await executeColorSample(command,document:document,shareID:id)}
      if command.name == LensDefaultsAPI.name {
        guard preferenceChangesEnabled else { throw AutomationFailure(status: 403, message: "Enable preference changes in the native API window before updating lens defaults.") }
        try Task.checkCancellation()
        try LensDefaultsAPI.apply(command, store: store)
        return .json(state(share, document: document))
      }
      if command.name == GalleryTextureAPI.name {return try await decodeGalleryTexture(command,document:document,shareID:id)}
      if command.name == CustomKernelPresetAPI.name {return .json(try CustomKernelPresetAPI.convert(command,revision:revision(store)))}
      if command.name == SmartObjectLayerCompAPI.name {
        try await executeSmartObjectComp(command, document: document, shareID: id)
        return .json(state(share, document: document))
      }
      if command.name == "layers.export" { return try await exportLayerFiles(command,document:document,shareID:id) }
      if command.name == "image.export" { return try await exportImages(command, document: document, shareID: id) }
      if command.name == "export.preferences" {
        if command.parameters["settings"] != nil {
          guard preferenceChangesEnabled else { throw AutomationFailure(status: 403, message: "Enable preference changes in the native API window before updating Export Preferences.") }
          try ImageExportPreferences.save(command.imageExportSettings(defaults: ImageExportPreferences.load()))
        }
        return .json(state(share, document: document))
      }
      if command.name == "layerComps.export" { return try await exportLayerComps(command, document: document, shareID: id) }
      if command.name == EmptyLayerDeletionAPI.name {
        guard store.canDeleteEmptyLayers else { throw AutomationFailure(status: 422, message: "Choose an available whole-layer image document.") }
        let selected = store.selectedLayerIDs
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in
          try EmptyLayerDeletion.prepare(source)
        }
        store.restoreEmptyDeletionSelection(selected)
        return .json(state(share, document: document))
      }
      if CommandDeltaAPI.commandNames.contains(command.name) {
        return try await executeCommandDelta(command, share: share, document: document)
      }
      if command.name == "layerComps.edit" {
        guard store.canEditLayerComps else { throw AutomationFailure(status:409,message:"Finish the current edit before using Layer Comps.") }
        try await executeLayerComp(command, document: document, shareID: id)
        return .json(state(share, document: document))
      }
      if command.name == "video.view" { try command.applyVideoView(to:store);return .json(state(share,document:document)) }
      if command.name == "animation.view" { try command.applyAnimationView(to: store); return .json(state(share, document: document)) }
      guard store.timelineTask == nil else { throw AutomationFailure(status:409,message:"Stop animation playback before editing through the API.") }
      if command.name == "video.sequence" { return try await createVideoSequence(command,anchorID:id) }
      if command.name == "audio.edit" {
        guard store.timelineTask==nil else{throw AutomationFailure(status:409,message:"Stop playback before editing audio through the API.")}
        let native=try command.timelineAudioCommand()
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision){_ in native}
        return .json(state(share,document:document))
      }
      if command.name == "audio.view" { try command.applyAudioView(store);return .json(state(share,document:document)) }
      if TimelineWorkspaceAPI.commands.contains(command.name) {
        let native=try command.timelineWorkspaceCommand(in:store.document)
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision){_ in native}
        return .json(state(share,document:document))
      }
      if command.name == "video.edit" {
        let native = try command.videoCommand()
        if case .video(.blankLayer)=native {
          guard store.canCreateBlankVideoLayer else{throw AutomationFailure(status:409,message:"Create an idle RGB video Timeline and select its composite target before adding blank footage.")}
        }
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision) { _ in native }
        if case .video(.create)=native {store.timelineVisible=true}
        if case .video(.blankLayer)=native {store.timelineVisible=true}
        return .json(state(share,document:document))
      }
      if command.name == VideoKeyframeAPI.name {
        guard store.canUseTimeline else{throw AutomationFailure(status:409,message:"Finish the current Timeline edit.")}
        if VideoKeyframeSelectionAPI.operations.contains(try command.string("operation")) {
          try await editVideoKeyframeSelection(command,document:document,shareID:id)
          return .json(state(share,document:document))
        }
        let native=try command.videoKeyframeCommand(in:store.document)
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision){_ in native}
        return .json(state(share,document:document))
      }
      if command.name == "video.place" {
        try await placeMovie(command,document:document,shareID:id)
        return .json(state(share,document:document))
      }
      if command.name == "video.render" { return try await exportVideo(command,document:document,shareID:id) }
      if command.name == "variables.preview" { return try await previewVariableData(command, document: document, shareID: id) }
      if command.name == "variables.export" { return try await exportVariableData(command, document: document, shareID: id) }
      if VariablesAPI.commands.contains(command.name) {
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in try command.variableCommand(in: source) }
        return .json(state(share, document: document))
      }
      if command.name == "sequence.export" { return try await exportImageSequence(command,document:document,shareID:id) }
      if command.name == "animation.export" { return try await exportAnimation(command, document: document, shareID: id) }
      if command.name == "animation.edit" {
        guard store.canUseTimeline else { throw AutomationFailure(status:409,message:"Finish the current Timeline interaction.") }
        let native = try command.animationCommand()
        store.stopTimelinePlayback(render:false)
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { _ in native }
        return .json(state(share, document: document))
      }
      if PrintAPI.commands.contains(command.name) { return try executePrint(command, share: share, document: document) }
      if command.name == OpenRouterAutomation.name {
        return try await executeOpenRouter(command, document: document, share: share)
      }
      if ClipboardAPI.commands.contains(command.name) { return try await executeClipboard(command, document: document, share: share) }
      if command.name == HistogramAPI.name {
        let snapshot = try command.histogramRequest(in: store.document)
        guard !previewBusy else { throw AutomationFailure(status: 429, message: "A preview or statistics operation is already running.") }
        previewBusy = true; defer { previewBusy = false }; let expectedGeneration = generation, engineMode = PhotoshopCalibrationRuntime.effectiveMode
        let worker = Task.detached(priority: .userInitiated) {
          try PhotoshopCalibrationRuntime.withMode(engineMode) { try snapshot.analyze() }
        }
        let histogram = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
        prune()
        guard !Task.isCancelled, generation == expectedGeneration, shares.contains(where: { $0.id == id }), command.revision == revision(store) else {
          throw AutomationFailure(status: 409, message: "The histogram source changed or sharing ended. Refresh and retry.")
        }
        return .json(["histogram": HistogramAPI.json(histogram), "revision": revision(store), "sourceDepth": snapshot.document.depth.rawValue, "layerID": snapshot.layerID.uuidString, "luminance": snapshot.luminance])
      }
      if command.name == "tone.statistics" {
        let snapshot=store.document,layer=try command.parameters["layerID"].map{_ in try command.actionUUID("layerID")},selected=try command.pathFlag("useSelection",false)
        if let layer,!snapshot.layers.contains(where:{$0.id==layer}) {throw AutomationFailure(status:404,message:"Statistics layer not found.")}
        guard !previewBusy else{throw AutomationFailure(status:429,message:"A preview or statistics operation is already running.")}
        previewBusy=true;defer{previewBusy=false};let expectedGeneration=generation, engineMode = PhotoshopCalibrationRuntime.effectiveMode
        let worker=Task.detached(priority:.userInitiated){
          try PhotoshopCalibrationRuntime.withMode(engineMode) { try ClassicToneInput.statistics(in:snapshot,layerID:layer,useSelection:selected) }
        }
        let stats=try await withTaskCancellationHandler{try await worker.value}onCancel:{worker.cancel()}
        prune()
        guard !Task.isCancelled,generation==expectedGeneration,shares.contains(where:{$0.id==id}),command.revision == revision(store) else{throw AutomationFailure(status:409,message:"The statistics source changed or sharing ended. Refresh and retry.")}
        return .json(["statistics":BrushAPI.json(stats),"revision":revision(store),"sourceDepth":snapshot.depth.rawValue])
      }
      if command.name == "ink.channel.read" {
        let (target, plane, offset) = try command.inkChannelPage(in: store.document)
        let count = try command.parameters["count"].map { _ in try command.integer("count", range: 1...4096) } ?? min(4096, plane.count - offset)
        guard count <= plane.count - offset else { throw AutomationFailure(status: 400, message: "Ink read exceeds its channel.") }
        return .json(["target": target.key, "offset": offset, "values": (offset..<(offset + count)).map { plane.value(at: $0) }, "width": plane.width, "height": plane.height, "depth": store.document.bitsPerChannel, "revision": revision(store)])
      }
      if InkChannelAPI.edits.contains(command.name) {
        guard store.canEditInkChannels else { throw AutomationFailure(status: 422, message: "Select an ink channel before editing ink data.") }
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { source in try command.inkChannelCommand(in: source) }
        return .json(state(share, document: document))
      }
      if ProofAPI.commands.contains(command.name) {
        if command.name == "proof.configure" { try store.setProof(command.proofSettings(base: store.proofSettings, document: store.document, colorSettings: controller.colorSettings.value)) }
        return .json(["proofing": store.proofState, "revision": revision(store)])
      }
      if command.name == "ink.settings.read" { return .json(try inkSettings(document)) }
      if InkModeAPI.edits.contains(command.name) {
        let request = try command.inkModeRequest(in: store.document)
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { original in try request.command(in: original) }
        return .json(state(share, document: document))
      }
      if command.name == "indexed.colorTable.read" {
        let (raster, _) = try command.indexedPage(in: store.document)
        return .json(["colors": BrushAPI.json(raster.palette), "transparentIndex": raster.transparentIndex ?? -1,
          "actBase64": try ColorTableFile(colors: raster.palette, transparentIndex: raster.transparentIndex).encoded().base64EncodedString(), "revision": revision(store)])
      }
      if command.name == "indexed.indices.read" {
        let (raster, offset) = try command.indexedPage(in: store.document)
        let count = try command.parameters["count"].map { _ in try command.integer("count", range: 1...4096) } ?? min(4096, raster.indices.count - offset)
        guard count <= raster.indices.count - offset else { throw AutomationFailure(status: 400, message: "Index read exceeds the pixel range.") }
        return .json(["values": Array(raster.indices[offset..<offset + count]), "offset": offset, "width": raster.width, "height": raster.height, "revision": revision(store)])
      }
      if ["document.convertIndexed", "document.convertBitmap", "indexed.colorTable.write"].contains(command.name) {
        try await executeRestrictedMode(command, document: document, shareID: id)
        return .json(state(share, document: document))
      }
      if command.name == "mode.channel.read" {
        let (layerID, native, component, offset) = try command.modeChannelPage(in: store.document)
        let count = try command.parameters["count"].map { _ in try command.integer("count", range: 1...4096) } ?? min(4096, native.width * native.height - offset)
        guard count <= native.width * native.height - offset else { throw AutomationFailure(status: 400, message: "Channel read exceeds the sample range.") }
        return .json(["layerID": layerID.uuidString, "component": component, "offset": offset, "values": (offset..<(offset + count)).map { native.value(component: component, index: $0) }, "width": native.width, "height": native.height, "revision": revision(store)])
      }
      if command.name == "document.profile.read" {
        return .json(["profileBase64": try ColorProfileInput.effectiveProfile(store.document).base64EncodedString(),
          "name": ColorProfileInput.name(store.document), "untagged": store.document.profileIsUntagged == true, "revision": revision(store)])
      }
      if ["document.assignProfile", "document.convertProfile"].contains(command.name) || command.name == "indexed.indices.write" || command.name == "document.convertMode" || command.name == "mode.channel.write" || command.name == "mode.channel.edit" {
        let settings = controller.colorSettings.value
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision, allowModeComponents: command.name == "mode.channel.edit", allowColorProfile: ["document.assignProfile", "document.convertProfile"].contains(command.name)) { original in
          guard let native = try command.nativeCommand(document: original, colorSettings: settings) else { throw AutomationFailure(status: 422, message: "Unsupported color mode operation.") }; return native
        }
        return .json(state(share, document: document))
      }
      if command.name == "tone.apply" {
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision) {original in
          try ClassicToneInput.command(command.classicToneRequest(original),in:original)
        }
        return .json(state(share,document:document))
      }
      if ProceduralAPI.kind(command.name) != nil {
        let selected=store.selectedVectorPath
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision,allowPathTarget:true) {original in
          .proceduralRender(try command.proceduralRequest(original,selected:selected))
        }
        return .json(state(share,document:document))
      }
      if command.name == "layer.maskAllObjects" {
        let layerID = try command.actionUUID("layerID"), detector = store.allObjectsDetector
        guard store.document.layers.contains(where: { $0.id == layerID }) else { throw AutomationFailure(status:404,message:"Layer not found.") }
        let existing = Set(store.document.layers.map(\.id))
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision) { original in
          let native = try await MaskAllObjectsInput.command(document:original,layerID:layerID,detector:detector)
          if case .maskAllObjects(let edit) = native {
            try MaskAllObjectsEdit.checkBudget(width:original.width,height:original.height,count:edit.objects.count)
            guard edit.objects.count <= LayerLimits.maximumLayers-original.layers.count else {
              throw AutomationFailure(status:413,message:"Object masks would exceed shared document layer capacity.")
            }
          }
          return native
        }
        var result = state(share,document:document)
        result["createdGroupIDs"] = store.document.layers.filter { !existing.contains($0.id) }.map { $0.id.uuidString }
        return .json(result)
      }
      if ["text.layout","text.create","text.set","text.glyph"].contains(command.name){
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision,allowPathTarget:command.name=="text.layout"){original in guard let native=try command.nativeCommand(document:original) else{throw AutomationFailure(status:422,message:"Unsupported type command.")};return native}
        return .json(state(share,document:document))
      }
      if command.name == "font.inspect"{return .json(try inspectFont(command,store:store))}
      if command.name == "path.configure" {try store.configurePath(command);return .json(state(share,document:document))}
      if command.name == PathGroupsAPI.select {
        try store.configurePathGroup(command)
        return .json(state(share, document: document))
      }
      if command.name == PathGroupsAPI.isolate {
        guard store.canChangePathIsolation else {
          throw AutomationFailure(status: 409, message: "Finish the current interaction before changing path isolation.")
        }
        try store.setPathIsolation(command.pathFlag("enabled", false))
        return .json(state(share, document: document))
      }
      if command.name == PathComponentLayoutAPI.name {
        guard store.canApplyPathComponentLayout else {
          throw AutomationFailure(status: 409, message: "Finish the current edit before laying out path components.")
        }
        let request = try command.pathComponentLayoutRequest()
        let indices = try await executePreparedResult(document: document, shareID: id, revision: command.revision,
                                                       allowPathTarget: true) { original in
          let path = try PathTransform.editablePath(request.target, in: original)
          let components = try PathComponentLayout.componentIndices(request, in: path)
          return (.layoutPathComponents(request), components)
        }
        var result = state(share, document: document)
        result["pathTransformSelection"] = PathTransformAPI.selection(.components(indices))
        return .json(result)
      }
      if command.name == PathComponentOperationsAPI.name {
        guard store.canApplyPathComponentLayout else {
          throw AutomationFailure(status: 409, message: "Finish the current edit before changing path components.")
        }
        let request = try command.pathComponentEditRequest()
        let context = store.selectedPathChoices
        let selection = try await executePreparedResult(document: document, shareID: id, revision: command.revision,
                                                         allowPathTarget: true, validateCommit: {
          guard store.selectedPathChoices == context else {
            throw AutomationFailure(status: 409, message: "The path component selection changed.")
          }
        }) { original in
          let edit = try PathComponentEdit.prepare(request, in: original)
          return (.editPathComponents(edit), edit.selection)
        }
        store.updatePathChoices([.init(request.target, selection: selection)])
        if store.pathTarget == request.target, let mode = request.operation.overlapMode {
          store.pathOperation = mode
        }
        var result = state(share, document: document)
        result["pathTransformSelection"] = PathTransformAPI.selection(selection)
        return .json(result)
      }
      if command.name == PathGroupsAPI.warp {
        let request = try command.pathWarpRequest()
        guard !store.geometryBusy, store.transformDraft == nil, !store.hasToneDraft,
              !store.editingMask, !store.editingComponent, store.pathGesture == nil,
              store.pathMarquee == nil else {
          throw AutomationFailure(status: 409, message: "Finish the current edit before warping paths.")
        }
        let context = store.selectedPathChoices, focus = store.pathTarget
        let selections = try await executePreparedResult(document: document, shareID: id,
          revision: command.revision, allowPathTarget: true, validateCommit: {
            guard store.selectedPathChoices == context, store.pathTarget == focus, !store.hasToneDraft else {
              throw AutomationFailure(status: 409, message: "The path Warp target changed.")
            }
          }) { source in
            let edit = try PathWarpEdit.prepare(request, in: source)
            return (.warpPaths(edit), edit.geometry.map(\.choice))
          }
        store.updatePathChoices(selections)
        var result = state(share, document: document)
        result["pathTransformSelections"] = PathGroupsAPI.state(selections)
        return .json(result)
      }
      if command.name == PathGroupsAPI.transform {
        let (matrix, _) = try command.selectionTransformOptions()
        let request = PathTransformGroupRequest(choices: try command.pathGroupChoices(), matrix: matrix)
        let context = store.selectedPathChoices
        let selections = try await executePreparedResult(document: document, shareID: id,
          revision: command.revision, allowPathTarget: true, validateCommit: {
            guard store.selectedPathChoices == context else {
              throw AutomationFailure(status: 409, message: "The editor path selection changed.")
            }
          }) { source in
            let output = try PathTransform.geometry(request, in: source).map(\.choice)
            return (request.nativeCommand, output)
          }
        store.updatePathChoices(selections)
        var result = state(share, document: document)
        result["pathTransformSelections"] = PathGroupsAPI.state(selections)
        return .json(result)
      }
      if command.name == PathTransformAPI.name {
        let request = try command.pathTransformOptions()
        guard !store.geometryBusy, store.transformDraft == nil, store.pathGesture == nil,
              store.freeformGesture == nil, !store.hasToneDraft else {
          throw AutomationFailure(status: 409, message: "Finish the current edit before transforming a path.")
        }
        let originalSelection = store.selectedPathChoices
        let selection = try await executePreparedResult(document: document, shareID: id,
          revision: command.revision, allowPathTarget: true, validateCommit: {
            guard store.selectedPathChoices == originalSelection else {
              throw AutomationFailure(status: 409, message: "The editor path selection changed.")
            }
          }) { source in
            let path = try PathTransform.editablePath(request.target, in: source)
            let choice = try PathTransform.geometry(path, selection: request.selection, matrix: request.matrix).selection
            return (.transformPath(request), choice)
          }
        store.updatePathChoices([.init(request.target, selection: selection)])
        var result = state(share, document: document)
        result["pathTransformSelection"] = PathTransformAPI.selection(selection)
        return .json(result)
      }
      if PathAPI.commands.contains(command.name) {
        let selected=store.selectedVectorPath,brush=store.brush,fillContext=store.pathFillContext
        if command.parameters["fill"] != nil,store.editingMask || store.smartFilterMaskEditing || store.editingComponent{throw AutomationFailure(status:422,message:"Select RGB raster pixels before filling a path.")}
        let fillOptions=try command.parameters["fill"].map{try PathFillAPI.parse($0,context:fillContext)},colorSettings=store.workingColorSettings
        let vectorMaskTarget:Bool;if case .vectorMask=store.pathTarget{vectorMaskTarget=true}else{vectorMaskTarget=false}
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision,allowPathTarget:true,validateCommit:{if fillOptions != nil,store.workingColorSettings != colorSettings{throw AutomationFailure(status:409,message:"Color Settings changed during Path Fill.")}}){original in try command.pathCommand(original,selected:selected,brush:brush,selectedIsVectorMask:vectorMaskTarget,fillContext:fillContext,parsedFillOptions:fillOptions)}
        if let fillOptions{store.lastPathFill=fillOptions}
        if ["path.draw","path.trace"].contains(command.name),let path=store.document.paths?.first(where: \.isWorkPath){store.selectPath(.saved(path.id))}
        return .json(state(share,document:document))
      }
      if command.name == "gradient.tool.configure" {
        guard store.canConfigureGradientCreation else{throw AutomationFailure(status:409,message:"Finish the current interaction before configuring Gradient creation defaults.")}
        let options=try command.gradientToolOptions(store)
        try store.setGradientCreationOptions(options)
        return .json(state(share,document:document))
      }
      if command.name == "gradient.fill.create" || command.name == "gradient.paint" {
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision){original in
          try command.name == "gradient.fill.create" ? command.gradientCreateCommand(in:original):command.gradientPaintCommand(in:original)
        }
        return .json(state(share,document:document))
      }
      if command.name == "shape.configure" {try store.configureShape(command);return .json(state(share,document:document))}
      if command.name == "shape.library" {return .json(try manageShapes(command,store:store))}
      if command.name == "shape.edit" {
        let patterns=store.patterns.items
        let shapePathSelected:Bool;if case .shape=store.pathTarget{shapePathSelected=true}else{shapePathSelected=false}
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision,allowPathTarget:shapePathSelected){original in try command.shapeCommand(original,patterns:patterns)}
        return .json(state(share,document:document))
      }
      if command.name == "frame.place" {
        try await executeSmartObject(command, document: document, shareID: id)
        return .json(state(share, document: document))
      }
      if command.name == SmartFilterTransferAPI.name {
        let request = try command.smartFilterTransferRequest()
        try await executePreparedOperation(document:document, shareID:id, revision:command.revision, allowAuxiliary:true) { original in
          try request.command(in:original)
        }
        return .json(state(share, document:document))
      }
      if command.name == "frame.edit" {
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { original in try command.frameCommand(original) }
        return .json(state(share, document: document))
      }
      if command.name == "artboard.export" { return try await exportArtboard(command, document: document, shareID: id) }
      if command.name == "guides.view" {
        guard store.canSelectComponentTarget else{throw AutomationFailure(status:409,message:"Finish the current guide interaction.")}
        try command.applyGuideView(store);return .json(state(share,document:document))
      }
      if command.name == "file.info" {
        if !command.parameters.isEmpty {
          let (info, fields) = try command.fileInfo(store.document)
          let candidate = try FileInfoMetadata.applying(info, fields: fields, to: store.document)
          try Self.checkLimits(candidate)
          try store.executeEditorCommand(.documentMetadata(candidate.sourceMetadata))
        }
        return .json(["fileInfo": FileInfoAPI.state(store), "revision": revision(store)])
      }
      if command.name == "guides.edit" {
        guard store.canEditGuides else{throw AutomationFailure(status:409,message:"Guides are locked or the document is busy.")}
        let native=try command.guideCommand(in:store.document)
        var candidate=store.document;try native.apply(to:&candidate);try Self.checkLimits(candidate)
        try store.executeEditorCommand(native)
        return .json(state(share,document:document))
      }
      if command.name == "artboard.edit" {
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { original in try command.artboardCommand(original) }
        return .json(state(share, document: document))
      }
      if command.name == "actions.batch" { return try await executeActionBatch(command, anchorID:id) }
      if command.name.hasPrefix("brush.") { return .json(try await manageBrushes(command,store:store,shareID:id)) }
      if command.name == StyleLibraryAPI.command {return .json(try await manageStyles(command,store:store,document:document,shareID:id))}
      if command.name == PatternLibraryAPI.command {return .json(try await managePatterns(command,store:store,shareID:id))}
      if command.name == "sky.library" {return .json(try await manageSkies(command,store:store,shareID:id))}
      if command.name == "selection.sky" {
        guard store.canSelectSky else{throw AutomationFailure(status:422,message:"Select an available RGB document target.")}
        let layerID=try command.parameters["layerID"].map{_ in try command.actionUUID("layerID")} ?? store.activeLayer?.id
        let all=try command.adjustmentBrushFlag("sampleAllLayers",true),mode=try command.selectionMode(.replace)
        let settings=try SkyAPI.decode(SkySelectionSettings.self,command.parameters["settings"],schema:SkyAPI.selection,default:.init())
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision){original in try SkyReplacementInput.selection(original,layerID:layerID,allLayers:all,settings:settings,mode:mode)}
        return .json(state(share,document:document))
      }
      if command.name == "sky.replace" {
        guard store.canReplaceSky else{throw AutomationFailure(status:422,message:"Sky Replacement requires an available RGB document target.")}
        guard (command.parameters["skyID"] != nil) != (command.parameters["sourceLayerID"] != nil) else{throw AutomationFailure(status:400,message:"Specify exactly one skyID or sourceLayerID.")}
        let preset=try command.parameters["skyID"].map{_ in try store.skies.preset(command.actionUUID("skyID"))}
        let sourceID=try command.parameters["sourceLayerID"].map{_ in try command.actionUUID("sourceLayerID")}
        let settings=try SkyAPI.decode(SkyReplacementSettings.self,command.parameters["settings"],schema:SkyAPI.settings,default:.init()),strokes=try command.skyStrokes(),useSelection=try command.adjustmentBrushFlag("useSelection",false)
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision){original in
          let source=try preset?.document() ?? SkyWorkspace.sourceLayer(sourceID!,in:original),input=try SkyReplacementInput.prepare(original)
          let initial:SelectionMask?
          if useSelection{guard let mask=try original.coverageSelection() else{throw CraftError.invalid("Create a selection before using it as the sky mask.")};initial=mask}else{initial=nil}
          return .skyReplacement(try input.edit(sky:source,name:preset?.name ?? source.name,settings:settings,strokes:strokes,detected:initial).edit)
        }
        return .json(state(share,document:document))
      }
      if PeopleAPI.commands.contains(command.name) {return .json(try await peopleCommand(command,document:document,share:share))}
      if ObjectFinderAPI.commands.contains(command.name) {return .json(try await objectFinderCommand(command,document:document,share:share))}
      if command.name == "selection.configure" {try configureSelectionTools(command,store:store);return .json(state(share,document:document))}
      if ["selection.quick","selection.object","selection.brush"].contains(command.name) {
        guard store.canUseSelectionTools else{throw AutomationFailure(status:422,message:"Select an available RGB document target for selection tools.")}
        let request=try command.selectionToolRequest(store:store),detector=store.objectDetector
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision) {original in try await SelectionToolPreparation.command(request,in:original,detector:detector)}
        return .json(state(share,document:document))
      }
      if command.name == "adjustmentBrush.configure" {
        try configureAdjustmentBrush(command,store:store);return .json(state(share,document:document))
      }
      if command.name == "adjustmentBrush.stroke" || command.name == "adjustmentBrush.object" {
        let object=command.name == "adjustmentBrush.object",request=try command.adjustmentBrushRequest(store:store,object:object,decodeSettings:decodeAdjustmentBrushSettings),detector=store.objectDetector
        let point=object ? try PathPoint(command.number("x",range:0...1_000_000),command.number("y",range:0...1_000_000)):PathPoint(0,0)
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision) { original in
          if object{return try await AdjustmentBrushPreparation.object(request,at:point,in:original,detector:detector)}
          return .adjustmentBrush(request)
        }
        return .json(state(share,document:document))
      }
      if command.name == "adjustmentBrush.edit" {
        let operation=try command.string("operation")
        if operation=="new" {
          guard command.parameters.count==1 else{throw AutomationFailure(status:400,message:"New takes no other parameters.")}
          store.newAdjustmentBrush();return .json(state(share,document:document))
        }
        guard ["replace","invert","mask"].contains(operation),let target=try command.parameters["layerID"].map({_ in try command.actionUUID("layerID")}) ?? store.adjustmentBrushLayer?.id,
          let layer=store.document.layers.first(where:{$0.id==target}),case .adjustment(let old)=layer.content,layer.mask != nil else {throw AutomationFailure(status:400,message:"Choose an existing masked adjustment and valid operation.")}
        let edit:Command
        let extra=Set(command.parameters.keys).subtracting(["operation","layerID"])
        if operation=="mask" {
          guard !extra.isEmpty,extra.isSubset(of:["density","feather"]) else{throw AutomationFailure(status:400,message:"Mask takes density and/or feather.")}
          var mask=layer.effectiveMaskProperties
          if command.parameters["density"] != nil {mask.density=Float(try command.number("density",range:0...1))}
          if command.parameters["feather"] != nil {mask.feather=try command.number("feather",range:MaskProperties.layerFeatherRange)}
          edit = .maskProperties(target,mask)
        } else if operation=="invert" {
          guard extra.isEmpty else{throw AutomationFailure(status:400,message:"Invert takes only a target layer.")};edit = .invertMask(target)
        } else {
          guard extra.isSubset(of:["kind","settings"]) else{throw AutomationFailure(status:400,message:"Replace takes only adjustment values.")}
          let kind=try command.adjustmentBrushKind(AdjustmentBrushKind(adjustment:old) ?? .brightnessContrast)
          let base=AdjustmentBrushKind(adjustment:old)==kind ? old:(kind == .exposure ? .exposure(1):kind == .colorLookup ? .colorLookup(.init()):kind.initial)
          edit = .replaceContent(target,.adjustment(try decodeAdjustmentBrushSettings(command.parameters["settings"],kind,base)))
        }
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision){_ in edit}
        return .json(state(share,document:document))
      }
      if command.name == "paint.configure" || command.name == "paint.mixer" {
        try await configurePainting(command,document:document,shareID:id);return .json(state(share,document:document))
      }
      if command.name == "paint.tool" {
        let request=try command.paintingRequest(store:store)
        try store.validateQuickMaskPaintingTarget(request.target)
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision,allowAuxiliary:true) { original in .painting(try PaintingPreparation.prepare(request,in:original)) }
        return .json(state(share,document:document))
      }
      if command.name == RetouchStrokeAPI.name {
        try await executeRetouchStroke(command, document: document, shareID: id)
        return .json(state(share, document: document))
      }
      if command.name == "paint.stroke" {
        let current=store.brush,library=store.brushes.file,components=store.effectiveComponentTargets
        if !components.isEmpty {
          let target=try command.parameters["target"].map{_ in try command.string("target")} ?? "pixels"
          guard target == "pixels",let layerID=store.document.activeLayerID else {
            throw AutomationFailure(status:422,message:"Choose the selected pixel components for this stroke.")
          }
          try await executePreparedOperation(document:document,shareID:id,revision:command.revision,allowModeComponents:true,
            validateCommit:{guard store.effectiveComponentTargets==components else{throw AutomationFailure(status:409,message:"The component target changed.")}}) { original in
            guard case .stroke(let id,let points,let brush)=try command.brushStroke(document:original,current:current,library:library),id==layerID else {
              throw AutomationFailure(status:422,message:"The stroke must match the selected pixel layer and components.")
            }
            return .modeComponents(.init(layerID:id,components:components,operation:.stroke(points,brush)))
          }
        } else {
          try await executePreparedOperation(document:document,shareID:id,revision:command.revision,allowAuxiliary:true) { original in try command.brushStroke(document:original,current:current,library:library) }
        }
        return .json(state(share,document:document))
      }
      if command.name == "actions.manage" { return .json(try manageActions(command, store: store)) }
      if command.name == "actions.play" {
        guard store.session.actionRecording == nil else { throw AutomationFailure(status:409,message:"Stop action recording before playback.") }
        return try await executeRecordedAction(command, document: document, share: share)
      }
      if command.name == "document.photomerge" { return try await executePhotomerge(command,anchorID:id) }
      if command.name == "document.imageProcessor" {return try await executeImageProcessor(command,anchorID:id)}
      if command.name == "document.cropStraighten" || command.name == "document.cropStraighten.detect" {return try await executeScanCrop(command,document:document,shareID:id)}
      if command.name == "document.contactSheet" {return try await executeContactSheet(command,anchorID:id)}
      if command.name == "document.imageStack" { return try await executeImageStack(command,anchorID:id) }
      if command.name == "document.hdrMerge" { return try await executeHDRMerge(command,anchorID:id) }
      if command.name == RawSettingsCopyAPI.name {
        return .json(try await copyRawSettings(command, document: document, shareID: id))
      }
      if command.name == "raw.inspect" { return .json(try await inspectRaw(command,document:document,shareID:id)) }
      if command.name == CameraRawDetectorAPI.name {
        return .json(try await detectCameraRawMask(command, document: document, shareID: id))
      }
      if CameraRawClipboardAPI.names.contains(command.name) {
        return .json(try await transferRenderedCameraRaw(command, document: document, shareID: id))
      }
      if command.name == RawBatchExportAPI.name { return try await exportRawBatch(command, document: document, shareID: id) }
      if command.name == RawHDRMergeAPI.name || command.name == RawPanoramaAPI.name || command.name == RawPanoramaAPI.hdrName {
        return try await mergeRawPhotos(command, document: document, shareID: id)
      }
      if command.name == RawMarkingAPI.name {
        let edit = try RawMarkingAPI.edit(command, document: store.document)
        if let edit { try store.executeEditorCommand(edit) }
        return .json(state(share, document: document))
      }
      if command.name == RawOrientationAPI.name {
        let request = try RawOrientationAPI.Request(command)
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision) {
          try request.prepare(in: $0)
        }
        return .json(state(share, document: document))
      }
      if command.name == RawSynchronizationAPI.name {
        let request = try RawSynchronizationAPI.Request(command)
        let detector = store.foregroundDetector
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision) {
          try await request.prepare(in: $0, detector: detector)
        }
        return .json(state(share, document: document))
      }
      if command.name == "raw.saveSourceSettings" {
        try await saveRawSourceThroughAPI(command, document: document, shareID: id)
        return .json(state(share, document: document))
      }
      if command.name == CameraRawXMPAPI.name { return .json(try CameraRawXMPAPI.convert(command)) }
      if command.name == CameraRawDepthAPI.name {
        let prepared: CameraRawLensBlurSettings
        if try command.string("mode") == "subject" {
          prepared = try await focusCameraRawSubject(command, document: document, shareID: id)
        } else {
          let worker = Task.detached(priority: .userInitiated) { try CameraRawDepthAPI.prepare(command) }
          prepared = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
        }
        let encoded = try JSONEncoder().encode(prepared)
        return .json(["lensBlur":try JSONSerialization.jsonObject(with: encoded)])
      }
      if command.name == "liquify.faces" { return .json(try await detectLiquifyFaces(command, document: document, shareID: id)) }
      if command.name == "document.autosave" {
        try await document.writeRecoverySnapshot()
        prune()
        guard isRunning, shares.contains(where: { $0.id == id }) else {
          throw AutomationFailure(status: 409, message: "Document sharing ended during autosave.")
        }
        return .json(state(share, document: document))
      }
      if try await handleDocumentSave(command, document: document, shareID: id) {
        return .json(state(share, document: document))
      }
      if command.name == "document.revert" {
        guard documentTransfersEnabled else {
          throw AutomationFailure(
            status: 403, message: "Enable document transfers and Revert in the native API window.")
        }
        guard document.hasRevertSource else {
          throw AutomationFailure(
            status: 409, message: "This document has no saved file to revert to.")
        }
        let expectedToken = token
        let expectedGeneration = documentTransferGeneration
        let decoder = documentDecoder
        try await document.revertDocument(
          reader: { url in
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= DocumentIO.maximumUploadBytes else {
              throw AutomationFailure(
                status: 413, message: "Saved file exceeds the API input limit.")
            }
            return try decoder(
              Data(contentsOf: url), DocumentIO.isNativeFile(url),
              url.deletingPathExtension().lastPathComponent)
          },
          validate: { model in
            self.prune()
            guard self.isRunning, self.token == expectedToken, self.documentTransfersEnabled,
              self.documentTransferGeneration == expectedGeneration,
              self.shares.contains(where: { $0.id == id }), command.revision == self.revision(store)
            else {
              throw AutomationFailure(
                status: 409, message: "Revert was cancelled or sharing changed.")
            }
            try Self.checkLimits(model)
          })
        return .json(state(share, document: document))
      }
      if try command.applyViewCommand(to: store) {
        return .json(state(share, document: document))
      }
      if TextFindAPI.commands.contains(command.name) {return try await executeTextFind(command,document:document,share:share)}
      if CanvasEdgesAPI.commands.contains(command.name) {
        let operation=try command.canvasEdgeOperation()
        guard store.isCompositeColorTarget,!store.editingMask,!store.smartFilterMaskEditing else{throw AutomationFailure(status:422,message:"Choose the composite document target for canvas edges.")}
        let background=try command.clipboardBackground(default:store.backgroundColor),prepare=store.canvasEdgePreparation
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision,allowPathTarget:true){try prepare($0,operation,background)}
        return .json(state(share,document:document))
      }
      if command.name == UpscaleAPI.name {return try await upscaleDocument(command,document:document,share:share)}
      if command.name == DocumentDuplicateAPI.name { return try await duplicateDocument(command,document:document,share:share) }
      if command.name == FlattenImageAPI.name {
        guard store.isCompositeColorTarget, !store.editingMask, !store.smartFilterMaskEditing else {throw AutomationFailure(status:422,message:"Choose the composite document target for Flatten Image.")}
        let discard = try command.pathFlag("discardHiddenLayers",false)
        guard discard || FlattenImageEdit.hiddenLayerIDs(in:store.document).isEmpty else {throw AutomationFailure(status:422,message:"Hidden layers require discardHiddenLayers:true.")}
        let prepare = store.flattenPreparation()
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision,allowPathTarget:true) {source in try prepare(source)}
        store.selectedLayerIDs = Set(store.document.activeLayerID.map{[$0]} ?? [])
        return .json(state(share,document:document))
      }
      if command.name == "adjustment.create", store.document.layers.count >= LayerLimits.maximumLayers {
        throw AutomationFailure(status:413,message:"Adding an adjustment would exceed API layer capacity.")
      }
      if command.name == "layer.new" || command.name == "layer.duplicate" {
        guard store.document.layers.count < LayerLimits.maximumLayers else {
          throw AutomationFailure(status: 413, message: "Adding a layer would exceed API layer capacity.")
        }
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { original in
          guard let native = try command.nativeCommand(document: original) else {
            throw AutomationFailure(status: 422, message: "Unsupported layer creation command.")
          }
          return native
        }
        return .json(state(share, document: document))
      }
      if RegionRetouchAPI.commands.contains(command.name) {
        if command.parameters["patternID"] != nil, store.patterns.busy {
          throw AutomationFailure(status:409,message:"Wait for the pattern library operation to finish.")
        }
        let options = try command.regionRetouchOptions(patterns: store.patchPatterns)
        let patternPrepare = store.patternPatchPreparation
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision) { original in
          if let pattern = options.pattern {
            return .regionRetouch(try patternPrepare(options.request,pattern,original,options.id))
          }
          return .regionRetouch(try RegionRetouchPreparation.prepare(options.request,document:original,layerID:options.id))
        }
        return .json(state(share,document:document))
      }
      if GeometryAPI.preparedCommands.contains(command.name) {
        let fit = command.name == "document.fitImage"
        let rotate = command.name == "document.rotateArbitrary"
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision,
          allowFitImage: fit, allowAuxiliary: fit || rotate) { original in try command.geometryCommand(in: original) }
        return .json(state(share, document: document))
      }
      if command.name == "document.crop" {
        let request = try command.cropOptions(),prepare=document.store.cropPreparation
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision) { original in .cropDocument(try prepare(request,original)) }
        return .json(state(share,document:document))
      }
      if command.name == "vanishingPoint.export" { return try await exportVanishingScene(command,document:document,shareID:id) }
      if command.name == "vanishingPoint.sampleColor" { return try await sampleVanishingColor(command,document:document,shareID:id) }
      if command.name == "filter.vanishingPoint" {
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision) { original in
          let (layerID,program)=try command.vanishingOptions(in:original)
          return .vanishingPoint(try VanishingEdit.prepare(original,layerID:layerID,program:program,sample:Renderer.composite(original)))
        }
        return .json(state(share,document:document))
      }
      if command.name == "layer.warp" {
        let (layerID,settings) = try command.warpOptions()
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision) { original in .warp(try SmartObjectIO.prepareWarp(original,layerID:layerID,warp:settings)) }
        return .json(state(share,document:document))
      }
      if command.name == "photo.autoAlign" {
        let (ids,settings) = try command.photoAlignOptions()
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision) { original in
          .photoAlign(try PhotoAlign.prepare(original,layerIDs:ids,settings:settings))
        }
        return .json(state(share,document:document))
      }
      if command.name == "photo.autoBlend" {
        let (ids,settings) = try command.photoBlendOptions()
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision) { original in
          .photoBlend(try PhotoBlend.prepare(original,layerIDs:ids,settings:settings))
        }
        return .json(state(share,document:document))
      }
      if command.name == "contentAware.scale" {
        let options = try command.contentAwareScaleOptions()
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision) { original in .contentAwareScale(try ContentAwareScaleEdit.prepare(original,layerID:options.id,request:options.request)) }
        return .json(state(share,document:document))
      }
      if command.name == "contentAware.fill" {
        let options = try command.contentAwareOptions()
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision) { original in .contentAwareFill(try options.edit(original)) }
        return .json(state(share,document:document))
      }
      if [GenerativeFillAPI.run, GenerativeFillAPI.expand, GenerativeFillAPI.background, GenerativeFillAPI.image,
        GenerativeFillAPI.promptEdit].contains(command.name) {
        let options = try command.generativeFillOptions()
        let expand = command.name == GenerativeFillAPI.expand ? try command.cropFrame() : nil
        let background = command.name == GenerativeFillAPI.background
        let image = command.name == GenerativeFillAPI.image
        let instructions = command.name == GenerativeFillAPI.promptEdit
        let prompted = background || image || instructions || options.target != nil || !options.prompt.isEmpty
        let activeVariations = store.activeLayer.flatMap(GenerativeFillVariations.read)
        let editSource = instructions && options.target == nil ? store.promptEditTarget?.id : nil
        let imageReference = image ? try command.imageReferenceOptions(appending: options.target != nil) : nil
        let fillReference = command.name == GenerativeFillAPI.run
          ? try command.fillReferenceOptions(appending: options.target != nil, prompt: options.prompt) : nil
        let referenceBatch = command.name == GenerativeFillAPI.run && options.target != nil && activeVariations?.isReferenceFill == true
        let usesReferenceFill = fillReference != nil || referenceBatch
        if referenceBatch, !options.prompt.isEmpty {
          throw AutomationFailure(status: 400, message: "The selected layer uses a saved reference image.")
        }
        if imageReference != nil || fillReference != nil, !documentTransfersEnabled {
          throw AutomationFailure(status: 403, message: "Allow document transfers before supplying a reference image.")
        }
        let guideUse = imageReference?.use ?? (options.target == nil ? nil : activeVariations?.guideUse)
        let guideBookmark = guideUse.flatMap(GenerativeFillModelPreference.guideBookmark)
        if let guideUse, guideBookmark == nil {
          throw AutomationFailure(status: 422, message: "Configure the \(guideUse.title) reference model in Generate Image.")
        }
        let eligible: Bool
        if let expand {
          _ = try GenerativeExpand.protectedCanvas(for: expand, in: store.document)
          eligible = LocalGenerativeFill.supported && store.canBeginCrop && store.generativeFillDraft == nil
        } else if background {
          let subject = try command.parameters["foregroundLayerID"].map { _ in try command.actionUUID("foregroundLayerID") }
          eligible = store.canBeginLocalBackground && !store.editingMask && (subject == nil || subject == store.document.activeLayerID)
        } else if image {
          if let target = options.target {
            eligible = store.canBeginGenerativeFillBatch(target) && activeVariations?.isGeneratedImage == true
          } else {
            eligible = store.canBeginLocalImage
          }
        } else if instructions {
          let requested = try command.parameters["sourceLayerID"].map { _ in try command.actionUUID("sourceLayerID") }
          if let target = options.target {
            guard requested == nil else {
              throw AutomationFailure(status: 400, message: "Use sourceLayerID for a new edit or targetLayerID to append variations.")
            }
            eligible = store.canBeginGenerativeFillBatch(target) && activeVariations?.isPromptEdit == true
          } else {
            eligible = editSource != nil && (requested == nil || requested == editSource)
          }
        } else {
          eligible = options.target.map { store.canBeginGenerativeFillBatch($0) && activeVariations?.isPromptEdit != true }
            ?? store.canBeginGenerativeFill
        }
        let configured = usesReferenceFill ? GenerativeFillModelPreference.referenceFillURL()
          : GenerativeFillModelPreference.url(prompted: prompted, instructions: instructions)
        guard eligible, let model = configured else {
          let message = usesReferenceFill ? "Select part of a still RGB image and configure the local reference model."
            : background ? "Select the masked subject’s layer content and configure the local prompt model."
            : image ? "Finish any active edit and configure the local prompt model for Generate Image. Select a Generate Image layer to append variations."
            : instructions ? "Choose the local editing model and select a whole image or an unlocked Prompt Edit layer."
            : expand != nil ? "Choose a local model in Generative Expand and finish any active edit."
            : options.target == nil ? "Select part of a still RGB image and choose a local model in Generative Fill."
            : "Select an unlocked Generative Fill layer with saved context and configure the local prompt model."
          throw AutomationFailure(status: 422, message: message)
        }
        let bookmarkKey = usesReferenceFill ? GenerativeFillModelPreference.referenceFillKey
          : instructions ? GenerativeFillModelPreference.instructionKey : GenerativeFillModelPreference.promptKey
        let bookmark = (prompted || usesReferenceFill) ? UserDefaults.standard.data(forKey: bookmarkKey) : nil
        let operation = UUID()
        store.generativeFillOperationID = operation
        defer { if store.generativeFillOperationID == operation { store.generativeFillOperationID = nil } }
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision,
          allowLinkedSmartObject: options.target != nil) { original in
          if let expand {
            return try GenerativeExpand.prepare(expand, in: original, model: model, bookmark: bookmark, prompt: options.prompt,
              seed: options.seed ?? UInt32.random(in: .min ... .max), count: options.count)
          }
          if background {
            return try LocalGeneratedBackground.prepare(original, model: model, bookmark: bookmark, prompt: options.prompt,
              seed: options.seed ?? UInt32.random(in: .min ... .max), count: options.count)
          }
          if referenceBatch, let target = options.target {
            return try await GenerativeFillVariations.appendReference(to: target, in: original, model: model,
              bookmark: bookmark, seed: options.seed, count: options.count, referenceVariationID: options.reference)
          }
          if let fillReference {
            guard let bytes = Data(base64Encoded: fillReference.base64), !bytes.isEmpty,
              bytes.count <= ImageGenerationReference.maximumBytes else {
              throw AutomationFailure(status: 400, message: "Invalid reference image dataBase64.")
            }
            let reference: ImageGenerationReference
            do { reference = try ImageGenerationReference.prepare(bytes) }
            catch is CancellationError { throw CancellationError() }
            catch { throw AutomationFailure(status: 400, message: error.localizedDescription) }
            return try await LocalReferenceFill.prepare(original, image: reference, options: fillReference.options,
              model: model, bookmark: bookmark, seed: options.seed ?? UInt32.random(in: .min ... .max), count: options.count)
          }
          if let target = options.target {
            return try GenerativeFillVariations.append(to: target, in: original, model: model, bookmark: bookmark,
              prompt: options.prompt.isEmpty ? nil : options.prompt, seed: options.seed, count: options.count,
              referenceVariationID: options.reference, guideBookmark: guideBookmark)
          }
          if image {
            let guide: LocalGenerationGuide? = try imageReference.map { reference in
              guard let bytes = Data(base64Encoded: reference.base64), !bytes.isEmpty,
                bytes.count <= ImageGenerationReference.maximumBytes else {
                throw AutomationFailure(status: 400, message: "Invalid reference image dataBase64.")
              }
              do {
                let source = try ImageGenerationReference.prepare(bytes)
                return try LocalGeneratedImage.makeGuide(source, use: reference.use, in: original)
              } catch is CancellationError {
                throw CancellationError()
              } catch {
                throw AutomationFailure(status: 400, message: error.localizedDescription)
              }
            }
            return try LocalGeneratedImage.prepare(original, model: model, bookmark: bookmark, prompt: options.prompt,
              seed: options.seed ?? UInt32.random(in: .min ... .max), count: options.count,
              guide: guide, guideBookmark: guideBookmark)
          }
          if let editSource {
            return try LocalPromptEdit.prepare(original, targetID: editSource, model: model, bookmark: bookmark,
              prompt: options.prompt, seed: options.seed ?? UInt32.random(in: .min ... .max), count: options.count)
          }
          return try GenerativeFillVariations.prepare(original, model: model, bookmark: bookmark, prompt: options.prompt,
            seed: options.seed ?? UInt32.random(in: .min ... .max), count: options.count)
        }
        if background || image || instructions || usesReferenceFill { store.selectedLayerIDs = Set(store.document.activeLayerID.map { [$0] } ?? []) }
        store.generativeFillOperationID = nil
        return .json(state(share, document: document))
      }
      if command.name == ProcessChannelDeletionAPI.name { return try await deleteProcessChannels(command, document: document, share: share) }
      if command.name == SpotChannelMergeAPI.name { return try await mergeSpotChannel(command, document: document, share: share) }
      if command.name == ChannelDuplicateAPI.name { return try await duplicateChannel(command, document: document, share: share) }
      if command.name == ChannelMergeAPI.name { return try await mergeChannels(command,document:document,share:share) }
      if command.name == ChannelSeparationAPI.name {return try await splitChannels(command,document:document,share:share)}
      if command.name == "channel.edit" {
        if try command.pathFlag("newDocument",false) {return try await newSelectionDocument(command,document:document,share:share)}
        try await executeSelectionChannel(command,document:document,share:share)
        return .json(state(share,document:document))
      }
      if ChannelArithmeticAPI.commands.contains(command.name) {return try await executeChannelArithmetic(command,document:document,share:share)}
      if command.name == HarmonizeAPI.apply {
        let variation = try HarmonizeAPI.choice(command)
        let requested = try command.parameters["foregroundLayerID"].map { _ in try command.actionUUID("foregroundLayerID") }
        guard let subject = store.harmonizeTarget, requested == nil || requested == subject else {
          throw AutomationFailure(status: 422, message: "Select a pixel subject above a visible background.")
        }
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision, allowAuxiliary: true) { original in
          try Harmonize.apply(in: original, foregroundID: subject, variation: variation)
        }
        store.finishBackgroundReplacement()
        return .json(state(share, document: document))
      }
      if command.name == HarmonizeAPI.variation {
        let variation = try HarmonizeAPI.choice(command)
        let group = try command.actionUUID("groupID")
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { original in
          try Harmonize.select(variation, in: original, groupID: group)
        }
        return .json(state(share, document: document))
      }
      if command.name == BackgroundReplacementAPI.name {
        let options = try command.replacementBackgroundColor()
        if options.layer == nil {
          guard let subject = store.backgroundReplacementSubject, options.foreground == nil || options.foreground == subject else {
            throw AutomationFailure(status: 422, message: "Select the masked foreground layer to add a background.")
          }
        }
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision,
          allowAuxiliary: options.layer == nil) { original in
          if let layer = options.layer {
            guard BackgroundReplacementAPI.colorLayer(in: original, id: layer) != nil else {
              throw AutomationFailure(status: 422, message: "Select an unlocked Solid Color layer.")
            }
            return .replaceContent(layer, .fill(options.color))
          }
          return try BackgroundReplacement.color(options.color, in: original, foregroundID: options.foreground)
        }
        if options.layer == nil { store.finishBackgroundReplacement() }
        return .json(state(share, document: document))
      }
      if BackgroundLayerAPI.commands.contains(command.name) {
        let color=store.backgroundColor
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision){original in try command.backgroundCommand(in:original,defaultColor:color)}
        return .json(state(share,document:document))
      }
      if PixelPaintAPI.commands.contains(command.name){
        if command.parameters["patternID"] != nil,store.patterns.busy{throw AutomationFailure(status:409,message:"Wait for the pattern library to finish loading.")}
        let request=try command.pixelPaintRequest(patterns:store.pixelFillPatterns),prepare=store.pixelPaintPreparation
        try store.validateQuickMaskVisibility(.pixelPaint(request))
        guard store.nativePixelPaintTarget==request.target,store.canUsePixelPaint else{throw AutomationFailure(status:422,message:"Choose the matching native raster, pixel-mask or channel target.")}
        let auxiliary:Bool;if case .channel=request.target{auxiliary=true}else{auxiliary=false}
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision,allowPixelPaint:true,allowAuxiliary:auxiliary,validateCommit:{guard store.nativePixelPaintTarget==request.target else{throw AutomationFailure(status:409,message:"The paint target changed.")}}){source in try prepare(source,request)}
        if request.kind == .stroke{store.lastPixelStroke=request.settings}else{store.lastPixelFill=request.settings;if let pattern=request.pattern{store.lastPixelFillPatternID=pattern.id;store.lastPixelFillContents="Pattern"}}
        return .json(state(share,document:document))
      }
      if command.name == LayerSelectionAPI.command {
        try store.applyLayerSelectionAPI(command)
        return .json(state(share,document:document))
      }
      if command.name == LayerFilterAPI.command {
        let baseline = revision(store, includeFilterEvaluation: false), expectedToken = token
        try await store.applyLayerFilterAPI(command) { [self, weak document] in
          prune()
          guard let document, isRunning, token == expectedToken,
            shares.contains(where: { $0.id == id && $0.document === document }),
            revision(store, includeFilterEvaluation: false) == baseline else {
            throw AutomationFailure(status: 409, message: "The layer filter request changed or sharing was revoked.")
          }
        }
        return .json(state(share,document:document))
      }
      if command.name == LayerStackOrderAPI.command {
        let request = try command.layerStackOrderOptions(), prepare = store.layerStackOrderPreparation
        guard store.canArrangeLayerContext else { throw AutomationFailure(status:422,message:"Choose an available whole-layer arrangement context.") }
        guard Set(request.layerIDs).isSubset(of:Set(store.document.layers.map(\.id))) else { throw AutomationFailure(status:404,message:"Layer not found.") }
        let target = store.selectedMaskPaintTarget
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision,allowAuxiliary:true,
          validateCommit:{ guard !store.editingComponent,store.selectedMaskPaintTarget == target else { throw AutomationFailure(status:409,message:"The layer arrangement target changed.") } }) { source in try await prepare(source,request) }
        return .json(state(share,document:document))
      }
      if command.name == LayerLinksAPI.linkCommand {
        let ids=try command.linkLayerIDs();guard Set(ids).isSubset(of:Set(store.document.layers.map(\.id))) else{throw AutomationFailure(status:404,message:"Layer not found.")}
        if try command.string("operation")=="select"{guard store.canChangeLayerLinks else{throw AutomationFailure(status:409,message:"Finish the current native edit.")};try store.selectLinkedLayers(ids)}
        else{let native=try command.layerLinkCommand();try await executePreparedOperation(document:document,shareID:id,revision:command.revision){_ in .layerLinks(native)}}
        return .json(state(share,document:document))
      }
      if command.name == LayerLinksAPI.moveCommand {
        let request=try command.wholeLayerMoveOptions(),prepare=store.wholeLayerMovePreparation,before=Set(store.document.layers.map(\.id)),moved=LayerLinks.expanded(in:store.document,layerIDs:Set(request.layerIDs))
        guard Set(request.layerIDs).isSubset(of:before) else{throw AutomationFailure(status:404,message:"Layer not found.")}
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision){source in try prepare(source,request)}
        let added=Set(store.document.layers.map(\.id)).subtracting(before);if request.copy == true{store.selectMovedCopies(from:before)}
        var result=state(share,document:document);result["createdLayerIDs"]=store.document.layers.filter{added.contains($0.id)}.map{$0.id.uuidString};result["movedLayerIDs"]=store.document.layers.filter{(request.copy == true ? added:moved).contains($0.id)}.map{$0.id.uuidString};return .json(result)
      }
      if command.name == LayerCollectionTransformAPI.name {
        let request=try command.layerCollectionTransformOptions(),prepare=store.layerCollectionTransformPreparation
        guard LayerCollectionTransform.available(store.document,layerIDs:request.layerIDs),request.projection==nil || ProjectiveLayerTransform.available(store.document,layerIDs:request.layerIDs) else{throw AutomationFailure(status:422,message:"Choose unlocked whole layer subtrees without a selection and a supported affine/projective target context.")}
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision){source in try prepare(source,request)}
        return .json(state(share,document:document))
      }
      if command.name == ChannelTransformAPI.name {
        let request=try command.channelTransformOptions(defaultBackground:store.channelTransformBackgroundValue),prepare=store.channelTransformPreparation
        guard store.canBeginChannelTransform,store.editingChannel==request.target else{throw AutomationFailure(status:422,message:"Select the requested auxiliary channel through channel.view before transforming it.")}
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision,allowAuxiliary:true,validateCommit:{guard store.editingChannel==request.target,store.isCompositeColorTarget,!store.editingMask else{throw AutomationFailure(status:409,message:"The channel target changed.")}}){source in try prepare(source,request)}
        return .json(state(share,document:document))
      }
      if command.name == PixelMaskTransformAPI.name {
        let request=try command.pixelMaskTransformOptions(),prepare=store.pixelMaskTransformPreparation
        guard store.canBeginPixelMaskTransform,store.maskEditingLayerID==request.layerID else{throw AutomationFailure(status:422,message:"Select the requested unlocked unlinked whole pixel mask with no pixel selection.")}
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision,allowPixelMaskTransform:true){source in try prepare(source,request)}
        return .json(state(share,document:document))
      }
      if command.name == SelectedPixelMoveAPI.name {
        var options=try command.selectedPixelMoveOptions()
        if options.backgroundColor==nil,store.document.layers.first(where:{$0.id==options.layerID})?.isBackground == true{options.backgroundColor=store.backgroundColor}
        let request=options,prepare=store.selectedPixelMovePreparation
        guard SelectedPixelTransform.available(store.document,layerID:request.layerID) else{throw AutomationFailure(status:422,message:"Choose an editable RGB raster/Background layer and a pixel selection.")}
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision){source in try prepare(source,request)}
        return .json(state(share,document:document))
      }
      if command.name == SelectedPixelTransformAPI.name {
        var options=try command.selectedPixelTransformOptions()
        if options.backgroundColor==nil,store.document.layers.first(where:{$0.id==options.layerID})?.isBackground == true {options.backgroundColor=store.backgroundColor}
        let request=options,prepare=store.selectedPixelTransformPreparation
        guard SelectedPixelTransform.available(store.document,layerID:request.layerID) else{throw AutomationFailure(status:422,message:"Choose an editable RGB raster or Background layer and a pixel selection.")}
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision){original in try prepare(original,request)}
        return .json(state(share,document:document))
      }
      if command.name == "selection.transform" {
        let (matrix,interpolation)=try command.selectionTransformOptions(),prepare=store.selectionTransformPreparation
        guard store.document.selection != nil else {throw AutomationFailure(status:422,message:"Make a pixel selection first.")}
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision,allowSelection:true) {original in try prepare(original,matrix,interpolation)}
        return .json(state(share,document:document))
      }
      if command.name == "selection.modify" {
        let request=try command.selectionModification(),preparation=store.selectionModificationPreparation
        guard store.document.selection != nil else {throw AutomationFailure(status:422,message:"Make a pixel selection first.")}
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision,allowSelection:true) {original in try preparation(original,request)}
        return .json(state(share,document:document))
      }
      if command.name == "selection.reselect" {
        guard store.canReselect,let recall=store.selectionRecall else {throw AutomationFailure(status:422,message:"No deselected selection is available.")}
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision,allowSelection:true) {original in try recall.command(in:original)}
        return .json(state(share,document:document))
      }
      if command.name == "selection.magnetic.configure" {
        let settings=try command.magneticOptions(base:store.nativeMagneticSettings)
        store.magneticSettings=settings;store.selectionAntiAlias=settings.antiAlias;store.selectionFeather=settings.feather
        return .json(state(share,document:document))
      }
      if command.name == "selection.magneticLasso" {
        let settings=try command.magneticOptions(),events=try command.magneticEvents(),mode=try command.selectionMode(.replace),straight=try command.adjustmentBrushFlag("straightClose",false),preparation=store.magneticPreparation
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision) {original in try preparation(original).command(events:events,settings:settings,mode:mode,straight:straight)}
        return .json(state(share,document:document))
      }
      if command.name == "selection.colorRange" {
        let settings=try command.colorRangeOptions(),preparation=store.colorRangePreparation
        try await executePreparedOperation(document:document,shareID:id,revision:command.revision) {original in try preparation(original).command(settings)}
        store.colorRangeSettings=settings
        return .json(state(share,document:document))
      }
      if command.name == "selection.refine" || command.name == "selection.focus" { return try await refineSelection(command,document:document,share:share) }
      if command.name=="smartObject.linked.package" {return try await packageLinkedArtwork(command,document:document,shareID:id)}
      if LinkedArtworkAPI.commands.contains(command.name) {
        try await executeLinkedArtwork(command,document:document,shareID:id)
      } else if command.name == "raw.develop" {
        let detector = store.foregroundDetector
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { original in
          if command.parameters["automaticMask"] != nil {
            return try await command.rawAutomaticMaskCommand(original, detector: detector)
          }
          return try command.rawCommand(original)
        }
      } else if command.name.hasPrefix("smartObject.") || ["layer.rasterize", "layer.transform"].contains(command.name) {
        try await executeSmartObject(command, document: document, shareID: id)
      } else if command.name == "selection.subject" || command.name == "layer.removeBackground" {
        let options = try command.foregroundOptions(document: store.document)
        let detector = store.foregroundDetector
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision) { original in
          try await ForegroundSelection.command(document: original, layerID: options.layerID,
            removeBackground: options.removeBackground, sampleAllLayers: options.all,
            mode: options.mode, detector: detector)
        }
      } else if command.name == FilterRecallAPI.name {
        guard store.canRepeatFilter else { throw AutomationFailure(status: 422, message: "No previous filter is available for this editing target.") }
        let request = try store.filterRepeatRequest(), prepare = store.repeatFilterPreparation
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision,
          allowAuxiliary: request.draft.channelTarget != nil || request.draft.maskTarget != nil,
          allowModeComponents: !request.draft.modeComponents.isEmpty,
          validateCommit: {
            guard store.filterRepeatTarget == request.target else {
              throw AutomationFailure(status: 409, message: "The filter editing target changed.")
            }
          }) { original in try prepare(original, request) }
      } else if command.name == MaskManagementAPI.featherCommand {
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision,
          allowAuxiliary: true) { try command.layerMaskFeatherCommand(in: $0) }
      } else if command.name == MaskManagementAPI.command {
        let request = try command.maskManagementRequest(in: store.document)
        try await executePreparedOperation(document: document, shareID: id, revision: command.revision,
          allowAuxiliary: true) { try request.command(in: $0) }
        store.finishMaskManagement(request)
      } else if command.name == GradientFillAPI.command {
        guard !store.editingComponent else {
          throw AutomationFailure(status: 422, message: "Leave component editing before changing a Gradient Fill.")
        }
        try store.executeEditorCommand(command.gradientFillCommand(store.document))
      } else if let native = try command.nativeCommand(document: store.document, lookup: resolveColorLookup(command)) {
        if command.name == "layer.merge" || command.name == "filter.apply" || command.name == BlurGalleryOutputAPI.name || command.name.hasPrefix("adjustment.") || command.name.hasPrefix("smartFilter.") {
          try await executeMerge(
            native, document: document, shareID: id, revision: command.revision)
        } else {
          try store.executeEditorCommand(native)
        }
      } else {
        let expectedToken = token
        try await store.navigateHistory(
          redo: command.name == "history.redo", authorizationID: id, validate: Self.checkLimits,
          validateCommit: {
            self.prune()
            guard self.isRunning, self.token == expectedToken,
              self.shares.contains(where: { $0.id == id }), command.revision == self.revision(store)
            else {
              throw AutomationFailure(
                status: 409, message: "History sharing was revoked or changed.")
            }
          })
      }
      return .json(state(share, document: document))
    } catch is CancellationError {
      return .failure(.init(status: 409, message: "Operation cancelled; no changes were applied."))
    } catch let failure as HistoryNavigationConflict {
      return .failure(.init(status: 409, message: failure.localizedDescription))
    } catch let failure as RecoverySourceConflict {
      return .failure(.init(status: 409, message: failure.localizedDescription))
    } catch let failure as DocumentSaveConflict {
      return .failure(.init(status: 409, message: failure.localizedDescription))
    } catch let failure as DocumentPersistenceConflict {
      return .failure(.init(status: 409, message: failure.localizedDescription))
    } catch let failure as AdobeAPIError {
      return request.path.hasPrefix("/v2/")
        ? failure.response
        : .failure(.init(status: failure.status, message: failure.message))
    } catch let review as ColorPolicyReviewNeeded { return ColorPolicyAPI.reviewResponse(review.assessment) } catch let failure as AutomationFailure { return .failure(failure) } catch {
      return .failure(.init(status: 422, message: error.localizedDescription))
    }
  }
  nonisolated static func png(
    _ document: CraftDocument, onionSkin: Bool = false, proof: ProofSettings? = nil,
    channelView: RGBChannelView = RGBChannelView(), auxiliary: ChannelPlaneTarget? = nil,
    overlay: Bool = false, modeVisibility: Set<Int>? = nil, inkVisibility: Set<InkChannelTarget>? = nil,
    auxiliaryView: AuxiliaryChannelView? = nil, viewport: RasterPreviewRequest? = nil
  ) throws -> Data {
    try Task.checkCancellation()
    if let viewport {
      guard !onionSkin, modeVisibility == nil, inkVisibility == nil, auxiliary == nil else {
        throw AutomationFailure(status: 422, message: "A viewport requires a supported RGB preview view.")
      }
      if viewport.region.width > RasterViewportPreview.maximumSourcePixels / viewport.region.height {
        let activeProof = proof?.active == true ? proof : nil
        guard auxiliaryView?.needsPresentation != true,
              let samples = try RasterViewportPreview.uniformShadowOverview(document, request: viewport,
                channels: channelView, proof: activeProof) else {
          throw AutomationFailure(status: 413, message: "The viewport exceeds 16,777,216 source pixels.")
        }
        if activeProof != nil { return try png(RasterIO.displayImage(samples)) }
        return try png(reducedPreview: samples, document: document, request: viewport,
          channels: channelView, auxiliaryView: auxiliaryView)
      }
      let regional = try RasterViewportPreview(document, request: viewport)
      if let proof, proof.active {
        return try png(RasterIO.displayImage(regional.imageSamples(viewport, proof: proof)))
      }
      return try png(reducedPreview: regional.imageSamples(viewport, channels: channelView), document: document,
        request: viewport, channels: channelView, auxiliaryView: auxiliaryView)
    }
    let large = document.width * document.height > Surface.maximumDensePixels
    if large && onionSkin {
      throw AutomationFailure(status: 413, message: "Large-document onion-skin presentation is not yet tiled. Ordinary and proof previews are bounded to2048 pixels per side.")
    }
    let request = try large ? RasterPreviewRequest.overview(width: document.width, height: document.height) : nil
    if let request, !onionSkin, modeVisibility == nil, inkVisibility == nil, auxiliary == nil {
      let repeating = try PatternCanvasPreview(document)
      let paged = try repeating == nil ? RasterViewportPreview.pagedPatternPreview(document, request: request) : nil
      let activeProof = proof?.active == true ? proof : nil
      if let samples = try repeating?.imageSamples(request, channels: channelView, proof: activeProof)
        ?? paged?.imageSamples(request, channels: channelView, proof: activeProof) {
        if activeProof != nil { return try png(RasterIO.displayImage(samples)) }
        return try png(reducedPreview: samples, document: document, request: request,
          channels: channelView, auxiliaryView: auxiliaryView)
      }
    }
    let composite = try onionSkin ? OnionSkinRenderer.render(document) : Renderer.composite(document)
    try Task.checkCancellation()
    let source = try document.inkMode != nil ? InkChannelPresentation.surface(document, visible: inkVisibility) : modeVisibility.map { try ModeChannelPresentation.surface(document, visible: $0) } ?? channelView.applying(to: composite)
    let preview = try auxiliary == nil && auxiliaryView?.needsPresentation != true ? request.map { try $0.reducing(source) } ?? source : source
    let image =
      try proof?.active == true ? SoftProof.image(document, composite: composite, settings: proof!,request:request) : auxiliaryView?.needsPresentation == true ? AuxiliaryChannelPresentation.image(source,document:document,view:auxiliaryView!,colorManaged:!(inkVisibility != nil || modeVisibility != nil || channelView.visible.count == 1),request:request) : auxiliary != nil ? ChannelPresentation.image(composite,document:document,target:auxiliary,overlay:overlay,request:request) : (inkVisibility != nil || modeVisibility != nil || channelView.visible.count == 1)
      ? RasterIO.displayImage(preview) : ColorManagement.displayImage(preview, in: document)
    return try png(image)
  }

  private nonisolated static func png(reducedPreview samples: Surface, document: CraftDocument,
    request: RasterPreviewRequest, channels: RGBChannelView, auxiliaryView: AuxiliaryChannelView?) throws -> Data {
    if let auxiliaryView, auxiliaryView.needsPresentation {
      return try png(AuxiliaryChannelPresentation.image(samples, document: document, view: auxiliaryView,
        colorManaged: channels.visible.count != 1, request: request, sourceIsReduced: true))
    }
    return try png(channels.visible.count == 1 ? RasterIO.displayImage(samples)
      : ColorManagement.displayImage(samples, in: document))
  }
  nonisolated static func png(_ image: CGImage) throws -> Data {
    try Task.checkCancellation()
    let bytes = NSMutableData()
    guard
      let destination = CGImageDestinationCreateWithData(
        bytes, UTType.png.identifier as CFString, 1, nil)
    else {
      throw AutomationFailure(status: 500, message: "Could not encode preview.")
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
      throw AutomationFailure(status: 500, message: "Could not encode preview.")
    }
    return bytes as Data
  }
  private static var desktopPresentationCapabilities: [String: Any] {
    [
      "dimensionUnits": DimensionUnit.absoluteUnits.map(\.rawValue),
      "documentGeometryUnit": "Pixels",
      "screenModes": ["standard", "withMenuBar", "canvasOnly"],
      "floatingFramesFollowZoom": true,
      "updates": PhotatoUpdates.usesGitHub ? "GitHub release check" : "Mac App Store",
    ]
  }

  static var capabilities: [String: Any] {
    func inventory(_ nodes: [EditorMenuNode], parents: [String] = []) -> [[String: Any]] {
      nodes.filter { $0.title != "-" }.flatMap { node -> [[String: Any]] in
        let path = parents + [node.title]
        return [
          ["path": path, "kind": node.children == nil ? "command" : "menu", "shortcut": node.key]
        ]
          + (node.children.map { inventory($0, parents: path) } ?? [])
      }
    }
    return [
      "toolCursorFeedback": ToolCursorAPI.capabilities,
      "keyboardShortcuts": keyboardShortcutsCapabilities,
      "menuAppearance": menuAppearanceCapabilities,
      "scriptEvents": ScriptEventsAPI.capabilities,
      "eyedropper":ColorSamplingAPI.capabilities,
      "apiVersion": 1, "transport": "loopback HTTP; bearer token; same origin",
      "recoveryPreferences": recoveryPreferencesCapabilities,
      "photoshopFilePreferences": photoshopFilePreferencesCapabilities,
      "cameraRawPreferences": cameraRawPreferencesCapabilities,
      "placementPreferences": placementPreferencesCapabilities,
      "recoveryDiscovery": recoveryDiscoveryCapabilities,
      "recoveryBackups": recoveryBackupsCapabilities,
      "recoverySalvage": recoverySalvageCapabilities,
      "documentClosing": documentClosingCapabilities,
      "documentOpening": documentOpeningCapabilities,
      "desktopPresentation": desktopPresentationCapabilities,
      "recentDocuments": recentDocumentsCapabilities,
      "commands": AutomationCommand.definitions.map {
        [
          "command": $0.name, "parameters": $0.parameters, "description": $0.description,
          "schema": $0.schema,
        ] as [String: Any]
      }, "menuInventory": inventory(PhotoshopMenuCatalog.menus),
      "menuInventoryNotice":
        "Reference inventory only. Only entries in commands are executable through this API.",
      "colorProfiles": ColorProfileAPI.capabilities,
      "timelineWorkspace": TimelineWorkspaceAPI.capabilities,
      "videoRender": VideoRenderAPI.capabilities,
      "layerFiles": LayerFilesAPI.capabilities,
      "imageExport": ImageExportAPI.capabilities,
      "layerComps": LayerCompsAPI.capabilities,
      "variables": VariablesAPI.capabilities,
      "imageSequenceExport": ImageSequenceAPI.capabilities,
      "video": VideoAPI.capabilities,
      "audio": TimelineAudioAPI.capabilities,
      "animation": AnimationAPI.capabilities,
      "colorSettings": ColorSettingsAPI.capabilities,
      "colorPolicies": ColorPolicyAPI.capabilities,
      "proofing": ProofAPI.capabilities,
      "printing": PrintAPI.capabilities,
      "previews": [
        "onion-preview.png": "Committed video playhead with onion-skin presentation, separate from ordinary exports.",
        "proof-preview.png": "Committed composite with committed proof/gamut display settings. Excludes drafts and preserves original exports.",
        "preview.png": "Committed document composite, independent of channel visibility. Above36MP, a bounded overview (maximum2048 pixels per side); working pixels and export dimensions are unchanged.",
        "channel-preview.png":
          "Committed independent component/layer-mask/Filter-Mask/alpha/Quick Mask view, including multiple ordered masks and grayscale when one auxiliary plane is visible alone. Large channel views use bounded2048-side overviews. Ordinary preview.png and exports ignore this view state. Excludes uncommitted drafts; large proof/onion restrictions remain.",
        "layers/{layerID}/mask-gray.png": "Raw editable pixel-mask gray, independent of enablement/density/feather/layer opacity. Large documents return a bounded2048-side document-coordinate overview.",
        "layers/{layerID}/mask-overlay.png": "Raw red half-opacity mask overlay RGBA only; composite over the corresponding image preview. Same geometry, budgets and state checks as mask-gray.png.",
      ],
      "viewportPreview": AutomationViewport.capabilities,
      "channelView": [
        "preview": "Current color-mode composite or component name", "visible": "Nonempty array of component names in the current color mode",
        "componentEditing":
          "True when an individual editing target is selected; independent of preview",
        "persistence": "Per-document view state; no document history entry",
      ],
      "componentEditing": [
        "targets": Array(Set(RGBChannelPreview.allCases.map(\.title) + DocumentColorMode.componentModes.flatMap { [$0.title] + $0.componentNames })).sorted(),
        "depth": "RGB/Gray8/16/32 and CMYK/Lab8/16", "operations": ["Selected RGB8 and native component fill, brush/erase, invert and eight filters"],
        "nativeModeCapabilities": "documentModes",
        "unimplemented": [
          "Other component tools and full clipboard/transform/Action coverage", "Complete multi-component visibility/editing contexts", "Spot channels",
        ],
      ],
      "actionJobs": [
        "blankDocumentCreation": AdobeDocumentCreation.capabilities,
        "colorModeActions": PhotoshopActionProgram.modeCapabilities,
        "photatoNativeInput": ["containers":["native chunked/indexed","binary-plist"],"decoder":"Shared paged native reader","archiveVersions":Array(1...83),"adobeAccepted":false,"limits":"Existing64MiB resource,64layer and128MiB resident document budgets; logical300000-side admission. Operations retain their own processing limits."],
        "photatoAdditionalInput": "Original PhotoCraft v1 .pcraft ZIP (editable subset described in documentOpening.pcraft). Not accepted by Adobe v2. Its nonpaged decoder retains4,194,304 pixels;64MiB resource,64layer and128MiB resident document budgets apply independently.",
        "largeDocuments": ["maximumCanvasDimension": Surface.maxDimension,
          "maximumCanvasPixels": AdobeActionAssets.maximumCanvasPixels,
          "maximumResidentDocumentBytes": AdobeActionAssets.maximumDocumentBytes,
          "residentBudgetScope": "Model heap/index admission; mapped sample residency, temporary codec/scratch buffers and OS memory are separate. This is not a process RSS cap.",
          "maximumLayers": LayerLimits.maximumLayers, "maximumResourceBytes": AdobeActionAssets.maximumResourceBytes,
          "maximumAggregateOutputBytes": AdobeActionAssets.maximumOutputBytes,
          "pagedInputFormats": ["psd", "psb"], "pagedInputDepths": [8,16,32],
          "pagedIndexedPNGExpansion": "PNG palettes with partial opacity or multiple transparent entries can open as editable RGB8 above the unpaged input limit. Other PNG action-resource limits remain in effect.",
          "pagedComponentTIFFInput": "Supported RGB, Grayscale, CMYK and Lab classic TIFF and BigTIFF strips or tiles use the shared paged resource reader above the unpaged input limit. See documentTransfers.pagedComponentTIFF.",
          "maximumUnpagedInputPixels": AdobeActionAssets.maximumUnpagedInputPixels,
          "maximumAnalysisPixels": AdobeActionAssets.maximumAnalysisPixels,
          "maximumArtboardPixels": AdobeActionAssets.maximumArtboardPixels,
          "scope": "Supported RGB Photoshop resources share native paged decoding, actions and output. Blank ImageParameters retain their32,000-side schema. Output PSD has its30,000-side format limit; no PSB media type is invented. Other modes, actions, source/output formats and physical capacity/performance have independent limits; full Photoshop equality remains unqualified."],
        "encodingOptions": DocumentEncodingOptions.capabilities,
        "outputs": ["image/png", "image/jpeg", "image/tiff", "image/vnd.adobe.photoshop"],
        "pngCompression": DocumentEncodingOptions.pngLevels,
        "layerOutputs": ["route": "POST /v2/create-composite", "field": "outputs[].layers", "references": "Exactly one id or name per reference; identifiers match the local document manifest. Names must resolve uniquely.", "cropModes": ["layer_bounds", "document_bounds", "trim_to_transparency"], "singleLayerDefault": "layer_bounds", "documentAndMultipleDefault": "document_bounds", "singleFormats": ["image/png", "image/jpeg", "image/tiff", "image/vnd.adobe.photoshop"], "multipleFormats": ["image/png", "image/jpeg", "image/tiff"], "engine": "Shared native ImageAssetSelection; single group/artboard PSD retains supported editable descendants.", "limits": "Local resource/layer budgets still apply. Temporal layer selection, full rich/group/clip/effect crop geometry, Photoshop pixels and remote service equivalence remain unqualified."],
        "outputICC": ["field": "outputs[].iccProfile", "standardNames": AdobeStandardProfile.names, "customModes": ["rgb", "grayscale", "cmyk"], "customMaximumBytes": ICCProfile.maximumBytes, "engine": "Apple ColorSync", "schema": AdobeOutputProfile.schema, "limitations": "URL resources only; non-RGB output ICC requires PSD/TIFF; other named profiles and proprietary ACE defaults/output equality remain open. Custom 32-bit profiles must be linear. Each output converts independently; PSD retains supported editable layers."],
        "encodingLimitations": "PNG action outputs retain RGB8/16 and flat Indexed8/Bitmap1. TIFF retains RGB/Gray8/16/32, CMYK/Lab8/16 and flat Indexed8/Bitmap1 with supported transparency and profiles. RGB32 PNG output requires PSD or TIFF instead. Photato encodingOptions includes TIFF byte order, channel layout and32-bit LZW/ZIP prediction, distinct from the Adobe output contract. Photato jobs can preserve supported TIFF layers with encodingOptions.tiffLayers=true and rle/zip tiffLayerCompression; Adobe TIFF output defaults remain flattened without new fields. JPEG output accepts the published quality enum and converts to opaque8-bit. Photato encodingOptions additionally selects baseline/optimized/progressive, matte and profile embedding; see documentTransfers.encodingOptions. Execute-actions rejects scan. Pyramids, Duotone/Multichannel and Photoshop JPEG quantization/scan parity remain unimplemented. See documentTransfers.restrictedFormats for exact restricted-mode storage limits. Supported layered TIFF inputs retain editable layers; see documentTransfers.layeredTIFF.",
        "photatoSubmit": "/v1/action-jobs", "photatoStatus": "/v1/action-jobs/{jobId}",
        "adobeProtectionSubmit": "/v2/create-composite",
        "documentManifest": AdobeManifestRequest.capabilities,
        "smartObjectTemplateAppearance": AdobeSmartObjectAppearance.capabilities,
        "smartObjectContentPlacement": SmartObjectContentPlacementAPI.capabilities,
        "adobeArtboardSubmit": "/v2/create-artboard",
        "adobeArtboardScope": "One to25 URL image sources, optional names and horizontal spacing0–32768 (default50); each source composite becomes an editable raster inside a native artboard. PNG/JPEG/TIFF/JSON outputs, hosted or HTTPS PUT. PSD/PSDC, cloud/embedded storage, scan/resizing and exact Adobe manifest/pixel equivalence remain unsupported.",
        "adobeColorEditSubmit": "/v2/edit",
        "adobeRemoveBackgroundSubmit": "/v2/remove-background",
        "adobeProtectionScope": "Existing input layers: operation.type edit with protection and supported dropShadow effects, exact unique name or PSD id. Group edits replace descendant flags. Blank images use the documented blankDocumentCreation subset. Exposure adjustment layers support add/edit with exposureValue, offset and gammaCorrection, using native transfer and all five placement modes. Other layer properties and unimplemented variants remain unsupported.",
        "adobeSubmit": "/v2/execute-actions", "adobeStatus": "/v2/status/{jobId}",
        "blurMoreAction": ["event": "blurMore", "legacyEvent": "$BlrM", "parameters": [String](),
          "targets": ["RGB pixel layer", "editable RGB Smart Object"],
          "editableOutputFormats": ["psd", "psb"]],
        "notice":
          "Optional isolated resource jobs. Requires native enablement each session. Inline actionJSON supports the documented colorModeActions creation-independent conversion/component subset. Legacy RGB8 neutral Fill remains qualified; RGB/Gray8/16/32 and CMYK/Lab8/16 PSD/PSB/TIFF input supports static RGB merges and stamps (mergeLayersNew/$Mrg2 and mergeVisible/$MrgV), with separate numerical, temporal and hierarchy gaps, selectAllLayers, composite RGB selection and PSD preservation. Supported raster filters include Blur More on the active RGB layer. Blur More can be retained as an editable Smart Filter in eligible Photoshop files. Broader exact Adobe output parity remains under qualification. Five classic color adjustments and inline base64 Color Lookup LUT descriptors are supported through actionJSON (51,200-character program limit); /v2/edit supports light, color vibrance/saturation, effects, sharpening and noise reduction with PNG/JPEG output through the native Camera Raw engine. The installed applyImageStackPluginRenderer class descriptor supports eleven statistical modes on an embedded Smart Object; use flattened PNG/TIFF output because editable PSD stack transport is not implemented. Multichannel8/16 PSD/PSB file transport retains ink/alpha planes and spot metadata; ink editing descriptors remain unsupported. The documented flattenImage actionJSON event uses the native flatten compositor; its disclosed context limits apply. Other Adobe operations are unsupported.",
      ],
      "documentTransfers": documentTransferCapabilities,
      "workflowGuide": WorkflowGuideContent.capability,
      "help": PhotatoHelpContent.capabilities,
      "sourceAdjustments":SourceAdjustment.apiCapabilities,
      "classicAdjustments": ClassicAdjustment.apiCapabilities,
      "exposureAdjustments": AdobeExposureEdit.capabilities,
      "modernAdjustments": ModernAdjustment.apiCapabilities,
      "colorLookup": colorLookupCapabilities,
      "filters": RasterFilter.apiCapabilities,
      "vanishingPoint": VanishingSettings.apiCapabilities,
      "brushes":BrushAPI.capabilities,
      "rawDevelopment": RawDevelopment.apiCapabilities,
      "layerStyles": LayerStyle.apiCapabilities,
      "linkedArtwork": LinkedArtworkAPI.capabilities,
      "smartObjects": SmartObject.apiCapabilities,
      "textFind":TextFindAPI.capabilities,
      "text": TextContent.apiTypeCapabilities,
      "pointText":PointTextAPI.capabilities,
      "pathTypeEditing":PathTypeAPI.capabilities,
      "smartFilters": SmartFilterStack.apiCapabilities,
      "selectionRefinement": SelectionRefinement.apiCapabilities,
      "alphaChannels": ChannelAPI.capabilities,
      "contentAwareFill": ContentAwareSettings.apiCapabilities,
      "generativeFill": GenerativeFillAPI.capabilities,
      "openRouter": OpenRouterAutomation.capabilities,
      "backgroundReplacement": BackgroundReplacementAPI.capabilities,
      "harmonize": ["applyCommand": HarmonizeAPI.apply, "selectCommand": HarmonizeAPI.variation,
        "stateSchema": HarmonizeAPI.schema, "processing": "Local colour, tone and contact-shadow matching"],
      "photomerge": PhotomergeSettings.apiCapabilities,
      "movieFramesImport":MovieFramesAPI.capabilities,
      "pdfImport":PDFImportAPI.capabilities,
      "imageProcessor": ImageProcessorAPI.capabilities,
      "cropStraighten": ScanCropAPI.capabilities,
      "contactSheet": ContactSheetSettings.apiCapabilities,
      "imageStack": ImageStackSettings.apiCapabilities,
      "hdrMerge": HDRMergeSettings.apiCapabilities,
      "aiImageLifecycle": AIImageAPI.capabilities,
      "editPlan": EditPlanAPI.capabilities,
      "filterRecall": FilterRecallAPI.capabilities,
      "gradientFills":GradientFillAPI.capabilities,
      "gradientTool":GradientToolAPI.capabilities,
      "shapes":ShapeAPI.capabilities,
      "inkModes": InkModeAPI.capabilities,
      "inkChannels": InkChannelAPI.capabilities,
      "restrictedModes": RestrictedModeAPI.capabilities,
      "documentModes": DocumentModeAPI.capabilities,
      "classicTone":ClassicToneAPI.capabilities,
      "histogram": HistogramAPI.capabilities,
      "customKernelPreset":CustomKernelPresetAPI.capabilities,
      "lensDefaults":LensDefaultsAPI.capabilities,
      "galleryTexture":GalleryTextureAPI.capabilities,
      "proceduralRender":ProceduralAPI.capabilities,
      "paths":PathAPI.capabilities,
      "pathTransform":PathTransformAPI.capabilities,
      "crossLayerPaths":PathGroupsAPI.capabilities,
      "pathComponentLayout": PathComponentLayoutAPI.capabilities,
      "pathComponentOperations": PathComponentOperationsAPI.capabilities,
      "frames": FrameDefinition.apiCapabilities,
      "fileInfo": FileInfoAPI.capabilities,
      "guides": GuideAPI.capabilities,
      "artboards": Artboard.apiCapabilities,
      "warp": WarpDefinition.apiCapabilities,
      "photoAlign": PhotoAlignSettings.apiCapabilities,
      "photoBlend": PhotoBlendSettings.apiCapabilities,
      "sky":SkyAPI.capabilities,
      "peopleSelection":PeopleAPI.capabilities,
      "objectFinder":ObjectFinderAPI.capabilities,
      "maskAllObjects":MaskAllObjectsAPI.capabilities,
      "channelArithmetic":ChannelArithmeticAPI.capabilities,
      "selectionTransform":SelectionTransformAPI.capabilities,
      "pixelPaint":PixelPaintAPI.capabilities,
      "styleLibrary":StyleLibraryAPI.capabilities,
      "patternLibrary":PatternLibraryAPI.capabilities,
      "canvasEdges":CanvasEdgesAPI.capabilities,
      "documentDuplicate":DocumentDuplicateAPI.capabilities,
      "upscale":UpscaleAPI.capabilities,
      "flattenImage":FlattenImageAPI.capabilities,
      "layerMerge":LayerMergeAPI.capabilities,
      "emptyLayerDeletion":EmptyLayerDeletionAPI.capabilities,
      "commandDeltas":CommandDeltaAPI.capabilities,
      "layerLinks":LayerLinksAPI.capabilities,
      "layerSelection":LayerSelectionAPI.capabilities,
      "layerFilter":LayerFilterAPI.capabilities,
      "layerStackOrder":LayerStackOrderAPI.capabilities,
      "layerCollectionTransform":LayerCollectionTransformAPI.capabilities,
      "channelTransform":ChannelTransformAPI.capabilities,
      "pixelMaskTransform":PixelMaskTransformAPI.capabilities,
      "maskManagement":MaskManagementAPI.capabilities,
      "selectedPixelMove":SelectedPixelMoveAPI.capabilities,
      "selectedPixelTransform":SelectedPixelTransformAPI.capabilities,
      "backgroundLayer":BackgroundLayerAPI.capabilities,
      "selectionModify":SelectionModifyAPI.capabilities,
      "selectionDisplay":SelectionAntsAPI.capabilities,
      "workspacePanels":WorkspacePanelsAPI.capabilities,
      "transformReference":TransformReferenceAPI.capabilities,
      "magneticLasso":MagneticLassoAPI.capabilities,
      "colorRange":ColorRangeAPI.capabilities,
      "magicWand":MagicWandAPI.capabilities,
      "paintBucket":PaintBucketAPI.capabilities,
      "focusArea":FocusAreaAPI.capabilities,
      "selectionTools":SelectionToolAPI.capabilities,
      "adjustmentBrush":AdjustmentBrushAPI.capabilities,
      "paintingTools":PaintingAPI.capabilities,
      "retouchStrokes": RetouchStrokeAPI.capabilities,
      "regionRetouch": RegionRetouchAPI.capabilities,
      "removeTool": RemoveToolAPI.capabilities,
      "contentAwareScale": ContentAwareScaleRequest.apiCapabilities,
      "clipboard": ClipboardAPI.capabilities,
      "geometry": GeometryAPI.capabilities,
      "selectionGeometry":SelectionGeometryAPI.capabilities,
      "crop": CropRequest.apiCapabilities,
      "subjectDetection": ForegroundSelection.apiCapabilities,
      "atomicPersistence": atomicPersistenceCapabilities,
      "documentSaving": documentSavingCapabilities,
      "stateSchemas": [
        "contentAwareFill":ContentAwareSettings.workspaceStateSchema,
        "generativeFill": GenerativeFillAPI.schema,
        "openRouter": OpenRouterAutomation.schema,
        "backgroundReplacement": BackgroundReplacementAPI.schema,
        "harmonize": HarmonizeAPI.schema,
        "lightPreview": LightPreviewAPI.stateSchema,
        "textFind":TextFindAPI.stateSchema,
        "fitImage":GeometryAPI.fitImageStateSchema,
        "aiImageLifecycle": AIImageAPI.stateSchema,
        "editPlan": EditPlanAPI.stateSchema,
        "filterRecall": FilterRecallAPI.stateSchema,
        "lensDefaults": LensDefaultsAPI.stateSchema,
        "galleryTextureWorkspace": GalleryTextureAPI.workspaceStateSchema,
        "gradientFills":GradientFillAPI.stateSchema,
        "gradientTool":GradientToolAPI.stateSchema,
        "shapes":ShapeAPI.stateSchema,
        "documentMode": DocumentModeAPI.stateSchema,
        "colorProfile": ColorProfileAPI.stateSchema,
        "videoRender": VideoRenderAPI.stateSchema,
        "layerFiles": LayerFilesAPI.stateSchema,
        "imageExport": ImageExportAPI.stateSchema,
        "colorLookupExport": colorLookupExportStateSchema,
        "layerComps": LayerCompsAPI.stateSchema,
        "emptyLayerDeletion": BrushAPI.object(["canRun":BrushAPI.flag],required:["canRun"]),
        "variables": VariablesAPI.stateSchema,
        "sequenceExport": ImageSequenceAPI.stateSchema,
        "video": VideoAPI.stateSchema,
        "audio": TimelineAudioAPI.stateSchema,
        "videoSequenceCreation": BrushAPI.object(["operationID":["type":["string","null"],"format":"uuid"],"sourceIDs":["type":"array","items":["type":"string","format":"uuid"]]],required:["operationID","sourceIDs"]),
        "animation": AnimationAPI.stateSchema,
        "rasterStorage": RasterStorageAPI.stateSchema,
        "printing": PrintAPI.stateSchema, "proofing": ProofAPI.stateSchema, "inkMode": InkModeAPI.stateSchema,
        "classicTone":ClassicToneAPI.stateSchema,
        "proceduralRender":ProceduralAPI.stateSchema,
        "paths":PathAPI.stateSchema,
        "sky":SkyAPI.stateSchema,
        "peopleSelection":PeopleAPI.stateSchema,
        "objectFinder":ObjectFinderAPI.stateSchema,
        "maskAllObjects":MaskAllObjectsAPI.stateSchema,
        "fileInfo": FileInfoAPI.stateSchema,
        "channelArithmetic":ChannelArithmeticAPI.stateSchema,
        "selectionTransform":SelectionTransformAPI.stateSchema,
        "pixelPaint":PixelPaintAPI.stateSchema,
        "styleLibrary":StyleLibraryAPI.stateSchema,
        "patternLibrary":PatternLibraryAPI.stateSchema,
        "crop":CropRequest.stateSchema,
        "canvasEdges":CanvasEdgesAPI.stateSchema,
        "documentDuplicate":DocumentDuplicateAPI.stateSchema,
        "upscale":UpscaleAPI.stateSchema,
        "channelSeparation":ChannelSeparationAPI.stateSchema,
        "channelMerge":ChannelMergeAPI.stateSchema,
        "flattenImage":FlattenImageAPI.stateSchema,
        "layerMerge":LayerMergeAPI.stateSchema,
        "layerLinks":LayerLinksAPI.stateSchema,
        "layerSelection":LayerSelectionAPI.stateSchema,
        "layerFilter":LayerFilterAPI.stateSchema,
        "layerStackOrder":LayerStackOrderAPI.stateSchema,
        "layerCollectionTransform":LayerCollectionTransformAPI.stateSchema,
        "channelTransform":ChannelTransformAPI.stateSchema,
        "pixelMaskTransform":PixelMaskTransformAPI.stateSchema,
        "maskManagement":MaskManagementAPI.stateSchema,
        "selectedPixelMove":SelectedPixelMoveAPI.stateSchema,
        "selectedPixelTransform":SelectedPixelTransformAPI.stateSchema,
        "backgroundLayer":BackgroundLayerAPI.stateSchema,
        "selectionModify":SelectionModifyAPI.stateSchema,
        "selectionDisplay":SelectionAntsAPI.stateSchema,
        "textGeometry":PointTextAPI.stateSchema,
        "pathTypeEditing":PathTypeAPI.stateSchema,
        "workspacePanels":WorkspacePanelsAPI.stateSchema,
        "transformReference":TransformReferenceAPI.stateSchema,
        "magneticLasso":MagneticLassoAPI.stateSchema,
        "colorRange":ColorRangeAPI.stateSchema,
        "magicWand":MagicWandAPI.stateSchema,
        "paintBucket":PaintBucketAPI.stateSchema,
        "focusArea":FocusAreaAPI.stateSchema,
        "selectionTools":SelectionToolAPI.stateSchema,
        "layerProtection": protectionStateSchema,
        "subjectDetection": ForegroundSelection.apiStateSchema,
        "foregroundLayerMask": ForegroundSelection.apiLayerStateSchema,
        "smartObject": SmartObject.apiLayerStateSchema,
        "vectorMask": PathAPI.vectorMaskStateSchema,
        "pdfSourceEditing": PDFSourceEditAPI.stateSchema,
        "recovery": recoveryStateSchema,
        "recoverySource": recoverySourceSchema,
        "recoveryRegistration": recoveryRegistrationSchema,
        "historyOperation": [
          "type": "object", "additionalProperties": false,
          "required": ["active", "id", "direction", "cancellationRequested"],
          "properties": [
            "active": ["type": "boolean"],
            "id": ["type": ["string", "null"], "format": "uuid"],
            "direction": ["type": ["string", "null"], "enum": ["undo", "redo", NSNull()]],
            "cancellationRequested": ["type": "boolean"],
          ],
        ],
        "historyStorage": [
          "type": "object", "additionalProperties": false,
          "required": [
            "undoStates", "redoStates", "spilledStates", "residentPayloadBytes",
            "sharedScratchBytes", "reusableCurrentRasterBytes",
            "residentPayloadLimitBytes", "scratchLimitBytes", "cleanupFailures",
          ],
          "properties": Dictionary(
            uniqueKeysWithValues: [
              "undoStates", "redoStates", "spilledStates", "residentPayloadBytes",
              "sharedScratchBytes", "reusableCurrentRasterBytes",
              "residentPayloadLimitBytes", "scratchLimitBytes", "cleanupFailures",
            ].map { ($0, ["type": "integer", "minimum": 0] as [String: Any]) }),
        ],
        "workingProfile": [
          "type": "object", "additionalProperties": false,
          "required": ["name", "embedded", "sampleEncoding", "iccSHA256"],
          "properties": [
            "name": ["type": "string"], "embedded": ["type": "boolean"],
            "sampleEncoding": ["type": "string", "enum": ["linearRGB", "profileRGB"]],
            "iccSHA256": ["type": ["string", "null"], "pattern": "^[0-9a-f]{64}$"],
          ],
        ],
        "selectedLayerIDs": [
          "type": "array", "uniqueItems": true, "items": ["type": "string", "format": "uuid"],
        ],
        "mergeAvailability": [
          "type": "object", "additionalProperties": false,
          "required": ["down", "selected", "visible"],
          "properties": [
            "down": ["type": "boolean"], "selected": ["type": "boolean"],
            "visible": ["type": "boolean"],
          ],
        ],
        "isModified": ["type": "boolean"],
        "persistenceFormat": [
          "type": "string", "enum": DocumentIO.Format.allCases.map(\.rawValue),
        ],
        "saveFormats": [
          "type": "array", "uniqueItems": true,
          "items": ["type": "string", "enum": DocumentIO.Format.allCases.map(\.rawValue)],
        ],
        "saveDialogFormats": SaveDialogFormats.schema,
        "copyDialogFormats": SaveDialogFormats.schema,
        "fileHandlingPreferencesRevision": ["type": ["string", "null"], "format": "uuid"],
        "saveEncodingOptions": [
          "type": "object", "additionalProperties": false,
          "required": DocumentIO.Format.allCases.map(\.rawValue),
          "properties": Dictionary(uniqueKeysWithValues: DocumentIO.Format.allCases.map {
            ($0.rawValue, DocumentEncodingOptions.schema)
          }),
        ],
        "effectiveSaveEncodingOptions": [
          "type": "object", "additionalProperties": false,
          "required": DocumentIO.Format.allCases.map(\.rawValue),
          "properties": Dictionary(uniqueKeysWithValues: DocumentIO.Format.allCases.map {
            ($0.rawValue, DocumentEncodingOptions.schema)
          }),
        ],
        "canSave": ["type": "boolean"], "canSaveAs": ["type": "boolean"],
        "sourceSaveNeedsReview": ["type": "boolean"],
        "alphaChannelTarget": ["type":"string","description":"RGB, quickMask, or alpha UUID"],
      "alphaChannelOverlay": ["type":"boolean"],
      "auxiliaryVisibility":ChannelVisibilityAPI.stateSchema,
      "quickMaskVisible": ["type":"boolean","description":"View-only temporary Quick Mask overlay visibility; changing it retains the current editing target and mask coverage."],
      "channels": ["type":"array","items":["type":"object","required":["id","name","opacity","indicates","color"],"properties":["id":["type":"string","format":"uuid"],"name":["type":"string"],"opacity":["type":"number"],"indicates":["type":"string"],"color":["type":"array","items":["type":"number"]]]]],
      "channelOnly":["type":"boolean","description":"Auxiliary channels only, without image layers or printing plates; requires native85."],
      "selectionChannels":["type":"object","additionalProperties":false,"required":["sources","duplicateSources","spotMerge","processDeletion","workingGrayProfile","canSaveSelection","canSaveNewDocument","canLoadSelection","canCreateAlpha","footer"],"properties":["footer":ChannelFooterAPI.stateSchema,"spotMerge":SpotChannelMergeAPI.stateSchema,"processDeletion":ProcessChannelDeletionAPI.stateSchema,"workingGrayProfile":["type":"string","description":"Effective gray profile for luminosity selection; null workingGray resolves to Dot Gain20 at8/16-bit and linear gray at32-bit."],"sources":["type":"array","items":SelectionChannelSourceAPI.schema],"duplicateSources":["type":"array","items":SelectionChannelSourceAPI.schema(for: ChannelDuplicateAPI.sourceKinds)],"canSaveSelection":["type":"boolean"],"canSaveNewDocument":["type":"boolean"],"canLoadSelection":["type":"boolean"],"canCreateAlpha":["type":"boolean"]]],
      "quickMaskOptions": ["type":"object","description":"Persistent Quick Mask display defaults; selection coverage is unchanged by display options."],
      "quickMask": ["type":["object","null"]],
      "channelTarget": ["type": "string", "description": "Composite color mode or selected component names; numerical indices are in documentMode.editingComponents."],
        "channelView": [
          "type": "object", "additionalProperties": false,
          "required": ["preview", "visible", "componentEditing"],
          "properties": [
            "preview": ["type": "string"],
            "visible": [
              "type": "array", "minItems": 1, "maxItems": 4, "uniqueItems": true,
              "items": ["type": "string"],
            ],
            "componentEditing": ["type": "boolean"],
          ],
        ],
      ],
      "limits": [
        "maxCanvasPixels": Surface.maxPixels, "maxCanvasDimension": Surface.maxDimension,
        "maxPreviewPixels": 4_194_304, "maxLayers": LayerLimits.maximumLayers, "maxDocumentBytes": 134_217_728,
        "maxSharedDocuments": 8, "maxRequestBytes": 65_536, "maxCommandRequestBytes": LiquifyMeshFile.maximumBytes,
      ],
      "commandEnvelope": [
        "command": "stable command name", "revision": "latest document revision",
        "parameters": "object; all listed fields required",
      ],
      "history":
        "Shared with desktop edits. A successful no-op may leave revision and history unchanged.",
      "recovery": recoveryCapabilities,
      "recoverySource": recoverySourceCapabilities,
      "historyNavigation": [
        "backgroundPreparation": true, "cancellable": true,
        "completion":
          "Undo/Redo HTTP requests wait for atomic publication and return document state.",
        "cancellation":
          "history.cancel requires the active operationID and current document revision. Acknowledgement requests cancellation; historyOperation remains active until the worker finishes.",
        "conflict":
          "Concurrent edits, cancelled/stale operations and revoked sharing return 409 without changing content, history, dirty state or revision.",
        "availability":
          "canUndo/canRedo describe stack availability. Mutations are unavailable while historyOperation.active is true; history.cancel remains available.",
        "storageState":
          "During preparation, historyStorage reports the last committed snapshot without waiting for scratch writes.",
      ],
      "historyStorage": [
        "scratchSnapshots": true, "integrity": "SHA256-checked immutable tile and metadata blobs",
        "defaultResidentPayloadLimitBytes": EditorSession.defaultHistoryByteLimit,
        "defaultScratchLimitBytes": EditorSession.defaultHistoryDiskByteLimit,
        "defaultStateLimit": 40,
        "currentRasterReuse": true,
        "reuseIntegrity": "Reused current-document tiles still require a verified scratch blob.",
        "reuseAccounting":
          "reusableCurrentRasterBytes is already included in current document pixels, not extra history memory. The reuse index is replaced on navigation and cleared on editing.",
        "accounting":
          "Unique native COW tile allocations beyond the current document, plus conservative other payload estimates; index and allocator overhead are separate.",
        "failure":
          "Edit/Undo/Redo failures leave document, history stacks and revision unchanged. No desktop alert for API failures.",
        "lifetime":
          "Private ephemeral files retained by snapshots/value-copy sessions; released with the last owner. Not crash recovery or a native archive.",
        "limits":
          "Active-document paging, total-memory qualification and complete Photoshop history/preferences parity remain open.",
      ],
    ]
  }
}


extension AutomationService {
  /// Replace a consumed source lease as one main-actor mutation; output limits
  /// have already been checked before document publication begins.
  func replaceSplitChannelShares(_ source:Share,with documents:[CraftNSDocument])throws {
    guard isRunning,shares.contains(where:{$0.id==source.id}),
      shares.count-1+documents.count<=8,documents.allSatisfy({$0.ownerController === controller})else{throw AutomationFailure(status:409,message:"Channel sharing changed during publication.")}
    let replacements=documents.map{Share(document:$0,generation:$0.store.layerPanelGeneration)}
    let previous=shares
    shares=previous.filter{$0.id != source.id}+replacements
    // Close semantics revoke work authorized only by the retired source lease.
    linkedSourceWriteTasks[source.id]?.cancel()
    cancelSharedHistory(source);cancelSharedPrint(source);cancelSharedVideoRender(source);cancelSharedSequenceExport(source);cancelSharedVariableExport(source);cancelSharedLayerCompExport(source);cancelSharedImageExport(source);cancelSharedIllustratorPaths(source);cancelSharedLayerFiles(source);cancelSharedSmartObjectComp(source);cancelSharedLayerCompEdit(source);cancelSharedAudio(source)
  }
}

@MainActor extension AutomationService {
  func replaceMergeChannelShares(_ ids: [UUID], with document: CraftNSDocument) throws {
    guard isRunning, document.ownerController === controller, Set(ids).count == ids.count,
      ids.allSatisfy({ id in shares.contains(where: { $0.id == id }) }), shares.count-ids.count+1 <= 8 else {
      throw AutomationFailure(status:409,message:"Merge Channels sharing changed during publication.")
    }
    let consumed = shares.filter { ids.contains($0.id) }
    let result = Share(document:document,generation:document.store.layerPanelGeneration)
    for share in consumed {
      linkedSourceWriteTasks[share.id]?.cancel(); cancelSharedHistory(share); cancelSharedPrint(share)
      cancelSharedVideoRender(share); cancelSharedSequenceExport(share); cancelSharedVariableExport(share)
      cancelSharedLayerCompExport(share); cancelSharedImageExport(share); cancelSharedIllustratorPaths(share)
      cancelSharedLayerFiles(share); cancelSharedSmartObjectComp(share); cancelSharedLayerCompEdit(share); cancelSharedAudio(share)
    }
    shares = shares.filter { !ids.contains($0.id) } + [result]
  }
}
