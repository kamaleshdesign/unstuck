import Foundation

/// Asks Sarvam-105B what the person wants. For now it can only choose apps to open.
enum Brain {
  struct Move: Equatable, Sendable { var open: [String]; var reply: String }

  static func system(apps: [String]) -> String {
    """
    You are Unstuck. A person speaks a task and you choose which apps on their Mac to open. Return JSON only.
    The words come from speech recognition and are often misheard, so match by sound: \
    "pigma" is Figma, "dev and series all" or "the vinci" is DaVinci Resolve.

    open: the apps they asked for, each spelled exactly as in the list, in the order said. Empty if none fit.
    reply: one short plain English sentence to say aloud. If you open nothing, say you can only open apps for now.

    APPS:
    \(apps.sorted().joined(separator: "\n"))
    """
  }

  private static var schema: [String: Any] { [
    "type": "object",
    "properties": ["open": ["type": "array", "items": ["type": "string"]], "reply": ["type": "string"]],
    "required": ["open", "reply"],
    "additionalProperties": false,
  ] }

  /// Only names that are really on the list survive: the model cannot open anything else.
  static func read(_ content: String, apps: [String]) -> Move? {
    guard let o = try? JSONSerialization.jsonObject(with: Data(content.utf8)) as? [String: Any],
          let open = o["open"] as? [String], let reply = o["reply"] as? String else { return nil }
    var chosen: [String] = []
    for name in open.prefix(4) {
      if let real = apps.first(where: { $0.lowercased() == name.lowercased() }), !chosen.contains(real) { chosen.append(real) }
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
