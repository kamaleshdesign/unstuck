import Foundation
import Synchronization

/// One utterance, heard by Saaras. Audio goes up while the person talks and words come back.
/// If the socket fails, the same audio is sent once to the plain REST endpoint.
final class Saaras: Sendable {
  static let keyterms = ["Unstuck", "Figma", "DaVinci Resolve", "timeline", "Instagram", "Pongal", "captions", "vertical"]
  static let socketURL = URL(string: "wss://\(Sarvam.host)/speech-to-text-realtime/ws")!

  private enum Outgoing: Sendable { case audio(Data), end }

  private let key: String
  private let socket: URLSessionWebSocketTask
  private let outgoing: AsyncStream<Outgoing>.Continuation
  private let heard = Mutex(Data())
  private let usedRest = Mutex(false)
  var fellBack: Bool { usedRest.withLock { $0 } }
  private let sender: Task<Void, Error>
  private let receiver: Task<String, Error>

  init(key: String, url: URL = Saaras.socketURL, onPartial: @escaping @MainActor @Sendable (String) -> Void) {
    self.key = key
    var request = URLRequest(url: Saaras.query(url))
    request.setValue(key, forHTTPHeaderField: "api-subscription-key")
    let socket = URLSession.shared.webSocketTask(with: request)
    self.socket = socket
    let (stream, continuation) = AsyncStream<Outgoing>.makeStream()
    outgoing = continuation
    socket.resume()

    sender = Task {
      try await socket.send(.string(#"{"event":"speech_start"}"#))
      for await item in stream {
        switch item {
        case .audio(let pcm):
          try await socket.send(.string(#"{"event":"audio_input","audio":"\#(pcm.base64EncodedString())"}"#))
        case .end:
          try await socket.send(.string(#"{"event":"speech_end"}"#))
          return
        }
      }
    }
    receiver = Task {
      while true {
        let text: String
        switch try await socket.receive() {
        case .string(let s): text = s
        case .data(let d): text = String(decoding: d, as: UTF8.self)
        @unknown default: continue
        }
        switch Saaras.read(text) {
        case .partial(let words): await onPartial(words)
        case .final(let words): return words
        case .failed(let why): throw Sarvam.Failure(why)
        case .other: continue
        }
      }
    }
  }

  /// 16 kHz mono 16-bit audio, in small pieces. Safe to call from the audio thread.
  func send(_ pcm: Data) {
    heard.withLock { $0.append(pcm) }
    // Saaras refuses frames over 16,000 bytes on the fast stream.
    var start = pcm.startIndex
    while start < pcm.endIndex {
      let end = min(start + 6400, pcm.endIndex)
      outgoing.yield(.audio(pcm[start..<end]))
      start = end
    }
  }

  /// The person let go. Returns the final words.
  func finish() async throws -> String {
    outgoing.yield(.end)
    outgoing.finish()
    let giveUp = Task { [socket] in
      try await Task.sleep(for: .seconds(6))
      socket.cancel(with: .goingAway, reason: nil)
    }
    defer {
      giveUp.cancel()
      socket.cancel(with: .normalClosure, reason: nil)
    }
    do {
      return try await withTaskCancellationHandler {
        try await receiver.value
      } onCancel: { [socket] in
        socket.cancel(with: .goingAway, reason: nil)
      }
    } catch {
      try Task.checkCancellation()
      log.error("Saaras socket failed: \(error.localizedDescription, privacy: .public)")
      usedRest.withLock { $0 = true }
      return try await Saaras.transcribe(heard.withLock { $0 }, key: key)
    }
  }

  func cancel() {
    outgoing.finish()
    sender.cancel()
    receiver.cancel()
    socket.cancel(with: .goingAway, reason: nil)
  }

  static func query(_ url: URL) -> URL {
    let terms = String(data: try! JSONSerialization.data(withJSONObject: keyterms), encoding: .utf8)!
    var c = URLComponents(url: url, resolvingAgainstBaseURL: false)!
    c.queryItems = [
      ("model", "saaras:v4"), ("language_code", "en-IN"), ("endpointing", "manual"),
      ("encoding", "linear16"), ("sample_rate", "16000"), ("stream_type", "fast"), ("keyterms", terms),
    ].map { URLQueryItem(name: $0.0, value: $0.1) }
    return c.url!
  }

  enum Message: Equatable { case partial(String), final(String), failed(String), other }

  static func read(_ json: String) -> Message {
    guard let o = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
          let event = o["event"] as? String else { return .other }
    let text = o["text"] as? String ?? ""
    switch event {
    case "transcript.partial": return .partial(text)
    case "transcript.final": return .final(text)
    case "error" where o["is_fatal"] as? Bool != false:
      return .failed(o["message"] as? String ?? "Saaras stopped listening.")
    default: return .other
    }
  }

  /// The fallback: POST /speech-to-text, up to 30 seconds.
  static func transcribe(_ pcm: Data, key: String) async throws -> String {
    let boundary = "unstuck-\(UUID().uuidString)"
    var body = Data()
    func line(_ s: String) { body.append(Data((s + "\r\n").utf8)) }
    for (name, value) in [("model", "saaras:v4"), ("language_code", "en-IN")] {
      line("--\(boundary)"); line("Content-Disposition: form-data; name=\"\(name)\""); line(""); line(value)
    }
    line("--\(boundary)")
    line("Content-Disposition: form-data; name=\"file\"; filename=\"speech.wav\""); line("Content-Type: audio/wav"); line("")
    body.append(wav(pcm.prefix(30 * 32_000)))
    line(""); line("--\(boundary)--")

    var request = Sarvam.request("/speech-to-text", key: key)
    request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
    request.httpBody = body
    return try await Sarvam.send(request)["transcript"] as? String ?? ""
  }

  /// A WAV header in front of 16 kHz mono 16-bit audio.
  static func wav(_ pcm: Data) -> Data {
    var d = Data()
    func text(_ s: String) { d.append(Data(s.utf8)) }
    func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
    func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { d.append(contentsOf: $0) } }
    text("RIFF"); u32(36 + pcm.count); text("WAVE")
    text("fmt "); u32(16); u16(1); u16(1); u32(16_000); u32(32_000); u16(2); u16(16)
    text("data"); u32(pcm.count)
    d.append(pcm)
    return d
  }
}
