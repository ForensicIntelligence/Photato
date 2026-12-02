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
  }

  private static func response(_ request: URLRequest, status: Int = 200) -> HTTPURLResponse {
    HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
  }
}
