import AVFoundation
import Speech

/// One utterance being heard.
protocol Hearing: AnyObject, Sendable {
  /// 16 kHz mono 16-bit audio. Safe to call from the audio thread.
  func send(_ pcm: Data)
  /// The person let go. Returns the final words.
  func finish() async throws -> String
  func cancel()
  /// The language spoken, if the hearing can tell.
  var language: String? { get }
  /// Waits until the language is known.
  func settled() async
}

extension Hearing { func settled() async {} }

extension Saaras: Hearing {}

/// The words so far. The recognizer may start over after a pause, so finished stretches are kept.
struct Transcript {
  private var kept: [String] = []
  private var current = ""
  private var closed = false

  var text: String { (kept + [current]).filter { !$0.isEmpty }.joined(separator: " ") }

  /// `ended` is true when the recognizer says this stretch of speech is over.
  mutating func take(_ words: String, ended: Bool) {
    if words.isEmpty { return }
    // After a stretch ends, words that do not carry on from it are a new one.
    if closed && !words.lowercased().hasPrefix(current.lowercased()) { kept.append(current) }
    current = words
    closed = ended
  }
}

/// One utterance, heard by the Mac itself. Used when the provider is not Sarvam. The audio stays here.
final class MacHearing: Hearing, @unchecked Sendable {
  private let lock = NSLock() // Guards everything below.
  private let request = OnDevice.request()
  private var recognizer: SFSpeechRecognizer?
  private var task: SFSpeechRecognitionTask?
  private var words = Transcript()
  private var outcome: Result<String, Error>?
  private var waiting: CheckedContinuation<String, Error>?
  /// The Mac listens for English only.
  var language: String? { nil }

  init(onPartial: @escaping @MainActor @Sendable (String) -> Void) {
    request.contextualStrings = Saaras.keyterms
    recognizer = OnDevice.recognizer()
    guard let recognizer else {
      outcome = .failure(Sarvam.Failure("This Mac cannot recognize speech on its own. Choose Sarvam in Settings."))
      return
    }
    task = recognizer.recognitionTask(with: request) { @Sendable [weak self] result, error in
      guard let self else { return }
      if let result {
        let said = lock.withLock {
          words.take(result.bestTranscription.formattedString, ended: result.speechRecognitionMetadata != nil)
          return words.text
        }
        if result.isFinal { end(.success(said)) }
        else if !said.isEmpty { Task { @MainActor in onPartial(said) } }
      }
      if let error = error as NSError? {
        let said = lock.withLock { words.text }
        // 1110 is silence.
        if !said.isEmpty || error.code == 1110 { end(.success(said)) }
        else {
          log.error("Mac hearing failed: \(error.localizedDescription, privacy: .public)")
          end(.failure(Sarvam.Failure("This Mac could not hear that. Turn on Dictation in System Settings, Keyboard.")))
        }
      }
    }
  }

  func send(_ pcm: Data) {
    guard let buffer = OnDevice.buffer(pcm) else { return }
    lock.withLock { if outcome == nil { request.append(buffer) } }
  }

  func finish() async throws -> String {
    request.endAudio()
    let giveUp = Task { [weak self] in
      try await Task.sleep(for: .seconds(4))
      guard let self else { return }
      end(.success(lock.withLock { self.words.text }))
    }
    defer {
      giveUp.cancel()
      task?.cancel()
    }
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { next in
        lock.lock()
        if let outcome { lock.unlock(); next.resume(with: outcome); return }
        waiting = next
        lock.unlock()
      }
    } onCancel: {
      self.cancel()
    }
  }

  func cancel() {
    end(.failure(CancellationError()))
    task?.cancel()
  }

  /// The first ending wins.
  private func end(_ result: Result<String, Error>) {
    let next: CheckedContinuation<String, Error>? = lock.withLock {
      guard outcome == nil else { return nil }
      outcome = result
      defer { waiting = nil }
      return waiting
    }
    next?.resume(with: result)
  }
}

/// Speaks one short sentence with the Mac's own voice.
@MainActor
final class MacVoice: NSObject, AVSpeechSynthesizerDelegate {
  private let synthesizer = AVSpeechSynthesizer()
  private var speaking: (id: ObjectIdentifier, done: CheckedContinuation<Void, Never>)?

  override init() {
    super.init()
    synthesizer.delegate = self
  }

  /// Returns when the sentence has been spoken. Cancelling the task or calling stop() silences it.
  func speak(_ text: String) async throws {
    stop()
    try Task.checkCancellation()
    let utterance = AVSpeechUtterance(string: String(text.prefix(2500)))
    utterance.voice = AVSpeechSynthesisVoice(language: "en-IN") ?? AVSpeechSynthesisVoice(language: "en-US")
    await withTaskCancellationHandler {
      await withCheckedContinuation { done in
        speaking = (ObjectIdentifier(utterance), done)
        synthesizer.speak(utterance)
      }
    } onCancel: {
      Task { @MainActor [weak self] in self?.stop() }
    }
    try Task.checkCancellation()
  }

  func stop() {
    let current = speaking
    speaking = nil
    synthesizer.stopSpeaking(at: .immediate)
    current?.done.resume()
  }

  private func ended(_ id: ObjectIdentifier) {
    guard speaking?.id == id else { return }
    speaking?.done.resume()
    speaking = nil
  }

  nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    let id = ObjectIdentifier(utterance)
    Task { @MainActor in ended(id) }
  }

  nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    let id = ObjectIdentifier(utterance)
    Task { @MainActor in ended(id) }
  }
}
