// Renders Ferah's app icon (1024×1024 PNG): a teal tile with three breeze strokes and a spark.
// Usage: swift scripts/make-icon.swift out.png
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

// Tile (macOS icon grid: 824pt body with ~185pt corners)
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: color(0x000000, 0.35))
ctx.addPath(tilePath)
ctx.setFillColor(color(0x0B5D6B))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(tilePath)
ctx.clip()
let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [color(0x3EE6B5), color(0x14A6A0), color(0x0B4F6E)] as CFArray,
                    locations: [0, 0.5, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 180, y: 924), end: CGPoint(x: 860, y: 100), options: [])
// soft light bloom
let bloom = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                       colors: [color(0xFFFFFF, 0.35), color(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(bloom, startCenter: CGPoint(x: 300, y: 820), startRadius: 0,
                       endCenter: CGPoint(x: 300, y: 820), endRadius: 520, options: [])
ctx.restoreGState()

// Breeze strokes: three swept lines, the top one curling into a spiral.
ctx.saveGState()
ctx.setLineCap(.round)
ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: color(0x053A44, 0.45))

func stroke(_ path: CGMutablePath, width: CGFloat, alpha: CGFloat) {
    ctx.addPath(path)
    ctx.setStrokeColor(color(0xFFFFFF, alpha))
    ctx.setLineWidth(width)
    ctx.strokePath()
}

let top = CGMutablePath()
top.move(to: CGPoint(x: 250, y: 610))
top.addCurve(to: CGPoint(x: 640, y: 640), control1: CGPoint(x: 380, y: 610), control2: CGPoint(x: 520, y: 700))
top.addCurve(to: CGPoint(x: 700, y: 520), control1: CGPoint(x: 740, y: 600), control2: CGPoint(x: 760, y: 520))
top.addCurve(to: CGPoint(x: 610, y: 560), control1: CGPoint(x: 650, y: 500), control2: CGPoint(x: 600, y: 520))
stroke(top, width: 64, alpha: 1)

let mid = CGMutablePath()
mid.move(to: CGPoint(x: 250, y: 470))
mid.addCurve(to: CGPoint(x: 780, y: 450), control1: CGPoint(x: 430, y: 470), control2: CGPoint(x: 600, y: 420))
stroke(mid, width: 56, alpha: 0.92)

let low = CGMutablePath()
low.move(to: CGPoint(x: 330, y: 335))
low.addCurve(to: CGPoint(x: 640, y: 340), control1: CGPoint(x: 440, y: 330), control2: CGPoint(x: 540, y: 300))
low.addCurve(to: CGPoint(x: 700, y: 400), control1: CGPoint(x: 690, y: 355), control2: CGPoint(x: 705, y: 380))
stroke(low, width: 48, alpha: 0.8)
ctx.restoreGState()

// Spark
func spark(at c: CGPoint, r: CGFloat) {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: c.x, y: c.y + r))
    p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + r * 0.18, y: c.y + r * 0.18))
    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x + r * 0.18, y: c.y - r * 0.18))
    p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - r * 0.18, y: c.y - r * 0.18))
    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x - r * 0.18, y: c.y + r * 0.18))
    ctx.addPath(p)
    ctx.setFillColor(color(0xFFFFFF))
    ctx.fillPath()
}
spark(at: CGPoint(x: 760, y: 760), r: 70)
spark(at: CGPoint(x: 845, y: 655), r: 30)

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
