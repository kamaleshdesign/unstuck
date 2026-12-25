import Foundation
import Speech
import Synchronization
import os

let log = Logger(subsystem: "com.kamalesh.unstuck", category: "voice")

/// `Unstuck --check speech.wav` sends a recording through Saaras and Bulbul with the saved key
/// and prints what happened. It needs no microphone and never prints the key.
///
/// `Unstuck --ask "open Figma"` prints what the brain would open, without opening it.
///
/// `Unstuck --wake speech.wav` prints what the on-device recognizer hears in it.
/// Start it with `open`, so macOS asks Unstuck itself for permission.
@MainActor
enum Check {
  static func wake(_ path: String) async -> Bool {
    guard await OnDevice.allow() else { print("Speech recognition is not allowed."); return false }
    guard let recognizer = OnDevice.recognizer(), let wav = try? Data(contentsOf: URL(fileURLWithPath: path)),
          let at = wav.range(of: Data("data".utf8)), let audio = OnDevice.buffer(Data(wav[(at.upperBound + 4)...])) else {
      print("No on-device recognizer, or not a WAV file."); return false
    }
    let request = OnDevice.request()
    request.append(audio)
    request.endAudio()
    let text: String = await withCheckedContinuation { done in
      let once = Once(done)
      recognizer.recognitionTask(with: request) { result, error in
        if let result, result.isFinal { once.finish(result.bestTranscription.formattedString) }
        else if let error { once.finish("error: \(error.localizedDescription)") }
      }
    }
    print("Recognizer: \(recognizer.locale.identifier)")
    print("Heard: \(text)")
    print("After the wake phrase: \(WakePhrase.after(text) ?? "(phrase not found)")")
    return true
  }

  static func ask(_ text: String) async -> Bool {
    guard let key = Keychain.readKey() else { print("No key is saved."); return false }
    do {
      let apps = Apps.installed()
      let start = Date()
      let move = try await Brain.decide(text, apps: Array(apps.keys), key: key)
      print("Open: \(move.open.map { $0.newFile ? "\($0.app) with a new file" : $0.app })")
      print("Reply: \(move.reply)")
      print(String(format: "Took %.1f s", Date().timeIntervalSince(start)))
      return true
    } catch {
      print("Failed: \(error.localizedDescription)")
      return false
    }
  }

  static func run(_ path: String) async -> Bool {
    guard let key = Keychain.readKey() else { print("No key is saved."); return false }
    guard let wav = try? Data(contentsOf: URL(fileURLWithPath: path)), let at = wav.range(of: Data("data".utf8)) else {
      print("Give a 16 kHz mono 16-bit WAV file."); return false
    }
    let pcm = Data(wav[(at.upperBound + 4)...])
    do {
      var partials = 0
      let session = Saaras(key: key) { _ in partials += 1 }
      for start in stride(from: 0, to: pcm.count, by: 3200) {
        session.send(pcm.subdata(in: start..<min(start + 3200, pcm.count)))
        try await Task.sleep(for: .milliseconds(100))
      }
      let text = try await session.finish()
      print("Saaras heard: \(text)")
      print("Live partials: \(partials)")
      print("Socket: \(session.fellBack ? "failed, used the REST fallback" : "worked")")
      try await Bulbul().speak("The check is done.", key: key)
      print("Bulbul spoke.")
      return true
    } catch {
      print("Failed: \(error.localizedDescription)")
      return false
    }
  }
}

/// Resumes a continuation one time only.
private final class Once: Sendable {
  private let waiting: Mutex<CheckedContinuation<String, Never>?>
  init(_ continuation: CheckedContinuation<String, Never>) { waiting = Mutex(continuation) }
  func finish(_ text: String) {
    waiting.withLock { $0?.resume(returning: text); $0 = nil }
  }
}
