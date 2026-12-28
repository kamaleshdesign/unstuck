import Foundation
import Testing
@testable import Unstuck

private func json(_ text: String) throws -> [String: Any] {
  try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
}

@Test func asksDictateForCleanTextInTheSpokenLanguage() throws {
  let request = Dictate.request(Data("RIFF".utf8), key: "secret-key")
  #expect(request.url?.absoluteString == "https://api.sarvam.ai/v2/dictate")
  #expect(request.value(forHTTPHeaderField: "api-subscription-key") == "secret-key")
  let body = String(decoding: try #require(request.httpBody), as: UTF8.self)
  for part in ["name=\"language_code\"\r\n\r\nauto\r\n", "name=\"mode\"\r\n\r\ntranscribe\r\n",
               "name=\"style\"\r\n\r\n{\"preset\":\"clean\"}\r\n", "filename=\"speech.wav\"", "Content-Type: audio/wav\r\n\r\nRIFF\r\n"] {
    #expect(body.contains(part), "\(part)")
  }
  #expect(!body.contains("secret-key"))
}

@Test func readsWhatDictateWrote() throws {
  let clean = try json(#"{"text":" நாளைக்கு வருவேன். ","transcript":"ம்ம் நாளைக்கு வருவேன்","language_code":"ta-IN","degraded":null}"#)
  #expect(Dictate.read(clean) == Dictate.Result(text: "நாளைக்கு வருவேன்.", cleaned: true, language: "ta-IN"))
  #expect(Dictate.read(try json(#"{"text":"raw words","language_code":null,"degraded":"llm_timeout"}"#))
    == Dictate.Result(text: "raw words", cleaned: false, language: nil))
  #expect(Dictate.read(try json(#"{"error":{"code":"service_overloaded"}}"#)) == nil)
}
