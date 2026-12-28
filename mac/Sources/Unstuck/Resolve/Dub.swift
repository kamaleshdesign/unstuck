import AVFoundation
import Synchronization

/// Dubs a short video into another language with Sarvam's dubbing API (Content Studio).
enum Dub {
  static let languages = ["hi-IN": "Hindi", "ta-IN": "Tamil", "te-IN": "Telugu", "kn-IN": "Kannada", "ml-IN": "Malayalam",
                          "bn-IN": "Bengali", "mr-IN": "Marathi", "gu-IN": "Gujarati", "pa-IN": "Punjabi", "or-IN": "Odia",
                          "as-IN": "Assamese", "en-IN": "English"]
  static let longest = 60.0

  /// Billed for each whole second, at ₹40 a minute on Pay as you go (28 Dec 2026).
  static func rupees(_ seconds: Double) -> Int { Int((seconds.rounded(.up) * 40 / 60).rounded(.up)) }

  static func seconds(of video: URL) async throws -> Double {
    try await AVURLAsset(url: video).load(.duration).seconds
  }

  /// `<name> - Hindi.mp4` beside the original, or with a number: nothing is written over.
  static func output(for video: URL, language: String, exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }) -> URL {
    let folder = video.deletingLastPathComponent(), name = "\(video.deletingPathExtension().lastPathComponent) - \(languages[language] ?? language)"
    var url = folder.appendingPathComponent(name + ".mp4"), count = 2
    while exists(url) {
      url = folder.appendingPathComponent("\(name) \(count).mp4")
      count += 1
    }
    return url
  }

  static func reason(_ reply: Data) -> String {
    let json = try? JSONSerialization.jsonObject(with: reply) as? [String: Any]
    return (json?["message"] as? String) ?? ((json?["error"] as? [String: Any])?["message"] as? String) ?? ""
  }

  /// A preset voice: cloning is on unless it is turned off, and nobody's voice is cloned without asking.
  static func creation(from source: String, into target: String, name: String, key: String) throws -> URLRequest {
    var request = Sarvam.request("/dubbing/jobs", key: key)
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let body: [String: Any] = ["src_lang": source, "target_langs": [target], "export_options": ["video"],
                               "voice_cloning": false, "voice_id": "ishita", "num_speakers": 1, "editor_flow": false, "job_name": name]
    request.httpBody = try JSONSerialization.data(withJSONObject: body, options: .sortedKeys)
    return request
  }

  /// The signed address is its own permission, so the key is not sent to the storage behind it.
  static func upload(_ url: URL) -> URLRequest {
    var request = URLRequest(url: url)
    request.httpMethod = "PUT"
    request.timeoutInterval = 300
    request.setValue("BlockBlob", forHTTPHeaderField: "x-ms-blob-type")
    request.setValue("video/mp4", forHTTPHeaderField: "Content-Type")
    return request
  }

  /// "Hindi" or "Hindi | product demo".
  static func read(_ value: String?) -> (language: String, words: String)? {
    let parts = (value ?? "").split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
    guard let code = languages.first(where: { $0.value.caseInsensitiveCompare(parts[0]) == .orderedSame })?.key else { return nil }
    return (code, parts.count > 1 ? parts[1] : "")
  }

  static func mentioned(_ task: String) -> Bool {
    task.range(of: #"\bdub(bed|bing)?\b"#, options: [.regularExpression, .caseInsensitive]) != nil
  }

  /// Nothing else to do, so no app needs opening and no other tool is offered.
  static func isAll(_ task: String) -> Bool { mentioned(task) && !Agent.hasSecondPart(task) }

  /// The model's file words that the person really said.
  static func spoken(_ words: String, in task: String) -> String {
    words.split(separator: " ").filter { task.localizedCaseInsensitiveContains($0) }.joined(separator: " ")
  }

  /// The file named. "This video" means the newest export and nothing else: a file leaves the Mac, so it is never a guess.
  static func find(_ words: String, exports: [URL], others: [URL]) -> URL? {
    let empty: Set = ["the", "this", "that", "my", "a", "an", "of", "it", "video", "clip", "file", "export", "exported", "last", "latest", "new"]
    let said = words.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !empty.contains($0) }
    if said.isEmpty { return exports.first }
    var best: (url: URL, count: Int)?
    for url in exports + others {
      let name = url.deletingPathExtension().lastPathComponent.lowercased()
      let count = said.filter { name.contains($0) }.count
      if count > (best?.count ?? 0) { best = (url, count) }
    }
    return best?.url
  }

  /// Videos in a folder, newest first.
  static func videos(in folder: URL) -> [URL] {
    func date(_ url: URL) -> Date { (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
    let found = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles)) ?? []
    return found.filter { ["mp4", "mov", "m4v", "mkv"].contains($0.pathExtension.lowercased()) }.map { ($0, date($0)) }.sorted { $0.1 > $1.1 }.map(\.0)
  }

  @MainActor static func file(for words: String) -> URL? {
    let home = URL(fileURLWithPath: NSHomeDirectory())
    return find(words, exports: videos(in: Video.exports),
                others: ["Movies", "Downloads", "Desktop"].flatMap { videos(in: home.appendingPathComponent($0)) })
  }

  /// How long the sound is, read at once so the card can name the cost. A video with no sound has nothing to dub.
  static func length(of video: URL) -> Double? {
    guard let audio = try? AVAudioFile(forReading: video) else { return nil }
    return Double(audio.length) / audio.fileFormat.sampleRate
  }

  /// "Dub this into Hindi." Nothing is sent, and nothing is spent, before a yes to a card with the file and the cost.
  @MainActor static func tool(
    files: @escaping @MainActor @Sendable (String) -> URL?,
    length: @escaping @MainActor @Sendable (URL) -> Double? = { Dub.length(of: $0) },
    dub: @escaping @MainActor @Sendable (URL, String) async throws -> URL
  ) -> Tool {
    /// The file named on the card. Nothing else is sent.
    @MainActor final class Asked { var file: URL? }
    let asked = Asked()
    return Tool(
      name: "dub_video",
      help: "dubs a saved video of \(Int(longest)) seconds or less into another language. It works on the file, so do not open any app first. value is the language in English, then a vertical bar and the words the person used to describe the video. When they said only this video or the export, value is just the language.",
      confirm: { value in
        asked.file = nil
        guard let wanted = read(value), let file = files(wanted.words), let seconds = length(file), seconds <= longest else { return nil }
        asked.file = file
        return "Send \(file.lastPathComponent) to Sarvam and dub it into \(languages[wanted.language]!)? It is \(Int(seconds.rounded(.up))) seconds, about ₹\(rupees(seconds))."
      },
      run: { value, _ in
        guard let wanted = read(value) else { throw Sarvam.Failure("Say which language to dub into, such as Hindi.") }
        guard let file = files(wanted.words) else {
          throw Sarvam.Failure("I could not find that video. Export it first, or say part of its file name.")
        }
        if let seconds = length(file), seconds > longest { throw Sarvam.Failure("I can dub videos of \(Int(longest)) seconds or less.") }
        guard file == asked.file else { throw Sarvam.Failure("I could not read the sound of that video.") }
        let saved = try await dub(file, wanted.language)
        return "Saved \(saved.lastPathComponent) beside the original."
      })
  }

  struct Network: Sendable {
    var send: @Sendable (URLRequest) async throws -> [String: Any] = { request in
      // Dubbing says in `message` what was wrong with a request. It never holds the key.
      let said = Mutex("")
      do {
        return try await Sarvam.send(request, fetch: {
          let (data, response) = try await URLSession.shared.data(for: $0)
          let message = reason(data)
          said.withLock { $0 = message }
          return (data, response)
        })
      } catch let failure as Sarvam.Failure where failure.status == 400 || failure.status == 422 {
        throw Sarvam.Failure("\(failure.localizedDescription) \(said.withLock { $0 })", status: failure.status)
      }
    }
    var put: @Sendable (URLRequest, Data) async throws -> Void = { request, data in
      try ok(try await URLSession.shared.upload(for: request, from: data).1)
    }
    var get: @Sendable (URL) async throws -> Data = { url in
      let (data, response) = try await URLSession.shared.data(from: url)
      try ok(response)
      return data
    }
    var wait: @Sendable () async throws -> Void = { try await Task.sleep(for: .seconds(10)) }

    private static func ok(_ response: URLResponse) throws {
      let status = (response as? HTTPURLResponse)?.statusCode ?? 0
      guard (200..<300).contains(status) else { throw Sarvam.Failure("The video did not go through, error \(status).") }
    }
  }

  /// Makes the job, sends the video, waits, and returns the dubbed video. This spends credits.
  static func video(_ data: Data, name: String, from source: String, into target: String, key: String,
                    network: Network = Network(), progress: @Sendable (Int) async -> Void = { _ in }) async throws -> Data {
    let made = try await network.send(try creation(from: source, into: target, name: name, key: key))
    guard let job = made["data"] as? [String: Any], let id = job["job_id"] as? String,
          let address = (job["upload_url"] as? String).flatMap(URL.init(string:))
    else { throw Sarvam.Failure("Dubbing did not start a job.") }
    try await network.put(upload(address), data)
    _ = try await network.send(Sarvam.request("/dubbing/jobs/\(id)/start", key: key))

    func get(_ path: String) async throws -> [String: Any] {
      var request = Sarvam.request("/dubbing/jobs/\(id)/\(path)", key: key)
      request.httpMethod = "GET"
      return try await network.send(request)["data"] as? [String: Any] ?? [:]
    }
    // About ten minutes at most.
    var finished = false
    for _ in 0..<60 {
      try await network.wait()
      if !finished {
        let status = try await get("live-status")
        switch status["status"] as? String {
        case "completed", "partial_failure": finished = true
        case "failed", "deleted": throw Sarvam.Failure("The dubbing failed. \(status["error_message"] as? String ?? "")")
        default: await progress(status["progress"] as? Int ?? 0)
        }
      }
      // A finished job can still be rendering the file.
      if finished {
        let exports = try await get("export-status?limit=20")["exports"] as? [[String: Any]] ?? []
        let mine = exports.first { $0["export_type"] as? String == "video" && $0["target_language"] as? String == target }
        if mine?["status"] as? String == "failed" { throw Sarvam.Failure("The dubbed video could not be made.") }
        if mine?["status"] as? String == "completed", let url = (mine?["download_url"] as? String).flatMap(URL.init(string:)) {
          return try await network.get(url)
        }
      }
    }
    throw Sarvam.Failure("The dubbing took too long.")
  }
}
