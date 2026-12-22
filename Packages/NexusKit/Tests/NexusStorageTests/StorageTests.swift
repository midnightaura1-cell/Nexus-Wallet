#if canImport(SwiftData)
import Foundation
import NexusCore
import Testing
@testable import NexusStorage

@Suite struct StorageTests {
    private let sample = WatchedAddress(label: "Savings", address: "tb1qexample", network: .testnet4)

    @Test func dataSurvivesReopening() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Test.store")
        let changed = Preferences(network: .signet, isAppLockEnabled: true)

        let first = try Persistence(.file(file))
        try await first.watchlist.add(sample)
        try await first.preferences.save(changed)

        let second = try Persistence(.file(file))
        #expect(try await second.watchlist.addresses(on: .testnet4) == [sample])
        #expect(try await second.watchlist.addresses(on: .signet).isEmpty)
        #expect(try await second.preferences.load() == changed)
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
