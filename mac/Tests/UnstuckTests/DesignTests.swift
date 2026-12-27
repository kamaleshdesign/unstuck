import Foundation
import Testing
@testable import Unstuck

private func node(_ id: String, _ parent: String?, _ type: String, color: String? = nil, color2: String? = nil, text: String? = nil, size: Double? = nil) -> Design.Node {
  Design.Node(id: id, parent: parent, type: type, color: color, color2: color2, text: text, size: size)
}

@Test func keepsTextReadable() {
  #expect(Design.contrast("#000000", "#ffffff") > 20.9)
  let design = Design(format: "post", nodes: [
    node("root", nil, "frame", color: "#ee7944", color2: "#2a2ca3"),
    node("t", "root", "text", color: "#ffffff", text: "Pongal", size: 120),
  ])
  let (fixed, problems) = design.checked(words: "a Pongal poster")
  #expect(problems.isEmpty)
  let root = fixed.nodes[0], text = fixed.nodes.first { $0.id == "t" }!
  for background in [root.color, root.color2].compactMap({ $0 }) { #expect(Design.contrast(text.color!, background) >= 4.5) }
}

@Test func mendsTheTree() {
  let design = Design(format: "poster", nodes: [
    node("b", "card", "text", text: "Food and music", size: 40),
    node("card", "root", "frame"),
    node("root", nil, "frame"),
    node("root", nil, "frame"),
    node("lost", "nowhere", "text", text: "Pongal", size: 44),
    node("empty", "root", "text", text: "  "),
    node("bad", "root", "script"),
    node("loop1", "loop2", "frame"), node("loop2", "loop1", "frame"),
  ])
  let (fixed, _) = design.checked(words: "")
  #expect(fixed.format == "post")
  #expect(fixed.nodes.map(\.id).filter { !$0.hasPrefix("corner") } == ["root", "card", "lost", "b"])
  #expect(fixed.nodes.first { $0.id == "lost" }?.parent == "root")
  // The title ends up clearly bigger than the body.
  #expect(fixed.nodes.first { $0.id == "lost" }!.size! >= 72)
}

@Test func refusesInventedFacts() {
  let design = Design(format: "post", nodes: [
    node("root", nil, "frame", color: "#ffffff"),
    node("a", "root", "text", text: "14 January, 10 AM"),
    node("b", "root", "text", text: "[Venue name]"),
    node("c", "root", "text", text: "Pongal 2027"),
  ])
  let (_, problems) = design.checked(words: "Pongal 2027 poster")
  #expect(problems.count == 2)
  #expect(design.withoutBadText(words: "Pongal 2027 poster").nodes.map(\.id) == ["root", "c"])
  #expect(Design.inventedNumber(in: "Call 98765", words: "call 98765") == nil)
  #expect(Design.hex("#FA0") == "#ffaa00")
  #expect(Design.hex("orange") == nil)
  #expect(Designer.read(problems: "- Title overlaps the circle\nNONE\n2. Low contrast") == ["Title overlaps the circle", "Low contrast"])
  #expect(Designer.read(problems: "NONE") == [])
}

@Test func asksForAnEventsDetails() {
  #expect(Design.needsDetails("Design an Instagram poster for our Pongal event, orange and blue."))
  #expect(!Design.needsDetails("A poster for our event on 14 January"))
  #expect(!Design.needsDetails("Design a portfolio home page"))
  #expect(Design.colours(in: "orange and blue.").map(\.name) == ["blue", "orange"])
  #expect(Design.colours(in: "a reddish bluebird").isEmpty)
  let schema = String(data: try! JSONSerialization.data(withJSONObject: Designer.designSchema), encoding: .utf8)!
  #expect(!schema.contains("null"))
}

@Test func thePluginNeedsThePairingCode() async throws {
  let server = PluginServer(), port: UInt16 = 45_231
  try server.start(code: "ABC234", port: port)
  defer { server.stop() }
  try await Task.sleep(for: .milliseconds(200))
  let base = "http://127.0.0.1:\(port)"

  func send(_ path: String, _ method: String, code: String?, body: Data? = nil) async throws -> (Int, Data) {
    var request = URLRequest(url: URL(string: base + path)!)
    request.httpMethod = method
    request.httpBody = body
    if let code { request.setValue(code, forHTTPHeaderField: "X-Unstuck-Code") }
    let (data, response) = try await URLSession.shared.data(for: request)
    return ((response as! HTTPURLResponse).statusCode, data)
  }

  #expect(try await send("/next", "GET", code: nil).0 == 403)
  #expect(try await send("/next", "GET", code: "ZZZZZZ").0 == 403)
  #expect(try await send("/result", "POST", code: "ZZZZZZ", body: Data("{}".utf8)).0 == 403)
  #expect(!server.connected)
  #expect(try await send("/next", "OPTIONS", code: nil).0 == 204)

  // A job goes out to the paired plugin and its answer comes back.
  async let answer = server.run(["op": "status"])
  let (status, job) = try await send("/next", "GET", code: "ABC234")
  #expect(status == 200)
  let sent = try #require(try JSONSerialization.jsonObject(with: job) as? [String: Any])
  #expect(sent["op"] as? String == "status")
  let reply = try JSONSerialization.data(withJSONObject: ["id": sent["id"]!, "ok": true, "result": ["file": "Unstuck Test"]])
  #expect(try await send("/result", "POST", code: "ABC234", body: reply).0 == 204)
  #expect(String(data: try await answer, encoding: .utf8)!.contains("Unstuck Test"))
  #expect(server.connected)
}

@Test func newCodesAreSixClearCharacters() {
  let code = PluginServer.newCode()
  #expect(code.count == 6)
  #expect(!code.contains(where: { "O0I1".contains($0) }))
}

@Test func asksForTextOnEveryNode() {
  let properties = Designer.designSchema["properties"] as? [String: Any]
  let node = (properties?["nodes"] as? [String: Any])?["items"] as? [String: Any]
  #expect((node?["required"] as? [String])?.contains("text") == true)
}

@Test func stopsOnceTheDesignIsDrawn() {
  #expect(Agent.finishesADesign([Action(tool: "open_app", value: "Figma"), Action(tool: "design")]))
  #expect(!Agent.finishesADesign([Action(tool: "design"), Action(tool: "open_app", value: "Reminders")]))
}

@Test func dropsEmptyBoxesAndStretchedShapes() {
  let design = Design(format: "post", nodes: [
    node("root", nil, "frame", color: "#1e3a8a"),
    node("blank", "root", "frame", color: "#14532d"),
    node("outer", "root", "frame"), node("inner", "outer", "frame", color: "#f97316"),
    node("t", "root", "text", text: "Happy Uttarayan", size: 160),
    node("wide", "root", "ellipse", color: "#f97316"),
  ])
  let ids = design.checked(words: "Happy Uttarayan").design.nodes.map(\.id)
  #expect(ids.filter { !$0.hasPrefix("corner") } == ["root", "t"])
}
