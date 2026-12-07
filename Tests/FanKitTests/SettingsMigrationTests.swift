import Foundation
import Testing

@testable import FanKit

/// Fanwise's first launch carries over the settings the app saved under its old name.
@Suite struct SettingsMigrationTests {
    /// The saved settings, by the keys and types both apps store them under.
    struct Settings: Equatable, Sendable, CustomTestStringConvertible {
        var profile: String?
        var showsTemperature: Bool?
        var offeredLegacyReplacement: Bool?

        static let none = Settings()

        func write(to defaults: UserDefaults) {
            if let profile { defaults.set(profile, forKey: "FanProfile") }
            if let showsTemperature { defaults.set(showsTemperature, forKey: "ShowsTemperatureInMenuBar") }
            if let offeredLegacyReplacement { defaults.set(offeredLegacyReplacement, forKey: "OfferedLegacyHelperReplacement") }
        }

        init(profile: String? = nil, showsTemperature: Bool? = nil, offeredLegacyReplacement: Bool? = nil) {
            self.profile = profile
            self.showsTemperature = showsTemperature
            self.offeredLegacyReplacement = offeredLegacyReplacement
        }

        init(_ defaults: UserDefaults) {
            profile = defaults.object(forKey: "FanProfile") as? String
            showsTemperature = defaults.object(forKey: "ShowsTemperatureInMenuBar") as? Bool
            offeredLegacyReplacement = defaults.object(forKey: "OfferedLegacyHelperReplacement") as? Bool
        }

        var testDescription: String {
            "\(profile ?? "-") \(showsTemperature.map(String.init) ?? "-") \(offeredLegacyReplacement.map(String.init) ?? "-")"
        }
    }

    @Test(arguments: [
        // The first launch after using the old app: the settings come over, false included. The
        // old app's offer to replace a 1.1.1 helper doesn't: Fanwise makes its own, which keeps
        // a saved curve from waiting on a helper Fanwise can't reach.
        (
            Settings(profile: "performance", showsTemperature: false, offeredLegacyReplacement: true), Settings.none,
            Settings(profile: "performance", showsTemperature: false), true
        ),
        (Settings(offeredLegacyReplacement: true), Settings.none, Settings.none, false),
        // What Fanwise already has wins; the rest still comes over.
        (
            Settings(profile: "performance", showsTemperature: true), Settings(profile: "quiet"),
            Settings(profile: "quiet", showsTemperature: true), true
        ),
        (
            Settings(profile: "performance", showsTemperature: true, offeredLegacyReplacement: true),
            Settings(profile: "quiet", showsTemperature: false, offeredLegacyReplacement: false),
            Settings(profile: "quiet", showsTemperature: false, offeredLegacyReplacement: false), false
        ),
        // Nothing to carry over for someone who never used the old app.
        (Settings.none, Settings.none, Settings.none, false),
    ])
    func migratesOnce(old: Settings, new: Settings, expected: Settings, copied: Bool) {
        let row = "\(old.testDescription) \(new.testDescription)"
        let oldDefaults = Self.suite("old", row)
        let newDefaults = Self.suite("new", row)
        defer { Self.remove(oldDefaults, newDefaults) }
        old.write(to: oldDefaults.defaults)
        new.write(to: newDefaults.defaults)

        #expect(SettingsMigration.run(from: oldDefaults.defaults, to: newDefaults.defaults) == copied)
        #expect(Settings(newDefaults.defaults) == expected)

        // It doesn't run again, even once Fanwise has lost the settings it carried over.
        for key in ["FanProfile", "ShowsTemperatureInMenuBar", "OfferedLegacyHelperReplacement"] {
            newDefaults.defaults.removeObject(forKey: key)
        }
        #expect(SettingsMigration.run(from: oldDefaults.defaults, to: newDefaults.defaults) == false)
        #expect(Settings(newDefaults.defaults) == .none)
    }

    /// A suite named for its row, so the rows can run at once and a run leaves at most one
    /// preferences file per suite behind, which the next run starts by clearing.
    private static func suite(_ role: String, _ row: String) -> (name: String, defaults: UserDefaults) {
        let name = "SettingsMigrationTests.\(role).\(String(row.map { $0.isLetter || $0.isNumber ? $0 : "_" }))"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return (name, defaults)
    }

    private static func remove(_ suites: (name: String, defaults: UserDefaults)...) {
        for suite in suites { suite.defaults.removePersistentDomain(forName: suite.name) }
    }
}
