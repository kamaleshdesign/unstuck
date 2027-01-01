import Foundation

struct Step: Equatable, Sendable { var title: String; var done: Bool }

struct Action: Equatable, Sendable {
  var tool: String
  var value: String?
  var flag: Bool?
}

struct Move: Equatable, Sendable {
  var steps: [Step]
  var actions: [Action]
}

/// Something Unstuck can do. `confirm` returns the question to ask first, or nil when it is free to run.
struct Tool: Sendable {
  var name: String
  var help: String
  var confirm: @MainActor @Sendable (_ value: String?) -> String? = { _ in nil }
  var run: @MainActor @Sendable (_ value: String?, _ flag: Bool?) async throws -> String
}

@MainActor
protocol AgentUI: AnyObject {
  func steps(_ steps: [Step])
  func status(_ text: String)
  /// Says a question and returns the answer.
  func ask(_ question: String) async throws -> String
}

/// Looks at what is there, asks for the next actions, checks each, runs them, and repeats. Ported from lib/agent.ts.
@MainActor
struct Agent {
  static let maxTurns = 12

  /// How a task ended. `finished` is true only when it was done as asked.
  struct Result: Equatable, Sendable { var finished: Bool; var reply: String }

  var ui: AgentUI
  /// The tools that can work right now, and a description of the present state.
  var world: () async throws -> (tools: [Tool], state: String)
  var decide: (_ goal: String, _ log: [String], _ state: String, _ tools: [Tool]) async throws -> Move
  /// The kind of task, when Prism is sure of it.
  var kind: String? = nil
  /// Prism's view of whether every part is done. Nil, or no answer, leaves the rules below to decide.
  var judge: (@MainActor (_ goal: String, _ done: [String]) async -> Judge.Verdict?)? = nil
  /// Reads the result of a sum.
  var answer: (@MainActor () -> String?)?

  /// "Open the calculator", with nothing else asked for.
  nonisolated static func onlyOpens(_ goal: String) -> Bool {
    let words = goal.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    guard let verb = words.first(where: { !["please", "hey", "can", "you"].contains($0) }), verb == "open" || verb == "launch" else { return false }
    return words.count <= 6 && !words.contains { ["and", "then", "new", "file", "note", "document", "window"].contains($0) }
      && !goal.contains(",")
  }

  /// "Open my resume", with nothing to be read or done to it.
  nonisolated static func onlyOpensAFile(_ goal: String) -> Bool {
    let words = goal.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    let verb = words.first { !["please", "hey", "can", "you"].contains($0) }
    return (verb == "open" || verb == "launch") && !hasSecondPart(goal) && !words.contains { ["and", "then", "read", "tell"].contains($0) }
  }

  /// "Show me where", "how do I": the person wants to do it themselves.
  nonisolated static func wantsShowing(_ goal: String) -> Bool {
    goal.range(of: #"\b(show me (how|where|which)|where (is|are|do i|can i|to)|how (do|can) i|guide me|walk me through|point (me )?(to|at|out))\b"#,
               options: [.regularExpression, .caseInsensitive]) != nil
  }

  /// When showing, nothing that presses, types or changes is offered. Otherwise there is nothing to point at.
  nonisolated static func offered(_ tools: [Tool], for goal: String) -> [Tool] {
    let showing: Set = ["open_app", "look", "point", "open_file", "open_website"]
    return tools.filter { wantsShowing(goal) ? showing.contains($0.name) : $0.name != "point" }
  }

  nonisolated static func finishesAPiece(_ actions: [Action]) -> Bool {
    actions.last?.tool == "type" && actions.last?.value?.contains("\n") == true
  }

  nonisolated static func finishesASum(_ actions: [Action]) -> Bool {
    actions.last?.tool == "press" && actions.last?.value == "Equals"
  }

  nonisolated static func finishesADesign(_ actions: [Action]) -> Bool {
    actions.last?.tool == "design" || actions.last?.tool == "change_design"
  }

  /// A first request that names nothing: there is no "it" yet, and nothing to start.
  nonisolated static func unclear(_ goal: String) -> String? {
    func only(_ shape: String) -> Bool { goal.range(of: "^\\s*(please\\s+)?" + shape + "[.!?\\s]*$", options: [.regularExpression, .caseInsensitive]) != nil }
    if only("(help me )?(to )?(get )?start(ed)?") { return "What would you like to start?" }
    if only("(open|move) (it|that|this)") { return "Which one do you mean?" }
    return nil
  }

  /// More than one thing was asked, so no single action can finish the task. Opening an app first does not count.
  nonisolated static func hasSecondPart(_ goal: String) -> Bool {
    let verbs: Set = ["add", "calculate", "close", "compute", "copy", "create", "cut", "design", "draw", "dub", "email",
                      "export", "find", "make", "message", "move", "open", "paste", "play", "post", "print", "put", "read",
                      "remind", "remove", "save", "say", "search", "send", "set", "share", "start", "tell", "translate",
                      "type", "write"]
    var parts: [[String]] = [[]]
    var certain = false // "then" was said, so what follows is a part whatever it starts with.
    var separated = false
    let text = goal.lowercased().replacing("after that", with: "then")
    for token in text.split(whereSeparator: \.isWhitespace) {
      let word = token.filter { $0.isLetter || $0.isNumber }
      if word == "then" { certain = true; separated = true }
      else if word == "and" { separated = true }
      else if !word.isEmpty && !["also", "please"].contains(word) {
        if separated && !parts[parts.count - 1].isEmpty && (certain || verbs.contains(word)) { parts.append([]) }
        parts[parts.count - 1].append(word)
        separated = false
        certain = false
      }
      if token.last.map({ ",.;!?".contains($0) }) == true { separated = true }
    }
    if parts.count > 1, ["open", "launch"].contains(parts[0].first ?? ""), parts[0].count <= 4 { parts.removeFirst() }
    return parts.count > 1
  }

  func run(_ goal: String) async throws -> Result {
    if let no = Safety.refusal(goal) { return Result(finished: false, reply: no) }
    var log: [String] = []
    var seen: [String: Int] = [:]
    var refused: Set<String> = []
    var opened: Set<String> = []
    var lost = false
    var extraRound = false // Prism has sent the task round once more. It does so only once.
    var did = false
    var typed: Set<String> = [] // Words already put where the cursor is now.
    var sentBack = false // Made-up numbers are questioned once, then left blank.
    var front: String? // The last app opened.
    var once: Set<String> = [] // What must not happen twice: asking for the words again, or a second reminder.
    var told = "" // What the last action found.
    var missed: [String: String] = [:] // Tool name to why it did not happen.
    func unfinished() -> Result {
      Result(finished: false, reply: "Not all of it is done. " + missed.sorted { $0.key < $1.key }.map(\.value).joined(separator: " "))
    }
    func repeated(_ key: String) throws {
      seen[key, default: 0] += 1
      if seen[key]! > 3 { throw Sarvam.Failure("I kept trying the same thing and it did not work. Try saying the task another way.") }
    }

    /// Only what was done and said counts as done, never what failed.
    func chanceDone() async throws -> Double? {
      let facts = log.filter { $0.hasPrefix("Did: ") || $0.hasPrefix("You asked") || $0.hasPrefix("The person answered") }
      let verdict = await judge?(goal, facts)
      try Task.checkCancellation()
      return verdict?.finished
    }
    func goRoundAgain() {
      extraRound = true
      log.append("Not finished yet: a part of the task is still to do. Do it now, or answer done and say what cannot be done.")
    }

    if let question = Agent.unclear(goal) {
      let answer = try await ui.ask(question)
      if Safety.isNo(answer) { return Result(finished: false, reply: "All right. Tell me when you want to start.") }
      log += ["You asked: \(question)", "The person answered: \(answer)"]
    }
    for _ in 0..<Agent.maxTurns {
      let now = try await world()
      // Sent round again, everything is offered: the narrowing may have left out what was needed.
      let tools = Agent.offered(extraRound || Agent.wantsShowing(goal) ? now.tools : Judge.narrow(now.tools, to: kind), for: goal)
      let move = try await decide(goal, Array(log.suffix(40)), now.state, tools)
      try Task.checkCancellation()
      if !move.steps.isEmpty { ui.steps(Array(move.steps.prefix(4))) }
      if move.actions.isEmpty { try repeated("nothing"); continue }

      // Asking only to open what is already open means the model has lost its place. It is told once.
      // After that it gets no app the task did not name, and asking again ends the task.
      if move.actions.allSatisfy({ $0.tool == "open_app" && $0.flag != true && opened.contains($0.value ?? "") }) {
        let names = move.actions.compactMap(\.value).joined(separator: " and ")
        if Agent.onlyOpens(goal) { return Result(finished: true, reply: "Opened \(names).") }
        if lost { return Result(finished: false, reply: "I opened \(names), but I am not sure the rest is done.") }
        lost = true
        log.append("\(names) is already open. Go on with the rest of the task, with look if it is inside the app, or answer done.")
        continue
      }
      if lost, move.actions.contains(where: { $0.tool == "open_app" && !opened.contains($0.value ?? "") && !goal.lowercased().contains(($0.value ?? "").lowercased()) }) {
        return Result(finished: false, reply: "I opened \(opened.sorted().joined(separator: " and ")), but I am not sure the rest is done.")
      }

      var succeeded = 0
      for (place, action) in move.actions.enumerated() {
        try Task.checkCancellation()
        // Another app is in front now. What was to be pressed or typed is chosen again, from its own screen.
        if ["press", "type", "scroll", "point", "take_dictation"].contains(action.tool), move.actions[..<place].contains(where: { $0.tool == "open_app" }) {
          log.append("Not run yet: \(action.tool). Another app has just come to the front, so choose again from what it shows now.")
          break
        }
        if action.tool == "done" {
          if !missed.isEmpty { return unfinished() }
          let sentence = action.value ?? (did ? "All done." : "I did not do anything for that.")
          if did, let chance = try await chanceDone(), chance < 0.4 {
            if extraRound { return Result(finished: false, reply: "I am not sure every part is done. \(sentence)") }
            goRoundAgain()
            break
          }
          return Result(finished: did, reply: sentence)
        }
        var action = action
        // No day was said, so the model made one up. The person says when.
        if ["set_reminder", "add_event"].contains(action.tool), !Reminders.saidWhen(([goal] + log.filter { $0.hasPrefix("The person answered:") }).joined(separator: " ")) {
          action = Action(tool: "ask", value: action.tool == "add_event" ? "Which day and time is it?" : "Which day and time should I remind you?")
        }
        if action.tool == "ask" {
          // A question with no words is not worth bothering the person with.
          guard let question = action.value else {
            try repeated("ask|")
            log.append("Failed: ask needs a question. If the task is complete, use done.")
            break
          }
          try repeated("ask|\(question)")
          let answer = try await ui.ask(question)
          log += ["You asked: \(question)", "The person answered: \(answer)"]
          break
        }
        if action.tool == "type", let words = action.value {
          // What the person said, what they answered and what was found. Not what was turned back.
          let said = ([goal] + log.filter { $0.hasPrefix("The person answered:") || $0.hasPrefix("Did:") || $0.hasPrefix("Calculator shows") }).joined(separator: "\n")
          if let made = Facts.invented(in: words, said: said) {
            if !sentBack {
              sentBack = true
              log.append("Not typed: it has \(made), which the person never said. Leave out dates, times and amounts they did not give, or write [Date].")
              break
            }
            action.value = Facts.blank(words, said: said)
          }
        }
        guard let tool = tools.first(where: { $0.name == action.tool }) else {
          try repeated("missing|\(action.tool)")
          log.append("Failed: \(action.tool) cannot be used right now")
          missed[action.tool] = "Something it needed cannot be used right now."
          break
        }
        let label = [action.tool, action.value].compactMap { $0 }.joined(separator: " ")
        try repeated("\(label)|\(action.flag ?? false)")
        // Nobody wants to say it all again, send a file twice or get two reminders.
        let onceKey = action.tool == "take_dictation" ? action.tool : "\(action.tool) \(action.value ?? "")"
        if once.contains(onceKey) {
          log.append("Already done. If nothing else is left, answer done.")
          break
        }
        // The model cannot see what it typed, and typed it again.
        if action.tool == "type", typed.contains(action.value ?? "") {
          log.append("Already typed, it is there now. Do not type it again. If nothing else is left, answer done.")
          break
        }
        if let question = tool.confirm(action.value) {
          // Asked and turned down already: the model wanting it again is no reason to ask again.
          if refused.contains(question) { return Result(finished: false, reply: "All right, I did not do it.") }
          guard try await approved(question) else {
            refused.insert(question)
            log.append("The person said no to: \(label)")
            missed[action.tool] = "You said no to one part."
            // Without the file there is nothing to go on with, and asking for it another way is pestering.
            if ["read_document", "dub_video"].contains(action.tool), !Agent.hasSecondPart(goal) {
              return Result(finished: false, reply: "All right, I did not send the \(action.tool == "dub_video" ? "video" : "file").")
            }
            break
          }
        }
        do {
          told = try await tool.run(action.value, action.flag)
          log.append("Did: \(label). \(told)")
          if ["take_dictation", "set_reminder", "add_event", "read_document", "dub_video", "talk_it_through", "research"].contains(action.tool) { once.insert(onceKey) }
          if action.tool == "open_app", let app = action.value { opened.insert(app) }
          // Another place to type: after a press, a new file or another app.
          if action.tool == "press" || (action.tool == "open_app" && (action.flag == true || action.value != front)) { typed = [] }
          if action.tool == "open_app" { front = action.value }
          if action.tool == "type" { typed.insert(action.value ?? "") }
          succeeded += 1
          did = true
          missed[action.tool] = nil
          // Nothing more was asked, so do not spend another turn finding that out.
          if action.tool == "open_app", action.flag != true, move.actions.count == 1, Agent.onlyOpens(goal) { return Result(finished: true, reply: "Opened \(action.value ?? "it").") }
        } catch {
          try Task.checkCancellation()
          let why = (error as? Sarvam.Failure)?.errorDescription
          // Asking again would only repeat it: no cursor, no words, or told to stop.
          if action.tool == "talk_it_through" { return Result(finished: false, reply: why ?? "The talk did not work.") }
          if action.tool == "take_dictation" { return Result(finished: false, reply: why ?? "I could not take that down.") }
          missed[action.tool] = why ?? "One part did not work."
          log.append("Failed: \(label) (\(why ?? "it did not work"))")
          break
        }
      }
      // Some actions usually end a task, so another turn is not spent finding that out.
      guard succeeded == move.actions.count, missed.isEmpty else { continue }
      // Nothing else was asked.
      if move.actions.last?.tool == "close_app", !Agent.hasSecondPart(goal) { return Result(finished: true, reply: told) }
      // The person's own words are on the screen. There is nothing for Prism to weigh.
      if move.actions.last?.tool == "take_dictation", !Agent.hasSecondPart(goal) {
        return Result(finished: true, reply: "Done. It is written on the screen.")
      }
      // Asked only to open it. The model liked to go on and offer to send it away.
      if move.actions.last?.tool == "open_file", Agent.onlyOpensAFile(goal) { return Result(finished: true, reply: told) }
      // One step shown. The next is the person's to take.
      if move.actions.last?.tool == "point" { return Result(finished: true, reply: told) }
      // What the document says is the answer.
      if ["read_document", "dub_video", "research"].contains(move.actions.last?.tool ?? ""), !Agent.hasSecondPart(goal) { return Result(finished: true, reply: told) }
      // "Talk it through with me and then ..." is still one talk; what follows is its step.
      if move.actions.last?.tool == "talk_it_through" { return Result(finished: true, reply: told) }
      // Read once, for the reply and for anything still to be done with it.
      let sum = Agent.finishesASum(move.actions) ? answer?() : nil
      if let sum { log.append("Calculator shows \(sum).") }
      let usual: String? =
        // A sum ends at Equals. The model cannot read the answer, and would work it out all over again.
        Agent.finishesASum(move.actions) ? sum.map { "Done. It is \($0)." } ?? "Done. The answer is on the screen."
        // The same for a poem or a letter: once its lines are typed, there is nothing left to find out.
        : Agent.finishesAPiece(move.actions) ? "Done. It is written on the screen."
        // A design is finished once it is drawn and checked. Asked again, the model keeps restyling it.
        : Agent.finishesADesign(move.actions) ? "Done. The design is in Figma, ready to edit." : nil
      // Typed words often finish a task too, but only Prism can tell.
      guard let ending = usual ?? (move.actions.last?.tool == "type" ? "Done. It is written on the screen." : nil) else { continue }
      let chance = try await chanceDone()
      if let chance, chance >= 0.7 { return Result(finished: true, reply: ending) }
      if usual == nil { continue }
      if let chance, chance < 0.4, !extraRound { goRoundAgain(); continue }
      // Ending early drops whatever else was asked, so without a sure yes only a task of one part may.
      if !Agent.hasSecondPart(goal) {
        if let chance, chance < 0.4 { return Result(finished: false, reply: "I am not sure every part is done.") }
        return Result(finished: true, reply: ending)
      }
    }
    throw Sarvam.Failure("This took more steps than I allow in one go. Try a smaller piece of it.")
  }

  /// Only a clear yes counts. Anything unsure is asked again.
  private func approved(_ question: String) async throws -> Bool {
    var asked = question
    for _ in 0..<3 {
      let answer = try await ui.ask(asked)
      if Safety.isYes(answer, to: question) { return true }
      if Safety.isNo(answer) { return false }
      asked = "Please say yes or no. \(question)"
    }
    return false
  }
}
