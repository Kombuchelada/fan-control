import Testing

@testable import FanKit

/// What the app must do before it can send the helper a curve.
@Suite struct HelperInstallationTests {
    @Test(arguments: [
        (HelperInstallation.Registration.notRegistered, false, HelperInstallation.Step.register),
        (.requiresApproval, false, .awaitApproval),
        (.enabled, false, .ready),
        (.notFound, false, .reinstallApp),
        // A helper installed by 1.1.1 or earlier answers to the same Mach service name,
        // so it goes before the new one is registered, approved or used.
        (.notRegistered, true, .removeLegacy),
        (.requiresApproval, true, .removeLegacy),
        (.enabled, true, .removeLegacy),
        // Removing it would leave no helper at all.
        (.notFound, true, .reinstallApp),
    ])
    func nextStep(registration: HelperInstallation.Registration, legacyInstalled: Bool, expected: HelperInstallation.Step) {
        let installation = HelperInstallation(
            registration: registration, legacyInstalled: legacyInstalled, registeredHelperIsCurrent: true)
        #expect(installation.nextStep == expected)
    }

    /// After an update replaces the helper, its registration is made again; never one the
    /// user hasn't set up, which would make macOS ask them to allow a helper they didn't want.
    @Test(arguments: [
        (HelperInstallation.Registration.enabled, false, false, true),
        (.requiresApproval, false, false, true),
        (.enabled, false, true, false),
        (.requiresApproval, false, true, false),
        (.notRegistered, false, false, false),
        (.notFound, false, false, false),
        // The legacy helper goes first; registering again comes with the next curve.
        (.enabled, true, false, false),
    ])
    func needsReregistration(
        registration: HelperInstallation.Registration, legacyInstalled: Bool, registeredHelperIsCurrent: Bool, expected: Bool
    ) {
        let installation = HelperInstallation(
            registration: registration, legacyInstalled: legacyInstalled, registeredHelperIsCurrent: registeredHelperIsCurrent)
        #expect(installation.needsReregistration == expected)
    }
}
