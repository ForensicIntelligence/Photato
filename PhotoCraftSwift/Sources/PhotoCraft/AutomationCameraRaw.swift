import Foundation
import PhotoCraftCore
import PhotoCraftImaging

extension CameraRawSettings {
  static var apiSchema: [String: Any] { makeAPISchema(includesRenderedMasks: true) }
  static var adjustmentAPISchema: [String: Any] { makeAPISchema(includesRenderedMasks: false) }

  private static func makeAPISchema(includesRenderedMasks: Bool) -> [String: Any] {
    var properties: [String:Any] = [:]
    for c in controls { properties[c.key] = ["type":"number","minimum":c.minimum,"maximum":c.maximum,"default":c.initial] }
    let unit: [String:Any] = ["type":"number","minimum":0,"maximum":255]
    let point: [String:Any] = ["type":"array","minItems":2,"maxItems":2,"items":unit]
    for key in ["pointCurve","pointCurveRed","pointCurveGreen","pointCurveBlue"] { properties[key] = ["type":"array","maxItems":16,"items":point,"description":"Empty identity or 2–16 points with strictly increasing inputs."] }
    for key in ["hslHue","hslSat","hslLum"] { properties[key] = ["type":"array","minItems":8,"maxItems":8,"items":["type":"number","minimum":-100,"maximum":100]] }
    properties["curveSplits"] = ["type":"array","minItems":3,"maxItems":3,"items":["type":"number","minimum":5,"maximum":95],"description":"Strictly increasing region boundaries."]
    for key in ["gradeShadows","gradeMidtones","gradeHighlights","gradeGlobal"] { properties[key] = ["type":"object","additionalProperties":false,"properties":["hue":["type":"number","minimum":0,"maximum":360],"sat":["type":"number","minimum":0,"maximum":100],"lum":["type":"number","minimum":-100,"maximum":100]]] }
    properties["vignetteStyle"] = ["type":"string","enum":["highlightPriority","colorPriority","paintOverlay"]]
    properties["seed"] = ["type":"integer","minimum":0,"maximum":UInt32.max]
    properties["pixelScale"] = ["type":"number","minimum":0.01,"maximum":16]
    if includesRenderedMasks { properties["renderedMasks"] = RawLinearMaskAPI.schema }
    return ["type":"object","additionalProperties":false,"properties":properties]
  }
  static var apiCapabilities: [String:Any] {
    ["schema":apiSchema,"commands":["filter.apply","smartFilter.set",CameraRawXMPAPI.name,CameraRawDetectorAPI.name],"nativeArchiveVersion":21,
     "maskArchiveVersion":CameraRawSettings.localMaskArchiveVersion,
     "maskDetectionResultSchema":CameraRawDetectorAPI.resultSchema,
     "renderedGradientShortcuts":["linear":"G","radial":"J"],
     "localMaskCoordinates":"Normalized pixels of the layer or Smart Filter input.",
     "preset":"Load or save standard Camera Raw XMP for supported controls. Photato JSON presets retain all native values. XMP conversion is available through cameraRaw.settings.convert.",
     "controls":controls.map { ["key":$0.key,"title":$0.title,"group":$0.group] },
     "workflow":"RGB Camera Raw Filter with editable Smart Filters; sensor RAW decoding is not provided by this filter.",
     "adobe":"Published /v2/edit light, color saturation/vibrance, effects, noiseReduction, sharpness and sharpen subsets share this engine. Other edits and Camera Raw action descriptors fail explicitly.",
     "limits":"8,388,608 layer pixels, RGB image target; no Adobe pixel/model equivalence or PSD/PSB editable Camera Raw descriptor interchange."]
  }
}


enum CameraRawXMPAPI {
  static let name = "cameraRaw.settings.convert"
  static let definition = AutomationCommand.Definition(name: name,
    parameters: ["mode": "raw or rendered", "xmp": "Camera Raw XMP text", "settings": "Photato Camera Raw settings",
      "sourceDimensions": "Full-resolution RAW source width and height before Geometry"],
    description: "Convert Camera Raw XMP and Photato settings without changing the shared document.",
    optionalParameters: ["xmp", "settings", "sourceDimensions"])

  static func schema(_ key: String) -> [String: Any] {
    switch key {
    case "mode": return ["type": "string", "enum": ["raw", "rendered"]]
    case "xmp": return ["type": "string", "minLength": 1, "maxLength": CameraRawXMP.maximumBytes]
    case "sourceDimensions":
      let dimension: [String: Any] = ["type": "integer", "minimum": 1, "maximum": RawSourceIO.maximumDimension]
      return ["type": "object", "additionalProperties": false, "required": ["width", "height"],
        "properties": ["width": dimension, "height": dimension]]
    default: return ["anyOf": [RawDevelopment.apiSchema, CameraRawSettings.apiSchema]]
    }
  }

  static func packet(_ value: AutomationValue?) throws -> Data {
    guard case .string(let text) = value, !text.isEmpty, text.utf8.count <= CameraRawXMP.maximumBytes else {
      throw AutomationFailure(status: 400, message: "Camera Raw XMP must be text under 256 KiB.")
    }
    return Data(text.utf8)
  }

  static func convert(_ command: AutomationCommand) throws -> [String: Any] {
    let mode = try command.string("mode")
    guard mode == "raw" || mode == "rendered" else {
      throw AutomationFailure(status: 400, message: "Camera Raw settings mode must be raw or rendered.")
    }
    let xmp = command.parameters["xmp"]
    let settings = command.parameters["settings"]
    guard (xmp == nil) != (settings == nil) else {
      throw AutomationFailure(status: 400, message: "Supply either XMP text or a settings object.")
    }
    let dimensions: (width: Int, height: Int)?
    if let value = command.parameters["sourceDimensions"] {
      guard mode == "raw", settings != nil, case .object(let fields) = value,
        Set(fields.keys) == ["width", "height"],
        case .number(let width) = fields["width"], case .number(let height) = fields["height"],
        let w = Int(exactly: width), let h = Int(exactly: height) else {
        throw AutomationFailure(status: 400, message: "Supply integer source dimensions only when exporting RAW settings.")
      }
      dimensions = (w, h)
    } else { dimensions = nil }
    do {
      if xmp != nil {
        let data = try packet(xmp)
        let decoded = try mode == "raw"
          ? JSONEncoder().encode(CameraRawXMP.read(data, into: RawDevelopment()))
          : JSONEncoder().encode(CameraRawXMP.read(data))
        var object = try JSONSerialization.jsonObject(with: decoded) as! [String: Any]
        if mode == "raw" {
          object["temperature"] = object["temperature"] ?? NSNull()
          object["tint"] = object["tint"] ?? NSNull()
        }
        return ["mode": mode, "settings": object]
      }
      guard let settings else { throw CraftError.invalid("Missing Camera Raw settings.") }
      let data = try JSONSerialization.data(withJSONObject: settings.jsonValue, options: .fragmentsAllowed)
      let output = try mode == "raw"
        ? CameraRawXMP.write(RawDevelopment.decodeJSON(data), sourceDimensions: dimensions)
        : CameraRawXMP.write(CameraRawSettings.decodeJSON(data))
      return ["mode": mode, "xmp": String(decoding: output, as: UTF8.self)]
    } catch let failure as AutomationFailure { throw failure }
    catch { throw AutomationFailure(status: 400, message: error.localizedDescription) }
  }
}

enum CameraRawMaskDetection: Sendable {
  case automatic(RawAutomaticMaskEdit)
  case landscape(RawLandscapeMaskEdit)
  case people(RawPeopleMaskEdit)

  func settings(for source: Surface, base: CameraRawSettings, detector: any ForegroundDetecting) async throws
    -> (settings: CameraRawSettings, group: UUID, component: UUID) {
    var current = RawDevelopment()
    current.localMasks = base.renderedMasks
    let image = RawSourceIO.MaskDetectionSource.rendered(source)
    let result: (settings: RawDevelopment, group: UUID, component: UUID)
    switch self {
    case .automatic(let edit):
      try edit.validate(in: current)
      let coverage = try await RawSourceIO.automaticMask(edit.region, in: image,
        objectGuide: edit.objectGuide, detector: detector)
      result = try edit.applying(coverage, to: current)
    case .landscape(let edit):
      try edit.validate(in: current)
      let analysis = try await RawSourceIO.analyzeLandscape(in: image)
      result = try edit.applying(await analysis.coverage(for: edit.componentFeatures), to: current)
    case .people(let edit):
      try edit.validate(in: current)
      let analysis = try await RawSourceIO.analyzePeople(in: image)
      result = try await analysis.apply(edit, to: current)
    }
    var output = base
    output.renderedMasks = result.settings.localMasks
    try output.validate()
    return (output, result.group, result.component)
  }
}

enum CameraRawDetectorAPI {
  static let name = "cameraRaw.mask.detect"
  static let definition = AutomationCommand.Definition(name: name,
    parameters: ["layerID": "Rendered RGB layer UUID", "filterID": "Optional Camera Raw Smart Filter UUID",
      "automaticMask": "Local Subject, Sky, Background, Landscape, Objects or People mask request",
      "settings": "Optional Camera Raw settings to extend, defaults to the existing Smart Filter settings"],
    description: "Return editable layer-coordinate Camera Raw settings. Detection does not change pixels, selection, or history.",
    optionalParameters: ["settings", "filterID"])

  static func schema(_ key: String) -> [String: Any] {
    switch key {
    case "settings": CameraRawSettings.apiSchema
    case "automaticMask": RawLinearMaskAPI.automaticRequestSchema
    default: ["type": "string", "format": "uuid"]
    }
  }

  static var resultSchema: [String: Any] {
    ["type": "object", "additionalProperties": false,
     "required": ["revision", "layerID", "groupID", "componentID", "settings"],
     "properties": ["revision": ["type": "string"], "layerID": schema("layerID"),
       "groupID": schema("layerID"), "componentID": schema("layerID"), "settings": CameraRawSettings.apiSchema]]
  }
}

extension AutomationService {
  func detectCameraRawMask(_ command: AutomationCommand, document: CraftNSDocument, shareID: UUID)
    async throws -> [String: Any] {
    let store = document.store
    let original = store.document
    let expected = revision(store)
    guard command.revision == expected else { throw AutomationFailure(status: 409, message: "Stale document revision.") }
    let layerID = try command.actionUUID("layerID")
    guard original.colorMode == .rgb, let layer = original.layers.first(where: { $0.id == layerID }) else {
      throw AutomationFailure(status: 422, message: "Select an RGB image layer.")
    }
    let filterID = try command.parameters["filterID"].map { _ in try command.actionUUID("filterID") }
    let existing: CameraRawSettings?
    if let filterID {
      guard let filter = layer.smartFilters?.filters.first(where: { $0.id == filterID }),
        filter.filter.kind == .cameraRaw else {
        throw AutomationFailure(status: 404, message: "Camera Raw Smart Filter not found.")
      }
      existing = filter.filter.cameraRaw
    } else { existing = nil }

    let supplied: CameraRawSettings?
    do {
      supplied = try command.parameters["settings"].map { value in
        try CameraRawSettings.decodeJSON(JSONSerialization.data(withJSONObject: value.jsonValue, options: .fragmentsAllowed))
      }
    } catch { throw AutomationFailure(status: 400, message: error.localizedDescription) }
    let base = supplied ?? existing ?? CameraRawSettings()
    let request = try command.automaticCameraRawMaskRequest()
    let detector = store.foregroundDetector
    let draft = FilterDraft(id: layerID, filter: RasterFilter(.cameraRaw), filterID: filterID)
    let startingToken = token
    let worker = Task.detached(priority: .userInitiated) {
      guard case .raster(let input) = try draft.inputLayer(in: original).content else {
        throw CraftError.invalid("Select an RGB image layer.")
      }
      return try await request.settings(for: input, base: base, detector: detector)
    }
    let result = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
    try Task.checkCancellation()
    prune()
    guard isRunning, token == startingToken, revision(store) == expected,
      shares.contains(where: { $0.id == shareID && $0.document === document }) else {
      throw AutomationFailure(status: 409, message: "Camera Raw source changed or sharing ended.")
    }
    return ["revision": expected, "layerID": layerID.uuidString, "groupID": result.group.uuidString,
      "componentID": result.component.uuidString,
      "settings": try JSONSerialization.jsonObject(with: JSONEncoder().encode(result.settings))]
  }
}
