import Foundation

/// Names one secret in a `SecureStore`.
public struct SecureStoreKey: Hashable, Sendable {
    public let rawValue: String

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }
}

public enum SecureStoreError: Error, Equatable, Sendable {
    /// The app is not signed with the entitlements the Keychain requires.
    case missingEntitlement
    /// The device is locked, so the item cannot be read right now.
    case deviceLocked
    /// Any other Keychain failure, with its `OSStatus`.
    case keychain(status: Int32)

    /// A fixed name that is safe to log.
    public var logCode: StaticString {
        switch self {
        case .missingEntitlement: "keychain.missing-entitlement"
        case .deviceLocked: "keychain.device-locked"
        case .keychain: "keychain.failure"
        }
    }
}

/// Storage for small secrets. Values are wrapped in `Sensitive` on the way in
/// and out, so they cannot be printed by accident.
///
/// Phase 1 stores no secrets; this is the interface later phases must use.
/// Anything that is not secret belongs in NexusStorage.
public protocol SecureStore: Sendable {
    func secret(for key: SecureStoreKey) async throws -> Sensitive<Data>?
    func save(_ secret: Sensitive<Data>, for key: SecureStoreKey) async throws
    func remove(_ key: SecureStoreKey) async throws
}

/// Keeps secrets in memory only. For tests and previews.
public actor InMemorySecureStore: SecureStore {
    private var items: [SecureStoreKey: Sensitive<Data>] = [:]

    public init() {}

    public func secret(for key: SecureStoreKey) -> Sensitive<Data>? { items[key] }
    public func save(_ secret: Sensitive<Data>, for key: SecureStoreKey) { items[key] = secret }
    public func remove(_ key: SecureStoreKey) { items[key] = nil }
}
