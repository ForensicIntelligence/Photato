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
    properties["lensBlur"] = lensBlurAPISchema
    return ["type":"object","additionalProperties":false,"properties":properties]
  }
  static var lensBlurAPISchema: [String: Any] {
    let size: [String: Any] = ["type":"integer", "minimum":1, "maximum":CameraRawDepthMap.maximumSide]
    let percentage: [String: Any] = ["type":"number", "minimum":0, "maximum":100]
    let normalized: [String: Any] = ["type":"number", "minimum":0, "maximum":1]
    let depth: [String: Any] = ["type":"object", "additionalProperties":false,
      "required":["width", "height", "source", "samples"], "properties":["width":size, "height":size,
        "source":["enum":["embedded", "estimated"]],
        "samples":["type":"string", "contentEncoding":"base64",
          "maxLength": (2 * CameraRawDepthMap.maximumSide * CameraRawDepthMap.maximumSide + 2) / 3 * 4,
          "description":"Little-endian 16-bit relative depth. Zero is nearest and 65535 denotes unknown depth."]]]
    return ["type":"object", "additionalProperties":false,
      "required":["depth", "amount", "nearFocus", "farFocus", "bokeh", "catEye", "highlightBoost"],
      "properties":["depth":depth, "amount":percentage, "nearFocus":normalized, "farFocus":normalized,
        "bokeh":["enum":CameraRawLensBlurSettings.Bokeh.allCases.map(\.rawValue)], "catEye":percentage,
        "highlightBoost":percentage, "opticalModel":["enum":CameraRawLensBlurSettings.OpticalModel.allCases.map(\.rawValue)],
        "refinements":["type":"array", "maxItems":CameraRawLensRefinement.maximumStrokes,
          "items":CameraRawDepthAPI.refinementSchema]]]
  }

  static var apiCapabilities: [String:Any] {
    ["schema":apiSchema,"commands":["filter.apply","smartFilter.set",CameraRawXMPAPI.name,CameraRawDetectorAPI.name,CameraRawDepthAPI.name] + CameraRawClipboardAPI.names,"nativeArchiveVersion":21,
     "maskArchiveVersion":CameraRawSettings.localMaskArchiveVersion,
     "maskSpatialEffectsArchiveVersion":RawLocalMask.spatialEffectsArchiveVersion,
     "maskLocalSharpnessArchiveVersion":RawLocalMask.localSharpnessArchiveVersion,
     "maskDetectionResultSchema":CameraRawDetectorAPI.resultSchema,
     "settingsClipboard":CameraRawClipboardAPI.capabilities,
     "portableDetectorXMPExport": true,
     "lensBlur":["depthPreparation":CameraRawDepthAPI.name,"estimateAvailable":CameraRawDepthAPI.configuredModel != nil,
       "nativeArchiveVersion":CameraRawLensBlurSettings.archiveVersion, "depthLimit":CameraRawDepthMap.maximumSide,
       "focus":"Use focus mode with a normalized source rectangle, or subject mode with a layer.",
       "refinements":["refine", "resetRefinements"], "refinementArchiveVersion":CameraRawLensBlurSettings.refinementArchiveVersion,
       "opticalModelArchiveVersion":CameraRawLensBlurSettings.opticalModelArchiveVersion,
       "opticalModel":"Prepared recipes use nonlinearDefocus. Recipes without a model retain the original aperture.",
       "portableXMP":false],
     "renderedGradientShortcuts":["linear":"G","radial":"J"],
     "localMaskCoordinates":"Normalized pixels of the layer or Smart Filter input.",
     "largeRGBLayers":["maximumDimension":CameraRawEngine.maximumRenderedDimension,
       "maximumPixels":CameraRawEngine.maximumRenderedPixels,
       "commands":["filter.apply","smartFilter.set"],"preview":"Bounded overview before full-resolution RGB raster application."],
     "preset":"Load or save standard Camera Raw XMP for supported controls. Photato JSON presets retain all native values. XMP conversion is available through cameraRaw.settings.convert.",
     "controls":controls.map { ["key":$0.key,"title":$0.title,"group":$0.group] },
     "workflow":"RGB Camera Raw Filter with editable Smart Filters; sensor RAW decoding is not provided by this filter.",
     "adobe":"Published /v2/edit light, color saturation/vibrance, effects, noiseReduction, sharpness and sharpen subsets share this engine. Other edits and Camera Raw action descriptors fail explicitly.",
      "limits":"Camera Raw supports RGB raster layers and compatible Smart Filters through 512 megapixels and 65,000 pixels per axis. Other modes retain their existing limits. Adobe pixel fidelity and PSD/PSB editable Camera Raw descriptors remain open."]
  }
}


enum CameraRawXMPAPI {
  static let name = "cameraRaw.settings.convert"
  static let definition = AutomationCommand.Definition(name: name,
    parameters: ["mode": "raw or rendered", "xmp": "Camera Raw XMP text", "settings": "Photato Camera Raw settings",
      "sourceDimensions": "Full-resolution RAW source width and height before Geometry",
      "portableDetectorRecipes": "Export supported editable detector recipes for Adobe Camera Raw"],
    description: "Convert Camera Raw XMP and Photato settings without changing the shared document.",
    optionalParameters: ["xmp", "settings", "sourceDimensions", "portableDetectorRecipes"])

  static func schema(_ key: String) -> [String: Any] {
    switch key {
    case "mode": return ["type": "string", "enum": ["raw", "rendered"]]
    case "portableDetectorRecipes": return ["type": "boolean", "default": false]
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
    let portable: Bool
    if let value = command.parameters["portableDetectorRecipes"] {
      guard mode == "rendered", settings != nil, case .bool(let selected) = value else {
        throw AutomationFailure(status: 400, message: "Choose portable detector recipes only when exporting rendered settings.")
      }
      portable = selected
    } else { portable = false }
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
      let output: Data
      if mode == "raw" {
        output = try CameraRawXMP.write(RawDevelopment.decodeJSON(data), sourceDimensions: dimensions)
      } else {
        let rendered = try CameraRawSettings.decodeJSON(data)
        output = try portable ? CameraRawXMP.writeRenderedPreset(rendered) : CameraRawXMP.write(rendered)
      }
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

private struct CameraRawAutomationTarget: Sendable {
  let layerID: UUID
  let filterID: UUID?
  let settings: CameraRawSettings

  init(_ command: AutomationCommand, layerIn document: CraftDocument) throws {
    layerID = try command.actionUUID("layerID")
    let id = layerID
    guard document.colorMode == .rgb, let layer = document.layers.first(where: { $0.id == id }) else {
      throw AutomationFailure(status: 422, message: "Select an RGB image layer.")
    }
    filterID = try command.parameters["filterID"].map { _ in try command.actionUUID("filterID") }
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
      supplied = try (command.name == CameraRawDepthAPI.name ? nil : command.parameters["settings"]).map { value in
        try CameraRawSettings.decodeJSON(JSONSerialization.data(withJSONObject: value.jsonValue, options: .fragmentsAllowed))
      }
    } catch { throw AutomationFailure(status: 400, message: error.localizedDescription) }
    settings = supplied ?? existing ?? CameraRawSettings()
  }

  private var draft: FilterDraft { FilterDraft(id: layerID, filter: RasterFilter(.cameraRaw), filterID: filterID) }

  func input(in document: CraftDocument) throws -> Surface {
    guard case .raster(let input) = try draft.inputLayer(in: document).content else {
      throw CraftError.invalid("Select an RGB image layer.")
    }
    return input
  }

  func inputSize(in document: CraftDocument) throws -> RawSettingsRecipe.SourceSize {
    if let bounds = try CameraRawSmartOverview.placedBounds(draft, in: document) {
      return .init(width: bounds.width, height: bounds.height)
    }
    let pixels = try input(in: document)
    return .init(width: pixels.width, height: pixels.height)
  }
}

enum CameraRawClipboardAPI {
  static let copy = "cameraRaw.settings.copy"
  static let paste = "cameraRaw.settings.paste"
  static let names = [copy, paste]
  private static let layer = ["layerID": "Rendered RGB layer UUID", "filterID": "Optional Camera Raw Smart Filter UUID",
    "settings": "Optional settings in place of the selected Smart Filter settings"]
  static let definitions: [AutomationCommand.Definition] = [
    .init(name: copy, parameters: layer.merging(["groups": "Settings groups to copy",
      "focusOnSubject": "Detect the subject on each recipient when pasting Lens Blur settings."]) { _, key in key },
      description: "Copy rendered Camera Raw settings into a portable recipe. The document is unchanged.",
      optionalParameters: ["filterID", "settings", "groups", "focusOnSubject"]),
    .init(name: paste, parameters: layer.merging(["recipe": "Camera Raw settings recipe",
      "xmp": "Camera Raw XMP recipe text", "maskMode": "Override how incoming mask groups merge with or replace the destination masks"]) { _, key in key },
      description: "Prepare Camera Raw settings for an RGB layer and recalculate automatic masks on that layer.",
      optionalParameters: ["filterID", "settings", "maskMode", "recipe", "xmp"]),
  ]

  static var capabilities: [String: Any] {
    ["copyCommand": copy, "pasteCommand": paste, "groups": RawSettingsRecipe.renderedGroups.map(\.rawValue),
      "recalculatesAutomaticMasksPerTarget": true, "usesSystemClipboardOverHTTP": false,
      "lensBlurTransfer": RawSynchronizationAPI.lensBlurCapabilities,
      "xmpDetectorRecipes": ["subject", "sky", "background", "landscape", "objectRectangle"],
      "xmpMaskPolicy": ["default": "merge", "mergeFlagZero": "keepExisting", "explicitDeleteFlag": "clear"],
      "recipeSchema": recipeSchema, "pasteResultSchema": BrushAPI.object([
        "revision": ["type": "string"], "layerID": VariablesAPI.uuid, "settings": CameraRawSettings.apiSchema,
      ], required: ["revision", "layerID", "settings"])]
  }

  static func schema(_ key: String) -> [String: Any] {
    switch key {
    case "groups":
      ["type": "array", "minItems": 1, "maxItems": RawSettingsRecipe.renderedGroups.count, "uniqueItems": true,
        "items": ["type": "string", "enum": RawSettingsRecipe.renderedGroups.map(\.rawValue)]]
    case "recipe": recipeSchema
    case "focusOnSubject": BrushAPI.flag
    case "xmp": CameraRawXMPAPI.schema("xmp")
    case "maskMode": ["type": "string", "enum": RawMaskSyncMode.allCases.map(\.rawValue),
      "description": "Defaults to merge for Photato recipes and the embedded mask policy for XMP."]
    default: CameraRawDetectorAPI.schema(key)
    }
  }

  private static var recipeSchema: [String: Any] {
    let dimension = BrushAPI.number(1, Double(Surface.maxDimension), integer: true)
    let size = BrushAPI.object(["width": dimension, "height": dimension], required: ["width", "height"])
    return BrushAPI.object(["settings": RawDevelopment.apiSchema,
      "groups": RawSynchronizationAPI.schema("groups"), "sourceSize": size,
      "lensBlur": RawSynchronizationAPI.lensBlurSchema], required: ["settings", "groups"])
  }

  static func decodeRecipe(_ input: AutomationValue?) throws -> RawSettingsRecipe {
    guard case .object(let object) = input, Set(object.keys).isSubset(of: ["settings", "groups", "sourceSize", "lensBlur"]),
      let settings = object["settings"] else {
      throw AutomationFailure(status: 400, message: "Supply a Camera Raw settings recipe.")
    }
    do {
      _ = try RawDevelopment.decodeJSON(JSONSerialization.data(withJSONObject: settings.jsonValue, options: .fragmentsAllowed))
      if let lensBlur = object["lensBlur"] {
        _ = try BrushAPI.merge(lensBlur, schema: RawSynchronizationAPI.lensBlurSchema, path: "recipe.lensBlur")
      }
      return try RawSettingsRecipe.decode(JSONSerialization.data(withJSONObject: object.mapValues(\.jsonValue)))
    } catch { throw AutomationFailure(status: 400, message: error.localizedDescription) }
  }
}

extension AutomationService {
  func focusCameraRawSubject(_ command: AutomationCommand, document: CraftNSDocument, shareID: UUID)
    async throws -> CameraRawLensBlurSettings {
    let allowed: Set<String> = ["mode","layerID","filterID","settings","rawSource"]
    guard Set(command.parameters.keys).isSubset(of: allowed) else {
      throw AutomationFailure(status: 400, message: "Provide a source layer and Lens Blur settings for Subject Focus.")
    }
    let rawSource: Bool
    if let value = command.parameters["rawSource"] {
      guard case .bool(let selected) = value else {
        throw AutomationFailure(status: 400, message: "rawSource must be a boolean.")
      }
      rawSource = selected
    } else { rawSource = false }
    let lens = try CameraRawDepthAPI.recipe(command)
    let (_, result) = try await evaluateRenderedCameraRaw(command, document: document, shareID: shareID) { target, source, detector in
      if rawSource {
        guard target.filterID == nil, let layer = source.layers.first(where: { $0.id == target.layerID }),
          let object = layer.smartObject else { throw CraftError.invalid("Select an original RAW Smart Object.") }
        return try await RawSourceIO.lensSubjectFocus(lens, source: object, depth: source.depth, detector: detector)
      }
      return try await RawSourceIO.lensSubjectFocus(lens, in: .rendered(target.input(in: source)), detector: detector)
    }
    return result
  }

  func detectCameraRawMask(_ command: AutomationCommand, document: CraftNSDocument, shareID: UUID)
    async throws -> [String: Any] {
    let request = try command.automaticCameraRawMaskRequest()
    let (context, result) = try await evaluateRenderedCameraRaw(command, document: document, shareID: shareID) { target, source, detector in
      try await request.settings(for: target.input(in: source), base: target.settings, detector: detector)
    }
    return ["revision": command.revision, "layerID": context.layerID.uuidString, "groupID": result.group.uuidString,
      "componentID": result.component.uuidString,
      "settings": try JSONSerialization.jsonObject(with: JSONEncoder().encode(result.settings))]
  }

  func transferRenderedCameraRaw(_ command: AutomationCommand, document: CraftNSDocument, shareID: UUID)
    async throws -> [String: Any] {
    if command.name == CameraRawClipboardAPI.copy {
      let groups = try command.parameters["groups"].map { try RawSynchronizationAPI.parseGroups($0) }
        ?? RawSettingsGroup.filmstripDefaults.intersection(RawSettingsRecipe.renderedGroups)
      guard groups.isSubset(of: RawSettingsRecipe.renderedGroups) else {
        throw AutomationFailure(status: 400, message: "Choose settings groups available to rendered RGB layers.")
      }
      let subject = try RawSynchronizationAPI.subjectFocus(command.parameters["focusOnSubject"], groups: groups) ?? false
      let (context, recipe) = try await evaluateRenderedCameraRaw(command, document: document, shareID: shareID) { target, source, _ in
        try RawSettingsRecipe(rendered: target.settings, groups: groups, renderedSize: target.inputSize(in: source),
          focusOnSubject: subject)
      }
      let data = try JSONEncoder().encode(recipe)
      try recipe.checkSize(data.count)
      return ["revision": command.revision, "layerID": context.layerID.uuidString,
        "recipe": try JSONSerialization.jsonObject(with: data)]
    }

    let recipeValue = command.parameters["recipe"]
    let xmpValue = command.parameters["xmp"]
    guard (recipeValue == nil) != (xmpValue == nil) else {
      throw AutomationFailure(status: 400, message: "Supply either a Camera Raw settings recipe or XMP text.")
    }
    let recipe = try recipeValue.map { try CameraRawClipboardAPI.decodeRecipe($0) }
    let xmp = try xmpValue.map { try CameraRawXMPAPI.packet($0) }
    let mode: RawMaskSyncMode?
    if command.parameters["maskMode"] != nil {
      guard let value = RawMaskSyncMode(rawValue: try command.string("maskMode")) else {
        throw AutomationFailure(status: 400, message: "Choose merge or replace.")
      }
      mode = value
    } else { mode = nil }
    let (context, settings) = try await evaluateRenderedCameraRaw(command, document: document, shareID: shareID) { target, source, detector in
      let image = try target.input(in: source)
      if let recipe {
        return try await recipe.applying(toRendered: target.settings, input: image, mode: mode ?? .merge, detector: detector)
      }
      guard let xmp else { throw AutomationFailure(status: 400, message: "Missing Camera Raw XMP.") }
      let imported: CameraRawXMP.RenderedRecipe
      do { imported = try CameraRawXMP.renderedRecipe(xmp, into: target.settings, maskMode: mode) }
      catch { throw AutomationFailure(status: 400, message: error.localizedDescription) }
      return try await imported.resolving(on: image, detector: detector)
    }
    return ["revision": command.revision, "layerID": context.layerID.uuidString,
      "settings": try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings))]
  }

  private func evaluateRenderedCameraRaw<Value: Sendable>(_ command: AutomationCommand, document: CraftNSDocument,
    shareID: UUID, operation: @escaping @Sendable (CameraRawAutomationTarget, CraftDocument, any ForegroundDetecting) async throws -> Value)
    async throws -> (CameraRawAutomationTarget, Value) {
    let store = document.store
    let expected = revision(store)
    guard command.revision == expected else { throw AutomationFailure(status: 409, message: "Stale document revision.") }
    let original = store.document
    let target = try CameraRawAutomationTarget(command, layerIn: original)
    let detector = store.foregroundDetector
    let startingToken = token
    let worker = Task.detached(priority: .userInitiated) {
      try await operation(target, original, detector)
    }
    let result = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
    try Task.checkCancellation()
    prune()
    guard isRunning, token == startingToken, revision(store) == expected,
      shares.contains(where: { $0.id == shareID && $0.document === document }) else {
      throw AutomationFailure(status: 409, message: "Camera Raw source changed or sharing ended.")
    }
    return (target, result)
  }
}
