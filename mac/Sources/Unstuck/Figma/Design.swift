import Foundation

/// The design tree: what the model may ask for, and the rules it is held to before anything is drawn.
struct Design: Codable, Equatable, Sendable {
  struct Node: Codable, Equatable, Sendable {
    var id: String
    var parent: String?
    var type: String
    var name: String?
    var direction: String?
    var padding: Double?
    var gap: Double?
    var align: String?
    var justify: String?
    var color: String?
    var color2: String?
    var stroke: String?
    var radius: Double?
    var shadow: Bool?
    var text: String?
    var font: String?
    var weight: String?
    var size: Double?
    var width: Double?
    var height: Double?
    var x: Double?
    var y: Double?
    var image: String?
  }
  var format: String
  /// A question, when something the design needs is missing.
  var ask: String?
  var nodes: [Node]

  static let sizes: [String: (width: Int, height: Int)] = [
    "post": (1080, 1350), "story": (1080, 1920), "a4": (595, 842), "desktop": (1440, 1024), "phone": (393, 852),
  ]
  static let types = ["frame", "text", "rectangle", "ellipse", "line", "image"]
  static let weights = ["Light", "Regular", "Medium", "Semi Bold", "Bold", "Extra Bold", "Black"]
  static let ink = "#1d1d2f"

  var size: (width: Int, height: Int) { Design.sizes[format] ?? (1080, 1350) }

  /// Mends what can be mended and reports what only the model can fix.
  /// `words` is everything the person said, the only place numbers may come from.
  func checked(words: String) -> (design: Design, problems: [String]) {
    var out = self
    var problems: [String] = []
    if Design.sizes[format] == nil { out.format = "post" }

    // One root frame first, unique ids, and every parent before its children.
    var seen: Set<String> = []
    let unique = nodes.filter { Design.types.contains($0.type) && seen.insert($0.id).inserted }
    var root = unique.first { $0.type == "frame" && ($0.parent ?? "").isEmpty }
      ?? Node(id: "root", type: "frame", name: "Design", padding: 80, gap: 40)
    root.parent = nil
    root.x = nil; root.y = nil
    let frames = Set(unique.filter { $0.type == "frame" }.map(\.id)).union([root.id])
    var rest = unique.filter { $0.id != root.id }.map { n in
      var n = n
      if n.parent.map({ !frames.contains($0) || $0 == n.id }) ?? true { n.parent = root.id }
      return n
    }
    var ordered = [root], placed: Set<String> = [root.id]
    while true {
      let ready = rest.filter { placed.contains($0.parent!) }
      if ready.isEmpty { break } // Anything left points in a circle.
      ordered += ready
      placed.formUnion(ready.map(\.id))
      rest.removeAll { placed.contains($0.id) }
    }
    ordered = Array(ordered.prefix(60))

    func number(_ v: Double?, _ low: Double, _ high: Double) -> Double? { v.map { min(max($0, low), high) } }
    var families: [String] = []
    ordered = ordered.compactMap { n in
      var n = n
      n.color = Design.hex(n.color); n.color2 = Design.hex(n.color2); n.stroke = Design.hex(n.stroke)
      n.padding = number(n.padding, 0, 400); n.gap = number(n.gap, 0, 400); n.radius = number(n.radius, 0, 600)
      n.width = number(n.width, 1, 3000).flatMap { $0 > 0 ? $0 : nil }; n.height = number(n.height, 1, 3000)
      n.size = number(n.size, 12, 400)
      if !["rectangle", "ellipse"].contains(n.type) { n.x = nil; n.y = nil }
      if n.type == "text" {
        guard let text = n.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        n.text = String(text.prefix(300))
        if let family = n.font, !family.isEmpty, !families.contains(family) {
          if families.count < 2 { families.append(family) } else { n.font = families[1] }
        }
      }
      return n
    }

    let texts = ordered.indices.filter { ordered[$0].type == "text" }
    if texts.isEmpty { problems.append("There is no text.") }
    for i in texts {
      let text = ordered[i].text!
      if Design.isPlaceholder(text) { problems.append("\"\(text)\" is placeholder text. Leave that node out.") }
      if let invented = Design.inventedNumber(in: text, words: words) {
        problems.append("\"\(text)\" has \(invented), which the person never said. Leave out dates, times, prices and phone numbers they did not give.")
      }
    }

    // A clear size difference between the title and the rest.
    if texts.count > 1 {
      let sizes = texts.map { ordered[$0].size ?? 32 }.sorted()
      let body = sizes[(sizes.count - 1) / 2]
      if let title = texts.max(by: { (ordered[$0].size ?? 32) < (ordered[$1].size ?? 32) }), (ordered[title].size ?? 32) < body * 1.8 {
        ordered[title].size = (body * 2).rounded()
      }
    }

    // Text must be readable on whatever is behind it.
    var index: [String: Int] = [:]
    for (i, n) in ordered.enumerated() { index[n.id] = i }
    for i in texts {
      var behind = ordered[i].parent
      while let id = behind, let p = index[id], ordered[p].color == nil { behind = ordered[p].parent }
      let holder = behind.flatMap { index[$0] }
      func backgrounds() -> [String] { holder.map { [ordered[$0].color, ordered[$0].color2].compactMap { $0 } } ?? ["#ffffff"] }
      func worst(_ color: String) -> Double { backgrounds().map { Design.contrast(color, $0) }.min()! }
      let asked = ordered[i].color ?? Design.ink
      ordered[i].color2 = nil
      if worst(asked) >= 4.5 { ordered[i].color = asked; continue }
      var best = [Design.ink, "#ffffff", "#000000"].first { worst($0) >= 4.5 }
      if best == nil, let holder {
        ordered[holder].color2 = nil // No colour reads on both ends of that gradient.
        best = [Design.ink, "#ffffff", "#000000"].first { worst($0) >= 4.5 }
      }
      ordered[i].color = best ?? Design.ink
    }
    out.nodes = ordered
    return (out, problems)
  }

  /// The same design without the text that broke a rule.
  func withoutBadText(words: String) -> Design {
    var out = self
    out.nodes = nodes.filter { n in
      guard n.type == "text", let text = n.text else { return true }
      return !Design.isPlaceholder(text) && Design.inventedNumber(in: text, words: words) == nil
    }
    return out
  }

  static func hex(_ value: String?) -> String? {
    guard var v = value?.trimmingCharacters(in: .whitespaces).lowercased(), v.hasPrefix("#") else { return nil }
    if v.count == 4 { v = "#" + v.dropFirst().map { "\($0)\($0)" }.joined() }
    return v.count == 7 && v.dropFirst().allSatisfy(\.isHexDigit) ? v : nil
  }

  static func contrast(_ a: String, _ b: String) -> Double {
    func light(_ hex: String) -> Double {
      let n = Int(hex.dropFirst(), radix: 16) ?? 0
      let channel = [n >> 16, n >> 8, n].map { part -> Double in
        let c = Double(part & 255) / 255
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
      }
      return 0.2126 * channel[0] + 0.7152 * channel[1] + 0.0722 * channel[2]
    }
    let x = light(a), y = light(b)
    return (max(x, y) + 0.05) / (min(x, y) + 0.05)
  }

  static func isPlaceholder(_ text: String) -> Bool {
    text.range(of: #"lorem|ipsum|\[[^\]]*\]|\{[^}]*\}|<[^>]*>|x{3,}|\btbd\b|\btba\b|your (name|text|logo|venue|company|event) here|dd[/ -]mm|00:00"#,
               options: [.regularExpression, .caseInsensitive]) != nil
  }

  /// The first run of digits in the text that the person never said.
  static func inventedNumber(in text: String, words: String) -> String? {
    func numbers(_ s: String) -> [String] { s.split(whereSeparator: { !$0.isNumber }).map(String.init) }
    let said = Set(numbers(words))
    return numbers(text).first { !said.contains($0) }
  }
}
