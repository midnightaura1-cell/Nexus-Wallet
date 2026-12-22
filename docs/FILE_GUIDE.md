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
| `BitcoinNetwork.swift` | Testnet4, Signet and Mainnet, and their address prefixes |

### `Sources/NexusDesignSystem`: look and feel

| File | Purpose |
| --- | --- |
| `Palette.swift` | Raw light and dark colour values |
| `Color+Nexus.swift` | Named SwiftUI colours such as `.nexusAccent` |
| `Metrics.swift` | Spacing and corner radius |
| `Card.swift` | Raised container |
| `AmountText.swift` | BTC amount |
| `NetworkBadge.swift` | Active network label; Mainnet stands out |
| `ErrorBanner.swift` | Inline error message |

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
| `KeychainSecureStore.swift` | Keychain version. Unused until a later phase has secrets |
| `UserAuthenticator.swift` | Interface for confirming the device owner |
| `DeviceOwnerAuthenticator.swift` | Face ID, Touch ID or passcode |
| `Sensitive.swift` | Wrapper that hides a secret from logs |

### `Sources/NexusBitcoin`: blockchain reader

| File | Purpose |
| --- | --- |
| `BlockchainReader.swift` | The read-only interface |
| `BlockchainModels.swift` | Balance, transaction and fee types |
| `MempoolSpaceReader.swift` | Reads from mempool.space |
| `MempoolSpaceDTOs.swift` | The service's JSON format and its conversion |
| `BitcoinAddress.swift` | A validated address |
| `SegwitAddress.swift` | Checks `bc1…` and `tb1…` addresses (BIP-173, BIP-350) |
| `Base58Check.swift` | Checks older `1…`, `3…`, `m…`, `n…` and `2…` addresses |
| `SHA256Digest.swift` | Checksum hash: CryptoKit, plus a fallback for Linux test runs |

### `Sources/NexusStorage`: data that is not secret

| File | Purpose |
| --- | --- |
| `WatchlistRepository.swift` | Interface for saved addresses |
| `PreferencesRepository.swift` | Interface for the selected network and App Lock setting |
| `Persistence.swift` | Opens the SwiftData database, on disk or in memory |
| `Schema.swift` | Versioned SwiftData tables and migration plan |
| `SwiftDataRepositories.swift` | SwiftData versions of the two interfaces |
| `StorageError.swift` | Everything that can go wrong |

### `Sources/NexusFeatures`: app logic

| File | Purpose |
| --- | --- |
| `AppDependencies.swift` | Dependency injection: the live services, and an offline set for previews and UI tests |
| `AppError.swift` | Gathers all errors; user messages and log codes |
| `AppModel.swift` | Selected network and App Lock |
| `OverviewModel.swift` | Block height and fees |
| `WatchlistModel.swift` | Listing, adding and removing addresses |
| `AddressDetailModel.swift` | Balance and transactions of one address |
| `Loadable.swift` | Loading, loaded or failed |

### `Sources/NexusAppUI`: SwiftUI screens

| File | Purpose |
| --- | --- |
| `AppLaunch.swift` | Builds the configuration and services at launch |
| `RootView.swift` | Launch failure, lock screen or app content; hides content in the app switcher |
| `MainView.swift` | Tab bar on iOS, sidebar on Mac |
| `OverviewView.swift` | Block height and fees |
| `WatchlistView.swift` | Saved addresses |
| `AddAddressView.swift` | Add-address form |
| `AddressDetailView.swift` | Balance and transactions |
| `SettingsView.swift` | Network and App Lock |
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
| `NexusBitcoinTests/MempoolSpaceReaderTests.swift` | Parsing, plus optional live tests |
| `NexusStorageTests/StorageTests.swift` | SwiftData saving, reopening, duplicates, unusable database (Apple platforms only) |
| `NexusFeaturesTests/ModelTests.swift` | App Lock, network choice, screen logic, error mapping |

## `Tests/`: tests that need the app

| File | Covers |
| --- | --- |
| `AppTests/KeychainSecureStoreTests.swift` | The real Keychain |
| `AppTests/BuiltAppTests.swift` | Settings in the built app |
| `UITests/NexusWalletUITests.swift` | Offline message, adding an address, rejecting a bad one |

## `docs/`

| File | Purpose |
| --- | --- |
| `BUILDING.md` | Opening, building, testing, signing |
| `ARCHITECTURE.md` | Modules and the reasons behind them |
| `SECURITY.md` | Protections and known limits |
| `ROADMAP.md` | Phases |
| `FILE_GUIDE.md` | This list |
