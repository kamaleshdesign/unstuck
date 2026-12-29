import Foundation
import Security

/// API keys live in the macOS Keychain and nowhere else, one for each provider.
enum Keychain {
  static func query(_ provider: Provider) -> [String: Any] { [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "com.kamalesh.unstuck",
    kSecAttrAccount as String: provider.account,
  ] }

  /// This can wait on a macOS dialog, so never call it from the main thread of the app.
  static func readKey(_ provider: Provider) -> String? {
    var q = query(provider)
    q[kSecReturnData as String] = true
    var out: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
    return String(data: data, encoding: .utf8)
  }

  /// An empty string removes the key.
  @discardableResult
  static func saveKey(_ key: String, for provider: Provider) -> Bool {
    SecItemDelete(query(provider) as CFDictionary)
    let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
    if key.isEmpty { return true }
    var q = query(provider)
    q[kSecValueData as String] = Data(key.utf8)
    return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
  }

  // MARK: The voice agent's key, which Sarvam gives out separately

  private static var voice: [String: Any] { [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "com.kamalesh.unstuck",
    kSecAttrAccount as String: "voice-agents",
  ] }

  static func readVoiceKey() -> String? {
    var q = voice
    q[kSecReturnData as String] = true
    var out: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
    return String(data: data, encoding: .utf8)
  }

  /// An empty string removes the key.
  @discardableResult
  static func saveVoiceKey(_ key: String) -> Bool {
    SecItemDelete(voice as CFDictionary)
    let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
    if key.isEmpty { return true }
    var q = voice
    q[kSecValueData as String] = Data(key.utf8)
    return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
  }
}
