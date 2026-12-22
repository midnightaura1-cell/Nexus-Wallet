import Foundation
import NexusSecurity

/// An HTTPS request: GET, or POST if it has a body.
public struct HTTPRequest: Sendable {
    public let url: URL
    /// Sent in the `Authorization` header.
    public let bearerToken: Sensitive<String>?
    /// Text to post. Used only for sending a signed transaction.
    public let body: String?

    /// - Throws: `NetworkError.insecureURL` unless the URL uses HTTPS. Plain HTTP
    ///   is accepted only for this same computer, where nothing crosses a network.
    public init(url: URL, bearerToken: Sensitive<String>? = nil, body: String? = nil) throws(NetworkError) {
        guard Self.isSecure(url) else { throw .insecureURL }
        self.url = url
        self.bearerToken = bearerToken
        self.body = body
    }

    public static func isSecure(_ url: URL) -> Bool {
        guard let host = url.host(), !host.isEmpty else { return false }
        return switch url.scheme?.lowercased() {
        case "https": true
        case "http": ["127.0.0.1", "localhost", "::1"].contains(host)
        default: false
        }
    }
}
