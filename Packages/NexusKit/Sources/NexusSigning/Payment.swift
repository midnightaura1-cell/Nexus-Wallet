import Foundation
import NexusBitcoin
import NexusCore

public enum PaymentError: Error, Equatable, Sendable {
    /// Not enough confirmed coins for the amount and the fee.
    case insufficientFunds
    /// Too little to be worth sending; the network would refuse it.
    case amountTooSmall
    /// The fee rate is missing or absurd.
    case unusableFeeRate
}

/// A payment worked out to the last satoshi: which coins it spends, what comes
/// back and what the network gets. Contains nothing secret.
public struct Payment: Hashable, Sendable {
    public let recipient: BitcoinAddress
    public let amount: Satoshis
    public let coins: [UnspentOutput]
    /// Goes back to the wallet's own address. `nil` if it would be too small.
    public let change: Satoshis?
    public let fee: Satoshis
    /// Upper limit; signatures can be a byte shorter.
    public let virtualSize: Int

    /// Bitcoin nodes refuse to relay outputs smaller than this.
    public static let dustLimit = Satoshis(546)
    /// Protects against paying a fortune because of a wrong estimate.
    static let maximumFeeRate = 1000.0
    /// Keeps the transaction well below the limit for relaying.
    static let maximumCoins = 500

    /// Chooses coins, largest first, so the transaction stays small.
    /// - Parameters:
    ///   - available: Unspent outputs of the wallet's address. Unconfirmed ones are left alone.
    ///   - feeRate: Satoshis per virtual byte.
    public init(
        to recipient: BitcoinAddress, amount: Satoshis, from available: [UnspentOutput], feeRate: Double
    ) throws(PaymentError) {
        guard feeRate > 0, feeRate <= Self.maximumFeeRate else { throw .unusableFeeRate }
        guard amount >= Self.dustLimit else { throw .amountTooSmall }
        let script = recipient.outputScript.count
        var chosen: [UnspentOutput] = []
        var sum = Satoshis.zero
        for coin in Self.spendable(available) {
            chosen.append(coin)
            guard let next = sum.adding(coin.value) else { throw .insufficientFunds }
            sum = next

            let size = Self.virtualSize(inputs: chosen.count, scripts: [script])
            guard let rest = sum.subtracting(amount), rest >= Self.fee(size, feeRate) else { continue }
            let sizeWithChange = Self.virtualSize(inputs: chosen.count, scripts: [script, Self.changeScript])
            let feeWithChange = Self.fee(sizeWithChange, feeRate)
            if let change = rest.subtracting(feeWithChange), change >= Self.dustLimit {
                self.init(recipient, amount, chosen, change: change, fee: feeWithChange, size: sizeWithChange)
            } else {
                self.init(recipient, amount, chosen, change: nil, fee: rest, size: size)
            }
            return
        }
        throw .insufficientFunds
    }

    private init(
        _ recipient: BitcoinAddress, _ amount: Satoshis, _ coins: [UnspentOutput], change: Satoshis?,
        fee: Satoshis, size: Int
    ) {
        self.recipient = recipient
        self.amount = amount
        self.coins = coins
        self.change = change
        self.fee = fee
        virtualSize = size
    }

    /// The most that can be sent at once, after the fee. `nil` if nothing would be left.
    /// - Parameter recipient: Unknown recipients are taken to have the largest kind of address.
    public static func maximum(
        from available: [UnspentOutput], feeRate: Double, to recipient: BitcoinAddress? = nil
    ) -> Satoshis? {
        guard feeRate > 0, feeRate <= maximumFeeRate else { return nil }
        let coins = spendable(available)
        let size = virtualSize(inputs: coins.count, scripts: [recipient?.outputScript.count ?? 34])
        guard !coins.isEmpty, let sum = try? Array(coins).total(),
              let rest = sum.subtracting(fee(size, feeRate)), rest >= dustLimit else { return nil }
        return rest
    }

    private static func spendable(_ coins: [UnspentOutput]) -> ArraySlice<UnspentOutput> {
        coins.filter { $0.block != nil }.sorted { ($0.value, $1.id) > ($1.value, $0.id) }.prefix(maximumCoins)
    }

    private static let changeScript = 22

    private static func fee(_ size: Int, _ rate: Double) -> Satoshis {
        Satoshis(Int64((Double(size) * rate).rounded(.up)))
    }

    /// Size of a transaction that spends native SegWit outputs.
    static func virtualSize(inputs: Int, scripts: [Int]) -> Int {
        // Version, lock time and counters, then one signature and public key per input.
        let base = 8 + compactSize(inputs) + compactSize(scripts.count) + inputs * 41
            + scripts.reduce(0) { $0 + 8 + compactSize($1) + $1 }
        let witness = 2 + inputs * (1 + 1 + 72 + 1 + 33)
        return (base * 4 + witness + 3) / 4
    }

    private static func compactSize(_ count: Int) -> Int { count < 253 ? 1 : 3 }
}
