import AppKit

/// Opening apps, and File > New in them.
enum AppTools {
  @MainActor static func open(_ apps: [String: URL], progress: @escaping @MainActor @Sendable (String) -> Void) -> Tool {
    Tool(name: "open_app", help: "value is one app name from APPS, never empty. flag is true only when the person asks for a new file, note, document or window, else false.") { value, flag in
      guard let value, let name = Apps.match(value, in: Array(apps.keys)) else {
        throw Sarvam.Failure("There is no such app. Put one name from APPS in value.")
      }
      log.notice("opening \(name, privacy: .public), new file: \(flag == true)")
      progress("Opening \(name)")
      guard let running = await Apps.open(apps[name]!) else { throw Sarvam.Failure("I could not open \(name).") }
      // Chess keeps its board. "Play a game" is not a request to throw it away.
      // A new Figma window is its home screen, with every project name on it, and the plugin draws in the open file.
      if flag != true || name == "Chess" || name == "Figma" {
        // Resolve takes a while before it can be scripted.
        if name.contains("DaVinci") { try await Task.sleep(for: .seconds(15)) }
        // Chess brings back its board before it takes a press.
        if name == "Chess" { try await Task.sleep(for: .seconds(3)) }
        return "Opened \(name)."
      }
      // The model sometimes asks for a new file when the person only said "open".
      if name.contains("DaVinci") {
        try await Task.sleep(for: .seconds(15))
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
