/// Privacy-conscious logging.
///
/// Text in a log event must be a `StaticString`: a literal in the source code.
/// Addresses, URLs, amounts and error descriptions are runtime strings, so
/// passing one is a compile error. Only numbers and durations can vary.
public protocol AppLogger: Sendable {
    func log(_ event: LogEvent)
}

public struct LogEvent: Sendable {
    public enum Level: Sendable { case debug, info, error }

    public enum Category: String, Sendable {
        case app, network, security, storage
    }

    public enum Value: Sendable {
        /// Counts, sizes and status codes. Never an amount of money.
        case number(Int)
        case duration(Duration)
        case code(StaticString)
    }

    public let level: Level
    public let category: Category
    public let message: StaticString
    public let details: KeyValuePairs<StaticString, Value>

    public init(
        _ level: Level, _ category: Category, _ message: StaticString,
        _ details: KeyValuePairs<StaticString, Value> = [:]
    ) {
        self.level = level
        self.category = category
        self.message = message
        self.details = details
    }

    /// For example `Request failed code=network.timed-out attempt=2`.
    public var text: String {
        details.reduce(into: "\(message)") { text, detail in
            let value = switch detail.value {
            case .number(let number): "\(number)"
            case .duration(let duration): "\(duration / .milliseconds(1))ms"
            case .code(let code): "\(code)"
            }
            text += " \(detail.key)=\(value)"
        }
    }
}

/// Discards everything.
public struct SilentLogger: AppLogger {
    public init() {}
    public func log(_ event: LogEvent) {}
}
