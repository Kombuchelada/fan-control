import Foundation
import Observation
import Sparkle

/// Checks for and installs new versions of Fan Control with Sparkle.
///
/// Only release builds carry the public key that Sparkle verifies updates with
/// (`scripts/build.sh` writes it into the bundle's Info.plist from `SPARKLE_PUBLIC_KEY`).
/// Builds from source have none, so they get no updater and offer no updates.
@MainActor
@Observable
final class Updater {
    @ObservationIgnored private let controller: SPUStandardUpdaterController
    /// Sparkle keeps only a weak reference to its delegate.
    @ObservationIgnored private let userDriverDelegate: UserDriverDelegate
    private var checksAutomatically: Bool

    /// Returns nil when `bundle` has no public key to verify updates with.
    init?(bundle: Bundle = .main) {
        guard let key = bundle.object(forInfoDictionaryKey: "SUPublicEDKey") as? String,
            !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        let delegate = UserDriverDelegate()
        userDriverDelegate = delegate
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: delegate)
        checksAutomatically = controller.updater.automaticallyChecksForUpdates
    }

    var automaticallyChecksForUpdates: Bool {
        get { checksAutomatically }
        set {
            controller.updater.automaticallyChecksForUpdates = newValue
            checksAutomatically = newValue
        }
    }

    var canCheckForUpdates: Bool { controller.updater.canCheckForUpdates }

    func checkForUpdates() {
        controller.checkForUpdates(nil)
    }

    /// Picks up a change Sparkle made itself, such as the user's answer to its
    /// "Check for updates automatically?" question.
    func refresh() {
        checksAutomatically = controller.updater.automaticallyChecksForUpdates
    }
}

/// Fan Control has no Dock icon, so a scheduled update alert could open behind other apps.
/// Opting into gentle reminders has Sparkle show scheduled alerts without stealing focus.
private final class UserDriverDelegate: NSObject, SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }
}
