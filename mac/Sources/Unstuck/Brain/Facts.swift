import Foundation

/// The model likes to fill in dates, times and amounts that the person never gave.
enum Facts {
  private static let numberWords = ["one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "six": "6", "seven": "7", "eight": "8",
                                    "nine": "9", "ten": "10", "eleven": "11", "twelve": "12", "fifteen": "15", "twenty": "20", "thirty": "30",
                                    "fifty": "50", "hundred": "100"]
  private static let month = "(January|February|March|April|May|June|July|August|September|October|November|December|Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sept|Sep|Oct|Nov|Dec)"

  /// The first number in the text that was never said. Numbers of a list, and the results of sums, are not made up.
  static func invented(in text: String, said: String) -> String? {
    if said.range(of: #"\b(plus|minus|times|divided|multipl\w+|calculate|compute|sum|total|percent)\b"#, options: [.regularExpression, .caseInsensitive]) != nil { return nil }
    let spoken = said.lowercased().split { !$0.isLetter && !$0.isNumber }.map { numberWords[String($0)] ?? String($0) }.joined(separator: " ")
    let written = text.replacingOccurrences(of: #"(?m)^\s*\d{1,2}[.)]\s"#, with: "", options: .regularExpression)
    return Design.inventedNumber(in: written, words: spoken)
  }

  /// A blank for the person to fill in, where something was made up.
  static func blank(_ text: String, said: String) -> String {
    let shapes: [(String, String)] = [
      (#"\b\d{1,2}(st|nd|rd|th)?\s+\#(month)\b(\.?,?\s+\d{4})?"#, "[Date]"),
      (#"\b\#(month)\s+\d{1,2}(st|nd|rd|th)?\b(,?\s+\d{4})?"#, "[Date]"),
      (#"\b\d{1,4}[/.-]\d{1,2}[/.-]\d{1,4}\b"#, "[Date]"),
      (#"\b\d{1,2}:\d{2}(\s?[APap]\.?[Mm]\b\.?)?"#, "[Time]"),
      (#"\b\d[\d,]*(\.\d+)?(st|nd|rd|th)?\b"#, "[Number]"),
    ]
    var out = text
    for (shape, name) in shapes {
      guard let pattern = try? NSRegularExpression(pattern: shape) else { continue }
      // From the end, so earlier places stay where they are.
      for match in pattern.matches(in: out, range: NSRange(out.startIndex..., in: out)).reversed() {
        guard let range = Range(match.range, in: out) else { continue }
        let found = String(out[range])
        // A list's own numbering stays.
        let before = out[..<range.lowerBound].last
        if name == "[Number]", before == nil || before == "\n", out[range.upperBound...].first.map({ ".)".contains($0) }) == true { continue }
        if invented(in: found.replacingOccurrences(of: ",", with: ""), said: said) != nil { out.replaceSubrange(range, with: name) }
      }
    }
    return out
  }
}
