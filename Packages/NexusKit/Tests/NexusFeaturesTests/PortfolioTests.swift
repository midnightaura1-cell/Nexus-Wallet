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
    func goOffline() { isOnline = false }
    private func check() throws { if !isOnline { throw NetworkError.unreachable } }

    func tipHeight() throws -> Int { 1 }
    func feeEstimates() throws -> FeeEstimates { FeeEstimates(nextBlock: 1, halfHour: 1, hour: 1) }
    func balance(of address: BitcoinAddress) throws -> AddressBalance {
        try check()
        return AddressBalance(confirmed: Satoshis(50_000_000), pending: .zero, transactionCount: 0)
    }
    func recentTransactions(of address: BitcoinAddress) throws -> [AddressTransaction] { [] }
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
