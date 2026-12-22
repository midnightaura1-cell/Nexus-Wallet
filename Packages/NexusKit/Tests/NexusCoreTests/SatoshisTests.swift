import Foundation
import NexusCore
import Testing

@Suite struct SatoshisTests {
    @Test(arguments: [
        (0, "0.00 BTC", "0 sats"),
        (1, "0.00000001 BTC", "1 sats"),
        (-12_345, "-0.00012345 BTC", "-12,345 sats"),
        (2_100_000_000_000_000, "21,000,000.00 BTC", "2,100,000,000,000,000 sats"),
        (Int64.max, "92,233,720,368.54775807 BTC", "9,223,372,036,854,775,807 sats"),
    ] as [(Int64, String, String)])
    func formatsExactly(value: Int64, bitcoin: String, satoshis: String) {
        let locale = Locale(identifier: "en_US")
        #expect(BitcoinUnit.bitcoin.text(for: Satoshis(value), locale: locale) == bitcoin)
        #expect(BitcoinUnit.satoshis.text(for: Satoshis(value), locale: locale) == satoshis)
    }

    @Test func convertsFromBitcoinOnlyWhenExact() throws {
        #expect(Satoshis(bitcoin: try #require(Decimal(string: "0.00000001"))) == Satoshis(1))
        #expect(Satoshis(bitcoin: try #require(Decimal(string: "-1.5"))) == Satoshis(-150_000_000))
        #expect(Satoshis(bitcoin: try #require(Decimal(string: "0.000000001"))) == nil)
        #expect(Satoshis(bitcoin: Decimal(Int64.max)) == nil)
        #expect(Satoshis(bitcoin: Satoshis(.max).bitcoin) == Satoshis(.max))
    }

    @Test func onlyBitcoinIsConnected() {
        #expect(Asset.allCases.filter(\.isConnected) == [.bitcoin])
    }

    @Test func arithmeticDetectsOverflow() {
        #expect(Satoshis(2).adding(Satoshis(3)) == Satoshis(5))
        #expect(Satoshis(2).subtracting(Satoshis(3)) == Satoshis(-1))
        #expect(Satoshis(.max).adding(Satoshis(1)) == nil)
        #expect(Satoshis(.min).subtracting(Satoshis(1)) == nil)
    }

    @Test func newInstallsDoNotStartOnMainnet() {
        #expect(!BitcoinNetwork.default.hasRealValue)
    }
}
