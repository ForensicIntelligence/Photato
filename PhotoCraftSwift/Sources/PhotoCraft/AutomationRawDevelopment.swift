import Foundation
import PhotoCraftCore
import PhotoCraftImaging

extension RawDevelopment {
  static var apiSchema: [String:Any] {
    let nullableNumber: (Double,Double) -> [String:Any] = { a,b in ["anyOf":[["type":"null"],["type":"number","minimum":a,"maximum":b]]] }
    let coordinate: [String:Any] = ["type":"number","minimum":0,"maximum":1]
    let dimension: [String: Any] = ["type": "number", "exclusiveMinimum": 0]
    let aspect: [String: Any] = ["type": "object", "additionalProperties": false,
      "required": ["width", "height"], "properties": ["width": dimension, "height": dimension]]
    let bounds: [String:Any] = ["type":"object","additionalProperties":false,"required":["left","top","right","bottom"],
      "properties":["left":coordinate,"top":coordinate,"right":coordinate,"bottom":coordinate,
        "angle":["type":"number","minimum":-45,"maximum":45,"description":"Clockwise rotation in degrees, optional."],
        "aspectRatio":["anyOf":[["type":"null"],aspect],
          "description":"Optional locked ratio in sensor axes. Omit it for an unlocked crop."]]]
    var geometryFields = Dictionary(uniqueKeysWithValues: RawGeometrySettings.controls.map { control in
      (control.id, ["type": "number", "minimum": control.range.lowerBound, "maximum": control.range.upperBound] as [String:Any])
    })
    geometryFields["constrainCrop"] = ["type": "boolean"]
    let point: [String: Any] = ["type": "object", "additionalProperties": false,
      "required": ["x", "y"], "properties": ["x": coordinate, "y": coordinate]]
    let guide: [String: Any] = ["type": "object", "additionalProperties": false,
      "required": ["axis", "start", "end"], "properties": ["axis": ["type": "string",
        "enum": RawUprightGuide.Axis.allCases.map(\.rawValue)], "start": point, "end": point]]
    let projection: [String: Any] = ["type": "object", "additionalProperties": false,
      "required": ["values"], "properties": ["values": ["type": "array", "minItems": 9, "maxItems": 9,
        "items": ["type": "number"]]]]
    geometryFields["guided"] = ["anyOf": [["type": "null"], ["type": "object", "additionalProperties": false,
      "required": ["guides"], "properties": ["guides": ["type": "array", "minItems": 1,
        "maxItems": RawGuidedUpright.maximumGuides, "items": guide], "projection": projection]]]]
    geometryFields["upright"] = ["anyOf": [["type": "null"], ["type": "object", "additionalProperties": false,
      "required": ["mode"], "properties": ["mode": ["type": "string",
        "enum": RawAutomaticUpright.Mode.allCases.map(\.rawValue)], "projection": projection]]]]
    let geometry: [String:Any] = ["type": "object", "additionalProperties": false, "properties": geometryFields]
    return ["type":"object","additionalProperties":false,"properties":[
      "crop":["anyOf":[["type":"null"],bounds]],
      "orientation":["type":["integer","null"],"minimum":1,"maximum":8,
        "description":"Absolute TIFF orientation applied after developing and cropping the sensor frame."],
      "geometry":["anyOf":[["type":"null"],geometry]],
      "localMasks":RawLinearMaskAPI.schema,
      "decoderVersion":["type":["string","null"],"maxLength":64],
      "temperature":nullableNumber(2000,50000),"tint":nullableNumber(-150,150),
      "exposure":["type":"number","minimum":-5,"maximum":5],"boost":["type":"number","minimum":0,"maximum":1],
      "shadowBoost":["type":"number","minimum":0,"maximum":2],"extendedRange":["type":"number","minimum":0,"maximum":2],
      "lensCorrection":["type":["boolean","null"]],"highlightRecovery":["type":["boolean","null"]],"adjustments":CameraRawSettings.adjustmentAPISchema]]
  }
  static var apiCapabilities: [String:Any] {
    ["cropEditor":["orientationCodes":RawOrientation.allCases.map(\.rawValue),
       "relativeOrientationCommand":RawOrientationAPI.name,"synchronization":RawSynchronizationAPI.capabilities,
       "editableCropAngle":true,"editableCropAspectRatio":true,"cropAngleUnits":"clockwise degrees","sourcePixelsRetained":true,
       "framing":"Normalized source endpoints become the opposite crop corners after rotation.",
       "desktopGestures":["draw","move","resize","center","constrain","straighten","keyboardNudge"]],
     "settingsClipboard":RawSettingsCopyAPI.capabilities,
     "localMasking":RawLinearMaskAPI.capabilities,
     "commands":["raw.inspect","raw.develop","raw.saveSourceSettings",RawSettingsCopyAPI.name,RawSynchronizationAPI.name,RawOrientationAPI.name,RawBatchExportAPI.name,RawHDRMergeAPI.name,RawPanoramaAPI.name,RawPanoramaAPI.hdrName,RawMarkingAPI.name,CameraRawXMPAPI.name],"schema":apiSchema,"sourceMediaTypes":RawSourceIO.mediaTypes,
     "maximumSourceBytes":DocumentIO.maximumUploadBytes,"maximumLocalSourceBytes":SmartObject.maximumCameraRawSourceBytes,
     "hdrMergeLimits":["maximumPixelsPerSource":RawHDRMerge.maximumPixels,"maximumTotalPixels":RawHDRMerge.maximumTotalPixels,
       "maximumDownloadBytes":SmartObject.maximumCameraRawSourceBytes],
     "panoramaMergeLimits":["maximumPixelsPerSource":RawPanorama.maximumSourcePixels,
       "maximumTotalPixels":RawPanorama.maximumTotalPixels,"maximumOutputPixels":RawPanorama.maximumOutputPixels,
       "maximumFillEdgesPixels":RawPanorama.maximumOutputPixels,"maximumDownloadBytes":SmartObject.maximumCameraRawSourceBytes],
     "preservesJPEGXLDNGTransparency":JPEGXLInput.isAvailable,
     "maximumSensorPixels":RawSourceIO.maximumPixels,"maximumSensorSide":RawSourceIO.maximumDimension,
     "maximumSpatialAdjustmentPixels":RawSourceIO.maximumPixels,
     "maximumSettingsJSONBytes":RawDevelopment.maximumSettingsJSONBytes,
     "limitedLargeAdjustments":[String](),
     "pagedTone":["highlights","shadows","texture","clarity","dehaze"],
     "pagedDetail":["sharpening","luminanceNoiseReduction","colorNoiseReduction"],
     "pagedEffects":["vignette", "grain"],"nativeArchiveVersion":22,
     "batchExport":["formats":RawBatchExport.formats.map(\.rawValue),"maximumZIPBytes":RawBatchExportAPI.maximumBytes,
       "maximumLayers":RawBatchExportAPI.maximumLayers],
     "hdrMerge":["maximumExposures":RawHDRMerge.sourceCount.upperBound,"maximumPixelsPerExposure":HDRMerge.maximumPixels,
       "maximumCombinedPixels":HDRMerge.maximumTotalPixels,"contentType":"image/x-adobe-dng",
       "behavior":"Downloads a linear HDR DNG from distinct RAW layers with complete shutter, aperture and ISO metadata."],
     "panoramaMerge":["maximumPhotos":RawPanorama.sourceCount.upperBound,"maximumPixelsPerPhoto":RawPanorama.maximumSourcePixels,
       "maximumCombinedPixels":RawPanorama.maximumTotalPixels,"maximumFillPixels":RawPanorama.maximumOutputPixels,
       "contentType":"image/x-adobe-dng","resetCrop":"Set raw.develop settings.crop to null to restore the full scene."],
     "hdrPanoramaMerge":["maximumPhotos":RawPanorama.hdrSourceCount.upperBound,"maximumPositions":RawPanorama.sourceCount.upperBound,
       "maximumBracketSize":RawHDRMerge.sourceCount.upperBound,"contentType":"image/x-adobe-dng",
       "order":"Supply the exposure sets contiguously in capture order, repeating the same capture offsets per position."],
     "inspectOptionalFields":["iso":["type":"number","exclusiveMinimum":0,"description":"EXIF ISO when recorded."],
       "photoMarking":["description":"XMP rating and label for a document containing a single original RAW layer."]],
     "import":"POST /v1/documents/import; optional X-Photato-Open-Format: raw. Upload retains existing4MP/64MiB API limits. File Open and Place Embedded accept supported camera RAW types and read their matching XMP sidecar or embedded settings. For HTTP import, X-Photato-Raw-XMP accepts up to 8 KiB of base64-decoded XMP with the sensor bytes. X-Photato-Raw-Open-Mode supports image, object (default), or copy.",
     "history":"raw.develop uses the desktop source-redevelopment transaction. Partial settings or XMP retain existing values where fields are omitted. Explicit null or XMP As Shot resets the applicable values to decoder defaults. allInstances defaults true.",
     "sourceDownload":"Existing smart-objects/{layerID}/source route returns original bytes. Raw settings and decoder are exposed in Smart Object state; revision includes settings.",
     "developedDNGDownload":["method":"GET","path":"/v1/documents/{id}/smart-objects/{layerID}/source.dng",
       "contentType":"image/x-adobe-dng", "optionalRevisionHeader":"X-Photato-Revision",
       "behavior":"Returns a DNG copy with supported embedded Camera Raw settings. Retains sensor bytes and the original document. Requires native document transfers and an existing share."],
     "sourceSettingsSave":["command":"raw.saveSourceSettings","parameters":["layerID":"UUID","photoMarkingOnly":"Optional boolean"],
       "behavior":"Writes committed settings to the explicitly opened DNG. Requires local document saving, a shared document and current revision. A matching sidecar is retired after its settings are embedded, with a local backup if Trash is unavailable. The editor's state and history are preserved."],
     "availability":"Apple native camera/decoder support is checked per source. Highlight recovery requires supported macOS26+ hardware/decoder; no preview fallback, download or cloud call.",
     "limitations":"Default imports are RGB16. Sensor redevelop uses current document depth/profile. Save native Photato for editable source; PSD RAW descriptor interchange, general RAW-to-DNG encoding, Adobe white-balance preset rendering and all-camera parity remain unqualified. Camera Raw XMP settings convert through cameraRaw.settings.convert."]
  }
}
extension AutomationCommand {
  func rawTarget(_ document: CraftDocument) throws -> (UUID,SmartObject) {
    guard let id = UUID(uuidString:try string("layerID")),let object = document.layers.first(where: { $0.id == id })?.smartObject,object.rawDevelopment != nil else { throw AutomationFailure(status:422,message:"Select a RAW Smart Object.") }
    return (id,object)
  }
  func rawCommand(_ document: CraftDocument) throws -> Command {
    let (id,object) = try rawTarget(document)
    let json = parameters["settings"]
    let xmp = parameters["xmp"]
    let groupEdit = parameters["maskGroupEdit"]
    let componentCopy = parameters["maskComponentCopy"]
    let componentDelete = parameters["maskComponentDelete"]
    guard [json, xmp, groupEdit, componentCopy, componentDelete].compactMap({ $0 }).count == 1,
          parameters["automaticMask"] == nil else {
      throw AutomationFailure(status: 400, message: "Supply one RAW settings object, XMP packet, automatic mask, group edit, component copy or component deletion.")
    }
    let base = object.rawDevelopment!
    var settings = base
    do {
      if let groupEdit {
        guard case .object(let fields) = groupEdit, fields.count == 2,
          case .string(let id) = fields["maskID"], let maskID = UUID(uuidString: id),
          case .string(let kind) = fields["action"], let action = RawMaskGroupAction(rawValue: kind) else {
          throw AutomationFailure(status: 400, message: "Provide a mask UUID and a supported group action.")
        }
        _ = try settings.editMaskGroup(maskID, action: action)
      } else if let componentDelete {
        guard case .object(let fields) = componentDelete, fields.count == 2,
          case .string(let mask) = fields["maskID"], let maskID = UUID(uuidString: mask),
          case .string(let component) = fields["componentID"], let componentID = UUID(uuidString: component) else {
          throw AutomationFailure(status: 400, message: "Provide the mask and component UUIDs.")
        }
        try settings.deleteMaskComponent(in: maskID, componentID: componentID)
      } else if let componentCopy {
        let copy = try RawLinearMaskAPI.componentCopyRequest(componentCopy)
        let sensor = try RawSourceIO.inspect(object.data, decoderVersion: base.decoderVersion)
        let layout = try RawGeometryRenderer.layout(width: sensor.nativeWidth, height: sensor.nativeHeight,
          geometry: base.geometry, crop: base.crop).oriented(base.orientation)
        _ = try settings.duplicateMaskComponent(in: copy.maskID, componentID: copy.componentID) {
          try layout.componentCopyOffset($0, displaySize: copy.displaySize ?? layout.outputSize)
        }
      } else if let json {
        settings = try RawDevelopment.decodeJSON(JSONSerialization.data(withJSONObject: json.jsonValue, options: .fragmentsAllowed), base: base)
      } else {
        settings = try CameraRawXMP.read(CameraRawXMPAPI.packet(xmp), into: base)
      }
    } catch { throw AutomationFailure(status: 400, message: error.localizedDescription) }
    return try RawSourceIO.command(in: document, layerID: id, settings: settings, allInstances: rawAllInstances())
  }

  private func rawAllInstances() throws -> Bool {
    guard let value = parameters["allInstances"] else { return true }
    guard case .bool(let all) = value else { throw AutomationFailure(status:400,message:"allInstances must be boolean.") }
    return all
  }

  func rawAutomaticMaskCommand(_ document: CraftDocument, detector: any ForegroundDetecting) async throws -> Command {
    guard parameters["settings"] == nil, parameters["xmp"] == nil,
      parameters["maskGroupEdit"] == nil, parameters["maskComponentCopy"] == nil, parameters["maskComponentDelete"] == nil else {
      throw AutomationFailure(status: 400, message: "Supply one automatic RAW mask request.")
    }
    let request = try automaticCameraRawMaskRequest()
    let (layerID, _) = try rawTarget(document)
    switch request {
    case .automatic(let edit):
      return try await RawSourceIO.automaticMaskCommand(edit, in: document, layerID: layerID,
        allInstances: rawAllInstances(), detector: detector)
    case .landscape(let edit):
      return try await RawSourceIO.landscapeMaskCommand(edit, in: document, layerID: layerID,
        allInstances: rawAllInstances())
    case .people(let edit):
      return try await RawSourceIO.peopleMaskCommand(edit, in: document, layerID: layerID,
        allInstances: rawAllInstances())
    }
  }

  func automaticCameraRawMaskRequest() throws -> CameraRawMaskDetection {
    guard case .object(let fields) = parameters["automaticMask"],
      Set(fields.keys).isSubset(of: ["region", "targetMaskID", "operation", "objectGuide", "features", "separateMasks", "personIndex"]),
      case .string(let label) = fields["region"],
      let region = RawAutomaticMask.Region(rawValue: label) else {
      throw AutomationFailure(status: 400, message: "Supply one automatic RAW mask request.")
    }
    let target: UUID?
    if let value = fields["targetMaskID"] {
      guard case .string(let id) = value, let parsed = UUID(uuidString: id) else {
        throw AutomationFailure(status: 400, message: "targetMaskID must be a mask UUID.")
      }
      target = parsed
    } else { target = nil }
    let operation: RawMaskOperation
    if let value = fields["operation"] {
      guard case .string(let name) = value, let parsed = RawMaskOperation(rawValue: name), target != nil else {
        throw AutomationFailure(status: 400, message: "A component operation requires a target mask UUID.")
      }
      operation = parsed
    } else { operation = .add }
    if region == .landscape || region == .people {
      guard fields["objectGuide"] == nil, case .array(let values) = fields["features"], !values.isEmpty else {
        throw AutomationFailure(status: 400, message: "Supply one or more \(region.title) features.")
      }
      func features<Feature: RawRepresentable & Hashable>(_: Feature.Type) throws -> Set<Feature> where Feature.RawValue == String {
        let decoded = Set(values.compactMap { value -> Feature? in
          guard case .string(let name) = value else { return nil }
          return Feature(rawValue: name)
        })
        guard decoded.count == values.count else {
          throw AutomationFailure(status: 400, message: "\(region.title) features must be valid and distinct.")
        }
        return decoded
      }
      let separate: Bool
      if let value = fields["separateMasks"] {
        guard case .bool(let enabled) = value, target == nil else {
          throw AutomationFailure(status: 400, message: "Choose separateMasks only when creating new masks.")
        }
        separate = enabled
      } else { separate = region == .landscape && target == nil }
      if region == .landscape {
        guard fields["personIndex"] == nil else {
          throw AutomationFailure(status: 400, message: "personIndex only applies to People masks.")
        }
        return try .landscape(.init(features: features(RawLandscapeFeature.self),
          separateMasks: separate, target: target, operation: operation))
      }
      let personIndex: Int?
      if let value = fields["personIndex"] {
        guard case .number(let number) = value, let index = Int(exactly: number), index > 0 else {
          throw AutomationFailure(status: 400, message: "personIndex must be a positive integer.")
        }
        personIndex = index
      } else { personIndex = nil }
      let selected = try features(RawPeopleFeature.self)
      guard !selected.contains(.entirePerson) || selected.count == 1 else {
        throw AutomationFailure(status: 400, message: "Entire Person cannot be combined with individual features.")
      }
      let recipe = try RawPeopleMaskRecipe(personIndex: personIndex, features: selected)
      return .people(.init(recipe: recipe, separateMasks: separate, target: target, operation: operation))
    }
    guard fields["features"] == nil, fields["separateMasks"] == nil, fields["personIndex"] == nil else {
      throw AutomationFailure(status: 400, message: "Use feature selection or separateMasks with Landscape or People.")
    }
    let guide: RawObjectMaskGuide?
    if let input = fields["objectGuide"] {
      guard region == .object, case .object(let parameters) = input,
        Set(parameters.keys).isSubset(of: ["kind", "points", "radius"]),
        case .array(let points) = parameters["points"], (1...RawObjectMaskGuide.maximumPoints).contains(points.count),
        points.allSatisfy({ if case .object(let point) = $0 { return Set(point.keys) == ["x", "y"] }; return false })
      else { throw AutomationFailure(status: 400, message: "Supply a Brush or Rectangle Select guide for an Objects mask.") }
      do {
        guide = try JSONDecoder().decode(RawObjectMaskGuide.self,
          from: JSONSerialization.data(withJSONObject: input.jsonValue))
      } catch { throw AutomationFailure(status: 400, message: error.localizedDescription) }
    } else {
      guard region != .object else { throw AutomationFailure(status: 400, message: "Objects requires objectGuide.") }
      guide = nil
    }
    return .automatic(.init(region: region, target: target, operation: operation, objectGuide: guide))
  }
}
extension AutomationService {
  func downloadDevelopedDNG(_ source: SmartObject, request: AutomationRequest,
    document: CraftNSDocument, shareID: UUID) async throws -> AutomationResponse {
    guard documentTransfersEnabled else {
      throw AutomationFailure(status: 403, message: "Enable document downloads in the native API window.")
    }
    guard !documentTransferBusy else {
      throw AutomationFailure(status: 429, message: "A document transfer is already in progress.")
    }
    let expected = revision(document.store)
    if let requested = request.headers["x-photato-revision"], requested != expected {
      throw AutomationFailure(status: 409, message: "Stale document revision.")
    }
    guard source.mediaType == "image/x-adobe-dng", let settings = source.rawDevelopment,
      !source.data.isEmpty else {
      throw AutomationFailure(status: 422, message: "Select a Smart Object with a retained DNG source.")
    }
    let generation = documentTransferGeneration
    let authorization = token
    documentTransferBusy = true
    defer { documentTransferBusy = false }
    let worker = Task.detached(priority: .utility) {
      try RawSourceIO.dngWithSettings(source.data, settings: settings)
    }
    let output: Data
    do {
      output = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
    } catch is CancellationError {
      throw AutomationFailure(status: 409, message: "DNG download was cancelled.")
    } catch {
      throw AutomationFailure(status: 422, message: error.localizedDescription)
    }
    guard !Task.isCancelled, isRunning, token == authorization, documentTransfersEnabled,
      documentTransferGeneration == generation, revision(document.store) == expected,
      shares.contains(where: { $0.id == shareID && $0.document === document }) else {
      throw AutomationFailure(status: 409, message: "The document changed or sharing ended.")
    }
    return .init(status: 200, contentType: "image/x-adobe-dng", body: output,
      headers: ["X-Photato-Revision": expected])
  }

  func saveRawSourceThroughAPI(_ command: AutomationCommand, document: CraftNSDocument,
    shareID: UUID) async throws {
    guard documentSavesEnabled else {
      throw AutomationFailure(status: 403, message: "Allow local document saving in the native API window first.")
    }
    let (layerID, object) = try command.rawTarget(document.store.document)
    guard document.canSaveRawSourceSettings(layerID: layerID), let settings = object.rawDevelopment else {
      throw AutomationFailure(status: 422, message: "Select the original layer of a locally opened Camera Raw document.")
    }
    guard rawSourceSaveTasks[shareID] == nil else {
      throw AutomationFailure(status: 409, message: "A RAW settings save is already running.")
    }
    try Task.checkCancellation()
    let markingOnly: Bool
    if let value = command.parameters["photoMarkingOnly"] {
      guard case .bool(let flag) = value else { throw AutomationFailure(status: 400, message: "photoMarkingOnly must be boolean.") }
      markingOnly = flag
    } else { markingOnly = false }
    let task = Task { try await document.saveRawSourceSettings(layerID: layerID, settings: settings, markingOnly: markingOnly) }
    rawSourceSaveTasks[shareID] = task
    defer { rawSourceSaveTasks.removeValue(forKey: shareID) }
    do {
      try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    } catch RawDNGSource.SaveError.sidecarAccessNeeded {
      throw AutomationFailure(status: 403, message: "Authorize the RAW file’s folder in Photato before saving its settings.")
    } catch RawDNGSource.SaveError.sourceChanged {
      throw AutomationFailure(status: 409, message: "The RAW file or its sidecar changed. Reopen it before saving.")
    } catch is CancellationError {
      throw AutomationFailure(status: 409, message: "The RAW settings save was cancelled or revoked.")
    } catch {
      throw AutomationFailure(status: 422, message: error.localizedDescription)
    }
    guard isRunning, shares.contains(where: { $0.id == shareID && $0.document === document }) else {
      throw AutomationFailure(status: 409, message: "Sharing ended during the RAW settings save.")
    }
  }

  func copyRawSettings(_ command: AutomationCommand, document: CraftNSDocument, shareID: UUID) async throws -> [String: Any] {
    let expected = revision(document.store)
    guard command.revision == expected else { throw AutomationFailure(status: 409, message: "Stale document revision.") }
    let (_, object) = try command.rawTarget(document.store.document)
    guard let settings = object.rawDevelopment else { throw AutomationFailure(status: 422, message: "Select a RAW Smart Object.") }
    let groups = try command.parameters["groups"].map { try RawSynchronizationAPI.parseGroups($0) }
      ?? RawSettingsGroup.filmstripDefaults
    let subject = try RawSynchronizationAPI.subjectFocus(command.parameters["focusOnSubject"], groups: groups) ?? false
    let tokenAtStart = token
    let sensor: RawSourceIO.Info?
    if (groups.contains(.cropAndGeometry) && settings.crop != nil) || groups.contains(.masking) {
      let worker = Task.detached { try RawSourceIO.inspect(object.data, decoderVersion: settings.decoderVersion) }
      sensor = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
    } else { sensor = nil }
    try Task.checkCancellation()
    guard isRunning, token == tokenAtStart, revision(document.store) == expected,
      shares.contains(where: { $0.id == shareID && $0.document === document }) else {
      throw AutomationFailure(status: 409, message: "RAW source changed or sharing ended.")
    }
    let recipe = try RawSettingsRecipe(from: settings, groups: groups, sensor: sensor, focusOnSubject: subject)
    let bytes = try JSONEncoder().encode(recipe)
    try recipe.checkSize(bytes.count)
    let result = try JSONSerialization.jsonObject(with: bytes)
    return ["revision": expected, "recipe": result]
  }

  func inspectRaw(_ command: AutomationCommand,document: CraftNSDocument,shareID: UUID) async throws -> [String:Any] {
    let expected = revision(document.store)
    guard command.revision == expected else { throw AutomationFailure(status:409,message:"Stale document revision.") }
    let (layerID,object) = try command.rawTarget(document.store.document)
    func detectionEnabled(_ key: String) throws -> Bool {
      guard let value = command.parameters[key] else { return false }
      guard case .bool(let enabled) = value else { throw AutomationFailure(status: 400, message: "\(key) must be boolean.") }
      return enabled
    }
    let detectLandscape = try detectionEnabled("detectLandscape")
    let detectPeople = try detectionEnabled("detectPeople")
    let depth = document.store.document.depth
    let worker = Task.detached {
      let sensor = try RawSourceIO.inspect(object.data, decoderVersion: object.rawDevelopment?.decoderVersion)
      let file = try RawSourceIO.photoInformation(object.data, fileName: object.fileName, sensor: sensor)
      let features = detectLandscape ? try await RawSourceIO.inspectLandscape(object, depth: depth) : nil
      var people: [(Int, String)]?
      var peopleFeatures: [RawPeopleFeature]?
      if detectPeople {
        let analysis = try await RawSourceIO.inspectPeople(object, depth: depth)
        people = analysis.choices.compactMap { choice in choice.personIndex.map { ($0, choice.title) } }
        peopleFeatures = people?.isEmpty == false ? try await analysis.options(personIndex: nil).features : []
      }
      return (sensor, file, features, people, peopleFeatures)
    }
    let (info, file, features, people, peopleFeatures) = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
    try Task.checkCancellation()
    guard isRunning,shares.contains(where: { $0.id == shareID && $0.document === document }),revision(document.store) == expected else { throw AutomationFailure(status:409,message:"RAW source changed or sharing ended.") }
    var result = try JSONSerialization.jsonObject(with:JSONEncoder().encode(info)) as! [String:Any]
    let settings = object.rawDevelopment!
    result["settings"] = try JSONSerialization.jsonObject(with:JSONEncoder().encode(settings))
    if let layout = try? RawGeometryRenderer.layout(width: info.nativeWidth, height: info.nativeHeight,
      geometry: settings.geometry, crop: settings.crop).oriented(settings.orientation) {
      result["maskPins"] = RawMaskPin.projected(in: settings.localMasks ?? [], layout: layout).map(\.apiState)
    }
    result["photoInformation"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(file))
    if let features { result["landscapeFeatures"] = features.map(\.rawValue) }
    if let people { result["people"] = people.map { ["personIndex": $0.0, "title": $0.1] } }
    if let peopleFeatures { result["peopleFeatures"] = peopleFeatures.map(\.rawValue) }
    result["revision"] = expected
    if RawMarkingAPI.isSingleOriginal(layerID, in: document.store.document) {
      result["photoMarking"] = try RawPhotoMarking.read(in: document.store.document).apiValue
    }
    result["canSaveSourceSettings"] = documentSavesEnabled && document.canSaveRawSourceSettings(layerID: layerID)
    if document.canSaveRawSourceSettings(layerID: layerID), let source = document.localRawSource?.original {
      result["sourceSettingsStorage"] = source.savesInsideDNG ? "embeddedDNG" : "sidecar"
    }
    return result
  }
}

extension RawMaskPin {
  var apiState: [String: Any] {
    ["maskID": id.mask.uuidString, "componentID": id.component.uuidString, "kind": kind.rawValue,
      "position": ["x": position.x, "y": position.y], "enabled": enabled]
  }

  static var apiSchema: [String: Any] {
    let coordinate: [String: Any] = ["type": "number", "minimum": 0, "maximum": 1]
    return BrushAPI.object(["maskID": VariablesAPI.uuid, "componentID": VariablesAPI.uuid,
      "kind": BrushAPI.enumeration(Kind.allCases.map(\.rawValue)), "enabled": BrushAPI.flag,
      "position": BrushAPI.object(["x": coordinate, "y": coordinate], required: ["x", "y"])],
      required: ["maskID", "componentID", "kind", "enabled", "position"])
  }
}

enum RawLinearMaskAPI {
  static var schema: [String: Any] {
    let coordinate: [String: Any] = ["type": "number", "minimum": -2, "maximum": 3]
    let point: [String: Any] = ["type": "object", "additionalProperties": false,
      "required": ["x", "y"], "properties": ["x": coordinate, "y": coordinate]]
    let id: [String: Any] = ["type": "string", "format": "uuid"]
    let name: [String: Any] = ["type": "string", "minLength": 1, "maxLength": RawLinearMask.maximumNameBytes]
    let adjustments = Dictionary(uniqueKeysWithValues: RawLinearMask.Adjustment.allCases.map { field in
      (field.rawValue, ["type": "number", "minimum": field.range.lowerBound, "maximum": field.range.upperBound] as [String: Any])
    })
    let properties: [String: Any] = ["id": id, "gradientID": id, "name": name, "gradientName": name,
      "full": point, "zero": point, "inverted": ["type": "boolean"], "enabled": ["type": "boolean"],
      "amount": ["type": "number", "minimum": 0, "maximum": 2],
      "adjustments": ["type": "object", "additionalProperties": false, "properties": adjustments]]
    let radial: [String: Any] = ["type": "object", "additionalProperties": false,
      "required": ["angleDegrees", "feather"], "properties": [
        "angleDegrees": ["type": "number", "minimum": -360, "maximum": 360],
        "feather": ["type": "number", "minimum": 0, "maximum": 100]]]
    let light: [String: Any] = ["type": "number", "minimum": 0, "maximum": 1]
    let luminanceKeys = ["lowerFeather", "lowerFull", "upperFull", "upperFeather"]
    let sample: [String: Any] = ["type": "object", "additionalProperties": false,
      "required": ["x", "y"], "properties": ["x": light, "y": light]]
    var luminanceFields = Dictionary(uniqueKeysWithValues: luminanceKeys.map { ($0, light) })
    luminanceFields["samplePoints"] = ["type": "array", "items": sample,
      "anyOf": [["minItems": 1, "maxItems": 1], ["minItems": 5, "maxItems": 5]]]
    let luminance: [String: Any] = ["type": "object", "additionalProperties": false,
      "required": luminanceKeys, "properties": luminanceFields]
    let colorSample: [String: Any] = ["type": "object", "additionalProperties": false,
      "required": ["points"], "properties": [
        "points": ["type": "array", "items": sample,
          "anyOf": [["minItems": 1, "maxItems": 1], ["minItems": 5, "maxItems": 5]]],
        "interchangeModel": ["type": "array", "minItems": 1, "maxItems": 64,
          "items": ["type": "array", "minItems": 3, "maxItems": 4, "items": ["type": "number"]]]]]
    let colorRange: [String: Any] = ["type": "object", "additionalProperties": false,
      "required": ["refine", "samples"], "properties": ["refine": light, "samples": ["type": "array",
        "minItems": 1, "maxItems": RawColorRange.maximumSamples, "items": colorSample]]]
    let dab: [String: Any] = ["type": "object", "additionalProperties": false,
      "required": ["point", "samplesColor"], "properties": ["point": point, "samplesColor": ["type": "boolean"]]]
    let strokeFields: [String: Any] = ["id": id, "enabled": ["type": "boolean"], "centerWeight": light,
      "flow": light, "density": light, "radius": ["type": "number", "minimum": 0.000_001,
        "maximum": Surface.maxDimension], "dabs": ["type": "array", "minItems": 1,
          "maxItems": RawBrushMask.maximumDabsPerStroke, "items": dab]]
    let stroke: [String: Any] = ["type": "object", "additionalProperties": false,
      "required": strokeFields.keys.sorted(), "properties": strokeFields]
    let brush: [String: Any] = ["type": "object", "additionalProperties": false,
      "required": ["strokes"], "properties": ["strokes": ["type": "array", "minItems": 1,
        "maxItems": RawBrushMask.maximumStrokes, "items": stroke]]]
    let side: [String: Any] = ["type": "integer", "minimum": 1, "maximum": RawAutomaticMask.maximumSide]
    let automatic: [String: Any] = ["type": "object", "additionalProperties": false,
      "required": ["region", "width", "height", "orientation", "deflatedCoverage"],
      "properties": ["region": automaticRegionSchema, "width": side, "height": side,
        "orientation": ["type": "integer", "minimum": 1, "maximum": 8],
        "objectGuide": objectGuideSchema, "landscapeFeatures": landscapeFeatureSchema,
        "peopleRecipe": ["type": "object", "additionalProperties": false, "required": ["features"],
          "properties": ["personIndex": personIndexSchema, "features": peopleFeatureSchema, "synchronizeAll": ["const": true],
            "matchedPersonIndex": personIndexSchema],
          "dependentRequired": ["synchronizeAll": ["personIndex"], "matchedPersonIndex": ["personIndex"]],
          "not": ["required": ["synchronizeAll", "matchedPersonIndex"]]],
        "unavailableCoverage": ["const": true, "description": "A transferred automatic component with no detected coverage."],
        "deflatedCoverage": ["type": "string", "contentEncoding": "base64",
          "description": "A zlib stream containing one UInt8 alpha sample per pixel in top-left row order."]],
      "allOf": [requiresAutomaticField("objectGuide", for: "object"),
        requiresAutomaticField("landscapeFeatures", for: "landscape"), requiresAutomaticField("peopleRecipe", for: "people")]]
    let shapes = ["radial": radial, "luminance": luminance, "colorRange": colorRange, "brush": brush,
      "automatic": automatic]
    let shapeKeys = shapes.keys.sorted()
    let pairs = shapeKeys.indices.flatMap { index in
      shapeKeys.dropFirst(index + 1).map { ["required": [shapeKeys[index], $0]] }
    }
    let conflictingShapes = ["anyOf": pairs]
    let operation: [String: Any] = ["type": "string", "enum": RawMaskOperation.allCases.map(\.rawValue)]
    let componentFields: [String: Any] = ["id": id, "name": name, "full": point, "zero": point,
      "inverted": ["type": "boolean"], "enabled": ["type": "boolean"], "operation": operation]
    let component: [String: Any] = ["type": "object", "additionalProperties": false,
      "required": componentFields.keys.sorted(), "properties": componentFields.merging(shapes) { _, new in new },
      "not": conflictingShapes]
    let optional = shapes.merging(["primaryEnabled": ["type": "boolean"], "primaryOperation": operation,
      "emptyGroup": ["type": "boolean", "description": "A group with retained adjustments and no editable components."],
      "additionalComponents": ["type": "array", "items": component]]) { _, new in new }
    let mask: [String: Any] = ["type": "object", "additionalProperties": false,
      "required": properties.keys.sorted(), "properties": properties.merging(optional) { _, new in new },
      "not": conflictingShapes]
    return ["anyOf": [["type": "null"], ["type": "array", "items": mask, "maxItems": RawLinearMask.maximumCount]]]
  }

  private static var automaticRegionSchema: [String: Any] {
    ["type": "string", "enum": RawAutomaticMask.Region.allCases.map(\.rawValue)]
  }

  private static var objectGuideSchema: [String: Any] {
    let coordinate: [String: Any] = ["type": "number", "minimum": -2, "maximum": 3]
    let point: [String: Any] = ["type": "object", "additionalProperties": false, "required": ["x", "y"],
      "properties": ["x": coordinate, "y": coordinate]]
    func guide(_ kind: RawObjectMaskGuide.Kind, count: ClosedRange<Int>, needsRadius: Bool) -> [String: Any] {
      var properties: [String: Any] = ["kind": ["const": kind.rawValue], "points":
        ["type": "array", "minItems": count.lowerBound, "maxItems": count.upperBound, "items": point]]
      if needsRadius { properties["radius"] = ["type": "number", "exclusiveMinimum": 0, "maximum": 4] }
      return ["type": "object", "additionalProperties": false,
        "required": properties.keys.sorted(), "properties": properties]
    }
    return ["oneOf": [guide(.brush, count: 1...RawObjectMaskGuide.maximumPoints, needsRadius: true),
      guide(.rectangle, count: 4...4, needsRadius: false)]]
  }

  private static var personIndexSchema: [String: Any] { ["type": "integer", "minimum": 1] }

  private static var landscapeFeatureSchema: [String: Any] {
    ["type": "array", "items": ["type": "string", "enum": RawLandscapeFeature.allCases.map(\.rawValue)],
      "minItems": 1, "maxItems": RawLandscapeFeature.allCases.count, "uniqueItems": true]
  }

  private static var peopleFeatureSchema: [String: Any] {
    ["type": "array", "items": ["type": "string", "enum": RawPeopleFeature.allCases.map(\.rawValue)],
      "minItems": 1, "maxItems": RawPeopleFeature.allCases.count, "uniqueItems": true,
      "not": ["minItems": 2, "contains": ["const": RawPeopleFeature.entirePerson.rawValue]]]
  }

  private static func requiresAutomaticField(_ field: String, for region: String) -> [String: Any] {
    ["if": ["properties": ["region": ["const": region]]], "then": ["required": [field]],
      "else": ["not": ["required": [field]]]]
  }

  static var automaticRequestSchema: [String: Any] {
    ["type": "object", "additionalProperties": false, "required": ["region"],
      "properties": ["region": automaticRegionSchema, "targetMaskID": ["type": "string", "format": "uuid"],
        "operation": ["type": "string", "enum": RawMaskOperation.allCases.map(\.rawValue), "default": "add"],
        "objectGuide": objectGuideSchema, "features": ["type": "array"], "personIndex": personIndexSchema,
        "separateMasks": ["type": "boolean"]],
      "dependentRequired": ["operation": ["targetMaskID"]],
      "allOf": [
        requiresAutomaticField("objectGuide", for: "object"),
        ["if": ["properties": ["region": ["const": "landscape"]]],
          "then": ["required": ["features"], "properties": ["features": landscapeFeatureSchema, "separateMasks": ["default": true]]]],
        ["if": ["properties": ["region": ["const": "people"]]],
          "then": ["required": ["features"], "properties": ["features": peopleFeatureSchema, "separateMasks": ["default": false]]],
          "else": ["not": ["required": ["personIndex"]]]],
        ["if": ["properties": ["region": ["enum": ["landscape", "people"]]]],
          "else": ["not": ["anyOf": [["required": ["features"]], ["required": ["separateMasks"]]]]]],
        ["not": ["required": ["targetMaskID", "separateMasks"]]],
      ]]
  }

  static var groupEditSchema: [String: Any] {
    BrushAPI.object(["maskID": VariablesAPI.uuid, "action": BrushAPI.enumeration(RawMaskGroupAction.allCases.map(\.rawValue))],
      required: ["maskID", "action"])
  }

  static var componentDeleteSchema: [String: Any] {
    BrushAPI.object(["maskID": VariablesAPI.uuid, "componentID": VariablesAPI.uuid], required: ["maskID", "componentID"])
  }

  private static let maximumComponentDisplaySide = Double(RawSourceIO.maximumDimension) * 8

  static var componentCopySchema: [String: Any] {
    let dimension: [String: Any] = ["type": "number", "exclusiveMinimum": 0, "maximum": maximumComponentDisplaySide]
    return BrushAPI.object(["maskID": VariablesAPI.uuid, "componentID": VariablesAPI.uuid,
      "displaySize": BrushAPI.object(["width": dimension, "height": dimension], required: ["width", "height"])],
      required: ["maskID", "componentID"])
  }

  static func componentCopyRequest(_ value: AutomationValue) throws
    -> (maskID: UUID, componentID: UUID, displaySize: CGSize?) {
    guard case .object(let fields) = value, Set(fields.keys).isSubset(of: ["maskID", "componentID", "displaySize"]),
      case .string(let mask) = fields["maskID"], let maskID = UUID(uuidString: mask),
      case .string(let component) = fields["componentID"], let componentID = UUID(uuidString: component) else {
      throw AutomationFailure(status: 400, message: "Provide the mask and component UUIDs.")
    }
    guard let suppliedSize = fields["displaySize"] else { return (maskID, componentID, nil) }
    guard case .object(let size) = suppliedSize, size.count == 2, case .number(let width) = size["width"],
      case .number(let height) = size["height"], min(width, height) > 0,
      max(width, height) <= maximumComponentDisplaySide, width.isFinite, height.isFinite else {
      throw AutomationFailure(status: 400, message: "Provide the positive width and height of the displayed RAW image.")
    }
    return (maskID, componentID, CGSize(width: width, height: height))
  }

  static var capabilities: [String: Any] { [
    "settingsKey": "localMasks", "maskType": "linearGradient", "maskTypes": ["linearGradient", "radialGradient", "luminanceRange", "colorRange", "brush", "automatic"],
    "radialCoordinates": "full and zero contain opposite rotated corners; radial angle is in sensor-pixel space.",
    "command": "raw.develop",
    "inspectCommand": "raw.inspect", "maximumMasks": RawLinearMask.maximumCount,
    "coordinates": "Normalized original sensor axes, before crop and orientation.",
    "compoundOperations": RawMaskOperation.allCases.map(\.rawValue),
    "newMaskShortcut": ["key": "N", "scope": "Selected component in desktop Camera Raw Masking",
      "commands": ["raw.develop", "raw.inspect"]],
    "desktopMaskPreview": ["coverageKey": "Y", "toolGuidesKey": "V",
      "modes": RawMaskOverlayMode.allCases.map(\.rawValue), "tintOpacityAndUnaffectedAreas": true,
      "scope": "Local Camera Raw preview preferences. The localMasks settings and exported images omit this presentation.",
      "unselectedPinsPreference": "maskOverlay.unselectedPins",
      "automaticOverlayPreference": "maskOverlay.automaticToggleOverlay",
      "preferencesPath": AutomationService.cameraRawPreferencesPath, "editingCommands": ["raw.develop", "raw.inspect"]],
    "inspectMaskPins": ["command": "raw.inspect", "field": "maskPins", "items": RawMaskPin.apiSchema,
      "coordinates": "Normalized developed photo after crop, geometry and orientation. Omitted when the layout is unavailable.",
      "visibility": "Includes projected available pins regardless of local preferences or current selection."],
    "groupEdit": ["shortcut": "Option-X", "request": groupEditSchema, "command": "raw.develop",
      "archiveVersionForSharedComponentIDs": RawDevelopment.scopedMaskComponentArchiveVersion],
    "componentCopy": ["command": "raw.develop", "request": componentCopySchema,
      "movableOffsetPreviewPoints": 56,
      "displaySize": "Width and height of the displayed photo in points. Omission uses the developed image at 100%."],
    "componentDelete": ["command": "raw.develop", "request": componentDeleteSchema,
      "archiveVersionForEmptyGroup": RawDevelopment.emptyMaskGroupArchiveVersion,
      "shortcut": "Delete",
      "behavior": "Deleting the last component leaves a group with its local adjustment settings and no coverage. Use the group delete action to remove the group."],
    "componentOrder": "Apply additionalComponents in array order after the primary gradient.",
    "compoundNativeArchiveVersion": RawDevelopment.compoundMaskArchiveVersion,
    "luminanceNativeArchiveVersion": RawDevelopment.luminanceMaskArchiveVersion,
    "colorRangeNativeArchiveVersion": RawDevelopment.colorRangeMaskArchiveVersion,
    "brushNativeArchiveVersion": RawDevelopment.brushMaskArchiveVersion,
    "spatialEffectsNativeArchiveVersion": RawLocalMask.spatialEffectsArchiveVersion,
    "localSharpnessNativeArchiveVersion": RawLocalMask.localSharpnessArchiveVersion,
    "automaticNativeArchiveVersion": RawDevelopment.automaticMaskArchiveVersion,
    "objectNativeArchiveVersion": RawDevelopment.objectMaskArchiveVersion,
    "skyNativeArchiveVersion": RawDevelopment.skyMaskArchiveVersion,
    "landscapeNativeArchiveVersion": RawDevelopment.landscapeMaskArchiveVersion,
    "peopleNativeArchiveVersion": RawDevelopment.peopleMaskArchiveVersion,
    "peopleFallbackNativeArchiveVersion": RawDevelopment.peopleMaskFallbackArchiveVersion,
    "automaticRequest": automaticRequestSchema,
    "landscape": "Use raw.inspect with detectLandscape to discover detected classes. One request creates separate masks or one mask with independently editable components.",
    "people": "Use raw.inspect with detectPeople to list indices and detected features. Omit personIndex for All People. Multiple features make editable components in one group unless separateMasks is true.",
    "peopleSynchronization": "A group-origin individual targets the first detected face on a different photo, with silhouette fallback for non-facial regions. Missing coverage preserves the component and its adjustments.",
    "skyDetector": "Bundled Core ML model analyzes the original RAW frame locally. A photo without detected sky keeps its previous settings.",
    "objectGuides": "Object Brush follows local image edges and Rectangle Select chooses the Vision instances overlapping its guide.",
    "automaticCoverage": "Local Apple Vision subject coverage; Background uses its complement. The stored mask is scene-relative and the detection input is bounded to 2048 pixels per side.",
    "brushCoordinates": "Ordered dabs in normalized sensor axes. The radius is relative to source width. Density zero erases.",
    "brushMaximumDabs": RawBrushMask.maximumDabs,
    "brushGestures": ["paint", "erase", "optionAlternate", "strokeUndo"],
    "brushPreview": "The desktop uses display-resolution draft coverage. With Auto Mask enabled, the first draft can appear before source colors are available.",
    "colorRangeRefine": "Normalized 0–1. A sample has one point or a center and four corners in source coordinates.",
    "luminanceCoordinates": "Four ascending brightness limits in [0, 1], sampled from the exposure-neutral source.",
    "interchange": "Adobe Camera Raw MaskGroupBasedCorrections with ordered editable gradients, Luminance Range, Brush strokes, and supported Color Range models. Automatic masks and other Color Range groups retain an editable Photato XMP record within the XMP size limit.",
    "adobePhotoshopV2": "The published LightroomEdits contract has no local mask option.",
  ] }
}

enum RawSettingsCopyAPI {
  static let name = "raw.settings.copy"
  static let definition = AutomationCommand.Definition(name: name,
    parameters: ["layerID": "RAW Smart Object UUID", "groups": "Optional settings groups to include",
      "focusOnSubject": "Detect the subject on each recipient when pasting Lens Blur settings."],
    description: "Copy a RAW layer’s selected settings into a portable recipe without changing the document.",
    optionalParameters: ["groups", "focusOnSubject"])

  static func schema(_ key: String) -> [String: Any] {
    switch key {
    case "groups", "focusOnSubject": RawSynchronizationAPI.schema(key)
    default: ["type": "string", "format": "uuid"]
    }
  }

  static var capabilities: [String: Any] { [
    "copyCommand": name, "pasteCommand": RawSynchronizationAPI.name,
    "defaultGroups": RawSettingsGroup.allCases.filter(RawSettingsGroup.filmstripDefaults.contains).map(\.rawValue),
    "copyMutatesDocument": false, "usesSystemClipboardOverHTTP": false,
  ] }
}

enum RawOrientationAPI {
  static let name = "raw.orient"
  static let maximumTargets = RawSynchronizationAPI.maximumTargets
  static let operations: [String: CanvasTurn] = [
    "rotateLeft": .counterclockwise, "rotateRight": .clockwise,
    "flipHorizontal": .horizontal, "flipVertical": .vertical,
  ]
  static let definition = AutomationCommand.Definition(name: name, parameters: [
    "layerIDs": "Distinct embedded RAW Smart Object layer UUIDs",
    "operation": "Relative quarter-turn or reflection in each displayed photo's axes",
  ], description: "Rotate or flip embedded RAW sources in one Undo step while preserving their original sensor data.")

  static func schema(_ key: String) -> [String: Any] {
    if key == "operation" { return ["type": "string", "enum": operations.keys.sorted()] }
    return ["type": "array", "minItems": 1, "maxItems": maximumTargets, "uniqueItems": true,
      "items": ["type": "string", "format": "uuid"]]
  }

  struct Request: Sendable {
    let targets: [UUID]
    let turn: CanvasTurn

    init(_ command: AutomationCommand) throws {
      guard let direction = operations[try command.string("operation")],
        case .array(let values) = command.parameters["layerIDs"], (1...maximumTargets).contains(values.count) else {
        throw AutomationFailure(status: 400, message: "Choose an orientation operation and one to 64 RAW layer UUIDs.")
      }
      turn = direction
      targets = try values.map { value in
        guard case .string(let text) = value, let id = UUID(uuidString: text) else {
          throw AutomationFailure(status: 400, message: "Each RAW target must be a layer UUID.")
        }
        return id
      }
      guard Set(targets).count == targets.count else {
        throw AutomationFailure(status: 400, message: "RAW target layer UUIDs must be unique.")
      }
    }

    func prepare(in original: CraftDocument) throws -> Command {
      let inputs = try targets.map { id in
        guard let object = original.layers.first(where: { $0.id == id })?.smartObject,
          let settings = object.rawDevelopment, !original.isImageLocked(id) else {
          throw AutomationFailure(status: 422, message: "Choose unlocked embedded Camera Raw layers.")
        }
        return (id, object, settings)
      }
      var result = original
      for (id, object, prior) in inputs {
        try Task.checkCancellation()
        let sensor = try RawSourceIO.inspect(object.data, decoderVersion: prior.decoderVersion)
        let settings = try RawSourceIO.turning(turn, settings: prior, sensor: sensor)
        try RawSourceIO.command(in: result, layerID: id, settings: settings, allInstances: false).apply(to: &result)
      }
      return .preparedAction(.init(source: original, result: result, title: "Rotate and Flip Camera Raw"))
    }
  }
}
