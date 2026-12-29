import XCTest
@testable import PhotoCraftCore

final class PhotoshopExtendScriptParityTests: XCTestCase {
  func testRecursiveIncludeEvalFileDiskIOAndMultiDocumentWorkflow() throws {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("photato-jsx-test-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmp) }

    let libURL = tmp.appendingPathComponent("helper_lib.jsx")
    try """
    function makeBannerName(tag) { return "Banner_" + tag; }
    """.write(to: libURL, atomically: true, encoding: .utf8)

    let evalURL = tmp.appendingPathComponent("extra_eval.jsx")
    try """
    var EXTRA_FACTOR = 2;
    """.write(to: evalURL, atomically: true, encoding: .utf8)

    let mainURL = tmp.appendingPathComponent("main.jsx")
    let outTxtPath = tmp.appendingPathComponent("report.txt").path
    let savedDocPath = tmp.appendingPathComponent("saved.photato").path

    let script = """
    #target photoshop
    #include "helper_lib.jsx"
    $.evalFile("\(evalURL.path)");

    var d1 = app.documents.add(64, 48, 72, makeBannerName("One"));
    var txtLayer = d1.artLayers.add();
    txtLayer.kind = LayerKind.TEXT;
    txtLayer.textItem.contents = "Hello Photato";
    txtLayer.textItem.size = 18 * EXTRA_FACTOR;
    txtLayer.name = "Title";

    d1.selection.select([[4, 4], [20, 4], [20, 20], [4, 20]]);
    var bgLayer = d1.artLayers[1];
    d1.activeLayer = bgLayer;
    bgLayer.invert();
    d1.resizeImage(32, 24);
    d1.saveAs(new File("\(savedDocPath)"), new PhotoshopSaveOptions());

    var d2 = d1.duplicate("CopyDoc");
    d2.flatten();

    var f = new File("\(outTxtPath)");
    f.open("w");
    f.writeln("docs=" + app.documents.length);
    f.writeln("d1=" + d1.name + ":" + d1.width + "x" + d1.height);
    f.writeln("title=" + d1.artLayers.getByName("Title").textItem.contents + ":" + d1.artLayers.getByName("Title").textItem.size);
    f.close();

    var folder = new Folder("\(tmp.path)");
    var jsxFiles = folder.getFiles("*.jsx");
    $.writeln("jsxCount=" + jsxFiles.length);
    jsxFiles.length;
    """
    try script.write(to: mainURL, atomically: true, encoding: .utf8)

    var docs: [PhotoshopScriptDocumentEntry] = []
    var active = 0
    let t0 = Date()
    let rep = PhotoshopScriptingEngine.run(script: script, scriptURL: mainURL, documents: &docs, activeIndex: &active)
    let elapsed = Date().timeIntervalSince(t0)

    XCTAssertTrue(rep.ok, "ExtendScript failed: \(rep.error ?? "")")
    XCTAssertLessThan(elapsed, 1.0, "Full multi-doc + resize + File I/O script should run fast, took \(elapsed)s")
    XCTAssertEqual(docs.count, 2)
    XCTAssertEqual(docs[0].document.name, "Banner_One")
    XCTAssertEqual(docs[0].document.width, 32)
    XCTAssertEqual(docs[0].document.height, 24)
    XCTAssertEqual(docs[1].document.name, "CopyDoc")
    XCTAssertEqual(docs[1].document.layers.count, 1)
    XCTAssertTrue(FileManager.default.fileExists(atPath: savedDocPath))

    let reportText = try String(contentsOfFile: outTxtPath, encoding: .utf8)
    XCTAssertTrue(reportText.contains("docs=2"))
    XCTAssertTrue(reportText.contains("d1=Banner_One:32x24"))
    XCTAssertTrue(reportText.contains("title=Hello Photato:36"))
    XCTAssertEqual(rep.returnValue, "3")
  }

  func testInteractiveScriptUIBridgeSyncsWidgetsBackToJS() throws {
    final class CaptureBox: @unchecked Sendable {
      var title = ""
      var widgets: [ScriptUIWidget] = []
    }
    let box = CaptureBox()
    let bridge = PhotoshopScriptHostBridge(
      onShowScriptUI: { title, widgets in
        box.title = title
        box.widgets = widgets
        var res = ScriptUIResult(code: 1)
        func walk(_ list: [ScriptUIWidget]) {
          for w in list {
            if w.type == "edittext" { res.textValues[w.id] = "NeonMode" }
            if w.type == "checkbox" { res.boolValues[w.id] = true }
            if w.type == "slider" { res.numValues[w.id] = 42.5 }
            if w.type == "dropdownlist" { res.selectionIndices[w.id] = 1 }
            walk(w.children)
          }
        }
        walk(widgets)
        return res
      }
    )

    let script = """
    var w = new Window("dialog", "Custom Sharpen");
    var p = w.add("panel", undefined, "Options");
    var nameInput = p.add("edittext", undefined, "Default");
    var autoCheck = p.add("checkbox", undefined, "Auto");
    var amtSlider = p.add("slider", undefined, 10, 0, 100);
    var modeDrop = p.add("dropdownlist", undefined, ["Soft", "Crisp", "Ultra"]);
    var ok = w.show();
    ok + "|" + nameInput.text + "|" + autoCheck.value + "|" + amtSlider.value + "|" + modeDrop.selection.text;
    """

    var doc = try CraftDocument(width: 32, height: 32, depth: .u8)
    let rep = PhotoshopScriptingEngine.run(script: script, on: &doc, bridge: bridge)
    XCTAssertTrue(rep.ok, "ScriptUI test failed: \(rep.error ?? "")")
    XCTAssertEqual(box.title, "Custom Sharpen")
    XCTAssertEqual(box.widgets.count, 1)
    XCTAssertEqual(rep.returnValue, "1|NeonMode|true|42.5|Crisp")
  }

  func testBenchmarkActionManagerPipelineAndHiresTimer() throws {
    let script = """
    $.hiresTimer;
    var d = app.documents.add(64, 48, 72, "BenchUnit");
    executeAction(stringIDToTypeID("newPlacedLayer"), undefined, DialogModes.NO);
    var autoD = new ActionDescriptor();
    autoD.putBoolean(stringIDToTypeID("sampleAllLayers"), false);
    executeAction(stringIDToTypeID("autoCutout"), autoD, DialogModes.NO);
    var cropD = new ActionDescriptor();
    cropD.putBoolean(charIDToTypeID("Dlt "), true);
    executeAction(charIDToTypeID("Crop"), cropD, DialogModes.NO);
    var imgD = new ActionDescriptor();
    imgD.putUnitDouble(charIDToTypeID("Wdth"), charIDToTypeID("#Pxl"), 120);
    executeAction(charIDToTypeID("ImgS"), imgD, DialogModes.NO);
    var cnvD = new ActionDescriptor();
    cnvD.putBoolean(charIDToTypeID("Rltv"), true);
    cnvD.putUnitDouble(charIDToTypeID("Wdth"), charIDToTypeID("#Pxl"), 40);
    cnvD.putEnumerated(charIDToTypeID("Hrzn"), charIDToTypeID("HrzL"), charIDToTypeID("Left"));
    executeAction(charIDToTypeID("CnvS"), cnvD, DialogModes.NO);
    var ch = charIDToTypeID("Chnl");
    var r1 = new ActionReference(); r1.putProperty(ch, charIDToTypeID("fsel"));
    var r2 = new ActionReference(); r2.putEnumerated(ch, ch, charIDToTypeID("Trsp"));
    var sd = new ActionDescriptor(); sd.putReference(charIDToTypeID("null"), r1); sd.putReference(charIDToTypeID("T   "), r2);
    executeAction(charIDToTypeID("setd"), sd, DialogModes.NO);
    activeDocument.selection.invert();
    var hBefore = activeDocument.activeHistoryState;
    activeDocument.selection.deselect();
    var hadSel = (hBefore != activeDocument.activeHistoryState);
    if (hadSel) activeDocument.activeHistoryState = hBefore;
    activeDocument.selection.expand(new UnitValue(6, "px"));
    var dup = activeDocument.activeLayer.duplicate();
    dup.rasterize(RasterizeType.ENTIRELAYER);
    var cafD = new ActionDescriptor();
    cafD.putEnumerated(stringIDToTypeID("cafOutput"), stringIDToTypeID("cafOutput"), stringIDToTypeID("cafOutputToNewLayer"));
    executeAction(stringIDToTypeID("cafWorkspace"), cafD, DialogModes.NO);
    var us = $.hiresTimer;
    hadSel + "|" + activeDocument.width.value + "x" + activeDocument.height.value + "|" + activeDocument.layers.length + "|" + (us >= 0);
    """
    var docs: [PhotoshopScriptDocumentEntry] = []
    var active = 0
    let rep = PhotoshopScriptingEngine.run(script: script, documents: &docs, activeIndex: &active)
    XCTAssertTrue(rep.ok, "Benchmark unit test failed: \(rep.error ?? "")")
    XCTAssertTrue(rep.returnValue.hasPrefix("true|160x"), "Got: \(rep.returnValue)")
    XCTAssertTrue(rep.returnValue.hasSuffix("|true"))
    XCTAssertEqual(docs.last?.document.layers.contains(where: { $0.name == "Content-Aware Fill" }), true)
  }
}
