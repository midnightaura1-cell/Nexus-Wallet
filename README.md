# NexusWallet

A native crypto wallet for iPhone, iPad and Mac, written in Swift and SwiftUI.

**Status: Phase 4 (wallet on test networks).** Create a wallet on your device, receive
test coins and send them on Testnet4 and Signet. You can also follow any public
Bitcoin address, on Mainnet too, and see their balance, unspent outputs, transactions, value and
performance, from a public service or from your own [backend](Backend/README.md).
On Mainnet the app has no keys and cannot sign or send. Swap, Buy and Sell check what
you enter and show a review, but stop there, as no exchange is connected. Ethereum, Solana and Cosmos
are listed but not connected, so no balance is shown for them. New installs start
on Testnet4.

## Quick start

1. Install Xcode 16 or newer.
2. Open `NexusWallet.xcodeproj`.
3. Choose the **NexusWallet iOS** scheme and a simulator, or **NexusWallet macOS** and *My Mac*.
4. Press **⌘R** to run or **⌘U** to test.

No Apple developer account or third-party package is needed. Details and
troubleshooting are in [docs/BUILDING.md](docs/BUILDING.md).

## Documentation

- [Building and testing](docs/BUILDING.md)
- [Backend](Backend/README.md): the server between the apps and Bitcoin Core
- [Architecture](docs/ARCHITECTURE.md)
- [Security and privacy](docs/SECURITY.md)
- [Roadmap](docs/ROADMAP.md)
- [File guide](docs/FILE_GUIDE.md): what every file is for
