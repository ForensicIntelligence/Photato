import CoreML
import Foundation
import PhotoCraftCore

/// Selects how Photato combines local neural matting (`BiRefNetLite.mlmodelc`),
/// Apple Vision (`VNGenerateForegroundInstanceMaskRequest` + `VNGeneratePersonSegmentationRequest`),
/// and pixel-accurate uniform-backdrop matting.
public enum ForegroundProcessingMode: String, Sendable, CaseIterable {
  case automatic = "Automatic (Hybrid + CoreML)"
  case highPrecisionCoreML = "High Precision Local CoreML"
  case deviceFast = "Device (Faster Results)"

  public static let userDefaultsKey = "PhotatoSelectionProcessingMode"

  public static var current: ForegroundProcessingMode {
    if let raw = UserDefaults.standard.string(forKey: userDefaultsKey),
       let mode = ForegroundProcessingMode(rawValue: raw) {
      return mode
    }
    return .automatic
  }

  public static func setCurrent(_ rawValue: String) {
    let resolved = ForegroundProcessingMode(rawValue: rawValue) ?? .automatic
    UserDefaults.standard.set(resolved.rawValue, forKey: userDefaultsKey)
  }
}

/// On-device MIT-licensed BiRefNet-Lite (1024x1024) CoreML background matting engine.
/// Runs 100% locally on Apple Silicon AMX / CPU (~0.75s per image after first load)
/// with zero cloud calls and zero telemetry.
public actor CoreMLBackgroundMatting {
  public static let shared = CoreMLBackgroundMatting()
  public static let modelDirectoryName = "BiRefNetLite.mlmodelc"
  public static let downloadURL = URL(
    string: "https://huggingface.co/metaclass/birefnet-lite-coreml/resolve/main/fp16compute-fp32io/r1/BiRefNetLite-1024-FP16Compute-FP32IO-iOS17-r1.mlpackage.zip"
  )!
  private static let side = 1024

  private var cachedModel: MLModel?
  private var cachedURL: URL?

  public init() {}

  /// Shared on-device model directory used by both Photato and Russet so the 95 MB
  /// MIT-licensed model only needs to be stored once per Mac.
  public static func defaultInstallDirectory() -> URL {
    let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
    return appSupport
      .appendingPathComponent("ForensicIntelligence", isDirectory: true)
      .appendingPathComponent("Models", isDirectory: true)
  }

  public static func defaultInstalledModelURL() -> URL {
    defaultInstallDirectory().appendingPathComponent(modelDirectoryName, isDirectory: true)
  }

  /// Searches app bundle resources and standard Application Support model folders.
  public static func discoverModelURL() -> URL? {
    let fm = FileManager.default
    var candidates: [URL] = []
    if let envPath = ProcessInfo.processInfo.environment["PHOTATO_BIREFNET_MODEL_PATH"], !envPath.isEmpty {
      candidates.append(URL(fileURLWithPath: envPath))
    }
    if let res = Bundle.main.resourceURL {
      candidates.append(res.appendingPathComponent("Models/\(modelDirectoryName)", isDirectory: true))
      candidates.append(res.appendingPathComponent(modelDirectoryName, isDirectory: true))
    }
    let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
    for appDir in ["ForensicIntelligence", "Photato", "Russet"] {
      candidates.append(
        appSupport
          .appendingPathComponent(appDir, isDirectory: true)
          .appendingPathComponent("Models", isDirectory: true)
          .appendingPathComponent(modelDirectoryName, isDirectory: true)
      )
    }
    for url in candidates {
      var isDir: ObjCBool = false
      if fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
        return url
      }
    }
    return nil
  }

  public static var isModelInstalled: Bool {
    discoverModelURL() != nil
  }

  public func invalidateCache() {
    cachedModel = nil
    cachedURL = nil
  }

  private func loadModel() throws -> MLModel? {
    guard let url = Self.discoverModelURL() else { return nil }
    if let cachedModel, cachedURL == url {
      return cachedModel
    }
    let config = MLModelConfiguration()
    // BiRefNet-Lite's Swin rank-5 window ops execute fastest and most accurately on Apple Silicon AMX CPU (~0.75s).
    config.computeUnits = .cpuOnly
    let model = try MLModel(contentsOf: url, configuration: config)
    cachedModel = model
    cachedURL = url
    return model
  }

  /// Predicts a full-resolution soft foreground alpha matte `[0, 1]` for straight RGBA8 bytes.
  /// Returns `nil` cleanly when the optional local model has not been installed yet.
  public func matte(rgba8 bytes: [UInt8], width: Int, height: Int) throws -> [Float]? {
    try Task.checkCancellation()
    guard width > 0, height > 0, bytes.count >= width * height * 4 else { return nil }
    guard let model = try loadModel() else { return nil }
    try Task.checkCancellation()

    let side = Self.side
    let plane = side * side
    let input = try MLMultiArray(shape: [1, 3, NSNumber(value: side), NSNumber(value: side)], dataType: .float32)
    let ptr = input.dataPointer.assumingMemoryBound(to: Float.self)
    let meanR: Float = 0.485, meanG: Float = 0.456, meanB: Float = 0.406
    let invStdR: Float = 1.0 / 0.229, invStdG: Float = 1.0 / 0.224, invStdB: Float = 1.0 / 0.225

    // Composite premultiplied over white before bilinear resize so transparent PNGs
    // (such as watercolor portraits) never bleed uninitialized RGB-under-alpha fringe.
    let scaleY = Float(height) / Float(side)
    let scaleX = Float(width) / Float(side)
    for y in 0..<side {
      if (y & 63) == 0 { try Task.checkCancellation() }
      let sy = (Float(y) + 0.5) * scaleY - 0.5
      let y0 = max(0, min(height - 1, Int(floor(sy))))
      let y1 = max(0, min(height - 1, y0 + 1))
      let fy = max(0, min(1, sy - Float(y0)))
      let row0 = y0 * width
      let row1 = y1 * width
      let dstRow = y * side
      for x in 0..<side {
        let sx = (Float(x) + 0.5) * scaleX - 0.5
        let x0 = max(0, min(width - 1, Int(floor(sx))))
        let x1 = max(0, min(width - 1, x0 + 1))
        let fx = max(0, min(1, sx - Float(x0)))

        @inline(__always)
        func sample(_ idx: Int) -> (Float, Float, Float) {
          let i = idx * 4
          let a = Float(bytes[i + 3]) * (1.0 / 255.0)
          let inv = 1.0 - a
          return (
            Float(bytes[i]) * (1.0 / 255.0) * a + inv,
            Float(bytes[i + 1]) * (1.0 / 255.0) * a + inv,
            Float(bytes[i + 2]) * (1.0 / 255.0) * a + inv
          )
        }

        let c00 = sample(row0 + x0)
        let c10 = sample(row0 + x1)
        let c01 = sample(row1 + x0)
        let c11 = sample(row1 + x1)
        let w00 = (1 - fx) * (1 - fy)
        let w10 = fx * (1 - fy)
        let w01 = (1 - fx) * fy
        let w11 = fx * fy
        let r = c00.0 * w00 + c10.0 * w10 + c01.0 * w01 + c11.0 * w11
        let g = c00.1 * w00 + c10.1 * w10 + c01.1 * w01 + c11.1 * w11
        let b = c00.2 * w00 + c10.2 * w10 + c01.2 * w01 + c11.2 * w11

        let pos = dstRow + x
        ptr[pos] = (r - meanR) * invStdR
        ptr[plane + pos] = (g - meanG) * invStdG
        ptr[2 * plane + pos] = (b - meanB) * invStdB
      }
    }

    try Task.checkCancellation()
    let provider = try MLDictionaryFeatureProvider(dictionary: ["image": input])
    let output = try model.prediction(from: provider)
    try Task.checkCancellation()

    guard let logits = output.featureValue(for: "mask_logits")?.multiArrayValue else {
      throw CraftError.unavailable("Local BiRefNet-Lite model did not return expected mask_logits tensor.")
    }
    let lptr = logits.dataPointer.assumingMemoryBound(to: Float.self)
    var probs1024 = [Float](repeating: 0, count: plane)
    for i in 0..<plane {
      let v = lptr[i]
      if v.isFinite {
        probs1024[i] = 1.0 / (1.0 + exp(-v))
      }
    }

    // Bilinear upsample/downsample from 1024x1024 back to native document dimensions
    var mask = [Float](repeating: 0, count: width * height)
    let invScaleY = Float(side) / Float(height)
    let invScaleX = Float(side) / Float(width)
    for y in 0..<height {
      if (y & 127) == 0 { try Task.checkCancellation() }
      let sy = (Float(y) + 0.5) * invScaleY - 0.5
      let y0 = max(0, min(side - 1, Int(floor(sy))))
      let y1 = max(0, min(side - 1, y0 + 1))
      let fy = max(0, min(1, sy - Float(y0)))
      let sRow0 = y0 * side
      let sRow1 = y1 * side
      let dRow = y * width
      for x in 0..<width {
        let sx = (Float(x) + 0.5) * invScaleX - 0.5
        let x0 = max(0, min(side - 1, Int(floor(sx))))
        let x1 = max(0, min(side - 1, x0 + 1))
        let fx = max(0, min(1, sx - Float(x0)))
        let p00 = probs1024[sRow0 + x0]
        let p10 = probs1024[sRow0 + x1]
        let p01 = probs1024[sRow1 + x0]
        let p11 = probs1024[sRow1 + x1]
        mask[dRow + x] = (p00 * (1 - fx) + p10 * fx) * (1 - fy) + (p01 * (1 - fx) + p11 * fx) * fy
      }
    }
    return mask
  }

  /// One-click local installer: downloads the official MIT-licensed BiRefNet-Lite CoreML package,
  /// compiles it via `MLModel.compileModel(at:)` (no Xcode required), and installs it into the
  /// shared Application Support Models folder.
  public static func downloadAndInstallModel(status: (@Sendable (String) -> Void)? = nil) async throws -> URL {
    let fm = FileManager.default
    let tempDir = fm.temporaryDirectory.appendingPathComponent("PhotatoBiRefNet-\(UUID().uuidString)", isDirectory: true)
    try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: tempDir) }

    status?("Downloading MIT BiRefNet-Lite (82 MB)…")
    let (downloadedURL, response) = try await URLSession.shared.download(from: downloadURL)
    if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
      throw CraftError.unavailable("Model download failed (HTTP \(http.statusCode)).")
    }
    let zipURL = tempDir.appendingPathComponent("BiRefNetLite.mlpackage.zip")
    try fm.moveItem(at: downloadedURL, to: zipURL)

    status?("Extracting CoreML package…")
    let extractDir = tempDir.appendingPathComponent("extracted", isDirectory: true)
    try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)
    let unzip = Process()
    unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
    unzip.arguments = ["-x", "-k", zipURL.path, extractDir.path]
    try unzip.run()
    unzip.waitUntilExit()
    guard unzip.terminationStatus == 0 else {
      throw CraftError.unavailable("Could not extract downloaded BiRefNet-Lite archive.")
    }

    let items = try fm.contentsOfDirectory(at: extractDir, includingPropertiesForKeys: nil)
    guard let mlpackageURL = items.first(where: { $0.pathExtension == "mlpackage" }) else {
      throw CraftError.unavailable("Downloaded archive did not contain an .mlpackage bundle.")
    }

    status?("Compiling CoreML model for this Mac…")
    let compiledTemp = try await MLModel.compileModel(at: mlpackageURL)
    let destDir = defaultInstallDirectory()
    try fm.createDirectory(at: destDir, withIntermediateDirectories: true)
    let destModel = destDir.appendingPathComponent(modelDirectoryName, isDirectory: true)
    if fm.fileExists(atPath: destModel.path) {
      try fm.removeItem(at: destModel)
    }
    try fm.copyItem(at: compiledTemp, to: destModel)
    for file in items where file.lastPathComponent.hasPrefix("LICENSE") || file.lastPathComponent == "NOTICE" {
      let target = destDir.appendingPathComponent(file.lastPathComponent)
      try? fm.removeItem(at: target)
      try? fm.copyItem(at: file, to: target)
    }
    await shared.invalidateCache()
    status?("Installed BiRefNet-Lite (MIT) CoreML model.")
    return destModel
  }
}
