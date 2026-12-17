import AppKit
import CoreGraphics

// Draws the Photo Cleanup app icon: a stack of photo cards, the front one
// tilted as if being swiped, with "delete" and "keep" badges.
//
// Usage: swift tools/make_icon.swift <light|dark|tinted> <output.png>
//   light  – the regular icon, opaque gradient background
//   dark   – transparent background; iOS puts its own dark backdrop behind it
//   tinted – grayscale on black; iOS colors it by brightness with the user's tint

let args = CommandLine.arguments
let style = args.count > 1 ? args[1] : "light"
let out = args.count > 2 ? args[2] : "AppIcon.png"
let size: CGFloat = 1024

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func gray(_ w: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: w, green: w, blue: w, alpha: a)
}

struct Palette {
    var background: [CGColor]?      // nil = transparent
    var glow: CGColor?
    var backCard: CGColor
    var cardFrame: [CGColor]        // one color, or a gradient
    var sky: [CGColor]
    var sun: CGColor
    var mountain: CGColor
    var hill: CGColor
    var badge: CGColor
    var deleteGlyph: CGColor
    var keepGlyph: CGColor
    var shadow: CGColor
    var badgeShadow: CGColor
}

let palettes: [String: Palette] = [
    "light": Palette(
        background: [rgb(0xFF5A92), rgb(0xFF7A59), rgb(0xFFB547)],
        glow: gray(1, 0.35),
        backCard: gray(1, 0.55),
        cardFrame: [gray(1)],
        sky: [rgb(0x8FD3FF), rgb(0xC9ECFF)],
        sun: rgb(0xFFD23F),
        mountain: rgb(0x4FBF8A),
        hill: rgb(0x2E9E6B),
        badge: gray(1),
        deleteGlyph: rgb(0xFF3B5C),
        keepGlyph: rgb(0x2FCB6E),
        shadow: rgb(0x6B1030, 0.38),
        badgeShadow: rgb(0x5A0F2A, 0.35)
    ),
    "dark": Palette(
        background: nil,
        glow: nil,
        backCard: gray(1, 0.16),
        cardFrame: [rgb(0xFF5A92), rgb(0xFF7A59), rgb(0xFFB547)],
        sky: [rgb(0x2C4A7C), rgb(0x4F7DB8)],
        sun: rgb(0xFFC93C),
        mountain: rgb(0x3FA578),
        hill: rgb(0x23774F),
        badge: rgb(0x2C2C2E),
        deleteGlyph: rgb(0xFF4D6A),
        keepGlyph: rgb(0x34D27A),
        shadow: gray(0, 0.5),
        badgeShadow: gray(0, 0.5)
    ),
    "tinted": Palette(
        background: [gray(0)],
        glow: nil,
        backCard: gray(1, 0.22),
        cardFrame: [gray(1)],
        sky: [gray(0.32), gray(0.48)],
        sun: gray(1),
        mountain: gray(0.78),
        hill: gray(0.62),
        badge: gray(0.26),
        deleteGlyph: gray(1),
        keepGlyph: gray(1),
        shadow: gray(0, 0.6),
        badgeShadow: gray(0, 0.6)
    ),
]

guard let p = palettes[style] else {
    fatalError("Unknown style \(style); use light, dark or tinted")
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
// The light and tinted icons must be opaque; the dark one keeps transparency.
let alphaInfo: CGImageAlphaInfo = p.background == nil ? .premultipliedLast : .noneSkipLast
let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8,
                    bytesPerRow: 0, space: space, bitmapInfo: alphaInfo.rawValue)!
ctx.clear(CGRect(x: 0, y: 0, width: size, height: size))

// Flip so y grows downward, like a design tool.
ctx.translateBy(x: 0, y: size)
ctx.scaleBy(x: 1, y: -1)

func linear(_ colors: [CGColor], from: CGPoint, to: CGPoint) {
    if colors.count == 1 {
        ctx.setFillColor(colors[0])
        ctx.fill(CGRect(x: -2000, y: -2000, width: 4000, height: 4000))
        return
    }
    let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
    ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

// Background
if let background = p.background {
    linear(background, from: CGPoint(x: 0, y: 0), to: CGPoint(x: size, y: size))
}

// Soft glow behind the cards
if let glow = p.glow {
    let g = CGGradient(colorsSpace: space, colors: [glow, gray(1, 0)] as CFArray, locations: nil)!
    ctx.drawRadialGradient(g, startCenter: CGPoint(x: 512, y: 470), startRadius: 0,
                           endCenter: CGPoint(x: 512, y: 470), endRadius: 520, options: [])
}

let cardW: CGFloat = 500, cardH: CGFloat = 620, radius: CGFloat = 64
let cardRect = CGRect(x: -cardW / 2, y: -cardH / 2, width: cardW, height: cardH)

func withCard(center: CGPoint, angle: CGFloat, _ body: () -> Void) {
    ctx.saveGState()
    ctx.translateBy(x: center.x, y: center.y)
    ctx.rotate(by: angle * .pi / 180)
    body()
    ctx.restoreGState()
}

func cardPath(_ r: CGRect = cardRect, _ rad: CGFloat = radius) -> CGPath {
    CGPath(roundedRect: r, cornerWidth: rad, cornerHeight: rad, transform: nil)
}

// Back card
withCard(center: CGPoint(x: 470, y: 520), angle: -11) {
    ctx.setShadow(offset: CGSize(width: 0, height: 18), blur: 40, color: p.shadow.copy(alpha: p.shadow.alpha * 0.8))
    ctx.addPath(cardPath())
    ctx.setFillColor(p.backCard)
    ctx.fillPath()
}

// Front card (tilted right, mid-swipe)
withCard(center: CGPoint(x: 548, y: 500), angle: 9) {
    // Shadow, drawn with a solid fill underneath the frame
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 26), blur: 50, color: p.shadow)
    ctx.addPath(cardPath())
    ctx.setFillColor(p.cardFrame[0])
    ctx.fillPath()
    ctx.restoreGState()

    // Frame
    ctx.saveGState()
    ctx.addPath(cardPath())
    ctx.clip()
    linear(p.cardFrame, from: CGPoint(x: cardRect.minX, y: cardRect.minY),
           to: CGPoint(x: cardRect.maxX, y: cardRect.maxY))
    ctx.restoreGState()

    // Photo inside the card
    let inset: CGFloat = 34
    let photo = cardRect.insetBy(dx: inset, dy: inset)
    ctx.saveGState()
    ctx.addPath(cardPath(photo, radius - inset * 0.6))
    ctx.clip()

    linear(p.sky, from: CGPoint(x: 0, y: photo.minY), to: CGPoint(x: 0, y: photo.maxY))

    ctx.setFillColor(p.sun)
    ctx.fillEllipse(in: CGRect(x: photo.maxX - 170, y: photo.minY + 70, width: 104, height: 104))

    ctx.beginPath()
    ctx.move(to: CGPoint(x: photo.minX, y: photo.maxY))
    ctx.addLine(to: CGPoint(x: photo.minX, y: photo.minY + 330))
    ctx.addLine(to: CGPoint(x: photo.minX + 150, y: photo.minY + 210))
    ctx.addLine(to: CGPoint(x: photo.minX + 300, y: photo.minY + 350))
    ctx.addLine(to: CGPoint(x: photo.maxX, y: photo.minY + 260))
    ctx.addLine(to: CGPoint(x: photo.maxX, y: photo.maxY))
    ctx.closePath()
    ctx.setFillColor(p.mountain)
    ctx.fillPath()

    ctx.beginPath()
    ctx.move(to: CGPoint(x: photo.minX, y: photo.maxY))
    ctx.addLine(to: CGPoint(x: photo.minX, y: photo.minY + 420))
    ctx.addQuadCurve(to: CGPoint(x: photo.maxX, y: photo.minY + 380),
                     control: CGPoint(x: photo.midX + 20, y: photo.minY + 300))
    ctx.addLine(to: CGPoint(x: photo.maxX, y: photo.maxY))
    ctx.closePath()
    ctx.setFillColor(p.hill)
    ctx.fillPath()
    ctx.restoreGState()
}

// Badges: delete (left) and keep (right)
func badge(center: CGPoint, color: CGColor, drawGlyph: () -> Void) {
    let r: CGFloat = 92
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 14), blur: 30, color: p.badgeShadow)
    ctx.setFillColor(p.badge)
    ctx.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
    ctx.restoreGState()
    ctx.saveGState()
    ctx.translateBy(x: center.x, y: center.y)
    ctx.setFillColor(color)
    ctx.setStrokeColor(color)
    drawGlyph()
    ctx.restoreGState()
}

// X for delete
badge(center: CGPoint(x: 250, y: 815), color: p.deleteGlyph) {
    ctx.setLineWidth(30)
    ctx.setLineCap(.round)
    let d: CGFloat = 36
    ctx.move(to: CGPoint(x: -d, y: -d)); ctx.addLine(to: CGPoint(x: d, y: d))
    ctx.move(to: CGPoint(x: d, y: -d)); ctx.addLine(to: CGPoint(x: -d, y: d))
    ctx.strokePath()
}

// Heart for keep
badge(center: CGPoint(x: 774, y: 815), color: p.keepGlyph) {
    let s: CGFloat = 2.3
    ctx.scaleBy(x: s, y: s)
    ctx.translateBy(x: 0, y: 2)
    ctx.beginPath()
    ctx.move(to: CGPoint(x: 0, y: 18))
    ctx.addCurve(to: CGPoint(x: -22, y: -8), control1: CGPoint(x: -10, y: 10), control2: CGPoint(x: -22, y: 2))
    ctx.addCurve(to: CGPoint(x: 0, y: -12), control1: CGPoint(x: -22, y: -22), control2: CGPoint(x: -6, y: -24))
    ctx.addCurve(to: CGPoint(x: 22, y: -8), control1: CGPoint(x: 6, y: -24), control2: CGPoint(x: 22, y: -22))
    ctx.addCurve(to: CGPoint(x: 0, y: 18), control1: CGPoint(x: 22, y: 2), control2: CGPoint(x: 10, y: 10))
    ctx.closePath()
    ctx.fillPath()
}

let image = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("wrote \(style) icon to \(out)")
