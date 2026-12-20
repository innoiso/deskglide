import AppKit
import GlideCore
import GlideLink

extension NSColor {
    static let panel = NSColor(srgbRed: 0.103, green: 0.154, blue: 0.203, alpha: 1)
    static let coral = NSColor(srgbRed: 1, green: 0.58, blue: 0.53, alpha: 1)
    static let stopFill = NSColor(srgbRed: 0.24, green: 0.145, blue: 0.173, alpha: 1)
    static let base = NSColor(srgbRed: 0.045, green: 0.065, blue: 0.091, alpha: 1)
    static let canvas = NSColor(srgbRed: 0.072, green: 0.115, blue: 0.155, alpha: 1)
    static let lime = NSColor(srgbRed: 0.74, green: 0.965, blue: 0.45, alpha: 1)
    static let sky = NSColor(srgbRed: 0.61, green: 0.73, blue: 1, alpha: 1)
    static let subdued = NSColor(srgbRed: 0.66, green: 0.72, blue: 0.79, alpha: 1)
}

final class Preview: NSView {
    var position = Vector(500, 300)
    var dragging = false
    var action = ""
    var scroll = 0
    var ready = false
    var guide = false {
        didSet {
            guard guide != oldValue else { return }
            guideTime = ProcessInfo.processInfo.systemUptime
            timer?.invalidate()
            timer = nil
            if guide && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] timer in
                    guard let self else {
                        timer.invalidate()
                        return
                    }
                    if self.window?.occlusionState.contains(.visible) == true { self.needsDisplay = true }
                }
            }
            needsDisplay = true
        }
    }
    private var timer: Timer?
    private var guideTime = 0.0
    #if DEBUG
        var testGuideTime: Double?
    #endif
    private lazy var art: [NSImage] = {
        ["paper", "box", "beam", "phone", "gap", "lid"].compactMap { part -> NSImage? in
            let name = "glide-" + part
            if let url = Bundle.main.url(forResource: name, withExtension: "png") {
                return NSImage(contentsOf: url)
            }
            #if DEBUG
                let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                    .deletingLastPathComponent().deletingLastPathComponent()
                return NSImage(contentsOf: root.appendingPathComponent("art/LiftGuide/" + name + ".png"))
            #else
                return nil
            #endif
        }
    }()
    var hasGuideArt: Bool { art.count == 6 }
    var code: String? {
        didSet {
            guard oldValue != code else { return }
            qr = code.flatMap(Self.qrImage)
            needsDisplay = true
        }
    }
    private var qr: NSImage?
    override var isFlipped: Bool { true }

    private static func qrImage(_ value: String) -> NSImage? {
        guard let cg = PairingImage.generate(value) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    private func text(_ value: String, x: CGFloat, y: CGFloat, size: CGFloat, color: NSColor, heavy: Bool = false)
    {
        let attr: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: heavy ? .semibold : .regular),
            .foregroundColor: color,
        ]
        (value as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: attr)
    }

    private func drawGuide() {
        var seconds = timer == nil ? LiftPose.stillTime : ProcessInfo.processInfo.systemUptime - guideTime
        #if DEBUG
            if let testGuideTime { seconds = testGuideTime }
        #endif
        let pose = LiftPose(seconds: seconds)
        let width: CGFloat = 290
        let ratio = width / 360
        let area = NSRect(x: 14, y: 56, width: width, height: 220 * ratio)
        text("MOUSE SETUP", x: 27, y: 23, size: 11, color: .subdued, heavy: true)
        if hasGuideArt {
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: area, xRadius: 14, yRadius: 14).addClip()
            func layer(_ index: Int, _ x: Double = 0, _ y: Double = 0, alpha: Double = 1) {
                art[index].draw(
                    in: area.offsetBy(dx: x * ratio, dy: y * ratio), from: .zero,
                    operation: .sourceOver, fraction: alpha, respectFlipped: true, hints: nil)
            }
            layer(0)
            layer(pose.support == .box ? 1 : 5, pose.supportOffset + pose.glide)
            layer(2, pose.glide, alpha: pose.light)
            layer(3, pose.glide, pose.lift)
            layer(4, alpha: pose.light)
            NSGraphicsContext.restoreGraphicsState()
        }
        text("Start with a 2–3 cm gap", x: 61, y: 252, size: 15, color: .lime, heavy: true)
        let steps = [
            ("Choose a smooth support", "Anything stable that slides easily\ncan work, like a small box or lid."),
            ("Leave the lens clear", "Place the phone screen up. Keep\nthe lens and light over the edge."),
            (
                "Slide them together",
                "Slide both across a printed page.\nRaise the phone if it looks blurry."
            ),
        ]
        for (i, step) in steps.enumerated() {
            let y = CGFloat(28 + 95 * i)
            text("0\(i+1)", x: 322, y: y + 2, size: 14, color: i + 1 == pose.step ? .lime : .subdued, heavy: true)
            text(step.0, x: 350, y: y, size: 17, color: .white, heavy: true)
            for (j, line) in step.1.split(separator: "\n").enumerated() {
                text(String(line), x: 350, y: y + 25 + CGFloat(19 * j), size: 13.5, color: .subdued)
            }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.canvas.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 18, yRadius: 18).fill()
        if guide {
            drawGuide()
            return
        }
        if let qr {
            let r = NSRect(x: 26, y: 28, width: 260, height: 260)
            NSColor.white.setFill()
            NSBezierPath(roundedRect: r, xRadius: 15, yRadius: 15).fill()
            NSGraphicsContext.current?.imageInterpolation = .none
            qr.draw(
                in: r.insetBy(dx: 8, dy: 8), from: .zero, operation: .copy, fraction: 1, respectFlipped: true,
                hints: nil)
            text("ANDROID   /   IPHONE", x: 312, y: 51, size: 12, color: .lime, heavy: true)
            text("Scan in DeskGlide", x: 312, y: 79, size: 24, color: .white, heavy: true)
            text("1   Join the same Wi-Fi.", x: 312, y: 132, size: 16, color: .subdued)
            text("2   Tap Pair with Mac in either mode.", x: 312, y: 165, size: 16, color: .subdued)
            text("3   Point its camera at this code.", x: 312, y: 198, size: 16, color: .subdued)
            text("Allow Local Network if prompted.", x: 312, y: 247, size: 14, color: .sky)
            return
        }
        NSColor.subdued.withAlphaComponent(0.23).setFill()
        for i in stride(from: 18, to: Int(bounds.width) - 10, by: 18) {
            for j in stride(from: 44, to: Int(bounds.height) - 32, by: 18) {
                NSBezierPath(ovalIn: NSRect(x: CGFloat(i), y: CGFloat(j), width: 1.6, height: 1.6)).fill()
            }
        }
        text("ON-SCREEN PREVIEW", x: 18, y: 15, size: 11, color: .subdued, heavy: true)
        let x = 16 + (bounds.width - 52) * position.x / 1000
        let y = 38 + (bounds.height - 102) * position.y / 600
        NSColor.sky.withAlphaComponent(0.1).setFill()
        NSBezierPath(ovalIn: NSRect(x: dragging ? x - 29 : 105, y: dragging ? y - 29 : 81, width: 58, height: 58))
            .fill()
        NSColor.sky.setStroke()
        let target = NSBezierPath(
            ovalIn: NSRect(x: dragging ? x - 17 : 117, y: dragging ? y - 17 : 93, width: 34, height: 34))
        target.lineWidth = 1.4
        target.stroke()
        NSColor.sky.setFill()
        NSBezierPath(ovalIn: NSRect(x: dragging ? x - 3 : 131, y: dragging ? y - 3 : 107, width: 6, height: 6))
            .fill()
        let p = NSBezierPath()
        p.move(to: NSPoint(x: x, y: y))
        p.line(to: NSPoint(x: x + 8, y: y + 28))
        p.line(to: NSPoint(x: x + 13, y: y + 18))
        p.line(to: NSPoint(x: x + 25, y: y + 14))
        p.close()
        NSColor.black.setStroke()
        p.lineWidth = 3
        p.stroke()
        (dragging ? NSColor.white : .lime).setFill()
        p.fill()
        text(
            ready ? action : "Ready for a phone", x: 18, y: bounds.height - 33, size: 14, color: .white,
            heavy: true)
        if ready {
            text(
                String(format: "%03.0f, %03.0f    ·    Scroll %d", position.x, position.y, scroll),
                x: bounds.width - 214, y: bounds.height - 32, size: 13, color: .subdued)
        }
    }
}
