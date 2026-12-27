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
  var background: String?
  var background2: String?
  var nodes: [Node]

  /// Colours the person names, darkest first.
  static func colours(in words: String) -> [(name: String, hex: String)] {
    let known = [("navy", "#14213d"), ("black", "#111111"), ("purple", "#4c1d95"), ("maroon", "#7f1d1d"), ("blue", "#1e3a8a"),
                 ("green", "#14532d"), ("brown", "#5b3a1e"), ("red", "#b91c1c"), ("pink", "#db2777"), ("teal", "#0f766e"),
                 ("orange", "#f97316"), ("gold", "#d4a017"), ("yellow", "#facc15"), ("cream", "#fdf6e3"), ("white", "#ffffff")]
    let said = Set(words.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
    return known.filter { said.contains($0.0) }
  }

  /// An event with no date or time needs asking about. The model invents them instead of asking.
  static func needsDetails(_ words: String) -> Bool {
    words.range(of: #"\b(event|celebration|party|function|festival|workshop|meet ?up|meeting|webinar|concert|wedding|opening|launch|fair|camp|competition|invitation)\b"#,
                options: [.regularExpression, .caseInsensitive]) != nil && !words.contains(where: \.isNumber)
  }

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
    root.x = nil; root.y = nil; root.radius = nil
    root.justify = root.justify ?? "space_between"
    root.align = root.align ?? "center"
    root.color = Design.hex(background) ?? root.color
    root.color2 = Design.hex(background2) ?? root.color2
    let frames = Set(unique.filter { $0.type == "frame" }.map(\.id)).union([root.id])
    var rest = unique.filter { $0.id != root.id }.map { n in
      var n = n
      if let p = n.parent, !frames.contains(p) { n.parent = unique.first { $0.id == p }?.parent }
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
    // Decoration placed off the frame is brought back to where part of it shows.
    let (wide, tall) = (Double(out.size.width), Double(out.size.height))
    for i in ordered.indices where ordered[i].x != nil && ordered[i].y != nil {
      let w = ordered[i].width ?? 200, h = ordered[i].height ?? 200
      ordered[i].x = min(max(ordered[i].x!, -w * 0.6), wide - w * 0.4)
      ordered[i].y = min(max(ordered[i].y!, -h * 0.6), tall - h * 0.4)
    }

    func number(_ v: Double?, _ low: Double, _ high: Double) -> Double? { v.map { min(max($0, low), high) } }
    var families: [String] = []
    ordered = ordered.compactMap { n in
      var n = n
      n.color = Design.hex(n.color); n.color2 = Design.hex(n.color2); n.stroke = Design.hex(n.stroke)
      n.padding = number(n.padding, 0, 400); n.gap = number(n.gap, 0, 400); n.radius = number(n.radius, 0, 600)
      n.width = number(n.width, 1, 3000).flatMap { $0 > 0 ? $0 : nil }; n.height = number(n.height, 1, 3000)
      n.size = number(n.size, 12, 400)
      if !["rectangle", "ellipse"].contains(n.type) { n.x = nil; n.y = nil }
      // Frames and text size themselves: fixed sizes from the model clip the words.
      if n.id != root.id && (n.type == "frame" || n.type == "text") { n.width = nil; n.height = nil }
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
    if ordered[0].color == nil { problems.append("The first frame has no background color.") }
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

    Design.finish(&ordered, size: out.size, accent: Design.accent(in: words, background: ordered[0].color))

    // Text must be readable on whatever is behind it.
    var index: [String: Int] = [:]
    for (i, n) in ordered.enumerated() { index[n.id] = i }
    for i in ordered.indices where ordered[i].type == "text" {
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
    out.nodes = Design.pruned(ordered)
    return (out, problems)
  }

  /// The finish the model tends to leave out: a display face for the title, readable sizes,
  /// an accent card for the details and a shape in two corners.
  private static func finish(_ nodes: inout [Node], size: (width: Int, height: Int), accent: String) {
    let wide = Double(size.width), tall = Double(size.height), unit = wide / 1080
    let texts = nodes.indices.filter { nodes[$0].type == "text" }
    guard let title = texts.max(by: { (nodes[$0].size ?? 32) < (nodes[$1].size ?? 32) }) else { return }
    for i in texts where i != title {
      nodes[i].size = max(nodes[i].size ?? 0, (38 * unit).rounded())
      nodes[i].font = nodes[i].font ?? "Inter"
      nodes[i].weight = nodes[i].weight ?? "Medium"
    }
    nodes[title].size = max(nodes[title].size ?? 0, (160 * unit).rounded())
    if (nodes[title].font ?? "Inter") == "Inter" { nodes[title].font = "Playfair Display" }
    nodes[title].weight = "Bold"

    // The last group of details becomes a card in the accent colour.
    let cards = nodes.indices.dropFirst().filter { i in
      let inside = nodes.indices.filter { nodes[$0].parent == nodes[i].id }
      return nodes[i].type == "frame" && !inside.isEmpty && !inside.contains(title) && inside.allSatisfy { nodes[$0].type == "text" }
    }
    if let card = cards.last, cards.allSatisfy({ nodes[$0].color == nil }) {
      nodes[card].color = accent
      nodes[card].radius = (40 * unit).rounded()
      nodes[card].padding = max(nodes[card].padding ?? 0, (52 * unit).rounded())
      nodes[card].gap = nodes[card].gap ?? (16 * unit).rounded()
      nodes[card].align = "center"
      nodes[card].shadow = true
      for i in texts where nodes[i].parent == nodes[card].id { nodes[i].color = nil; nodes[i].weight = "Semi Bold" }
    }

    // The model's own shapes are replaced: it places them over the words or off the frame.
    let root = nodes[0].id
    nodes.removeAll { $0.x != nil && $0.y != nil }
    func circle(_ id: String, _ d: Double, _ x: Double, _ y: Double) -> Node {
      Node(id: id, parent: root, type: "ellipse", name: "Decoration", color: accent, width: (d * unit).rounded(), height: (d * unit).rounded(), x: x.rounded(), y: y.rounded())
    }
    nodes.insert(circle("corner-top", 460, wide - 250 * unit, -230 * unit), at: 1)
    nodes.insert(circle("corner-bottom", 360, -200 * unit, tall - 170 * unit), at: 2)
  }

  /// The second colour the person named, else one that stands out from the background.
  static func accent(in words: String, background: String?) -> String {
    let named = colours(in: words).map(\.hex).filter { $0 != background }
    return named.first ?? (background.map { contrast($0, "#f97316") >= 2 } ?? true ? "#f97316" : "#1e3a8a")
  }

  /// The same design without the text that broke a rule.
  func withoutBadText(words: String) -> Design {
    var out = self
    out.nodes = nodes.filter { n in
      guard n.type == "text", let text = n.text else { return true }
      return !Design.isPlaceholder(text) && Design.inventedNumber(in: text, words: words) == nil
    }
    out.nodes = Design.pruned(out.nodes)
    return out
  }

  /// Without what draws as an empty box: a shape in the flow with no width is stretched right across,
  /// and a frame with nothing in it is a blank block. Parents come before their children.
  private static func pruned(_ nodes: [Node]) -> [Node] {
    var holders: Set<String> = []
    let kept = nodes.reversed().filter { n in
      guard let parent = n.parent else { return true }
      if ["rectangle", "ellipse"].contains(n.type), n.x == nil || n.y == nil, n.width == nil { return false }
      if n.type == "frame", !holders.contains(n.id) { return false }
      holders.insert(parent)
      return true
    }
    return Array(kept.reversed())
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
