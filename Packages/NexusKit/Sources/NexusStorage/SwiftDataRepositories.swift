#if canImport(SwiftData)
import Foundation
import NexusCore
import SwiftData

// Each repository is an actor with its own ModelContext. No method suspends
// part-way, so concurrent calls run one after another and cannot interleave.

@ModelActor
actor SwiftDataWatchlistRepository: WatchlistRepository {
    func addresses(on network: BitcoinNetwork) throws -> [WatchedAddress] {
        let name = network.rawValue
        let records = try modelContext.read(FetchDescriptor<WatchedAddressRecord>(
            predicate: #Predicate { $0.network == name },
            sortBy: [SortDescriptor(\.addedAt)]
        ))
        return records.map {
            WatchedAddress(id: $0.id, label: $0.label, address: $0.address, network: network)
        }
    }

    func add(_ new: WatchedAddress) throws {
        let name = new.network.rawValue
        let address = new.address
        let duplicates = try modelContext.read(FetchDescriptor<WatchedAddressRecord>(
            predicate: #Predicate { $0.network == name && $0.address == address }
        ))
        guard duplicates.isEmpty else { throw StorageError.alreadyWatched }

        modelContext.insert(WatchedAddressRecord(
            id: new.id, label: new.label, address: address, network: name, addedAt: Date()
        ))
        try modelContext.commit()
    }

    func remove(id: WatchedAddress.ID) throws {
        let records = try modelContext.read(FetchDescriptor<WatchedAddressRecord>(
            predicate: #Predicate { $0.id == id }
        ))
        for record in records { modelContext.delete(record) }
        try modelContext.commit()
    }
}

@ModelActor
actor SwiftDataPreferencesRepository: PreferencesRepository {
    func load() throws -> Preferences {
        guard let record = try modelContext.read(FetchDescriptor<PreferencesRecord>()).first else {
            return Preferences()
        }
        guard let network = BitcoinNetwork(rawValue: record.network),
              let lockDelay = LockDelay(rawValue: record.lockDelay),
              let currency = FiatCurrency(rawValue: record.currency),
              let unit = BitcoinUnit(rawValue: record.unit) else {
            throw StorageError.unreadable
        }
        return Preferences(
            network: network,
            isAppLockEnabled: record.isAppLockEnabled,
            lockDelay: lockDelay,
            display: DisplayPreferences(
                currency: currency,
                unit: unit,
                hidesAmounts: record.hidesAmounts,
                showsMarketPrices: record.showsMarketPrices
            )
        )
    }

    func save(_ preferences: Preferences) throws {
        let record: PreferencesRecord
        if let existing = try modelContext.read(FetchDescriptor<PreferencesRecord>()).first {
            record = existing
        } else {
            record = PreferencesRecord(
                network: preferences.network.rawValue, isAppLockEnabled: preferences.isAppLockEnabled
            )
            modelContext.insert(record)
        }
        record.network = preferences.network.rawValue
        record.isAppLockEnabled = preferences.isAppLockEnabled
        record.lockDelay = preferences.lockDelay.rawValue
        record.currency = preferences.display.currency.rawValue
        record.unit = preferences.display.unit.rawValue
        record.hidesAmounts = preferences.display.hidesAmounts
        record.showsMarketPrices = preferences.display.showsMarketPrices
        try modelContext.commit()
    }
}

extension ModelContext {
    fileprivate func read<Record: PersistentModel>(_ descriptor: FetchDescriptor<Record>) throws -> [Record] {
        do {
            return try fetch(descriptor)
        } catch {
            throw StorageError.readFailed
        }
    }

    /// Saves, or undoes the unsaved changes so they cannot be written later.
    fileprivate func commit() throws {
        do {
            try save()
        } catch {
            rollback()
            throw StorageError.writeFailed
        }
    }
}
#endif
