import AppKit
import XCTest
@testable import PhotoCraftCore
@testable import PhotoCraftImaging
@testable import PhotoCraft

final class PagedShapeBlurWorkflowTests: XCTestCase {
  @MainActor func testLargeShapeBlurCanPreviewAndCommitNativeAndHTTPOnRasterAndSmartLayers() async throws {
    let limit = Surface.maxDimension
    let center = limit / 2
    var initial = try CraftDocument(width: limit, height: limit, depth: .u16)
    var pixels = try Surface(width: limit, height: limit, depth: .u16, fill: .white)
    pixels.setPixel(x: center, y: center, .black)
    initial.layers[0].content = .raster(pixels)
    let path = VectorPath(components: [.init(knots: [PathPoint(0, 0), .init(1, 0), .init(1, 1), .init(0, 1)]
      .map { PathKnot($0) }, closed: true)])
    let shape = ShapePreset(name: "Owned square", path: path)
    let library = ShapeLibrary()
    try library.add(shape)
    var smart = initial
    try SmartObjectIO.convert(in: initial, selected: [initial.layers[0].id]).apply(to: &smart)
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      for source in [initial, smart] {
        let id = source.layers[0].id
        let native = EditorStore(document: source, shapes: library)
        defer { native.renderTask?.cancel(); native.cancelFilter() }
        native.updateViewport(size: CGSize(width: 360, height: 240), backingScale: 1)
        XCTAssertTrue(native.canBeginFilterKind(.shapeBlur))
        native.beginFilter(.shapeBlur)
        let model = ClassicDetailWorkspace()
        native.classicDetailWorkspace = model
        await model.prepare(document: source, draft: try XCTUnwrap(native.filterDraft))
        XCTAssertTrue(model.ready, model.error ?? "")
        try model.chooseShape(shape)
        model.update { $0.classicDetail?.radius = 5 }
        await model.task?.value
        XCTAssertTrue(model.ready, model.error ?? "")
        XCTAssertEqual(model.image?.width, 2048)
        XCTAssertEqual(native.document, source)
        let filter = model.filter
        native.filterDraft?.filter = filter
        model.close()
        native.commitFilter()
        await native.geometryTask?.value
        XCTAssertNil(native.error)
        XCTAssertEqual(native.session.undoStack.count, 1)
        native.renderTask?.cancel()

        shared.store.session = EditorSession(document: source)
        shared.store.updateViewport(size: CGSize(width: 360, height: 240), backingScale: 1)
        try service.share(shared)
        let status = try await helper.edit(service, shared, "filter.apply",
          ["layerID": id.uuidString, "filter": filter.apiState], timeout: 45)
        XCTAssertEqual(status, 200)
        shared.store.renderTask?.cancel()

        if source.layers[0].smartObject != nil {
          let apiLayer = shared.store.document.layers[0]
          XCTAssertEqual(apiLayer.content, source.layers[0].content)
          XCTAssertEqual(apiLayer.smartFilters?.filters.map(\.filter), [filter])
          let apiResult = try SmartFilterEngine.renderedLayer(apiLayer, in: shared.store.document)
          let nativeResult = try SmartFilterEngine.renderedLayer(native.document.layers[0], in: native.document)
          XCTAssertEqual(apiResult.content, nativeResult.content)
        } else {
          XCTAssertEqual(shared.store.document, native.document)
        }
        let displayed = try SmartFilterEngine.renderedLayer(native.document.layers[0], in: native.document)
        guard case .raster(let result) = displayed.content else { return XCTFail("Expected a rendered layer") }
        let sample = result.pixel(x: center - displayed.x, y: center - displayed.y)
        XCTAssertGreaterThan(sample.r, 0.98)
        XCTAssertLessThan(sample.r, 1)
        let undo = try await helper.edit(service, shared, "history.undo", timeout: 45)
        XCTAssertEqual(undo, 200)
        XCTAssertEqual(shared.store.document, source)
      }
    }
  }

  @MainActor func testActualPixelShapeBlurPreviewMatchesCommitAndPansWithoutEditing() async throws {
    let size = CGSize(width: 360, height: 240)
    let width = 4097, height = 3073
    var document = try CraftDocument(width: width, height: height, depth: .u16)
    var source = try Surface(width: width, height: height, depth: .u16, fill: .white)
    source.setPixel(x: width / 2, y: height / 2, .black)
    source.setPixel(x: width - 23, y: 16, Pixel(0.1, 0.3, 0.8))
    document.layers[0].content = .raster(source)
    let store = EditorStore(document: document)
    let model = ClassicDetailWorkspace()
    let preview = model.shapePreview
    defer { model.close(); store.renderTask?.cancel(); store.cancelFilter() }
    store.beginFilter(.shapeBlur)
    let draft = try XCTUnwrap(store.filterDraft)
    preview.updateViewport(size: size, backingScale: 2)
    await model.prepare(document: document, draft: draft)
    await preview.task?.value
    XCTAssertTrue(model.ready, model.error ?? "")
    XCTAssertEqual(preview.viewport.resolvedZoom, 1)
    let first = try XCTUnwrap(preview.detail)
    XCTAssertTrue((720...721).contains(first.request.width))
    XCTAssertTrue((480...481).contains(first.request.height))
    XCTAssertEqual(first.request.width, first.request.region.width)
    XCTAssertEqual(first.request.height, first.request.region.height)
    XCTAssertEqual(preview.rect(for: first.request.region).size.width * 2, Double(first.image.width))

    var edited = document
    try draft.command(in: document).apply(to: &edited)
    let filtered = try Renderer.composite(edited)
    let original = try Renderer.composite(document)
    func pixels(_ surface: Surface, in region: IntRect) throws -> Data? {
      try ColorManagement.displayImage(surface.cropped(to: region), in: document).dataProvider?.data as Data?
    }
    XCTAssertEqual(first.image.dataProvider?.data as Data?, try pixels(filtered, in: first.request.region))

    model.preview = false
    await preview.task?.value
    let before = try XCTUnwrap(preview.detail)
    XCTAssertEqual(before.request, first.request)
    XCTAssertEqual(before.image.dataProvider?.data as Data?, try pixels(original, in: before.request.region))
    XCTAssertNotEqual(before.image.dataProvider?.data as Data?, first.image.dataProvider?.data as Data?)

    preview.stepZoom(inward: true)
    XCTAssertEqual(preview.viewport.resolvedZoom, 2)
    preview.move(by: CGSize(width: -1_000_000, height: 1_000_000))
    preview.setZoom(1)
    preview.move(by: CGSize(width: -1_000_000, height: 1_000_000))
    model.preview = true
    await preview.task?.value
    let edge = try XCTUnwrap(preview.detail)
    XCTAssertEqual(edge.request.region.x + edge.request.region.width, width)
    XCTAssertEqual(edge.request.region.y, 0)
    XCTAssertNotEqual(edge.request, first.request)
    XCTAssertEqual(edge.image.dataProvider?.data as Data?, try pixels(filtered, in: edge.request.region))

    let report = try XCTUnwrap(model.apiState["viewport"] as? [String: Any])
    XCTAssertEqual(report["zoom"] as? Double, 1)
    let detail = try XCTUnwrap(report["detail"] as? [String: Int])
    XCTAssertEqual(detail["pixelWidth"], edge.request.region.width)
    XCTAssertNoThrow(try JSONSerialization.data(withJSONObject: model.apiState))
    preview.fitImage()
    XCTAssertNil(preview.detail)
    XCTAssertTrue(preview.fit)
    XCTAssertEqual(store.document, document)
    XCTAssertTrue(store.session.undoStack.isEmpty)
  }

  @MainActor func testPagedShapeBlurPaintsVisibleDraftBeforeFullComposite() async throws {
    let width = 4097, height = 3073
    var document = try CraftDocument(width: width, height: height, depth: .u16)
    var layer = try Surface(width: width, height: height, depth: .u16, fill: Pixel(0.35, 0.56, 0.72))
    for y in 1503..<1559 {
      for x in 1928..<2160 {
        layer.setPixel(x: x, y: y, x < 2048 ? Pixel(0.65, 0.32, 0.1) : Pixel(0.33, 0.12, 0.78))
      }
    }
    layer.setPixel(x: 4085, y: 12, .black)
    document.layers[0].content = .raster(layer)
    let draft = FilterDraft(id: document.layers[0].id, filter: RasterFilter(.shapeBlur))
    let viewport = ShapeBlurPreview()
    defer { viewport.close() }
    viewport.prepare(document, showFiltered: true)
    viewport.updateViewport(size: CGSize(width: 240, height: 200), backingScale: 2)
    let clock = ContinuousClock()
    let start = clock.now
    viewport.beginRender(document: document, draft: draft)
    await viewport.task?.value
    let first = try XCTUnwrap(viewport.detail)
    let firstTime = start.duration(to: clock.now)
    XCTAssertTrue(first.regional)
    XCTAssertEqual(viewport.apiState["detailSource"] as? String, "region")
    XCTAssertEqual(first.image.width, first.request.region.width)

    viewport.move(by: CGSize(width: -1_000_000, height: 1_000_000))
    await viewport.task?.value
    let edge = try XCTUnwrap(viewport.detail)
    XCTAssertTrue(edge.regional)
    XCTAssertEqual(edge.request.region.x + edge.request.region.width, width)
    XCTAssertEqual(edge.request.region.y, 0)
    viewport.show(false)
    await viewport.task?.value
    let original = try XCTUnwrap(viewport.detail)
    XCTAssertEqual(original.request, edge.request)
    let originalSurface = try Renderer.composite(document)
    let originalImage = try ColorManagement.displayImage(edge.request.reducing(originalSurface), in: document)
    XCTAssertEqual(original.image.dataProvider?.data as Data?, originalImage.dataProvider?.data as Data?)

    let fullStart = clock.now
    var edited = document
    try draft.command(in: document).apply(to: &edited)
    let composite = try Renderer.composite(edited)
    let overview = try RasterPreviewRequest.overview(width: width, height: height)
    _ = try ColorManagement.displayImage(overview.reducing(composite), in: document)
    let fullTime = fullStart.duration(to: clock.now)
    print("Shape Blur visible first: \(firstTime). Full filter and overview: \(fullTime).")

    for detail in [first, edge] {
      let expected = try ColorManagement.displayImage(detail.request.reducing(composite), in: document)
      XCTAssertEqual(detail.image.dataProvider?.data as Data?, expected.dataProvider?.data as Data?)
    }

    viewport.show(true)
    viewport.updateSources(document: document, edited: composite, original: originalSurface)
    await viewport.task?.value
    XCTAssertEqual(viewport.apiState["detailSource"] as? String, "composite")
    XCTAssertEqual(viewport.detail?.image.dataProvider?.data as Data?, edge.image.dataProvider?.data as Data?)

    // Exercise the other compositor above its paging boundary without
    // allocating a fully populated maximum-size fixture.
    let limit = Surface.maxDimension
    var large = try CraftDocument(width: limit, height: limit, depth: .f32)
    var linear = try Surface(width: limit, height: limit, depth: .f32, fill: Pixel(0.21, 0.34, 0.55),
      colorEncoding: .linearRGB)
    linear.setLinearPixel(x: limit / 2, y: limit / 2, Pixel(0.4, 0.9, 0.2))
    large.layers[0].content = .raster(linear)
    let largeDraft = FilterDraft(id: large.layers[0].id, filter: RasterFilter(.shapeBlur))
    viewport.prepare(large, showFiltered: true)
    viewport.beginRender(document: large, draft: largeDraft)
    await viewport.task?.value
    let sparse = try XCTUnwrap(viewport.detail)
    XCTAssertTrue(sparse.regional)
    var largeCommit = large
    try largeDraft.command(in: large).apply(to: &largeCommit)
    let expectedSparse = try ColorManagement.displayImage(sparse.request.reducing(Renderer.composite(largeCommit)),
      in: large)
    XCTAssertEqual(sparse.image.dataProvider?.data as Data?, expectedSparse.dataProvider?.data as Data?)
  }

  @MainActor func testSelectedShapeBlurShowsVisiblePixelsBeforeCompositing() async throws {
    let width = 4097, height = 2053
    let centerX = width / 2, centerY = height / 2
    var document = try CraftDocument(width: width, height: height, depth: .u16)
    var pixels = try Surface(width: width, height: height, depth: .u16, fill: .white)
    for y in (centerY - 8)..<(centerY + 8) {
      for x in (centerX - 8)..<(centerX + 8) {
        pixels.setPixel(x: x, y: y, x < centerX ? Pixel(0.15, 0.24, 0.87) : Pixel(0.75, 0.23, 0.12))
      }
    }
    document.layers[0].content = .raster(pixels)
    let selection = IntRect(x: centerX, y: centerY - 12, width: 26, height: 25)
    let mask = try SelectionMask.sampledCoverage(width: width, height: height, regions: [selection]) { x, y in
      if y == centerY { return 0 }
      return x == centerX ? 96 : 255
    }
    XCTAssertFalse(mask.isPaged)
    document.setCoverageSelection(mask)
    let draft = FilterDraft(id: document.layers[0].id, filter: RasterFilter(.shapeBlur))
    let viewport = ShapeBlurPreview()
    defer { viewport.close() }
    viewport.prepare(document, showFiltered: true)
    viewport.updateViewport(size: CGSize(width: 160, height: 128), backingScale: 2)
    let clock = ContinuousClock()
    let start = clock.now
    viewport.beginRender(document: document, draft: draft)
    await viewport.task?.value
    let preview = try XCTUnwrap(viewport.detail)
    let firstTime = start.duration(to: clock.now)
    XCTAssertTrue(preview.regional)
    XCTAssertTrue(preview.request.region.contains(centerX, centerY))
    XCTAssertEqual(viewport.apiState["detailSource"] as? String, "region")

    let fullStart = clock.now
    var edited = document
    try draft.command(in: document).apply(to: &edited)
    let composite = try Renderer.composite(edited)
    let fullTime = fullStart.duration(to: clock.now)
    let expected = try ColorManagement.displayImage(preview.request.reducing(composite), in: document)
    XCTAssertEqual(preview.image.dataProvider?.data as Data?, expected.dataProvider?.data as Data?)
    XCTAssertEqual(edited.selectionMask, document.selectionMask)
    let original = try ColorManagement.displayImage(preview.request.reducing(Renderer.composite(document)), in: document)
    XCTAssertNotEqual(preview.image.dataProvider?.data as Data?, original.dataProvider?.data as Data?)
    viewport.show(false)
    await viewport.task?.value
    XCTAssertEqual(viewport.detail?.image.dataProvider?.data as Data?, original.dataProvider?.data as Data?)
    print("Selected Shape Blur visible first: \(firstTime). Full filter and composite: \(fullTime).")
  }

  @MainActor func testTransparentShapeBlurPreviewMatchesNormalCompositeAtEveryRGBDepth() async throws {
    let limit = Surface.maxDimension
    let dimensions: [(Int, Int, PixelDepth, Float)] = [
      (limit, limit, .u8, 0.67), (limit, limit, .u16, 1),
      (limit, limit, .f32, 0.55), (4097, 2053, .u16, 0.85),
    ]
    for (width, height, depth, opacity) in dimensions {
      let x = width / 2, y = height / 2
      let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
      var document = try CraftDocument(width: width, height: height, depth: depth)
      var pixels = try Surface(width: width, height: height, depth: depth,
        fill: Pixel(0.35, 0.46, 0.72, 0.4), colorEncoding: encoding)
      for (dx, sample) in [(-2, Pixel(0.65, 0.32, 0.12, 0.8)),
        (-1, Pixel(0.87, 0.13, 0.56, 0)), (0, Pixel(0.33, 0.23, 0.65)),
        (2, Pixel(0.29, 0.63, 0.20, 0.2))] {
        if depth == .f32 { pixels.setLinearPixel(x: x + dx, y: y, sample) }
        else { pixels.setPixel(x: x + dx, y: y, sample) }
      }
      document.layers[0].opacity = opacity
      document.layers[0].content = .raster(pixels)
      // Keep the selection and transparency lock in the nonopaque large cases.
      if width == limit {
        document.selection = IntRect(x: x - 16, y: y - 14, width: 32, height: 28)
        document.layers[0].protection = [.transparency]
      }
      let draft = FilterDraft(id: document.layers[0].id, filter: RasterFilter(.shapeBlur))
      let viewport = ShapeBlurPreview()
      defer { viewport.close() }
      viewport.prepare(document, showFiltered: true)
      viewport.updateViewport(size: CGSize(width: 128, height: 96), backingScale: 2)
      viewport.beginRender(document: document, draft: draft)
      await viewport.task?.value
      let filtered = try XCTUnwrap(viewport.detail, "Missing early preview at \(depth)")
      XCTAssertTrue(filtered.regional)
      XCTAssertEqual(viewport.apiState["detailSource"] as? String, "region")

      var edited = document
      try draft.command(in: document).apply(to: &edited)
      let composite = try Renderer.composite(edited)
      let expected = try ColorManagement.displayImage(filtered.request.reducing(composite), in: document)
      XCTAssertEqual(filtered.image.dataProvider?.data as Data?, expected.dataProvider?.data as Data?, "\(depth)")

      viewport.show(false)
      await viewport.task?.value
      let original = try XCTUnwrap(viewport.detail)
      XCTAssertTrue(original.regional)
      XCTAssertEqual(original.request, filtered.request)
      let unedited = try ColorManagement.displayImage(original.request.reducing(Renderer.composite(document)), in: document)
      XCTAssertEqual(original.image.dataProvider?.data as Data?, unedited.dataProvider?.data as Data?, "\(depth)")
      XCTAssertNotEqual(original.image.dataProvider?.data as Data?, filtered.image.dataProvider?.data as Data?, "\(depth)")
    }
  }

  @MainActor func testPagedRGB16ShapeBlurWaitsWhenRemoteAlphaCanChangeOpaqueComposition() async throws {
    let limit = Surface.maxDimension
    var document = try CraftDocument(width: limit, height: limit, depth: .u16)
    // A one-word alpha deficit away from the viewport can round away after blur.
    var pixels = try Surface(width: limit, height: limit, depth: .u16, fill: Pixel(1.0 / 65535, 0.4, 0.7))
    pixels.setPixel(x: 29, y: 30, Pixel(0.9, 0.8, 0.5, 65534.0 / 65535))
    document.layers[0].content = .raster(pixels)
    let draft = FilterDraft(id: document.layers[0].id, filter: RasterFilter(.shapeBlur))
    let viewport = ShapeBlurPreview()
    defer { viewport.close() }
    viewport.prepare(document, showFiltered: true)
    viewport.updateViewport(size: CGSize(width: 80, height: 64), backingScale: 1)
    viewport.beginRender(document: document, draft: draft)
    await viewport.task?.value
    XCTAssertNil(viewport.detail, "The RGB16 Normal pass and opaque passthrough differ here")
    XCTAssertNil(viewport.detailError)

    let before = try Renderer.composite(document)
    viewport.show(false)
    await viewport.task?.value
    let original = try XCTUnwrap(viewport.detail)
    XCTAssertTrue(original.regional)
    let expectedOriginal = try ColorManagement.displayImage(original.request.reducing(before), in: document)
    XCTAssertEqual(original.image.dataProvider?.data as Data?, expectedOriginal.dataProvider?.data as Data?)

    var edited = document
    try draft.command(in: document).apply(to: &edited)
    let after = try Renderer.composite(edited)
    XCTAssertTrue(try after.isOpaque())
    viewport.updateSources(document: document, edited: after, original: before)
    viewport.show(true)
    await viewport.task?.value
    let actual = try XCTUnwrap(viewport.detail)
    XCTAssertFalse(actual.regional)
    let expected = try ColorManagement.displayImage(actual.request.reducing(after), in: document)
    XCTAssertEqual(actual.image.dataProvider?.data as Data?, expected.dataProvider?.data as Data?)
  }

  @MainActor func testStackedShapeBlurPreviewsTheSelectedRasterWithLayersAboveAndBelow() async throws {
    let limit = Surface.maxDimension
    let fixtures: [(Int, Int, PixelDepth)] = [(limit, limit, .u8), (4097, 2053, .u16), (limit, limit, .f32)]
    for (width, height, depth) in fixtures {
      let x = width / 2, y = height / 2
      let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
      var base = try Surface(width: width, height: height, depth: depth,
        fill: Pixel(0.15, 0.5, 0.78), colorEncoding: encoding)
      base.setPixel(x: 1, y: 1, Pixel(0.15, 0.5, 0.78, 0.6))
      var pixels = try Surface(width: width, height: height, depth: depth,
        fill: Pixel(0.75, 0.46, 0.18, 0.67), colorEncoding: encoding)
      for column in (x - 3)..<x { pixels.setPixel(x: column, y: y, Pixel(0.16, 0.54, 0.22, 0.32)) }
      pixels.setPixel(x: x, y: y, Pixel(0.8, 0.35, 0.15, 0))
      var target = Layer(name: "Shape Blur target", content: .raster(pixels))
      target.opacity = 0.86
      let upperWidth = depth == .f32 ? width : 52
      let upperHeight = depth == .f32 ? height : 57
      let upper = try Surface(width: upperWidth, height: upperHeight, depth: depth,
        fill: Pixel(0.15, 0.58, 0.18, 0.39), colorEncoding: encoding)
      var top = Layer(name: "Overlaid colour", content: .raster(upper))
      top.opacity = 129 / 255
      if depth != .f32 { top.x = x - 14; top.y = y - 18 }
      var document = try CraftDocument(width: width, height: height, depth: depth)
      document.layers = [Layer(name: "Backdrop", content: .raster(base)), target, top]
      document.activeLayerID = target.id
      document.selection = IntRect(x: x - 1, y: y - 16, width: 29, height: 27)
      let draft = FilterDraft(id: target.id, filter: RasterFilter(.shapeBlur))

      let viewport = ShapeBlurPreview()
      defer { viewport.close() }
      viewport.prepare(document, showFiltered: true)
      viewport.updateViewport(size: CGSize(width: 156, height: 104), backingScale: 2)
      viewport.beginRender(document: document, draft: draft)
      await viewport.task?.value
      let early = try XCTUnwrap(viewport.detail, "The \(depth) stack has a regional preview")
      XCTAssertTrue(early.regional)
      XCTAssertEqual(viewport.apiState["detailSource"] as? String, "region")
      var committed = document
      try draft.command(in: document).apply(to: &committed)
      let composite = try Renderer.composite(committed)
      let expected = try ColorManagement.displayImage(early.request.reducing(composite), in: document)
      XCTAssertEqual(early.image.dataProvider?.data as Data?, expected.dataProvider?.data as Data?, "\(depth)")
      let region = early.request.region
      guard case let .raster(output) = committed.layers[1].content else { return XCTFail("Expected edited raster") }
      let replacement = try output.cropped(to: region)
      let patch = try XCTUnwrap(RasterStackPreview.composite(document, region: region, replacing: target.id,
        with: replacement))
      XCTAssertEqual(try patch.rgbaData(depth: .f32, colorEncoding: encoding),
        try composite.cropped(to: region).rgbaData(depth: .f32, colorEncoding: encoding), "\(depth) stored samples")

      viewport.show(false)
      await viewport.task?.value
      let original = try XCTUnwrap(viewport.detail)
      let unedited = try ColorManagement.displayImage(original.request.reducing(Renderer.composite(document)), in: document)
      XCTAssertEqual(original.image.dataProvider?.data as Data?, unedited.dataProvider?.data as Data?, "\(depth)")
      XCTAssertNotEqual(original.image.dataProvider?.data as Data?, early.image.dataProvider?.data as Data?, "\(depth)")
    }
  }

  func testRGB32StackPreviewWaitsWhenRemoteAlphaChangesTheNormalKernel() throws {
    let size = Surface.maxDimension
    let region = IntRect(x: size / 2, y: size / 2, width: 12, height: 9)
    let black = try Surface(width: size, height: size, depth: .f32, fill: .black, colorEncoding: .linearRGB)
    var variable = black
    variable.setLinearPixel(x: 3, y: 7, Pixel(0, 0, 0, 0.7))
    let white = try Surface(width: size, height: size, depth: .f32, fill: .white, colorEncoding: .linearRGB)
    let target = Layer(name: "Base", content: .raster(variable))
    var upper = Layer(name: "Partial opacity", content: .raster(white))
    upper.opacity = 3 / 255
    var document = try CraftDocument(width: size, height: size, depth: .f32)
    document.layers = [target, upper]
    document.activeLayerID = target.id
    let base = try Renderer.composite(document).cropped(to: region)
    let ordinary = try XCTUnwrap(RasterStackPreview.composite(document, region: region, replacing: target.id, with: nil))
    XCTAssertEqual(base, ordinary)

    var opaque = document
    opaque.layers[0].content = .raster(black)
    let other = try Renderer.composite(opaque).cropped(to: region)
    XCTAssertNotEqual(base, other, "Outside alpha changes Normal interpolation inside the viewport")
    let crop = try black.cropped(to: region)
    XCTAssertNil(try RasterStackPreview.composite(document, region: region, replacing: target.id, with: crop))
  }

  @MainActor func testMaskedShapeBlurStackMatchesDenseAndPagedNormalCompositing() async throws {
    let limit = Surface.maxDimension
    let fixtures: [(Int, Int, PixelDepth)] = [(limit, limit, .u8), (limit, limit, .u16), (limit, limit, .f32),
      (4097, 2053, .u8), (4097, 2053, .u16), (4097, 2053, .f32)]
    for (width, height, depth) in fixtures {
      let x = width / 2, y = height / 2
      let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
      let paper = try Surface(width: width, height: height, depth: depth, fill: Pixel(0.21, 0.53, 0.79),
        colorEncoding: encoding)
      var pixels = try Surface(width: width, height: height, depth: depth, fill: Pixel(0.83, 0.36, 0.14, 0.68),
        colorEncoding: encoding)
      var mask = try Surface(width: width, height: height, depth: depth, fill: Pixel(0.48, 0.48, 0.48),
        colorEncoding: encoding)
      for row in (y - 10)..<(y + 10) {
        for column in (x - 9)..<x { pixels.setPixel(x: column, y: row, Pixel(0.11, 0.43, 0.78, 0.36)) }
        mask.setPixel(x: x, y: row, Pixel(0.27, 0.27, 0.27))
      }
      var target = Layer(name: "Masked target", content: .raster(pixels))
      target.opacity = 0.81
      target.mask = mask
      var properties = MaskProperties()
      properties.density = 0.63
      properties.inverted = depth == .u16
      target.maskProperties = properties

      let stripe = try Surface(width: depth == .f32 ? width : 32, height: depth == .f32 ? height : 43,
        depth: depth, fill: Pixel(0.52, 0.21, 0.79, 0.51), colorEncoding: encoding)
      var top = Layer(name: "Masked overlay", content: .raster(stripe))
      if depth != .f32 { top.x = x - 12; top.y = y + 5 }
      top.mask = mask
      top.opacity = 0.77
      properties = MaskProperties()
      properties.linked = false
      properties.transform = .translation(-Double(top.x), -Double(top.y))
      top.maskProperties = properties
      var document = try CraftDocument(width: width, height: height, depth: depth)
      document.layers = [Layer(name: "Unfiltered backdrop", content: .raster(paper)), target, top]
      document.activeLayerID = target.id
      document.selection = IntRect(x: x - 24, y: y - 14, width: 49, height: 32)
      XCTAssertTrue(RasterStackPreview.supports(document))
      var feathered = document
      feathered.layers[1].maskProperties?.feather = 2.5
      XCTAssertTrue(RasterStackPreview.supports(feathered))

      let draft = FilterDraft(id: target.id, filter: RasterFilter(.shapeBlur))
      let viewport = ShapeBlurPreview()
      defer { viewport.close() }
      viewport.prepare(document, showFiltered: true)
      viewport.updateViewport(size: CGSize(width: 142, height: 107), backingScale: 2)
      viewport.beginRender(document: document, draft: draft)
      await viewport.task?.value
      let early = try XCTUnwrap(viewport.detail, "\(width) × \(height) at \(depth)")
      XCTAssertTrue(early.regional)
      var committed = document
      try draft.command(in: document).apply(to: &committed)
      XCTAssertEqual(committed.layers[1].mask, target.mask)
      XCTAssertEqual(committed.layers[1].maskProperties, target.maskProperties)
      XCTAssertEqual(committed.layers[2], document.layers[2])
      let full = try Renderer.composite(committed)
      let expected = try ColorManagement.displayImage(early.request.reducing(full), in: document)
      XCTAssertEqual(early.image.dataProvider?.data as Data?, expected.dataProvider?.data as Data?, "\(width), \(depth)")
      let region = early.request.region
      guard case let .raster(output) = committed.layers[1].content else { return XCTFail("Expected raster output") }
      let patch = try XCTUnwrap(RasterStackPreview.composite(document, region: region, replacing: target.id,
        with: output.cropped(to: region)))
      XCTAssertEqual(try patch.rgbaData(depth: .f32, colorEncoding: encoding),
        try full.cropped(to: region).rgbaData(depth: .f32, colorEncoding: encoding),
        "Exact samples at \(width), \(depth)")
    }
  }

  @MainActor func testSingleMaskedShapeBlurKeepsTheSavedMaskAndMatchesTheComposite() async throws {
    let limit = Surface.maxDimension
    for (width, height) in [(4097, 2053), (limit, limit)] {
      let x = width / 2, y = height / 2
      for depth: PixelDepth in [.u8, .u16, .f32] {
        let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
        var pixels = try Surface(width: width, height: height, depth: depth,
          fill: Pixel(0.237, 0.418, 0.639), colorEncoding: encoding)
        for row in (y - 6)..<(y + 7) {
          for col in (x - 8)..<x { pixels.setPixel(x: col, y: row, Pixel(0.792, 0.362, 0.114)) }
        }
        // Every viewport mask sample is white. The isolated dark sample
        // changes the compositor selected for the full sparse document.
        var mask = try Surface(width: width, height: height, depth: depth,
          fill: Pixel(1, 1, 1), colorEncoding: encoding)
        mask.setPixel(x: 0, y: 0, Pixel(0.27, 0.27, 0.27))
        var target = Layer(name: "Masked image", content: .raster(pixels))
        target.mask = mask
        var document = try CraftDocument(width: width, height: height, depth: depth)
        document.layers = [target]
        document.activeLayerID = target.id
        document.selection = IntRect(x: x - 10, y: y - 10, width: 24, height: 24)
        let draft = FilterDraft(id: target.id, filter: RasterFilter(.shapeBlur))
        let viewport = ShapeBlurPreview()
        defer { viewport.close() }
        viewport.prepare(document, showFiltered: true)
        viewport.updateViewport(size: CGSize(width: 82, height: 59), backingScale: 2)
        viewport.beginRender(document: document, draft: draft)
        await viewport.task?.value
        let early = try XCTUnwrap(viewport.detail, "Single mask at \(width) × \(height) at \(depth)")
        XCTAssertTrue(early.regional)
        let region = early.request.region
        XCTAssertGreaterThan(region.x, 0)
        XCTAssertGreaterThan(region.y, 0)
        var committed = document
        try draft.command(in: document).apply(to: &committed)
        XCTAssertEqual(committed.layers.first?.mask, mask)
        let full = try Renderer.composite(committed)
        let expected = try ColorManagement.displayImage(early.request.reducing(full), in: document)
        XCTAssertEqual(early.image.dataProvider?.data as Data?, expected.dataProvider?.data as Data?)
        guard case let .raster(output) = committed.layers.first?.content else {
          return XCTFail("Expected the edited raster")
        }
        let patch = try XCTUnwrap(RasterStackPreview.composite(document, region: region, replacing: target.id,
          with: output.cropped(to: region)))
        XCTAssertEqual(try patch.rgbaData(depth: .f32, colorEncoding: encoding),
          try full.cropped(to: region).rgbaData(depth: .f32, colorEncoding: encoding))
      }
    }
  }

  func testFlatRasterViewportMatchesEveryPointwiseBlendMode() throws {
    let limit = Surface.maxDimension
    for (width, height) in [(89, 71), (limit, limit)] {
      for depth: PixelDepth in [.u8, .u16, .f32] {
        let x = width / 2, y = height / 2
        let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
        let region = IntRect(x: x - 4, y: y - 3, width: 10, height: 9)
        let base = try Surface(width: width, height: height, depth: depth,
          fill: Pixel(0.19, 0.43, 0.79, 0.75), colorEncoding: encoding)
        let original = try Surface(width: width, height: height, depth: depth,
          fill: Pixel(0.82, 0.31, 0.14, 0.52), colorEncoding: encoding)
        var mask = try Surface(width: width, height: height, depth: depth,
          fill: Pixel(0.68, 0.68, 0.68), colorEncoding: encoding)
        mask.setPixel(x: x, y: y, Pixel(0.21, 0.21, 0.21))
        var target = Layer(name: "Filtered raster", content: .raster(original))
        target.opacity = 0.79
        target.mask = mask
        var properties = MaskProperties()
        properties.density = 0.53
        properties.inverted = depth == .u16
        target.maskProperties = properties

        let stripe = try Surface(width: 7, height: 4, depth: depth,
          fill: Pixel(0.12, 0.89, 0.64, 0.71), colorEncoding: encoding)
        var above = Layer(name: "Translated screen layer", content: .raster(stripe))
        above.x = x - 2
        above.y = y + 1
        above.blendMode = .screen
        above.opacity = 0.67

        var edited = original
        for column in (x - 2)...(x + 1) {
          edited.setPixel(x: column, y: y, Pixel(depth == .f32 ? 1.21 : 0.93, 0.47, 0.53, 0.63))
        }
        let patch = try edited.cropped(to: region)
        var document = try CraftDocument(width: width, height: height, depth: depth)
        document.activeLayerID = target.id
        let background = Layer(name: "Unfiltered backdrop", content: .raster(base))
        for mode in BlendMode.allCases where mode != .dissolve {
          target.blendMode = mode
          document.layers = [background, target, above]
          XCTAssertTrue(RasterStackPreview.supports(document))
          let regional = try XCTUnwrap(RasterStackPreview.composite(document, region: region,
            replacing: target.id, with: patch))
          var committed = document
          committed.layers[1].content = .raster(edited)
          let full = try Renderer.composite(committed)
          XCTAssertEqual(try regional.rgbaData(depth: .f32, colorEncoding: encoding),
            try full.cropped(to: region).rgbaData(depth: .f32, colorEncoding: encoding),
            "\(width), \(depth), \(mode.rawValue)")
        }
        var subpixelMask = document
        subpixelMask.layers[1].maskProperties?.transform = .translation(0.5, 0)
        XCTAssertFalse(RasterStackPreview.supports(subpixelMask))
      }
    }
  }

  @MainActor func testShapeBlurShowsTheEditedBlendInALayeredDocument() async throws {
    let limit = Surface.maxDimension
    for (width, height, depth): (Int, Int, PixelDepth) in [(4097, 2053, .u16), (limit, limit, .f32)] {
      let x = width / 2, y = height / 2
      let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
      let bottom = try Surface(width: width, height: height, depth: depth,
        fill: Pixel(0.78, 0.52, 0.35, 0.88), colorEncoding: encoding)
      var samples = try Surface(width: width, height: height, depth: depth,
        fill: Pixel(0.58, 0.32, 0.82, 0.72), colorEncoding: encoding)
      var mask = try Surface(width: width, height: height, depth: depth,
        fill: Pixel(0.66, 0.66, 0.66), colorEncoding: encoding)
      for row in (y - 7)...(y + 7) {
        for column in (x - 4)...(x + 4) {
          samples.setPixel(x: column, y: row, Pixel(0.21, 0.75, 0.38, 0.61))
        }
        mask.setPixel(x: x, y: row, Pixel(0.28, 0.28, 0.28))
      }
      var target = Layer(name: "Multiply with mask", content: .raster(samples))
      target.blendMode = .multiply
      target.opacity = 0.81
      target.mask = mask
      let accent = try Surface(width: 17, height: 13, depth: depth,
        fill: Pixel(0.23, 0.59, 0.89, 0.48), colorEncoding: encoding)
      var top = Layer(name: "Unfiltered offset accent", content: .raster(accent))
      top.x = x + 3
      top.y = y - 8
      top.blendMode = .difference
      var document = try CraftDocument(width: width, height: height, depth: depth)
      document.layers = [Layer(name: "Paper", content: .raster(bottom)), target, top]
      document.activeLayerID = target.id
      document.selection = IntRect(x: x - 12, y: y - 10, width: 25, height: 21)

      let draft = FilterDraft(id: target.id, filter: RasterFilter(.shapeBlur))
      let viewport = ShapeBlurPreview()
      defer { viewport.close() }
      viewport.prepare(document, showFiltered: true)
      viewport.updateViewport(size: CGSize(width: 96, height: 74), backingScale: 2)
      viewport.beginRender(document: document, draft: draft)
      await viewport.task?.value
      let early = try XCTUnwrap(viewport.detail)
      XCTAssertTrue(early.regional)

      var committed = document
      try draft.command(in: document).apply(to: &committed)
      XCTAssertEqual(committed.layers[1].mask, mask)
      XCTAssertEqual(committed.layers[1].blendMode, .multiply)
      XCTAssertEqual(committed.layers[2], top)
      let full = try Renderer.composite(committed)
      let expected = try ColorManagement.displayImage(early.request.reducing(full), in: document)
      XCTAssertEqual(early.image.dataProvider?.data as Data?, expected.dataProvider?.data as Data?)
      viewport.show(false)
      await viewport.task?.value
      let original = try XCTUnwrap(viewport.detail)
      XCTAssertTrue(original.regional)
      let originalFull = try Renderer.composite(document)
      let originalExpected = try ColorManagement.displayImage(original.request.reducing(originalFull), in: document)
      XCTAssertEqual(original.image.dataProvider?.data as Data?, originalExpected.dataProvider?.data as Data?)
      XCTAssertNotEqual(original.image.dataProvider?.data as Data?, early.image.dataProvider?.data as Data?)
    }
  }

  func testDissolvePreviewKeepsDocumentCoordinatesAcrossOverlappingViews() throws {
    let limit = Surface.maxDimension
    for (width, height) in [(147, 133), (limit, limit)] {
      for depth: PixelDepth in [.u8, .u16, .f32] {
        let x = width / 2, y = height / 2
        let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
        let background = try Surface(width: width, height: height, depth: depth,
          fill: Pixel(0.53, 0.22, 0.68), colorEncoding: encoding)
        let original = try Surface(width: width, height: height, depth: depth,
          fill: Pixel(0.12, 0.71, 0.46, 0.58), colorEncoding: encoding)
        var mask = try Surface(width: width, height: height, depth: depth,
          fill: Pixel(0.72, 0.72, 0.72), colorEncoding: encoding)
        for row in (y - 2)...(y + 4) { mask.setPixel(x: x, y: row, Pixel(0.24, 0.24, 0.24)) }
        var target = Layer(name: "Selected raster", content: .raster(original))
        target.mask = mask
        target.opacity = 0.74
        var settings = MaskProperties()
        settings.density = 0.67
        settings.linked = depth != .u16
        target.maskProperties = settings
        let overlay = try Surface(width: 13, height: 7, depth: depth,
          fill: Pixel(0.92, 0.31, 0.23, 0.63), colorEncoding: encoding)
        var above = Layer(name: "Offset overlay", content: .raster(overlay))
        above.x = x - 3
        above.y = y - 1
        above.opacity = 0.69

        var edited = original
        for row in (y - 2)...(y + 6) {
          for col in (x - 1)...(x + 4) { edited.setPixel(x: col, y: row, Pixel(0.88, 0.55, 0.24, 0.79)) }
        }
        let first = IntRect(x: x - 16, y: y - 13, width: 29, height: 24)
        let second = IntRect(x: x - 6, y: y - 4, width: 22, height: 17)
        let overlap = IntRect(x: second.x, y: second.y, width: 19, height: 15)
        for dissolveTarget in [true, false] {
          target.blendMode = dissolveTarget ? .dissolve : .normal
          above.blendMode = dissolveTarget ? .multiply : .dissolve
          var document = try CraftDocument(width: width, height: height, depth: depth)
          document.layers = [Layer(name: "Backdrop", content: .raster(background)), target, above]
          document.activeLayerID = target.id
          XCTAssertTrue(RasterStackPreview.supports(document))

          var committed = document
          committed.layers[1].content = .raster(edited)
          let projected = try [first, second].map { region in
            let before = try XCTUnwrap(RasterStackPreview.composite(document, region: region,
              replacing: target.id, with: nil))
            let originalSample = try Renderer.composite(document, region: region).cropped(to: region)
            XCTAssertEqual(try before.rgbaData(depth: .f32, colorEncoding: encoding),
              try originalSample.rgbaData(depth: .f32, colorEncoding: encoding))
            let after = try XCTUnwrap(RasterStackPreview.composite(document, region: region,
              replacing: target.id, with: edited.cropped(to: region)))
            let expected = try Renderer.composite(committed, region: region).cropped(to: region)
            XCTAssertEqual(try after.rgbaData(depth: .f32, colorEncoding: encoding),
              try expected.rgbaData(depth: .f32, colorEncoding: encoding), "\(width), \(depth), \(dissolveTarget)")
            return try after.cropped(to: IntRect(x: overlap.x - region.x, y: overlap.y - region.y,
              width: overlap.width, height: overlap.height)).rgbaData(depth: .f32, colorEncoding: encoding)
          }
          XCTAssertEqual(projected[0], projected[1])
          XCTAssertEqual(document.layers[1].maskProperties, settings)
        }
      }
    }
  }

  @MainActor func testShapeBlurDissolveDraftMatchesApplyBeforeAndAfterPanning() async throws {
    let width = 4097, height = 2053
    let x = width / 2, y = height / 2
    let background = try Surface(width: width, height: height, depth: .u16, fill: Pixel(0.25, 0.42, 0.73))
    var samples = try Surface(width: width, height: height, depth: .u16, fill: Pixel(0.72, 0.13, 0.64, 0.47))
    var mask = try Surface(width: width, height: height, depth: .u16, fill: Pixel(0.81, 0.81, 0.81))
    for row in (y - 9)...(y + 9) {
      for col in (x - 8)...x { samples.setPixel(x: col, y: row, Pixel(0.18, 0.86, 0.62, 0.67)) }
      mask.setPixel(x: x + 1, y: row, Pixel(0.27, 0.27, 0.27))
    }
    var target = Layer(name: "Dissolve", content: .raster(samples))
    target.blendMode = .dissolve
    target.mask = mask
    target.opacity = 0.79
    var document = try CraftDocument(width: width, height: height, depth: .u16)
    document.layers = [Layer(name: "Backdrop", content: .raster(background)), target]
    document.activeLayerID = target.id
    document.selection = IntRect(x: x - 15, y: y - 15, width: 31, height: 31)

    let draft = FilterDraft(id: target.id, filter: RasterFilter(.shapeBlur))
    let viewport = ShapeBlurPreview()
    defer { viewport.close() }
    viewport.prepare(document, showFiltered: true)
    viewport.updateViewport(size: CGSize(width: 96, height: 75), backingScale: 2)
    viewport.beginRender(document: document, draft: draft)
    await viewport.task?.value
    let first = try XCTUnwrap(viewport.detail)
    XCTAssertTrue(first.regional)
    viewport.move(by: CGSize(width: 9, height: -5))
    await viewport.task?.value
    let panned = try XCTUnwrap(viewport.detail)
    XCTAssertTrue(panned.regional)
    XCTAssertNotEqual(first.request.region, panned.request.region)

    var committed = document
    try draft.command(in: document).apply(to: &committed)
    XCTAssertEqual(committed.layers[1].mask, mask)
    XCTAssertEqual(committed.layers[1].blendMode, .dissolve)
    let composite = try Renderer.composite(committed)
    for detail in [first, panned] {
      let expected = try ColorManagement.displayImage(detail.request.reducing(composite), in: document)
      XCTAssertEqual(detail.image.dataProvider?.data as Data?, expected.dataProvider?.data as Data?)
    }
  }

  func testRasterPreviewPreservesLegacyQuantizationAtZeroAdjustmentOpacity() throws {
    let pixels = try Surface(width: 5, height: 5, depth: .u16, fill: Pixel(0.42, 0.37, 0.58))
    var target = Layer(name: "Raster", content: .raster(pixels))
    target.blendMode = .dissolve
    var legacy = Layer(name: "Imported adjustment", content: .adjustment(.source(SourceAdjustment(.invert))))
    legacy.opacity = 0
    var document = try CraftDocument(width: 5, height: 5, depth: .u16)
    document.layers = [target, legacy]
    document.activeLayerID = target.id
    XCTAssertFalse(RasterStackPreview.supports(document))
    let quantized = try Renderer.composite(document)
    document.layers[1].visible = false
    XCTAssertTrue(RasterStackPreview.supports(document))
    XCTAssertNotEqual(quantized, try Renderer.composite(document))
  }

  func testHierarchicalViewportPreservesMasksClippingAndLayerOrderAcrossRGBDepths() throws {
    let limit = Surface.maxDimension
    for (width, height) in [(119, 103), (limit, limit)] {
      for depth: PixelDepth in [.u8, .u16, .f32] {
        let x = width / 2, y = height / 2
        let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
        let region = IntRect(x: x - 8, y: y - 5, width: 17, height: 13)
        let background = try Surface(width: width, height: height, depth: depth,
          fill: Pixel(0.28, 0.52, 0.74), colorEncoding: encoding)
        let original = try Surface(width: width, height: height, depth: depth,
          fill: Pixel(0.76, 0.22, 0.19, 0.58), colorEncoding: encoding)
        var mask = try Surface(width: width, height: height, depth: depth,
          fill: Pixel(0.72, 0.72, 0.72), colorEncoding: encoding)
        mask.setPixel(x: x, y: y, Pixel(0.19, 0.19, 0.19))
        var outer = Layer(name: "Pass Through", content: .group(.init()))
        outer.mask = mask
        outer.opacity = 0.77
        var groupMask = MaskProperties()
        groupMask.inverted = true
        groupMask.density = 0.73
        outer.maskProperties = groupMask
        var inner = Layer(name: "Isolated", content: .group(.init(passThrough: false)))
        inner.parentID = outer.id
        inner.opacity = 0.88
        var target = Layer(name: "Selected raster", content: .raster(original))
        target.parentID = inner.id
        target.mask = mask
        let overlay = try Surface(width: 13, height: 9, depth: depth,
          fill: Pixel(0.15, 0.74, 0.58, 0.61), colorEncoding: encoding)
        var clip = Layer(name: "Clipped accent", content: .raster(overlay))
        clip.parentID = inner.id
        clip.x = x - 3
        clip.y = y - 2
        clip.clipped = true
        clip.opacity = 0.69

        var document = try CraftDocument(width: width, height: height, depth: depth)
        document.layers = [Layer(name: "Backdrop", content: .raster(background)), target, clip, inner, outer]
        document.activeLayerID = target.id
        XCTAssertTrue(RasterStackPreview.supports(document))
        var edited = original
        for column in (x - 2)...(x + 2) {
          edited.setPixel(x: column, y: y, Pixel(0.63, 0.48, 0.12, 0.74))
        }
        var committed = document
        committed.layers[1].content = .raster(edited)
        let actual = try XCTUnwrap(RasterStackPreview.composite(document, region: region, replacing: target.id,
          with: edited.cropped(to: region)))
        let expected = width == limit ? try Renderer.composite(committed, region: region) : try Renderer.composite(committed)
        XCTAssertEqual(try actual.rgbaData(depth: .f32, colorEncoding: encoding),
          try expected.cropped(to: region).rgbaData(depth: .f32, colorEncoding: encoding), "\(width), \(depth)")
        let originalPreview = try XCTUnwrap(RasterStackPreview.composite(document, region: region,
          replacing: target.id, with: nil))
        let originalFull = try Renderer.composite(document, region: region).cropped(to: region)
        XCTAssertEqual(try originalPreview.rgbaData(depth: .f32, colorEncoding: encoding),
          try originalFull.rgbaData(depth: .f32, colorEncoding: encoding), "\(width), \(depth)")
        var unsupported = document
        unsupported.layers[4].maskProperties?.transform = .translation(0.5, 0)
        XCTAssertFalse(RasterStackPreview.supports(unsupported))
      }
    }
  }

  func testPositionedPixelMaskViewportMatchesFullLayerAcrossRGBDepths() throws {
    let limit = Surface.maxDimension
    for (width, height) in [(117, 109), (limit, limit)] {
      for depth: PixelDepth in [.u8, .u16, .f32] {
        let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
        let x = width / 2, y = height / 2
        let region = IntRect(x: x - 9, y: y - 7, width: 21, height: 17)
        let bottom = try Surface(width: width, height: height, depth: depth,
          fill: Pixel(0.21, 0.46, 0.72), colorEncoding: encoding)
        let original = try Surface(width: width, height: height, depth: depth,
          fill: Pixel(0.78, 0.19, 0.31, 0.57), colorEncoding: encoding)
        var edited = original
        edited.setPixel(x: x, y: y, Pixel(0.13, 0.69, 0.84, 0.78))
        var mask = try Surface(width: 16, height: 13, depth: depth,
          fill: Pixel(0.75, 0.75, 0.75), colorEncoding: encoding)
        for row in 0..<mask.height {
          mask.setPixel(x: 5, y: row, Pixel(0.25, 0.25, 0.25))
        }
        var target = Layer(name: "Positioned mask", content: .raster(original))
        target.mask = mask
        var properties = MaskProperties()
        properties.linked = false
        properties.transform = .translation(Double(x - 3), Double(y - 4))
        properties.outside = 0.12
        properties.density = 0.83
        properties.inverted = true

        var doc = try CraftDocument(width: width, height: height, depth: depth)
        for feather in [0.0, 3.25] {
          properties.feather = feather
          target.maskProperties = properties
          doc.layers = [Layer(name: "Backdrop", content: .raster(bottom)), target]
          doc.activeLayerID = target.id
          XCTAssertTrue(RasterStackPreview.supports(doc))
          var applied = doc
          applied.layers[1].content = .raster(edited)
          let actual = try XCTUnwrap(RasterStackPreview.composite(doc, region: region, replacing: target.id,
            with: edited.cropped(to: region)))
          let reference = width == limit ? try Renderer.composite(applied, region: region)
            : try Renderer.composite(applied)
          XCTAssertEqual(actual, try reference.cropped(to: region), "\(width), \(depth), \(feather)")
          let before = try XCTUnwrap(RasterStackPreview.composite(doc, region: region,
            replacing: target.id, with: nil))
          XCTAssertNotEqual(before, actual)
        }
      }
    }

    // A disabled mask must leave the paged RGB16 opaque-copy path intact.
    let region = IntRect(x: limit / 2, y: limit / 2, width: 17, height: 13)
    let source = try Surface(width: limit, height: limit, depth: .u16, fill: Pixel(0.31, 0.16, 0.54))
    var target = Layer(name: "Opaque layer with disabled mask", content: .raster(source))
    target.mask = try Surface(width: 9, height: 7, depth: .u16, fill: .black)
    var properties = MaskProperties()
    properties.enabled = false
    properties.transform = .translation(Double(region.x) + 0.5, Double(region.y))
    properties.feather = 4.75
    target.maskProperties = properties
    var doc = try CraftDocument(width: limit, height: limit, depth: .u16)
    doc.layers = [target]
    doc.activeLayerID = target.id
    XCTAssertTrue(RasterStackPreview.supports(doc))
    let actual = try XCTUnwrap(RasterStackPreview.composite(doc, region: region, replacing: target.id,
      with: source.cropped(to: region)))
    XCTAssertEqual(actual, try Renderer.composite(doc).cropped(to: region))

    let accent = try Surface(width: limit, height: limit, depth: .u16, fill: Pixel(0.23, 0.79, 0.64, 0.68))
    doc.layers.append(Layer(name: "Accent above disabled mask", content: .raster(accent)))
    let blended = try XCTUnwrap(RasterStackPreview.composite(doc, region: region, replacing: target.id,
      with: source.cropped(to: region)))
    XCTAssertEqual(blended, try Renderer.composite(doc).cropped(to: region))
  }

  func testSparseFeatherBeyondTheViewportPreservesRGB32OpacityArithmetic() throws {
    let width = Surface.maxDimension, height = width
    let region = IntRect(x: width / 2, y: height / 2, width: 12, height: 9)
    let black = try Surface(width: width, height: height, depth: .f32, fill: .black, colorEncoding: .linearRGB)
    let white = try Surface(width: width, height: height, depth: .f32, fill: .white, colorEncoding: .linearRGB)
    var top = Layer(name: "Upper raster", content: .raster(white))
    top.opacity = 3 / 255
    let base = Layer(name: "Background", content: .raster(black))
    var doc = try CraftDocument(width: width, height: height, depth: .f32)
    doc.layers = [base, top]
    doc.activeLayerID = top.id
    let fullOpacity = try Renderer.composite(doc, region: region).cropped(to: region)
    var translucent = black
    translucent.setLinearPixel(x: width - 60, y: height - 59, Pixel(0, 0, 0, 0.75))
    doc.layers[0].content = .raster(translucent)
    let distantAlpha = try Renderer.composite(doc, region: region).cropped(to: region)
    XCTAssertNotEqual(fullOpacity, distantAlpha)

    doc.layers[0] = base
    doc.layers[0].mask = try Surface(width: 16, height: 13, depth: .f32,
      fill: .black, colorEncoding: .linearRGB)
    var properties = MaskProperties()
    properties.transform = .translation(Double(width - 65), Double(height - 64))
    properties.outside = 1
    properties.feather = 3.25
    doc.layers[0].maskProperties = properties
    XCTAssertTrue(RasterStackPreview.supports(doc))
    let preview = try XCTUnwrap(RasterStackPreview.composite(doc, region: region,
      replacing: top.id, with: white.cropped(to: region)))
    XCTAssertEqual(preview, distantAlpha)
  }

  @MainActor func testShapeBlurShowsAFeatheredPositionedMaskBeforeApply() async throws {
    let width = 4097, height = 2053, x = width / 2, y = height / 2
    let bottom = try Surface(width: width, height: height, depth: .u8, fill: Pixel(0.16, 0.45, 0.69))
    var source = try Surface(width: width, height: height, depth: .u8, fill: Pixel(0.72, 0.15, 0.45))
    for row in (y - 10)..<(y + 10) {
      for column in (x - 8)..<x {
        source.setPixel(x: column, y: row, Pixel(0.26, 0.79, 0.43, 0.45))
      }
    }
    var target = Layer(name: "Independently positioned mask", content: .raster(source))
    let mask = try Surface(width: 19, height: 17, depth: .u8, fill: .white)
    var properties = MaskProperties()
    properties.linked = false
    properties.transform = .translation(Double(x - 5), Double(y - 9))
    properties.feather = 4.75
    properties.outside = 0
    properties.density = 0.92
    target.mask = mask
    target.maskProperties = properties

    var doc = try CraftDocument(width: width, height: height, depth: .u8)
    doc.layers = [Layer(name: "Backdrop", content: .raster(bottom)), target]
    doc.activeLayerID = target.id
    doc.selection = IntRect(x: x - 18, y: y - 15, width: 34, height: 32)
    let draft = FilterDraft(id: target.id, filter: RasterFilter(.shapeBlur))
    let preview = ShapeBlurPreview()
    defer { preview.close() }
    preview.prepare(doc, showFiltered: true)
    preview.updateViewport(size: CGSize(width: 96, height: 83), backingScale: 2)
    preview.beginRender(document: doc, draft: draft)
    await preview.task?.value
    let early = try XCTUnwrap(preview.detail)
    XCTAssertTrue(early.regional)

    var applied = doc
    try draft.command(in: doc).apply(to: &applied)
    XCTAssertEqual(applied.layers[1].mask, mask)
    XCTAssertEqual(applied.layers[1].maskProperties, properties)
    let composite = try Renderer.composite(applied)
    let expected = try ColorManagement.displayImage(early.request.reducing(composite), in: doc)
    XCTAssertEqual(early.image.dataProvider?.data as Data?, expected.dataProvider?.data as Data?)
  }

  func testShapeBlurViewportMatchesVectorMaskedLayersAndGroupsAcrossRGBDepths() throws {
    let limit = Surface.maxDimension
    for (width, height) in [(99, 83), (limit, limit)] {
      let x = width / 2, y = height / 2
      let region = IntRect(x: x - 9, y: y - 7, width: 21, height: 17)
      let outer = [PathPoint(Double(x) - 6.75, Double(y) - 9.25), .init(Double(x + 8), Double(y - 9)),
        .init(Double(x + 8), Double(y + 8)), .init(Double(x - 3), Double(y + 6))]
      let hole = [PathPoint(Double(x - 1), Double(y - 2)), .init(Double(x + 3), Double(y - 2)),
        .init(Double(x + 3), Double(y + 4)), .init(Double(x - 1), Double(y + 4))]
      let shape = PathComponent(knots: outer.map { PathKnot($0) }, closed: true)
      let exclusion = PathComponent(knots: hole.map { PathKnot($0) }, closed: true, operation: .subtract)
      for depth: PixelDepth in [.u8, .u16, .f32] {
        let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
        let paper = try Surface(width: width, height: height, depth: depth,
          fill: Pixel(0.29, 0.51, 0.67), colorEncoding: encoding)
        let pixels = try Surface(width: width, height: height, depth: depth,
          fill: Pixel(0.74, 0.18, 0.38, 0.53), colorEncoding: encoding)
        var edited = pixels
        for column in (x - 8)...(x + 7) {
          edited.setPixel(x: column, y: y, Pixel(0.13, 0.69, 0.47, 0.79))
        }
        let backdrop = Layer(name: "Backdrop", content: .raster(paper))
        let pixelMask = try Surface(width: 19, height: 13, depth: depth,
          fill: Pixel(0.77, 0.77, 0.77), colorEncoding: encoding)
        for feather in [0.0, 4.5] {
          var mask = VectorMask(path: VectorPath(components: [shape, exclusion], inverted: depth == .f32))
          mask.feather = feather
          mask.density = 0.73
          for grouped in [false, true] {
            var target = Layer(name: "Edited raster", content: .raster(pixels))
            var group = Layer(name: "Masked group", content: .group(.init(passThrough: depth == .u8)))
            group.opacity = 0.76
            var properties = MaskProperties()
            properties.outside = 0.21
            properties.linked = false
            properties.transform = .translation(Double(x - 7), Double(y - 5))
            target.mask = pixelMask
            target.maskProperties = properties
            if grouped {
              target.parentID = group.id
              group.vectorMask = mask
            } else {
              target.vectorMask = mask
            }
            var doc = try CraftDocument(width: width, height: height, depth: depth)
            doc.layers = grouped ? [backdrop, target, group] : [backdrop, target]
            doc.activeLayerID = target.id
            XCTAssertTrue(RasterStackPreview.supports(doc))
            var applied = doc
            applied.layers[1].content = .raster(edited)
            let preview = try XCTUnwrap(RasterStackPreview.composite(doc, region: region, replacing: target.id,
              with: edited.cropped(to: region)))
            let reference = width == limit ? try Renderer.composite(applied, region: region)
              : try Renderer.composite(applied)
            XCTAssertEqual(preview, try reference.cropped(to: region), "(width), (depth), (feather), (grouped)")
            let original = try XCTUnwrap(RasterStackPreview.composite(doc, region: region,
              replacing: target.id, with: nil))
            XCTAssertNotEqual(preview, original)
          }
        }
      }
    }
  }

  @MainActor func testShapeBlurShowsSavedVectorCoverageBeforeApply() async throws {
    let width = 4097, height = 2053, x = width / 2, y = height / 2
    var pixels = try Surface(width: width, height: height, depth: .u8, fill: Pixel(0.79, 0.17, 0.44))
    for row in (y - 12)..<(y + 12) {
      for column in (x - 10)..<x {
        pixels.setPixel(x: column, y: row, Pixel(0.27, 0.76, 0.54, 0.42))
      }
    }
    let contour = [PathPoint(Double(x - 13), Double(y - 9)), .init(Double(x + 13), Double(y - 9)),
      .init(Double(x + 13), Double(y + 9)), .init(Double(x - 13), Double(y + 9))]
    var vector = VectorMask(path: VectorPath(components: [
      PathComponent(knots: contour.map { PathKnot($0) }, closed: true),
    ]))
    vector.feather = 2.5
    vector.density = 0.81
    var coverage = try Surface(width: 21, height: 15, depth: .u8, fill: .white)
    for row in 0..<coverage.height {
      coverage.setPixel(x: 5, y: row, Pixel(0.17, 0.17, 0.17))
    }
    vector.importedCoverage = ImportedVectorMaskCoverage(samples: coverage, x: x - 5, y: y - 7,
      outside: 0, canvasWidth: width, canvasHeight: height)
    var layer = Layer(name: "Editable vector and retained coverage", content: .raster(pixels))
    layer.vectorMask = vector
    var doc = try CraftDocument(width: width, height: height, depth: .u8)
    doc.layers = [layer]
    doc.activeLayerID = layer.id
    doc.selection = IntRect(x: x - 20, y: y - 16, width: 42, height: 33)
    let draft = FilterDraft(id: layer.id, filter: RasterFilter(.shapeBlur))
    let preview = ShapeBlurPreview()
    defer { preview.close() }
    preview.prepare(doc, showFiltered: true)
    preview.updateViewport(size: CGSize(width: 96, height: 83), backingScale: 2)
    preview.beginRender(document: doc, draft: draft)
    await preview.task?.value
    let detail = try XCTUnwrap(preview.detail)
    XCTAssertTrue(detail.regional)
    var applied = doc
    try draft.command(in: doc).apply(to: &applied)
    XCTAssertEqual(applied.layers[0].vectorMask, vector)
    let complete = try Renderer.composite(applied)
    let expected = try ColorManagement.displayImage(detail.request.reducing(complete), in: doc)
    XCTAssertEqual(detail.image.dataProvider?.data as Data?, expected.dataProvider?.data as Data?)

    let native = try LayerMaskSampler(layer: layer, document: doc)
    var reconstructed = layer
    reconstructed.vectorMask?.importedCoverage = nil
    let rasterized = try LayerMaskSampler(layer: reconstructed, document: doc)
    XCTAssertNotEqual(native.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5),
      rasterized.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5))
  }

  func testShapeBlurKeepsOffscreenVectorCoverageInRGB32OpacityDecisions() throws {
    let limit = Surface.maxDimension
    let region = IntRect(x: limit / 2, y: limit / 2, width: 12, height: 9)
    let dark = try Surface(width: limit, height: limit, depth: .f32, fill: .black, colorEncoding: .linearRGB)
    let light = try Surface(width: limit, height: limit, depth: .f32, fill: .white, colorEncoding: .linearRGB)
    var top = Layer(name: "Upper raster", content: .raster(light))
    top.opacity = 3 / 255
    var base = Layer(name: "Base image with offscreen cutout", content: .raster(dark))
    let edge = Double(limit - 20)
    let contour = [PathPoint(edge, edge), .init(edge + 8, edge), .init(edge + 8, edge + 8), .init(edge, edge + 8)]
    var mask = VectorMask(path: VectorPath(components: [
      PathComponent(knots: contour.map { PathKnot($0) }, closed: true),
    ], inverted: true))
    mask.feather = 4.5
    base.vectorMask = mask
    var doc = try CraftDocument(width: limit, height: limit, depth: .f32)
    doc.layers = [base, top]
    doc.activeLayerID = top.id
    let regional = try XCTUnwrap(RasterStackPreview.composite(doc, region: region, replacing: top.id,
      with: light.cropped(to: region)))
    var expected = doc
    expected.layers[0].vectorMask = nil
    var translucent = dark
    translucent.setLinearPixel(x: limit - 16, y: limit - 16, Pixel(0, 0, 0, 0.75))
    expected.layers[0].content = .raster(translucent)
    XCTAssertEqual(regional, try Renderer.composite(expected, region: region).cropped(to: region))

    doc.layers[0].vectorMask?.enabled = false
    let opaque = try XCTUnwrap(RasterStackPreview.composite(doc, region: region, replacing: top.id,
      with: light.cropped(to: region)))
    XCTAssertNotEqual(opaque, regional)
    XCTAssertEqual(opaque, try Renderer.composite(doc).cropped(to: region))
  }

  func testRGB32GroupPreviewWaitsWhenOffscreenAlphaChangesVisibleBlend() throws {
    let width = 147, height = 133
    let region = IntRect(x: 60, y: 57, width: 13, height: 11)
    let black = try Surface(width: width, height: height, depth: .f32, fill: Pixel(0, 0, 0), colorEncoding: .linearRGB)
    var remoteAlpha = black
    remoteAlpha.setLinearPixel(x: width - 1, y: height - 1, Pixel(0, 0, 0, 0.7))
    let white = try Surface(width: width, height: height, depth: .f32, fill: Pixel(1, 1, 1), colorEncoding: .linearRGB)
    let group = Layer(name: "Isolated group", content: .group(.init(passThrough: false)))
    var target = Layer(name: "Selected first child", content: .raster(remoteAlpha))
    target.parentID = group.id
    var upper = Layer(name: "Translucent upper child", content: .raster(white))
    upper.parentID = group.id
    upper.opacity = 3 / 255
    var document = try CraftDocument(width: width, height: height, depth: .f32)
    document.layers = [target, upper, group]
    document.activeLayerID = target.id
    let original = try Renderer.composite(document).cropped(to: region)
    var opaque = document
    opaque.layers[0].content = .raster(black)
    let completedOpaque = try Renderer.composite(opaque).cropped(to: region)
    XCTAssertNotEqual(original, completedOpaque)
    XCTAssertNil(try RasterStackPreview.composite(document, region: region, replacing: target.id,
      with: black.cropped(to: region)))

    var masked = opaque
    var remoteMask = white
    remoteMask.setLinearPixel(x: width - 2, y: height - 2, Pixel(0.41, 0.41, 0.41))
    masked.layers[0].mask = remoteMask
    let completedMask = try Renderer.composite(masked).cropped(to: region)
    XCTAssertNotEqual(completedMask, completedOpaque)
    XCTAssertEqual(completedMask, try RasterStackPreview.composite(masked, region: region, replacing: target.id,
      with: black.cropped(to: region)))
  }

  @MainActor func testShapeBlurShowsGroupOpacityAndClippingBeforeApply() async throws {
    let width = 4097, height = 2053, x = width / 2, y = height / 2
    let background = try Surface(width: width, height: height, depth: .u8, fill: Pixel(0.09, 0.48, 0.71))
    var source = try Surface(width: width, height: height, depth: .u8, fill: Pixel(0.72, 0.15, 0.48, 0.65))
    var mask = try Surface(width: width, height: height, depth: .u8, fill: Pixel(0.72, 0.72, 0.72))
    for row in (y - 10)..<(y + 10) {
      for column in (x - 8)..<x { source.setPixel(x: column, y: row, Pixel(0.31, 0.81, 0.72, 0.34)) }
      mask.setPixel(x: x, y: row, Pixel(0.22, 0.22, 0.22))
    }
    let backdrop = Layer(name: "Backdrop", content: .raster(background))
    var group = Layer(name: "Masked group", content: .group(.init()))
    group.opacity = 0.78
    group.mask = mask
    var target = Layer(name: "Filtered child", content: .raster(source))
    target.parentID = group.id
    let stripe = try Surface(width: 13, height: 21, depth: .u8, fill: Pixel(0.93, 0.8, 0.15, 0.62))
    var clip = Layer(name: "Clipped accent", content: .raster(stripe))
    clip.parentID = group.id
    clip.x = x - 6
    clip.y = y - 4
    clip.clipped = true
    clip.opacity = 0.71
    var document = try CraftDocument(width: width, height: height, depth: .u8)
    document.layers = [backdrop, target, clip, group]
    document.activeLayerID = target.id
    document.selection = IntRect(x: x - 18, y: y - 15, width: 34, height: 32)
    let draft = FilterDraft(id: target.id, filter: RasterFilter(.shapeBlur))
    let preview = ShapeBlurPreview()
    defer { preview.close() }
    preview.prepare(document, showFiltered: true)
    preview.updateViewport(size: CGSize(width: 96, height: 83), backingScale: 2)
    preview.beginRender(document: document, draft: draft)
    await preview.task?.value
    let early = try XCTUnwrap(preview.detail)
    XCTAssertTrue(early.regional)
    var committed = document
    try draft.command(in: document).apply(to: &committed)
    XCTAssertEqual(committed.layers[3], group)
    XCTAssertEqual(committed.layers[1].parentID, group.id)
    XCTAssertEqual(committed.layers[2], clip)
    let composite = try Renderer.composite(committed)
    let expected = try ColorManagement.displayImage(early.request.reducing(composite), in: document)
    XCTAssertEqual(early.image.dataProvider?.data as Data?, expected.dataProvider?.data as Data?)
  }

  func testRGB32StackPreviewRetainsMasksOutsideTheViewportForBothCompositors() throws {
    let limit = Surface.maxDimension
    for (width, height) in [(513, 389), (limit, limit)] {
      let region = IntRect(x: width / 2, y: height / 2, width: 12, height: 9)
      let black = try Surface(width: width, height: height, depth: .f32, fill: .black, colorEncoding: .linearRGB)
      let white = try Surface(width: width, height: height, depth: .f32, fill: .white, colorEncoding: .linearRGB)
      var mask = white
      mask.setLinearPixel(x: 3, y: 7, Pixel(0.41, 0.41, 0.41))
      var target = Layer(name: "Masked base", content: .raster(black))
      target.mask = mask
      var upper = Layer(name: "Partial opacity", content: .raster(white))
      upper.opacity = 3 / 255
      var document = try CraftDocument(width: width, height: height, depth: .f32)
      document.layers = [target, upper]
      document.activeLayerID = target.id
      let reference = try Renderer.composite(document).cropped(to: region)
      let early = try XCTUnwrap(RasterStackPreview.composite(document, region: region, replacing: target.id,
        with: black.cropped(to: region)))
      XCTAssertEqual(reference, early)
      var unmasked = document
      unmasked.layers[0].mask = nil
      XCTAssertNotEqual(reference, try Renderer.composite(unmasked).cropped(to: region),
        "A mask sample outside the viewport changes the RGB32 opacity expansion")

      let hdr = try Surface(width: width, height: height, depth: .f32, fill: Pixel(100_000_000, 0, 0),
        colorEncoding: .linearRGB)
      target.content = .raster(hdr)
      target.mask = nil
      upper.opacity = 1
      upper.mask = mask
      document.layers = [target, upper]
      let masked = try Renderer.composite(document).cropped(to: region)
      let preserved = try XCTUnwrap(RasterStackPreview.composite(document, region: region, replacing: target.id,
        with: nil))
      XCTAssertEqual(masked, preserved)
      unmasked = document
      unmasked.layers[1].mask = nil
      XCTAssertNotEqual(masked, try Renderer.composite(unmasked).cropped(to: region),
        "The upper mask keeps interpolation active even where its visible coverage is one")
    }
  }
}
