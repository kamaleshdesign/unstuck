import Foundation
import Security

/// The Sarvam key lives in the macOS Keychain and nowhere else.
enum Keychain {
  private static var query: [String: Any] { [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "com.kamalesh.unstuck",
    kSecAttrAccount as String: "sarvam-api-key",
  ] }

  /// This can wait on a macOS dialog, so never call it from the main thread of the app.
  static func readKey() -> String? {
    var q = query
    q[kSecReturnData as String] = true
    var out: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
    return String(data: data, encoding: .utf8)
  }

  /// An empty string removes the key.
  @discardableResult
  static func saveKey(_ key: String) -> Bool {
    SecItemDelete(query as CFDictionary)
    let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
    if key.isEmpty { return true }
    var q = query
    q[kSecValueData as String] = Data(key.utf8)
    return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
  }
}
