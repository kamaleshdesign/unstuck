import Foundation
import Synchronization
import Testing
@testable import Unstuck

@Test func dubbingTurnsCloningOffAndKeepsTheKeyFromStorage() throws {
  let request = try Dub.creation(from: "en-IN", into: "hi-IN", name: "a.mp4", key: "secret-key")
  #expect(request.url?.absoluteString == "https://api.sarvam.ai/dubbing/jobs")
  #expect(request.value(forHTTPHeaderField: "api-subscription-key") == "secret-key")
  let body = String(decoding: try #require(request.httpBody), as: UTF8.self)
  #expect(body.contains(#""voice_cloning":false"#) && body.contains(#""target_langs":["hi-IN"]"#) && body.contains(#""editor_flow":false"#))
  #expect(body.contains(#""voice_id":"ishita""#) && body.contains(#""num_speakers":1"#)) // Required when cloning is off.
  let upload = Dub.upload(URL(string: "https://store.example/x?sig=1")!)
  #expect(upload.httpMethod == "PUT" && upload.value(forHTTPHeaderField: "x-ms-blob-type") == "BlockBlob")
  #expect(upload.value(forHTTPHeaderField: "api-subscription-key") == nil)
}

@Test func saysTheCostAndNeverWritesOverAFile() {
  #expect(Dub.rupees(5.4) == 4 && Dub.rupees(60) == 40 && Dub.rupees(0.5) == 1)
  let video = URL(fileURLWithPath: "/tmp/clip.mov")
  #expect(Dub.output(for: video, language: "hi-IN", exists: { _ in false }).lastPathComponent == "clip - Hindi.mp4")
  #expect(Dub.output(for: video, language: "hi-IN", exists: { $0.lastPathComponent == "clip - Hindi.mp4" }).lastPathComponent == "clip - Hindi 2.mp4")
}

private final class Studio: Sendable {
  let replies: Mutex<[String]>
  let asked = Mutex<[String]>([])
  init(_ replies: [String]) { self.replies = Mutex(replies) }

  func dub() async throws -> Data {
    var network = Dub.Network()
    network.send = { [self] request in
      asked.withLock { $0.append("\(request.httpMethod!) \(request.url!.path)") }
      let reply = replies.withLock { $0.removeFirst() }
      return try #require(JSONSerialization.jsonObject(with: Data(reply.utf8)) as? [String: Any])
    }
    network.put = { [self] request, data in asked.withLock { $0.append("PUT \(data.count)") } }
    network.get = { [self] url in asked.withLock { $0.append("download \(url.path)") }; return Data("video".utf8) }
    network.wait = {}
    return try await Dub.video(Data("abc".utf8), name: "a.mp4", from: "en-IN", into: "hi-IN", key: "k", network: network)
  }
}

private let made = #"{"data":{"job_id":"d1","upload_url":"https://store.example/up"}}"#

@Test func dubbingWaitsForTheFileAfterTheJobIsDone() async throws {
  let studio = Studio([made, "{}", #"{"data":{"status":"in_progress","progress":40}}"#, #"{"data":{"status":"completed"}}"#,
                       #"{"data":{"exports":[{"export_type":"video","target_language":"hi-IN","status":"in_progress"}]}}"#,
                       #"{"data":{"exports":[{"export_type":"video","target_language":"hi-IN","status":"completed","download_url":"https://api.sarvam.ai/dubbing/exports/d1"}]}}"#])
  #expect(try await studio.dub() == Data("video".utf8))
  #expect(studio.asked.withLock { $0 } == [
    "POST /dubbing/jobs", "PUT 3", "POST /dubbing/jobs/d1/start", "GET /dubbing/jobs/d1/live-status", "GET /dubbing/jobs/d1/live-status",
    "GET /dubbing/jobs/d1/export-status", "GET /dubbing/jobs/d1/export-status", "download /dubbing/exports/d1"])
}

@Test func aFailedDubSaysSo() async {
  let studio = Studio([made, "{}", #"{"data":{"status":"failed","error_message":"no speech"}}"#])
  await #expect(throws: Sarvam.Failure.self) { _ = try await studio.dub() }
}

@Test func readsWhyDubbingRefused() {
  #expect(Dub.reason(Data(#"{"status":"error","message":"src_lang: wrong","code":"InvalidInputError"}"#.utf8)) == "src_lang: wrong")
  #expect(Dub.reason(Data(#"{"error":{"message":"no credits"}}"#.utf8)) == "no credits")
  #expect(Dub.reason(Data("nonsense".utf8)) == "")
}

private let exports = URL(fileURLWithPath: "/tmp/Unstuck Exports")
private let newest = exports.appendingPathComponent("Cut - Unstuck 2.mp4")
private let older = URL(fileURLWithPath: "/tmp/Downloads/product demo.mov")

@Test func thisVideoIsOnlyEverAnExport() {
  let found = { Dub.find($0, exports: [newest], others: [older]) }
  #expect(found("this video") == newest && found("") == newest)
  #expect(found("the product demo") == older)
  // Words that match nothing send nothing, and without an export "this video" is no file at all.
  #expect(found("holiday") == nil)
  #expect(Dub.find("this video", exports: [], others: [older]) == nil)
}

@Test func readsTheLanguageAndTheFileWords() {
  #expect(Dub.read("Hindi")! == (language: "hi-IN", words: ""))
  #expect(Dub.read("tamil | product demo")! == (language: "ta-IN", words: "product demo"))
  #expect(Dub.read("Klingon") == nil && Dub.read(nil) == nil)
}

@MainActor private final class Booth {
  var sent: [(URL, String)] = []
  var seconds = 5.4

  func tool() -> Tool {
    Dub.tool(files: { Dub.find($0, exports: [newest], others: [older]) }, length: { _ in self.seconds },
             dub: { self.sent.append(($0, $1)); return URL(fileURLWithPath: "/tmp/Cut - Hindi.mp4") })
  }
}

@Test @MainActor func theCardNamesTheFileAndTheCost() async throws {
  let booth = Booth(), tool = booth.tool()
  #expect(tool.confirm("Hindi") == "Send Cut - Unstuck 2.mp4 to Sarvam and dub it into Hindi? It is 6 seconds, about ₹4.")
  #expect(try await tool.run("Hindi", nil) == "Saved Cut - Hindi.mp4 beside the original.")
  #expect(booth.sent.count == 1 && booth.sent[0] == (newest, "hi-IN"))
}

@Test @MainActor func nothingIsSentWithoutItsCardOrWhenTooLong() async {
  let booth = Booth()
  await #expect(throws: Sarvam.Failure.self) { _ = try await booth.tool().run("Hindi", nil) }
  booth.seconds = 61
  let tool = booth.tool()
  #expect(tool.confirm("Hindi") == nil)
  await #expect(throws: Sarvam.Failure.self) { _ = try await tool.run("Hindi", nil) }
  #expect(booth.sent.isEmpty)
}

@Test @MainActor func aNoToDubbingEndsTheTaskThere() async throws {
  final class No: AgentUI {
    func steps(_ steps: [Step]) {}
    func status(_ text: String) {}
    func ask(_ question: String) async throws -> String { "no" }
  }
  let booth = Booth()
  let agent = Agent(ui: No(), world: { ([booth.tool()], "") }, decide: { _, _, _, _ in Move(steps: [], actions: [Action(tool: "dub_video", value: "Hindi")]) })
  let result = try await agent.run("Dub this video into Hindi")
  #expect(result == Agent.Result(finished: false, reply: "All right, I did not send the video.") && booth.sent.isEmpty)
}

@Test func wordsTheModelMadeUpAreDropped() {
  #expect(Dub.spoken("product demo", in: "Dub this video into Hindi") == "")
  #expect(Dub.spoken("Unstuck sample video", in: "Dub the unstuck sample video into Hindi") == "Unstuck sample video")
}

@Test func aTaskThatIsOnlyDubbingGetsOnlyThatTool() {
  #expect(Dub.isAll("Dub this video into Hindi") && Dub.isAll("can you dub the sample into Tamil"))
  #expect(!Dub.isAll("Export this and then dub it into Hindi"))
  #expect(!Dub.isAll("Open Chess"))
}
