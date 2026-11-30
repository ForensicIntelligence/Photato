import AppKit
import XCTest
import PhotoCraftCore
import PhotoCraftImaging
@testable import PhotoCraft

private final class ProjectiveLayerGate:@unchecked Sendable{let condition=NSCondition();var ready=false;func wait(){condition.lock();while !ready{condition.wait()};condition.unlock()};func release(){condition.lock();ready=true;condition.broadcast();condition.unlock()}}
final class ProjectiveLayerTransformWorkflowTests:XCTestCase {
  func fixture(_ depth:PixelDepth = .u8)throws->CraftDocument{try LayerCollectionTransformWorkflowTests().fixture(depth)}
  @MainActor func select(_ s:EditorStore){s.selectedLayerIDs=Set(s.document.layers.map(\.id))}
  @MainActor func distorted(_ draft:TransformDraft)->TransformDraft{draft.selectionDragging(handle:0,from:draft.handles[0],to:.init(x:draft.handles[0].x+3,y:draft.handles[0].y+2),mode:.distort,shift:false,option:false)}
  @MainActor func testNativeProjectivePreviewSixModesReferenceAndCancelStayNonDestructive()async throws {
    let source=try fixture(),s=EditorStore(document:source);defer{s.cancelTransform();s.renderTask?.cancel()};select(s);s.beginTransform();let session=try XCTUnwrap(s.selectionTransform),draft=try XCTUnwrap(s.transformDraft);XCTAssertTrue(draft.collectionProjective);XCTAssertEqual(s.selectionTransformModes,SelectionTransformMode.allCases);s.chooseSelectionTransformMode(.distort);let next=distorted(draft);XCTAssertNil(try next.selectionProjection.affineValue());s.updateTransform(next);await SelectedPixelTransformWorkflowTests().settle(session);XCTAssertNotNil(session.pixelPreview);XCTAssertNil(session.error);XCTAssertEqual(s.document,source);XCTAssertTrue(s.session.undoStack.isEmpty);s.cancelTransform();XCTAssertTrue(session.closed);XCTAssertEqual(s.document,source)
  }
  @MainActor func testPerspectiveCommitUndoRedoActions38AndNativePersistence()async throws {
    let source=try fixture(),doc=CraftNSDocument(model:source),s=doc.store;defer{s.cancelTransform();s.renderTask?.cancel();doc.updateChangeCount(.changeCleared);doc.close()};select(s);try s.session.startActionRecording(name:"Perspective");s.beginTransform();let draft=try XCTUnwrap(s.transformDraft),session=try XCTUnwrap(s.selectionTransform),next=draft.selectionDragging(handle:0,from:draft.handles[0],to:.init(x:draft.handles[0].x+3,y:draft.handles[0].y),mode:.perspective,shift:false,option:false);s.updateTransform(next);s.commitTransform();await session.commitTask?.value;XCTAssertNil(session.error);XCTAssertEqual(s.session.undoStack.count,1);XCTAssertTrue(doc.isDocumentEdited);var expected=source;try Command.transformLayers(.init(layerIDs:source.layers.map(\.id),projection:next.selectionProjection)).apply(to:&expected);XCTAssertEqual(s.document,expected);XCTAssertEqual(try NativeArchive.decode(NativeArchive.encodeChunked(s.document)),expected);var file=ActionLibraryFile();file.actions=[try XCTUnwrap(s.session.actionRecording?.snapshot)];let bytes=try file.encoded();XCTAssertEqual(try ActionLibraryFile.decode(bytes).version,38);var bad=try XCTUnwrap(JSONSerialization.jsonObject(with:bytes) as? [String:Any]);bad["version"]=37;XCTAssertThrowsError(try ActionLibraryFile.decode(JSONSerialization.data(withJSONObject:bad)));var replay=source;try file.actions[0].apply(to:&replay);XCTAssertEqual(replay,expected);_=await s.requestHistory(redo:false).value;XCTAssertEqual(s.document,source);_=await s.requestHistory(redo:true).value;XCTAssertEqual(s.document,expected)
  }
  @MainActor func testActualCanvasCommandDragCapturedModeAndAll16EffectiveCursors()async throws {
    _=NSApplication.shared;let source=try fixture(),s=EditorStore(document:source);select(s);s.beginTransform();s.zoom=8;let canvas=CraftCanvas(store:s),window=NSWindow(contentRect:.init(x:0,y:0,width:400,height:300),styleMask:.borderless,backing:.buffered,defer:false);window.isReleasedWhenClosed=false;window.contentView=canvas;canvas.frame=window.contentView!.bounds;canvas.synchronizeViewport();defer{s.cancelTransform();s.renderTask?.cancel();window.contentView=nil;window.close()};let draft=try XCTUnwrap(s.transformDraft),flags:[NSEvent.ModifierFlags]=[.control,.command,.option,.shift];canvas.cursorLocationInView=canvas.viewPoint(draft.handles[0]);for bits in 0..<16{let f=flags.enumerated().reduce(NSEvent.ModifierFlags()){r,p in bits&(1<<p.offset) != 0 ? r.union(p.element):r};canvas.updateCursorModifiers(f);let mode=draft.selectionMode(handle:0,modifiers:f);XCTAssertEqual(canvas.toolCursor,ToolCursor.selectionTransform(mode,handle:0,flags:f,proportional:draft.proportional))};let h=SelectedPixelMoveWorkflowTests(),start=draft.handles[0],end=CGPoint(x:start.x+3,y:start.y+2);canvas.mouseDown(with:h.mouse(.leftMouseDown,start,canvas:canvas,window:window,flags:.command));canvas.mouseDragged(with:h.mouse(.leftMouseDragged,end,canvas:canvas,window:window,flags:[]));XCTAssertNil(try XCTUnwrap(s.transformDraft).selectionProjection.affineValue());XCTAssertEqual(s.document,source);canvas.mouseUp(with:h.mouse(.leftMouseUp,end,canvas:canvas,window:window));let session=try XCTUnwrap(s.selectionTransform);s.commitTransform();await session.commitTask?.value;XCTAssertNil(session.error);XCTAssertNotEqual(s.document,source)
  }
  @MainActor func testHTTPProjectiveDepthMethodsProfilesSmartMasksMatchNativeAndUndo()async throws {
    let h=AutomationTests();try await h.withService(pressedMouseButtons:{0}){service,doc in let s=doc.store;for depth in PixelDepth.allCases{for method in Resampling.allCases{var source=try self.fixture(depth);source.workingICC=try ColorManagement.importedProfile(XCTUnwrap(CGColorSpace(name:CGColorSpace.displayP3)?.copyICCData() as Data?),depth:depth);if method == .nearest{try SmartObjectIO.convert(in:source,selected:[source.layers[0].id]).apply(to:&source);source.layers[0].mask=try Surface(width:32,height:24,depth:depth,fill:.white);source.layers[0].maskProperties=MaskProperties()};s.session=EditorSession(document:source);self.select(s);try service.share(doc);let matrix=try ProjectiveTransform([1,0.1,2,0.05,1,1,0.01,0.005,1]),params:[String:Any]=["layerIDs":source.layers.map{$0.id.uuidString},"matrix":matrix.values,"interpolation":method.rawValue],code=try await h.edit(service,doc,"layers.transform",params);XCTAssertEqual(code,200);XCTAssertEqual(s.actionState["supportedVersions"] as? [Int],Array(1...ActionLibraryFile.maximumVersion));XCTAssertTrue((AutomationCommand.actionSchema("data")["description"] as? String)?.contains("1–\(ActionLibraryFile.maximumVersion)") == true);var expected=source;try Command.transformLayers(.init(layerIDs:source.layers.map(\.id),projection:matrix,interpolation:method)).apply(to:&expected);XCTAssertEqual(s.document,expected);XCTAssertEqual(try NativeArchive.encodeChunked(s.document),try NativeArchive.encodeChunked(expected));XCTAssertNoThrow(try Renderer.render(s.document));_=await s.requestHistory(redo:false).value;XCTAssertEqual(s.document,source)}}}
  }
  @MainActor func testInvalidBusyStaleRevokedAndCancelledProjectiveWorkPublishesNothing()async throws {
    let h=AutomationTests();try await h.withService(pressedMouseButtons:{0}){service,doc in let source=try self.fixture(),s=doc.store;s.session=EditorSession(document:source);self.select(s);try service.share(doc);let params:[String:Any]=["layerIDs":source.layers.map{$0.id.uuidString},"matrix":[1,0.1,2,0.05,1,1,0.01,0.005,1]],stale=try await h.edit(service,doc,"layers.transform",params,revision:"old");XCTAssertEqual(stale,409);s.beginTransform();let busy=try await h.edit(service,doc,"layers.transform",params);XCTAssertEqual(busy,409);s.cancelTransform();let gate=ProjectiveLayerGate();defer{gate.release()};s.layerCollectionTransformPreparation={_,r in gate.wait();try Task.checkCancellation();return .transformLayers(r)};let task=Task{try await h.edit(service,doc,"layers.transform",params)};let until=Date().addingTimeInterval(10);while !s.geometryBusy && Date()<until{await Task.yield()};service.revoke(try XCTUnwrap(service.shares.first?.id));gate.release();let code=try await task.value;XCTAssertEqual(code,409);XCTAssertEqual(s.document,source);let native=ProjectiveLayerGate();defer{native.release()};s.layerCollectionTransformPreparation={_,r in native.wait();try Task.checkCancellation();return .transformLayers(r)};s.beginTransform();s.updateTransform(self.distorted(try XCTUnwrap(s.transformDraft)));let session=try XCTUnwrap(s.selectionTransform);s.commitTransform();s.cancelTransform();native.release();await session.commitTask?.value;XCTAssertEqual(s.document,source)}
  }
  @MainActor func testSingleRasterUsesSharedControlsAndMixedShapeKeepsHonestAvailability()throws {
    let s=EditorStore(document:try fixture());defer{s.cancelTransform();s.renderTask?.cancel()};s.selectedLayerIDs=[try XCTUnwrap(s.document.activeLayerID)];s.beginTransform();XCTAssertEqual(s.transformDraft?.collectionLayerIDs,[try XCTUnwrap(s.document.activeLayerID)]);XCTAssertEqual(s.transformDraft?.collectionProjective,true);s.cancelTransform();var mixed=s.document;mixed.layers.append(Layer(name:"Shape",content:.shape(.init(kind:.rectangle,width:4,height:3,color:.white))));s.session=EditorSession(document:mixed);select(s);s.beginTransform();XCTAssertEqual(s.transformDraft?.collectionProjective,false);XCTAssertEqual(s.selectionTransformModes,[.free,.scale,.rotate,.skew]);s.chooseSelectionTransformMode(.distort);XCTAssertEqual(s.transformDraft?.selectionMode,.free);let state=try JSONDecoder().decode(AutomationValue.self,from:JSONSerialization.data(withJSONObject:s.layerCollectionTransformState));XCTAssertNoThrow(try BrushAPI.merge(state,schema:LayerCollectionTransformAPI.stateSchema))
  }
  @MainActor func testCoalescedProjectivePreviewIsBoundedAndReadClosesSession()async throws {
    var source=try fixture();try Command.imageSize(4096,3072,source.pixelsPerInch,.nearest).apply(to:&source);let doc=CraftNSDocument(model:source),s=doc.store;defer{s.cancelTransform();s.renderTask?.cancel();doc.updateChangeCount(.changeCleared);doc.close()};select(s);s.beginTransform();let session=try XCTUnwrap(s.selectionTransform),draft=try XCTUnwrap(s.transformDraft);for i in 1...20{var next=draft;next.selectionQuad![0].x+=Double(i)*5;s.updateTransform(next)};await SelectedPixelTransformWorkflowTests().settle(session);XCTAssertNotNil(session.pixelPreview);XCTAssertEqual(session.pixelPreview?.image.width,1024);XCTAssertNil(session.error);XCTAssertEqual(s.document,source);XCTAssertTrue(s.session.undoStack.isEmpty);try doc.read(from:NativeArchive.encodeChunked(source),ofType:CraftNSDocument.nativeType);XCTAssertTrue(session.closed)
  }
  @MainActor func testZoomedLargeLayerTransformPreviewFollowsTheViewportAndMatchesCommit() async throws {
    let side = Surface.maxDimension
    let red = Pixel(1, 0, 0)
    var pixels = try Surface(width: side, height: side, fill: .white)
    for y in 149_970..<149_990 {
      for x in 149_970..<149_990 { pixels.setPixel(x: x, y: y, red) }
    }
    let layer = Layer(name: "Owned red stamp", content: .raster(pixels))
    var source = try CraftDocument(width: side, height: side)
    source.layers = [layer]
    source.activeLayerID = layer.id
    let store = EditorStore(document: source)
    defer { store.cancelTransform(); store.renderTask?.cancel(); store.geometryTask?.cancel() }
    store.updateViewport(size: CGSize(width: 180, height: 160), backingScale: 1)
    store.setZoom(1, center: true)
    store.beginTransform()
    let session = try XCTUnwrap(store.selectionTransform)
    let draft = try XCTUnwrap(store.transformDraft)
    let move = Transform2D.translation(37, -21)
    let moved = draft.selectionApplying(move)
    guard try moved.selectionProjection.affineValue() == move else {
      return XCTFail("A whole-pixel move at maximum extent must retain exact unit coefficients.")
    }
    store.updateTransform(moved)
    await SelectedPixelTransformWorkflowTests().settle(session)

    let first = try XCTUnwrap(session.pixelPreview)
    XCTAssertNil(session.error)
    XCTAssertEqual(first.documentRegion, store.transformViewportRequest?.region)
    XCTAssertEqual(first.image.width, 180)
    XCTAssertEqual(first.image.height, 160)
    XCTAssertTrue(store.session.undoStack.isEmpty)
    XCTAssertEqual(store.document, source)
    let before = (try XCTUnwrap(first.image.dataProvider?.data) as Data).count
    XCTAssertEqual(before, 180 * 160 * 4)

    store.pan = CGSize(width: 19, height: 11)
    store.setZoom(2, center: false)
    store.updateViewport(size: CGSize(width: 198, height: 168), backingScale: 1)
    await SelectedPixelTransformWorkflowTests().settle(session)
    let preview = try XCTUnwrap(session.pixelPreview)
    let request = try XCTUnwrap(store.transformViewportRequest)
    let region = try XCTUnwrap(preview.documentRegion)
    XCTAssertNotEqual(region, first.documentRegion)
    XCTAssertEqual(region, request.region)
    XCTAssertEqual(preview.image.width, request.width)
    XCTAssertEqual(preview.image.height, request.height)
    XCTAssertEqual(store.layerCollectionTransformState["previewRegion"] as? [String: Int], [
      "x": region.x, "y": region.y, "width": region.width, "height": region.height,
    ])

    store.commitTransform()
    let commit = try XCTUnwrap(session.commitTask)
    await commit.value
    XCTAssertNil(session.error)
    XCTAssertFalse(store.geometryBusy)
    XCTAssertEqual(store.session.undoStack.count, 1)
    let expected = try RasterViewportPreview(store.document, request: request).imageSamples(request)
    let displayed = try ColorManagement.displayImage(expected, in: store.document)
    XCTAssertEqual(preview.image.dataProvider?.data as Data?, displayed.dataProvider?.data as Data?)
    let stampX = 149_980 + 37 - region.x, stampY = 149_980 - 21 - region.y
    XCTAssertTrue(region.contains(149_980 + 37, 149_980 - 21))
    XCTAssertEqual(expected.pixel(x: stampX, y: stampY), red)
    let undone = await store.undo()
    XCTAssertTrue(undone)
    XCTAssertEqual(store.document, source)
  }

  func testLargeTransformViewportMatchesFeatheredMasksAndSmartObjectGroups() throws {
    let side = Surface.maxDimension
    let origin = side / 2 - 40
    let world = Double(origin)
    let local = Transform2D.translation(-world, -world)
    let place = Transform2D.translation(world, world)
    let axis = ProjectiveTransform(place * .scale(0.75, 1.25) * local)
    let affine = ProjectiveTransform(place * .rotation(18) * .scale(1.12, 0.91) * local)
    let perspective = try ProjectiveTransform([1.08, 0.18, 10, 0.11, 0.95, 7, 0.003, -0.001, 1])
      .preceded(by: local).followed(by: place)
    let region = IntRect(x: origin + 13, y: origin + 16, width: 51, height: 39)
    let request = try RasterPreviewRequest(region: region, width: region.width, height: region.height)
    let source = try Surface(width: 83, height: 73).compositingPixels(
      in: .init(x: 0, y: 0, width: 83, height: 73)
    ) { x, y, _ in
      let red = Float((x * 3 + y * 19) % 51) / 50
      let green = Float((x * 23 + y * 11) % 37) / 36
      let blue = Float((x * 43 + y * 7) % 89) / 88
      return Pixel(red, green, blue, Float((x + y) % 13 + 1) / 13)
    }
    let coverage = try Surface(width: 52, height: 43).compositingPixels(
      in: .init(x: 0, y: 0, width: 52, height: 43)
    ) { x, y, _ in
      let level = Float((x * 11 + y * 19) % 47) / 46
      return Pixel(level, level, level)
    }
    let group = Layer(name: "Feathered mask group", content: .group(.init(passThrough: false)))
    var pixel = Layer(name: "Pixel mask", content: .raster(source))
    pixel.parentID = group.id
    pixel.x = origin
    pixel.y = origin
    pixel.mask = coverage
    var properties = MaskProperties()
    properties.transform = .translation(11, 5)
    properties.outside = 0.28
    properties.inverted = true
    properties.density = 0.81
    properties.feather = 7.5
    pixel.maskProperties = properties

    var smart = Layer(name: "Smart Object with vector mask", content: .raster(source))
    smart.parentID = group.id
    smart.x = origin + 21
    smart.y = origin + 8
    smart.opacity = 0.77
    smart.smartObject = try SmartObject(fileName: "Owned texture.png", mediaType: "image/png",
      data: RasterIO.encoded(source), width: source.width, height: source.height)
    var vector = VectorMask(path: VectorPath(components: [.init(knots: [
      PathKnot(PathPoint(world + 25, world + 11), outgoing: PathPoint(world + 53, world + 7)),
      PathKnot(PathPoint(world + 73, world + 31), incoming: PathPoint(world + 72, world + 4)),
      PathKnot(PathPoint(world + 49, world + 70), outgoing: PathPoint(world + 24, world + 73)),
      PathKnot(PathPoint(world + 19, world + 48))
    ], closed: true)], inverted: true))
    vector.density = 0.89
    vector.feather = 3.5
    smart.vectorMask = vector

    var base = try CraftDocument(width: side, height: side)
    base.layers = [pixel, smart, group]
    base.activeLayerID = group.id
    for linked in [true, false] {
      var document = base
      document.layers[0].maskProperties?.linked = linked
      document.layers[1].vectorMask?.linked = linked
      if !linked {
        try Command.transformLayers(.init(layerIDs: [smart.id], projection: perspective,
                                          interpolation: .bicubic)).apply(to: &document)
        XCTAssertNotNil(document.layers[1].sourceProjection)
      }
      let viewport = try XCTUnwrap(LayerCollectionTransformViewport(document, layerIDs: [group.id]))
      XCTAssertTrue(viewport.supports(request))
      for (label, transform) in [("axis", axis), ("affine", affine), ("perspective", perspective)] {
        for method in Resampling.allCases {
          let proposed = try viewport.image(request, projection: transform, method: method, copy: false)
          var committed = document
          try Command.transformLayers(.init(layerIDs: [group.id], projection: transform,
                                            interpolation: method)).apply(to: &committed)
          let rendered = try Renderer.composite(committed, region: region).cropped(to: region)
          let expected = try ColorManagement.displayImage(rendered, in: committed)
          let actualBytes = try XCTUnwrap(proposed.image.dataProvider?.data as Data?)
          let expectedBytes = try XCTUnwrap(expected.dataProvider?.data as Data?)
          XCTAssertEqual(proposed.documentRegion, region)
          XCTAssertTrue(actualBytes == expectedBytes, "\(label), \(method), linked masks: \(linked)")
        }
      }
    }
  }

  @MainActor func testWarpedSmartObjectViewportMatchesCommitAndKeepsTheEditableWarp() async throws {
    let side = Surface.maxDimension, origin = side / 2 - 70
    var pixels = try Surface(width: 174, height: 161, fill: Pixel(0.08, 0.31, 0.65, 0.75))
    for y in 30..<140 { for x in 40..<147 where (x + y) % 9 == 0 {
      pixels.setPixel(x: x, y: y, Pixel(0.76, 0.14, 0.17, 0.9))
    } }
    var mask = try Surface(width: 112, height: 109, fill: Pixel(0.62, 0.62, 0.62))
    for y in 25..<75 { for x in 30..<65 { mask.setPixel(x: x, y: y, .black) } }
    var properties = MaskProperties()
    properties.transform = .translation(18, 4)
    properties.inverted = true
    properties.density = 0.85
    properties.feather = 12
    properties.outside = 0.26
    var layer = Layer(name: "Owned split Warp", content: .raster(pixels))
    layer.x = origin; layer.y = origin
    layer.mask = mask; layer.maskProperties = properties
    layer.smartObject = try SmartObject(fileName: "Owned texture.png", mediaType: "image/png",
      data: RasterIO.encoded(pixels), width: pixels.width, height: pixels.height)
    var warp = try WarpDefinition().custom(width: pixels.width, height: pixels.height, columns: 2, rows: 2)
    warp.mesh?.points[24] = .init(103, 69)
    XCTAssertFalse(warp.isIdentity)
    layer.warp = warp
    var source = try CraftDocument(width: side, height: side)
    source.layers = [layer]; source.activeLayerID = layer.id
    let store = EditorStore(document: source)
    defer { store.cancelTransform(); store.renderTask?.cancel(); store.geometryTask?.cancel() }
    store.updateViewport(size: CGSize(width: 103, height: 93), backingScale: 1)
    store.setZoom(2, center: true)
    store.beginTransform()
    var draft = try XCTUnwrap(store.transformDraft)
    XCTAssertFalse(draft.selection)
    XCTAssertNil(store.selectionTransform)
    draft.centerX += 8
    draft.centerY -= 7
    store.updateTransform(draft)
    await store.renderTask?.value
    let preview = try XCTUnwrap(store.canvasRasterPreview)
    let region = try XCTUnwrap(preview.documentRegion)
    XCTAssertEqual(region, store.transformViewportRequest?.region)
    XCTAssertNil(store.renderSnapshot)
    XCTAssertEqual(store.document, source)
    XCTAssertTrue(store.session.undoStack.isEmpty)
    store.commitTransform()
    await (try XCTUnwrap(store.geometryTask)).value
    XCTAssertEqual(store.session.undoStack.count, 1)
    XCTAssertEqual(store.document.layers.first?.warp, warp)
    XCTAssertEqual(store.document.layers.first?.smartObject, layer.smartObject)
    let request = try RasterPreviewRequest(region: region, width: preview.base.width, height: preview.base.height)
    try assertWarpedViewportMatches(.init(preview.base, documentRegion: region), request: request, committed: store.document)
    let undone = await store.undo()
    XCTAssertTrue(undone)
    XCTAssertEqual(store.document, source)

    source.layers[0].maskProperties?.linked = false
    let local = Transform2D.translation(-Double(origin), -Double(origin))
    let perspective = try ProjectiveTransform([1.07, 0.15, 8, 0.11, 0.94, -7, 0.002, -0.001, 1])
      .preceded(by: local).followed(by: .translation(Double(origin), Double(origin)))
    let viewport = try XCTUnwrap(LayerCollectionTransformViewport(source, layerIDs: [layer.id]))
    let offCenter = IntRect(x: origin + 33, y: origin + 81, width: 97, height: 44)
    let projectiveRequest = try RasterPreviewRequest(region: offCenter, width: 97, height: 44)
    XCTAssertTrue(viewport.supports(projectiveRequest))
    let perspectivePreview = try viewport.image(projectiveRequest, projection: perspective, method: .bilinear, copy: false)
    var committed = source
    try Command.transformLayers(.init(layerIDs: [layer.id], projection: perspective,
                                       interpolation: .bilinear)).apply(to: &committed)
    XCTAssertEqual(committed.layers[0].warpsLinkedPixelMask, false)
    XCTAssertNotNil(committed.layers[0].sourceProjection)
    try assertWarpedViewportMatches(perspectivePreview, request: projectiveRequest, committed: committed)
  }

  private func assertWarpedViewportMatches(_ preview: SelectedPixelTransformPreviewImage,
    request: RasterPreviewRequest, committed: CraftDocument, file: StaticString = #filePath, line: UInt = #line) throws {
    let rendered = try Renderer.composite(committed, region: request.region).cropped(to: request.region)
    let local = IntRect(x: 0, y: 0, width: request.region.width, height: request.region.height)
    let reduced = try rendered.reducedPreview(in: local, width: request.width, height: request.height)
    let expected = try ColorManagement.displayImage(reduced, in: committed)
    XCTAssertEqual(preview.documentRegion, request.region, file: file, line: line)
    XCTAssertEqual(preview.image.dataProvider?.data as Data?, expected.dataProvider?.data as Data?, file: file, line: line)
  }

  func testProjectiveOwnedOutputsCapturedForIndependentRGBAReader()throws {
    let matrices:[[Double]]=[[1,0.1,2,0.05,1,1,0.01,0.005,1],[1,0,3,0,1,2,0.02,0,1],[1,0.2,-1,0,1,2,0,0.01,1],[1,0,1,0.1,1,-2,-0.005,0.002,1]];var rows:[[String:Any]]=[]
    for smart in [false,true]{for matrix in matrices{var d=try CraftDocument(width:20,height:16),a=Layer(name:"A",content:.raster(try Surface(width:3,height:2,fill:Pixel(1,0,0)))),b=Layer(name:"B",content:.raster(try Surface(width:4,height:3,fill:Pixel(0,0,1))));a.x=2;a.y=3;b.x=9;b.y=6;if smart{a.smartObject=try SmartObject(fileName:"owned.png",mediaType:"image/png",data:Data([1,2,3]),width:3,height:2);var mask=try Surface(width:3,height:2,fill:.black);for y in 0..<2{for x in 0..<2{mask.setPixel(x:x,y:y,.white)}};a.mask=mask;a.maskProperties=MaskProperties()};d.layers=[a,b];d.activeLayerID=b.id;try Command.transformLayers(.init(layerIDs:d.layers.map(\.id),projection:ProjectiveTransform(matrix),interpolation:.nearest)).apply(to:&d);let out=try Renderer.render(d).surface;var rgba:[Int]=[];for y in 0..<16{for x in 0..<20{let p=out.pixel(x:x,y:y);rgba += [p.r,p.g,p.b,p.a].map{Int((unit($0)*255).rounded())}}};rows.append(["matrix":matrix,"smartMasked":smart,"rgba":rgba])}}
    if let path=ProcessInfo.processInfo.environment["PHOTATO_TEST_CAPTURE_DIR"]{let dir=URL(fileURLWithPath:path);try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true);try JSONSerialization.data(withJSONObject:["width":20,"height":16,"rows":rows],options:.sortedKeys).write(to:dir.appendingPathComponent("projective-layer-transform-analytical.json"))}
  }
}
