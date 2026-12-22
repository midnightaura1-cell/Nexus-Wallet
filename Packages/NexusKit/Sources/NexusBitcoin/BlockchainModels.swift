import Foundation
import NexusCore

/// Balance of one address.
public struct AddressBalance: Hashable, Sendable {
    public let confirmed: Satoshis
    /// Net effect of unconfirmed transactions. Negative when funds are leaving.
    public let pending: Satoshis
    public let transactionCount: Int

    public init(confirmed: Satoshis, pending: Satoshis, transactionCount: Int) {
        self.confirmed = confirmed
        self.pending = pending
        self.transactionCount = transactionCount
    }
}

/// A transaction as seen from one address.
public struct AddressTransaction: Hashable, Identifiable, Sendable {
    public enum Status: Hashable, Sendable {
        case pending
        case confirmed(height: Int, date: Date)
    }

    public let id: String
    /// What the address gained (positive) or spent (negative), fee included.
    public let netAmount: Satoshis
    public let fee: Satoshis
    public let status: Status

    public init(id: String, netAmount: Satoshis, fee: Satoshis, status: Status) {
        self.id = id
        self.netAmount = netAmount
        self.fee = fee
        self.status = status
    }
}

/// Suggested fee rates in satoshis per virtual byte.
public struct FeeEstimates: Hashable, Sendable {
    public let nextBlock: Double
    public let halfHour: Double
    public let hour: Double

    public init(nextBlock: Double, halfHour: Double, hour: Double) {
        self.nextBlock = nextBlock
        self.halfHour = halfHour
        self.hour = hour
    }
}
