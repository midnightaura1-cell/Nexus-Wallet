import Foundation
import NexusBitcoin
import NexusCore
import NexusStorage
import Observation

/// Balances, activity and value of all watched addresses on one network.
@MainActor
@Observable
public final class PortfolioModel {
    public struct Market: Equatable, Sendable {
        public let currency: FiatCurrency
        public let price: Decimal
        /// Oldest first. Empty if the history could not be loaded.
        public let history: [PricePoint]
    }

    public enum MarketState: Equatable, Sendable {
        /// Test coins have no market value.
        case testNetwork
        /// Turned off in Settings › Privacy.
        case turnedOff
        case loading
        case loaded(Market)
        case failed(message: String)
    }

    public private(set) var state: Loadable<Portfolio> = .loading
    public private(set) var market: MarketState = .loading
    /// Why the last refresh failed, when older data is still on screen.
    public private(set) var refreshError: String?

    public let network: BitcoinNetwork
    private let reader: any BlockchainReader
    private let priceReader: any PriceReader
    private let watchlist: any WatchlistRepository
    private let cache: (any HoldingCache)?
    /// Older stored data is not shown at all.
    static let storedLifetime: TimeInterval = 24 * 3600
    static let transactionLimit = 100
    private var wantedCurrency: FiatCurrency?
    private var balanceRequest = 0

    public init(
        network: BitcoinNetwork, reader: any BlockchainReader, priceReader: any PriceReader,
        watchlist: any WatchlistRepository, cache: (any HoldingCache)? = nil
    ) {
        self.network = network
        self.reader = reader
        self.priceReader = priceReader
        self.watchlist = watchlist
        self.cache = cache
    }

    /// Value in the chosen currency, or `nil` when there is no price.
    public func value(of amount: Satoshis) -> Decimal? {
        guard case .loaded(let market) = market else { return nil }
        return amount.bitcoin * market.price
    }

    /// Chart data, or `nil` if there is not enough real history to draw one.
    public func performance(over range: PerformanceRange, now: Date = .now) -> Performance? {
        guard let portfolio = state.value else { return nil }
        switch market {
        case .loaded(let market):
            return Performance(of: portfolio, range: range, prices: market.history, now: now)
        case .testNetwork, .turnedOff:
            return Performance(of: portfolio, range: range, prices: nil, now: now)
        case .loading, .failed:
            return nil
        }
    }

    public func refreshBalances() async {
        balanceRequest += 1
        let request = balanceRequest
        var addresses: [WatchedAddress] = []
        let result = await Loadable<Portfolio>.result(of: {
            addresses = try await watchlist.addresses(on: network)
            if state.value == nil, let stored = await storedPortfolio(for: addresses), request == balanceRequest {
                state = .loaded(stored)
            }
            return try Portfolio(holdings: try await holdings(of: addresses))
        })
        // A newer refresh may have started, for example after adding an address.
        guard request == balanceRequest else { return }
        switch result {
        case .loaded(let portfolio):
            state = .loaded(portfolio)
            refreshError = nil
            await store(portfolio)
        case .failed(let message):
            // Older data may stay only while it covers exactly the watched addresses.
            if let shown = state.value, Set(shown.holdings.map(\.id)) == Set(addresses.map(\.id)) {
                refreshError = message
            } else {
                state = .failed(message: message)
                refreshError = nil
            }
        case .loading, nil:
            break
        }
    }

    public func refreshMarket(display: DisplayPreferences) async {
        wantedCurrency = display.currency
        guard network.hasRealValue else { return market = .testNetwork }
        guard display.showsMarketPrices else { return market = .turnedOff }

        let currency = display.currency
        if case .loaded(let current) = market, current.currency == currency {
            // Keep showing the last price while refreshing it.
        } else {
            market = .loading
        }
        let priceReader = priceReader
        async let history = try? priceReader.history(in: currency)
        let price = await Loadable<Decimal>.result(of: { try await priceReader.price(in: currency) })
        let loadedHistory = await history ?? []

        // Settings may have changed while waiting.
        guard wantedCurrency == currency, market != .turnedOff else { return }
        switch price {
        case .loaded(let price):
            market = .loaded(Market(currency: currency, price: price, history: loadedHistory))
        case .failed(let message):
            market = .failed(message: message)
        case .loading, nil:
            break
        }
    }

    private static func holding(
        of watched: WatchedAddress, at address: BitcoinAddress, from reader: any BlockchainReader
    ) async throws -> AddressHolding {
        let balance = try await reader.balance(of: address)
        var observedAt = balance.observedAt
        var transactions: [AddressTransaction] = []
        var seen: Set<String> = []
        var cursor: TransactionID?
        repeat {
            let page = try await reader.transactions(of: address, after: cursor)
            observedAt = min(observedAt, page.observedAt)
            let new = try page.value.transactions.map { try AddressTransaction($0, for: address) }
                .filter { seen.insert($0.id).inserted }
            transactions += new
            // A page without anything new would repeat forever.
            cursor = new.isEmpty ? nil : page.value.next
        } while cursor != nil && transactions.count < min(transactionLimit, balance.value.transactionCount)
        return AddressHolding(
            watched: watched, balance: balance.value, transactions: transactions, observedAt: observedAt
        )
    }

    // MARK: Stored data

    private struct Payload: Codable {
        let balance: AddressBalance
        let transactions: [AddressTransaction]
    }

    /// The last known data, only if it is recent and covers every address.
    private func storedPortfolio(for addresses: [WatchedAddress], now: Date = .now) async -> Portfolio? {
        guard !addresses.isEmpty, let stored = try? await cache?.holdings(on: network) else { return nil }
        let byID = Dictionary(stored.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let holdings = addresses.compactMap { watched -> AddressHolding? in
            guard let entry = byID[watched.id], now.timeIntervalSince(entry.observedAt) < Self.storedLifetime,
                  let payload = try? JSONDecoder().decode(Payload.self, from: entry.payload),
                  (try? payload.balance.validate()) != nil else { return nil }
            return AddressHolding(
                watched: watched, balance: payload.balance, transactions: payload.transactions,
                observedAt: entry.observedAt, isStored: true
            )
        }
        guard holdings.count == addresses.count else { return nil }
        return try? Portfolio(holdings: holdings)
    }

    /// Only helps when offline, so a failure to store is not reported.
    private func store(_ portfolio: Portfolio) async {
        let entries = portfolio.holdings.compactMap { holding -> CachedHolding? in
            let payload = Payload(balance: holding.balance, transactions: holding.transactions)
            guard let data = try? JSONEncoder().encode(payload) else { return nil }
            return CachedHolding(id: holding.id, payload: data, observedAt: holding.observedAt)
        }
        try? await cache?.replace(on: network, with: entries)
    }

    /// Reads a few addresses at a time to stay within the server's rate limit.
    /// Fails if any address fails, because a partial total would be wrong.
    private func holdings(of addresses: [WatchedAddress]) async throws -> [AddressHolding] {
        let reader = reader
        return try await withThrowingTaskGroup(of: (Int, AddressHolding).self) { group in
            var results = [AddressHolding?](repeating: nil, count: addresses.count)
            var pending = Array(addresses.enumerated()).makeIterator()
            func startNext() {
                guard let (index, watched) = pending.next() else { return }
                group.addTask {
                    // Validated again because the text comes from the database.
                    let address = try BitcoinAddress(watched.address, network: watched.network)
                    return (index, try await Self.holding(of: watched, at: address, from: reader))
                }
            }
            for _ in 0..<3 { startNext() }
            while let (index, holding) = try await group.next() {
                results[index] = holding
                startNext()
            }
            return results.compactMap(\.self)
        }
    }
}
