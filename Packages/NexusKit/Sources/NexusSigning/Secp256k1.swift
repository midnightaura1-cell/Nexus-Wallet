import Csecp256k1

/// The few operations needed from Bitcoin Core's elliptic curve library.
enum Secp256k1 {
    struct Failure: Error {}

    /// Compressed public key, 33 bytes.
    static func publicKey(of secret: [UInt8]) throws -> [UInt8] {
        try withContext { context in
            guard secret.count == 32 else { throw Failure() }
            var key = secp256k1_pubkey()
            guard secp256k1_ec_pubkey_create(context, &key, secret) == 1 else { throw Failure() }
            var output = [UInt8](repeating: 0, count: 33)
            var length = output.count
            let compressed = UInt32(SECP256K1_FLAGS_TYPE_COMPRESSION | SECP256K1_FLAGS_BIT_COMPRESSION)
            guard secp256k1_ec_pubkey_serialize(context, &output, &length, &key, compressed) == 1, length == 33 else {
                throw Failure()
            }
            return output
        }
    }

    /// Adds two secrets modulo the order of the curve, for deriving keys.
    static func add(_ tweak: [UInt8], to secret: [UInt8]) throws -> [UInt8] {
        try withContext { context in
            guard secret.count == 32, tweak.count == 32 else { throw Failure() }
            var result = secret
            guard secp256k1_ec_seckey_tweak_add(context, &result, tweak) == 1 else { throw Failure() }
            return result
        }
    }

    static func isValidSecret(_ secret: [UInt8]) -> Bool {
        (try? withContext { secret.count == 32 && secp256k1_ec_seckey_verify($0, secret) == 1 }) ?? false
    }

    /// Signs a 32-byte hash and checks the result. Deterministic (RFC 6979), so
    /// it does not depend on random numbers. Returns DER with a low S value.
    static func sign(_ hash: [UInt8], with secret: [UInt8]) throws -> [UInt8] {
        try withContext { context in
            guard hash.count == 32, secret.count == 32 else { throw Failure() }
            var signature = secp256k1_ecdsa_signature()
            var key = secp256k1_pubkey()
            guard secp256k1_ecdsa_sign(context, &signature, hash, secret, nil, nil) == 1,
                  secp256k1_ec_pubkey_create(context, &key, secret) == 1,
                  secp256k1_ecdsa_verify(context, &signature, hash, &key) == 1 else { throw Failure() }
            var output = [UInt8](repeating: 0, count: 72)
            var length = output.count
            guard secp256k1_ecdsa_signature_serialize_der(context, &output, &length, &signature) == 1 else {
                throw Failure()
            }
            return Array(output.prefix(length))
        }
    }

    private static func withContext<Result>(_ body: (OpaquePointer) throws -> Result) throws -> Result {
        guard let context = secp256k1_context_create(UInt32(SECP256K1_FLAGS_TYPE_CONTEXT)) else { throw Failure() }
        defer { secp256k1_context_destroy(context) }
        // Protects the secret against measurements of time and power.
        var generator = SystemRandomNumberGenerator()
        let seed = (0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        guard secp256k1_context_randomize(context, seed) == 1 else { throw Failure() }
        return try body(context)
    }
}
