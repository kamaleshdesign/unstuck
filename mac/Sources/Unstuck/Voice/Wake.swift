import AVFoundation
import Speech
import Synchronization

/// The words "Hey Unstuck".
enum WakePhrase {
  private static let greetings: Set<String> = ["hey", "hay", "hi", "hello", "okay", "ok", "a", "he"]
  /// What recognizers write for "Unstuck".
  private static let names = [["unstuck"], ["unstack"], ["unstick"], ["unstock"], ["anstak"], ["un", "stuck"], ["and", "stuck"], ["on", "stuck"]]

  /// The words after the last "Hey Unstuck", or nil when it was not said.
  static func after(_ text: String, bare: Bool = true) -> String? {
    let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
    let plain = words.map { $0.lowercased().filter(\.isLetter) }
    var found: Int?
    // The name by itself, in any language, but only where a sentence starts: "I feel unstuck" is not a call.
    for i in words.indices where bare && (i == 0 || words[i - 1].last.map({ ".?!।".contains($0) }) == true) {
      let name = words[i].unicodeScalars.filter { !CharacterSet.punctuationCharacters.contains($0) }.map(String.init).joined().lowercased()
      if ["unstuck", "anstak"].contains(name) { found = i + 1 }
    }
    for i in plain.indices where greetings.contains(plain[i]) {
      for name in names where plain.dropFirst(i + 1).starts(with: name) { found = i + 1 + name.count }
    }
    return found.map { words.dropFirst($0).joined(separator: " ") }
  }

  /// Whether listening should wake. "Hey Unstuck" always does. The name alone does only when nothing
  /// follows it yet, so "Unstuck the boxes" heard whole is left alone.
  static func wakes(_ text: String) -> Bool {
    after(text, bare: false) != nil || after(text) == ""
  }

  /// Nothing but the name, once or many times: someone calling it, not asking for anything.
  static func isOnlyCalling(_ text: String) -> Bool {
    let called = ["unstuck", "unstack", "unstick", "unstock", "anstak", "stuck"]
    let words = text.lowercased().split { !$0.isLetter }.map(String.init)
    return words.contains(where: called.contains)
      && words.allSatisfy { called.contains($0) || greetings.contains($0) || ["un", "and", "on"].contains($0) }
  }

  /// The task without the phrase. A translation may move "Unstuck" further in,
  /// as in "Hey, open the Unstuck calculator."
  static func removed(from text: String) -> String {
    if let rest = after(text) { return rest }
    var words = text.split(whereSeparator: \.isWhitespace).map(String.init)
    let plain = { (word: String) in word.lowercased().filter(\.isLetter) }
    let single = Set(names.filter { $0.count == 1 }.map { $0[0] })
    guard let first = words.first, greetings.contains(plain(first)), words.contains(where: { single.contains(plain($0)) }) else { return text }
    words.removeFirst()
    words.removeAll { single.contains(plain($0)) }
    return words.joined(separator: " ")
  }
}

/// Speech recognition that stays on this Mac. Nothing heard here is sent anywhere.
enum OnDevice {
  static func recognizer() -> SFSpeechRecognizer? {
    ["en-IN", "en-US"].lazy.compactMap { SFSpeechRecognizer(locale: Locale(identifier: $0)) }
      .first { $0.supportsOnDeviceRecognition }
  }

  static func allow() async -> Bool {
    await withCheckedContinuation { done in
      SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) }
    }
  }

  static func request() -> SFSpeechAudioBufferRecognitionRequest {
    let request = SFSpeechAudioBufferRecognitionRequest()
    request.requiresOnDeviceRecognition = true
    request.shouldReportPartialResults = true
    request.contextualStrings = ["Unstuck", "Hey Unstuck"]
    return request
  }

  /// 16 kHz mono 16-bit audio, as the recognizer takes it.
  static func buffer(_ pcm: Data) -> AVAudioPCMBuffer? {
    let count = AVAudioFrameCount(pcm.count / 2)
    guard count > 0, let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1),
          let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count), let samples = out.floatChannelData?[0] else { return nil }
    out.frameLength = count
    pcm.withUnsafeBytes { raw in
      for (i, sample) in raw.bindMemory(to: Int16.self).enumerated() { samples[i] = Float(sample) / 32768 }
    }
    return out
  }
}
