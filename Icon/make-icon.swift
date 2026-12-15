// Draws the app icon and writes Resources/AppIcon.icns.
// Run from the repo root: swift Icon/make-icon.swift
import AppKit

/// Draws the icon into a square of the given pixel size, using Apple's macOS
/// icon grid: an 824-pixel rounded square centred on a 1024-pixel canvas.
func drawIcon(size: CGFloat) {
    let scale = size / 1024
    let plate = NSRect(x: 100, y: 100, width: 824, height: 824)
        .applying(.init(scaleX: scale, y: scale))
    let shape = NSBezierPath(roundedRect: plate, xRadius: 185 * scale, yRadius: 185 * scale)

    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowOffset = NSSize(width: 0, height: -10 * scale)
    shadow.shadowBlurRadius = 20 * scale
    shadow.set()
    NSColor.black.setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    let top = color(0x5CCBC7)
    let bottom = color(0x34ABA7)
    NSGradient(starting: bottom, ending: top)?.draw(in: shape, angle: 90)

    // The computers are pixel art on a 40 × 40 grid, drawn with hard edges.
    // Cell edges are rounded to whole pixels so every cell is crisp.
    let grid: CGFloat = 40
    let cell = size / grid
    let context = NSGraphicsContext.current
    context?.shouldAntialias = cell < 1
    func fill(_ col: Int, _ row: Int, _ colour: NSColor) {
        let edge = { (n: Int) in cell < 1 ? CGFloat(n) * cell : (CGFloat(n) * cell).rounded() }
        colour.setFill()
        NSRect(x: edge(col), y: size - edge(row + 1),
               width: edge(col + 1) - edge(col), height: edge(row + 1) - edge(row)).fill()
    }
    func draw(_ sprite: [String], at origin: (x: Int, y: Int), screen: NSColor) {
        for (row, line) in sprite.enumerated() {
            for (col, ch) in line.enumerated() where ch != "." {
                fill(origin.x + col, origin.y + row, ch == "D" ? screen : palette[ch]!)
            }
        }
    }
    // A big display at the back, top right, partly behind a small one in front.
    draw(largeComputer, at: (x: 13, y: 7), screen: color(0x23948F))
    draw(smallComputer, at: (x: 6, y: 15), screen: color(0x1F3FB8))
    context?.shouldAntialias = true
}

func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

let palette: [Character: NSColor] = [
    "K": color(0x101010),  // outline
    "H": color(0xFFFFFF),  // highlight
    "B": color(0xC6C6C6),  // grey case
    "S": color(0x7E7E7E),  // shadow
    "E": color(0x2BD94A),  // power lights
    "G": color(0x6FE6F0),  // screen glare
]

/// 90s desktop computers: a monitor on a flat system unit. "." is
/// transparent; "D" is the screen, coloured per computer.
let largeComputer = [
    "..KKKKKKKKKKKKKKKKKK..",
    "..KHHHHHHHHHHHHHHHSK..",
    "..KHBBBBBBBBBBBBBBSK..",
    "..KHBKKKKKKKKKKKKBSK..",
    "..KHBKDDDDDDDDDDKBSK..",
    "..KHBKDGDDDDDDDDKBSK..",
    "..KHBKDGDDDDDDDDKBSK..",
    "..KHBKDDDDDDDDDDKBSK..",
    "..KHBKDDDDDDDDDDKBSK..",
    "..KHBKDDDDDDDDDDKBSK..",
    "..KHBKDDDDDDDDDDKBSK..",
    "..KHBKDDDDDDDDDDKBSK..",
    "..KHBKDDDDDDDDDDKBSK..",
    "..KHBKKKKKKKKKKKKBSK..",
    "..KHBBBBBBBBBBBBBBSK..",
    "..KSSSSSSSSSSSSSSSSK..",
    "KKKKKKKKKKKKKKKKKKKKKK",
    "KHHHHHHHHHHHHHHHHHHHSK",
    "KHBBEBEBBBBBBKKKKKBBSK",
    "KSSSSSSSSSSSSSSSSSSSSK",
    "KKKKKKKKKKKKKKKKKKKKKK",
]

let smallComputer = [
    ".KKKKKKKKKKKKKK.",
    ".KHHHHHHHHHHHSK.",
    ".KHBKKKKKKKKBSK.",
    ".KHBKDDDDDDKBSK.",
    ".KHBKDGDDDDKBSK.",
    ".KHBKDGDDDDKBSK.",
    ".KHBKDDDDDDKBSK.",
    ".KHBKDDDDDDKBSK.",
    ".KHBKDDDDDDKBSK.",
    ".KHBKKKKKKKKBSK.",
    ".KHBBBBBBBBBBSK.",
    ".KSSSSSSSSSSSSK.",
    "KKKKKKKKKKKKKKKK",
    "KHHHHHHHHHHHHHSK",
    "KHBEBEBBBKKKBBSK",
    "KSSSSSSSSSSSSSSK",
    "KKKKKKKKKKKKKKKK",
]

func png(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    drawIcon(size: CGFloat(pixels))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? fm.removeItem(at: iconset)
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)

for points in [16, 32, 128, 256, 512] {
    try png(pixels: points).write(to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    try png(pixels: points * 2).write(to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}

try fm.createDirectory(atPath: "Resources", withIntermediateDirectories: true)
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed") }

// A full-size preview, handy for checking the design, and a smaller copy for the README.
try png(pixels: 1024).write(to: URL(fileURLWithPath: "Icon/preview.png"))
try png(pixels: 512).write(to: URL(fileURLWithPath: "Icon/icon.png"))
print("Wrote Resources/AppIcon.icns, Icon/preview.png and Icon/icon.png")
