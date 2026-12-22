public enum NetworkError: Error, Equatable, Sendable {
    /// The URL is not HTTPS.
    case insecureURL
    /// The request never got an HTTP response (offline, DNS or TLS failure…).
    case unreachable
    case timedOut
    /// The server asked us to slow down (HTTP 429).
    case rateLimited
    /// Any other status code outside 200–299.
    case unexpectedStatus(Int)
    /// The response is larger than the client accepts.
    case responseTooLarge
    /// The response is not in the expected format.
    case invalidResponse

    var isTransient: Bool {
        switch self {
        case .unreachable, .timedOut, .rateLimited: true
        case .unexpectedStatus(let code): (500...599).contains(code)
        case .insecureURL, .responseTooLarge, .invalidResponse: false
        }
    }

    /// A fixed name that is safe to log.
    public var logCode: StaticString {
        switch self {
        case .insecureURL: "network.insecure-url"
        case .unreachable: "network.unreachable"
        case .timedOut: "network.timed-out"
        case .rateLimited: "network.rate-limited"
        case .unexpectedStatus: "network.unexpected-status"
        case .responseTooLarge: "network.response-too-large"
        case .invalidResponse: "network.invalid-response"
        }
    }
}
