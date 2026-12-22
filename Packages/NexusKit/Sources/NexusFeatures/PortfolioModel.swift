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
    public private(set) var lastUpdated: Date?

    public let network: BitcoinNetwork
    private let reader: any BlockchainReader
    private let priceReader: any PriceReader
    private let watchlist: any WatchlistRepository
    private var wantedCurrency: FiatCurrency?
    private var balanceRequest = 0

    public init(
        network: BitcoinNetwork, reader: any BlockchainReader, priceReader: any PriceReader,
        watchlist: any WatchlistRepository
    ) {
        self.network = network
        self.reader = reader
        self.priceReader = priceReader
        self.watchlist = watchlist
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
            return try Portfolio(holdings: try await holdings(of: addresses))
        })
        // A newer refresh may have started, for example after adding an address.
        guard request == balanceRequest else { return }
        switch result {
        case .loaded:
            state = result ?? state
            refreshError = nil
            lastUpdated = .now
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
                    let balance = try await reader.balance(of: address)
                    let transactions = try await reader.recentTransactions(of: address)
                    return (index, AddressHolding(watched: watched, balance: balance, transactions: transactions))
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
