import Foundation

/// Sarvam Dictate: clean text in the language that was spoken, not an English translation.
enum Dictate {
  struct Result: Equatable, Sendable {
    var text: String
    /// False when Dictate could not tidy it, so `text` is the raw transcript.
    var cleaned: Bool
    var language: String?
  }

  /// "Take this down". `listen` returns the recording, and `write` puts words at the cursor.
  @MainActor static func tool(
    hasPlace: @escaping @MainActor @Sendable () -> Bool,
    question: @escaping @MainActor @Sendable () -> String?,
    listen: @escaping @MainActor @Sendable () async throws -> Data,
    clip: @escaping @MainActor @Sendable (Data) async throws -> Result,
    write: @escaping @MainActor @Sendable (String) async throws -> Void,
    announce: @escaping @MainActor @Sendable (String) async throws -> Void
  ) -> Tool {
    Tool(
      name: "take_dictation",
      help: "listens to the person and types their words, in their own language, where the cursor is. Use it when they say take this down, write what I say or dictate, and never type for that. value is empty. It waits for them to speak.",
      confirm: { _ in question() },
      run: { _, _ in
        guard hasPlace() else { throw Sarvam.Failure("Click where you want the words, then ask me again.") }
        let result = try await clip(try await listen())
        guard !result.text.isEmpty else { throw Sarvam.Failure("I did not hear any words, so I typed nothing.") }
        guard !Model.isStop(result.text) else { throw Sarvam.Failure("Stopped. I typed nothing.") }
        try await write(result.text)
        if !result.cleaned { try await announce("I typed it as I heard it. I could not clean it up.") }
        return "Typed what was said."
      })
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
