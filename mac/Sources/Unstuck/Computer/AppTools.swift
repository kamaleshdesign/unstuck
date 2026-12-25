import AppKit

/// Opening apps, and File > New in them.
enum AppTools {
  @MainActor static func open(_ apps: [String: URL], progress: @escaping @MainActor @Sendable (String) -> Void) -> Tool {
    Tool(name: "open_app", help: "value is one app name, spelled exactly as in APPS. flag true also makes one new, empty file or window in it.") { value, flag in
      guard let value, let name = apps.keys.first(where: { $0.lowercased() == value.lowercased() }) else {
        throw Sarvam.Failure("There is no such app.")
      }
      progress("Opening \(name)")
      guard let running = await Apps.open(apps[name]!) else { throw Sarvam.Failure("I could not open \(name).") }
      if flag != true {
        // Resolve takes a while before it can be scripted.
        if name.contains("DaVinci") { try await Task.sleep(for: .seconds(15)) }
        return "Opened \(name)."
      }
      guard Menus.canMakeNew(in: name) else { throw Sarvam.Failure("I opened \(name) but cannot make a new file in it yet.") }
      guard Menus.allowed() else { throw Sarvam.Failure("Turn on Unstuck under Accessibility in Privacy and Security, then ask again.") }
      progress("Making a new file in \(name)")
      guard let pressed = try await Menus.makeNew(in: running) else { throw Sarvam.Failure("I opened \(name) but could not make a new file.") }
      return "Opened \(name) and chose \(pressed)."
    }
  }
}
