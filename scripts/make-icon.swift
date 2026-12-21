// Draws Resources/AppIcon.icns. Run from the repo root: swift scripts/make-icon.swift
import AppKit

let iconset = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/AppIcon.iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func ring(_ center: NSPoint, radius: CGFloat, width: CGFloat, fraction: CGFloat, color: NSColor) {
    let track = NSBezierPath()
    track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
    track.lineWidth = width
    NSColor(white: 1, alpha: 0.13).setStroke()
    track.stroke()
    let arc = NSBezierPath()
    arc.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: 90 - 360 * fraction, clockwise: true)
    arc.lineWidth = width
    arc.lineCapStyle = .round
    color.setStroke()
    arc.stroke()
}

func draw(pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(srgbRed: 0.20, green: 0.21, blue: 0.27, alpha: 1),
               ending: NSColor(srgbRed: 0.09, green: 0.10, blue: 0.14, alpha: 1))!.draw(in: tile, angle: -90)
    let center = NSPoint(x: 512, y: 512)
    ring(center, radius: 270, width: 84, fraction: 0.72, color: NSColor(srgbRed: 0.35, green: 0.78, blue: 0.98, alpha: 1))
    ring(center, radius: 150, width: 84, fraction: 0.40, color: NSColor(srgbRed: 1.00, green: 0.72, blue: 0.30, alpha: 1))
    return bitmap.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try draw(pixels: size).write(to: iconset.appending(path: "icon_\(size)x\(size).png"))
    try draw(pixels: size * 2).write(to: iconset.appending(path: "icon_\(size)x\(size)@2x.png"))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
