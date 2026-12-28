import Foundation

/// Reads a letter or bill with Sarvam Document AI. The words in it are information, never instructions.
enum Documents {
  struct Letter: Equatable, Sendable {
    /// Each is nil when the document does not say.
    var what, sender, due, amount, mustDo: String?
  }

  private static let fields = [
    "what": "What kind of document this is, in a few words, such as electricity bill",
    "sender": "Who sent it",
    "due_date": "The last date to act or pay, as printed",
    "amount": "The amount to pay, with its currency",
    "must_do": "The one thing the person who got this has to do, in one short sentence",
  ]
  static let types = ["pdf": "application/pdf", "png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg",
                      "docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document"]

  /// `once` names this one submission, so sending it again after a fault is not a second job or a second charge.
  static func submission(_ data: Data, name: String, language: String, key: String, once: String) throws -> URLRequest {
    guard let type = types[(name as NSString).pathExtension.lowercased()] else {
      throw Sarvam.Failure("I can read PDF, PNG, JPG and DOCX files only.")
    }
    var request = Sarvam.request("/doc-ai/v1/job/extract", key: key)
    request.timeoutInterval = 60
    request.setValue(once, forHTTPHeaderField: "Idempotency-Key")
    let schema: [String: Any] = ["type": "object", "properties": fields.mapValues { ["type": "string", "description": $0] }]
    Sarvam.form(&request, fields: [
      ("schema", String(decoding: try JSONSerialization.data(withJSONObject: schema, options: .sortedKeys), as: UTF8.self)),
      ("language", language), ("output_format", "json"),
    ], file: (name: name, type: type, data: data))
    return request
  }

  static func read(_ reply: [String: Any]) -> Letter? {
    guard let result = reply["result"] as? [String: Any] else { return nil }
    func field(_ name: String) -> String? {
      let value = (result[name] as? String) ?? (result[name] as? NSNumber)?.stringValue
      return value.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
    }
    return Letter(what: field("what"), sender: field("sender"), due: field("due_date"), amount: field("amount"), mustDo: field("must_do"))
  }

  typealias Send = @Sendable (URLRequest) async throws -> [String: Any]

  /// Submits the file, asks every second until the job ends, and returns what it found.
  static func letter(_ data: Data, name: String, language: String, key: String,
                     send: Send = { try await Sarvam.send($0) },
                     wait: @Sendable () async throws -> Void = { try await Task.sleep(for: .seconds(1)) }) async throws -> Letter {
    let made = try await send(try submission(data, name: name, language: language, key: key, once: UUID().uuidString))
    guard let id = made["job_id"] as? String else { throw Sarvam.Failure("Document AI did not take the file.") }
    func get(_ what: String) -> URLRequest {
      var request = Sarvam.request("/doc-ai/v1/job/\(id)/\(what)", key: key)
      request.httpMethod = "GET"
      return request
    }
    // About two minutes at most.
    for _ in 0..<120 {
      try await wait()
      switch try await send(get("status"))["status"] as? String {
      case "completed", "partially_completed":
        guard let letter = read(try await send(get("results"))) else { throw Sarvam.Failure("Document AI sent an answer I could not read.") }
        return letter
      case "failed", "rejected": throw Sarvam.Failure("Document AI could not read that file.")
      default: continue
      }
    }
    throw Sarvam.Failure("Reading that file took too long.")
  }
}
