#if canImport(SwiftData)
import Foundation
import SwiftData

/// Opens the SwiftData database and hands out the repositories that use it.
public struct Persistence: Sendable {
    public enum Location: Sendable {
        /// A database file. Its folder is created if needed.
        case file(URL)
        /// Discarded when the app quits. For tests and previews.
        case inMemory
    }

    public let watchlist: any WatchlistRepository
    public let preferences: any PreferencesRepository
    public let cache: any HoldingCache

    public init(_ location: Location) throws(StorageError) {
        let container: ModelContainer
        do {
            let schema = Schema(versionedSchema: CurrentSchema.self)
            let configuration: ModelConfiguration
            switch location {
            case .file(let url):
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true
                )
                // iCloud sync is off: a watchlist reveals what its owner holds.
                configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            case .inMemory:
                configuration = ModelConfiguration(
                    schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none
                )
            }
            container = try ModelContainer(
                for: schema, migrationPlan: NexusMigrationPlan.self, configurations: [configuration]
            )
        } catch {
            throw .unavailable
        }
        watchlist = SwiftDataWatchlistRepository(modelContainer: container)
        preferences = SwiftDataPreferencesRepository(modelContainer: container)
        cache = SwiftDataHoldingCache(modelContainer: container)
    }
}
#endif
