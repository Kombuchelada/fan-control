import FanKit
import Foundation
import os

let log = Logger(subsystem: HelperConstants.helperLabel, category: "service")

/// Runs the fan control loop.
///
/// Every connected app (one per logged-in user) has a request in `arbiter`; the service
/// follows whichever curve the arbiter picks and re-picks whenever a request changes, an
/// app disconnects, or a different user comes to the screen.
///
/// All state is confined to `queue`. That makes it `@unchecked Sendable`: XPC sessions and signal
/// handlers share it across threads, but only reach its state through `queue` (the entry points
/// check with `dispatchPrecondition`).
final class FanService: @unchecked Sendable {
    let queue = DispatchQueue(label: "\(HelperConstants.helperLabel).control")
    private let smc: SMC
    private let writer: FanWriter
    private var arbiter = ControlArbiter()
    private var loop = ControlLoop()
    private var timer: DispatchSourceTimer?
    private var nextSession = 0

    init() throws {
        smc = try SMC()
        writer = FanWriter(smc: smc)
    }

    func newSession() -> Int {
        dispatchPrecondition(condition: .onQueue(queue))
        nextSession += 1
        return nextSession
    }

    /// Records what `session`'s app wants: a curve, or nil for automatic control.
    func request(_ curve: FanCurve?, session: Int, user: uid_t) throws {
        dispatchPrecondition(condition: .onQueue(queue))
        if let curve {
            guard curve.isValid else { throw HelperError("The fan curve is invalid.") }
            guard ThermalSensors.fanCount(smc) > 0 else { throw HelperError("This Mac has no controllable fans.") }
        }
        log.notice("Session \(session) (uid \(user)) asked for \(curve == nil ? "automatic control" : "a curve", privacy: .public)")
        arbiter.request(curve, session: session, user: user)
        update()
    }

    /// An app disconnected (it quit, crashed, or its user logged out).
    func endSession(_ session: Int) {
        dispatchPrecondition(condition: .onQueue(queue))
        log.notice("Session \(session) ended")
        arbiter.endSession(session)
        update()
    }

    /// Follows whichever curve the arbiter picks now. Call whenever its inputs change.
    func update() {
        dispatchPrecondition(condition: .onQueue(queue))
        let wanted = arbiter.curve(consoleUser: ConsoleUser.current())
        guard wanted != loop.curve else { return }
        if let wanted {
            // Applies at once; the fans' own spin-up and spin-down soften the change.
            loop.follow(wanted)
            log.notice("Following a curve with \(wanted.points.count) points")
            tick()
            startTimer()
        } else {
            restoreAutomatic()
        }
    }

    /// Hands the fans back to macOS.
    func restoreAutomatic() {
        dispatchPrecondition(condition: .onQueue(queue))
        timer?.cancel()
        timer = nil
        loop.follow(nil)
        for fan in 0..<ThermalSensors.fanCount(smc) {
            do { try writer.restoreAutomatic(fan: fan) } catch { log.error("Restore fan \(fan) failed: \(String(describing: error))") }
        }
        log.notice("Fans returned to automatic control")
    }

    private func startTimer() {
        guard timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + ControlLoop.tickInterval, repeating: ControlLoop.tickInterval, leeway: .milliseconds(100))
        timer.setEventHandler { [weak self] in self?.tick() }
        timer.resume()
        self.timer = timer
    }

    private func tick() {
        // Under automatic control there's nothing to decide, so skip the reads.
        guard loop.curve != nil else { return }
        let snapshot = ThermalSensors.read(smc)
        var targets: [Int: Double] = [:]
        for fan in snapshot.fans { targets[fan.index] = writer.target(fan: fan.index) }
        let decision = loop.tick(snapshot, targets: targets, at: Date())

        if decision.startedFailingSafe {
            log.error("No temperature readings; running the fans at full speed until they return")
        }
        switch decision.pause {
        case .started:
            log.notice("Something else changed the fans' speeds; leaving them for \(ControlLoop.quietTickCount) seconds")
        case .ended:
            log.notice("Setting the fans' speeds again")
        case nil:
            break
        }
        for write in decision.writes {
            do {
                try writer.setSpeed(fan: write.fan.index, rpm: write.rpm, limits: write.limits)
                loop.wrote(write)
            } catch {
                log.error("Setting \(write.fan.name) to \(write.rpm) rpm failed: \(String(describing: error))")
            }
        }
    }
}

struct HelperError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
