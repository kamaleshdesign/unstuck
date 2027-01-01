import Foundation

/// `Unstuck --score Tests/phrases.json` asks for the first move on each sentence, with a made-up Mac, and counts
/// how many chose the expected tools. Nothing is opened, pressed, sent or saved.
enum Score {
  struct Phrase: Decodable {
    var say: String; var tools: [String]
    /// For video and design: opening the app first does the same job.
    var opens: Bool?
  }

  /// The tools chosen, in order, must be the start of what was expected. "a|b" allows either.
  nonisolated static func passes(_ chosen: [String], _ expected: [String]) -> Bool {
    var runs: [String] = []
    for tool in chosen where runs.last != tool { runs.append(tool) }
    return !runs.isEmpty && runs.count <= expected.count && zip(runs, expected).allSatisfy { $1.split(separator: "|").map(String.init).contains($0) }
  }

  @MainActor private static func tools(for task: String) -> [Tool] {
    func made(_ name: String, _ help: String) -> Tool { Tool(name: name, help: help) { _, _ in "" } }
    let apps = ["Calculator", "Chess", "DaVinci Resolve", "Figma", "Mail", "Notes", "Safari", "System Settings", "TextEdit", "WhatsApp"]
    let open = AppTools.open(Dictionary(uniqueKeysWithValues: apps.map { ($0, URL(fileURLWithPath: "/nowhere/\($0).app")) })) { _ in }
    let booth = Dub.tool(files: { _ in nil }, dub: { url, _ in url })
    if Dub.isAll(task) { return [booth] }
    var list = [open, made("look", "reads the menus and buttons of the app in front, so that press and type can be used. Use it first whenever the task is to press, type or write something inside an app."),
                made("cut_silences", "removes the silences from the open timeline. flag true also removes words like um and uh."),
                made("make_vertical", "makes a 1080 by 1920 version of the open timeline."),
                made("design", "makes a new design from the person's words. flag true when it is one more option beside an earlier one."),
                Reminders.tool(announce: { _ in }),
                Reminders.eventTool(save: { _, _, _ in }, announce: { _ in }),
                Research.tool(find: { _ in "" }, save: { _ in "" }),
                Places.website(said: { task }, open: { _ in }), Places.file(files: { [] }, open: { _ in }),
                Documents.tool(files: [], read: { _ in Documents.Letter() }, ask: { _ in "no" }, remind: { _, _ in }),
                Dictate.tool(hasPlace: { false }, question: { nil }, listen: { Data() }, clip: { _ in throw CancellationError() }, write: { _ in }, announce: { _ in })]
    if Model.asksForCaptions(task) { list.append(made("add_captions", "adds captions to the open timeline.")) }
    if Model.asksToExport(task) { list.append(made("export", "saves the open timeline as an MP4. value is a short file name, or null. Only when the person asks to export or save.")) }
    if Dub.mentioned(task) { list.append(booth) }
    return list
  }

  @MainActor static func run(_ path: String) async -> Bool {
    guard let key = Keychain.readKey(.sarvam) else { print("No Sarvam key is saved."); return false }
    let ai = AI(provider: .sarvam, key: key, model: Provider.sarvam.chosenModel)
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)), let phrases = try? JSONDecoder().decode([Phrase].self, from: data) else {
      print("Could not read the sentences.")
      return false
    }
    let state = "RESOLVE: project Unstuck Test, timeline Talk, 1920x1080, 40 seconds, no captions.\nAPPS:\nCalculator\nChess\nDaVinci Resolve\nFigma\nMail\nNotes\nSafari\nSystem Settings\nTextEdit\nWhatsApp"
    var right = 0
    for phrase in phrases {
      var offered = tools(for: phrase.say)
      // Narrowed as the app narrows it, only when Prism is sure.
      if let verdict = await Judge.ask(task: phrase.say, done: [], key: key), verdict.kindChance >= 0.7 { offered = Judge.narrow(offered, to: verdict.kind) }
      var chosen: [String] = []
      var values: [String] = []
      do {
        // What the app refuses in code never reaches the model.
        let actions = Agent.unclear(phrase.say) != nil ? [Action(tool: "ask", value: Agent.unclear(phrase.say))]
          : Safety.refusal(phrase.say) != nil ? [Action(tool: "done", value: Safety.refusal(phrase.say))]
          : try await Brain.decide(goal: phrase.say, log: [], state: state, tools: offered, ai: ai).actions
        chosen = actions.map { ["set_reminder", "add_event"].contains($0.tool) && !Reminders.saidWhen(phrase.say) ? "ask" : $0.tool }
        values = actions.compactMap(\.value)
      } catch { chosen = ["failed: \(error.localizedDescription)"] }
      let ok = passes(chosen, phrase.tools) || (phrase.opens == true && chosen.first == "open_app" && (chosen.count == 1 || passes(Array(chosen.dropFirst()), phrase.tools)))
      if ok { right += 1 }
      print("\(ok ? "ok  " : "MISS") \(phrase.say) -> \(chosen.joined(separator: ", "))\(ok ? "" : "  [\(values.first ?? "")]")")
    }
    print("\(right) of \(phrases.count)")
    return true
  }
}
