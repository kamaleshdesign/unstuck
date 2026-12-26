import Foundation

/// Who does the thinking. Sarvam is the default and also hears and speaks. With the others, the Mac does both.
enum Provider: String, CaseIterable, Identifiable, Sendable {
  case sarvam, openai, claude, gemini, groq, nvidia, ollama

  var id: String { rawValue }

  var name: String {
    switch self {
    case .sarvam: "Sarvam"
    case .openai: "OpenAI"
    case .claude: "Claude"
    case .gemini: "Gemini"
    case .groq: "Groq"
    case .nvidia: "NVIDIA"
    case .ollama: "Ollama"
    }
  }

  var company: String {
    switch self {
    case .sarvam: "Sarvam"
    case .openai: "OpenAI"
    case .claude: "Anthropic"
    case .gemini: "Google"
    case .groq: "Groq"
    case .nvidia: "NVIDIA"
    case .ollama: "Ollama"
    }
  }

  var keyPage: URL {
    let page = switch self {
    case .sarvam: "https://dashboard.sarvam.ai"
    case .openai: "https://platform.openai.com/api-keys"
    case .claude: "https://platform.claude.com/settings/keys"
    case .gemini: "https://aistudio.google.com/apikey"
    case .groq: "https://console.groq.com/keys"
    case .nvidia: "https://build.nvidia.com"
    case .ollama: "https://ollama.com/download"
    }
    return URL(string: page)!
  }

  /// Ollama runs on this Mac with no key. A key is only for Ollama Cloud.
  var needsKey: Bool { self != .ollama }

  /// What the person should know about cost and limits, shown in Settings.
  var terms: String {
    switch self {
    case .sarvam, .openai, .claude: ""
    case .gemini: "Gemini has a free tier with limits."
    case .groq: "Groq has a free plan with low limits, so a long task or a design may have to wait a minute."
    case .nvidia: "NVIDIA's free key is for trying models out, under its trial terms."
    case .ollama: "Free with no key: Ollama runs the model on this Mac, so install it and download a model first. A key uses Ollama Cloud instead, which charges for use."
    }
  }

  /// The model the person typed, if any. Free model lists change often.
  var chosenModel: String? {
    get {
      let typed = UserDefaults.standard.string(forKey: "model-\(rawValue)")?.trimmingCharacters(in: .whitespacesAndNewlines)
      return typed?.isEmpty == false ? typed : nil
    }
    nonmutating set { UserDefaults.standard.set(newValue, forKey: "model-\(rawValue)") }
  }

  /// The Keychain account. Sarvam's is the one earlier builds used.
  var account: String { "\(rawValue)-api-key" }

  private static let setting = "provider"
  static var saved: Provider { UserDefaults.standard.string(forKey: setting).flatMap(Provider.init) ?? .sarvam }
  func remember() { UserDefaults.standard.set(rawValue, forKey: Provider.setting) }
}

/// A provider and its key.
struct AI: Sendable {
  var provider: Provider
  var key: String
  /// Instead of the provider's usual model.
  var model: String?
}
