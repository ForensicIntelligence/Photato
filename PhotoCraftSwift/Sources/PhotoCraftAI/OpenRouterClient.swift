import Foundation

public struct OpenRouterModel: Decodable, Identifiable, Equatable, Sendable {
  public let id: String
  public let name: String
  private let architecture: Architecture

  private struct Architecture: Decodable, Equatable, Sendable {
    let inputModalities: [String]
    let outputModalities: [String]
  }

  public var generatesImages: Bool {
    architecture.inputModalities.contains("text") && architecture.outputModalities.contains("image")
  }

  public var acceptsReference: Bool { architecture.inputModalities.contains("image") }
}

public struct OpenRouterClient: Sendable {
  public typealias Transport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

  private let request: Transport
  private static let base = URL(string: "https://openrouter.ai/api/v1")!
  private static let maximumImageBytes = 32 * 1_024 * 1_024

  public init(transport: @escaping Transport = Self.send) {
    request = transport
  }

  public enum Failure: LocalizedError, Sendable {
    case invalidKey, unavailable, refused(Int), invalidResponse, invalidPrompt, invalidModel, imageTooLarge

    public var errorDescription: String? {
      switch self {
      case .invalidKey: "OpenRouter rejected the API key. Check it in OpenRouter Settings."
      case .unavailable: "Could not reach OpenRouter."
      case .refused(402): "OpenRouter requires additional credit for this request."
      case .refused(429): "OpenRouter rate-limited the request. Try again later."
      case .refused(let status): "OpenRouter couldn’t complete the request (HTTP \(status))."
      case .invalidResponse: "OpenRouter didn’t return the expected image or model data."
      case .invalidPrompt: "Enter a prompt of 1–4,000 characters."
      case .invalidModel: "Choose an OpenRouter image model in Settings."
      case .imageTooLarge: "OpenRouter images are limited to 32 MiB per result."
      }
    }
  }

  private struct ModelList: Decodable { let data: [OpenRouterModel] }
  private struct ImageResult: Decodable {
    struct Item: Decodable {
      let encoded: String?
      enum CodingKeys: String, CodingKey { case encoded = "b64_json" }
    }
    let data: [Item]
  }

  private struct ImageRequest: Encodable {
    struct Reference: Encodable {
      struct ImageURL: Encodable { let url: String }
      let type = "image_url"
      let imageUrl: ImageURL
    }
    let model: String
    let prompt: String
    let responseFormat = "b64_json"
    let inputReferences: [Reference]?
  }

  public static func checkedPrompt(_ prompt: String) throws -> String {
    let clean = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !clean.isEmpty, clean.utf8.count <= 16_000, clean.count <= 4_000 else { throw Failure.invalidPrompt }
    return clean
  }

  public func models() async throws -> [OpenRouterModel] {
    let data = try await fetch(URLRequest(url: Self.base.appending(path: "images/models")), limit: 4 * 1_024 * 1_024)
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    guard let models = try? decoder.decode(ModelList.self, from: data) else { throw Failure.invalidResponse }
    return models.data.filter(\.generatesImages).sorted {
      $0.name.localizedStandardCompare($1.name) == .orderedAscending
    }
  }

  public func image(model: String, prompt: String, key: String, referencePNG: Data? = nil) async throws -> Data {
    let prompt = try Self.checkedPrompt(prompt)
    guard (1...256).contains(model.utf8.count), model.contains("/") else { throw Failure.invalidModel }
    guard !key.isEmpty else { throw Failure.invalidKey }
    if let referencePNG, referencePNG.count > Self.maximumImageBytes { throw Failure.imageTooLarge }
    let references = referencePNG.map { data in
      [ImageRequest.Reference(imageUrl: .init(url: "data:image/png;base64," + data.base64EncodedString()))]
    }
    var input = URLRequest(url: Self.base.appending(path: "images"), timeoutInterval: 240)
    input.httpMethod = "POST"
    input.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
    input.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let encoder = JSONEncoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    input.httpBody = try encoder.encode(ImageRequest(model: model, prompt: prompt, inputReferences: references))
    let reply = try await fetch(input, limit: Self.maximumImageBytes * 4 / 3 + 1_048_576)
    guard let base64 = (try? JSONDecoder().decode(ImageResult.self, from: reply))?.data.first?.encoded,
      let result = Data(base64Encoded: base64), !result.isEmpty else { throw Failure.invalidResponse }
    guard result.count <= Self.maximumImageBytes else { throw Failure.imageTooLarge }
    return result
  }

  private func fetch(_ input: URLRequest, limit: Int) async throws -> Data {
    let (bytes, response) = try await request(input)
    try Task.checkCancellation()
    if response.statusCode == 401 || response.statusCode == 403 { throw Failure.invalidKey }
    guard (200..<300).contains(response.statusCode) else { throw Failure.refused(response.statusCode) }
    guard bytes.count <= limit else { throw Failure.imageTooLarge }
    return bytes
  }

  public static func send(_ input: URLRequest) async throws -> (Data, HTTPURLResponse) {
    let session = URLSession(configuration: .ephemeral, delegate: NoRedirects(), delegateQueue: nil)
    defer { session.finishTasksAndInvalidate() }
    do {
      let (data, response) = try await session.data(for: input)
      guard let response = response as? HTTPURLResponse else { throw Failure.invalidResponse }
      return (data, response)
    } catch {
      try Task.checkCancellation()
      if let failure = error as? Failure { throw failure }
      throw Failure.unavailable
    }
  }

  private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
      willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
      completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
      completionHandler(nil)
    }
  }
}
