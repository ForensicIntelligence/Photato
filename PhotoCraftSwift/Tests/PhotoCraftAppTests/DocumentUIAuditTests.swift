import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class DocumentUIAuditTests: XCTestCase {
  @MainActor func testFloatingDocumentOwnsBothMovablePreviewsAndModalSheets() async throws {
    let application = PhotatoApp.makeDelegate(isolatedSession: true)
    _ = NSApplication.shared
    let controller = application.controller
    let windows = controller.documentWindows
    let previousTabPreference = windows.opensAsTabs
    defer { windows.opensAsTabs = previousTabPreference }
    windows.opensAsTabs = false
    var model = try CraftDocument(width: 128, height: 96)
    let pixels = try Surface(width: 128, height: 96, fill: .white)
    let layer = Layer(name: "Preview fixture", content: .raster(pixels))
    model.layers = [layer]
    model.activeLayerID = layer.id
    let first = CraftNSDocument(model: model)
    let second = CraftNSDocument(model: model)
    for document in [second, first] {
      controller.addDocument(document)
      document.makeWindowControllers()
      document.showWindows()
    }
    let frame = try XCTUnwrap(windows.applicationFrame)
    let owner = try XCTUnwrap(windows.group(for: first))
    let imageWindow = try XCTUnwrap(owner.window)
    let inactiveOwner = try XCTUnwrap(windows.group(for: second))
    defer {
      first.store.cancelCurves()
      first.store.newLayerDraft = nil
      if let sheet = imageWindow.attachedSheet { imageWindow.endSheet(sheet) }
      if let sheet = frame.window?.attachedSheet { frame.window?.endSheet(sheet) }
      first.close()
      second.close()
      if let frame = windows.applicationFrame { windows.closeGroup(frame) }
    }
    XCTAssertTrue(windows.activeDocument === first)
    XCTAssertTrue(owner.componentShortcutDocument === first)
    XCTAssertTrue(frame.componentShortcutDocument === first)
    XCTAssertNil(inactiveOwner.componentShortcutDocument)

    first.store.beginCurves()
    for _ in 0..<40 where imageWindow.childWindows?.contains(where: { $0.title == "Curves" }) != true {
      imageWindow.contentView?.layoutSubtreeIfNeeded()
      try await Task.sleep(for: .milliseconds(25))
    }
    let curves = try XCTUnwrap(imageWindow.childWindows?.first { $0.title == "Curves" })
    XCTAssertTrue(curves.isMovable)
    XCTAssertNil(frame.window?.attachedSheet)
    XCTAssertFalse(windows.activate(second))
    XCTAssertNil(inactiveOwner.componentShortcutDocument)
    curves.performClose(nil)
    XCTAssertNil(first.store.curvesDraft)
    XCTAssertEqual(first.store.document, model)
    XCTAssertTrue(first.store.session.undoStack.isEmpty)

    first.store.beginNewLayer()
    for _ in 0..<40 where imageWindow.attachedSheet == nil {
      imageWindow.contentView?.layoutSubtreeIfNeeded()
      try await Task.sleep(for: .milliseconds(25))
    }
    XCTAssertNotNil(imageWindow.attachedSheet)
    XCTAssertNil(frame.window?.attachedSheet)
    XCTAssertFalse(windows.activate(second))
    first.store.newLayerDraft = nil
    for _ in 0..<40 where imageWindow.attachedSheet != nil {
      try await Task.sleep(for: .milliseconds(25))
    }
    XCTAssertNil(imageWindow.attachedSheet)
    XCTAssertTrue(windows.activate(second))
  }

  @MainActor func testZoomedTaskspaceCanvasesCannotDrawOutsideTheirViewports() throws {
    _ = NSApplication.shared
    var model = try CraftDocument(width: 48, height: 48)
    let pixels = try Surface(width: 48, height: 48, fill: Pixel(0.95, 0.08, 0.14))
    let layer = Layer(name: "Viewport fixture", content: .raster(pixels))
    model.layers = [layer]
    model.activeLayerID = layer.id
    model.selection = IntRect(x: 12, y: 12, width: 10, height: 10)
    let image = try ColorManagement.displayImage(pixels, in: model)
    let viewport = CGRect(x: 0, y: 0, width: 32, height: 32)
    let liquify = LiquifyWorkspace()
    liquify.originalImage = image
    liquify.image = image
    liquify.zoom = 12
    liquify.pan = CGSize(width: -22, height: 20)
    let liquifyView = LiquifyCanvasView(frame: viewport)
    liquifyView.model = liquify

    let selectMask = SelectMaskWorkspace()
    selectMask.input = try SelectionRefinementInput.prepare(model, layerID: layer.id)
    selectMask.image = image
    selectMask.zoom = 12
    selectMask.pan = liquify.pan
    let selectMaskView = SelectMaskCanvasView(frame: viewport)
    selectMaskView.model = selectMask

    let contentAware = ContentAwareWorkspace()
    contentAware.input = try ContentAwareInput.prepare(model, layerID: layer.id)
    contentAware.samplingImage = image
    contentAware.previewImage = image
    contentAware.zoom = 12
    contentAware.pan = liquify.pan
    let samplingView = ContentAwareCanvasView(frame: viewport)
    samplingView.model = contentAware
    let previewView = ContentAwareCanvasView(frame: viewport)
    previewView.model = contentAware
    previewView.preview = true

    for view in [liquifyView, selectMaskView, samplingView, previewView] as [NSView] {
      let context = try XCTUnwrap(CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8,
        bytesPerRow: 256, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
      context.translateBy(x: 16, y: 16)
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
      view.draw(view.bounds)
      NSGraphicsContext.restoreGraphicsState()
      XCTAssertTrue(view.clipsToBounds)
      XCTAssertTrue(view.layer?.masksToBounds == true)
      let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
      var pixelsInside = 0, pixelsOutside = 0
      for y in 0..<64 {
        for x in 0..<64 where bytes[(y * 64 + x) * 4 + 3] != 0 {
          if (16..<48).contains(x) && (16..<48).contains(y) { pixelsInside += 1 }
          else { pixelsOutside += 1 }
        }
      }
      XCTAssertGreaterThan(pixelsInside, 900)
      XCTAssertEqual(pixelsOutside, 0, "\(type(of: view)) painted over neighboring controls")
    }
  }
}
