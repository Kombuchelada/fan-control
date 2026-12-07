import Foundation

public enum HelperConstants {
    /// Bundle identifier of the app, also its code-signing identifier.
    public static let appIdentifier = "io.github.kombuchelada.fanwise"
    /// Label, Mach service name and executable name of the privileged helper.
    public static let helperLabel = "io.github.kombuchelada.fanwise.helper"
    /// The helper's launchd plist, in the app's `Contents/Library/LaunchDaemons`.
    public static let helperPlistName = "\(helperLabel).plist"

    /// Bundle identifier of the app under its old name, before it became Fanwise. Its
    /// defaults domain holds the settings of users moving over from it.
    public static let legacyAppIdentifier = "app.fancontrol.FanControl"
    /// The app's old name, also the name of its bundle in /Applications (with ".app").
    public static let legacyAppName = "Fan Control"
    /// Label and Mach service name of the old app's helper, both the one 1.2 registers from
    /// inside the app and the one 1.1.1 and earlier installed in /Library. Never connect to it:
    /// a request to it makes launchd start the old helper again.
    public static let legacyHelperLabel = "app.fancontrol.helper"
    /// Where 1.1.1 and earlier installed the helper, outside the app.
    public static let legacyHelperPath = "/Library/PrivilegedHelperTools/\(legacyHelperLabel)"
    public static let legacyPlistPath = "/Library/LaunchDaemons/\(legacyHelperLabel).plist"
}

/// Interface the root helper exports over XPC.
///
/// The helper runs the control loop itself; each app only says what it wants. Several apps
/// can be connected at once (one per logged-in user): the helper follows the wish of the
/// user at the screen, otherwise the most recent one. When an app's connection goes away
/// for any reason, its wish is withdrawn, and the fans return to macOS once no app wants a curve.
///
/// The old app's helpers (`legacyHelperLabel`) answer `follow` and `restoreAutomatic` too, but
/// only to the old app's signing identifier, and Fanwise never connects to them.
@objc public protocol FanHelperProtocol {
    /// `curve` is a JSON-encoded `FanCurve`. Replies with nil on success or an error message.
    func follow(curve: Data, reply: @escaping @Sendable (String?) -> Void)
    /// Asks for automatic control on this app's behalf.
    func restoreAutomatic(reply: @escaping @Sendable (String?) -> Void)
}
