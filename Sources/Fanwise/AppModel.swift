import AppKit
import FanKit
import Observation
import ServiceManagement
import os

private let log = Logger(subsystem: HelperConstants.appIdentifier, category: "model")

/// App state shared by the menu bar item and the Settings window.
@MainActor
@Observable
final class AppModel {
    private(set) var profile: FanProfile = .automatic
    private(set) var snapshot = ThermalSnapshot()
    private(set) var helperInstallation: HelperInstallation
    /// True while a profile change or uninstall is waiting on the helper, the password prompt
    /// or the approval alert.
    private(set) var isApplying = false
    /// A curve chosen while the helper waited for approval, applied as soon as it is allowed.
    @ObservationIgnored private var pendingProfile: FanProfile?
    /// Where the app under its old name stands. Its helper must be gone before Fanwise's runs.
    @ObservationIgnored private var legacyApp = LegacyAppHandOver.absent
    @ObservationIgnored private var watchForLegacyAppRemoval: Task<Void, Never>?
    /// What the app under its old name still stands in the way of, for the Settings window.
    private(set) var handOverStep = LegacyAppHandOver.Step.proceed
    /// Whether this launch carried settings over from the app under its old name.
    @ObservationIgnored private let movedOverSettings: Bool
    /// Whether launch still has to restore the saved profile. It waits until the app under its old
    /// name is gone, and a curve chosen by then replaces it.
    @ObservationIgnored private var owesSavedProfile = false

    var showsTemperatureInMenuBar: Bool {
        didSet {
            UserDefaults.standard.set(showsTemperatureInMenuBar, forKey: Keys.showsTemperature)
            onDisplayChange?()
        }
    }

    var opensAtLogin: Bool {
        get { loginItemStatus == .enabled }
        set { setOpensAtLogin(newValue) }
    }
    private var loginItemStatus = SMAppService.mainApp.status

    /// Lets AppKit views refresh when something they display changes.
    @ObservationIgnored var onDisplayChange: (() -> Void)?

    @ObservationIgnored private let helper = HelperClient()
    @ObservationIgnored private let smc = try? SMC()
    @ObservationIgnored private var refreshTimer: Timer?

    private typealias Keys = SettingsKey

    init() {
        movedOverSettings =
            UserDefaults(suiteName: HelperConstants.legacyAppIdentifier).map {
                SettingsMigration.run(from: $0, to: .standard)
            } ?? false
        if movedOverSettings { UserDefaults.standard.set(true, forKey: Keys.owesLoginItem) }
        showsTemperatureInMenuBar = UserDefaults.standard.bool(forKey: Keys.showsTemperature)
        helperInstallation = helper.installation
        helper.onInterrupted = { [weak self] in self?.helperDidRestart() }
        refresh()
    }

    var isSMCAvailable: Bool { smc != nil }

    // MARK: Sensors

    /// Number of open views showing live readings (the menu, the Settings window).
    @ObservationIgnored private var liveViewers = 0

    /// Call with true when a view showing readings opens and false when it closes.
    /// Readings refresh every second while anything is showing them, and lazily otherwise.
    func setLive(_ live: Bool) {
        liveViewers = max(0, liveViewers + (live ? 1 : -1))
        startRefreshing(fast: liveViewers > 0)
    }

    func startRefreshing(fast: Bool) {
        refreshTimer?.invalidate()
        let timer = Timer(timeInterval: fast ? 1 : 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer.tolerance = fast ? 0.1 : 1
        // .common keeps readings live while a menu is tracking.
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
        refresh()
    }

    func refresh() {
        // Notices the helper being allowed in System Settings, for the General tab and a waiting
        // curve, and the app under its old name going, for what launch left until then.
        if liveViewers > 0 || pendingProfile != nil || handOverStep != .proceed { refreshHelper() }
        guard let smc else { return }
        let next = ThermalSensors.read(smc)
        if next != snapshot {
            snapshot = next
            onDisplayChange?()
        }
    }

    // MARK: Launch

    /// Moves a user of the app under its old name over, then re-applies the saved profile. If the
    /// user keeps the old app, `refreshHelper` finishes the launch once it is gone.
    func finishLaunching() async {
        legacyApp = LegacyApp.isPresent ? .installed : .absent
        owesSavedProfile = true
        // Holding off curve changes keeps the hand-over to one alert and one removal.
        isApplying = true
        let handedOver = await handOverFromLegacyApp()
        isApplying = false
        if handedOver { finishHandOver() }
    }

    /// What waits for the app under its old name to be gone: Fanwise's login item for someone
    /// moving over, and the saved profile, unless a curve chosen since replaced it.
    private func finishHandOver() {
        addLoginItemAfterMovingOver()
        guard owesSavedProfile else { return }
        owesSavedProfile = false
        Task { await restoreSavedProfile() }
    }

    /// The old app's login item can't be read without root (macOS keeps login items per app, in
    /// a root-only database), so users moving over get Fanwise's: the old one goes with the old
    /// app. Until it has gone, which may be a later launch, only the old one opens at login.
    private func addLoginItemAfterMovingOver() {
        guard UserDefaults.standard.bool(forKey: Keys.owesLoginItem) else { return }
        UserDefaults.standard.removeObject(forKey: Keys.owesLoginItem)
        guard SMAppService.mainApp.status != .enabled else { return }
        do { try SMAppService.mainApp.register() } catch {
            log.error("Couldn’t add Fanwise to the login items: \(error.localizedDescription)")
        }
        loginItemStatus = SMAppService.mainApp.status
    }

    /// Gets the app under its old name out of the way of Fanwise's helper: removes it, after
    /// asking, and waits for its helper to exit. Returns whether Fanwise may register, start or
    /// contact its own helper; until then the fans stay with macOS.
    private func handOverFromLegacyApp() async -> Bool {
        while true {
            switch updateHandOverStep() {
            case .proceed:
                return true
            case .leaveFansToMacOS:
                return false
            case .removeOldApp:
                legacyApp = await removeLegacyApp() ? .removed(at: .now) : .kept
            case .waitForOldHelper(let until):
                try? await Task.sleep(for: .seconds(max(0, until.timeIntervalSinceNow)))
            }
        }
    }

    /// Notes where the hand-over stands now, for the Settings window, and returns it.
    private func updateHandOverStep() -> LegacyAppHandOver.Step {
        let step = legacyApp.nextStep(at: .now)
        if step != handOverStep {
            handOverStep = step
            onDisplayChange?()
        }
        return step
    }

    /// Explains why the app under its old name has to go, then quits it and moves it to the Trash.
    /// Returns whether it is gone.
    private func removeLegacyApp() async -> Bool {
        let name = HelperConstants.legacyAppName
        let alert = NSAlert()
        alert.messageText = "\(name) is now Fanwise"
        let broughtSettings = movedOverSettings ? ", and it has brought your settings over" : ""
        alert.informativeText = """
            Fanwise is the new name of \(name)\(broughtSettings). The two can’t both control \
            the fans, so Fanwise quits \(name) and moves it to the Trash. macOS may ask for an \
            administrator’s password. Until \(name) is gone, macOS controls the fans.
            """
        alert.addButton(withTitle: "Move to Trash")
        alert.addButton(withTitle: "Keep \(name)").keyEquivalent = "\u{1b}"
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return false }
        do {
            try await LegacyApp.remove()
            return true
        } catch CocoaError.userCancelled {
            return false
        } catch {
            log.notice("Couldn’t move \(name) to the Trash; asking the user to in Finder: \(error.localizedDescription, privacy: .public)")
            askToTrashInFinder()
            return false
        }
    }

    /// Shows the old app in Finder and asks the user to drag it to the Trash: Finder asks for an
    /// administrator's password when the installer put it there. `refreshHelper` notices it gone,
    /// checked here every second for ten minutes, and finishes the hand-over.
    private func askToTrashInFinder() {
        let name = HelperConstants.legacyAppName
        LegacyApp.showInFinder()
        let alert = NSAlert()
        alert.messageText = "Drag \(name) to the Trash"
        alert.informativeText = """
            macOS only lets Finder remove \(name). Finder now shows it: drag it to the Trash, and \
            give your password if Finder asks. Fanwise takes over the fans as soon as it’s gone.
            """
        NSApp.activate()
        alert.runModal()
        watchForLegacyAppRemoval?.cancel()
        watchForLegacyAppRemoval = Task { [weak self] in
            for _ in 0..<600 {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                // Once it's gone, refreshHelper waits out the old helper, then finishes the hand-over.
                self.refreshHelper()
                if self.legacyApp.nextStep(at: .now) == .proceed { return }
            }
        }
    }

    // MARK: Profiles

    /// Re-applies the saved profile at launch. It only asks for anything when a saved curve
    /// needs the helper set up first, as after updating from 1.1.1 or earlier.
    ///
    /// Automatic is sent to the helper too: with several users running Fanwise, it
    /// keeps a background user's curve from taking over while this user is at the screen.
    private func restoreSavedProfile() async {
        // A curve being chosen meanwhile wins.
        guard !isApplying else { return }
        let saved = UserDefaults.standard.string(forKey: Keys.profile).flatMap(FanProfile.init) ?? .automatic
        refreshHelper()
        switch helperInstallation.nextStep {
        case .ready:
            await restore(saved)
        case .removeLegacy:
            // 1.1.1 or earlier installed the running helper. It only answers the old app, so
            // the curve waits until it is replaced, which asks for the password. Launch asks only
            // once; after a Cancel, and for users on Automatic, it is asked when they next choose
            // a curve.
            if saved.curve != nil, !UserDefaults.standard.bool(forKey: Keys.offeredLegacyReplacement) {
                UserDefaults.standard.set(true, forKey: Keys.offeredLegacyReplacement)
                select(saved)
            }
        case .register:
            // The installer removed an earlier version's helper: set this one up rather than
            // quietly dropping the curve.
            if saved.curve != nil { select(saved) }
        case .awaitApproval:
            if saved.curve != nil { pendingProfile = saved }
        case .reinstallApp:
            break
        }
    }

    /// Sends the saved profile, retrying while the helper starts: an update may have replaced it
    /// just before this launch.
    private func restore(_ saved: FanProfile) async {
        isApplying = true
        defer { isApplying = false }
        do {
            try await sendWhileHelperStarts(saved)
            profile = saved
            onDisplayChange?()
        } catch {
            log.error("Couldn’t restore \(saved.name): \(error.localizedDescription)")
        }
    }

    /// Tells the helper what this app wants. Other users' apps may also have wishes;
    /// the helper decides between them.
    private func send(_ profile: FanProfile) async throws {
        if let curve = profile.curve {
            try await helper.follow(curve)
        } else {
            await helper.restoreAutomatic()
        }
    }

    func select(_ newProfile: FanProfile) {
        guard newProfile != profile || newProfile.curve != nil, !isApplying else { return }
        isApplying = true
        pendingProfile = nil
        Task {
            defer {
                isApplying = false
                refreshHelper()
                onDisplayChange?()
            }
            // Choosing a curve offers again to remove the app under its old name, if it was kept.
            if newProfile.curve != nil, legacyApp == .kept { legacyApp = .installed }
            guard await handOverFromLegacyApp() else { return }
            // The chosen profile replaces the saved one launch was waiting to restore.
            owesSavedProfile = false
            finishHandOver()
            do {
                if newProfile.curve != nil { try ensureHelper() }
                try await sendWhileHelperStarts(newProfile)
                profile = newProfile
                UserDefaults.standard.set(newProfile.rawValue, forKey: Keys.profile)
            } catch HelperClientError.cancelled {
                // The user dismissed the password prompt; keep the current profile.
            } catch HelperClientError.needsApproval {
                askForApproval(toStart: newProfile)
            } catch {
                present(error, couldnt: "switch to \(newProfile.name)")
            }
        }
    }

    /// `send`, retried for a few seconds while the helper can't be reached: launchd may take a
    /// moment to load a helper that was just registered or allowed.
    private func sendWhileHelperStarts(_ profile: FanProfile) async throws {
        for attempt in 1... {
            do {
                return try await send(profile)
            } catch HelperClientError.unreachable where attempt < 20 {
                try await Task.sleep(for: .milliseconds(150))
            }
        }
    }

    /// Gets the helper ready for a curve: replaces one an earlier version installed, then
    /// registers this app's. Throws `needsApproval` until an administrator allows it.
    private func ensureHelper() throws {
        // Each step moves the installation on, so the last one is always ready or a throw.
        for _ in 0..<3 {
            switch helper.installation.nextStep {
            case .ready:
                return
            case .removeLegacy:
                try helper.removeLegacy()
                // The old helper handed the fans back to macOS as it stopped.
                profile = .automatic
            case .register:
                try helper.register()
            case .awaitApproval:
                throw HelperClientError.needsApproval
            case .reinstallApp:
                throw HelperClientError.missingFromApp
            }
        }
        throw HelperClientError.installFailed("Its state didn’t settle.")
    }

    /// Explains where to allow the helper, and starts `wanted` once it is allowed.
    private func askForApproval(toStart wanted: FanProfile) {
        let alert = NSAlert()
        alert.messageText = "Allow Fanwise’s helper in System Settings"
        alert.informativeText = """
            Fanwise sets fan speeds through a helper that macOS asks you to allow. \
            In System Settings, go to \(HelperClient.loginItemsLocation) and turn on Fanwise \
            under “Allow in the Background”. \(wanted.name) starts as soon as you do.
            """
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        pendingProfile = wanted
        helper.openLoginItemsSettings()
    }

    func openLoginItemsSettings() {
        helper.openLoginItemsSettings()
    }

    /// Re-reads where the helper stands, and starts a curve that was waiting for it to be allowed.
    func refreshHelper() {
        let installation = helper.installation
        if installation != helperInstallation {
            helperInstallation = installation
            onDisplayChange?()
        }
        // The user may have removed a kept old app themselves; its helper still needs time to exit.
        if legacyApp == .kept, !LegacyApp.isPresent { legacyApp = .removed(at: .now) }
        let step = updateHandOverStep()
        guard step == .proceed, !isApplying else { return }
        // Finishes a launch that left the fans to macOS while the old app was there.
        if owesSavedProfile { finishHandOver() }
        if installation.nextStep == .ready, let pending = pendingProfile {
            select(pending)
        }
    }

    /// A restarted helper has forgotten every app's wish; tell it this app's again, once a request
    /// already on its way (such as restoring the saved profile at launch) has settled.
    private func helperDidRestart() {
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            while isApplying { try? await Task.sleep(for: .milliseconds(150)) }
            let current = profile
            do { try await sendWhileHelperStarts(current) } catch {
                log.error("Couldn’t resume after helper restart: \(error.localizedDescription)")
                profile = .automatic
                onDisplayChange?()
            }
        }
    }

    func uninstallHelper() {
        guard !isApplying else { return }
        isApplying = true
        pendingProfile = nil
        Task {
            defer {
                isApplying = false
                refreshHelper()
                onDisplayChange?()
            }
            do {
                try await helper.uninstall()
                profile = .automatic
                UserDefaults.standard.set(FanProfile.automatic.rawValue, forKey: Keys.profile)
            } catch HelperClientError.cancelled {
            } catch {
                present(error, couldnt: "remove the helper")
            }
        }
    }

    // MARK: Login item

    private func setOpensAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            present(error, couldnt: enabled ? "add Fanwise to your login items" : "remove Fanwise from your login items")
        }
        loginItemStatus = SMAppService.mainApp.status
    }

    func refreshLoginItemStatus() {
        loginItemStatus = SMAppService.mainApp.status
    }

    // MARK: Errors

    private func present(_ error: Error, couldnt action: String) {
        log.error("Couldn’t \(action): \(error.localizedDescription)")
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Couldn’t \(action)."
        alert.informativeText = error.localizedDescription
        NSApp.activate()
        alert.runModal()
    }
}
