import Foundation
import Security

/// Local-only iOS Keychain store for legitimate smartwatch connection credentials:
/// - Xiaomi BLE Auth Key (32-hex / 16 bytes)
/// - Optional Xiaomi Companion Device ID
/// - Approved CoreBluetooth peripheral identifier UUID
///
/// Uses `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` — zero iCloud upload, zero paid entitlements.
public final class KeychainAuthStore {
    public static let shared = KeychainAuthStore()

    private let service = "dev.fitface.ios.rw3a.standalone.keychain"

    public enum AccountKey: String {
        case authKeyHex = "xiaomi_auth_key_hex"
        case deviceID = "xiaomi_companion_device_id"
        case savedPeripheralUUID = "saved_ble_peripheral_uuid"
    }

    private init() {}

    @discardableResult
    public func save(_ value: String, for key: AccountKey) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return delete(key)
        }
        guard let data = trimmed.data(using: .utf8) else { return false }

        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue
        ]
        SecItemDelete(baseQuery as CFDictionary)

        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
    }

    public func load(_ key: AccountKey) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let str = String(data: data, encoding: .utf8) else {
            return nil
        }
        return str
    }

    @discardableResult
    public func delete(_ key: AccountKey) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    public var hasValidAuthKey: Bool {
        guard let hex = load(.authKeyHex), !hex.isEmpty else { return false }
        return (try? XiaomiCrypto.parseAuthKey(hexString: hex)) != nil
    }

    public var savedPeripheralID: UUID? {
        guard let raw = load(.savedPeripheralUUID) else { return nil }
        return UUID(uuidString: raw)
    }

    @discardableResult
    public func savePeripheralID(_ uuid: UUID?) -> Bool {
        if let uuid {
            return save(uuid.uuidString, for: .savedPeripheralUUID)
        }
        return delete(.savedPeripheralUUID)
    }
}
