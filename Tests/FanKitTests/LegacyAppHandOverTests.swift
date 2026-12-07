import Foundation
import Testing

@testable import FanKit

/// What has to happen before Fanwise may register or start its helper, while the app under its
/// old name may still have one running.
@Suite struct LegacyAppHandOverTests {
    static let removal = Date(timeIntervalSinceReferenceDate: 1000)

    @Test(arguments: [
        (LegacyAppHandOver.absent, 0.0, LegacyAppHandOver.Step.proceed),
        (.installed, 0, .removeOldApp),
        // The user kept the old app, or moving it to the Trash failed: its helper may still run.
        (.kept, 0, .leaveFansToMacOS),
        // The old helper notices its app is gone within 5 s (plus 1 s leeway), then hands the
        // fans back and exits.
        (.removed(at: removal), 0, .waitForOldHelper(until: removal + 7)),
        (.removed(at: removal), 6.9, .waitForOldHelper(until: removal + 7)),
        (.removed(at: removal), 7, .proceed),
    ])
    func nextStep(handOver: LegacyAppHandOver, secondsAfterRemoval: TimeInterval, expected: LegacyAppHandOver.Step) {
        #expect(handOver.nextStep(at: Self.removal + secondsAfterRemoval) == expected)
    }
}
