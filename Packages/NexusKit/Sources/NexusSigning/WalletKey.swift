import NexusBitcoin
import NexusCore
import NexusSecurity

public enum SigningError: Error, Equatable, Sendable {
    /// Keys for real money are not supported in this version.
    case mainnetDisabled
    /// The coins to spend do not belong to this key.
    case foreignCoins
    /// Making the key or the signature failed.
    case failed

    /// A fixed name that is safe to log.
    public var logCode: StaticString {
        switch self {
        case .mainnetDisabled: "signing.mainnet-disabled"
        case .foreignCoins: "signing.foreign-coins"
        case .failed: "signing.failed"
        }
    }
}

/// The key of a wallet's one address: `m/84'/1'/0'/0/0` of its recovery phrase (BIP-84).
///
/// `1'` is the path of all test networks. Restoring the phrase in another wallet
/// app, set to a test network, gives the same address.
public struct WalletKey: Sendable {
    private let secret: Sensitive<[UInt8]>
    let publicKey: [UInt8]

    public init(_ phrase: RecoveryPhrase) throws(SigningError) {
        try self.init(seed: phrase.seed(), path: [84 | Self.hardened, 1 | Self.hardened, Self.hardened, 0, 0])
    }

    static let hardened: UInt32 = 1 << 31

    /// Derives a private key as described in BIP-32.
    init(seed: [UInt8], path: [UInt32]) throws(SigningError) {
        do {
            var node = Hashing.hmacSHA512(key: Array("Bitcoin seed".utf8), seed)
            guard Secp256k1.isValidSecret(Array(node.prefix(32))) else { throw SigningError.failed }
            for index in path {
                let (key, chainCode) = (Array(node.prefix(32)), Array(node.suffix(32)))
                let parent = index >= Self.hardened ? [0] + key : try Secp256k1.publicKey(of: key)
                let bytes = [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: index >> UInt32($0)) }
                let child = Hashing.hmacSHA512(key: chainCode, parent + bytes)
                node = try Secp256k1.add(Array(child.prefix(32)), to: key) + child.suffix(32)
            }
            try self.init(secret: Array(node.prefix(32)))
        } catch {
            throw .failed
        }
    }

    init(secret: [UInt8]) throws {
        publicKey = try Secp256k1.publicKey(of: secret)
        self.secret = Sensitive(secret)
    }

    /// What an address is made of. Public.
    public var publicKeyHash: [UInt8] { Hashing.ripemd160(SHA256Digest.hash(publicKey)) }

    /// - Returns: Signature in DER form, followed by the "everything is signed" flag.
    func sign(_ hash: [UInt8]) throws -> [UInt8] {
        try Secp256k1.sign(hash, with: secret.reveal()) + [1]
    }
}

extension BitcoinAddress {
    /// The native SegWit address of a wallet key.
    public init(publicKeyHash: [UInt8], network: BitcoinNetwork) throws(SigningError) {
        guard network != .mainnet else { throw .mainnetDisabled }
        guard publicKeyHash.count == 20,
              let address = try? BitcoinAddress(witnessProgram: publicKeyHash, network: network) else {
            throw .failed
        }
        self = address
    }
}
