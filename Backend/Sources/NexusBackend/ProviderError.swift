/// Problems a provider can have besides `NetworkError`.
public enum ProviderError: Error, Equatable, Sendable {
    /// Still reading the blockchain. Balances would be wrong, so there are none.
    case syncing
    /// Bitcoin Core has not been reachable for a while.
    case unavailable
    /// Bitcoin Core has too little data for a fee estimate.
    case noFeeEstimate
    case tooManyOutputs
    /// The transaction to continue after is not in the list (any more).
    case unknownCursor
    /// Bitcoin Core runs another network than configured.
    case wrongNetwork
    /// Bitcoin Core returned an error of its own.
    case rpc(code: Int)
    case invalidResponse
}
