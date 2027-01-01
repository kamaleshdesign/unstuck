import Foundation
#if canImport(CTinyASR)
import CTinyASR
#endif

/// A second pair of ears for "Hey Unstuck": tinyasr, which runs on this Mac. Nothing heard here is sent anywhere.
/// It is used only when the library was built in (scripts/tinyasr.sh). All work happens on one queue.
final class TinySpotter: @unchecked Sendable {
  /// The words in one reply of a tinyasr session: those that are final, and those that may still change.
  static func words(_ json: String) -> (final: [String], open: [String]) {
    guard let events = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]] else { return ([], []) }
    var final: [String] = [], open: [String] = []
    func texts(_ any: Any?) -> [String] { (any as? [[String: Any]] ?? []).compactMap { $0["text"] as? String } }
    for event in events {
      switch event["type"] as? String {
      case "commit", "replace": final += texts(event["words"])
      case "partial": open = texts(event["open"]) + texts(event["tail"])
      default: break
      }
    }
    return (final, open)
  }

  #if canImport(CTinyASR)
  private let queue = DispatchQueue(label: "com.kamalesh.unstuck.tinyasr", qos: .userInitiated)
  private var models: OpaquePointer? // These three are only touched on `queue`.
  private var session: OpaquePointer?
  private var recent: [String] = []

  /// Nil when the model files are not there.
  init?(folder: URL?) {
    guard let folder else { return nil }
    var error = [CChar](repeating: 0, count: 512)
    models = tinyasr_load_file(folder.appendingPathComponent("en-ru-uk.tzf").path,
                               folder.appendingPathComponent("silero_vad.onnx").path, &error, error.count)
    guard models != nil else { return nil }
  }

  deinit {
    tinyasr_session_free(session)
    tinyasr_free(models)
  }

  /// 16 kHz mono 16-bit audio. `heard` is called, off the main thread, when the phrase was said.
  func push(_ pcm: Data, heard: @escaping @Sendable () -> Void) {
    queue.async { [self] in
      if session == nil {
        var error = [CChar](repeating: 0, count: 512)
        session = tinyasr_session_new(models, "en", nil, 0, 0, &error, error.count)
        tinyasr_session_set_context(session, "Unstuck", nil, nil, 6)
        // A word at the very start of a session is missed, so it begins with a second of quiet.
        let quiet = [Float](repeating: 0, count: 16_000)
        _ = tinyasr_session_push(session, quiet, quiet.count)
      }
      let samples = pcm.withUnsafeBytes { $0.bindMemory(to: Int16.self).map { Float($0) / 32768 } }
      guard let reply = tinyasr_session_push(session, samples, samples.count) else { return }
      let words = TinySpotter.words(String(cString: reply))
      // Only the last few words matter, so a day of talk does not pile up.
      recent = Array((recent + words.final).suffix(12))
      if WakePhrase.after((recent + words.open).joined(separator: " ")) != nil {
        start()
        heard()
      }
    }
  }

  /// Forgets what was heard.
  func reset() { queue.async { [self] in start() } }

  /// Returns once everything pushed has been heard.
  func wait() { queue.sync {} }

  private func start() {
    tinyasr_session_free(session)
    session = nil
    recent = []
  }
  #else
  init?(folder: URL?) { nil }
  func push(_ pcm: Data, heard: @escaping @Sendable () -> Void) {}
  func reset() {}
  func wait() {}
  #endif

  static var bundled: URL? { Bundle.main.resourceURL?.appendingPathComponent("tinyasr") }

}
