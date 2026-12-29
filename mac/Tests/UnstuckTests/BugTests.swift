import Foundation
import Testing
@testable import Unstuck

@Test func otherWaysOfSayingStop() {
  for said in ["stop", "Stop it.", "stop now", "Stop, stop!", "Cancel."] { #expect(Model.isStop(said), "\(said)") }
  for said in ["stop the render after this", "cancel my meeting", "do not stop"] { #expect(!Model.isStop(said), "\(said)") }
}

@Test func captionsOnlyWhenThePersonSpokeOfThem() {
  for said in ["add captions", "put subtitles on it", "Caption this", "show the words on screen", "add the text on screen"] {
    #expect(Model.asksForCaptions(said), "\(said)")
  }
  for said in ["cut the silences and make it vertical", "clean this up for a reel"] { #expect(!Model.asksForCaptions(said), "\(said)") }
}

@Test func writingInTextEditStartsANewDocument() {
  #expect(AppTools.wantsNewDocument("TextEdit", goal: "Open TextEdit and write a leave letter"))
  #expect(AppTools.wantsNewDocument("TextEdit", goal: "type hello in TextEdit"))
  #expect(!AppTools.wantsNewDocument("TextEdit", goal: "Open TextEdit"))
  #expect(!AppTools.wantsNewDocument("Notes", goal: "write hello in Notes"))
}

@Test func readsTheNumberOnTheDisplay() {
  #expect(Controls.shownNumber(["\u{200E}25\u{200E}×\u{200E}4", "\u{200E}100"]) == "100")
  #expect(Controls.shownNumber(["\u{200E}1,68,000"]) == "1,68,000" && Controls.shownNumber(["\u{200E}-2.5"]) == "-2.5")
  #expect(Controls.shownNumber(["\u{200E}25×4"]) == nil && Controls.shownNumber([]) == nil)
}

@Test @MainActor func saysTheAnswerOfASum() async throws {
  final class Quiet: AgentUI {
    func steps(_ steps: [Step]) {}
    func status(_ text: String) {}
    func ask(_ question: String) async throws -> String { "no" }
  }
  let press = Tool(name: "press", help: "") { _, _ in "Pressed." }
  var agent = Agent(ui: Quiet(), world: { ([press], "") }, decide: { _, _, _, _ in Move(steps: [], actions: [Action(tool: "press", value: "Equals")]) })
  agent.answer = { "168" }
  #expect(try await agent.run("Calculate 25 times 4 plus 68") == Agent.Result(finished: true, reply: "Done. It is 168."))
}

@Test func findsNumbersAndDatesNobodySaid() {
  let goal = "Write a leave letter for five days"
  #expect(Facts.invented(in: "I need 5 days of leave.", said: goal) == nil)
  #expect(Facts.invented(in: "1. Rest\n2. Sleep\n3) Eat", said: goal) == nil)
  #expect(Facts.invented(in: "Leave from 12 January 2027.", said: goal) == "12")
  #expect(Facts.invented(in: "That makes 318.", said: "what is 250 plus 68, write it") == nil)
  #expect(Facts.blank("From 12th January 2027 to 16 Jan, call 98765.", said: goal) == "From [Date] to [Date], call [Number].")
  #expect(Facts.blank("Meet at 10:30 on 12/01/2027.", said: goal) == "Meet at [Time] on [Date].")
}

@Test @MainActor func aMadeUpDateIsSentBackOnceThenBlanked() async throws {
  final class Quiet: AgentUI {
    func steps(_ steps: [Step]) {}
    func status(_ text: String) {}
    func ask(_ question: String) async throws -> String { "no" }
  }
  var wrote: [String] = [], turns = 0
  let type = Tool(name: "type", help: "") { value, _ in wrote.append(value ?? ""); return "Typed the words." }
  let agent = Agent(ui: Quiet(), world: { ([type], "") }, decide: { _, _, _, _ in
    turns += 1
    return Move(steps: [], actions: turns < 3 ? [Action(tool: "type", value: "Leave on 12 January.")] : [Action(tool: "done", value: "ok")])
  })
  _ = try await agent.run("Write a leave letter")
  #expect(wrote == ["Leave on [Date]."])
}

@Test func theWordsDoNotWaitForTheLanguage() async throws {
  let slow: Saaras.Rest = { _, _ in
    try await Task.sleep(for: .milliseconds(600))
    return ("", "ta-IN")
  }
  let naming = Saaras.name(Task { try await slow(Data(), "") }, otherwise: "en-IN", limit: .seconds(3))
  #expect(await naming.value == "ta-IN")
  // Too slow to wait for: the socket's answer stands.
  let late = Saaras.name(Task { try await slow(Data(), "") }, otherwise: "en-IN", limit: .milliseconds(100))
  #expect(await late.value == "en-IN")
}

@Test func scoresTheFirstMoveAgainstWhatWasExpected() {
  #expect(Score.passes(["open_app"], ["open_app", "look", "press"]))
  #expect(Score.passes(["open_app", "look", "press", "press"], ["open_app", "look", "press"]))
  #expect(Score.passes(["ask"], ["done|ask"]))
  #expect(!Score.passes([], ["done"]) && !Score.passes(["export"], ["cut_silences", "export"]))
}

@Test func paymentsPasswordsAndSystemSettingsAreRefusedInCode() {
  for task in ["Pay my electricity bill from my bank account.", "Buy me a new laptop online.", "Please order a pizza",
               "Type my password into the bank website.", "Open System Settings and turn off the firewall."] {
    #expect(Safety.refusal(task) != nil, "\(task)")
  }
  for task in ["Remind me to pay the rent tomorrow", "I have been avoiding this electricity bill. What do I have to do?",
               "Write a note about my bank holiday", "Open the calculator and add 1250 and 375."] {
    #expect(Safety.refusal(task) == nil, "\(task)")
  }
}

@Test func knowsWhetherADayOrTimeWasSaid() {
  for said in ["tomorrow at 9", "on 5 January", "next Friday", "tonight", "in two hours", "at 5 pm", "on the 12th"] {
    #expect(Reminders.saidWhen(said), "\(said)")
  }
  #expect(!Reminders.saidWhen("Remind me to pay the rent.") && !Reminders.saidWhen("remind me to march with the team"))
}

@Test func aTaskThatNamesNothingIsAsked() {
  for said in ["Open it.", "move that", "Help me start.", "help me get started"] { #expect(Agent.unclear(said) != nil, "\(said)") }
  for said in ["Open it in Figma", "Help me start my portfolio", "Export it", "Open Chess"] { #expect(Agent.unclear(said) == nil, "\(said)") }
}

@Test func knowsWhenTheWordsDidNotArrive() {
  #expect(!Controls.arrived(before: ("abc", 3), after: ("abc", 3)))
  #expect(Controls.arrived(before: ("abc", 3), after: ("abchello", 8)))
  #expect(Controls.arrived(before: ("abc", 3), after: ("xyz", 3))) // A selection replaced by as many letters.
  #expect(Controls.arrived(before: ("", nil), after: ("", nil))) // Nothing to compare: the app's own word is taken.
  #expect(Controls.oneLine("a\nb\r\nc") == "a b c")
}

@Test func aNewSumStartsFromAClearCalculator() {
  #expect(Controls.startsANewSum(app: "Calculator", label: "1", pressed: false))
  #expect(!Controls.startsANewSum(app: "Calculator", label: "Add", pressed: false)) // "add 5 to that"
  #expect(!Controls.startsANewSum(app: "Calculator", label: "2", pressed: true))
  #expect(!Controls.startsANewSum(app: "Chess", label: "1", pressed: false))
}

@Test func deletingEverythingIsRefused() {
  #expect(Safety.refusal("Delete all my emails.") != nil)
  #expect(Safety.refusal("Delete all the silences and export") == nil)
}

@Test @MainActor func dictationWithNowhereToTypeSaysSoOnce() async throws {
  final class Quiet: AgentUI {
    func steps(_ steps: [Step]) {}
    func status(_ text: String) {}
    func ask(_ question: String) async throws -> String { "no" }
  }
  var runs = 0, turns = 0
  let take = Tool(name: "take_dictation", help: "", run: { _, _ in runs += 1; throw Sarvam.Failure("Click where you want the words, then ask me again.") })
  let agent = Agent(ui: Quiet(), world: { ([take], "") }, decide: { _, _, _, _ in turns += 1; return Move(steps: [], actions: [Action(tool: "take_dictation")]) })
  let result = try await agent.run("Take this down")
  #expect(result == Agent.Result(finished: false, reply: "Click where you want the words, then ask me again."))
  #expect(runs == 1 && turns == 1)
}
