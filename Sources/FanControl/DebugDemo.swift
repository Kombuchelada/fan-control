#if DEBUG
import AppKit
import FanKit

/// Development aid: with FANCONTROL_DEMO=<dir> set, records the menu switching fan curves
/// as numbered PNGs (the status item on a menu bar strip, the menu below it), then quits.
/// scripts/make-gif.swift turns them into a GIF.
///
/// Each change highlights the next curve, closes the menu, chooses the curve and reopens
/// the menu, as a person would. Unlike a snapshot, this really drives the fans through the
/// helper, so the app must be signed like the installed one. It puts back the saved curve
/// as it quits; another running copy of the app then has the fans again.
///
///   FANCONTROL_DEMO_STEPS     curve:seconds the menu stays open,… (default automatic:3,maximum:9)
///   FANCONTROL_DEMO_SETTLE    seconds on the first curve before the menu opens (default 20)
///   FANCONTROL_DEMO_INTERVAL  seconds between frames (default 0.25)
@MainActor
enum DebugDemo {
    static func runIfRequested(menu: NSMenu, button: NSStatusBarButton?, select: @escaping (FanProfile) -> Void) -> Bool {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["FANCONTROL_DEMO"], let button else { return false }
        let steps: [(FanProfile, Double)] = (env["FANCONTROL_DEMO_STEPS"] ?? "automatic:3,maximum:9")
            .split(separator: ",").compactMap { step in
                let parts = step.split(separator: ":")
                guard parts.count == 2, let profile = FanProfile(rawValue: String(parts[0])),
                    let seconds = Double(parts[1])
                else { return nil }
                return (profile, seconds)
            }
        let settle = env["FANCONTROL_DEMO_SETTLE"].flatMap(Double.init) ?? 20
        let interval = env["FANCONTROL_DEMO_INTERVAL"].flatMap(Double.init) ?? 0.25
        guard let first = steps.first else { return false }
        let savedProfile = UserDefaults.standard.string(forKey: "FanProfile")
        let recorder = DemoRecorder(dir: dir, menu: menu, button: button)

        // The model ignores a request for the curve it already has, and starts on Automatic;
        // pass through another curve so the helper hears this app's first wish.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { select(first.0 == .quiet ? .balanced : .quiet) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { select(first.0) }

        func finish() {
            recorder.stop()
            UserDefaults.standard.set(savedProfile, forKey: "FanProfile")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NSApp.terminate(nil) }
        }

        // Profile changes wait for the menu to close: the model's tasks don't run while it tracks.
        func run(_ index: Int) {
            let next = index + 1 < steps.count ? steps[index + 1].0 : nil
            recorder.popUp(for: steps[index].1, thenChoosing: next)  // Returns once the menu closes.
            guard let next else { return DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: { finish() }) }
            select(next)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { run(index + 1) }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5 + settle) {
            recorder.start(interval: interval)
            run(0)
        }
        return true
    }
}

/// Captures the demo's frames. The menu opens away from the pointer, so that the only
/// item highlighted is the one the demo chooses.
@MainActor
private final class DemoRecorder {
    private let dir: String
    private let menu: NSMenu
    private let button: NSStatusBarButton
    private let menuOrigin: NSPoint
    private var timer: Timer?
    private var frame = 0
    private var menuSize: CGSize?

    /// Points: the strip's height, and the gap between it and the menu.
    private let stripHeight: CGFloat = 24
    private let gap: CGFloat = 5

    init(dir: String, menu: NSMenu, button: NSStatusBarButton) {
        self.dir = dir
        self.menu = menu
        self.button = button
        let screen = NSScreen.main?.visibleFrame ?? .zero
        let pointerOnRight = NSEvent.mouseLocation.x > screen.midX
        menuOrigin = NSPoint(x: pointerOnRight ? screen.minX + 20 : screen.maxX - menu.size.width - 20, y: screen.maxY - 20)
    }

    func start(interval: Double) {
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.capture() }
        }
        // .common keeps it firing while the menu tracks.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
    }

    /// Shows the menu for `seconds`, then highlights `next` (if any) for a moment before closing it.
    func popUp(for seconds: Double, thenChoosing next: FanProfile?) {
        let endOfStep = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.close(highlighting: next) }
        }
        RunLoop.main.add(endOfStep, forMode: .common)
        menu.popUp(positioning: nil, at: menuOrigin, in: nil)
    }

    private func close(highlighting next: FanProfile?) {
        guard let next, let item = menu.items.first(where: { $0.representedObject as? String == next.rawValue }) else {
            return menu.cancelTracking()
        }
        menu.perform(NSSelectorFromString("highlightItem:"), with: item)
        menu.perform(#selector(NSMenu.cancelTracking), with: nil, afterDelay: 0.75, inModes: [.common])
    }

    private func capture() {
        let menuImage = NSApp.windows.first { $0.isVisible && $0.className.contains("Menu") }.flatMap(Self.image(of:))
        if let menuImage { menuSize = CGSize(width: menuImage.width, height: menuImage.height) }
        // Until the menu has opened once, the frame size isn't known.
        guard let size = menuSize else { return }
        let scale = (size.width / max(menu.size.width, 1)).rounded()
        let strip = stripHeight * scale
        let height = strip + gap * scale + size.height
        guard
            let ctx = CGContext(
                data: nil, width: Int(size.width), height: Int(height), bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)
        else { return }
        // The strip stands in for the menu bar, which another process draws.
        ctx.setFillColor(CGColor(srgbRed: 0.16, green: 0.16, blue: 0.17, alpha: 1))
        ctx.fill(CGRect(x: 0, y: height - strip, width: size.width, height: strip))
        if let rep = button.bitmapImageRepForCachingDisplay(in: button.bounds) {
            button.cacheDisplay(in: button.bounds, to: rep)
            if let image = rep.cgImage {
                let w = CGFloat(image.width)
                let h = CGFloat(image.height)
                ctx.draw(image, in: CGRect(x: 8 * scale, y: height - strip + (strip - h) / 2, width: w, height: h))
            }
        }
        if let menuImage {
            ctx.draw(menuImage, in: CGRect(origin: .zero, size: size))
        }
        guard let image = ctx.makeImage() else { return }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
            .write(to: URL(fileURLWithPath: String(format: "%@/frame-%04d.png", dir, frame)))
        frame += 1
    }

    private typealias CaptureFn = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?

    /// Our own window's pixels from the window server, which includes remotely rendered menu content.
    private static func image(of window: NSWindow) -> CGImage? {
        guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
        let capture = unsafeBitCast(sym, to: CaptureFn.self)
        // kCGWindowListOptionIncludingWindow = 8, kCGWindowImageBoundsIgnoreFraming = 1
        return capture(.null, 8, UInt32(truncatingIfNeeded: window.windowNumber), 1)?.takeRetainedValue()
    }
}
#endif
