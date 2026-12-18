import Foundation
import PhotoCraftCore
import Testing

@Suite("Photoshop ExtendScript, UXP & .8bf Plugin Host")
struct PhotoshopScriptingAndPluginTests {
  private func sampleDocument() throws -> CraftDocument {
    var doc = try CraftDocument(width: 32, height: 32, depth: .u8, name: "ScriptTest")
    var surf = try Surface(width: 32, height: 32, depth: .u8, fill: Pixel(40.0 / 255.0, 120.0 / 255.0, 200.0 / 255.0, 1.0))
    for y in 0..<16 {
      for x in 0..<16 {
        surf.setPixel(x: x, y: y, Pixel(220.0 / 255.0, 60.0 / 255.0, 30.0 / 255.0, 1.0))
      }
    }
    doc.layers[0].content = .raster(surf)
    doc.activeLayerID = doc.layers[0].id
    return doc
  }

  @Test("ExtendScript .jsx DOM and ActionDescriptor/executeAction execute live on CraftDocument")
  func extendScriptDOMAndExecuteAction() throws {
    var doc = try sampleDocument()
    let beforeData: Data
    if case .raster(let s) = doc.layers[0].content {
      beforeData = try s.rgbaData(depth: .u8)
    } else {
      Issue.record("Expected raster layer")
      return
    }

    let jsx = """
      #target photoshop
      var doc = app.activeDocument;
      $.writeln("Doc: " + doc.name + " " + doc.width + "x" + doc.height);
      var dup = doc.activeLayer.duplicate();
      dup.name = "Glow Pass";
      dup.opacity = 75;
      dup.blendMode = BlendMode.SCREEN;
      dup.applyGaussianBlur(2.0);
      var desc = new ActionDescriptor();
      desc.putUnitDouble(charIDToTypeID("Rds "), charIDToTypeID("#Pxl"), 1.5);
      executeAction(charIDToTypeID("GsnB"), desc, DialogModes.NO);
      doc.layers.length;
    """
    let rep = PhotoshopScriptingEngine.run(script: jsx, on: &doc)
    #expect(rep.ok, "ExtendScript failed: \(rep.error ?? "")")
    #expect(rep.returnValue == "2")
    #expect(rep.actionsExecuted == 1)
    #expect(rep.stdout.first == "Doc: ScriptTest 32x32")
    #expect(doc.layers.count == 2)
    #expect(doc.layers[1].name == "Glow Pass")
    #expect(abs(doc.layers[1].opacity - 0.75) < 0.01)
    #expect(doc.layers[1].blendMode == .screen)
    if case .raster(let s) = doc.layers[1].content {
      let afterData = try s.rgbaData(depth: .u8)
      #expect(afterData != beforeData)
    } else {
      Issue.record("Expected raster layer after ExtendScript")
    }
  }

  @Test("UXP manifest.json + require('photoshop') batchPlay executes end-to-end")
  func uxpManifestAndBatchPlay() throws {
    let dir = FileManager.default.temporaryDirectory
      .appendingPathComponent("photato_uxp_test_\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let manifest = #"{"id":"com.photato.test.uxp","name":"Test UXP","version":"1.0.0","main":"index.js"}"#
    try manifest.write(to: dir.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)

    let js = """
      const { app, action, core } = require("photoshop");
      core.executeAsModal(function() {
        action.batchPlay([
          { _obj: "invert" },
          { _obj: "gaussianBlur", radius: { _unit: "pixelsUnit", _value: 1.5 } }
        ]);
      });
    """
    try js.write(to: dir.appendingPathComponent("index.js"), atomically: true, encoding: .utf8)

    var doc = try sampleDocument()
    let beforeData: Data
    if case .raster(let s) = doc.layers[0].content {
      beforeData = try s.rgbaData(depth: .u8)
    } else {
      return
    }
    let report = try PhotoshopPluginHost.runPlugin(at: dir, on: &doc)
    #expect(report.ok, "UXP failed: \(report.message)")
    #expect(report.kind == .uxp)
    #expect(report.scriptReport?.actionsExecuted == 2)
    if case .raster(let s) = doc.layers[0].content {
      let afterData = try s.rgbaData(depth: .u8)
      #expect(afterData != beforeData)
    }
  }

  @Test("Adobe .8bf FilterRecord C-ABI pipeline inverts RGB bit-exactly")
  func adobe8bfFilterRecordCABI() throws {
    let entry: PSFilterEntrypoint = { selector, recordPtr, _, resultPtr in
      let rec = recordPtr.assumingMemoryBound(to: PSFilterRecord.self)
      switch selector {
      case kPSFilterSelectorPrepare:
        rec.pointee.bufferSpace = 0
        resultPtr.pointee = 0
      case kPSFilterSelectorStart:
        rec.pointee.inRect = rec.pointee.filterRect
        rec.pointee.outRect = rec.pointee.filterRect
        rec.pointee.inLoPlane = 0
        rec.pointee.inHiPlane = 2
        rec.pointee.outLoPlane = 0
        rec.pointee.outHiPlane = 2
        resultPtr.pointee = 0
      case kPSFilterSelectorContinue:
        let w = Int(rec.pointee.outRect.right - rec.pointee.outRect.left)
        let h = Int(rec.pointee.outRect.bottom - rec.pointee.outRect.top)
        let rowBytes = Int(rec.pointee.inRowBytes)
        if let inRaw = rec.pointee.inData, let outRaw = rec.pointee.outData {
          let inBytes = inRaw.assumingMemoryBound(to: UInt8.self)
          let outBytes = outRaw.assumingMemoryBound(to: UInt8.self)
          for y in 0..<h {
            for x in 0..<w {
              let off = y * rowBytes + x * 3
              outBytes[off] = 255 &- inBytes[off]
              outBytes[off + 1] = 255 &- inBytes[off + 1]
              outBytes[off + 2] = 255 &- inBytes[off + 2]
            }
          }
        }
        rec.pointee.inRect = PSVRect()
        rec.pointee.outRect = PSVRect()
        resultPtr.pointee = 0
      case kPSFilterSelectorFinish:
        resultPtr.pointee = 0
      default:
        resultPtr.pointee = 0
      }
    }

    var doc = try sampleDocument()
    let before: [UInt8]
    if case .raster(let s) = doc.layers[0].content {
      before = [UInt8](try s.rgbaData(depth: .u8))
    } else {
      return
    }
    try PhotoshopPluginHost.executeFilterEntrypointInProcess(entry, on: &doc)
    if case .raster(let s) = doc.layers[0].content {
      let after = [UInt8](try s.rgbaData(depth: .u8))
      #expect(after.count == before.count)
      for i in stride(from: 0, to: before.count, by: 4) {
        #expect(after[i] == 255 &- before[i])
        #expect(after[i + 1] == 255 &- before[i + 1])
        #expect(after[i + 2] == 255 &- before[i + 2])
        #expect(after[i + 3] == before[i + 3])
      }
    }
    #expect(PhotoshopScriptingEngine.charIDToTypeID("GsnB") == 0x4773_6E42)
  }
}
