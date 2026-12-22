import Foundation
import Hummingbird
import Logging
import NexusBackend

do {
    let configuration = try BackendConfiguration(environment: ProcessInfo.processInfo.environment)
    let arguments = Array(CommandLine.arguments.dropFirst())
    switch (arguments.first, arguments.count) {
    case (nil, _), ("serve", 1):
        let logger = Logger(label: "nexus-backend")
        let application = try BackendServer.application(configuration, logger: logger)
        logger.notice("Starting", metadata: [
            "address": "\(configuration.host):\(configuration.port)",
            "networks": "\(configuration.providers.keys.map(\.rawValue).sorted().joined(separator: ","))",
        ])
        try await application.runService()
    case ("new-token", 2):
        let token = try AccessTokens.create(name: arguments[1], file: configuration.tokensFile)
        print("Enter this token in the app. It is not shown again:\n\(token)")
    default:
        throw SettingsError("Usage: nexus-backend [serve | new-token <name>]")
    }
} catch let error as SettingsError {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(1)
}
