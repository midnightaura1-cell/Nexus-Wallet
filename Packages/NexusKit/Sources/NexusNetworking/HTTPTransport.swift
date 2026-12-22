import Foundation
import NexusCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Sends one request. Replaced by a stub in tests.
public protocol HTTPTransport: Sendable {
    func send(_ request: HTTPRequest) async throws -> HTTPResponse
}

/// The production transport. Uses an ephemeral session, so no cookies, cached
/// responses or credentials (which could reveal watched addresses) reach the disk.
public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    public init(configuration: NetworkConfiguration) {
        let session = URLSessionConfiguration.ephemeral
        session.timeoutIntervalForRequest = configuration.idleTimeout / .seconds(1)
        session.timeoutIntervalForResource = configuration.totalTimeout / .seconds(1)
        session.urlCache = nil
        session.httpCookieStorage = nil
        session.httpShouldSetCookies = false
        session.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: session)
    }

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        do {
            let (data, response) = try await session.data(from: request.url)
            guard let response = response as? HTTPURLResponse else {
                throw NetworkError.invalidResponse
            }
            return HTTPResponse(statusCode: response.statusCode, body: data)
        } catch let error as URLError {
            switch error.code {
            case .cancelled: throw CancellationError()
            case .timedOut: throw NetworkError.timedOut
            default: throw NetworkError.unreachable
            }
        }
    }
}
