import Foundation
import NexusCore
import NexusNetworking

/// Reads the blockchain through the mempool.space REST API.
///
/// The server learns which addresses are looked up and from which IP address.
/// See docs/SECURITY.md.
public struct MempoolSpaceReader: BlockchainReader {
    private let network: BitcoinNetwork
    private let apiURL: URL
    private let client: HTTPClient

    /// - Parameter serviceURL: Root of the server, such as `https://mempool.space`.
    public init(network: BitcoinNetwork, serviceURL: URL, client: HTTPClient) {
        self.network = network
        apiURL = switch network {
        case .mainnet: serviceURL.appending(path: "api")
        case .testnet4: serviceURL.appending(path: "testnet4/api")
        case .signet: serviceURL.appending(path: "signet/api")
        }
        self.client = client
    }

    public func tipHeight() async throws -> Int {
        try await client.json(Int.self, for: request("blocks/tip/height"))
    }

    public func feeEstimates() async throws -> FeeEstimates {
        let fees = try await client.json(FeesDTO.self, for: request("v1/fees/recommended"))
        return FeeEstimates(nextBlock: fees.fastestFee, halfHour: fees.halfHourFee, hour: fees.hourFee)
    }

    public func balance(of address: BitcoinAddress) async throws -> AddressBalance {
        let path = "address/\(try checkedText(of: address))"
        return try await client.json(AddressDTO.self, for: request(path)).balance()
    }

    public func recentTransactions(of address: BitcoinAddress) async throws -> [AddressTransaction] {
        let text = try checkedText(of: address)
        return try await client.json([TransactionDTO].self, for: request("address/\(text)/txs"))
            .map { try $0.transaction(for: text) }
    }

    /// Guards against asking one network about another network's address.
    private func checkedText(of address: BitcoinAddress) throws -> String {
        guard address.network == network else { throw BitcoinAddress.ValidationError.wrongNetwork }
        return address.text
    }

    private func request(_ path: String) throws -> HTTPRequest {
        try HTTPRequest(url: apiURL.appending(path: path))
    }
}
