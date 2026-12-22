# Roadmap

Phases 1 to 4 are written. Later phases are proposals to discuss first.

## Phase 1: Foundation

- iOS and macOS apps with shared Swift modules
- Design system, networking, security, SwiftData storage and Bitcoin reader modules
- Central configuration, typed errors, private logging and dependency injection
- Read-only overview, watchlist, address details, settings and App Lock
- Unit and UI test targets, documentation

## Phase 2: Interface

- Design system: colours, type, buttons, fields, cards, asset rows, chart, sheets and states
- Dashboard, wallet, asset details and activity, from real Bitcoin data
- Receive, and forms with validation and review for Send, Swap, Buy and Sell. None can be submitted
- Security, network, privacy and application settings
- Tabs and sheets on iPhone, sidebar and columns on Mac

## Phase 3: Real Bitcoin data

- Backend with a read-only API, on Bitcoin Core for test networks or an Esplora server
- Address index: balances, unspent outputs, spending, history, mempool, reorganisations
- Apps: own backend, automatic refresh, offline cache, unspent outputs, transaction details

## Next: Better reading (proposed)

- Ethereum, Solana and Cosmos readers
- History beyond the newest 100 transactions per address
- Checking balances against block headers, so the server need not be trusted
- QR scanning, app icon, localisation, privacy manifest

## Phase 4: Wallet on test networks (this version)

- Key made on the device, with a 12-word recovery phrase and one native SegWit address
- Coin selection, exact fees, review, signing and sending on Testnet4 and Signet
- Backend passes on signed transactions

## Next for the wallet (proposed)

- A new address for every payment, for privacy
- Raising the fee of a payment that is stuck
- Checking the amounts of coins against their transactions before signing

## Phase 5: Mainnet (proposed, needs explicit approval)

- Independent security audit first
- Signing and sending with real money, legal and App Store review
