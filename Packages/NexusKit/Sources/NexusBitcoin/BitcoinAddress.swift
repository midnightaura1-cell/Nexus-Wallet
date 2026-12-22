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
    /// The condition for spending coins sent to this address, as it stands in a transaction.
    package let outputScript: [UInt8]

    public init(_ input: String, network: BitcoinNetwork) throws(ValidationError) {
        let input = input.trimmingCharacters(in: .whitespacesAndNewlines)

        if let segwit = SegwitAddress(input) {
            let knownPrefixes = Set(BitcoinNetwork.allCases.map(\.segwitPrefix))
            guard knownPrefixes.contains(segwit.prefix) else { throw .malformed }
            guard segwit.prefix == network.segwitPrefix else { throw .wrongNetwork }
            text = input.lowercased()
            let opcode: UInt8 = segwit.version == 0 ? 0 : 0x50 + segwit.version
            outputScript = [opcode, UInt8(segwit.program.count)] + segwit.program
        } else if input.count <= 40, let payload = Base58Check.decode(input), payload.count == 21 {
            let knownVersions = Set(BitcoinNetwork.allCases.flatMap { [$0.p2pkhVersion, $0.p2shVersion] })
            guard knownVersions.contains(payload[0]) else { throw .malformed }
            guard [network.p2pkhVersion, network.p2shVersion].contains(payload[0]) else { throw .wrongNetwork }
            text = input
            let hash = payload.dropFirst()
            outputScript = payload[0] == network.p2pkhVersion
                ? [0x76, 0xa9, 0x14] + hash + [0x88, 0xac] : [0xa9, 0x14] + hash + [0x87]
        } else {
            throw .malformed
        }
        self.network = network
    }

    /// Makes a native SegWit address of version 0.
    package init(witnessProgram: [UInt8], network: BitcoinNetwork) throws(ValidationError) {
        try self.init(SegwitAddress.encode(prefix: network.segwitPrefix, program: witnessProgram), network: network)
    }
}
