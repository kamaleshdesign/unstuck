import AppKit
import ApplicationServices

/// Presses File > New in an app that is already open. It presses nothing else.
@MainActor
enum Menus {
  /// Needs Accessibility. When it is missing, macOS shows its own prompt, which only the person can answer.
  static func allowed() -> Bool {
    AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
  }

  /// Resolve is only driven through its scripting API: its New can close the open project.
  nonisolated static func canMakeNew(in app: String) -> Bool { !app.lowercased().contains("davinci") }

  struct Item: Equatable {
    var title: String
    var key = ""
    var modifiers = 0 // 0 means Command alone.
    var enabled = true
    var hasSubmenu = false
  }

  /// The item for Command-N if it is a "New" item, else the first plain "New" item.
  nonisolated static func pick(_ items: [Item]) -> Int? {
    let usable = items.indices.filter { items[$0].title.hasPrefix("New") && items[$0].enabled && !items[$0].hasSubmenu }
    return usable.first { items[$0].key == "N" && items[$0].modifiers == 0 } ?? usable.first
  }

  /// Waits for the app to be ready, up to 8 seconds. Returns the name of what was pressed.
  static func makeNew(in running: NSRunningApplication) async throws -> String? {
    let app = AXUIElementCreateApplication(running.processIdentifier)
    AXUIElementSetMessagingTimeout(app, 1)
    let mouse = NSEvent.mouseLocation
    for _ in 0..<40 {
      try await Task.sleep(for: .milliseconds(200))
      // The person has taken over.
      let now = NSEvent.mouseLocation
      if hypot(now.x - mouse.x, now.y - mouse.y) > 40 { return nil }
      guard running.isActive else { running.activate(); continue }
      let elements = fileMenu(app)
      let items = elements.map(read)
      if let i = pick(items), AXUIElementPerformAction(elements[i], kAXPressAction as CFString) == .success {
        return items[i].title
      }
    }
    return nil
  }

  private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var out: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &out) == .success ? out : nil
  }

  private static func children(_ element: AXUIElement) -> [AXUIElement] {
    value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
  }

  private static func fileMenu(_ app: AXUIElement) -> [AXUIElement] {
    guard let bar = value(app, kAXMenuBarAttribute), CFGetTypeID(bar) == AXUIElementGetTypeID(),
          let file = children(bar as! AXUIElement).first(where: { value($0, kAXTitleAttribute) as? String == "File" }),
          let menu = children(file).first else { return [] }
    return children(menu)
  }

  private static func read(_ element: AXUIElement) -> Item {
    Item(title: value(element, kAXTitleAttribute) as? String ?? "",
         key: value(element, kAXMenuItemCmdCharAttribute) as? String ?? "",
         modifiers: value(element, kAXMenuItemCmdModifiersAttribute) as? Int ?? 0,
         enabled: value(element, kAXEnabledAttribute) as? Bool ?? false,
         hasSubmenu: !children(element).isEmpty)
  }
}
