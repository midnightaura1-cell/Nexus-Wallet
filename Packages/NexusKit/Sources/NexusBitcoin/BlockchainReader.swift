/// Read-only access to one Bitcoin network.
///
/// Keep it read-only. Signing and broadcasting are out of scope for Phase 1 and
/// must be separate types when they are added, never extra methods here.
public protocol BlockchainReader: Sendable {
    /// Height of the newest block.
    func tipHeight() async throws -> Int
    func feeEstimates() async throws -> FeeEstimates
    func balance(of address: BitcoinAddress) async throws -> AddressBalance
    /// The most recent transactions, newest first. Not the full history.
    func recentTransactions(of address: BitcoinAddress) async throws -> [AddressTransaction]
}
