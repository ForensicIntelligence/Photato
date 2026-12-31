import Foundation
import os

/// Selects whether live rendering, filters, adjustments, Smart Filters, and HTTP APIs
/// execute through Photato's Photoshop 2026 (`27.2.0`)-calibrated integer engines or
/// preserve historical Rust PhotoCraft fixture compatibility.
public enum PhotoshopEngineMode: String, Codable, CaseIterable, Sendable {
  case photoshop2026Calibrated = "photoshop2026Calibrated"
  case legacyCompatible = "legacyCompatible"

  public var title: String {
    switch self {
    case .photoshop2026Calibrated: "Photoshop 2026 Calibrated (Default)"
    case .legacyCompatible: "Legacy PhotoCraft Compatible"
    }
  }
}

/// Thread-safe runtime coordinator for Photato's calibrated Photoshop 2026 (`27.2.0`) engines.
/// - Defaults to `.photoshop2026Calibrated` in the live macOS desktop app and its local HTTP APIs.
/// - Defaults to `.legacyCompatible` when running inside XCTest so all historical Rust-fingerprint
///   regression tests remain untouched, while new tests and HTTP requests can scope `.photoshop2026Calibrated`
///   via `withMode(_:operation:)` or the `X-Photato-Engine-Mode` request header.
public enum PhotoshopCalibrationRuntime {
  private static let storage = OSAllocatedUnfairLock<PhotoshopEngineMode?>(initialState: nil)

  @TaskLocal public static var scopedMode: PhotoshopEngineMode?

  public static var isRunningUnderXCTest: Bool {
    ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
      || NSClassFromString("XCTestCase") != nil
  }

  public static var defaultMode: PhotoshopEngineMode {
    if let explicit = storage.withLock({ $0 }) { return explicit }
    return isRunningUnderXCTest ? .legacyCompatible : .photoshop2026Calibrated
  }

  public static func setDefaultMode(_ mode: PhotoshopEngineMode) {
    storage.withLock { $0 = mode }
  }

  public static func resetDefaultMode() {
    storage.withLock { $0 = nil }
  }

  public static var effectiveMode: PhotoshopEngineMode {
    scopedMode ?? defaultMode
  }

  public static var isCalibrated: Bool {
    effectiveMode == .photoshop2026Calibrated
  }

  public static func withMode<T>(
    _ mode: PhotoshopEngineMode,
    operation: () throws -> T
  ) rethrows -> T {
    try $scopedMode.withValue(mode, operation: operation)
  }

  #if compiler(>=6.2)
  public nonisolated(nonsending) static func withMode<T>(
    _ mode: PhotoshopEngineMode,
    operation: () async throws -> T
  ) async rethrows -> T {
    try await $scopedMode.withValue(mode, operation: operation)
  }
  #else
  public static func withMode<T>(
    _ mode: PhotoshopEngineMode,
    isolation: isolated (any Actor)? = #isolation,
    operation: () async throws -> T
  ) async rethrows -> T {
    try await $scopedMode.withValue(mode, operation: operation)
  }
  #endif

  /// Complete catalog of calibrated Photoshop 2026 (`27.2.0`) surfaces active in `.photoshop2026Calibrated` mode.
  public static let calibratedSurfaces: [String] = [
    "filters.gaussianBlur",
    "filters.unsharpMask",
    "filters.highPass",
    "filters.motionBlur",
    "filters.blur",
    "filters.sharpen",
    "filters.sharpenMore",
    "filters.sharpenEdges",
    "filters.median",
    "filters.dustAndScratches",
    "filters.despeckle",
    "filters.radialBlurZoom",
    "filters.radialBlurSpin",
    "filters.smartBlur",
    "filters.colorHalftone",
    "filters.glowingEdges",
    "filters.accentedEdges",
    "filters.posterEdges",
    "filters.halftonePattern",
    "filters.basRelief",
    "filters.photocopy",
    "filters.plasticWrap",
    "filters.stamp",
    "filters.pinch",
    "filters.twirl",
    "filters.spherize",
    "filters.polarCoordinates",
    "filters.shear",
    "filters.zigzag",
    "filters.ripple",
    "filters.emboss",
    "filters.findEdges",
    "filters.traceContour",
    "filters.fragment",
    "filters.deInterlace",
    "filters.ntscColors",
    "filters.lensBlur",
    "adjustments.levels",
    "adjustments.curves",
    "adjustments.hueSaturation",
    "adjustments.colorBalance",
    "adjustments.gradientMap",
    "adjustments.vibrance",
    "adjustments.blackAndWhite",
    "adjustments.photoFilter",
    "adjustments.channelMixer",
    "adjustments.selectiveColor",
    "adjustments.desaturate",
    "adjustments.equalize",
    "adjustments.autoColor",
    "compositing.blendModesInteger",
    "compositing.clippingMasks",
    "compositing.layerStylesRGB8",
    "compositing.layerStylesRGB16",
    "compositing.smartFilters",
    "geometry.imageSizeBicubic",
    "geometry.imageSizeBicubicSharper",
    "geometry.imageSizeBicubicSmoother",
    "geometry.transformAffineBicubic",
    "fills.gradientFillGeometry",
    "psd.typeGlobalTxt2",
    "compositing.typeGammaBlend",
    "selections.feather",
    "selections.expandContract",
    "selections.border",
    "filters.boxBlur",
    "compositing.hdr32LinearDodge",
    "compositing.rgb16MasksAndGroups",
    "compositing.adjustmentLayerBlending",
    "compositing.blendIfRGB16AndHDR32",
    "compositing.knockoutShallowDeep",
    "compositing.blendInteriorAndFillOpacity",
    "colorModes.native16BitOperations",
    "compositing.channelRestrictionsRGB16",
    "painting.bucketAndSelectionFillStroke",
    "painting.gradientToolCalibrated",
    "hdr32.filtersAndSmartFilters",
    "adjustments.colorLookupRGB16",
  ]
}

extension PhotoshopCalibratedEngine {
  /// Returns `true` when this adjustment has a calibrated Photoshop 2026 (`27.2.0`) evaluator
  /// at the given integer RGB depth (`.u8` or `.u16`).
  public static func supportsCalibratedAdjustment(_ adjustment: Adjustment, depth: PixelDepth) -> Bool {
    if depth == .f32 {
      if case .classic(let settings) = adjustment, settings.kind == .channelMixer { return true }
      return false
    }
    guard depth == .u8 || depth == .u16 else { return false }
    switch adjustment {
    case .levels, .curves, .gradientMap, .colorBalance:
      return true
    case .hueSaturation:
      return true
    case .classic(let settings):
      switch settings.kind {
      case .vibrance, .blackWhite, .photoFilter, .channelMixer, .selectiveColor:
        return true
      case .exposure:
        return false
      }
    default:
      return false
    }
  }

  /// Applies the calibrated Photoshop 2026 (`27.2.0`) adjustment engine to an integer RGB surface,
  /// or returns `nil` to delegate to the shared native evaluator (e.g. already-exact Exposure,
  /// Brightness/Contrast, Invert, Threshold, Posterize, or HDR32).
  public static func applyCalibratedAdjustment(
    _ adjustment: Adjustment,
    to surface: Surface
  ) throws -> Surface? {
    guard supportsCalibratedAdjustment(adjustment, depth: surface.depth) else { return nil }
    switch adjustment {
    case .levels(let settings):
      return try levels(surface, settings)
    case .curves(let settings):
      return try curves(surface, settings)
    case .hueSaturation(let settings):
      return try hueSaturation(surface, settings)
    case .colorBalance(let settings):
      return try colorBalance(surface, settings)
    case .gradientMap(let settings):
      return gradientMap(surface, gradient: settings.gradient, reverse: settings.reverse)
    case .classic(let settings):
      switch settings.kind {
      case .vibrance:
        return vibrance(surface, vibrance: Double(settings.vibrance), saturation: Double(settings.saturation))
      case .blackWhite:
        return try blackAndWhite(surface, settings)
      case .photoFilter:
        return try photoFilter(surface, settings)
      case .channelMixer:
        return try channelMixer(surface, settings)
      case .selectiveColor:
        return try selectiveColor(surface, settings)
      case .exposure:
        return nil
      }
    default:
      return nil
    }
  }
}
