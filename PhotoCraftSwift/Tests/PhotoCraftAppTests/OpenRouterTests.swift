import Foundation
import PhotoCraftAI
import PhotoCraftCore
import PhotoCraftImaging
import XCTest
@testable import PhotoCraft

final class OpenRouterTests: XCTestCase {
  func testCatalogFiltersToImageOutputAndDoesNotSendTheKey() async throws {
    let client = OpenRouterClient { request in
      XCTAssertEqual(request.url?.absoluteString, "https://openrouter.ai/api/v1/images/models")
      XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
      let body = """
      {"data":[
        {"id":"example/text","name":"Text","architecture":{"input_modalities":["text"],"output_modalities":["text"]}},
        {"id":"example/generator","name":"Generator","architecture":{"input_modalities":["text"],"output_modalities":["image"]}},
        {"id":"example/editor","name":"Editor","architecture":{"input_modalities":["text","image"],"output_modalities":["image"]}}
      ]}
      """
      return (Data(body.utf8), Self.response(request))
    }
    let models = try await client.models()
    XCTAssertEqual(models.map(\.id), ["example/editor", "example/generator"])
    XCTAssertEqual(models.map(\.acceptsReference), [true, false])
  }

  func testPromptAndOptionalReferenceAreSentToTheImageEndpoint() async throws {
    for reference in [nil, Data([1, 2, 3])] as [Data?] {
      let client = OpenRouterClient { request in
        XCTAssertEqual(request.url?.absoluteString, "https://openrouter.ai/api/v1/images")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer fixture-token")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
        XCTAssertEqual(body["model"] as? String, "example/editor")
        XCTAssertEqual(body["prompt"] as? String, "a blue lake")
        XCTAssertEqual(body["response_format"] as? String, "b64_json")
        let items = body["input_references"] as? [[String: Any]]
        let image = items?.first?["image_url"] as? [String: String]
        XCTAssertEqual(image?["url"], reference.map { "data:image/png;base64," + $0.base64EncodedString() })
        return (Data(#"{"data":[{"b64_json":"AQID"}]}"#.utf8), Self.response(request))
      }
      let image = try await client.image(model: "example/editor", prompt: " a blue lake ", key: "fixture-token", referencePNG: reference)
      XCTAssertEqual(image, Data([1, 2, 3]))
    }
  }

  func testNetworkErrorsNeverReflectResponseTextOrCredentials() async throws {
    let client = OpenRouterClient { request in
      return (Data("fixture-token: echoed by server".utf8), Self.response(request, status: 401))
    }
    do {
      _ = try await client.image(model: "example/editor", prompt: "sea", key: "fixture-token")
      XCTFail("An invalid credential must fail.")
    } catch {
      XCTAssertTrue(error.localizedDescription.contains("API key"))
      XCTAssertFalse(error.localizedDescription.contains("fixture-token"))
    }
  }

  @MainActor func testRemoteResultPreservesDocumentAndCreatesOneUndoableLayer() async throws {
    let original = try CraftNSDocument.blankModel(width: 20, height: 20, depth: .u16)
    var response = try CraftDocument(width: 8, height: 6)
    response.layers[0].content = .raster(try Surface(width: 8, height: 6, fill: Pixel(1, 0, 0)))
    let png = try DocumentIO.encode(response, format: .png)
    let result = try JSONSerialization.data(withJSONObject: ["data": [["b64_json": png.base64EncodedString()]]])
    let client = OpenRouterClient { request in (result, Self.response(request)) }
    let connection = OpenRouterPreferences.Connection(key: "fixture-token", model: "example/editor", acceptsReference: true)
    let command = try await OpenRouterImageAction.edit.prepare(original, prompt: "Paint it red", connection: connection, client: client)
    var session = EditorSession(document: original)
    try session.execute(command)
    XCTAssertEqual(session.document.layers.count, 2)
    XCTAssertEqual(session.document.layers.first, original.layers.first)
    XCTAssertEqual(session.document.layers.last?.sourceTags?["PtOR"], Data("example/editor".utf8))
    XCTAssertEqual(session.undoStack.count, 1)
    try session.undo()
    XCTAssertEqual(session.document, original)
  }

  func testAutomationRequiresAnExplicitActionAndOnlyAcceptsThePrompt() throws {
    func command(_ params: [String: Any]) throws -> AutomationCommand {
      try AutomationCommand(data: JSONSerialization.data(withJSONObject: [
        "command": OpenRouterAutomation.name, "revision": "test", "parameters": params,
      ]))
    }
    let valid = try OpenRouterAutomation.request(command(["action": "edit", "prompt": "Watercolor"]))
    XCTAssertEqual(valid.0, .edit)
    XCTAssertEqual(valid.1, "Watercolor")
    XCTAssertThrowsError(try OpenRouterAutomation.request(command(["prompt": "Watercolor"])))
    XCTAssertThrowsError(try OpenRouterAutomation.request(command(["action": "edit", "prompt": " ", "key": "fixture-token"])))
    let fill = try OpenRouterAutomation.request(command(["action": "fill", "prompt": "Add a red sailboat"]))
    XCTAssertEqual(fill.0, .fill)
    XCTAssertEqual(fill.1, "Add a red sailboat")
  }

  func testOpenUncensoredCatalogGenerationsAndMultipartEditsWithMask() async throws {
    // 1. OpenUncensored /v1/models discovery (OpenAI schema without architecture block)
    let catalogClient = OpenRouterClient { request in
      XCTAssertEqual(request.url?.absoluteString, "https://api.openuncensored.com/v1/models")
      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer ou-test-key")
      let body = #"{"data":[{"id":"qwen-edit-uncensored","object":"model"},{"id":"flux-dev-uncensored","object":"model"}]}"#
      return (Data(body.utf8), Self.response(request))
    }
    let models = try await catalogClient.models(provider: .openUncensored, key: "ou-test-key")
    XCTAssertEqual(models.map(\.id), ["flux-dev-uncensored", "qwen-edit-uncensored"])
    XCTAssertTrue(models.allSatisfy(\.generatesImages))
    XCTAssertTrue(models.allSatisfy(\.acceptsReference))

    // 2. OpenUncensored text-to-image -> POST /v1/images/generations
    let genClient = OpenRouterClient { request in
      XCTAssertEqual(request.url?.absoluteString, "https://api.openuncensored.com/v1/images/generations")
      XCTAssertEqual(request.httpMethod, "POST")
      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer ou-test-key")
      let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
      XCTAssertEqual(body["model"] as? String, "flux-dev-uncensored")
      XCTAssertEqual(body["prompt"] as? String, "cyberpunk skyline")
      XCTAssertEqual(body["response_format"] as? String, "b64_json")
      return (Data(#"{"data":[{"b64_json":"AQID"}]}"#.utf8), Self.response(request))
    }
    let genBytes = try await genClient.image(provider: .openUncensored, model: "flux-dev-uncensored", prompt: "cyberpunk skyline", key: "ou-test-key")
    XCTAssertEqual(genBytes, Data([1, 2, 3]))

    // 3. OpenUncensored image edit + mask -> POST /v1/images/edits (multipart/form-data)
    let editClient = OpenRouterClient { request in
      XCTAssertEqual(request.url?.absoluteString, "https://api.openuncensored.com/v1/images/edits")
      XCTAssertEqual(request.httpMethod, "POST")
      XCTAssertTrue(request.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("multipart/form-data; boundary=") == true)
      let payload = String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self)
      XCTAssertTrue(payload.contains(#"name="model""#))
      XCTAssertTrue(payload.contains("qwen-edit-uncensored"))
      XCTAssertTrue(payload.contains(#"name="image"; filename="image.png""#))
      XCTAssertTrue(payload.contains(#"name="mask"; filename="mask.png""#))
      return (Data(#"{"data":[{"b64_json":"BAUG"}]}"#.utf8), Self.response(request))
    }
    let editBytes = try await editClient.image(
      provider: .openUncensored,
      model: "qwen-edit-uncensored",
      prompt: "replace sky with aurora",
      key: "ou-test-key",
      referencePNG: Data([9, 8, 7]),
      maskPNG: Data([6, 5, 4]))
    XCTAssertEqual(editBytes, Data([4, 5, 6]))
  }

  func testCustomProviderBaseURLValidationAndChatModalitiesDecode() async throws {
    XCTAssertEqual(
      try OpenRouterClient.validatedBaseURL(provider: .custom, customURL: "https://api.my-host.test/v1/").absoluteString,
      "https://api.my-host.test/v1")
    XCTAssertEqual(
      try OpenRouterClient.validatedBaseURL(provider: .custom, customURL: "http://127.0.0.1:8080/v1").absoluteString,
      "http://127.0.0.1:8080/v1")
    XCTAssertThrowsError(try OpenRouterClient.validatedBaseURL(provider: .custom, customURL: "http://insecure.example.com/v1"))
    XCTAssertThrowsError(try OpenRouterClient.validatedBaseURL(provider: .custom, customURL: ""))

    // Decode OpenRouter chat/completions image-modality data URI response
    let chatReply = #"{"choices":[{"message":{"images":[{"image_url":{"url":"data:image/png;base64,AQID"}}]}}]}"#
    let client = OpenRouterClient { request in (Data(chatReply.utf8), Self.response(request)) }
    let decoded = try await client.image(model: "google/gemini-2.5-flash-image", prompt: "sunset", key: "or-key")
    XCTAssertEqual(decoded, Data([1, 2, 3]))
  }

  @MainActor func testSelectionMaskedCloudGenerativeFillAttachesLayerMaskAndUndoesCleanly() async throws {
    var original = try CraftNSDocument.blankModel(width: 24, height: 24, depth: .u8)
    original.selection = IntRect(x: 4, y: 4, width: 12, height: 12)
    var generated = try CraftDocument(width: 24, height: 24)
    generated.layers[0].content = .raster(try Surface(width: 24, height: 24, fill: Pixel(0, 0.8, 0.2)))
    let png = try DocumentIO.encode(generated, format: .png)
    let result = try JSONSerialization.data(withJSONObject: ["data": [["b64_json": png.base64EncodedString()]]])
    let client = OpenRouterClient { request in
      XCTAssertEqual(request.url?.absoluteString, "https://api.openuncensored.com/v1/images/edits")
      let bodyText = String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self)
      XCTAssertTrue(bodyText.contains(#"name="mask"; filename="mask.png""#))
      return (result, Self.response(request))
    }
    let connection = OpenRouterPreferences.Connection(
      key: "ou-fixture",
      model: "qwen-edit-uncensored",
      acceptsReference: true,
      provider: .openUncensored,
      baseURL: CloudImageProvider.openUncensored.defaultBaseURL)
    let command = try await OpenRouterImageAction.fill.prepare(original, prompt: "Add a green leaf", connection: connection, client: client)
    var session = EditorSession(document: original)
    try session.execute(command)
    XCTAssertEqual(session.document.layers.count, 2)
    let filled = try XCTUnwrap(session.document.layers.last)
    XCTAssertEqual(filled.name, "OpenUncensored Generative Fill")
    XCTAssertEqual(filled.sourceTags?["PtAI"], Data("qwen-edit-uncensored".utf8))
    let mask = try XCTUnwrap(filled.mask)
    XCTAssertEqual(mask.pixel(x: 8, y: 8).r, 1, accuracy: 0.01)
    XCTAssertEqual(mask.pixel(x: 0, y: 0).r, 0, accuracy: 0.01)
    try session.undo()
    XCTAssertEqual(session.document, original)
  }

  private static func response(_ request: URLRequest, status: Int = 200) -> HTTPURLResponse {
    HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
  }
}
