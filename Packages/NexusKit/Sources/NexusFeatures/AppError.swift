import NexusBitcoin
import NexusCore
import NexusNetworking
import NexusSecurity
import NexusSigning
import NexusStorage

/// Every failure the app can show. Modules throw their own small error types;
/// this gathers them into one, with a sentence for the user and a code for logs.
public enum AppError: Error, Equatable, Sendable {
    case configuration(ConfigurationError)
    case network(NetworkError)
    case address(BitcoinAddress.ValidationError)
    case storage(StorageError)
    case secureStore(SecureStoreError)
    case authentication(AuthenticationError)
    case signing(SigningError)
    case recoveryPhrase(RecoveryPhrase.ValidationError)
    case unexpected

    public init(_ error: any Error) {
        self = switch error {
        case let error as AppError: error
        case let error as ConfigurationError: .configuration(error)
        case let error as NetworkError: .network(error)
        case let error as BitcoinAddress.ValidationError: .address(error)
        case let error as StorageError: .storage(error)
        case let error as SecureStoreError: .secureStore(error)
        case let error as AuthenticationError: .authentication(error)
        case let error as SigningError: .signing(error)
        case let error as RecoveryPhrase.ValidationError: .recoveryPhrase(error)
        default: .unexpected
        }
    }

    /// One plain sentence the user can act on, without internal details.
    public var message: String {
        switch self {
        case .configuration:
            "NexusWallet isn’t set up correctly. Reinstall the app."
        case .network(.unreachable):
            "Can’t reach the Bitcoin network. Check your connection and try again."
        case .network(.timedOut):
            "The Bitcoin network took too long to respond. Try again."
        case .network(.rateLimited):
            "Too many requests. Wait a minute and try again."
        case .network(.unauthorized):
            "The backend refused the access token. Check it in Settings › Network."
        case .network(.notFound):
            "The blockchain service doesn’t know that address or transaction."
        case .network(.rejected):
            "The network didn’t accept this payment, so nothing was sent. Go back and check it."
        case .network(.networkMismatch):
            "The server answered for a different Bitcoin network, so its data was discarded."
        case .network(.unexpectedStatus(500...599)):
            "The blockchain service isn’t available or is still syncing. Try again later."
        case .network(.insecureURL):
            "Enter a server address that starts with https://."
        case .network:
            "The blockchain service returned something unexpected. Try again later."
        case .address(.malformed):
            "That isn’t a valid Bitcoin address. Check it for typos."
        case .address(.wrongNetwork):
            "That address belongs to a different Bitcoin network."
        case .storage(.alreadyWatched):
            "You’re already watching that address."
        case .storage(.writeFailed):
            "Your change couldn’t be saved."
        case .storage:
            "Your saved data couldn’t be read. It has not been changed."
        case .secureStore:
            "The Keychain isn’t available. Make sure this device has a passcode and is unlocked, then try again."
        case .authentication(.unavailable):
            "Set up a device passcode or password first."
        case .authentication(.failed):
            "Your identity couldn’t be confirmed."
        case .signing(.mainnetDisabled):
            "This version signs payments on test networks only."
        case .signing:
            "The payment couldn’t be signed. Nothing was sent."
        case .recoveryPhrase(.wordCount):
            "Enter all 12 to 24 words, separated by spaces."
        case .recoveryPhrase(.unknownWord(let position)):
            "Word \(position) isn’t in the list of recovery words. Check its spelling."
        case .recoveryPhrase(.checksum):
            "These words don’t belong together. Check their order and spelling."
        case .unexpected:
            "Something went wrong. Try again."
        }
    }

    /// A fixed name that is safe to log.
    public var logCode: StaticString {
        switch self {
        case .configuration(.missingBundleIdentifier): "configuration.missing-bundle-identifier"
        case .configuration(.invalidServiceURL): "configuration.invalid-service-url"
        case .network(let error): error.logCode
        case .address(.malformed): "address.malformed"
        case .address(.wrongNetwork): "address.wrong-network"
        case .storage(let error): error.logCode
        case .secureStore(let error): error.logCode
        case .authentication(let error): error.logCode
        case .signing(let error): error.logCode
        case .recoveryPhrase: "recovery-phrase.invalid"
        case .unexpected: "unexpected"
        }
    }
}
