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
