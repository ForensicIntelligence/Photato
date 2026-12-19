import Darwin
import Foundation

// MARK: - Adobe Photoshop Filter SDK C ABI (`PIFilter.h` / `PITypes.h`)

public let kPSFilterSelectorAbout: Int16 = 0
public let kPSFilterSelectorParameters: Int16 = 1
public let kPSFilterSelectorPrepare: Int16 = 2
public let kPSFilterSelectorStart: Int16 = 3
public let kPSFilterSelectorContinue: Int16 = 4
public let kPSFilterSelectorFinish: Int16 = 5

public struct PSVPoint: Equatable, Sendable {
  public var v: Int16 = 0
  public var h: Int16 = 0
  public init(v: Int16 = 0, h: Int16 = 0) {
    self.v = v
    self.h = h
  }
}

public struct PSVRect: Equatable, Sendable {
  public var top: Int16 = 0
  public var left: Int16 = 0
  public var bottom: Int16 = 0
  public var right: Int16 = 0
  public var isEmpty: Bool { right <= left || bottom <= top }
  public init(top: Int16 = 0, left: Int16 = 0, bottom: Int16 = 0, right: Int16 = 0) {
    self.top = top
    self.left = left
    self.bottom = bottom
    self.right = right
  }
}

public struct PSFilterRecord {
  public var serialNumber: Int32 = 0
  public var abortProc: (@convention(c) () -> UInt8)? = nil
  public var progressProc: (@convention(c) (Int32, Int32) -> Void)? = nil
  public var parameters: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>? = nil
  public var imageSize: PSVPoint = PSVPoint()
  public var planes: Int16 = 4
  public var filterRect: PSVRect = PSVRect()
  public var background: (UInt8, UInt8, UInt8, UInt8) = (255, 255, 255, 255)
  public var foreground: (UInt8, UInt8, UInt8, UInt8) = (0, 0, 0, 255)
  public var maxSpace: Int32 = 256 * 1024 * 1024
  public var bufferSpace: Int32 = 0
  public var inRect: PSVRect = PSVRect()
  public var inLoPlane: Int16 = 0
  public var inHiPlane: Int16 = 3
  public var outRect: PSVRect = PSVRect()
  public var outLoPlane: Int16 = 0
  public var outHiPlane: Int16 = 3
  public var inData: UnsafeMutableRawPointer? = nil
  public var inRowBytes: Int32 = 0
  public var outData: UnsafeMutableRawPointer? = nil
  public var outRowBytes: Int32 = 0
  public var isFloating: UInt8 = 0
  public var haveMask: UInt8 = 0
  public var autoMask: UInt8 = 1
  public var _pad0: UInt8 = 0
  public var maskRect: PSVRect = PSVRect()
  public var maskData: UnsafeMutableRawPointer? = nil
  public var maskRowBytes: Int32 = 0
  public var backColor: (UInt8, UInt8, UInt8, UInt8) = (255, 255, 255, 255)
  public var foreColor: (UInt8, UInt8, UInt8, UInt8) = (0, 0, 0, 255)
  public var hostSig: UInt32 = 0x3842_494D  // '8BIM'
  public var imageMode: Int16 = 3  // RGB Color
  public var _pad1: Int16 = 0
  public var imageHRes: Int32 = 72 << 16
  public var imageVRes: Int32 = 72 << 16
  public var floatCoord: PSVPoint = PSVPoint()
  public var wholeSize: PSVPoint = PSVPoint()
  public var inPlaneBytes: Int32 = 1
  public var outPlaneBytes: Int32 = 1
}

public typealias PSFilterEntrypoint = @convention(c) (
  Int16,
  UnsafeMutableRawPointer,
  UnsafeMutablePointer<UnsafeMutableRawPointer?>,
  UnsafeMutablePointer<Int16>
) -> Void

// MARK: - Plugin Metadata & UXP Manifest

public struct PSUxpEntrypoint: Codable, Sendable {
  public var type: String?
  public var id: String?
}

public struct PSUxpManifest: Codable, Sendable {
  public var id: String?
  public var name: String?
  public var version: String?
  public var main: String?
  public var entrypoints: [PSUxpEntrypoint]?
}

public enum PhotoshopPluginKind: String, Codable, Sendable {
  case extendScript
  case uxp
  case adobe8bf
}

public struct PhotoshopPluginMetadata: Codable, Sendable, Identifiable {
  public var id: String
  public var name: String
  public var version: String
  public var kind: PhotoshopPluginKind
  public var path: String
  public var enabled: Bool
}

public struct PhotoshopPluginRunReport: Codable, Sendable {
  public var pluginName: String
  public var kind: PhotoshopPluginKind
  public var ok: Bool
  public var message: String
  public var scriptReport: PhotoshopScriptReport?
}

// MARK: - Photato Plugin Host (.8bf + UXP + .jsx)

public enum PhotoshopPluginHost {
  public static func defaultSearchDirectories() -> [URL] {
    let home = FileManager.default.homeDirectoryForCurrentUser
    return [
      home.appendingPathComponent("Library/Application Support/Photato/Plugins", isDirectory: true),
      home.appendingPathComponent("Library/Application Support/Russet/Plugins", isDirectory: true),
      home.appendingPathComponent(".photato/plugins", isDirectory: true),
      home.appendingPathComponent(".russet/plugins", isDirectory: true),
    ]
  }

  public static func discoverPlugins() -> [PhotoshopPluginMetadata] {
    var out: [PhotoshopPluginMetadata] = []
    let fm = FileManager.default
    for dir in defaultSearchDirectories() {
      guard let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
        continue
      }
      for url in entries {
        if let meta = try? inspectPlugin(at: url) {
          out.append(meta)
        }
      }
    }
    return out
  }

  public static func inspectPlugin(at url: URL) throws -> PhotoshopPluginMetadata {
    var isDir: ObjCBool = false
    FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
    if isDir.boolValue {
      let manifestURL = url.appendingPathComponent("manifest.json")
      if FileManager.default.fileExists(atPath: manifestURL.path) {
        let data = try Data(contentsOf: manifestURL)
        let mf = try JSONDecoder().decode(PSUxpManifest.self, from: data)
        return PhotoshopPluginMetadata(
          id: mf.id ?? url.path,
          name: mf.name ?? url.lastPathComponent,
          version: mf.version ?? "1.0.0",
          kind: .uxp,
          path: url.path,
          enabled: true
        )
      }
      if url.pathExtension.lowercased() == "plugin" {
        return PhotoshopPluginMetadata(
          id: url.path,
          name: url.deletingPathExtension().lastPathComponent,
          version: "1.0.0",
          kind: .adobe8bf,
          path: url.path,
          enabled: true
        )
      }
    }

    let ext = url.pathExtension.lowercased()
    if ext == "json" && url.lastPathComponent == "manifest.json" {
      return try inspectPlugin(at: url.deletingLastPathComponent())
    }
    let kind: PhotoshopPluginKind
    switch ext {
    case "jsx", "js": kind = .extendScript
    case "8bf", "plugin", "dylib": kind = .adobe8bf
    default:
      throw CraftError.unsupported("Unsupported plugin file '\(url.lastPathComponent)'.")
    }
    return PhotoshopPluginMetadata(
      id: url.path,
      name: url.deletingPathExtension().lastPathComponent,
      version: "1.0.0",
      kind: kind,
      path: url.path,
      enabled: true
    )
  }

  public static func runPlugin(
    at url: URL,
    on document: inout CraftDocument
  ) throws -> PhotoshopPluginRunReport {
    let meta = try inspectPlugin(at: url)
    switch meta.kind {
    case .extendScript:
      let src = try String(contentsOf: url, encoding: .utf8)
      let rep = PhotoshopScriptingEngine.run(script: src, on: &document)
      return PhotoshopPluginRunReport(
        pluginName: meta.name,
        kind: .extendScript,
        ok: rep.ok,
        message: rep.error ?? "ExtendScript '\(meta.name)' completed (\(rep.actionsExecuted) actions).",
        scriptReport: rep
      )
    case .uxp:
      let folder = URL(fileURLWithPath: meta.path, isDirectory: true)
      let manifestData = try Data(contentsOf: folder.appendingPathComponent("manifest.json"))
      let mf = try JSONDecoder().decode(PSUxpManifest.self, from: manifestData)
      let entryFile = (mf.main?.isEmpty == false) ? mf.main! : "index.js"
      let entryURL = folder.appendingPathComponent(entryFile)
      let rawEntry = try String(contentsOf: entryURL, encoding: .utf8)
      let src = extractUxpScriptSource(rawEntry: rawEntry, entryURL: entryURL, pluginRoot: folder)
      let rep = PhotoshopScriptingEngine.run(script: src, on: &document)
      return PhotoshopPluginRunReport(
        pluginName: meta.name,
        kind: .uxp,
        ok: rep.ok,
        message: rep.error ?? "UXP plugin '\(meta.name)' completed (\(rep.actionsExecuted) batchPlay actions).",
        scriptReport: rep
      )
    case .adobe8bf:
      try executeNative8bfFile(at: URL(fileURLWithPath: meta.path), on: &document)
      return PhotoshopPluginRunReport(
        pluginName: meta.name,
        kind: .adobe8bf,
        ok: true,
        message: "Executed Adobe .8bf Filter '\(meta.name)'.",
        scriptReport: nil
      )
    }
  }

  /// Extracts external `<script src="...">` files and inline `<script>...</script>` blocks when a UXP plugin's `main` is an `.html` file.
  public static func extractUxpScriptSource(rawEntry: String, entryURL: URL, pluginRoot: URL) -> String {
    let ext = entryURL.pathExtension.lowercased()
    guard ext == "html" || ext == "htm" else { return rawEntry }
    var chunks: [String] = []
    let lower = rawEntry.lowercased()
    var cursor = lower.startIndex
    while let tagRange = lower.range(of: "<script", range: cursor..<lower.endIndex) {
      guard let gtRange = lower.range(of: ">", range: tagRange.upperBound..<lower.endIndex) else {
        break
      }
      let attrsStart = rawEntry.index(rawEntry.startIndex, offsetBy: lower.distance(from: lower.startIndex, to: tagRange.upperBound))
      let attrsEnd = rawEntry.index(rawEntry.startIndex, offsetBy: lower.distance(from: lower.startIndex, to: gtRange.lowerBound))
      let attrs = String(rawEntry[attrsStart..<attrsEnd])
      guard let closeRange = lower.range(of: "</script>", range: gtRange.upperBound..<lower.endIndex) else {
        break
      }
      let bodyStart = rawEntry.index(rawEntry.startIndex, offsetBy: lower.distance(from: lower.startIndex, to: gtRange.upperBound))
      let bodyEnd = rawEntry.index(rawEntry.startIndex, offsetBy: lower.distance(from: lower.startIndex, to: closeRange.lowerBound))
      let body = String(rawEntry[bodyStart..<bodyEnd]).trimmingCharacters(in: .whitespacesAndNewlines)

      let attrsLow = attrs.lowercased()
      if let srcRange = attrsLow.range(of: "src=") {
        let afterEqIdx = attrs.index(attrs.startIndex, offsetBy: attrsLow.distance(from: attrsLow.startIndex, to: srcRange.upperBound))
        let rest = attrs[afterEqIdx...].drop(while: { $0 == " " || $0 == "\t" })
        if let quote = rest.first, quote == "\"" || quote == "'" {
          let afterQuote = rest.dropFirst()
          if let endQuote = afterQuote.firstIndex(of: quote) {
            let rel = String(afterQuote[..<endQuote])
            let jsURL = pluginRoot.appendingPathComponent(rel)
            if let external = try? String(contentsOf: jsURL, encoding: .utf8) {
              chunks.append(external)
            }
          }
        }
      }
      if !body.isEmpty {
        chunks.append(body)
      }
      cursor = closeRange.upperBound
    }
    if chunks.isEmpty {
      let fallback = pluginRoot.appendingPathComponent("index.js")
      if let js = try? String(contentsOf: fallback, encoding: .utf8) {
        return js
      }
    }
    return chunks.joined(separator: "\n")
  }

  public static func executeNative8bfFile(
    at url: URL,
    on document: inout CraftDocument
  ) throws {
    let binaryURL = try resolve8bfBinary(at: url)
    guard let handle = dlopen(binaryURL.path, RTLD_NOW | RTLD_LOCAL) else {
      let reason = dlerror().map { String(cString: $0) } ?? "incompatible architecture or missing dependency"
      throw CraftError.unsupported(
        "Failed to load native .8bf plugin '\(binaryURL.lastPathComponent)': \(reason)"
      )
    }
    defer { dlclose(handle) }

    var symbolPtr: UnsafeMutableRawPointer?
    for name in ["ENTRYPOINT", "PluginMain", "FILTERMAIN", "FilterMain", "main"] {
      if let p = dlsym(handle, name) {
        symbolPtr = p
        break
      }
    }
    guard let rawSym = symbolPtr else {
      throw CraftError.unsupported(
        "Loaded '\(binaryURL.lastPathComponent)', but no Photoshop Filter SDK entrypoint (ENTRYPOINT / PluginMain / FilterMain) was found."
      )
    }
    let entry = unsafeBitCast(rawSym, to: PSFilterEntrypoint.self)
    try executeFilterEntrypointInProcess(entry, on: &document)
  }

  /// Executes a native C-ABI Adobe Photoshop `FilterRecord` entrypoint directly on `document`'s active raster layer.
  public static func executeFilterEntrypointInProcess(
    _ entrypoint: PSFilterEntrypoint,
    on document: inout CraftDocument
  ) throws {
    let activeID = document.activeLayerID ?? document.layers.last?.id
    guard let lid = activeID,
      let pos = document.layers.firstIndex(where: { $0.id == lid }),
      case .raster(let surface) = document.layers[pos].content
    else {
      throw CraftError.invalid("Active layer is not a raster layer.")
    }

    let w = surface.width
    let h = surface.height
    let w16 = Int16(min(w, Int(Int16.max)))
    let h16 = Int16(min(h, Int(Int16.max)))
    let srcData = try surface.rgbaData(depth: .u8, colorEncoding: .sRGB)
    let srcRGBA = [UInt8](srcData)
    var dstRGBA = srcRGBA

    var rec = PSFilterRecord()
    rec.imageSize = PSVPoint(v: h16, h: w16)
    rec.wholeSize = PSVPoint(v: h16, h: w16)
    rec.filterRect = PSVRect(top: 0, left: 0, bottom: h16, right: w16)
    rec.planes = 4
    rec.imageHRes = Int32(document.pixelsPerInch) << 16
    rec.imageVRes = Int32(document.pixelsPerInch) << 16

    var pluginData: UnsafeMutableRawPointer? = nil
    var result: Int16 = 0

    try withUnsafeMutablePointer(to: &rec) { recPtr in
      let rawRec = UnsafeMutableRawPointer(recPtr)

      entrypoint(kPSFilterSelectorPrepare, rawRec, &pluginData, &result)
      guard result == 0 else {
        throw CraftError.invalid(".8bf Filter Prepare returned error \(result).")
      }

      entrypoint(kPSFilterSelectorStart, rawRec, &pluginData, &result)
      guard result == 0 else {
        throw CraftError.invalid(".8bf Filter Start returned error \(result).")
      }

      var iters = 0
      while (!recPtr.pointee.inRect.isEmpty || !recPtr.pointee.outRect.isEmpty) && iters < 4096 {
        iters += 1
        let inR = recPtr.pointee.inRect
        let outR = recPtr.pointee.outRect
        let inLo = max(0, min(3, Int(recPtr.pointee.inLoPlane)))
        let inHi = max(inLo, min(3, Int(recPtr.pointee.inHiPlane)))
        let inPlanes = inHi - inLo + 1
        let outLo = max(0, min(3, Int(recPtr.pointee.outLoPlane)))
        let outHi = max(outLo, min(3, Int(recPtr.pointee.outHiPlane)))
        let outPlanes = outHi - outLo + 1

        var inBuf: [UInt8] = []
        if !inR.isEmpty {
          let rw = Int(inR.right - inR.left)
          let rh = Int(inR.bottom - inR.top)
          let rowBytes = rw * inPlanes
          inBuf = [UInt8](repeating: 0, count: rowBytes * rh)
          for dy in 0..<rh {
            let sy = max(0, min(h - 1, Int(inR.top) + dy))
            for dx in 0..<rw {
              let sx = max(0, min(w - 1, Int(inR.left) + dx))
              let si = (sy * w + sx) * 4
              let di = dy * rowBytes + dx * inPlanes
              for p in 0..<inPlanes {
                inBuf[di + p] = srcRGBA[si + inLo + p]
              }
            }
          }
          recPtr.pointee.inRowBytes = Int32(rowBytes)
        } else {
          recPtr.pointee.inRowBytes = 0
        }

        var outBuf: [UInt8] = []
        let outRW = outR.isEmpty ? 0 : Int(outR.right - outR.left)
        let outRH = outR.isEmpty ? 0 : Int(outR.bottom - outR.top)
        let outRowBytes = outRW * outPlanes
        if !outR.isEmpty {
          outBuf = [UInt8](repeating: 0, count: outRowBytes * outRH)
          recPtr.pointee.outRowBytes = Int32(outRowBytes)
        } else {
          recPtr.pointee.outRowBytes = 0
        }

        inBuf.withUnsafeMutableBytes { inPtr in
          outBuf.withUnsafeMutableBytes { outPtr in
            recPtr.pointee.inData = inR.isEmpty ? nil : inPtr.baseAddress
            recPtr.pointee.outData = outR.isEmpty ? nil : outPtr.baseAddress
            entrypoint(kPSFilterSelectorContinue, rawRec, &pluginData, &result)
          }
        }

        if !outR.isEmpty {
          for dy in 0..<outRH {
            let sy = Int(outR.top) + dy
            guard sy >= 0 && sy < h else { continue }
            for dx in 0..<outRW {
              let sx = Int(outR.left) + dx
              guard sx >= 0 && sx < w else { continue }
              let si = dy * outRowBytes + dx * outPlanes
              let di = (sy * w + sx) * 4
              for p in 0..<outPlanes {
                dstRGBA[di + outLo + p] = outBuf[si + p]
              }
            }
          }
        }

        guard result == 0 else {
          throw CraftError.invalid(".8bf Filter Continue returned error \(result).")
        }
      }

      entrypoint(kPSFilterSelectorFinish, rawRec, &pluginData, &result)
      guard result == 0 else {
        throw CraftError.invalid(".8bf Filter Finish returned error \(result).")
      }
    }

    var nextSurface = try Surface(width: w, height: h, depth: surface.depth)
    for y in 0..<h {
      for x in 0..<w {
        let i = (y * w + x) * 4
        nextSurface.setPixel(
          x: x,
          y: y,
          Pixel(
            Float(dstRGBA[i]) / 255.0,
            Float(dstRGBA[i + 1]) / 255.0,
            Float(dstRGBA[i + 2]) / 255.0,
            Float(dstRGBA[i + 3]) / 255.0
          )
        )
      }
    }
    document.layers[pos].content = .raster(nextSurface)
  }

  private static func resolve8bfBinary(at url: URL) throws -> URL {
    var isDir: ObjCBool = false
    guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else {
      throw CraftError.invalid("Plugin file not found at '\(url.path)'.")
    }
    if !isDir.boolValue { return url }
    let macOSDir = url.appendingPathComponent("Contents/MacOS", isDirectory: true)
    if let entries = try? FileManager.default.contentsOfDirectory(at: macOSDir, includingPropertiesForKeys: nil),
      let first = entries.first
    {
      return first
    }
    throw CraftError.invalid("Plugin bundle '\(url.lastPathComponent)' has no Contents/MacOS executable.")
  }
}
