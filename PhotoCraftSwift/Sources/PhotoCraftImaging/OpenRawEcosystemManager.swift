import Foundation

/// Opt-in Open Lensfun Camera/Lens Optics Database Downloader and Open-Weights Neural RAW Enhance
/// Model Manager (NAFNet MIT + Swin2SR Apache-2.0), sharing the exact same Application Support
/// directories as Russet (`~/Library/Application Support/ForensicIntelligence/`).
public enum OpenRawEcosystemManager {
  public static let lensfunArchiveURL = URL(
    string: "https://codeload.github.com/lensfun/lensfun/tar.gz/refs/heads/master"
  )!
  public static let nafnetDenoiseURL = URL(
    string: "https://huggingface.co/kurzemnieks/nafnet-gopro-onnx/resolve/main/nafnet_gopro_width64.onnx"
  )!
  public static let swin2sr2xURL = URL(
    string: "https://huggingface.co/Xenova/swin2SR-classical-sr-x2-64/resolve/main/onnx/model_fp16.onnx"
  )!

  private static var sharedRoot: URL {
    let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
    return appSupport.appendingPathComponent("ForensicIntelligence", isDirectory: true)
  }

  public static var lensfunDirectory: URL {
    sharedRoot
      .appendingPathComponent("LensProfiles", isDirectory: true)
      .appendingPathComponent("lensfun", isDirectory: true)
  }

  public static var rawModelsDirectory: URL {
    sharedRoot
      .appendingPathComponent("Models", isDirectory: true)
      .appendingPathComponent("raw_enhance", isDirectory: true)
  }

  public static var installedLensfunXMLCount: Int {
    guard let items = try? FileManager.default.contentsOfDirectory(at: lensfunDirectory, includingPropertiesForKeys: nil) else {
      return 0
    }
    return items.filter { $0.pathExtension.lowercased() == "xml" }.count
  }

  public static var isNeuralRawDenoiseInstalled: Bool {
    FileManager.default.fileExists(atPath: rawModelsDirectory.appendingPathComponent("nafnet_denoise.onnx").path)
  }

  public static var isNeuralRawSuperResInstalled: Bool {
    FileManager.default.fileExists(atPath: rawModelsDirectory.appendingPathComponent("swin2sr_x2_fp16.onnx").path)
  }

  public static var areNeuralRawModelsInstalled: Bool {
    isNeuralRawDenoiseInstalled && isNeuralRawSuperResInstalled
  }

  /// Downloads and extracts the upstream Lensfun XML camera/lens database into `lensfunDirectory`.
  public static func downloadAndInstallLensfunDatabase(
    progress: @escaping @Sendable (String) -> Void
  ) async throws -> Int {
    let fm = FileManager.default
    try fm.createDirectory(at: lensfunDirectory, withIntermediateDirectories: true)
    progress("Downloading open Lensfun optics database…")
    let (tmpTar, response) = try await URLSession.shared.download(from: lensfunArchiveURL)
    if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
      throw NSError(domain: "OpenRawEcosystemManager", code: http.statusCode,
        userInfo: [NSLocalizedDescriptionKey: "Lensfun download HTTP \(http.statusCode)"])
    }
    let stageDir = fm.temporaryDirectory.appendingPathComponent("lensfun_extract_\(UUID().uuidString)", isDirectory: true)
    try fm.createDirectory(at: stageDir, withIntermediateDirectories: true)
    defer {
      try? fm.removeItem(at: tmpTar)
      try? fm.removeItem(at: stageDir)
    }
    progress("Extracting Lensfun camera & lens XML packs…")
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
    proc.arguments = ["-xzf", tmpTar.path, "-C", stageDir.path]
    try proc.run()
    proc.waitUntilExit()
    guard proc.terminationStatus == 0 else {
      throw NSError(domain: "OpenRawEcosystemManager", code: Int(proc.terminationStatus),
        userInfo: [NSLocalizedDescriptionKey: "Failed to extract Lensfun archive"])
    }

    var copied = 0
    if let enumerator = fm.enumerator(at: stageDir, includingPropertiesForKeys: nil) {
      for case let fileURL as URL in enumerator {
        if fileURL.pathExtension.lowercased() == "xml", fileURL.path.contains("/data/") {
          let dst = lensfunDirectory.appendingPathComponent(fileURL.lastPathComponent)
          try? fm.removeItem(at: dst)
          try fm.copyItem(at: fileURL, to: dst)
          copied += 1
        }
      }
    }
    guard copied > 0 else {
      throw NSError(domain: "OpenRawEcosystemManager", code: 2,
        userInfo: [NSLocalizedDescriptionKey: "No Lensfun XML packs found in archive"])
    }
    progress("Installed \(copied) Lensfun optics XML databases.")
    return copied
  }

  /// Searches installed Lensfun XML files for a lens matching `query` (e.g. "RF 24-70mm").
  public static func findInstalledLensfunProfile(matching query: String) -> OpenLensOpticsProfile? {
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !q.isEmpty,
          let items = try? FileManager.default.contentsOfDirectory(at: lensfunDirectory, includingPropertiesForKeys: nil) else {
      return nil
    }
    for url in items where url.pathExtension.lowercased() == "xml" {
      guard let xml = try? String(contentsOf: url, encoding: .utf8) else { continue }
      let lower = xml.lowercased()
      var searchStart = lower.startIndex
      while let openRange = lower.range(of: "<lens>", range: searchStart..<lower.endIndex),
            let closeRange = lower.range(of: "</lens>", range: openRange.lowerBound..<lower.endIndex) {
        let blockRange = openRange.lowerBound..<closeRange.upperBound
        if lower[blockRange].contains(q) {
          let slice = String(xml[blockRange])
          if let parsed = OpenLensOpticsProfile.parseLensfun(slice) {
            return parsed
          }
        }
        searchStart = closeRange.upperBound
      }
    }
    return nil
  }

  /// Downloads optional MIT/Apache-2.0 open-weights neural RAW restoration models into `rawModelsDirectory`.
  public static func downloadAndInstallNeuralRawModels(
    progress: @escaping @Sendable (String) -> Void
  ) async throws {
    let fm = FileManager.default
    try fm.createDirectory(at: rawModelsDirectory, withIntermediateDirectories: true)

    let nafDst = rawModelsDirectory.appendingPathComponent("nafnet_denoise.onnx")
    if !fm.fileExists(atPath: nafDst.path) {
      progress("Downloading NAFNet (MIT) RAW Denoise ONNX…")
      let (tmp, resp) = try await URLSession.shared.download(from: nafnetDenoiseURL)
      if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
        throw NSError(domain: "OpenRawEcosystemManager", code: http.statusCode,
          userInfo: [NSLocalizedDescriptionKey: "NAFNet download HTTP \(http.statusCode)"])
      }
      try? fm.removeItem(at: nafDst)
      try fm.moveItem(at: tmp, to: nafDst)
    }

    let srDst = rawModelsDirectory.appendingPathComponent("swin2sr_x2_fp16.onnx")
    if !fm.fileExists(atPath: srDst.path) {
      progress("Downloading Swin2SR 2x (Apache-2.0) Super-Res ONNX…")
      let (tmp, resp) = try await URLSession.shared.download(from: swin2sr2xURL)
      if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
        throw NSError(domain: "OpenRawEcosystemManager", code: http.statusCode,
          userInfo: [NSLocalizedDescriptionKey: "Swin2SR download HTTP \(http.statusCode)"])
      }
      try? fm.removeItem(at: srDst)
      try fm.moveItem(at: tmp, to: srDst)
    }
    progress("Installed NAFNet (MIT) + Swin2SR 2x (Apache-2.0) RAW Enhance models.")
  }
}
