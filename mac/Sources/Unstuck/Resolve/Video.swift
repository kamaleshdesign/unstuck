import AppKit

/// What Unstuck can do in DaVinci Resolve. Every change lands on a new timeline.
@MainActor
final class Video {
  struct Timeline: Decodable, Sendable { var name: String; var seconds: Double; var width: Int; var height: Int; var clips: Int; var captions: Int }
  struct Status: Decodable, Sendable { var project: String; var timeline: Timeline? }
  private struct Clip: Decodable, Sendable { var index: Int; var fps: Double; var startTimecode: String; var sourceStart: Int; var sourceEnd: Int; var words: [[String]] }
  private struct Transcript: Decodable, Sendable { var timeline: String; var clips: [Clip]; var untranscribed: Int; var otherTracks: Int }
  private struct Made: Decodable, Sendable { var timeline: String; var notReframed: Int?; var captions: Int? }
  private struct Job: Decodable, Sendable { var job: String }
  private struct Render: Decodable, Sendable { var status: String; var percent: Int; var error: String }
  private struct Nothing: Decodable, Sendable {}

  static let exports = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Movies/Unstuck Exports")
  private let bridge = Bridge()
  /// Says one sentence before a change, and shows progress.
  var announce: (String) async throws -> Void = { _ in }
  var progress: (String) -> Void = { _ in }

  func stop() { bridge.end() }

  static var running: Bool {
    NSWorkspace.shared.runningApplications.contains { $0.localizedName == "DaVinci Resolve" || $0.localizedName == "Resolve" }
  }

  /// Resolve can be scripted now, with or without a project open.
  nonisolated static func answers(_ bridge: Bridge) async -> Bool {
    do { _ = try await bridge.call("status", as: Status.self); return true }
    catch { return (error as? Sarvam.Failure)?.errorDescription == "No project is open in Resolve." }
  }

  /// The tools that can work now, and what the model should know.
  func world(importable: [String: URL]) async -> (tools: [Tool], state: String) {
    guard Video.running else { return ([], "DaVinci Resolve is not running.") }
    let status: Status
    do { status = try await bridge.call("status", as: Status.self) } catch {
      return ([], "DaVinci Resolve is open but cannot be reached. The person must set Preferences, System, General, External scripting using, to Local, and open a project.")
    }
    var tools: [Tool] = []
    var state = "DaVinci Resolve is open and ready, project: \(status.project)."
    if !importable.isEmpty {
      tools.append(Tool(name: "import_video", help: "value is one file name from VIDEO FILES. Imports it and puts it on a new timeline.") { [unowned self] value, _ in
        guard let value, let url = importable[value] else { throw Sarvam.Failure("That file is not in the list.") }
        progress("Importing \(value)")
        let made = try await bridge.call("import", ["path": url.path, "name": url.deletingPathExtension().lastPathComponent], as: Made.self)
        return "Imported onto the timeline \(made.timeline)."
      })
      state += "\nVIDEO FILES, newest first:\n" + importable.sorted { Video.date($0.value) > Video.date($1.value) }.map(\.key).joined(separator: "\n")
    }
    guard let t = status.timeline, t.clips > 0 else { return (tools, state + "\nNo timeline with a clip is open.") }
    state += "\nOpen timeline: \(t.name), \(Cut.clock(t.seconds)) long, \(t.width)x\(t.height) (\(t.height > t.width ? "vertical" : "horizontal")), \(t.captions > 0 ? "has captions" : "no captions")."

    tools.append(Tool(name: "cut_silences", help: "cuts the pauses out of the open timeline. flag true also removes um and uh.") { [unowned self] _, flag in
      try await cutSilences(fillers: flag ?? false)
    })
    if t.height <= t.width {
      tools.append(Tool(name: "make_vertical", help: "makes a 1080 by 1920 version of the open timeline.") { [unowned self] _, _ in
        progress("Making it vertical")
        let made = try await bridge.call("vertical", as: Made.self)
        let missed = made.notReframed ?? 0
        return "New vertical timeline \(made.timeline)." + (missed > 0 ? " Smart reframe failed on \(missed) clips." : "")
      })
    }
    if t.captions == 0 {
      tools.append(Tool(name: "add_captions", help: "adds captions to the open timeline.") { [unowned self] _, _ in
        progress("Adding captions")
        let made = try await bridge.call("captions", as: Made.self)
        return "New timeline \(made.timeline) with \(made.captions ?? 0) captions."
      })
    }
    tools.append(Tool(
      name: "export", help: "saves the open timeline as an MP4. value is a short file name, or null. Only when the person asks to export or save.",
      confirm: { value in "Export “\(Video.file(value ?? t.name).lastPathComponent)” to Movies, Unstuck Exports?" },
      run: { [unowned self] value, _ in try await export(to: Video.file(value ?? t.name)) }))
    return (tools, state)
  }

  private func cutSilences(fillers: Bool) async throws -> String {
    progress("Listening to the clip")
    let heard = try await bridge.call("words", as: Transcript.self)
    var keep: [[String: any Sendable]] = []
    var before = 0.0, after = 0.0, pauses = 0
    for clip in heard.clips {
      let words = Cut.words(clip.words, startTimecode: clip.startTimecode, fps: clip.fps)
      let parts = Cut.keep(words, from: clip.sourceStart, to: clip.sourceEnd, fps: clip.fps, fillers: fillers)
      let rate = Cut.exact(clip.fps)
      before += Double(clip.sourceEnd - clip.sourceStart) / rate
      after += parts.reduce(0) { $0 + Double($1.end - $1.start) / rate }
      // Every break between kept parts, and anything trimmed from either end, is a cut.
      pauses += max(parts.count - 1, 0)
      if let first = parts.first, Double(first.start - clip.sourceStart) / rate >= 0.3 { pauses += 1 }
      if let last = parts.last, Double(clip.sourceEnd - last.end) / rate >= 0.3 { pauses += 1 }
      keep += parts.map { ["index": clip.index, "start": $0.start, "end": $0.end] }
    }
    if heard.untranscribed == heard.clips.count { throw Sarvam.Failure("Resolve could not transcribe this clip, so I did not cut it.") }
    if pauses == 0 { return "There are no pauses worth cutting." }
    var summary = "I found \(pauses) \(pauses == 1 ? "pause" : "pauses"). This takes it from \(Cut.clock(before)) to \(Cut.clock(after))."
    if heard.otherTracks > 0 { summary += " Clips on the other tracks, such as music, are left out." }
    try await announce(summary)
    progress("Cutting")
    let made = try await bridge.call("build", ["timeline": heard.timeline, "keep": keep], as: Made.self)
    return "\(summary) New timeline \(made.timeline)."
  }

  private func export(to file: URL) async throws -> String {
    try FileManager.default.createDirectory(at: Video.exports, withIntermediateDirectories: true)
    let job = try await bridge.call("export", ["folder": Video.exports.path, "name": file.deletingPathExtension().lastPathComponent], as: Job.self)
    do {
      while true {
        try await Task.sleep(for: .seconds(1))
        let now = try await bridge.call("render_status", ["job": job.job], as: Render.self)
        if now.status == "Complete" { return "Saved \(file.lastPathComponent) in Movies, Unstuck Exports." }
        if now.status == "Failed" || now.status == "Cancelled" { throw Sarvam.Failure("The export failed. \(now.error)") }
        progress("Exporting, \(now.percent) percent")
      }
    } catch is CancellationError {
      // Stop means stop: the render does not carry on by itself.
      _ = try? await Task.detached { [bridge] in try await bridge.call("stop_render", as: Nothing.self) }.value
      throw CancellationError()
    }
  }

  /// A file that does not exist yet: exporting never overwrites.
  static func file(_ name: String, in folder: URL = exports) -> URL {
    let kept = name.map { "/\\:".contains($0) || $0.isNewline ? "-" : $0 }
    var base = String(String(kept).prefix(80)).trimmingCharacters(in: CharacterSet(charactersIn: ". ").union(.whitespaces))
    if base.lowercased().hasSuffix(".mp4") { base = String(base.dropLast(4)) }
    if base.isEmpty { base = "Unstuck export" }
    var url = folder.appendingPathComponent("\(base).mp4"), n = 2
    while FileManager.default.fileExists(atPath: url.path) { url = folder.appendingPathComponent("\(base) \(n).mp4"); n += 1 }
    return url
  }

  private static func date(_ url: URL) -> Date {
    (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
  }

  /// Video files in the usual places, looked for only when the task mentions bringing one in.
  static func files(for goal: String) -> [String: URL] {
    guard goal.range(of: #"\b(import|bring|open|load|add)\b.*\b(clip|video|file|footage|recording)\b"#, options: [.regularExpression, .caseInsensitive]) != nil else { return [:] }
    var found: [String: URL] = [:]
    for folder in ["Movies", "Movies/Unstuck Test", "Downloads", "Desktop"] {
      let url = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(folder)
      let items = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles)) ?? []
      for item in items where ["mp4", "mov", "m4v", "mxf", "mkv"].contains(item.pathExtension.lowercased()) {
        found[item.lastPathComponent] = item
      }
    }
    return Dictionary(uniqueKeysWithValues: found.sorted { date($0.value) > date($1.value) }.prefix(30).map { ($0.key, $0.value) })
  }
}
