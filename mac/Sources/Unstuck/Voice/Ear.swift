import Speech

/// Where the always-on microphone sends its audio. Safe to use from the audio thread: `lock` guards everything.
private final class Feed: @unchecked Sendable {
  private let lock = NSLock()
  private var recent: [(Data, Float)] = [] // The last few seconds, so nothing said in one breath is lost.
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var sink: (@Sendable (Data, Float) -> Void)?
  private var lastAudio = ContinuousClock.now
  private static let keep = 30 // Pieces of about 100 ms.

  /// True while the audio is only being searched for the phrase.
  @discardableResult
  func take(_ pcm: Data, _ level: Float) -> Bool {
    lock.withLock {
      lastAudio = .now
      recent.append((pcm, level))
      if recent.count > Feed.keep { recent.removeFirst(recent.count - Feed.keep) }
      if let sink { sink(pcm, level) }
      else if let buffer = OnDevice.buffer(pcm) { request?.append(buffer) }
      return request != nil
    }
  }

  func listen(with new: SFSpeechAudioBufferRecognitionRequest?) {
    lock.withLock { request = new; sink = nil }
  }

  /// Hands over what was just said, then everything that follows.
  func forward(to new: @escaping @Sendable (Data, Float) -> Void, replay: Bool) {
    lock.withLock {
      request = nil
      if replay { for (pcm, level) in recent { new(pcm, level) } }
      recent = []
      sink = new
    }
  }

  func clear() {
    lock.withLock { recent = []; request = nil; sink = nil; lastAudio = .now }
  }

  /// True when the microphone has gone quiet, as after plugging in headphones or sleeping.
  var dead: Bool { lock.withLock { ContinuousClock.now - lastAudio > .seconds(3) } }
}

/// Listens on this Mac for "Hey Unstuck".
@MainActor
final class Ear {
  var onWake: () -> Void = {}
  var onProblem: (String) -> Void = { _ in }

  private let microphone = Microphone()
  private let feed = Feed()
  private var recognizer: SFSpeechRecognizer?
  /// Empty unless tinyasr was built in.
  private lazy var spotters = TinySpotter.all()
  private var task: SFSpeechRecognitionTask?
  private var renew: Task<Void, Never>?
  private var open = false
  private var failures = 0
  /// Counts recognition sessions, so a finished one cannot act again.
  private var session = 0

  /// Opens the microphone if needed and waits for the phrase. Does nothing if already waiting.
  func wait() {
    if !open {
      recognizer = recognizer ?? OnDevice.recognizer()
      guard recognizer != nil else { return onProblem("This Mac cannot recognize speech on its own, so \"Hey Unstuck\" is off.") }
      open = true
      let feed = feed
      let spotters = spotters
      let heard: @Sendable () -> Void = { [weak self] in Task { @MainActor in self?.spotted() } }
      microphone.start(onAudio: { if feed.take($0, $1) { for spotter in spotters { spotter.push($0, heard: heard) } } }, onFailure: { [weak self] in
        Task { @MainActor in
          self?.close()
          self?.onProblem("I could not open the microphone.")
        }
      })
    }
    if task == nil { recognize() }
  }

  /// The words after the phrase go to the sink instead of the recognizer, until wait is called again.
  func forward(to sink: @escaping @Sendable (Data, Float) -> Void, replay: Bool) {
    wait() // The microphone must be open.
    drop()
    spotters.forEach { $0.reset() }
    feed.forward(to: sink, replay: replay)
  }

  func close() {
    drop()
    spotters.forEach { $0.reset() }
    feed.clear()
    if open { microphone.close() }
    open = false
  }

  private func drop() {
    session += 1
    renew?.cancel()
    task?.cancel()
    task = nil
  }

  private func recognize() {
    drop()
    let mine = session
    let request = OnDevice.request()
    feed.listen(with: request)
    task = recognizer?.recognitionTask(with: request) { @Sendable [weak self] result, error in
      let text = result?.bestTranscription.formattedString
      let ended = result?.isFinal == true
      let failure = error.map { ($0 as NSError).localizedDescription }
      Task { @MainActor in self?.heard(text, ended: ended, failure: failure, from: mine) }
    }
    // A fresh session now and then keeps the text short, and reopens a microphone that stopped.
    renew = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(30)) } catch { return }
      guard let self else { return }
      if feed.dead { close(); wait() } else { recognize() }
    }
  }

  private func spotted() {
    // Heard late: already woken, or no longer waiting.
    guard open, task != nil else { return }
    log.notice("woken by tinyasr")
    failures = 0
    drop()
    onWake()
  }

  private func heard(_ text: String?, ended: Bool, failure: String?, from: Int) {
    guard from == session else { return }
    if let text, WakePhrase.after(text) != nil {
      log.notice("woken by the Mac's recognizer")
      failures = 0
      drop()
      return onWake()
    }
    if let failure {
      // Silence ends a session with an error too. Only say something if it keeps happening at once.
      failures += 1
      log.notice("wake listening ended: \(failure, privacy: .public)")
      if failures == 5 { onProblem("I cannot listen for \"Hey Unstuck\". Turn on Dictation in System Settings, Keyboard.") }
      drop()
      let mine = session
      renew = Task { [weak self] in
        do { try await Task.sleep(for: .seconds(min(self?.failures ?? 1, 10))) } catch { return }
        if self?.session == mine { self?.recognize() }
      }
    } else if ended {
      recognize()
    } else if text != nil {
      failures = 0
    }
  }
}
