import NexusBitcoin
import Observation

/// Block height and fee rates of one network.
@MainActor
@Observable
public final class NetworkStatusModel {
    public struct Snapshot: Equatable, Sendable {
        public let chain: Observed<ChainStatus>
        /// `nil` if the provider has no estimate. None is made up.
        public let fees: Observed<FeeEstimates>?

        public var tipHeight: Int { chain.value.latestBlock.height }
    }

    public private(set) var state: Loadable<Snapshot> = .loading
    private let reader: any BlockchainReader

    public init(reader: any BlockchainReader) {
        self.reader = reader
    }

    public func refresh() async {
        let reader = reader
        let result = await Loadable<Snapshot>.result(of: {
            async let fees = try? reader.feeEstimates()
            return Snapshot(chain: try await reader.chainStatus(), fees: await fees)
        })
        // A failure replaces older numbers: "connected" must always be true now.
        if let result { state = result }
    }
}
