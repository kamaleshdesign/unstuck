import AVFoundation

/// Speaks one short sentence with Bulbul, in the language the person spoke.
@MainActor
final class Bulbul {
  private var player: AVAudioPlayer?

  nonisolated static func body(_ text: String, language: String = Language.english, speaker: String? = nil, codec: String = "mp3") -> [String: Any] {
    ["text": String(text.prefix(2500)), "language_code": language, "model": "bulbul:v4-flash",
     "speaker": speaker ?? Language.replySpeaker(language), "output_audio_codec": codec]
  }

  nonisolated static func sound(_ body: [String: Any], key: String) async throws -> Data {
    var request = Sarvam.request("/text-to-speech", key: key)
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    let json = try await Sarvam.send(request)
    guard let first = (json["audios"] as? [String])?.first, let data = Data(base64Encoded: first) else {
      throw Sarvam.Failure("Bulbul sent no sound.")
    }
    return data
  }

  /// Returns when the sentence has been spoken, with the words that were said.
  /// The sentence comes in English. If the other language fails, it is said in English.
  /// Cancelling the task or calling stop() silences it.
  @discardableResult
  func speak(_ sentence: String, in language: String = Language.english, key: String) async throws -> String {
    var said = sentence
    var mp3: Data?
    if language != Language.english {
      do {
        let translated = try await Language.translate(sentence, to: language, key: key)
        mp3 = try await Self.sound(Self.body(translated, language: language), key: key)
        said = translated
      } catch {
        try Task.checkCancellation()
        log.error("could not speak \(language, privacy: .public), using English: \(error.localizedDescription, privacy: .public)")
      }
    }
    if mp3 == nil { mp3 = try await Self.sound(Self.body(sentence), key: key) }
    try Task.checkCancellation()
    let player = try AVAudioPlayer(data: mp3!)
    self.player = player
    player.play()
    while player.isPlaying { try await Task.sleep(for: .milliseconds(80)) }
    return said
  }

  func stop() {
    player?.stop()
    player = nil
  }
}
