import NexusBitcoin
import NexusCore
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

    public init(network: BitcoinNetwork, reader: any BlockchainReader, dependencies: AppDependencies) {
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
        _ = await (balances, network)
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
        async let addresses: Void = watchlist.load()
        async let balances: Void = portfolio.refreshBalances()
        async let network: Void = status.refresh()
        async let market: Void = portfolio.refreshMarket(display: display)
        _ = await (addresses, balances, network, market)
    }
}
