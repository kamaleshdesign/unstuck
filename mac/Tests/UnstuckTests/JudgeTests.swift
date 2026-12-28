import Foundation
import Testing
@testable import Unstuck

/// The shape Prism answers with, as in its API reference. The numbers are from a real call.
private let sample = #"""
{"model":"sarvam-prism","answers":{
  "kind":{"type":"choice","choice":"apps","confidence":0.94,"probabilities":{"apps":0.95,"video":0.01}},
  "finished":{"type":"noul","noul":0.02}},
 "usage":{"input_tokens":190,"output_tokens":0}}
"""#

private func json(_ text: String) throws -> [String: Any] {
  try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
}

@Test func readsWhatPrismSays() throws {
  // The probability of the choice, not the confidence.
  #expect(Judge.read(try json(sample)) == Judge.Verdict(kind: "apps", kindChance: 0.95, finished: 0.02))
}

@Test func aFailedPrismCallGivesNoVerdict() throws {
  #expect(Judge.read(try json(#"{"error":{"message":"Model overloaded","code":"model_overloaded"}}"#)) == nil)
  #expect(Judge.read(try json(#"{"answers":{"finished":{"type":"noul","noul":0.9}}}"#)) == nil)
}

@Test func asksPrismBothQuestions() throws {
  let body = Judge.body(task: "Write 100", done: [])
  #expect(body["model"] as? String == "sarvam-prism")
  #expect((body["state"] as? [String: Any])?["done_so_far"] as? [String] == ["Nothing yet"])
  let questions = try #require(body["questions"] as? [String: [String: Any]])
  #expect(questions["finished"]?["type"] as? String == "noul")
  #expect((questions["kind"]?["criteria"] as? [String: String])?.keys.contains("not_a_task") == true)
  #expect(JSONSerialization.isValidJSONObject(body))
}
