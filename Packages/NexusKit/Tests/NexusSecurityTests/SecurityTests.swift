import Foundation
import NexusSecurity
import Testing

// The real Keychain needs a signed host app, so it is tested in
// Tests/AppTests/KeychainSecureStoreTests.swift.

@Suite struct SecurityTests {
    @Test func inMemoryStoreRoundTrip() async {
        let store = InMemorySecureStore()
        let key = SecureStoreKey("key")
        await store.save(Sensitive(Data([1])), for: key)
        await store.save(Sensitive(Data([2])), for: key)
        #expect(await store.secret(for: key)?.reveal() == Data([2]))
        await store.remove(key)
        #expect(await store.secret(for: key)?.reveal() == nil)
    }

    @Test func sensitiveValuesNeverPrint() {
        let secret = Sensitive("hunter2")
        var dumped = ""
        dump(secret, to: &dumped)
        for text in ["\(secret)", String(describing: secret), String(reflecting: secret), "\([secret])", dumped] {
            #expect(!text.contains("hunter2"))
        }
        #expect(secret.reveal() == "hunter2")
    }
}
