import Foundation
import NexusBitcoin
import NexusCore

/// Which addresses own which outputs, and which transaction spent each one.
/// Bitcoin Core does not keep this by address, so it is built from its blocks.
///
/// Blocks and mempool are changed together in one database transaction, so a
/// reader never sees a payment twice or not at all while a block arrives.
struct ChainIndex {
    struct Tip: Equatable {
        let height: Int
        let hash: String
        let time: Date
    }

    static let pageSize = 25
    static let maximumOutputs = 1000

    private let database: Database
    private let network: BitcoinNetwork

    init(path: String, network: BitcoinNetwork) throws {
        database = try Database(path: path)
        self.network = network
        try database.script("""
        CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL) WITHOUT ROWID;
        CREATE TABLE IF NOT EXISTS blocks (height INTEGER PRIMARY KEY, hash TEXT NOT NULL, time INTEGER NOT NULL);
        -- height is NULL while a transaction is in the mempool.
        CREATE TABLE IF NOT EXISTS txs (
            key INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, height INTEGER, position INTEGER NOT NULL,
            vsize INTEGER NOT NULL, coinbase INTEGER NOT NULL
        );
        CREATE INDEX IF NOT EXISTS txs_height ON txs (height);
        CREATE TABLE IF NOT EXISTS outputs (
            tx INTEGER NOT NULL, n INTEGER NOT NULL, address TEXT, value INTEGER NOT NULL,
            spender INTEGER, spender_input INTEGER, PRIMARY KEY (tx, n)
        ) WITHOUT ROWID;
        CREATE INDEX IF NOT EXISTS outputs_address ON outputs (address) WHERE address IS NOT NULL;
        CREATE INDEX IF NOT EXISTS outputs_spender ON outputs (spender) WHERE spender IS NOT NULL;
        """)
        // A file of another network or format must never be mixed in.
        let identity = "1:\(network.genesisHash)"
        try database.run("INSERT OR IGNORE INTO meta VALUES ('identity', ?)", [.text(identity)])
        guard try database.query("SELECT value FROM meta WHERE key = 'identity'", [], { $0.text(0) }) == [identity]
        else { throw ProviderError.wrongNetwork }
    }

    // MARK: Writing

    func tip() throws -> Tip? {
        try database.query("SELECT height, hash, time FROM blocks ORDER BY height DESC LIMIT 1") { row in
            Tip(
                height: Int(row.int(0)), hash: row.text(1) ?? "",
                time: Date(timeIntervalSince1970: TimeInterval(row.int(2)))
            )
        }.first
    }

    func hash(at height: Int) throws -> String? {
        try database.query("SELECT hash FROM blocks WHERE height = ?", [Database.Value(height)]) { $0.text(0) }
            .first ?? nil
    }

    func mempoolIDs() throws -> Set<TransactionID> {
        Set(try database.query("SELECT id FROM txs WHERE height IS NULL") { try transactionID($0, 0) })
    }

    /// Moves to a new state of the chain.
    /// - Parameters:
    ///   - keeping: Blocks above this height are undone first, because another branch won.
    ///   - mempool: Everything unconfirmed, or `nil` while catching up.
    func apply(keeping height: Int, blocks: [CoreBlock], mempool: [TransactionID: CoreTransaction]?) throws {
        try database.transaction {
            let isUndoing = try tip().map { $0.height > height } ?? false
            // Unconfirmed transactions can conflict with a block, so they are added again afterwards.
            let clears = mempool == nil || isUndoing || !blocks.isEmpty
            let wanted = mempool ?? [:]
            for id in try mempoolIDs() where clears || wanted[id] == nil { try remove(id) }

            if isUndoing { try undoBlocks(above: height) }
            for block in blocks { try add(block) }

            let present = clears ? [] : try mempoolIDs()
            try add(unconfirmed: wanted.filter { !present.contains($0.key) })
        }
    }

    private func undoBlocks(above height: Int) throws {
        // Newest first, so every transaction goes before those it depends on.
        let ids = try database.query(
            "SELECT id FROM txs WHERE height > ? ORDER BY height DESC, position DESC", [Database.Value(height)]
        ) { try transactionID($0, 0) }
        for id in ids { try remove(id) }
        try database.run("DELETE FROM blocks WHERE height > ?", [Database.Value(height)])
    }

    private func add(_ block: CoreBlock) throws {
        guard try tip()?.hash == block.previousblockhash, block.height == (try tip()?.height ?? -1) + 1 else {
            throw ProviderError.invalidResponse
        }
        try database.run(
            "INSERT INTO blocks VALUES (?, ?, ?)",
            [Database.Value(block.height), .text(block.hash), Database.Value(block.time)]
        )
        // The first block's coins can never be spent, and Bitcoin Core does not know them either.
        guard block.height > 0 else { return }
        for (position, transaction) in block.tx.enumerated() {
            guard try add(transaction, height: block.height, position: position) else {
                throw ProviderError.invalidResponse
            }
        }
    }

    /// Adds transactions after the ones they depend on. One whose parent is
    /// missing arrived while reading; it is added next time.
    private func add(unconfirmed: [TransactionID: CoreTransaction]) throws {
        var waiting = Array(unconfirmed.values)
        while !waiting.isEmpty {
            let left = try waiting.filter { try !add($0, height: nil, position: 0) }
            guard left.count < waiting.count else { return }
            waiting = left
        }
    }

    /// - Returns: `false`, having changed nothing, if an output it spends is missing or already spent.
    private func add(_ transaction: CoreTransaction, height: Int?, position: Int) throws -> Bool {
        var spent: [(tx: Int64, n: Int, input: Int)] = []
        var isCoinbase = false
        for (index, input) in transaction.vin.enumerated() {
            guard let id = input.txid, let n = input.vout else {
                isCoinbase = true
                continue
            }
            let found = try database.query(
                """
                SELECT tx FROM outputs WHERE tx = (SELECT key FROM txs WHERE id = ?) AND n = ? AND spender IS NULL
                """, [.text(id.text), Database.Value(n)]
            ) { $0.int(0) }
            guard let key = found.first else { return false }
            spent.append((key, n, index))
        }
        try database.run(
            "INSERT INTO txs (id, height, position, vsize, coinbase) VALUES (?, ?, ?, ?, ?)",
            [
                .text(transaction.txid.text), Database.Value(height), Database.Value(position),
                Database.Value(transaction.vsize), .int(isCoinbase ? 1 : 0),
            ]
        )
        let key = database.lastInsertedID
        for output in transaction.vout {
            try database.run(
                "INSERT INTO outputs (tx, n, address, value) VALUES (?, ?, ?, ?)",
                [
                    .int(key), Database.Value(output.n), Database.Value(output.scriptPubKey.address),
                    .int(try output.satoshis().value),
                ]
            )
        }
        for item in spent {
            try database.run(
                "UPDATE outputs SET spender = ?, spender_input = ? WHERE tx = ? AND n = ?",
                [.int(key), Database.Value(item.input), .int(item.tx), Database.Value(item.n)]
            )
        }
        return true
    }

    /// Removes a transaction and makes what it spent unspent again.
    private func remove(_ id: TransactionID) throws {
        guard let key = try key(of: id) else { return }
        try database.run("UPDATE outputs SET spender = NULL, spender_input = NULL WHERE spender = ?", [.int(key)])
        try database.run("DELETE FROM outputs WHERE tx = ?", [.int(key)])
        try database.run("DELETE FROM txs WHERE key = ?", [.int(key)])
    }

    private func key(of id: TransactionID) throws -> Int64? {
        try database.query("SELECT key FROM txs WHERE id = ?", [.text(id.text)]) { $0.int(0) }.first
    }

    // MARK: Reading

    /// Every transaction that pays to an address or spends from it.
    private static let touching = """
    SELECT tx AS key FROM outputs WHERE address = ?1
    UNION SELECT spender FROM outputs WHERE address = ?1 AND spender IS NOT NULL
    """

    func balance(of address: BitcoinAddress) throws -> AddressBalance {
        let count = try database.query("SELECT COUNT(*) FROM (\(Self.touching))", [.text(address.text)]) { $0.int(0) }
        let states = try database.query(
            """
            SELECT SUM(o.value), t.height IS NOT NULL AS received, \
            CASE WHEN o.spender IS NULL THEN 0 WHEN s.height IS NULL THEN 1 ELSE 2 END AS spending \
            FROM outputs o JOIN txs t ON t.key = o.tx LEFT JOIN txs s ON s.key = o.spender \
            WHERE o.address = ? GROUP BY received, spending
            """, [.text(address.text)]
        ) { row in
            AddressBalance.OutputState(
                value: Satoshis(row.int(0)), isConfirmed: row.int(1) == 1,
                spending: [.unspent, .pending, .confirmed][Int(row.int(2))]
            )
        }
        let balance = try AddressBalance(outputs: states, transactionCount: Int(count.first ?? 0))
        try balance.validate()
        return balance
    }

    func unspentOutputs(of address: BitcoinAddress) throws -> [UnspentOutput] {
        let tipHeight = try tip()?.height ?? 0
        let outputs = try database.query(
            """
            SELECT t.id, o.n, o.value, t.height, b.time FROM outputs o JOIN txs t ON t.key = o.tx \
            LEFT JOIN blocks b ON b.height = t.height WHERE o.address = ? AND o.spender IS NULL \
            ORDER BY t.height IS NOT NULL, t.height DESC, t.position DESC, o.n LIMIT ?
            """, [.text(address.text), Database.Value(Self.maximumOutputs + 1)]
        ) { row in
            UnspentOutput(
                transactionID: try transactionID(row, 0), index: Int(row.int(1)), address: address.text,
                value: Satoshis(row.int(2)), block: block(row, height: 3, time: 4), tipHeight: tipHeight
            )
        }
        guard outputs.count <= Self.maximumOutputs else { throw ProviderError.tooManyOutputs }
        try outputs.validate(for: address)
        return outputs
    }

    func transactions(of address: BitcoinAddress, after cursor: TransactionID?) throws -> TransactionPage {
        // Unconfirmed ones sort as if they were in a block after all others.
        let order = "(IFNULL(t.height, 1000000000), t.position, t.key)"
        var values = [Database.Value.text(address.text), Database.Value(Self.pageSize + 1)]
        var condition = ""
        if let cursor {
            guard let key = try key(of: cursor) else { throw ProviderError.unknownCursor }
            condition = """
            WHERE \(order) < (SELECT IFNULL(height, 1000000000), position, key FROM txs WHERE key = ?3)
            """
            values.append(.int(key))
        }
        let ids = try database.query(
            """
            SELECT t.id FROM (\(Self.touching)) a JOIN txs t ON t.key = a.key \(condition) \
            ORDER BY IFNULL(t.height, 1000000000) DESC, t.position DESC, t.key DESC LIMIT ?2
            """, values
        ) { try transactionID($0, 0) }
        let transactions = try ids.prefix(Self.pageSize).map { id in
            guard let transaction = try transaction(id) else { throw ProviderError.invalidResponse }
            return transaction
        }
        return TransactionPage(
            transactions: transactions, next: ids.count > Self.pageSize ? transactions.last?.id : nil
        )
    }

    func transaction(_ id: TransactionID) throws -> BitcoinTransaction? {
        struct Header {
            let key: Int64, block: BlockReference?, vsize: Int, isCoinbase: Bool
        }
        guard let header = try database.query(
            """
            SELECT t.key, t.height, b.time, t.vsize, t.coinbase FROM txs t \
            LEFT JOIN blocks b ON b.height = t.height WHERE t.id = ?
            """, [.text(id.text)],
            { Header(key: $0.int(0), block: block($0, height: 1, time: 2), vsize: Int($0.int(3)), isCoinbase: $0.int(4) == 1) }
        ).first else { return nil }

        var inputs = try database.query(
            """
            SELECT t.id, o.n, o.address, o.value FROM outputs o JOIN txs t ON t.key = o.tx \
            WHERE o.spender = ? ORDER BY o.spender_input
            """, [.int(header.key)]
        ) { row in
            BitcoinTransaction.Input(
                transactionID: try transactionID(row, 0), index: Int(row.int(1)), address: row.text(2),
                value: Satoshis(row.int(3))
            )
        }
        let outputs = try database.query(
            """
            SELECT o.n, o.address, o.value, s.id FROM outputs o LEFT JOIN txs s ON s.key = o.spender \
            WHERE o.tx = ? ORDER BY o.n
            """, [.int(header.key)]
        ) { row in
            let spender = row.text(3).flatMap(TransactionID.init)
            return BitcoinTransaction.Output(
                index: Int(row.int(0)), address: row.text(1), value: Satoshis(row.int(2)),
                isSpent: spender != nil, spentBy: spender
            )
        }
        var fee = Satoshis.zero
        if header.isCoinbase {
            inputs = [.init(transactionID: nil, index: nil, address: nil, value: nil)]
        } else {
            let spent = inputs.reduce(Int64(0)) { $0 + ($1.value?.value ?? 0) }
            fee = Satoshis(spent - outputs.reduce(Int64(0)) { $0 + $1.value.value })
        }
        let transaction = BitcoinTransaction(
            id: id, block: header.block, tipHeight: try tip()?.height ?? 0, fee: fee, virtualSize: header.vsize,
            inputs: inputs, outputs: outputs
        )
        try transaction.validate()
        return transaction
    }

    private func transactionID(_ row: Database.Row, _ column: Int32) throws -> TransactionID {
        guard let id = row.text(column).flatMap(TransactionID.init) else { throw ProviderError.invalidResponse }
        return id
    }

    private func block(_ row: Database.Row, height: Int32, time: Int32) -> BlockReference? {
        row.optionalInt(height).map {
            BlockReference(height: Int($0), time: Date(timeIntervalSince1970: TimeInterval(row.int(time))))
        }
    }
}
