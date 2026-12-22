/// Read-only access to one Bitcoin network. The one interface for blockchain
/// data: the apps read through it, and so does the backend.
///
/// Keep it read-only. Signing and broadcasting are out of scope and must be
/// separate types when they are added, never extra methods here.
public protocol BlockchainReader: Sendable {
    /// Newest block, synchronisation state and mempool size.
    func chainStatus() async throws -> Observed<ChainStatus>
    func feeEstimates() async throws -> Observed<FeeEstimates>
    func balance(of address: BitcoinAddress) async throws -> Observed<AddressBalance>
    func unspentOutputs(of address: BitcoinAddress) async throws -> Observed<[UnspentOutput]>
    /// One page of transactions, unconfirmed ones first and then newest first.
    /// - Parameter cursor: `next` of the previous page, or `nil` for the first one.
    func transactions(of address: BitcoinAddress, after cursor: TransactionID?) async throws
        -> Observed<TransactionPage>
    func transaction(_ id: TransactionID) async throws -> Observed<BitcoinTransaction>
}
