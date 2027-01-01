import AppKit
import SwiftUI

@main
@MainActor
final class Unstuck: NSObject, NSApplicationDelegate, NSWindowDelegate {
  private let model = Model()
  private var bar: FloatingBar!
  private var statusItem: NSStatusItem!
  private var settings: NSWindow?

  static func main() {
    let arguments = CommandLine.arguments
    for (flag, check) in [("--check", Check.run), ("--ask", Check.ask), ("--task", Check.task), ("--design", Check.design), ("--wake", Check.wake), ("--mac-voice", Check.macVoice), ("--look", Check.look), ("--try", Check.attempt), ("--prism", Check.prism), ("--dictate", Check.dictate), ("--read", Check.read), ("--dub", Check.dub), ("--talk", Check.talk), ("--research", Check.research), ("--score", Score.run)] {
      if let at = arguments.firstIndex(of: flag), at + 1 < arguments.count {
        let value = arguments[at + 1]
        Task { exit(await check(value) ? 0 : 1) }
        RunLoop.main.run()
      }
    }
    if let at = arguments.firstIndex(of: "--say"), at + 3 < arguments.count {
      let (text, language, path) = (arguments[at + 1], arguments[at + 2], arguments[at + 3])
      let speaker = at + 4 < arguments.count ? arguments[at + 4] : nil
      Task { exit(await Check.say(text, language: language, to: path, speaker: speaker) ? 0 : 1) }
      RunLoop.main.run()
    }
    let app = NSApplication.shared
    let delegate = Unstuck()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    if let fonts = Bundle.main.resourceURL?.appendingPathComponent("Fonts") { Theme.registerFonts(in: fonts) }
    bar = FloatingBar(model: model)
    model.showBar = { [unowned self] in bar.show(typing: $0) }
    model.hideBar = { [unowned self] in bar.hide() }
    model.showSettings = { [unowned self] in openSettings(firstRun: false) }
    model.startHotkeys()
    model.startFigma()
    makeStatusItem()
    makeMainMenu()
    let welcomed = UserDefaults.standard.bool(forKey: "welcomed")
    UserDefaults.standard.set(true, forKey: "welcomed")
    Task {
      await model.loadKey()
      if model.key == nil || !welcomed { openSettings(firstRun: true) }
      await model.startHandsFree()
    }
  }

  /// Opening Unstuck again from Finder or Spotlight shows Settings.
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    openSettings(firstRun: false)
    return false
  }

  private func makeStatusItem() {
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let image = NSImage(systemSymbolName: "scribble", accessibilityDescription: "Unstuck")
    image?.isTemplate = true
    statusItem.button?.image = image
    let menu = NSMenu()
    menu.addItem(item("Talk", #selector(talk)))
    menu.addItem(item("Type a task", #selector(type)))
    menu.addItem(item("Stop", #selector(stop)))
    let listen = item("Listen for \"Hey Unstuck\"", #selector(toggleHandsFree))
    listen.state = model.handsFree ? .on : .off
    menu.addItem(listen)
    menu.addItem(.separator())
    menu.addItem(item("Settings", #selector(openSettingsFromMenu), ","))
    menu.addItem(.separator())
    menu.addItem(item("Quit Unstuck", #selector(quit), "q"))
    statusItem.menu = menu
  }

  private func item(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
    item.target = self
    return item
  }

  /// Unstuck shows no menu bar of its own, but Command-V and friends only work if these exist.
  private func makeMainMenu() {
    let main = NSMenu()
    let edit = NSMenu(title: "Edit")
    for (title, action, key) in [
      ("Undo", Selector(("undo:")), "z"), ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
      ("Paste", #selector(NSText.paste(_:)), "v"), ("Select all", #selector(NSText.selectAll(_:)), "a"),
      ("Close", #selector(NSWindow.performClose(_:)), "w"),
    ] {
      edit.addItem(NSMenuItem(title: title, action: action, keyEquivalent: key))
    }
    let holder = NSMenuItem()
    holder.submenu = edit
    main.addItem(holder)
    NSApp.mainMenu = main
  }

  private func openSettings(firstRun: Bool) {
    if settings == nil {
      let host = NSHostingController(rootView: SettingsView(model: model, firstRun: firstRun))
      host.sizingOptions = .preferredContentSize
      let window = NSWindow(contentViewController: host)
      window.title = "Unstuck"
      window.styleMask = [.titled, .closable]
      window.appearance = NSAppearance(named: .aqua)
      window.isReleasedWhenClosed = false
      window.delegate = self
      window.center()
      settings = window
    }
    NSApp.activate()
    settings?.makeKeyAndOrderFront(nil)
  }

  func windowWillClose(_ notification: Notification) {
    settings = nil
    // Closing while new keys were being recorded must not leave the talk keys off.
    model.pauseShortcut(false)
  }

  @objc private func toggleHandsFree(_ sender: NSMenuItem) {
    model.setHandsFree(!model.handsFree)
    sender.state = model.handsFree ? .on : .off
  }
  @objc private func talk() { model.micButton() }
  @objc private func type() { model.beginTyping() }
  @objc private func stop() { model.stopAll() }
  @objc private func openSettingsFromMenu() { openSettings(firstRun: false) }
  @objc private func quit() { NSApp.terminate(nil) }
}
