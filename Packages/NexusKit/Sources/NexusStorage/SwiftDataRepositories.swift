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
        let cached = try modelContext.read(FetchDescriptor<CachedHoldingRecord>(
            predicate: #Predicate { $0.id == id }
        ))
        for record in cached { modelContext.delete(record) }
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
            ),
            backendURL: try record.backendURL.map { text in
                guard let url = URL(string: text) else { throw StorageError.unreadable }
                return url
            }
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
        record.backendURL = preferences.backendURL?.absoluteString
        try modelContext.commit()
    }
}

@ModelActor
actor SwiftDataHoldingCache: HoldingCache {
    func holdings(on network: BitcoinNetwork) throws -> [CachedHolding] {
        try records(on: network).map {
            CachedHolding(id: $0.id, payload: $0.payload, observedAt: $0.observedAt)
        }
    }

    func replace(on network: BitcoinNetwork, with holdings: [CachedHolding]) throws {
        var existing = Dictionary(try records(on: network).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for holding in holdings {
            if let record = existing.removeValue(forKey: holding.id) {
                record.payload = holding.payload
                record.observedAt = holding.observedAt
            } else {
                modelContext.insert(CachedHoldingRecord(
                    id: holding.id, network: network.rawValue, payload: holding.payload, observedAt: holding.observedAt
                ))
            }
        }
        for record in existing.values { modelContext.delete(record) }
        try modelContext.commit()
    }

    func removeAll() throws {
        for record in try modelContext.read(FetchDescriptor<CachedHoldingRecord>()) { modelContext.delete(record) }
        try modelContext.commit()
    }

    private func records(on network: BitcoinNetwork) throws -> [CachedHoldingRecord] {
        let name = network.rawValue
        return try modelContext.read(FetchDescriptor<CachedHoldingRecord>(
            predicate: #Predicate { $0.network == name }
        ))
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
