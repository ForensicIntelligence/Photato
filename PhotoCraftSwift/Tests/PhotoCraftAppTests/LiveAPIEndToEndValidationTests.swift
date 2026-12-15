import AppKit
import Foundation
import Network
import PhotoCraftCore
import PhotoCraftImaging
import XCTest

@testable import PhotoCraft

/// Track #4: Live end-to-end HTTP validation covering Photato's native `/v1` API,
/// Adobe Photoshop API v2 (`/v2/*`) compatibility layer, `X-Photato-Engine-Mode`
/// propagation across detached workers, strict-CSP Web Studios, and bit-exact pixel
/// parity against Photato's calibrated Photoshop 27.2.0 engine.
///
/// Uses real loopback TCP sockets (`NWListener`) for BOTH Photato's HTTP server and
/// an isolated asset fixture server fetched by `NativeAdobeResourceTransport` — zero
/// mocked HTTP or resource transports.
final class LiveAPIEndToEndValidationTests: XCTestCase {

  // MARK: - Real Loopback HTTP Asset Fixture Server

  private final class LoopbackFixtureServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "photato.test.loopback.fixtures")
    private let assets: [String: (contentType: String, body: Data)]
    private(set) var port: UInt16 = 0

    init(assets: [String: (contentType: String, body: Data)]) throws {
      self.assets = assets
      let params = NWParameters.tcp
      params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
      self.listener = try NWListener(using: params)
    }

    private var readyResumed = false

    func start() async throws -> String {
      try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
        listener.stateUpdateHandler = { [weak self] state in
          guard let self, !self.readyResumed else { return }
          switch state {
          case .ready:
            self.readyResumed = true
            self.port = self.listener.port?.rawValue ?? 0
            cont.resume()
          case .failed(let err):
            self.readyResumed = true
            cont.resume(throwing: err)
          default:
            break
          }
        }
        listener.newConnectionHandler = { [weak self] conn in
          self?.handle(conn)
        }
        listener.start(queue: queue)
      }
      return "http://127.0.0.1:\(port)"
    }

    func stop() {
      listener.cancel()
    }

    private func handle(_ conn: NWConnection) {
      conn.start(queue: queue)
      conn.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, _, _ in
        guard let self else { conn.cancel(); return }
        let raw = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        let firstLine = raw.components(separatedBy: "\r\n").first ?? ""
        let parts = firstLine.split(separator: " ")
        let path = parts.count >= 2 ? String(parts[1]) : "/"
        let response: Data
        if let item = self.assets[path] {
          let header =
            "HTTP/1.1 200 OK\r\nContent-Type: \(item.contentType)\r\nContent-Length: \(item.body.count)\r\nConnection: close\r\n\r\n"
          response = Data(header.utf8) + item.body
        } else {
          let body = Data("Not Found".utf8)
          let header =
            "HTTP/1.1 404 Not Found\r\nContent-Type: text/plain\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
          response = Data(header.utf8) + body
        }
        conn.send(content: response, completion: .contentProcessed { _ in
          conn.cancel()
        })
      }
    }
  }

  private struct DeterministicForeground: ForegroundDetecting {
    func mask(for image: Surface) async throws -> SelectionMask {
      let x0 = max(1, image.width / 4)
      let y0 = max(1, image.height / 4)
      let w = max(1, image.width / 2)
      let h = max(1, image.height / 2)
      return try .make(.rectangle(.init(x: x0, y: y0, width: w, height: h)),
        width: image.width, height: image.height, antiAlias: false)
    }
  }

  // MARK: - Fixture Builders

  private func makeRichDocument(width: Int = 32, height: Int = 32, depth: PixelDepth = .u8) throws -> CraftDocument {
    var surface = try Surface(width: width, height: height, depth: depth, fill: .clear)
    for y in 0..<height {
      for x in 0..<width {
        let fx = Float(x) / Float(max(1, width - 1))
        let fy = Float(y) / Float(max(1, height - 1))
        let isCenter = abs(x - width / 2) < width / 4 && abs(y - height / 2) < height / 4
        let r: Float = isCenter ? min(1, 0.85 * fx + 0.12) : (0.15 + 0.55 * fx)
        let g: Float = isCenter ? min(1, 0.35 + 0.50 * fy) : (0.20 + 0.45 * fy)
        let b: Float = isCenter ? 0.18 : (0.82 - 0.50 * fx)
        surface.setPixel(x: x, y: y, Pixel(r, g, b, 1))
      }
    }
    var doc = try CraftDocument(width: width, height: height, depth: depth, name: "LiveValidation")
    doc.layers = [Layer(name: "Subject", content: .raster(surface))]
    doc.activeLayerID = doc.layers[0].id
    return doc
  }

  private func makeTwoLayerDocument(width: Int = 24, height: Int = 24) throws -> CraftDocument {
    var base = try Surface(width: width, height: height, depth: .u8, fill: .clear)
    var top = try Surface(width: width, height: height, depth: .u8, fill: .clear)
    for y in 0..<height {
      for x in 0..<width {
        let fx = Float(x) / Float(width - 1)
        let fy = Float(y) / Float(height - 1)
        base.setPixel(x: x, y: y, Pixel(0.18 + 0.65 * fx, 0.25 + 0.55 * fy, 0.72 - 0.35 * fx, 1))
        if x >= 4 && x < width - 4 && y >= 4 && y < height - 4 {
          top.setPixel(x: x, y: y, Pixel(0.92, 0.42, 0.18, 0.9))
        }
      }
    }
    var doc = try CraftDocument(width: width, height: height, depth: .u8, name: "MultiLayer")
    let l0 = Layer(name: "Backdrop", content: .raster(base))
    let l1 = Layer(name: "Hero", content: .raster(top))
    doc.layers = [l0, l1]
    doc.activeLayerID = l1.id
    return doc
  }

  @MainActor private func rawRequest(
    _ service: AutomationService,
    method: String = "GET",
    path: String,
    bodyData: Data? = nil,
    headers: [String: String] = [:],
    authenticate: Bool = true,
    timeout: TimeInterval = 15
  ) async throws -> (HTTPURLResponse, Data) {
    var req = URLRequest(url: try XCTUnwrap(URL(string: try XCTUnwrap(service.endpoint) + path)))
    req.httpMethod = method
    req.timeoutInterval = timeout
    if authenticate {
      req.setValue("Bearer " + (service.token ?? ""), forHTTPHeaderField: "Authorization")
    }
    req.httpBody = bodyData
    for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
    let (data, response) = try await URLSession.shared.data(for: req)
    return (try XCTUnwrap(response as? HTTPURLResponse), data)
  }

  @MainActor private func pollJob(
    _ service: AutomationService,
    statusPath: String,
    headers: [String: String] = [:]
  ) async throws -> [String: Any] {
    for _ in 0..<250 {
      let (resp, data) = try await rawRequest(service, path: statusPath, headers: headers)
      XCTAssertEqual(resp.statusCode, 200)
      let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
      let status = try XCTUnwrap(json["status"] as? String)
      if status == "succeeded" || status == "failed" {
        return json
      }
      try await Task.sleep(for: .milliseconds(25))
    }
    XCTFail("Timed out polling \(statusPath)")
    return [:]
  }

  private func extractAssetPath(_ urlString: String, endpoint: String) throws -> String {
    XCTAssertTrue(urlString.hasPrefix(endpoint), "Expected \(urlString) to start with \(endpoint)")
    return String(urlString.dropFirst(endpoint.count))
  }

  // MARK: - Pillar 1: Web Studios, Strict CSP & Capabilities

  @MainActor func testPillar1WebStudiosStrictCSPAndCapabilities() async throws {
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, _ in
      let publicAssets: [(path: String, mimePrefix: String)] = [
        ("/", "text/html"),
        ("/index.html", "text/html"),
        ("/photato-api-studio.html", "text/html"),
        ("/photato-studio.js", "text/javascript"),
        ("/adobe-api-studio.html", "text/html"),
        ("/adobe-studio.js", "text/javascript"),
        ("/studio.css", "text/css"),
      ]
      for item in publicAssets {
        let (resp, data) = try await rawRequest(service, path: item.path, authenticate: false)
        XCTAssertEqual(resp.statusCode, 200, item.path)
        XCTAssertTrue(
          (resp.value(forHTTPHeaderField: "Content-Type") ?? "").hasPrefix(item.mimePrefix),
          "Unexpected Content-Type for \(item.path)"
        )
        let csp = resp.value(forHTTPHeaderField: "Content-Security-Policy") ?? ""
        XCTAssertTrue(csp.contains("script-src 'self'"), "Missing strict script-src on \(item.path)")
        XCTAssertTrue(csp.contains("style-src 'self'"), "Missing strict style-src on \(item.path)")
        let body = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(body.contains(service.token ?? "missing"), "Token leaked on \(item.path)")
        if item.mimePrefix == "text/html" {
          XCTAssertFalse(body.contains("<script>"), "Inline <script> violates CSP on \(item.path)")
          XCTAssertFalse(body.contains("style=\""), "Inline style= violates CSP on \(item.path)")
        }
      }

      // Capabilities default & X-Photato-Engine-Mode switching
      let (capResp, capData) = try await rawRequest(service, path: "/v1/capabilities")
      XCTAssertEqual(capResp.statusCode, 200)
      let cap = try XCTUnwrap(JSONSerialization.jsonObject(with: capData) as? [String: Any])
      let cmds = try XCTUnwrap(cap["commands"] as? [[String: Any]])
      XCTAssertEqual(cmds.count, AutomationTests.expectedCommandCount)
      let names = Set(cmds.compactMap { $0["command"] as? String })
      for expected in ["layer.blendMode", "layer.delete", "layer.duplicate", "layer.clipping", "layers.arrange", "layer.brightnessContrast", "layer.matting", "edit.fade"] {
        XCTAssertTrue(names.contains(expected), "Missing /v1 capability \(expected)")
      }
      let ep = try XCTUnwrap(cap["enginePrecision"] as? [String: Any])
      XCTAssertEqual(ep["calibratedSurfaceCount"] as? Int, 78)
      XCTAssertEqual(ep["requestHeader"] as? String, "X-Photato-Engine-Mode")

      for mode in PhotoshopEngineMode.allCases {
        let (mResp, mData) = try await rawRequest(
          service, path: "/v1/capabilities", headers: ["X-Photato-Engine-Mode": mode.rawValue]
        )
        XCTAssertEqual(mResp.statusCode, 200)
        let mCap = try XCTUnwrap(JSONSerialization.jsonObject(with: mData) as? [String: Any])
        let mEP = try XCTUnwrap(mCap["enginePrecision"] as? [String: Any])
        XCTAssertEqual(mEP["mode"] as? String, mode.rawValue)
      }

      // Unknown engine mode must fail with 400
      let (badModeResp, _) = try await rawRequest(
        service, path: "/v1/capabilities", headers: ["X-Photato-Engine-Mode": "bogusMode"]
      )
      XCTAssertEqual(badModeResp.statusCode, 400)
    }
  }

  // MARK: - Pillar 2 & 3 & 4: Full Live /v1 Lifecycle, Engine-Mode Propagation & Calibrated Pixel Parity

  @MainActor func testPillar2To4LiveV1LifecycleEngineModeAndBitExactCalibration() async throws {
    let helper = AutomationTests()
    try await helper.withService(pressedMouseButtons: { 0 }) { service, _ in
      service.setDocumentTransfersEnabled(true)

      // 1. Import RGB8 PNG over live HTTP
      let rgb8Doc = try makeRichDocument(width: 24, height: 24, depth: .u8)
      let pngIn = try DocumentIO.encode(rgb8Doc, format: .png)
      let (impResp, impData) = try await rawRequest(
        service, method: "POST", path: "/v1/documents/import", bodyData: pngIn,
        headers: ["Content-Type": "image/png", "X-Photato-Filename": "live-rgb8.png"]
      )
      XCTAssertEqual(impResp.statusCode, 201)
      let imported = try XCTUnwrap(JSONSerialization.jsonObject(with: impData) as? [String: Any])
      let docID = try XCTUnwrap(imported["id"] as? String)
      var rev = try XCTUnwrap(imported["revision"] as? String)
      let baseLayerID = try XCTUnwrap(((imported["layers"] as? [[String: Any]])?.first)?["id"] as? String)

      @MainActor func runCmd(
        _ name: String,
        _ params: [String: Any] = [:],
        headers: [String: String] = [:],
        expectedStatus: Int = 200
      ) async throws -> [String: Any] {
        var hdrs = headers
        hdrs["Content-Type"] = "application/json"
        let payload: [String: Any] = ["command": name, "revision": rev, "parameters": params]
        let body = try JSONSerialization.data(withJSONObject: payload)
        let (resp, data) = try await rawRequest(
          service, method: "POST", path: "/v1/documents/\(docID)/commands",
          bodyData: body, headers: hdrs
        )
        XCTAssertEqual(resp.statusCode, expectedStatus, "\(name): \(String(decoding: data, as: UTF8.self))")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        if expectedStatus == 200, let nextRev = json["revision"] as? String {
          rev = nextRev
        }
        return json
      }

      // 2. Full stateful layer CRUD + new commands (blendMode, duplicate, clipping, delete) + arrange + selection + style + fade + undo/redo
      let afterNew = try await runCmd("layer.new", ["name": "Accent"])
      let layersAfterNew = try XCTUnwrap(afterNew["layers"] as? [[String: Any]])
      XCTAssertEqual(layersAfterNew.count, 2)
      let accentID = try XCTUnwrap(layersAfterNew.last?["id"] as? String)

      _ = try await runCmd("layer.fill", ["layerID": accentID, "r": 0.9, "g": 0.4, "b": 0.2, "a": 0.8])
      let afterBlend = try await runCmd("layer.blendMode", ["layerID": accentID, "blendMode": "Multiply"])
      let accentAfterBlend = (afterBlend["layers"] as? [[String: Any]])?.first { $0["id"] as? String == accentID }
      XCTAssertEqual(accentAfterBlend?["blendMode"] as? String, "Multiply")

      _ = try await runCmd("layer.opacity", ["layerID": accentID, "opacity": 0.75])
      _ = try await runCmd("layer.rename", ["layerID": accentID, "name": "Accent Renamed"])
      _ = try await runCmd("layer.move", ["layerID": accentID, "x": 2, "y": -1])
      _ = try await runCmd("layer.clipping", ["layerID": accentID, "clipped": true])

      let afterDup = try await runCmd("layer.duplicate", ["layerID": accentID, "name": "Accent Copy"])
      let layersAfterDup = try XCTUnwrap(afterDup["layers"] as? [[String: Any]])
      XCTAssertEqual(layersAfterDup.count, 3)
      let copyID = try XCTUnwrap(layersAfterDup.first { ($0["name"] as? String) == "Accent Copy" }?["id"] as? String)

      _ = try await runCmd("layers.arrange", ["layerIDs": [copyID], "operation": "sendBackward"])
      let afterDel = try await runCmd("layer.delete", ["layerID": copyID])
      XCTAssertEqual((afterDel["layers"] as? [[String: Any]])?.count, 2)

      // Selection + Brightness/Contrast + Edit > Fade + Filter + Drop Shadow + Undo/Redo
      _ = try await runCmd("selection.rectangle", ["x": 2, "y": 2, "width": 16, "height": 16])
      _ = try await runCmd("selection.feather", ["radius": 2])
      _ = try await runCmd("selection.inverse")
      _ = try await runCmd("selection.clear")
      _ = try await runCmd("layer.brightnessContrast", ["layerID": baseLayerID, "brightness": 0.2, "contrast": 1.15])
      _ = try await runCmd("edit.fade", ["opacity": 0.5, "blendMode": "Normal"])
      _ = try await runCmd("adjustment.apply", ["layerID": baseLayerID, "adjustment": ["kind": "vibrance", "vibrance": 30, "saturation": 10]])
      _ = try await runCmd("filter.apply", ["layerID": baseLayerID, "filter": ["kind": "unsharpMask", "amount": 100, "radius": 1.5, "threshold": 0]])
      _ = try await runCmd("layer.style", [
        "layerIDs": [accentID],
        "style": ["effects": [["kind": "dropShadow", "enabled": true, "opacity": 0.7, "distance": 4, "size": 4, "angle": 120, "blendMode": "Multiply"]]]
      ])
      _ = try await runCmd("history.undo")
      _ = try await runCmd("history.redo")

      // Stale revision 409 check
      let staleBody = try JSONSerialization.data(withJSONObject: [
        "command": "layer.rename", "revision": "stale-rev-000", "parameters": ["layerID": accentID, "name": "Nope"]
      ])
      let (staleResp, _) = try await rawRequest(
        service, method: "POST", path: "/v1/documents/\(docID)/commands",
        bodyData: staleBody, headers: ["Content-Type": "application/json"]
      )
      XCTAssertEqual(staleResp.statusCode, 409)

      // Invalid blendMode 400 check
      _ = try await runCmd("layer.blendMode", ["layerID": accentID, "blendMode": "notABlendMode"], expectedStatus: 400)

      // Live preview + multi-format downloads (PNG, PSD, PSB, TIFF, JPEG, Photato)
      let (prevResp, prevData) = try await rawRequest(service, path: "/v1/documents/\(docID)/preview.png")
      XCTAssertEqual(prevResp.statusCode, 200)
      XCTAssertEqual(try RasterIO.read(prevData).width, 24)

      for ext in ["png", "psd", "psb", "tiff", "jpeg", "photato"] {
        let dlHeaders = ext == "photato" ? ["X-Photato-Archive-Version": "13"] : [:]
        let (dlResp, dlData) = try await rawRequest(service, path: "/v1/documents/\(docID)/file.\(ext)", headers: dlHeaders)
        XCTAssertEqual(dlResp.statusCode, 200, "Download file.\(ext)")
        XCTAssertGreaterThan(dlData.count, 32, "Empty download for file.\(ext)")
      }

      // 3. CRITICAL: Verify X-Photato-Engine-Mode propagation through Task.detached on BOTH
      //    POST /v1/documents/{id}/commands (executePreparedOperation) AND GET /v1/documents/{id}/file.psd
      //    using RGB16 Photo Filter Warming 85 (calibrated PS 27.2.0 100.000% exact vs legacyCompatible!)
      let rgb16Doc = try makeRichDocument(width: 16, height: 16, depth: .u16)
      let rgb16PSD = try PSDCodec.writeRasterLayers(rgb16Doc)
      var modeResults: [PhotoshopEngineMode: Data] = [:]

      for mode in PhotoshopEngineMode.allCases {
        let (r16, d16) = try await rawRequest(
          service, method: "POST", path: "/v1/documents/import", bodyData: rgb16PSD,
          headers: [
            "Content-Type": "image/vnd.adobe.photoshop",
            "X-Photato-Filename": "pf16-\(mode.rawValue).psd",
            "X-Photato-Engine-Mode": mode.rawValue,
          ]
        )
        XCTAssertEqual(r16.statusCode, 201)
        let j16 = try XCTUnwrap(JSONSerialization.jsonObject(with: d16) as? [String: Any])
        let id16 = try XCTUnwrap(j16["id"] as? String)
        let rev16 = try XCTUnwrap(j16["revision"] as? String)
        let lid16 = try XCTUnwrap(((j16["layers"] as? [[String: Any]])?.first)?["id"] as? String)

        // Warming Filter (85): RGB (236, 138, 0), density 25%, preserveLuminosity true
        let pfBody = try JSONSerialization.data(withJSONObject: [
          "command": "adjustment.apply",
          "revision": rev16,
          "parameters": [
            "layerID": lid16,
            "adjustment": [
              "kind": "photoFilter",
              "color": ["r": 236.0 / 255.0, "g": 138.0 / 255.0, "b": 0.0, "a": 1.0],
              "density": 25,
              "preserveLuminosity": true,
            ],
          ],
        ])
        let (cmdResp, cmdData) = try await rawRequest(
          service, method: "POST", path: "/v1/documents/\(id16)/commands",
          bodyData: pfBody,
          headers: ["Content-Type": "application/json", "X-Photato-Engine-Mode": mode.rawValue]
        )
        XCTAssertEqual(cmdResp.statusCode, 200, String(decoding: cmdData, as: UTF8.self))

        let (dlResp, dlData) = try await rawRequest(
          service, path: "/v1/documents/\(id16)/file.psd",
          headers: ["X-Photato-Engine-Mode": mode.rawValue]
        )
        XCTAssertEqual(dlResp.statusCode, 200)
        modeResults[mode] = dlData

        // Verify BIT-EXACT match against direct PhotoCraftCore engine under the same mode!
        let direct = try PhotoshopCalibrationRuntime.withMode(mode) {
          var copy = try PSDCodec.read(rgb16PSD)
          var pf = ClassicAdjustment(.photoFilter)
          pf.color = Pixel(236.0 / 255.0, 138.0 / 255.0, 0, 1)
          pf.density = 25
          pf.preserveLuminosity = true
          try Command.applyAdjustment(copy.layers[0].id, .classic(pf)).apply(to: &copy)
          return try Renderer.composite(copy)
        }
        let httpComposite = try Renderer.composite(PSDCodec.read(dlData))
        XCTAssertEqual(
          httpComposite, direct,
          "Live /v1 HTTP RGB16 Photo Filter (\(mode.rawValue)) must match direct calibrated engine bit-for-bit!"
        )
      }

      // Prove calibrated and legacy modes actually differed over live HTTP (proving Task.detached propagated the header!)
      let calComp = try Renderer.composite(PSDCodec.read(try XCTUnwrap(modeResults[.photoshop2026Calibrated])))
      let legComp = try Renderer.composite(PSDCodec.read(try XCTUnwrap(modeResults[.legacyCompatible])))
      XCTAssertNotEqual(
        calComp, legComp,
        "X-Photato-Engine-Mode must propagate through Task.detached so calibrated vs legacy produces distinct output"
      )
    }
  }

  // MARK: - Pillar 5 & 6: All 6 Live Adobe Photoshop API v2 Routes + /v1/action-jobs Parity + Errors

  @MainActor func testPillar5And6AllSixLiveAdobeV2RoutesRealTransportAndParity() async throws {
    let helper = AutomationTests()

    // Prepare real binary assets served over a real loopback TCP HTTP server
    let rgb8Doc = try makeRichDocument(width: 24, height: 24, depth: .u8)
    let multiDoc = try makeTwoLayerDocument(width: 24, height: 24)
    let pngBytes = try DocumentIO.encode(rgb8Doc, format: .png)
    let jpegBytes = try DocumentIO.encode(rgb8Doc, format: .jpeg)
    let multiPSDBytes = try PSDCodec.writeRasterLayers(multiDoc)
    let rgb16Doc = try makeRichDocument(width: 16, height: 16, depth: .u16)
    let rgb16PSDBytes = try PSDCodec.writeRasterLayers(rgb16Doc)

    let fixtureServer = try LoopbackFixtureServer(assets: [
      "/portrait.png": ("image/png", pngBytes),
      "/portrait.jpg": ("image/jpeg", jpegBytes),
      "/multilayer.psd": ("image/vnd.adobe.photoshop", multiPSDBytes),
      "/photo16.psd": ("image/vnd.adobe.photoshop", rgb16PSDBytes),
    ])
    let assetOrigin = try await fixtureServer.start()
    defer { fixtureServer.stop() }

    // Use REAL NativeAdobeResourceTransport (fetches over actual TCP HTTP from fixtureServer!)
    try await helper.withService(
      pressedMouseButtons: { 0 },
      resourceTransport: NativeAdobeResourceTransport(),
      foregroundDetector: DeterministicForeground()
    ) { service, shared in
      let untouched = shared.store.document
      let endpoint = try XCTUnwrap(service.endpoint)

      // --- Pillar 6a: Pre-enable security & Adobe error envelope checks ---
      let unauthV2 = try await rawRequest(
        service, method: "POST", path: "/v2/execute-actions",
        bodyData: Data("{}".utf8), headers: ["Content-Type": "application/json"], authenticate: false
      )
      XCTAssertEqual(unauthV2.0.statusCode, 401)
      let unauthJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: unauthV2.1) as? [String: Any])
      XCTAssertEqual(unauthJSON["error_code"] as? String, "401013")

      let disabledV2 = try await rawRequest(
        service, method: "POST", path: "/v2/execute-actions",
        bodyData: Data("{}".utf8), headers: ["Content-Type": "application/json"]
      )
      XCTAssertEqual(disabledV2.0.statusCode, 403)
      let disabledJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: disabledV2.1) as? [String: Any])
      XCTAssertEqual(disabledJSON["error_code"] as? String, "unauthorized_forbidden")

      // Enable resource jobs for live /v2 and /v1/action-jobs
      service.setResourceJobsEnabled(true)

      // Wrong method (405), wrong content type (415), invalid JSON (400), unknown route (404), unknown job (404)
      let badMethod = try await rawRequest(service, method: "GET", path: "/v2/execute-actions")
      XCTAssertEqual(badMethod.0.statusCode, 405)
      let badCT = try await rawRequest(service, method: "POST", path: "/v2/execute-actions", bodyData: Data("{}".utf8), headers: ["Content-Type": "text/plain"])
      XCTAssertEqual(badCT.0.statusCode, 415)
      let badJSON = try await rawRequest(service, method: "POST", path: "/v2/execute-actions", bodyData: Data("{bad".utf8), headers: ["Content-Type": "application/json"])
      XCTAssertEqual(badJSON.0.statusCode, 400)
      let badRoute = try await rawRequest(service, method: "GET", path: "/v2/not-a-route")
      XCTAssertEqual(badRoute.0.statusCode, 404)
      let badJob = try await rawRequest(service, method: "GET", path: "/v2/status/\(UUID().uuidString)")
      XCTAssertEqual(badJob.0.statusCode, 404)

      // Helper to submit, assert 202, poll to succeeded, and return status JSON
      @MainActor func runV2Job(
        route: String,
        payload: [String: Any],
        headers: [String: String] = [:]
      ) async throws -> [String: Any] {
        var hdrs = headers
        hdrs["Content-Type"] = "application/json"
        let body = try JSONSerialization.data(withJSONObject: payload)
        let (resp, data) = try await rawRequest(service, method: "POST", path: route, bodyData: body, headers: hdrs)
        XCTAssertEqual(resp.statusCode, 202, "\(route): \(String(decoding: data, as: UTF8.self))")
        let accepted = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let statusURL = try XCTUnwrap(accepted["statusUrl"] as? String)
        let statusPath = try extractAssetPath(statusURL, endpoint: endpoint)
        let final = try await pollJob(service, statusPath: statusPath, headers: headers)
        XCTAssertEqual(final["status"] as? String, "succeeded", "\(route) failed: \(final)")
        return final
      }

      // --- Route 1: POST /v2/execute-actions + /v1/action-jobs BIT-EXACT parity + X-Photato-Engine-Mode ---
      let actionSteps: [[String: Any]] = [
        ["_obj": "gaussianBlur", "radius": ["_unit": "pixelsUnit", "_value": 2.0]],
        ["_obj": "unsharpMask", "amount": ["_unit": "percentUnit", "_value": 80], "radius": ["_unit": "pixelsUnit", "_value": 1.0], "threshold": 0],
        ["_obj": "vibrance", "vibrance": 25, "saturation": 10],
        ["_obj": "flattenImage"],
      ]
      let actionsJSON = String(decoding: try JSONSerialization.data(withJSONObject: actionSteps), as: UTF8.self)
      let execPayload: [String: Any] = [
        "image": ["source": ["url": "\(assetOrigin)/multilayer.psd"]],
        "options": ["actions": [["source": ["contentType": "application/json", "content": actionsJSON]]]],
        "outputs": [
          ["mediaType": "image/png", "destination": ["validityPeriod": 3600]],
          ["mediaType": "image/vnd.adobe.photoshop", "destination": ["validityPeriod": 3600]],
        ],
      ]
      let calHeaders = ["X-Photato-Engine-Mode": "photoshop2026Calibrated"]
      let v2Exec = try await runV2Job(route: "/v2/execute-actions", payload: execPayload, headers: calHeaders)
      let v1Exec = try await runV2Job(route: "/v1/action-jobs", payload: execPayload, headers: calHeaders)

      let v2Outputs = try XCTUnwrap((v2Exec["result"] as? [String: Any])?["outputs"] as? [[String: Any]])
      let v1Outputs = try XCTUnwrap((v1Exec["result"] as? [String: Any])?["outputs"] as? [[String: Any]])
      XCTAssertEqual(v2Outputs.count, 2)
      XCTAssertEqual(v1Outputs.count, 2)

      let v2PNGPath = try extractAssetPath(try XCTUnwrap((v2Outputs[0]["destination"] as? [String: Any])?["url"] as? String), endpoint: endpoint)
      let v1PNGPath = try extractAssetPath(try XCTUnwrap((v1Outputs[0]["destination"] as? [String: Any])?["url"] as? String), endpoint: endpoint)
      let v2PSDPath = try extractAssetPath(try XCTUnwrap((v2Outputs[1]["destination"] as? [String: Any])?["url"] as? String), endpoint: endpoint)
      let v1PSDPath = try extractAssetPath(try XCTUnwrap((v1Outputs[1]["destination"] as? [String: Any])?["url"] as? String), endpoint: endpoint)

      let (v2PNGResp, v2PNGData) = try await rawRequest(service, path: v2PNGPath)
      let (v1PNGResp, v1PNGData) = try await rawRequest(service, path: v1PNGPath)
      let (v2PSDResp, v2PSDData) = try await rawRequest(service, path: v2PSDPath)
      let (v1PSDResp, v1PSDData) = try await rawRequest(service, path: v1PSDPath)
      XCTAssertEqual(v2PNGResp.statusCode, 200)
      XCTAssertEqual(v1PNGResp.statusCode, 200)
      XCTAssertEqual(v2PSDResp.statusCode, 200)
      XCTAssertEqual(v1PSDResp.statusCode, 200)

      // Literal byte-for-byte equality between /v2/execute-actions and /v1/action-jobs!
      XCTAssertEqual(v2PNGData, v1PNGData, "/v2/execute-actions and /v1/action-jobs PNG must be byte-identical")
      XCTAssertEqual(v2PSDData, v1PSDData, "/v2/execute-actions and /v1/action-jobs PSD must be byte-identical")

      // And literal bit-exact equality against direct calibrated Swift engine!
      let directActionDoc = try PhotoshopCalibrationRuntime.withMode(.photoshop2026Calibrated) {
        try PhotoshopActionProgram(actionJSON: actionsJSON).applying(
          to: AdobeActionAssets.decode(multiPSDBytes),
          flattenRenderer: FlattenPreparation.command
        ).session.document
      }
      XCTAssertEqual(
        v2PSDData,
        try PSDCodec.writeRasterLayers(directActionDoc, compression: .zipPrediction, compositeCompression: .raw)
      )
      XCTAssertEqual(
        try Renderer.composite(PSDCodec.read(v2PSDData)).rgbaData(depth: .u8),
        try Renderer.composite(directActionDoc).rgbaData(depth: .u8)
      )

      // Verify X-Photato-Engine-Mode switching on /v2/execute-actions (RGB16 Photo Filter Warming 85)
      let pfActionJSON = String(decoding: try JSONSerialization.data(withJSONObject: [[
        "_obj": "photoFilter",
        "color": ["_obj": "RGBColor", "red": 236, "grain": 138, "blue": 0],
        "density": 25,
        "preserveLuminosity": true,
      ]]), as: UTF8.self)
      let pfV2Payload: [String: Any] = [
        "image": ["source": ["url": "\(assetOrigin)/photo16.psd"]],
        "options": ["actions": [["source": ["contentType": "application/json", "content": pfActionJSON]]]],
        "outputs": [["mediaType": "image/vnd.adobe.photoshop", "destination": ["validityPeriod": 3600]]],
      ]
      let calJob = try await runV2Job(route: "/v2/execute-actions", payload: pfV2Payload, headers: ["X-Photato-Engine-Mode": "photoshop2026Calibrated"])
      let legJob = try await runV2Job(route: "/v2/execute-actions", payload: pfV2Payload, headers: ["X-Photato-Engine-Mode": "legacyCompatible"])
      let calURL = try XCTUnwrap((((calJob["result"] as? [String: Any])?["outputs"] as? [[String: Any]])?.first?["destination"] as? [String: Any])?["url"] as? String)
      let legURL = try XCTUnwrap((((legJob["result"] as? [String: Any])?["outputs"] as? [[String: Any]])?.first?["destination"] as? [String: Any])?["url"] as? String)
      let (_, calPSD) = try await rawRequest(service, path: try extractAssetPath(calURL, endpoint: endpoint))
      let (_, legPSD) = try await rawRequest(service, path: try extractAssetPath(legURL, endpoint: endpoint))
      XCTAssertNotEqual(try Renderer.composite(PSDCodec.read(calPSD)), try Renderer.composite(PSDCodec.read(legPSD)))

      // --- Route 2: POST /v2/create-composite (exact Web Studio payload!) ---
      let compositePayload: [String: Any] = [
        "image": [
          "width": 160, "height": 96, "mode": "rgb", "depth": 8, "fill": "white",
          "resolution": ["unit": "density_unit", "value": 72], "name": "Web_Composite.psd",
        ],
        "edits": [
          "layers": [
            [
              "type": "text_layer",
              "name": "Hero Headline",
              "operation": ["type": "add", "placement": ["type": "top"]],
              "text": [
                "content": "ADOBE API v2",
                "textOrientation": "horizontal",
                "frame": ["type": "area", "bounds": ["left": 12, "top": 16, "right": 148, "bottom": 64]],
                "characterStyles": [["characterStyle": ["fontSize": 20]]],
              ],
            ],
            [
              "type": "adjustment_layer",
              "name": "Exposure Polish",
              "operation": ["type": "add", "placement": ["type": "top"]],
              "adjustments": [
                "type": "exposure",
                "exposure": ["exposureValue": 0.25, "offset": 0, "gammaCorrection": 1],
              ],
            ],
          ]
        ],
        "outputs": [
          ["mediaType": "image/png", "destination": ["validityPeriod": 3600]],
          ["mediaType": "image/vnd.adobe.photoshop", "destination": ["validityPeriod": 3600]],
        ],
      ]
      let compJob = try await runV2Job(route: "/v2/create-composite", payload: compositePayload)
      let compOuts = try XCTUnwrap((compJob["result"] as? [String: Any])?["outputs"] as? [[String: Any]])
      XCTAssertEqual(compOuts.count, 2)
      let compPNGURL = try XCTUnwrap((compOuts[0]["destination"] as? [String: Any])?["url"] as? String)
      let (_, compPNGData) = try await rawRequest(service, path: try extractAssetPath(compPNGURL, endpoint: endpoint))
      let compImg = try RasterIO.read(compPNGData)
      XCTAssertEqual(compImg.width, 160)
      XCTAssertEqual(compImg.height, 96)

      // --- Route 3: POST /v2/edit (exact Web Studio Lightroom/Camera Raw payload!) ---
      let editPayload: [String: Any] = [
        "image": ["source": ["url": "\(assetOrigin)/portrait.jpg"]],
        "edits": [
          "light": ["exposure": 0.35, "contrast": 22, "highlights": -15, "shadows": 25, "whites": 10, "blacks": -8],
          "color": ["saturation": 12, "vibrance": 28],
          "effects": ["texture": 15, "clarity": 20, "dehaze": 10, "vignette": -18],
          "sharpness": 35,
        ],
        "outputs": [["mediaType": "image/png", "destination": ["validityPeriod": 3600]]],
      ]
      let editJob = try await runV2Job(route: "/v2/edit", payload: editPayload)
      let editURL = try XCTUnwrap((((editJob["result"] as? [String: Any])?["outputs"] as? [[String: Any]])?.first?["destination"] as? [String: Any])?["url"] as? String)
      let (_, editPNGData) = try await rawRequest(service, path: try extractAssetPath(editURL, endpoint: endpoint))
      let editImg = try RasterIO.read(editPNGData)
      XCTAssertEqual(editImg.width, 24)
      XCTAssertEqual(editImg.height, 24)

      // --- Route 4: POST /v2/remove-background (cutout + trim + psd) ---
      let rembgPayload: [String: Any] = [
        "image": ["source": ["url": "\(assetOrigin)/portrait.png"]],
        "mode": "cutout",
        "trim": true,
        "colorDecontamination": 0.85,
        "output": ["mediaType": "image/png"],
      ]
      let rembgJob = try await runV2Job(route: "/v2/remove-background", payload: rembgPayload)
      let rembgURL = try XCTUnwrap((((rembgJob["result"] as? [String: Any])?["outputs"] as? [[String: Any]])?.first?["destination"] as? [String: Any])?["url"] as? String)
      let (_, rembgPNGData) = try await rawRequest(service, path: try extractAssetPath(rembgURL, endpoint: endpoint))
      let rembgImg = try RasterIO.read(rembgPNGData)
      XCTAssertEqual(rembgImg.width, 12)
      XCTAssertEqual(rembgImg.height, 12)

      // --- Route 5: POST /v2/generate-manifest (exact Web Studio embedded JSON + hosted thumbnails!) ---
      let manifestPayload: [String: Any] = [
        "image": ["source": ["url": "\(assetOrigin)/multilayer.psd"]],
        "includeLayerThumbnails": true,
        "includeXmp": false,
        "outputs": [["mediaType": "application/json", "destination": ["embedded": "json"]]],
      ]
      let manifestJob = try await runV2Job(route: "/v2/generate-manifest", payload: manifestPayload)
      let manOuts = try XCTUnwrap((manifestJob["result"] as? [String: Any])?["outputs"] as? [[String: Any]])
      let manDest = try XCTUnwrap(manOuts.first?["destination"] as? [String: Any])
      XCTAssertEqual(manDest["embedded"] as? String, "json")
      let manifestContent = try XCTUnwrap(manDest["content"] as? [String: Any])
      let docMeta = try XCTUnwrap(manifestContent["document"] as? [String: Any])
      let docBounds = try XCTUnwrap(docMeta["bounds"] as? [String: Any])
      XCTAssertEqual(docBounds["right"] as? Int, 24)
      XCTAssertEqual(docBounds["bottom"] as? Int, 24)
      let manifestLayers = try XCTUnwrap(manifestContent["layers"] as? [[String: Any]])
      XCTAssertEqual(manifestLayers.count, 2)

      // --- Route 6: POST /v2/create-artboard (exact Web Studio images[] + artboardSpacing payload!) ---
      let artboardPayload: [String: Any] = [
        "images": [
          ["source": ["url": "\(assetOrigin)/portrait.png"], "name": "Hero Frame"],
          ["source": ["url": "\(assetOrigin)/portrait.jpg"], "name": "Variant Frame"],
        ],
        "artboardSpacing": 50,
        "outputs": [
          ["mediaType": "image/png", "destination": ["validityPeriod": 3600]],
          ["mediaType": "application/json", "destination": ["validityPeriod": 3600]],
        ],
      ]
      let artJob = try await runV2Job(route: "/v2/create-artboard", payload: artboardPayload)
      let artOuts = try XCTUnwrap((artJob["result"] as? [String: Any])?["outputs"] as? [[String: Any]])
      XCTAssertEqual(artOuts.count, 2)
      let artPNGURL = try XCTUnwrap((artOuts[0]["destination"] as? [String: Any])?["url"] as? String)
      let artJSONURL = try XCTUnwrap((artOuts[1]["destination"] as? [String: Any])?["url"] as? String)
      let (_, artPNGData) = try await rawRequest(service, path: try extractAssetPath(artPNGURL, endpoint: endpoint))
      let (_, artJSONData) = try await rawRequest(service, path: try extractAssetPath(artJSONURL, endpoint: endpoint))
      let artImg = try RasterIO.read(artPNGData)
      XCTAssertEqual(artImg.width, 24 + 50 + 24)
      XCTAssertEqual(artImg.height, 24)
      let artManifest = try XCTUnwrap(JSONSerialization.jsonObject(with: artJSONData) as? [String: Any])
      XCTAssertEqual((artManifest["artboards"] as? [[String: Any]])?.count, 2)

      // Verify desktop shared document was NEVER mutated by any isolated /v2 job!
      XCTAssertEqual(shared.store.document, untouched)

      // --- Pillar 6b: Revocation check ---
      service.setResourceJobsEnabled(false)
      let revokedAsset = try await rawRequest(service, path: v2PNGPath)
      XCTAssertEqual(revokedAsset.0.statusCode, 403)
    }
  }
}
