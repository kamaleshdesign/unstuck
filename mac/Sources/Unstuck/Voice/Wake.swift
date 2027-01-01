import AVFoundation
import Speech
import Synchronization

/// The words "Hey Unstuck".
enum WakePhrase {
  private static let greetings: Set<String> = ["hey", "hay", "hi", "hello", "okay", "ok", "a", "he"]
  /// What recognizers write for "Unstuck".
  private static let names = [["unstuck"], ["unstack"], ["unstick"], ["unstock"], ["anstak"], ["un", "stuck"], ["and", "stuck"], ["on", "stuck"]]

  /// The words after the last "Hey Unstuck", or nil when it was not said.
  static func after(_ text: String) -> String? {
    let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
    let plain = words.map { $0.lowercased().filter(\.isLetter) }
    var found: Int?
    // As the Tamil model writes it: அன்ஸ்டக் or அன்ஸ்டர்.
    let tamil = words.map { $0.unicodeScalars.filter { (0x0B80...0x0BFF).contains($0.value) }.map(String.init).joined() }
    let isName = { (word: String) in word.hasPrefix("அன்ஸ்ட") }
    if tamil.first.map(isName) == true { found = 1 }
    for i in tamil.indices.dropFirst() where isName(tamil[i]) && ["ஹே", "ஏய்", "ஹலோ", "ஹாய்", "வணக்கம்"].contains(tamil[i - 1]) { found = i + 1 }
    for i in plain.indices where greetings.contains(plain[i]) {
      for name in names where plain.dropFirst(i + 1).starts(with: name) { found = i + 1 + name.count }
    }
    return found.map { words.dropFirst($0).joined(separator: " ") }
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
