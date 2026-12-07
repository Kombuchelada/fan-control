import AppKit
import FanKit
import os

private let log = Logger(subsystem: HelperConstants.appIdentifier, category: "legacy-app")

/// Copies of the app under its old name (`HelperConstants.legacyAppName`), which Fanwise replaces.
@MainActor
enum LegacyApp {
    /// Whether a copy is installed or running.
    static var isPresent: Bool { !copies().isEmpty || !running().isEmpty }

    /// Installed copies that can be moved to the Trash: the one Launch Services opens for the old
    /// bundle identifier, and the one in /Applications. Copies already in a Trash, or on a
    /// read-only disk, don't count. Other copies Launch Services knows of (in Downloads, or build
    /// folders) stay: only an installed one registered the old helper.
    static func copies() -> [URL] {
        let candidates = [
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: HelperConstants.legacyAppIdentifier),
            URL(filePath: "/Applications/\(HelperConstants.legacyAppName).app", directoryHint: .isDirectory),
        ].compactMap { $0 }
        var seen = Set<String>()
        return candidates.map(\.standardizedFileURL).filter { url in
            let path = url.path(percentEncoded: false)
            guard seen.insert(path).inserted, FileManager.default.fileExists(atPath: path) else { return false }
            // Read straight from disk: `Bundle` caches what it read before.
            let info = NSDictionary(contentsOf: url.appending(path: "Contents/Info.plist"))
            guard info?["CFBundleIdentifier"] as? String == HelperConstants.legacyAppIdentifier else { return false }
            let inTrash = url.pathComponents.contains { $0 == ".Trash" || $0 == ".Trashes" }
            let readOnly = (try? url.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly ?? false
            return !inTrash && !readOnly
        }
    }

    /// Opens Finder with the installed copies selected, for the user to drag to the Trash.
    static func showInFinder() {
        let found = copies()
        if !found.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(found) }
    }

    private static func running() -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: HelperConstants.legacyAppIdentifier)
    }

    /// Quits every running copy and moves the installed ones to the Trash. Throws if a copy is left:
    /// NSWorkspace can't move one owned by root (as the installer package leaves it), and macOS's
    /// App Management protection stops other apps changing it even as root. Finder may.
    static func remove() async throws {
        await quit()
        let found = copies()
        if !found.isEmpty {
            log.notice("Moving \(found.map { $0.path(percentEncoded: false) }, privacy: .public) to the Trash")
            _ = try await NSWorkspace.shared.recycle(found)
        }
        if let left = copies().first { throw LegacyAppError.stillThere(left) }
    }

    /// Asks running copies to quit, which hands their fans back to macOS, and forces those still
    /// running after a few seconds: their helper drops their wish when their connection goes away.
    private static func quit() async {
        let apps = running()
        guard !apps.isEmpty else { return }
        for app in apps { app.terminate() }
        for attempt in 1...50 {
            if apps.allSatisfy(\.isTerminated) { return }
            if attempt == 30 {
                for app in apps where !app.isTerminated { app.forceTerminate() }
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}

enum LegacyAppError: LocalizedError {
    case stillThere(URL)

    var errorDescription: String? {
        switch self {
        case .stillThere(let url): "\(HelperConstants.legacyAppName) is still at \(url.path(percentEncoded: false))."
        }
    }
}
