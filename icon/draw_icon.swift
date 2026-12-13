// Draws the 1024px Mutify icon: usage `swift draw_icon.swift out.png`
import AppKit

let S: CGFloat = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
func c(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}

// Tile on Apple's 824px grid with a soft drop shadow.
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
NSGraphicsContext.saveGraphicsState()
let sh = NSShadow(); sh.shadowColor = c(0x000000, 0.35); sh.shadowBlurRadius = 30; sh.shadowOffset = .init(width: 0, height: -12); sh.set()
c(0x0B0F1A).setFill(); tilePath.fill()
NSGraphicsContext.restoreGraphicsState()
NSGradient(colors: [c(0x0E1A2B), c(0x103B3A), c(0x16A06A)], atLocations: [0, 0.55, 1], colorSpace: .sRGB)!
    .draw(in: tilePath, angle: -60)
// Glossy top highlight.
NSGraphicsContext.saveGraphicsState(); tilePath.addClip()
NSGradient(starting: c(0xFFFFFF, 0.16), ending: c(0xFFFFFF, 0))!.draw(in: NSRect(x: 100, y: 512, width: 824, height: 412), angle: -90)
NSGraphicsContext.restoreGraphicsState()

// Speaker: box + cone.
let white = c(0xF8FAFC)
let speaker = NSBezierPath()
speaker.move(to: .init(x: 270, y: 440)); speaker.line(to: .init(x: 370, y: 440))
speaker.line(to: .init(x: 500, y: 320)); speaker.line(to: .init(x: 500, y: 704))
speaker.line(to: .init(x: 370, y: 584)); speaker.line(to: .init(x: 270, y: 584)); speaker.close()
speaker.lineJoinStyle = .round; speaker.lineWidth = 36
white.setFill(); white.setStroke(); speaker.fill(); speaker.stroke()

// Two sound waves, faded: the sound being silenced.
for (r, a) in [(120.0, 0.85), (215.0, 0.5)] as [(CGFloat, CGFloat)] {
    let arc = NSBezierPath()
    arc.appendArc(withCenter: .init(x: 520, y: 512), radius: r, startAngle: -42, endAngle: 42)
    arc.lineWidth = 44; arc.lineCapStyle = .round
    c(0xF8FAFC, a).setStroke(); arc.stroke()
}

// Mute slash in coral, with a tile-colored gap so it reads cleanly over the speaker.
func slash(_ w: CGFloat, _ color: NSColor) {
    let p = NSBezierPath(); p.move(to: .init(x: 285, y: 765)); p.line(to: .init(x: 755, y: 260))
    p.lineWidth = w; p.lineCapStyle = .round; color.setStroke(); p.stroke()
}
NSGraphicsContext.saveGraphicsState(); tilePath.addClip(); slash(110, c(0x0F2C33)); NSGraphicsContext.restoreGraphicsState()
slash(62, c(0xFF5A5F))

NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
