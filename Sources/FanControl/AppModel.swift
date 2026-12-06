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

    private enum Keys {
        static let profile = "FanProfile"
        static let showsTemperature = "ShowsTemperatureInMenuBar"
        static let offeredLegacyReplacement = "OfferedLegacyHelperReplacement"
    }

    init() {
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
        // Notices the helper being allowed in System Settings, for the General tab and a waiting curve.
        if liveViewers > 0 || pendingProfile != nil { refreshHelper() }
        guard let smc else { return }
        let next = ThermalSensors.read(smc)
        if next != snapshot {
            snapshot = next
            onDisplayChange?()
        }
    }

    // MARK: Profiles

    /// Re-applies the saved profile at launch. It only asks for anything when a saved curve
    /// needs the helper set up first, as after updating from Fan Control 1.1.1 or earlier.
    ///
    /// Automatic is sent to the helper too: with several users running Fan Control, it
    /// keeps a background user's curve from taking over while this user is at the screen.
    func restoreSavedProfile() async {
        let saved = UserDefaults.standard.string(forKey: Keys.profile).flatMap(FanProfile.init) ?? .automatic
        refreshHelper()
        if helperInstallation.needsReregistration {
            // An update replaced the helper; register it again before sending it anything.
            isApplying = true
            await helper.reregister()
            isApplying = false
            refreshHelper()
        }
        switch helperInstallation.nextStep {
        case .ready:
            await restore(saved)
        case .removeLegacy:
            // Fan Control 1.1.1 or earlier installed the running helper. It keeps the curve going
            // until it is replaced, which asks for the password. Launch asks only once; after a
            // Cancel, and for users on Automatic, it is asked when they next choose a curve.
            await restore(saved)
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
            do {
                if newProfile.curve != nil { try await ensureHelper() }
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
    private func ensureHelper() async throws {
        if helper.installation.needsReregistration { await helper.reregister() }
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
        alert.messageText = "Allow Fan Control’s helper in System Settings"
        alert.informativeText = """
            Fan Control sets fan speeds through a helper that macOS asks you to allow. \
            In System Settings, go to \(HelperClient.loginItemsLocation) and turn on Fan Control \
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
        if installation.nextStep == .ready, let pending = pendingProfile, !isApplying {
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
            present(error, couldnt: enabled ? "add Fan Control to your login items" : "remove Fan Control from your login items")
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
