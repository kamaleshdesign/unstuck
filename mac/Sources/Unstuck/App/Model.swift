import AVFoundation
import AppKit
import Carbon.HIToolbox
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

  static let hint = "Hold the talk keys and say the task you keep avoiding."
  /// Shorter holds than this count as a tap.
  static let tap = Duration.milliseconds(300)

  @ObservationIgnored var showBar: (_ typing: Bool) -> Void = { _ in }
  @ObservationIgnored var hideBar: () -> Void = {}
  @ObservationIgnored var showSettings: () -> Void = {}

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
    UserDefaults.standard.set(try? JSONEncoder().encode(new), forKey: "talkShortcut")
  }

  /// While the person records a new shortcut, the old one must not fire.
  func pauseShortcut(_ paused: Bool) {
    if paused { hotkeys.unregister(.talk) } else { hotkeys.register(.talk, shortcut) }
  }

  private static func savedShortcut() -> Shortcut {
    UserDefaults.standard.data(forKey: "talkShortcut").flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .talk
  }

  // MARK: Talking

  /// The talk keys went down, or the microphone button was used.
  func press() {
    guard phase != .listening else { return }
    halt() // Silences speech at once.
    pressedAt = .now
    guard let key = Keychain.readKey() else {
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

    turn += 1
    let mine = turn
    set(.listening, "Listening. Release the keys to send.")
    chunks = 0
    peak = 0
    loops = [Loop(id: mine, done: false)]
    showBar(false)

    let hearing = Saaras(key: key) { [weak self] words in
      guard let self, self.turn == mine, !words.isEmpty else { return }
      self.line = words
    }
    self.hearing = hearing
    microphone.start(
      onAudio: { [weak self] pcm, level in
        hearing.send(pcm)
        Task { @MainActor in
          guard let self, self.turn == mine, self.phase == .listening else { return }
          self.level = Double(level)
          self.chunks += 1
          self.peak = max(self.peak, level)
        }
      },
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
        let final = try await hearing.finish()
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
      pressedAt = .now - Model.tap
      release()
    } else {
      press()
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

  /// Milestone 1 has no brain yet: it says back what it heard.
  private func answer(_ text: String) async throws {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty {
      return showProblem("I did not hear anything. Hold the keys and try again.")
    }
    if Model.isStop(text) { return stopAll() }
    guard let key = Keychain.readKey() else { return showProblem("Add your Sarvam key in Settings first.") }
    let reply = Model.reply(to: text)
    set(.speaking, reply)
    try await bulbul.speak(reply, key: key)
    loops = loops.map { Loop(id: $0.id, done: true) }
    set(.idle, reply)
    hideSoon()
  }

  nonisolated static func reply(to text: String) -> String {
    let said = text.trimmingCharacters(in: CharacterSet(charactersIn: ".!? "))
    return said.count <= 90 ? "You said: \(said)." : "I heard you. I cannot do tasks yet."
  }

  nonisolated static func isStop(_ text: String) -> Bool {
    text.lowercased().trimmingCharacters(in: CharacterSet.alphanumerics.inverted) == "stop"
  }

  // MARK: Stopping

  /// Everything halts at once: listening, speech and any running work.
  func stopAll() {
    log.notice("stopped")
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
      return stopAll()
    }
    escapedAt = .now
  }

  private func set(_ new: Phase, _ text: String) {
    phase = new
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
