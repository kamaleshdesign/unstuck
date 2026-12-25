import AVFoundation
import AppKit
import Carbon.HIToolbox
import Speech
import SwiftUI

/// What Unstuck is doing right now, and the one place that changes it.
@MainActor @Observable
final class Model {
  enum Phase: Equatable { case idle, listening, thinking, speaking, typing }

  private(set) var phase = Phase.idle
  private(set) var line = Model.hint
  private(set) var isProblem = false
  private(set) var level = 0.0
  private(set) var loops = [Loop(id: 0, done: false)]
  var typed = ""
  var barVisible = false
  private(set) var shortcut = Model.savedShortcut()
  private(set) var shortcutTaken = false

  /// The key is read once, because macOS may stop to ask before handing it over.
  private(set) var key: String?
  private(set) var loadingKey = true

  static let hint = "Say \"Hey Unstuck\" and the task you keep avoiding."
  /// Shorter holds than this count as a tap.
  static let tap = Duration.milliseconds(300)
  /// How long without a new word before a hands-free task is sent.
  static let pause = Duration.milliseconds(1800)
  static let tooSoon = Duration.seconds(3)

  @ObservationIgnored var showBar: (_ typing: Bool) -> Void = { _ in }
  @ObservationIgnored var hideBar: () -> Void = {}
  @ObservationIgnored var showSettings: () -> Void = {}

  /// Waiting for "Hey Unstuck" without any key or click.
  private(set) var handsFree = UserDefaults.standard.object(forKey: "handsFree") as? Bool ?? true
  @ObservationIgnored private let ear = Ear()
  /// The present listening was started by voice.
  @ObservationIgnored private var woken = false

  @ObservationIgnored let hotkeys = Hotkeys()
  @ObservationIgnored private let microphone = Microphone()
  @ObservationIgnored private let bulbul = Bulbul()
  @ObservationIgnored private var hearing: Saaras?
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
    let saved = await Task.detached { Keychain.readKey() }.value
    key = saved ?? key
    loadingKey = false
  }

  func saveKey(_ new: String) -> Bool {
    guard Keychain.saveKey(new) else { return false }
    let new = new.trimmingCharacters(in: .whitespacesAndNewlines)
    key = new.isEmpty ? nil : new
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
    halt()
    guard key != nil else { return showProblem("Add your Sarvam key in Settings first.") }
    NSSound(named: "Tink")?.play()
    startListening(byVoice: true)
    sendOnPause()
  }

  // MARK: Talking

  /// The talk keys went down, or the microphone button was used.
  func press() {
    guard phase != .listening else { return }
    halt() // Silences speech at once.
    pressedAt = .now
    guard key != nil else {
      if loadingKey { return showProblem("macOS is asking about your key. Type your Mac password there and choose Always Allow.") }
      showProblem("Add your Sarvam key in Settings first.")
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

    startListening(byVoice: false)
  }

  private func startListening(byVoice: Bool) {
    guard let key else { return }
    woken = byVoice
    turn += 1
    let mine = turn
    set(.listening, byVoice ? "Listening. Just talk, I send it when you pause." : "Listening. Release the keys to send.")
    chunks = 0
    peak = 0
    wordsAt = nil
    loops = [Loop(id: mine, done: false)]
    showBar(false)

    let hearing = Saaras(key: key) { [weak self] words in
      guard let self, self.turn == mine else { return }
      // After waking, the first scraps may be the phrase itself: wait for what follows it.
      let words = self.woken ? WakePhrase.after(words) ?? (words.split(separator: " ").count > 3 ? words : "") : words
      guard !words.isEmpty else { return }
      if words != self.line { self.wordsAt = .now }
      self.line = words
    }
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
    if byVoice { return ear.forward(to: onAudio) }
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
    guard phase == .listening, let hearing else { return }
    if ContinuousClock.now - pressedAt < Model.tap {
      log.notice("short tap, typing")
      return beginTyping()
    }
    self.hearing = nil
    let words = line.hasPrefix("Listening.") ? "" : line
    set(.thinking, words.isEmpty ? "Working out what you said" : words)
    level = 0
    work = Task {
      do {
        try await Task.sleep(for: .milliseconds(150)) // Keep the end of the last word.
        await microphone.stop()
        log.notice("sent \(self.chunks) pieces of audio, loudest \(self.peak, format: .fixed(precision: 2))")
        if chunks == 0 { throw Sarvam.Failure("The microphone sent no sound. Check the input in System Settings, Sound.") }
        let heard = try await hearing.finish()
        let final = woken ? WakePhrase.after(heard) ?? heard : heard
        arm()
        log.notice("heard \(final.count) characters")
        try Task.checkCancellation()
        try await answer(final)
      } catch {
        hearing.cancel()
        finishWithError(error)
      }
    }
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
        if let last = wordsAt, ContinuousClock.now - last > Model.pause {
          log.notice("pause, send")
          pressedAt = .now - Model.tap
          return release()
        }
        if wordsAt == nil && ContinuousClock.now - started > .seconds(10) {
          halt()
          // Woken by mistake: go back to waiting without a fuss.
          if woken { return close() }
          return showProblem("I did not hear any words. Check the microphone and try again.")
        }
        try? await Task.sleep(for: .milliseconds(100))
      }
    }
  }

  // MARK: Typing

  func beginTyping() {
    halt()
    set(.typing, "Type your task and press Return.")
    loops = [Loop(id: turn, done: false)]
    showBar(true)
  }

  func submitTyped() {
    let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    typed = ""
    set(.thinking, text)
    work = Task {
      do { try await answer(text) } catch { finishWithError(error) }
    }
  }

  // MARK: Answering

  /// For now Unstuck can open apps and make a new file in them.
  private func answer(_ text: String) async throws {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty {
      if woken { return close() }
      return showProblem("I did not hear any words. Try again.")
    }
    if Model.isStop(text) { return stopAll() }
    guard let key else { return showProblem("Add your Sarvam key in Settings first.") }
    set(.thinking, text)
    let apps = Apps.installed()
    let move = try await Brain.decide(text, apps: Array(apps.keys), key: key)
    try Task.checkCancellation()
    log.notice("opening \(move.open.count) apps")

    // One knot per thing to do: opening each app, and each new file.
    let count = move.open.count + move.open.filter(\.newFile).count
    if count > 0 { loops = (0..<count).map { Loop(id: turn * 10 + $0, done: false) } }
    var knot = 0
    var problems: [String] = []
    for step in move.open {
      set(.thinking, "Opening \(step.app)")
      let running = await Apps.open(apps[step.app]!)
      try Task.checkCancellation()
      if running == nil { problems.append("I could not open \(step.app).") } else { loops[knot].done = true }
      knot += 1
      guard step.newFile else { continue }
      defer { knot += 1 }
      guard let running else { continue }
      if !Menus.canMakeNew(in: step.app) {
        problems.append("I cannot make a new file in \(step.app) yet.")
      } else if !Menus.allowed() {
        problems.append("Turn on Unstuck under Accessibility in Privacy and Security, then ask again.")
      } else {
        set(.thinking, "Making a new file in \(step.app)")
        if let pressed = try await Menus.makeNew(in: running) {
          log.notice("pressed \(pressed, privacy: .public)")
          loops[knot].done = true
        } else {
          problems.append("I could not make a new file in \(step.app).")
        }
      }
    }

    let reply = problems.first ?? move.reply
    set(.speaking, reply)
    try await bulbul.speak(reply, key: key)
    if problems.isEmpty { loops = loops.map { Loop(id: $0.id, done: true) } }
    set(.idle, reply)
    hideSoon()
  }

  nonisolated static func isStop(_ text: String) -> Bool {
    text.lowercased().trimmingCharacters(in: CharacterSet.alphanumerics.inverted) == "stop"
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
    bulbul.stop()
    level = 0
    microphone.close()
    if busy { phase = .idle }
    hotkeys.unregister(.escape)
  }

  /// Esc is only taken from other apps while something is running. Press it twice.
  private func escape() {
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
      ?? (error is URLError ? "I cannot reach Sarvam. Check your internet." : "That did not work. Try again."))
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
