import Testing

@testable import FanKit

/// What the app must do before it can send the helper a curve.
@Suite struct HelperInstallationTests {
    @Test(arguments: [
        (HelperInstallation.Registration.notRegistered, false, HelperInstallation.Step.register),
        (.requiresApproval, false, .awaitApproval),
        (.enabled, false, .ready),
        (.notFound, false, .reinstallApp),
        // A helper installed by 1.1.1 or earlier drives the fans as well as the new one would,
        // and two must never run at once, so it goes before the new one is registered, approved or used.
        (.notRegistered, true, .removeLegacy),
        (.requiresApproval, true, .removeLegacy),
        (.enabled, true, .removeLegacy),
        // Removing it would leave no helper at all.
        (.notFound, true, .reinstallApp),
    ])
    func nextStep(registration: HelperInstallation.Registration, legacyInstalled: Bool, expected: HelperInstallation.Step) {
        #expect(HelperInstallation(registration: registration, legacyInstalled: legacyInstalled).nextStep == expected)
    }
}
