import AppKit

/// What Unstuck can do in Figma, through its own plugin.
@MainActor
final class Figma {
  private struct Status: Decodable, Sendable { var file: String; var page: String; var selected: [String]; var made: Bool; var colours: [String] }
  private struct Drawn: Decodable, Sendable { var id: String; var fitted: Bool }
  private struct Picture: Decodable, Sendable { var png: String }
  private struct Updated: Decodable, Sendable { var changed: Int }

  let server = PluginServer()
  private(set) var code: String = {
    if let saved = UserDefaults.standard.string(forKey: "pairingCode"), saved.count == 6 { return saved }
    let new = PluginServer.newCode()
    UserDefaults.standard.set(new, forKey: "pairingCode")
    return new
  }()

  var announce: (String) async throws -> Void = { _ in }
  var progress: (String) -> Void = { _ in }
  var ask: (String) async throws -> String = { _ in "" }

  func start() {
    do { try server.start(code: code) } catch { log.error("figma server failed: \(error.localizedDescription, privacy: .public)") }
  }

  private func call<T: Decodable>(_ job: sending [String: Any], as type: T.Type) async throws -> T {
    try JSONDecoder().decode(T.self, from: await server.run(job))
  }

  nonisolated static func asksForDesign(_ words: String) -> Bool {
    let design: Set<String> = ["figma", "pigma", "design", "poster", "banner", "flyer", "logo", "screen", "layout", "mockup", "thumbnail", "card", "post"]
    return words.lowercased().split { !$0.isLetter }.contains { design.contains(String($0)) || design.contains(String($0.dropLast())) }
  }

  /// The tools that can work now, and what the model should know. `words` is what the person said.
  func world(words: @escaping @MainActor () -> String, ai: AI) async -> (tools: [Tool], state: String) {
    guard server.connected else {
      // On offer for every task, it was picked for a game of chess and opened Figma.
      guard Figma.asksForDesign(words()) else { return ([], "") }
      let connect = Tool(name: "connect_figma", help: "opens Figma and waits for the Unstuck plugin. Use it first when something must be designed.") { [unowned self] _, _ in
        try await self.connect()
      }
      return ([connect], "The Figma plugin is not connected.")
    }
    let status = try? await call(["op": "status"], as: Status.self)
    var state = "The Figma plugin is connected. File: \(status?.file ?? "unknown"), page: \(status?.page ?? "unknown")."
    if let selected = status?.selected, !selected.isEmpty { state += " Selected layers: \(selected.joined(separator: ", "))." }

    var tools = [Tool(name: "design", help: "makes a new design from the person's words. flag true when it is one more option beside an earlier one.") { [unowned self] _, flag in
      try await design(words: words, another: flag ?? false, colours: status?.colours ?? [], ai: ai)
    }]
    if status?.made == true || status?.selected.isEmpty == false {
      tools.append(Tool(name: "change_design", help: "value says what to change in the selected layers or the last design, such as a bigger title or another colour.") { [unowned self] value, _ in
        try await change(value ?? words(), words: words(), ai: ai)
      })
    }
    return (tools, state)
  }

  private func connect() async throws -> String {
    if let figma = Apps.installed().first(where: { $0.key == "Figma" })?.value { _ = await Apps.open(figma) }
    else { throw Sarvam.Failure("I need the Figma desktop app in Applications.") }
    try await announce("In Figma, open Plugins, Development, Unstuck. I will wait.")
    progress("Waiting for the Unstuck plugin in Figma")
    for _ in 0..<120 {
      if server.connected { return "The plugin is connected." }
      try await Task.sleep(for: .seconds(1))
    }
    throw Sarvam.Failure("The plugin did not connect. In Figma, run Unstuck under Plugins, Development, and type the code from Settings.")
  }

  private func design(words: @MainActor () -> String, another: Bool, colours: [String], ai: AI) async throws -> String {
    let pictures = Figma.pictures(for: words())
    var extra = ""
    if !colours.isEmpty { extra += "\nThe file's own colours, use these first: \(colours.joined(separator: ", "))" }
    if !pictures.isEmpty { extra += "\nPICTURES: \(pictures.keys.sorted().joined(separator: ", "))" }
    let named = Design.colours(in: words())
    if let first = named.first {
      extra += "\nbackground is \(first.hex) (\(first.name)). Use these on shapes, cards and lines: \(named.dropFirst().map { "\($0.hex) (\($0.name))" }.joined(separator: ", "))"
    }
    if another { extra += "\nThis is another option. Make it clearly different in layout and type from a first try." }

    var answered = ""
    if !another && Design.needsDetails(words()) {
      answered = try await ask("What date, time and venue should it show? Say no if it has none.")
      try Task.checkCancellation()
      if Safety.isNo(answered) { answered = "" }
    }
    let said = "\(words())\n\(answered)"
    progress("Designing")
    let made = try await Designer.design("\(said)\(extra)", ai: ai)

    /// The colour the person named stays the background, whatever the model wrote.
    func held(_ d: Design) -> Design {
      var d = d
      if let first = named.first { d.background = first.hex; d.background2 = nil }
      return d
    }
    var (design, problems) = held(made).checked(words: said)
    if !problems.isEmpty {
      log.notice("design sent back, \(problems.count) problems")
      let second = try await Designer.design("\(said)\(extra)\nFix these in your design:\n\(problems.joined(separator: "\n"))", ai: ai)
      (design, problems) = held(second).checked(words: said)
    }
    design = design.withoutBadText(words: said)
    guard design.nodes.contains(where: { $0.type == "text" }) else { throw Sarvam.Failure("I could not make a design with real text. Tell me what it should say.") }

    progress("Drawing in Figma")
    var drawn = try await draw(design, pictures: pictures, replace: nil)
    // Look at it once, and fix what is visibly wrong.
    do {
      progress("Checking the design")
      let shot = try await call(["op": "picture", "node": drawn.id], as: Picture.self)
      let faults = try await Designer.problems(png: shot.png, ai: ai)
      if !faults.isEmpty {
        log.notice("design check found \(faults.count) faults")
        progress("Fixing \(faults.count == 1 ? "one thing" : "\(faults.count) things")")
        let tree = String(data: try JSONEncoder().encode(design), encoding: .utf8) ?? ""
        let fixed = try await Designer.design("\(said)\(extra)\nYour design was:\n\(tree)\nWhen drawn it had these faults. Return the whole corrected design:\n\(faults.joined(separator: "\n"))", ai: ai)
        let (better, left) = held(fixed).checked(words: said)
        if left.isEmpty { drawn = try await draw(better, pictures: pictures, replace: drawn.id) }
        log.notice("design \(left.isEmpty ? "redrawn" : "kept, the fix broke a rule", privacy: .public)")
      }
    } catch is CancellationError {
      throw CancellationError()
    } catch {
      log.error("design check skipped: \(error.localizedDescription, privacy: .public)")
    }
    return "The design is in Figma, selected and ready to edit."
  }

  private func draw(_ design: Design, pictures: [String: URL], replace: String?) async throws -> Drawn {
    var images: [String: String] = [:]
    for name in Set(design.nodes.compactMap(\.image)) {
      if let url = pictures[name], let data = try? Data(contentsOf: url), data.count < 4_000_000 { images[name] = data.base64EncodedString() }
    }
    let nodes = try JSONSerialization.jsonObject(with: JSONEncoder().encode(design.nodes))
    var job: [String: Any] = ["op": "draw", "width": design.size.width, "height": design.size.height, "nodes": nodes, "images": images]
    if let replace { job["replace"] = replace }
    return try await call(job, as: Drawn.self)
  }

  private func change(_ wanted: String, words: String, ai: AI) async throws -> String {
    progress("Reading the design")
    let layers = String(data: try await server.run(["op": "read"]), encoding: .utf8) ?? ""
    progress("Changing it")
    var changes = try await Designer.changes(wanted, layers: layers, ai: ai)
    changes = changes.map { c in
      var c = c
      c.color = Design.hex(c.color); c.color2 = Design.hex(c.color2)
      if let text = c.text, Design.isPlaceholder(text) || Design.inventedNumber(in: text, words: words + " " + layers) != nil { c.text = nil }
      return c
    }
    let list = try JSONSerialization.jsonObject(with: JSONEncoder().encode(changes))
    let done = try await call(["op": "update", "changes": list], as: Updated.self)
    guard done.changed > 0 else { throw Sarvam.Failure("I found nothing to change. Select the layer in Figma and ask again.") }
    return "Changed \(done.changed) \(done.changed == 1 ? "layer" : "layers")."
  }

  /// Picture files in the usual places, looked for only when the person mentions one.
  static func pictures(for words: String) -> [String: URL] {
    guard words.range(of: #"\b(photo|picture|image|logo)s?\b"#, options: [.regularExpression, .caseInsensitive]) != nil else { return [:] }
    var found: [String: URL] = [:]
    for folder in ["Pictures", "Downloads", "Desktop"] {
      let url = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(folder)
      let items = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
      for item in items.prefix(200) where ["png", "jpg", "jpeg"].contains(item.pathExtension.lowercased()) { found[item.lastPathComponent] = item }
    }
    return Dictionary(uniqueKeysWithValues: found.sorted { $0.key < $1.key }.prefix(30).map { ($0.key, $0.value) })
  }
}
