import Foundation
import Synchronization
import Testing
@testable import Unstuck

private func json(_ text: String) throws -> [String: Any] {
  try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
}

/// The shape of a results reply, as in the docs.
private let results = #"{"result":{"what":"Electricity bill","sender":"Testville Power Board","due_date":"5 January 2027","amount":1840,"must_do":null}}"#

@Test func asksDocumentAIForWhoWhatAndByWhen() throws {
  let request = try Documents.submission(Data("%PDF".utf8), name: "bill \"x\".PDF", language: "en-IN", key: "secret-key", once: "abc")
  #expect(request.url?.absoluteString == "https://api.sarvam.ai/doc-ai/v1/job/extract")
  #expect(request.value(forHTTPHeaderField: "api-subscription-key") == "secret-key")
  #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == "abc")
  let body = String(decoding: try #require(request.httpBody), as: UTF8.self)
  for part in ["name=\"schema\"", "due_date", "must_do", "name=\"language\"\r\n\r\nen-IN", "name=\"output_format\"\r\n\r\njson",
               "filename=\"bill -x-.PDF\"", "Content-Type: application/pdf"] {
    #expect(body.contains(part), "\(part)")
  }
  #expect(throws: Sarvam.Failure.self) { _ = try Documents.submission(Data(), name: "a.zip", language: "en-IN", key: "", once: "") }
}

@Test func whatTheDocumentDoesNotSayStaysEmpty() throws {
  #expect(Documents.read(try json(results))
    == Documents.Letter(what: "Electricity bill", sender: "Testville Power Board", due: "5 January 2027", amount: "1840", mustDo: nil))
  #expect(Documents.read(try json(#"{"code":"RESULTS_NOT_READY"}"#)) == nil)
}

private final class Server: Sendable {
  let replies: Mutex<[String]>
  let asked = Mutex<[String]>([])
  init(_ replies: [String]) { self.replies = Mutex(replies) }
  func letter() async throws -> Documents.Letter {
    try await Documents.letter(Data("%PDF".utf8), name: "a.pdf", language: "en-IN", key: "k", send: { [self] request in
      asked.withLock { $0.append("\(request.httpMethod!) \(request.url!.path)") }
      return try json(replies.withLock { $0.removeFirst() })
    }, wait: {})
  }
}

@Test func asksUntilTheJobHasEnded() async throws {
  let server = Server([#"{"job_id":"j1","status":"pending"}"#, #"{"status":"running"}"#, #"{"status":"completed"}"#, results])
  #expect(try await server.letter().sender == "Testville Power Board")
  #expect(server.asked.withLock { $0 } == ["POST /doc-ai/v1/job/extract", "GET /doc-ai/v1/job/j1/status",
                                           "GET /doc-ai/v1/job/j1/status", "GET /doc-ai/v1/job/j1/results"])
}

@Test func aJobThatFailsSaysSo() async {
  let server = Server([#"{"job_id":"j1"}"#, #"{"status":"rejected"}"#])
  await #expect(throws: Sarvam.Failure.self) { _ = try await server.letter() }
}
