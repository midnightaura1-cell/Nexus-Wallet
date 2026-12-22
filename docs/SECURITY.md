# Security and privacy

## What the app cannot do

- **No real money.** Signing and sending refuse Mainnet in three independent places: the
  address and signing code, the code that contacts servers, and the backend. Mainnet can
  only be read.
- **No keys on a server.** The backend has no code that makes, receives or stores a key.
- **No trading.** No exchange provider is connected, and no quote is ever made up. Swap,
  Buy and Sell end at a review screen whose final button is always disabled.

New installs start on Testnet4.

## The wallet key

- Made on the device from 128 bits of the system's secure random generator, as a 12-word
  recovery phrase (BIP-39). One address: `m/84'/1'/0'/0/0` (BIP-84).
- The phrase is in the Keychain. It is read at launch to find the wallet's address, and
  again to show it, sign or remove it, which all need Face ID, Touch ID or the passcode.
- Signatures come from libsecp256k1, the library of Bitcoin Core. Each is verified before
  use. Key derivation and signing are tested with the vectors published in BIP-39, BIP-84
  and BIP-143, and payments with a real Bitcoin Core node.
- The app never replaces an existing wallet, or one it could not read.

## Protections in place

| Area | Protection |
| --- | --- |
| Network | HTTPS only, redirects refused, App Transport Security untouched, no cookies or disk cache, response size limit |
| Addresses | Checksum and network are verified before any request |
| Server data | Must match the network and address asked for, stay within the 21 million supply and add up (inputs = outputs + fee). Anything else is an error, never a number on screen |
| Backend | Reads, and passes on signed test-network transactions. Access tokens are 256 random bits, stored as hashes, revocable at once; rate limits per token and for guessing; logs hold no addresses or tokens. The Bitcoin Core password never leaves the server |
| Database | Encrypted by iOS until the first unlock after a restart; App Sandbox on macOS; iCloud sync off. Holds public addresses, labels, settings and, for up to a day, the last balances and transactions |
| App Lock | Off by default. Uses Face ID, Touch ID or the passcode; changing it or its delay needs authentication; stays locked if preferences cannot be read |
| Screen | Screens and sheets are covered in the iOS app switcher. Amounts can be hidden |
| Logs | Only fixed text, numbers and durations can be logged. URLs, addresses, amounts and error details cannot |
| Market prices | Downloaded on Mainnet only, without any address, and can be turned off |
| Secrets in code | None. The app needs no API key. `Sensitive` redacts secrets if printed |
| Keychain | Holds the recovery phrase and the backend access token. Items need an unlocked device with a passcode, never sync, and are deleted by the system if the passcode is removed |

## Known limits

- **mempool.space sees your addresses and IP address**, and could link addresses you look
  up together. Settings says so. With your own backend on your own node it sees nothing;
  market prices still come from it unless turned off.
- **The server is trusted.** Data must be consistent but is not verified against block
  headers, so a dishonest server could show a wrong balance.
- **The backend itself speaks plain HTTP** and listens only on its own computer by default.
  It needs a reverse proxy with TLS before an app can use it.
- The access token identifies an app, not a person. Anyone with the token can read through
  the server and send transactions they signed themselves, but cannot touch your coins.
- **The signing code has not had an independent review.** That is one reason why it is
  limited to coins without value.
- **One address is used for everything**, so anyone who knows it sees all its payments.
- Keys are not erased from memory after use; Swift offers no reliable way to do so.
- App Lock protects against someone holding an unlocked device. It does not encrypt data.
- On the Mac, App Lock engages at launch, when the display sleeps and when switching
  users, but not when only the screen lock is used.
- With a lock delay, the app opens without authentication until the delay has passed.
- Copied addresses stay on the clipboard, where other apps may read them.
- The watchlist is included in device backups.
- The Mac Keychain needs a build signed with a development team and the Keychain Sharing
  capability. Without it, the wallet key and the backend token are kept
  in memory until the app quits, and the app says so.

## Before Mainnet

Get an independent security review of `NexusSigning`, `WalletModel` and `PaymentModel`,
and complete the relevant items in [ROADMAP.md](ROADMAP.md).
