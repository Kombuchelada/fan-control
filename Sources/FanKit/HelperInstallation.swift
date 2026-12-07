/// Where the privileged helper stands, as the app sees it.
public struct HelperInstallation: Equatable, Sendable {
    /// The helper's launch daemon registration, as `SMAppService.Status` reports it.
    public enum Registration: Sendable {
        case notRegistered
        /// Registered, but an administrator hasn't allowed it in System Settings › Login Items yet.
        case requiresApproval
        case enabled
        /// This copy of the app has no launchd plist for the helper.
        case notFound
    }

    /// What the app must do next before it can send the helper a curve.
    public enum Step: Equatable, Sendable {
        /// Boot out and delete the helper an earlier version installed outside the app.
        case removeLegacy
        case register
        /// Wait for an administrator to allow the helper in System Settings.
        case awaitApproval
        /// This copy of the app is missing its helper: it has to be reinstalled.
        case reinstallApp
        case ready
    }

    public var registration: Registration
    /// Whether a helper installed by Fan Control 1.1.1 or earlier is still on disk.
    public var legacyInstalled: Bool

    public init(registration: Registration, legacyInstalled: Bool) {
        self.registration = registration
        self.legacyInstalled = legacyInstalled
    }

    public var nextStep: Step {
        switch registration {
        case .notFound: .reinstallApp
        // The legacy helper answers to the same Mach service name as the registered one,
        // so it goes first: two helpers must never run at once.
        case _ where legacyInstalled: .removeLegacy
        case .notRegistered: .register
        case .requiresApproval: .awaitApproval
        case .enabled: .ready
        }
    }
}
