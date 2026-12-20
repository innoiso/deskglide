import GlideCore
import SwiftUI

struct TrackpadScreen: View {
    @ObservedObject var model: Controller
    let toMouse: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Trackpad").font(.title2.bold())
                Spacer()
                Text("●  Camera off").font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(tile, in: Capsule())
            }.padding(.top, 8)
            ZStack {
                if model.paired {
                    RoundedRectangle(cornerRadius: 22).fill(Color(red: 0.071, green: 0.114, blue: 0.153))
                    Canvas { context, size in
                        for x in stride(from: 18, to: Int(size.width) - 12, by: 18) {
                            for y in stride(from: 48, to: Int(size.height) - 36, by: 18) {
                                context.fill(
                                    Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)),
                                    with: .color(.white.opacity(0.16)))
                            }
                        }
                    }
                    VStack(alignment: .leading) {
                        Text(model.armed ? "●  MAC CONTROL" : "●  MAC PREVIEW")
                            .font(.caption.weight(.semibold)).foregroundStyle(model.armed ? stopColor : lime)
                        Spacer()
                        Text(model.action).font(.subheadline.bold())
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
                } else {
                    PointerView(model: model)
                }
                TouchInput(model: model, armed: model.armed)
            }.clipShape(RoundedRectangle(cornerRadius: 22))
            VStack(alignment: .leading, spacing: 9) {
                tip("1", "Slide to move · Tap to click · Hold to drag")
                tip("2", "Swipe to scroll · Tap to right-click")
            }.padding(.vertical, 2)
            HStack {
                if model.paired {
                    Button("Mouse mode", action: toMouse).accessibilityIdentifier("trackpad.mouse")
                } else {
                    Button {
                        model.pairTrackpad()
                    } label: {
                        Label("Pair with Mac", systemImage: "qrcode.viewfinder")
                    }.buttonStyle(KeyStyle(fill: lime, ink: base))
                        .accessibilityIdentifier("trackpad.pair")
                }
                Button(model.paired ? "Disconnect" : "Done") { model.stop() }
                    .buttonStyle(
                        KeyStyle(
                            fill: model.paired ? stopColor.opacity(0.18) : tile,
                            ink: model.paired ? stopColor : .white)
                    )
                    .accessibilityIdentifier("trackpad.stop")
            }.padding(.bottom, 8)
        }
    }
    private func tip(_ n: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Text(n == "1" ? "1 finger" : "2 fingers")
                .foregroundStyle(n == "1" ? lime : sky).fontWeight(.semibold)
                .frame(width: 62, alignment: .leading)
            Text(text).foregroundStyle(.secondary)
        }.font(.footnote).lineLimit(2).minimumScaleFactor(0.85)
    }
}

private struct TouchInput: UIViewRepresentable {
    let model: Controller
    let armed: Bool
    func makeUIView(context: Context) -> TouchSurface { TouchSurface(model) }
    func updateUIView(_ view: TouchSurface, context: Context) { view.authorize(armed) }
    static func dismantleUIView(_ view: TouchSurface, coordinator: ()) { view.cancel() }
}

final class TouchSurface: UIView {
    private var pad = Trackpad()
    private var timer: Timer?
    private var contacts = Set<UITouch>()
    private var points: [CGPoint] = []
    private var blocked = false
    private var control: Bool
    private let model: Controller
    private var time: Int64 { Int64(ProcessInfo.processInfo.systemUptime * 1000) }

    init(_ model: Controller) {
        self.model = model
        control = model.armed
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        isOpaque = false
        backgroundColor = .clear
        accessibilityIdentifier = "trackpad.surface"
        isAccessibilityElement = true
        accessibilityLabel = "Trackpad"
        accessibilityHint = "Slide to move, tap to click, hold to drag. Use two fingers to scroll or right-click."
        accessibilityTraits = .allowsDirectInteraction
    }
    required init?(coder: NSCoder) { fatalError("Use init(model)") }

    func authorize(_ armed: Bool) {
        guard control != armed else { return }
        cancel()
        control = armed
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        blocked = !contacts.isEmpty
        points.removeAll()
        setNeedsDisplay()
        _ = pad.update(-1, at: time)
        model.release()
    }

    private func sample() {
        authorize(model.armed)
        guard !blocked, model.state == .trackpad else { return }
        points = contacts.prefix(2).map { $0.location(in: self) }
        setNeedsDisplay()
        let sum = points.reduce(Vector.zero) { $0 + Vector($1.x, $1.y) }
        let center = sum * (1 / Double(max(1, points.count)))
        if let (action, delta) = pad.update(contacts.count, center: center, at: time) {
            if action == .drag || action == .left || action == .right {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
            model.touch(action, delta: delta)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if contacts.isEmpty { blocked = false }
        contacts.formUnion(touches)
        sample()
        timer?.invalidate()
        if contacts.count == 1 && !blocked {
            timer = Timer.scheduledTimer(withTimeInterval: Double(Trackpad.holdMS + 5) / 1000, repeats: false) {
                [weak self] _ in self?.sample()
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { sample() }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        timer?.invalidate()
        sample()
        contacts.subtract(touches)
        sample()
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        contacts.subtract(touches)
        cancel()
    }

    override func draw(_ rect: CGRect) {
        let accent = points.count == 2 ? UIColor(sky) : UIColor(lime)
        for point in points {
            let path = UIBezierPath(ovalIn: CGRect(x: point.x - 25, y: point.y - 25, width: 50, height: 50))
            accent.withAlphaComponent(0.16).setFill()
            path.fill()
            accent.setStroke()
            path.lineWidth = 1.5
            path.stroke()
        }
    }
}
