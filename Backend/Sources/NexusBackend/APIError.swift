import Foundation
import Hummingbird
import NexusBitcoin
import NexusNetworking

/// What a client is told when something goes wrong. Never contains internal details.
struct APIError: Error, Equatable {
    let status: HTTPResponse.Status
    let code: String
    let message: String
    var retryAfter: Int?

    init(_ status: HTTPResponse.Status, _ code: String, _ message: String, retryAfter: Int? = nil) {
        self.status = status
        self.code = code
        self.message = message
        self.retryAfter = retryAfter
    }

    init(_ error: any Error) {
        self = switch error {
        case let error as APIError: error
        case BitcoinAddress.ValidationError.malformed:
            APIError(.badRequest, "invalid_address", "This is not a valid Bitcoin address.")
        case BitcoinAddress.ValidationError.wrongNetwork:
            APIError(.badRequest, "wrong_network", "This address belongs to another Bitcoin network.")
        case ProviderError.unknownCursor:
            APIError(.badRequest, "invalid_cursor", "Start again from the first page.")
        case NetworkError.rejected:
            APIError(.badRequest, "transaction_rejected", "The network does not accept this transaction.")
        case NetworkError.notFound: APIError(.notFound, "not_found", "Unknown address or transaction.")
        // The request was checked before, so a provider that refuses it cannot handle its size.
        case ProviderError.tooManyOutputs, NetworkError.unexpectedStatus(400):
            APIError(.unprocessableContent, "address_too_large", "This address has too much activity.")
        case ProviderError.syncing:
            APIError(.serviceUnavailable, "syncing", "The blockchain is still being read.", retryAfter: 30)
        case ProviderError.noFeeEstimate:
            APIError(.serviceUnavailable, "fees_unavailable", "There is no fee estimate right now.", retryAfter: 60)
        case NetworkError.rateLimited:
            APIError(.serviceUnavailable, "busy", "The blockchain provider is busy.", retryAfter: 30)
        case NetworkError.timedOut:
            APIError(.gatewayTimeout, "timeout", "The blockchain provider did not answer in time.")
        case ProviderError.unavailable, NetworkError.unreachable, NetworkError.unexpectedStatus(500...599),
             // Bitcoin Core is starting.
             ProviderError.rpc(code: -28):
            APIError(
                .serviceUnavailable, "provider_unavailable", "The blockchain provider is not reachable.",
                retryAfter: 10
            )
        case is ProviderError, is NetworkError, is DecodingError:
            APIError(.badGateway, "bad_provider_response", "The blockchain provider sent an unusable answer.")
        case let error as any HTTPResponseError where error.status == .notFound:
            APIError(.notFound, "unknown_endpoint", "There is no such endpoint.")
        case let error as any HTTPResponseError where error.status.kind == .clientError:
            APIError(error.status, "bad_request", "The request is not valid.")
        default: APIError(.internalServerError, "internal", "Something went wrong.")
        }
    }

    func response() -> Response {
        struct Body: Encodable {
            struct Details: Encodable { let code: String, message: String }
            let error: Details
        }
        var response = Response(json: Body(error: .init(code: code, message: message)), status: status)
        if let retryAfter { response.headers[.retryAfter] = String(retryAfter) }
        if status == .unauthorized { response.headers[.wwwAuthenticate] = "Bearer" }
        return response
    }
}

extension Response {
    init(json value: some Encodable, status: HTTPResponse.Status = .ok) {
        guard let data = try? BackendCoding.encoder().encode(value) else {
            self.init(status: .internalServerError)
            return
        }
        self.init(
            status: status,
            headers: [
                .contentType: "application/json; charset=utf-8", .cacheControl: "no-store",
                .xContentTypeOptions: "nosniff",
            ],
            body: ResponseBody(byteBuffer: ByteBuffer(bytes: data))
        )
    }
}
