import NexusCore
import Testing

@Suite struct SatoshisTests {
    @Test(arguments: [
        (0, "0.00000000"),
        (1, "0.00000001"),
        (-12_345, "-0.00012345"),
        (100_000_000, "1.00000000"),
        (2_100_000_000_000_000, "21000000.00000000"),
        (Int64.min, "-92233720368.54775808"),
    ] as [(Int64, String)])
    func formatsExactly(value: Int64, expected: String) {
        #expect(Satoshis(value).bitcoinText == expected)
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
