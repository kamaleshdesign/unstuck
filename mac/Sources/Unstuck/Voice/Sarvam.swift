import Foundation

/// What every Sarvam call shares. Its failure and sending are used for the other providers too.
enum Sarvam {
  static let host = "api.sarvam.ai"

  struct Failure: LocalizedError {
    let errorDescription: String?
    var status: Int?
    init(_ message: String, status: Int? = nil) { errorDescription = message; self.status = status }
  }

  static func request(_ path: String, key: String) -> URLRequest {
    var r = URLRequest(url: URL(string: "https://\(host)\(path)")!)
    r.httpMethod = "POST"
    r.timeoutInterval = 20
    r.setValue(key, forHTTPHeaderField: "api-subscription-key")
    return r
  }

  static func send(_ request: URLRequest, from provider: Provider = .sarvam) async throws -> [String: Any] {
    let (data, response) = try await URLSession.shared.data(for: request)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard status == 200 else { throw Failure(explain(status, provider), status: status) }
    guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw Failure("\(provider.name) sent an answer I could not read.")
    }
    return json
  }

  /// A plain sentence for an HTTP status. Never includes the key or the reply body.
  static func explain(_ status: Int, _ provider: Provider = .sarvam) -> String {
    let name = provider.name
    return switch status {
    case 401, 403: "\(name) did not accept your key. Check it in Settings."
    // Gemini answers 400 for a wrong key.
    case 400 where provider == .gemini: "Gemini did not accept that. Check your key in Settings."
    case 404 where provider != .sarvam: "\(name) does not have that model. Check the model name in Settings."
    case 413 where provider != .sarvam: "That was too much for \(name) in one go. Try a smaller task."
    case 402: "Your \(name) credits have run out."
    case 429: "\(name) is busy or your limit is reached. Try again in a moment."
    default: "\(name) could not do that (error \(status))."
    }
  }
}
