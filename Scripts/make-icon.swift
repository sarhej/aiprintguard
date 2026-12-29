import AppKit
import Foundation

let output = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/AppIcon.iconset")
try? FileManager.default.removeItem(at: output)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, size) in sizes {
    let image = drawIcon(size: CGFloat(size))
    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else {
        fputs("Failed to render \(name)\n", stderr)
        exit(1)
    }
    try png.write(to: output.appendingPathComponent(name))
}

func drawIcon(size: CGFloat) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let inset = size * 0.06
    let bg = NSBezierPath(roundedRect: rect.insetBy(dx: inset, dy: inset), xRadius: size * 0.22, yRadius: size * 0.22)
    NSColor(calibratedRed: 0.07, green: 0.12, blue: 0.22, alpha: 1).setFill()
    bg.fill()

    let shield = NSBezierPath()
    let cx = size * 0.50
    let top = size * 0.78
    let bottom = size * 0.20
    shield.move(to: NSPoint(x: cx, y: top))
    shield.curve(to: NSPoint(x: size * 0.78, y: size * 0.62), controlPoint1: NSPoint(x: size * 0.66, y: top), controlPoint2: NSPoint(x: size * 0.78, y: size * 0.72))
    shield.curve(to: NSPoint(x: cx, y: bottom), controlPoint1: NSPoint(x: size * 0.78, y: size * 0.40), controlPoint2: NSPoint(x: size * 0.64, y: size * 0.26))
    shield.curve(to: NSPoint(x: size * 0.22, y: size * 0.62), controlPoint1: NSPoint(x: size * 0.36, y: size * 0.26), controlPoint2: NSPoint(x: size * 0.22, y: size * 0.40))
    shield.curve(to: NSPoint(x: cx, y: top), controlPoint1: NSPoint(x: size * 0.22, y: size * 0.72), controlPoint2: NSPoint(x: size * 0.34, y: top))
    shield.close()
    NSColor(calibratedRed: 0.35, green: 0.78, blue: 0.86, alpha: 1).setFill()
    shield.fill()

    NSColor(calibratedRed: 0.07, green: 0.12, blue: 0.22, alpha: 0.9).setStroke()
    for index in 0..<5 {
        let ridge = NSBezierPath()
        let radius = size * (0.08 + CGFloat(index) * 0.035)
        ridge.appendArc(withCenter: NSPoint(x: cx, y: size * 0.50), radius: radius, startAngle: 200, endAngle: -20, clockwise: false)
        ridge.lineWidth = max(1, size * 0.018)
        ridge.stroke()
    }

    image.unlockFocus()
    return image
}
