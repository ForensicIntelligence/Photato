import AppKit
import XCTest
import PhotoCraftCore
import PhotoCraftImaging
@testable import PhotoCraft

final class PagedBlurMoreWorkflowTests: XCTestCase {
  @MainActor func testMaximumBlurMoreNativeAndHTTPForRasterAndEditableSmartObject() async throws {
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, shared in
      let limit = Surface.maxDimension
      var initial = try CraftDocument(width: limit, height: limit)
      var pixels = try Surface(width: limit, height: limit, fill: .white)
      let center = limit / 2
      pixels.setPixel(x: center, y: center, .black)
      initial.layers[0].content = .raster(pixels)
      let filter = RasterFilter(.blurMore)
      var smart = initial
      try SmartObjectIO.convert(in: initial, selected: [initial.layers[0].id]).apply(to: &smart)
      for document in [initial, smart] {
        let params: [String: Any] = ["layerID": document.layers[0].id.uuidString, "filter": ["kind": "blurMore"]]
        let native = EditorStore(document: document)
        defer { native.renderTask?.cancel(); native.geometryTask?.cancel() }
        native.updateViewport(size: CGSize(width: 480, height: 320), backingScale: 1)
        XCTAssertTrue(native.canBeginFilterKind(.blurMore))
        native.beginFilter(.blurMore)
        await native.geometryTask?.value
        await native.renderTask?.value
        XCTAssertNil(native.error)
        XCTAssertEqual(native.session.undoStack.count, 1)

        shared.store.session = EditorSession(document: document)
        shared.store.updateViewport(size: CGSize(width: 480, height: 320), backingScale: 1)
        try service.share(shared)
        let status = try await helper.edit(service, shared, "filter.apply", params, timeout: 20)
        guard status == 200 else { return XCTFail("Blur More returned HTTP \(status)") }
        let edited = shared.store.document
        var result = edited.layers[0]
        if document.layers[0].smartObject != nil {
          let nativeLayer = native.document.layers[0]
          XCTAssertEqual(result.smartFilters?.mask, nativeLayer.smartFilters?.mask)
          let nativeOutput = try SmartFilterEngine.renderedLayer(nativeLayer, in: native.document)
          XCTAssertEqual(result.smartObject, document.layers[0].smartObject)
          XCTAssertEqual(result.content, document.layers[0].content)
          XCTAssertEqual(result.smartFilters?.filters.map(\.filter), [filter])
          XCTAssertEqual(try NativeArchive.decodePaged(NativeArchive.encodeChunked(edited)), edited)
          result = try SmartFilterEngine.renderedLayer(result, in: edited)
          XCTAssertEqual(result.content, nativeOutput.content)
        } else {
          XCTAssertEqual(edited, native.document)
        }
        guard case .raster(let output) = result.content else { return XCTFail("Expected raster output") }
        let covered = Float(219) / 255
        XCTAssertEqual(output.pixel(x: center, y: center), Pixel(covered, covered, covered))
        XCTAssertEqual(output.pixel(x: 0, y: 0), .white)
        let undo = try await helper.edit(service, shared, "history.undo")
        XCTAssertEqual(undo, 200)
        XCTAssertEqual(shared.store.document, document)
      }
      let cap = try XCTUnwrap(RasterFilter.apiCapabilities["largeBlurMore"] as? [String: Any])
      XCTAssertEqual(cap["logicalMaximumPixels"] as? Int, Surface.maxPixels)
    }
  }
}
