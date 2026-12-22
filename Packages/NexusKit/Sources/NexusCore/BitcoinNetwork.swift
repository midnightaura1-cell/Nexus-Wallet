/// The Bitcoin networks NexusWallet can read from.
public enum BitcoinNetwork: String, CaseIterable, Codable, Sendable, Identifiable {
    case testnet4
    case signet
    case mainnet
    /// A private chain for automated tests. Not offered in the apps.
    case regtest

    /// The networks a person can choose.
    public static let selectable: [BitcoinNetwork] = [.testnet4, .signet, .mainnet]

    /// New installs start on a network whose coins have no value.
    public static let `default`: BitcoinNetwork = .testnet4

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .testnet4: "Testnet4"
        case .signet: "Signet"
        case .mainnet: "Mainnet"
        case .regtest: "Regtest"
        }
    }

    /// `true` when coins on this network are worth real money.
    public var hasRealValue: Bool { self == .mainnet }

    /// Human-readable prefix of SegWit addresses. Public test networks share `tb`.
    public var segwitPrefix: String {
        switch self {
        case .mainnet: "bc"
        case .testnet4, .signet: "tb"
        case .regtest: "bcrt"
        }
    }

    /// Hash of the first block, which identifies a network beyond doubt.
    public var genesisHash: String {
        switch self {
        case .mainnet: "000000000019d6689c085ae165831e934ff763ae46a2a6c172b3f1b60a8ce26f"
        case .testnet4: "00000000da84f2bafbbc53dee25a72ae507ff4914b867c565be350b0da8bf043"
        case .signet: "00000008819873e925422c1ff0f99f7cc9bbb232af63a077a480a3633bee1ef6"
        case .regtest: "0f9188f13cb7b2c71f2a335e3a4fc328bf5beb436012afca590b1a11466e2206"
        }
    }

    /// Base58Check version byte for P2PKH addresses.
    public var p2pkhVersion: UInt8 { hasRealValue ? 0x00 : 0x6f }

    /// Base58Check version byte for P2SH addresses.
    public var p2shVersion: UInt8 { hasRealValue ? 0x05 : 0xc4 }
}
