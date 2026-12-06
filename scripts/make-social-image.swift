// Renders site/assets/social.png, the 1200×630 link preview for the website, also used as the
// repository's social preview. It reads the name and tagline from site/_config.yml, so rerun it
// after changing either: swift scripts/make-social-image.swift
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let config = try String(contentsOf: root.appendingPathComponent("site/_config.yml"), encoding: .utf8)

func setting(_ key: String) -> String {
    for line in config.split(separator: "\n") where line.hasPrefix("\(key):") {
        return line.dropFirst(key.count + 1).trimmingCharacters(in: .whitespaces)
    }
    fatalError("site/_config.yml has no \(key)")
}

let name = setting("name")
let tagline = setting("tagline") + "."
let width = 1200, height = 630

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let canvas = NSRect(x: 0, y: 0, width: width, height: height)

NSGradient(colors: [NSColor(srgbRed: 0.05, green: 0.11, blue: 0.24, alpha: 1),
                    NSColor(srgbRed: 0.03, green: 0.05, blue: 0.10, alpha: 1)])!
    .draw(in: canvas, angle: -60)

// The app icon, on the left.
let icon = NSImage(contentsOf: root.appendingPathComponent("assets/icon.png"))!
icon.draw(in: NSRect(x: 70, y: 155, width: 320, height: 320))

// Name, tagline and a line of facts, on the right, wrapping if a future name is long.
func draw(_ text: String, size: CGFloat, weight: NSFont.Weight, alpha: CGFloat, in rect: NSRect) {
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byWordWrapping
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: NSColor.white.withAlphaComponent(alpha),
        .paragraphStyle: style,
    ]
    NSAttributedString(string: text, attributes: attributes)
        .draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
}

let textX: CGFloat = 440, textWidth: CGFloat = 700
draw(name, size: 92, weight: .bold, alpha: 1, in: NSRect(x: textX, y: 380, width: textWidth, height: 150))
draw(tagline, size: 46, weight: .semibold, alpha: 0.95, in: NSRect(x: textX, y: 200, width: textWidth, height: 170))
draw("Free menu bar app · Intel Macs · macOS 14 and later", size: 28, weight: .regular, alpha: 0.8,
     in: NSRect(x: textX, y: 120, width: textWidth, height: 50))

NSGraphicsContext.restoreGraphicsState()
let out = root.appendingPathComponent("site/assets/social.png")
try rep.representation(using: .png, properties: [:])!.write(to: out)
print("Wrote \(out.path)")
