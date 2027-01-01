import Foundation
import Testing
@testable import Unstuck

private final class Calls: @unchecked Sendable { var made: [String] = []; var saved: String?; var bodies: [[String: Any]] = [] }

private func server(_ calls: Calls, ending: String = "completed") -> Research.Send {
  { request in
    let path = request.url!.path()
    calls.made.append("\(request.httpMethod!) \(path)")
    calls.bodies.append(request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:])
    if path == "/v2/agents" { return ["id": "agent1"] }
    if path == "/v1/conversations" { return ["id": "talk1"] }
    if path == "/v1/responses" { return ["responseId": "r1"] }
    if path.hasSuffix("/status") { return ["status": ending] }
    if path.hasSuffix("/responses/r1") {
      return ["output": [["role": "user", "parts": [["type": "text", "text": "the question"]]],
                         ["role": "assistant", "parts": [["type": "tool-call"], ["type": "text", "text": "One. Two. [cite:496f4c80],[cite:4840a70c]"]]]]]
    }
    return [:]
  }
}

@Test func makesTheAgentOnceThenAsksAndReadsTheAnswer() async throws {
  let calls = Calls()
  let answer = try await Research.answer("courses", agent: nil, key: "k", save: { calls.saved = $0 }, send: server(calls), wait: {})
  #expect(answer == "One. Two." && calls.saved == "agent1")
  #expect(calls.made == ["POST /v2/agents", "POST /v2/agents/agent1/versions", "POST /v2/agents/agent1/deploy",
                         "POST /v1/conversations", "POST /v1/responses",
                         "GET /v1/conversations/talk1/responses/r1/status", "GET /v1/conversations/talk1/responses/r1"])
  // Only web search is on, and a turn is capped, so one question cannot run up a bill.
  let settings = try #require(calls.bodies[0]["settings"] as? [String: Any])
  let tools = try #require(settings["builtin_tools"] as? [String: Bool])
  #expect(tools.filter(\.value).map(\.key) == ["web_search"] && tools.count == 7)
  #expect((settings["limits"] as? [String: Int])?["max_tokens_per_turn"] == 30_000)
}

@Test func usesTheSavedAgentAndSaysWhenItFailed() async {
  let calls = Calls()
  await #expect(throws: Sarvam.Failure.self) {
    _ = try await Research.answer("x", agent: "agent9", key: "k", save: { _ in }, send: server(calls, ending: "failed"), wait: {})
  }
  #expect(calls.made.first == "POST /v1/conversations")
  let request = Research.request("/v1/conversations", key: "secret", body: [:])
  #expect(request.url?.host() == "chat.sarvamclaw.sarvam.ai")
  #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer secret")
  #expect(request.value(forHTTPHeaderField: "api-subscription-key") == nil)
  #expect(request.value(forHTTPHeaderField: "X-Panja-Origin") == "managed_agents")
}

@Test @MainActor func researchIsAskedAboutAndSavedWithoutLoggingIt() async throws {
  var wrote: [String] = []
  let tool = Research.tool(find: { _ in "Course A" }, save: { wrote.append($0); return "notes.txt" })
  #expect(tool.confirm("SwiftUI courses") == "Research “SwiftUI courses” with a Sarvam agent? It uses your credits.")
  let told = try await tool.run("SwiftUI courses", nil)
  #expect(wrote == ["SwiftUI courses\n\nCourse A\n"])
  // Words from the web stay out of what the model reads next.
  #expect(told == "Saved the research as notes.txt in Documents and opened it.")
}
