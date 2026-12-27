import Foundation
import JavaScriptCore

public struct PhotoshopScriptReport: Codable, Sendable {
  public var ok: Bool
  public var returnValue: String
  public var stdout: [String]
  public var alerts: [String]
  public var actionsExecuted: Int
  public var error: String?
}

public enum PhotoshopScriptingEngine {
  public static func charIDToTypeID(_ s: String) -> Int32 {
    var bytes: [UInt8] = [0x20, 0x20, 0x20, 0x20]
    for (i, b) in s.utf8.prefix(4).enumerated() {
      bytes[i] = b
    }
    let u =
      (UInt32(bytes[0]) << 24)
      | (UInt32(bytes[1]) << 16)
      | (UInt32(bytes[2]) << 8)
      | UInt32(bytes[3])
    return Int32(bitPattern: u)
  }

  public static func typeIDToCharID(_ id: Int32) -> String {
    let u = UInt32(bitPattern: id)
    let bytes: [UInt8] = [
      UInt8((u >> 24) & 0xFF),
      UInt8((u >> 16) & 0xFF),
      UInt8((u >> 8) & 0xFF),
      UInt8(u & 0xFF),
    ]
    return String(bytes: bytes, encoding: .isoLatin1) ?? "    "
  }

  /// Executes Photoshop ExtendScript (`.jsx`) or UXP (`require("photoshop")` / `batchPlay`)
  /// directly against `document` using Apple's JavaScriptCore runtime.
  public static func run(
    script rawSource: String,
    on document: inout CraftDocument
  ) -> PhotoshopScriptReport {
    // Strip ExtendScript `#target` / `#include` preprocessor lines so JSContext parses cleanly
    let source = rawSource
      .split(separator: "\n", omittingEmptySubsequences: false)
      .map { line -> String in
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.hasPrefix("#") ? "" : String(line)
      }
      .joined(separator: "\n")

    guard let ctx = JSContext() else {
      return PhotoshopScriptReport(
        ok: false, returnValue: "", stdout: [], alerts: [], actionsExecuted: 0,
        error: "Failed to initialize JavaScriptCore context."
      )
    }

    var workingDoc = document
    if workingDoc.activeLayerID == nil {
      workingDoc.activeLayerID = workingDoc.layers.last?.id
    }
    var stdout: [String] = []
    var alerts: [String] = []
    var actionsExecuted = 0
    var jsError: String?
    var stringIDTable: [Int32: String] = [:]
    var reverseStringIDTable: [String: Int32] = [:]
    var nextStringID: Int32 = 0x0100_0000

    ctx.exceptionHandler = { _, exception in
      jsError = exception?.toString() ?? "Unknown JavaScript exception"
    }

    func resolveTypeID(_ id: Int32) -> String {
      if let s = stringIDTable[id] { return s }
      return typeIDToCharID(id)
    }

    // Native host bridge closures called by the injected Photoshop DOM & UXP shim
    let hostLog: @convention(block) (String) -> Void = { msg in
      stdout.append(msg)
    }
    let hostAlert: @convention(block) (String) -> Void = { msg in
      alerts.append(msg)
      stdout.append("[alert] \(msg)")
    }
    let hostCharID: @convention(block) (String) -> Int32 = { s in
      charIDToTypeID(s)
    }
    let hostStringID: @convention(block) (String) -> Int32 = { s in
      if s.utf8.count == 4 && s.allSatisfy({ $0.isASCII }) {
        return charIDToTypeID(s)
      }
      if let existing = reverseStringIDTable[s] { return existing }
      let id = nextStringID
      nextStringID += 1
      reverseStringIDTable[s] = id
      stringIDTable[id] = s
      return id
    }
    let hostTypeToChar: @convention(block) (Int32) -> String = { id in
      typeIDToCharID(id)
    }
    let hostTypeToString: @convention(block) (Int32) -> String = { id in
      resolveTypeID(id)
    }
    let hostDocInfo: @convention(block) () -> [String: Any] = {
      let activeIdx =
        workingDoc.activeLayerID.flatMap { aid in
          workingDoc.layers.firstIndex(where: { $0.id == aid })
        } ?? max(0, workingDoc.layers.count - 1)
      let layers: [[String: Any]] = workingDoc.layers.reversed().map { l in
        [
          "id": l.id.uuidString,
          "name": l.name,
          "visible": l.visible,
          "opacity": Double(l.opacity * 100.0),
          "blendMode": "\(l.blendMode)".uppercased(),
          "isBackgroundLayer": l.background == true,
        ]
      }
      return [
        "name": workingDoc.name,
        "width": workingDoc.width,
        "height": workingDoc.height,
        "resolution": workingDoc.pixelsPerInch,
        "activeLayerID": workingDoc.layers.indices.contains(activeIdx)
          ? workingDoc.layers[activeIdx].id.uuidString : "",
        "layers": layers,
      ]
    }
    let hostLayerMutate: @convention(block) (String, String, Any) -> Void = { idStr, prop, val in
      guard let uuid = UUID(uuidString: idStr),
        let idx = workingDoc.layers.firstIndex(where: { $0.id == uuid })
      else { return }
      switch prop {
      case "name":
        if let s = val as? String { workingDoc.layers[idx].name = s }
      case "visible":
        if let b = val as? Bool { workingDoc.layers[idx].visible = b }
      case "opacity":
        if let n = val as? Double {
          workingDoc.layers[idx].opacity = Float(min(100.0, max(0.0, n)) / 100.0)
        }
      case "blendMode":
        if let s = val as? String, let bm = mapScriptBlendMode(s) {
          workingDoc.layers[idx].blendMode = bm
        }
      default: break
      }
    }
    let hostLayerOp: @convention(block) (String, String, [Any]) -> String = { idStr, op, args in
      let targetID = UUID(uuidString: idStr) ?? workingDoc.activeLayerID
      guard let lid = targetID,
        let pos = workingDoc.layers.firstIndex(where: { $0.id == lid })
      else { return "" }
      workingDoc.activeLayerID = lid

      switch op {
      case "duplicate":
        var copy = workingDoc.layers[pos]
        copy.id = UUID()
        copy.background = false
        copy.name = "\(copy.name) copy"
        workingDoc.layers.insert(copy, at: pos + 1)
        workingDoc.activeLayerID = copy.id
        return copy.id.uuidString
      case "remove":
        if workingDoc.layers.count > 1 {
          workingDoc.layers.remove(at: pos)
          workingDoc.activeLayerID = workingDoc.layers.last?.id
        }
        return ""
      case "translate":
        let dx = Int((args.first as? Double ?? 0).rounded())
        let dy = Int((args.dropFirst().first as? Double ?? 0).rounded())
        workingDoc.layers[pos].x += dx
        workingDoc.layers[pos].y += dy
        return lid.uuidString
      case "invert":
        applyRasterInPlace(at: pos, in: &workingDoc) { surface in
          try surface.mapPixels { _, _, p in Pixel(1 - p.r, 1 - p.g, 1 - p.b, p.a) }
        }
        return lid.uuidString
      case "desaturate":
        applyRasterInPlace(at: pos, in: &workingDoc) { surface in
          try surface.mapPixels { _, _, p in
            let hi = max(p.r, max(p.g, p.b))
            let lo = min(p.r, min(p.g, p.b))
            let g = (hi + lo) * 0.5
            return Pixel(g, g, g, p.a)
          }
        }
        return lid.uuidString
      case "applyGaussianBlur":
        var f = RasterFilter(.gaussianBlur)
        f.radius = max(0.1, args.first as? Double ?? 2.0)
        try? RasterFilterEngine.apply(f, to: lid, in: &workingDoc)
        return lid.uuidString
      case "applyUnSharpMask":
        var f = RasterFilter(.unsharpMask)
        f.amount = args.first as? Double ?? 100.0
        f.radius = max(0.1, args.dropFirst().first as? Double ?? 1.5)
        f.threshold = max(0.0, args.dropFirst(2).first as? Double ?? 0.0)
        try? RasterFilterEngine.apply(f, to: lid, in: &workingDoc)
        return lid.uuidString
      case "applyHighPass":
        var f = RasterFilter(.highPass)
        f.radius = max(0.1, args.first as? Double ?? 4.0)
        try? RasterFilterEngine.apply(f, to: lid, in: &workingDoc)
        return lid.uuidString
      case "applySharpen":
        try? RasterFilterEngine.apply(RasterFilter(.sharpen), to: lid, in: &workingDoc)
        return lid.uuidString
      case "applySharpenMore":
        try? RasterFilterEngine.apply(RasterFilter(.sharpenMore), to: lid, in: &workingDoc)
        return lid.uuidString
      case "applyMedianNoise":
        var f = RasterFilter(.median)
        f.radius = max(1.0, args.first as? Double ?? 2.0)
        try? RasterFilterEngine.apply(f, to: lid, in: &workingDoc)
        return lid.uuidString
      case "applyMotionBlur":
        var f = RasterFilter(.motionBlur)
        f.angle = args.first as? Double ?? 0.0
        f.distance = max(1.0, args.dropFirst().first as? Double ?? 10.0)
        try? RasterFilterEngine.apply(f, to: lid, in: &workingDoc)
        return lid.uuidString
      case "addLayer":
        if let surf = try? Surface(width: workingDoc.width, height: workingDoc.height, depth: workingDoc.depth) {
          let layer = Layer(name: "Layer \(workingDoc.layers.count + 1)", content: .raster(surf))
          workingDoc.layers.append(layer)
          workingDoc.activeLayerID = layer.id
          return layer.id.uuidString
        }
        return ""
      default:
        return lid.uuidString
      }
    }

    let hostExecAction: @convention(block) (String, String) -> Int = { eventName, fieldsJSON in
      let eventID = normalizeEventID(eventName)
      var fields: [String: PsActionValue] = [:]
      if let data = fieldsJSON.data(using: .utf8),
        let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
      {
        for (k, v) in obj {
          fields[normalizeFieldKey(k)] = jsonToPsValue(v)
        }
      }
      // Handle invert/desaturate directly as well as all AdobeATNPlayer events
      if eventID == "Invr" || eventID == "invert" {
        if let lid = workingDoc.activeLayerID,
          let pos = workingDoc.layers.firstIndex(where: { $0.id == lid })
        {
          applyRasterInPlace(at: pos, in: &workingDoc) { surface in
            try surface.mapPixels { _, _, p in Pixel(1 - p.r, 1 - p.g, 1 - p.b, p.a) }
          }
          actionsExecuted += 1
          return 1
        }
      } else if eventID == "Dstt" || eventID == "desaturate" {
        if let lid = workingDoc.activeLayerID,
          let pos = workingDoc.layers.firstIndex(where: { $0.id == lid })
        {
          applyRasterInPlace(at: pos, in: &workingDoc) { surface in
            try surface.mapPixels { _, _, p in
              let g = (max(p.r, max(p.g, p.b)) + min(p.r, min(p.g, p.b))) * 0.5
              return Pixel(g, g, g, p.a)
            }
          }
          actionsExecuted += 1
          return 1
        }
      }
      let desc = PsActionDescriptor(name: "", classID: eventID, fields: fields)
      let step = AdobeATNStep(
        expanded: false, enabled: true, withDialog: false, dialogOptions: 0,
        eventID: eventID, displayName: eventName, descriptor: desc
      )
      let action = AdobeATNAction(
        functionKey: 0, shiftKey: false, commandKey: false, colorIndex: 0,
        name: "ExtendScript Action", expanded: false, steps: [step]
      )
      let rep = AdobeATNPlayer.play(action, on: &workingDoc)
      actionsExecuted += 1
      return rep.executedSteps
    }

    ctx.setObject(hostLog, forKeyedSubscript: "__psLog" as NSString)
    ctx.setObject(hostAlert, forKeyedSubscript: "__psAlert" as NSString)
    ctx.setObject(hostCharID, forKeyedSubscript: "__psCharID" as NSString)
    ctx.setObject(hostStringID, forKeyedSubscript: "__psStringID" as NSString)
    ctx.setObject(hostTypeToChar, forKeyedSubscript: "__psTypeToChar" as NSString)
    ctx.setObject(hostTypeToString, forKeyedSubscript: "__psTypeToString" as NSString)
    ctx.setObject(hostDocInfo, forKeyedSubscript: "__psDocInfo" as NSString)
    ctx.setObject(hostLayerMutate, forKeyedSubscript: "__psLayerMutate" as NSString)
    ctx.setObject(hostLayerOp, forKeyedSubscript: "__psLayerOp" as NSString)
    ctx.setObject(hostExecAction, forKeyedSubscript: "__psExecAction" as NSString)

    ctx.evaluateScript(photoshopDOMBootstrapJS)
    let evalSource: String
    if source.contains("require(\"photoshop\")") || source.contains("require('photoshop')") {
      evalSource = "(function(module, exports) {\n\(source)\n})({ exports: {} }, {});"
    } else {
      evalSource = source
    }
    let result = ctx.evaluateScript(evalSource)

    if let err = jsError {
      return PhotoshopScriptReport(
        ok: false, returnValue: "", stdout: stdout, alerts: alerts,
        actionsExecuted: actionsExecuted, error: err
      )
    }

    document = workingDoc
    let retStr = result?.isUndefined == true ? "undefined" : (result?.toString() ?? "")
    return PhotoshopScriptReport(
      ok: true, returnValue: retStr, stdout: stdout, alerts: alerts,
      actionsExecuted: actionsExecuted, error: nil
    )
  }

  private static func applyRasterInPlace(
    at index: Int,
    in doc: inout CraftDocument,
    transform: (inout Surface) throws -> Void
  ) {
    if case .raster(var s) = doc.layers[index].content {
      if (try? transform(&s)) != nil {
        doc.layers[index].content = .raster(s)
      }
    }
  }

  private static func mapScriptBlendMode(_ name: String) -> BlendMode? {
    switch name.uppercased() {
    case "NORMAL": return .normal
    case "DISSOLVE": return .dissolve
    case "DARKEN": return .darken
    case "MULTIPLY": return .multiply
    case "COLORBURN": return .colorBurn
    case "LINEARBURN": return .linearBurn
    case "LIGHTEN": return .lighten
    case "SCREEN": return .screen
    case "COLORDODGE": return .colorDodge
    case "LINEARDODGE": return .linearDodge
    case "OVERLAY": return .overlay
    case "SOFTLIGHT": return .softLight
    case "HARDLIGHT": return .hardLight
    case "VIVIDLIGHT": return .vividLight
    case "LINEARLIGHT": return .linearLight
    case "PINLIGHT": return .pinLight
    case "HARDMIX": return .hardMix
    case "DIFFERENCE": return .difference
    case "EXCLUSION": return .exclusion
    case "SUBTRACT": return .subtract
    case "DIVIDE": return .divide
    case "HUE": return .hue
    case "SATURATION": return .saturation
    case "COLOR": return .color
    case "LUMINOSITY": return .luminosity
    default: return AdobeATNPlayer.mapBlendMode(name)
    }
  }

  private static func normalizeEventID(_ name: String) -> String {
    switch name {
    case "gaussianBlur": return "GsnB"
    case "unsharpMask": return "UnsM"
    case "highPass": return "HghP"
    case "boxBlur": return "boxBlur"
    case "invert": return "Invr"
    case "desaturate": return "Dstt"
    case "duplicate": return "Dplc"
    case "delete": return "Dlt "
    default: return name
    }
  }

  private static func normalizeFieldKey(_ key: String) -> String {
    switch key {
    case "radius": return "Rds "
    case "amount": return "Amnt"
    case "threshold": return "Thsh"
    case "name": return "Nm  "
    default: return key
    }
  }

  private static func jsonToPsValue(_ val: Any) -> PsActionValue {
    if let b = val as? Bool { return .bool(b) }
    if let n = val as? NSNumber { return .double(n.doubleValue) }
    if let s = val as? String { return .string(s) }
    if let dict = val as? [String: Any] {
      if let u = dict["_unit"] as? String, let v = dict["_value"] as? Double {
        let unit = u == "pixelsUnit" ? "#Pxl" : (u == "percentUnit" ? "#Prc" : u)
        return .unitFloat(unit: unit, value: v)
      }
      if let e = dict["_enum"] as? String, let v = dict["_value"] as? String {
        return .enumValue(typeID: e, value: v)
      }
      var fields: [String: PsActionValue] = [:]
      for (k, fv) in dict where k != "_obj" {
        fields[normalizeFieldKey(k)] = jsonToPsValue(fv)
      }
      return .descriptor(PsActionDescriptor(name: "", classID: dict["_obj"] as? String ?? "", fields: fields))
    }
    if let arr = val as? [Any] {
      return .list(arr.map(jsonToPsValue))
    }
    return .bool(false)
  }

  private static let photoshopDOMBootstrapJS = """
  var $ = {
    version: "4.5.6",
    os: "macOS",
    writeln: function() { __psLog(Array.prototype.slice.call(arguments).join(" ")); },
    write: function() { __psLog(Array.prototype.slice.call(arguments).join(" ")); }
  };
  function alert(msg) { __psAlert(String(msg)); }
  function confirm() { return true; }
  function prompt(m, def) { return def || ""; }
  function charIDToTypeID(s) { return __psCharID(String(s)); }
  function stringIDToTypeID(s) { return __psStringID(String(s)); }
  function typeIDToCharID(id) { return __psTypeToChar(id | 0); }
  function typeIDToStringID(id) { return __psTypeToString(id | 0); }

  var DialogModes = { ALL: 1, ERROR: 2, NO: 3 };
  var BlendMode = {
    NORMAL: "NORMAL", DISSOLVE: "DISSOLVE", DARKEN: "DARKEN", MULTIPLY: "MULTIPLY",
    COLORBURN: "COLORBURN", LINEARBURN: "LINEARBURN", LIGHTEN: "LIGHTEN", SCREEN: "SCREEN",
    COLORDODGE: "COLORDODGE", LINEARDODGE: "LINEARDODGE", OVERLAY: "OVERLAY",
    SOFTLIGHT: "SOFTLIGHT", HARDLIGHT: "HARDLIGHT", VIVIDLIGHT: "VIVIDLIGHT",
    LINEARLIGHT: "LINEARLIGHT", PINLIGHT: "PINLIGHT", HARDMIX: "HARDMIX",
    DIFFERENCE: "DIFFERENCE", EXCLUSION: "EXCLUSION", SUBTRACT: "SUBTRACT",
    DIVIDE: "DIVIDE", HUE: "HUE", SATURATION: "SATURATION", COLOR: "COLOR", LUMINOSITY: "LUMINOSITY"
  };

  function ActionDescriptor() { this._fields = {}; }
  ActionDescriptor.prototype.putDouble = function(k, v) { this._fields[typeIDToStringID(k)] = v; };
  ActionDescriptor.prototype.putUnitDouble = function(k, u, v) {
    this._fields[typeIDToStringID(k)] = { _unit: typeIDToStringID(u), _value: v };
  };
  ActionDescriptor.prototype.putInteger = function(k, v) { this._fields[typeIDToStringID(k)] = v | 0; };
  ActionDescriptor.prototype.putBoolean = function(k, v) { this._fields[typeIDToStringID(k)] = !!v; };
  ActionDescriptor.prototype.putString = function(k, v) { this._fields[typeIDToStringID(k)] = String(v); };
  ActionDescriptor.prototype.putEnumerated = function(k, t, v) {
    this._fields[typeIDToStringID(k)] = { _enum: typeIDToStringID(t), _value: typeIDToStringID(v) };
  };
  ActionDescriptor.prototype.putObject = function(k, c, d) {
    var obj = Object.assign({ _obj: typeIDToStringID(c) }, d ? d._fields : {});
    this._fields[typeIDToStringID(k)] = obj;
  };
  ActionDescriptor.prototype.putReference = function() {};
  ActionDescriptor.prototype.putList = function() {};

  function ActionReference() { this._items = []; }
  ActionReference.prototype.putName = function(c, n) { this._items.push({ c: c, n: n }); };
  ActionReference.prototype.putEnumerated = function(c, t, v) { this._items.push({ c: c, t: t, v: v }); };
  ActionReference.prototype.putIndex = function(c, i) { this._items.push({ c: c, i: i }); };

  function ActionList() { this._items = []; }
  ActionList.prototype.putDouble = function(v) { this._items.push(v); };
  ActionList.prototype.putInteger = function(v) { this._items.push(v | 0); };

  function executeAction(eventID, desc, mode) {
    var ev = typeIDToStringID(eventID);
    var json = JSON.stringify(desc && desc._fields ? desc._fields : {});
    __psExecAction(ev, json);
  }

  function SolidColor() {
    this.rgb = { red: 0, green: 0, blue: 0, hexValue: "000000" };
  }

  function makeLayerProxy(layerID) {
    var proxy = { _id: layerID };
    Object.defineProperties(proxy, {
      name: {
        get: function() {
          var info = __psDocInfo();
          for (var i = 0; i < info.layers.length; i++) if (info.layers[i].id === layerID) return info.layers[i].name;
          return "";
        },
        set: function(v) { __psLayerMutate(layerID, "name", String(v)); }
      },
      visible: {
        get: function() {
          var info = __psDocInfo();
          for (var i = 0; i < info.layers.length; i++) if (info.layers[i].id === layerID) return info.layers[i].visible;
          return true;
        },
        set: function(v) { __psLayerMutate(layerID, "visible", !!v); }
      },
      opacity: {
        get: function() {
          var info = __psDocInfo();
          for (var i = 0; i < info.layers.length; i++) if (info.layers[i].id === layerID) return info.layers[i].opacity;
          return 100;
        },
        set: function(v) { __psLayerMutate(layerID, "opacity", Number(v)); }
      },
      blendMode: {
        get: function() {
          var info = __psDocInfo();
          for (var i = 0; i < info.layers.length; i++) if (info.layers[i].id === layerID) return info.layers[i].blendMode;
          return "NORMAL";
        },
        set: function(v) { __psLayerMutate(layerID, "blendMode", String(v)); }
      }
    });
    proxy.duplicate = function() { return makeLayerProxy(__psLayerOp(layerID, "duplicate", [])); };
    proxy.remove = function() { __psLayerOp(layerID, "remove", []); };
    proxy.translate = function(dx, dy) { __psLayerOp(layerID, "translate", [dx || 0, dy || 0]); };
    proxy.invert = function() { __psLayerOp(layerID, "invert", []); };
    proxy.desaturate = function() { __psLayerOp(layerID, "desaturate", []); };
    proxy.applyGaussianBlur = function(r) { __psLayerOp(layerID, "applyGaussianBlur", [r || 2.0]); };
    proxy.applyUnSharpMask = function(a, r, t) { __psLayerOp(layerID, "applyUnSharpMask", [a || 100, r || 1.5, t || 0]); };
    proxy.applyHighPass = function(r) { __psLayerOp(layerID, "applyHighPass", [r || 4.0]); };
    proxy.applySharpen = function() { __psLayerOp(layerID, "applySharpen", []); };
    proxy.applySharpenMore = function() { __psLayerOp(layerID, "applySharpenMore", []); };
    proxy.applyMedianNoise = function(r) { __psLayerOp(layerID, "applyMedianNoise", [r || 2]); };
    proxy.applyMotionBlur = function(a, d) { __psLayerOp(layerID, "applyMotionBlur", [a || 0, d || 10]); };
    return proxy;
  }

  function makeLayersCollection() {
    var col = {};
    Object.defineProperty(col, "length", {
      get: function() { return __psDocInfo().layers.length; }
    });
    col.add = function() {
      var id = __psLayerOp(__psDocInfo().activeLayerID, "addLayer", []);
      return makeLayerProxy(id);
    };
    col.getByName = function(name) {
      var ls = __psDocInfo().layers;
      for (var i = 0; i < ls.length; i++) if (ls[i].name === name) return makeLayerProxy(ls[i].id);
      return null;
    };
    return col;
  }

  var activeDocProxy = {};
  Object.defineProperties(activeDocProxy, {
    name: { get: function() { return __psDocInfo().name; } },
    width: { get: function() { return __psDocInfo().width; } },
    height: { get: function() { return __psDocInfo().height; } },
    resolution: { get: function() { return __psDocInfo().resolution; } },
    activeLayer: { get: function() { return makeLayerProxy(__psDocInfo().activeLayerID); } },
    artLayers: { get: function() { return makeLayersCollection(); } },
    layers: { get: function() { return makeLayersCollection(); } }
  });

  var app = {
    name: "Photato (Adobe Photoshop 27.2.0 Compatible)",
    version: "27.2.0",
    activeDocument: activeDocProxy,
    documents: [activeDocProxy],
    charIDToTypeID: charIDToTypeID,
    stringIDToTypeID: stringIDToTypeID,
    typeIDToCharID: typeIDToCharID,
    typeIDToStringID: typeIDToStringID,
    executeAction: executeAction
  };

  function Window(type, title) {
    this.type = type || "dialog";
    this.text = title || "Dialog";
    this.children = [];
    this.add = function(kind, bounds, label) {
      var ctrl = { type: kind || "statictext", text: label || "", value: true };
      this.children.push(ctrl);
      return ctrl;
    };
    this.show = function() { return 1; };
    this.close = function() {};
  }

  function require(mod) {
    if (mod === "photoshop") {
      return {
        app: app,
        core: {
          executeAsModal: function(fn) { return fn(); }
        },
        imaging: {
          getPixels: function() {
            return { imageData: { width: app.activeDocument.width, height: app.activeDocument.height, components: 4 } };
          },
          putPixels: function() {}
        },
        action: {
          batchPlay: function(descs) {
            var out = [];
            for (var i = 0; i < descs.length; i++) {
              var d = descs[i] || {};
              var obj = d._obj || "";
              var executed = __psExecAction(obj, JSON.stringify(d));
              out.push({ _obj: obj, executed: executed });
            }
            return out;
          }
        }
      };
    }
    if (mod === "uxp") {
      return {
        storage: {
          localFileSystem: {
            getTemporaryFolder: function() {
              return { nativePath: "/tmp", isFolder: true, createFile: function(n) { return { nativePath: "/tmp/" + n, isFile: true, write: function() {}, read: function() { return ""; } }; } };
            },
            getEntryWithUrl: function(u) { return { nativePath: String(u).replace("file://", ""), isFile: true, write: function() {}, read: function() { return ""; } }; }
          }
        }
      };
    }
    return {};
  }
  """
}
