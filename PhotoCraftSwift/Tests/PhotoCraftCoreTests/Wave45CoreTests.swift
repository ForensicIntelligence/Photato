import PhotoCraftCore
import XCTest

final class Wave45CoreTests: XCTestCase {
  func testVideoLayerFrameInsertDuplicateDeleteInterpretRestoreReloadAndRasterizeWithUndo() throws {
    var doc = try CraftDocument(width: 8, height: 8, depth: .u8)
    var session = EditorSession(document: doc)
    try session.execute(.video(.create(frameRate: 12, durationFrames: 4)))
    try session.execute(.video(.blankLayer))
    let videoID = try XCTUnwrap(session.document.layers.first(where: { $0.video != nil })?.id)

    // Paint frame 0 so we can distinguish duplicate/restore
    var painted = try Surface(width: 8, height: 8, depth: .u8)
    painted.setPixel(x: 2, y: 2, Pixel(1, 0, 0, 1))
    var docWithPaint = session.document
    if let i = docWithPaint.layers.firstIndex(where: { $0.id == videoID }) {
      docWithPaint.layers[i].video?.frames[0] = painted
      docWithPaint.layers[i].content = .raster(painted)
    }
    session = EditorSession(document: docWithPaint)

    let initialCount = try XCTUnwrap(session.document.layers.first(where: { $0.id == videoID })?.video?.frames.count)
    XCTAssertEqual(initialCount, 4)

    // 1. Insert Blank Frame
    try session.execute(try VideoLayerOperations.prepareInsertBlankFrame(session.document, layerID: videoID))
    XCTAssertEqual(session.document.layers.first(where: { $0.id == videoID })?.video?.frames.count, 5)
    // Original painted frame shifted to index 1
    XCTAssertEqual(session.document.layers.first(where: { $0.id == videoID })?.video?.frames[1].pixel(x: 2, y: 2).r ?? 0, 1, accuracy: 0.01)

    // 2. Duplicate Frame
    try session.execute(try VideoLayerOperations.prepareDuplicateFrame(session.document, layerID: videoID))
    XCTAssertEqual(session.document.layers.first(where: { $0.id == videoID })?.video?.frames.count, 6)

    // 3. Delete Frame
    try session.execute(try VideoLayerOperations.prepareDeleteFrame(session.document, layerID: videoID))
    XCTAssertEqual(session.document.layers.first(where: { $0.id == videoID })?.video?.frames.count, 5)

    // 4. Interpret Footage
    try session.execute(try VideoLayerOperations.prepareInterpretFootage(session.document, layerID: videoID, frameRate: 24))
    XCTAssertEqual(session.document.layers.first(where: { $0.id == videoID })?.video?.frameRate ?? 0, 24, accuracy: 0.01)

    // 5. Restore All Frames & Reload Frame
    try session.execute(try VideoLayerOperations.prepareRestoreFrames(session.document, layerID: videoID, all: true))
    XCTAssertEqual(session.document.layers.first(where: { $0.id == videoID })?.video?.frames[1].pixel(x: 2, y: 2).a ?? 1, 0, accuracy: 0.01)
    try session.execute(try VideoLayerOperations.prepareReloadFrame(session.document, layerID: videoID))

    // 6. Replace Footage
    let replacement = try Surface(width: 8, height: 8, fill: Pixel(0, 1, 0, 1))
    try session.execute(try VideoLayerOperations.prepareReplaceFootage(session.document, layerID: videoID, frames: [replacement, replacement], frameRate: 24))
    XCTAssertEqual(session.document.layers.first(where: { $0.id == videoID })?.video?.frames.count, 2)

    // 7. Rasterize Video Layer + Undo restores video clip
    try session.execute(try VideoLayerOperations.prepareRasterizeVideo(session.document, layerID: videoID))
    XCTAssertNil(session.document.layers.first(where: { $0.id == videoID })?.video)
    try session.undo()
    XCTAssertNotNil(session.document.layers.first(where: { $0.id == videoID })?.video)
  }
}
