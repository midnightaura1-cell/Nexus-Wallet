import NexusAppUI
import SwiftUI

@main
struct NexusWalletMacApp: App {
    @State private var launch = AppLaunch()

    var body: some Scene {
        // A single window: closing it quits the app.
        Window("NexusWallet", id: "main") {
            RootView(launch: launch)
                .frame(minWidth: 720, minHeight: 480)
        }
    }
}
