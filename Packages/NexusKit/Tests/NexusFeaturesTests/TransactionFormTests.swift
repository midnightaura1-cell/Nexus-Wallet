import Foundation
import NexusBitcoin
import NexusCore
import Testing
@testable import NexusFeatures

private let english = Locale(identifier: "en_US")
private let german = Locale(identifier: "de_DE")

@Suite struct AmountInputTests {
    @Test(arguments: [
        ("1", "1"), ("0.5", "0.5"), (".5", "0.5"), ("5.", "5"), (" 007.10 ", "7.1"), ("0.00000001", "0.00000001"),
        ("١٫٥", nil), ("١", "1"),
    ] as [(String, String?)])
    func parses(text: String, expected: String?) throws {
        let amount = try? AmountInput.parse(text, maxDecimals: 8, locale: english)
        #expect(amount == expected.flatMap { Decimal(string: $0) })
    }

    @Test(arguments: [
        ("", .empty), ("  ", .empty), (".", .invalid), ("-1", .invalid), ("1e5", .invalid), ("1,000", .invalid),
        ("1.2.3", .invalid), ("1 000", .invalid), ("½", .invalid), ("0", .notPositive), ("0.00", .notPositive),
        ("0.123456789", .tooManyDecimals(allowed: 8)), ("9999999999999999999", .invalid),
    ] as [(String, AmountInputError)])
    func rejects(text: String, error: AmountInputError) {
        #expect(throws: error) { try AmountInput.parse(text, maxDecimals: 8, locale: english) }
    }

    @Test func followsTheLocale() throws {
        #expect(try AmountInput.parse("1,5", maxDecimals: 8, locale: german) == Decimal(string: "1.5"))
        // Must not be read as 1.234 or as 1234.
        #expect(throws: AmountInputError.invalid) {
            try AmountInput.parse("1.234", maxDecimals: 8, locale: german)
        }
    }
}

@MainActor
@Suite struct SendModelTests {
    private let address = "tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx"
    private let fees = FeeEstimates(nextBlock: 10, halfHour: 2.5, hour: 1)
    private let available = Satoshis(100_000)

    private func model(_ recipient: String, _ amount: String) -> SendModel {
        let model = SendModel(network: .testnet4, locale: english)
        model.recipient = recipient
        model.amountText = amount
        return model
    }

    @Test func reviewsAValidPayment() throws {
        let review = try #require(
            model(address, "0.0005").review(available: available, fees: fees, unit: .satoshis)
        )
        #expect(review.rows.map(\.value) == [
            "50,000 sats", address, "Testnet4", "353 sats · About 30 minutes", "50,353 sats",
        ])
        #expect(review.unavailableReason.contains("can’t send"))
    }

    @Test func staysQuietUntilNeeded() {
        let model = model("", "")
        #expect(model.recipientError == nil)
        #expect(model.amountError(available: available, fees: fees) == nil)
        #expect(model.review(available: available, fees: fees, unit: .bitcoin) == nil)
        #expect(model.recipientError != nil)
        #expect(model.amountError(available: available, fees: fees) != nil)
    }

    @Test func rejectsWrongNetworkRecipient() {
        let model = model("bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4", "0.0005")
        #expect(model.recipientError?.contains("different") == true)
        #expect(model.review(available: available, fees: fees, unit: .bitcoin) == nil)
    }

    @Test(arguments: ["0.00000545", "0.001", "0.00099648", "abc"])
    func rejectsBadAmounts(amount: String) {
        let model = model(address, amount)
        #expect(model.amountError(available: available, fees: fees) != nil)
        #expect(model.review(available: available, fees: fees, unit: .bitcoin) == nil)
    }

    @Test func maximumLeavesRoomForTheFee() {
        let model = model(address, "")
        model.useMaximum(available: available, fees: fees)
        #expect(model.amountText == "0.00099647")
        #expect(model.review(available: available, fees: fees, unit: .bitcoin) != nil)
        model.feeSpeed = .fast
        #expect(model.amountError(available: available, fees: fees) != nil)
    }

    @Test func needsBalanceAndFees() {
        let model = model(address, "0.0005")
        #expect(model.review(available: nil, fees: fees, unit: .bitcoin) == nil)
        #expect(model.review(available: available, fees: nil, unit: .bitcoin) == nil)
        #expect(model.estimatedFee(FeeEstimates(nextBlock: 1, halfHour: .infinity, hour: 1)) == nil)
    }
}

@MainActor
@Suite struct TradeModelTests {
    private let context = TradeModel.Context(
        availableBitcoin: Satoshis(100_000_000), bitcoinPrice: 50_000, currency: .usd
    )

    private func model(_ kind: TradeKind, _ amount: String) -> TradeModel {
        let model = TradeModel(kind: kind, locale: english)
        model.amountText = amount
        return model
    }

    @Test func estimatesOnlyFromARealPrice() {
        #expect(model(.buy, "100").estimate(context) == "0.002 BTC")
        #expect(model(.sell, "0.5").estimate(context) == "$25,000.00")
        let noPrice = TradeModel.Context(availableBitcoin: nil, bitcoinPrice: nil, currency: .usd)
        #expect(model(.buy, "100").estimate(noPrice) == nil)
        let ether = model(.buy, "100")
        ether.asset = .ethereum
        #expect(ether.estimate(context) == nil)
    }

    @Test func reviewsNeverInventAQuote() throws {
        for kind in [TradeKind.swap, .buy, .sell] {
            let review = try #require(model(kind, "1").review(context))
            #expect(review.rows.contains(.init("Provider", "None connected")))
            #expect(review.unavailableReason.contains("No exchange provider"))
        }
        #expect(try #require(model(.swap, "1").review(context)).rows.contains(.init("Quote", "Not available")))
    }

    @Test func validates() {
        #expect(model(.sell, "1.1").review(context) == nil)
        #expect(model(.buy, "10.001").review(context) == nil)
        let same = model(.swap, "1")
        same.target = .bitcoin
        #expect(same.pairError != nil)
        #expect(same.review(context) == nil)
        let unconnected = model(.swap, "1")
        unconnected.reverse()
        #expect(unconnected.asset == .ethereum && unconnected.amountText.isEmpty)
        unconnected.amountText = "1"
        #expect(unconnected.amountError(context)?.contains("isn’t connected") == true)
    }
}
