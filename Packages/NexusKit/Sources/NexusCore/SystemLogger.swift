#if canImport(OSLog)
import OSLog

/// Writes to the system log. Read it in Console.app by filtering on the subsystem.
public struct SystemLogger: AppLogger {
    private let subsystem: String

    /// - Parameter subsystem: The app's bundle identifier.
    public init(subsystem: String) {
        self.subsystem = subsystem
    }

    public func log(_ event: LogEvent) {
        let logger = Logger(subsystem: subsystem, category: event.category.rawValue)
        // Safe to mark public: LogEvent cannot contain runtime strings.
        switch event.level {
        case .debug: logger.debug("\(event.text, privacy: .public)")
        case .info: logger.info("\(event.text, privacy: .public)")
        case .error: logger.error("\(event.text, privacy: .public)")
        }
    }
}
#endif
