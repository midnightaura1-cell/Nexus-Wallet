import NexusCore
import Testing

@Suite struct AppConfigurationTests {
    private let info: [String: Any] = ["CFBundleIdentifier": "com.example.app", "CFBundleShortVersionString": "1.2"]

    @Test func readsBundleInformation() throws {
        let configuration = try AppConfiguration(info: info)
        #expect(configuration.bundleIdentifier == "com.example.app")
        #expect(configuration.version == "1.2")
        #expect(configuration.blockchainServiceURL.scheme == "https")
    }

    @Test func requiresBundleIdentifier() {
        #expect(throws: ConfigurationError.missingBundleIdentifier) { try AppConfiguration(info: [:]) }
    }

    @Test(arguments: ["http://example.com", "", "https://"])
    func requiresHTTPSService(url: String) {
        #expect(throws: ConfigurationError.invalidServiceURL) {
            try AppConfiguration(info: info, blockchainService: url)
        }
    }

    @Test func alwaysMakesAtLeastOneAttempt() {
        #expect(NetworkConfiguration(maxAttempts: 0).maxAttempts == 1)
    }

    @Test func logTextIsStructured() {
        let event = LogEvent(.info, .app, "Done", [
            "count": .number(3), "time": .duration(.milliseconds(250)), "code": .code("ok"),
        ])
        #expect(event.text == "Done count=3 time=250.0ms code=ok")
    }
}
