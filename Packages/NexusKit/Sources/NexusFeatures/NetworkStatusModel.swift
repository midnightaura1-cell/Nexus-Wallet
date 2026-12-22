import NexusBitcoin
import Observation

/// Block height and fee rates of one network.
@MainActor
@Observable
public final class NetworkStatusModel {
    public struct Snapshot: Equatable, Sendable {
        public let tipHeight: Int
        public let fees: FeeEstimates
    }

    public private(set) var state: Loadable<Snapshot> = .loading
    private let reader: any BlockchainReader

    public init(reader: any BlockchainReader) {
        self.reader = reader
    }

    public func refresh() async {
        let reader = reader
        let result = await Loadable<Snapshot>.result(of: {
            async let height = reader.tipHeight()
            async let fees = reader.feeEstimates()
            return Snapshot(tipHeight: try await height, fees: try await fees)
        })
        if let result { state = result }
    }
}
