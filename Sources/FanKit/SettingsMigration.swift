import Foundation

/// Keys of the settings the app saves in its defaults domain.
public enum SettingsKey {
    /// The chosen `FanProfile`'s raw value.
    public static let profile = "FanProfile"
    public static let showsTemperature = "ShowsTemperatureInMenuBar"
    /// Whether launch has asked to replace a helper 1.1.1 or earlier installed.
    public static let offeredLegacyReplacement = "OfferedLegacyHelperReplacement"
    /// Set by a launch that carried settings over, until Fanwise has added itself to the login
    /// items, which waits for the app under its old name to be gone.
    public static let owesLoginItem = "OwesLoginItemAfterMovingOver"

    /// The settings the app also kept under its old name, in the
    /// `HelperConstants.legacyAppIdentifier` domain, that carry over. Its offer to replace a 1.1.1
    /// helper doesn't: that helper only answered the old app, and Fanwise makes its own offer.
    static let movedOver = [profile, showsTemperature]
}

/// Carries a user's settings over from the app's old name, once.
public enum SettingsMigration {
    /// Set in the new domain once the migration has run, whether or not there was anything to copy.
    static let doneKey = "MigratedLegacySettings"

    /// Copies the settings in `old` that `new` doesn't have yet, unless it has run on `new` before.
    /// Returns whether it copied any: true only on the first launch of someone moving over.
    @discardableResult
    public static func run(from old: UserDefaults, to new: UserDefaults) -> Bool {
        guard !new.bool(forKey: doneKey) else { return false }
        new.set(true, forKey: doneKey)
        var copied = false
        for key in SettingsKey.movedOver where new.object(forKey: key) == nil {
            guard let value = old.object(forKey: key) else { continue }
            new.set(value, forKey: key)
            copied = true
        }
        return copied
    }
}
