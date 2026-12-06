// Turns a folder of numbered PNG frames into a looping GIF with ImageIO, nothing to install.
//
//   swift scripts/make-gif.swift <frames-dir> <out.gif> [options]
//
//   --delay <seconds>       time between frames as recorded (default 0.25)
//   --from <n> --to <n>     use only frames n…n (0-based, inclusive) of the sorted *.png files
//   --hold-last <seconds>   extra time on the last frame before the loop restarts (default 1.5)
//   --background <rrggbb>   colour under transparent pixels; GIF can't do soft edges (default 3a3a3c)
//   --scale <factor>        resize frames, e.g. 0.5 to go from 2× to 1× (default 1)
//
// Consecutive identical frames are merged into one longer frame, which keeps a recording
// of a menu that redraws once a second small. A debug build records frames for the README
// demo with FANCONTROL_DEMO (see Sources/FanControl/DebugDemo.swift and
// scripts/record-demo.sh).
import AppKit
import ImageIO
import UniformTypeIdentifiers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("make-gif: \(message)\n".utf8))
    exit(1)
}

var positional: [String] = []
var options: [String: String] = [:]
var rest = CommandLine.arguments.dropFirst()
while let arg = rest.popFirst() {
    if arg.hasPrefix("--") {
        guard let value = rest.popFirst() else { fail("\(arg) needs a value") }
        options[String(arg.dropFirst(2))] = value
    } else {
        positional.append(arg)
    }
}
guard positional.count == 2 else { fail("usage: swift scripts/make-gif.swift <frames-dir> <out.gif> [options]") }
let (dir, out) = (positional[0], positional[1])
func number(_ key: String, _ fallback: Double) -> Double {
    guard let raw = options[key] else { return fallback }
    guard let value = Double(raw) else { fail("--\(key) wants a number, not \(raw)") }
    return value
}
let delay = number("delay", 0.25)
let holdLast = number("hold-last", 1.5)
let scale = number("scale", 1)
let hex = options["background"] ?? "3a3a3c"
guard hex.count == 6, let rgb = UInt32(hex, radix: 16) else { fail("--background wants rrggbb, not \(hex)") }
let background = CGColor(
    srgbRed: CGFloat(rgb >> 16 & 0xff) / 255, green: CGFloat(rgb >> 8 & 0xff) / 255,
    blue: CGFloat(rgb & 0xff) / 255, alpha: 1)

let files = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [])
    .filter { $0.hasSuffix(".png") }.sorted()
let from = Int(number("from", 0))
let to = min(Int(number("to", Double(files.count - 1))), files.count - 1)
guard !files.isEmpty, from <= to else { fail("no frames to use in \(dir)") }

/// Loads a frame and flattens it onto the background at the output size.
func flattened(_ path: String) -> (CGImage, Data) {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { fail("can't read \(path)") }
    let width = Int((Double(image.width) * scale).rounded())
    let height = Int((Double(image.height) * scale).rounded())
    guard
        let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { fail("can't draw \(path)") }
    ctx.interpolationQuality = .high
    ctx.setFillColor(background)
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    let pixels = Data(bytes: ctx.data!, count: ctx.bytesPerRow * height)
    return (ctx.makeImage()!, pixels)
}

// Merge runs of identical frames.
var frames: [(image: CGImage, seconds: Double)] = []
var previous: Data?
var size: (Int, Int)?
for file in files[from...to] {
    let (image, pixels) = flattened("\(dir)/\(file)")
    if size == nil { size = (image.width, image.height) }
    guard size! == (image.width, image.height) else { fail("\(file) is \(image.width)×\(image.height), not \(size!.0)×\(size!.1)") }
    if pixels == previous {
        frames[frames.count - 1].seconds += delay
    } else {
        frames.append((image, delay))
        previous = pixels
    }
}
frames[frames.count - 1].seconds += holdLast

guard
    let destination = CGImageDestinationCreateWithURL(
        URL(fileURLWithPath: out) as CFURL, UTType.gif.identifier as CFString,
        frames.count, nil)
else { fail("can't write \(out)") }
CGImageDestinationSetProperties(
    destination,
    [
        kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]
    ] as CFDictionary)
for frame in frames {
    // GIF stores delays in hundredths of a second.
    let seconds = (frame.seconds * 100).rounded() / 100
    CGImageDestinationAddImage(
        destination, frame.image,
        [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: seconds, kCGImagePropertyGIFUnclampedDelayTime: seconds]
        ] as CFDictionary)
}
guard CGImageDestinationFinalize(destination) else { fail("couldn't finish \(out)") }

let bytes = ((try? FileManager.default.attributesOfItem(atPath: out))?[.size] as? Int) ?? 0
let total = frames.reduce(0) { $0 + ($1.seconds * 100).rounded() / 100 }
print(
    String(
        format: "%@: %d×%d, %d frames (from %d), %.1f s, %.2f MB", out, size!.0, size!.1, frames.count,
        to - from + 1, total, Double(bytes) / 1_000_000))
