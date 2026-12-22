import Foundation

/// A read-only HTTPS request.
///
/// There is no method or body property on purpose: Phase 1 can only issue GET
/// requests, so the app has no code path that could broadcast a transaction.
public struct HTTPRequest: Hashable, Sendable {
    public let url: URL

    /// - Throws: `NetworkError.insecureURL` unless the URL uses HTTPS.
    public init(url: URL) throws(NetworkError) {
        guard url.scheme?.lowercased() == "https", url.host() != nil else {
            throw .insecureURL
        }
        self.url = url
    }
}
