import Foundation
import NexusCore
import NexusNetworking
import NexusSecurity

/// Where a NexusWallet backend is and how to sign in to it.
public struct BackendConnection: Sendable {
    public let url: URL
    /// `nil` if it could not be read. Requests then fail instead of going elsewhere.
    public let accessToken: Sensitive<String>?

    public init(url: URL, accessToken: Sensitive<String>?) {
        self.url = url
        self.accessToken = accessToken
    }
}

/// Reads the blockchain through a NexusWallet backend (see Backend/README.md).
///
/// Every response must name the network and address that were asked for, and
/// pass the checks in ResponseValidation.swift.
public struct BackendReader: BlockchainReader {
    private let network: BitcoinNetwork
    private let connection: BackendConnection
    private let client: HTTPClient

    public init(network: BitcoinNetwork, connection: BackendConnection, client: HTTPClient) {
        self.network = network
        self.connection = connection
        self.client = client
    }

    public func chainStatus() async throws -> Observed<ChainStatus> {
        try await get("network") { try $0.validate() }
    }

    public func feeEstimates() async throws -> Observed<FeeEstimates> {
        try await get("fees") { try $0.validate() }
    }

    public func balance(of address: BitcoinAddress) async throws -> Observed<AddressBalance> {
        try await get("address/\(try checked(address))/balance", subject: address.text) { try $0.validate() }
    }

    public func unspentOutputs(of address: BitcoinAddress) async throws -> Observed<[UnspentOutput]> {
        try await get("address/\(try checked(address))/utxos", subject: address.text) {
            try $0.validate(for: address)
        }
    }

    public func transactions(
        of address: BitcoinAddress, after cursor: TransactionID?
    ) async throws -> Observed<TransactionPage> {
        try await get(
            "address/\(try checked(address))/transactions", subject: address.text,
            query: cursor.map { [URLQueryItem(name: "after", value: $0.text)] } ?? []
        ) { try $0.validate() }
    }

    public func transaction(_ id: TransactionID) async throws -> Observed<BitcoinTransaction> {
        try await get("transaction/\(id)", subject: id.text) { transaction in
            try transaction.validate()
            guard transaction.id == id else { throw NetworkError.invalidResponse }
        }
    }

    private func get<Value: Codable>(
        _ path: String, subject: String? = nil, query: [URLQueryItem] = [], validate: (Value) throws -> Void
    ) async throws -> Observed<Value> {
        guard let token = connection.accessToken else { throw NetworkError.unauthorized }
        let url = connection.url.appending(path: "api/v1/bitcoin/\(path)")
            .appending(queryItems: [URLQueryItem(name: "network", value: network.rawValue)] + query)
        let response = try await client.json(
            Observed<Value>.self, for: HTTPRequest(url: url, bearerToken: token), decoder: BackendCoding.decoder()
        )
        guard response.network == network else { throw NetworkError.networkMismatch }
        guard response.subject == subject else { throw NetworkError.invalidResponse }
        try validate(response.value)
        return response
    }

    /// Guards against asking one network about another network's address.
    private func checked(_ address: BitcoinAddress) throws -> String {
        guard address.network == network else { throw BitcoinAddress.ValidationError.wrongNetwork }
        return address.text
    }
}
