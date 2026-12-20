import AVFoundation
import GlideCamera
import GlideCore
import GlideLink
import Network
import SwiftUI

final class Controller: ObservableObject {
    enum State { case idle, asking, starting, scanning, pairing, live, trackpad, switching, testing, stopping }
    enum Sweep { case none, right, away }
    @Published var state = State.idle
    @Published var lens = Lens.rear {
        didSet {
            defaults.set(lens.rawValue, forKey: "lens")
            loadAxes()
        }
    }
    @Published var position = Vector(0.5, 0.5)
    @Published var dragging = false
    @Published var paused = false
    @Published var flashlight = false
    @Published var cameraOn = false
    @Published var armed = false
    @Published var paired = false
    @Published var metrics = "No frames yet"
    @Published var detail = "On-device processing · No images saved"
    @Published var hint = "Slide your phone like a mouse, or choose Trackpad to point with a finger."
    @Published var action = "Preview only"
    @Published var report: String?
    @Published var settingsNeeded = false
    @Published var sweep = Sweep.none
    @Published var speed = 1.0 {
        didSet {
            mapping.sensitivity = speed
            defaults.set(speed, forKey: "speed")
        }
    }
    @Published var assist = true {
        didSet {
            capture?.assist(assist)
            defaults.set(assist, forKey: "assist")
        }
    }
    @Published var flipX = false {
        didSet {
            mapping.reverseX = flipX
            defaults.set(flipX, forKey: axisKey + ".reverseX")
        }
    }
    @Published var flipY = false {
        didSet {
            mapping.reverseY = flipY
            defaults.set(flipY, forKey: axisKey + ".reverseY")
        }
    }
    @Published var torchAvailable = false
    @Published var showLens = false
    @Published var usable = false
    private(set) var capture: Capture?
    private var channel: Channel<Ticket>?
    private var pairing: Pairing?
    private var mapping = PointerMapping(lens: .rear)
    private var run = UUID()
    private var ticket: UInt64 = 0
    private var sequence: UInt64 = 0
    private var samples = 0
    private var wantsTrackpad = false
    private var switchingUntil = 0.0
    private var lastTicket = 0.0
    private var lastFrame = 0.0
    private var refreshed = 0.0
    private var right = Vector.zero, away = Vector.zero
    private var scrollTotal = 0
    private var stoppingMessage = "Camera stopped"
    private var pending: CaptureMode?
    private var isActive = true
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    private var axisKey: String { "axes." + lens.rawValue }
    private let defaults: UserDefaults
    private let requestAccess: (@escaping (Access) -> Void) -> Void
    init(
        defaults: UserDefaults = .standard,
        requestAccess: @escaping (@escaping (Access) -> Void) -> Void = CameraAccess.request
    ) {
        self.requestAccess = requestAccess
        self.defaults = defaults
        lens = Lens(rawValue: defaults.string(forKey: "lens") ?? "") == .overhead ? .overhead : .rear
        speed = min(4, max(0.2, defaults.object(forKey: "speed") as? Double ?? 1))
        assist = defaults.object(forKey: "assist") as? Bool ?? true
        loadAxes()
    }

    private func loadAxes() {
        mapping = PointerMapping(lens: lens)
        if let values = defaults.array(forKey: axisKey) as? [Double], values.count == 4 {
            mapping.learn(right: Vector(values[0], values[1]), away: Vector(values[2], values[3]))
        }
        mapping.sensitivity = speed
        flipX = defaults.bool(forKey: axisKey + ".reverseX")
        flipY = defaults.bool(forKey: axisKey + ".reverseY")
    }

    func clearAxes() {
        release()
        defaults.removeObject(forKey: axisKey)
        flipX = false
        flipY = false
        loadAxes()
        action = "Default directions"
    }

    func inactive(background: Bool) {
        isActive = false
        if background || state == .trackpad || state == .switching || state == .live || state == .scanning
            || state == .testing || state == .starting
        {
            if state != .idle { stop("Paused by iOS. Start again when ready.") }
        }
    }

    func active() {
        isActive = true
        if paired && wantsTrackpad && state == .pairing { enterTrackpad() }
        if let mode = pending {
            pending = nil
            open(mode)
        }
    }

    func begin(_ mode: CaptureMode, forTrackpad: Bool = false) {
        guard state == .idle, isActive else { return }
        wantsTrackpad = forTrackpad
        release()
        state = .asking
        report = nil
        settingsNeeded = false
        hint = "Waiting for camera access…"
        run = UUID()
        let id = run
        requestAccess { [weak self] access in
            guard let self, self.run == id else { return }
            if access == .granted {
                if self.isActive && UIApplication.shared.applicationState == .active {
                    self.open(mode)
                } else {
                    self.pending = mode
                }
            } else {
                self.state = .idle
                self.settingsNeeded = access == .denied
                self.hint =
                    access == .restricted
                    ? "Camera restricted by device policy." : "Camera denied. Allow access in Settings."
            }
        }
    }

    /// Local practice has no camera permission dependency. Paired use only scans the code.
    func trackpad() {
        guard isActive, state == .idle || state == .live else { return }
        release()
        if let capture {
            state = .switching
            send(.pause)
            switchingUntil = now + 4
            hint = "Closing camera…"
            capture.stop()
            return
        }
        enterTrackpad()
    }

    private func enterTrackpad() {
        guard capture == nil, isActive else { return }
        wantsTrackpad = true
        switchingUntil = 0
        settingsNeeded = false
        paused = false
        usable = false
        sweep = .none
        report = nil
        position = Vector(0.5, 0.5)
        scrollTotal = 0
        action = paired ? "Mac preview" : "Try a gesture"
        state = .trackpad
        UIApplication.shared.isIdleTimerDisabled = true
        sendTouch(.zero)
    }

    func pairTrackpad() {
        guard state == .trackpad && !paired else { return }
        stop()
        begin(.scan, forTrackpad: true)
    }

    func switchToMouse() {
        guard state == .trackpad, isActive else { return }
        release()
        wantsTrackpad = false
        if paired {
            // Permission was granted for the QR scan. Keep the receiver paused
            // while the lens starts, then rely solely on real camera callbacks.
            switchingUntil = now + 4
            sendTouch(.zero, paused: true)
            open(.tracking(lens))
        } else {
            stop()
            begin(.tracking(lens))
        }
    }

    func touch(_ kind: Action, delta: Vector = .zero) {
        guard state == .trackpad, isActive else { return }
        switch kind {
        case .frame:
            let movement = delta.limited(to: 96)
            movePreview(movement)
            sendTouch(movement)
        case .up: release()
        case .scroll: gesture(.scroll, scroll: Int(min(80, max(-80, delta.y))))
        case .left, .right, .drag: gesture(kind)
        case .pause: break
        }
    }

    private func sendTouch(_ delta: Vector, paused: Bool = false) {
        guard paired, ticket > 0 else { return }
        samples += 1
        send(.frame, delta, issue: paused ? FlowIssue.paused.rawValue : 0, count: samples, touch: true)
    }

    private func open(_ mode: CaptureMode) {
        let c = Capture(mode)
        capture = c
        state = .starting
        sweep = .none
        showLens = false
        paused = false
        usable = false
        flashlight = false
        cameraOn = false
        torchAvailable = false
        position = Vector(0.5, 0.5)
        loadAxes()
        metrics = "Waiting for frames"
        hint = mode == .scan ? "Scan the code shown on your Mac." : "Starting camera…"
        detail = "Camera active only in the foreground"
        UIApplication.shared.isIdleTimerDisabled = true
        c.started = { [weak self, weak c] info in
            guard let self, let c, self.capture === c, self.state != .stopping, self.state != .switching else {
                return
            }
            self.cameraOn = true
            self.torchAvailable = info.flashlight
            switch mode {
            case .scan: self.state = .scanning
            case .trial: self.state = .testing
            case .tracking: self.state = .live
            }
            let focus = info.minimumFocusMM.map { " · \($0) mm min" } ?? ""
            self.detail = info.model + focus + (info.motionAvailable ? " · IMU" : "")
        }
        c.flashlightChanged = { [weak self, weak c] value, message in
            guard let self, let c, self.capture === c else { return }
            self.flashlight = value
            if let message { self.hint = message }
        }
        c.sampled = { [weak self, weak c] reading in
            guard let self, let c, self.capture === c else { return }
            self.receive(reading)
        }
        c.scanned = { [weak self, weak c] text in
            guard let self, let c, self.capture === c, self.state == .scanning,
                let key = Pairing(code: text)
            else { return false }
            self.pairing = key
            self.state = .pairing
            self.hint = "Connecting to the Mac…"
            return true
        }
        c.finished = { [weak self, weak c] result in
            guard let self, let c, self.capture === c else { return }
            self.finish(mode, result)
        }
        c.assist(assist)
        c.start()
    }

    private func finish(_ mode: CaptureMode, _ result: TrialReport) {
        let requestedStop = state == .stopping
        capture = nil
        cameraOn = false
        flashlight = false
        torchAvailable = false
        usable = false
        showLens = false
        if state == .switching, result.error == nil, result.stopped, isActive {
            enterTrackpad()
            return
        }
        if let offer = pairing, mode == .scan, result.error == nil, !requestedStop, result.stopped {
            pairing = nil
            openLink(NWConnection(to: offer.endpoint, using: offer.parameters()), touch: wantsTrackpad)
            return
        }
        closeLink()
        state = .idle
        hint = result.error ?? (requestedStop ? stoppingMessage : "Camera released")
        if !result.stopped { hint = "Check the camera indicator. Release unconfirmed." }
        detail = "On-device processing · No images saved"
        UIApplication.shared.isIdleTimerDisabled = false
        if case .trial = mode, !requestedStop {
            report = result.summary
            #if DEBUG
                if let bytes = try? JSONEncoder().encode(result) {
                    let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                        .appendingPathComponent("trial.json")
                    try? bytes.write(to: url, options: .atomic)
                }
            #endif
        }
    }

    func openLink(_ connection: NWConnection, touch: Bool) {
        guard state == .pairing, capture == nil, channel == nil else { return }
        wantsTrackpad = touch
        let id = run
        ticket = 0
        sequence = 0
        samples = 0
        let link = Channel<Ticket>(connection)
        channel = link
        link.opened = { [weak self] in
            guard let self, self.run == id else { return }
            self.paired = true
            self.lastTicket = self.now
            self.checkTicket(id)
            if self.wantsTrackpad {
                if self.isActive { self.enterTrackpad() }
            } else if self.isActive {
                self.open(.tracking(self.lens))
            } else {
                self.pending = .tracking(self.lens)
            }
        }
        link.received = { [weak self] info in
            guard let self, self.run == id else { return }
            guard info.ticket > self.ticket else { throw WireError.stale }
            if info.armed != self.armed {
                self.release()
                self.armed = info.armed
                self.action = info.armed ? "Mac control" : "Mac preview"
            }
            self.ticket = info.ticket
            self.lastTicket = self.now
            if self.state == .trackpad {
                self.sendTouch(.zero)
            } else if self.switchingUntil > self.now {
                self.sendTouch(.zero, paused: true)
            }
        }
        link.closed = { [weak self] error in
            if self?.run == id { self?.stop(error.localizedDescription) }
        }
        link.start(timeout: 15)
    }

    private func checkTicket(_ id: UUID) {
        guard run == id, paired else { return }
        if now - lastTicket > 0.9 {
            stop("Mac connection lost.")
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.checkTicket(id) }
    }

    private func send(
        _ kind: Action, _ delta: Vector = .zero, issue: Int = 0, count: Int = 0, fps: Int = 0, confidence: Int = 0,
        touch: Bool = false
    ) {
        guard let channel, channel.ready, ticket > 0, now - lastTicket < 0.4 else { return }
        sequence += 1
        channel.send(
            Packet(
                kind, n: sequence, ticket: ticket, delta: delta, issue: issue, count: count, fps: fps,
                confidence: confidence, touch: touch))
    }

    private func movePreview(_ delta: Vector) {
        guard delta != .zero else { return }
        position = Vector(
            min(0.94, max(0.03, position.x + delta.x / 1250)),
            min(0.84, max(0.15, position.y + delta.y / 960))
        )
    }

    private func receive(_ frame: Readout) {
        guard state == .live || state == .testing, now - frame.capturedAt < 0.18 else { return }
        lastFrame = now
        switchingUntil = 0
        let sample = frame.sample
        let issue: FlowIssue = paused || sweep != .none ? .paused : sample.issue
        if usable != (issue == .none) { usable = issue == .none }
        if !usable { release() }
        if sample.valid {
            if sweep == .right { right = right + sample.imageDelta }
            if sweep == .away { away = away + sample.imageDelta }
        }
        let delta = usable ? mapping.pointer(sample.imageDelta) : .zero
        movePreview(delta)
        let match = min(100, max(0, Int((sample.flow.confidence * 100).rounded())))
        let fps = min(240, max(0, Int(frame.fps.rounded())))
        samples += 1
        send(.frame, delta, issue: issue.rawValue, count: samples, fps: fps, confidence: match)
        guard now - refreshed > 0.095 else { return }
        refreshed = now
        metrics = "\(fps) fps  ·  \(frame.frames) frames  ·  Light \(Int(sample.flow.light))  ·  \(match)%"
        hint = sample.issue.advice
        if sample.issue == .calibrating { hint += "  \(Int(sample.progress*100))%" }
        if sample.valid { hint = "Slide the phone flat. Hold both mouse buttons to reposition." }
        if paused { hint = FlowIssue.paused.advice }
        if sweep == .right { hint = "Slide 5 cm right, then tap Next." }
        if sweep == .away { hint = "Slide 5 cm away, then tap Finish." }
        if state == .testing {
            hint =
                CameraTrial.instruction(at: frame.seconds, mac: false) + "  ·  \(max(0,10-Int(frame.seconds)))s\n"
                + sample.issue.advice
        }
    }

    func learn() {
        switch sweep {
        case .none:
            guard usable && !armed else { return }
            release()
            send(.pause)
            right = .zero
            away = .zero
            sweep = .right
        case .right: sweep = .away
        case .away:
            if mapping.learn(right: right, away: away) {
                defaults.set([right.x, right.y, away.x, away.y], forKey: axisKey)
                flipX = false
                flipY = false
                action = "Axes calibrated"
            } else {
                action = "Unclear sweeps · try again"
            }
            sweep = .none
            position = Vector(0.5, 0.5)
        }
    }

    func gesture(_ kind: Action, scroll: Int = 0) {
        guard !dragging, !paused, sweep == .none,
            state == .idle || state == .trackpad || (state == .live && usable && now - lastFrame < 0.25)
        else { return }
        switch kind {
        case .left: action = "Left click"
        case .right: action = "Right click"
        case .drag:
            action = "Dragging"
            dragging = true
        case .scroll:
            scrollTotal += scroll
            action = "Scroll \(scrollTotal)"
        default: return
        }
        send(kind, Vector(0, Double(scroll)))
    }

    func release() {
        guard dragging else { return }
        dragging = false
        action = "Released"
        send(.up)
    }

    func lift(_ held: Bool) {
        release()
        paused = held
        usable = false
        if held { send(.pause) }
        capture?.clutch(held)
    }

    func reset() {
        release()
        send(.pause)
        capture?.recalibrate()
        usable = false
    }

    func light() {
        release()
        send(.pause)
        usable = false
        capture?.flashlight(!flashlight)
    }

    private func closeLink() {
        release()
        pairing = nil
        pending = nil
        switchingUntil = 0
        wantsTrackpad = false
        channel?.closed = { _ in }
        channel?.close()
        channel = nil
        ticket = 0
        paired = false
        armed = false
        paused = false
        sweep = .none
        action = "Preview only"
    }

    func stop(_ reason: String = "Stopped. Start again to reconnect.") {
        run = UUID()
        stoppingMessage = reason
        closeLink()
        if let capture {
            state = .stopping
            hint = "Releasing camera…"
            capture.stop()
        } else {
            state = .idle
            hint = reason
        }
        UIApplication.shared.isIdleTimerDisabled = false
    }
}
