import AppKit
import PhotoCraftCore
import PhotoCraftImaging

struct TransformDraft: Equatable {
  var pathTarget: PathTransformTarget?
  var pathSelection = PathTransformSelection.all
  var pathChoices: [PathTransformChoice] = []
  var pathSelectionContext: [PathTransformChoice] = []
  var pathTransformTitle: String {
    pathChoices.transformTitle ?? pathSelection.transformTitle
  }
  var collectionLayerIDs:[UUID]?
  var collectionProjective=false
  var collectionViewIDs:Set<UUID>?
  var movingLayers=false
  var copyWholeLayers=false
  var channelTarget:ChannelPlaneTarget?
  var channelBackgroundValue:Float = 1
  var channelOverlay=false
  var pixelMask=false
  var pixelMaskViewMode:MaskViewMode?
  var movingPixels=false
  var copySelectedPixels=false
  var moveOffsetX=0,moveOffsetY=0
  var selectedPixels=false
  var selectedPixelsBackgroundColor:Pixel?
  var selection=false
  var selectionQuad:[PathPoint]? {
    didSet { if oldValue != selectionQuad { projectiveArtworkDelta = nil } }
  }
  var selectionMode=SelectionTransformMode.free
  var layerID: UUID
  var bounds: IntRect
  private(set) var artworkFrame: SmartObjectTransformFrame?
  private(set) var projectiveArtworkFrame: ProjectiveArtworkFrame?
  var projectiveArtworkDelta: ProjectiveTransform?
  var artworkReflected = false
  var centerX: Double
  var centerY: Double
  var scaleX: Double = 100
  var scaleY: Double = 100
  var angle: Double = 0
  var proportional = true
  var interpolation = Resampling.bicubic
  var contentAware = false
  var allowsFlips = true
  var amount: Double = 100
  var protectChannelID: UUID?
  var protectSkinTones = false
  var referenceAnchor = CanvasAnchor.center
  var customReferencePoint: PathPoint?
  init(layerID: UUID, bounds: IntRect) {
    self.layerID = layerID
    self.bounds = bounds
    centerX = Double(bounds.x) + Double(bounds.width) / 2
    centerY = Double(bounds.y) + Double(bounds.height) / 2
  }
  init(layerID: UUID, bounds: IntRect, artwork: SmartObjectGeometry?, projectiveFrame: ProjectiveArtworkFrame? = nil) throws {
    self.init(layerID: layerID, bounds: bounds)
    if let artwork {
      let frame = try SmartObjectTransformFrame(artwork)
      artworkFrame = frame
      let center = frame.point(0.5, 0.5)
      centerX = center.x
      centerY = center.y
    }
    if let projectiveFrame {
      projectiveArtworkFrame = projectiveFrame
      selectionQuad = projectiveFrame.corners
      let center = try projectiveFrame.point(0.5, 0.5)
      centerX = center.x; centerY = center.y
    }
  }
  var delta: Transform2D {
    if let artworkFrame { return artworkDelta(artworkFrame) }
    return .translation(centerX, centerY) * .rotation(angle) * .scale(scaleX / 100, scaleY / 100)
      * .translation(
        -Double(bounds.x) - Double(bounds.width) / 2, -Double(bounds.y) - Double(bounds.height) / 2)
  }
  private static let handleDirections: [(Double, Double)] = [
    (-1, -1), (0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0),
  ]
  func sourcePoint(_ xFraction: Double, _ yFraction: Double) -> PathPoint {
    if let artworkFrame { return artworkFrame.point(xFraction, yFraction) }
    if let frame = projectiveArtworkFrame, let point = try? frame.point(xFraction, yFraction) { return point }
    return .init(Double(bounds.x) + Double(bounds.width) * xFraction,
                 Double(bounds.y) + Double(bounds.height) * yFraction)
  }
  var handles: [CGPoint] {
    if selection && !hasAffineArtworkFrame {let q=selectionCorners;return (0..<8).map{i in let a=q[i/2];if i%2==0{return CGPoint(x:a.x,y:a.y)};let b=q[(i/2+1)%4];return CGPoint(x:(a.x+b.x)/2,y:(a.y+b.y)/2)}}
    let transform = delta
    return Self.handleDirections.map { x, y in
      let source = sourcePoint((x + 1) / 2, (y + 1) / 2)
      let p = transform.point(source.x, source.y)
      return CGPoint(x: p.x, y: p.y)
    }
  }
  func hitHandle(at point: CGPoint, tolerance: Double) -> Int {
    let distances = handles.map { hypot($0.x - point.x, $0.y - point.y) }
    if let nearest = distances.indices.min(by: { distances[$0] < distances[$1] }),
       distances[nearest] < tolerance { return nearest }
    guard let undo = try? delta.inverted() else { return 8 }
    let doc = undo.point(point.x, point.y)
    return containsSourcePoint(.init(doc.x, doc.y)) ? -1 : 8
  }
  func containsSourcePoint(_ point: PathPoint) -> Bool {
    if let artworkFrame {
      let local = artworkFrame.documentToSource.point(point.x, point.y)
      return local.x >= 0 && local.y >= 0
        && local.x <= Double(artworkFrame.artwork.width) && local.y <= Double(artworkFrame.artwork.height)
    }
    if let frame = projectiveArtworkFrame {
      guard let local = try? frame.inverse.point(point.x, point.y) else { return false }
      return local.x >= 0 && local.y >= 0 && local.x <= Double(frame.source.width) && local.y <= Double(frame.source.height)
    }
    return point.x >= Double(bounds.x) && point.y >= Double(bounds.y)
      && point.x <= Double(bounds.x + bounds.width) && point.y <= Double(bounds.y + bounds.height)
  }
  func dragging(handle: Int, from start: CGPoint, to end: CGPoint, shift: Bool, option: Bool)
    -> Self
  {
    var result = self
    if handle == -1 {
      let dx = end.x - start.x, dy = end.y - start.y
      if shift {
        let length = hypot(dx, dy)
        let angle = (atan2(dy, dx) / (.pi / 4)).rounded() * (.pi / 4)
        result.centerX += cos(angle) * length
        result.centerY += sin(angle) * length
      } else {
        result.centerX += dx
        result.centerY += dy
      }
      return result
    }
    if handle == 8 {
      if contentAware { return self }
      let pivot = transformReferencePoint
      let a = atan2(start.y - pivot.y, start.x - pivot.x)
      let b = atan2(end.y - pivot.y, end.x - pivot.x)
      var nextAngle = angle + (b - a) * 180 / .pi
      if shift { nextAngle = ((nextAngle + artworkAngleOffset) / 15).rounded() * 15 - artworkAngleOffset }
      return transformNumeric(\.angle, nextAngle)
    }
    guard (0..<8).contains(handle) else { return result }
    let direction = Self.handleDirections[handle]
    if let artworkFrame {
      return draggingArtwork(artworkFrame, direction: direction, from: start, to: end, shift: shift, option: option)
    }
    if option, customReferencePoint != nil || referenceAnchor != .center {
      let pivot = transformReferencePoint, inverse = Transform2D.rotation(-angle)
      let a = inverse.point(start.x - pivot.x, start.y - pivot.y), b = inverse.point(end.x - pivot.x, end.y - pivot.y)
      var sx = direction.0 == 0 || abs(a.x) < 1e-9 ? 1 : b.x / a.x
      var sy = direction.1 == 0 || abs(a.y) < 1e-9 ? 1 : b.y / a.y
      if proportional != shift { let factor = direction.0 == 0 ? sy : direction.1 == 0 ? sx : abs(sx) > abs(sy) ? sx : sy; sx = factor; sy = factor }
      guard abs(sx) > 1e-6, abs(sy) > 1e-6, !contentAware || (sx > 0 && sy > 0), allowsFlips || (sx > 0 && sy > 0) else { return self }
      result.scaleX *= sx; result.scaleY *= sy
      let changed = result.transformReferencePoint
      result.centerX += pivot.x - changed.x; result.centerY += pivot.y - changed.y
      return result
    }
    let local = Transform2D.rotation(-angle).point(end.x - centerX, end.y - centerY)
    let width = Double(bounds.width) * scaleX / 100
    let height = Double(bounds.height) * scaleY / 100
    let anchorX = option ? 0 : -direction.0 * width / 2
    let anchorY = option ? 0 : -direction.1 * height / 2
    var w = direction.0 == 0 ? width : direction.0 * (local.x - anchorX) * (option ? 2 : 1)
    var h = direction.1 == 0 ? height : direction.1 * (local.y - anchorY) * (option ? 2 : 1)
    if proportional != shift {
      let factor =
        direction.0 == 0
        ? h / height
        : direction.1 == 0 ? w / width : abs(w / width) > abs(h / height) ? w / width : h / height
      w = width * factor
      h = height * factor
    }
    // Crossing a handle flips the content; prevent a singular zero-size transform.
    if contentAware || !allowsFlips { w = max(1,w); h = max(1,h) }
    w = abs(w) < 0.1 ? (w < 0 ? -0.1 : 0.1) : w
    h = abs(h) < 0.1 ? (h < 0 ? -0.1 : 0.1) : h
    result.scaleX = w / Double(bounds.width) * 100
    result.scaleY = h / Double(bounds.height) * 100
    if !option {
      let movement = Transform2D.rotation(angle).point(
        direction.0 * (w - width) / 2, direction.1 * (h - height) / 2)
      result.centerX += movement.x
      result.centerY += movement.y
    }
    return result
  }
}

extension EditorStore {
  func layerBounds(_ layer: Layer) throws -> IntRect {
    if layer.isCanvasFill {
      return IntRect(x: 0, y: 0, width: document.width, height: document.height)
    }
    if layer.isGroup {
      let members = document.subtreeIDs(layer.id)
      let bounds = try document.layers.filter {
        members.contains($0.id) && !$0.isGroup
          && {
            if case .adjustment = $0.content { return false }
            return true
          }($0)
      }.map { try layerBounds($0) }
      guard let first = bounds.first else {
        throw CraftError.invalid("Add layers to this group before transforming it.")
      }
      let x = bounds.reduce(first.x) { min($0, $1.x) }
      let y = bounds.reduce(first.y) { min($0, $1.y) }
      let right = bounds.reduce(first.x + first.width) { max($0, $1.x + $1.width) }
      let bottom = bounds.reduce(first.y + first.height) { max($0, $1.y + $1.height) }
      return IntRect(x: x, y: y, width: right - x, height: bottom - y)
    }
    if layer.importedSmartAppearance != nil || layer.sourceProjection != nil,
      let bounds=try Renderer.layoutBounds(layer,in:document,stored:false) {
      return bounds
    }
    if layer.smartObject?.linkedSource != nil {
      if let frame = try ProjectiveArtworkFrame(layer) { return frame.bounds }
      if let geometry = try layer.smartObjectGeometry() { return try geometry.bounds() }
    }
    if let bounds = try ShapeRenderer.largeExteriorBounds(layer, in: document) { return bounds }
    let pixels = try Renderer.layerSurface(layer, in: document)
    return try layer.coordinateTransform.bounds(width: pixels.width, height: pixels.height)
  }
  func layerRotation(_ layer: Layer) -> Double? {
    if let frame = try? ProjectiveArtworkFrame(layer) { return ProjectiveArtworkFrame.topEdgeAngle(frame.corners) }
    if layer.smartObject?.linkedSource != nil {
      return (try? layer.smartObjectGeometry())?.transform.rotationDegrees
    }
    return layer.coordinateTransform.rotationDegrees
  }
  var activeLayerBounds: IntRect? { activeLayer.flatMap { try? layerBounds($0) } }
  var canTransformActiveLayer: Bool {
    if pathTarget != nil { return canBeginPathTransform }
    if editingChannel != nil{return canBeginChannelTransform}
    if editingMask{return canBeginPixelMaskTransform}
    if document.selection != nil {return canBeginSelectedPixelTransform}
    if wantsLayerCollectionTransform{return canBeginLayerCollectionTransform}
    guard !editingComponent, !editingMask, !geometryBusy, !hasToneDraft,
      transformDraft == nil, let layer = activeLayer, layer.canTransform
    else { return false }
    return !document.isPositionLocked(layer.id)
  }
  func beginTransform() {
    if pathWarp != nil { returnToPathTransform(); return }
    if pathTarget != nil { beginPathTransform(); return }
    if editingChannel != nil{beginChannelTransform();return}
    if editingMask {beginPixelMaskTransform();return}
    if document.selection != nil {beginSelectedPixelTransform();return}
    if wantsLayerCollectionTransform{beginLayerCollectionTransform();return}
    guard !editingComponent, !geometryBusy, !hasToneDraft, transformDraft == nil,
      let layer = activeLayer,
      layer.canTransform,
      !document.isPositionLocked(layer.id)
    else {
      return
    }
    do {
      transformDraft = try TransformDraft(layerID: layer.id, bounds: layerBounds(layer), artwork: layer.smartObjectGeometry())
      tool = .move
      status = "Free Transform · Return to apply · Escape to cancel"
    } catch { self.error = error.localizedDescription }
  }
  func updateTransform(_ draft: TransformDraft) {
    guard !geometryBusy, transformDraft?.layerID == draft.layerID else { return }
    do { if draft.selection {let projection=try draft.selectionProjection;if draft.collectionLayerIDs != nil,!draft.collectionProjective,try projection.affineValue()==nil{throw CraftError.unsupported("Projective geometry for these target types is not implemented yet.")}}else{try draft.delta.validated()} } catch {selectionTransform?.error=error.localizedDescription;return}
    transformDraft = draft
    if draft.selection {selectionTransform?.refresh(draft);return}
    if draft.contentAware { refreshContentAwareScale() }
    render()
  }
  func cancelTransform() {
    if selectionTransform != nil {cancelSelectionTransform();geometryBusy=false}
    if embeddedPlacement != nil,embeddedPlacementOperationID != nil {geometryTask?.cancel();embeddedPlacementOperationID = nil;geometryBusy = false}
    discardEmbeddedPlacement()
    clearContentAwareScale()
    transformDraft = nil
    render()
    status = "Transform cancelled"
  }
  func commitTransform() {
    guard let draft = transformDraft else { return }
    if draft.selection {commitSelectionTransform(draft);return}
    if embeddedPlacement != nil {commitEmbeddedPlacement(draft);return}
    if draft.contentAware {
      guard contentAwareScaleReadyDraft == draft,let edit = contentAwareScalePrepared else { return }
      transformDraft = nil; clearContentAwareScale(); performGeometry(.contentAwareScale(edit)); return
    }
    transformDraft = nil
    lastTransformDelta = (draft.delta, draft.interpolation)
    performGeometry(.transform(draft.layerID, draft.delta, draft.interpolation))
  }
  var previewDocument: CraftDocument {
    // A preview is one temporary composition. Draft properties must not be
    // mistaken for edits to the retained animation frame cache.
    var preview = compositionPreviewDocument
    preview.animation = nil
    if preview.videoTimeline?.transitions != nil {
      for i in preview.layers.indices {
        preview.layers[i].videoKeyframes=nil
        if var clip=preview.layers[i].video,let time=preview.videoTimeline?.seconds,
          let frame=clip.sourceIndex(at:time),case .raster(let surface)=preview.layers[i].content {
          clip.frames[frame]=surface;preview.layers[i].video=clip
        }
      }
    } else {preview = preview.videoCompositionSnapshot()}
    return preview
  }
  private var compositionPreviewDocument: CraftDocument {
    if let preview = localAIFilterPreviewDocument { return preview }
    if let warp = pathWarp?.pathEdit ?? selectionTransform?.warpPreview,
       warp.source == document { return warp.result }
    if let frame = timelinePreviewVideoFrame, let preview = try? document.videoDocument(at: frame) { return preview }
    if let id = timelinePreviewFrameID, let preview = try? document.animationDocument(at: id) { return preview }
    if let draft=shapedTypeDraft,draft.preview,let preview=draft.previewDocument{return preview}
    if shapeDraft != nil,let preview=shapePreview{return preview}
    if regionRetouchDraft != nil,let preview = regionRetouchPreview { return preview }
    var doc = embeddedPlacement?.preview ?? document
    if let draft = layerOpacityDraft, draft.matches(self) {
      try? Command.opacity(draft.layerID, draft.value).apply(to: &doc)
    }
    if let draft = layerFillOpacityDraft, draft.matches(self),
      let layer = doc.layers.first(where: { $0.id == draft.layerID }) {
      var style = layer.style ?? LayerStyle()
      style.fillOpacity = draft.value
      try? Command.layerStyle([draft.layerID], style).apply(to: &doc)
    }
    if let draft = typeEditingDraft, !draft.isNew, let i = doc.layers.firstIndex(where: { $0.id == draft.layer.id }) { doc.layers[i].visible = false }
    if let draft = layerVisibilityDraft, draft.baseline == document {
      try? LayerOrganization.setVisibility(draft.values, in: &doc)
    }
    if let draft = transformDraft, draft.contentAware { return contentAwareScalePreview ?? doc }
    if let draft = transformDraft,!draft.selection {
      let ids = draft.artworkFrame == nil
        ? doc.subtreeIDs(draft.layerID) : LayerLinks.expanded(in: doc, layerIDs: [draft.layerID])
      for i in doc.layers.indices where ids.contains(doc.layers[i].id) {
        let old = doc.layers[i]
        let matrix = draft.delta * old.coordinateTransform
        doc.layers[i].x = 0
        doc.layers[i].y = 0
        doc.layers[i].affine = matrix
        if case .gradientFill(var fill) = old.content {
          try? fill.transform(by: draft.delta)
          doc.layers[i].content = .gradientFill(fill)
        }
        if case .patternFill(var fill) = old.content, fill.linked {
          try? fill.transform(by: draft.delta)
          doc.layers[i].content = .patternFill(fill)
        }
        try? doc.layers[i].preserveUnlinkedMask(from: old)
        if old.vectorMask?.linked == true {
          doc.layers[i].vectorMask?.path = old.vectorMask!.path.transformed(draft.delta)
        }
      }
    }
    if let gesture = pathGesture, case .vectorMask(let id) = pathTarget,
      let i = doc.layers.firstIndex(where: { $0.id == id })
    {
      doc.layers[i].vectorMask?.path = gesture.preview
    }
    if let gesture=pathGesture,case .shape(let id)=pathTarget,let layer=doc.layers.first(where:{$0.id==id}),let definition=try? layer.replacingShapePath(gesture.preview,canvas:.init(x:0,y:0,width:doc.width,height:doc.height)) {
      try? Command.shape(.configure(id,definition)).apply(to:&doc)
    }
    return doc
  }
  func transformLayer(angle: Double = 0, horizontal: Bool = false, vertical: Bool = false) {
    if pathTarget != nil, transformDraft == nil {
      turnSelectedPath(angle: angle, horizontal: horizontal, vertical: vertical)
      return
    }
    if editingChannel != nil,transformDraft==nil{transformChannel(angle:angle,horizontal:horizontal,vertical:vertical);return}
    if wantsLayerCollectionTransform,transformDraft==nil,!editingMask,!editingComponent{transformLayerCollection(angle:angle,horizontal:horizontal,vertical:vertical);return}
    if editingMask,transformDraft==nil{transformPixelMask(angle:angle,horizontal:horizontal,vertical:vertical);return}
    if let draft = transformDraft, draft.hasAffineArtworkFrame {
      updateTransform(draft.turningArtwork(angle, horizontal: horizontal, vertical: vertical))
      return
    }
    if var draft=transformDraft,draft.selection {let p=draft.selectionReferencePoint;draft=draft.selectionApplying(.translation(p.x,p.y) * .rotation(angle) * .scale(horizontal ? -1:1,vertical ? -1:1) * .translation(-p.x,-p.y));updateTransform(draft);return}
    if var draft = transformDraft {
      guard !draft.contentAware else { return }
      let pivot = draft.transformReferencePoint
      let turn = Transform2D.translation(pivot.x, pivot.y) * .rotation(angle) * .scale(horizontal ? -1:1, vertical ? -1:1) * .translation(-pivot.x, -pivot.y)
      let center = turn.point(draft.centerX, draft.centerY)
      draft.centerX = center.x; draft.centerY = center.y
      if horizontal { draft.scaleX = -draft.scaleX }
      if vertical { draft.scaleY = -draft.scaleY }
      draft.angle = (horizontal != vertical ? -draft.angle:draft.angle) + angle
      updateTransform(draft); return
    }
    if document.selection != nil {
      guard canBeginSelectedPixelTransform,let layer=activeLayer,let bounds=document.selection else{return}
      let x=Double(bounds.x)+Double(bounds.width)/2,y=Double(bounds.y)+Double(bounds.height)/2
      let matrix=Transform2D.translation(x,y) * .rotation(angle) * .scale(horizontal ? -1:1,vertical ? -1:1) * .translation(-x,-y)
      performGeometry(.transformPixels(.init(layerID:layer.id,matrix:.init(matrix),backgroundColor:layer.isBackground ? backgroundColor:nil)));return
    }
    guard let layer = activeLayer, layer.canTransform, !document.isPositionLocked(layer.id) else { return }
    do {
      let box = try layerBounds(layer)
      let x = Double(box.x) + Double(box.width) / 2
      let y = Double(box.y) + Double(box.height) / 2
      let delta =
        Transform2D.translation(x, y) * .rotation(angle)
        * .scale(horizontal ? -1 : 1, vertical ? -1 : 1) * .translation(-x, -y)
      performGeometry(.transform(layer.id, delta, .bicubic))
    } catch { self.error = error.localizedDescription }
  }
  func performGeometry(_ command: Command, onSuccess: (() -> Void)? = nil) {
    let routed: Command
    do { routed = routedMaskCommand(try routeInkChannels(routeModeComponents(Self.routeChannel(command,target:editingChannel)))); try validateQuickMaskVisibility(routed) }
    catch { self.error = error.localizedDescription; return }
    let auxiliary: Bool
    switch routed { case .transformChannel, .channel, .selection, .selectShape, .selectionCoverage, .invertSelection, .featherSelection: auxiliary = true; default: auxiliary = false }
    let modeComponents: Bool; if case .modeComponents = routed { modeComponents = true } else { modeComponents = false }
    performGeometry(label: routed.label, allowAuxiliary: auxiliary, allowModeComponents: modeComponents, prepare: { _ in routed }, onSuccess: onSuccess)
  }
  func performGeometry(
    label: String, allowAuxiliary: Bool = false, allowModeComponents: Bool = false, allowLinkedSmartObject: Bool = false, prepare: @escaping @Sendable (CraftDocument) async throws -> Command,
    onSuccess: (() -> Void)? = nil
  ) {
    performPreparedGeometry(label: label, allowAuxiliary: allowAuxiliary, allowModeComponents: allowModeComponents, allowLinkedSmartObject: allowLinkedSmartObject,
      prepare: { original in try await PreparedEdit(command: prepare(original), document: original) }, onSuccess: onSuccess)
  }
  func performPreparedGeometry(
    label: String, allowAuxiliary: Bool = false, allowModeComponents: Bool = false, allowLinkedSmartObject: Bool = false, cancelPreview: Bool = true,
    prepare: @escaping @Sendable (CraftDocument) async throws -> PreparedEdit,
    validateCommit: @escaping @MainActor () throws -> Void = {}, onCommit: ((PreparedEdit) -> Void)? = nil,
    onSuccess: (() -> Void)? = nil
  ) {
    guard !geometryBusy, transformDraft == nil, !hasToneDraft else { return }
    guard allowLinkedSmartObject || !editingComponent || allowAuxiliary || (allowModeComponents && canEditModeComponents) else {
      error = "This operation requires the RGB editing target."
      return
    }
    let original = document
    let generation = layerPanelGeneration
    let sourceSession = sessionGeneration
    geometryBusy = true
    if cancelPreview { renderTask?.cancel() }
    status = label
    geometryTask = Task { [weak self] in
      let worker = Task.detached(priority: .userInitiated) {
        try await prepare(original)
      }
      do {
        let prepared = try await withTaskCancellationHandler(
          operation: { try await worker.value }, onCancel: { worker.cancel() })
        try Task.checkCancellation()
        guard let self, self.layerPanelGeneration == generation else { return }
        guard self.sessionGeneration == sourceSession else {
          self.geometryBusy = false; self.render(); return
        }
        try validateCommit()
        try self.executeCompositePreparedEdit(prepared,allowAuxiliary:allowAuxiliary,allowModeComponents:allowModeComponents,allowLinkedSmartObject:allowLinkedSmartObject)
        if self.document != original { self.onChange?(.changeDone) }
        self.geometryBusy = false
        onCommit?(prepared)
        onSuccess?()
      } catch is CancellationError {
        if self?.layerPanelGeneration == generation { self?.status = "Operation cancelled" }
      } catch {
        if self?.layerPanelGeneration == generation { self?.error = error.localizedDescription }
      }
      guard let self, self.layerPanelGeneration == generation else { return }
      self.geometryBusy = false
      self.render()
    }
  }
}
