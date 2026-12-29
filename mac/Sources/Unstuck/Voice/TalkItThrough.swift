@preconcurrency import AVFoundation
import Foundation
import Synchronization

/// A two minute spoken chat with a Sarvam voice agent that ends in one tiny first step.
/// The messages are the ones `@sarvam/voice-agents-sdk` 0.0.42 sends.
enum TalkItThrough {
  static let longest = Duration.seconds(120)

  /// Which agent to call. Set in Settings; none of these is a secret.
  struct Agent: Equatable, Sendable {
    var app, org, workspace: String

    static func saved(_ defaults: UserDefaults = .standard) -> Agent? {
      let values = ["voiceAgentApp", "voiceAgentOrg", "voiceAgentWorkspace"]
        .map { (defaults.string(forKey: $0) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
      // They go into an address, so nothing but what an id is made of.
      guard values.allSatisfy({ $0.wholeMatch(of: /[A-Za-z0-9_-]+/) != nil }) else { return nil }
      return Agent(app: values[0], org: values[1], workspace: values[2])
    }
  }

  static func mentioned(_ text: String) -> Bool {
    text.range(of: #"\btalk (it|this|that|me) (through|over)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
  }

  static func request(_ agent: Agent, key: String) -> URLRequest {
    var request = URLRequest(url: URL(string: "https://apps.sarvam.ai/api/app-runtime/orgs/\(agent.org)/workspaces/\(agent.workspace)/apps/\(agent.app)/url?interaction_type=call")!)
    request.timeoutInterval = 20
    request.setValue(key, forHTTPHeaderField: "X-API-Key")
    return request
  }

  static func socket(_ signed: String) -> URL? {
    guard var parts = URLComponents(string: signed), parts.scheme == "wss" else { return nil }
    parts.queryItems = (parts.queryItems ?? []) + [
      URLQueryItem(name: "user_identifier", value: "unstuck-mac"), URLQueryItem(name: "user_identifier_type", value: "custom"),
      URLQueryItem(name: "input_sample_rate", value: "16000"), URLQueryItem(name: "output_sample_rate", value: "16000"),
    ]
    return parts.url
  }

  static func message(_ type: String, _ extra: [String: Any] = [:], at now: Date = .now) -> String {
    var body = extra
    body["type"] = type
    body["origin"] = "client"
    body["timestamp"] = now.timeIntervalSince1970
    return String(decoding: (try? JSONSerialization.data(withJSONObject: body)) ?? Data(), as: UTF8.self)
  }

  static func sound(_ pcm: Data) -> String {
    message("client.media.audio_chunk", ["audio_base64": pcm.base64EncodedString(), "format": "audio/wav", "sample_rate": 16000])
  }

  enum Event: Equatable {
    case audio(Data)
    case said(role: String, text: String)
    case interrupted
    case ping(Int)
    case ended
    case other(String)
  }

  static func read(_ json: String) -> Event? {
    guard let o = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any], let type = o["type"] as? String else { return nil }
    switch type {
    case "server.media.audio_chunk", "server.media.audio":
      guard let base64 = o["audio_base64"] as? String, let data = Data(base64Encoded: base64) else { return nil }
      return .audio(data.starts(with: Data("RIFF".utf8)) ? data.dropFirst(44) : data)
    case "server.event.transcription", "server.media.text":
      let text = (o["content"] ?? o["text"] ?? o["transcript"]) as? String
      return text.map { .said(role: (o["role"] as? String) ?? "bot", text: $0) } ?? .other(type)
    case "server.event.user_interrupt": return .interrupted
    case "server.system.ping": return .ping((o["event_id"] as? Int) ?? 0)
    case "server.action.interaction_end": return .ended
    default: return .other(type)
    }
  }

  /// The step the coach ends with: "Your first step is: open the file."
  static func step(_ said: String) -> String? {
    guard let at = said.range(of: "first step is", options: .caseInsensitive) else { return nil }
    let rest = said[at.upperBound...].drop { ":,- ".contains($0) }
    let end = rest.firstIndex { ".!?\n".contains($0) } ?? rest.endIndex
    let step = rest[..<end].trimmingCharacters(in: .whitespacesAndNewlines)
    return step.isEmpty || step.count > 200 ? nil : step
  }

  static func timeLeft(_ seconds: Int) -> String {
    "Talk it through. \(max(0, seconds) / 60):" + String(format: "%02d", max(0, seconds) % 60) + " left. Press Esc twice to stop."
  }

  /// "Talk it through with me". `talk` holds the chat and returns the step, if one was named.
  @MainActor static func tool(
    talk: @escaping @MainActor @Sendable () async throws -> String?,
    ask: @escaping @MainActor @Sendable (String) async throws -> String,
    start: @escaping @MainActor @Sendable (String) -> Void
  ) -> Tool {
    Tool(
      name: "talk_it_through",
      help: "a two minute spoken chat that finds the first tiny step. Use it when they ask to talk it through. value is empty.",
      run: { _, _ in
        guard let step = try await talk() else { return "We talked, but no first step was named." }
        let question = "Your first step: \(step). Shall I start it with you?"
        if Safety.isYes(try await ask(question), to: question) { start(step) }
        return "Your first step is: \(step)."
      })
  }

  /// Holds the call. `microphone` hands out 16 kHz audio. Returns the step the coach named.
  @MainActor static func call(_ agent: Agent, key: String, microphone: Microphone?, status: @escaping @MainActor (String) -> Void,
                              heard: (@MainActor (Event) -> Void)? = nil, for length: Duration = longest) async throws -> String? {
    let (data, response) = try await URLSession.shared.data(for: request(agent, key: key))
    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard code == 200, let reply = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let signed = reply["url"] as? String, let url = socket(signed) else {
      throw Sarvam.Failure(code == 401 || code == 403 ? "Sarvam refused the voice agent key." : "The voice agent did not answer (\(code)).", status: code)
    }
    let socket = URLSession.shared.webSocketTask(with: url)
    socket.maximumMessageSize = 4_000_000
    let speaker = try Speaker()
    socket.resume()
    let started = ContinuousClock.now
    let clock = Task { @MainActor in
      while !Task.isCancelled, ContinuousClock.now - started < length {
        status(timeLeft(Int((length - (.now - started)).components.seconds)))
        try? await Task.sleep(for: .seconds(1))
      }
      if !Task.isCancelled { socket.cancel(with: .normalClosure, reason: nil) }
    }
    defer {
      clock.cancel()
      microphone?.close()
      speaker.stop()
      socket.cancel(with: .normalClosure, reason: nil)
    }
    var step: String?
    var coach = ""
    try await withTaskCancellationHandler {
      try await socket.send(.string(message("client.action.interaction_start")))
      microphone?.start(
        onAudio: { pcm, _ in
          // Without echo cancelling, the coach would hear itself. Silence goes while it speaks.
          socket.send(.string(sound(speaker.isPlaying ? Data(count: pcm.count) : pcm))) { _ in }
        },
        onFailure: { socket.cancel(with: .goingAway, reason: nil) })
      while true {
        let message: URLSessionWebSocketTask.Message
        do { message = try await socket.receive() } catch {
          // Closed at the time limit, or by the agent after its goodbye.
          if coach.isEmpty && ContinuousClock.now - started < .seconds(10) { throw Sarvam.Failure("The voice agent hung up at once.") }
          return
        }
        guard case .string(let text) = message, let event = read(text) else { continue }
        heard?(event)
        switch event {
        case .audio(let pcm): speaker.play(pcm)
        case .said(let role, let words) where role != "user":
          coach += " " + words
          step = TalkItThrough.step(coach) ?? step
        case .interrupted: speaker.flush()
        case .ping(let id): try await socket.send(.string(TalkItThrough.message("client.system.pong", ["event_id": id])))
        case .ended: return
        default: break
        }
      }
    } onCancel: {
      socket.cancel(with: .goingAway, reason: nil)
    }
    try Task.checkCancellation()
    // Let the goodbye finish.
    while speaker.isPlaying { try await Task.sleep(for: .milliseconds(100)) }
    return step
  }

  /// Plays 16 kHz 16-bit audio as it arrives.
  final class Speaker: Sendable {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
    private let until = Mutex(Date.distantPast)

    init() throws {
      engine.attach(node)
      engine.connect(node, to: engine.mainMixerNode, format: format)
      try engine.start()
      node.play()
    }

    var isPlaying: Bool { until.withLock { $0 > .now } }

    func play(_ pcm: Data) {
      let count = pcm.count / 2
      guard count > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
            let out = buffer.floatChannelData?[0] else { return }
      buffer.frameLength = AVAudioFrameCount(count)
      pcm.withUnsafeBytes { raw in
        for i in 0..<count { out[i] = Float(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self))) / 32768 }
      }
      node.scheduleBuffer(buffer, completionHandler: nil)
      until.withLock { $0 = max($0, .now).addingTimeInterval(Double(count) / 16_000) }
    }

    /// The person spoke over the coach.
    func flush() {
      node.stop()
      node.play()
      until.withLock { $0 = .distantPast }
    }

    func stop() {
      node.stop()
      engine.stop()
    }
  }
}
