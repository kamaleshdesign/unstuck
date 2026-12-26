import Foundation

/// Who does the thinking. Sarvam is the default and also hears and speaks. With the others, the Mac does both.
enum Provider: String, CaseIterable, Identifiable, Sendable {
  case sarvam, openai, claude, gemini

  var id: String { rawValue }

  var name: String {
    switch self {
    case .sarvam: "Sarvam"
    case .openai: "OpenAI"
    case .claude: "Claude"
    case .gemini: "Gemini"
    }
  }

  var company: String {
    switch self {
    case .sarvam: "Sarvam"
    case .openai: "OpenAI"
    case .claude: "Anthropic"
    case .gemini: "Google"
    }
  }

  var keyPage: URL {
    let page = switch self {
    case .sarvam: "https://dashboard.sarvam.ai"
    case .openai: "https://platform.openai.com/api-keys"
    case .claude: "https://platform.claude.com/settings/keys"
    case .gemini: "https://aistudio.google.com/apikey"
    }
    return URL(string: page)!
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
}
