import Foundation

/// One question to a text model, and how each provider wants to be asked.
struct Prompt {
  enum Job { case move, design, look }

  var job: Job
  var system: String
  var user: String
  var schema: [String: Any]?
  var name = "reply"
  /// Only true when the schema requires every field, which OpenAI's strict mode needs.
  var strict = false
  /// A PNG as base64, shown to the model with the words.
  var picture: String?
  /// Sarvam only. Others always think a little.
  var effort: String?
  var temperature = 0.1
}

enum LLM {
  typealias Send = @Sendable (URLRequest, Provider) async throws -> [String: Any]

  /// The model's words, or nil when it sent none.
  static func reply(_ prompt: Prompt, ai: AI, send: Send = { try await Sarvam.send($0, from: $1) }) async throws -> String? {
    do {
      return text(try await send(request(prompt, ai: ai), ai.provider), from: ai.provider)
    } catch let failure as Sarvam.Failure where failure.status == 400 && ai.provider != .sarvam && prompt.schema != nil {
      // A schema the provider will not take: describe it in words instead. The reply is checked in code either way.
      return text(try await send(request(prompt, ai: ai, plain: true), ai.provider), from: ai.provider)
    }
  }

  /// A typed model replaces the usual one, except for the picture check, which needs a model that sees.
  static func model(_ ai: AI, _ job: Prompt.Job) -> String {
    if let typed = ai.model, job != .look || ai.provider == .ollama { return typed }
    return model(ai.provider, job)
  }

  static func model(_ provider: Provider, _ job: Prompt.Job) -> String {
    switch provider {
    case .sarvam: job == .look ? "gemma4" : "sarvam-105b"
    case .openai: job == .move ? "gpt-6.1-terra" : "gpt-6.2-sol"
    case .claude: job == .move ? "claude-haiku-5-5" : "claude-sonnet-5-6"
    case .gemini: "gemini-3.8-flash"
    case .groq: job == .look ? "qwen/qwen3.8-27b" : "openai/gpt-oss-120b"
    case .nvidia: job == .look ? "nvidia/nemotron-3.5-super-vl-120b-a12b" : "nvidia/nemotron-3-super-120b-a12b"
    case .ollama: "gpt-oss:20b"
    }
  }

  static func request(_ prompt: Prompt, ai: AI, plain: Bool = false) throws -> URLRequest {
    // Ollama Cloud takes no schema, so it is described in words.
    let plain = plain || (ai.provider == .ollama && !ai.key.isEmpty)
    let url = switch ai.provider {
    case .sarvam: "https://\(Sarvam.host)/v2/chat/completions"
    case .openai: "https://api.openai.com/v1/chat/completions"
    case .claude: "https://api.anthropic.com/v1/messages"
    case .gemini: "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"
    case .groq: "https://api.groq.com/openai/v1/chat/completions"
    case .nvidia: "https://integrate.api.nvidia.com/v1/chat/completions"
    case .ollama: ai.key.isEmpty ? "http://localhost:11434/v1/chat/completions" : "https://ollama.com/v1/chat/completions"
    }
    var request = URLRequest(url: URL(string: url)!)
    request.httpMethod = "POST"
    // A model running on this Mac can be slow to start.
    request.timeoutInterval = ai.provider == .sarvam ? (prompt.job == .design ? 60 : 40) : ai.provider == .ollama ? 300 : 90
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    switch ai.provider {
    case .sarvam: request.setValue(ai.key, forHTTPHeaderField: "api-subscription-key")
    case .openai, .gemini, .groq, .nvidia, .ollama:
      if !ai.key.isEmpty { request.setValue("Bearer \(ai.key)", forHTTPHeaderField: "Authorization") }
    case .claude:
      request.setValue(ai.key, forHTTPHeaderField: "x-api-key")
      request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
    }
    let content = try body(prompt, ai: ai, plain: plain)
    request.httpBody = prompt.job == .move ? try ordered(content) : try JSONSerialization.data(withJSONObject: content)
    return request
  }

  private static func body(_ prompt: Prompt, ai: AI, plain: Bool) throws -> [String: Any] {
    let provider = ai.provider
    var system = prompt.system
    if plain, let schema = prompt.schema {
      let text = String(decoding: try JSONSerialization.data(withJSONObject: schema, options: .sortedKeys), as: UTF8.self)
      system += "\nReply with one JSON object and nothing else. It must match this JSON schema:\n\(text)"
    }
    let schema = plain ? nil : prompt.schema
    /// Thinking counts toward the limit, so the others get more room.
    /// Groq's free plan counts the limit asked for against 8,000 tokens a minute.
    let room = switch provider {
    case .sarvam: prompt.job == .look ? 600 : 4000
    case .groq: prompt.job == .look ? 1500 : prompt.job == .move ? 3000 : 4500
    default: prompt.job == .look ? 2000 : prompt.job == .move ? 8000 : 16000
    }

    var user: Any = prompt.user
    if let picture = prompt.picture {
      let words: [String: Any] = ["type": "text", "text": prompt.user]
      let image: [String: Any] = provider == .claude
        ? ["type": "image", "source": ["type": "base64", "media_type": "image/png", "data": picture]]
        : ["type": "image_url", "image_url": ["url": "data:image/png;base64,\(picture)"]]
      user = provider == .claude ? [image, words] : [words, image]
    }
    var messages: [[String: Any]] = [["role": "user", "content": user]]
    if provider != .claude && !system.isEmpty { messages.insert(["role": "system", "content": system], at: 0) }

    var body: [String: Any] = ["model": model(ai, prompt.job), "messages": messages]
    switch provider {
    case .claude:
      body["max_tokens"] = room
      if !system.isEmpty { body["system"] = system }
      // No temperature: these models refuse it.
      if !plain {
        var output: [String: Any] = ["effort": "low"]
        if let schema { output["format"] = ["type": "json_schema", "schema": schema] }
        body["output_config"] = output
      }
    case .openai, .groq:
      body["max_completion_tokens"] = room
      if !plain { body["reasoning_effort"] = "low" }
    case .gemini:
      // Its OpenAI-style page names no token limit field, so the model's own limit applies.
      if !plain { body["reasoning_effort"] = "low" }
    case .nvidia, .ollama:
      body["max_tokens"] = room
      if !plain { body["reasoning_effort"] = "low" }
    case .sarvam:
      body["max_tokens"] = room
      body["temperature"] = prompt.temperature
      if prompt.job != .look { body["reasoning_effort"] = prompt.effort.map { $0 as Any } ?? NSNull() }
    }
    if provider != .claude, let schema {
      body["response_format"] = ["type": "json_schema", "json_schema": [
        "name": prompt.name, "schema": schema, "strict": provider == .sarvam || prompt.strict,
      ] as [String: Any]]
    }
    return body
  }

  /// The model writes fields in the schema's order, which a Swift dictionary shuffles on every launch.
  /// It must plan the steps before the actions, and name a tool before its value.
  static func ordered(_ value: Any) throws -> Data {
    let first = ["steps", "actions", "title", "done", "tool", "value", "flag"]
    func rank(_ key: String) -> Int { first.firstIndex(of: key) ?? first.count }
    func scalar(_ value: Any) throws -> String {
      String(decoding: try JSONSerialization.data(withJSONObject: value, options: .fragmentsAllowed), as: UTF8.self)
    }
    func write(_ value: Any) throws -> String {
      if let object = value as? [String: Any] {
        let keys = object.keys.sorted { (rank($0), $0) < (rank($1), $1) }
        return "{" + (try keys.map { try scalar($0) + ":" + write(object[$0]!) }).joined(separator: ",") + "}"
      }
      if let list = value as? [Any] { return "[" + (try list.map(write)).joined(separator: ",") + "]" }
      return try scalar(value)
    }
    return Data(try write(value).utf8)
  }

  static func text(_ reply: [String: Any], from provider: Provider) -> String? {
    if provider == .claude {
      let parts = (reply["content"] as? [[String: Any]] ?? []).compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : nil }
      return parts.isEmpty ? nil : parts.joined()
    }
    let message = (reply["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any]
    return message?["content"] as? String
  }

  /// The JSON object inside a reply, without any code fence or words around it.
  static func json(_ content: String) -> Data {
    guard let start = content.firstIndex(of: "{"), let end = content.lastIndex(of: "}"), start < end else { return Data(content.utf8) }
    return Data(content[start...end].utf8)
  }
}
