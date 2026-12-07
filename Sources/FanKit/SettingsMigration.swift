import Foundation

/// Keys of the settings the app saves in its defaults domain. The app kept them under its old
/// name too, in the `HelperConstants.legacyAppIdentifier` domain.
public enum SettingsKey {
    /// The chosen `FanProfile`'s raw value.
    public static let profile = "FanProfile"
    public static let showsTemperature = "ShowsTemperatureInMenuBar"
    /// Whether launch has asked to replace a helper 1.1.1 or earlier installed.
    public static let offeredLegacyReplacement = "OfferedLegacyHelperReplacement"
}

/// Carries a user's settings over from the app's old name, once.
public enum SettingsMigration {
    static let keys = [SettingsKey.profile, SettingsKey.showsTemperature, SettingsKey.offeredLegacyReplacement]
    /// Set in the new domain once the migration has run, whether or not there was anything to copy.
    static let doneKey = "MigratedLegacySettings"

    /// Copies the settings in `old` that `new` doesn't have yet, unless it has run on `new` before.
    /// Returns whether it copied any: true only on the first launch of someone moving over.
    @discardableResult
    public static func run(from old: UserDefaults, to new: UserDefaults) -> Bool {
        guard !new.bool(forKey: doneKey) else { return false }
        new.set(true, forKey: doneKey)
        var copied = false
        for key in keys where new.object(forKey: key) == nil {
            guard let value = old.object(forKey: key) else { continue }
            new.set(value, forKey: key)
            copied = true
        }
        return copied
    }
}
