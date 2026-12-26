import Foundation
import Synchronization

/// One utterance, heard by Saaras. Audio goes up while the person talks and words come back,
/// first in the language spoken and at the end in English.
/// The socket calls every language English, so the same audio also goes to the plain REST
/// endpoint, which names the language. That answer is the fallback if the socket fails.
final class Saaras: Sendable {
  static let keyterms = ["Unstuck", "Chess", "Calculator", "Notes", "TextEdit", "Figma", "DaVinci Resolve", "timeline", "Instagram", "Pongal", "captions", "vertical"]
  static let socketURL = URL(string: "wss://\(Sarvam.host)/speech-to-text-realtime/ws")!

  private enum Outgoing: Sendable { case audio(Data), end }

  typealias Rest = @Sendable (Data, String) async throws -> (text: String, language: String?)

  private let key: String
  private let rest: Rest
  private let detect: Bool
  private let socket: URLSessionWebSocketTask
  private let outgoing: AsyncStream<Outgoing>.Continuation
  private let heard = Mutex(Data())
  private let usedRest = Mutex(false)
  var fellBack: Bool { usedRest.withLock { $0 } }
  private let detected = Mutex<String?>(nil)
  /// The language the person spoke, known once the final words are in.
  var language: String? { detected.withLock { $0 } }
  private let sender: Task<Void, Error>
  private let receiver: Task<(String, String?), Error>

  init(key: String, url: URL = Saaras.socketURL, streamType: String = "fast", terms: [String] = Saaras.keyterms, detect: Bool = true,
       rest: @escaping Rest = { try await Saaras.transcribe($0, key: $1) }, onPartial: @escaping @MainActor @Sendable (String) -> Void) {
    self.key = key
    self.rest = rest
    self.detect = detect
    var request = URLRequest(url: Saaras.query(url, streamType: streamType, terms: terms))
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
        case .final(let words, let language): return (words, language)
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
    let audio = heard.withLock { $0 }
    let second = detect ? Task { [rest, key] in try await rest(audio, key) } : nil
    let giveUp = Task { [socket] in
      try await Task.sleep(for: .seconds(6))
      socket.cancel(with: .goingAway, reason: nil)
    }
    defer {
      giveUp.cancel()
      second?.cancel()
      socket.cancel(with: .normalClosure, reason: nil)
    }
    return try await withTaskCancellationHandler {
      do {
        let (words, language) = try await receiver.value
        // Knowing the language is not worth a long wait.
        let tooLong = Task {
          try await Task.sleep(for: .seconds(3))
          second?.cancel()
        }
        defer { tooLong.cancel() }
        var named: String?
        do { named = try await second?.value.language }
        catch { log.error("could not get the language: \(error.localizedDescription, privacy: .public)") }
        try Task.checkCancellation()
        if detect { log.notice("language: socket \(language ?? "none", privacy: .public), second \(named ?? "none", privacy: .public)") }
        detected.withLock { $0 = named ?? language }
        return words
      } catch {
        try Task.checkCancellation()
        log.error("Saaras socket failed: \(error.localizedDescription, privacy: .public)")
        usedRest.withLock { $0 = true }
        let again = if let second { try await second.value } else { try await rest(audio, key) }
        detected.withLock { $0 = again.language }
        return again.text
      }
    } onCancel: { [socket] in
      socket.cancel(with: .goingAway, reason: nil)
      second?.cancel()
    }
  }

  func cancel() {
    outgoing.finish()
    sender.cancel()
    receiver.cancel()
    socket.cancel(with: .goingAway, reason: nil)
  }

  static func query(_ url: URL, streamType: String = "fast", terms: [String] = keyterms) -> URL {
    let terms = String(data: try! JSONSerialization.data(withJSONObject: terms), encoding: .utf8)!
    var c = URLComponents(url: url, resolvingAgainstBaseURL: false)!
    c.queryItems = [
      ("model", "saaras:v4"), ("language_code", "auto"), ("mode", "translate"), ("endpointing", "manual"),
      ("encoding", "linear16"), ("sample_rate", "16000"), ("stream_type", streamType), ("keyterms", terms),
    ].map { URLQueryItem(name: $0.0, value: $0.1) }
    return c.url!
  }

  enum Message: Equatable { case partial(String), final(String, language: String? = nil), failed(String), other }

  static func read(_ json: String) -> Message {
    guard let o = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
          let event = o["event"] as? String else { return .other }
    let text = o["text"] as? String ?? ""
    switch event {
    case "transcript.partial": return .partial(text)
    case "transcript.final": return .final(text, language: o["language"] as? String)
    case "error" where o["is_fatal"] as? Bool != false:
      return .failed(o["message"] as? String ?? "Saaras stopped listening.")
    default: return .other
    }
  }

  /// The fallback: POST /speech-to-text, up to 30 seconds.
  static func transcribe(_ pcm: Data, key: String) async throws -> (text: String, language: String?) {
    let boundary = "unstuck-\(UUID().uuidString)"
    var body = Data()
    func line(_ s: String) { body.append(Data((s + "\r\n").utf8)) }
    for (name, value) in [("model", "saaras:v4"), ("language_code", "unknown"), ("mode", "translate")] {
      line("--\(boundary)"); line("Content-Disposition: form-data; name=\"\(name)\""); line(""); line(value)
    }
    line("--\(boundary)")
    line("Content-Disposition: form-data; name=\"file\"; filename=\"speech.wav\""); line("Content-Type: audio/wav"); line("")
    body.append(wav(pcm.prefix(30 * 32_000)))
    line(""); line("--\(boundary)--")

    var request = Sarvam.request("/speech-to-text", key: key)
    request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
    request.httpBody = body
    let json = try await Sarvam.send(request)
    return (json["transcript"] as? String ?? "", json["language_code"] as? String)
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
