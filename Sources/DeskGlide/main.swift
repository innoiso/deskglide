import AppKit
import GlideCore
import GlideHost
import GlideLink

private final class ActionButton: NSButton {
    var fill = NSColor.panel
    var ink = NSColor.white

    func style(_ title: String, _ fill: NSColor, _ ink: NSColor) {
        self.title = title
        self.fill = fill
        self.ink = ink
        setAccessibilityLabel(title)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: 14, yRadius: 14)
        fill.withAlphaComponent(!isEnabled ? 0.42 : isHighlighted ? 0.70 : 1).setFill()
        path.fill()
        let attrs: [NSAttributedString.Key: Any] = [
            .foregroundColor: ink.withAlphaComponent(isEnabled ? 1 : 0.55),
            .font: NSFont.systemFont(ofSize: 15, weight: .semibold),
        ]
        let text = title as NSString
        let size = text.size(withAttributes: attrs)
        text.draw(
            at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2),
            withAttributes: attrs)
    }
}

private final class DeskApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 670, height: 606),
        styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
    let receiver = Receiver(host: Host(output: QuartzPointer()))
    let preview = Preview(frame: NSRect(x: 28, y: 213, width: 614, height: 316))
    let hotKey = StopKey()
    let state = NSTextField(labelWithString: "")
    let info = NSTextField(labelWithString: "")
    let hint = NSTextField(wrappingLabelWithString: "")
    let footer = NSTextField(labelWithString: "")
    let phone = ActionButton()
    let setup = ActionButton()
    private var showingSetup = false
    let enable = ActionButton()
    let stop = ActionButton()
    let center = ActionButton()
    private var note: String?
    private var notified = false
    private var rendering = false
    private var countdown: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        window.title = "DeskGlide"
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = .base
        window.contentView?.wantsLayer = true
        window.contentView?.layer?.backgroundColor = NSColor.base.cgColor
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.delegate = self
        window.center()
        let menu = NSMenu()
        let appItem = NSMenuItem()
        let submenu = NSMenu()
        submenu.addItem(withTitle: "Pair phone", action: #selector(connectPhone), keyEquivalent: "p").target = self
        submenu.addItem(withTitle: "Stop and disconnect", action: #selector(emergency), keyEquivalent: ".")
            .target = self
        submenu.addItem(.separator())
        submenu.addItem(withTitle: "Open printable mat…", action: #selector(openMat), keyEquivalent: "").target =
            self
        #if DEBUG
            submenu.addItem(
                withTitle: "Developer connection via ADB…", action: #selector(connectPixel), keyEquivalent: ""
            ).target = self
        #endif
        submenu.addItem(.separator())
        submenu.addItem(
            withTitle: "Quit DeskGlide", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = submenu
        menu.addItem(appItem)
        NSApp.mainMenu = menu

        let mark = NSImageView(image: NSImage(systemSymbolName: "cursorarrow", accessibilityDescription: nil)!)
        mark.contentTintColor = .lime
        mark.symbolConfiguration = .init(pointSize: 24, weight: .bold)
        mark.frame = NSRect(x: 25, y: 549, width: 33, height: 38)
        window.contentView?.addSubview(mark)
        let title = NSTextField(labelWithString: "DeskGlide")
        label(title, 62, 549, 236, 38, 28, .white, .semibold)
        label(state, 290, 555, 350, 24, 14, .lime, .semibold)
        state.alignment = .right
        window.contentView?.addSubview(preview)
        label(info, 28, 165, 612, 28, 19, .white, .semibold)
        label(hint, 28, 109, 614, 48, 15, .subdued, .regular)
        button(phone, 28, 50, 371, #selector(primary))
        button(setup, 411, 50, 231, #selector(surface))
        button(center, 28, 50, 148, #selector(recenter))
        button(enable, 188, 50, 240, #selector(control))
        button(stop, 440, 50, 202, #selector(emergency))
        center.style("Recenter", .panel, .sky)
        stop.keyEquivalent = "\u{1b}"
        label(footer, 28, 13, 614, 21, 13, .subdued, .regular)
        footer.alignment = .center
        hotKey.stop = { [weak self] in self?.emergency() }
        receiver.changed = { [weak self] in self?.scheduleRender() }
        let notifications = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification,
        ] {
            notifications.addObserver(self, selector: #selector(emergency), name: name, object: nil)
        }
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(emergency),
            name: Notification.Name("com.apple.screenIsLocked"), object: nil)
        render()
        #if DEBUG
            if CommandLine.arguments.contains("--ui-check") {
                do {
                    try testViews()
                    exit(0)
                } catch {
                    print("UI test failed. \(error.localizedDescription)")
                    exit(1)
                }
            }
        #endif
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func label(
        _ field: NSTextField, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ size: CGFloat,
        _ color: NSColor, _ weight: NSFont.Weight
    ) {
        field.frame = NSRect(x: x, y: y, width: w, height: h)
        field.font = .systemFont(ofSize: size, weight: weight)
        field.textColor = color
        window.contentView?.addSubview(field)
    }
    private func button(_ control: NSButton, _ x: Int, _ y: Int, _ w: Int, _ selector: Selector) {
        control.frame = NSRect(x: x, y: y, width: w, height: 48)
        control.target = self
        control.action = selector
        control.isBordered = false
        control.setButtonType(.momentaryChange)
        window.contentView?.addSubview(control)
    }

    private var mat: URL? {
        if let bundled = Bundle.main.url(forResource: "DeskGlide-Mat", withExtension: "pdf") { return bundled }
        #if DEBUG
            let local = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(
                    "docs/DeskGlide-Mat.pdf")
            if FileManager.default.isReadableFile(atPath: local.path) { return local }
        #endif
        return nil
    }

    @objc func surface() {
        guard !receiver.host.connected, receiver.label.isEmpty else { return }
        showingSetup.toggle()
        render()
    }

    @objc func primary() {
        if showingSetup { openMat() } else { connectPhone() }
    }

    @objc func openMat() {
        if receiver.host.armed { receiver.preview() }
        guard let mat, NSWorkspace.shared.open(mat) else {
            let warning = NSAlert()
            warning.messageText = "Cannot open the mat"
            warning.informativeText = "Use matte paper with text or a nonrepeating pattern instead."
            warning.beginSheetModal(for: window)
            return
        }
    }

    @objc func connectPixel() {
        guard !receiver.host.connected else { return }
        note = nil
        showingSetup = false
        receiver.pairAndroid()
    }
    @objc func connectPhone() {
        guard !receiver.host.connected else { return }
        note = nil
        showingSetup = false
        receiver.pairPhone()
    }
    @objc func recenter() {
        receiver.host.center()
        render()
    }
    @objc func emergency() {
        showingSetup = false
        receiver.stop("Session stopped")
        note = nil
        render()
    }

    @objc func control() {
        if receiver.host.armed {
            receiver.preview()
            note = nil
            render()
            return
        }
        guard hotKey.active, receiver.host.canArm(at: receiver.now) else { return }
        guard receiver.enable() else {
            note =
                "Allow DeskGlide in System Settings → Privacy & Security → Accessibility, then click Enable Mac control again."
            if !notified {
                notified = true
                QuartzPointer.requestAccess()
            } else {
                NSWorkspace.shared.open(
                    URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
            render()
            return
        }
        note = nil
        render()
    }

    func scheduleRender() {
        if rendering { return }
        rendering = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) { [weak self] in
            self?.rendering = false
            self?.render()
        }
    }

    func render(_ sample: Pairing? = nil) {
        let h = receiver.host
        let linked = h.connected
        let offering = !linked && (sample != nil || !receiver.label.isEmpty)
        let pairing = sample ?? receiver.pairing
        let qr = pairing != nil
        let adb = receiver.label == "Pixel"
        state.stringValue =
            h.armed
            ? "●  Mac control on"
            : linked ? "●  Connected in preview" : offering ? "●  Pairing" : "●  Preview only"
        state.textColor = h.armed ? .systemOrange : linked || offering ? .lime : .subdued
        let guide = showingSetup && !linked && !offering
        setup.isHidden = linked || offering
        preview.guide = guide
        preview.code = pairing?.code
        preview.position = h.position
        preview.action = h.lastAction
        preview.scroll = h.scroll
        preview.dragging = h.dragging
        preview.ready = linked
        preview.needsDisplay = true
        if qr && countdown == nil && sample == nil {
            countdown = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                self?.updateExpiry()
            }
        } else if !qr {
            countdown?.invalidate()
            countdown = nil
        }
        center.isHidden = !linked
        enable.isHidden = !linked
        phone.isHidden = linked || (offering && !qr)
        stop.isHidden = !linked && !offering
        if linked {
            info.stringValue =
                h.trackpad
                ? "Trackpad    ·    Touch input"
                : "\(h.fps) fps     ·     \(h.confidence)% match     ·     \(h.frames) frames"
            hint.stringValue =
                note
                ?? (h.issue == .none
                    ? (h.armed
                        ? (h.trackpad
                            ? "Move with one finger. Tap to click, hold to drag, or use two fingers to right-click and scroll."
                            : "The phone is controlling your Mac. Hold both mouse buttons on the phone to reposition it.")
                        : "Try clicking, dragging and scrolling in this preview. Only Enable Mac control can move the system pointer.")
                    : h.issue.advice)
            enable.style(h.armed ? "Return to preview" : "Enable Mac control", .panel, .sky)
            enable.isEnabled = h.armed || (h.canArm(at: receiver.now) && hotKey.active)
            stop.frame = NSRect(x: 440, y: 50, width: 202, height: 48)
            stop.style("Disconnect", .stopFill, .coral)
        } else if offering {
            info.stringValue = qr ? "Your Mac stays in preview" : receiver.status
            hint.stringValue =
                qr
                ? "Keep this code private. The connection carries motion and button events. Camera images stay on the phone."
                : adb
                    ? "For the Android debug build only. Start the camera, then choose Try buttons and ADB link."
                    : "Allow Local Network access if prompted. Keep the phone and Mac on the same Wi-Fi."
            phone.frame = NSRect(x: 28, y: 50, width: 301, height: 48)
            phone.style("New code", .panel, .sky)
            stop.frame = NSRect(x: 341, y: 50, width: 301, height: 48)
            stop.style("Cancel pairing", .stopFill, .coral)
        } else {
            info.stringValue =
                guide
                ? "Check the focus on your phone"
                : receiver.status == "Ready to pair"
                    ? "Connect your phone"
                    : receiver.status == "Session stopped" ? "Session stopped" : "Ready to reconnect"
            hint.stringValue =
                guide
                ? "Use Setup & tests → Start camera → Lens view to check focus. For finger control, choose Trackpad on the phone."
                : ["Ready to pair", "Session stopped"].contains(receiver.status)
                    ? "Open DeskGlide on Android or iPhone. Use the same Wi-Fi and choose Pair phone here to show a QR code."
                    : receiver.status
            phone.frame = NSRect(x: 28, y: 50, width: 371, height: 48)
            phone.style(guide ? "Open printable mat" : "Pair phone", .lime, .base)
            setup.style(guide ? "Back" : "Surface setup", .panel, .sky)
        }
        if qr {
            updateExpiry()
        } else if guide {
            footer.stringValue = "Print at 100% on matte paper    ·    Check the 50 mm guide with a ruler"
        } else if !linked {
            footer.stringValue =
                "Local connection    ·    No account required    ·    Preview starts automatically"
        } else if hotKey.active {
            footer.stringValue = "Emergency stop    ⌃⌥G    ·    Esc in this window    ·    Close to disconnect"
        } else {
            footer.stringValue =
                "Preview only. Quit other copies of DeskGlide and relaunch to restore emergency stop."
        }
    }

    private func updateExpiry() {
        guard receiver.pairing != nil else { return }
        let seconds = max(0, Int(ceil(receiver.expiresAt - receiver.now)))
        footer.stringValue = String(format: "One-time code    ·    Expires in %d:%02d", seconds / 60, seconds % 60)
    }

    func windowWillClose(_ notification: Notification) { emergency() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) { receiver.stop() }
}

#if DEBUG
    import Vision

    // Offline AppKit test. No network listener, screen capture or OS input.
    // The QR contains generated test data with no corresponding receiver.
    extension DeskApp {
        fileprivate func testViews() throws {
            let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
                "test-results/screens")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            func assertView(_ ok: Bool, _ issue: String) throws {
                if !ok {
                    throw NSError(domain: "DeskGlide.UI", code: 1, userInfo: [NSLocalizedDescriptionKey: issue])
                }
            }
            @discardableResult func snapshot(_ name: String) throws -> CGImage {
                guard let view = window.contentView else { throw CocoaError(.coderInvalidValue) }
                view.layoutSubtreeIfNeeded()
                view.displayIfNeeded()
                guard let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
                    throw CocoaError(.coderInvalidValue)
                }
                view.cacheDisplay(in: view.bounds, to: image)
                guard let png = image.representation(using: .png, properties: [:]), let cg = image.cgImage else {
                    throw CocoaError(.coderInvalidValue)
                }
                try png.write(to: root.appendingPathComponent(name + ".png"), options: .atomic)
                return cg
            }
            try assertView(!phone.isHidden && enable.isHidden && stop.isHidden, "Unexpected idle controls")
            try snapshot("mac-home")
            setup.performClick(nil)
            try assertView(
                showingSetup && mat != nil && phone.title == "Open printable mat", "Surface guide unavailable")
            try assertView(preview.hasGuideArt, "Missing setup guide artwork")
            preview.testGuideTime = LiftPose.stillTime
            preview.needsDisplay = true
            try snapshot("mac-surface")
            preview.testGuideTime = LiftPose.stillTime + LiftPose.exampleDuration
            preview.needsDisplay = true
            try snapshot("mac-alternate-support")
            preview.testGuideTime = 2.26
            preview.needsDisplay = true
            try snapshot("mac-glide")
            if CommandLine.arguments.contains("--guide-frames") {
                for frame in 0..<216 {
                    try autoreleasepool {
                        preview.testGuideTime = Double(frame) / 24
                        preview.needsDisplay = true
                        _ = try snapshot(String(format: "guide-%03d", frame))
                    }
                }
            }
            preview.testGuideTime = nil
            setup.performClick(nil)
            try assertView(!showingSetup && phone.title == "Pair phone", "Cannot leave guide")
            let sample = Pairing().routed(PairingRoute(port: 52123, addresses: ["192.168.1.45", "10.0.0.54"]))
            render(sample)
            footer.stringValue = "One-time code    ·    Expires in 2:59"
            try assertView(!stop.isHidden && enable.isHidden && !phone.isHidden, "Unexpected pairing controls")
            let screen = try snapshot("mac-pairing")
            let scan = VNDetectBarcodesRequest()
            scan.symbologies = [.qr]
            try VNImageRequestHandler(cgImage: screen).perform([scan])
            try assertView(
                scan.results?.first?.payloadStringValue == sample.code, "QR in rendered window is unreadable")
            let host = receiver.host
            host.connect(at: receiver.now)
            let grant = try host.tick(at: receiver.now)
            try host.receive(
                Packet(
                    .frame, n: 1, ticket: grant.ticket, delta: Vector(52, -15), count: 42, fps: 30, confidence: 97),
                at: receiver.now)
            try host.receive(Packet(.left, n: 2, ticket: grant.ticket), at: receiver.now)
            render()
            try assertView(
                !host.armed && !enable.isHidden && !stop.isHidden && phone.isHidden, "Unexpected preview controls")
            try snapshot("mac-preview")
            let padGrant = try host.tick(at: receiver.now)
            try host.receive(
                Packet(
                    .frame, n: 3, ticket: padGrant.ticket, delta: Vector(15, 40),
                    count: 43, touch: true), at: receiver.now)
            render()
            try assertView(
                info.stringValue.contains("Trackpad") && !info.stringValue.contains("fps")
                    && !host.armed, "Touch preview has incorrect camera metrics")
            try snapshot("mac-trackpad")
            stop.performClick(nil)
            try assertView(!host.connected && !host.dragging && !host.armed, "Stop failed")
            print("AppKit passed. Idle → surface guide → rendered QR decoded by Vision → preview → stop.")
        }
    }
#endif

let application = NSApplication.shared
private let delegate = DeskApp()
application.delegate = delegate
application.setActivationPolicy(.regular)
application.run()
