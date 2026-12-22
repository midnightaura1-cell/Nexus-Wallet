import Foundation
import NexusBitcoin
import NexusCore

public enum PerformanceRange: String, CaseIterable, Identifiable, Sendable {
    case week = "1W", month = "1M", year = "1Y", all = "All"

    public var id: Self { self }

    public var name: String {
        switch self {
        case .week: "Past week"
        case .month: "Past month"
        case .year: "Past year"
        case .all: "All time"
        }
    }

    var duration: TimeInterval? {
        let day: TimeInterval = 86_400
        return switch self {
        case .week: 7 * day
        case .month: 30 * day
        case .year: 365 * day
        case .all: nil
        }
    }
}

/// Portfolio value over time, worked out from real transactions and, on
/// Mainnet, real historical prices. Never estimated or filled in.
public struct Performance: Equatable, Sendable {
    public struct Point: Equatable, Identifiable, Sendable {
        public let date: Date
        /// For drawing only; exact amounts use `Satoshis` and `Decimal`.
        public let value: Double

        public var id: Date { date }
    }

    public let points: [Point]
    /// `true` if the chart starts later than asked because older history is not loaded.
    public let isTruncated: Bool

    /// Difference between the last and first point, including money moved in or out.
    public var change: Double {
        guard let first = points.first, let last = points.last else { return 0 }
        return last.value - first.value
    }

    /// - Parameter prices: Oldest first. Pass `nil` to measure in BTC.
    /// - Returns: `nil` if there is no confirmed transaction or no price to work from.
    public init?(
        of portfolio: Portfolio, range: PerformanceRange, prices: [PricePoint]?, now: Date,
        pointCount: Int = 60
    ) {
        let events = portfolio.holdings.flatMap(\.transactions).compactMap { transaction -> (Date, Int64)? in
            guard case .confirmed(_, let date) = transaction.status else { return nil }
            return (date, transaction.netAmount.value)
        }
        .sorted { $0.0 > $1.0 }
        guard let firstEvent = events.last?.0, firstEvent < now, prices?.isEmpty != true else { return nil }

        // Balances are only known back to the oldest loaded transaction of
        // every address whose history is longer than what was loaded.
        let knownSince = portfolio.holdings.filter { !$0.hasFullHistory }.map { holding in
            holding.transactions.compactMap { transaction -> Date? in
                if case .confirmed(_, let date) = transaction.status { date } else { nil }
            }.min() ?? now
        }.max()
        let wanted = range.duration.map { now.addingTimeInterval(-$0) } ?? firstEvent
        let start = max(wanted, knownSince ?? .distantPast)
        guard start < now else { return nil }

        // Walk back from today's balance, undoing newer transactions.
        var balance = portfolio.confirmed.value
        var nextEvent = events.startIndex
        var points: [Point] = []
        let step = now.timeIntervalSince(start) / Double(pointCount - 1)
        for index in (0..<pointCount).reversed() {
            let date = index == pointCount - 1 ? now : start.addingTimeInterval(step * Double(index))
            while nextEvent < events.endIndex, events[nextEvent].0 > date {
                let (previous, overflow) = balance.subtractingReportingOverflow(events[nextEvent].1)
                guard !overflow else { return nil }
                balance = previous
                nextEvent += 1
            }
            let bitcoin = Double(balance) / Double(Satoshis.perBitcoin)
            if let prices {
                guard let price = Self.price(at: date, in: prices) else { continue }
                points.append(Point(date: date, value: bitcoin * price))
            } else {
                points.append(Point(date: date, value: bitcoin))
            }
        }
        guard points.count > 1 else { return nil }
        self.points = points.reversed()
        isTruncated = start > wanted
    }

    /// The last price at or before `date`.
    private static func price(at date: Date, in prices: [PricePoint]) -> Double? {
        var low = 0
        var high = prices.count
        while low < high {
            let middle = (low + high) / 2
            if prices[middle].date <= date { low = middle + 1 } else { high = middle }
        }
        return low == 0 ? nil : NSDecimalNumber(decimal: prices[low - 1].price).doubleValue
    }
}
