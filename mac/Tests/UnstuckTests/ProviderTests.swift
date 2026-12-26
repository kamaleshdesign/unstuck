import Foundation
import Synchronization
import Testing
@testable import Unstuck

private var schema: [String: Any] { ["type": "object", "properties": ["a": ["type": "string"]], "required": ["a"], "additionalProperties": false] }

private func prompt(_ job: Prompt.Job = .move, picture: String? = nil) -> Prompt {
  Prompt(job: job, system: "Be brief.", user: "Hello", schema: job == .look ? nil : schema, name: "reply", strict: true, picture: picture, effort: "low")
}

private func body(_ prompt: Prompt, _ provider: Provider, plain: Bool = false) throws -> (URLRequest, [String: Any]) {
  let request = try LLM.request(prompt, ai: AI(provider: provider, key: "test-key"), plain: plain)
  return (request, try #require(try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any]))
}

@Test func sarvamIsTheDefaultAndItsKeyStaysWhereItWas() {
  #expect(Provider.allCases.first == .sarvam)
  #expect(Keychain.query(.sarvam)[kSecAttrAccount as String] as? String == "sarvam-api-key")
  #expect(Keychain.query(.sarvam)[kSecAttrService as String] as? String == "com.kamalesh.unstuck")
  #expect(Set(Provider.allCases.map(\.account)).count == Provider.allCases.count)
}

@Test func asksSarvamAsBefore() throws {
  let (request, sent) = try body(prompt(), .sarvam)
  #expect(request.url?.absoluteString == "https://api.sarvam.ai/v2/chat/completions")
  #expect(request.value(forHTTPHeaderField: "api-subscription-key") == "test-key")
  #expect(sent["model"] as? String == "sarvam-105b")
  #expect(sent["max_tokens"] as? Int == 4000)
  #expect(sent["reasoning_effort"] as? String == "low")
  #expect(((sent["response_format"] as? [String: Any])?["json_schema"] as? [String: Any])?["strict"] as? Bool == true)
  let look = try body(prompt(.look, picture: "AAAA"), .sarvam).1
  #expect(look["model"] as? String == "gemma4")
  #expect(look["max_tokens"] as? Int == 600)
  #expect(look["reasoning_effort"] == nil)
}

@Test func asksEachOtherProviderItsOwnWay() throws {
  let (openai, o) = try body(prompt(), .openai)
  #expect(openai.url?.host == "api.openai.com")
  #expect(openai.value(forHTTPHeaderField: "Authorization") == "Bearer test-key")
  #expect(o["max_completion_tokens"] != nil && o["max_tokens"] == nil && o["temperature"] == nil)

  let (claude, c) = try body(prompt(), .claude)
  #expect(claude.url?.absoluteString == "https://api.anthropic.com/v1/messages")
  #expect(claude.value(forHTTPHeaderField: "x-api-key") == "test-key")
  #expect(claude.value(forHTTPHeaderField: "anthropic-version") != nil)
  #expect(c["system"] as? String == "Be brief." && c["temperature"] == nil)
  #expect((c["messages"] as? [[String: Any]])?.map { $0["role"] as? String } == ["user"])
  #expect(((c["output_config"] as? [String: Any])?["format"] as? [String: Any])?["type"] as? String == "json_schema")

  let (gemini, g) = try body(prompt(), .gemini)
  #expect(gemini.url?.host == "generativelanguage.googleapis.com")
  #expect(g["model"] as? String == "gemini-3.8-flash")
  #expect(g["response_format"] != nil)
}

@Test func noKeyEverGoesInTheBody() throws {
  for provider in Provider.allCases {
    let data = try LLM.request(prompt(), ai: AI(provider: provider, key: "secret-123")).httpBody!
    #expect(!String(decoding: data, as: UTF8.self).contains("secret-123"), "\(provider)")
  }
}

@Test func showsEachProviderThePicture() throws {
  for provider in Provider.allCases {
    let data = try LLM.request(prompt(.look, picture: "QUJD"), ai: AI(provider: provider, key: "k")).httpBody!
    #expect(String(decoding: data, as: UTF8.self).contains("QUJD"), "\(provider)")
  }
}

@Test func readsEachKindOfReply() {
  let chat: [String: Any] = ["choices": [["message": ["content": "hi"]]]]
  let claude: [String: Any] = ["content": [["type": "thinking", "thinking": "hm"], ["type": "text", "text": "hi"]]]
  #expect(LLM.text(chat, from: .sarvam) == "hi")
  #expect(LLM.text(chat, from: .openai) == "hi")
  #expect(LLM.text(claude, from: .claude) == "hi")
  #expect(LLM.text(["content": [[String: Any]]()], from: .claude) == nil)
  #expect(String(decoding: LLM.json("```json\n{\"a\":1}\n```"), as: UTF8.self) == "{\"a\":1}")
}

@Test func asksAgainWithoutASchemaTheProviderRefuses() async throws {
  let bodies = Mutex<[String]>([])
  let answer = try await LLM.reply(prompt(), ai: AI(provider: .claude, key: "k")) { request, _ in
    let count = bodies.withLock { $0.append(String(decoding: request.httpBody!, as: UTF8.self)); return $0.count }
    if count == 1 { throw Sarvam.Failure("no", status: 400) }
    return ["content": [["type": "text", "text": "ok"]]]
  }
  #expect(answer == "ok")
  let sent = bodies.withLock { $0 }
  #expect(sent.count == 2 && sent[0].contains("output_config") && !sent[1].contains("output_config"))
  #expect(sent[1].contains("JSON schema"))
}

@Test func sarvamAndAWrongKeyAreNotAskedTwice() async {
  for (provider, status) in [(Provider.sarvam, 400), (.openai, 401)] {
    let count = Mutex(0)
    await #expect(throws: Sarvam.Failure.self) {
      _ = try await LLM.reply(prompt(), ai: AI(provider: provider, key: "k")) { _, _ in
        count.withLock { $0 += 1 }
        throw Sarvam.Failure("no", status: status)
      }
    }
    #expect(count.withLock { $0 } == 1)
  }
}

@Test func namesTheProviderThatFailed() {
  #expect(Sarvam.explain(401) == "Sarvam did not accept your key. Check it in Settings.")
  #expect(Sarvam.explain(401, .openai).hasPrefix("OpenAI"))
  #expect(Sarvam.explain(429, .claude).hasPrefix("Claude"))
  #expect(Sarvam.explain(400, .gemini).contains("key"))
}

@Test func keepsWordsFromBeforeAPause() {
  var fresh = Transcript()
  fresh.take("cut the", ended: false)
  fresh.take("Cut the silences", ended: true)
  fresh.take("add", ended: false)
  fresh.take("add captions", ended: true)
  #expect(fresh.text == "Cut the silences add captions")
  // Some recognizers carry on with the whole text instead of starting over.
  var whole = Transcript()
  whole.take("Cut the silences", ended: true)
  whole.take("cut the silences add captions", ended: false)
  whole.take("", ended: true)
  #expect(whole.text == "cut the silences add captions")
}

@Test func asksTheFreeProvidersTheirWay() throws {
  let (groq, g) = try body(prompt(.design), .groq)
  #expect(groq.url?.host == "api.groq.com")
  // Groq's free plan allows 8,000 tokens a minute.
  #expect(try #require(g["max_completion_tokens"] as? Int) < 6000)
  let (nvidia, n) = try body(prompt(), .nvidia)
  #expect(nvidia.url?.host == "integrate.api.nvidia.com")
  #expect(n["max_tokens"] != nil && n["response_format"] != nil)
}

@Test func ollamaNeedsNoKeyOnThisMac() throws {
  let local = try LLM.request(prompt(), ai: AI(provider: .ollama, key: ""))
  #expect(local.url?.absoluteString == "http://localhost:11434/v1/chat/completions")
  #expect(local.value(forHTTPHeaderField: "Authorization") == nil)
  let cloud = try LLM.request(prompt(), ai: AI(provider: .ollama, key: "k"))
  #expect(cloud.url?.host == "ollama.com")
  // Ollama Cloud takes no schema.
  #expect(!String(decoding: cloud.httpBody!, as: UTF8.self).contains("response_format"))
  #expect(Provider.allCases.filter { !$0.needsKey } == [.ollama])
}

@Test func aTypedModelReplacesTheUsualOne() {
  let ai = AI(provider: .groq, key: "k", model: "my-model")
  #expect(LLM.model(ai, .move) == "my-model" && LLM.model(ai, .design) == "my-model")
  #expect(LLM.model(ai, .look) == LLM.model(.groq, .look))
  #expect(LLM.model(AI(provider: .sarvam, key: "k"), .move) == "sarvam-105b")
}

@Test func theModelIsAskedForStepsFirstAndTheToolBeforeItsValue() throws {
  let data = try LLM.ordered(["flag": true, "value": "a \"b\"", "actions": [1], "tool": "x", "steps": [NSNull()]] as [String: Any])
  #expect(String(decoding: data, as: UTF8.self) == #"{"steps":[null],"actions":[1],"tool":"x","value":"a \"b\"","flag":true}"#)
}
