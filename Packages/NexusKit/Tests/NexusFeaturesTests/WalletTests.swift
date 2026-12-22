import Foundation
import NexusBitcoin
import NexusCore
import NexusNetworking
import NexusSecurity
import NexusSigning
import NexusStorage
import Testing
@testable import NexusFeatures

/// The published example phrase of BIP-39. Never use it for anything of value.
private let example = String(repeating: "abandon ", count: 11) + "about"
private let ownAddress = "tb1q6rz28mcfaxtmd6v789l9rrlrusdprr9pqcpvkl"
private let recipient = "tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx"
private let english = Locale(identifier: "en_US")

/// Has one confirmed and one unconfirmed coin, and records what is broadcast.
private actor FakeChain: BlockchainReader, TransactionBroadcaster {
    private(set) var sent: [SignedTransaction] = []
    private var failures: [NetworkError]
    init(failures: [NetworkError] = []) { self.failures = failures }

    func broadcast(_ transaction: SignedTransaction) throws {
        sent.append(transaction)
        if !failures.isEmpty { throw failures.removeFirst() }
    }

    func unspentOutputs(of address: BitcoinAddress) throws -> Observed<[UnspentOutput]> {
        let coins = try [("a", 100_000, true), ("b", 900_000, false)].map { id, value, isConfirmed in
            UnspentOutput(
                transactionID: try #require(TransactionID(String(repeating: id, count: 64))), index: 0,
                address: address.text, value: Satoshis(Int64(value)),
                block: isConfirmed ? BlockReference(height: 1, time: .now) : nil, tipHeight: 1
            )
        }
        return Observed(coins, network: address.network, source: "test", subject: address.text)
    }
    func chainStatus() async throws -> Observed<ChainStatus> { throw NetworkError.unreachable }
    func feeEstimates() async throws -> Observed<FeeEstimates> { throw NetworkError.unreachable }
    func balance(of address: BitcoinAddress) async throws -> Observed<AddressBalance> {
        throw NetworkError.unreachable
    }
    func transactions(
        of address: BitcoinAddress, after cursor: TransactionID?
    ) async throws -> Observed<TransactionPage> { throw NetworkError.unreachable }
    func transaction(_ id: TransactionID) async throws -> Observed<BitcoinTransaction> {
        throw NetworkError.unreachable
    }
}

/// Fails to answer, as the Keychain does while the device is locked.
private struct LockedStore: SecureStore {
    func secret(for key: SecureStoreKey) async throws -> Sensitive<Data>? { throw SecureStoreError.deviceLocked }
    func save(_ secret: Sensitive<Data>, for key: SecureStoreKey) async throws {
        Issue.record("Must not write over an unknown wallet")
    }
    func remove(_ key: SecureStoreKey) async throws {}
}

@MainActor
private func makeWallet(
    _ store: any SecureStore = InMemorySecureStore(), watchlist: FakeWatchlist = FakeWatchlist(),
    authenticationError: AuthenticationError? = nil
) -> WalletModel {
    WalletModel(
        secureStore: store, watchlist: watchlist, authenticator: StubAuthenticator(error: authenticationError),
        logger: SilentLogger()
    )
}

@MainActor
@Suite struct WalletModelTests {
    @Test func createsAKeyAndAddsItsAddress() async throws {
        let store = InMemorySecureStore(), watchlist = FakeWatchlist()
        let wallet = makeWallet(store, watchlist: watchlist)
        await wallet.load()
        #expect(wallet.state == .none && wallet.address(on: .testnet4) == nil)

        #expect(await wallet.save(try RecoveryPhrase(Sensitive(example)), on: .testnet4))
        #expect(wallet.address(on: .testnet4)?.text == ownAddress)
        #expect(wallet.address(on: .mainnet) == nil)
        #expect(await watchlist.addresses(on: .testnet4).map(\.address) == [ownAddress])
        await wallet.watchAddress(on: .testnet4)
        await wallet.watchAddress(on: .mainnet)
        #expect(await watchlist.addresses(on: .testnet4).count == 1)
        #expect(await watchlist.addresses(on: .mainnet).isEmpty)

        // A second wallet cannot replace the first.
        #expect(await !wallet.save(RecoveryPhrase(), on: .testnet4))

        let relaunched = makeWallet(store, watchlist: watchlist)
        await relaunched.load()
        #expect(relaunched.address(on: .testnet4)?.text == ownAddress)
        #expect(await relaunched.revealPhrase()?.text.reveal() == example)
        #expect(await relaunched.remove())
        #expect(relaunched.state == .none)
        #expect(await store.secret(for: WalletModel.phraseKey) == nil)
    }

    @Test func secretsNeedAuthentication() async throws {
        let store = InMemorySecureStore()
        await store.save(Sensitive(Data(example.utf8)), for: WalletModel.phraseKey)
        let wallet = makeWallet(store, authenticationError: .failed)
        await wallet.load()
        #expect(await wallet.revealPhrase() == nil)
        #expect(await !wallet.remove())
        #expect(wallet.errorMessage != nil)
        #expect(await store.secret(for: WalletModel.phraseKey) != nil)
    }

    @Test func neverReplacesAnUnreadableWallet() async throws {
        let wallet = makeWallet(LockedStore())
        await wallet.load()
        guard case .failed = wallet.state else { Issue.record("Expected a failure"); return }
        #expect(await !wallet.save(RecoveryPhrase(), on: .testnet4))
    }

    @Test func worksWithoutKeychainUntilQuit() async throws {
        let wallet = makeWallet(UnsignedStore())
        await wallet.load()
        #expect(await wallet.save(try RecoveryPhrase(Sensitive(example)), on: .signet))
        #expect(wallet.isTemporary && wallet.address(on: .signet) != nil)
        #expect(await wallet.revealPhrase()?.text.reveal() == example)
        #expect(await wallet.remove())
        #expect(!wallet.isTemporary)
    }
}

@MainActor
@Suite struct PaymentModelTests {
    private let fees = FeeEstimates(nextBlock: 10, halfHour: 2, hour: 1)

    private func makeSession(_ chain: FakeChain) async throws -> WalletSession {
        let app = try makeApp(makeReader: { _, _ in chain })
        await app.wallet.load()
        #expect(await app.wallet.save(try RecoveryPhrase(Sensitive(example)), on: .testnet4))
        let session = WalletSession(
            network: .testnet4, reader: chain, wallet: app.wallet, dependencies: app.dependencies
        )
        await session.refreshCoins()
        return session
    }

    private func form(_ session: WalletSession, amount: String) -> SendModel {
        let form = SendModel(network: .testnet4, locale: english)
        form.coins = session.spendableCoins
        form.recipient = recipient
        form.amountText = amount
        return form
    }

    @Test func sendsWhatWasReviewed() async throws {
        let chain = FakeChain()
        let session = try await makeSession(chain)
        let payment = try #require(form(session, amount: "0.0005").payment(fees: fees))
        let model = session.startPayment(payment)
        #expect(model.rows(unit: .satoshis, locale: english).map(\.value)
            == ["50,000 sats", recipient, "Testnet4", "282 sats", "50,282 sats"])
        #expect(await chain.sent.isEmpty)
        await model.send()
        await model.send() // A second tap does nothing.
        let sent = await chain.sent
        #expect(sent.count == 1 && model.state == .sent(sent[0].id))

        // Even if the server has not noticed yet, the coins are not used twice.
        #expect(session.spendableCoins?.isEmpty == true)
        #expect(form(session, amount: "0.0005").payment(fees: fees) == nil)
    }

    @Test func repeatsTheSamePaymentWhenUnsure() async throws {
        let chain = FakeChain(failures: [.timedOut, .rejected])
        let session = try await makeSession(chain)
        let model = session.startPayment(try #require(form(session, amount: "0.0005").payment(fees: fees)))
        for _ in 0..<2 {
            await model.send()
            guard case .failed(_, canRepeat: true) = model.state else { Issue.record("\(model.state)"); return }
            #expect(session.spendableCoins?.isEmpty == true)
        }
        await model.send()
        #expect(Set(await chain.sent.map(\.id)).count == 1)
        #expect(model.state == .sent(await chain.sent[0].id))
    }

    @Test func rejectionFreesTheCoins() async throws {
        let session = try await makeSession(FakeChain(failures: [.rejected]))
        let model = session.startPayment(try #require(form(session, amount: "0.0005").payment(fees: fees)))
        await model.send()
        guard case .failed(_, canRepeat: false) = model.state else { Issue.record("\(model.state)"); return }
        #expect(session.spendableCoins?.count == 1)
    }

    @Test func formUsesRealCoins() async throws {
        let session = try await makeSession(FakeChain())
        // Only the confirmed coin counts.
        #expect(form(session, amount: "0.002").payment(fees: fees) == nil)
        #expect(form(session, amount: "0.002").amountError(available: Satoshis(100_000), fees: fees) != nil)
        let form = form(session, amount: "")
        form.useMaximum(available: Satoshis(100_000), fees: fees)
        #expect(form.amountText == "0.0009978")
        #expect(form.estimatedFee(fees) == Satoshis(220))
        let payment = try #require(form.payment(fees: fees))
        #expect(payment.change == nil && payment.amount == Satoshis(99_780))
        #expect(form.payment(fees: nil) == nil)
    }
}
