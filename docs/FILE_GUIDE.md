# File guide

## Project root

| File | Purpose |
| --- | --- |
| `README.md` | Introduction and quick start |
| `.gitignore` | Keeps build output and personal signing settings out of Git |
| `NexusWallet.xcodeproj/project.pbxproj` | The Xcode project: two apps, four test targets, and the link to the package |
| `NexusWallet.xcodeproj/project.xcworkspace/contents.xcworkspacedata` | Standard file Xcode keeps inside every project |
| `NexusWallet.xcodeproj/xcshareddata/xcschemes/*.xcscheme` | The iOS and macOS schemes: what Run and Test do |
| `Scripts/generate_xcodeproj.rb` | Recreates the Xcode project. Not needed for normal work |

## `Apps/`

| File | Purpose |
| --- | --- |
| `iOS/NexusWalletiOSApp.swift` | iPhone and iPad entry point |
| `macOS/NexusWalletMacApp.swift` | Mac entry point, with a single window |
| `iOS/Assets.xcassets`, `macOS/Assets.xcassets` | Accent colour and an empty app icon slot. Each folder in them holds a `Contents.json` index |

## `Config/`

| File | Purpose |
| --- | --- |
| `Project.xcconfig` | Bundle identifier, version, Swift version and minimum OS versions |
| `iOS-App.xcconfig` | iOS app settings, including the Face ID explanation |
| `macOS-App.xcconfig` | Mac app settings and signing |
| `macOS-App.entitlements` | Mac sandbox: outgoing network connections only |
| `iOS-Tests.xcconfig`, `macOS-Tests.xcconfig` | Settings for the test targets |
| `Local.xcconfig.example` | Template for your own signing team |

## `Packages/NexusKit/`

`Package.swift` declares the modules and which of them may depend on each other.

### `Sources/NexusCore`: shared basics

| File | Purpose |
| --- | --- |
| `AppConfiguration.swift` | All app-wide settings: server, timeouts, retries, identifiers |
| `AppLogger.swift` | Logging interface that accepts no runtime text |
| `SystemLogger.swift` | Sends log events to OSLog |
| `Satoshis.swift` | Exact bitcoin amounts, with checked arithmetic and BTC text |
| `Asset.swift` | Bitcoin, Ethereum, Solana and Cosmos Hub: facts, and whether each is connected |
| `FiatCurrency.swift` | Currencies with a market price |
| `BitcoinNetwork.swift` | Testnet4, Signet and Mainnet, and their address prefixes |

### `Sources/NexusDesignSystem`: look and feel

| File | Purpose |
| --- | --- |
| `Palette.swift` | Raw colour values |
| `Color+Nexus.swift` | Named SwiftUI colours such as `.nexusAccent` |
| `Typography.swift` | Text styles |
| `Metrics.swift` | Spacing, corner radius and layout widths |
| `Buttons.swift` | Primary, secondary and quick action buttons |
| `Card.swift` | Graphite surface, and list background |
| `SectionHeader.swift` | Title above a group |
| `InputField.swift` | Labelled field with its error |
| `AmountText.swift` | Bitcoin and currency amounts; honours hidden amounts |
| `Badges.swift` | Status and network labels |
| `Assets.swift` | Asset icon, row and card |
| `PerformanceChart.swift` | Line chart with selection |
| `States.swift` | Loading, empty, error and notice |
| `DetailRow.swift` | Label and value |
| `ModalSheet.swift` | Frame of every sheet |

### `Sources/NexusNetworking`: HTTPS

| File | Purpose |
| --- | --- |
| `HTTPRequest.swift` | A GET request that must be HTTPS |
| `HTTPResponse.swift` | Status code and body |
| `HTTPTransport.swift` | Sends requests with `URLSession`; replaceable in tests |
| `HTTPClient.swift` | Status checks, size limit, retries, JSON decoding and logging |
| `NetworkError.swift` | Everything that can go wrong |

### `Sources/NexusSecurity`: secrets and identity

| File | Purpose |
| --- | --- |
| `SecureStore.swift` | Interface for storing secrets, and an in-memory version for tests |
| `KeychainSecureStore.swift` | Keychain version, for the backend access token |
| `UserAuthenticator.swift` | Interface for confirming the device owner |
| `DeviceOwnerAuthenticator.swift` | Face ID, Touch ID or passcode |
| `Sensitive.swift` | Wrapper that hides a secret from logs |

### `Sources/NexusBitcoin`: blockchain reader

| File | Purpose |
| --- | --- |
| `BlockchainReader.swift` | The read-only interface |
| `SignedTransaction.swift` | A finished transaction, and the interface for sending it |
| `PriceReader.swift` | Current and past bitcoin prices |
| `BlockchainModels.swift` | Balance, output, transaction, fee and chain status types |
| `Observed.swift` | A value with its network, source and time; the JSON frame of the backend |
| `ResponseValidation.swift` | Rejects impossible server data |
| `BackendReader.swift` | Reads through a NexusWallet backend |
| `EsploraReader.swift` | Reads from mempool.space or another Esplora server |
| `EsploraDTOs.swift` | That service's JSON format and its conversion |
| `BitcoinAddress.swift` | A validated address |
| `SegwitAddress.swift` | Checks `bc1…` and `tb1…` addresses (BIP-173, BIP-350) |
| `Base58Check.swift` | Checks older `1…`, `3…`, `m…`, `n…` and `2…` addresses |
| `SHA256Digest.swift` | Checksum hash: CryptoKit, plus a fallback for Linux test runs |

### `Sources/NexusSigning`: keys and payments

| File | Purpose |
| --- | --- |
| `RecoveryPhrase.swift` | Creates and checks recovery phrases (BIP-39) |
| `WordList.swift` | The 2048 words of BIP-39 |
| `WalletKey.swift` | Derives the wallet's key and address (BIP-32, BIP-84) |
| `Payment.swift` | Chooses coins and works out fee and change |
| `PaymentSigner.swift` | Builds and signs the transaction (BIP-143) |
| `Secp256k1.swift` | Swift access to libsecp256k1 |
| `Hashing.swift` | HMAC-SHA512, PBKDF2 and RIPEMD-160 |

`Sources/Csecp256k1` is Bitcoin Core's elliptic curve library, unchanged; see its `README.md`.

### `Sources/NexusStorage`: data that is not secret

| File | Purpose |
| --- | --- |
| `WatchlistRepository.swift` | Interface for saved addresses |
| `PreferencesRepository.swift` | Interface for the network, backend, App Lock and display settings |
| `HoldingCache.swift` | Interface for the last known balances |
| `Persistence.swift` | Opens the SwiftData database, on disk or in memory |
| `Schema.swift` | Versioned SwiftData tables and migration plan |
| `SwiftDataRepositories.swift` | SwiftData versions of the three interfaces |
| `StorageError.swift` | Everything that can go wrong |

### `Sources/NexusFeatures`: app logic

| File | Purpose |
| --- | --- |
| `AppDependencies.swift` | Dependency injection: the live services, and an offline set for previews and UI tests |
| `AppError.swift` | Gathers all errors; user messages and log codes |
| `AppModel.swift` | Selected network, backend connection and App Lock |
| `WalletSession.swift` | The shared models of one network, and automatic refresh |
| `WalletModel.swift` | The wallet on this device: create, restore, show, remove, sign |
| `PaymentModel.swift` | Signs and sends one payment |
| `NetworkStatusModel.swift` | Chain status and fees |
| `RemoteValue.swift` | A value one screen loads for itself |
| `PortfolioModel.swift` | Loads balances, activity and market value |
| `Portfolio.swift` | Totals, merged activity, filters and confirmations |
| `Performance.swift` | Rebuilds past values for the chart |
| `AmountInput.swift` | Reads typed amounts strictly |
| `SendModel.swift` | Send form checks |
| `TradeModel.swift` | Swap, Buy and Sell form checks |
| `TransactionReview.swift` | What a review screen shows, and why it cannot continue |
| `WatchlistModel.swift` | Listing, adding and removing addresses |
| `Loadable.swift` | Loading, loaded or failed |

### `Sources/NexusAppUI`: SwiftUI screens

| File | Purpose |
| --- | --- |
| `AppLaunch.swift` | Builds the configuration and services at launch |
| `RootView.swift` | Launch failure, lock screen or app content; hides content in the app switcher |
| `MainView.swift` | Tabs and sheets on iOS, sidebar on Mac |
| `DashboardView.swift` | Total value, assets, chart, recent activity, network status |
| `WalletView.swift` | Asset list, asset details, watched addresses |
| `AssetValue.swift` | An asset's balance, or why there is none |
| `AddAddressView.swift` | Add-address form |
| `AddressDetailView.swift` | One watched address |
| `UnspentOutputsView.swift` | Unspent outputs of an address |
| `OwnWalletViews.swift` | Creating, restoring and showing the wallet |
| `PaymentView.swift` | Final review, sending and result |
| `FreshnessLabel.swift` | Whether balances are live or saved, and their time |
| `BackendSettings.swift` | Server in use, and the form to connect a backend |
| `ActivityView.swift` | Transaction list and details |
| `ReceiveView.swift` | Address and QR code |
| `SendView.swift` | Send form |
| `TradeView.swift` | Swap, Buy and Sell forms |
| `ReviewView.swift` | Review with a disabled final button |
| `SettingsView.swift` | Security, network, privacy and application settings |
| `CopyButton.swift` | Copies text |
| `LockView.swift` | Lock screen |
| `LoadableView.swift` | Spinner, error with retry, or content |

### `Tests/`: package tests

| File | Covers |
| --- | --- |
| `NexusCoreTests/AppConfigurationTests.swift` | Configuration rules and log text |
| `NexusCoreTests/SatoshisTests.swift` | Amount text, overflow, default network |
| `NexusDesignSystemTests/PaletteTests.swift` | Text contrast meets WCAG AA |
| `NexusNetworkingTests/HTTPClientTests.swift` | HTTPS rule, retries, errors, size limit, private logs |
| `NexusSecurityTests/SecurityTests.swift` | In-memory store and redaction |
| `NexusBitcoinTests/BitcoinAddressTests.swift` | Valid and invalid addresses, SHA-256 |
| `NexusBitcoinTests/EsploraReaderTests.swift` | Parsing and checks of both readers, balance and confirmation rules, optional live tests |
| `NexusSigningTests/SigningTests.swift` | Published test vectors, coin selection, refusal of Mainnet |
| `NexusFeaturesTests/FakeCache.swift` | In-memory cache for tests |
| `NexusFeaturesTests/WalletTests.swift` | Wallet and payment logic, including unclear failures |
| `NexusStorageTests/StorageTests.swift` | SwiftData saving, cache, reopening, upgrading from Phase 1, duplicates, unusable database (Apple platforms only) |
| `NexusFeaturesTests/PortfolioTests.swift` | Totals, activity, chart, prices, failed refreshes |
| `NexusFeaturesTests/TransactionFormTests.swift` | Amount input, Send, Swap, Buy and Sell checks |
| `NexusFeaturesTests/ModelTests.swift` | App Lock, network choice, backend connection, screen logic, error mapping |

## `Tests/`: tests that need the app

| File | Covers |
| --- | --- |
| `AppTests/KeychainSecureStoreTests.swift` | The real Keychain |
| `AppTests/BuiltAppTests.swift` | Settings in the built app |
| `UITests/NexusWalletUITests.swift` | Navigation, empty and error states, form checks, accessibility audit, large text, landscape |

## `Backend/`: the server

| File | Purpose |
| --- | --- |
| `README.md` | Running it, settings and the API |
| `Package.swift`, `Package.resolved` | Dependencies and their exact versions |
| `Sources/CSQLite/` | Makes the system's SQLite usable from Swift |
| `Sources/nexus-backend/main.swift` | The command: `serve` and `new-token` |

`Sources/NexusBackend`:

| File | Purpose |
| --- | --- |
| `BackendConfiguration.swift` | Settings from environment variables |
| `BackendServer.swift` | Puts everything together |
| `API.swift` | The endpoints and their input checks |
| `APIError.swift` | Error codes, statuses and JSON responses |
| `Middleware.swift` | Access log, authentication and limits |
| `AccessTokens.swift` | Creates and verifies tokens |
| `RateLimiter.swift` | Requests per minute |
| `CachingReader.swift` | Short cache; joins identical requests |
| `CoreRPC.swift` | Calls to Bitcoin Core |
| `CoreModels.swift` | Bitcoin Core's JSON format |
| `CoreReader.swift` | Follows a node and answers from the index |
| `ChainIndex.swift` | Addresses, outputs and spending, in SQLite |
| `Database.swift` | Small SQLite wrapper |
| `ProviderError.swift` | Problems of a provider |

`Tests/NexusBackendTests`: `APITests.swift` (endpoints, limits, errors, private logs),
`BitcoinCoreTests.swift` (a real node on a private chain) and `LiveTests.swift` (real public data).

## `docs/`

| File | Purpose |
| --- | --- |
| `BUILDING.md` | Opening, building, testing, signing |
| `ARCHITECTURE.md` | Modules and the reasons behind them |
| `SECURITY.md` | Protections and known limits |
| `ROADMAP.md` | Phases |
| `FILE_GUIDE.md` | This list |
