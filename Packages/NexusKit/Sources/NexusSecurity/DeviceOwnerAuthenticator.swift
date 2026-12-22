#if canImport(LocalAuthentication)
import LocalAuthentication

/// Face ID, Touch ID or Apple Watch, falling back to the device passcode.
public struct DeviceOwnerAuthenticator: UserAuthenticator {
    public init() {}

    public func authenticate(reason: String) async throws(AuthenticationError) {
        // A new context every time, so an earlier success is never reused.
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            throw .unavailable
        }
        let succeeded: Bool
        do {
            succeeded = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            throw .failed
        }
        guard succeeded else { throw .failed }
    }
}
#endif
