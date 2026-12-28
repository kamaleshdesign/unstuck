import Foundation

/// Sarvam Dictate: clean text in the language that was spoken, not an English translation.
enum Dictate {
  struct Result: Equatable, Sendable {
    var text: String
    /// False when Dictate could not tidy it, so `text` is the raw transcript.
    var cleaned: Bool
    var language: String?
  }

  /// The path has no slash at its end: with one, the docs say the request is sent on without encryption.
  static func request(_ wav: Data, key: String) -> URLRequest {
    var request = Sarvam.request("/v2/dictate", key: key)
    Sarvam.form(&request, fields: [("language_code", "auto"), ("mode", "transcribe"), ("style", #"{"preset":"clean"}"#)],
                file: (name: "speech.wav", type: "audio/wav", data: wav))
    return request
  }

  static func read(_ reply: [String: Any]) -> Result? {
    guard let text = reply["text"] as? String else { return nil }
    return Result(text: text.trimmingCharacters(in: .whitespacesAndNewlines), cleaned: reply["degraded"] as? String == nil,
                  language: reply["language_code"] as? String)
  }

  /// A clip of up to 30 seconds, as a WAV file.
  static func clip(_ wav: Data, key: String) async throws -> Result {
    guard let result = read(try await Sarvam.send(request(wav, key: key))) else { throw Sarvam.Failure("Dictate sent an answer I could not read.") }
    return result
  }
}
