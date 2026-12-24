import Foundation
import Security

/// Local-only iOS Keychain storage for the user's optional Xiaomi BLE Auth Key.
///
/// Uses `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` (zero iCloud sync, zero paid entitlements,
/// fully compatible with free Apple Developer accounts and SideStore signing).
public final class KeychainStore {
    public static let shared = KeychainStore()

    private let service = "dev.fitface.ios.rw3a.keychain"
    private let authKeyAccount = "xiaomi_ble_auth_key_hex"

    private init() {}

    @discardableResult
    public func saveAuthKeyHex(_ hex: String) -> Bool {
        let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return deleteAuthKey()
        }
        guard let data = trimmed.data(using: .utf8) else { return false }

        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: authKeyAccount
        ]
        SecItemDelete(baseQuery as CFDictionary)

        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly

        return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
    }

    public func loadAuthKeyHex() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: authKeyAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let value = String(data: data, encoding: .utf8) else {
            return nil
        }
        return value
    }

    @discardableResult
    public func deleteAuthKey() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: authKeyAccount
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    public var hasValidAuthKey: Bool {
        guard let hex = loadAuthKeyHex(), !hex.isEmpty else { return false }
        return (try? XiaomiCrypto.parseAuthKey(hexString: hex)) != nil
    }
}
