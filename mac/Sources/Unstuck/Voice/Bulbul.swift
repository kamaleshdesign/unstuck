import AVFoundation

/// Speaks one short sentence with Bulbul.
@MainActor
final class Bulbul {
  private var player: AVAudioPlayer?

  nonisolated static func body(_ text: String) -> [String: Any] {
    ["text": String(text.prefix(2500)), "language_code": "en-IN", "model": "bulbul:v4-flash",
     "speaker": "simran_en_customer", "output_audio_codec": "mp3"]
  }

  /// Returns when the sentence has been spoken. Cancelling the task or calling stop() silences it.
  func speak(_ text: String, key: String) async throws {
    var request = Sarvam.request("/text-to-speech", key: key)
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: Self.body(text))
    let json = try await Sarvam.send(request)
    try Task.checkCancellation()
    guard let first = (json["audios"] as? [String])?.first, let mp3 = Data(base64Encoded: first) else {
      throw Sarvam.Failure("Bulbul sent no sound.")
    }
    let player = try AVAudioPlayer(data: mp3)
    self.player = player
    player.play()
    while player.isPlaying { try await Task.sleep(for: .milliseconds(80)) }
  }

  func stop() {
    player?.stop()
    player = nil
  }
}
