#if canImport(SwiftUI)
import Foundation
import NexusCore
import NexusFeatures

/// The result of starting the app. Shared by the iOS and macOS entry points.
@MainActor
public enum AppLaunch {
    case ready(AppModel)
    case failed(AppError)

    /// UI tests pass this argument to start with an empty in-memory database and
    /// no network. Ignored in Release builds.
    public static let offlineArgument = "-NexusOffline"

    public init(bundle: Bundle = .main, arguments: [String] = ProcessInfo.processInfo.arguments) {
        do {
            let configuration = try AppConfiguration(info: bundle.infoDictionary ?? [:])
            #if DEBUG
            if arguments.contains(Self.offlineArgument) {
                self = .ready(AppModel(dependencies: try .offline(configuration: configuration)))
                return
            }
            #endif
            self = .ready(AppModel(dependencies: try .live(configuration: configuration)))
        } catch {
            self = .failed(AppError(error))
        }
    }
}
#endif
