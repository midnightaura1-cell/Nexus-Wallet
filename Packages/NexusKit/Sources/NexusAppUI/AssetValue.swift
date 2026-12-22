#if canImport(SwiftUI)
import NexusCore
import NexusDesignSystem
import NexusFeatures
import SwiftUI

/// The balance of an asset, or an honest reason why there is none.
struct AssetValue: View {
    let asset: Asset
    @Environment(WalletSession.self) private var session

    var body: some View {
        if !asset.isConnected {
            status("Not connected")
        } else {
            switch session.portfolio.state {
            case .loading: status("Loading…")
            case .failed: status("Unavailable")
            case .loaded(let portfolio) where portfolio.holdings.isEmpty: status("No addresses")
            case .loaded(let portfolio):
                AmountText(portfolio.confirmed).font(.nexusAmount)
                if case .loaded(let market) = session.portfolio.market,
                   let value = session.portfolio.value(of: portfolio.confirmed) {
                    FiatText(value, market.currency)
                        .font(.nexusCaption)
                        .foregroundStyle(Color.nexusTextSecondary)
                } else if !session.network.hasRealValue {
                    status("No market value")
                }
            }
        }
    }

    private func status(_ text: String) -> some View {
        Text(text)
            .font(.nexusCaption)
            .foregroundStyle(Color.nexusTextSecondary)
    }
}
#endif
