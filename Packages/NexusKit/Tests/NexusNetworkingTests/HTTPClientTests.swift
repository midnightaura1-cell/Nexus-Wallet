import Foundation
import NexusCore
import Testing
@testable import NexusNetworking

/// Replays results in order and counts the calls.
private actor StubTransport: HTTPTransport {
    private var results: [Result<HTTPResponse, NetworkError>]
    private(set) var callCount = 0

    init(_ results: [Result<HTTPResponse, NetworkError>]) { self.results = results }

    func send(_ request: HTTPRequest) throws -> HTTPResponse {
        callCount += 1
        return try results.removeFirst().get()
    }
}

private actor SleepRecorder {
    private(set) var delays: [Duration] = []
    func record(_ delay: Duration) { delays.append(delay) }
}

private func response(_ status: Int, _ body: String = "") -> Result<HTTPResponse, NetworkError> {
    .success(HTTPResponse(statusCode: status, body: Data(body.utf8)))
}

@Suite struct HTTPClientTests {
    private let request: HTTPRequest

    init() throws {
        request = try HTTPRequest(url: #require(URL(string: "https://example.com/secret-address")))
    }

    @Test(arguments: ["http://example.com", "file:///etc/passwd", "https:", "http://localhost.example.com", "http://10.0.0.1"])
    func rejectsInsecureURLs(text: String) throws {
        let url = try #require(URL(string: text))
        #expect(throws: NetworkError.insecureURL) { try HTTPRequest(url: url) }
    }

    @Test func decodesJSON() async throws {
        let client = HTTPClient(transport: StubTransport([response(200, "42")]))
        #expect(try await client.json(Int.self, for: request) == 42)
    }

    @Test func reportsMalformedJSON() async {
        let client = HTTPClient(transport: StubTransport([response(200, "<html>")]))
        await #expect(throws: NetworkError.invalidResponse) { try await client.json(Int.self, for: request) }
    }

    @Test func retriesTransientFailuresWithBackoff() async throws {
        let transport = StubTransport([.failure(.unreachable), response(503), response(200, "ok")])
        let recorder = SleepRecorder()
        let client = HTTPClient(
            configuration: NetworkConfiguration(maxAttempts: 3, retryDelay: .seconds(1)),
            transport: transport,
            sleep: { await recorder.record($0) }
        )
        #expect(try await client.data(for: request) == Data("ok".utf8))
        #expect(await recorder.delays == [.seconds(1), .seconds(2)])
    }

    @Test func givesUpAfterMaxAttempts() async {
        let transport = StubTransport([response(429), response(429), response(200)])
        let client = HTTPClient(
            configuration: NetworkConfiguration(maxAttempts: 2), transport: transport, sleep: { _ in }
        )
        await #expect(throws: NetworkError.rateLimited) { try await client.data(for: request) }
        #expect(await transport.callCount == 2)
    }

    @Test func doesNotRetryClientErrors() async {
        let transport = StubTransport([response(404), response(200)])
        let client = HTTPClient(transport: transport, sleep: { _ in })
        await #expect(throws: NetworkError.notFound) { try await client.data(for: request) }
        #expect(await transport.callCount == 1)
    }

    @Test func rejectsOversizedResponses() async {
        let client = HTTPClient(
            configuration: NetworkConfiguration(maxResponseBytes: 4),
            transport: StubTransport([response(200, "12345")])
        )
        await #expect(throws: NetworkError.responseTooLarge) { try await client.data(for: request) }
    }

    @Test func realTransportReportsTimeouts() async {
        // Zero patience: fails before any server could answer.
        let configuration = NetworkConfiguration(
            idleTimeout: .milliseconds(1), totalTimeout: .milliseconds(1), maxAttempts: 1
        )
        let client = HTTPClient(configuration: configuration)
        await #expect(throws: NetworkError.self) { try await client.data(for: request) }
    }

    @Test func logsNeverContainTheURLOrResponse() async {
        let logger = RecordingLogger()
        let client = HTTPClient(
            transport: StubTransport([response(503), response(200, "secret-body")]), logger: logger, sleep: { _ in }
        )
        _ = try? await client.json(Int.self, for: request)
        #expect(logger.texts.contains("Request failed code=network.unexpected-status status=503 attempt=1"))
        #expect(logger.texts.contains("Response could not be decoded"))
        #expect(!logger.texts.contains { $0.contains("secret") || $0.contains("example.com") })
    }
}

private final class RecordingLogger: AppLogger, @unchecked Sendable {
    private let lock = NSLock()
    private var events: [LogEvent] = []

    func log(_ event: LogEvent) { lock.withLock { events.append(event) } }
    var texts: [String] { lock.withLock { events.map(\.text) } }
}
