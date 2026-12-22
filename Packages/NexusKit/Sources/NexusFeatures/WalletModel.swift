import Foundation
import NexusBitcoin
import NexusCore
import NexusNetworking
import NexusSecurity
import NexusSigning
import NexusStorage
import Observation

/// The app's own wallet: one key, made on this device and kept in its Keychain.
///
/// The recovery phrase leaves the Keychain only to be shown to its owner or to
/// sign a payment, both after authentication. No server ever gets it.
@MainActor
@Observable
public final class WalletModel {
    public enum State: Equatable, Sendable {
        case loading
        case none
        /// Holds what addresses are made of, which is public.
        case ready(publicKeyHash: [UInt8])
        /// Unknown, so nothing may be created: that could replace an existing key.
        case failed(message: String)
    }

    public private(set) var state: State = .loading
    /// Set when the Keychain is not available and the key will be forgotten on quit.
    public private(set) var isTemporary = false
    public var errorMessage: String?

    static let phraseKey = SecureStoreKey("wallet-recovery-phrase")
    private let secureStore: any SecureStore
    private let watchlist: any WatchlistRepository
    private let authenticator: any UserAuthenticator
    private let logger: any AppLogger
    private var temporaryPhrase: Sensitive<String>?
    private var isBusy = false
    /// Coins of payments that were sent, or may have been. A provider can take a
    /// moment to notice, and choosing them again could replace the first payment.
    private var reservedCoins: Set<UnspentOutput.ID> = []

    public init(
        secureStore: any SecureStore, watchlist: any WatchlistRepository,
        authenticator: any UserAuthenticator, logger: any AppLogger
    ) {
        self.secureStore = secureStore
        self.watchlist = watchlist
        self.authenticator = authenticator
        self.logger = logger
    }

    /// The wallet's address, or `nil` without a wallet and on Mainnet.
    public func address(on network: BitcoinNetwork) -> BitcoinAddress? {
        guard case .ready(let hash) = state else { return nil }
        return try? BitcoinAddress(publicKeyHash: hash, network: network)
    }

    /// Looks for a saved wallet, unless the answer is known already.
    public func load() async {
        switch state {
        case .none, .ready: return
        case .loading, .failed: break
        }
        do {
            guard let phrase = try await storedPhrase() else {
                state = .none
                return
            }
            state = .ready(publicKeyHash: try await Self.key(for: phrase).publicKeyHash)
        } catch {
            state = .failed(message: report(error, "Wallet could not be read"))
        }
    }

    /// Saves a new or restored wallet and adds its address to the watched ones.
    public func save(_ phrase: RecoveryPhrase, on network: BitcoinNetwork) async -> Bool {
        guard !isBusy, state == .none else { return false }
        isBusy = true
        defer { isBusy = false }
        do {
            let hash = try await Self.key(for: phrase.text).publicKeyHash
            do {
                let data = phrase.text.map { Data($0.utf8) }
                try await secureStore.save(data, for: Self.phraseKey)
                // Coins must not be received to a key that was not really stored.
                guard try await secureStore.secret(for: Self.phraseKey)?.reveal() == data.reveal() else {
                    throw AppError.unexpected
                }
            } catch SecureStoreError.missingEntitlement {
                temporaryPhrase = phrase.text
                isTemporary = true
            }
            state = .ready(publicKeyHash: hash)
        } catch {
            errorMessage = report(error, "Wallet could not be saved")
            return false
        }
        errorMessage = nil
        await watchAddress(on: network)
        return true
    }

    /// Makes sure that balances and activity include the wallet's address.
    public func watchAddress(on network: BitcoinNetwork) async {
        guard let address = address(on: network) else { return }
        do {
            guard try await !watchlist.addresses(on: network).contains(where: { $0.address == address.text }) else {
                return
            }
            try await watchlist.add(WatchedAddress(label: "My Wallet", address: address.text, network: network))
        } catch StorageError.alreadyWatched {
            // Added in the meantime.
        } catch {
            errorMessage = report(error, "Wallet address could not be added")
        }
    }

    /// The words, after the owner has proven who they are.
    public func revealPhrase() async -> RecoveryPhrase? {
        do {
            return try RecoveryPhrase(try await unlockedPhrase(reason: "Show your recovery phrase"))
        } catch {
            errorMessage = report(error, "Recovery phrase could not be shown")
            return nil
        }
    }

    /// Deletes the key from this device. Only the written-down words bring it back.
    public func remove() async -> Bool {
        do {
            try await authenticator.authenticate(reason: "Remove the wallet from this device")
            if !isTemporary { try await secureStore.remove(Self.phraseKey) }
        } catch {
            errorMessage = report(error, "Wallet could not be removed")
            return false
        }
        (temporaryPhrase, isTemporary, state, errorMessage) = (nil, false, .none, nil)
        return true
    }

    // MARK: Paying

    func sign(_ payment: Payment) async throws -> SignedTransaction {
        let phrase = try await unlockedPhrase(reason: "Send \(payment.amount.bitcoin.formatted()) test BTC")
        return try await Self.sign(payment, with: phrase)
    }

    /// Leaves out unconfirmed coins and those of earlier payments.
    func spendable(_ coins: [UnspentOutput]) -> [UnspentOutput] {
        coins.filter { $0.block != nil && !reservedCoins.contains($0.id) }
    }

    func reserve(_ coins: [UnspentOutput]) { reservedCoins.formUnion(coins.map(\.id)) }

    // MARK: Secrets

    private func storedPhrase() async throws -> Sensitive<String>? {
        if let temporaryPhrase { return temporaryPhrase }
        do {
            return try await secureStore.secret(for: Self.phraseKey)?.map { String(decoding: $0, as: UTF8.self) }
        } catch SecureStoreError.missingEntitlement {
            return nil // Then nothing can have been stored.
        }
    }

    private func unlockedPhrase(reason: String) async throws -> Sensitive<String> {
        try await authenticator.authenticate(reason: reason)
        guard let phrase = try await storedPhrase() else { throw SigningError.failed }
        return phrase
    }

    // Not on the main actor, because deriving a key takes a moment.
    private nonisolated static func key(for phrase: Sensitive<String>) async throws -> WalletKey {
        try WalletKey(RecoveryPhrase(phrase))
    }

    private nonisolated static func sign(
        _ payment: Payment, with phrase: Sensitive<String>
    ) async throws -> SignedTransaction {
        try await key(for: phrase).sign(payment)
    }

    private func report(_ error: any Error, _ event: StaticString) -> String {
        let error = AppError(error)
        logger.log(LogEvent(.error, .app, event, ["code": .code(error.logCode)]))
        return error.message
    }
}
