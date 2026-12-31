import Foundation
import Security

/// Local-only iOS Keychain store for per-device smartwatch credentials:
/// - Xiaomi BLE Auth Key (32-hex / 16 bytes), scoped per device (MAC or peripheral UUID)
/// - Optional Xiaomi Companion Device ID
/// - Approved CoreBluetooth peripheral identifier UUID
///
/// Uses `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` — zero iCloud upload, zero paid entitlements,
/// and NEVER logs or exports raw key material.
public final class KeychainAuthStore {
    public static let shared = KeychainAuthStore()

    private let service = "dev.fitface.ios.rw3a.standalone.keychain"

    public enum AccountKey: String {
        case authKeyHex = "xiaomi_auth_key_hex"
        case deviceID = "xiaomi_companion_device_id"
        case savedPeripheralUUID = "saved_ble_peripheral_uuid"
    }

    private init() {}

    public static func scopedAccountName(base: AccountKey, deviceScope: String?) -> String {
        guard let raw = deviceScope?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return base.rawValue
        }
        let cleaned = raw.uppercased().filter { "0123456789ABCDEF-".contains($0) }
        guard !cleaned.isEmpty else { return base.rawValue }
        return "\(base.rawValue)::\(cleaned)"
    }

    @discardableResult
    public func save(_ value: String, for key: AccountKey, deviceScope: String? = nil) -> Bool {
        let account = Self.scopedAccountName(base: key, deviceScope: deviceScope)
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return deleteAccount(account)
        }
        guard let data = trimmed.data(using: .utf8) else { return false }

        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(baseQuery as CFDictionary)

        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
    }

    public func load(_ key: AccountKey, deviceScope: String? = nil, fallbackToDefault: Bool = true) -> String? {
        if let scope = deviceScope, !scope.isEmpty {
            let scoped = Self.scopedAccountName(base: key, deviceScope: scope)
            if let value = loadAccount(scoped) {
                return value
            }
            if !fallbackToDefault {
                return nil
            }
        }
        return loadAccount(key.rawValue)
    }

    @discardableResult
    public func delete(_ key: AccountKey, deviceScope: String? = nil) -> Bool {
        deleteAccount(Self.scopedAccountName(base: key, deviceScope: deviceScope))
    }

    public func hasValidAuthKey(forDevice deviceScope: String? = nil) -> Bool {
        guard let hex = load(.authKeyHex, deviceScope: deviceScope), !hex.isEmpty else { return false }
        return (try? XiaomiCrypto.parseAuthKey(hexString: hex)) != nil
    }

    public var hasValidAuthKey: Bool {
        hasValidAuthKey(forDevice: nil)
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

    private func loadAccount(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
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

    private func deleteAccount(_ account: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
