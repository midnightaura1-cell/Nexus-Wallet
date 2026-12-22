import Crypto
import Foundation
import Synchronization

/// The access tokens of the apps. Only their SHA-256 hashes are stored, so the
/// file cannot be used to sign in. One line per token: `name hash`.
public final class AccessTokens: Sendable {
    private struct State {
        var names: [String: String] = [:]
        var modified: Date?
    }

    private let file: URL
    private let state = Mutex(State())

    public init(file: URL) throws {
        self.file = file
        try state.withLock { try Self.load(file, into: &$0) }
        guard state.withLock({ !$0.names.isEmpty }) else {
            throw SettingsError("There is no access token yet. Run: nexus-backend new-token <name>")
        }
    }

    /// The name of a valid token. Changes to the file apply at once, so removing
    /// a line signs that app out.
    func name(for token: String) -> String? {
        state.withLock { state in
            do {
                try Self.load(file, into: &state)
            } catch {
                // Without the file nobody can be verified.
                state = State()
            }
            // Looking up a hash of 256 random bits reveals nothing through timing.
            return state.names[Self.hash(token)]
        }
    }

    /// Creates a token, adds its hash to the file and returns it. It cannot be shown again.
    public static func create(name: String, file: URL) throws -> String {
        guard name.wholeMatch(of: /[A-Za-z0-9_-]{1,32}/) != nil else {
            throw SettingsError("Use 1 to 32 letters, digits, - or _ as the name.")
        }
        var state = State()
        if FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) { try load(file, into: &state) }
        guard !state.names.values.contains(name) else { throw SettingsError("There already is a token “\(name)”.") }

        let token = "nxs_" + SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }.base64EncodedString()
            .replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
        state.names[hash(token)] = name
        let text = state.names.sorted { $0.value < $1.value }.map { "\($0.value) \($0.key)\n" }.joined()
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try Data(text.utf8).write(to: file, options: .atomic)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o600], ofItemAtPath: file.path(percentEncoded: false)
        )
        return token
    }

    private static func load(_ file: URL, into state: inout State) throws {
        let path = file.path(percentEncoded: false)
        guard let modified = try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date
        else { throw SettingsError("The access tokens could not be read.") }
        guard modified != state.modified else { return }
        var names: [String: String] = [:]
        for line in String(decoding: try Data(contentsOf: file), as: UTF8.self).split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: " ")
            guard parts.count == 2, parts[1].wholeMatch(of: /[0-9a-f]{64}/) != nil else {
                throw SettingsError("The file of access tokens is damaged.")
            }
            names[String(parts[1])] = String(parts[0])
        }
        state = State(names: names, modified: modified)
    }

    private static func hash(_ token: String) -> String {
        SHA256.hash(data: Data(token.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
