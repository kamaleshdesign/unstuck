import AppKit
import Foundation

private struct Envelope<T: Decodable>: Decodable { let ok: Bool; let result: T?; let error: String? }

/// Starts resolve/bridge.py with Resolve's own Python and talks to it, one line at a time.
final class Bridge: @unchecked Sendable {
  static let python = "/Applications/DaVinci Resolve/DaVinci Resolve.app/Contents/Applications/ResolvePython"

  private let queue = DispatchQueue(label: "com.kamalesh.unstuck.resolve")
  private let lock = NSLock() // Guards `process`.
  private var process: Process?
  private var input: FileHandle? // Only touched on `queue`, as is `output`.
  private var output: FileHandle?
  private var pending = Data()
  private let script: String

  init(script: String = Bundle.main.path(forResource: "bridge", ofType: "py") ?? "") {
    self.script = script
  }

  /// Sends one command and returns its result as JSON. Cancelling the task ends the bridge.
  func call<Result: Decodable & Sendable>(_ command: String, _ args: [String: any Sendable] = [:], as type: Result.Type) async throws -> Result {
    let line = try JSONSerialization.data(withJSONObject: ["cmd": command, "args": args] as [String: Any]) + Data("\n".utf8)
    let answer: Data = try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { done in
        queue.async { done.resume(with: Swift.Result { try self.exchange(line) }) }
      }
    } onCancel: { self.end() }
    try Task.checkCancellation()
    let envelope = try JSONDecoder().decode(Envelope<Result>.self, from: answer)
    guard envelope.ok, let result = envelope.result else { throw Sarvam.Failure(envelope.error ?? "Resolve did not do that.") }
    return result
  }

  func end() {
    lock.withLock { process?.terminate(); process = nil }
  }

  private func exchange(_ line: Data) throws -> Data {
    if lock.withLock({ process?.isRunning != true }) { try start() }
    guard let input, let output else { throw Sarvam.Failure("I could not start the link to Resolve.") }
    try input.write(contentsOf: line)
    while true {
      if let end = pending.firstIndex(of: 10) {
        let answer = pending[..<end]
        pending = Data(pending[(end + 1)...])
        return Data(answer)
      }
      let more = output.availableData
      if more.isEmpty { end(); throw Sarvam.Failure("The link to Resolve closed.") }
      pending.append(more)
    }
  }

  private func start() throws {
    guard FileManager.default.isExecutableFile(atPath: Bridge.python) else {
      throw Sarvam.Failure("I need DaVinci Resolve Studio 21.1 or later in Applications.")
    }
    let p = Process(), inPipe = Pipe(), outPipe = Pipe()
    p.executableURL = URL(fileURLWithPath: Bridge.python)
    p.arguments = ["-u", script]
    p.standardInput = inPipe
    p.standardOutput = outPipe
    p.standardError = FileHandle.nullDevice
    try p.run()
    input = inPipe.fileHandleForWriting
    output = outPipe.fileHandleForReading
    pending = Data()
    lock.withLock { process = p }
  }
}
