import NexusAppUI
import SwiftUI

@main
struct NexusWalletiOSApp: App {
    @State private var launch = AppLaunch()

    var body: some Scene {
        WindowGroup {
            RootView(launch: launch)
        }
    }
}
