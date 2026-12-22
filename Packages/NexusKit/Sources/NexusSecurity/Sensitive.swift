/// Wraps a secret so it cannot leak through `print`, string interpolation,
/// `dump` or a debugger summary. Read it explicitly with `reveal()`.
///
/// This prevents accidental logging. It does not erase the value from memory.
public struct Sensitive<Value: Sendable>: Sendable, CustomStringConvertible, CustomDebugStringConvertible,
    CustomReflectable {
    private let value: Value

    public init(_ value: Value) {
        self.value = value
    }

    public func reveal() -> Value { value }

    public func map<New: Sendable>(_ transform: (Value) -> New) -> Sensitive<New> {
        Sensitive<New>(transform(value))
    }

    public var description: String { "<redacted>" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: []) }
}
