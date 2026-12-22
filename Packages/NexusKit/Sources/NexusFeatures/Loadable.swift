/// The state of data that is fetched asynchronously.
public enum Loadable<Value: Sendable>: Sendable {
    case loading
    case loaded(Value)
    case failed(message: String)

    public var value: Value? {
        if case .loaded(let value) = self { value } else { nil }
    }

    /// Runs `operation` and wraps its result. Returns `nil` if it was cancelled,
    /// in which case the previous state should be kept.
    @MainActor
    static func result(of operation: @MainActor () async throws -> Value) async -> Loadable? {
        do {
            return .loaded(try await operation())
        } catch is CancellationError {
            return nil
        } catch {
            return .failed(message: AppError(error).message)
        }
    }
}
