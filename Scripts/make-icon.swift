// Draws the app icon. Usage: swift make-icon.swift <output.iconset>
import AppKit

let folder = URL(filePath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255, alpha: 1)
}

for (points, scale) in [16, 32, 128, 256, 512].flatMap({ [($0, 1), ($0, 2)] }) {
    let px = points * scale
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current!.cgContext.scaleBy(x: Double(px) / 1024, y: Double(px) / 1024)

    color(0x0A0A0A).setFill()
    NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185).fill()
    let tank = NSBezierPath(roundedRect: NSRect(x: 332, y: 232, width: 360, height: 560), xRadius: 84, yRadius: 84)
    color(0x2C2C2E).setFill()
    tank.fill()
    tank.addClip()
    var y = 232.0
    for (hex, height) in [(0x8E8E93, 130.0), (0x0A84FF, 110.0), (0xFFD60A, 80.0), (0xFF453A, 90.0)] {
        color(hex).setFill()
        NSRect(x: 332, y: y, width: 360, height: height - 10).fill()
        y += height
    }

    let suffix = scale == 2 ? "@2x" : ""
    try rep.representation(using: .png, properties: [:])!
        .write(to: folder.appending(path: "icon_\(points)x\(points)\(suffix).png"))
}
