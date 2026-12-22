import NexusBitcoin
import NexusCore
import NexusSigning
import NexusStorage
import Observation

/// Everything the screens share for one network. Switching networks creates a
/// new session, so data from two networks can never mix.
@MainActor
@Observable
public final class WalletSession {
    public let network: BitcoinNetwork
    public let portfolio: PortfolioModel
    public let status: NetworkStatusModel
    public let watchlist: WatchlistModel
    public let reader: any BlockchainReader
    public let wallet: WalletModel
    /// What the wallet can spend right now. Loaded only if it has an address here.
    public private(set) var coins: Loadable<[UnspentOutput]> = .loading
    var broadcaster: (any TransactionBroadcaster)? { reader as? any TransactionBroadcaster }

    public init(
        network: BitcoinNetwork, reader: any BlockchainReader, wallet: WalletModel,
        dependencies: AppDependencies
    ) {
        self.wallet = wallet
        self.network = network
        self.reader = reader
        portfolio = PortfolioModel(
            network: network, reader: reader, priceReader: dependencies.priceReader,
            watchlist: dependencies.watchlist, cache: dependencies.cache
        )
        status = NetworkStatusModel(reader: reader)
        watchlist = WatchlistModel(
            network: network, repository: dependencies.watchlist, logger: dependencies.logger
        )
    }

    /// Everything except market prices, whose history is a large download.
    public func refreshChain() async {
        async let balances: Void = portfolio.refreshBalances()
        async let network: Void = status.refresh()
        async let spendable: Void = refreshCoins()
        _ = await (balances, network, spendable)
    }

    public func refreshCoins() async {
        guard let address = wallet.address(on: network) else { return }
        let reader = reader
        let result = await Loadable<[UnspentOutput]>.result(of: {
            let found = try await reader.unspentOutputs(of: address).value
            try found.validate(for: address)
            return found
        })
        if let result { coins = result }
    }

    /// The coins that a new payment may use, or `nil` if they are not known.
    public var spendableCoins: [UnspentOutput]? { coins.value.map(wallet.spendable) }

    public func startPayment(_ payment: Payment) -> PaymentModel { PaymentModel(payment: payment, session: self) }

    /// Shows a wallet that was just created or restored.
    public func walletDidChange() async {
        await watchlist.load()
        await refreshChain()
    }

    /// Refreshes until cancelled: the chain every minute, prices every ten.
    public func keepFresh(display: @MainActor () -> DisplayPreferences) async {
        await refresh(display: display())
        for minute in 1... {
            guard (try? await Task.sleep(for: .seconds(60))) != nil else { return }
            if minute.isMultiple(of: 10) { await portfolio.refreshMarket(display: display()) }
            await refreshChain()
        }
    }

    public func refresh(display: DisplayPreferences) async {
        await wallet.load()
        await wallet.watchAddress(on: network)
        async let addresses: Void = watchlist.load()
        async let balances: Void = portfolio.refreshBalances()
        async let network: Void = status.refresh()
        async let market: Void = portfolio.refreshMarket(display: display)
        async let spendable: Void = refreshCoins()
        _ = await (addresses, balances, network, market, spendable)
    }
}
