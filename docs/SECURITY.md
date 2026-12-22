# Security and privacy

## What the app cannot do

- **No keys.** There is no code that generates, imports or stores a seed or private key.
- **No signing.** There is no signing code for any network.
- **No sending.** `HTTPRequest` has no method or body, so the app can only issue GET
  requests. `BlockchainReader` has no broadcast function.

- **No trading.** No exchange provider is connected, and no quote is ever made up.

Send, Swap, Buy and Sell end at a review screen whose final button is always disabled.
Mainnet can be selected, but only to read public data. New installs start on Testnet4.

## Protections in place

| Area | Protection |
| --- | --- |
| Network | HTTPS only, App Transport Security untouched, no cookies or disk cache, response size limit |
| Addresses | Checksum and network are verified before any request |
| Server data | Amounts use overflow-checked arithmetic; malformed data is an error, not a crash |
| Database | Encrypted by iOS until the first unlock after a restart; App Sandbox on macOS; iCloud sync off. Holds only public addresses, labels and settings |
| App Lock | Off by default. Uses Face ID, Touch ID or the passcode; changing it or its delay needs authentication; stays locked if preferences cannot be read |
| Screen | Screens and sheets are covered in the iOS app switcher. Amounts can be hidden |
| Logs | Only fixed text, numbers and durations can be logged. URLs, addresses, amounts and error details cannot |
| Market prices | Downloaded on Mainnet only, without any address, and can be turned off |
| Secrets in code | None. The app needs no API key. `Sensitive` redacts secrets if printed |
| Keychain | `KeychainSecureStore` is ready but unused. Items need an unlocked device with a passcode, never sync, and are deleted by the system if the passcode is removed |

## Known limits

- **mempool.space sees your addresses and IP address**, and could link addresses you look
  up together. Settings says so. Phase 3 plans a custom server option.
- **The server is trusted.** Data is not verified against block headers, so a dishonest
  server could show a wrong balance.
- App Lock protects against someone holding an unlocked device. It does not encrypt data.
- On the Mac, App Lock engages at launch, when the display sleeps and when switching
  users, but not when only the screen lock is used.
- With a lock delay, the app opens without authentication until the delay has passed.
- Copied addresses stay on the clipboard, where other apps may read them.
- The watchlist is included in device backups.
- The Mac Keychain needs a build signed with a development team and the Keychain Sharing
  capability. Without it, `KeychainSecureStore` throws `missingEntitlement`.

## Before any phase handles keys

Get an independent security review, use a maintained and audited library for
secp256k1 and transaction signing rather than writing one, and complete the
relevant items in [ROADMAP.md](ROADMAP.md).
