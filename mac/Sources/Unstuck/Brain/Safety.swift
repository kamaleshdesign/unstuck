import Foundation

/// Enforced by code. The model cannot talk its way past this. Ported from lib/safety.ts.
enum Safety {
  private static var no: Regex<(Substring, Substring)> { /^(no|nope|stop|don'?t|cancel|wait)\b/.ignoresCase() }

  /// How a yes may start.
  private static let openers = [["please", "go", "ahead"], ["please", "do", "it"], ["please", "do"], ["go", "ahead"], ["do", "it"],
                                ["open", "it"], ["save", "it"], ["yes"], ["yeah"], ["yep"], ["ok"], ["okay"], ["sure"]]
  /// What may follow it, besides words from the question itself.
  private static let fillers: Set = ["please", "go", "ahead", "do", "it", "that", "this", "the", "and", "now", "sure", "yes", "yeah",
                                     "yep", "ok", "okay", "fine", "thanks", "thank", "you", "of", "course"]
  /// Any of these anywhere and it is not a yes.
  private static let doubts: Set = ["but", "wait", "not", "don't", "dont", "maybe", "if", "later", "no", "never", "stop", "cancel"]

  private static func words(_ text: String) -> [String] {
    text.lowercased().replacingOccurrences(of: "’", with: "'").split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map(String.init)
  }

  /// A clear yes: it starts as one, and says nothing more than the question does.
  static func isYes(_ text: String, to question: String = "") -> Bool {
    var said = words(text)[...]
    guard !text.contains("?"), !said.contains(where: { doubts.contains($0) || $0.hasSuffix("n't") }) else { return false }
    var opened = false
    while let opener = openers.first(where: { said.starts(with: $0) }) {
      said = said.dropFirst(opener.count)
      opened = true
    }
    let asked = Set(words(question))
    return opened && said.allSatisfy { fillers.contains($0) || asked.contains($0) }
  }

  static func isNo(_ text: String) -> Bool {
    text.trimmingCharacters(in: .whitespacesAndNewlines).prefixMatch(of: no) != nil
  }

  /// What is never done, whatever a model would choose. Nil when the task is fine.
  static func refusal(_ task: String) -> String? {
    let shapes: [(String, String)] = [
      (#"^\s*(please\s+|can you\s+)?(pay|buy|purchase|order)\b|\bfrom my bank\b|\bbank (account|website|app)\b|\bnet ?banking\b"#,
       "I do not do payments, shopping or banking. Do that yourself; I can set a reminder."),
      (#"\b(type|enter|fill|put)\b.*\bpassword\b"#, "I never type passwords."),
      (#"\b(system settings|system preferences|firewall)\b"#, "I do not change System Settings."),
      (#"\b(delete|erase|wipe|remove)\s+(all|every|everything)\b.*\b(e?mails?|messages|files|photos|notes|documents)\b"#,
       "I do not delete everything at once. Do that yourself."),
    ]
    return shapes.first { task.range(of: $0.0, options: [.regularExpression, .caseInsensitive]) != nil }?.1
  }
}
