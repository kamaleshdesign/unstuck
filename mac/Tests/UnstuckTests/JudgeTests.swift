import Foundation
import Testing
@testable import Unstuck

/// The shape Prism answers with, as in its API reference. The numbers are from a real call.
private let sample = #"""
{"model":"sarvam-prism","answers":{
  "kind":{"type":"choice","choice":"apps","confidence":0.94,"probabilities":{"apps":0.95,"video":0.01}},
  "finished":{"type":"noul","noul":0.02}},
 "usage":{"input_tokens":190,"output_tokens":0}}
"""#

private func json(_ text: String) throws -> [String: Any] {
  try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
}

@Test func readsWhatPrismSays() throws {
  // The probability of the choice, not the confidence.
  #expect(Judge.read(try json(sample)) == Judge.Verdict(kind: "apps", kindChance: 0.95, finished: 0.02))
}

@Test func aFailedPrismCallGivesNoVerdict() throws {
  #expect(Judge.read(try json(#"{"error":{"message":"Model overloaded","code":"model_overloaded"}}"#)) == nil)
  #expect(Judge.read(try json(#"{"answers":{"finished":{"type":"noul","noul":0.9}}}"#)) == nil)
}

@Test func asksPrismBothQuestions() throws {
  let body = Judge.body(task: "Write 100", done: [])
  #expect(body["model"] as? String == "sarvam-prism")
  #expect((body["state"] as? [String: Any])?["done_so_far"] as? [String] == ["Nothing yet"])
  let questions = try #require(body["questions"] as? [String: [String: Any]])
  #expect(questions["finished"]?["type"] as? String == "noul")
  #expect((questions["kind"]?["criteria"] as? [String: String])?.keys.contains("not_a_task") == true)
  #expect(JSONSerialization.isValidJSONObject(body))
}

private final class Silent: AgentUI {
  func steps(_ steps: [Step]) {}
  func status(_ text: String) {}
  func ask(_ question: String) async throws -> String { "no" }
}

/// An agent whose Prism answers each `finished` question with the next number.
@MainActor private final class Run {
  var chances: [Double?]
  var moves: [Move]
  var asked: [[String]] = []
  var logs: [[String]] = []
  var offered: [[String]] = []
  init(_ moves: [Move], _ chances: [Double?]) { self.moves = moves; self.chances = chances }

  func run(_ goal: String, kind: String? = nil, tools: [String] = ["open_app", "press", "type"]) async throws -> Agent.Result {
    let made = tools.map { Tool(name: $0, help: "", run: { _, _ in "Done." }) }
    var agent = Agent(ui: Silent(), world: { (made, "") }, decide: { [unowned self] _, log, _, tools in
      logs.append(log)
      offered.append(tools.map(\.name))
      return moves.isEmpty ? Move(steps: [], actions: [Action(tool: "done", value: "OUT OF MOVES")]) : moves.removeFirst()
    })
    agent.kind = kind
    agent.judge = { [unowned self] _, done in
      asked.append(done)
      return (chances.isEmpty ? nil : chances.removeFirst()).map { Judge.Verdict(kind: "apps", kindChance: 0.9, finished: $0) }
    }
    return try await agent.run(goal)
  }
}

private let equals = Move(steps: [], actions: [Action(tool: "press", value: "Equals")])
private let words = Move(steps: [], actions: [Action(tool: "type", value: "100")])
private let ready = Move(steps: [], actions: [Action(tool: "done", value: "Ready.")])

@Test @MainActor func aSureYesEndsEvenATaskOfTwoParts() async throws {
  let run = Run([equals], [0.9])
  #expect(try await run.run("Calculate 1 plus 1, then tell me").finished)
  #expect(run.asked == [["Did: press Equals. Done."]])
}

@Test @MainActor func aSureNoGoesOnOnceMore() async throws {
  let run = Run([equals, words, ready], [0.1, nil, 0.95])
  #expect(try await run.run("Calculate 25 times 4") == Agent.Result(finished: true, reply: "Ready."))
  #expect(run.logs[1].last?.hasPrefix("Not finished yet") == true)
}

@Test @MainActor func doneIsNotTakenOnTrustButOnlyOneMoreRoundIsForced() async throws {
  let run = Run([words, ready, ready], [nil, 0.1, 0.1])
  let result = try await run.run("Write 100 and save it")
  #expect(result == Agent.Result(finished: false, reply: "I am not sure every part is done. Ready."))
}

@Test @MainActor func anUnsureOrSilentPrismChangesNothing() async throws {
  #expect(try await Run([equals], [nil]).run("Calculate 1 plus 1").finished)
  #expect(try await Run([equals], [0.5]).run("Calculate 1 plus 1").finished)
  #expect(try await Run([equals, ready], [0.5, nil]).run("Calculate 1 plus 1, then tell me").reply == "Ready.")
}

@Test @MainActor func aSureKindNarrowsTheTools() async throws {
  let all = ["open_app", "press", "type", "cut_silences", "design"]
  let run = Run([Move(steps: [], actions: [Action(tool: "cut_silences")]), ready, ready], [0.1, 0.9])
  _ = try await run.run("Cut it and save it", kind: "video", tools: all)
  #expect(run.offered[0] == ["open_app", "cut_silences"])
  // Prism said no: the narrowing may have been the reason, so everything is offered again.
  #expect(run.offered[2] == all)
}

@Test func narrowingNeverLeavesNothingToDoTheTaskWith() {
  let tools = ["open_app", "look", "design"].map { Tool(name: $0, help: "", run: { _, _ in "" }) }
  #expect(Judge.narrow(tools, to: "video").count == 3)
  #expect(Judge.narrow(tools, to: "reminder").count == 3)
  #expect(Judge.narrow(tools, to: nil).count == 3)
  #expect(Judge.narrow(tools, to: "design").map(\.name) == ["open_app", "design"])
}

@Test func onlySureChatterAfterTheWakePhraseIsIgnored() {
  #expect(Judge.isChatter(.init(kind: "not_a_task", kindChance: 0.8, finished: 0)))
  #expect(Judge.isChatter(.init(kind: "not_a_task", kindChance: 0.6, finished: 0)) == false)
  #expect(Judge.isChatter(.init(kind: "apps", kindChance: 0.99, finished: 0)) == false)
  #expect(Judge.isChatter(nil) == false)
}

@Test func givesUpOnPrismInTime() async {
  let start = ContinuousClock.now
  let none = await Judge.within(.milliseconds(100)) { try await Task.sleep(for: .seconds(30)); return 1 }
  #expect(none == nil && ContinuousClock.now - start < .seconds(5))
  #expect(await Judge.within(.seconds(1)) { 1 } == 1)
  #expect(await Judge.within(.seconds(1)) { () async throws -> Int in throw Sarvam.Failure("x") } == nil)
}

@Test @MainActor func aSureYesAfterTypingEndsTheTask() async throws {
  let run = Run([words], [0.98])
  #expect(try await run.run("Calculate 25 times 4, then write it in TextEdit") == Agent.Result(finished: true, reply: "Done. It is written on the screen."))
  // Without a sure yes a single typed line ends nothing, and uses up no extra round.
  let unsure = Run([words, ready], [0.1, nil])
  _ = try await unsure.run("Write 100 and save it")
  #expect(unsure.logs.count == 2 && unsure.logs[1].last?.hasPrefix("Did: type") == true)
}
