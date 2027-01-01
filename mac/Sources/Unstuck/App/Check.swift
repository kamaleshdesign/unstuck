import AppKit
import Foundation
import Speech
import Synchronization
import os

let log = Logger(subsystem: "com.kamalesh.unstuck", category: "voice")

/// `Unstuck --check speech.wav` sends a recording through Saaras and Bulbul with the saved key
/// and prints what happened. It needs no microphone and never prints the key.
///
/// `Unstuck --ask "open Figma"` prints the first move the brain would make, without doing it.
///
/// `Unstuck --wake speech.wav` prints what the on-device recognizer hears in it.
/// Start it with `open`, so macOS asks Unstuck itself for permission.
@MainActor
enum Check {
  /// The chosen provider and its saved key.
  private static func savedAI() -> AI? {
    let provider = Provider.saved
    guard let key = Keychain.readKey(provider) ?? (provider.needsKey ? nil : "") else { print("No \(provider.name) key is saved."); return nil }
    return AI(provider: provider, key: key, model: provider.chosenModel)
  }

  /// Hears a recording and speaks one sentence with the Mac itself, as used without Sarvam. Needs no key.
  static func macVoice(_ path: String) async -> Bool {
    guard await OnDevice.allow() else { print("Speech recognition is not allowed."); return false }
    guard let wav = try? Data(contentsOf: URL(fileURLWithPath: path)), let at = wav.range(of: Data("data".utf8)) else {
      print("Give a 16 kHz mono 16-bit WAV file."); return false
    }
    let pcm = Data(wav[(at.upperBound + 4)...])
    do {
      var partials = 0
      let session = MacHearing { _ in partials += 1 }
      for start in stride(from: 0, to: pcm.count, by: 3200) {
        session.send(pcm.subdata(in: start..<min(start + 3200, pcm.count)))
        try await Task.sleep(for: .milliseconds(100))
      }
      print("The Mac heard: \(try await session.finish())")
      print("Live partials: \(partials)")
      try await MacVoice().speak("The check is done.")
      print("The Mac voice spoke.")
      return true
    } catch {
      print("Failed: \(error.localizedDescription)")
      return false
    }
  }

  static func wake(_ path: String) async -> Bool {
    guard await OnDevice.allow() else { print("Speech recognition is not allowed."); return false }
    guard let recognizer = OnDevice.recognizer(), let wav = try? Data(contentsOf: URL(fileURLWithPath: path)),
          let at = wav.range(of: Data("data".utf8)), let audio = OnDevice.buffer(Data(wav[(at.upperBound + 4)...])) else {
      print("No on-device recognizer, or not a WAV file."); return false
    }
    let request = OnDevice.request()
    request.append(audio)
    request.endAudio()
    let text: String = await withCheckedContinuation { done in
      let once = Once(done)
      recognizer.recognitionTask(with: request) { result, error in
        if let result, result.isFinal { once.finish(result.bestTranscription.formattedString) }
        else if let error { once.finish("error: \(error.localizedDescription)") }
      }
    }
    print("Recognizer: \(recognizer.locale.identifier)")
    print("Heard: \(text)")
    print("After the wake phrase: \(WakePhrase.after(text) ?? "(phrase not found)")")
    print("The Mac wakes: \(WakePhrase.wakes(text))")
    // The other ears hear the file as the microphone would give it, 100 ms at a time, then silence.
    if let spotter = TinySpotter(folder: TinySpotter.bundled) {
      let pcm = Data(wav[(at.upperBound + 4)...]) + Data(count: 64_000)
      let found = Found()
      let start = Date()
      for at in stride(from: 0, to: pcm.count, by: 3200) {
        spotter.push(Data(pcm.dropFirst(at).prefix(3200))) { found.set() }
      }
      spotter.wait()
      print("TinyASR: \(found.value ? "heard the phrase" : "phrase not found")")
      print(String(format: "TinyASR took %.2f s for %.1f s of audio", Date().timeIntervalSince(start), Double(pcm.count) / 32_000))
    } else {
      print("TinyASR: not built in")
    }
    return true
  }

  static func ask(_ text: String) async -> Bool {
    guard let ai = savedAI() else { return false }
    do {
      // The real state of Resolve, but nothing is run: only the first move is printed.
      let video = Video()
      let resolve = await video.world(importable: Video.files(for: text))
      let apps = Apps.installed()
      let tools = [AppTools.open(apps) { _ in }] + Controls().world().tools + resolve.tools
      print("Tools: \(tools.map(\.name).joined(separator: ", "))")
      print(resolve.state)
      let start = Date()
      let move = try await Brain.decide(goal: text, log: [], state: resolve.state + "\nAPPS:\n" + apps.keys.sorted().joined(separator: "\n"), tools: tools, ai: ai)
      print("Steps: \(move.steps.map(\.title))")
      print("Actions: \(move.actions.map { "\($0.tool) \($0.value ?? "") \($0.flag.map(String.init) ?? "")" })")
      print(String(format: "Took %.1f s", Date().timeIntervalSince(start)))
      return true
    } catch {
      print("Failed: \(error.localizedDescription)")
      return false
    }
  }

  /// `Unstuck --talk 8` calls the voice agent for that many seconds with no microphone, and prints what it says.
  static func talk(_ seconds: String) async -> Bool {
    guard let agent = TalkItThrough.Agent.saved() else { print("No voice agent is set in Settings."); return false }
    guard let key = Keychain.readVoiceKey() ?? Keychain.readKey(.sarvam) else { print("No key is saved."); return false }
    var kinds: [String: Int] = [:], bytes = 0
    do {
      let step = try await TalkItThrough.call(agent, key: key, microphone: nil, status: { _ in }, heard: { event in
        switch event {
        case .audio(let pcm): kinds["audio", default: 0] += 1; bytes += pcm.count
        case .said(let role, let words): print("\(role): \(words)")
        case .other(let type): kinds[type, default: 0] += 1
        default: kinds["\(event)", default: 0] += 1
        }
      }, for: .seconds(Int(seconds) ?? 8))
      print("Events: \(kinds)")
      print(String(format: "Coach audio: %.1f s", Double(bytes) / 32_000))
      print("Step: \(step ?? "none")")
      return bytes > 0
    } catch {
      print(error.localizedDescription)
      return false
    }
  }

  /// `Unstuck --dub clip.mp4` dubs an English clip into Hindi and saves it beside the clip. It costs ₹40 a minute.
  static func dub(_ path: String) async -> Bool {
    guard let key = Keychain.readKey(.sarvam) else { print("No Sarvam key is saved."); return false }
    let url = URL(fileURLWithPath: path)
    do {
      let data = try Data(contentsOf: url)
      let length = try await Dub.seconds(of: url)
      guard length <= Dub.longest else { print("Only clips of 60 seconds or less."); return false }
      print(String(format: "%.1f seconds, about ₹%d", length, Dub.rupees(length)))
      let start = Date()
      let video = try await Dub.video(data, name: url.lastPathComponent, from: "en-IN", into: "hi-IN", key: key,
                                      progress: { print("\($0)%") })
      let out = Dub.output(for: url, language: "hi-IN")
      try video.write(to: out, options: .withoutOverwriting)
      print("Saved \(out.path)")
      print(String(format: "Took %.0f s", Date().timeIntervalSince(start)))
      return true
    } catch {
      print("Failed: \(error.localizedDescription)")
      return false
    }
  }

  /// `Unstuck --read file.pdf` sends the file to Document AI and prints what it found. It costs ₹1 a page.
  /// One real, paid question. Prints what each call sent back, by its field names, and the answer.
  static func research(_ question: String) async -> Bool {
    guard let key = Keychain.readKey(.sarvam) else { print("No Sarvam key is saved."); return false }
    do {
      let start = Date()
      let words = try await Research.answer(question, agent: UserDefaults.standard.string(forKey: Research.agentKey), key: key,
                                            save: { UserDefaults.standard.set($0, forKey: Research.agentKey) },
                                            send: { request in
        let reply = try await Research.send(request)
        let note = (reply["status"] as? String).map { " \($0)" } ?? ""
        print("\(request.httpMethod ?? "") \(request.url?.path().split(separator: "/").last ?? ""): \(reply.keys.sorted().joined(separator: ", "))\(note)")
        if let usage = reply["usage"] { print("Usage: \(usage)") }
        return reply
      })
      print(words)
      print(String(format: "Took %.1f s", Date().timeIntervalSince(start)))
      return true
    } catch {
      print(error.localizedDescription)
      return false
    }
  }

  static func read(_ path: String) async -> Bool {
    guard let key = Keychain.readKey(.sarvam) else { print("No Sarvam key is saved."); return false }
    let url = URL(fileURLWithPath: path)
    guard let data = try? Data(contentsOf: url) else { print("No such file."); return false }
    do {
      let start = Date()
      let letter = try await Documents.letter(data, name: url.lastPathComponent, language: "en-IN", key: key)
      print("What: \(letter.what ?? "not found")")
      print("From: \(letter.sender ?? "not found")")
      print("Due: \(letter.due ?? "not found")")
      print("Amount: \(letter.amount ?? "not found")")
      print("To do: \(letter.mustDo ?? "not found")")
      print(String(format: "Took %.1f s", Date().timeIntervalSince(start)))
      return true
    } catch {
      print("Failed: \(error.localizedDescription)")
      return false
    }
  }

  /// `Unstuck --dictate speech.wav` prints what Dictate heard and what it wrote.
  static func dictate(_ path: String) async -> Bool {
    guard let key = Keychain.readKey(.sarvam) else { print("No Sarvam key is saved."); return false }
    guard let wav = try? Data(contentsOf: URL(fileURLWithPath: path)) else { print("No such file."); return false }
    do {
      let start = Date()
      let result = try await Dictate.clip(wav, key: key)
      print("Wrote: \(result.text)")
      print(String(format: "Language %@, cleaned %@, took %.1f s", result.language ?? "not told", result.cleaned ? "yes" : "no", Date().timeIntervalSince(start)))
      return true
    } catch {
      print("Failed: \(error.localizedDescription)")
      return false
    }
  }

  /// `Unstuck --prism "task | what was done | more that was done"` prints what Prism makes of it.
  static func prism(_ text: String) async -> Bool {
    guard let key = Keychain.readKey(.sarvam) else { print("No Sarvam key is saved."); return false }
    let parts = text.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    do {
      let start = Date()
      let verdict = try await Judge.verdict(task: parts.first ?? "", done: Array(parts.dropFirst()), key: key)
      print(String(format: "kind %@ %.2f, finished %.2f, took %.1f s", verdict.kind, verdict.kindChance, verdict.finished, Date().timeIntervalSince(start)))
      return true
    } catch {
      print("Failed: \(error.localizedDescription)")
      return false
    }
  }

  /// `Unstuck --look TextEdit` prints the controls the model would see. `Unstuck --try "..."` runs a sentence
  /// with open_app, look and press, answering no to every question, and only while TextEdit is the app used.
  static func look(_ name: String) async -> Bool {
    guard let url = Apps.installed()[name], await Apps.open(url) != nil else { print("No such app."); return false }
    try? await Task.sleep(for: .seconds(2))
    print("Accessibility allowed: \(AXIsProcessTrusted())")
    print("In front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "nothing")")
    let controls = Controls()
    let start = Date()
    // As a task would: ask an Electron app for its buttons, and wait for the window.
    _ = try? await controls.world().tools.first { $0.name == "look" }?.run(nil, nil)
    print(controls.listing())
    print(String(format: "Read in %.1f s", Date().timeIntervalSince(start)))
    return true
  }

  static func attempt(_ goal: String) async -> Bool {
    guard let ai = savedAI() else { return false }
    let practice = ["TextEdit", "Calculator", "Notes", "Chess"]
    let apps = Apps.installed().filter { practice.contains($0.key) }, controls = Controls()
    var agent = Agent(
      ui: Console(),
      world: {
        let inPractice = { @MainActor in practice.contains(NSWorkspace.shared.frontmostApplication?.localizedName ?? "") }
        var screen = inPractice() ? controls.world() : (tools: [], state: "")
        // Another app may come to the front before a tool runs. It is never read or pressed.
        screen.tools = screen.tools.map { tool in
          var guarded = tool
          guarded.run = { value, flag in
            guard inPractice() else { throw Sarvam.Failure("A practice app is not in front.") }
            return try await tool.run(value, flag)
          }
          return guarded
        }
        // UNSTUCK_WAV stands in for the microphone when a task takes dictation.
        var dictation: [Tool] = []
        if let path = ProcessInfo.processInfo.environment["UNSTUCK_WAV"] {
          dictation = [Dictate.tool(
            hasPlace: { inPractice() && controls.hasTypingPlace }, question: { inPractice() ? controls.questionBeforeDictating() : nil },
            listen: { try Data(contentsOf: URL(fileURLWithPath: path)) },
            clip: { let r = try await Dictate.clip($0, key: ai.key); print("Dictate wrote: \(r.text)"); return r },
            write: { try await controls.put($0) }, announce: { print("Says: \($0)") })]
        }
        // Asked about, and refused, by the console: no file is sent from here.
        let paper = Documents.tool(files: Documents.files(), read: { _ in throw Sarvam.Failure("Not sent from --try.") },
                                   ask: { _ in "no" }, remind: { _, _ in })
        let booth = Dub.tool(files: { Dub.file(for: Dub.spoken($0, in: goal)) }, dub: { _, _ in throw Sarvam.Failure("Not sent from --try.") })
        if Dub.isAll(goal) { return ([booth], "") }
        // Nothing is saved to Reminders or the calendar from here.
        let errands = [Reminders.tool(save: { print("Would remind: \($0), \($1)") }, announce: { print("Says: \($0)") }),
                       Reminders.eventTool(save: { print("Would add: \($0), \($1), \($2) min") }, announce: { print("Says: \($0)") }),
                       Places.website(said: { goal }), Places.file(),
                       Research.tool(find: { _ in throw Sarvam.Failure("Not run from --try.") })]
        return ([AppTools.open(apps, goal: goal) { _ in }, CloseApp.tool(goal: goal, only: practice), paper, booth] + errands + dictation + screen.tools, screen.state + "\nAPPS:\n" + apps.keys.joined(separator: "\n"))
      },
      decide: { goal, done, state, tools in
        print("So far: \(done.suffix(6))")
        let front = state.split(separator: "\n").first { $0.hasPrefix("APP IN FRONT") } ?? "no screen read"
        print("Screen: \(front), tools: \(tools.map(\.name).joined(separator: ", "))")
        let move = try await Brain.decide(goal: goal, log: done, state: state, tools: tools, ai: ai)
        print("Actions: \(move.actions.map { "\($0.tool) \($0.value ?? "")" })")
        return move
      })
    agent.answer = { Controls.calculatorAnswer() }
    await judged(&agent, goal, ai)
    do {
      let result = try await agent.run(goal)
      print("\(result.finished ? "Done" : "Not finished"): \(result.reply)")
      // The ring is left up long enough to be seen.
      if Agent.wantsShowing(goal) {
        try? await Task.sleep(for: .seconds(1))
        // Where the ring really is on the screen, from the window server.
        for w in CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        where w[kCGWindowOwnerPID as String] as? Int32 == ProcessInfo.processInfo.processIdentifier {
          let b = w[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
          print("Ring window: \(Int(b["X"] ?? 0)),\(Int(b["Y"] ?? 0)) \(Int(b["Width"] ?? 0))x\(Int(b["Height"] ?? 0))")
        }
        try? await Task.sleep(for: .seconds(3))
      }
      return true
    }
    catch { print("Failed: \(error.localizedDescription)"); return false }
  }

  /// Prism, as the app uses it, with its answers printed.
  private static func judged(_ agent: inout Agent, _ goal: String, _ ai: AI) async {
    guard ai.provider == .sarvam else { return }
    if let first = await Judge.ask(task: goal, done: [], key: ai.key) {
      print("Prism: \(first.kind) \(first.kindChance)")
      if first.kindChance >= 0.7 { agent.kind = first.kind }
    }
    agent.judge = { goal, done in
      let verdict = await Judge.ask(task: goal, done: done, key: ai.key)
      print("Prism: finished \(verdict.map { String($0.finished) } ?? "no answer")")
      return verdict
    }
  }

  /// Runs a whole task without the microphone, answering no to every question.
  /// For testing, so it only works while the test project is open.
  static func task(_ goal: String) async -> Bool {
    guard let ai = savedAI() else { return false }
    let video = Video()
    let first = await video.world(importable: [:])
    guard first.state.contains("project: Unstuck Test.") else { print("Open the Unstuck Test project first."); return false }
    video.announce = { print("Says: \($0)") }
    video.progress = { print("... \($0)") }
    let files = Video.files(for: goal), apps = Apps.installed()
    let console = Console()
    var agent = Agent(
      ui: console,
      world: {
        let resolve = await video.world(importable: files)
        return ([AppTools.open(apps) { _ in }] + resolve.tools, resolve.state + "\nAPPS:\n" + apps.keys.sorted().joined(separator: "\n"))
      },
      decide: { goal, done, state, tools in
        if let last = done.last { print("So far: \(last)") }
        let move = try await Brain.decide(goal: goal, log: done, state: state, tools: tools, ai: ai)
        print("Actions: \(move.actions.map { "\($0.tool) \($0.value ?? "") \($0.flag.map(String.init) ?? "")" })")
        return move
      })
    await judged(&agent, goal, ai)
    let start = Date()
    defer { video.stop() }
    do {
      let result = try await agent.run(goal)
      print("\(result.finished ? "Done" : "Not finished"): \(result.reply)")
      print(String(format: "Took %.1f s", Date().timeIntervalSince(start)))
      return true
    } catch {
      print("Failed: \(error.localizedDescription)")
      return false
    }
  }

  @MainActor private final class Console: AgentUI {
    func steps(_ steps: [Step]) { print("Steps: \(steps.map { ($0.done ? "[x] " : "[ ] ") + $0.title })") }
    func status(_ text: String) {}
    func ask(_ question: String) async throws -> String { print("Asks: \(question) -> no"); return "no" }
  }

  /// Prints the design the model makes for a sentence, after the checks. Draws nothing.
  static func design(_ words: String) async -> Bool {
    guard let ai = savedAI() else { return false }
    do {
      let made = try await Designer.design(words, ai: ai)
      let (design, problems) = made.checked(words: words)
      problems.forEach { print("Problem: \($0)") }
      print(String(data: try JSONEncoder().encode(design.withoutBadText(words: words)), encoding: .utf8)!)
      return true
    } catch {
      print("Failed: \(error.localizedDescription)")
      return false
    }
  }

  /// `Unstuck --say "text" ta-IN out.wav [speaker]` saves the text as speech, in a voice Unstuck does not reply with.
  static func say(_ text: String, language: String, to path: String, speaker: String?) async -> Bool {
    guard let key = Keychain.readKey(.sarvam) else { print("No Sarvam key is saved."); return false }
    let speaker = speaker ?? Language.otherSpeaker(language)
    do {
      let wav = try await Bulbul.sound(Bulbul.body(text, language: language, speaker: speaker, codec: "wav"), key: key)
      try wav.write(to: URL(fileURLWithPath: path))
      print("Saved \(path), \(language), \(speaker)")
      return true
    } catch {
      print("Failed: \(error.localizedDescription)")
      return false
    }
  }

  static func run(_ path: String) async -> Bool {
    guard let key = Keychain.readKey(.sarvam) else { print("No Sarvam key is saved."); return false }
    guard let wav = try? Data(contentsOf: URL(fileURLWithPath: path)), let at = wav.range(of: Data("data".utf8)) else {
      print("Give a 16 kHz mono 16-bit WAV file."); return false
    }
    let pcm = Data(wav[(at.upperBound + 4)...])
    do {
      var partials = 0, last = ""
      // UNSTUCK_STREAM tries another stream type.
      let streamType = ProcessInfo.processInfo.environment["UNSTUCK_STREAM"] ?? "fast"
      let terms = ProcessInfo.processInfo.environment["UNSTUCK_TERMS"] == "none" ? [] : Saaras.keyterms
      let session = Saaras(key: key, streamType: streamType, terms: terms) { partials += 1; last = $0 }
      for start in stride(from: 0, to: pcm.count, by: 3200) {
        session.send(pcm.subdata(in: start..<min(start + 3200, pcm.count)))
        try await Task.sleep(for: .milliseconds(100))
      }
      let asked = Date()
      let text = try await session.finish()
      print(String(format: "Final after %.1f s", Date().timeIntervalSince(asked)))
      print("Saaras heard: \(text)")
      await session.settled()
      print("Language: \(session.language ?? "not told")")
      print("Live partials: \(partials), last: \(last)")
      print("Socket: \(session.fellBack ? "failed, used the REST fallback" : "worked")")
      if ProcessInfo.processInfo.environment["UNSTUCK_REST"] != nil {
        let asked = Date()
        let rest = try await Saaras.transcribe(pcm, key: key)
        print(String(format: "REST took %.1f s", Date().timeIntervalSince(asked)))
        print("REST heard: \(rest.text) (\(rest.language ?? "not told"))")
      }
      print("Safety: yes \(Safety.isYes(text)), no \(Safety.isNo(text))")
      let language = Language.reply(to: session.language)
      print("Bulbul said in \(language): \(try await Bulbul().speak("The check is done.", in: language, key: key))")
      return true
    } catch {
      print("Failed: \(error.localizedDescription)")
      return false
    }
  }
}

/// Resumes a continuation one time only.
private final class Once: Sendable {
  private let waiting: Mutex<CheckedContinuation<String, Never>?>
  init(_ continuation: CheckedContinuation<String, Never>) { waiting = Mutex(continuation) }
  func finish(_ text: String) {
    waiting.withLock { $0?.resume(returning: text); $0 = nil }
  }
}

/// Set from the spotter's queue.
private final class Found: Sendable {
  private let flag = Mutex(false)
  var value: Bool { flag.withLock { $0 } }
  func set() { flag.withLock { $0 = true } }
}
