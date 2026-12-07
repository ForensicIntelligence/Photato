import XCTest
import PhotoCraftCore
@testable import PhotoCraftImaging

final class LargeCropIOTests:XCTestCase {
  func testLargeBackgroundStripKeepsInteriorTransparencyAndStreamsOutput()throws {
    var source=try CraftDocument(width:90000,height:449),pixels=try Surface(width:90000,height:449);pixels.setPixel(x:70,y:80,Pixel(0,0,1));source.layers[0].content = .raster(pixels)
    var request=CropRequest(x:0,y:0,width:90000,height:450);request.deleteCroppedPixels=false;request.fill = .background;request.backgroundColor=Pixel(1,0,0)
    let result=try CropPreparation.prepare(request,document:source).result;XCTAssertEqual(result.layers.count,2);XCTAssertEqual(result.layers[0].content,source.layers[0].content);guard case .raster(let patch)=result.layers.last?.content else{return XCTFail("Fill")};XCTAssertLessThan(patch.allocatedBytes,4*1024*1024);XCTAssertGreaterThan(patch.mappedBytes,0);XCTAssertEqual(patch.pixel(x:89999,y:449),Pixel(1,0,0));XCTAssertEqual(patch.pixel(x:70,y:80),.clear);XCTAssertEqual(patch.pixel(x:80,y:80),.clear);let preview=try CropPreparation.preview(result);XCTAssertLessThanOrEqual(preview.width,1024);XCTAssertLessThanOrEqual(preview.height,1024)
  }
  func testLargePSBCropRetainsEditedWordsAllDepthsAndPSDRejectsOversize() throws {
    for depth in PixelDepth.allCases {
      var document = try CraftDocument(width: 100_000, height: 2, depth: depth)
      var pixels = try Surface(width: 100_000, height: 2, depth: depth)
      pixels.setPixel(x: 10_001, y: 0, Pixel(0.2, 0.4, 0.8, 0.5))
      document.layers[0].content = .raster(pixels)

      let cropped = try CropPreparation.prepare(
        .init(x: 10_000, y: 0, width: 80_000, height: 1), document: document).result
      guard case .raster(let expected) = cropped.layers[0].content else {
        return XCTFail("The crop must retain the raster layer.")
      }
      let psb = try PSDCodec.writeRasterLayers(cropped, format: .psb)
      let reopened = try PSDCodec.read(psb)
      XCTAssertEqual(reopened.width, 80_000)
      XCTAssertEqual(reopened.height, 1)
      XCTAssertEqual(reopened.depth, depth)
      guard case .raster(let actual) = reopened.layers[0].content else {
        return XCTFail("The reopened PSB must retain the raster layer.")
      }

      // RGB32 PSB stores linear-light channel words. Check that representation
      // directly, before a display transfer can round an encoded sRGB value.
      let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
      XCTAssertEqual(actual.colorEncoding, encoding)
      XCTAssertEqual(try actual.rgbaData(depth: depth, colorEncoding: encoding),
        try expected.rgbaData(depth: depth, colorEncoding: encoding), "\(depth)")
      XCTAssertThrowsError(try PSDCodec.writeRasterLayers(cropped, format: .psd))
    }
  }

  func testContentAwareBudgetIsSpecificAndSmallBackgroundPNGCapturesIndependentPixels()throws {
    var d=try CraftDocument(width:300000,height:300000);d.layers[0].content = .raster(try Surface(width:300000,height:300000));var enclosed=CropRequest(x:1,y:1,width:299999,height:299999);enclosed.fill = .contentAware;enclosed.deleteCroppedPixels=false;XCTAssertNoThrow(try CropPreparation.prepare(enclosed,document:d));enclosed.x = -1;XCTAssertThrowsError(try CropPreparation.prepare(enclosed,document:d))
    guard let folder=ProcessInfo.processInfo.environment["PHOTATO_TEST_CAPTURE_DIR"] else{return};var source=try CraftDocument(width:2,height:2);source.layers[0].content = .raster(try Surface(width:2,height:2,fill:Pixel(0,0,1)));var request=CropRequest(x:-1,y:0,width:4,height:3);request.deleteCroppedPixels=false;request.fill = .background;request.backgroundColor=Pixel(1,0,0);let output=try CropPreparation.prepare(request,document:source).result;try FileManager.default.createDirectory(atPath:folder,withIntermediateDirectories:true);try RasterIO.encoded(output,type:.png).write(to:URL(fileURLWithPath:folder).appendingPathComponent("large-crop-background-owned.png"))
  }
  func testSoleBackgroundContentAwareExpansionUsesUnfilledOutsideRegion()throws {
    var source=try CraftDocument(width:12,height:8);source.layers[0].content = .raster(try Surface(width:12,height:8,fill:Pixel(0,0,1)));source.layers[0].background=true;var request=CropRequest(x:-2,y:-2,width:16,height:12);request.fill = .contentAware;let result=try CropPreparation.prepare(request,document:source).result;XCTAssertTrue(result.layers[0].isBackground);XCTAssertEqual(result.layers.count,2);let output=try Renderer.composite(result);XCTAssertEqual(output.pixel(x:0,y:0),Pixel(0,0,1));XCTAssertEqual(output.pixel(x:5,y:5),Pixel(0,0,1));XCTAssertFalse(try PSDCodec.writeRasterLayers(result,format:.psb).isEmpty)
  }

}
