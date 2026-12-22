import Foundation
import Hummingbird
import Logging
import Synchronization

struct APIContext: RequestContext {
    var coreContext: CoreRequestContextStorage
    /// Shared with the outer middleware, which logs it after the request.
    let client = ClientName()

    init(source: Source) { coreContext = CoreRequestContextStorage(source: source) }

    final class ClientName: Sendable {
        private let storage = Mutex<String?>(nil)
        var value: String? {
            get { storage.withLock { $0 } }
            set { storage.withLock { $0 = newValue } }
        }
    }
}

/// Turns errors into responses and logs each request. The log has the pattern of
/// the path, such as `/address/{address}/balance`, and never the address itself.
struct AccessLog: RouterMiddleware {
    let logger: Logger

    func handle(
        _ request: Request, context: APIContext, next: (Request, APIContext) async throws -> Response
    ) async throws -> Response {
        let start = ContinuousClock.now
        var code: String?
        let response: Response
        do {
            response = try await next(request, context)
        } catch {
            let failure = APIError(error)
            code = failure.code
            response = failure.response()
        }
        var details: Logger.Metadata = [
            "method": "\(request.method.rawValue)", "route": "\(context.endpointPath ?? "unknown")",
            "status": "\(response.status.code)", "ms": "\((ContinuousClock.now - start) / .milliseconds(1))",
        ]
        if let client = context.client.value { details["client"] = "\(client)" }
        if let code { details["error"] = "\(code)" }
        logger.log(level: response.status.code >= 500 ? .error : .info, "Request", metadata: details)
        return response
    }
}

/// Lets only requests with a valid access token through, and not too many of them.
struct Authentication: RouterMiddleware {
    let tokens: AccessTokens
    let limiter: RateLimiter
    /// Shared by everyone without a valid token, so guessing is slow.
    let failures = RateLimiter(perMinute: 60)

    func handle(
        _ request: Request, context: APIContext, next: (Request, APIContext) async throws -> Response
    ) async throws -> Response {
        let header = request.headers[.authorization] ?? ""
        guard header.hasPrefix("Bearer "), let name = tokens.name(for: String(header.dropFirst(7))) else {
            if let wait = await failures.secondsToWait("") { throw Self.tooMany(wait) }
            throw APIError(.unauthorized, "unauthorized", "A valid access token is required.")
        }
        context.client.value = name
        if let wait = await limiter.secondsToWait(name) { throw Self.tooMany(wait) }
        return try await next(request, context)
    }

    private static func tooMany(_ wait: Int) -> APIError {
        APIError(.tooManyRequests, "rate_limited", "Too many requests.", retryAfter: wait)
    }
}
