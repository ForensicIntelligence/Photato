import Foundation

/// Supported cloud image-generation & editing providers.
public enum CloudImageProvider: String, CaseIterable, Codable, Identifiable, Sendable {
  case openRouter = "openrouter"
  case openUncensored = "openuncensored"
  case custom = "custom"

  public var id: String { rawValue }

  public var displayName: String {
    switch self {
    case .openRouter: "OpenRouter"
    case .openUncensored: "OpenUncensored"
    case .custom: "Custom (OpenAI-Compatible)"
    }
  }

  public var shortName: String {
    switch self {
    case .openRouter: "OpenRouter"
    case .openUncensored: "OpenUncensored"
    case .custom: "Custom AI"
    }
  }

  public var defaultBaseURLString: String {
    switch self {
    case .openRouter: "https://openrouter.ai/api/v1"
    case .openUncensored: "https://api.openuncensored.com/v1"
    case .custom: ""
    }
  }

  public var defaultBaseURL: URL? {
    defaultBaseURLString.isEmpty ? nil : URL(string: defaultBaseURLString)
  }

  public var apiKeysURL: URL? {
    switch self {
    case .openRouter: URL(string: "https://openrouter.ai/keys")
    case .openUncensored: URL(string: "https://openuncensored.com")
    case .custom: nil
    }
  }

  public var keyPlaceholder: String {
    switch self {
    case .openRouter: "sk-or-v1-..."
    case .openUncensored: "ou-..."
    case .custom: "Enter API key"
    }
  }

  public var keychainAccount: String {
    switch self {
    case .openRouter: "api-key"
    case .openUncensored: "api-key-openuncensored"
    case .custom: "api-key-custom"
    }
  }

  /// OpenAI-style endpoints (`/images/generations` & `/images/edits`) vs OpenRouter's unified `/images`.
  public var usesOpenAIImageEndpoints: Bool {
    self != .openRouter
  }
}

public struct OpenRouterModel: Decodable, Identifiable, Equatable, Sendable {
  public let id: String
  public let name: String
  private let architecture: Architecture?

  private struct Architecture: Decodable, Equatable, Sendable {
    let inputModalities: [String]?
    let outputModalities: [String]?
  }

  enum CodingKeys: String, CodingKey {
    case id, name, architecture
  }

  public init(id: String, name: String? = nil, acceptsReference: Bool = true) {
    self.id = id
    self.name = name ?? id
    self.architecture = Architecture(
      inputModalities: acceptsReference ? ["text", "image"] : ["text"],
      outputModalities: ["image"])
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    id = try c.decode(String.self, forKey: .id)
    name = (try? c.decode(String.self, forKey: .name)) ?? id
    architecture = try? c.decode(Architecture.self, forKey: .architecture)
  }

  public var generatesImages: Bool {
    guard let arch = architecture,
          let inputs = arch.inputModalities,
          let outputs = arch.outputModalities else {
      // Standard OpenAI /v1/models payloads do not carry an OpenRouter architecture block.
      return true
    }
    return inputs.contains("text") && outputs.contains("image")
  }

  public var acceptsReference: Bool {
    guard let arch = architecture, let inputs = arch.inputModalities else {
      return true
    }
    return inputs.contains("image")
  }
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
    case invalidKey, unavailable, refused(Int), invalidResponse, invalidPrompt, invalidModel, invalidBaseURL, imageTooLarge

    public var errorDescription: String? {
      switch self {
      case .invalidKey: "The provider rejected the API key. Check it in AI Provider Settings."
      case .unavailable: "Could not reach the cloud AI provider."
      case .refused(402): "The provider requires additional credit for this request."
      case .refused(429): "The provider rate-limited the request. Try again later."
      case .refused(let status): "The provider couldn’t complete the request (HTTP \(status))."
      case .invalidResponse: "The provider didn’t return the expected image or model data."
      case .invalidPrompt: "Enter a prompt of 1–4,000 characters."
      case .invalidModel: "Choose an image model in AI Provider Settings."
      case .invalidBaseURL: "Enter a valid https:// API base URL (or http://localhost for local testing)."
      case .imageTooLarge: "Cloud images are limited to 32 MiB per result."
      }
    }
  }

  private struct ModelList: Decodable { let data: [OpenRouterModel] }
  private struct ImageResult: Decodable {
    struct Item: Decodable {
      let encoded: String?
      let url: String?
      enum CodingKeys: String, CodingKey {
        case encoded = "b64_json"
        case url
      }
    }
    struct Choice: Decodable {
      struct Message: Decodable {
        struct ImageEntry: Decodable {
          struct ImageURL: Decodable { let url: String? }
          let imageUrl: ImageURL?
          enum CodingKeys: String, CodingKey { case imageUrl = "image_url" }
        }
        let images: [ImageEntry]?
      }
      let message: Message?
    }
    let data: [Item]?
    let choices: [Choice]?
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

  private struct OpenAIGenerationRequest: Encodable {
    let model: String
    let prompt: String
    let n = 1
    let responseFormat = "b64_json"
  }

  public static func checkedPrompt(_ prompt: String) throws -> String {
    let clean = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !clean.isEmpty, clean.utf8.count <= 16_000, clean.count <= 4_000 else { throw Failure.invalidPrompt }
    return clean
  }

  public static func validatedBaseURL(provider: CloudImageProvider, customURL: String? = nil) throws -> URL {
    if provider != .custom {
      if let customURL, !customURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        return try parseAllowedBaseURL(customURL)
      }
      guard let url = provider.defaultBaseURL else { throw Failure.invalidBaseURL }
      return url
    }
    guard let customURL else { throw Failure.invalidBaseURL }
    return try parseAllowedBaseURL(customURL)
  }

  private static func parseAllowedBaseURL(_ raw: String) throws -> URL {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    guard !trimmed.isEmpty, let url = URL(string: trimmed),
          let scheme = url.scheme?.lowercased(),
          let host = url.host?.lowercased(), !host.isEmpty else {
      throw Failure.invalidBaseURL
    }
    let isLoopback = host == "localhost" || host == "127.0.0.1" || host == "::1"
    guard scheme == "https" || (scheme == "http" && isLoopback) else {
      throw Failure.invalidBaseURL
    }
    return url
  }

  /// Backward-compatible OpenRouter catalog fetch.
  public func models() async throws -> [OpenRouterModel] {
    try await models(provider: .openRouter, baseURL: Self.base, key: nil)
  }

  /// Fetches available image models for the chosen provider (OpenRouter, OpenUncensored, or Custom).
  public func models(
    provider: CloudImageProvider,
    baseURL: URL? = nil,
    key: String? = nil
  ) async throws -> [OpenRouterModel] {
    let root = try baseURL ?? Self.validatedBaseURL(provider: provider)
    let url = provider == .openRouter
      ? root.appending(path: "images/models")
      : root.appending(path: "models")
    var req = URLRequest(url: url, timeoutInterval: 30)
    if provider != .openRouter, let key, !key.isEmpty {
      req.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
    }
    let data = try await fetch(req, limit: 4 * 1_024 * 1_024)
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    guard let list = try? decoder.decode(ModelList.self, from: data) else { throw Failure.invalidResponse }
    let filtered = provider == .openRouter ? list.data.filter(\.generatesImages) : list.data
    return filtered.sorted {
      $0.name.localizedStandardCompare($1.name) == .orderedAscending
    }
  }

  /// Backward-compatible OpenRouter image generation/edit request.
  public func image(model: String, prompt: String, key: String, referencePNG: Data? = nil) async throws -> Data {
    try await image(
      provider: .openRouter,
      baseURL: Self.base,
      model: model,
      prompt: prompt,
      key: key,
      referencePNG: referencePNG,
      maskPNG: nil)
  }

  /// Generates or edits an image (optionally with an OpenAI-format transparent-region mask for Generative Fill)
  /// across OpenRouter, OpenUncensored, or any Custom OpenAI-compatible image provider.
  public func image(
    provider: CloudImageProvider,
    baseURL: URL? = nil,
    model: String,
    prompt: String,
    key: String,
    referencePNG: Data? = nil,
    maskPNG: Data? = nil
  ) async throws -> Data {
    let cleanPrompt = try Self.checkedPrompt(prompt)
    let cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
    if provider == .openRouter {
      guard (1...256).contains(cleanModel.utf8.count), cleanModel.contains("/") else { throw Failure.invalidModel }
    } else {
      guard (1...256).contains(cleanModel.utf8.count) else { throw Failure.invalidModel }
    }
    guard !key.isEmpty else { throw Failure.invalidKey }
    if let referencePNG, referencePNG.count > Self.maximumImageBytes { throw Failure.imageTooLarge }
    if let maskPNG, maskPNG.count > Self.maximumImageBytes { throw Failure.imageTooLarge }

    let root = try baseURL ?? Self.validatedBaseURL(provider: provider)
    var input: URLRequest

    if !provider.usesOpenAIImageEndpoints {
      // OpenRouter unified POST /api/v1/images
      var refs: [ImageRequest.Reference] = []
      if let referencePNG {
        refs.append(.init(imageUrl: .init(url: "data:image/png;base64," + referencePNG.base64EncodedString())))
      }
      if let maskPNG {
        refs.append(.init(imageUrl: .init(url: "data:image/png;base64," + maskPNG.base64EncodedString())))
      }
      input = URLRequest(url: root.appending(path: "images"), timeoutInterval: 240)
      input.httpMethod = "POST"
      input.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
      input.setValue("application/json", forHTTPHeaderField: "Content-Type")
      let encoder = JSONEncoder()
      encoder.keyEncodingStrategy = .convertToSnakeCase
      input.httpBody = try encoder.encode(
        ImageRequest(model: cleanModel, prompt: cleanPrompt, inputReferences: refs.isEmpty ? nil : refs))
    } else if let referencePNG {
      // OpenUncensored / OpenAI-compatible POST /v1/images/edits (multipart/form-data)
      let boundary = "PhotatoBoundary-\(UUID().uuidString)"
      input = URLRequest(url: root.appending(path: "images/edits"), timeoutInterval: 240)
      input.httpMethod = "POST"
      input.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
      input.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
      input.httpBody = Self.multipartEditBody(
        boundary: boundary,
        model: cleanModel,
        prompt: cleanPrompt,
        imagePNG: referencePNG,
        maskPNG: maskPNG)
    } else {
      // OpenUncensored / OpenAI-compatible POST /v1/images/generations (JSON)
      input = URLRequest(url: root.appending(path: "images/generations"), timeoutInterval: 240)
      input.httpMethod = "POST"
      input.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
      input.setValue("application/json", forHTTPHeaderField: "Content-Type")
      let encoder = JSONEncoder()
      encoder.keyEncodingStrategy = .convertToSnakeCase
      input.httpBody = try encoder.encode(OpenAIGenerationRequest(model: cleanModel, prompt: cleanPrompt))
    }

    let reply = try await fetch(input, limit: Self.maximumImageBytes * 4 / 3 + 1_048_576)
    return try await decodeImageReply(reply)
  }

  private func decodeImageReply(_ reply: Data) async throws -> Data {
    guard let decoded = try? JSONDecoder().decode(ImageResult.self, from: reply) else {
      throw Failure.invalidResponse
    }
    if let b64 = decoded.data?.first?.encoded, let bytes = Data(base64Encoded: b64), !bytes.isEmpty {
      guard bytes.count <= Self.maximumImageBytes else { throw Failure.imageTooLarge }
      return bytes
    }
    if let dataURI = decoded.choices?.first?.message?.images?.first?.imageUrl?.url,
       let bytes = Self.decodeDataURI(dataURI), !bytes.isEmpty {
      guard bytes.count <= Self.maximumImageBytes else { throw Failure.imageTooLarge }
      return bytes
    }
    if let remote = decoded.data?.first?.url, let remoteURL = URL(string: remote),
       let scheme = remoteURL.scheme?.lowercased(),
       (scheme == "https" || (scheme == "http" && (remoteURL.host == "127.0.0.1" || remoteURL.host == "localhost"))) {
      let bytes = try await fetch(URLRequest(url: remoteURL, timeoutInterval: 120), limit: Self.maximumImageBytes)
      guard !bytes.isEmpty else { throw Failure.invalidResponse }
      return bytes
    }
    throw Failure.invalidResponse
  }

  private static func decodeDataURI(_ uri: String) -> Data? {
    guard uri.hasPrefix("data:image/"), let comma = uri.firstIndex(of: ",") else { return nil }
    let header = uri[..<comma]
    guard header.contains(";base64") else { return nil }
    return Data(base64Encoded: String(uri[uri.index(after: comma)...]))
  }

  private static func multipartEditBody(
    boundary: String,
    model: String,
    prompt: String,
    imagePNG: Data,
    maskPNG: Data?
  ) -> Data {
    var body = Data()
    func appendField(_ name: String, _ value: String) {
      body.append(Data("--\(boundary)\r\n".utf8))
      body.append(Data("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".utf8))
      body.append(Data("\(value)\r\n".utf8))
    }
    func appendFile(_ name: String, filename: String, data: Data) {
      body.append(Data("--\(boundary)\r\n".utf8))
      body.append(Data("Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(filename)\"\r\n".utf8))
      body.append(Data("Content-Type: image/png\r\n\r\n".utf8))
      body.append(data)
      body.append(Data("\r\n".utf8))
    }
    appendField("model", model)
    appendField("prompt", prompt)
    appendField("response_format", "b64_json")
    appendFile("image", filename: "image.png", data: imagePNG)
    if let maskPNG {
      appendFile("mask", filename: "mask.png", data: maskPNG)
    }
    body.append(Data("--\(boundary)--\r\n".utf8))
    return body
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
