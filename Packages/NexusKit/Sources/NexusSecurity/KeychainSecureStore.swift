#if canImport(Security)
import Foundation
import Security

/// Stores secrets in the data protection Keychain.
///
/// Items are readable only while the device is unlocked, only on this device,
/// and only if the device has a passcode. They are never synced or restored
/// onto another device. An actor, because Keychain calls block.
public actor KeychainSecureStore: SecureStore {
    private let service: String

    /// - Parameter service: Groups this app's items. Use the bundle identifier.
    public init(service: String) {
        self.service = service
    }

    public func secret(for key: SecureStoreKey) throws -> Sensitive<Data>? {
        var query = baseQuery(for: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try check(status)
        return (result as? Data).map(Sensitive.init)
    }

    public func save(_ secret: Sensitive<Data>, for key: SecureStoreKey) throws {
        let query = baseQuery(for: key)
        let attributes: [String: Any] = [
            kSecValueData as String: secret.reveal(),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        guard updateStatus == errSecItemNotFound else {
            return try check(updateStatus)
        }
        let newItem = query.merging(attributes) { _, new in new }
        try check(SecItemAdd(newItem as CFDictionary, nil))
    }

    public func remove(_ key: SecureStoreKey) throws {
        let status = SecItemDelete(baseQuery(for: key) as CFDictionary)
        if status == errSecItemNotFound { return }
        try check(status)
    }

    private func baseQuery(for key: SecureStoreKey) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
            kSecAttrSynchronizable as String: false,
            kSecUseDataProtectionKeychain as String: true,
        ]
    }

    private func check(_ status: OSStatus) throws {
        switch status {
        case errSecSuccess: return
        case errSecMissingEntitlement: throw SecureStoreError.missingEntitlement
        case errSecInteractionNotAllowed: throw SecureStoreError.deviceLocked
        default: throw SecureStoreError.keychain(status: status)
        }
    }
}
#endif
