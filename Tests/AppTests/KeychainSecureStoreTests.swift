import LocalAuthentication
import NexusSecurity
import XCTest

/// Exercises the real Keychain. Runs inside the app because Keychain access
/// depends on the app's signature.
final class KeychainSecureStoreTests: XCTestCase {
    func testRoundTrip() async throws {
        try XCTSkipUnless(
            LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil),
            "These Keychain items require a device passcode."
        )
        let store = KeychainSecureStore(service: "nexuswallet.tests.\(UUID().uuidString)")
        let key = SecureStoreKey("sample")

        do {
            try await store.save(Sensitive(Data("one".utf8)), for: key)
        } catch SecureStoreError.missingEntitlement {
            throw XCTSkip("Select a development team to test the Keychain. See docs/BUILDING.md.")
        }
        try await store.save(Sensitive(Data("two".utf8)), for: key)
        let saved = try await store.secret(for: key)
        XCTAssertEqual(saved?.reveal(), Data("two".utf8))

        try await store.remove(key)
        let removed = try await store.secret(for: key)
        XCTAssertNil(removed?.reveal())
        try await store.remove(key) // Removing a missing item is not an error.
    }
}
