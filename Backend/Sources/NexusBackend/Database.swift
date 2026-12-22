import CSQLite
import Foundation

struct DatabaseError: Error, Equatable {
    let code: Int32
}

/// A minimal wrapper around SQLite. Values are always bound, never put into SQL text.
/// Not thread-safe: keep it inside one actor.
final class Database {
    enum Value {
        case int(Int64), text(String), null

        init(_ value: Int?) { self = value.map { .int(Int64($0)) } ?? .null }
        init(_ value: String?) { self = value.map(Value.text) ?? .null }
    }

    struct Row {
        fileprivate let statement: OpaquePointer

        func int(_ column: Int32) -> Int64 { sqlite3_column_int64(statement, column) }
        func optionalInt(_ column: Int32) -> Int64? {
            sqlite3_column_type(statement, column) == SQLITE_NULL ? nil : int(column)
        }
        func text(_ column: Int32) -> String? { sqlite3_column_text(statement, column).map { String(cString: $0) } }
    }

    private var handle: OpaquePointer?
    private var statements: [String: OpaquePointer] = [:]

    /// - Parameter path: A file, or `:memory:`.
    init(path: String) throws {
        try check(sqlite3_open_v2(path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX, nil))
        sqlite3_busy_timeout(handle, 5000)
        try script("PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL; PRAGMA cache_size = -65536;")
    }

    deinit {
        statements.values.forEach { sqlite3_finalize($0) }
        sqlite3_close_v2(handle)
    }

    func script(_ sql: String) throws {
        try check(sqlite3_exec(handle, sql, nil, nil, nil))
    }

    var lastInsertedID: Int64 { sqlite3_last_insert_rowid(handle) }

    @discardableResult
    func query<Result>(_ sql: String, _ values: [Value] = [], _ read: (Row) throws -> Result) throws -> [Result] {
        let statement = try prepared(sql)
        defer {
            sqlite3_reset(statement)
            sqlite3_clear_bindings(statement)
        }
        for (offset, value) in values.enumerated() {
            let index = Int32(offset + 1)
            switch value {
            case .int(let int): try check(sqlite3_bind_int64(statement, index, int))
            case .text(let text): try check(sqlite3_bind_text(statement, index, text, -1, Self.copied))
            case .null: try check(sqlite3_bind_null(statement, index))
            }
        }
        var results: [Result] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: results.append(try read(Row(statement: statement)))
            case SQLITE_DONE: return results
            case let code: throw DatabaseError(code: code)
            }
        }
    }

    func run(_ sql: String, _ values: [Value] = []) throws {
        try query(sql, values) { _ in }
    }

    /// Everything in `body` happens, or nothing does.
    func transaction<Result>(_ body: () throws -> Result) throws -> Result {
        try script("BEGIN IMMEDIATE")
        do {
            let result = try body()
            try script("COMMIT")
            return result
        } catch {
            try? script("ROLLBACK")
            throw error
        }
    }

    private func prepared(_ sql: String) throws -> OpaquePointer {
        if let statement = statements[sql] { return statement }
        var statement: OpaquePointer?
        try check(sqlite3_prepare_v2(handle, sql, -1, &statement, nil))
        guard let statement else { throw DatabaseError(code: SQLITE_MISUSE) }
        statements[sql] = statement
        return statement
    }

    private func check(_ code: Int32) throws {
        guard code == SQLITE_OK else { throw DatabaseError(code: code) }
    }

    /// Tells SQLite to copy a string, because Swift's memory is only valid during the call.
    private static let copied = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
}
