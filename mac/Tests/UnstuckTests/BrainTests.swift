import Foundation
import Testing
@testable import Unstuck

@Test func onlyAClearYesCounts() {
  for yes in ["yes", "Yes.", "yeah", "ok", "go ahead", "do it", "yes, please", "Yes do it!"] { #expect(Safety.isYes(yes), "\(yes)") }
  for other in ["", "yes but wait", "maybe", "I guess so", "okay, what is it?", "no", "yesterday"] { #expect(!Safety.isYes(other), "\(other)") }
  for no in ["no", "No, thanks.", "don't", "stop", "cancel that", "wait"] { #expect(Safety.isNo(no), "\(no)") }
  for other in ["yes", "nothing else", "note it down"] { #expect(!Safety.isNo(other), "\(other)") }
}

@MainActor private final class FakeUI: AgentUI {
  var answers: [String]
  var asked: [String] = []
  init(_ answers: [String]) { self.answers = answers }
  func steps(_ steps: [Step]) {}
  func status(_ text: String) {}
  func ask(_ question: String) async throws -> String {
    asked.append(question)
    return answers.isEmpty ? "" : answers.removeFirst()
  }
}

@MainActor private final class Count { var runs = 0; var moves: [Move]; var logs: [[String]] = []; init(_ moves: [Move]) { self.moves = moves } }

@MainActor private func agent(_ ui: FakeUI, _ count: Count) -> Agent {
  let save = Tool(name: "export", help: "", confirm: { _ in "Export it?" }, run: { _, _ in count.runs += 1; return "Saved." })
  return Agent(ui: ui, world: { ([save], "") }, decide: { _, log, _, _ in
    count.logs.append(log)
    return count.moves.count > 1 ? count.moves.removeFirst() : count.moves[0]
  })
}

private let export = Move(steps: [], actions: [Action(tool: "export")])
private let done = Move(steps: [], actions: [Action(tool: "done", value: "Ready.")])

@Test @MainActor func riskyToolsRunOnlyAfterAYes() async throws {
  let ui = FakeUI(["yes"]), count = Count([export, done])
  #expect(try await agent(ui, count).run("export it").reply == "Ready.")
  #expect(count.runs == 1)
  #expect(ui.asked == ["Export it?"])
}

@Test @MainActor func aNoSkipsTheTool() async throws {
  let count = Count([export, done])
  _ = try await agent(FakeUI(["no"]), count).run("export it")
  #expect(count.runs == 0)
  #expect(count.logs.last == ["The person said no to: export"])
}

@Test @MainActor func anUnsureAnswerIsAskedAgain() async throws {
  let ui = FakeUI(["hmm maybe", "what?", "not sure"]), count = Count([export, done])
  _ = try await agent(ui, count).run("export it")
  #expect(ui.asked.count == 3)
  #expect(count.runs == 0)
}

@Test @MainActor func repeatingTheSameActionStops() async {
  let count = Count([export])
  await #expect(throws: Sarvam.Failure.self) { _ = try await agent(FakeUI(Array(repeating: "yes", count: 20)), count).run("export it") }
  #expect(count.runs == 3)
}

@Test @MainActor func aQuestionWithNoWordsIsNotAsked() async throws {
  let ui = FakeUI([]), count = Count([Move(steps: [], actions: [Action(tool: "ask")]), done])
  #expect(try await agent(ui, count).run("export it").reply == "Ready.")
  #expect(ui.asked.isEmpty)
  #expect(Brain.read(#"{"steps":[],"actions":[{"tool":"done","value":" ","flag":null}]}"#)?.actions == [Action(tool: "done")])
}

@Test func readsTheNextMove() throws {
  let move = try #require(Brain.read(#"{"steps":[{"title":"Open the clip","done":false}],"actions":[{"tool":"cut_silences","value":null,"flag":true}]}"#))
  #expect(move.steps == [Step(title: "Open the clip", done: false)])
  #expect(move.actions == [Action(tool: "cut_silences", value: nil, flag: true)])
  #expect(Brain.read("not json") == nil)
  let schema = String(data: try JSONSerialization.data(withJSONObject: Brain.schema(tools: [Tool(name: "add_captions", help: "", run: { _, _ in "" })])), encoding: .utf8)!
  #expect(schema.contains("add_captions"))
}

@Test func readsTimecodes() {
  #expect(Cut.frames("00:00:10:12", fps: 23.976) == 252)
  #expect(Cut.frames("10:00:00:00", fps: 25) == 900_000)
  #expect(Cut.frames("01:00:00;00", fps: 29.97) == 107_892) // Drop frame skips numbers.
  #expect(Cut.frames("not a time", fps: 25) == nil)
}

@Test(arguments: [(23.976, 24000.0 / 1001), (25.0, 25.0), (29.97, 30000.0 / 1001)])
func countsSecondsAtTheExactRate(fps: Double, exact: Double) {
  #expect(abs(Cut.exact(fps) - exact) < 0.000001)
  let words = Cut.words([["10:00:00:00", "10:00:01:00", " Hello,"]], startTimecode: "10:00:00:00", fps: fps)
  #expect(words.first?.text == "Hello,")
  #expect(words.first?.start == 0)
  #expect(abs(words[0].end - fps.rounded() / exact) < 0.000001)
  // A minute in, the parts still land on the right frames.
  let later = Cut.Word(text: "x", start: 1440 / exact, end: 1500 / exact)
  #expect(Cut.keep([later], from: 0, to: 3000, fps: fps, padding: 0) == [Cut.Range(start: 1440, end: 1500)])
}

private func word(_ text: String, _ start: Double, _ end: Double) -> Cut.Word { Cut.Word(text: text, start: start, end: end) }

@Test func keepsSpeechAndDropsPauses() {
  let words = [word("Hello", 1, 1.5), word("(...)", 1.5, 3), word("there", 3, 3.5)]
  #expect(Cut.keep(words, from: 0, to: 100, fps: 25) == [Cut.Range(start: 21, end: 42), Cut.Range(start: 71, end: 92)])
  // A short gap is not a pause.
  #expect(Cut.keep([word("a", 1, 1.5), word("b", 2, 2.5)], from: 0, to: 100, fps: 25).count == 1)
  // Never outside the part of the file that is on the timeline.
  #expect(Cut.keep(words, from: 30, to: 80, fps: 25) == [Cut.Range(start: 30, end: 42), Cut.Range(start: 71, end: 80)])
  // Nothing was said: leave the clip alone.
  #expect(Cut.keep([word("(...)", 0, 4)], from: 0, to: 100, fps: 25) == [Cut.Range(start: 0, end: 100)])
}

@Test func removesUmsWhenAsked() {
  let words = [word("So", 1, 1.4), word("Um,", 1.4, 1.8), word("yes", 1.8, 2.2)]
  #expect(Cut.keep(words, from: 0, to: 100, fps: 25).count == 1)
  #expect(Cut.keep(words, from: 0, to: 100, fps: 25, fillers: true) == [Cut.Range(start: 21, end: 35), Cut.Range(start: 45, end: 59)])
}

@Test @MainActor func exportsNeverOverwrite() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: folder) }
  #expect(Video.file("Pongal / reel.mp4", in: folder).lastPathComponent == "Pongal - reel.mp4")
  #expect(Video.file("..", in: folder).lastPathComponent == "Unstuck export.mp4")
  try Data().write(to: folder.appendingPathComponent("Reel.mp4"))
  #expect(Video.file("Reel", in: folder).lastPathComponent == "Reel 2.mp4")
  #expect(Cut.clock(190) == "3:10")
}

@Test @MainActor func aNoIsNotAskedAgain() async throws {
  let ui = FakeUI(["no"]), count = Count([export])
  #expect(try await agent(ui, count).run("export it").reply == "All right, I did not do it.")
  #expect(ui.asked.count == 1)
  #expect(count.runs == 0)
}

@Test @MainActor func aSecondPartIsNotDroppedAfterASum() async throws {
  let pressed = Count([
    Move(steps: [], actions: [Action(tool: "press", value: "Equals")]),
    Move(steps: [], actions: [Action(tool: "done", value: "Written.")]),
  ])
  let press = Tool(name: "press", help: "", run: { _, _ in pressed.runs += 1; return "Pressed." })
  let agent = Agent(ui: FakeUI([]), world: { ([press], "") }, decide: { _, _, _, _ in pressed.moves.removeFirst() })
  #expect(try await agent.run("Calculate 25 times 4, then write it in Notes").reply == "Written.")
}

@Test func knowsWhenATaskHasASecondPart() {
  for two in ["Calculate 25 times 4, then write it in Notes", "Write a poem in TextEdit and save it",
              "Add 2 and 3 and then tell me", "Design a poster, after that export it",
              "Open the calculator and add 1 and 2 and write it in TextEdit", "Calculate 5 times 5, put it in a note"] {
    #expect(Agent.hasSecondPart(two), "\(two)")
  }
  for one in ["Open the calculator and calculate 25 times 4 plus 68.", "Add 1250 and 375",
              "Open TextEdit and write a short poem about love and AI in a new document.",
              "Design an Instagram poster for our Pongal event, orange and blue.",
              "Open Figma and make a new file."] {
    #expect(!Agent.hasSecondPart(one), "\(one)")
  }
}

@Test @MainActor func aFailedActionMeansTheTaskIsNotFinished() async throws {
  let count = Count([Move(steps: [], actions: [Action(tool: "add_captions")]), done])
  let captions = Tool(name: "add_captions", help: "", run: { _, _ in throw Sarvam.Failure("Resolve made no captions.") })
  let agent = Agent(ui: FakeUI([]), world: { ([captions], "") }, decide: { _, _, _, _ in count.moves.removeFirst() })
  let result = try await agent.run("Add captions")
  #expect(!result.finished)
  #expect(result.reply == "Not all of it is done. Resolve made no captions.")
}

@Test @MainActor func doneWithNothingDoneIsNotFinished() async throws {
  let result = try await agent(FakeUI([]), Count([Move(steps: [], actions: [Action(tool: "done", value: "I cannot book flights.")])])).run("Book a flight")
  #expect(result == Agent.Result(finished: false, reply: "I cannot book flights."))
}

@Test @MainActor func losingItsPlaceIsNotFinishingWhenMoreWasAsked() async throws {
  let open = Move(steps: [], actions: [Action(tool: "open_app", value: "Notes")])
  let count = Count([open, open, open])
  let tool = Tool(name: "open_app", help: "", run: { _, _ in "Opened Notes." })
  let agent = Agent(ui: FakeUI([]), world: { ([tool], "") }, decide: { _, _, _, _ in count.moves.removeFirst() })
  let result = try await agent.run("Open Notes and write hello")
  #expect(result == Agent.Result(finished: false, reply: "I opened Notes, but I am not sure the rest is done."))
}

@Test func theThreadStaysBentWhenNotFinished() {
  let steps = [Step(title: "Open it", done: true), Step(title: "Write it", done: true)]
  #expect(Model.shown(steps, finished: true).map(\.done) == [true, true])
  #expect(Model.shown(steps, finished: false).map(\.done) == [true, false])
  #expect(Model.shown([Step(title: "A", done: false)], finished: true).map(\.done) == [true])
}

private let exportQuestion = "Export “Test clip.mp4” to Movies, Unstuck Exports?"

@Test(arguments: ["Yes, export it", "Yes, do that", "Okay, go ahead", "Yeah, sure", "Please do it",
                  "Yes, please export the clip.", "Sure, go ahead and export it", "OK, export to Movies"])
func aNaturalYesCounts(answer: String) {
  #expect(Safety.isYes(answer, to: exportQuestion))
}

@Test(arguments: ["Yes, but wait", "Okay, not now", "Yes, don't", "Sure, maybe", "Yes, if it is ready", "OK, export it later",
                  "Yes, delete it", "Okay, what is it?", "Export it", "I said yes to them", "yes no", "Please don't do it",
                  "Yes, it isn't ready", "ok?"])
func anUnsureAnswerIsNotAYes(answer: String) {
  #expect(!Safety.isYes(answer, to: exportQuestion))
}

@Test @MainActor func aNaturalYesRunsTheRiskyTool() async throws {
  let count = Count([export, done])
  _ = try await agent(FakeUI(["Yes, export it"]), count).run("export it")
  #expect(count.runs == 1)
}

@Test @MainActor func theScreenIsReadAgainBeforeTypingIntoAnAppJustOpened() async throws {
  var turns = 0, typed: [Int] = []
  let open = Tool(name: "open_app", help: "", run: { _, _ in "Opened TextEdit." })
  let type = Tool(name: "type", help: "", run: { _, _ in typed.append(turns); return "Typed." })
  let agent = Agent(ui: FakeUI([]), world: { turns += 1; return ([open, type], "") }, decide: { _, _, _, _ in
    switch turns {
    case 1: Move(steps: [], actions: [Action(tool: "open_app", value: "TextEdit"), Action(tool: "type", value: "100")])
    case 2: Move(steps: [], actions: [Action(tool: "type", value: "100")])
    default: Move(steps: [], actions: [Action(tool: "done", value: "Written.")])
    }
  })
  let result = try await agent.run("Open TextEdit and write 100")
  #expect(typed == [2])
  #expect(result.finished)
}

@Test @MainActor func theSameWordsAreNotTypedTwiceInOnePlace() async throws {
  var typed: [String] = []
  let type = Tool(name: "type", help: "", run: { value, _ in typed.append(value ?? ""); return "Typed." })
  let press = Tool(name: "press", help: "", run: { _, _ in "Pressed." })
  let words = Move(steps: [], actions: [Action(tool: "type", value: "100")])
  let count = Count([words, words, words, Move(steps: [], actions: [Action(tool: "done", value: "Written.")])])
  let agent = Agent(ui: FakeUI([]), world: { ([type, press], "") }, decide: { _, log, _, _ in count.logs.append(log); return count.moves.removeFirst() })
  #expect(try await agent.run("Write 100").finished)
  #expect(typed == ["100"])
  #expect(count.logs.last?.last?.hasPrefix("Already typed") == true)

  // After a press the cursor may be somewhere else, so the same words may be wanted again.
  typed = []
  let again = Count([words, Move(steps: [], actions: [Action(tool: "press", value: "Subject")]), words,
                     Move(steps: [], actions: [Action(tool: "done", value: "Written.")])])
  let second = Agent(ui: FakeUI([]), world: { ([type, press], "") }, decide: { _, _, _, _ in again.moves.removeFirst() })
  _ = try await second.run("Write 100 twice")
  #expect(typed == ["100", "100"])
}
