// Renders the Fan Genius app icon: a white fan glyph on a glass disc over a blue squircle.
// Usage: swift render.swift <out.png> [size]
import AppKit

let out = CommandLine.arguments[1]
let px = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2])! : 1024
let s = CGFloat(px) / 1024

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
ctx.scaleBy(x: s, y: s)

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

// macOS icon grid: 824pt squircle centred on a 1024 canvas.
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
let squircle = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)

// Ground shadow
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = rgb(0x000000, 0.28); shadow.shadowBlurRadius = 28; shadow.shadowOffset = NSSize(width: 0, height: -12)
shadow.set()
rgb(0x1E6FE0).setFill(); squircle.fill()
NSGraphicsContext.restoreGraphicsState()

// Background: cool sky-to-deep-blue gradient with a soft top glow
NSGraphicsContext.saveGraphicsState()
squircle.addClip()
NSGradient(colors: [rgb(0x7FD3FF), rgb(0x2F8CF0), rgb(0x1452C8)], atLocations: [0, 0.55, 1], colorSpace: .sRGB)!
    .draw(in: tile, angle: -90)
NSGradient(colors: [rgb(0xFFFFFF, 0.35), rgb(0xFFFFFF, 0)])!
    .draw(fromCenter: NSPoint(x: 512, y: 900), radius: 0, toCenter: NSPoint(x: 512, y: 900), radius: 520, options: [])

// Glass disc
let disc = NSRect(x: 512 - 290, y: 512 - 290, width: 580, height: 580)
let discPath = NSBezierPath(ovalIn: disc)
NSGraphicsContext.saveGraphicsState()
let discShadow = NSShadow()
discShadow.shadowColor = rgb(0x0A2E7A, 0.35); discShadow.shadowBlurRadius = 40; discShadow.shadowOffset = NSSize(width: 0, height: -18)
discShadow.set()
rgb(0xFFFFFF, 0.14).setFill(); discPath.fill()
NSGraphicsContext.restoreGraphicsState()
NSGraphicsContext.saveGraphicsState()
discPath.addClip()
NSGradient(colors: [rgb(0xFFFFFF, 0.38), rgb(0xFFFFFF, 0.10), rgb(0xFFFFFF, 0.04)], atLocations: [0, 0.5, 1], colorSpace: .sRGB)!
    .draw(in: disc, angle: -90)
// Caustic: light gathering along the bottom inside edge
NSGradient(colors: [rgb(0xBFF0FF, 0), rgb(0xBFF0FF, 0.35)])!
    .draw(fromCenter: NSPoint(x: 512, y: 560), radius: 230, toCenter: NSPoint(x: 512, y: 560), radius: 330, options: [])
NSGraphicsContext.restoreGraphicsState()
// Rim light: bright at top, fading down
NSGraphicsContext.saveGraphicsState()
let rim = NSBezierPath(ovalIn: disc.insetBy(dx: 2, dy: 2)); rim.lineWidth = 4
let rimRing = rim.copy() as! NSBezierPath
ctx.saveGState()
rimRing.setClip()
ctx.restoreGState()
ctx.addPath(rim.cgPath); ctx.setLineWidth(4); ctx.replacePathWithStrokedPath(); ctx.clip()
NSGradient(colors: [rgb(0xFFFFFF, 0.95), rgb(0xFFFFFF, 0.25), rgb(0xFFFFFF, 0.6)], atLocations: [0, 0.6, 1], colorSpace: .sRGB)!
    .draw(in: disc, angle: -90)
NSGraphicsContext.restoreGraphicsState()

// Fan glyph
let config = NSImage.SymbolConfiguration(pointSize: 330, weight: .semibold)
    .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
let glyph = NSImage(systemSymbolName: "fan.fill", accessibilityDescription: nil)!.withSymbolConfiguration(config)!
let g = glyph.size
NSGraphicsContext.saveGraphicsState()
let glyphShadow = NSShadow()
glyphShadow.shadowColor = rgb(0x0A3A9A, 0.40); glyphShadow.shadowBlurRadius = 18; glyphShadow.shadowOffset = NSSize(width: 0, height: -8)
glyphShadow.set()
glyph.draw(in: NSRect(x: 512 - g.width / 2, y: 512 - g.height / 2, width: g.width, height: g.height))
NSGraphicsContext.restoreGraphicsState()

// Tile specular sheen and hairline edge
NSGradient(colors: [rgb(0xFFFFFF, 0.18), rgb(0xFFFFFF, 0)])!
    .draw(in: NSRect(x: 100, y: 560, width: 824, height: 364), angle: -90)
NSGraphicsContext.restoreGraphicsState()
let edge = NSBezierPath(roundedRect: tile.insetBy(dx: 1.5, dy: 1.5), xRadius: 184, yRadius: 184)
edge.lineWidth = 3
rgb(0xFFFFFF, 0.28).setStroke(); edge.stroke()

try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
