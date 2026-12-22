# Architecture

Two thin app targets share one local Swift package, `Packages/NexusKit`. The apps
contain only their entry point and assets. Everything else is a module in the package.

```
 iOS app        macOS app
     └──────┬──────┘
        NexusAppUI ───────────► NexusDesignSystem
            │  SwiftUI screens      colours, components
            ▼
       NexusFeatures   screen state and app logic, no SwiftUI
        │        │         │
        ▼        ▼         ▼
 NexusSigning NexusStorage NexusSecurity
        │  keys, payments
        ▼
 NexusBitcoin
        │     SwiftData    Keychain,
        ▼     database     authentication
 NexusNetworking ──► NexusSecurity
   HTTPS only

 NexusCore (configuration, logging, amounts, networks) is used by every
 module except NexusSecurity, which depends on nothing.
```

`Package.swift` lists what each module may import, so the compiler rejects a
shortcut such as storage code calling the network.

## Decisions

**One package with several modules.** Modules give the same isolation as separate
packages with a single manifest to maintain. A module can become its own package later.

**State lives in `NexusFeatures`.** Models are `@MainActor @Observable` classes without
SwiftUI, so logic is tested without launching an app.

**Dependencies are passed in.** `AppDependencies` holds every service behind a protocol.
`.live()` is the real app. `.offline()` has an empty in-memory database and no network; previews
and UI tests use it, and it is not compiled into Release builds. There is no sample financial
data in the app.

**One configuration.** `AppConfiguration` is created once at launch from the app bundle and
holds the server, timeouts, retry rules and identifiers. It must never hold secrets.

**Typed errors.** Each module throws its own small error type. `AppError` gathers them and gives
each a sentence for the user and a fixed code for logs. Unknown errors become `.unexpected`, so
their details never reach the screen or the log.

**Logging that cannot leak.** `LogEvent` accepts only literals, numbers and durations, so logging
an address or URL is a compile error. `SystemLogger` sends events to OSLog.

**Swift 6 language mode.** Data races are compile errors. Repositories and the Keychain
are actors.

**SwiftData behind protocols.** Screens use `WatchlistRepository` and `PreferencesRepository`
with plain value types; the `@Model` classes never leave `NexusStorage`. Each repository is a
`@ModelActor`. The schema is versioned from the start. If the database cannot be opened, the
app says so instead of deleting or recreating it.

**Almost no third-party code.** A wallet's dependencies are part of its attack surface. The apps
contain one: Bitcoin Core's libsecp256k1, unchanged, in `Sources/Csecp256k1`.

**Keys in one module.** Only `NexusSigning` turns a recovery phrase into a key and signs. It has no
network code, and refuses Mainnet. `WalletModel` guards the phrase, `PaymentModel` sends.

**The key stays on the device.** The backend never sees it. It gets a finished transaction, which
nobody can change, through `TransactionBroadcaster`, a protocol separate from reading.

**No payment twice.** A payment that may have been sent is only ever repeated as the same signed
transaction, and its coins are not offered again.

**Integer amounts.** `Satoshis` wraps `Int64`, with checked arithmetic for server data.

**One session per network.** `WalletSession` holds the models all screens share. Choosing
another network replaces it, so data from two networks cannot mix.

**Totals are complete or absent.** If one address cannot be read, no total is shown. The chart is
rebuilt from real transactions and prices, and starts later rather than guess missing history.

**One interface for blockchain data.** `BlockchainReader` is implemented by `BackendReader`
(a NexusWallet backend) and `EsploraReader` (mempool.space or your own server). The backend in
`Backend/` uses the same protocol, models and checks for its providers, so both sides share one
JSON format. It is a separate package, and its dependencies never reach the apps.

**Every value says where it is from.** `Observed` carries the network, source and time. A reader
rejects answers for another network or address, and impossible amounts.

**Live, saved or nothing.** The last balances are kept for a day for use without a connection and
are marked as saved. Data is called live only within three minutes of a provider confirming it.

**No silent fallback.** With a backend chosen, a missing token or a failing server is an error.
The app does not turn to the public service, which would then learn the addresses.

**Unavailable is a state.** `Asset.isConnected` decides whether an asset may show a balance.
`TransactionReview` carries the reason it cannot be carried out, and nothing accepts one.
Real payments use `PaymentModel`.

**Dark only.** The palette is midnight, graphite, silver and electric blue in every system
appearance. A unit test checks that text contrast meets WCAG AA.

## Adding a screen

1. Put its state in a model in `NexusFeatures`, with tests.
2. Put its view in `NexusAppUI`, using colours and components from `NexusDesignSystem`.
3. Add it to `Page` or `TransactionFlow` in `MainView.swift`. Both apps pick it up.

New files inside `Packages/NexusKit` need no Xcode project change. A new test target does: run
`ruby Scripts/generate_xcodeproj.rb --force` to add it to the schemes.
