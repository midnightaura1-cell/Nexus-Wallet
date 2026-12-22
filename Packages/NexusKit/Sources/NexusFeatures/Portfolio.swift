import Foundation
import NexusBitcoin
import NexusCore
import NexusNetworking
import NexusStorage

/// What one watched address holds.
public struct AddressHolding: Equatable, Identifiable, Sendable {
    public let watched: WatchedAddress
    public let balance: AddressBalance
    /// The most recent transactions, newest first.
    public let transactions: [AddressTransaction]

    /// When a provider confirmed this.
    public let observedAt: Date
    /// Whether this was read from the device instead of a provider.
    public let isStored: Bool

    public var id: WatchedAddress.ID { watched.id }

    /// Whether `transactions` is everything that ever happened at this address.
    var hasFullHistory: Bool { transactions.count >= balance.transactionCount }

    public init(
        watched: WatchedAddress, balance: AddressBalance, transactions: [AddressTransaction],
        observedAt: Date = .now, isStored: Bool = false
    ) {
        self.watched = watched
        self.balance = balance
        self.transactions = transactions
        self.observedAt = observedAt
        self.isStored = isStored
    }
}

/// All watched addresses of one network combined.
public struct Portfolio: Equatable, Sendable {
    public let holdings: [AddressHolding]
    public let confirmed: Satoshis
    public let pending: Satoshis
    /// Newest first, pending transactions on top.
    public let activity: [ActivityItem]

    /// How old the oldest part is. `nil` without addresses.
    public var observedAt: Date? { holdings.map(\.observedAt).min() }
    /// Whether any part was read from the device instead of a provider.
    public var isStored: Bool { holdings.contains(where: \.isStored) }
    /// Confirmed and unconfirmed together.
    public var total: Satoshis? { confirmed.adding(pending) }

    /// Data counts as live only if a provider confirmed it moments ago.
    public func isLive(at now: Date = .now) -> Bool {
        guard let observedAt, !isStored else { return false }
        return now.timeIntervalSince(observedAt) < 180
    }

    public init(holdings: [AddressHolding]) throws {
        self.holdings = holdings
        confirmed = try Self.sum(holdings.map(\.balance.confirmed))
        pending = try Self.sum(holdings.map(\.balance.pending))
        activity = try Self.mergeActivity(of: holdings)
    }

    private static func sum(_ amounts: [Satoshis]) throws -> Satoshis {
        try amounts.reduce(.zero) { total, amount in
            guard let next = total.adding(amount) else { throw NetworkError.invalidResponse }
            return next
        }
    }

    /// A transaction between two watched addresses is one activity, not two.
    private static func mergeActivity(of holdings: [AddressHolding]) throws -> [ActivityItem] {
        var entries: [String: [(label: String, transaction: AddressTransaction)]] = [:]
        for holding in holdings {
            for transaction in holding.transactions {
                entries[transaction.id, default: []].append((holding.watched.label, transaction))
            }
        }
        return try entries.values.compactMap { entries -> ActivityItem? in
            guard let first = entries.first?.transaction else { return nil }
            return ActivityItem(
                id: first.id,
                netAmount: try sum(entries.map(\.transaction.netAmount)),
                fee: first.fee,
                status: first.status,
                addressLabels: entries.map(\.label)
            )
        }
        .sorted(by: ActivityItem.isNewer)
    }
}

/// One transaction as seen from all watched addresses together.
public struct ActivityItem: Hashable, Identifiable, Sendable {
    public enum Direction: Sendable { case received, sent }

    /// The transaction identifier.
    public let id: String
    public let netAmount: Satoshis
    public let fee: Satoshis
    public let status: AddressTransaction.Status
    public let addressLabels: [String]

    public var direction: Direction { netAmount > .zero ? .received : .sent }

    public var date: Date? {
        if case .confirmed(_, let date) = status { date } else { nil }
    }

    /// Blocks that confirm this transaction, or `nil` if the block height is unknown.
    public func confirmations(tipHeight: Int?) -> Int? {
        switch status {
        case .pending: 0
        case .confirmed(let height, _): tipHeight.map { max(1, $0 - height + 1) }
        }
    }

    static func isNewer(_ a: ActivityItem, _ b: ActivityItem) -> Bool {
        let dates = (a.date ?? .distantFuture, b.date ?? .distantFuture)
        return dates.0 == dates.1 ? a.id < b.id : dates.0 > dates.1
    }
}

public enum ActivityFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "All", received = "Received", sent = "Sent"

    public var id: Self { self }
}

/// Activity of one day. `day` is `nil` for pending transactions.
public struct ActivitySection: Equatable, Identifiable, Sendable {
    public let day: Date?
    public let items: [ActivityItem]

    public var id: Date { day ?? .distantFuture }

    /// Filters, searches by transaction identifier or address label, and groups by day.
    public static func sections(
        of items: [ActivityItem], filter: ActivityFilter = .all, search: String = "",
        calendar: Calendar = .autoupdatingCurrent
    ) -> [ActivitySection] {
        let search = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matching = items.filter { item in
            let matchesFilter = switch filter {
            case .all: true
            case .received: item.direction == .received
            case .sent: item.direction == .sent
            }
            return matchesFilter && (search.isEmpty || item.id.lowercased().contains(search)
                || item.addressLabels.contains { $0.lowercased().contains(search) })
        }
        return Dictionary(grouping: matching) { $0.date.map(calendar.startOfDay) }
            .map { ActivitySection(day: $0.key, items: $0.value.sorted(by: ActivityItem.isNewer)) }
            .sorted { $0.id > $1.id }
    }
}
