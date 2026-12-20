// Render the DeskGlide cursor mark on Apple platforms. Run from the project root.
import CoreGraphics
import Foundation
import ImageIO

enum Shape { case square, round, mac }

func render(_ size: Int, _ path: String, _ shape: Shape) throws {
    let url = URL(fileURLWithPath: path)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let alpha: CGImageAlphaInfo = shape == .square ? .noneSkipLast : .premultipliedLast
    let c = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: alpha.rawValue)!
    c.translateBy(x: 0, y: CGFloat(size))
    c.scaleBy(x: CGFloat(size) / 108, y: -CGFloat(size) / 108)
    if shape == .round {
        c.addEllipse(in: CGRect(x: 0, y: 0, width: 108, height: 108))
        c.clip()
    }
    if shape == .mac {
        c.translateBy(x: 8, y: 8)
        c.scaleBy(x: 92 / 108, y: 92 / 108)
        let rect = CGRect(x: 0, y: 0, width: 108, height: 108)
        c.addPath(CGPath(roundedRect: rect, cornerWidth: 24, cornerHeight: 24, transform: nil))
        c.clip()
    }
    let gradient = CGGradient(
        colorsSpace: space,
        colors: [
            CGColor(red: 0.13, green: 0.20, blue: 0.265, alpha: 1),
            CGColor(red: 0.03, green: 0.06, blue: 0.085, alpha: 1),
        ] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 70, y: 108), options: .drawsAfterEndLocation)
    c.translateBy(x: 54, y: 54)
    c.scaleBy(x: 1.10, y: 1.10)
    c.translateBy(x: -54, y: -54)
    c.setLineJoin(.round)
    c.setLineWidth(2.5)
    func polygon(_ vertices: [CGPoint], _ color: CGColor) {
        c.setFillColor(color)
        c.setStrokeColor(color)
        c.addLines(between: vertices)
        c.closePath()
        c.drawPath(using: .fillStroke)
    }
    polygon(
        [.init(x: 31, y: 24), .init(x: 83, y: 54), .init(x: 58, y: 60), .init(x: 45, y: 82)],
        CGColor(red: 0.74, green: 0.965, blue: 0.45, alpha: 1))
    polygon(
        [.init(x: 60, y: 68), .init(x: 66, y: 64), .init(x: 79, y: 83), .init(x: 73, y: 87)],
        CGColor(red: 0.64, green: 0.73, blue: 1, alpha: 1))
    let writer = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(writer, c.makeImage()!, nil)
    guard CGImageDestinationFinalize(writer) else { throw CocoaError(.fileWriteUnknown) }
}

if CommandLine.arguments.contains("--mobile") {
    try render(1024, "ios/App/Assets.xcassets/AppIcon.appiconset/AppIcon.png", .square)
    for (dpi, size) in [("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)] {
        let res = "android/app/src/main/res/mipmap-\(dpi)/ic_launcher"
        try render(size, res + ".png", .square)
        try render(size, res + "_round.png", .round)
    }
} else {
    for n in [16, 32, 128, 256, 512] {
        let name = "build/DeskGlide.iconset/icon_\(n)x\(n)"
        try render(n, name + ".png", .mac)
        try render(n * 2, name + "@2x.png", .mac)
    }
}
