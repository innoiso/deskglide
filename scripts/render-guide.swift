// Run from the repository root. Both clients animate these transparent layers locally.
// All coordinates use the 360 x 220 diagram, with the lens at the left of the handset.
import CoreGraphics
import Foundation
import ImageIO

let directory = URL(fileURLWithPath: "art/LiftGuide", isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let width = 1080
let height = 660
func color(_ rgb: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        red: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
        blue: CGFloat(rgb & 255) / 255, alpha: alpha)
}
func draw(_ file: String, _ paint: (CGContext) -> Void) throws {
    let c = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x: 0, y: CGFloat(height))
    c.scaleBy(x: 3, y: -3)
    c.setLineCap(.round)
    c.setLineJoin(.round)
    paint(c)
    let target = directory.appendingPathComponent(file + ".png")
    let dest = CGImageDestinationCreateWithURL(target as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, c.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(dest))
}
extension CGContext {
    func gradient(_ colors: [CGColor], _ a: CGPoint, _ b: CGPoint) {
        let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
        drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ fill: CGColor) {
        setFillColor(fill)
        addPath(
            CGPath(
                roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r,
                transform: nil))
        fillPath()
    }
    func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: CGColor) {
        setFillColor(fill)
        fillEllipse(in: CGRect(x: x, y: y, width: w, height: h))
    }
    func line(_ x: CGFloat, _ y: CGFloat, _ toX: CGFloat, _ toY: CGFloat, _ ink: CGColor, _ size: CGFloat) {
        setStrokeColor(ink)
        setLineWidth(size)
        move(to: CGPoint(x: x, y: y))
        addLine(to: CGPoint(x: toX, y: toY))
        strokePath()
    }
    func polygon(_ list: [(CGFloat, CGFloat)]) {
        beginPath()
        addLines(between: list.map { CGPoint(x: $0.0, y: $0.1) })
        closePath()
    }
}

try draw("glide-paper") { c in
    c.gradient([color(0x131F2D), color(0x213445)], .zero, CGPoint(x: 145, y: 220))
    for x in stride(from: 9, to: 360, by: 18) {
        for y in stride(from: 10, to: 140, by: 18) {
            c.oval(CGFloat(x), CGFloat(y), 1.2, 1.2, color(0x9DB9D8, 0.18))
        }
    }
    c.box(0, 142, 360, 80, 0, color(0x0D1823))
    c.saveGState()
    c.translateBy(x: 53, y: 141)
    c.concatenate(CGAffineTransform(a: 1, b: 0, c: -0.91, d: 1, tx: 0, ty: 0))
    c.box(0, 2.3, 306, 62, 6, color(0x556F86))
    c.box(0, 0, 306, 62, 6, color(0x9AB1C5))
    var seed = 143
    for row in 0..<8 {
        var x = 12
        while x < 289 {
            seed = (seed * 4051 + 1097) % 100003
            let size = min(294 - x, 5 + seed % 23)
            c.box(
                CGFloat(x), CGFloat(row * 6 + 8), CGFloat(size), 2.5, 1.2,
                color(0x526981, row % 3 == 0 ? 0.7 : 0.4))
            x += size + (seed % 6) + 3
        }
    }
    c.restoreGState()
}
// A smooth, low case is one example. Both supports sit clear of the camera beam.
try draw("glide-box") { c in
    c.oval(112, 152, 172, 32, color(0x0B1522, 0.16))
    c.box(124, 161, 131, 17, 6, color(0x0B1522, 0.24))
    c.saveGState()
    c.polygon([(239, 116), (269, 93), (269, 147), (247, 173), (239, 171)])
    c.clip()
    c.gradient(
        [color(0x488D91), color(0x24565E)], CGPoint(x: 246, y: 114), CGPoint(x: 270, y: 152))
    c.line(244, 136, 270, 106, color(0x103B47, 0.7), 2)
    c.line(244, 138, 270, 108, color(0x84DAD0, 0.4), 1)
    c.restoreGState()
    c.saveGState()
    c.translateBy(x: 145, y: 91)
    c.concatenate(CGAffineTransform(a: 1, b: 0, c: -0.82, d: 1, tx: 0, ty: 0))
    c.box(0, 0, 126, 29, 5, color(0xC0F5EA))
    c.box(1, 1, 124, 26, 4, color(0x86D3C6))
    c.box(7, 4, 112, 19, 4, color(0xA3DECF))
    c.restoreGState()
    c.saveGState()
    c.addPath(
        CGPath(
            roundedRect: CGRect(x: 124, y: 113, width: 126, height: 61),
            cornerWidth: 6, cornerHeight: 6, transform: nil))
    c.clip()
    c.gradient(
        [color(0x438985), color(0x9CDED2), color(0x6CC4BB), color(0x57A7A8), color(0x38777D)],
        CGPoint(x: 124, y: 125), CGPoint(x: 250, y: 130))
    c.box(124, 113, 126, 19, 0, color(0xB7F9E9, 0.26))
    c.line(125, 132, 249, 132, color(0x184955, 0.65), 2)
    c.line(125, 134, 249, 134, color(0xE9FFF2, 0.64), 1)
    c.line(129, 171, 244, 171, color(0x295E66, 0.40), 2)
    c.line(126, 116, 246, 116, color(0xD9FFF6, 0.54), 1)
    c.box(172, 125, 31, 18, 4, color(0x24565E, 0.48))
    c.box(173, 124, 29, 16, 3.5, color(0xCEF7E9))
    c.box(174, 126, 27, 13, 3, color(0x8CCBC4))
    c.line(179, 135, 196, 135, color(0x508B8C), 1.5)
    c.restoreGState()
}
try draw("glide-lid") { c in
    c.oval(111, 151, 178, 34, color(0x0B1522, 0.18))
    c.oval(122, 152, 149, 29, color(0x0B1522, 0.26))
    c.saveGState()
    c.move(to: CGPoint(x: 128, y: 113))
    c.addLine(to: CGPoint(x: 128, y: 163))
    c.addCurve(to: CGPoint(x: 260, y: 163), control1: CGPoint(x: 128, y: 181), control2: CGPoint(x: 260, y: 181))
    c.addLine(to: CGPoint(x: 260, y: 113))
    c.closePath()
    c.clip()
    c.gradient(
        [color(0x587DCD), color(0xB4CDFE), color(0x8BAFF1), color(0x5F85DB), color(0x334E8A)],
        CGPoint(x: 128, y: 140), CGPoint(x: 260, y: 140))
    for y in [121, 124, 126, 159, 162] {
        c.move(to: CGPoint(x: 128, y: y))
        c.addCurve(
            to: CGPoint(x: 260, y: y), control1: CGPoint(x: 128, y: y + 17), control2: CGPoint(x: 260, y: y + 17))
        c.setLineWidth(y == 124 ? 2.8 : 1)
        c.setStrokeColor(color(y == 124 || y == 159 ? 0x1F4586 : 0xDCEBFF, 0.38))
        c.strokePath()
    }
    c.restoreGState()
    c.oval(128, 100, 132, 26, color(0xD7E7FF))
    c.oval(129, 100, 130, 24, color(0x739AE8))
    c.oval(134, 101, 120, 22, color(0xB8D3FF))
    c.oval(137, 103, 114, 18, color(0x8EB3F4))
}
try draw("glide-beam") { c in
    c.saveGState()
    c.polygon([(73, 118), (88, 118), (119, 165), (43, 165)])
    c.clip()
    c.gradient(
        [color(0xE2FFB3, 0.96), color(0xC0FC7B, 0.52), color(0xCDFF98, 0.14)], CGPoint(x: 80, y: 119),
        CGPoint(x: 80, y: 165))
    c.restoreGState()
    c.oval(43, 157, 76, 16, color(0xC8FF7C, 0.64))
    c.oval(61, 162, 40, 5, color(0xF2FFDB, 0.72))
    c.line(73, 119, 43, 165, color(0xDFFFC0, 0.58), 0.8)
    c.line(88, 119, 119, 165, color(0xDFFFC0, 0.58), 0.8)
}
try draw("glide-phone") { c in
    // Lens barrel and LED remain beyond the support.
    c.box(66, 109, 30, 11, 4, color(0x070F17))
    c.box(68, 114, 26, 3, 1, color(0x8296AA))
    c.box(73, 118, 15, 2, 1, color(0xAEF394))
    c.box(102, 111, 10, 6, 2, color(0xFFF0B3))
    c.saveGState()
    c.move(to: CGPoint(x: 52, y: 95))
    c.addLine(to: CGPoint(x: 70, y: 69))
    c.addLine(to: CGPoint(x: 302, y: 65))
    c.addLine(to: CGPoint(x: 302, y: 76))
    c.addLine(to: CGPoint(x: 279, y: 112))
    c.addQuadCurve(to: CGPoint(x: 270, y: 115), control: CGPoint(x: 277, y: 115))
    c.addLine(to: CGPoint(x: 64, y: 115))
    c.addQuadCurve(to: CGPoint(x: 52, y: 109), control: CGPoint(x: 53, y: 115))
    c.closePath()
    c.clip()
    c.gradient(
        [color(0x7890A8), color(0xD3E0EE), color(0x8DA3B9), color(0xECF3FF), color(0x697D91)],
        CGPoint(x: 52, y: 100), CGPoint(x: 294, y: 100))
    c.box(109, 107, 34, 4, 2, color(0x405569))
    c.box(152, 107, 18, 4, 2, color(0x405569))
    c.box(175, 107, 18, 4, 2, color(0x405569))
    c.restoreGState()
    c.translateBy(x: 79, y: 58)
    c.concatenate(CGAffineTransform(a: 1, b: 0, c: -0.62, d: 1, tx: 0, ty: 0))
    c.box(-1, -1, 231, 47, 10, color(0xE0E9F6))
    c.box(0, 0, 229, 45, 10, color(0x05090E))
    c.box(5, 3, 219, 39, 8, color(0x152A38))
    c.box(8, 13, 4, 19, 2, color(0x020507))
    c.box(17, 6, 50, 15, 6, color(0xBFF478))
    c.box(17, 24, 50, 15, 6, color(0x9DBFFD))
    for x in stride(from: 80, through: 207, by: 10) {
        for y in [10, 17, 24, 31] {
            c.oval(CGFloat(x), CGFloat(y), 2, 2, color(0x89A6C5, 0.5))
        }
    }
    c.box(216, 15, 1.5, 15, 0.7, color(0xB7C3D2))
}
try draw("glide-gap") { c in
    let accent = color(0xC4FA82)
    for y: CGFloat in [115, 164] { c.line(300, y, 321, y, accent, 1.2) }
    c.line(314, 119, 314, 160, accent, 1.5)
    for x: CGFloat in [310, 318] {
        c.line(314, 119, x, 124, accent, 1.6)
        c.line(314, 160, x, 155, accent, 1.6)
    }
}
