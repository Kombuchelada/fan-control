import Foundation

public enum HelperConstants {
    /// Bundle identifier of the app, also its code-signing identifier.
    public static let appIdentifier = "app.fancontrol.FanControl"
    /// Label, Mach service name and executable name of the privileged helper.
    public static let helperLabel = "app.fancontrol.helper"
    /// The helper's launchd plist, in the app's `Contents/Library/LaunchDaemons`.
    public static let helperPlistName = "\(helperLabel).plist"

    /// Where Fan Control 1.1.1 and earlier installed the helper, outside the app.
    public static let legacyHelperPath = "/Library/PrivilegedHelperTools/\(helperLabel)"
    public static let legacyPlistPath = "/Library/LaunchDaemons/\(helperLabel).plist"
}

/// Interface the root helper exports over XPC.
///
/// The helper runs the control loop itself; each app only says what it wants. Several apps
/// can be connected at once (one per logged-in user): the helper follows the wish of the
/// user at the screen, otherwise the most recent one. When an app's connection goes away
/// for any reason, its wish is withdrawn, and the fans return to macOS once no app wants a curve.
///
/// The helper installed by Fan Control 1.1.1 also answers `follow` and `restoreAutomatic`,
/// so the app can keep using it until it is replaced.
@objc public protocol FanHelperProtocol {
    /// `curve` is a JSON-encoded `FanCurve`. Replies with nil on success or an error message.
    func follow(curve: Data, reply: @escaping @Sendable (String?) -> Void)
    /// Asks for automatic control on this app's behalf.
    func restoreAutomatic(reply: @escaping @Sendable (String?) -> Void)
}
