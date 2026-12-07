import FanKit
import Foundation

/// Object exported to one client connection: one Fan Control app, run by `user`.
final class ClientSession: NSObject, FanHelperProtocol, Sendable {
    let service: FanService
    let id: Int
    let user: uid_t

    init(service: FanService, id: Int, user: uid_t) {
        self.service = service
        self.id = id
        self.user = user
    }

    func follow(curve: Data, reply: @escaping @Sendable (String?) -> Void) {
        service.queue.async { [self] in
            do {
                let decoded = try JSONDecoder().decode(FanCurve.self, from: curve)
                try service.request(decoded, session: id, user: user)
                reply(nil)
            } catch {
                reply(String(describing: error))
            }
        }
    }

    func restoreAutomatic(reply: @escaping @Sendable (String?) -> Void) {
        service.queue.async { [self] in
            // Only this app's wish: another app's curve may still win.
            try? service.request(nil, session: id, user: user)
            reply(nil)
        }
    }
}

final class ListenerDelegate: NSObject, NSXPCListenerDelegate {
    let service: FanService
    init(service: FanService) { self.service = service }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        let id = service.queue.sync { service.newSession() }
        let session = ClientSession(service: service, id: id, user: connection.effectiveUserIdentifier)
        connection.exportedInterface = NSXPCInterface(with: FanHelperProtocol.self)
        connection.exportedObject = session
        connection.invalidationHandler = { [service] in
            service.queue.async { service.endSession(id) }
        }
        connection.interruptionHandler = connection.invalidationHandler
        connection.resume()
        log.notice("Session \(id): pid \(connection.processIdentifier), uid \(connection.effectiveUserIdentifier)")
        return true
    }
}

/// Tells one file at `path` from another put in its place, or nil if there is none.
func fileIdentity(_ path: String) -> String? {
    var info = stat()
    guard stat(path, &info) == 0 else { return nil }
    return "\(info.st_dev):\(info.st_ino):\(info.st_mtimespec.tv_sec).\(info.st_mtimespec.tv_nsec)"
}

guard getuid() == 0 else {
    FileHandle.standardError.write(Data("The fan control helper must run as root.\n".utf8))
    exit(1)
}

let service: FanService
do {
    service = try FanService()
} catch {
    log.fault("Could not open the SMC: \(String(describing: error))")
    exit(1)
}

// Top-level code here is main-actor code, and a closure written here inherits that unless it's
// marked @Sendable. Every closure below runs on service.queue, where Swift 6's runtime check
// would kill the helper (SIGILL) the first time a main-actor closure ran.

// Fans may have been left forced if a previous helper was killed abruptly.
service.queue.sync { @Sendable in service.restoreAutomatic() }

// Return fans to macOS whenever launchd stops us (shutdown, uninstall, update).
var signalSources: [DispatchSourceSignal] = []
for sig in [SIGTERM, SIGINT, SIGHUP] {
    signal(sig, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: sig, queue: service.queue)
    source.setEventHandler { @Sendable in
        service.restoreAutomatic()
        exit(0)
    }
    source.resume()
    signalSources.append(source)
}

// The helper runs from inside the app bundle, and launchd keeps running this copy after the
// app is updated. Once the file is replaced (or deleted), hand the fans back and exit: the next
// request starts the new helper, and connected apps send their curves again when their
// connection drops.
let updateWatch = DispatchSource.makeTimerSource(queue: service.queue)
if let executable = Bundle.main.executablePath, let original = fileIdentity(executable) {
    updateWatch.schedule(deadline: .now() + 5, repeating: 5, leeway: .seconds(1))
    updateWatch.setEventHandler { @Sendable in
        guard fileIdentity(executable) != original else { return }
        log.notice("The helper at \(executable, privacy: .public) was replaced; exiting so launchd starts the new one")
        service.restoreAutomatic()
        exit(0)
    }
    updateWatch.resume()
}

// When a different user comes to the screen (fast user switching, logging in or out),
// their app's request takes priority.
let consoleWatcher = ConsoleUser.watch(on: service.queue) { @Sendable in
    log.notice("User at the screen changed to uid \(ConsoleUser.current().map(String.init) ?? "none", privacy: .public)")
    service.update()
}

let delegate = ListenerDelegate(service: service)
let listener = NSXPCListener(machServiceName: HelperConstants.helperLabel)
// Only accept connections from the Fan Control app.
let requirement = ClientRequirement.current
listener.setConnectionCodeSigningRequirement(requirement)
listener.delegate = delegate
listener.resume()
log.notice("Helper listening; clients must satisfy: \(requirement, privacy: .public)")
dispatchMain()
