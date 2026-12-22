import NexusBitcoin
import NexusCore

extension WalletKey {
    /// Signs a payment. The result can be broadcast, and cannot be changed any more.
    public func sign(_ payment: Payment) throws(SigningError) -> SignedTransaction {
        let network = payment.recipient.network
        guard network != .mainnet else { throw .mainnetDisabled }
        let own = try BitcoinAddress(publicKeyHash: publicKeyHash, network: network)
        guard !payment.coins.isEmpty, payment.coins.allSatisfy({ $0.address == own.text }) else {
            throw .foreignCoins
        }
        // Nothing may get lost between what was shown and what is signed.
        let parts = [payment.amount, payment.fee] + (payment.change.map { [$0] } ?? [])
        guard let spent = try? payment.coins.total(),
              parts.allSatisfy({ $0 >= .zero }),
              parts.reduce(Optional(Satoshis.zero), { $0?.adding($1) }) == spent else { throw .failed }
        do {
            return try transaction(for: payment, own: own)
        } catch {
            throw .failed
        }
    }

    private func transaction(for payment: Payment, own: BitcoinAddress) throws -> SignedTransaction {
        var outputs = [(payment.amount, payment.recipient.outputScript)]
        if let change = payment.change { outputs.append((change, own.outputScript)) }
        let serializedOutputs = outputs.flatMap { value, script in
            littleEndian(UInt64(value.value)) + compactSize(script.count) + script
        }
        let outpoints = try payment.coins.map { try outpoint(of: $0) }
        let version = littleEndian(UInt32(2)), lockTime = littleEndian(UInt32(0))
        // Allows replacing the payment with one that pays a higher fee (BIP-125).
        let sequence = littleEndian(UInt32(0xffff_fffd))

        // BIP-143: every signature covers all inputs, all outputs and the amount it spends.
        let scriptCode: [UInt8] = [0x19, 0x76, 0xa9, 0x14] + publicKeyHash + [0x88, 0xac]
        let outpointsHash = SHA256Digest.doubleHash(Array(outpoints.joined()))
        let sequencesHash = SHA256Digest.doubleHash(Array(repeatElement(sequence, count: outpoints.count).joined()))
        let outputsHash = SHA256Digest.doubleHash(serializedOutputs)
        let witnesses = try zip(payment.coins, outpoints).map { coin, outpoint -> [UInt8] in
            var preimage = version + outpointsHash + sequencesHash + outpoint + scriptCode
            preimage += littleEndian(UInt64(coin.value.value)) + sequence + outputsHash
            preimage += lockTime + littleEndian(UInt32(1))
            let signature = try sign(SHA256Digest.doubleHash(preimage))
            return [2, UInt8(signature.count)] + signature + [UInt8(publicKey.count)] + publicKey
        }

        var body = compactSize(outpoints.count)
        for outpoint in outpoints { body += outpoint + [0] + sequence }
        body += compactSize(outputs.count) + serializedOutputs
        // The ID leaves out the signatures.
        let id = SHA256Digest.doubleHash(version + body + lockTime).reversed()
        let bytes: [UInt8] = version + [0, 1] + body + witnesses.joined() + lockTime
        guard let transaction = SignedTransaction(hex: bytes.hexText), let id = TransactionID(Array(id).hexText),
              transaction.id == id else { throw SigningError.failed }
        return transaction
    }

    private func outpoint(of coin: UnspentOutput) throws -> [UInt8] {
        guard let index = UInt32(exactly: coin.index), let id = [UInt8](hex: coin.transactionID.text) else {
            throw SigningError.failed
        }
        return id.reversed() + littleEndian(index)
    }

    private func littleEndian<Value: FixedWidthInteger>(_ value: Value) -> [UInt8] {
        withUnsafeBytes(of: value.littleEndian) { Array($0) }
    }

    private func compactSize(_ count: Int) -> [UInt8] {
        count < 253 ? [UInt8(count)] : [253] + littleEndian(UInt16(count))
    }
}
