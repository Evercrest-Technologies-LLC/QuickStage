// Draws the app icon: a small glass island at the top of a screen.
import AppKit

let side = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let c = NSGraphicsContext.current!.cgContext
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor { NSColor(deviceRed: r, green: g, blue: b, alpha: a) }

let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
c.saveGState()
c.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.3).cgColor)
NSColor.black.setFill(); tile.fill()
c.restoreGState()
tile.addClip()
NSGradient(colors: [color(0.62, 0.86, 1), color(0.2, 0.5, 0.98), color(0.13, 0.2, 0.68)])!.draw(in: tile.bounds, angle: -65)
let hill = NSBezierPath()
hill.move(to: NSPoint(x: 100, y: 360))
hill.curve(to: NSPoint(x: 924, y: 470), controlPoint1: NSPoint(x: 370, y: 640), controlPoint2: NSPoint(x: 620, y: 250))
hill.line(to: NSPoint(x: 924, y: 100)); hill.line(to: NSPoint(x: 100, y: 100)); hill.close()
color(1, 1, 1, 0.16).setFill(); hill.fill()

let island = NSBezierPath(roundedRect: NSRect(x: 262, y: 500, width: 500, height: 560), xRadius: 104, yRadius: 104)
c.saveGState()
c.setShadow(offset: CGSize(width: 0, height: -22), blur: 60, color: NSColor.black.withAlphaComponent(0.4).cgColor)
color(0.05, 0.08, 0.16).setFill(); island.fill()
c.restoreGState()
NSGradient(colorsAndLocations: (color(0, 0, 0), 0), (color(0, 0, 0), 0.42), (color(0.13, 0.22, 0.42), 1))!.draw(in: island, angle: -90)
color(1, 1, 1, 0.4).setStroke(); island.lineWidth = 5; island.stroke()
for (i, h) in [70, 150, 104, 176, 88].enumerated() {
    NSColor.white.setFill()
    NSBezierPath(roundedRect: NSRect(x: 372 + CGFloat(i) * 62, y: 668 - CGFloat(h) / 2, width: 32, height: CGFloat(h)), xRadius: 16, yRadius: 16).fill()
}
NSGraphicsContext.current!.flushGraphics()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
