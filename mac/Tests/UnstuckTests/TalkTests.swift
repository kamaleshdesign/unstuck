import Foundation
import Testing
@testable import Unstuck

@Test func knowsWhenAskedToTalkItThrough() {
  #expect(TalkItThrough.mentioned("Talk it through with me.") && TalkItThrough.mentioned("can you talk me through this"))
  #expect(!TalkItThrough.mentioned("Write that we will talk tomorrow"))
}

@Test func readsTheStepTheCoachNames() {
  #expect(TalkItThrough.step("Good. Your first step is: open the portfolio file. Bye!") == "open the portfolio file")
  #expect(TalkItThrough.step("What makes it hard?") == nil && TalkItThrough.step("Your first step is:") == nil)
}

@Test func readsTheAgentsMessages() {
  #expect(TalkItThrough.read(#"{"type":"server.system.ping","event_id":4}"#) == .ping(4))
  #expect(TalkItThrough.read(#"{"type":"server.action.interaction_end"}"#) == .ended)
  #expect(TalkItThrough.read(#"{"type":"server.media.audio_chunk","audio_base64":"AAAA"}"#) == .audio(Data([0, 0, 0])))
  #expect(TalkItThrough.read(#"{"type":"server.event.transcription","role":"user","content":"hi"}"#) == .said(role: "user", text: "hi"))
  #expect(TalkItThrough.read("not json") == nil)
}

@Test func buildsTheAddressWithoutPuttingTheKeyInIt() {
  let agent = TalkItThrough.Agent(app: "a-1", org: "o", workspace: "w")
  let request = TalkItThrough.request(agent, key: "secret")
  #expect(request.url?.absoluteString == "https://apps.sarvam.ai/api/app-runtime/orgs/o/workspaces/w/apps/a-1/url?interaction_type=call")
  #expect(request.value(forHTTPHeaderField: "X-API-Key") == "secret")
  #expect(TalkItThrough.socket("wss://x/y?t=1")?.absoluteString.contains("input_sample_rate=16000") == true)
  #expect(TalkItThrough.socket("https://x/y") == nil)
}

@Test func refusesAnIdThatIsNotOne() {
  let store = UserDefaults(suiteName: "talk-test")!
  store.set("a/../b", forKey: "voiceAgentApp"); store.set("o", forKey: "voiceAgentOrg"); store.set("w", forKey: "voiceAgentWorkspace")
  #expect(TalkItThrough.Agent.saved(store) == nil)
  store.set("app-1", forKey: "voiceAgentApp")
  #expect(TalkItThrough.Agent.saved(store)?.app == "app-1")
  store.removePersistentDomain(forName: "talk-test")
}

@Test @MainActor func aFailedCallEndsAsAFailure() async {
  let tool = TalkItThrough.tool(talk: { throw Sarvam.Failure("Sarvam refused the voice agent key.") }, ask: { _ in "no" }, start: { _ in })
  await #expect(throws: Sarvam.Failure.self) { _ = try await tool.run(nil, nil) }
}

@Test @MainActor func theStepStartsOnlyAfterAYes() async throws {
  var started: [String] = []
  for answer in ["no", "yes"] {
    let tool = TalkItThrough.tool(talk: { "open the file" }, ask: { _ in answer }, start: { started.append($0) })
    _ = try await tool.run(nil, nil)
  }
  #expect(started == ["open the file"])
}
