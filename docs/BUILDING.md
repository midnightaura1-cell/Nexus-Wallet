# Building and testing

## Requirements

- macOS with Xcode 16 or newer
- iOS 17 or macOS 14 to run the apps

## Open and run

1. Double-click `NexusWallet.xcodeproj`. Do not open `Packages/NexusKit` at the
   same time in another window: Xcode loads a local package in one window only.
2. Pick a scheme next to the Run button:

   | Scheme | Destination |
   | --- | --- |
   | NexusWallet iOS | Any iPhone or iPad simulator on iOS 17 or newer |
   | NexusWallet macOS | My Mac |

3. Press **⌘R**.

To start with an empty in-memory database and no network, choose Product ›
Scheme › Edit Scheme › Run › Arguments and tick `-NexusOffline`. It has no effect
in Release builds.

## Test

Press **⌘U**. Each scheme runs:

- the package tests (`Packages/NexusKit/Tests`): fast, no network, no app
- the app tests (`Tests/AppTests`): run inside the built app
- the UI tests (`Tests/UITests`): drive the app offline with an empty database

The first Mac UI test run asks for permission to control the computer.
Without a signing team the Mac Keychain test is skipped, not failed.

From Terminal, in the project folder:

```bash
xcodebuild test -project NexusWallet.xcodeproj -scheme "NexusWallet macOS" -destination "platform=macOS"
```

```bash
xcodebuild test -project NexusWallet.xcodeproj -scheme "NexusWallet iOS" -destination "platform=iOS Simulator,name=iPhone 16"
```

Replace `iPhone 16` with a simulator you have (`xcrun simctl list devices available`).

The package tests alone. The second command also checks the real mempool.space service:

```bash
swift test --package-path Packages/NexusKit
```

```bash
NEXUS_LIVE_TESTS=1 swift test --package-path Packages/NexusKit --filter LiveReaderTests
```

The backend has its own instructions and tests in [Backend/README.md](../Backend/README.md).

## Try a payment

1. In Wallet › Bitcoin choose **Create Wallet** and write down the 12 words.
2. Get free coins for the address from a Testnet4 or Signet faucet and wait for a block.
3. Use **Send**. Payments need a device passcode, or a password on the Mac.

A Mac build without a signing team forgets the wallet when it quits; restore it with
the 12 words.

## Run on your own iPhone

1. Copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig`.
2. Enter your Team ID and a bundle identifier you own.
3. Connect the iPhone, select it, and press **⌘R**.

`Local.xcconfig` is ignored by Git, so signing details stay out of the repository.
Prefer this over the Signing & Capabilities tab, which writes to the project file.

## Change build settings

Edit the files in `Config/`. Values set in Xcode's Build Settings tab override them.

App-wide values such as timeouts and the blockchain server are in
`Packages/NexusKit/Sources/NexusCore/AppConfiguration.swift`.

## Read the logs

Open Console.app, select the device and filter on the subsystem, which is the
bundle identifier (`com.nexuswallet.app`). Choose Action › Include Debug Messages
to see successful requests too.

## Troubleshooting

| Problem | Fix |
| --- | --- |
| "Missing package product" | File › Packages › Reset Package Caches |
| "Signing requires a development team" | Use a simulator, or create `Local.xcconfig` |
| "NexusWallet Can't Open" | The database could not be opened. Filter the log on category `storage` |
| "Couldn't Load" in the app | Check that `https://mempool.space` opens in a browser |
