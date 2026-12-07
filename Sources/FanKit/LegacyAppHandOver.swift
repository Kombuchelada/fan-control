import Foundation

/// Where the app under its old name (`HelperConstants.legacyAppIdentifier`) stands, as Fanwise
/// sees it. Its helper (`HelperConstants.legacyHelperLabel`) drives the fans as well as Fanwise's
/// would, and two helpers must never run at once, so Fanwise's helper waits for it to go.
///
/// Removing the old app is the hand-over: the old helper (1.2) checks its own executable every
/// 5 s and, once it is gone, hands the fans back to macOS and exits. launchd only starts it again
/// for the old app, which is gone by then.
public enum LegacyAppHandOver: Equatable, Sendable {
    /// No copy of the old app was found.
    case absent
    /// A copy is installed or running, and Fanwise hasn't offered to remove it yet.
    case installed
    /// The user kept the old app, or moving it to the Trash failed.
    case kept
    /// Fanwise quit the old app and moved it to the Trash, or noticed it gone, at this time.
    case removed(at: Date)

    /// How long the old helper can take to notice its app is gone and exit: its 5 s check, up to
    /// 1 s leeway, and a second to hand the fans back.
    public static let oldHelperExitTime: TimeInterval = 7

    /// What must happen before Fanwise registers, starts or contacts its own helper.
    public enum Step: Equatable, Sendable {
        /// Quit the old app and move it to the Trash, saying why.
        case removeOldApp
        /// Leave the fans to macOS: the old app's helper may still be running.
        case leaveFansToMacOS
        /// Leave the fans to macOS until this time, when the old app's helper has exited.
        case waitForOldHelper(until: Date)
        /// Nothing stands in the way of Fanwise's helper: go on with `HelperInstallation.nextStep`.
        case proceed
    }

    public func nextStep(at now: Date) -> Step {
        switch self {
        case .absent: return .proceed
        case .installed: return .removeOldApp
        case .kept: return .leaveFansToMacOS
        case .removed(let removal):
            let helperGone = removal + Self.oldHelperExitTime
            return now < helperGone ? .waitForOldHelper(until: helperGone) : .proceed
        }
    }
}
