import Foundation
import NexusBitcoin
import NexusCore
import NexusNetworking
import NexusStorage
import Testing
@testable import NexusFeatures

// Amounts in this file are test inputs. None of them are compiled into the app.

private let day: TimeInterval = 86_400
private let now = Date(timeIntervalSince1970: 1_800_000_000)
private let addressText = "bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4"

private func transaction(_ id: String, _ amount: Int64, daysAgo: Double?) -> AddressTransaction {
    AddressTransaction(
        id: id, netAmount: Satoshis(amount), fee: Satoshis(100),
        status: daysAgo.map { .confirmed(height: 100, date: now.addingTimeInterval(-$0 * day)) } ?? .pending
    )
}

private func holding(
    _ label: String, confirmed: Int64, pending: Int64 = 0, count: Int? = nil, _ transactions: [AddressTransaction]
) -> AddressHolding {
    AddressHolding(
        watched: WatchedAddress(label: label, address: addressText, network: .mainnet),
        balance: AddressBalance(
            confirmed: Satoshis(confirmed), pending: Satoshis(pending),
            transactionCount: count ?? transactions.count
        ),
        transactions: transactions
    )
}

@Suite struct PortfolioTests {
    @Test func totalsAndMergesTransfersBetweenOwnAddresses() throws {
        let portfolio = try Portfolio(holdings: [
            holding("A", confirmed: 900, [transaction("move", -600, daysAgo: 1), transaction("in", 1500, daysAgo: 3)]),
            holding("B", confirmed: 500, pending: 7, [transaction("new", 7, daysAgo: nil), transaction("move", 500, daysAgo: 1)]),
        ])
        #expect(portfolio.confirmed == Satoshis(1400))
        #expect(portfolio.pending == Satoshis(7))
        #expect(portfolio.activity.map(\.id) == ["new", "move", "in"])
        #expect(portfolio.activity[1].netAmount == Satoshis(-100))
        #expect(portfolio.activity[1].addressLabels == ["A", "B"])
    }

    @Test func countsConfirmations() throws {
        let portfolio = try Portfolio(holdings: [
            holding("A", confirmed: 1, [transaction("a", 1, daysAgo: 1), transaction("b", 1, daysAgo: nil)]),
        ])
        let (pending, confirmed) = (portfolio.activity[0], portfolio.activity[1])
        #expect(pending.confirmations(tipHeight: 105) == 0)
        #expect(confirmed.confirmations(tipHeight: 105) == 6)
        #expect(confirmed.confirmations(tipHeight: 99) == 1) // The two requests can disagree briefly.
        #expect(confirmed.confirmations(tipHeight: nil) == nil)
    }

    @Test func groupsFiltersAndSearchesActivity() throws {
        let items = try Portfolio(holdings: [holding("Savings", confirmed: 1, [
            transaction("aaa", 5, daysAgo: 0.1), transaction("bbb", -5, daysAgo: 0.2),
            transaction("ccc", 5, daysAgo: 4), transaction("ddd", 5, daysAgo: nil),
        ])]).activity
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        func ids(_ filter: ActivityFilter = .all, _ search: String = "") -> [[String]] {
            ActivitySection.sections(of: items, filter: filter, search: search, calendar: calendar)
                .map { $0.items.map(\.id) }
        }
        #expect(ids() == [["ddd"], ["aaa", "bbb"], ["ccc"]])
        #expect(ids(.sent) == [["bbb"]])
        #expect(ids(.received, " CCC ") == [["ccc"]])
        #expect(ids(.all, "savings").count == 3)
        #expect(ids(.all, "zzz").isEmpty)
    }
}

@Suite struct PerformanceTests {
    private let btc: Int64 = 100_000_000

    @Test func rebuildsPastBalances() throws {
        let portfolio = try Portfolio(holdings: [holding("A", confirmed: 3 * btc, [
            transaction("b", 2 * btc, daysAgo: 3.5), transaction("a", 1 * btc, daysAgo: 100),
        ])])
        let week = try #require(Performance(of: portfolio, range: .week, prices: nil, now: now, pointCount: 8))
        #expect(week.points.map(\.value) == [1, 1, 1, 1, 3, 3, 3, 3])
        #expect(week.points.last?.date == now)
        #expect(week.change == 2)
        #expect(!week.isTruncated)

        let all = try #require(Performance(of: portfolio, range: .all, prices: nil, now: now))
        #expect(all.points.first?.value == 1)
        #expect(all.points.first?.date == now.addingTimeInterval(-100 * day))
    }

    @Test func usesThePriceOfEachDay() throws {
        let portfolio = try Portfolio(holdings: [holding("A", confirmed: btc, [transaction("a", btc, daysAgo: 100)])])
        let prices = [10, 4, 1].map {
            PricePoint(date: now.addingTimeInterval(-Double($0) * day), price: Decimal($0 * 1000))
        }
        let week = try #require(Performance(of: portfolio, range: .week, prices: prices, now: now, pointCount: 8))
        #expect(week.points.map(\.value) == [10_000, 10_000, 10_000, 4000, 4000, 4000, 1000, 1000])
        #expect(Performance(of: portfolio, range: .week, prices: [], now: now) == nil)
    }

    @Test func neverGuessesBeyondLoadedHistory() throws {
        // 500 transactions exist, but only one is loaded.
        let portfolio = try Portfolio(holdings: [
            holding("A", confirmed: btc, count: 500, [transaction("a", 1, daysAgo: 2)]),
        ])
        let year = try #require(Performance(of: portfolio, range: .year, prices: nil, now: now))
        #expect(year.isTruncated)
        #expect(year.points.first?.date == now.addingTimeInterval(-2 * day))
    }

    @Test func needsAConfirmedTransaction() throws {
        for transactions in [[], [transaction("a", 1, daysAgo: nil)]] {
            let portfolio = try Portfolio(holdings: [holding("A", confirmed: 0, transactions)])
            #expect(Performance(of: portfolio, range: .all, prices: nil, now: now) == nil)
        }
    }
}

private actor SwitchableReader: BlockchainReader, PriceReader {
    var isOnline = true
    let transactionCount: Int
    let observedAt: Date

    init(transactionCount: Int = 0, observedAt: Date = .now) {
        self.transactionCount = transactionCount
        self.observedAt = observedAt
    }

    func goOffline() { isOnline = false }
    private func check() throws { if !isOnline { throw NetworkError.unreachable } }

    func chainStatus() throws -> Observed<ChainStatus> { throw NetworkError.timedOut }
    func feeEstimates() throws -> Observed<FeeEstimates> { throw NetworkError.timedOut }
    func balance(of address: BitcoinAddress) throws -> Observed<AddressBalance> {
        try check()
        return Observed(
            AddressBalance(confirmed: Satoshis(50_000_000), pending: .zero, transactionCount: transactionCount),
            network: address.network, source: "test", observedAt: observedAt
        )
    }
    func unspentOutputs(of address: BitcoinAddress) throws -> Observed<[UnspentOutput]> { throw NetworkError.timedOut }
    func transaction(_ id: TransactionID) throws -> Observed<BitcoinTransaction> { throw NetworkError.timedOut }
    /// Pages of 10 transactions.
    func transactions(of address: BitcoinAddress, after cursor: TransactionID?) throws -> Observed<TransactionPage> {
        try check()
        let first = cursor.flatMap { Int($0.text) } ?? 0
        let items = (first..<min(first + 10, transactionCount)).compactMap { index -> BitcoinTransaction? in
            let digits = String(index + 1)
            guard let id = TransactionID(String(repeating: "0", count: 64 - digits.count) + digits) else { return nil }
            return BitcoinTransaction(
                id: id, block: nil, tipHeight: 1, fee: .zero, virtualSize: 1,
                inputs: [.init(transactionID: nil, index: nil, address: nil, value: nil)],
                outputs: [.init(index: 0, address: address.text, value: Satoshis(1))]
            )
        }
        return Observed(
            TransactionPage(transactions: items, next: items.last?.id), network: address.network, source: "test",
            observedAt: observedAt
        )
    }
    func price(in currency: FiatCurrency) throws -> Decimal { try check(); return 40_000 }
    func history(in currency: FiatCurrency) throws -> [PricePoint] { throw NetworkError.timedOut }
}

private actor FixedWatchlist: WatchlistRepository {
    private var saved: [WatchedAddress]
    init(saved: [WatchedAddress]) { self.saved = saved }
    func addresses(on network: BitcoinNetwork) async throws -> [WatchedAddress] { saved }
    func add(_ address: WatchedAddress) async throws { saved.append(address) }
    func remove(id: WatchedAddress.ID) async throws {}
}

@MainActor
@Suite struct PortfolioModelTests {
    private func makeModel(
        _ network: BitcoinNetwork = .mainnet, _ reader: SwitchableReader = SwitchableReader(),
        addresses: [String] = [addressText]
    ) -> PortfolioModel {
        PortfolioModel(
            network: network, reader: reader, priceReader: reader,
            watchlist: FixedWatchlist(saved: addresses.map {
                WatchedAddress(label: $0, address: $0, network: .mainnet)
            })
        )
    }

    @Test func valuesTheBalance() async {
        let model = makeModel(addresses: Array(repeating: addressText, count: 7))
        await model.refreshBalances()
        #expect(model.state.value?.confirmed == Satoshis(350_000_000))
        #expect(model.value(of: Satoshis(50_000_000)) == nil)
        await model.refreshMarket(display: DisplayPreferences())
        #expect(model.value(of: Satoshis(50_000_000)) == 20_000)
    }

    @Test(arguments: [(0, 0), (7, 7), (25, 25), (250, 100)])
    func loadsTransactionPages(available: Int, expected: Int) async {
        let model = makeModel(.mainnet, SwitchableReader(transactionCount: available))
        await model.refreshBalances()
        #expect(model.state.value?.activity.count == expected)
    }

    @Test(arguments: [(3600.0, true), (25 * 3600.0, false)])
    func offlineStartShowsRecentStoredData(age: TimeInterval, isShown: Bool) async {
        let cache = FakeCache()
        let watchlist = FixedWatchlist(saved: [WatchedAddress(label: "A", address: addressText, network: .mainnet)])
        let reader = SwitchableReader(transactionCount: 3, observedAt: .now.addingTimeInterval(-age))
        func makeModel() -> PortfolioModel {
            PortfolioModel(
                network: .mainnet, reader: reader, priceReader: reader, watchlist: watchlist, cache: cache
            )
        }
        await makeModel().refreshBalances()
        await reader.goOffline()

        let model = makeModel()
        await model.refreshBalances()
        #expect((model.state.value != nil) == isShown)
        guard isShown, let portfolio = model.state.value else { return }
        #expect(portfolio.confirmed == Satoshis(50_000_000))
        #expect(portfolio.activity.count == 3)
        #expect(portfolio.isStored && !portfolio.isLive())
        #expect(model.refreshError != nil)
    }

    @Test func liveMeansRecentlyConfirmed() throws {
        let now = Date.now
        func portfolio(age: TimeInterval, isStored: Bool = false) throws -> Portfolio {
            let fresh = holding("A", confirmed: 1, [transaction("a", 1, daysAgo: 1)])
            return try Portfolio(holdings: [fresh, AddressHolding(
                watched: fresh.watched, balance: fresh.balance, transactions: fresh.transactions,
                observedAt: now.addingTimeInterval(-age), isStored: isStored
            )])
        }
        #expect(try portfolio(age: 60).isLive(at: now))
        #expect(try !portfolio(age: 200).isLive(at: now))
        #expect(try !portfolio(age: 0, isStored: true).isLive(at: now))
    }

    @Test func pricesCanBeTurnedBackOn() async {
        let model = makeModel()
        await model.refreshMarket(display: DisplayPreferences(showsMarketPrices: false))
        await model.refreshMarket(display: DisplayPreferences())
        #expect(model.market == .loaded(.init(currency: .usd, price: 40_000, history: [])))
    }

    @Test func neverShowsATotalThatMissesAnAddress() async throws {
        let reader = SwitchableReader()
        let watchlist = FixedWatchlist(saved: [])
        let model = PortfolioModel(
            network: .mainnet, reader: reader, priceReader: reader, watchlist: watchlist
        )
        await model.refreshBalances()
        #expect(model.state.value?.holdings.isEmpty == true)
        await reader.goOffline()
        try await watchlist.add(WatchedAddress(label: "New", address: addressText, network: .mainnet))
        await model.refreshBalances()
        #expect(model.state.value == nil)
    }

    @Test func respectsPrivacyAndTestNetworks() async {
        let model = makeModel()
        await model.refreshMarket(display: DisplayPreferences(showsMarketPrices: false))
        #expect(model.market == .turnedOff)
        let testModel = makeModel(.testnet4)
        await testModel.refreshMarket(display: DisplayPreferences())
        #expect(testModel.market == .testNetwork)
    }

    @Test func oneBadAddressFailsTheTotal() async {
        let model = makeModel(addresses: [addressText, "damaged"])
        await model.refreshBalances()
        #expect(model.state.value == nil)
    }

    @Test func keepsOldDataWhenARefreshFails() async {
        let reader = SwitchableReader()
        let model = makeModel(.mainnet, reader)
        await model.refreshBalances()
        await reader.goOffline()
        await model.refreshBalances()
        #expect(model.state.value != nil)
        #expect(model.refreshError != nil)
    }
}
