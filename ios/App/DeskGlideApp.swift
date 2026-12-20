import AVFoundation
import GlideCamera
import GlideCore
import SwiftUI

@main
struct DeskGlideApp: App {
    @StateObject var model = Controller()
    @Environment(\.scenePhase) private var scene
    @State private var launched = false
    var body: some Scene {
        WindowGroup {
            Dashboard(model: model)
                .preferredColorScheme(.dark)
                .onChange(of: scene, initial: true) { _, phase in
                    if phase == .active {
                        model.active()
                        #if DEBUG
                            if !launched {
                                launched = true
                                let args = ProcessInfo.processInfo.arguments
                                if args.contains("--live-camera-test") {
                                    let lens: Lens = args.contains("--overhead") ? .overhead : .rear
                                    model.lens = lens
                                    model.begin(.trial(lens))
                                }
                            }
                        #endif
                    } else {
                        model.inactive(background: phase == .background)
                    }
                }
        }
    }
}

let lime = Color(red: 0.74, green: 0.97, blue: 0.45)
let sky = Color(red: 0.61, green: 0.73, blue: 1)
let base = Color(red: 0.045, green: 0.065, blue: 0.09)
let tile = Color(red: 0.105, green: 0.15, blue: 0.20)
let stopColor = Color(red: 1, green: 0.57, blue: 0.53)

struct KeyStyle: ButtonStyle {
    var fill: Color = tile
    var ink: Color = .white
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .lineLimit(1).minimumScaleFactor(0.72).foregroundStyle(ink)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(fill.opacity(configuration.isPressed ? 0.6 : 1), in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct Dashboard: View {
    @ObservedObject var model: Controller
    @State private var mouse = false
    @AppStorage("seenLiftGuide") private var seenGuide = false
    @State private var guide: Start?
    private enum Start: Int, Identifiable {
        case local, pair, fromTouch, replay
        var id: Int { rawValue }
    }

    private func startMouse(_ destination: Start) {
        if !seenGuide && model.lens == .rear {
            guide = destination
            return
        }
        mouse = true
        #if DEBUG && targetEnvironment(simulator)
            // Drive the actual first-use and return paths without presenting the camera prompt.
            if destination == .local && ProcessInfo.processInfo.arguments.contains("--layout-fixture") {
                model.state = .live
                model.usable = true
                return
            }
        #endif
        switch destination {
        case .pair: model.begin(.scan)
        case .local: model.begin(.tracking(model.lens))
        case .fromTouch: model.switchToMouse()
        case .replay: break
        }
    }

    @State private var settings = false
    @State private var setup = false
    @State private var practice = false
    @State private var lastScroll: CGFloat = 0
    @State private var showingReport = false
    private var busy: Bool { model.state != .idle }
    private var active: Bool { model.state == .live || model.state == .testing }
    private var scanning: Bool { model.state == .scanning || model.state == .pairing }

    var body: some View {
        GeometryReader { geometry in
            Group {
                if model.state == .trackpad {
                    TrackpadScreen(model: model) { startMouse(.fromTouch) }
                } else if mouse && model.state == .live {
                    MouseScreen(model: model) { mouse = false }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 9) {
                                Image(systemName: "cursorarrow").font(.title2.bold()).foregroundStyle(lime)
                                Text("DeskGlide").font(.title2.bold())
                                Spacer()
                                status
                            }.padding(.vertical, 7)
                            let available =
                                geometry.size.height - (scanning ? 276 : active ? 442 : setup ? 514 : 372)
                            if (model.state == .scanning || model.showLens) && model.cameraOn,
                                let session = model.capture?.session
                            {
                                LensView(session: session)
                                    .frame(height: max(202, available))
                                    .clipShape(RoundedRectangle(cornerRadius: 22))
                                    .overlay {
                                        if model.state == .scanning {
                                            Image(systemName: "viewfinder")
                                                .resizable().scaledToFit().padding(40).foregroundStyle(
                                                    lime.opacity(0.75))
                                        }
                                    }
                            } else {
                                PointerView(model: model)
                                    .frame(height: max(192, available))
                                    .allowsHitTesting(false)
                            }
                            Text(heading).font(.title2.bold()).padding(.top, 6)
                            Text(guidance).font(.subheadline).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            if active {
                                Text(model.detail).font(.footnote).foregroundStyle(.secondary)
                                Text(model.metrics).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            if !busy {
                                if setup {
                                    setupPanel
                                } else {
                                    Button {
                                        startMouse(.pair)
                                    } label: {
                                        Label("Pair with Mac", systemImage: "qrcode.viewfinder")
                                    }.buttonStyle(KeyStyle(fill: lime, ink: base))
                                        .accessibilityIdentifier("home.pair")
                                    HStack {
                                        Button {
                                            startMouse(.local)
                                        } label: {
                                            Label("Mouse mode", systemImage: "computermouse")
                                        }.buttonStyle(KeyStyle(fill: tile, ink: sky))
                                            .accessibilityIdentifier("home.mouse")
                                        Button {
                                            model.trackpad()
                                        } label: {
                                            Label("Trackpad", systemImage: "hand.draw")
                                        }.buttonStyle(KeyStyle(fill: tile, ink: sky))
                                            .accessibilityIdentifier("home.trackpad")
                                    }
                                    HStack {
                                        guideButton
                                        Button {
                                            setup = true
                                        } label: {
                                            Label("Setup & tests", systemImage: "slider.horizontal.3")
                                        }.accessibilityIdentifier("home.setup")
                                    }.buttonStyle(KeyStyle(fill: .clear, ink: .secondary))
                                    Text("Camera frames stay on this phone")
                                        .font(.footnote).foregroundStyle(.secondary)
                                        .frame(maxWidth: .infinity)
                                }
                                if model.settingsNeeded {
                                    Link(
                                        "Open camera settings",
                                        destination: URL(string: UIApplication.openSettingsURLString)!)
                                }
                            } else {
                                if active && model.sweep == .none {
                                    HStack {
                                        lamp
                                        Button(model.showLens ? "Cursor" : "Lens view") { model.showLens.toggle() }
                                        if model.state == .live {
                                            Button("Calibrate") {
                                                model.release()
                                                settings = true
                                            }
                                            .disabled(model.armed).opacity(model.armed ? 0.4 : 1)
                                        }
                                    }
                                }
                                if model.sweep != .none {
                                    HStack {
                                        Button("Cancel calibration") { model.sweep = .none }
                                        Button(model.sweep == .right ? "Next" : "Finish") { model.learn() }
                                            .buttonStyle(KeyStyle(fill: lime, ink: base))
                                    }
                                }
                            }
                        }
                        .padding(.bottom, 10)
                    }.scrollBounceBehavior(.basedOnSize)
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            if busy {
                                HStack {
                                    if model.state == .live && model.sweep == .none {
                                        Button("Mouse mode") {
                                            model.showLens = false
                                            mouse = true
                                        }
                                        .buttonStyle(KeyStyle(fill: lime, ink: base))
                                    }
                                    stopButton
                                }.padding(.vertical, 8).background(base)
                            }
                        }
                }
            }
            .padding(.horizontal, 16)
            .buttonStyle(KeyStyle())
        }
        .background(base.ignoresSafeArea())
        #if DEBUG && targetEnvironment(simulator)
            .onAppear {
                let flags = ProcessInfo.processInfo.arguments
                if flags.contains("--reset-layout") {
                    UserDefaults.standard.removeObject(forKey: "mouse.position")
                    UserDefaults.standard.removeObject(forKey: "mouse.height")
                    seenGuide = false
                }
            }
        #endif
        .onChange(of: model.state) { _, value in
            if value == .idle {
                mouse = false
                settings = false
                practice = false
            }
            if value == .live && model.paired { mouse = true }
            if value == .trackpad {
                mouse = false
                setup = false
            }
        }
        .onChange(of: model.armed) { _, value in if value { settings = false } }
        .onChange(of: model.report) { _, value in showingReport = value != nil }
        .alert("Camera results", isPresented: $showingReport) {
            Button("Done") { model.report = nil }
        } message: {
            Text(model.report ?? "")
        }
        .sheet(item: $guide) { destination in
            LiftGuide(continuing: destination != .replay) {
                seenGuide = true
                guide = nil
                if destination != .replay { startMouse(destination) }
            }
        }
        .sheet(isPresented: $settings) {
            NavigationStack {
                Form {
                    Section {
                        Text(String(format: "Speed  %.1f×", model.speed))
                        Slider(value: $model.speed, in: 0.2...4, step: 0.1)
                        Toggle("Reverse horizontal", isOn: $model.flipX)
                        Toggle("Reverse vertical", isOn: $model.flipY)
                        Toggle("Lift detection", isOn: $model.assist)
                    }
                    if model.state == .live {
                        Section {
                            Button("Reset drift while still") {
                                model.reset()
                                settings = false
                            }
                            Button("Learn axes with two 5 cm slides") {
                                model.learn()
                                settings = false
                            }
                            .disabled(!model.usable)
                            Button("Recenter preview") {
                                model.position = Vector(0.5, 0.5)
                                settings = false
                            }
                        }
                    }
                    Button("Restore default directions") { model.clearAxes() }
                }.navigationTitle("Pointer settings")
                    .toolbar { Button("Done") { settings = false } }
            }.presentationDetents([.medium, .large])
        }
    }
    private var guideButton: some View {
        Button {
            guide = .replay
        } label: {
            Label("Setup guide", systemImage: "play.circle")
        }.accessibilityIdentifier("setup.guide")
    }
    private var heading: String {
        switch model.state {
        case .idle:
            return setup ? "Camera setup" : model.settingsNeeded ? "Camera access is off" : "Slide to point"
        case .scanning: return "Scan the Mac code"
        case .pairing: return "Connecting to Mac…"
        case .testing: return "Camera check"
        case .live:
            return model.armed
                ? "Mac control on" : model.usable ? (model.paired ? "Mac preview" : "Tracking") : "Getting ready"
        default: return "DeskGlide"
        }
    }
    private var guidance: String {
        if model.state == .scanning {
            return "Choose Pair phone on your Mac. Keep both devices on the same Wi-Fi."
        }
        if setup && !busy && !model.settingsNeeded {
            return model.lens == .rear
                ? "Raise the phone 2–3 cm above a printed page with anything stable that slides easily. Go higher if it’s blurry."
                : "Slide the phone under a fixed, textured pattern. Keep the front lens clear."
        }
        return model.hint
    }
    @ViewBuilder private var setupPanel: some View {
        guideButton
        Picker("Tracking camera", selection: $model.lens) {
            Text("Rear · desk").tag(Lens.rear)
            Text("Front · overhead").tag(Lens.overhead)
        }.pickerStyle(.segmented)
        HStack {
            Button("Pointer settings") { settings = true }
            Button("10s test") {
                setup = false
                model.begin(.trial(model.lens))
            }
        }
        Button(practice ? "Hide buttons" : "Try buttons") {
            model.release()
            practice.toggle()
        }
        if practice {
            HStack {
                Button("Left click") { model.gesture(.left) }
                Button("Right click") { model.gesture(.right) }
            }
            HStack {
                Hold(title: "Hold drag", active: model.dragging) { held in
                    if held { model.gesture(.drag) } else { model.release() }
                }
                Text("↕ Scroll").font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 50)
                    .background(tile, in: RoundedRectangle(cornerRadius: 16))
                    .highPriorityGesture(
                        DragGesture(minimumDistance: 2).onChanged { v in
                            let d = min(80, max(-80, Int((lastScroll - v.translation.height).rounded())))
                            if d != 0 {
                                model.gesture(.scroll, scroll: d)
                                lastScroll = v.translation.height
                            }
                        }.onEnded { _ in lastScroll = 0 }
                    )
                    .accessibilityAdjustableAction { model.gesture(.scroll, scroll: $0 == .increment ? 40 : -40) }
                Hold(title: "Hold lift", active: model.paused) { model.lift($0) }
            }
        }
        HStack {
            Button("Done") {
                setup = false
                practice = false
                model.release()
            }
            Button("Start camera") {
                setup = false
                model.begin(.tracking(model.lens))
            }
            .buttonStyle(KeyStyle(fill: lime, ink: base))
        }
    }
    var status: some View {
        Text(
            model.armed
                ? "● Mac control"
                : model.cameraOn ? model.paired ? "● Camera on · Mac preview" : "● Camera on" : "● Camera off"
        )
        .font(.caption.weight(.medium)).foregroundStyle(
            model.armed ? stopColor : model.cameraOn ? lime : .secondary
        )
        .padding(.horizontal, 10).padding(.vertical, 8).background(tile, in: Capsule())
    }
    var lamp: some View {
        Button(model.flashlight ? "Light on" : "Flashlight") { model.light() }
            .buttonStyle(KeyStyle(fill: model.flashlight ? .yellow : tile, ink: model.flashlight ? base : .white))
            .disabled(!model.torchAvailable).opacity(model.torchAvailable ? 1 : 0.38)
    }
    var stopButton: some View {
        Button(model.paired && !mouse ? "Disconnect" : active ? "Stop" : "Cancel") {
            mouse = false
            model.stop()
        }
        .buttonStyle(KeyStyle(fill: stopColor.opacity(0.18), ink: stopColor))
    }
}

struct PointerView: View {
    @ObservedObject var model: Controller
    var body: some View {
        GeometryReader { geo in
            let pos = CGPoint(x: geo.size.width * model.position.x, y: geo.size.height * model.position.y)
            ZStack {
                RoundedRectangle(cornerRadius: 22).fill(Color(red: 0.071, green: 0.114, blue: 0.153))
                Canvas { context, size in
                    for x in stride(from: 18, to: Int(size.width) - 12, by: 18) {
                        for y in stride(from: 43, to: Int(size.height) - 35, by: 18) {
                            context.fill(
                                Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)),
                                with: .color(.white.opacity(0.16)))
                        }
                    }
                }
                Circle().stroke(sky, lineWidth: 1.5).frame(width: 36, height: 36)
                    .position(model.dragging ? pos : CGPoint(x: geo.size.width * 0.25, y: geo.size.height * 0.35))
                Image(systemName: "cursorarrow").font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(model.dragging ? .white : lime).position(pos)
                VStack {
                    Text(model.armed ? "MAC CONTROL" : model.paired ? "MAC PREVIEW" : "CURSOR PREVIEW").font(
                        .caption2.weight(.semibold)
                    ).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Spacer()
                    HStack {
                        Text(model.action).font(.subheadline.bold())
                        Spacer()
                        Text(String(format: "%03.0f / %03.0f", model.position.x * 1000, model.position.y * 1000))
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }.padding(16)
            }
        }.accessibilityElement(children: .combine)
    }
}

private struct Hold: View {
    let title: String
    let active: Bool
    let changed: (Bool) -> Void
    @GestureState private var held = false
    var body: some View {
        Text(title).font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 50)
            .background(active ? sky.opacity(0.5) : tile, in: RoundedRectangle(cornerRadius: 16))
            .highPriorityGesture(DragGesture(minimumDistance: 0).updating($held) { _, state, _ in state = true })
            .onChange(of: held) { _, v in changed(v) }
            .onDisappear { if held { changed(false) } }
            .accessibilityAction { changed(!active) }
    }
}

private struct LensView: UIViewRepresentable {
    let session: AVCaptureSession
    final class Lens: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    func makeUIView(context: Context) -> Lens {
        let v = Lens()
        v.preview.session = session
        v.preview.videoGravity = .resizeAspectFill
        return v
    }
    func updateUIView(_ view: Lens, context: Context) {}
    static func dismantleUIView(_ view: Lens, coordinator: ()) { view.preview.session = nil }
}
