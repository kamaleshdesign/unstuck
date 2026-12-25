import Foundation

/// Enforced by code. The model cannot talk its way past this. Ported from lib/safety.ts.
enum Safety {
  private static var yes: Regex<(Substring, Substring, Substring?)> { /^(yes|yeah|yep|ok|okay|sure|go ahead|do it|open it|save it|yes,? (please|go ahead|do it|open it|save it))[.!]*$/.ignoresCase() }
  private static var no: Regex<(Substring, Substring)> { /^(no|nope|stop|don'?t|cancel|wait)\b/.ignoresCase() }

  /// A clear yes. Anything longer or unsure is not a yes.
  static func isYes(_ text: String) -> Bool {
    text.trimmingCharacters(in: .whitespacesAndNewlines).wholeMatch(of: yes) != nil
  }

  static func isNo(_ text: String) -> Bool {
    text.trimmingCharacters(in: .whitespacesAndNewlines).prefixMatch(of: no) != nil
  }
}
