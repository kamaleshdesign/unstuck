import AppKit

/// The apps on this Mac that Unstuck may open.
enum Apps {
  /// Never offered to the model: password managers, the Keychain and payment apps.
  static let blocked = ["password", "keychain", "1password", "bitwarden", "lastpass", "dashlane", "keepass", "wallet", "bank", "paypal", "paytm", "phonepe"]

  static func allowed(_ name: String) -> Bool {
    let n = name.lowercased()
    return !blocked.contains { n.contains($0) }
  }

  /// Name to location.
  static func installed() -> [String: URL] {
    let folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                   NSHomeDirectory() + "/Applications"].map { URL(fileURLWithPath: $0) }
    var found: [String: URL] = [:]
    func scan(_ folder: URL, deeper: Bool) {
      let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
      for url in items {
        if url.pathExtension == "app" {
          let name = url.deletingPathExtension().lastPathComponent
          if allowed(name) && name != "Unstuck" { found[name] = url }
        } else if deeper && url.hasDirectoryPath {
          scan(url, deeper: false) // For folders such as "DaVinci Resolve".
        }
      }
    }
    for folder in folders { scan(folder, deeper: true) }
    found["Finder"] = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
    return found
  }

  @MainActor static func open(_ url: URL) async -> NSRunningApplication? {
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
    return try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
  }
}
