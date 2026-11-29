import Foundation
import CoreImage
import ImageIO
import UniformTypeIdentifiers
import PhotoCraftCore

/// Storage policy for adjustments attached to original Digital Negative files.
public enum RawDNGSettingsStorage: String, CaseIterable, Codable, Sendable {
  case embedXMP
  case sidecarXMP
  case ignoreSidecarXMP
}

/// Native Apple sensor decoder. Never substitutes CGImageSource previews for RAW output.
/// Settings for the developed document. Camera Raw's source XMP contains the
/// development settings only. Output dimensions and PPI describe the new file.
package struct RawWorkflowOutput: Codable, Equatable, Sendable {
  package enum Profile: String, CaseIterable, Codable, Sendable {
    case sRGB, displayP3, adobeRGB, proPhotoRGB, rec2020

    package var title: String {
      switch self {
      case .sRGB: "sRGB IEC61966-2.1"
      case .displayP3: "Display P3"
      case .adobeRGB: "Adobe RGB (1998)"
      case .proPhotoRGB: "ProPhoto RGB"
      case .rec2020: "Rec. 2020"
      }
    }

    package func icc() throws -> Data {
      let name: CFString
      switch self {
      case .sRGB: name = CGColorSpace.sRGB
      case .displayP3: name = CGColorSpace.displayP3
      case .adobeRGB: name = CGColorSpace.adobeRGB1998
      case .proPhotoRGB: name = CGColorSpace.rommrgb
      case .rec2020: name = CGColorSpace.itur_2020
      }
      guard let profile = CGColorSpace(name: name)?.copyICCData() as Data? else {
        throw CraftError.unsupported("The selected Camera Raw output profile is unavailable.")
      }
      return profile
    }
  }

  package struct Resize: Codable, Equatable, Sendable {
    package enum Mode: String, CaseIterable, Codable, Sendable {
      case widthHeight, dimensions, longSide, shortSide, megapixels, percentage

      package var title: String {
        switch self {
        case .widthHeight: "Width & Height"
        case .dimensions: "Dimensions"
        case .longSide: "Long Side"
        case .shortSide: "Short Side"
        case .megapixels: "Megapixels"
        case .percentage: "Percentage"
        }
      }

      package var usesSecondValue: Bool { self == .widthHeight || self == .dimensions }
    }

    package var mode: Mode
    package var value: Double
    package var secondValue: Double?
    package var dontEnlarge: Bool

    package init(mode: Mode, value: Double, secondValue: Double? = nil, dontEnlarge: Bool = false) {
      self.mode = mode
      self.value = value
      self.secondValue = secondValue
      self.dontEnlarge = dontEnlarge
    }

    package func validate() throws {
      guard value.isFinite, value > 0, mode.usesSecondValue == (secondValue != nil) else {
        throw CraftError.invalid("Choose valid Camera Raw output dimensions.")
      }
      switch mode {
      case .widthHeight, .dimensions, .longSide, .shortSide:
        for side in [value, secondValue].compactMap({ $0 }) {
          guard side.isFinite, side == side.rounded(), (1...Double(Surface.maxDimension)).contains(side) else {
            throw CraftError.invalid("Enter whole pixel dimensions from 1 to 300,000.")
          }
        }
      case .megapixels, .percentage:
        break
      }
    }

    package func dimensions(width: Int, height: Int) throws -> (width: Int, height: Int) {
      try validate()
      guard (1...Surface.maxDimension).contains(width), (1...Surface.maxDimension).contains(height) else {
        throw CraftError.invalid("Invalid Camera Raw input dimensions.")
      }
      if let secondValue {
        let first = Int(value), second = Int(secondValue)
        let horizontal: Int, vertical: Int
        if mode == .widthHeight {
          (horizontal, vertical) = (first, second)
        } else {
          let long = max(first, second), short = min(first, second)
          (horizontal, vertical) = width >= height ? (long, short) : (short, long)
        }
        return try FitImageOptions(width: horizontal, height: vertical, dontEnlarge: dontEnlarge)
          .dimensions(sourceWidth: width, sourceHeight: height)
      }
      let factor: Double
      switch mode {
      case .longSide: factor = value / Double(max(width, height))
      case .shortSide: factor = value / Double(min(width, height))
      case .megapixels: factor = (value / (Double(width * height) / 1_000_000)).squareRoot()
      case .percentage: factor = value / 100
      case .widthHeight, .dimensions:
        throw CraftError.invalid("Enter both Camera Raw bounds.")
      }
      let scale = dontEnlarge ? min(1, factor) : factor
      let w = max(1, (Double(width) * scale).rounded())
      let h = max(1, (Double(height) * scale).rounded())
      guard w.isFinite, h.isFinite, w <= Double(Surface.maxDimension), h <= Double(Surface.maxDimension) else {
        throw CraftError.invalid("The Camera Raw result exceeds 300,000 pixels per side.")
      }
      return (Int(w), Int(h))
    }
  }

  package var profile: Profile?
  package var depth: PixelDepth?
  package var pixelsPerInch: Double?
  package var resize: Resize?

  package init(profile: Profile? = nil, depth: PixelDepth? = nil, pixelsPerInch: Double? = nil, resize: Resize? = nil) {
    self.profile = profile
    self.depth = depth
    self.pixelsPerInch = pixelsPerInch
    self.resize = resize
  }

  package func validate() throws {
    if let depth, depth != .u8 && depth != .u16 {
      throw CraftError.invalid("Choose 8 or 16 bits per channel for Camera Raw output.")
    }
    if let pixelsPerInch, !pixelsPerInch.isFinite || !(1...100_000).contains(pixelsPerInch) {
      throw CraftError.invalid("Enter a resolution from 1 to 100,000 pixels per inch.")
    }
    try resize?.validate()
  }

  /// Convert the one developed RAW cache before deciding how it will be opened.
  /// The source bytes, XMP settings and source-space dimensions stay attached.
  package func prepare(in source: CraftDocument) throws -> CraftDocument {
    try validate()
    guard profile != nil || depth != nil || pixelsPerInch != nil else { return source }
    guard source.colorMode == .rgb, source.modeDescriptor == nil, source.layers.count == 1,
      source.layers[0].smartObject?.rawDevelopment != nil,
      case .raster(let rgb) = source.layers[0].content else {
      throw CraftError.invalid("Camera Raw output settings require one developed RGB source.")
    }
    var result = source
    result.depth = depth ?? source.depth
    result.resolution = pixelsPerInch ?? source.resolution
    if let profile {
      result.workingICC = try ColorManagement.importedProfile(profile.icc(), depth: result.depth)
      result.profileIsUntagged = nil
    } else if result.depth != source.depth {
      result.workingICC = try ColorManagement.importedProfile(source.workingICC, depth: result.depth)
    }
    if let pixelsPerInch { result.layers[0].smartObject?.resolution = pixelsPerInch }
    if result.depth != source.depth || result.workingICC != source.workingICC {
      result.layers[0].content = .raster(try ColorManagement.converted(rgb, from: source, to: result))
    }
    try result.validate()
    return result
  }
}

package enum RawOpenMode: String, CaseIterable, Sendable {
  case image, object, copy

  package var savesSourceSettings: Bool { self != .copy }

  /// The initial RAW import is a single, full-canvas rendered source. Retain
  /// the document's color coordinates and metadata when making a pixel layer.
  package func output(from preview: CraftDocument, workflow: RawWorkflowOutput = .init()) throws -> CraftDocument {
    let developed = try workflow.prepare(in: preview)
    let size = try workflow.resize?.dimensions(width: developed.width, height: developed.height)
    var output = try layerOutput(from: developed)
    if let size, size.width != output.width || size.height != output.height {
      let resolution = output.resolution
      try Command.imageSize(size.width, size.height, output.pixelsPerInch, .bicubic).apply(to: &output)
      output.resolution = resolution
    }
    return output
  }

  private func layerOutput(from developed: CraftDocument) throws -> CraftDocument {
    guard developed.colorMode == .rgb, developed.layers.count == 1, let layer = developed.layers.first,
      layer.smartObject?.rawDevelopment != nil, case .raster(let raster) = layer.content,
      layer.visible, layer.opacity == 1, layer.blendMode == .normal,
      layer.mask == nil, layer.vectorMask == nil, layer.smartFilters == nil,
      layer.style == nil, layer.warp == nil, layer.sourceProjection == nil else {
      throw CraftError.invalid("Choose a single full-canvas Camera Raw source to open.")
    }
    guard self != .object else { return developed }
    let bounds = IntRect(x: 0, y: 0, width: developed.width, height: developed.height)
    let aligned = (layer.coordinateTransform == .identity && raster.width == bounds.width && raster.height == bounds.height)
      ? raster
      : try RasterGeometry.render(raster, transform: layer.coordinateTransform, bounds: bounds, method: .bilinear)
    var output = developed
    var background = Layer(name: "Background", content: .raster(try BackgroundLayer.opaque(aligned, over: .white)))
    background.id = layer.id
    background.background = true
    background.sourceTags = ["lyid": Data(repeating: 0, count: 4)]
    output.layers = [background]
    try output.validate()
    return output
  }
}

public enum RawSourceIO {
  public static let maximumPixels = 512_000_000
  public static let maximumDimension = 65_000
  public static let mediaTypes = ["image/x-camera-raw","image/x-adobe-dng"]
  public static let contentType = UTType("public.camera-raw-image")!
  public struct Info: Codable, Equatable, Sendable {
    public let type: String, model: String
    public let sourceOrientation: RawOrientation?
    public let nativeWidth: Int, nativeHeight: Int
    public let decoderVersion: String
    public let supportedDecoders: [String]
    public let temperature: Float, tint: Float
    public let iso: Double?
    public let lensCorrectionSupported: Bool, highlightRecoverySupported: Bool
    public let lensCorrectionEnabled: Bool, highlightRecoveryEnabled: Bool
  }
  fileprivate struct SensorKey: Equatable, Sendable {
    let data: Data
    let depth: PixelDepth
    let decoderVersion: String?
    let usesSensorOrientation: Bool
    let values: [UInt32?]
    let lensCorrection: Bool?
    let highlightRecovery: Bool?

    init(data: Data, depth: PixelDepth, settings: RawDevelopment) {
      self.data = data
      self.depth = depth
      decoderVersion = settings.decoderVersion
      usesSensorOrientation = settings.orientation != nil
      values = [settings.temperature?.bitPattern, settings.tint?.bitPattern,
        settings.exposure.bitPattern, settings.boost.bitPattern, settings.shadowBoost.bitPattern,
        settings.extendedRange.bitPattern]
      lensCorrection = settings.lensCorrection
      highlightRecovery = settings.highlightRecovery
    }
  }

  fileprivate final class LuminanceRaster: Sendable {
    let key: SensorKey
    let pixels: CameraRawScalarPlane

    init(key: SensorKey, pixels: CameraRawScalarPlane) {
      self.key = key
      self.pixels = pixels
    }
  }

  fileprivate final class ColorRangeRaster: Sendable {
    let key: SensorKey
    let pixels: RawColorSamplePlane

    init(key: SensorKey, pixels: RawColorSamplePlane) {
      self.key = key
      self.pixels = pixels
    }
  }

  /// Immutable samples before the RGB adjustments and document profile conversion.
  package final class SensorRaster: Sendable {
    fileprivate let key: SensorKey
    fileprivate let pixels: Surface
    fileprivate let luminanceCache: LuminanceRaster?
    package var luminance: CameraRawScalarPlane? { luminanceCache?.pixels }
    fileprivate let colorRangeCache: ColorRangeRaster?
    package var colorRangeSamples: RawColorSamplePlane? { colorRangeCache?.pixels }
    package let info: Info
    package var width: Int { pixels.width }
    package var height: Int { pixels.height }

    fileprivate init(key: SensorKey, pixels: Surface, info: Info, luminance: LuminanceRaster? = nil,
      colorRange: ColorRangeRaster? = nil) {
      self.key = key
      self.pixels = pixels
      self.info = info
      self.luminanceCache = luminance
      self.colorRangeCache = colorRange
    }
  }

  package static func estimateLensDepth(in sensor: SensorRaster, using model: URL) throws -> CameraRawDepthMap {
    try CameraRawDepthIO.estimate(sensor.pixels, using: model)
  }

  package static func synchronizingLensBlur(_ controls: CameraRawLensBlurTransfer?, into target: RawDevelopment,
    data: Data, depth: PixelDepth, model: URL?,
    detector: any ForegroundDetecting = VisionForegroundDetector()) async throws -> RawDevelopment {
    var result = target
    guard let controls else {
      result.adjustments.lensBlur = nil
      return result
    }
    var decoded: SensorRaster?
    func recipientSensor() throws -> SensorRaster {
      if let decoded { return decoded }
      try Task.checkCancellation()
      let workingDepth: PixelDepth = depth == .u8 ? .u16 : depth
      let sensor = try readSensor(SensorKey(data: data, depth: workingDepth, settings: target), settings: target)
      decoded = sensor
      return sensor
    }
    var lens = try controls.applying(to: target.adjustments.lensBlur) {
      try Task.checkCancellation()
      if let embedded = try? CameraRawDepthIO.embedded(in: data),
         let info = try? inspect(data, decoderVersion: target.decoderVersion),
         embedded.width == info.nativeWidth, embedded.height == info.nativeHeight,
         (info.sourceOrientation ?? .up) == .up {
        return embedded.map
      }
      guard let model else {
        throw CraftError.invalid("This photo needs its own depth map. Import device depth or configure local depth estimation.")
      }
      return try estimateLensDepth(in: recipientSensor(), using: model)
    }
    if controls.focusOnSubject == true {
      lens = try await lensSubjectFocus(lens, sensor: recipientSensor(), settings: target, detector: detector)
    }
    result.adjustments.lensBlur = lens
    return result
  }

  package enum MaskDetectionSource: Sendable {
    case sensor(SensorRaster, orientation: RawOrientation?)
    case rendered(Surface)

    fileprivate var frame: (pixels: Surface, orientation: RawOrientation?) {
      switch self {
      case .sensor(let sensor, let orientation): (sensor.pixels, orientation)
      case .rendered(let pixels): (pixels, nil)
      }
    }
  }

  package static func automaticMask(_ region: RawAutomaticMask.Region, in sensor: SensorRaster,
    orientation: RawOrientation?, objectGuide: RawObjectMaskGuide? = nil,
    detector: any ForegroundDetecting = VisionForegroundDetector(),
    objectDetector: any RegionObjectsDetecting = VisionForegroundDetector()) async throws -> RawAutomaticMask {
    try await automaticMask(region, in: .sensor(sensor, orientation: orientation),
      objectGuide: objectGuide, detector: detector, objectDetector: objectDetector)
  }

  package static func automaticMask(_ region: RawAutomaticMask.Region, in source: MaskDetectionSource,
    objectGuide: RawObjectMaskGuide? = nil, detector: any ForegroundDetecting = VisionForegroundDetector(),
    objectDetector: any RegionObjectsDetecting = VisionForegroundDetector()) async throws -> RawAutomaticMask {
    let input = try await AutomaticMaskInput.prepare(source)
    return try await input.coverage(region, guide: objectGuide, detector: detector, objectDetector: objectDetector)
  }

  package static func analyzeLandscape(in sensor: SensorRaster, orientation: RawOrientation?) async throws -> RawLandscapeAnalysis {
    try await analyzeLandscape(in: .sensor(sensor, orientation: orientation))
  }

  package static func analyzeLandscape(in source: MaskDetectionSource) async throws -> RawLandscapeAnalysis {
    let input = try await AutomaticMaskInput.prepare(source)
    return try await RawLandscapeAnalysis.analyze(input.image, presentation: input.presentation)
  }

  package static func lensSubjectFocus(_ lens: CameraRawLensBlurSettings, source: SmartObject,
    depth: PixelDepth, detector: any ForegroundDetecting) async throws -> CameraRawLensBlurSettings {
    guard let settings = source.rawDevelopment else { throw CraftError.invalid("Select a RAW Smart Object.") }
    let workingDepth: PixelDepth = depth == .u8 ? .u16 : depth
    let sensor = try readSensor(SensorKey(data: source.data, depth: workingDepth, settings: settings), settings: settings)
    return try await lensSubjectFocus(lens, sensor: sensor, settings: settings, detector: detector)
  }

  private static func lensSubjectFocus(_ lens: CameraRawLensBlurSettings, sensor: SensorRaster,
    settings: RawDevelopment, detector: any ForegroundDetecting) async throws -> CameraRawLensBlurSettings {
    let layout = try RawGeometryRenderer.layout(width: sensor.width, height: sensor.height,
      geometry: settings.geometry, crop: settings.crop).oriented(settings.orientation)
    return try await lensSubjectFocus(lens, in: .sensor(sensor, orientation: settings.orientation),
      layout: layout, detector: detector)
  }

  package static func lensSubjectFocus(_ lens: CameraRawLensBlurSettings, in source: MaskDetectionSource,
    layout: RawGeometryLayout? = nil, detector: any ForegroundDetecting) async throws -> CameraRawLensBlurSettings {
    let subject = try await automaticMask(.subject, in: source, detector: detector)
    return try lens.focused(on: subject) { point in
      guard let layout else { return true }
      guard let output = try? layout.output(point) else { return false }
      return (0...1).contains(output.x) && (0...1).contains(output.y)
    }
  }

  package static func inspectLandscape(_ source: SmartObject, depth: PixelDepth) async throws -> [RawLandscapeFeature] {
    guard let settings = source.rawDevelopment else { throw CraftError.invalid("Select a RAW Smart Object.") }
    let depth: PixelDepth = depth == .u8 ? .u16 : depth
    let sensor = try readSensor(SensorKey(data: source.data, depth: depth, settings: settings), settings: settings)
    let analysis = try await analyzeLandscape(in: sensor, orientation: settings.orientation)
    return RawLandscapeFeature.ordered(analysis.features)
  }

  package static func landscapeMaskCommand(_ edit: RawLandscapeMaskEdit, in document: CraftDocument,
    layerID: UUID, allInstances: Bool) async throws -> Command {
    guard let source = document.layers.first(where: { $0.id == layerID })?.smartObject,
          let settings = source.rawDevelopment
    else { throw CraftError.invalid("Select a RAW Smart Object.") }
    try edit.validate(in: settings)
    let depth: PixelDepth = document.depth == .u8 ? .u16 : document.depth
    let sensor = try readSensor(SensorKey(data: source.data, depth: depth, settings: settings), settings: settings)
    let analysis = try await analyzeLandscape(in: sensor, orientation: settings.orientation)
    let masks = try await analysis.coverage(for: edit.componentFeatures)
    let result = try edit.applying(masks, to: settings)
    return try developmentCommand(in: document, layerID: layerID, settings: result.settings,
      allInstances: allInstances, reusing: sensor).command
  }

  package static func analyzePeople(in sensor: SensorRaster, orientation: RawOrientation?) async throws -> RawPeopleAnalysis {
    try await analyzePeople(in: .sensor(sensor, orientation: orientation))
  }

  package static func analyzePeople(in source: MaskDetectionSource) async throws -> RawPeopleAnalysis {
    let input = try await AutomaticMaskInput.prepare(source)
    return try await RawPeopleAnalysis.analyze(input.image, presentation: input.presentation)
  }

  package static func inspectPeople(_ source: SmartObject, depth: PixelDepth) async throws -> RawPeopleAnalysis {
    guard let settings = source.rawDevelopment else { throw CraftError.invalid("Select a RAW Smart Object.") }
    let sensor = try readSensor(SensorKey(data: source.data, depth: depth == .u8 ? .u16 : depth, settings: settings),
      settings: settings)
    return try await analyzePeople(in: sensor, orientation: settings.orientation)
  }

  package static func peopleMaskCommand(_ edit: RawPeopleMaskEdit, in document: CraftDocument,
    layerID: UUID, allInstances: Bool) async throws -> Command {
    guard let source = document.layers.first(where: { $0.id == layerID })?.smartObject,
          let settings = source.rawDevelopment else { throw CraftError.invalid("Select a RAW Smart Object.") }
    try edit.validate(in: settings)
    let depth: PixelDepth = document.depth == .u8 ? .u16 : document.depth
    let sensor = try readSensor(SensorKey(data: source.data, depth: depth, settings: settings), settings: settings)
    let analysis = try await analyzePeople(in: sensor, orientation: settings.orientation)
    let result = try await analysis.apply(edit, to: settings)
    return try developmentCommand(in: document, layerID: layerID, settings: result.settings,
      allInstances: allInstances, reusing: sensor).command
  }

  private struct AutomaticMaskInput: Sendable {
    let image: Surface
    let presentation: RawOrientation
    let widthScale: Double

    static func prepare(_ source: MaskDetectionSource) async throws -> Self {
      let frame = source.frame
      let pixels = frame.pixels, presentation = frame.orientation ?? .up
      let worker = Task.detached(priority: .userInitiated) {
        try Task.checkCancellation()
        let overview = try RasterPreviewRequest.overview(width: pixels.width, height: pixels.height,
          maximumSide: RawAutomaticMask.maximumSide)
        let frame = overview.width == pixels.width && overview.height == pixels.height
          ? pixels : try overview.reducing(pixels)
        let scale = presentation.swapsAxes ? Double(pixels.width) / Double(pixels.height) : 1
        return Self(image: try presentation.applying(to: frame), presentation: presentation, widthScale: scale)
      }
      return try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
    }

    func coverage(_ region: RawAutomaticMask.Region, guide: RawObjectMaskGuide? = nil,
      detector: any ForegroundDetecting, objectDetector: any RegionObjectsDetecting = VisionForegroundDetector(),
      preservingUnavailable: Bool = false) async throws -> RawAutomaticMask {
      let found: SelectionMask?
      if let guide {
        let transform = presentation.transform(width: 1, height: 1)
        let oriented = try guide.transformed(transform, widthScale: widthScale)
        found = try await RawObjectMaskSelection.coverage(oriented, in: image, detector: objectDetector,
          allowingEmpty: preservingUnavailable)
      } else if region == .sky {
        if preservingUnavailable { found = try await RawSkyMaskDetector.shared.maskIfDetected(in: image) }
        else { found = try await RawSkyMaskDetector.shared.mask(in: image) }
      } else if region == .landscape || region == .people {
        throw CraftError.invalid("Choose the \(region.title) features to detect.")
      } else if preservingUnavailable, let detector = detector as? any OptionalForegroundDetecting {
        found = try await detector.maskIfPresent(for: image)
      } else {
        found = try await detector.mask(for: image)
      }
      try Task.checkCancellation()
      if let found {
        guard found.width == image.width, found.height == image.height else {
          throw CraftError.invalid("The detector returned coverage at the wrong dimensions.")
        }
        if found.bounds != nil {
          return try RawAutomaticMask(region: region, coverage: found, orientation: presentation.inverse, objectGuide: guide)
        }
      }
      guard preservingUnavailable else { throw CraftError.invalid("The selection did not return coverage for this image.") }
      return try RawAutomaticMask(region: region, coverage: SelectionMask.empty(width: 1, height: 1),
        orientation: presentation.inverse, objectGuide: guide, unavailableCoverage: true)
    }
  }

  package static func automaticMaskCommand(_ edit: RawAutomaticMaskEdit, in document: CraftDocument,
    layerID: UUID, allInstances: Bool, detector: any ForegroundDetecting,
    objectDetector: any RegionObjectsDetecting = VisionForegroundDetector()) async throws -> Command {
    guard let source = document.layers.first(where: { $0.id == layerID })?.smartObject,
      let current = source.rawDevelopment else {
      throw CraftError.invalid("Select a RAW Smart Object.")
    }
    try edit.validate(in: current)
    let sensor = try readSensor(SensorKey(data: source.data, depth: document.depth == .u8 ? .u16 : document.depth, settings: current),
      settings: current)
    let coverage = try await automaticMask(edit.region, in: sensor, orientation: current.orientation,
      objectGuide: edit.objectGuide, detector: detector, objectDetector: objectDetector)
    let result = try edit.applying(coverage, to: current)
    return try developmentCommand(in: document, layerID: layerID, settings: result.settings,
      allInstances: allInstances, reusing: sensor).command
  }

  /// Transfer mask settings in display-relative coordinates and analyze the recipient's sensor only once.
  package static func synchronizingMasks(from donor: RawDevelopment, sourceSize: CGSize?,
    into target: RawDevelopment, data: Data, depth: PixelDepth, mode: RawMaskSyncMode,
    detector: any ForegroundDetecting = VisionForegroundDetector(),
    objectDetector: any RegionObjectsDetecting = VisionForegroundDetector()) async throws -> RawDevelopment {
    try await synchronizingMasks(from: donor, sourceSize: sourceSize, into: target, mode: mode,
      detector: detector, objectDetector: objectDetector, preservingUnavailable: false) {
        let key = SensorKey(data: data, depth: depth == .u8 ? .u16 : depth, settings: target)
        let sensor = try readSensor(key, settings: target)
        return try await AutomaticMaskInput.prepare(.sensor(sensor, orientation: target.orientation))
      }
  }

  /// Map manual components in normalized layer coordinates and re-detect automatic masks on the recipient.
  package static func synchronizingMasks(from donor: RawDevelopment, sourceSize: CGSize?,
    into target: RawDevelopment, rendered pixels: Surface, mode: RawMaskSyncMode,
    detector: any ForegroundDetecting = VisionForegroundDetector(),
    objectDetector: any RegionObjectsDetecting = VisionForegroundDetector()) async throws -> RawDevelopment {
    try await synchronizingMasks(from: donor, sourceSize: sourceSize, into: target, mode: mode,
      detector: detector, objectDetector: objectDetector, preservingUnavailable: true) {
        try await AutomaticMaskInput.prepare(.rendered(pixels))
      }
  }

  /// A matching sync identity updates its current slot. New masks follow those already present.
  static func mergingMaskGroups(_ incoming: [RawLocalMask], into previous: [RawLocalMask]) throws -> [RawLocalMask] {
    let incomingIDs = Set(incoming.map(\.id))
    let previousIDs = Set(previous.map(\.id))
    guard incomingIDs.count == incoming.count, previousIDs.count == previous.count,
      previousIDs.union(incomingIDs).count <= RawLocalMask.maximumCount else {
      throw CraftError.invalid("Choose unique groups within Camera Raw’s mask limit.")
    }
    let updates = Dictionary(uniqueKeysWithValues: incoming.map { ($0.id, $0) })
    return previous.map { updates[$0.id] ?? $0 } + incoming.filter { !previousIDs.contains($0.id) }
  }

  private static func synchronizingMasks(from donor: RawDevelopment, sourceSize: CGSize?,
    into target: RawDevelopment, mode: RawMaskSyncMode, detector: any ForegroundDetecting,
    objectDetector: any RegionObjectsDetecting, preservingUnavailable: Bool,
    prepare: @Sendable () async throws -> AutomaticMaskInput) async throws -> RawDevelopment {
    let masks = donor.localMasks ?? []
    let old = target.localMasks ?? []
    let donorIDs = Set(masks.map(\.id))
    var merged = mode == .merge ? old.filter { !donorIDs.contains($0.id) } : []
    guard donorIDs.count == masks.count, merged.count + masks.count <= RawLocalMask.maximumCount else {
      throw CraftError.invalid("Choose unique groups within Camera Raw’s mask limit.")
    }
    let mapping = (target.orientation ?? .up).inverse.transform(width: 1, height: 1)
      * (donor.orientation ?? .up).transform(width: 1, height: 1)
    let swapsAxes = RawOrientation.forTransform(mapping)?.swapsAxes == true
    let widthScale = swapsAxes ? sourceSize.map { $0.width / $0.height } ?? 1 : 1
    let automatic = masks.flatMap { $0.orderedComponents.compactMap(\.automatic) }
    let input = automatic.isEmpty ? nil : try await prepare()
    let detected: RawAutomaticMask?
    if let input, automatic.contains(where: { $0.region.usesSubjectCoverage }) {
      detected = try await input.coverage(.subject, detector: detector, preservingUnavailable: preservingUnavailable)
    } else { detected = nil }
    let sky: RawAutomaticMask?
    if let input, automatic.contains(where: { $0.region == .sky }) {
      sky = try await input.coverage(.sky, detector: detector, preservingUnavailable: preservingUnavailable)
    } else { sky = nil }
    let landscapeFeatures = Set(automatic.compactMap(\.landscapeFeatures))
    var seenPeople = Set<RawPeopleMaskRecipe>()
    let peopleRecipes = automatic.compactMap(\.peopleRecipe).filter { seenPeople.insert($0).inserted }
    var landscapes: [[RawLandscapeFeature]: RawAutomaticMask] = [:]
    var people: [RawPeopleMaskRecipe: RawAutomaticMask] = [:]
    if let input, !landscapeFeatures.isEmpty || !peopleRecipes.isEmpty {
      let labels = try await RawLandscapeDetector.shared.analyze(input.image)
      if !landscapeFeatures.isEmpty {
        let requests = landscapeFeatures.sorted {
          $0.map(\.rawValue).lexicographicallyPrecedes($1.map(\.rawValue))
        }
        let analysis = try await RawLandscapeAnalysis.analyze(input.image, presentation: input.presentation, labels: labels)
        let coverages = try await analysis.coverage(for: requests, preservingUnavailable: preservingUnavailable)
        landscapes = Dictionary(uniqueKeysWithValues: zip(requests, coverages))
      }
      if !peopleRecipes.isEmpty {
        let analysis = try await RawPeopleAnalysis.analyze(input.image, presentation: input.presentation, labels: labels)
        let coverages = try await analysis.synchronizedCoverage(for: peopleRecipes)
        people = Dictionary(uniqueKeysWithValues: zip(peopleRecipes, coverages))
      }
    }
    for mask in masks {
      try Task.checkCancellation()
      var transformed = try mask.transformed(mapping, widthScale: widthScale)
      if let input {
        func replacingCoverage(_ component: RawMaskComponent) async throws -> RawMaskComponent {
          guard let original = component.automatic else { return component }
          var result = component
          switch original.region {
          case .object:
            result.automatic = try await input.coverage(.object, guide: original.objectGuide,
              detector: detector, objectDetector: objectDetector, preservingUnavailable: preservingUnavailable)
          case .sky:
            result.automatic = sky
          case .landscape:
            guard let requested = original.landscapeFeatures, let coverage = landscapes[requested] else {
              throw CraftError.invalid("The recipient is missing a Landscape feature.")
            }
            result.automatic = coverage
          case .people:
            guard let recipe = original.peopleRecipe, let coverage = people[recipe] else {
              throw CraftError.invalid("The recipient is missing a People mask feature.")
            }
            if component.name == recipe.title, let newRecipe = coverage.peopleRecipe { result.name = newRecipe.title }
            result.automatic = coverage
          case .subject, .background:
            result.automatic = detected?.selecting(original.region)
          }
          return result
        }
        transformed.primaryComponent = try await replacingCoverage(transformed.primaryComponent)
        if let parts = transformed.additionalComponents {
          var updated: [RawMaskComponent] = []
          for part in parts { updated.append(try await replacingCoverage(part)) }
          transformed.additionalComponents = updated
        }
      }
      merged.append(transformed)
    }
    if mode == .merge { merged = try mergingMaskGroups(merged, into: old) }
    var result = target
    result.localMasks = merged.isEmpty ? nil : merged
    try result.validate()
    return result
  }

  public static func type(_ data: Data) -> String? {
    guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
      let type = CGImageSourceGetType(source) as String? else { return nil }
    if UTType(type)?.conforms(to: contentType) == true { return type }
    // A TIFF classification can identify a RAW's thumbnail instead of the
    // sensor image. Require a DNG marker or a Nikon CFA directory before hinting.
    guard type == UTType.tiff.identifier, data.count <= SmartObject.maximumCameraRawSourceBytes,
      TIFFContainer.isClassic(data),
      let root = try? TIFFContainer(data, metadata: false, additionalTags: [271, 50706], maximumBytes: SmartObject.maximumCameraRawSourceBytes) else { return nil }
    if isDNG(root) { return "com.adobe.raw-image" }
    guard isNikonCamera(root),
      let sensor = try? TIFFContainer(data, metadata: false, additionalTags: [33421, 33422], inspectSubIFDs: true,
        maximumBytes: SmartObject.maximumCameraRawSourceBytes),
      hasNikonMosaic(sensor) else { return nil }
    return "com.nikon.raw-image"
  }
  public static func recognizes(_ data: Data) -> Bool { type(data) != nil }
  public static func recognizes(_ url: URL) -> Bool {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
      let type = CGImageSourceGetType(source) as String? else { return false }
    if UTType(type)?.conforms(to: contentType) == true { return true }
    guard type == UTType.tiff.identifier,
      let source = try? PSDFileSource(url, maximumBytes: SmartObject.maximumCameraRawSourceBytes),
      let tiff = try? TIFFContainer(file: source, metadata: false, additionalTags: [271, 50706]),
      !tiff.isBigTIFF else { return false }
    if isDNG(tiff) { return true }
    guard isNikonCamera(tiff),
      let sensor = try? TIFFContainer(file: source, metadata: false, additionalTags: [33421, 33422], inspectSubIFDs: true)
    else { return false }
    return hasNikonMosaic(sensor)
  }

  private static func isDNG(_ tiff: TIFFContainer) -> Bool {
    guard let version = tiff.root.fields[50706] else { return false }
    return version.type == 1 && version.count == 4 && version.data.first == 1
  }

  private static func isNikonCamera(_ tiff: TIFFContainer) -> Bool {
    guard let make = tiff.root.fields[271], make.type == 2, (5...128).contains(make.count),
      let brand = String(bytes: make.data.prefix { $0 != 0 }, encoding: .ascii) else { return false }
    return brand == "NIKON" || brand == "NIKON CORPORATION"
  }

  private static func hasNikonMosaic(_ tiff: TIFFContainer) -> Bool {
    func containsMosaic(_ directory: TIFFContainer.Directory) -> Bool {
      if let interpretation = directory.fields[262], interpretation.type == 3, interpretation.count == 1,
        tiff.order.number(interpretation.data, 0, 2) == 32_803,
        let repeatSize = directory.fields[33421], repeatSize.type == 3, repeatSize.count == 2,
        let pattern = directory.fields[33422], pattern.type == 1,
        (directory.fields[273] != nil && directory.fields[279] != nil)
          || (directory.fields[324] != nil && directory.fields[325] != nil) {
        let rows = tiff.order.number(repeatSize.data, 0, 2)
        let columns = tiff.order.number(repeatSize.data, 2, 2)
        if (1...16).contains(rows), (1...16).contains(columns), pattern.count == rows * columns { return true }
      }
      return directory.fields[330]?.children.contains(where: containsMosaic) == true
    }
    return containsMosaic(tiff.root)
  }
  static func decoder(_ data: Data,version: String? = nil) throws -> (CIRAWFilter,Info) {
    try Task.checkCancellation()
    guard !data.isEmpty,data.count <= SmartObject.maximumCameraRawSourceBytes,let type = type(data),
      let raw = CIRAWFilter(imageData:data,identifierHint:type) else { throw CraftError.unsupported("This file is not a supported camera RAW image, or exceeds the 2 GiB local source limit.") }
    if let version {
      guard raw.supportedDecoderVersions.map(\.rawValue).contains(version) else { throw CraftError.unsupported("The saved RAW decoder version is unavailable on this Mac.") }
      raw.decoderVersion = CIRAWDecoderVersion(rawValue:version)
      guard raw.decoderVersion.rawValue == version else { throw CraftError.unsupported("The requested RAW decoder could not be selected.") }
    }
    let size = raw.nativeSize
    guard size.width.isFinite,size.height.isFinite,size.width >= 1,size.height >= 1,
      size.width <= CGFloat(maximumDimension),size.height <= CGFloat(maximumDimension),size.width*size.height <= CGFloat(maximumPixels),
      size.width.rounded() == size.width,size.height.rounded() == size.height else { throw CraftError.unsupported("The RAW decoder returned invalid dimensions or exceeded 65,000 pixels per side or 512 megapixels.") }
    let versions = raw.supportedDecoderVersions.map(\.rawValue)
    guard !raw.decoderVersion.rawValue.isEmpty,versions.contains(raw.decoderVersion.rawValue),raw.neutralTemperature.isFinite,raw.neutralTint.isFinite else { throw CraftError.unsupported("This camera has no available native RAW decoder.") }
    let properties = raw.properties
    if type == "com.adobe.raw-image" { try validateDNGCanvas(properties, decoded: size) }
    let tiff = properties[kCGImagePropertyTIFFDictionary as String] as? [String:Any]
    let model = (tiff?[kCGImagePropertyTIFFModel as String] as? String) ?? "Camera RAW"
    var highlightSupported = false, highlightEnabled = false
    if #available(macOS 26,*) { highlightSupported = raw.isHighlightRecoverySupported; highlightEnabled = raw.isHighlightRecoveryEnabled }
    let info = Info(type:type,model:String(model.prefix(256)),sourceOrientation:RawOrientation(rawValue: Int(raw.orientation.rawValue)),nativeWidth:Int(size.width),nativeHeight:Int(size.height),decoderVersion:raw.decoderVersion.rawValue,supportedDecoders:versions,temperature:raw.neutralTemperature,tint:raw.neutralTint,iso:cameraISO(properties as? [CFString: Any]),lensCorrectionSupported:raw.isLensCorrectionSupported,highlightRecoverySupported:highlightSupported,lensCorrectionEnabled:raw.isLensCorrectionEnabled,highlightRecoveryEnabled:highlightEnabled)
    return (raw,info)
  }
  public static func inspect(_ data: Data,decoderVersion: String? = nil) throws -> Info { try decoder(data,version:decoderVersion).1 }
  public static func read(_ url: URL,depth: PixelDepth = .u16) throws -> CraftDocument {
    try prepareLocal(url, depth: depth).document
  }

  public static func prepareLocal(_ url: URL, depth: PixelDepth = .u16) throws
    -> (document: CraftDocument, dngSource: RawDNGSource?) {
    let prepared = try prepareLocalSettings(url, depth: depth)
    if case .embeddedDNG(let dng) = prepared.source { return (prepared.document, dng) }
    return (prepared.document, nil)
  }

  public static func prepareLocalSettings(_ url: URL, depth: PixelDepth = .u16,
    dngStorage: RawDNGSettingsStorage = .embedXMP) throws
    -> (document: CraftDocument, source: RawSettingsSource?) {
    try prepareLocalSettings(url, depth: depth, dngStorage: dngStorage, rawDefaults: .init())
  }

  package static func prepareLocalSettings(_ url: URL, depth: PixelDepth = .u16,
    dngStorage: RawDNGSettingsStorage = .embedXMP, rawDefaults: RawDefaults) throws
    -> (document: CraftDocument, source: RawSettingsSource?) {
    let input = try PSDFileSource(url, maximumBytes: SmartObject.maximumCameraRawSourceBytes)
    let original = try prepareLocalOriginal(url, input: input, dngStorage: dngStorage, rawDefaults: rawDefaults, mapped: false)
    let document = try original.document(depth: depth)
    try input.validateUnchanged()
    return (document, original.settingsSource)
  }

  package struct LocalOriginal: Sendable {
    fileprivate let bytes: EmbeddedSourceBytes
    fileprivate let description: SourceDescription
    package let url: URL
    package let settingsSource: RawSettingsSource?
    package let sensorInfo: Info?
    package let photoInformation: RawPhotoInformation?
    package let marking: RawPhotoMarking
    package var settings: RawDevelopment { description.initial }

    package func document(settings: RawDevelopment? = nil, marking draft: RawPhotoMarking? = nil,
      depth: PixelDepth = .u16) throws -> CraftDocument {
      let document = try RawSourceIO.makeDocument(bytes, fileName: url.lastPathComponent, description: description,
        settings: settings ?? description.initial, depth: depth)
      return try (draft ?? marking).applying(to: document)
    }

    package func hdrMergeSource(settings: RawDevelopment) -> RawHDRMerge.Source {
      .init(bytes: bytes, fileName: url.lastPathComponent, settings: settings)
    }

    package func synchronizingMasks(from donor: RawDevelopment, sourceSize: CGSize?,
      into target: RawDevelopment, mode: RawMaskSyncMode,
      detector: any ForegroundDetecting = VisionForegroundDetector()) async throws -> RawDevelopment {
      try await RawSourceIO.synchronizingMasks(from: donor, sourceSize: sourceSize, into: target,
        data: bytes.data, depth: .u16, mode: mode, detector: detector)
    }

    package func synchronizingLensBlur(_ controls: CameraRawLensBlurTransfer?, into target: RawDevelopment,
      model: URL?, detector: any ForegroundDetecting) async throws -> RawDevelopment {
      try await RawSourceIO.synchronizingLensBlur(controls, into: target, data: bytes.data, depth: .u16,
        model: model, detector: detector)
    }

    package func thumbnail() -> CGImage? {
      guard let source = CGImageSourceCreateWithData(bytes.data as CFData, nil) else { return nil }
      return CGImageSourceCreateThumbnailAtIndex(source, 0, [
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: 144,
        kCGImageSourceShouldCacheImmediately: true,
      ] as CFDictionary)
    }
  }

  package static func prepareLocalOriginal(_ url: URL, dngStorage: RawDNGSettingsStorage,
    rawDefaults: RawDefaults) throws -> LocalOriginal {
    let input = try PSDFileSource(url, maximumBytes: SmartObject.maximumCameraRawSourceBytes)
    return try prepareLocalOriginal(url, input: input, dngStorage: dngStorage, rawDefaults: rawDefaults, mapped: true)
  }

  private static func prepareLocalOriginal(_ url: URL, input: PSDFileSource, dngStorage: RawDNGSettingsStorage,
    rawDefaults: RawDefaults, mapped: Bool) throws -> LocalOriginal {
    let bytes: EmbeddedSourceBytes
    if mapped || input.count > SmartObject.maximumSourceBytes {
      bytes = .file(try FileBackedSource.retain(byteCount: input.count, fingerprinting: true) { offset, count in
        try input.bytes(at: offset, count: count)
      })
    } else {
      bytes = .memory(try input.bytes(at: 0, count: input.count))
    }
    let data = bytes.data
    let ignoresSidecar = dngStorage == .ignoreSidecarXMP && type(data) == "com.adobe.raw-image"
    let related = try ignoresSidecar ? nil : relatedXMP(for: url, includeMarking: true)
    let settings = try related?.settings.map { try compatibleStoredSettings($0, in: data) }
    let description = try describeSource(data, requested: settings, rawDefaults: rawDefaults)
    let info = mapped ? try inspect(data, decoderVersion: description.initial.decoderVersion) : nil
    let safeSource = (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false
    let mediaType = description.sourceType == "com.adobe.raw-image" ? "image/x-adobe-dng" : "image/x-camera-raw"
    let source: RawSettingsSource?
    if safeSource, mediaType == "image/x-adobe-dng", dngStorage != .sidecarXMP, TIFFContainer.isClassic(data) {
      source = .embeddedDNG(RawDNGSource(url: url, original: data, sidecar: related, ignoresSidecar: ignoresSidecar))
    } else if safeSource, mediaType == "image/x-camera-raw"
      || (mediaType == "image/x-adobe-dng" && dngStorage == .sidecarXMP) {
      let existing = try related ?? relatedXMP(for: url, requireAdjustments: false)
      source = .sidecar(RawSidecarSource(url: url, original: data, existing: existing))
    } else {
      source = nil
    }
    try input.validateUnchanged()
    let marking = RawPhotoMarking.read(description.metadata?[RasterMetadata.xmpKey]).overlay(RawPhotoMarking.read(related?.data))
    let originalPacket = mediaType == "image/x-adobe-dng" ? try? embeddedDNGXMP(data) : nil
    return LocalOriginal(bytes: bytes, description: description, url: url, settingsSource: source,
      sensorInfo: info, photoInformation: info.map {
        RawPhotoInformation(fileName: url.lastPathComponent, byteCount: input.count, sensor: $0,
          metadata: description.metadata, originalXMP: originalPacket)
      }, marking: marking)
  }
  public static func open(_ data: Data, fileName: String, settings requested: RawDevelopment? = nil,
    depth: PixelDepth = .u16) throws -> CraftDocument {
    try open(data, fileName: fileName, settings: requested, depth: depth, rawDefaults: .init())
  }

  package static func open(_ data: Data, fileName: String, settings requested: RawDevelopment? = nil,
    depth: PixelDepth = .u16, rawDefaults: RawDefaults) throws -> CraftDocument {
    guard (1...SmartObject.maximumCameraRawSourceBytes).contains(data.count) else {
      throw CraftError.invalid("Camera RAW source must contain 1 byte to 2 GiB.")
    }
    let source: EmbeddedSourceBytes = if data.count > SmartObject.maximumSourceBytes {
      .file(try FileBackedSource.retain(byteCount: data.count, fingerprinting: true) { offset, count in
        data.subdata(in: offset..<offset + count)
      })
    } else {
      .memory(data)
    }
    return try open(source, fileName: fileName, settings: requested, depth: depth, rawDefaults: rawDefaults)
  }

  package static func open(_ bytes: EmbeddedSourceBytes, fileName: String, settings requested: RawDevelopment? = nil,
    depth: PixelDepth = .u16, rawDefaults: RawDefaults = .init()) throws -> CraftDocument {
    try Task.checkCancellation()
    let data = bytes.data
    guard (1...SmartObject.maximumCameraRawSourceBytes).contains(data.count) else {
      throw CraftError.invalid("Camera RAW source must contain 1 byte to 2 GiB.")
    }
    let description = try describeSource(data, requested: requested, rawDefaults: rawDefaults)
    return try makeDocument(bytes, fileName: fileName, description: description, settings: description.initial, depth: depth)
  }

  fileprivate struct SourceDescription: Sendable {
    let sourceType: String?
    let metadata: [String: Data]?
    let resolution: Double?
    let initial: RawDevelopment
  }

  package static func photoInformation(_ data: Data, fileName: String, sensor: Info) throws -> RawPhotoInformation {
    let sourceType = type(data)
    let originalPacket = sourceType == "com.adobe.raw-image" ? try? embeddedDNGXMP(data) : nil
    return try RawPhotoInformation(fileName: fileName, byteCount: data.count, sensor: sensor,
      metadata: sourceMetadata(data, sourceType: sourceType).metadata, originalXMP: originalPacket)
  }

  private static func sourceMetadata(_ data: Data, sourceType: String?)
    throws -> (properties: [CFString: Any]?, metadata: [String: Data]?) {
    let options = sourceType.map { [kCGImageSourceTypeIdentifierHint: $0] as CFDictionary }
    let source = CGImageSourceCreateWithData(data as CFData, options)
    let properties = source.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] }
    var metadata: [String: Data]?
    if let source, let properties { metadata = try RasterMetadata.capture(source, properties: properties) }
    if sourceType == "com.adobe.raw-image", metadata?[RasterMetadata.xmpKey] == nil,
      let packet = try? embeddedDNGXMP(data) {
      var captured = metadata ?? [:]
      captured[RasterMetadata.xmpKey] = packet
      metadata = captured
    }
    return (properties, metadata)
  }

  private static func describeSource(_ data: Data, requested: RawDevelopment?, rawDefaults: RawDefaults) throws -> SourceDescription {
    let sourceType = type(data)
    let (properties, metadata) = try sourceMetadata(data, sourceType: sourceType)
    let embedded = (metadata?[RasterMetadata.xmpKey]).flatMap { try? CameraRawXMP.readStored($0) }
    let initial: RawDevelopment
    if let requested { initial = requested }
    else if let embedded { initial = try compatibleStoredSettings(embedded, in: data) }
    else {
      initial = try defaultDevelopment(rawDefaults.choice(for: cameraIdentity(properties)),
        from: data, iso: cameraISO(properties))
    }
    return SourceDescription(sourceType: sourceType, metadata: metadata,
      resolution: properties?[kCGImagePropertyDPIWidth] as? Double, initial: initial)
  }

  private static func makeDocument(_ bytes: EmbeddedSourceBytes, fileName: String,
    description: SourceDescription, settings initial: RawDevelopment, depth: PixelDepth) throws -> CraftDocument {
    let data = bytes.data
    // A file-backed local original can keep its large rendered cache on disk too.
    let residentPixelLimit = bytes.isFileBacked ? SmartObject.maximumSourceBytes / MemoryLayout<Pixel>.stride
      : Surface.maximumDensePixels
    let (workingPixels, settings, sensor) = try develop(data, settings: initial, depth: depth == .u8 ? .u16 : depth,
      reusing: nil, residentPixelLimit: residentPixelLimit)
    let info = sensor.info
    let pixels = try workingPixels.converted(to: depth)
    var name = URL(fileURLWithPath:fileName).lastPathComponent
    if (name as NSString).pathExtension.isEmpty { name += "." + (UTType(info.type)?.preferredFilenameExtension ?? "raw") }
    var document = try CraftDocument(width:pixels.width,height:pixels.height,depth:depth,name:(name as NSString).deletingPathExtension)
    document.sourceMetadata = description.metadata
    if let dpi = description.resolution, dpi.isFinite, (1...100_000).contains(dpi) {
      document.resolution = dpi
    }
    var object = try SmartObject(fileName:name.isEmpty ? "Source.raw" : name,mediaType:info.type == "com.adobe.raw-image" ? "image/x-adobe-dng" : "image/x-camera-raw",source:bytes,width:pixels.width,height:pixels.height,rawDevelopment:settings)
    object.resolution = document.pixelsPerInch
    var layer = Layer(name:document.name,content:.raster(pixels)); layer.smartObject = object
    document.layers = [layer]; document.activeLayerID = layer.id
    try document.validate(); return document
  }
  static func compatibleStoredSettings(_ settings: RawDevelopment, in data: Data) throws -> RawDevelopment {
    guard settings.decoderVersion != nil || settings.highlightRecovery == true || settings.lensCorrection == true else {
      return settings
    }
    var availableSettings = settings
    let available = try inspect(data)
    if let version = settings.decoderVersion, !available.supportedDecoders.contains(version) {
      availableSettings.decoderVersion = nil
    }
    if !available.highlightRecoverySupported { availableSettings.highlightRecovery = nil }
    if !available.lensCorrectionSupported { availableSettings.lensCorrection = nil }
    return availableSettings
  }

  public static func render(_ data: Data,settings requested: RawDevelopment,depth: PixelDepth) throws -> (Surface,RawDevelopment,Info) {
    let (pixels, settings, sensor) = try develop(data, settings: requested, depth: depth, reusing: nil)
    return (pixels, settings, sensor.info)
  }

  private static func develop(_ data: Data, settings requested: RawDevelopment, depth: PixelDepth,
    reusing previous: SensorRaster?, residentPixelLimit: Int = Surface.maximumDensePixels
  ) throws -> (Surface, RawDevelopment, SensorRaster) {
    try requested.validate()
    try Task.checkCancellation()
    let key = SensorKey(data: data, depth: depth, settings: requested)
    var sensor = try (previous?.key == key ? previous : nil) ?? readSensor(key, settings: requested,
      residentPixelLimit: residentPixelLimit)
    var settings = requested
    settings.decoderVersion = sensor.info.decoderVersion
    settings = try RawGeometryRenderer.resolvingGuides(in: settings, width: sensor.width, height: sensor.height)
    settings = try resolvingAutomaticUpright(in: settings, source: sensor.pixels)
    var masks = settings.localMasks ?? []
    let needsLuminance = masks.contains { $0.enabled && $0.requiresLuminance }
    let needsColor = masks.contains { $0.enabled && $0.requiresColorSamples }
    if needsLuminance || needsColor {
      sensor = try prepareMaskSamples(for: sensor, settings: settings, reusing: previous,
        needsLuminance: needsLuminance, needsColor: needsColor)
    }
    let exposed = try applyingLinearExposure(masks, to: sensor, settings: settings,
      residentPixelLimit: residentPixelLimit)
    var rgb = settings.adjustments
    if exposed != nil {
      rgb.exposure = 0
      for index in masks.indices { masks[index][.exposure] = 0 }
    }
    let locallyDeveloped = try RawLinearMaskRenderer.develop(exposed ?? sensor.pixels, masks: masks,
      luminance: sensor.luminance, colorPlane: sensor.colorRangeSamples, maximumPixels: maximumPixels,
      globalSettings: rgb)
    let pixels = try RawGeometryRenderer.develop(locallyDeveloped, geometry: settings.geometry, crop: settings.crop)
    return (try (settings.orientation ?? .up).applying(to: pixels), settings, sensor)
  }

  private static func prepareMaskSamples(for sensor: SensorRaster, settings: RawDevelopment,
    reusing previous: SensorRaster?, needsLuminance: Bool, needsColor: Bool) throws -> SensorRaster {
    var neutral = settings
    neutral.exposure = 0
    neutral.boost = 1
    neutral.shadowBoost = 1
    neutral.extendedRange = 0
    let key = SensorKey(data: sensor.key.data, depth: .f32, settings: neutral)
    var luminance = previous?.luminanceCache.flatMap { cached in
      cached.key == key && cached.pixels.width == sensor.width && cached.pixels.height == sensor.height ? cached : nil
    }
    var color = previous?.colorRangeCache.flatMap { cached in
      cached.key == key && cached.pixels.width == sensor.width && cached.pixels.height == sensor.height ? cached : nil
    }
    if (needsLuminance && luminance == nil) || (needsColor && color == nil) {
      let image = try neutralMaskImage(for: sensor, key: key, settings: neutral)
      if needsLuminance && luminance == nil {
        luminance = LuminanceRaster(key: key, pixels: try RawLuminanceInput.pagedLuminance(image))
      }
      if needsColor && color == nil {
        color = ColorRangeRaster(key: key, pixels: try RawLuminanceInput.pagedColor(image))
      }
    }
    if luminance === sensor.luminanceCache, color === sensor.colorRangeCache { return sensor }
    return SensorRaster(key: sensor.key, pixels: sensor.pixels, info: sensor.info, luminance: luminance,
      colorRange: color)
  }

  private static func neutralMaskImage(for sensor: SensorRaster, key: SensorKey, settings: RawDevelopment) throws -> CIImage {
    let (raw, info) = try decoder(key.data, version: key.decoderVersion)
    let orientation = settings.orientation == nil ? (info.sourceOrientation ?? .up) : .up
    raw.orientation = .up
    let capture = RawLuminanceInput()
    raw.linearSpaceFilter = capture
    _ = try sensorImage(raw, info: info, settings: settings, disableToneMap: false)
    guard let scene = capture.source else { throw CraftError.unsupported("The RAW decoder has no linear samples for range masks.") }
    let image = scene.oriented(forExifOrientation: Int32(orientation.rawValue))
    guard image.extent.size == CGSize(width: sensor.width, height: sensor.height) else {
      throw CraftError.unsupported("The RAW range-mask samples have different dimensions.")
    }
    return image
  }

  private static func applyingLinearExposure(_ masks: [RawLocalMask], to sensor: SensorRaster,
    settings: RawDevelopment, residentPixelLimit: Int) throws -> Surface? {
    let source = sensor.pixels
    let size = CGSize(width: source.width, height: source.height)
    guard let exposure = try RawSensorExposure(masks: masks, size: size, luminance: sensor.luminance,
      colorPlane: sensor.colorRangeSamples, globalEV: Double(settings.adjustments.exposure)) else { return nil }
    let (raw, info) = try decoder(sensor.key.data, version: settings.decoderVersion)
    let orientation = settings.orientation == nil ? (info.sourceOrientation ?? .up) : .up
    let filter = RawSensorExposureFilter(exposure: exposure, orientation: orientation)
    raw.orientation = .up
    raw.linearSpaceFilter = filter
    guard let adjusted = try? sensorImage(raw, info: info, settings: settings, disableToneMap: false), filter.prepared else {
      try Task.checkCancellation()
      return nil
    }
    let image = adjusted.oriented(forExifOrientation: Int32(orientation.rawValue))
    guard image.extent.size == size else { return nil }

    let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
    let context = CIContext(options: [.workingColorSpace: space, .outputColorSpace: space, .cacheIntermediates: false])
    let width = source.width
    let height = source.height
    let rowsPerBand = min(Surface.tileSide, height)
    var buffer = [Float](repeating: 0, count: width * rowsPerBand * 4)
    func applyBand(_ band: inout Surface, at top: Int, rows: Int, targetY: Int) throws {
      try Task.checkCancellation()
      guard exposure.mayAffect(top: top, rows: rows) else { return }
      let rect = CGRect(x: image.extent.minX, y: image.extent.maxY - CGFloat(top + rows),
        width: CGFloat(width), height: CGFloat(rows))
      try buffer.withUnsafeMutableBytes { bytes in
        let destination = CIRenderDestination(bitmapData: bytes.baseAddress!, width: width,
          height: rows, bytesPerRow: width * 16, format: .RGBAf)
        destination.colorSpace = space
        _ = try context.startTask(toRender: image, from: rect, to: destination, at: .zero).waitUntilCompleted()
      }
      for row in 0..<rows {
        try Task.checkCancellation()
        let y = (Double(top + row) + 0.5) / Double(height)
        for x in 0..<width {
          let point = PathPoint((Double(x) + 0.5) / Double(width), y)
          guard exposure.ev(at: point) != 0 else { continue }
          let offset = (row * width + x) * 4
          let alpha = band.pixel(x: x, y: targetY + row).a
          let pixel = Pixel(buffer[offset], buffer[offset + 1], buffer[offset + 2], alpha)
          guard pixel.isFinite else { throw CraftError.invalid("Camera Raw exposure produced a nonfinite sample.") }
          band.setLinearPixel(x: x, y: targetY + row, pixel)
        }
      }
    }
    do {
      if width * height <= residentPixelLimit {
        var result = source
        for top in stride(from: 0, to: height, by: rowsPerBand) {
          try applyBand(&result, at: top, rows: min(rowsPerBand, height - top), targetY: top)
        }
        return result
      }
      var result = try Surface.PagedBuilder(width: width, height: height, depth: source.depth,
        colorEncoding: source.colorEncoding)
      for top in stride(from: 0, to: height, by: rowsPerBand) {
        let rows = min(rowsPerBand, height - top)
        var band = try source.cropped(to: IntRect(x: 0, y: top, width: width, height: rows))
        try applyBand(&band, at: top, rows: rows, targetY: 0)
        try result.append(band, atX: 0, atY: top)
      }
      return try result.finish()
    } catch {
      try Task.checkCancellation()
      // Keep the editable RGB correction if this decoder cannot render the linear-space filter.
      return nil
    }
  }

  static func hdrExposureFactor(_ data: Data, sourceType: String) -> Double? {
    let options = [kCGImageSourceTypeIdentifierHint: sourceType] as CFDictionary
    guard let source = CGImageSourceCreateWithData(data as CFData, options),
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
    else { return nil }
    return HDRMerge.exposureFactor(in: properties)
  }

  static func renderSceneExposure(_ data: Data, settings: RawDevelopment, preferPaged: Bool = false) throws -> Surface {
    try settings.validate()
    let key = SensorKey(data: data, depth: .f32, settings: settings)
    let pixels = try readSensor(key, settings: settings, disableToneMap: true, preferPaged: preferPaged).pixels
    return try (settings.orientation ?? .up).applying(to: pixels)
  }

  /// The same configured sensor extent is used for rendering and editable export.
  private static func sensorImage(_ raw: CIRAWFilter, info: Info, settings: RawDevelopment,
    disableToneMap: Bool) throws -> CIImage {
    if settings.orientation != nil { raw.orientation = .up }
    if let temperature = settings.temperature { raw.neutralTemperature = temperature }
    if let tint = settings.tint { raw.neutralTint = tint }
    raw.exposure = settings.exposure; raw.boostAmount = settings.boost; raw.boostShadowAmount = settings.shadowBoost
    raw.extendedDynamicRangeAmount = settings.extendedRange
    if disableToneMap { raw.localToneMapAmount = 0 }
    if let value = settings.lensCorrection {
      guard info.lensCorrectionSupported || !value else { throw CraftError.unsupported("Lens correction is not supported for this RAW source.") }; raw.isLensCorrectionEnabled = value
    }
    if let value = settings.highlightRecovery {
      guard info.highlightRecoverySupported || !value else { throw CraftError.unsupported("Highlight recovery requires a supported source and macOS26 or newer.") }
      if #available(macOS 26,*) { raw.isHighlightRecoveryEnabled = value }
    }
    raw.scaleFactor = 1; raw.isDraftModeEnabled = false
    guard let image = raw.outputImage else { throw CraftError.unsupported("RAW sensor decoding failed. No embedded preview was substituted.") }
    let bounds = image.extent
    guard !bounds.isNull,!bounds.isInfinite,bounds.width.isFinite,bounds.height.isFinite,bounds.origin.x.isFinite,bounds.origin.y.isFinite,
      bounds.width >= 1,bounds.height >= 1,bounds.width <= CGFloat(maximumDimension),bounds.height <= CGFloat(maximumDimension),bounds.width*bounds.height <= CGFloat(maximumPixels),bounds.width.rounded() == bounds.width,bounds.height.rounded() == bounds.height else { throw CraftError.unsupported("RAW sensor output has invalid or oversized dimensions.") }
    return image
  }

  private static func resolvingAutomaticUpright(in settings: RawDevelopment, source: Surface) throws -> RawDevelopment {
    guard var upright = settings.geometry?.upright, upright.projection == nil else { return settings }
    upright.projection = try RawAutomaticUprightSolver.projection(upright.mode, source: source)
    var resolved = settings
    resolved.geometry?.upright = upright
    return resolved
  }

  static func resolveUprightForExport(_ data: Data, settings: RawDevelopment) throws -> RawDevelopment {
    guard let upright = settings.geometry?.upright, upright.projection == nil else { return settings }
    try settings.validate()
    let key = SensorKey(data: data, depth: .u16, settings: settings)
    return try resolvingAutomaticUpright(in: settings, source: readSensor(key, settings: settings).pixels)
  }

  static func geometryExportDimensions(_ data: Data, settings: RawDevelopment) throws -> (width: Int, height: Int)? {
    guard let geometry = settings.geometry,
      (geometry.constrainCrop && settings.crop == nil)
      || (geometry.guided?.projection == nil && (geometry.guided?.guides.count ?? 0) >= 2) else { return nil }
    try settings.validate()
    let (raw, info) = try decoder(data, version: settings.decoderVersion)
    let bounds = try sensorImage(raw, info: info, settings: settings, disableToneMap: false).extent
    return (Int(bounds.width), Int(bounds.height))
  }

  private static func readSensor(_ key: SensorKey, settings: RawDevelopment, disableToneMap: Bool = false,
    preferPaged: Bool = false, residentPixelLimit: Int = Surface.maximumDensePixels) throws -> SensorRaster {
    let (raw, info) = try decoder(key.data, version: key.decoderVersion)
    let depth = key.depth
    let image = try sensorImage(raw, info: info, settings: settings, disableToneMap: disableToneMap)
    let bounds = image.extent
    let w = Int(bounds.width), h = Int(bounds.height)
    let transparency = info.type == "com.adobe.raw-image" ? try RawLinearDNG.transparencyMask(in: key.data, width: w, height: h) : nil
    let space = CGColorSpace(name:CGColorSpace.extendedLinearSRGB)!
    let context = CIContext(options:[.workingColorSpace:space,.outputColorSpace:space,.cacheIntermediates:false])
    let encoding: SurfaceColorEncoding = depth == .f32 ? .linearRGB : .sRGB
    let rows = min(Surface.tileSide, h)
    var buffer = [Float](repeating: 0, count: w * rows * 4)
    func renderBand(at y: Int, rows: Int) throws {
      try Task.checkCancellation()
      // Core Image uses bottom-up bounds and writes top-down rows after orientation.
      let rect = CGRect(x: bounds.minX, y: bounds.minY + CGFloat(h - y - rows), width: CGFloat(w), height: CGFloat(rows))
      context.render(image, toBitmap: &buffer, rowBytes: w * 16, bounds: rect, format: .RGBAf, colorSpace: space)
    }
    func copyBand(rows: Int, into pixels: inout Surface, top: Int, sourceY: Int) throws {
      for row in 0..<rows {
        let alpha = transparency?.row(sourceY + row)
        for x in 0..<w {
          let offset = (row * w + x) * 4
          let decodedAlpha = buffer[offset + 3]
          let mask = alpha.map { Float($0[$0.startIndex + x]) / 255 } ?? 1
          let pixel = Pixel(buffer[offset], buffer[offset + 1], buffer[offset + 2], min(decodedAlpha, mask))
          guard pixel.isFinite else { throw CraftError.invalid("The RAW decoder produced nonfinite sensor pixels.") }
          if depth == .f32 { pixels.setLinearPixel(x: x, y: top + row, pixel) }
          else { pixels.setPixel(x: x, y: top + row, SRGBTransfer.encoded(pixel)) }
        }
      }
    }
    let pixels: Surface
    if preferPaged || w * h > residentPixelLimit {
      let paged = try Surface.PagedBuilder(width: w, height: h, depth: depth, colorEncoding: encoding)
      for y in stride(from: 0, to: h, by: rows) {
        let count = min(rows, h - y)
        try renderBand(at: y, rows: count)
        var band = try Surface(width: w, height: count, depth: depth, colorEncoding: encoding)
        try copyBand(rows: count, into: &band, top: 0, sourceY: y)
        try paged.append(band, atX: 0, atY: y)
      }
      pixels = try paged.finish()
    } else {
      var dense = try Surface(width: w, height: h, depth: depth, colorEncoding: encoding)
      for y in stride(from: 0, to: h, by: rows) {
        let count = min(rows, h - y)
        try renderBand(at: y, rows: count)
        try copyBand(rows: count, into: &dense, top: y, sourceY: y)
      }
      pixels = dense
    }
    try Task.checkCancellation()
    return SensorRaster(key: key, pixels: pixels, info: info)
  }

  /// A relative turn composes with this photo's own presentation. Older
  /// recipes with an implicit camera orientation stored their crop in display space.
  package static func turning(_ turn: CanvasTurn, settings: RawDevelopment, sensor: Info,
    displayedSensorSize: CGSize? = nil) throws -> RawDevelopment {
    let source = sensor.sourceOrientation ?? .up
    var result = settings
    if settings.orientation == nil, source != .up {
      let displayed = displayedSensorSize ?? source.size(CGSize(width: sensor.nativeWidth, height: sensor.nativeHeight))
      if let crop = settings.crop {
        result.crop = try source.inverse.converting(crop, in: displayed)
      }
      let transform = source.inverse.transform(width: 1, height: 1)
      let widthScale = displayed.width / source.inverse.size(displayed).width
      result.localMasks = try settings.localMasks?.map { try $0.transformed(transform, widthScale: widthScale) }
    }
    result.orientation = (settings.orientation ?? source).applying(turn)
    return result
  }

  public static func command(in document: CraftDocument,layerID: UUID,settings: RawDevelopment,allInstances: Bool = true) throws -> Command {
    try developmentCommand(in: document, layerID: layerID, settings: settings,
      allInstances: allInstances, reusing: nil).command
  }

  package static func developmentCommand(in document: CraftDocument, layerID: UUID, settings: RawDevelopment,
    allInstances: Bool = true, reusing previous: SensorRaster?) throws -> (command: Command, sensor: SensorRaster) {
    guard let layer = document.layers.first(where: { $0.id == layerID }),var object = layer.smartObject,object.rawDevelopment != nil,
      !document.isImageLocked(layerID) else { throw CraftError.invalid("Select an unlocked RAW Smart Object.") }
    let (decoded, resolved, sensor) = try develop(object.data, settings: settings,
      depth: document.depth == .u8 ? .u16 : document.depth, reusing: previous)
    var source = try CraftDocument(width:decoded.width,height:decoded.height,depth:decoded.depth)
    source.layers[0].content = .raster(decoded)
    let pixels = try ColorManagement.converted(decoded,from:source,to:document)
    if !allInstances { object.sourceID = UUID() }
    object.rawDevelopment = resolved; object.width = decoded.width; object.height = decoded.height
    return (.replaceSmartObject(layerID, object, pixels, preserveSize: true, allInstances: allInstances), sensor)
  }
}
