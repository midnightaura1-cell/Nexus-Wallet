/// The Bitcoin networks NexusWallet can read from.
public enum BitcoinNetwork: String, CaseIterable, Codable, Sendable, Identifiable {
    case testnet4
    case signet
    case mainnet

    /// New installs start on a network whose coins have no value.
    public static let `default`: BitcoinNetwork = .testnet4

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .testnet4: "Testnet4"
        case .signet: "Signet"
        case .mainnet: "Mainnet"
        }
    }

    /// `true` when coins on this network are worth real money.
    public var hasRealValue: Bool { self == .mainnet }

    /// Human-readable prefix of SegWit addresses. All test networks share `tb`.
    public var segwitPrefix: String { hasRealValue ? "bc" : "tb" }

    /// Base58Check version byte for P2PKH addresses.
    public var p2pkhVersion: UInt8 { hasRealValue ? 0x00 : 0x6f }

    /// Base58Check version byte for P2SH addresses.
    public var p2shVersion: UInt8 { hasRealValue ? 0x05 : 0xc4 }
}
