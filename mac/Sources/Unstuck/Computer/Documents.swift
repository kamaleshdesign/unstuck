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

  /// Where a letter or bill is likely to be.
  static func files(_ kinds: Set<String> = Set(types.keys)) -> [URL] {
    let found = ["Downloads", "Desktop", "Documents"].flatMap { folder -> [URL] in
      let url = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(folder)
      return (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles)) ?? []
    }
    func date(_ url: URL) -> Date { (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
    return found.filter { kinds.contains($0.pathExtension.lowercased()) }.map { ($0, date($0)) }.sorted { $0.1 > $1.1 }.map(\.0)
  }

  /// The file whose name holds most of the words said. `files` come newest first, and the newest of equals wins.
  /// Words that name nothing never pick a file: it would leave the Mac.
  static func find(_ words: String?, in files: [URL], types kinds: Set<String> = Set(types.keys)) -> URL? {
    let empty: Set = ["the", "this", "that", "my", "a", "an", "of", "to", "for", "file", "document", "pdf", "read", "me", "latest", "new", "open"]
    let said = (words ?? "").lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !empty.contains($0) }
    var best: (url: URL, count: Int)?
    for url in files where kinds.contains(url.pathExtension.lowercased()) {
      let name = url.deletingPathExtension().lastPathComponent.lowercased()
      let count = said.filter { name.contains($0) }.count
      if count > (best?.count ?? 0) { best = (url, count) }
    }
    return best?.url
  }

  /// Who, what and by when, in words for the person.
  static func summary(_ letter: Letter) -> String {
    func end(_ text: String) -> String { text.hasSuffix(".") ? text : text + "." }
    var parts = [end((letter.what ?? "A document") + (letter.sender.map { " from \($0)" } ?? ""))]
    if let amount = letter.amount { parts.append(end("Amount: \(amount)")) }
    parts.append(letter.due.map { end("Last date: \($0)") } ?? "I did not find a last date.")
    parts.append(letter.mustDo.map { end("What to do: \($0)") } ?? "I did not find what to do.")
    return parts.joined(separator: " ")
  }

  /// A date as letters print it, day before month.
  static func date(_ printed: String) -> Date? {
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.isLenient = false
    let text = printed.trimmingCharacters(in: .whitespaces)
    for shape in ["d MMMM yyyy", "d MMM yyyy", "d-MMM-yyyy", "MMMM d, yyyy", "yyyy-MM-dd", "d/M/yyyy", "d-M-yyyy", "d.M.yyyy"] {
      format.dateFormat = shape
      // A two-digit year would be read as the year 26.
      if let date = format.date(from: text), Calendar.current.component(.year, from: date) > 2000 { return date }
    }
    return nil
  }

  /// 9 AM the day before the last date, or on the day itself when that has passed.
  static func remindAt(_ due: Date, now: Date) -> Date? {
    let calendar = Calendar.current
    return [-1, 0].lazy.compactMap { days in
      calendar.date(byAdding: .day, value: days, to: due).flatMap { calendar.date(bySettingHour: 9, minute: 0, second: 0, of: $0) }
    }.first { $0 > now }
  }

  /// "What do I have to do about this bill?" The file is sent only after a yes to its name, and a
  /// reminder is set only after a second clear yes.
  @MainActor static func tool(
    files: [URL],
    read: @escaping @MainActor @Sendable (URL) async throws -> Letter,
    ask: @escaping @MainActor @Sendable (String) async throws -> String,
    remind: @escaping @MainActor @Sendable (String, Date) async throws -> Void,
    now: @escaping @MainActor @Sendable () -> Date = { Date() }
  ) -> Tool {
    /// The file named in the question. Nothing else is sent.
    @MainActor final class Asked { var file: URL? }
    let asked = Asked()
    return Tool(
      name: "read_document",
      help: "reads a letter or bill file and tells the person who sent it, what they must do and by when, and offers a reminder. value is the words that name the file, such as electricity bill.",
      confirm: { value in
        asked.file = find(value, in: files)
        return asked.file.map { "Send \($0.lastPathComponent) to Sarvam to read it?" }
      },
      run: { value, _ in
        guard let file = find(value, in: files), file == asked.file else {
          throw Sarvam.Failure("I could not find a file with those words in Downloads, Desktop or Documents. Say part of its name.")
        }
        let letter = try await read(file)
        let summary = summary(letter)
        guard let due = letter.due.flatMap(date), let when = remindAt(due, now: now()) else { return summary }
        let spoken = Reminders.spoken(when, now: now())
        let question = "\(summary) Shall I remind you? \(spoken)."
        guard Safety.isYes(try await ask(question), to: question) else { return summary }
        let what = [letter.what ?? "Document", letter.sender.map { "from \($0)" }].compactMap { $0 }.joined(separator: " ")
        try await remind("\(what), last date \(letter.due ?? "")", when)
        return "\(summary) I set the reminder."
      })
  }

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
