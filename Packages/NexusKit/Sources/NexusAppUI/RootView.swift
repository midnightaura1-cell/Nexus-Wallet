#if canImport(SwiftUI)
import NexusDesignSystem
import NexusFeatures
import SwiftUI

/// The first view of both apps.
public struct RootView: View {
    private let launch: AppLaunch

    public init(launch: AppLaunch) {
        self.launch = launch
    }

    public var body: some View {
        Group {
            switch launch {
            case .ready(let app):
                AppView(app: app)
            case .failed(let error):
                EmptyState(
                    "NexusWallet Can’t Open", message: error.message, systemImage: "exclamationmark.triangle"
                )
                .frame(maxHeight: .infinity)
                .background(Color.nexusBackground)
            }
        }
        // The design is dark in every system appearance.
        .preferredColorScheme(.dark)
    }
}

/// Shows the lock screen until the app is unlocked.
private struct AppView: View {
    let app: AppModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            switch app.lockState {
            case .starting:
                Color.nexusBackground.ignoresSafeArea()
            case .locked:
                LockView(app: app)
            case .unlocked:
                MainView(app: app)
                    // Hides balances in the app switcher.
                    .overlay { if shouldHideContent { PrivacyCover() } }
            }
        }
        .tint(.nexusAccent)
        .task { await app.start() }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: app.didLeave()
            case .active: app.didReturn()
            #if os(iOS)
            // Comes before .active on the way back, so the app locks before it is shown.
            case .inactive: app.didReturn()
            #endif
            default: break
            }
        }
        #if os(macOS)
        // Mac windows rarely enter the background phase, so lock with the display instead.
        .onReceive(workspaceNotifications.publisher(for: NSWorkspace.screensDidSleepNotification)) { _ in
            app.didLeave()
        }
        .onReceive(workspaceNotifications.publisher(for: NSWorkspace.screensDidWakeNotification)) { _ in
            app.didReturn()
        }
        .onReceive(workspaceNotifications.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification)) { _ in
            app.didReturn()
        }
        .onReceive(workspaceNotifications.publisher(for: NSWorkspace.sessionDidResignActiveNotification)) { _ in
            app.didLeave()
        }
        #endif
    }

    #if os(macOS)
    private var workspaceNotifications: NotificationCenter { NSWorkspace.shared.notificationCenter }
    #endif

    private var shouldHideContent: Bool {
        #if os(iOS)
        scenePhase != .active
        #else
        false
        #endif
    }
}

private struct PrivacyCover: View {
    var body: some View {
        Color.nexusBackground
            .ignoresSafeArea()
            .overlay {
                Image(systemName: "lock.shield")
                    .font(.largeTitle)
                    .foregroundStyle(Color.nexusAccent)
            }
            .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview {
    RootView(launch: AppLaunch(arguments: [AppLaunch.offlineArgument]))
}
#endif
#endif
