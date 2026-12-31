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

    let copied = try copyLensfunXMLs(from: stageDir)
    guard copied > 0 else {
      throw NSError(domain: "OpenRawEcosystemManager", code: 2,
        userInfo: [NSLocalizedDescriptionKey: "No Lensfun XML packs found in archive"])
    }
    progress("Installed \(copied) Lensfun optics XML databases.")
    return copied
  }

  private static func copyLensfunXMLs(from stageDir: URL) throws -> Int {
    let fm = FileManager.default
    var copied = 0
    if let enumerator = fm.enumerator(at: stageDir, includingPropertiesForKeys: nil) {
      while let item = enumerator.nextObject() {
        guard let fileURL = item as? URL else { continue }
        if fileURL.pathExtension.lowercased() == "xml", fileURL.path.contains("/data/") {
          let dst = lensfunDirectory.appendingPathComponent(fileURL.lastPathComponent)
          try? fm.removeItem(at: dst)
          try fm.copyItem(at: fileURL, to: dst)
          copied += 1
        }
      }
    }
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

  /// Runs installed NAFNet (MIT) ONNX denoising on linear RGBA32F pixels when weights + local
  /// ONNX Runtime are present; returns `nil` cleanly so callers fall back to Metal GPU wavelet.
  public static func runONNXRawDenoiseF32(
    width w: Int,
    height h: Int,
    rgbaF32: [Float],
    denoiseAmount: Float
  ) -> [Float]? {
    let model = rawModelsDirectory.appendingPathComponent("nafnet_denoise.onnx")
    guard FileManager.default.fileExists(atPath: model.path), denoiseAmount > 0.1,
          w > 0, h > 0, rgbaF32.count >= w * h * 4 else { return nil }
    let fm = FileManager.default
    let stamp = UUID().uuidString
    let inURL = fm.temporaryDirectory.appendingPathComponent("photato_naf_in_\(stamp).f32")
    let outURL = fm.temporaryDirectory.appendingPathComponent("photato_naf_out_\(stamp).f32")
    defer {
      try? fm.removeItem(at: inURL)
      try? fm.removeItem(at: outURL)
    }
    let data = rgbaF32.withUnsafeBytes { Data($0) }
    guard (try? data.write(to: inURL)) != nil else { return nil }
    let script = """
    import sys, numpy as np, onnxruntime as ort
    model_p, in_p, out_p, w, h, mix = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]), int(sys.argv[5]), float(sys.argv[6])
    arr = np.fromfile(in_p, dtype=np.float32).reshape((h, w, 4))
    lin = np.clip(arr[..., :3], 0.0, 1.0)
    srgb = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.power(np.maximum(lin, 1e-8), 1.0/2.4) - 0.055).astype(np.float32)
    ph, pw = (16 - (h % 16)) % 16, (16 - (w % 16)) % 16
    pad = np.pad(srgb, ((0, ph), (0, pw), (0, 0)), mode="reflect")
    inp = pad.transpose(2, 0, 1)[None, ...]
    provs = [p for p in ("CoreMLExecutionProvider", "CPUExecutionProvider") if p in ort.get_available_providers()]
    sess = ort.InferenceSession(model_p, providers=provs or ["CPUExecutionProvider"])
    pred = np.clip(sess.run(None, {sess.get_inputs()[0].name: inp})[0][0].transpose(1, 2, 0)[:h, :w, :], 0.0, 1.0)
    pred_lin = np.where(pred <= 0.04045, pred / 12.92, np.power((pred + 0.055) / 1.055, 2.4)).astype(np.float32)
    out = arr.copy()
    out[..., :3] = np.maximum(0.0, arr[..., :3] * (1.0 - mix) + pred_lin * mix)
    out.astype(np.float32).tofile(out_p)
    """
    let mix = min(1.0, max(0.0, denoiseAmount / 100.0))
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    proc.arguments = ["python3", "-c", script, model.path, inURL.path, outURL.path, "\(w)", "\(h)", String(format: "%.4f", mix)]
    guard (try? proc.run()) != nil else { return nil }
    proc.waitUntilExit()
    guard proc.terminationStatus == 0, let outData = try? Data(contentsOf: outURL),
          outData.count == w * h * 4 * MemoryLayout<Float>.stride else { return nil }
    return outData.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
  }

  /// Runs installed Swin2SR 2x (Apache-2.0) ONNX Super-Resolution on linear RGBA32F pixels when
  /// weights + local ONNX Runtime are present; returns `nil` cleanly to fall back to Metal GPU 2x SR.
  public static func runONNXRawSuperRes2xF32(
    width sw: Int,
    height sh: Int,
    rgbaF32: [Float]
  ) -> [Float]? {
    let model = rawModelsDirectory.appendingPathComponent("swin2sr_x2_fp16.onnx")
    guard FileManager.default.fileExists(atPath: model.path),
          sw > 0, sh > 0, rgbaF32.count >= sw * sh * 4 else { return nil }
    let fm = FileManager.default
    let stamp = UUID().uuidString
    let inURL = fm.temporaryDirectory.appendingPathComponent("photato_sr_in_\(stamp).f32")
    let outURL = fm.temporaryDirectory.appendingPathComponent("photato_sr_out_\(stamp).f32")
    defer {
      try? fm.removeItem(at: inURL)
      try? fm.removeItem(at: outURL)
    }
    let data = rgbaF32.withUnsafeBytes { Data($0) }
    guard (try? data.write(to: inURL)) != nil else { return nil }
    let script = """
    import sys, numpy as np, onnxruntime as ort
    model_p, in_p, out_p, w, h = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]), int(sys.argv[5])
    arr = np.fromfile(in_p, dtype=np.float32).reshape((h, w, 4))
    lin = np.clip(arr[..., :3], 0.0, 1.0)
    srgb = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.power(np.maximum(lin, 1e-8), 1.0/2.4) - 0.055).astype(np.float32)
    ph, pw = (8 - (h % 8)) % 8, (8 - (w % 8)) % 8
    pad = np.pad(srgb, ((0, ph), (0, pw), (0, 0)), mode="reflect")
    inp = pad.transpose(2, 0, 1)[None, ...]
    provs = [p for p in ("CoreMLExecutionProvider", "CPUExecutionProvider") if p in ort.get_available_providers()]
    sess = ort.InferenceSession(model_p, providers=provs or ["CPUExecutionProvider"])
    pred = np.clip(sess.run(None, {sess.get_inputs()[0].name: inp})[0][0].transpose(1, 2, 0)[:h*2, :w*2, :], 0.0, 1.0)
    pred_lin = np.where(pred <= 0.04045, pred / 12.92, np.power((pred + 0.055) / 1.055, 2.4)).astype(np.float32)
    out = np.ones((h * 2, w * 2, 4), dtype=np.float32)
    out[..., :3] = pred_lin
    out.tofile(out_p)
    """
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    proc.arguments = ["python3", "-c", script, model.path, inURL.path, outURL.path, "\(sw)", "\(sh)"]
    guard (try? proc.run()) != nil else { return nil }
    proc.waitUntilExit()
    let dw = sw * 2, dh = sh * 2
    guard proc.terminationStatus == 0, let outData = try? Data(contentsOf: outURL),
          outData.count == dw * dh * 4 * MemoryLayout<Float>.stride else { return nil }
    return outData.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
  }
}
