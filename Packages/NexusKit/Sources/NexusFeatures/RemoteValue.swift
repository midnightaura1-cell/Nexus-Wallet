import NexusBitcoin
import Observation

/// A value one screen loads for itself, such as the details of a transaction.
@MainActor
@Observable
public final class RemoteValue<Value: Sendable> {
    public private(set) var state: Loadable<Observed<Value>> = .loading
    private let read: @Sendable () async throws -> Observed<Value>

    public init(_ read: @escaping @Sendable () async throws -> Observed<Value>) {
        self.read = read
    }

    public func load() async {
        let read = read
        if let result = await Loadable<Observed<Value>>.result(of: { try await read() }) { state = result }
    }
}
