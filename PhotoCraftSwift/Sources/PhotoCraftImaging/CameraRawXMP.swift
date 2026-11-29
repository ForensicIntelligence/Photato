import Foundation
import ImageIO
import PhotoCraftCore

/// Portable Camera Raw adjustment settings. Sensor white balance uses kelvin;
/// Camera Raw Filter uses a separate pair of relative color controls.
public enum CameraRawXMP {
  public static let maximumBytes = 256 * 1024
  private static let namespace = "http://ns.adobe.com/camera-raw-settings/1.0/"
  private static let prefix = "crs"
  private static let nativeNamespace = "https://forensicintelligence.ca/photato/ns/raw/1.0/"
  private static let nativePrefix = "photatoRaw"
  private static let nativeField = "Development"
  private static let automaticCropField = "AutomaticGeometryCrop"
  private static let nativeMaskField = "ColorRangeGroups"
  private static let nativePeopleFallbackField = "PeopleMaskFallbackGroups"

  private struct NativeMask: Codable {
    let position: Int
    let group: RawLocalMask
  }

  private struct AutomaticGeometryCrop: Codable {
    let bounds: RawCropBounds
    let geometry: RawGeometrySettings

    func matches(_ crop: RawCropBounds, geometry: RawGeometrySettings) -> Bool {
      bounds == crop && self.geometry == geometry && geometry.constrainCrop
    }
  }

  private static let scalars: [(String, String)] = [
    ("Exposure2012", "exposure"), ("Contrast2012", "contrast"),
    ("Highlights2012", "highlights"), ("Shadows2012", "shadows"),
    ("Whites2012", "whites"), ("Blacks2012", "blacks"),
    ("IncrementalTemperature", "temperature"), ("IncrementalTint", "tint"),
    ("Vibrance", "vibrance"), ("Saturation", "saturation"),
    ("Texture", "texture"), ("Clarity2012", "clarity"), ("Dehaze", "dehaze"),
    ("PostCropVignetteAmount", "vignetteAmount"), ("PostCropVignetteMidpoint", "vignetteMidpoint"),
    ("PostCropVignetteRoundness", "vignetteRoundness"), ("PostCropVignetteFeather", "vignetteFeather"),
    ("PostCropVignetteHighlightContrast", "vignetteHighlights"),
    ("GrainAmount", "grainAmount"), ("GrainSize", "grainSize"), ("GrainFrequency", "grainRoughness"),
    ("ParametricHighlights", "curveHighlights"), ("ParametricLights", "curveLights"),
    ("ParametricDarks", "curveDarks"), ("ParametricShadows", "curveShadows"),
    ("Sharpness", "sharpenAmount"), ("SharpenRadius", "sharpenRadius"),
    ("SharpenDetail", "sharpenDetail"), ("SharpenEdgeMasking", "sharpenMasking"),
    ("LuminanceSmoothing", "noiseLuminance"), ("LuminanceNoiseReductionDetail", "noiseLuminanceDetail"),
    ("ColorNoiseReduction", "noiseColor"), ("ColorNoiseReductionDetail", "noiseColorDetail"),
    ("ColorGradeBlending", "gradeBlending"), ("SplitToningBalance", "gradeBalance"),
  ]
  private static let splits = ["ParametricShadowSplit", "ParametricMidtoneSplit", "ParametricHighlightSplit"]
  private static let colors = ["Red", "Orange", "Yellow", "Green", "Aqua", "Blue", "Purple", "Magenta"]
  private static let mixer: [(String, WritableKeyPath<CameraRawSettings, [Float]> & Sendable)] = [
    ("HueAdjustment", \.hslHue), ("SaturationAdjustment", \.hslSat), ("LuminanceAdjustment", \.hslLum),
  ]
  private static let grading: [(WritableKeyPath<CameraRawSettings, CameraRawSettings.Wheel> & Sendable, String, String, String)] = [
    (\.gradeShadows, "SplitToningShadowHue", "SplitToningShadowSaturation", "ColorGradeShadowLum"),
    (\.gradeMidtones, "ColorGradeMidtoneHue", "ColorGradeMidtoneSat", "ColorGradeMidtoneLum"),
    (\.gradeHighlights, "SplitToningHighlightHue", "SplitToningHighlightSaturation", "ColorGradeHighlightLum"),
    (\.gradeGlobal, "ColorGradeGlobalHue", "ColorGradeGlobalSat", "ColorGradeGlobalLum"),
  ]
  private static let curves: [(String, WritableKeyPath<CameraRawSettings, [[Float]]> & Sendable)] = [
    ("ToneCurvePV2012", \.pointCurve), ("ToneCurvePV2012Red", \.pointCurveRed),
    ("ToneCurvePV2012Green", \.pointCurveGreen), ("ToneCurvePV2012Blue", \.pointCurveBlue),
  ]
  private static let identityCurve: [[Float]] = [[0, 0], [255, 255]]
  private static let vignetteStyles = ["highlightPriority", "colorPriority", "paintOverlay"]
  private static let guideCountField = "UprightFourSegmentsCount"
  private static let guideTransformField = "UprightTransform_5"
  private static let guideFields = (0..<RawGuidedUpright.maximumGuides).map { "UprightFourSegments_\($0)" }
  // A centered normalized projection needs its evaluation context as well as the guide coordinates.
  private static let guidedProjectionContext = [
    ("UprightVersion", "151388160"),
    ("UprightCenterMode", "0"),
    ("UprightCenterNormX", "0.5"),
    ("UprightCenterNormY", "0.5"),
    ("UprightFocalMode", "0"),
    ("UprightFocalLength35mm", "35"),
    ("UprightPreview", "False"),
  ]
  private static let automaticFields = RawAutomaticUpright.Mode.allCases.map { "UprightTransform_\($0.xmpIndex)" }
  private static let uprightFields = Set(["PerspectiveUpright", guideCountField, guideTransformField] + guideFields + automaticFields)
  private static let tiffNamespace = "http://ns.adobe.com/tiff/1.0/"
  private static func tiffOrientationTag(_ tags: [CGImageMetadataTag]) -> CGImageMetadataTag? {
    tags.first { CGImageMetadataTagCopyNamespace($0) as String? == tiffNamespace
      && CGImageMetadataTagCopyName($0) as String? == "Orientation" }
  }

  private static let supportedFields: Set<String> = {
    var names = Set(scalars.map(\.0))
    names.formUnion(splits)
    names.formUnion(curves.map(\.0))
    names.formUnion(["WhiteBalance", "Temperature", "Tint", "PostCropVignetteStyle", "HasCrop",
      "CropLeft", "CropTop", "CropRight", "CropBottom", "CropAngle", "CropConstrainToWarp",
      "CropWidth", "CropHeight", "CropUnit"])
    names.formUnion(RawGeometrySettings.controls.map(\.xmp))
    names.formUnion(uprightFields)
    names.formUnion([RawLinearMaskXMP.field, RawLinearMaskXMP.deleteField])
    for (field, _) in mixer { names.formUnion(colors.map { field + $0 }) }
    for (_, hue, saturation, luminance) in grading { names.formUnion([hue, saturation, luminance]) }
    return names
  }()

  public static func read(_ data: Data, into base: CameraRawSettings = .init()) throws -> CameraRawSettings {
    let packet = try Packet(data)
    var result = try read(packet, into: base)
    if let masks = packet.linearMasks { result.renderedMasks = masks }
    try result.validate()
    return result
  }

  /// A rendered XMP load can resolve Adobe detector coverage using the current layer.
  package struct RenderedRecipe: Sendable {
    package let settings: CameraRawSettings
    fileprivate let pendingDetectorGroups: [RawLinearMask]

    package var requiresDetection: Bool { !pendingDetectorGroups.isEmpty }

    package func resolving(on input: Surface,
      detector: any ForegroundDetecting = VisionForegroundDetector()) async throws -> CameraRawSettings {
      guard requiresDetection else { return settings }
      var donor = RawDevelopment()
      donor.localMasks = pendingDetectorGroups
      var target = RawDevelopment()
      target.localMasks = settings.renderedMasks
      let resolved = try await RawSourceIO.synchronizingMasks(from: donor, sourceSize: nil,
        into: target, rendered: input, mode: .merge, detector: detector)
      var result = settings
      result.renderedMasks = resolved.localMasks
      try result.validate()
      return result
    }
  }

  package static func renderedRecipe(_ data: Data, into base: CameraRawSettings,
    maskMode: RawMaskSyncMode? = nil) throws -> RenderedRecipe {
    let packet = try Packet(data, includingDetectorRecipes: true)
    var result = try read(packet, into: base)
    let mergeFlag = packet.string(RawLinearMaskXMP.mergeField)
    let deleteFlag = packet.string(RawLinearMaskXMP.deleteField)
    if deleteFlag == "1" {
      let emptyGroups = packet.linearMasks ?? []
      guard emptyGroups.allSatisfy({ $0.emptyGroup == true }) else {
        throw CraftError.invalid("The Camera Raw XMP both clears and supplies mask groups.")
      }
      // Photato can retain named, empty groups as private metadata beside Adobe's clear flag.
      result.renderedMasks = emptyGroups
      try result.validate()
      return RenderedRecipe(settings: result, pendingDetectorGroups: [])
    }
    // Adobe applies masks when the merge flag is absent or 1. Zero leaves current masks intact.
    guard let masks = packet.linearMasks, maskMode != nil || mergeFlag != "0" else {
      return RenderedRecipe(settings: result, pendingDetectorGroups: [])
    }
    if maskMode == nil, let mergeFlag, mergeFlag != "1" {
      throw CraftError.invalid("The Camera Raw XMP has an unsupported mask merge option.")
    }
    if maskMode == .replace {
      result.renderedMasks = masks
    } else if !masks.isEmpty {
      result.renderedMasks = try RawSourceIO.mergingMaskGroups(masks, into: base.renderedMasks ?? [])
    }
    try result.validate()
    let pending = masks.filter { packet.detectorRecipeGroups.contains($0.id) }
    return RenderedRecipe(settings: result, pendingDetectorGroups: pending)
  }

  public static func read(_ data: Data, into base: RawDevelopment) throws -> RawDevelopment {
    try readRaw(Packet(data), into: base)
  }

  static func validatePreset(_ data: Data) throws {
    var packet = try Packet(data, readingPreset: true)
    _ = try readRaw(packet, into: RawDevelopment())
    let series = try packet.isoSeries()
    for iso in series.speeds {
      packet.adaptiveValues = series.values(at: iso)
      _ = try readRaw(packet, into: RawDevelopment())
    }
  }

  static func readPreset(_ data: Data, into base: RawDevelopment, iso: Double?) throws -> RawDevelopment {
    var packet = try Packet(data, readingPreset: true)
    if let iso { packet.adaptiveValues = try packet.isoSeries().values(at: iso) }
    return try readRaw(packet, into: base)
  }

  static func readStored(_ data: Data) throws -> RawDevelopment {
    let packet = try Packet(data)
    var result = try readRaw(packet, into: RawDevelopment())
    guard let native = packet.nativeDevelopment else { return result }
    // Adobe fields remain authoritative after an external edit. The extra
    // namespace carries only the controls with no equivalent portable field.
    result.decoderVersion = native.decoderVersion
    result.exposure = native.exposure
    result.boost = native.boost
    result.shadowBoost = native.shadowBoost
    result.extendedRange = native.extendedRange
    result.lensCorrection = native.lensCorrection
    result.highlightRecovery = native.highlightRecovery
    result.adjustments.temperature = native.adjustments.temperature
    result.adjustments.tint = native.adjustments.tint
    result.adjustments.seed = native.adjustments.seed
    result.adjustments.pixelScale = native.adjustments.pixelScale
    result.adjustments.lensBlur = native.adjustments.lensBlur
    return result
  }

  private static func readRaw(_ packet: Packet, into base: RawDevelopment) throws -> RawDevelopment {
    var result = base
    if let orientation = packet.orientation { result.orientation = orientation }
    result.adjustments = try read(packet, into: base.adjustments)
    if let masks = packet.linearMasks { result.localMasks = masks }
    if packet.string("WhiteBalance") == "As Shot" {
      result.temperature = nil
      result.tint = nil
    } else {
      result.temperature = try packet.float("Temperature") ?? result.temperature
      result.tint = try packet.float("Tint") ?? result.tint
    }
    var geometry = result.geometry ?? .init()
    for control in RawGeometrySettings.controls {
      if let value = try packet.float(control.xmp) { geometry[keyPath: control.key] = value }
    }
    if let constrain = packet.string("CropConstrainToWarp")?.lowercased() {
      switch constrain {
      case "1", "true": geometry.constrainCrop = true
      case "0", "false": geometry.constrainCrop = false
      default: throw CraftError.invalid("Invalid Camera Raw XMP Constrain Crop value.")
      }
    }
    if let mode = packet.string("PerspectiveUpright") {
      geometry.guided = mode == "5" ? try guidedUpright(packet) : nil
      if let index = Int(mode), let automatic = RawAutomaticUpright.Mode.allCases.first(where: { $0.xmpIndex == index }) {
        let projection = try packet.string("UprightTransform_\(index)").map {
          try ProjectiveTransform(uprightValues($0, count: 9))
        }
        geometry.upright = RawAutomaticUpright(mode: automatic, projection: projection)
      } else { geometry.upright = nil }
    }
    result.geometry = geometry.isIdentity && !geometry.constrainCrop ? nil : geometry
    let hasCrop = packet.string("HasCrop")?.lowercased()
    if hasCrop == "false" { result.crop = nil }
    else if hasCrop == "true", let left = try packet.float("CropLeft"), let top = try packet.float("CropTop"),
      let right = try packet.float("CropRight"), let bottom = try packet.float("CropBottom") {
      let angle = -(try packet.float("CropAngle") ?? 0)
      let aspect: RawCropRatio?
      if packet.string("CropUnit") == "3", let width = try packet.float("CropWidth"), let height = try packet.float("CropHeight") {
        aspect = try? RawCropRatio(width: width, height: height)
      } else { aspect = nil }
      if let crop = try? RawCropBounds(left: left, top: top, right: right, bottom: bottom, angle: angle, aspectRatio: aspect) {
        result.crop = packet.automaticCrop?.matches(crop, geometry: geometry) == true ? nil : crop
      }
    }
    try result.validate()
    return result
  }

  private static func uprightValues(_ text: String, count: Int) throws -> [Double] {
    let fields = text.split(separator: ",", omittingEmptySubsequences: false)
    let numbers = fields.compactMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    guard fields.count == count, numbers.count == count, numbers.allSatisfy(\.isFinite) else {
      throw CraftError.invalid("Invalid Upright XMP coordinates.")
    }
    return numbers
  }

  private static func guidedUpright(_ packet: Packet) throws -> RawGuidedUpright? {
    guard let rawCount = packet.string(guideCountField),
      let count = Int(rawCount), (1...guideFields.count).contains(count) else { return nil }
    let projection = try packet.string(guideTransformField).map { try ProjectiveTransform(uprightValues($0, count: 9)) }
    let guides = try guideFields.prefix(count).map { field in
      guard let value = packet.string(field) else { throw CraftError.invalid("Missing Guided Upright XMP segment.") }
      let coordinates = try uprightValues(value, count: 4)
      let a = PathPoint(coordinates[0], coordinates[1]), b = PathPoint(coordinates[2], coordinates[3])
      let left = try projection?.point(a.x, a.y) ?? a
      let right = try projection?.point(b.x, b.y) ?? b
      let axis: RawUprightGuide.Axis = abs(right.x - left.x) >= abs(right.y - left.y) ? .horizontal : .vertical
      return RawUprightGuide(axis: axis, start: a, end: b)
    }
    let result = RawGuidedUpright(guides: guides, projection: projection)
    try result.validate()
    return result
  }

  private static func read(_ packet: Packet, into base: CameraRawSettings) throws -> CameraRawSettings {
    try base.validate()
    var result = base
    for (field, control) in scalars {
      if let value = try packet.float(field) { result[control] = value }
    }
    for (index, field) in splits.enumerated() {
      if let value = try packet.float(field) { result.curveSplits[index] = value }
    }
    for (field, values) in mixer {
      for (index, color) in colors.enumerated() {
        if let value = try packet.float(field + color) { result[keyPath: values][index] = value }
      }
    }
    for (wheel, hue, saturation, luminance) in grading {
      var values = result[keyPath: wheel]
      values.hue = try packet.float(hue) ?? values.hue
      values.sat = try packet.float(saturation) ?? values.sat
      values.lum = try packet.float(luminance) ?? values.lum
      result[keyPath: wheel] = values
    }
    for (field, curve) in curves {
      if let points = try packet.points(field) { result[keyPath: curve] = points == identityCurve ? [] : points }
    }
    if let number = try packet.float("PostCropVignetteStyle") {
      guard let index = Int(exactly: number), (1...vignetteStyles.count).contains(index) else {
        throw CraftError.invalid("Invalid Camera Raw XMP vignette style.")
      }
      result.vignetteStyle = vignetteStyles[index - 1]
    }
    try result.validate()
    return result
  }

  public static func write(_ settings: CameraRawSettings) throws -> Data {
    try write(settings, sensor: nil)
  }

  /// Adobe uses detector recipes and prepares new coverage on the recipient photo.
  package static func writeRenderedPreset(_ settings: CameraRawSettings) throws -> Data {
    try write(settings, sensor: nil, portableDetectorRecipes: true)
  }

  public static func write(_ settings: RawDevelopment, replacing original: Data? = nil,
    sourceDimensions: (width: Int, height: Int)? = nil) throws -> Data {
    try settings.validate()
    return try write(settings.adjustments, sensor: settings, replacing: original, sourceDimensions: sourceDimensions)
  }

  static func writeStored(_ settings: RawDevelopment, replacing original: Data?, including sidecar: Data?,
    marking: RawPhotoMarking? = nil, sourceDimensions: (width: Int, height: Int)? = nil) throws -> Data {
    try settings.validate()
    return try write(settings.adjustments, sensor: settings, replacing: original,
      including: sidecar, includeNativeDevelopment: true, marking: marking, sourceDimensions: sourceDimensions)
  }

  static func writeStoredSidecar(_ settings: RawDevelopment, replacing previous: RawSourceIO.RelatedXMP?,
    marking: RawPhotoMarking? = nil, sourceDimensions: (width: Int, height: Int)? = nil) throws -> Data {
    try settings.validate()
    return try write(settings.adjustments, sensor: settings, replacing: previous?.data,
      includeNativeDevelopment: true, preserving: previous?.settings, marking: marking, sourceDimensions: sourceDimensions)
  }

  private static func tags(in metadata: CGImageMetadata) -> [CGImageMetadataTag] {
    (CGImageMetadataCopyTags(metadata) as? [CGImageMetadataTag]) ?? []
  }

  private static func merge(_ data: Data, into metadata: CGMutableImageMetadata) throws {
    guard (1...maximumBytes).contains(data.count),
      let source = CGImageMetadataCreateFromXMPData(data as CFData) else {
      throw CraftError.invalid("Could not preserve the source sidecar metadata.")
    }
    let copied = tags(in: source)
    if copied.contains(where: { CGImageMetadataTagCopyNamespace($0) as String? == namespace }) {
      for tag in tags(in: metadata) where CGImageMetadataTagCopyNamespace(tag) as String? == namespace
        || (CGImageMetadataTagCopyNamespace(tag) as String? == nativeNamespace
          && CGImageMetadataTagCopyName(tag) as String? == automaticCropField) {
        guard let prefix = CGImageMetadataTagCopyPrefix(tag) as String?,
          let name = CGImageMetadataTagCopyName(tag) as String?,
          CGImageMetadataRemoveTagWithPath(metadata, nil, "\(prefix):\(name)" as CFString) else {
          throw CraftError.invalid("Could not replace the embedded Camera Raw settings with the sidecar.")
        }
      }
    }
    for tag in copied {
      guard let namespace = CGImageMetadataTagCopyNamespace(tag),
        let prefix = CGImageMetadataTagCopyPrefix(tag),
        let name = CGImageMetadataTagCopyName(tag) as String?,
        CGImageMetadataRegisterNamespaceForPrefix(metadata, namespace, prefix, nil),
        CGImageMetadataSetTagWithPath(metadata, nil, "\(prefix):\(name)" as CFString, tag) else {
        throw CraftError.invalid("Could not merge a source sidecar metadata field.")
      }
    }
    if RawPhotoMarking.read(data).label == "" { try RawPhotoMarking(label: "").write(into: metadata) }
  }

  static func writeMarking(_ marking: RawPhotoMarking, replacing original: Data?, including sidecar: Data? = nil) throws -> Data {
    let metadata = try writableMetadata(replacing: original, including: sidecar)
    try marking.write(into: metadata)
    guard let packet = CGImageMetadataCreateXMPData(metadata, nil) as Data?, packet.count <= maximumBytes else {
      throw CraftError.invalid("Could not write the photo’s XMP rating or color label.")
    }
    return packet
  }

  private static func writableMetadata(replacing original: Data?, including sidecar: Data?) throws -> CGMutableImageMetadata {
    let metadata: CGMutableImageMetadata
    if let original {
      guard (1...maximumBytes).contains(original.count),
        let source = CGImageMetadataCreateFromXMPData(original as CFData),
        let copy = CGImageMetadataCreateMutableCopy(source) else {
        throw CraftError.invalid("Could not preserve the original XMP metadata.")
      }
      metadata = copy
      if RawPhotoMarking.read(original).label == "" { try RawPhotoMarking(label: "").write(into: metadata) }
    } else {
      metadata = CGImageMetadataCreateMutable()
    }
    if let sidecar { try merge(sidecar, into: metadata) }
    return metadata
  }

  private static func write(_ settings: CameraRawSettings, sensor requested: RawDevelopment?,
    replacing original: Data? = nil, including sidecar: Data? = nil,
    includeNativeDevelopment: Bool = false, preserving previous: RawDevelopment? = nil,
    marking: RawPhotoMarking? = nil, sourceDimensions: (width: Int, height: Int)? = nil,
    portableDetectorRecipes: Bool = false) throws -> Data {
    try settings.validate()
    if settings.lensBlur != nil && !includeNativeDevelopment {
      throw CraftError.unsupported("Use Photato settings or an editable document to save Camera Raw Lens Blur.")
    }
    let sensor: RawDevelopment?
    if let requested, let (width, height) = sourceDimensions {
      guard (1...RawSourceIO.maximumDimension).contains(width), (1...RawSourceIO.maximumDimension).contains(height),
        width <= RawSourceIO.maximumPixels / height else { throw CraftError.invalid("Invalid RAW source dimensions for XMP.") }
      sensor = try RawGeometryRenderer.resolvingGuides(in: requested, width: width, height: height)
    } else { sensor = requested }
    let metadata = try writableMetadata(replacing: original, including: sidecar)
    if let marking { try marking.write(into: metadata) }
    let originalTags = tags(in: metadata)
    let nativeTag = originalTags.first { CGImageMetadataTagCopyNamespace($0) as String? == nativeNamespace }
    let nativeAlias = nativeTag.flatMap { CGImageMetadataTagCopyPrefix($0) as String? } ?? nativePrefix
    let orientationTag = tiffOrientationTag(originalTags)
    let tiffPrefix = orientationTag.flatMap { CGImageMetadataTagCopyPrefix($0) as String? } ?? "tiff"
    let orientationPath = "\(tiffPrefix):Orientation" as CFString
    if let orientation = sensor?.orientation, orientation != previous?.orientation {
      guard CGImageMetadataSetValueWithPath(metadata, nil, orientationPath, String(orientation.rawValue) as CFString) else {
        throw CraftError.invalid("Could not write the TIFF orientation in Camera Raw XMP.")
      }
    } else if let sensor, sensor.orientation == nil, previous?.orientation != nil, orientationTag != nil {
      guard CGImageMetadataRemoveTagWithPath(metadata, nil, orientationPath) else {
        throw CraftError.invalid("Could not reset the TIFF orientation in Camera Raw XMP.")
      }
    }
    let priorAutomaticCrop = decodeAutomaticCrop(originalTags)
    let cameraTag = originalTags.first { CGImageMetadataTagCopyNamespace($0) as String? == namespace }
    let prefix = cameraTag.flatMap { CGImageMetadataTagCopyPrefix($0) as String? } ?? Self.prefix
    func field(_ name: String) -> String? {
      CGImageMetadataCopyStringValueWithPath(metadata, nil, "\(prefix):\(name)" as CFString) as String?
    }
    let automaticCrop: AutomaticGeometryCrop?
    if let sensor, sensor.crop == nil, let geometry = sensor.geometry, geometry.constrainCrop {
      if let (width, height) = sourceDimensions {
        let crop = try RawGeometryRenderer.portableCrop(for: geometry, width: width, height: height)
        automaticCrop = AutomaticGeometryCrop(bounds: crop, geometry: geometry)
      } else if let priorAutomaticCrop, priorAutomaticCrop.geometry == geometry,
        field("HasCrop")?.lowercased() == "true", field("CropAngle").flatMap(Float.init) == 0 {
        let fields = ["CropLeft", "CropTop", "CropRight", "CropBottom"].compactMap { field($0).flatMap(Float.init) }
        let bounds = priorAutomaticCrop.bounds
        automaticCrop = fields == [bounds.left, bounds.top, bounds.right, bounds.bottom] ? priorAutomaticCrop : nil
      } else { automaticCrop = nil }
    } else { automaticCrop = nil }
    guard CGImageMetadataRegisterNamespaceForPrefix(metadata, namespace as CFString, prefix as CFString, nil) else {
      throw CraftError.invalid("Could not register the Camera Raw XMP namespace.")
    }
    func set(_ name: String, _ value: CFTypeRef, type: CGImageMetadataType = .string) throws {
      guard let tag = CGImageMetadataTagCreate(namespace as CFString, prefix as CFString, name as CFString, type, value),
        CGImageMetadataSetTagWithPath(metadata, nil, "\(prefix):\(name)" as CFString, tag) else {
        throw CraftError.invalid("Could not write Camera Raw XMP field \(name).")
      }
    }
    func setNative<Value: Encodable>(_ name: String, _ value: Value) throws {
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.sortedKeys]
      let encoded = try encoder.encode(value).base64EncodedString()
      guard CGImageMetadataRegisterNamespaceForPrefix(metadata, nativeNamespace as CFString, nativeAlias as CFString, nil),
        CGImageMetadataSetValueWithPath(metadata, nil, "\(nativeAlias):\(name)" as CFString, encoded as CFString) else {
        throw CraftError.invalid("Could not retain Photato’s native RAW settings in the XMP packet.")
      }
    }
    func number(_ value: Float) -> String {
      let text = String(value)
      return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }
    func setNumber(_ name: String, _ value: Float, previous: Float? = nil) throws {
      guard value != previous else { return }
      try set(name, number(value) as CFString)
    }
    if previous == nil { try set("ProcessVersion", "15.4" as CFString) }
    try set("HasSettings", "True" as CFString)
    if previous == nil || sensor?.temperature != previous?.temperature || sensor?.tint != previous?.tint {
      let whiteBalance = if let sensor { sensor.temperature != nil || sensor.tint != nil }
        else { settings.temperature != 0 || settings.tint != 0 }
      try set("WhiteBalance", (whiteBalance ? "Custom" : "As Shot") as CFString)
      if let temperature = sensor?.temperature { try setNumber("Temperature", temperature) }
      else if sensor != nil { CGImageMetadataRemoveTagWithPath(metadata, nil, "\(prefix):Temperature" as CFString) }
      if let tint = sensor?.tint { try setNumber("Tint", tint) }
      else if sensor != nil { CGImageMetadataRemoveTagWithPath(metadata, nil, "\(prefix):Tint" as CFString) }
    }
    if let sensor {
      let originalGeometry = previous?.geometry ?? original.flatMap { try? read($0, into: RawDevelopment()).geometry }
      let geometry = sensor.geometry ?? .init()
      let guidesChanged = geometry.guided != originalGeometry?.guided
      let automaticChanged = geometry.upright != originalGeometry?.upright
      if sensor.geometry != originalGeometry || automaticCrop != nil {
        for control in RawGeometrySettings.controls {
          try setNumber(control.xmp, geometry[keyPath: control.key], previous: originalGeometry?[keyPath: control.key])
        }
        try setNumber("CropConstrainToWarp", geometry.constrainCrop ? 1 : 0)
        try setNumber("CropConstrainToUnitSquare", geometry.constrainCrop ? 1 : 0)
      }
      if guidesChanged {
        for name in guideFields + [guideTransformField, guideCountField, "UprightGuidedDependentDigest"] {
          CGImageMetadataRemoveTagWithPath(metadata, nil, "\(prefix):\(name)" as CFString)
        }
        if let guided = geometry.guided {
          try setNumber("PerspectiveUpright", 5)
          try setNumber(guideCountField, Float(guided.guides.count))
          for (field, guide) in zip(guideFields, guided.guides) {
            let values = [guide.start.x, guide.start.y, guide.end.x, guide.end.y]
            let sequence = values.map { String($0) }.joined(separator: ",")
            try set(field, sequence as CFString)
          }
          if let projection = guided.projection {
            let matrix = projection.values.map { String($0) }.joined(separator: ",")
            try set(guideTransformField, matrix as CFString)
            try setNumber("UprightTransformCount", 6)
          }
        } else if geometry.upright == nil { try setNumber("PerspectiveUpright", 0) }
      }
      if automaticChanged {
        CGImageMetadataRemoveTagWithPath(metadata, nil, "\(prefix):UprightDependentDigest" as CFString)
        if let upright = geometry.upright {
          let index = upright.mode.xmpIndex
          try setNumber("PerspectiveUpright", Float(index))
          let field = "UprightTransform_\(index)"
          if let projection = upright.projection {
            try set(field, projection.values.map { String($0) }.joined(separator: ",") as CFString)
            try setNumber("UprightTransformCount", 6)
          } else {
            CGImageMetadataRemoveTagWithPath(metadata, nil, "\(prefix):\(field)" as CFString)
          }
        } else if geometry.guided == nil { try setNumber("PerspectiveUpright", 0) }
      }
      if geometry.guided?.projection != nil || geometry.upright?.projection != nil {
        for (name, fallback) in guidedProjectionContext {
          let path = "\(prefix):\(name)" as CFString
          if guidesChanged || automaticChanged || CGImageMetadataCopyStringValueWithPath(metadata, nil, path) == nil {
            try set(name, fallback as CFString)
          }
        }
      }
    }
    if let crop = sensor?.crop ?? automaticCrop?.bounds, automaticCrop != nil || crop != previous?.crop {
      try set("HasCrop", "True" as CFString)
      try setNumber("CropLeft", crop.left)
      try setNumber("CropTop", crop.top)
      try setNumber("CropRight", crop.right)
      try setNumber("CropBottom", crop.bottom)
      // Adobe saves the angle of the frame, opposite to the preview rotation.
      try setNumber("CropAngle", -crop.angleDegrees)
    } else if let sensor, sensor.crop == nil {
      let previousCrop = previous?.crop ?? original.flatMap { try? read($0, into: RawDevelopment()).crop }
      if previousCrop != nil || priorAutomaticCrop != nil { try set("HasCrop", "False" as CFString) }
    }
    if let sensor {
      if let aspect = sensor.crop?.aspectRatio {
        try setNumber("CropWidth", aspect.width)
        try setNumber("CropHeight", aspect.height)
        try setNumber("CropUnit", 3)
      } else if field("CropUnit") == "3" {
        for name in ["CropWidth", "CropHeight", "CropUnit"] where field(name) != nil {
          guard CGImageMetadataRemoveTagWithPath(metadata, nil, "\(prefix):\(name)" as CFString) else {
            throw CraftError.invalid("Could not clear the saved Camera Raw crop aspect ratio.")
          }
        }
      }
      if sensor.crop != nil { try setNumber("CropConstrainToUnitSquare", 1) }
    }
    if let automaticCrop { try setNative(automaticCropField, automaticCrop) }
    else if sensor != nil, priorAutomaticCrop != nil {
      CGImageMetadataRemoveTagWithPath(metadata, nil, "\(nativeAlias):\(automaticCropField)" as CFString)
    }
    let previousAdjustments = previous?.adjustments
    for (field, control) in scalars {
      if sensor != nil && (control == "temperature" || control == "tint") { continue }
      try setNumber(field, settings[control], previous: previousAdjustments?[control])
    }
    for (index, field) in splits.enumerated() {
      try setNumber(field, settings.curveSplits[index], previous: previousAdjustments?.curveSplits[index])
    }
    for (field, values) in mixer {
      for (index, color) in colors.enumerated() {
        try setNumber(field + color, settings[keyPath: values][index],
          previous: previousAdjustments?[keyPath: values][index])
      }
    }
    for (wheel, hue, saturation, luminance) in grading {
      let values = settings[keyPath: wheel]
      let old = previousAdjustments?[keyPath: wheel]
      try setNumber(hue, values.hue, previous: old?.hue)
      try setNumber(saturation, values.sat, previous: old?.sat)
      try setNumber(luminance, values.lum, previous: old?.lum)
    }
    func curvePoints(_ points: [[Float]]) -> [[Float]] {
      points.isEmpty ? identityCurve : points
    }
    var changedCurve = false
    for (field, curve) in curves {
      let points = curvePoints(settings[keyPath: curve])
      if let previousAdjustments, points == curvePoints(previousAdjustments[keyPath: curve]) { continue }
      changedCurve = true
      let values = points.map { "\(number($0[0])), \(number($0[1]))" }
      try set(field, values as CFArray, type: .arrayOrdered)
    }
    if changedCurve {
      let usesCustomCurve = curves.contains { curvePoints(settings[keyPath: $0.1]) != identityCurve }
      try set("ToneCurveName2012", (usesCustomCurve ? "Custom" : "Linear") as CFString)
    }
    if settings.vignetteStyle != previousAdjustments?.vignetteStyle,
      let index = vignetteStyles.firstIndex(of: settings.vignetteStyle) {
      try setNumber("PostCropVignetteStyle", Float(index + 1))
    }
    let localMasks = sensor == nil ? settings.renderedMasks : sensor?.localMasks
    var portableMasks: [RawLocalMask] = []
    if sensor != nil || localMasks != nil {
      var nativeMasks: [NativeMask] = []
      var fallbackMasks: [NativeMask] = []
      for (position, mask) in (localMasks ?? []).enumerated() {
        if RawLinearMaskXMP.canWrite(mask, includingDetectorRecipes: portableDetectorRecipes) {
          portableMasks.append(mask)
        } else if portableDetectorRecipes {
          throw CraftError.unsupported("The mask “\(mask.name)” requires Photato settings.")
        } else if mask.hasPeopleFallback {
          fallbackMasks.append(NativeMask(position: position, group: mask))
        } else {
          nativeMasks.append(NativeMask(position: position, group: mask))
        }
      }
      if localMasks?.contains(where: { $0.emptyGroup != true }) == true,
        field(RawLinearMaskXMP.deleteField) == "1" {
        try set(RawLinearMaskXMP.deleteField, "0" as CFString)
        try set(RawLinearMaskXMP.mergeField, "1" as CFString)
      }
      if portableDetectorRecipes, !portableMasks.isEmpty {
        try set(RawLinearMaskXMP.mergeField, "1" as CFString)
        try set(RawLinearMaskXMP.deleteField, "0" as CFString)
      }
      // Earlier Photato versions must not apply an unavailable component as an inverted full-frame mask.
      for (field, masks) in [(nativeMaskField, nativeMasks), (nativePeopleFallbackField, fallbackMasks)] {
        if !masks.isEmpty { try setNative(field, masks) }
        else { CGImageMetadataRemoveTagWithPath(metadata, nil, "\(nativeAlias):\(field)" as CFString) }
      }
    }
    if includeNativeDevelopment, let sensor {
      // Keep the portable controls in Adobe's namespace even though this
      // supplemental record also uses the native settings representation.
      var supplemental = sensor
      supplemental.localMasks = nil
      try setNative(nativeField, supplemental)
    }
    guard let data = CGImageMetadataCreateXMPData(metadata, nil) as Data? else {
      throw CraftError.invalid("Could not write the Camera Raw XMP settings.")
    }
    guard data.count <= maximumBytes else {
      if settings.lensBlur != nil {
        throw CraftError.unsupported("The retained lens depth is too large for a RAW sidecar. Save an editable Photato document.")
      }
      throw CraftError.invalid("Could not write the Camera Raw XMP settings.")
    }
    if localMasks != nil || (sensor != nil && (previous?.localMasks != nil || field(RawLinearMaskXMP.field) != nil
      || tags(in: metadata).contains(where: { CGImageMetadataTagCopyName($0) as String? == RawLinearMaskXMP.field }))) {
      let clearsMasks = localMasks?.allSatisfy { $0.emptyGroup == true } ?? true
      return try RawLinearMaskXMP.write(portableMasks, into: data, clearsMasksWhenEmpty: clearsMasks,
        includingDetectorRecipes: portableDetectorRecipes)
    }
    return data
  }

  private struct ISOSettings {
    typealias Point = (speed: Double, value: Float)
    let speeds: [Double]
    let fields: [String: [Point]]

    func values(at iso: Double) -> [String: Float] {
      guard iso.isFinite, iso > 0 else { return [:] }
      return fields.compactMapValues { points in
        guard let first = points.first, let last = points.last else { return nil }
        if iso <= first.speed { return first.value }
        if iso >= last.speed { return last.value }
        guard let upper = points.firstIndex(where: { $0.speed >= iso }), upper > 0 else { return nil }
        let low = points[upper - 1], high = points[upper]
        if iso == high.speed { return high.value }
        let fraction = log2(iso / low.speed) / log2(high.speed / low.speed)
        return Float(Double(low.value) + fraction * (Double(high.value) - Double(low.value)))
      }
    }
  }

  private static func decodeAutomaticCrop(_ tags: [CGImageMetadataTag]) -> AutomaticGeometryCrop? {
    let tag = tags.first {
      CGImageMetadataTagCopyNamespace($0) as String? == nativeNamespace
        && CGImageMetadataTagCopyName($0) as String? == automaticCropField
    }
    guard let tag, let value = CGImageMetadataTagCopyValue(tag) as? String,
      value.utf8.count <= 4096, let data = Data(base64Encoded: value) else { return nil }
    return try? JSONDecoder().decode(AutomaticGeometryCrop.self, from: data)
  }

  private struct Packet {
    let fields: [String: CGImageMetadataTag]
    let nativeDevelopment: RawDevelopment?
    let automaticCrop: AutomaticGeometryCrop?
    let orientation: RawOrientation?
    let linearMasks: [RawLinearMask]?
    let detectorRecipeGroups: Set<UUID>
    var adaptiveValues: [String: Float] = [:]

    init(_ data: Data, readingPreset: Bool = false, includingDetectorRecipes: Bool = false) throws {
      guard !data.isEmpty, data.count <= maximumBytes,
        let metadata = CGImageMetadataCreateFromXMPData(data as CFData),
        let tags = CGImageMetadataCopyTags(metadata) as? [CGImageMetadataTag] else {
        throw CraftError.invalid("Choose a valid Camera Raw XMP settings file under 256 KiB.")
      }
      var fields: [String: CGImageMetadataTag] = [:]
      for tag in tags where CGImageMetadataTagCopyNamespace(tag) as String? == namespace {
        guard let name = CGImageMetadataTagCopyName(tag) as String? else { continue }
        fields[name] = tag
      }
      let orientation = tiffOrientationTag(tags).flatMap { CGImageMetadataTagCopyValue($0) as? String }
        .flatMap(Int.init).flatMap(RawOrientation.init(rawValue:))
      // ImageIO synthesizes ordinary TIFF tags for unedited camera files.
      // An orientation tag alone does not identify a saved Camera Raw recipe.
      guard !supportedFields.isDisjoint(with: fields.keys) || (readingPreset && fields["ISODependent"] != nil) else {
        throw CraftError.invalid("The XMP file has no supported Camera Raw adjustments.")
      }
      self.fields = fields
      self.orientation = orientation
      var masks = fields[RawLinearMaskXMP.field] == nil ? nil
        : try RawLinearMaskXMP.read(data, includingDetectorRecipes: includingDetectorRecipes)
      var detectorGroups = Set((masks ?? []).filter { $0.orderedComponents.contains { $0.automatic != nil } }.map(\.id))
      var stored: [NativeMask] = []
      var foundNativeMasks = false
      for field in [nativeMaskField, nativePeopleFallbackField] {
        guard let tag = tags.first(where: {
          CGImageMetadataTagCopyNamespace($0) as String? == nativeNamespace
            && CGImageMetadataTagCopyName($0) as String? == field
        }), let text = CGImageMetadataTagCopyValue(tag) as? String,
          let bytes = Data(base64Encoded: text) else { continue }
        stored += try JSONDecoder().decode([NativeMask].self, from: bytes)
        foundNativeMasks = true
      }
      if foundNativeMasks {
        guard stored.count <= RawLocalMask.maximumCount,
          stored.allSatisfy({ (0..<RawLocalMask.maximumCount).contains($0.position) }) else {
          throw CraftError.invalid("The XMP file contains an invalid native mask list.")
        }
        let savedDetectorIDs = detectorGroups.intersection(stored.map { $0.group.id })
        detectorGroups.subtract(savedDetectorIDs)
        var combined = (masks ?? []).filter { !savedDetectorIDs.contains($0.id) }
        let portableIDs = Set(combined.map(\.id))
        for mask in stored.sorted(by: { $0.position < $1.position }) where !portableIDs.contains(mask.group.id) {
          combined.insert(mask.group, at: min(mask.position, combined.count))
        }
        masks = combined
      }
      let deleteMaskFlag = fields[RawLinearMaskXMP.deleteField].flatMap { CGImageMetadataTagCopyValue($0) as? String }
      if masks == nil, deleteMaskFlag == "1" { masks = [] }
      linearMasks = masks
      detectorRecipeGroups = detectorGroups
      automaticCrop = decodeAutomaticCrop(tags)
      let native = tags.first { tag in
        CGImageMetadataTagCopyNamespace(tag) as String? == nativeNamespace
          && CGImageMetadataTagCopyName(tag) as String? == nativeField
      }
      let value = native.flatMap { CGImageMetadataTagCopyValue($0) as? String }
      nativeDevelopment = value.flatMap { text in
        guard text.utf8.count <= 43_692, let data = Data(base64Encoded: text) else { return nil }
        return try? RawDevelopment.decodeJSON(data)
      }
    }

    func string(_ name: String) -> String? {
      fields[name].flatMap { CGImageMetadataTagCopyValue($0) as? String }
    }

    func float(_ name: String) throws -> Float? {
      if let value = adaptiveValues[name] { return value }
      guard let field = fields[name] else { return nil }
      return try number(field, named: name)
    }

    private func number(_ tag: CGImageMetadataTag, named name: String) throws -> Float {
      guard let text = CGImageMetadataTagCopyValue(tag) as? String,
        let value = Float(text.trimmingCharacters(in: .whitespacesAndNewlines)), value.isFinite else {
        throw CraftError.invalid("Invalid Camera Raw XMP field \(name).")
      }
      return value
    }

    func isoSeries() throws -> ISOSettings {
      guard let sequence = fields["ISODependent"] else { return .init(speeds: [], fields: [:]) }
      guard let entries = CGImageMetadataTagCopyValue(sequence) as? [CGImageMetadataTag],
        (2...128).contains(entries.count) else {
        throw CraftError.invalid("An ISO-adaptive preset needs 2–128 ISO points.")
      }
      // Adobe writes one resource per ISO. Curves and categorical values do
      // not use the numeric interpolator; their top-level values still apply.
      let numericFields = supportedFields.subtracting(curves.map(\.0)).subtracting(["WhiteBalance", "PostCropVignetteStyle",
        "CropConstrainToWarp", RawLinearMaskXMP.field, RawLinearMaskXMP.deleteField]).subtracting(uprightFields)
      var speeds = Set<Double>()
      var series: [String: [ISOSettings.Point]] = [:]
      for entry in entries {
        let row = (CGImageMetadataTagCopyValue(entry) as? [String: CGImageMetadataTag])?.values
        let tags = row?.filter { CGImageMetadataTagCopyNamespace($0) as String? == namespace } ?? []
        guard let isoTag = tags.first(where: { CGImageMetadataTagCopyName($0) as String? == "ISO" }) else {
          throw CraftError.invalid("Each Camera Raw preset point needs an ISO value.")
        }
        let iso = Double(try number(isoTag, named: "ISO"))
        guard iso > 0, speeds.insert(iso).inserted else {
          throw CraftError.invalid("Camera Raw ISO values must be positive and unique.")
        }
        for tag in tags {
          guard let name = CGImageMetadataTagCopyName(tag) as String?, numericFields.contains(name) else { continue }
          series[name, default: []].append((iso, try number(tag, named: name)))
        }
      }
      guard !series.isEmpty || !supportedFields.isDisjoint(with: fields.keys) else {
        throw CraftError.invalid("The ISO-adaptive preset has no supported Camera Raw adjustments.")
      }
      return .init(speeds: speeds.sorted(), fields: series.mapValues { $0.sorted { $0.speed < $1.speed } })
    }

    func points(_ name: String) throws -> [[Float]]? {
      guard let tag = fields[name] else { return nil }
      guard let values = CGImageMetadataTagCopyValue(tag) as? [CGImageMetadataTag], (2...16).contains(values.count) else {
        throw CraftError.invalid("Camera Raw XMP curves require 2–16 points.")
      }
      return try values.map { value in
        guard let pair = CGImageMetadataTagCopyValue(value) as? String else {
          throw CraftError.invalid("Invalid Camera Raw XMP curve point.")
        }
        let coordinates = pair.split(separator: ",", omittingEmptySubsequences: false)
        let point = coordinates.compactMap { Float($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        guard coordinates.count == 2, point.count == 2 else {
          throw CraftError.invalid("Invalid Camera Raw XMP curve point.")
        }
        return point
      }
    }
  }
}
