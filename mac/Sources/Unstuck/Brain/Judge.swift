import Foundation
import os

/// Asks Sarvam Prism what kind of task this is, and whether every part of it is done.
/// Prism only answers questions. It never gives permission: yes and no stay in Safety.
enum Judge {
  struct Verdict: Equatable, Sendable {
    var kind: String
    /// The probability of that kind, 0 to 1.
    var kindChance: Double
    /// The probability that every part is done, 0 to 1.
    var finished: Double
  }

  static let kinds = [
    "apps": "Open or close an app, or press, type or calculate something in one",
    "video": "Edit, caption, resize or export a video",
    "design": "Make or change a poster, screen or other design",
    "document": "Read or understand a letter, bill, form or other file",
    "dictation": "Write down exactly the words the person says next",
    "reminder": "Set a reminder or a calendar event",
    "not_a_task": "Talk that asks for nothing to be done, such as chat between other people",
  ]

  /// The tools each kind of task needs, besides opening an app. Kinds with no tool yet are not listed.
  private static let groups: [String: Set<String>] = [
    "apps": ["look", "point", "press", "type", "scroll", "open_website", "open_file", "research"],
    "video": ["import_video", "cut_silences", "make_vertical", "add_captions", "export", "dub_video"],
    "dictation": ["take_dictation", "look"],
    "document": ["read_document", "open_file", "research"],
    "reminder": ["set_reminder", "add_event"],
    "design": ["connect_figma", "design", "change_design"],
  ]

  /// Fewer tools, fewer wrong picks. All stay when none of the kind's own can be used.
  static func narrow(_ tools: [Tool], to kind: String?) -> [Tool] {
    guard let group = kind.flatMap({ groups[$0] }), tools.contains(where: { group.contains($0.name) }) else { return tools }
    // Research can be about anything, so a task about Figma or a video keeps it too.
    return tools.filter { group.contains($0.name) || $0.name == "open_app" || $0.name == "close_app" || $0.name == "research" }
  }

  /// Sure enough that nothing was asked, so the bar closes without a fuss.
  static func isChatter(_ verdict: Verdict?) -> Bool {
    verdict?.kind == "not_a_task" && (verdict?.kindChance ?? 0) >= 0.8
  }

  /// The verdict, or nil when Prism fails or takes over 2 seconds. The task goes on without it.
  static func ask(task: String, done: [String], key: String) async -> Verdict? {
    let answer = await within(.seconds(2)) { try await verdict(task: task, done: done, key: key) }
    if let answer {
      log.notice("Prism: \(answer.kind, privacy: .public) \(answer.kindChance, format: .fixed(precision: 2)), finished \(answer.finished, format: .fixed(precision: 2))")
    } else {
      log.notice("Prism gave no answer")
    }
    return answer
  }

  static func within<T: Sendable>(_ limit: Duration, _ work: @escaping @Sendable () async throws -> T) async -> T? {
    await withTaskGroup(of: T?.self) { group in
      group.addTask { try? await work() }
      group.addTask { try? await Task.sleep(for: limit); return nil }
      let first = await group.next() ?? nil
      group.cancelAll()
      return first
    }
  }

  static func body(task: String, done: [String]) -> [String: Any] {
    ["model": "sarvam-prism",
     "state": ["task": task, "done_so_far": done.isEmpty ? ["Nothing yet"] : done] as [String: Any],
     "questions": [
      "kind": ["type": "choice", "instructions": "What kind of task is this?", "criteria": kinds] as [String: Any],
      "finished": ["type": "noul", "instructions": "Has every part of the task been done? Only done_so_far counts as done."],
     ]]
  }

  static func read(_ reply: [String: Any]) -> Verdict? {
    guard let answers = reply["answers"] as? [String: Any],
          let kind = answers["kind"] as? [String: Any], let choice = kind["choice"] as? String,
          let chance = (kind["probabilities"] as? [String: Any])?[choice] as? Double,
          let finished = (answers["finished"] as? [String: Any])?["noul"] as? Double else { return nil }
    return Verdict(kind: choice, kindChance: chance, finished: finished)
  }

  static func verdict(task: String, done: [String], key: String) async throws -> Verdict {
    var request = Sarvam.request("/v2/systemone", key: key)
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: body(task: task, done: done))
    guard let verdict = read(try await Sarvam.send(request)) else { throw Sarvam.Failure("Prism sent an answer I could not read.") }
    return verdict
  }
}
