import NexusCore
import NexusStorage

actor FakeCache: HoldingCache {
    private(set) var saved: [BitcoinNetwork: [CachedHolding]] = [:]

    func holdings(on network: BitcoinNetwork) -> [CachedHolding] { saved[network] ?? [] }
    func replace(on network: BitcoinNetwork, with holdings: [CachedHolding]) { saved[network] = holdings }
    func removeAll() { saved = [:] }
}
