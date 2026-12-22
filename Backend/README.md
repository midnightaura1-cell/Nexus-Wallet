# NexusWallet backend

A small server between the apps and the Bitcoin blockchain. It has no keys: it reads,
and passes on transactions that an app has already signed, on test networks only.

```
iPhone, Mac ──HTTPS──► reverse proxy ──► nexus-backend ──► Bitcoin Core (test networks)
                       (your TLS)              └─────────► Esplora server (mainnet)
```

The apps know only this server's address and an access token. The Bitcoin Core
password stays on the server.

## Providers

| Setting | Use for | How it works |
| --- | --- | --- |
| `core:` | Testnet4, Signet, Regtest | Reads your Bitcoin Core node and keeps an index of addresses in SQLite, because Bitcoin Core cannot look up addresses itself |
| `esplora:` | Mainnet (or any network) | Uses an Esplora API: your own [electrs](https://github.com/Blockstream/electrs) on top of Bitcoin Core, or a public service such as mempool.space |

Mainnet with `core:` is refused. Its history is far larger than this index is made
for; electrs is built for that size. With a public Esplora service, that service
sees the addresses, but only your server's IP address.

## Run

Needs Swift 6.2 or newer. On Linux also `apt-get install libsqlite3-dev`.

Build:

```bash
swift build -c release
```

Create an access token for each app. It is shown once; only its hash is stored:

```bash
.build/release/nexus-backend new-token my-iphone
```

Start with public data for mainnet and your own node for Testnet4:

```bash
NEXUS_MAINNET=esplora:https://mempool.space/api \
NEXUS_TESTNET4=core:http://127.0.0.1:48332 \
NEXUS_TESTNET4_RPC_AUTH_FILE="$HOME/.bitcoin/testnet4/.cookie" \
.build/release/nexus-backend
```

Then, in the app: Settings › Network › Connect Backend. The app requires HTTPS, so
put a reverse proxy with a certificate (Caddy, nginx) in front, and let it forward to
`127.0.0.1:8787`.

### Settings

| Variable | Default | Meaning |
| --- | --- | --- |
| `NEXUS_MAINNET`, `NEXUS_TESTNET4`, `NEXUS_SIGNET`, `NEXUS_REGTEST` | off | `esplora:<url>` or `core:<url>` |
| `NEXUS_<NETWORK>_RPC_AUTH_FILE` | | File with `user:password`, or Bitcoin Core's `.cookie` |
| `NEXUS_HOST`, `NEXUS_PORT` | `127.0.0.1`, `8787` | Where to listen |
| `NEXUS_DATA_DIR` | `data` | Address index |
| `NEXUS_TOKENS_FILE` | `<data>/tokens` | Hashes of access tokens. Remove a line to revoke one at once |
| `NEXUS_RATE_LIMIT` | `300` | Requests per minute for each token |

### Bitcoin Core

Tested with version 32.1. Pruning must be off for the first synchronisation. Give the
backend its own user (create the line with Bitcoin Core's `rpcauth.py`) limited to what it needs:

```
rpcauth=nexus:<salt>$<hash>
rpcwhitelist=nexus:getblockchaininfo,getblockhash,getblock,getrawmempool,getrawtransaction,getmempoolinfo,estimatesmartfee,sendrawtransaction
```

## API

All paths start with `/api/v1/bitcoin` and need `Authorization: Bearer <token>`. Add
`?network=mainnet`, `testnet4`, `signet` or `regtest`; it may be left out only if the
server offers a single network.

| `GET` | Returns |
| --- | --- |
| `/network` | Latest block, `synced`, `syncing` or `stale`, progress, mempool size |
| `/blocks/latest` | Height, hash and time |
| `/address/{address}/balance` | `confirmed`, `unconfirmed`, `total`, `transactionCount` |
| `/address/{address}/utxos` | Unspent outputs with confirmations |
| `/address/{address}/transactions` | One page; pass `next` as `after` for the following one |
| `/transaction/{txid}` | Inputs, outputs and which transaction spent them, fee, status |
| `/fees` | Satoshis per virtual byte for the next block, half an hour and an hour |

`POST /transactions` takes a signed transaction as hexadecimal text, up to 400,000 bytes,
and returns its `txid`. Mainnet is refused with `403 sending_disabled`.

`/health` needs no token and says whether each network works.

Amounts are whole satoshis. Every answer has the same frame:

```json
{
  "cached": false,
  "data": { "confirmed": 50000000, "total": 50000000, "transactionCount": 1, "unconfirmed": 0 },
  "network": "regtest",
  "observedAt": "2026-12-22T18:51:08Z",
  "source": "bitcoin-core",
  "subject": "bcrt1q…"
}
```

Errors look like `{"error": {"code": "syncing", "message": "…"}}`:

| Status | Codes |
| --- | --- |
| 400 | `invalid_address`, `wrong_network`, `invalid_txid`, `invalid_cursor`, `network_required`, `unknown_network`, `invalid_transaction`, `transaction_rejected` |
| 401 | `unauthorized` |
| 403 | `sending_disabled` |
| 404 | `not_found`, `unknown_endpoint` |
| 422 | `address_too_large`: too many outputs for the provider |
| 429 | `rate_limited`, with `Retry-After` |
| 502 | `bad_provider_response` |
| 503 | `syncing`, `provider_unavailable`, `fees_unavailable`, `busy` |
| 504 | `timeout` |

When something is unknown the answer is an error, never a zero or an estimate.

## Behaviour

- Answers are cached for 5 seconds (status), 10 seconds (addresses) or 30 seconds (fees)
  and then marked `cached`, with the original `observedAt`.
- The index follows new blocks, replaced transactions and chain reorganisations. While
  it catches up, balances answer `syncing`. After two minutes without Bitcoin Core they
  answer `provider_unavailable`.
- The log has the route pattern, status, duration and token name of each request.
  Addresses, transaction IDs and tokens are never logged.

## Test

```bash
swift test
```

With a real Bitcoin Core on a private chain, and with real public data:

```bash
NEXUS_BITCOIN_BIN=/path/to/bitcoin-32.1/bin NEXUS_LIVE_TESTS=1 swift test
```
