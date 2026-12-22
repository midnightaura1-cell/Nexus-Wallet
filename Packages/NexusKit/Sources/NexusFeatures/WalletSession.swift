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
            watchlist: dependencies.watchlist
        )
        status = NetworkStatusModel(reader: reader)
        watchlist = WatchlistModel(
            network: network, repository: dependencies.watchlist, logger: dependencies.logger
        )
    }

    public func refresh(display: DisplayPreferences) async {
        async let addresses: Void = watchlist.load()
        async let balances: Void = portfolio.refreshBalances()
        async let network: Void = status.refresh()
        async let market: Void = portfolio.refreshMarket(display: display)
        _ = await (addresses, balances, network, market)
    }
}
