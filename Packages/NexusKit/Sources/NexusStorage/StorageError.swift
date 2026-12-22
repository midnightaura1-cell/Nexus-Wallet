public enum StorageError: Error, Equatable, Sendable {
    /// The database could not be opened. It is left untouched.
    case unavailable
    /// A saved record has a value this version does not understand.
    case unreadable
    case readFailed
    case writeFailed
    case alreadyWatched

    /// A fixed name that is safe to log.
    public var logCode: StaticString {
        switch self {
        case .unavailable: "storage.unavailable"
        case .unreadable: "storage.unreadable"
        case .readFailed: "storage.read-failed"
        case .writeFailed: "storage.write-failed"
        case .alreadyWatched: "storage.already-watched"
        }
    }
}
