import AppKit

/// A ring around one control, so the person can find it and press it themselves.
@MainActor
enum Pointer {
  private static var ring: NSPanel?
  private static var hide: Task<Void, Never>?

  /// Where the ring goes, in window coordinates, for a control given in Accessibility coordinates.
  nonisolated static func frame(of control: CGRect, screenHeight: CGFloat) -> CGRect {
    let around = control.insetBy(dx: -8, dy: -8)
    return CGRect(x: around.minX, y: screenHeight - around.maxY, width: around.width, height: around.height)
  }

  /// Clicks go through it, and it leaves by itself.
  static func show(_ control: CGRect, for time: Duration = .seconds(8)) {
    guard let first = NSScreen.screens.first else { return }
    close()
    let panel = NSPanel(contentRect: frame(of: control, screenHeight: first.frame.height),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.ignoresMouseEvents = true
    panel.level = .screenSaver
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.isReleasedWhenClosed = false
    let view = NSView()
    view.wantsLayer = true
    view.layer?.borderWidth = 4
    view.layer?.cornerRadius = 10
    view.layer?.borderColor = NSColor(red: 0x2A / 255, green: 0x2C / 255, blue: 0xA3 / 255, alpha: 1).cgColor
    panel.contentView = view
    panel.orderFrontRegardless()
    ring = panel
    hide = Task {
      do { try await Task.sleep(for: time) } catch { return }
      close()
    }
  }

  static func close() {
    hide?.cancel()
    ring?.close()
    ring = nil
  }
}
