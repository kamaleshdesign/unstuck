import Foundation
import Testing
@testable import Unstuck

private func json(_ text: String) throws -> [String: Any] {
  try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
}

@Test func asksDictateForCleanTextInTheSpokenLanguage() throws {
  let request = Dictate.request(Data("RIFF".utf8), key: "secret-key")
  #expect(request.url?.absoluteString == "https://api.sarvam.ai/v2/dictate")
  #expect(request.value(forHTTPHeaderField: "api-subscription-key") == "secret-key")
  let body = String(decoding: try #require(request.httpBody), as: UTF8.self)
  for part in ["name=\"language_code\"\r\n\r\nauto\r\n", "name=\"mode\"\r\n\r\ntranscribe\r\n",
               "name=\"style\"\r\n\r\n{\"preset\":\"clean\"}\r\n", "filename=\"speech.wav\"", "Content-Type: audio/wav\r\n\r\nRIFF\r\n"] {
    #expect(body.contains(part), "\(part)")
  }
  #expect(!body.contains("secret-key"))
}

@Test func readsWhatDictateWrote() throws {
  let clean = try json(#"{"text":" நாளைக்கு வருவேன். ","transcript":"ம்ம் நாளைக்கு வருவேன்","language_code":"ta-IN","degraded":null}"#)
  #expect(Dictate.read(clean) == Dictate.Result(text: "நாளைக்கு வருவேன்.", cleaned: true, language: "ta-IN"))
  #expect(Dictate.read(try json(#"{"text":"raw words","language_code":null,"degraded":"llm_timeout"}"#))
    == Dictate.Result(text: "raw words", cleaned: false, language: nil))
  #expect(Dictate.read(try json(#"{"error":{"code":"service_overloaded"}}"#)) == nil)
}

@MainActor private final class Desk {
  var place = true
  var reply = Dictate.Result(text: "நாளைக்கு வருவேன்.", cleaned: true, language: "ta-IN")
  var fails = false
  var listened = 0
  var typed: [String] = []
  var said: [String] = []

  func tool() -> Tool {
    Dictate.tool(
      hasPlace: { self.place }, question: { nil },
      listen: { self.listened += 1; return Data("RIFF".utf8) },
      clip: { _ in
        if self.fails { throw Sarvam.Failure("Sarvam is busy or your limit is reached. Try again in a moment.") }
        return self.reply
      },
      write: { self.typed.append($0) }, announce: { self.said.append($0) })
  }
}

@Test @MainActor func dictationTypesTheCleanWordsInTheirOwnLanguage() async throws {
  let desk = Desk()
  _ = try await desk.tool().run(nil, nil)
  #expect(desk.typed == ["நாளைக்கு வருவேன்."] && desk.said.isEmpty)
}

@Test @MainActor func dictationSaysWhenItCouldNotTidyTheWords() async throws {
  let desk = Desk()
  desk.reply = Dictate.Result(text: "um raw", cleaned: false, language: nil)
  _ = try await desk.tool().run(nil, nil)
  #expect(desk.typed == ["um raw"])
  #expect(desk.said == ["I typed it as I heard it. I could not clean it up."])
}

@Test @MainActor func dictationTypesNothingWhenItShouldNot() async {
  // No place for the words: do not even listen.
  let nowhere = Desk()
  nowhere.place = false
  await #expect(throws: Sarvam.Failure.self) { _ = try await nowhere.tool().run(nil, nil) }
  #expect(nowhere.listened == 0 && nowhere.typed.isEmpty)
  for text in ["", "Stop."] {
    let desk = Desk()
    desk.reply.text = text
    await #expect(throws: Sarvam.Failure.self) { _ = try await desk.tool().run(nil, nil) }
    #expect(desk.typed.isEmpty)
  }
  let down = Desk()
  down.fails = true
  await #expect(throws: Sarvam.Failure.self) { _ = try await down.tool().run(nil, nil) }
  #expect(down.typed.isEmpty)
}

@Test @MainActor func dictationEndsTheTaskAndIsAskedForOnce() async throws {
  final class Silent: AgentUI {
    func steps(_ steps: [Step]) {}
    func status(_ text: String) {}
    func ask(_ question: String) async throws -> String { "no" }
  }
  var runs = 0, turns = 0
  let take = Tool(name: "take_dictation", help: "", run: { _, _ in runs += 1; return "Typed what was said." })
  let open = Tool(name: "open_app", help: "", run: { _, _ in "Opened TextEdit." })
  let agent = Agent(ui: Silent(), world: { turns += 1; return ([open, take], "") }, decide: { _, _, _, _ in
    Move(steps: [], actions: turns == 1
      ? [Action(tool: "open_app", value: "TextEdit"), Action(tool: "take_dictation")] : [Action(tool: "take_dictation")])
  })
  let result = try await agent.run("Open TextEdit and take this down")
  // Not in the same turn as opening: the new app's screen is looked at first.
  #expect(result == Agent.Result(finished: true, reply: "Done. It is written on the screen."))
  #expect(runs == 1 && turns == 2)
}
