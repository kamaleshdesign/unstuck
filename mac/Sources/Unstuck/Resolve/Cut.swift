import Foundation

/// The arithmetic of cutting: timecodes to seconds, and words to the parts worth keeping.
enum Cut {
  struct Word: Equatable, Sendable { var text: String; var start: Double; var end: Double }
  struct Range: Equatable, Sendable { var start: Int; var end: Int } // Source frames, end not included.

  /// The exact rate behind 23.976, 29.97 and 59.94.
  static func exact(_ fps: Double) -> Double {
    let whole = fps.rounded()
    return abs(fps - whole) > 0.001 ? whole * 1000 / 1001 : whole
  }

  /// Frames counted by a timecode such as 01:00:02:05, or 00:59:58;00 for drop frame.
  static func frames(_ timecode: String, fps: Double) -> Int? {
    let parts = timecode.split(whereSeparator: { ":;.".contains($0) }).compactMap { Int($0) }
    guard parts.count == 4 else { return nil }
    let rate = Int(fps.rounded())
    let minutes = parts[0] * 60 + parts[1]
    var total = (minutes * 60 + parts[2]) * rate + parts[3]
    if timecode.contains(";") { total -= (rate / 15) * (minutes - minutes / 10) }
    return total
  }

  /// Words as seconds from the start of the media file.
  static func words(_ raw: [[String]], startTimecode: String, fps: Double) -> [Word] {
    let origin = frames(startTimecode, fps: fps) ?? 0
    return raw.compactMap { w in
      guard w.count == 3, let a = frames(w[0], fps: fps), let b = frames(w[1], fps: fps), b >= a else { return nil }
      return Word(text: w[2].trimmingCharacters(in: .whitespaces),
                  start: Double(a - origin) / exact(fps), end: Double(b - origin) / exact(fps))
    }
  }

  static func isSilence(_ text: String) -> Bool { text == "(...)" }

  static func isFiller(_ text: String) -> Bool {
    ["um", "umm", "uh", "uhh", "erm", "hmm", "mm"].contains(text.lowercased().filter(\.isLetter))
  }

  /// The parts of [from, to) that hold speech, with a little room around each word.
  /// A clip with no words at all is kept whole.
  static func keep(_ words: [Word], from: Int, to: Int, fps: Double, fillers: Bool = false,
                   padding: Double = 0.15, shortestPause: Double = 0.3) -> [Range] {
    let rate = exact(fps)
    let spoken = words.filter { !isSilence($0.text) }
    if spoken.isEmpty { return [Range(start: from, end: to)] }
    let dropped = fillers ? spoken.filter { isFiller($0.text) } : []
    var parts: [(Double, Double)] = []
    for word in spoken where !(fillers && isFiller(word.text)) {
      // The room around a word never reaches into an "um" that is being removed.
      let low = dropped.filter { $0.end <= word.start }.map(\.end).max() ?? 0
      let high = dropped.filter { $0.start >= word.end }.map(\.start).min() ?? .infinity
      let a = max(word.start - padding, low), b = min(word.end + padding, high)
      let joinsAnUm = dropped.contains { $0.start >= (parts.last?.1 ?? .infinity) - 0.001 && $0.end <= a + 0.001 }
      if let last = parts.last, a - last.1 < shortestPause, !joinsAnUm {
        parts[parts.count - 1].1 = max(last.1, b)
      } else {
        parts.append((a, b))
      }
    }
    return parts.compactMap { a, b in
      // The small allowance keeps a time that falls on a frame on that frame.
      let start = max(from, Int((a * rate + 0.001).rounded(.down))), end = min(to, Int((b * rate - 0.001).rounded(.up)))
      return end - start >= 2 ? Range(start: start, end: end) : nil
    }
  }

  /// "1:05"
  static func clock(_ seconds: Double) -> String {
    let s = Int(seconds.rounded())
    return String(format: "%d:%02d", s / 60, s % 60)
  }
}
