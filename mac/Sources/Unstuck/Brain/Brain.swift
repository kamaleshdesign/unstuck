import Foundation

/// Asks Sarvam-105B what the person wants. It can choose apps to open, and ask for a new file in them.
enum Brain {
  struct Open: Equatable, Sendable { var app: String; var newFile: Bool }
  struct Move: Equatable, Sendable { var open: [Open]; var reply: String }

  static func system(apps: [String]) -> String {
    """
    You are Unstuck. A person speaks a task and you choose which apps on their Mac to open. Return JSON only.
    The words come from speech recognition and are often misheard, so match by sound: \
    "pigma" is Figma, "dev and series all" or "the vinci" is DaVinci Resolve.

    open: the apps the task needs, in the order said. Empty if none fit.
      app: spelled exactly as in the list.
      new_file: true only if they asked for a new file, note, document or window in that app.
    reply: one short plain English sentence to say aloud.

    You can only open apps and make one new, empty file in them. You cannot name it, type in it, save it or \
    do anything else. If they asked for more, such as a name or some text, the reply must say which part \\
    you cannot do yet.
    Example: "open TextEdit, make a file called budget" gets the reply "Opening a new file, but I cannot name it yet."

    APPS:
    \(apps.sorted().joined(separator: "\n"))
    """
  }

  private static var schema: [String: Any] { [
    "type": "object",
    "properties": [
      "open": ["type": "array", "items": [
        "type": "object",
        "properties": ["app": ["type": "string"], "new_file": ["type": "boolean"]],
        "required": ["app", "new_file"],
        "additionalProperties": false,
      ] as [String: Any]] as [String: Any],
      "reply": ["type": "string"],
    ],
    "required": ["open", "reply"],
    "additionalProperties": false,
  ] }

  /// Only names that are really on the list survive: the model cannot open anything else.
  static func read(_ content: String, apps: [String]) -> Move? {
    guard let o = try? JSONSerialization.jsonObject(with: Data(content.utf8)) as? [String: Any],
          let open = o["open"] as? [[String: Any]], let reply = o["reply"] as? String else { return nil }
    var chosen: [Open] = []
    for entry in open.prefix(4) {
      guard let name = entry["app"] as? String, let newFile = entry["new_file"] as? Bool,
            let real = apps.first(where: { $0.lowercased() == name.lowercased() }),
            !chosen.contains(where: { $0.app == real }) else { continue }
      chosen.append(Open(app: real, newFile: newFile))
    }
    return Move(open: chosen, reply: reply)
  }

  static func decide(_ text: String, apps: [String], key: String) async throws -> Move {
    // Thinking shares the token budget with the answer, so the second try turns it off.
    for effort in ["low", nil] as [String?] {
      var request = Sarvam.request("/v2/chat/completions", key: key)
      request.timeoutInterval = 40
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONSerialization.data(withJSONObject: [
        "model": "sarvam-105b",
        "messages": [["role": "system", "content": system(apps: apps)], ["role": "user", "content": text]],
        "temperature": 0.1, "max_tokens": 4000,
        "reasoning_effort": effort.map { $0 as Any } ?? NSNull(),
        "response_format": ["type": "json_schema", "json_schema": ["name": "next_move", "schema": schema, "strict": true]],
      ] as [String: Any])
      let out = try await Sarvam.send(request)
      let message = (out["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any]
      if let content = message?["content"] as? String, let move = read(content, apps: apps) { return move }
    }
    throw Sarvam.Failure("I could not work that out. Try saying it another way.")
  }
}
