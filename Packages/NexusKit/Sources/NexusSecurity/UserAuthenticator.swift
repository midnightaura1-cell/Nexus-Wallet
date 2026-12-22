public enum AuthenticationError: Error, Equatable, Sendable {
    /// The person cancelled, or did not pass the check.
    case failed
    /// The device has no passcode or password to check against.
    case unavailable

    /// A fixed name that is safe to log.
    public var logCode: StaticString {
        switch self {
        case .failed: "authentication.failed"
        case .unavailable: "authentication.unavailable"
        }
    }
}

/// Confirms that the person using the app is the device owner.
public protocol UserAuthenticator: Sendable {
    /// Returns normally on success and throws `AuthenticationError` otherwise.
    func authenticate(reason: String) async throws(AuthenticationError)
}
