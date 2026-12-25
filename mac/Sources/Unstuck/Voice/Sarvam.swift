import Foundation

/// What every Sarvam call shares.
enum Sarvam {
  static let host = "api.sarvam.ai"

  struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
  }

  static func request(_ path: String, key: String) -> URLRequest {
    var r = URLRequest(url: URL(string: "https://\(host)\(path)")!)
    r.httpMethod = "POST"
    r.timeoutInterval = 20
    r.setValue(key, forHTTPHeaderField: "api-subscription-key")
    return r
  }

  static func send(_ request: URLRequest) async throws -> [String: Any] {
    let (data, response) = try await URLSession.shared.data(for: request)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard status == 200 else { throw Failure(explain(status)) }
    guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw Failure("Sarvam sent an answer I could not read.")
    }
    return json
  }

  /// A plain sentence for an HTTP status. Never includes the key or the reply body.
  static func explain(_ status: Int) -> String {
    switch status {
    case 401, 403: "Sarvam did not accept your key. Check it in Settings."
    case 402: "Your Sarvam credits have run out."
    case 429: "Sarvam is busy or your limit is reached. Try again in a moment."
    default: "Sarvam could not do that (error \(status))."
    }
  }
}
