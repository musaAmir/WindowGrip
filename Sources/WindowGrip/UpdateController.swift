import AppKit
import Combine
import Sparkle

/// Sparkle owns the update schedule, download, and installer; WindowGrip adds no polling.
final class UpdateController: ObservableObject {
    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var automaticallyChecksForUpdates = false
    @Published private(set) var startupError: String?

    private var controller: SPUStandardUpdaterController?

    func start() {
        guard controller == nil else { return }
        do {
            try UpdateConfiguration.validate(Bundle.main.infoDictionary ?? [:])
            let controller = SPUStandardUpdaterController(
                startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil
            )
            try controller.updater.start()
            self.controller = controller
            controller.updater.publisher(for: \.canCheckForUpdates)
                .removeDuplicates()
                .receive(on: RunLoop.main)
                .assign(to: &$canCheckForUpdates)
            controller.updater.publisher(for: \.automaticallyChecksForUpdates)
                .removeDuplicates()
                .receive(on: RunLoop.main)
                .assign(to: &$automaticallyChecksForUpdates)
            startupError = nil
        } catch {
            // A misconfigured local build shouldn't interrupt window gestures with an alert.
            startupError = error.localizedDescription
        }
    }

    func checkForUpdates() {
        guard canCheckForUpdates else { return }
        NSApp.activate()
        controller?.checkForUpdates(nil)
    }

    func setAutomaticallyChecksForUpdates(_ enabled: Bool) {
        controller?.updater.automaticallyChecksForUpdates = enabled
    }
}

enum UpdateConfiguration {
    enum Failure: LocalizedError {
        case invalidFeed
        case invalidKey

        var errorDescription: String? {
            switch self {
            case .invalidFeed: return "This build needs a valid HTTPS update feed."
            case .invalidKey: return "This build needs a valid Sparkle public signing key."
            }
        }
    }

    static func validate(_ info: [String: Any]) throws {
        guard let value = info["SUFeedURL"] as? String, let url = URL(string: value),
              url.scheme == "https", let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil, url.fragment == nil else {
            throw Failure.invalidFeed
        }
        guard let value = info["SUPublicEDKey"] as? String,
              let key = Data(base64Encoded: value), key.count == 32 else {
            throw Failure.invalidKey
        }
    }
}
