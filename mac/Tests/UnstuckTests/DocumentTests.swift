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

private let folder = URL(fileURLWithPath: "/tmp/docs")
private func file(_ name: String) -> URL { folder.appendingPathComponent(name) }

@Test func findsTheFileByTheWordsSaidNewestFirst() {
  let files = [file("electricity-bill-jan.pdf"), file("Electricity Bill old.pdf"), file("water bill.pdf"), file("notes.txt")]
  #expect(Documents.find("this electricity bill", in: files) == files[0])
  #expect(Documents.find("the water bill", in: files) == files[2])
  #expect(Documents.find("my passport", in: files) == nil)
  // Words that name no file never pick one.
  #expect(Documents.find("this document", in: files) == nil)
  #expect(Documents.find(nil, in: files) == nil)
}

private let letter = Documents.Letter(what: "Electricity bill", sender: "Testville Power Board", due: "5 January 2027",
                                      amount: "Rs. 1,840.00", mustDo: "Pay at a counter.")

@Test func saysWhoWhatAndByWhen() {
  #expect(Documents.summary(letter) == "Electricity bill from Testville Power Board. Amount: Rs. 1,840.00. Last date: 5 January 2027. What to do: Pay at a counter.")
  let empty = Documents.summary(Documents.Letter())
  #expect(empty.contains("I did not find a last date") && empty.contains("I did not find what to do"))
}

@MainActor private final class Reading {
  var sent: [URL] = []
  var asked: [String] = []
  var reminders: [(String, Date)] = []
  var answer = "yes"

  func tool() -> Tool {
    Documents.tool(
      files: [file("electricity-bill.pdf")],
      read: { self.sent.append($0); return letter },
      ask: { self.asked.append($0); return self.answer },
      remind: { self.reminders.append(($0, $1)) }, now: { Date(timeIntervalSince1970: 1_798_000_000) })
  }
}

@Test @MainActor func asksBeforeTheFileLeavesTheMac() async throws {
  let reading = Reading(), tool = reading.tool()
  #expect(tool.confirm("electricity bill") == "Send electricity-bill.pdf to Sarvam to read it?")
  let said = try await tool.run("electricity bill", nil)
  #expect(reading.sent == [file("electricity-bill.pdf")])
  #expect(said.hasPrefix("Electricity bill from Testville Power Board.") && said.hasSuffix("I set the reminder."))
  #expect(reading.asked.count == 1 && reading.reminders.count == 1)
}

@Test @MainActor func aFileNobodyWasAskedAboutIsNeverSent() async {
  let reading = Reading()
  await #expect(throws: Sarvam.Failure.self) { _ = try await reading.tool().run("electricity bill", nil) }
  #expect(reading.sent.isEmpty)
  #expect(reading.tool().confirm("passport") == nil)
}

@Test @MainActor func onlyAClearYesSetsTheReminder() async throws {
  for answer in ["no", "maybe later", ""] {
    let reading = Reading(), tool = reading.tool()
    reading.answer = answer
    _ = tool.confirm("electricity bill")
    let said = try await tool.run("electricity bill", nil)
    #expect(reading.reminders.isEmpty && !said.contains("I set the reminder"))
  }
}

@Test @MainActor func readingADocumentEndsTheTaskWithWhatItSays() async throws {
  final class Yes: AgentUI {
    func steps(_ steps: [Step]) {}
    func status(_ text: String) {}
    func ask(_ question: String) async throws -> String { "yes" }
  }
  var turns = 0
  let tool = Tool(name: "read_document", help: "", confirm: { _ in "Send it?" }, run: { _, _ in "A bill from Testville." })
  let agent = Agent(ui: Yes(), world: { ([tool], "") }, decide: { _, _, _, _ in turns += 1; return Move(steps: [], actions: [Action(tool: "read_document", value: "bill")]) })
  let result = try await agent.run("I have been avoiding this electricity bill. What do I have to do?")
  #expect(result == Agent.Result(finished: true, reply: "A bill from Testville.") && turns == 1)
}

@Test @MainActor func aNoToSendingEndsTheTaskThere() async throws {
  final class No: AgentUI {
    func steps(_ steps: [Step]) {}
    func status(_ text: String) {}
    func ask(_ question: String) async throws -> String { "no" }
  }
  var turns = 0, ran = 0
  let tool = Tool(name: "read_document", help: "", confirm: { _ in "Send it?" }, run: { _, _ in ran += 1; return "" })
  let agent = Agent(ui: No(), world: { ([tool], "") }, decide: { _, _, _, _ in turns += 1; return Move(steps: [], actions: [Action(tool: "read_document", value: "bill")]) })
  let result = try await agent.run("What do I do about this bill?")
  #expect(result == Agent.Result(finished: false, reply: "All right, I did not send the file."))
  #expect(turns == 1 && ran == 0)
}
