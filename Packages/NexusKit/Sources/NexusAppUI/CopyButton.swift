#if canImport(SwiftUI)
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Copies text and briefly confirms it.
struct CopyButton: View {
    private let title: String
    private let text: String
    @State private var didCopy = false

    init(_ title: String, text: String) {
        self.title = title
        self.text = text
    }

    var body: some View {
        Button(didCopy ? "Copied" : title, systemImage: didCopy ? "checkmark" : "doc.on.doc") {
            #if canImport(UIKit)
            UIPasteboard.general.string = text
            #elseif canImport(AppKit)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            #endif
            didCopy = true
        }
        .task(id: didCopy) {
            guard didCopy, (try? await Task.sleep(for: .seconds(2))) != nil else { return }
            didCopy = false
        }
    }
}
#endif
