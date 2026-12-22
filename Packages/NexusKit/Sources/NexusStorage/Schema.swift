#if canImport(SwiftData)
import Foundation
import SwiftData

// The database tables. To change one in a released app, add a NexusSchemaV2 and
// a migration stage; never edit a version that users already have on disk.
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

enum NexusMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [NexusSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

typealias WatchedAddressRecord = NexusSchemaV1.WatchedAddressRecord
typealias PreferencesRecord = NexusSchemaV1.PreferencesRecord
#endif
