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
