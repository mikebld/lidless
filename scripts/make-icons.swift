// Draws the icons into Resources/. Run from the project root: swift scripts/make-icons.swift
import AppKit

/// A closed laptop as two lines, the lid above a wider base, in an 18 by 18 grid.
/// Whole units keep the menu bar icon sharp on displays without Retina.
let lid = CGRect(x: 3, y: 10, width: 12, height: 2)
let base = CGRect(x: 1, y: 6, width: 16, height: 2)
let gridSize = 18.0

func drawMark(in area: CGRect, color: NSColor) {
    let scale = area.width / gridSize
    color.setFill()
    for line in [lid, base] {
        let rect = CGRect(
            x: area.minX + line.minX * scale, y: area.minY + line.minY * scale,
            width: line.width * scale, height: line.height * scale
        )
        NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).fill()
    }
}

/// Apple's macOS icon grid: an 824 pt rounded square centred on a 1024 pt canvas.
func drawAppIcon(in canvas: CGRect) {
    let scale = canvas.width / 1024
    let tile = canvas.insetBy(dx: 100 * scale, dy: 100 * scale)
    NSColor(srgbRed: 0.18, green: 0.48, blue: 0.96, alpha: 1).setFill()
    NSBezierPath(roundedRect: tile, xRadius: 185 * scale, yRadius: 185 * scale).fill()
    drawMark(in: tile.insetBy(dx: 130 * scale, dy: 130 * scale), color: .white)
}

func writePNG(pixels: Int, to path: String, draw: (CGRect) -> Void) throws {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    draw(CGRect(x: 0, y: 0, width: pixels, height: pixels))
    try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

for (name, opacity) in [("LidOnTemplate", 1.0), ("LidOffTemplate", 0.4)] {
    for (suffix, pixels) in [("", 18), ("@2x", 36)] {
        try writePNG(pixels: pixels, to: "Resources/\(name)\(suffix).png") {
            drawMark(in: $0, color: NSColor(white: 0, alpha: opacity))
        }
    }
}

let iconset = FileManager.default.temporaryDirectory.appending(path: "Lidless-\(UUID().uuidString).iconset").path
try FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    try writePNG(pixels: points, to: "\(iconset)/icon_\(points)x\(points).png", draw: drawAppIcon)
    try writePNG(pixels: points * 2, to: "\(iconset)/icon_\(points)x\(points)@2x.png", draw: drawAppIcon)
}
let iconutil = try Process.run(
    URL(fileURLWithPath: "/usr/bin/iconutil"),
    arguments: ["--convert", "icns", iconset, "--output", "Resources/AppIcon.icns"]
)
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
