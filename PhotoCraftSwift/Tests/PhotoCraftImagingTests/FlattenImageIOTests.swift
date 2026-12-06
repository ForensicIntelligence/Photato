import Foundation
import XCTest
import PhotoCraftCore
@testable import PhotoCraftImaging

final class FlattenImageIOTests: XCTestCase {
  func simple(_ depth:PixelDepth = .u8) throws -> CraftDocument {
    var d = try CraftDocument(width:2,height:1,depth:depth)
    var s = try Surface(width:2,height:1,depth:depth,fill:Pixel(1,0,0,0.5),colorEncoding:depth == .f32 ? .linearRGB:.sRGB)
    if depth == .f32 {s.setLinearPixel(x:1,y:0,Pixel(0,0,4,0))} else {s.setPixel(x:1,y:0,Pixel(0,0,1,0))}
    d.layers[0].content = .raster(s); return d
  }
  func capture(_ data:Data,_ name:String) throws {
    if let path=ProcessInfo.processInfo.environment["PHOTATO_TEST_CAPTURE_DIR"] {
      let dir=URL(fileURLWithPath:path);try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
      try data.write(to:dir.appendingPathComponent(name))
    }
  }
  func testTransparentPixelsAreCompositedOverWhiteAtDocumentPrecision() throws {
    var vectors:[[String:Any]]=[]
    for depth in PixelDepth.allCases {
      let source=try simple(depth),result=try FlattenPreparation.prepare(source).result
      let layer=try XCTUnwrap(result.layers.first);XCTAssertTrue(layer.isBackground);XCTAssertEqual(layer.name,"Background")
      guard case .raster(let p)=layer.content else{return XCTFail("Raster")}
      XCTAssertEqual(p.depth,depth);XCTAssertTrue(try p.isOpaque());XCTAssertEqual(result.selection,source.selection)
      let expected:Pixel = depth == .u8 ? Pixel(1,127.0/255,127.0/255) : depth == .u16 ? Pixel(1,32767.0/65535,32767.0/65535) : Pixel(1,0.5,0.5)
      XCTAssertTrue((depth == .f32 ? p.linearPixel(x:0,y:0):p.pixel(x:0,y:0)).hasSameBits(as:expected))
      XCTAssertEqual(p.pixel(x:1,y:0),.white)
      vectors.append(["depth":depth.rawValue,"actualRGBA8":Array(try p.rgbaData(depth:.u8))])
      try capture(RasterIO.encoded(result,type:.png),"flatten-owned-\(depth.rawValue).png")
    }
    try capture(JSONSerialization.data(withJSONObject:vectors,options:[.sortedKeys]),"flatten-analytical.json")
  }
  func testFlattenMatteQuantizesStoredTilesWithoutChangingSamples() throws {
    for depth in PixelDepth.allCases {
      let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
      let size = Surface.tileSide * 2 + 3
      var composite = try Surface(width: size, height: size, depth: .f32,
        fill: Pixel(0.23, 0.52, 0.9, 0.375), colorEncoding: encoding)
      if depth == .f32 {
        composite.setLinearPixel(x: 2, y: 3, Pixel(2.4, -1.125, 0.3, 0.9))
        composite.setLinearPixel(x: size - 1, y: size - 1, Pixel(-0.0, 2.375, -4))
        composite.setLinearPixel(x: size - 2, y: size - 1, Pixel(3, -2, 8, 0))
      } else {
        composite.setPixel(x: 2, y: 3, Pixel(0.303, 0.157, 0.891, 0.9))
        composite.setPixel(x: size - 1, y: size - 1, Pixel(0.483, 0.772, 0.372))
        composite.setPixel(x: size - 2, y: size - 1, Pixel(0.53, 0.37, 0.49, 0))
      }
      let reference = try BackgroundLayer.opaque(composite, over: .white).quantizedStoredDepth(depth)
      let result = try BackgroundLayer.opaque(composite, over: .white, storing: depth)
      XCTAssertEqual(result, reference, depth.rawValue)
      XCTAssertTrue(try result.isOpaque())
      XCTAssertEqual(result.tileCount, composite.tileCount)
    }
  }

  func testRichVisibleArtworkBakesGroupsMasksTypeShapeStyleAdjustmentAndSmartSource() throws {
    for depth in PixelDepth.allCases {
      var d=try CraftDocument(width:64,height:48,depth:depth)
      d.layers[0].background=true
      var shape=Layer(name:"Shape",content:.shape(.init(kind:.ellipse,width:15,height:12,color:Pixel(0,0,1))));shape.x=4;shape.y=4
      shape.style=LayerStyle(effects:[LayerEffect(.dropShadow)])
      d.layers.append(shape)
      var text=Layer(name:"Type",content:.text(.init(text:"Owned",size:12,color:Pixel(1,0,0))));text.y=20;d.layers.append(text)
      try Command.newGroup(.init(name:"Artwork"),children:[shape.id,text.id]).apply(to:&d)
      let source=try simple(depth),embedded=try SmartObjectIO.embedded(document:source,in:d)
      var smart=Layer(name:"Embedded",content:.raster(embedded.1));smart.smartObject=embedded.0;smart.x=30;smart.y=5
      smart.mask=try Surface(width:2,height:1,depth:depth,fill:Pixel(0.5,0.5,0.5));d.layers.append(smart)
      d.layers.append(Layer(name:"Levels",content:.adjustment(.levels(.init()))))
      let expected=try Renderer.composite(d).rgbaData(depth:depth)
      let result=try FlattenPreparation.prepare(d).result
      XCTAssertEqual(result.layers.count,1);XCTAssertEqual(result.layers[0].id,d.layers[0].id)
      XCTAssertEqual(try Renderer.composite(result).rgbaData(depth:depth),expected)
      let reopened = try NativeArchive.decode(NativeArchive.encodeChunked(result))
      XCTAssertEqual(reopened, result)
      if depth == .u16 {
        XCTAssertEqual(try Renderer.compositePaged(reopened).rgbaData(depth: depth), expected)
        let region = IntRect(x: 2, y: 5, width: 29, height: 21)
        let expectedCrop = try Renderer.composite(d).cropped(to: region).rgbaData(depth: depth)
        let regional = try Renderer.composite(reopened, region: region)
        XCTAssertEqual(try regional.cropped(to: region).rgbaData(depth: depth), expectedCrop)
        XCTAssertEqual(regional.pixel(x: 0, y: 0), .clear)
      }
    }
  }
  func testCompactShadowedRGB16FlattenMatchesPagedOutputWithAndWithoutCurrentPreview() throws {
    try verifyCompactShadowedFlatten(depth: .u16)
  }

  func testCompactHDRFlattenPreservesExtendedSamplesWithOrWithoutCurrentPreview() throws {
    try verifyCompactShadowedFlatten(depth: .f32)
  }

  func testFlattenedLinearRGB32BackgroundKeepsExactPixelsThroughFullAndRegionalRendering() throws {
    let width = Surface.tileSide * 2 + 5
    let height = Surface.tileSide + 3
    var source = try CraftDocument(width: width, height: height, depth: .f32)
    var base = try Surface(width: width, height: height, depth: .f32,
      fill: Pixel(1.25, -0.25, 0.125), colorEncoding: .linearRGB)
    let region = IntRect(x: width - 4, y: height - 3, width: 4, height: 3)
    base.setLinearPixel(x: width - 1, y: height - 1,
      Pixel(-0.0, Float.leastNonzeroMagnitude, -2.5))
    source.layers[0].content = .raster(base)
    source.sourceMetadata = [RGB32NormalRenderer.whitePaddingKey: Data([1])]
    var artwork = Layer(name: "Shadowed pixels", content: .raster(try Surface(
      width: 18, height: 21, depth: .f32, fill: Pixel(2.5, -1.5, 0.8, 0.73), colorEncoding: .linearRGB)))
    artwork.style = LayerStyle(effects: [LayerEffect(.dropShadow)])
    source.layers.append(artwork)
    let before = try Renderer.render(source)
    let flattened = try FlattenPreparation.prepare(source, using: before).result
    guard case .raster(let stored) = flattened.layers[0].content else { return XCTFail("Background raster") }

    let full = try Renderer.render(flattened)
    XCTAssertEqual(full.surface, before.surface)
    XCTAssertEqual(full.surface, stored)
    XCTAssertEqual(try Renderer.compositePaged(flattened), stored)
    let patch = try Renderer.composite(flattened, region: region)
    XCTAssertEqual(try patch.cropped(to: region), try stored.cropped(to: region))

    var edited = flattened
    var updated = stored
    let exact = Pixel(-0.0, Float.leastNonzeroMagnitude, -2.5)
    updated.setLinearPixel(x: width - 2, y: height - 1, exact)
    edited.layers[0].content = .raster(updated)
    let redraw = try Renderer.render(edited, reusing: full)
    XCTAssertEqual(redraw.surface, updated)
    XCTAssertTrue(redraw.surface.linearPixel(x: width - 2, y: height - 1).hasSameBits(as: exact))
    XCTAssertEqual(try Renderer.render(edited).surface, redraw.surface)
  }

  func testShadowedFlattenAtDefaultCanvasSizeMatchesThePagedResult() throws {
    for depth in PixelDepth.allCases {
      try verifyCompactShadowedFlatten(depth: depth, width: 1200, height: 1200)
    }
  }

  private func verifyCompactShadowedFlatten(depth: PixelDepth, width: Int = 130, height: Int = 92) throws {
    let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
    let paint = depth == .f32 ? Pixel(2.5, -1.5, 0.8, 0.73) : Pixel(0.15, 0.42, 0.8, 0.73)
    var source = try CraftDocument(width: width, height: height, depth: depth)
    source.layers[0].content = .raster(try Surface(
      width: source.width, height: source.height, depth: depth,
      fill: Pixel(0.6, 0.23, 0.31, 0.45), colorEncoding: encoding))
    var shadowed = Layer(name: "Shadowed pixels", content: .raster(try Surface(
      width: 45, height: 34, depth: depth, fill: paint, colorEncoding: encoding)))
    shadowed.x = 11
    shadowed.y = 14
    shadowed.style = LayerStyle(effects: [LayerEffect(.dropShadow)])
    source.layers.append(shadowed)
    source.activeLayerID = shadowed.id
    let stale = try Renderer.render(source)
    source.layers[1].x += 19
    let current = try Renderer.render(source)
    func bytes(_ surface: Surface) throws -> Data {
      try surface.rgbaData(depth: depth, colorEncoding: encoding)
    }
    XCTAssertNotEqual(try bytes(current.surface), try bytes(stale.surface))
    let expected = try bytes(BackgroundLayer.opaque(Renderer.compositePaged(source), over: .white)
      .quantizedStoredDepth(depth))
    for (label, snapshot) in [("cold", nil), ("current", current), ("stale", stale)] {
      let result = try FlattenPreparation.prepare(source, using: snapshot).result
      XCTAssertEqual(result.layers.count, 1, label)
      XCTAssertTrue(result.layers[0].isBackground, label)
      guard case .raster(let pixels) = result.layers[0].content else {
        return XCTFail("Flatten Image must produce a Background raster.")
      }
      XCTAssertEqual(pixels.depth, depth, label)
      XCTAssertEqual(try bytes(pixels), expected, label)
      XCTAssertEqual(try bytes(Renderer.composite(result)), expected, label)
      if depth == .f32 {
        let interior = pixels.linearPixel(x: 38, y: 21)
        XCTAssertGreaterThan(interior.r, 1, label)
        XCTAssertLessThan(interior.g, 0, label)
      }
    }
  }

  func testRGB16FlattenedBackgroundPreservesFullRangeWordsAcrossPreviewUpdates() throws {
    var source = try CraftDocument(width: 130, height: 90, depth: .u16)
    let color = Pixel(20123.0 / 65535, 37537.0 / 65535, 45717.0 / 65535)
    let sourcePixels = try Surface(width: source.width, height: source.height, depth: .u16, fill: color)
    source.layers[0].content = .raster(sourcePixels)
    var flattened = try FlattenPreparation.prepare(source).result
    guard case .raster(let pixels) = flattened.layers[0].content else {
      return XCTFail("Flatten Image must produce a Background raster.")
    }
    let first = try Renderer.render(flattened)
    XCTAssertEqual(try first.surface.rgbaData(depth: .u16), try pixels.rgbaData(depth: .u16))
    var recolored = pixels
    recolored.setPixel(x: 76, y: 59, Pixel(1279.0 / 65535, 8197.0 / 65535, 0.3))
    flattened.layers[0].content = .raster(recolored)
    let edited = try Renderer.render(flattened, reusing: first)
    let exact = try recolored.rgbaData(depth: .u16)
    XCTAssertEqual(try edited.surface.rgbaData(depth: .u16), exact)

    let native = try NativeArchive.decode(NativeArchive.encodeChunked(flattened))
    XCTAssertEqual(try Renderer.composite(native).rgbaData(depth: .u16), exact)
    for format: PSDFileFormat in [.psd, .psb] {
      let reopened = try PSDCodec.read(PSDCodec.writeRasterLayers(flattened, format: format))
      XCTAssertEqual(try Renderer.composite(reopened).rgbaData(depth: .u16), exact)
    }

    var ordinaryBackground = flattened
    ordinaryBackground.layers[0].sourceTags?.removeValue(forKey: "shmd")
    let ordinary = try Renderer.render(ordinaryBackground, reusing: edited)
    let sample = recolored.pixel(x: 76, y: 59)
    let working = NormalLayerComposite.composite(backdrop: .clear, source: sample, depth: .u16)
    XCTAssertFalse(working.hasSameBits(as: sample))
    XCTAssertTrue(ordinary.surface.pixel(x: 76, y: 59).hasSameBits(as: working))
    XCTAssertEqual(ordinary.update, .full)
    let bakedAgain = try Renderer.render(flattened, reusing: ordinary)
    XCTAssertEqual(bakedAgain.update, .full)
    XCTAssertEqual(try bakedAgain.surface.rgbaData(depth: .u16), exact)

    var withOverlay = flattened
    withOverlay.layers.append(Layer(name: "Overlay",
      content: .raster(try Surface(width: 2, height: 2, depth: .u16, fill: .black))))
    let layered = try Renderer.render(withOverlay, reusing: edited)
    XCTAssertEqual(layered.update, .full)
    XCTAssertEqual(try layered.surface.rgbaData(depth: .u16),
      try Renderer.composite(withOverlay).rgbaData(depth: .u16))
    let restored = try Renderer.render(flattened, reusing: layered)
    XCTAssertEqual(restored.update, .full)
    XCTAssertEqual(try restored.surface.rgbaData(depth: .u16), try recolored.rgbaData(depth: .u16))
  }

  func testMaximumSparseFlattenAndHiddenOnlyOutputDoNotMaterializeCanvas() throws {
    var d=try CraftDocument(width:300000,height:300000,depth:.f32)
    var source=try Surface(width:d.width,height:d.height,depth:.f32,fill:Pixel(4,-0.25,0.5,0.5)).interpretingSamples(as:.linearRGB)
    source.setLinearPixel(x:150000,y:150000,Pixel(8,-0.0,2,1));d.layers[0].content = .raster(source)
    let result=try FlattenPreparation.prepare(d).result
    guard case .raster(let p)=result.layers[0].content else{return XCTFail("Raster")}
    XCTAssertEqual(p.width,300000);XCTAssertEqual(p.height,300000);XCTAssertLessThan(p.allocatedBytes,2*1024*1024)
    XCTAssertTrue(p.linearPixel(x:0,y:0).hasSameBits(as:Pixel(2.5,0.375,0.75,1)))
    d.layers[0].visible=false
    let hidden=try FlattenPreparation.prepare(d).result
    guard case .raster(let blank)=hidden.layers[0].content else{return XCTFail("Raster")}
    XCTAssertEqual(blank.defaultPixel,.white);XCTAssertEqual(blank.tileCount,0)
  }
  func testNativeAndPSDPSBRetainOpaqueBackgroundAndNumericalDepth() throws {
    for depth in PixelDepth.allCases {
      let d=try FlattenPreparation.prepare(simple(depth)).result
      XCTAssertEqual(try NativeArchive.decode(NativeArchive.encodeChunked(d)),d)
      for format:PSDFileFormat in [.psd,.psb] {
        let data=try PSDCodec.writeRasterLayers(d,format:format),read=try PSDCodec.read(data)
        XCTAssertEqual(read.layers.count,1);XCTAssertTrue(read.layers[0].isBackground);XCTAssertEqual(read.depth,depth)
        guard case .raster(let before)=d.layers[0].content,case .raster(let after)=read.layers[0].content else{return XCTFail("Raster")}
        if depth == .f32 {for x in 0..<2 {XCTAssertTrue(after.linearPixel(x:x,y:0).hasSameBits(as:before.linearPixel(x:x,y:0)))}}
        else {XCTAssertEqual(try after.rgbaData(depth:depth),try before.rgbaData(depth:depth))}
        try capture(data,"flatten-background-\(depth.rawValue).\(format == .psd ? "psd":"psb")")
      }
    }
  }
  func testSavedDocumentChannelsSelectionsGuidesCompsAndMetadataSurviveUndo() throws {
    var source=try simple();source.selection = .init(x:0,y:0,width:1,height:1)
    source.guides=[.init(axis:.vertical,position:1)]
    source.alphaChannels=[AlphaChannel(name:"Saved",pixels:try Surface(width:2,height:1,fill:.white))]
    source.sourceMetadata=["owned":Data([1,2,3])]
    let compID=UUID()
    try Command.layerComp(.capture(id:compID,name:"Before",comment:"Retain",options:.init())).apply(to:&source)
    source.workingICC = try RasterIO.colorSpace().copyICCData() as Data?
    var s=EditorSession(document:source);try s.execute(FlattenPreparation.command(source))
    XCTAssertEqual(s.document.selection,source.selection);XCTAssertEqual(s.document.alphaChannels,source.alphaChannels);XCTAssertEqual(s.document.sourceMetadata,source.sourceMetadata);XCTAssertEqual(s.document.layerComps,source.layerComps);XCTAssertEqual(s.document.workingICC,source.workingICC);XCTAssertEqual(s.document.guides,source.guides)
    try s.undo();XCTAssertEqual(s.document,source);try s.redo();XCTAssertTrue(s.document.layers[0].isBackground)
  }
  func testNativeComponentPlanesRetainExactBytesAndUnsupportedStacksDoNotConvert() throws {
    for mode:DocumentColorMode in [.grayscale,.cmyk,.lab] {
      let source=try simple().convertingMode(.init(mode:mode,depth:.u16))
      if mode == .grayscale {
        XCTAssertThrowsError(try FlattenPreparation.prepare(source))
      } else {
        let flattened = try FlattenPreparation.prepare(source).result
        let native = try XCTUnwrap(flattened.layers[0].nativeMode)
        XCTAssertTrue(native.isOpaque)
        XCTAssertEqual(flattened.modeDescriptor, source.modeDescriptor)
      }
      var opaque=try CraftDocument(width:2,height:1).convertingMode(.init(mode:mode,depth:.u16))
      let native=try XCTUnwrap(opaque.layers[0].nativeMode)
      let result=try FlattenPreparation.prepare(opaque).result
      XCTAssertEqual(result.layers[0].nativeMode,native);XCTAssertEqual(result.modeDescriptor,opaque.modeDescriptor);XCTAssertTrue(result.layers[0].isBackground)
      var copy=opaque.layers[0];copy.id=UUID();copy.blendMode = .multiply;opaque.layers.append(copy);let before=opaque
      XCTAssertThrowsError(try FlattenPreparation.prepare(opaque));XCTAssertEqual(opaque,before)
    }
  }
  func testSemanticAndOfficialActionJSONUseTheSameCompositorAndRejectExtraFields() throws {
    let source=try simple(),command=try FlattenPreparation.command(source)
    var recording=EditorSession(document:source);try recording.startActionRecording(name:"Flatten");try recording.execute(command)
    let action=try XCTUnwrap(recording.actionRecording?.snapshot),rendered=try RecordedActionRenderer.prepare(action,in:source)
    var replay=source;try rendered.command.apply(to:&replay);XCTAssertEqual(replay,recording.document)
    for event in ["flattenImage","$FltI"] {
      let program=try PhotoshopActionProgram(actionJSON:"[{\"_obj\":\"\(event)\"}]")
      let result=try program.applying(to:source,flattenRenderer:FlattenPreparation.command).session.document
      XCTAssertEqual(result,recording.document)
    }
    XCTAssertThrowsError(try PhotoshopActionProgram(actionJSON:"[{\"_obj\":\"flattenImage\",\"unexpected\":true}]"))
  }
}
