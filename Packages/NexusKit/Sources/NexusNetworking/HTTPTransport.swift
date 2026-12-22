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
        self.session = URLSession(configuration: session, delegate: RedirectBlocker(), delegateQueue: nil)
    }

    private static func urlRequest(for request: HTTPRequest) -> URLRequest {
        var result = URLRequest(url: request.url)
        if let token = request.bearerToken {
            result.setValue("Bearer \(token.reveal())", forHTTPHeaderField: "Authorization")
        }
        if let body = request.body {
            result.httpMethod = "POST"
            result.httpBody = Data(body.utf8)
            result.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        }
        return result
    }

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        do {
            let (data, response) = try await session.data(for: Self.urlRequest(for: request))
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

/// Never follows a redirect, which could carry an address or token to another server.
private final class RedirectBlocker: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
