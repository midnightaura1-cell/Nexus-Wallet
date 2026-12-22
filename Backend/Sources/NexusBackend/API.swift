import Hummingbird
import Logging
import NexusBitcoin
import NexusCore

/// The HTTP interface, described in README.md. It has no keys: transactions
/// arrive signed, and are only passed on.
struct API: Sendable {
    let readers: [BitcoinNetwork: CachingReader]

    func router(tokens: AccessTokens, limiter: RateLimiter, logger: Logger) -> Router<APIContext> {
        let router = Router(context: APIContext.self)
        router.add(middleware: AccessLog(logger: logger))
        router.get("health") { _, _ in await health() }

        let bitcoin = router.group("api/v1/bitcoin").add(middleware: Authentication(tokens: tokens, limiter: limiter))
        bitcoin.get("network") { request, _ in
            Response(json: try await reader(for: request).reader.chainStatus())
        }
        bitcoin.get("blocks/latest") { request, _ in
            Response(json: try await reader(for: request).reader.chainStatus().map(\.latestBlock))
        }
        bitcoin.get("fees") { request, _ in
            Response(json: try await reader(for: request).reader.feeEstimates())
        }
        bitcoin.get("address/{address}/balance") { request, context in
            let (reader, address) = try address(request, context)
            return Response(json: try await reader.balance(of: address))
        }
        bitcoin.get("address/{address}/utxos") { request, context in
            let (reader, address) = try address(request, context)
            return Response(json: try await reader.unspentOutputs(of: address))
        }
        bitcoin.get("address/{address}/transactions") { request, context in
            let (reader, address) = try address(request, context)
            let cursor = try request.uri.queryParameters["after"].map { try transactionID(String($0)) }
            return Response(json: try await reader.transactions(of: address, after: cursor))
        }
        bitcoin.get("transaction/{txid}") { request, context in
            let reader = try reader(for: request).reader
            return Response(json: try await reader.transaction(transactionID(context.parameters.get("txid") ?? "")))
        }
        bitcoin.post("transactions") { request, _ in
            let (network, reader) = try reader(for: request)
            guard network != .mainnet else {
                throw APIError(.forbidden, "sending_disabled", "This version sends on test networks only.")
            }
            let body = try await request.body.collect(upTo: SignedTransaction.maximumBytes * 2)
            guard let transaction = SignedTransaction(hex: String(buffer: body)) else {
                throw APIError(.badRequest, "invalid_transaction", "This is not a signed transaction.")
            }
            try await reader.broadcast(transaction)
            return Response(json: Observed(
                BroadcastReceipt(txid: transaction.id), network: network, source: "broadcast",
                subject: transaction.id.text
            ))
        }
        return router
    }

    private func reader(for request: Request) throws -> (network: BitcoinNetwork, reader: CachingReader) {
        guard let name = request.uri.queryParameters["network"] else {
            // Guessing could show one network's data as another's.
            guard readers.count == 1, let only = readers.first else {
                throw APIError(.badRequest, "network_required", "Add ?network= to the request.")
            }
            return (only.key, only.value)
        }
        guard let network = BitcoinNetwork(rawValue: String(name)), let reader = readers[network] else {
            throw APIError(.badRequest, "unknown_network", "This server does not offer that network.")
        }
        return (network, reader)
    }

    private func address(
        _ request: Request, _ context: APIContext
    ) throws -> (CachingReader, BitcoinAddress) {
        let (network, reader) = try reader(for: request)
        return (reader, try BitcoinAddress(context.parameters.get("address") ?? "", network: network))
    }

    private func transactionID(_ text: String) throws -> TransactionID {
        guard let id = TransactionID(text) else {
            throw APIError(.badRequest, "invalid_txid", "This is not a valid transaction ID.")
        }
        return id
    }

    /// For monitoring. Needs no token, so it says only whether each network works.
    private func health() async -> Response {
        struct Health: Encodable { let status: String, networks: [String: String] }
        let states = await withTaskGroup(of: (String, String).self) { group in
            for (network, reader) in readers {
                group.addTask {
                    do {
                        return (network.rawValue, try await reader.chainStatus().value.sync.rawValue)
                    } catch {
                        return (network.rawValue, "unavailable")
                    }
                }
            }
            return await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
        }
        let isHealthy = states.values.allSatisfy { $0 == ChainStatus.Sync.synced.rawValue }
        return Response(
            json: Health(status: isHealthy ? "ok" : "degraded", networks: states),
            status: isHealthy ? .ok : .serviceUnavailable
        )
    }
}
