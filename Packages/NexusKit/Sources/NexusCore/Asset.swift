/// The assets NexusWallet presents. The facts here are public protocol constants.
public enum Asset: String, CaseIterable, Identifiable, Sendable {
    case bitcoin, ethereum, solana, cosmos

    public var id: Self { self }

    public var name: String {
        switch self {
        case .bitcoin: "Bitcoin"
        case .ethereum: "Ethereum"
        case .solana: "Solana"
        case .cosmos: "Cosmos Hub"
        }
    }

    public var symbol: String {
        switch self {
        case .bitcoin: "BTC"
        case .ethereum: "ETH"
        case .solana: "SOL"
        case .cosmos: "ATOM"
        }
    }

    /// Decimal places of the smallest unit.
    public var decimals: Int {
        switch self {
        case .bitcoin: 8
        case .ethereum: 18
        case .solana: 9
        case .cosmos: 6
        }
    }

    public var smallestUnit: String {
        switch self {
        case .bitcoin: "satoshi"
        case .ethereum: "wei"
        case .solana: "lamport"
        case .cosmos: "uatom"
        }
    }

    public var networkSummary: String {
        switch self {
        case .bitcoin: "Bitcoin"
        case .ethereum: "Ethereum Mainnet · chain ID 1"
        case .solana: "Solana Mainnet Beta"
        case .cosmos: "Cosmos ecosystem · cosmoshub-4"
        }
    }

    public var addressFormat: String {
        switch self {
        case .bitcoin: "Starts with bc1, 1 or 3"
        case .ethereum: "Starts with 0x, 40 hexadecimal digits"
        case .solana: "Base58, 32 to 44 characters"
        case .cosmos: "Starts with cosmos1"
        }
    }

    /// Whether the app has a blockchain reader for this asset. Until it does,
    /// screens must say "not connected" and never show a balance, not even zero.
    public var isConnected: Bool { self == .bitcoin }
}
