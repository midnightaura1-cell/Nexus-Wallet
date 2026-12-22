#if canImport(SwiftData)
import Foundation
import SwiftData

// The database tables. To change one in a released app, add the next
// version and a migration stage; never edit a version that users already have on disk.
// Records stay inside this module: other code uses the plain value types.

enum NexusSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [WatchedAddressRecord.self, PreferencesRecord.self] }

    @Model
    final class WatchedAddressRecord {
        @Attribute(.unique) var id: UUID
        var label: String
        var address: String
        /// Raw value of `BitcoinNetwork`.
        var network: String
        var addedAt: Date

        init(id: UUID, label: String, address: String, network: String, addedAt: Date) {
            self.id = id
            self.label = label
            self.address = address
            self.network = network
            self.addedAt = addedAt
        }
    }

    /// Holds at most one row.
    @Model
    final class PreferencesRecord {
        var network: String
        var isAppLockEnabled: Bool

        init(network: String, isAppLockEnabled: Bool) {
            self.network = network
            self.isAppLockEnabled = isAppLockEnabled
        }
    }
}

/// Phase 2: adds display settings and the App Lock delay.
enum NexusSchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)
    static var models: [any PersistentModel.Type] {
        [NexusSchemaV1.WatchedAddressRecord.self, PreferencesRecord.self]
    }

    /// Holds at most one row. The defaults fill in rows saved by version 1.
    @Model
    final class PreferencesRecord {
        var network: String
        var isAppLockEnabled: Bool
        var lockDelay: Int = 0
        var currency: String = "USD"
        var unit: String = "bitcoin"
        var hidesAmounts: Bool = false
        var showsMarketPrices: Bool = true

        init(network: String, isAppLockEnabled: Bool) {
            self.network = network
            self.isAppLockEnabled = isAppLockEnabled
        }
    }
}

/// Phase 3: adds the backend address and the offline cache.
enum NexusSchemaV3: VersionedSchema {
    static let versionIdentifier = Schema.Version(3, 0, 0)
    static var models: [any PersistentModel.Type] {
        [NexusSchemaV1.WatchedAddressRecord.self, PreferencesRecord.self, CachedHoldingRecord.self]
    }

    /// Holds at most one row. The defaults fill in rows saved by earlier versions.
    @Model
    final class PreferencesRecord {
        var network: String
        var isAppLockEnabled: Bool
        var lockDelay: Int = 0
        var currency: String = "USD"
        var unit: String = "bitcoin"
        var hidesAmounts: Bool = false
        var showsMarketPrices: Bool = true
        var backendURL: String?

        init(network: String, isAppLockEnabled: Bool) {
            self.network = network
            self.isAppLockEnabled = isAppLockEnabled
        }
    }

    @Model
    final class CachedHoldingRecord {
        @Attribute(.unique) var id: UUID
        var network: String
        var payload: Data
        var observedAt: Date

        init(id: UUID, network: String, payload: Data, observedAt: Date) {
            self.id = id
            self.network = network
            self.payload = payload
            self.observedAt = observedAt
        }
    }
}

enum NexusMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [NexusSchemaV1.self, NexusSchemaV2.self, NexusSchemaV3.self]
    }
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: NexusSchemaV1.self, toVersion: NexusSchemaV2.self),
            .lightweight(fromVersion: NexusSchemaV2.self, toVersion: NexusSchemaV3.self),
        ]
    }
}

typealias CurrentSchema = NexusSchemaV3
typealias WatchedAddressRecord = NexusSchemaV1.WatchedAddressRecord
typealias PreferencesRecord = NexusSchemaV3.PreferencesRecord
typealias CachedHoldingRecord = NexusSchemaV3.CachedHoldingRecord
#endif
