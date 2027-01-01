import AppKit

/// Closes an app the ordinary way, as Quit does. An app with unsaved work asks for itself and stays open.
enum CloseApp {
  /// Never closed: the desktop, Unstuck, System Settings, and Claude, which may be at work.
  private static let kept = ["finder", "unstuck", "claude", "system settings", "system preferences"]

  /// The running apps meant by `value`: one app, or every one of them for "all".
  static func targets(_ value: String, running: [String]) -> [String] {
    let open = running.filter { Apps.allowed($0) && !kept.contains($0.lowercased()) }
    if value.lowercased() == "all" { return open.sorted() }
    return Apps.match(value, in: open).map { [$0] } ?? []
  }

  /// Nil when the person asked to close this very app. Closing several is always asked about.
  static func question(_ names: [String], value: String, goal: String) -> String? {
    let words = goal.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    let asked = words.contains { ["close", "quit", "exit"].contains($0) }
    let named = names.count == 1 && (words.joined().contains(names[0].lowercased().filter { !$0.isWhitespace })
      || words.contains { $0.count > 3 && names[0].lowercased().split(separator: " ").map(String.init).contains($0) })
    if asked && named && value.lowercased() != "all" { return nil }
    return "Close \(names.formatted(.list(type: .and).locale(Locale(identifier: "en_GB"))))?"
  }

  @MainActor private static func apps() -> [String: NSRunningApplication] {
    var found: [String: NSRunningApplication] = [:]
    for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app != .current {
      if let name = app.localizedName { found[name] = app }
    }
    return found
  }

  /// `only` limits what can be closed, for the practice command.
  @MainActor static func tool(goal: String, only: [String]? = nil) -> Tool {
    @MainActor func meant(_ value: String?) -> [String] {
      targets(value ?? "", running: apps().keys.filter { only?.contains($0) ?? true })
    }
    return Tool(name: "close_app", help: "Close (quit) an app. value is the app name, or all when the person asks to close every app.",
                confirm: { value in
                  let names = meant(value)
                  return names.isEmpty ? nil : question(names, value: value ?? "", goal: goal)
                }) { value, _ in
      let names = meant(value), running = apps()
      guard !names.isEmpty else { throw Sarvam.Failure("\(value ?? "That app") is not open, or I do not close it.") }
      let closing = names.compactMap { name in running[name].map { (name, $0) } }
      for (_, app) in closing { app.terminate() }
      for _ in 0..<20 where closing.contains(where: { !$0.1.isTerminated }) { try await Task.sleep(for: .milliseconds(200)) }
      let stayed = closing.filter { !$0.1.isTerminated }.map(\.0)
      guard stayed.isEmpty else { throw Sarvam.Failure("\(stayed.joined(separator: ", ")) did not close. It may be asking you to save.") }
      return "Closed \(names.joined(separator: ", "))."
    }
  }
}
