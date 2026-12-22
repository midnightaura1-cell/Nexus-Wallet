#if canImport(SwiftData)
import Foundation
import NexusCore
import SwiftData
import Testing
@testable import NexusStorage

// One at a time: SwiftData mixes up two versions of a table that are open at once in
// one process. The app only ever opens the current one.
@Suite(.serialized) struct StorageTests {
    private let sample = WatchedAddress(label: "Savings", address: "tb1qexample", network: .testnet4)

    @Test func dataSurvivesReopening() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Test.store")
        let changed = Preferences(
            network: .signet, isAppLockEnabled: true, lockDelay: .fiveMinutes,
            display: DisplayPreferences(
                currency: .jpy, unit: .satoshis, hidesAmounts: true, showsMarketPrices: false
            ),
            backendURL: URL(string: "https://wallet.example.com")
        )

        let first = try Persistence(.file(file))
        try await first.watchlist.add(sample)
        try await first.preferences.save(changed)

        let second = try Persistence(.file(file))
        #expect(try await second.watchlist.addresses(on: .testnet4) == [sample])
        #expect(try await second.watchlist.addresses(on: .signet).isEmpty)
        #expect(try await second.preferences.load() == changed)
    }

    @Test func cachesHoldingsPerNetwork() async throws {
        let persistence = try Persistence(.inMemory)
        try await persistence.watchlist.add(sample)
        let first = CachedHolding(id: sample.id, payload: Data("1".utf8), observedAt: Date(timeIntervalSince1970: 1))
        let other = CachedHolding(id: UUID(), payload: Data("2".utf8), observedAt: Date(timeIntervalSince1970: 2))
        try await persistence.cache.replace(on: .testnet4, with: [first])
        try await persistence.cache.replace(on: .mainnet, with: [other])
        #expect(try await persistence.cache.holdings(on: .testnet4) == [first])

        let updated = CachedHolding(id: sample.id, payload: Data("3".utf8), observedAt: Date(timeIntervalSince1970: 3))
        try await persistence.cache.replace(on: .testnet4, with: [updated])
        #expect(try await persistence.cache.holdings(on: .testnet4) == [updated])

        // Removing an address removes what was cached for it.
        try await persistence.watchlist.remove(id: sample.id)
        #expect(try await persistence.cache.holdings(on: .testnet4).isEmpty)
        #expect(try await persistence.cache.holdings(on: .mainnet) == [other])
        try await persistence.cache.removeAll()
        #expect(try await persistence.cache.holdings(on: .mainnet).isEmpty)
    }

    @Test func upgradesPhase1Database() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "Test.store")
        do {
            let schema = Schema(versionedSchema: NexusSchemaV1.self)
            let configuration = ModelConfiguration(schema: schema, url: file, cloudKitDatabase: .none)
            let context = ModelContext(try ModelContainer(for: schema, configurations: [configuration]))
            context.insert(NexusSchemaV1.PreferencesRecord(network: "signet", isAppLockEnabled: true))
            context.insert(NexusSchemaV1.WatchedAddressRecord(
                id: sample.id, label: sample.label, address: sample.address, network: "testnet4", addedAt: .now
            ))
            try context.save()
        }

        let upgraded = try Persistence(.file(file))
        #expect(try await upgraded.preferences.load() == Preferences(network: .signet, isAppLockEnabled: true))
        #expect(try await upgraded.watchlist.addresses(on: .testnet4) == [sample])
    }

    @Test func removes() async throws {
        let watchlist = try Persistence(.inMemory).watchlist
        try await watchlist.add(sample)
        try await watchlist.remove(id: sample.id)
        #expect(try await watchlist.addresses(on: .testnet4).isEmpty)
    }

    @Test func rejectsDuplicatesPerNetwork() async throws {
        let watchlist = try Persistence(.inMemory).watchlist
        try await watchlist.add(sample)
        await #expect(throws: StorageError.alreadyWatched) {
            try await watchlist.add(WatchedAddress(label: "Again", address: sample.address, network: .testnet4))
        }
        try await watchlist.add(WatchedAddress(label: "Signet", address: sample.address, network: .signet))
    }

    @Test func concurrentDuplicateAddsKeepOne() async throws {
        let watchlist = try Persistence(.inMemory).watchlist
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<20 {
                group.addTask {
                    try? await watchlist.add(WatchedAddress(label: "", address: "same", network: .testnet4))
                }
            }
        }
        #expect(try await watchlist.addresses(on: .testnet4).count == 1)
    }

    @Test func preferencesKeepOneRecord() async throws {
        let preferences = try Persistence(.inMemory).preferences
        #expect(try await preferences.load() == Preferences())
        try await preferences.save(Preferences(network: .signet))
        try await preferences.save(Preferences(network: .mainnet))
        #expect(try await preferences.load() == Preferences(network: .mainnet))
    }

    @Test func reportsUnusableDatabase() throws {
        // A file stands where the database folder should be.
        let blocker = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try Data().write(to: blocker)
        defer { try? FileManager.default.removeItem(at: blocker) }
        #expect(throws: StorageError.unavailable) {
            try Persistence(.file(blocker.appending(path: "Test.store")))
        }
    }
}
#endif
