#if canImport(SwiftUI)
import SwiftUI

/// The frame of every sheet: its own navigation, and a Close button.
public struct ModalSheet<Content: View>: View {
    private let content: Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        NavigationStack {
            content
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                            .accessibilityIdentifier("close-sheet")
                    }
                }
        }
        .background(Color.nexusBackground)
        #if os(macOS)
        .frame(width: 480, height: 460)
        #else
        .presentationDragIndicator(.visible)
        // Sheets sit above the app's own cover, so hide them in the app switcher too.
        .overlay {
            if scenePhase != .active { Color.nexusBackground.ignoresSafeArea() }
        }
        #endif
    }
}
#endif
