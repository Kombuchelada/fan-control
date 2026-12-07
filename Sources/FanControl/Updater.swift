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

    /// Returns nil when the app has no public key to verify updates with.
    init?() {
        guard let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String,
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

    /// Whether a scheduled check found an update the user hasn't looked at yet. The menu then
    /// offers it; `checkForUpdates()` brings its window up.
    var hasUpdateWaiting: Bool { userDriverDelegate.hasUpdateWaiting }

    /// Looks for an update, or brings up the one that is waiting.
    func checkForUpdates() {
        controller.checkForUpdates(nil)
    }

    /// Picks up a change Sparkle made itself, such as the user's answer to its
    /// "Check for updates automatically?" question.
    func refresh() {
        checksAutomatically = controller.updater.automaticallyChecksForUpdates
    }
}

/// Gentle reminders (sparkle-project.org/documentation/gentle-reminders): Fan Control has no Dock
/// icon, so when the user is busy elsewhere Sparkle would open a scheduled update's alert behind
/// other apps. Instead the update waits in the menu until the user opens it from there; Sparkle
/// still shows it straight away when it can take focus, such as just after launch.
@MainActor
private final class UserDriverDelegate: NSObject {
    private(set) var hasUpdateWaiting = false
}

// Sparkle's standard user driver, which calls these, runs on the main thread.
extension UserDriverDelegate: @preconcurrency SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState)
    {
        if !handleShowingUpdate { hasUpdateWaiting = true }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        hasUpdateWaiting = false
    }

    func standardUserDriverWillFinishUpdateSession() {
        hasUpdateWaiting = false
    }
}
