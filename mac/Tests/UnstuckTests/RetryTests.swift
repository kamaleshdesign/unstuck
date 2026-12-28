import Foundation
import Synchronization
import Testing
@testable import Unstuck

/// Answers each call with the next status, or a timeout for 0. The last one repeats.
private final class Server: Sendable {
  private let state: Mutex<(left: [Int], calls: Int, waits: [Duration])>
  let after: String?
  init(_ statuses: [Int], retryAfter: String? = nil) { state = Mutex((statuses, 0, [])); after = retryAfter }
  var calls: Int { state.withLock { $0.calls } }
  var waits: [Duration] { state.withLock { $0.waits } }

  func send() async throws -> [String: Any] {
    try await Sarvam.send(
      URLRequest(url: URL(string: "https://api.sarvam.ai/test")!),
      fetch: { [self] request in
        let status = state.withLock { state in
          state.calls += 1
          return state.left.count > 1 ? state.left.removeFirst() : state.left[0]
        }
        if status == 0 { throw URLError(.timedOut) }
        let headers = after.map { ["Retry-After": $0] }
        return (Data(#"{"ok":true}"#.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: headers)!)
      },
      wait: { [self] time in state.withLock { $0.waits.append(time) } })
  }
}

@Test(arguments: [429, 500, 502, 503, 0])
func aPassingFaultIsTriedAgain(status: Int) async throws {
  let server = Server([status, status, 200])
  #expect(try await server.send()["ok"] as? Bool == true)
  #expect(server.calls == 3)
  #expect(server.waits == [.seconds(1), .seconds(3)])
}

@Test func itGivesUpAfterTwoMoreTries() async {
  let server = Server([503])
  await #expect(throws: Sarvam.Failure.self) { _ = try await server.send() }
  #expect(server.calls == 3)
}

@Test func waitsAsLongAsTheServerAsks() async throws {
  let server = Server([429, 200], retryAfter: "7")
  _ = try await server.send()
  #expect(server.waits == [.seconds(7)])
}

@Test(arguments: [400, 401, 402, 403])
func aRefusalIsNeverTriedAgain(status: Int) async {
  let server = Server([status])
  await #expect(throws: Sarvam.Failure.self) { _ = try await server.send() }
  #expect(server.calls == 1)
}

@Test @MainActor func aVoiceThatFailsDoesNotFailTheTask() async throws {
  var said: [String] = []
  try await Model.voice({ throw Sarvam.Failure("Bulbul sent no sound.") }, else: { said.append("mac") })
  #expect(said == ["mac"])
  // Even with no voice at all the task goes on: the words stay on the screen.
  try await Model.voice({ throw URLError(.notConnectedToInternet) }, else: { throw Sarvam.Failure("no") })
  try await Model.voice({ said.append("bulbul") }, else: { said.append("never") })
  #expect(said == ["mac", "bulbul"])
}

@Test @MainActor func stoppingStillStopsTheVoice() async {
  var fellBack = false
  await #expect(throws: CancellationError.self) {
    try await Model.voice({ throw CancellationError() }, else: { fellBack = true })
  }
  #expect(!fellBack)
}

@Test @MainActor func peopleGetLongerWhenTheyMayNotBeDone() {
  // Indian languages arrive in English letters.
  for words in ["enakku oru poster venum", "mujhe ek nayi file banao abhi", "இந்த வீடியோவை எடிட் செய்ய வேண்டும்"] {
    #expect(Model.pause(after: words) == .milliseconds(2200), "\(words)")
  }
  for words in ["Open the", "Cut it", "I want to"] { #expect(Model.pause(after: words) == .milliseconds(2800), "\(words)") }
  for words in ["Cut the silences and add captions", "Design an Instagram poster for our Pongal event",
                "Open DaVinci Resolve and export the timeline"] {
    #expect(Model.pause(after: words) == .milliseconds(1500), "\(words)")
  }
  // Stop, yes and no are whole sentences.
  for words in ["Stop", "yes", "Yeah, sure", "No."] { #expect(Model.pause(after: words) == .milliseconds(1500), "\(words)") }
}

@Test @MainActor func goesOnAsSoonAsResolveAnswers() async throws {
  var asked = 0, waited: [Duration] = []
  try await AppTools.until({ asked += 1; return asked == 3 }, wait: { waited.append($0) })
  #expect(asked == 3 && waited == [.seconds(1), .seconds(1)])

  asked = 0; waited = []
  try await AppTools.until({ asked += 1; return true }, wait: { waited.append($0) })
  #expect(asked == 1 && waited.isEmpty)

  asked = 0; waited = []
  try await AppTools.until({ asked += 1; return false }, wait: { waited.append($0) })
  #expect(asked == 41 && waited.count == 40)
}

@Test func aNewJobAnsweredWith201IsASuccess() async throws {
  #expect(try await Server([201]).send()["ok"] as? Bool == true)
}
