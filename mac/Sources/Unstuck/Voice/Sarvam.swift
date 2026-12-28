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

  /// Plain fields and one file, as `multipart/form-data`.
  static func form(_ request: inout URLRequest, fields: [(String, String)], file: (name: String, type: String, data: Data)) {
    let boundary = "unstuck-\(UUID().uuidString)"
    var body = Data()
    func line(_ s: String) { body.append(Data((s + "\r\n").utf8)) }
    for (name, value) in fields {
      line("--\(boundary)"); line("Content-Disposition: form-data; name=\"\(name)\""); line(""); line(value)
    }
    line("--\(boundary)")
    // A quote or a new line in a file's name would break out of the header.
    let name = file.name.map { "\"\r\n".contains($0) || $0.isNewline ? "-" : String($0) }.joined()
    line("Content-Disposition: form-data; name=\"file\"; filename=\"\(name)\""); line("Content-Type: \(file.type)"); line("")
    body.append(file.data)
    line(""); line("--\(boundary)--")
    request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
    request.httpBody = body
  }

  typealias Fetch = @Sendable (URLRequest) async throws -> (Data, URLResponse)

  /// Only for calls that read or make something at the provider: a passing fault is tried twice more.
  /// Nothing that acts on the Mac goes through here.
  static func send(_ request: URLRequest, from provider: Provider = .sarvam,
                   fetch: Fetch = { try await URLSession.shared.data(for: $0) },
                   wait: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) async throws -> [String: Any] {
    var waits: [Duration] = [.seconds(1), .seconds(3)]
    while true {
      let data: Data, response: URLResponse
      do {
        (data, response) = try await fetch(request)
      } catch let error as URLError where error.code == .timedOut && !waits.isEmpty {
        try await wait(waits.removeFirst())
        continue
      }
      let status = (response as? HTTPURLResponse)?.statusCode ?? 0
      if [429, 500, 502, 503].contains(status), !waits.isEmpty {
        let usual = waits.removeFirst()
        // Never long enough to look stuck.
        let asked = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init)
        try await wait(asked.map { .seconds(min(max($0, 0), 20)) } ?? usual)
        continue
      }
      guard (200..<300).contains(status) else { throw Failure(explain(status, provider), status: status) }
      guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        throw Failure("\(provider.name) sent an answer I could not read.")
      }
      return json
    }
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
