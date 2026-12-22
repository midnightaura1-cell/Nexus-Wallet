import Foundation
import NexusCore

/// A Bitcoin address whose checksum, format and network have been validated.
public struct BitcoinAddress: Hashable, Sendable {
    public enum ValidationError: Error, Equatable, Sendable {
        /// Not a Bitcoin address, or it contains a typo.
        case malformed
        /// A valid address, but for another network.
        case wrongNetwork
    }

    public let text: String
    public let network: BitcoinNetwork

    public init(_ input: String, network: BitcoinNetwork) throws(ValidationError) {
        let input = input.trimmingCharacters(in: .whitespacesAndNewlines)

        if let segwit = SegwitAddress(input) {
            let knownPrefixes = Set(BitcoinNetwork.allCases.map(\.segwitPrefix))
            guard knownPrefixes.contains(segwit.prefix) else { throw .malformed }
            guard segwit.prefix == network.segwitPrefix else { throw .wrongNetwork }
            text = input.lowercased()
        } else if input.count <= 40, let payload = Base58Check.decode(input), payload.count == 21 {
            let knownVersions = Set(BitcoinNetwork.allCases.flatMap { [$0.p2pkhVersion, $0.p2shVersion] })
            guard knownVersions.contains(payload[0]) else { throw .malformed }
            guard [network.p2pkhVersion, network.p2shVersion].contains(payload[0]) else { throw .wrongNetwork }
            text = input
        } else {
            throw .malformed
        }
        self.network = network
    }
}
