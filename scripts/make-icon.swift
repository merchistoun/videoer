// Renders Videoer's app icon (a video camera with a drawn stroke) to a
// 1024x1024 PNG. Usage: swift scripts/make-icon.swift <output.png>
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// macOS icon grid: 824pt rounded square centred on a 1024 canvas.
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)

// Soft drop shadow under the tile
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
NSColor(calibratedRed: 0.13, green: 0.16, blue: 0.32, alpha: 1).setFill()
tilePath.fill()
ctx.restoreGState()

// Background gradient: deep indigo to blue
NSGradient(colors: [
    NSColor(calibratedRed: 0.11, green: 0.13, blue: 0.30, alpha: 1),
    NSColor(calibratedRed: 0.22, green: 0.33, blue: 0.78, alpha: 1),
])!.draw(in: tilePath, angle: 90)

// Subtle top highlight
NSGraphicsContext.saveGraphicsState()
tilePath.addClip()
NSGradient(colors: [NSColor.white.withAlphaComponent(0.18), NSColor.white.withAlphaComponent(0)])!
    .draw(in: NSRect(x: tile.minX, y: tile.midY, width: tile.width, height: tile.height / 2), angle: -90)
NSGraphicsContext.restoreGraphicsState()

// Camera glyph (SF Symbol), white
let config = NSImage.SymbolConfiguration(pointSize: 400, weight: .semibold)
    .applying(.init(paletteColors: [.white]))
let camera = NSImage(systemSymbolName: "video.fill", accessibilityDescription: nil)!
    .withSymbolConfiguration(config)!
let camSize = camera.size
let camRect = NSRect(x: (size - camSize.width) / 2, y: 470, width: camSize.width, height: camSize.height)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 16, color: NSColor.black.withAlphaComponent(0.25).cgColor)
camera.draw(in: camRect)
ctx.restoreGState()

// A hand-drawn style stroke underneath: the on-screen drawing feature
let stroke = NSBezierPath()
stroke.move(to: NSPoint(x: 250, y: 330))
stroke.curve(to: NSPoint(x: 520, y: 330), controlPoint1: NSPoint(x: 320, y: 420), controlPoint2: NSPoint(x: 430, y: 230))
stroke.curve(to: NSPoint(x: 780, y: 360), controlPoint1: NSPoint(x: 610, y: 430), controlPoint2: NSPoint(x: 700, y: 260))
stroke.lineWidth = 46
stroke.lineCapStyle = .round
stroke.lineJoinStyle = .round
NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.30, alpha: 1).setStroke()
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 10, color: NSColor.black.withAlphaComponent(0.25).cgColor)
stroke.stroke()
ctx.restoreGState()

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
