import Foundation

/// The languages Unstuck answers in. The screens and the thinking stay in English.
enum Language {
  static let english = "en-IN"
  /// The voice Unstuck replies with, and a second one that `--say` uses to play the person.
  private static let speakers: [String: (reply: String, other: String)] = [
    "en-IN": ("simran_en_customer", "shubh_en_narration"),
    "ta-IN": ("nila_ta_customer", "gokul_ta_narration"),
    "ml-IN": ("anagha_ml_companion", "midhun_ml_companion"),
    "hi-IN": ("simran_hi_assistant", "rahul_hi_conversational"),
    "te-IN": ("pooja_te_conversation", "tarun_te_narration"),
    "kn-IN": ("sahana_kn_customer", "chetan_kn_conversation"),
    "bn-IN": ("roopa_bn_conversational", "arnab_bn_conversation"),
    "mr-IN": ("ishita_mr_conversational", "soham_mr_narration"),
    "gu-IN": ("pooja_gu_customer", "bhavik_gu_conversation"),
    "pa-IN": ("anand_pa_customer", "harpreet_pa_narration"),
    // Odia speaker names say "or", while the language code is "od".
    "od-IN": ("ipsita_or_customer", "debasish_or_narration"),
  ]

  /// The language to answer in, for the language that was heard.
  static func reply(to heard: String?) -> String {
    heard.map(code).flatMap { speakers[$0] == nil ? nil : $0 } ?? english
  }

  /// Realtime speech to text calls Odia "or-IN". Everything else at Sarvam calls it "od-IN".
  static func code(_ heard: String) -> String { heard == "or-IN" ? "od-IN" : heard }

  static func replySpeaker(_ code: String) -> String { speakers[code]?.reply ?? speakers[english]!.reply }
  static func otherSpeaker(_ code: String) -> String { speakers[code]?.other ?? speakers[english]!.other }

  static func translation(_ text: String, to code: String) -> [String: Any] {
    ["input": String(text.prefix(1000)), "source_language_code": english, "target_language_code": code,
     "model": "mayura:v1", "mode": "modern-colloquial"]
  }

  static func translate(_ text: String, to code: String, key: String) async throws -> String {
    var request = Sarvam.request("/translate", key: key)
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: translation(text, to: code))
    guard let words = try await Sarvam.send(request)["translated_text"] as? String, !words.isEmpty else {
      throw Sarvam.Failure("Sarvam sent no translation.")
    }
    return words
  }
}
