import Foundation
import NexusCore

/// Adds status checking, a size limit, retries, JSON decoding and logging to a
/// transport. Throws only `NetworkError` or `CancellationError`.
public struct HTTPClient: Sendable {
    private let configuration: NetworkConfiguration
    private let transport: any HTTPTransport
    private let logger: any AppLogger
    private let sleep: @Sendable (Duration) async throws -> Void

    /// - Parameter transport: Defaults to `URLSessionTransport`.
    public init(
        configuration: NetworkConfiguration = NetworkConfiguration(),
        transport: (any HTTPTransport)? = nil,
        logger: any AppLogger = SilentLogger(),
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.configuration = configuration
        self.transport = transport ?? URLSessionTransport(configuration: configuration)
        self.logger = logger
        self.sleep = sleep
    }

    public func data(for request: HTTPRequest) async throws -> Data {
        var attempt = 1
        var delay = configuration.retryDelay
        while true {
            do {
                return try await sendOnce(request)
            } catch let error as NetworkError {
                log(error, attempt: attempt)
                guard error.isTransient, attempt < configuration.maxAttempts else { throw error }
            }
            try await sleep(delay)
            attempt += 1
            delay *= 2
        }
    }

    public func json<Value: Decodable>(
        _ type: Value.Type, for request: HTTPRequest, decoder: JSONDecoder = JSONDecoder()
    ) async throws -> Value {
        let body = try await data(for: request)
        do {
            return try decoder.decode(type, from: body)
        } catch {
            // The decoding error is dropped because it can quote the response.
            logger.log(LogEvent(.error, .network, "Response could not be decoded"))
            throw NetworkError.invalidResponse
        }
    }

    private func sendOnce(_ request: HTTPRequest) async throws -> Data {
        let clock = ContinuousClock()
        let start = clock.now
        let response = try await transport.send(request)
        switch response.statusCode {
        case 200...299: break
        case 400 where request.body != nil: throw NetworkError.rejected
        case 401, 403: throw NetworkError.unauthorized
        case 404: throw NetworkError.notFound
        case 429: throw NetworkError.rateLimited
        default: throw NetworkError.unexpectedStatus(response.statusCode)
        }
        guard response.body.count <= configuration.maxResponseBytes else {
            throw NetworkError.responseTooLarge
        }
        // The URL is never logged: its path contains the address being looked up.
        logger.log(LogEvent(.debug, .network, "Request succeeded", ["duration": .duration(clock.now - start)]))
        return response.body
    }

    private func log(_ error: NetworkError, attempt: Int) {
        if case .unexpectedStatus(let status) = error {
            logger.log(LogEvent(.error, .network, "Request failed", [
                "code": .code(error.logCode), "status": .number(status), "attempt": .number(attempt),
            ]))
        } else {
            logger.log(LogEvent(.error, .network, "Request failed", [
                "code": .code(error.logCode), "attempt": .number(attempt),
            ]))
        }
    }
}
