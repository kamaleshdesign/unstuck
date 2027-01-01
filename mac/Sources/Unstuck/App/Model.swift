import AVFoundation
import AppKit
import Carbon.HIToolbox
import Speech
import SwiftUI
import Synchronization

/// What Unstuck is doing right now, and the one place that changes it.
@MainActor @Observable
final class Model: AgentUI {
  enum Phase: Equatable { case idle, listening, thinking, speaking, typing }

  private(set) var phase = Phase.idle
  private(set) var line = Model.hint
  private(set) var isProblem = false
  private(set) var level = 0.0
  private(set) var loops = [Loop(id: 0, done: false)]
  private(set) var steps: [Step] = []
  /// A yes or no, or a question, waiting for the person.
  private(set) var question: String?
  var typed = ""
  var barVisible = false
  private(set) var shortcut = Model.savedShortcut()
  private(set) var shortcutTaken = false

  /// The key is read once, because macOS may stop to ask before handing it over.
  private(set) var key: String?
  private(set) var loadingKey = true
  private(set) var provider = Provider.saved
  private var ai: AI? { key.map { AI(provider: provider, key: $0, model: provider.chosenModel) } }

  static let hint = "Say \"Hey Unstuck\" and the task you keep avoiding."
  /// Shorter holds than this count as a tap.
  static let tap = Duration.milliseconds(300)
  /// How long without a new word before a hands-free task is sent. Longer when the person may not be done:
  /// the sentence is plainly unfinished, very short, or in another language.
  static func pause(after words: String) -> Duration {
    let said = words.lowercased().split { $0.isWhitespace || $0.isPunctuation }.map(String.init)
    if Model.isStop(words) || Safety.isYes(words) || said == ["no"] { return .milliseconds(1500) }
    if said.count < 4 { return .milliseconds(2800) }
    if words.hasSuffix(",") || ["and", "then", "also", "the", "a", "to", "from", "with", "in", "of"].contains(said.last ?? "") {
      return .milliseconds(2500)
    }
    return .milliseconds(plainEnglish(words) ? 1500 : 2200)
  }

  /// Indian languages arrive in English letters while the person talks, so the letters do not tell. The dictionary does.
  private static func plainEnglish(_ words: String) -> Bool {
    let names = Set(Saaras.keyterms.flatMap { $0.lowercased().split(separator: " ").map(String.init) })
    let said = words.lowercased().split { $0.isWhitespace || ($0.isPunctuation && $0 != "'") }.map(String.init)
    let unknown = said.filter { word in
      !names.contains(word) && NSSpellChecker.shared.checkSpelling(
        of: word, startingAt: 0, language: "en", wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location != NSNotFound
    }
    return words.allSatisfy { $0.isASCII || $0.isPunctuation } && unknown.count * 4 < said.count
  }

  static let tooSoon = Duration.seconds(3)

  /// After waking, the first scraps may be the phrase itself: wait for what follows it.
  /// In another script the phrase cannot be matched, so only the length tells.
  nonisolated static func heardAfterWaking(_ words: String) -> String {
    if let rest = WakePhrase.after(words) { return rest }
    let phraseAndMore = words.allSatisfy(\.isASCII) ? 3 : 2
    return words.split(separator: " ").count > phraseAndMore ? words : ""
  }

  /// Talk heard after waking can reach the model, which then picks some app. So an app the words
  /// do not name, for a task Prism is not sure about, is opened only after a yes.
  nonisolated static func mustAskToOpen(_ app: String, task: String, verdict: Judge.Verdict?) -> Bool {
    if let verdict, verdict.kind != "not_a_task", verdict.kindChance >= 0.7 { return false }
    let words = task.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    let name = app.lowercased().split(separator: " ").map(String.init)
    return !words.joined().contains(name.joined()) && !name.contains { $0.count > 3 && words.contains($0) }
  }

  nonisolated static func asksToExport(_ words: String) -> Bool {
    words.lowercased().split { !$0.isLetter && !$0.isNumber }.contains {
      ["export", "save", "render", "download", "mp4", "exporting", "saving"].contains(String($0))
    }
  }

  /// The model likes to add captions by itself.
  nonisolated static func asksForCaptions(_ words: String) -> Bool {
    words.range(of: #"\b(captions?|captioned|captioning|subtitles?|subtitled|(words|text) on (the )?screen)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
  }

  @ObservationIgnored var showBar: (_ typing: Bool) -> Void = { _ in }
  @ObservationIgnored var hideBar: () -> Void = {}
  @ObservationIgnored var showSettings: () -> Void = {}

  /// Waiting for "Hey Unstuck" without any key or click.
  private(set) var handsFree = UserDefaults.standard.object(forKey: "handsFree") as? Bool ?? true
  @ObservationIgnored private let ear = Ear()
  /// The present listening was started by voice.
  @ObservationIgnored private var woken = false
  @ObservationIgnored private let video = Video()
  @ObservationIgnored private let canvas = Figma()
  /// The language the present task was spoken in. Only what is said aloud uses it.
  @ObservationIgnored private var language = Language.english
  /// Still finding out which language was spoken.
  @ObservationIgnored private var knowing: Task<Void, Never>?
  /// Everything the person has said for the present task.
  @ObservationIgnored private var said = ""
  var pairingCode: String { canvas.code }
  func startFigma() { canvas.start() }
  @ObservationIgnored private var answering: (id: UUID, waiting: CheckedContinuation<String, Error>)?
  @ObservationIgnored private var answerTask: Task<Void, Never>?
  @ObservationIgnored private var turnOfTask = 0
  /// A dictation being recorded for `take_dictation`.
  @MainActor private final class Taking {
    var waiting: CheckedContinuation<Data, Error>?
    nonisolated let audio = Mutex(Data())
  }
  @ObservationIgnored private var taking: Taking?
  @ObservationIgnored private var nextTask: String?
  private enum Source { case keys, wake, answer }

  @ObservationIgnored let hotkeys = Hotkeys()
  @ObservationIgnored private let microphone = Microphone()
  @ObservationIgnored private let bulbul = Bulbul()
  @ObservationIgnored private let macVoice = MacVoice()
  @ObservationIgnored private var hearing: (any Hearing)?
  @ObservationIgnored private var work: Task<Void, Never>?
  @ObservationIgnored private var fade: Task<Void, Never>?
  @ObservationIgnored private var pressedAt = ContinuousClock.now
  @ObservationIgnored private var escapedAt: ContinuousClock.Instant?
  /// Counts utterances, so late audio from an old one is ignored.
  @ObservationIgnored private var turn = 0
  @ObservationIgnored private var chunks = 0
  /// When the words last changed.
  @ObservationIgnored private var wordsAt: ContinuousClock.Instant?
  @ObservationIgnored private var peak: Float = 0

  var busy: Bool { phase == .listening || phase == .thinking || phase == .speaking }

  func startHotkeys() {
    hotkeys.onPress = { [unowned self] id in
      switch id {
      case .talk:
        log.notice("talk keys down")
        press()
        watchKeys()
      case .escape: escape()
      case .confirm: reply("yes")
      }
    }
    hotkeys.onRelease = { [unowned self] id in
      guard id == .talk else { return }
      log.notice("talk keys up")
      release()
    }
    shortcutTaken = !hotkeys.register(.talk, shortcut)
  }

  /// Carbon can miss the release, for example when the modifiers come up first.
  /// So also watch Control, Option and Command, which needs no permission.
  private func watchKeys() {
    guard phase == .listening else { return }
    let mine = turn
    var wanted: NSEvent.ModifierFlags = []
    if shortcut.modifiers & UInt32(controlKey) != 0 { wanted.insert(.control) }
    if shortcut.modifiers & UInt32(optionKey) != 0 { wanted.insert(.option) }
    if shortcut.modifiers & UInt32(cmdKey) != 0 { wanted.insert(.command) }
    Task {
      var seen = false
      while turn == mine, phase == .listening {
        let held = NSEvent.modifierFlags.isSuperset(of: wanted)
        if held { seen = true }
        if seen && !held {
          log.notice("talk keys up, seen by watching")
          return release()
        }
        try? await Task.sleep(for: .milliseconds(40))
      }
    }
  }

  func setShortcut(_ new: Shortcut) {
    shortcutTaken = !hotkeys.register(.talk, new)
    if shortcutTaken { hotkeys.register(.talk, shortcut); return }
    shortcut = new
    log.notice("talk keys changed to \(new.label, privacy: .public)")
    UserDefaults.standard.set(try? JSONEncoder().encode(new), forKey: "talkShortcut")
  }

  /// While the person records a new shortcut, the old one must not fire.
  func pauseShortcut(_ paused: Bool) {
    if paused { hotkeys.unregister(.talk) } else { hotkeys.register(.talk, shortcut) }
  }

  private static func savedShortcut() -> Shortcut {
    UserDefaults.standard.data(forKey: "talkShortcut").flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .talk
  }

  // MARK: The key

  func loadKey() async {
    let wanted = provider
    let saved = await Task.detached { Keychain.readKey(wanted) }.value
    guard wanted == provider else { return }
    key = saved ?? key ?? (wanted.needsKey ? nil : "")
    loadingKey = false
  }

  func setProvider(_ new: Provider) {
    guard new != provider else { return }
    close()
    provider = new
    new.remember()
    log.notice("provider set to \(new.rawValue, privacy: .public)")
    key = nil
    loadingKey = true
    Task { await loadKey() }
    if new != .sarvam { Task { _ = await OnDevice.allow() } }
  }

  func saveKey(_ new: String) -> Bool {
    guard Keychain.saveKey(new, for: provider) else { return false }
    let new = new.trimmingCharacters(in: .whitespacesAndNewlines)
    key = new.isEmpty && provider.needsKey ? nil : new
    loadingKey = false
    return true
  }

  // MARK: Hands free

  func startHandsFree() async {
    ear.onWake = { [unowned self] in wake() }
    ear.onProblem = { [unowned self] in showProblem($0) }
    guard handsFree else { return }
    _ = await AVCaptureDevice.requestAccess(for: .audio)
    guard await OnDevice.allow() else {
      return showProblem("Allow Speech Recognition for Unstuck in System Settings, Privacy and Security.")
    }
    arm()
  }

  func setHandsFree(_ on: Bool) {
    handsFree = on
    UserDefaults.standard.set(on, forKey: "handsFree")
    log.notice("hands free set to \(on)")
    if on { Task { await startHandsFree() } } else { ear.close() }
  }

  /// Waits for the phrase whenever Unstuck is not already listening to a task.
  private func arm() {
    guard handsFree, phase != .listening,
          AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
          SFSpeechRecognizer.authorizationStatus() == .authorized else { return }
    ear.wait()
  }

  private func wake() {
    log.notice("heard Hey Unstuck")
    // While a question waits, the phrase answers it and the task carries on.
    if answering != nil { answerTask?.cancel(); hush() } else { halt() }
    guard key != nil else { return showProblem("Add your \(provider.name) key in Settings first.") }
    NSSound(named: "Tink")?.play()
    startListening(.wake)
    sendOnPause()
  }

  // MARK: Talking

  /// The talk keys went down, or the microphone button was used.
  func press() {
    // While words are being taken down, only letting go means anything.
    guard phase != .listening, taking == nil else { return }
    // Silences speech at once. A waiting question keeps its task.
    if answering != nil { answerTask?.cancel(); hush() } else { halt() }
    pressedAt = .now
    guard key != nil else {
      if loadingKey { return showProblem("macOS is asking about your key. Type your Mac password there and choose Always Allow.") }
      showProblem("Add your \(provider.name) key in Settings first.")
      return showSettings()
    }
    switch AVCaptureDevice.authorizationStatus(for: .audio) {
    case .authorized: break
    case .notDetermined:
      Task { _ = await AVCaptureDevice.requestAccess(for: .audio) }
      return showProblem("Allow the microphone, then hold the keys again.")
    default:
      showProblem("The microphone is off for Unstuck. Turn it on in System Settings, Privacy & Security, Microphone.")
      return showSettings()
    }
    // Without Sarvam the Mac does the hearing, which needs its own permission.
    if provider != .sarvam {
      switch SFSpeechRecognizer.authorizationStatus() {
      case .authorized: break
      case .notDetermined:
        Task { _ = await OnDevice.allow() }
        return showProblem("Allow Speech Recognition, then hold the keys again.")
      default:
        showProblem("Allow Speech Recognition for Unstuck in System Settings, Privacy and Security.")
        return showSettings()
      }
    }

    startListening(.keys)
  }

  private func startListening(_ source: Source) {
    guard let key else { return }
    let byVoice = source == .wake || (source == .answer && handsFree)
    woken = byVoice
    turn += 1
    let mine = turn
    set(.listening, byVoice ? "Listening. Just talk, I send it when you pause." : "Listening. Release the keys to send.")
    chunks = 0
    peak = 0
    wordsAt = nil
    if answering == nil {
      turnOfTask = mine
      steps = []
      loops = [Loop(id: mine, done: false)]
    }
    showBar(false)

    let partial: @MainActor @Sendable (String) -> Void = { [weak self] words in
      guard let self, self.turn == mine else { return }
      let words = source == .wake ? Model.heardAfterWaking(words) : words
      guard !words.isEmpty else { return }
      if words != self.line { self.wordsAt = .now }
      self.line = words
    }
    let hearing: any Hearing = provider == .sarvam ? Saaras(key: key, detect: answering == nil, onPartial: partial) : MacHearing(onPartial: partial)
    self.hearing = hearing
    let onAudio: @Sendable (Data, Float) -> Void = { [weak self] pcm, level in
        hearing.send(pcm)
        Task { @MainActor in
          guard let self, self.turn == mine, self.phase == .listening else { return }
          self.level = Double(level)
          self.chunks += 1
          self.peak = max(self.peak, level)
        }
      }
    // After waking, the microphone is already open and holds the start of the sentence.
    // An answer starts fresh, so the question Unstuck just spoke is not heard as part of it.
    if byVoice { return ear.forward(to: onAudio, replay: source == .wake) }
    microphone.start(
      onAudio: onAudio,
      onFailure: { [weak self] in
        Task { @MainActor in
          guard let self, self.turn == mine else { return }
          self.halt()
          self.showProblem("I could not open the microphone.")
        }
      })
  }

  /// The talk keys came up, or the microphone button was used again.
  func release() {
    if taking != nil { return finishTaking() }
    guard phase == .listening, let hearing else { return }
    if ContinuousClock.now - pressedAt < Model.tap {
      log.notice("short tap, typing")
      return beginTyping()
    }
    self.hearing = nil
    let words = line.hasPrefix("Listening.") ? "" : line
    set(.thinking, words.isEmpty ? "Working out what you said" : words)
    level = 0
    let listened = Task {
      do {
        try await Task.sleep(for: .milliseconds(150)) // Keep the end of the last word.
        await microphone.stop()
        log.notice("sent \(self.chunks) pieces of audio, loudest \(self.peak, format: .fixed(precision: 2))")
        if chunks == 0 { throw Sarvam.Failure("The microphone sent no sound. Check the input in System Settings, Sound.") }
        let heard = try await hearing.finish()
        let final = woken ? WakePhrase.removed(from: heard) : heard
        arm()
        log.notice("heard \(final.count) characters")
        try Task.checkCancellation()
        if answering != nil {
          if final.isEmpty { return waitForAnswer() }
          if Model.isStop(final) { return stopAll() }
          return reply(final)
        }
        language = Language.reply(to: hearing.language)
        knowing = Task {
          await hearing.settled()
          guard !Task.isCancelled else { return }
          language = Language.reply(to: hearing.language)
          log.notice("replying in \(self.language, privacy: .public)")
        }
        try await answer(final)
      } catch {
        hearing.cancel()
        // A missed answer must not end the task.
        if answering != nil && !Task.isCancelled { return waitForAnswer() }
        finishWithError(error)
      }
    }
    if answering != nil { answerTask = listened } else { work = listened }
  }

  /// The microphone button: click to start, click again to send.
  func micButton() {
    if phase == .listening {
      // A second click before any word is heard is nearly always too early to send.
      if wordsAt == nil && ContinuousClock.now - pressedAt < Model.tooSoon {
        log.notice("mic button, no words yet, still listening")
        line = "Listening. I have no words yet, so keep talking."
        return
      }
      log.notice("mic button, send")
      pressedAt = .now - Model.tap
      release()
    } else {
      log.notice("mic button, listen")
      press()
      if phase == .listening {
        line = "Listening. Just talk, I send it when you pause."
        sendOnPause()
      }
    }
  }

  /// With no keys to let go of, a pause in the words is the signal to send.
  private func sendOnPause() {
    let mine = turn
    let started = ContinuousClock.now
    Task {
      while turn == mine, phase == .listening {
        if let last = wordsAt, ContinuousClock.now - last > Model.pause(after: line) {
          log.notice("pause, send")
          pressedAt = .now - Model.tap
          return release()
        }
        if wordsAt == nil && ContinuousClock.now - started > .seconds(10) {
          // A question stays on screen until it is answered.
          if question != nil {
            hearing?.cancel()
            hearing = nil
            microphone.close()
            return waitForAnswer()
          }
          halt()
          // Woken by mistake: go back to waiting without a fuss.
          if woken { return close() }
          return showProblem("I did not hear any words. Check the microphone and try again.")
        }
        try? await Task.sleep(for: .milliseconds(100))
      }
    }
  }

  // MARK: Dictation

  /// Dictate takes 30 seconds at most.
  static let longestClip = Duration.seconds(29)

  /// Says "Go ahead" and records until a 3 second pause or a key release. Returns a WAV file.
  private func takeDown() async throws -> Data {
    guard let ai else { throw CancellationError() }
    try await say("Go ahead.")
    turn += 1
    let mine = turn
    woken = false // Closes the wake listener, so the words are not taken for a new task.
    set(.listening, "Listening. Just talk, I type it when you stop.")
    wordsAt = nil
    showBar(false)
    let take = Taking()
    // Saaras is here only to show the words arriving and to tell when they stop.
    let hearing = Saaras(key: ai.key, detect: false) { [weak self] words in
      guard let self, self.turn == mine, !words.isEmpty, words != self.line else { return }
      self.line = words
      self.wordsAt = .now
    }
    self.hearing = hearing
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { waiting in
        take.waiting = waiting
        taking = take
        microphone.start(
          onAudio: { [weak self] pcm, level in
            take.audio.withLock { $0.append(pcm) }
            hearing.send(pcm)
            Task { @MainActor in
              guard let self, self.turn == mine else { return }
              self.level = Double(level)
            }
          },
          onFailure: { [weak self] in
            Task { @MainActor in self?.dropTaking(Sarvam.Failure("I could not open the microphone.")) }
          })
        let started = ContinuousClock.now
        Task {
          while turn == mine, taking != nil {
            let now = ContinuousClock.now
            let paused = wordsAt.map { now - $0 > .seconds(3) } ?? (now - started > .seconds(10))
            if paused || now - started > Model.longestClip { return finishTaking() }
            try? await Task.sleep(for: .milliseconds(100))
          }
        }
      }
    } onCancel: {
      Task { @MainActor [weak self] in self?.dropTaking(CancellationError()) }
    }
  }

  private func finishTaking() {
    guard let take = taking, let waiting = take.waiting else { return }
    take.waiting = nil
    hearing?.cancel()
    hearing = nil
    level = 0
    set(.thinking, "Writing it down")
    Task {
      try? await Task.sleep(for: .milliseconds(150)) // Keep the end of the last word.
      await microphone.stop()
      // Stopped meanwhile: the words are not wanted any more.
      guard taking === take else { return waiting.resume(throwing: CancellationError()) }
      taking = nil
      let pcm = take.audio.withLock { $0 }
      log.notice("dictation, \(pcm.count / 32_000) seconds")
      waiting.resume(returning: Saaras.wav(pcm.prefix(30 * 32_000)))
    }
  }

  private func dropTaking(_ error: Error) {
    guard let take = taking else { return }
    taking = nil
    take.waiting?.resume(throwing: error)
    take.waiting = nil
  }

  // MARK: Typing

  func beginTyping() {
    if answering != nil {
      hotkeys.unregister(.confirm) // Return now sends what is typed.
      answerTask?.cancel()
      hearing?.cancel()
      hearing = nil
      hush()
      microphone.close()
    } else {
      halt()
    }
    set(.typing, "Type your task and press Return.")
    if answering == nil {
      steps = []
      loops = [Loop(id: turn, done: false)]
    }
    showBar(true)
  }

  func submitTyped() {
    let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    typed = ""
    if answering == nil { woken = false }
    if answering != nil { return reply(text) }
    set(.thinking, text)
    knowing?.cancel()
    language = Language.english
    work = Task {
      do { try await answer(text) } catch { finishWithError(error) }
    }
  }

  // MARK: Answering

  private func answer(_ text: String) async throws {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty || WakePhrase.isOnlyCalling(text) {
      if woken { return close() }
      return showProblem("I did not hear any words. Try again.")
    }
    if Model.isStop(text) { return stopAll() }
    guard let ai else { return showProblem("Add your \(provider.name) key in Settings first.") }
    set(.thinking, text)
    steps = []
    said = text
    let prism = ai.provider == .sarvam
    let verdict = prism ? await Judge.ask(task: text, done: [], key: ai.key) : nil
    try Task.checkCancellation()
    let talking = prism && TalkItThrough.mentioned(text)
    // Only after "Hey Unstuck": someone who pressed the keys or typed meant it.
    if woken && !talking && Judge.isChatter(verdict) { return close() }
    let apps = Apps.installed(), files = Video.files(for: text)
    // Looked for only when the task speaks of one. macOS may stop to ask about a folder, so not on the main thread.
    let aboutPaper = verdict?.kind == "document" || text.range(of: #"\b(bill|letter|document|notice|form|invoice|receipt|pdf)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
    let papers = prism && aboutPaper ? await Task.detached { Documents.files() }.value : []
    var openApp = AppTools.open(apps, goal: text) { [weak self] in self?.status($0) }
    if woken {
      openApp.confirm = { value in
        guard let value, let name = Apps.match(value, in: Array(apps.keys)),
              Model.mustAskToOpen(name, task: text, verdict: verdict) else { return nil }
        return "Open \(name)?"
      }
    }
    video.progress = { [weak self] in self?.status($0) }
    video.announce = { [weak self] in try await self?.say($0) }
    canvas.progress = { [weak self] in self?.status($0) }
    canvas.announce = { [weak self] in try await self?.say($0) }
    canvas.ask = { [weak self] question in
      guard let self else { throw CancellationError() }
      let answer = try await ask(question)
      said += "\n" + answer
      return answer
    }

    // New for every task, so nothing on the screen is read unless this task asks to.
    let controls = Controls()
    controls.progress = { [weak self] in self?.status($0) }
    var agent = Agent(
      ui: self,
      world: { [video, canvas, weak self] in
        let resolve = await video.world(importable: files)
        let figma = await canvas.world(words: { self?.said ?? text }, ai: ai)
        let screen = controls.world()
        // The model likes to export by itself. It is only offered when the person spoke of it.
        let video = resolve.tools.filter {
          ($0.name != "export" || Model.asksToExport(self?.said ?? text)) && ($0.name != "add_captions" || Model.asksForCaptions(self?.said ?? text))
        }
        // Dictate is Sarvam's, and needs its key.
        let dictation = prism ? [Dictate.tool(
          hasPlace: { controls.hasTypingPlace }, question: { controls.questionBeforeDictating() },
          listen: { [weak self] in
            guard let self else { throw CancellationError() }
            return try await takeDown()
          },
          clip: { try await Dictate.clip($0, key: ai.key) },
          write: { try await controls.put($0) },
          announce: { [weak self] in try await self?.say($0) })] : []
        let announce: @MainActor @Sendable (String) async throws -> Void = { [weak self] in try await self?.say($0) }
        var errands = [Reminders.tool(announce: announce), Reminders.eventTool(announce: announce),
                       Places.website(said: { self?.said ?? text }), Places.file()]
        if prism {
          errands.append(Research.tool(find: { question in
            self?.status("Researching. This takes a little while.")
            return try await Research.answer(question, agent: UserDefaults.standard.string(forKey: Research.agentKey), key: ai.key,
                                             save: { UserDefaults.standard.set($0, forKey: Research.agentKey) })
          }))
        }
        if prism, aboutPaper {
          errands.append(Documents.tool(
            files: papers,
            read: { [weak self] file in
              self?.status("Reading \(file.lastPathComponent)")
              let data = try await Task.detached { try Data(contentsOf: file) }.value
              // The language of the paper is not known. Bills here are mostly English; "indic" is the general reader.
              await self?.knowing?.value
              let language = self?.language == Language.english ? "en-IN" : "indic"
              return try await Documents.letter(data, name: file.lastPathComponent, language: language, key: ai.key)
            },
            ask: { [weak self] question in
              guard let self else { throw CancellationError() }
              return try await ask(question)
            },
            remind: { try await Reminders.save($0, at: $1) }))
        }
        if prism, Dub.mentioned(text) {
          errands.append(Dub.tool(files: { Dub.file(for: Dub.spoken($0, in: text)) }, dub: { [weak self] file, language in
            let name = Dub.languages[language] ?? language
            self?.status("Dubbing into \(name). This takes about a minute.")
            let data = try await Task.detached { try Data(contentsOf: file) }.value
            let video = try await Dub.video(data, name: file.lastPathComponent, from: "auto", into: language, key: ai.key,
                                            progress: { [weak self] done in await self?.status("Dubbing into \(name), \(done)%") })
            let out = Dub.output(for: file, language: language)
            try video.write(to: out, options: .withoutOverwriting)
            return out
          }))
        }
        if prism, Dub.isAll(text), let booth = errands.last { return ([booth], "") }
        if talking {
          return ([TalkItThrough.tool(
            talk: { [weak self] in
              guard let self else { throw CancellationError() }
              return try await talkItThrough(ai.key)
            },
            ask: { [weak self] question in
              guard let self else { throw CancellationError() }
              return try await ask(question)
            },
            start: { [weak self] in self?.nextTask = $0 })], "")
        }
        return ([openApp, CloseApp.tool(goal: text)] + errands + dictation + screen.tools + video + figma.tools,
                resolve.state + "\n" + figma.state + "\n" + screen.state + "\nAPPS:\n" + apps.keys.sorted().joined(separator: "\n"))
      },
      decide: { [weak self] goal, done, state, tools in
        self?.status("Thinking about the next step")
        // What went wrong, or what was pressed, so a failed task can be traced. Never the words typed.
        // These carry the person's own words, so they are not logged.
        let unlogged = ["type", "read_document", "set_reminder", "add_event", "dub_video", "open_website", "open_file", "research"]
          .flatMap { ["Did: \($0)", "Failed: \($0)"] } + ["The person said no", "You asked", "The person answered"]
        if let last = done.last, !unlogged.contains(where: last.hasPrefix) {
          log.notice("so far: \(last, privacy: .public)")
        }
        let asked = ContinuousClock.now
        let move = try await Brain.decide(goal: goal, log: done, state: state, tools: tools, ai: ai)
        log.notice("model took \((ContinuousClock.now - asked).formatted(.units(allowed: [.seconds], fractionalPart: .show(length: 1))), privacy: .public)")
        log.notice("actions: \(move.actions.map(\.tool).joined(separator: ", "), privacy: .public)")
        return move
      })
    if let verdict, verdict.kindChance >= 0.7 { agent.answer = { Controls.calculatorAnswer() }
    agent.kind = verdict.kind }
    if prism { agent.judge = { goal, done in await Judge.ask(task: goal, done: done, key: ai.key) } }
    let result = try await agent.run(text)
    try Task.checkCancellation()
    log.notice("task ended, finished: \(result.finished)")
    if steps.isEmpty { loops = loops.map { Loop(id: $0.id, done: result.finished) } }
    else { self.steps(Model.shown(steps, finished: result.finished)) }
    try await say(result.reply)
    set(.idle, result.reply)
    hideSoon()
    // The step from the talk, which the person said yes to.
    if let step = nextTask {
      nextTask = nil
      try await answer(step)
    }
  }

  private func talkItThrough(_ sarvamKey: String) async throws -> String? {
    guard let agent = TalkItThrough.Agent.saved() else { throw Sarvam.Failure("Add your voice agent in Settings first.") }
    let key = await Task.detached { Keychain.readVoiceKey() }.value ?? sarvamKey
    turn += 1
    woken = false // Closes the wake listener, so the chat is not taken for a new task.
    set(.listening, "Calling your coach")
    showBar(false)
    do {
      let step = try await TalkItThrough.call(agent, key: key, microphone: microphone) { [weak self] in self?.line = $0 }
      set(.thinking, "Done talking")
      return step
    } catch {
      set(.thinking, "The talk ended early")
      throw error
    }
  }

  /// The steps as the task ended. An unfinished task never shows every step done.
  nonisolated static func shown(_ steps: [Step], finished: Bool) -> [Step] {
    var shown = steps
    if finished { for i in shown.indices { shown[i].done = true } }
    else if shown.allSatisfy(\.done), !shown.isEmpty { shown[shown.count - 1].done = false }
    return shown
  }

  private func say(_ sentence: String) async throws {
    guard let ai else { return }
    await knowing?.value
    try Task.checkCancellation()
    set(.speaking, sentence)
    if ai.provider == .sarvam {
      try await Model.voice({ try await bulbul.speak(sentence, in: language, key: ai.key) }, else: { try await macVoice.speak(sentence) })
    } else {
      try await Model.voice({ try await macVoice.speak(sentence) }, else: {})
    }
    try Task.checkCancellation()
  }

  /// A sentence that cannot be spoken stays on the screen and the task goes on. Only stopping throws.
  static func voice(_ first: () async throws -> Void, else second: () async throws -> Void) async throws {
    do { return try await first() } catch {
      if error is CancellationError { throw error }
      try Task.checkCancellation()
      log.error("could not speak: \(error.localizedDescription, privacy: .public)")
    }
    do { try await second() } catch {
      if error is CancellationError { throw error }
      try Task.checkCancellation()
    }
  }

  private func hush() {
    bulbul.stop()
    macVoice.stop()
  }

  // MARK: Steps and questions

  func steps(_ new: [Step]) {
    steps = new
    loops = new.enumerated().map { Loop(id: turnOfTask * 10 + $0.offset, done: $0.element.done) }
  }

  func status(_ text: String) {
    guard phase != .listening else { return }
    set(.thinking, text)
  }

  /// Says the question, then listens for the answer. Keys, voice, clicks and typing all answer it.
  func ask(_ question: String) async throws -> String {
    self.question = question
    defer { self.question = nil; answering = nil; hotkeys.unregister(.confirm) }
    showBar(false)
    let id = UUID()
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { waiting in
        answering = (id, waiting)
        hotkeys.register(.confirm, .confirm)
        answerTask = Task {
          // Fails only when the question was answered or stopped meanwhile. Then there is nothing to listen for.
          guard (try? await say(question)) != nil else { return }
          if answering?.id == id && phase != .listening {
            startListening(.answer)
            sendOnPause()
          }
        }
      }
    } onCancel: {
      Task { @MainActor [weak self] in self?.drop(id) }
    }
  }

  private func waitForAnswer() {
    set(.thinking, "Waiting for your answer: \(question ?? "")")
  }

  func reply(_ answer: String) {
    guard let waiting = answering?.waiting else { return }
    answering = nil
    answerTask?.cancel()
    hearing?.cancel()
    hearing = nil
    hush()
    microphone.close()
    log.notice("question answered")
    set(.thinking, answer)
    arm() // Answered by click or key, "Hey Unstuck" must still be heard.
    waiting.resume(returning: answer)
  }

  private func drop(_ id: UUID? = nil) {
    guard let current = answering, id == nil || current.id == id else { return }
    answering = nil
    current.waiting.resume(throwing: CancellationError())
  }

  nonisolated static func isStop(_ text: String) -> Bool {
    let said = text.lowercased().split { !$0.isLetter }.joined(separator: " ")
    return ["stop", "stop it", "stop now", "stop stop", "cancel"].contains(said)
  }

  // MARK: Stopping

  /// Everything halts at once: listening, speech and any running work.
  func stopAll() {
    log.notice("stopped, after \(self.chunks) pieces of audio, loudest \(self.peak, format: .fixed(precision: 2)), words shown \(self.wordsAt != nil)")
    halt()
    set(.idle, "Stopped.")
    hideSoon()
  }

  func close() {
    halt()
    set(.idle, Model.hint)
    barVisible = false
    hideBar()
  }

  private func halt() {
    if phase == .speaking { log.notice("speech silenced") }
    turn += 1
    fade?.cancel()
    work?.cancel()
    work = nil
    hearing?.cancel()
    hearing = nil
    hush()
    answerTask?.cancel()
    drop()
    dropTaking(CancellationError())
    video.stop()
    canvas.server.abandon()
    level = 0
    microphone.close()
    if busy { phase = .idle }
    hotkeys.unregister(.escape)
  }

  /// Esc is only taken from other apps while something is running. Press it twice.
  private func escape() {
    // For a yes or no, one Esc means no.
    if answering != nil { return reply("no") }
    if let last = escapedAt, ContinuousClock.now - last < .seconds(1) {
      escapedAt = nil
      log.notice("Esc twice")
      return stopAll()
    }
    log.notice("Esc once")
    escapedAt = .now
  }

  private func set(_ new: Phase, _ text: String) {
    phase = new
    if new == .listening { if !woken { ear.close() } } else { arm() }
    line = text
    isProblem = false
    if busy { hotkeys.register(.escape, .escape) } else { hotkeys.unregister(.escape) }
  }

  private func finishWithError(_ error: Error) {
    if Task.isCancelled || error is CancellationError { return }
    level = 0
    showProblem((error as? Sarvam.Failure)?.errorDescription
      ?? (error is URLError ? unreachable : "That did not work. Try again."))
  }

  private var unreachable: String {
    provider == .ollama && key?.isEmpty == true ? "I cannot reach Ollama on this Mac. Open the Ollama app."
      : "I cannot reach \(provider.name). Check your internet."
  }

  private func showProblem(_ text: String) {
    log.error("shown to the person: \(text, privacy: .public)")
    set(.idle, text)
    isProblem = true
    showBar(false)
    NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                         userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    hideSoon()
  }

  private func hideSoon() {
    fade?.cancel()
    fade = Task {
      do { try await Task.sleep(for: .seconds(8)) } catch { return }
      close()
    }
  }
}
