import AppKit

/// Opening apps, and File > New in them.
enum AppTools {
  /// Resolve takes a while after opening before it can be scripted. One that is running already answers at once.
  @MainActor private static func scriptable() async throws {
    let bridge = Bridge()
    defer { bridge.end() }
    try await until({ await Video.answers(bridge) }, wait: { try await Task.sleep(for: $0) })
  }

  /// Asks every second, for up to 40 seconds.
  @MainActor static func until(_ ready: () async -> Bool, wait: (Duration) async throws -> Void) async throws {
    for _ in 0..<40 {
      if await ready() { return }
      try Task.checkCancellation()
      try await wait(.seconds(1))
    }
    _ = await ready()
  }

  /// TextEdit opens on its file picker, where nothing can be typed. A task that writes gets a new document.
  nonisolated static func wantsNewDocument(_ app: String, goal: String) -> Bool {
    app == "TextEdit" && goal.range(of: #"\b(write|type|draft|compose|jot|note down|take (this|that) down)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
  }

  @MainActor static func open(_ apps: [String: URL], goal: String = "", progress: @escaping @MainActor @Sendable (String) -> Void) -> Tool {
    Tool(name: "open_app", help: "value is one app name from APPS, never empty. flag is true only when the person asks for a new file, note, document or window, else false.") { value, flag in
      guard let value, let name = Apps.match(value, in: Array(apps.keys)) else {
        throw Sarvam.Failure("There is no such app. Put one name from APPS in value.")
      }
      log.notice("opening \(name, privacy: .public), new file: \(flag == true)")
      progress("Opening \(name)")
      guard let running = await Apps.open(apps[name]!) else { throw Sarvam.Failure("I could not open \(name).") }
      // Chess keeps its board. "Play a game" is not a request to throw it away.
      // A new Figma window is its home screen, with every project name on it, and the plugin draws in the open file.
      if (flag != true && !wantsNewDocument(name, goal: goal)) || name == "Chess" || name == "Figma" {
        if name.contains("DaVinci") { try await scriptable() }
        // Chess brings back its board before it takes a press.
        if name == "Chess" { try await Task.sleep(for: .seconds(3)) }
        return "Opened \(name)."
      }
      // The model sometimes asks for a new file when the person only said "open".
      if name.contains("DaVinci") {
        try await scriptable()
        return "Opened \(name). Unstuck does not make new files in it."
      }
      guard Menus.canMakeNew(in: name) else { throw Sarvam.Failure("I opened \(name) but cannot make a new file in it yet.") }
      guard Menus.allowed() else { throw Sarvam.Failure("Turn on Unstuck under Accessibility in Privacy and Security, then ask again.") }
      progress("Making a new file in \(name)")
      guard let pressed = try await Menus.makeNew(in: running) else { throw Sarvam.Failure("I opened \(name) but could not make a new file.") }
      return "Opened \(name) and chose \(pressed). The new one is in front and ready, so do not make another."
    }
  }
}
