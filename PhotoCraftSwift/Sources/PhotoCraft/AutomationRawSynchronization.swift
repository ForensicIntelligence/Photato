import Foundation
import PhotoCraftCore
import PhotoCraftImaging

struct RawCropSyncFrame: Sendable {
  let size: CGSize
  var implicitOrientation: RawOrientation = .up

  init(size: CGSize) { self.size = size }

  init(_ sensor: RawSourceIO.Info) {
    size = CGSize(width: sensor.nativeWidth, height: sensor.nativeHeight)
    implicitOrientation = sensor.sourceOrientation ?? .up
  }

  func geometrySize(for orientation: RawOrientation?) -> CGSize {
    orientation == nil ? implicitOrientation.size(size) : size
  }
}

extension RawDevelopment {
  func synchronizing(_ source: Self, groups: Set<RawSettingsGroup>, sensor: RawSourceIO.Info?,
    sourceFrame: RawCropSyncFrame? = nil, changesFrom baseline: Self? = nil) throws -> Self {
    var result = synchronizing(source, groups: groups.subtracting([.masking]), changesFrom: baseline)
    if sensor?.lensCorrectionSupported == false { result.lensCorrection = lensCorrection }
    if sensor?.highlightRecoverySupported == false { result.highlightRecovery = highlightRecovery }
    let sourceOrientation = source.orientation ?? .up
    let targetOrientation = orientation ?? .up
    let mapping = targetOrientation.inverse.transform(width: 1, height: 1)
      * sourceOrientation.transform(width: 1, height: 1)
    let copiesGeometry = groups.contains(.geometry) || groups.contains(.cropAndGeometry)
    let copiesGuides = copiesGeometry && (baseline.map { $0.geometry?.guided != source.geometry?.guided } ?? true)
    if copiesGuides, let guides = source.geometry?.guided {
      result.geometry?.guided = try guides.reoriented(by: mapping)
    }
    if groups.contains(.cropAndGeometry), let incoming = source.crop, let sensor,
      baseline.map({ $0.crop != incoming }) ?? true {
      let target = RawCropSyncFrame(sensor)
      if copiesGuides, mapping != .identity, let geometry = result.geometry,
        let guides = geometry.guided, guides.guides.count >= 2 {
        let targetSize = target.geometrySize(for: orientation)
        let sourceSize = sourceFrame?.geometrySize(for: source.orientation) ?? targetSize
        result.crop = try RawGeometryRenderer.synchronizeGuidedCrop(incoming, from: sourceSize,
          to: targetSize, mapping: mapping, geometry: geometry)
        return result
      }
      var crop = incoming
      if let sourceFrame {
        if source.orientation == nil {
          let orientation = sourceFrame.implicitOrientation
          crop = try orientation.inverse.converting(crop, in: orientation.size(sourceFrame.size))
        }
        crop = try crop.synchronized(from: sourceFrame.size, to: target.size)
      }
      if orientation == nil {
        crop = try target.implicitOrientation.converting(crop, in: target.size)
      }
      result.crop = crop
    }
    return result
  }
}

enum RawSynchronizationAPI {
  static let name = "raw.synchronize"
  static let maximumTargets = 64
  static let definition = AutomationCommand.Definition(name: name, parameters: [
    "sourceLayerID": "RAW Smart Object UUID supplying current settings",
    "settings": "Settings from an external RAW source",
    "sourceSize": "Original sensor width and height for externally supplied crop settings",
    "targetLayerIDs": "RAW Smart Object layer UUIDs",
    "groups": "Settings groups to copy",
    "maskMode": "Merge or replace masks. Applies only to the Masking group.",
    "lensBlur": "Portable optics and focus range from raw.settings.copy. Requires explicit settings and the Lens Blur group.",
    "focusOnSubject": "Detect each RAW recipient's subject. Requires the Lens Blur group.",
  ], description: "Synchronize selected settings across RAW layers in one Undo step. Provide a source layer or explicit settings.",
    optionalParameters: ["sourceLayerID", "settings", "sourceSize", "maskMode", "lensBlur", "focusOnSubject"])

  static var capabilities: [String: Any] { [
    "command": name, "cropAndGeometryGroup": RawSettingsGroup.cropAndGeometry.rawValue,
    "maximumTargets": maximumTargets, "preservesTargetOrientation": true,
    "maskingGroup": RawSettingsGroup.masking.rawValue, "maskModes": RawMaskSyncMode.allCases.map(\.rawValue),
    "defaultMaskMode": RawMaskSyncMode.merge.rawValue, "recalculatesAutomaticMasksPerTarget": true,
    "lensBlurTransfer": lensBlurCapabilities,
    "sizing": "Use the source and target sensor diagonals. Supply sourceSize with explicit settings for cross-sensor crops.",
    "guidedOrientation": "Remap editable guides and the saved projection. Preserve the level crop size across turns and constrain to corrected image coverage when enabled."
  ] }

  static var lensBlurSchema: [String: Any] {
    let percentage = BrushAPI.number(0, 100)
    let range = BrushAPI.number(0, 1)
    return BrushAPI.object(["amount": percentage, "catEye": percentage, "highlightBoost": percentage,
      "nearFocus": range, "farFocus": range, "focusOnSubject": BrushAPI.flag,
      "bokeh": BrushAPI.enumeration(CameraRawLensBlurSettings.Bokeh.allCases.map(\.rawValue)),
      "opticalModel": BrushAPI.enumeration(CameraRawLensBlurSettings.OpticalModel.allCases.map(\.rawValue))],
      required: ["amount", "catEye", "highlightBoost", "nearFocus", "farFocus", "bokeh"])
  }

  static var lensBlurCapabilities: [String: Any] {
    ["group": RawSettingsGroup.lensBlur.rawValue, "schema": lensBlurSchema,
     "destinationDepth": "Retain the recipient map or prepare a depth map for the recipient.",
     "preservesDestinationRefinements": true, "copiesSourceDepthOrRefinements": false,
     "focusOnSubject": "Detect the subject locally for each recipient and calculate its focus range.",
     "omittingLensBlurWithSelectedGroup": "Clear Lens Blur."]
  }

  static func schema(_ key: String) -> [String: Any] {
    switch key {
    case "sourceLayerID": return ["type": "string", "format": "uuid"]
    case "settings": return RawDevelopment.apiSchema
    case "lensBlur": return lensBlurSchema
    case "focusOnSubject": return BrushAPI.flag
    case "maskMode": return ["type": "string", "enum": RawMaskSyncMode.allCases.map(\.rawValue),
      "default": RawMaskSyncMode.merge.rawValue]
    case "sourceSize":
      let dimension: [String: Any] = ["type": "integer", "minimum": 1, "maximum": RawSourceIO.maximumDimension]
      return ["type": "object", "additionalProperties": false, "required": ["width", "height"],
        "properties": ["width": dimension, "height": dimension]]
    case "targetLayerIDs": return ["type": "array", "minItems": 1, "maxItems": maximumTargets, "uniqueItems": true,
      "items": ["type": "string", "format": "uuid"]]
    default: return ["type": "array", "minItems": 1, "maxItems": RawSettingsGroup.allCases.count, "uniqueItems": true,
      "items": ["type": "string", "enum": RawSettingsGroup.allCases.map(\.rawValue)]]
    }
  }

  static func parseGroups(_ input: AutomationValue?) throws -> Set<RawSettingsGroup> {
    guard case .array(let values) = input, (1...RawSettingsGroup.allCases.count).contains(values.count) else {
      throw AutomationFailure(status: 400, message: "Choose at least one Camera Raw settings group.")
    }
    let groups = try values.map { value in
      guard case .string(let name) = value, let group = RawSettingsGroup(rawValue: name) else {
        throw AutomationFailure(status: 400, message: "Unknown Camera Raw settings group.")
      }
      return group
    }
    let unique = Set(groups)
    guard unique.count == groups.count else {
      throw AutomationFailure(status: 400, message: "Camera Raw settings groups must be unique.")
    }
    return unique
  }

  static func subjectFocus(_ value: AutomationValue?, groups: Set<RawSettingsGroup>) throws -> Bool? {
    guard let value else { return nil }
    guard groups.contains(.lensBlur), case .bool(let enabled) = value else {
      throw AutomationFailure(status: 400, message: "Choose a boolean Focus on Subject value with the Lens Blur group.")
    }
    return enabled
  }

  struct Request: Sendable {
    let sourceID: UUID?
    let supplied: RawDevelopment?
    let suppliedFrame: RawCropSyncFrame?
    let targets: [UUID]
    let groups: Set<RawSettingsGroup>
    let maskMode: RawMaskSyncMode
    let lensBlur: CameraRawLensBlurTransfer?
    let focusOnSubject: Bool?

    init(_ command: AutomationCommand) throws {
      let inputSourceID = try command.parameters["sourceLayerID"].map { _ in try command.actionUUID("sourceLayerID") }
      sourceID = inputSourceID
      if let settings = command.parameters["settings"] {
        do { supplied = try RawDevelopment.decodeJSON(JSONSerialization.data(withJSONObject: settings.jsonValue)) }
        catch { throw AutomationFailure(status: 400, message: error.localizedDescription) }
      } else { supplied = nil }
      guard (sourceID == nil) != (supplied == nil),
        case .array(let ids) = command.parameters["targetLayerIDs"], (1...maximumTargets).contains(ids.count) else {
        throw AutomationFailure(status: 400, message: "Provide a source, target RAW layers and at least one settings group.")
      }
      targets = try ids.map { value in
        guard case .string(let text) = value, let id = UUID(uuidString: text), id != inputSourceID else {
          throw AutomationFailure(status: 400, message: "Target layers require UUIDs distinct from the source.")
        }
        return id
      }
      groups = try parseGroups(command.parameters["groups"])
      focusOnSubject = try subjectFocus(command.parameters["focusOnSubject"], groups: groups)
      if let value = command.parameters["lensBlur"] {
        guard supplied != nil, groups.contains(.lensBlur), supplied?.adjustments.lensBlur == nil else {
          throw AutomationFailure(status: 400, message: "Provide Lens Blur controls with settings and the Lens Blur group.")
        }
        let object = try BrushAPI.merge(value, schema: lensBlurSchema, path: "lensBlur")
        let controls = try JSONDecoder().decode(CameraRawLensBlurTransfer.self,
          from: JSONSerialization.data(withJSONObject: object))
        try controls.validate()
        lensBlur = controls
      } else { lensBlur = nil }
      if let inputMode = command.parameters["maskMode"] {
        guard groups.contains(.masking), case .string(let value) = inputMode,
          let chosen = RawMaskSyncMode(rawValue: value) else {
          throw AutomationFailure(status: 400, message: "Choose merge or replace with the Masking group.")
        }
        maskMode = chosen
      } else { maskMode = .merge }
      if let value = command.parameters["sourceSize"] {
        let limit = Double(RawSourceIO.maximumDimension)
        guard supplied != nil, groups.contains(.cropAndGeometry) || groups.contains(.masking),
          case .object(let values) = value,
          values.count == 2, case .number(let width) = values["width"], case .number(let height) = values["height"],
          (1...limit).contains(width), (1...limit).contains(height),
          width.rounded() == width, height.rounded() == height,
          width * height <= Double(RawSourceIO.maximumPixels) else {
          throw AutomationFailure(status: 400, message: "Provide valid RAW source dimensions with explicit Crop & Geometry or Masking settings.")
        }
        suppliedFrame = RawCropSyncFrame(size: CGSize(width: width, height: height))
      } else { suppliedFrame = nil }
      guard Set(targets).count == targets.count else {
        throw AutomationFailure(status: 400, message: "Target layers must be unique.")
      }
    }

    func prepare(in original: CraftDocument, detector: any ForegroundDetecting) async throws -> Command {
      func object(_ id: UUID) throws -> SmartObject {
        guard let object = original.layers.first(where: { $0.id == id })?.smartObject, object.rawDevelopment != nil else {
          throw AutomationFailure(status: 422, message: "Choose an embedded Camera Raw layer.")
        }
        return object
      }
      let sourceObject = try sourceID.map(object)
      guard let source = supplied ?? sourceObject?.rawDevelopment else {
        throw AutomationFailure(status: 422, message: "Choose a Camera Raw settings source.")
      }
      let transfersCrop = groups.contains(.cropAndGeometry) && source.crop != nil
      var sourceFrame = suppliedFrame
      let transfersMasks = groups.contains(.masking)
      let transfersLens = groups.contains(.lensBlur)
      var optics = lensBlur ?? source.adjustments.lensBlur.map(CameraRawLensBlurTransfer.init)
      if let focusOnSubject {
        if focusOnSubject, optics == nil {
          throw AutomationFailure(status: 422, message: "Apply Lens Blur to the source photo before synchronizing Subject Focus.")
        }
        optics?.focusOnSubject = focusOnSubject
      }
      let model = transfersLens && optics != nil ? CameraRawDepthAPI.configuredModel : nil
      if transfersCrop || transfersMasks, let sourceObject {
        let sensor = try RawSourceIO.inspect(sourceObject.data, decoderVersion: source.decoderVersion)
        sourceFrame = RawCropSyncFrame(sensor)
      }
      var result = original
      for id in targets {
        try Task.checkCancellation()
        let target = try object(id)
        guard let previous = target.rawDevelopment else { continue }
        let sensor = groups.contains(.sensor) || transfersCrop
          ? try RawSourceIO.inspect(target.data, decoderVersion: previous.decoderVersion) : nil
        var settings = try previous.synchronizing(source, groups: groups, sensor: sensor, sourceFrame: sourceFrame)
        if transfersLens {
          settings = try await RawSourceIO.synchronizingLensBlur(optics, into: settings,
            data: target.data, depth: original.depth, model: model, detector: detector)
        }
        if transfersMasks {
          settings = try await RawSourceIO.synchronizingMasks(from: source,
            sourceSize: sourceFrame?.geometrySize(for: source.orientation), into: settings,
            data: target.data, depth: original.depth, mode: maskMode, detector: detector)
        }
        if settings != previous {
          try RawSourceIO.command(in: result, layerID: id, settings: settings, allInstances: false).apply(to: &result)
        }
      }
      return .preparedAction(.init(source: original, result: result, title: "Synchronize Camera Raw Settings"))
    }
  }
}
