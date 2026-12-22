import Foundation
import NexusNetworking
import NexusSecurity
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Calls Bitcoin Core. Only the methods in `Method` can be called: all read,
/// except for `sendrawtransaction`, which passes on a transaction signed elsewhere.
///
/// https://developer.bitcoin.org/reference/rpc/
struct CoreRPC: Sendable {
    enum Method: String, CaseIterable {
        case getblockchaininfo, getblockhash, getblock, getrawmempool, getrawtransaction, getmempoolinfo
        case estimatesmartfee, sendrawtransaction
    }

    enum Parameter: Encodable {
        case int(Int), string(String)

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .int(let value): try container.encode(value)
            case .string(let value): try container.encode(value)
            }
        }
    }

    private let url: URL
    private let credentialsFile: URL
    private let session: URLSession

    /// - Parameter credentialsFile: Contains `user:password`. Bitcoin Core's own
    ///   `.cookie` file works too; it is read each time because it changes on restart.
    init(url: URL, credentialsFile: URL, timeout: TimeInterval = 60) throws {
        guard HTTPRequest.isSecure(url) else { throw NetworkError.insecureURL }
        self.url = url
        self.credentialsFile = credentialsFile
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.urlCache = nil
        session = URLSession(configuration: configuration, delegate: ChallengeRefuser(), delegateQueue: nil)
    }

    func call<Value: Decodable & Sendable>(
        _ method: Method, _ parameters: [Parameter] = [], as type: Value.Type = Value.self
    ) async throws -> Value {
        guard let result = try await batch(method, [parameters], as: type).first else {
            throw ProviderError.invalidResponse
        }
        return try result.get()
    }

    /// Calls a method several times in one request. Results are in the order of `calls`.
    func batch<Value: Decodable & Sendable>(
        _ method: Method, _ calls: [[Parameter]], as type: Value.Type = Value.self
    ) async throws -> [Result<Value, ProviderError>] {
        guard !calls.isEmpty else { return [] }
        let body = calls.enumerated().map { Call(id: $0.offset, method: method.rawValue, params: $0.element) }
        let responses = try JSONDecoder().decode([Response<Value>].self, from: try await send(body))
        let byID = Dictionary(responses.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return try calls.indices.map { index in
            guard let response = byID[index] else { throw ProviderError.invalidResponse }
            if let error = response.error { return .failure(.rpc(code: error.code)) }
            guard let result = response.result else { throw ProviderError.invalidResponse }
            return .success(result)
        }
    }

    private func send(_ calls: [Call]) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(calls)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Basic \(try credentials().reveal())", forHTTPHeaderField: "Authorization")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            switch error.code {
            // Linux also reports a refused password this way, see ChallengeRefuser.
            case .cancelled: throw Task.isCancelled ? CancellationError() : NetworkError.unauthorized
            case .timedOut: throw NetworkError.timedOut
            default: throw NetworkError.unreachable
            }
        }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: return data
        case 401, 403: throw NetworkError.unauthorized
        case let status?: throw NetworkError.unexpectedStatus(status)
        case nil: throw ProviderError.invalidResponse
        }
    }

    private func credentials() throws -> Sensitive<String> {
        // Bitcoin Core deletes its cookie when it stops.
        guard let data = try? Data(contentsOf: credentialsFile) else { throw ProviderError.unavailable }
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return Sensitive(Data(text.utf8).base64EncodedString())
    }

    private struct Call: Encodable {
        let jsonrpc = "2.0"
        let id: Int
        let method: String
        let params: [Parameter]
    }

    private struct Response<Value: Decodable & Sendable>: Decodable, Sendable {
        struct Failure: Decodable { let code: Int }
        let id: Int
        let result: Value?
        let error: Failure?
    }
}

/// Accepts a refused password as the final answer. Without this, `URLSession` on
/// Linux tries the same request again and never returns.
private final class ChallengeRefuser: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        completionHandler(.rejectProtectionSpace, nil)
    }
}
