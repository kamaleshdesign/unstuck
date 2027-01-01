import AppKit
import Carbon.HIToolbox
import ApplicationServices

/// Reads the menus, buttons and text fields of the app in front. It presses one by its number, types into the
/// field that was pressed, and scrolls. It never keeps what a field holds, only how much is there, never touches a password field,
/// never presses Return, and never reads the pages inside a browser.
@MainActor
final class Controls {
  struct Control {
    var label: String
    /// Inside a dialog or a sheet, where "OK" can mean anything.
    var inDialog = false
    /// A place to type: pressing it puts the cursor there.
    var isField = false
    var element: AXUIElement?
  }

  var progress: (String) -> Void = { _ in }
  private var looked = false
  private var pressed = false
  /// Set after typing or scrolling, or when a press opened another window: the numbers belong to the screen as it was.
  private var stale = false
  private var app: (name: String, pid: pid_t)?
  private var list: [Control] = []
  /// Fields that were empty, or that the person said yes to, and now hold our words.
  private var mine: [AXUIElement] = []
  private var window: AXUIElement?
  private var electron = false

  /// Apps that are never read or pressed.
  nonisolated static func canControl(_ name: String) -> Bool {
    let n = name.lowercased()
    let never = [
      "system settings", "system preferences", "installer", "securityagent", "usernotificationcenter",
      "coreservicesuiagent", "loginwindow", "terminal", "iterm", "script editor", "shortcuts", "unstuck",
      // Its buttons allow what an agent may do. Only the person presses those.
      "claude",
      // Resolve is only driven through its scripting API: a stray click can close the open project.
      "davinci",
    ]
    return Apps.allowed(n) && !never.contains { n.contains($0) }
  }

  private nonisolated static let risky: Set<String> = [
    "send", "post", "publish", "share", "buy", "purchase", "pay", "order", "checkout", "subscribe",
    "delete", "remove", "erase", "trash", "empty", "discard", "clear", "reset", "format",
    "save", "overwrite", "replace", "revert", "export", "upload", "move", "merge",
    "quit", "close", "restart", "shut", "log", "sign", "install", "uninstall", "submit", "reply", "forward",
    "run", "debug",
    "ok", "yes", "continue", "allow", "accept", "agree", "confirm",
  ]

  /// Apps such as Slack or VS Code draw everything as a web page inside their own window. They are
  /// not browsers, so that page is the app itself.
  nonisolated static func isElectron(_ bundle: URL?) -> Bool {
    bundle.map { FileManager.default.fileExists(atPath: $0.appendingPathComponent("Contents/Frameworks/Electron Framework.framework").path) } ?? false
  }

  /// Judged on the words of the control itself, not the menus that hold it.
  nonisolated static func needsYes(_ label: String, inDialog: Bool) -> Bool {
    if inDialog { return true }
    let own = label.components(separatedBy: " > ").last ?? label
    return own.lowercased().split { !$0.isLetter }.contains { risky.contains(String($0)) }
  }

  /// The one control with exactly that name, or the number written as "#3". A bare number is a name,
  /// so "7" on a calculator is the 7 key and not the seventh control.
  nonisolated static func index(_ value: String?, in labels: [String]) -> Int? {
    guard let value else { return nil }
    let same = labels.indices.filter { labels[$0].lowercased() == value.lowercased() }
    if same.count == 1 { return same[0] }
    // A chess piece is listed as "white pawn, e2". Its square alone names it.
    if value.wholeMatch(of: /[a-h][1-8]/) != nil {
      let onIt = labels.indices.filter { labels[$0].hasSuffix(", \(value)") }
      if onIt.count == 1 { return onIt[0] }
    }
    guard value.hasPrefix("#"), let number = Int(value.dropFirst()), labels.indices.contains(number - 1) else { return nil }
    return number - 1
  }

  /// The names as the model sees them. Only a name used twice carries its number.
  nonisolated static func named(_ labels: [String]) -> [String] {
    let times = Dictionary(labels.map { ($0.lowercased(), 1) }, uniquingKeysWith: +)
    return labels.enumerated().map { times[$0.element.lowercased()]! > 1 ? "\($0.element) (use #\($0.offset + 1))" : $0.element }
  }

  /// The tools and the state for this turn. Nothing is read until the model has asked to look.
  /// The display's result: the last line that is a number and nothing else.
  nonisolated static func shownNumber(_ lines: [String]) -> String? {
    guard let last = lines.last?.filter({ !"\u{200E}\u{200F} ".contains($0) }) else { return nil }
    return last.range(of: #"^[-−]?\d[\d,]*(\.\d+)?(e-?\d+)?$"#, options: .regularExpression) != nil ? last : nil
  }

  /// What Calculator shows. Static text is read in no other app.
  static func calculatorAnswer() -> String? {
    guard AXIsProcessTrusted(), let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier == "com.apple.calculator" else { return nil }
    let root = AXUIElementCreateApplication(front.processIdentifier)
    AXUIElementSetMessagingTimeout(root, 1)
    func value(_ node: AXUIElement, _ name: String) -> CFTypeRef? {
      var out: CFTypeRef?
      AXUIElementCopyAttributeValue(node, name as CFString, &out)
      return out
    }
    var lines: [String] = []
    func walk(_ node: AXUIElement, depth: Int) {
      if value(node, kAXRoleAttribute) as? String == kAXStaticTextRole, let line = value(node, kAXValueAttribute) as? String { lines.append(line) }
      guard depth < 12 else { return }
      for child in value(node, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(child, depth: depth + 1) }
    }
    if let window = value(root, kAXFocusedWindowAttribute) { walk(window as! AXUIElement, depth: 0) }
    return shownNumber(lines)
  }

  func world() -> (tools: [Tool], state: String) {
    // Offering look for an app that is never pressed, such as Resolve, only led the model into a loop
    // that dropped the rest of the task.
    if let front = NSWorkspace.shared.frontmostApplication?.bundleURL?.deletingPathExtension().lastPathComponent,
       !Controls.canControl(front) { return ([], "") }
    var tools = [Tool(name: "look", help: "reads the menus and buttons of the app in front, so that press and type can be used. Use it first whenever the task is to press, type or write something inside an app, or to show where something is.") { [unowned self] _, _ in
      try await look()
    }]
    guard looked else { return (tools, "") }
    read()
    guard let app, !list.isEmpty else { return (tools, "") }
    // From here on the list is read afresh every turn. Left on offer, look was asked for again and again.
    tools = []
    tools.append(Tool(
      name: "press",
      help: "value is one name from CONTROLS, copied exactly, such as Multiply or 7. Presses it. Buttons of one window, such as calculator keys, may all go in actions at once, in order. To play chess you are white and the game on the screen is ready. One move is two actions: press the square your piece is on, then the square it goes to, such as e2 and then e4, or g1 and then f3. Start a new game only when the person asks for a new one. Never guess. If the control is not listed, answer with done and say so.",
      confirm: { [unowned self] value in
        guard !stale, let i = Controls.index(value, in: list.map(\.label)), Controls.needsYes(list[i].label, inDialog: list[i].inDialog) else { return nil }
        return "Press “\(list[i].label)” in \(app.name)?"
      },
      run: { [unowned self] value, _ in try await press(value) }))
    tools.append(Tool(
      name: "point",
      help: "value is one name from CONTROLS, copied exactly. Circles it on the screen and tells the person to press it. It presses nothing. Give only the first control they need.",
      run: { [unowned self] value, _ in try point(value) }))
    tools.append(Tool(
      name: "type", help: "value is the words to type where the cursor is: the person's own words, or what they asked you to write, such as a poem, or an answer worked out earlier. This is the only way to put words in: never use Copy or Paste. A new document already has the cursor in it. To choose another place, press a text field first. It does not press Return or send anything. Give the whole text in one go.",
      confirm: { [unowned self] _ in questionBeforeTyping(in: app.name) },
      run: { [unowned self] value, _ in try await write(value) }))
    tools.append(Tool(name: "scroll", help: "value is up or down. Scrolls the window in front.") { [unowned self] value, _ in
      try await scroll(value)
    })
    let names = zip(Controls.named(list.map(\.label)), list).map { $0 + ($1.inDialog ? " (in a dialog)" : "") }
    return (tools, "APP IN FRONT: \(app.name)\nCONTROLS:\n" + names.joined(separator: "\n"))
  }

  /// An Electron app gives out its buttons only when asked to, and takes a moment. True when it was asked.
  @discardableResult
  func askForButtons() -> Bool {
    guard let front = NSWorkspace.shared.frontmostApplication, Controls.isElectron(front.bundleURL),
          Controls.canControl(front.bundleURL?.deletingPathExtension().lastPathComponent ?? ""), AXIsProcessTrusted() else { return false }
    return AXUIElementSetAttributeValue(AXUIElementCreateApplication(front.processIdentifier), "AXManualAccessibility" as CFString, kCFBooleanTrue) == .success
  }

  private func look() async throws -> String {
    guard Menus.allowed() else { throw Sarvam.Failure("Turn on Unstuck under Accessibility in Privacy and Security, then ask again.") }
    looked = true
    progress("Looking at the app")
    if askForButtons() { try await Task.sleep(for: .milliseconds(500)) }
    read()
    // An app that has only just opened may not have its window yet.
    // An Electron window shows its frame first and fills in its buttons a little later.
    for _ in 0..<10 where list.filter({ !$0.label.contains(" > ") }).count < (electron ? 3 : 1) {
      try await Task.sleep(for: .milliseconds(300))
      read()
    }
    guard let app else { throw Sarvam.Failure("I do not press things in the app that is in front.") }
    guard !list.isEmpty else { throw Sarvam.Failure("I could not find any menus or buttons in \(app.name).") }
    return "Read \(list.count) controls of \(app.name)."
  }

  /// Calculator keeps the last number, which would become part of the next sum.
  nonisolated static func startsANewSum(app: String, label: String, pressed: Bool) -> Bool {
    app == "Calculator" && !pressed && label.count == 1 && label.first?.isNumber == true
  }

  private func press(_ value: String?) async throws -> String {
    guard !stale else { throw Sarvam.Failure("The screen has changed. Choose again from the new list.") }
    guard let app, let i = Controls.index(value, in: list.map(\.label)), let element = list[i].element else {
      throw Sarvam.Failure("There is no such control.")
    }
    // The person may have switched apps while being asked.
    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.pid else {
      throw Sarvam.Failure("\(app.name) is no longer in front.")
    }
    // Only what was listed, and asked about, is pressed: never something that has since taken its place.
    guard list[i].isField || Controls.sameName(label(of: element), list[i].label) else {
      stale = true
      throw Sarvam.Failure("The screen has changed. Choose again from the new list.")
    }
    if Controls.startsANewSum(app: app.name, label: list[i].label, pressed: pressed) {
      // Escape, twice: the entry, then the whole sum.
      for down in [true, false, true, false] {
        CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: down)?.postToPid(app.pid)
      }
      try await Task.sleep(for: .milliseconds(200))
    }
    pressed = true
    progress("Pressing \(list[i].label)")
    let done = list[i].isField
      ? AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
      : AXUIElementPerformAction(element, kAXPressAction as CFString)
    guard done == .success else {
      throw Sarvam.Failure("I could not press \(list[i].label).")
    }
    try await Task.sleep(for: .milliseconds(700))
    // The end of a chess move. The computer then thinks and slides its piece for about three seconds,
    // and a press made during that is lost.
    if app.name == "Chess", list[i].label.wholeMatch(of: /[a-h][1-8]/) != nil {
      try await Task.sleep(for: .seconds(4))
      // Still empty means nothing moved, so never call it done.
      if label(of: element) == list[i].label {
        stale = true
        throw Sarvam.Failure("The piece did not move. Press its square, then \(list[i].label), again.")
      }
    }
    // A menu or a new window or sheet leaves the old numbers meaning nothing.
    let now = self.element(AXUIElementCreateApplication(app.pid), kAXFocusedWindowAttribute)
    if list[i].label.contains(" > ") || now.map({ n in window.map { !CFEqual(n, $0) } ?? true }) ?? true || hasSheet(now) {
      stale = true
    }
    return "Pressed “\(list[i].label)”."
  }

  /// What is said about the circled control. A menu item cannot be circled until its menu is open.
  nonisolated static func directions(_ label: String) -> String {
    let parts = label.components(separatedBy: " > ")
    if parts.count > 1 { return "Open the \(parts[0]) menu, then choose \(parts.dropFirst().joined(separator: ", then "))." }
    if label.hasPrefix("Text field: ") { return "Click in the circled box and type there." }
    return "Press “\(label)”. I circled it."
  }

  private func point(_ value: String?) throws -> String {
    guard !stale, let app, let i = Controls.index(value, in: list.map(\.label)), var element = list[i].element else {
      throw Sarvam.Failure("There is no such control.")
    }
    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.pid else {
      throw Sarvam.Failure("\(app.name) is no longer in front.")
    }
    // For a menu item, its menu's title in the menu bar.
    if list[i].label.contains(" > ") {
      while text(element, kAXRoleAttribute) != kAXMenuBarItemRole, let parent = self.element(element, kAXParentAttribute) { element = parent }
    }
    guard let frame = frame(of: element) else { throw Sarvam.Failure("I cannot see where \(list[i].label) is.") }
    Pointer.show(frame)
    log.notice("pointed at \(Int(frame.minX)),\(Int(frame.minY)) \(Int(frame.width))x\(Int(frame.height))")
    return Controls.directions(list[i].label)
  }

  /// The listed label of a button, or of a menu item, which is listed with the menus that hold it.
  nonisolated static func sameName(_ now: String, _ listed: String) -> Bool {
    let own = listed.components(separatedBy: " > ").last ?? listed
    return !now.isEmpty && (String(now.prefix(60)) == listed || listed.hasSuffix(own) && now.hasPrefix(own))
  }

  private func label(of element: AXUIElement) -> String {
    [kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute].lazy.map { self.text(element, $0) }.first { !$0.isEmpty } ?? ""
  }

  private func hasSheet(_ window: AXUIElement?) -> Bool {
    window.map { children($0).contains { text($0, kAXRoleAttribute) == kAXSheetRole } } ?? false
  }

  // MARK: Typing and scrolling

  /// The field with the cursor, when it is one that may be typed into.
  private func typingPlace() -> AXUIElement? {
    guard let app, NSWorkspace.shared.frontmostApplication?.processIdentifier == app.pid,
          let focus = element(AXUIElementCreateApplication(app.pid), kAXFocusedUIElementAttribute),
          Controls.canType(role: text(focus, kAXRoleAttribute), subrole: text(focus, kAXSubroleAttribute)) else { return nil }
    return focus
  }

  nonisolated static func canType(role: String, subrole: String) -> Bool {
    subrole != kAXSecureTextFieldSubrole && [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role)
  }

  /// Typing over a selection loses it, and typing into someone's writing changes it.
  nonisolated static func question(app: String, selected: Bool, holds: Int, mine: Bool) -> String? {
    if selected { return "Replace the selected text in \(app)?" }
    return holds > 0 && !mine ? "There is already writing here in \(app). Type into it?" : nil
  }

  // MARK: Dictation, which types without having looked first

  /// Reads the app in front, if it is not the one already read.
  private func follow() {
    if NSWorkspace.shared.frontmostApplication?.processIdentifier != app?.pid { read() }
  }

  var hasTypingPlace: Bool {
    follow()
    return typingPlace() != nil
  }

  func questionBeforeDictating() -> String? {
    follow()
    return app.flatMap { questionBeforeTyping(in: $0.name) }
  }

  /// Into the same kind of field as `type`, and never a password field.
  func put(_ words: String) async throws {
    follow()
    _ = try await write(words)
  }

  private func questionBeforeTyping(in name: String) -> String? {
    guard let focus = typingPlace() else { return nil }
    let holds = value(focus, kAXNumberOfCharactersAttribute) as? Int ?? text(focus, kAXValueAttribute).count
    return Controls.question(app: name, selected: !text(focus, kAXSelectedTextAttribute).isEmpty, holds: holds,
                             mine: mine.contains { CFEqual($0, focus) })
  }

  /// Some apps say they took the words and did not. An app that shows neither text nor a count is believed.
  nonisolated static func arrived(before: (text: String, count: Int?), after: (text: String, count: Int?)) -> Bool {
    if before.count == nil && after.count == nil && before.text.isEmpty && after.text.isEmpty { return true }
    return before.count != after.count || before.text != after.text
  }

  /// Typed as keys, a new line could send a message.
  nonisolated static func oneLine(_ words: String) -> String {
    words.split(whereSeparator: \.isNewline).joined(separator: " ")
  }

  private func holds(_ focus: AXUIElement) -> (text: String, count: Int?) {
    (text(focus, kAXValueAttribute), value(focus, kAXNumberOfCharactersAttribute) as? Int)
  }

  /// The words as keystrokes carrying Unicode, without Return.
  private func keys(_ words: String) async throws {
    // Secure input is on while a password is being typed anywhere.
    guard !IsSecureEventInputEnabled() else { throw Sarvam.Failure("A password field is open, so I will not type.") }
    let letters = Array(Controls.oneLine(words).utf16)
    for start in stride(from: 0, to: letters.count, by: 20) {
      let part = Array(letters[start..<min(start + 20, letters.count)])
      for down in [true, false] {
        guard let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down) else { continue }
        event.flags = []
        event.keyboardSetUnicodeString(stringLength: part.count, unicodeString: part)
        event.post(tap: .cghidEventTap)
      }
      try await Task.sleep(for: .milliseconds(20))
    }
  }

  private func write(_ words: String?) async throws -> String {
    guard var words, !words.isEmpty else { throw Sarvam.Failure("There is nothing to type.") }
    // In an app with a terminal or a send-on-Return box, a new line could run or send something.
    if electron { words = Controls.oneLine(words) }
    guard let focus = typingPlace() else { throw Sarvam.Failure("The cursor is not in a place where I type. Press a text field first.") }
    progress("Typing")
    stale = true
    // Puts the words at the cursor, without keystrokes, so nothing can be sent by a new line.
    let before = holds(focus)
    guard AXUIElementSetAttributeValue(focus, kAXSelectedTextAttribute as CFString, words as CFString) == .success else {
      throw Sarvam.Failure("This app did not take the words.")
    }
    mine.append(focus)
    try await Task.sleep(for: .milliseconds(400))
    if !Controls.arrived(before: before, after: holds(focus)) {
      // The same place must still have the cursor.
      guard let now = typingPlace(), CFEqual(now, focus) else { throw Sarvam.Failure("This app did not take the words.") }
      try await keys(words)
      try await Task.sleep(for: .milliseconds(400))
      guard Controls.arrived(before: before, after: holds(focus)) else { throw Sarvam.Failure("This app did not take the words.") }
    }
    return "Typed the words."
  }

  private func scroll(_ direction: String?) async throws -> String {
    let way = direction?.lowercased()
    guard way == "up" || way == "down" else { throw Sarvam.Failure("Scroll up or down.") }
    guard let app, NSWorkspace.shared.frontmostApplication?.processIdentifier == app.pid,
          let window = element(AXUIElementCreateApplication(app.pid), kAXFocusedWindowAttribute),
          let middle = middle(of: window),
          let event = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: way == "up" ? 12 : -12, wheel2: 0, wheel3: 0) else {
      throw Sarvam.Failure("There is no window to scroll.")
    }
    event.location = middle
    stale = true
    event.post(tap: .cghidEventTap)
    try await Task.sleep(for: .milliseconds(400))
    return "Scrolled \(way!)."
  }

  private func frame(of element: AXUIElement) -> CGRect? {
    var origin = CGPoint.zero, size = CGSize.zero
    guard let p = value(element, kAXPositionAttribute), let s = value(element, kAXSizeAttribute),
          AXValueGetValue(p as! AXValue, .cgPoint, &origin), AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
    return size.width > 0 && size.height > 0 ? CGRect(origin: origin, size: size) : nil
  }

  private func middle(of window: AXUIElement) -> CGPoint? {
    frame(of: window).map { CGPoint(x: $0.midX, y: $0.midY) }
  }

  // MARK: Reading

  private func read() {
    list = []
    app = nil
    window = nil
    stale = false
    guard AXIsProcessTrusted(), let front = NSWorkspace.shared.frontmostApplication,
          let name = front.bundleURL?.deletingPathExtension().lastPathComponent, Controls.canControl(name) else { return }
    app = (name, front.processIdentifier)
    electron = Controls.isElectron(front.bundleURL)
    let root = AXUIElementCreateApplication(front.processIdentifier)
    AXUIElementSetMessagingTimeout(root, 1)
    // A whole read never holds the app up for long, however many menus there are.
    let deadline = ContinuousClock.now + .seconds(3)
    if let window = element(root, kAXFocusedWindowAttribute) {
      self.window = window
      let dialog = [kAXDialogSubrole, kAXSystemDialogSubrole].contains(text(window, kAXSubroleAttribute))
      // Under a sheet nothing else can be pressed, so only the sheet is listed.
      if let sheet = children(window).first(where: { text($0, kAXRoleAttribute) == kAXSheetRole }) {
        walk(sheet, inDialog: true, depth: 0, deadline: deadline)
      } else {
        walk(window, inDialog: dialog, depth: 0, deadline: deadline)
      }
    }
    if let bar = element(root, kAXMenuBarAttribute) {
      // The first item is the Apple menu, with Shut Down and the like.
      for top in children(bar).dropFirst() {
        menu(top, path: text(top, kAXTitleAttribute), depth: 0, deadline: deadline)
      }
    }
  }

  private func walk(_ node: AXUIElement, inDialog: Bool, depth: Int, deadline: ContinuousClock.Instant) {
    guard depth < 25, list.count < 120, ContinuousClock.now < deadline else { return }
    for child in children(node) {
      let role = text(child, kAXRoleAttribute)
      // Web pages are not read: their words are not to be trusted, and they may be a bank or a shop.
      if role == "AXWebArea" && !electron { continue }
      let pressable = [kAXButtonRole, kAXCheckBoxRole, kAXRadioButtonRole, kAXPopUpButtonRole, kAXMenuButtonRole, kAXDisclosureTriangleRole, "AXLink", "AXTab"]
      if pressable.contains(role), value(child, kAXEnabledAttribute) as? Bool != false {
        let label = self.label(of: child)
        if !label.isEmpty { list.append(Control(label: String(label.prefix(60)), inDialog: inDialog, element: child)) }
      }
      if Controls.canType(role: role, subrole: text(child, kAXSubroleAttribute)) {
        // Its name only. What is written in it is not read.
        let name = [kAXTitleAttribute, kAXDescriptionAttribute, kAXPlaceholderValueAttribute].lazy.map { self.text(child, $0) }.first { !$0.isEmpty }
        list.append(Control(label: "Text field: \(String((name ?? "no name").prefix(60)))", inDialog: false, isField: true, element: child))
      }
      walk(child, inDialog: inDialog || role == kAXSheetRole, depth: depth + 1, deadline: deadline)
    }
  }

  private func menu(_ node: AXUIElement, path: String, depth: Int, deadline: ContinuousClock.Instant) {
    // These menus hold file names, visited pages and the like, which stay on this Mac.
    let private_ = ["Open Recent", "Recent Items", "Services", "History", "Bookmarks", "Profiles", "Window"]
    guard depth < 3, ContinuousClock.now < deadline, !private_.contains(where: { path.hasSuffix($0) }),
          let inner = children(node).first else { return }
    for item in children(inner) {
      guard list.count < 350, ContinuousClock.now < deadline else { return }
      let title = text(item, kAXTitleAttribute)
      guard !title.isEmpty, value(item, kAXEnabledAttribute) as? Bool == true else { continue }
      let full = "\(path) > \(title)"
      if children(item).isEmpty {
        list.append(Control(label: String(full.prefix(80)), element: item))
      } else {
        menu(item, path: full, depth: depth + 1, deadline: deadline)
      }
    }
  }

  private func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var out: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &out) == .success ? out : nil
  }

  private func text(_ element: AXUIElement, _ name: String) -> String { value(element, name) as? String ?? "" }

  private func element(_ parent: AXUIElement, _ name: String) -> AXUIElement? {
    guard let found = value(parent, name), CFGetTypeID(found) == AXUIElementGetTypeID() else { return nil }
    return (found as! AXUIElement)
  }

  private func children(_ element: AXUIElement) -> [AXUIElement] {
    value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
  }

  // MARK: Checking from the terminal

  /// What would be sent to the model for the app now in front. Presses nothing.
  func listing() -> String {
    looked = true
    let state = world().state
    var settable = DarwinBoolean(false)
    guard let app, let focus = element(AXUIElementCreateApplication(app.pid), kAXFocusedUIElementAttribute) else { return state + "\nNo element has the cursor." }
    AXUIElementIsAttributeSettable(focus, kAXSelectedTextAttribute as CFString, &settable)
    return state + "\nCursor in: \(text(focus, kAXRoleAttribute)) \(text(focus, kAXSubroleAttribute)), words can be put there: \(settable.boolValue)"
  }
}
