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
