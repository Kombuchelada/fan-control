import AppKit
import CryptoKit
import FanKit
import ServiceManagement
import os

private let log = Logger(subsystem: HelperConstants.appIdentifier, category: "helper")

enum HelperClientError: LocalizedError {
    case unreachable(String)
    case helper(String)
    case installFailed(String)
    case removeFailed(String)
    /// The helper is registered, but an administrator hasn't allowed it in System Settings yet.
    case needsApproval
    case missingFromApp
    case cancelled

    var errorDescription: String? {
        switch self {
        case .unreachable(let detail): "Fan Control couldn’t reach its helper. \(detail)"
        case .helper(let message): message
        case .installFailed(let message): "The helper couldn’t be installed. \(message)"
        case .removeFailed(let message): "The helper couldn’t be removed. \(message)"
        case .needsApproval: "The helper is waiting for your approval in System Settings."
        case .missingFromApp: "This copy of Fan Control is missing its helper. \(Self.reinstallAdvice)"
        case .cancelled: nil
        }
    }

    static let reinstallAdvice = "Download and install Fan Control again."
}

/// Talks to the privileged helper over XPC, and registers or removes it.
@MainActor
final class HelperClient {
    private var connection: NSXPCConnection?
    private let daemon = SMAppService.daemon(plistName: HelperConstants.helperPlistName)

    /// Called when the helper restarted unexpectedly and has dropped the curve it was following.
    var onInterrupted: (() -> Void)?

    var installation: HelperInstallation {
        HelperInstallation(
            registration: registration, legacyInstalled: legacyInstalled,
            registeredHelperIsCurrent: helperFingerprint == nil
                || UserDefaults.standard.string(forKey: Self.registeredFingerprintKey) == helperFingerprint)
    }

    /// The fingerprint of the helper and launchd plist the last registration from this user's app
    /// was made with.
    private static let registeredFingerprintKey = "RegisteredHelperFingerprint"

    /// Tells this copy's helper executable and launchd plist from an earlier version's, or nil
    /// if this copy is missing them.
    private lazy var helperFingerprint: String? = {
        let contents = Bundle.main.bundleURL.appending(path: "Contents/Library")
        var hash = SHA256()
        for file in ["LaunchServices/\(HelperConstants.helperLabel)", "LaunchDaemons/\(HelperConstants.helperPlistName)"] {
            guard let data = try? Data(contentsOf: contents.appending(path: file)) else { return nil }
            hash.update(data: data)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }()

    private var registration: HelperInstallation.Registration {
        switch daemon.status {
        case .notRegistered: .notRegistered
        case .requiresApproval: .requiresApproval
        case .enabled: .enabled
        // macOS also reports notFound for a daemon it has never registered (Background Task
        // Management has no record of it yet), so only a missing plist means this copy is broken.
        case .notFound: plistInBundle ? .notRegistered : .notFound
        // A status newer than this app: registering again either works or reports macOS's own error.
        @unknown default: .notRegistered
        }
    }

    private var plistInBundle: Bool {
        let plist = Bundle.main.bundleURL.appending(path: "Contents/Library/LaunchDaemons/\(HelperConstants.helperPlistName)")
        return FileManager.default.fileExists(atPath: plist.path(percentEncoded: false))
    }

    private var legacyInstalled: Bool {
        FileManager.default.fileExists(atPath: HelperConstants.legacyHelperPath)
            || FileManager.default.fileExists(atPath: HelperConstants.legacyPlistPath)
    }

    // MARK: Requests

    func follow(_ curve: FanCurve) async throws {
        let data = try JSONEncoder().encode(curve)
        let message: String? = try await call { helper, reply in helper.follow(curve: data, reply: reply) }
        if let message { throw HelperClientError.helper(message) }
    }

    func restoreAutomatic() async {
        guard connection != nil || legacyInstalled || registration == .enabled else { return }
        _ = try? await call { (helper: FanHelperProtocol, reply: @escaping @Sendable (String?) -> Void) in
            helper.restoreAutomatic(reply: reply)
        }
    }

    /// Blocking variant for use while the app terminates.
    func restoreAutomaticSynchronously() {
        guard let connection else { return }
        let semaphore = DispatchSemaphore(value: 0)
        let proxy = connection.synchronousRemoteObjectProxyWithErrorHandler { _ in semaphore.signal() } as? FanHelperProtocol
        proxy?.restoreAutomatic { _ in semaphore.signal() }
        _ = semaphore.wait(timeout: .now() + 1)
    }

    private func makeConnection() -> NSXPCConnection {
        if let connection { return connection }
        let connection = NSXPCConnection(machServiceName: HelperConstants.helperLabel, options: .privileged)
        connection.remoteObjectInterface = NSXPCInterface(with: FanHelperProtocol.self)
        connection.interruptionHandler = { [weak self] in
            Task { @MainActor in
                log.notice("Helper connection interrupted")
                self?.onInterrupted?()
            }
        }
        connection.invalidationHandler = { [weak self, weak connection] in
            Task { @MainActor in
                guard let self, self.connection === connection else { return }
                self.connection = nil
            }
        }
        connection.resume()
        self.connection = connection
        return connection
    }

    private func disconnect() {
        connection?.invalidate()
        connection = nil
    }

    private func call<T: Sendable>(_ body: @escaping (FanHelperProtocol, @escaping @Sendable (T) -> Void) -> Void) async throws -> T {
        let connection = makeConnection()
        return try await withCheckedThrowingContinuation { continuation in
            let once = Once()
            let proxy = connection.remoteObjectProxyWithErrorHandler { error in
                once.run { continuation.resume(throwing: HelperClientError.unreachable(error.localizedDescription)) }
            }
            guard let helper = proxy as? FanHelperProtocol else {
                once.run { continuation.resume(throwing: HelperClientError.unreachable("Unexpected proxy.")) }
                return
            }
            body(helper) { value in once.run { continuation.resume(returning: value) } }
        }
    }

    // MARK: Installation

    /// Registers the helper's launch daemon. It doesn't run until an administrator allows it in
    /// System Settings › General › Login Items; `installation` then reports it ready.
    func register() throws {
        disconnect()
        do {
            try daemon.register()
        } catch {
            // A first registration reports that launching was denied: it is waiting for approval.
            let status = daemon.status
            guard status == .requiresApproval || status == .enabled else {
                log.error("Couldn’t register the helper: \(error.localizedDescription)")
                throw HelperClientError.installFailed(error.localizedDescription)
            }
        }
        UserDefaults.standard.set(helperFingerprint, forKey: Self.registeredFingerprintKey)
        log.notice("Registered the helper: \(String(describing: self.registration), privacy: .public)")
    }

    /// Registers the helper again after an update replaced it (`needsReregistration`).
    /// Unregistering first, as `SMAppService.h` recommends, stops the old helper, which hands the
    /// fans back to macOS. Failures are only logged: `installation` then shows what is left to do.
    func reregister() async {
        disconnect()
        do {
            try await Self.unregisterDaemon()
        } catch {
            log.error("Couldn’t unregister the replaced helper: \(error.localizedDescription)")
            return
        }
        // Registering straight after unregistering can fail with "Operation not permitted" until
        // launchd catches up (developer.apple.com/forums/thread/783539).
        for _ in 1...6 {
            try? await Task.sleep(for: .milliseconds(500))
            do {
                try register()
                return
            } catch {
                // register() has logged why; try again until the attempts run out.
            }
        }
    }

    /// Opens System Settings › General › Login Items, where the helper is allowed to run.
    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    /// Where System Settings lists the helper, as this version of macOS names it.
    static var loginItemsLocation: String {
        ProcessInfo.processInfo.isOperatingSystemAtLeast(.init(majorVersion: 15, minorVersion: 0, patchVersion: 0))
            ? "General › Login Items & Extensions" : "General › Login Items"
    }

    /// Stops and deletes the helper an earlier version installed in /Library, so the registered
    /// one can take its Mach service name. Shows the system administrator prompt.
    func removeLegacy() throws {
        disconnect()
        try runPrivileged(Self.removeLegacyCommand, prompt: "Fan Control needs to replace the helper an earlier version installed.")
    }

    func uninstall() async throws {
        restoreAutomaticSynchronously()
        disconnect()
        if legacyInstalled {
            try runPrivileged(Self.removeLegacyCommand, prompt: "Fan Control wants to remove its fan control helper.")
        }
        guard registration == .enabled || registration == .requiresApproval else { return }
        do {
            // launchd stops the helper, which hands the fans back to macOS.
            try await Self.unregisterDaemon()
        } catch {
            log.error("Couldn’t unregister the helper: \(error.localizedDescription)")
            throw HelperClientError.removeFailed(error.localizedDescription)
        }
    }

    /// Unregisters through a fresh `SMAppService`. Before the macOS 26 SDK it isn't `Sendable`, so
    /// awaiting a method on the stored `daemon` from the main actor doesn't compile.
    private static func unregisterDaemon() async throws {
        let service = SMAppService.daemon(plistName: HelperConstants.helperPlistName)
        try await service.unregister()
    }

    /// Run as root. The helper returns the fans to automatic control when launchd stops it.
    private static let removeLegacyCommand = [
        "/bin/launchctl bootout system/\(HelperConstants.helperLabel) 2>/dev/null;",
        "/bin/rm -f", HelperConstants.legacyHelperPath.shellQuoted, HelperConstants.legacyPlistPath.shellQuoted,
    ].joined(separator: " ")

    private func runPrivileged(_ command: String, prompt: String) throws {
        let source = "do shell script \(command.appleScriptQuoted) with prompt \(prompt.appleScriptQuoted) with administrator privileges"
        var errorInfo: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&errorInfo)
        if let errorInfo {
            // -128: the user clicked Cancel in the password prompt.
            if errorInfo[NSAppleScript.errorNumber] as? Int == -128 { throw HelperClientError.cancelled }
            let message = errorInfo[NSAppleScript.errorMessage] as? String ?? "Unknown error."
            log.error("Privileged command failed: \(message)")
            throw HelperClientError.removeFailed(message)
        }
    }
}

/// Runs a closure at most once, from any thread.
private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false
    func run(_ body: () -> Void) {
        lock.lock()
        let first = !done
        done = true
        lock.unlock()
        if first { body() }
    }
}

private extension String {
    var shellQuoted: String { "'" + replacingOccurrences(of: "'", with: "'\\''") + "'" }
    var appleScriptQuoted: String {
        "\"" + replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}
