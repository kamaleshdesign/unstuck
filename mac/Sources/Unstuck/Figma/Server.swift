import Foundation
import Network

/// Talks to the Figma plugin on this Mac only. The plugin asks for work and posts back what happened.
/// Its requests come from a "null" origin, so any web page could try too: nothing is answered without the pairing code.
final class PluginServer: @unchecked Sendable {
  static let port: UInt16 = 4555
  private static let largest = 12_000_000

  struct Request: Equatable { var method: String; var path: String; var headers: [String: String]; var bodyLength: Int; var headerEnd: Int }

  private let queue = DispatchQueue(label: "com.kamalesh.unstuck.figma")
  // Everything below is only touched on `queue`.
  private var listener: NWListener?
  private var code = ""
  private var waiting: NWConnection?
  private var jobs: [(id: String, body: Data)] = []
  private var replies: [String: CheckedContinuation<Data, Error>] = [:]
  private var seen = Date.distantPast

  /// Six letters and digits, without the ones that look alike.
  static func newCode() -> String {
    String((0..<6).map { _ in "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".randomElement()! })
  }

  func start(code: String, port: UInt16 = PluginServer.port) throws {
    let parameters = NWParameters.tcp
    parameters.requiredInterfaceType = .loopback
    parameters.allowLocalEndpointReuse = true
    let listener = try NWListener(using: parameters, on: NWEndpoint.Port(rawValue: port)!)
    listener.newConnectionHandler = { [weak self] connection in
      guard let self else { return }
      connection.start(queue: self.queue)
      self.read(connection, Data())
    }
    queue.sync { self.code = code; self.listener = listener }
    listener.start(queue: queue)
  }

  func stop() {
    queue.sync {
      listener?.cancel()
      listener = nil
      waiting?.cancel()
      waiting = nil
    }
    abandon()
  }

  /// True while the plugin is asking for work.
  var connected: Bool {
    queue.sync { Date().timeIntervalSince(seen) < 30 || !replies.isEmpty && Date().timeIntervalSince(seen) < 60 }
  }

  /// Gives the plugin one job and returns its answer, as JSON.
  func run(_ job: [String: Any]) async throws -> Data {
    let id = UUID().uuidString
    var job = job
    job["id"] = id
    let body = try JSONSerialization.data(withJSONObject: job)
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { reply in
        queue.async {
          self.replies[id] = reply
          self.jobs.append((id, body))
          self.hand()
          self.queue.asyncAfter(deadline: .now() + 60) {
            self.finish(id, .failure(Sarvam.Failure("The Figma plugin did not answer. Check that it is still open.")))
          }
        }
      }
    } onCancel: {
      queue.async { self.finish(id, .failure(CancellationError())) }
    }
  }

  /// Drops every job that has not finished.
  func abandon() {
    queue.async { for id in Array(self.replies.keys) { self.finish(id, .failure(CancellationError())) } }
  }

  private func finish(_ id: String, _ result: Result<Data, Error>) {
    jobs.removeAll { $0.id == id }
    replies.removeValue(forKey: id)?.resume(with: result)
  }

  private func hand() {
    guard let connection = waiting, !jobs.isEmpty else { return }
    waiting = nil
    respond(connection, "200 OK", jobs.removeFirst().body)
  }

  static func parse(_ data: Data) -> Request? {
    guard let end = data.range(of: Data("\r\n\r\n".utf8)),
          let head = String(data: data[..<end.lowerBound], encoding: .utf8) else { return nil }
    var lines = head.components(separatedBy: "\r\n")
    let first = lines.removeFirst().split(separator: " ")
    guard first.count >= 2 else { return nil }
    var headers: [String: String] = [:]
    for line in lines {
      guard let colon = line.firstIndex(of: ":") else { continue }
      headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
    }
    return Request(method: String(first[0]), path: String(first[1]), headers: headers,
                   bodyLength: Int(headers["content-length"] ?? "") ?? 0, headerEnd: end.upperBound - data.startIndex)
  }

  private func read(_ connection: NWConnection, _ received: Data) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, complete, error in
      guard let self else { return }
      let all = received + (data ?? Data())
      if let request = PluginServer.parse(all) {
        // Refused before any body is read.
        if request.method == "OPTIONS" { return self.respond(connection, "204 No Content") }
        guard !self.code.isEmpty, request.headers["x-unstuck-code"] == self.code else {
          return self.queue.asyncAfter(deadline: .now() + 0.5) { self.respond(connection, "403 Forbidden") }
        }
        guard request.bodyLength >= 0, request.bodyLength <= PluginServer.largest else { return connection.cancel() }
        if all.count >= request.headerEnd + request.bodyLength {
          return self.handle(request, all.dropFirst(request.headerEnd), connection)
        }
      } else if all.count > 16_000 {
        return connection.cancel()
      }
      if complete || error != nil { return connection.cancel() }
      self.read(connection, all)
    }
  }

  private func handle(_ request: Request, _ body: Data, _ connection: NWConnection) {
    seen = Date()
    switch (request.method, request.path) {
    case ("GET", "/next"):
      if let older = waiting { respond(older, "204 No Content") }
      waiting = connection
      hand()
      queue.asyncAfter(deadline: .now() + 20) {
        guard self.waiting === connection else { return }
        self.waiting = nil
        self.seen = Date()
        self.respond(connection, "204 No Content")
      }
    case ("POST", "/result"):
      if let answer = try? JSONSerialization.jsonObject(with: Data(body)) as? [String: Any], let id = answer["id"] as? String {
        if answer["ok"] as? Bool == true, let result = try? JSONSerialization.data(withJSONObject: answer["result"] ?? [:]) {
          finish(id, .success(result))
        } else {
          finish(id, .failure(Sarvam.Failure("Figma said: \(String((answer["error"] as? String ?? "it did not work").prefix(160)))")))
        }
      }
      respond(connection, "204 No Content")
    default:
      respond(connection, "404 Not Found")
    }
  }

  private func respond(_ connection: NWConnection, _ status: String, _ body: Data = Data()) {
    let head = """
      HTTP/1.1 \(status)\r
      Access-Control-Allow-Origin: *\r
      Access-Control-Allow-Headers: Content-Type, X-Unstuck-Code\r
      Access-Control-Allow-Methods: GET, POST, OPTIONS\r
      Access-Control-Allow-Private-Network: true\r
      Content-Type: application/json\r
      Content-Length: \(body.count)\r
      Connection: close\r
      \r\n
      """
    connection.send(content: Data(head.utf8) + body, completion: .contentProcessed { _ in connection.cancel() })
  }
}
