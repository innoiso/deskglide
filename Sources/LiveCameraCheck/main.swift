import AppKit
import GlideCamera
import GlideCore

final class Check: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 525, height: 196),
        styleMask: [.titled, .closable], backing: .buffered, defer: false)
    let stage = NSTextField(labelWithString: "Waiting for camera access…")
    let metric = NSTextField(labelWithString: "Only brightness and motion statistics will be saved.")
    let bar = NSProgressIndicator()
    let capture = Capture(.trial(.mac))
    var completed = false
    var requestedAt = Date()
    var didStart = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        window.title = "DeskGlide · Mac camera test"
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.center()
        let header = NSTextField(labelWithString: "BUILT-IN CAMERA    /    10 SECOND CHECK")
        header.textColor = .secondaryLabelColor
        header.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
        stage.font = .systemFont(ofSize: 21, weight: .semibold)
        metric.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        bar.isIndeterminate = false
        bar.maxValue = 10
        let stop = NSButton(title: "Stop test", target: self, action: #selector(cancel))
        stop.keyEquivalent = "\u{1b}"
        for (v, y, h) in [
            (header as NSView, 150, 20), (stage, 112, 30), (metric, 84, 20),
            (bar, 61, 10), (stop, 12, 36),
        ] {
            v.frame = NSRect(x: 24, y: y, width: v === stop ? 110 : 480, height: h)
            window.contentView?.addSubview(v)
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        capture.started = { [weak self] info in
            self?.stage.stringValue = "Camera on · keep still"
            self?.metric.stringValue = info.model
        }
        capture.sampled = { [weak self] r in
            self?.bar.doubleValue = r.seconds
            self?.stage.stringValue = CameraTrial.instruction(at: r.seconds, mac: true)
            self?.metric.stringValue = String(
                format: "Camera on  ·  %d frames  ·  %.1f fps  ·  %.1f s left",
                r.frames, r.fps, max(0, 10 - r.seconds))
        }
        capture.finished = { [weak self] in self?.complete($0) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 75) { [weak self] in
            if self?.didStart == false { self?.fail("Camera permission prompt timed out.") }
        }
        CameraAccess.request { [weak self] access in
            guard let self, !self.completed else { return }
            guard access == .granted else {
                self.fail(
                    "Camera permission \(access). Allow DeskGlide Camera Check in Privacy & Security → Camera.")
                return
            }
            self.didStart = true
            self.stage.stringValue = "Starting camera…"
            self.capture.start()
        }
    }

    @objc func cancel() {
        if didStart { capture.stop() } else { fail("Test cancelled before capture.") }
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        cancel()
        return false
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if completed { return .terminateNow }
        DispatchQueue.main.async { self.cancel() }
        return .terminateCancel
    }

    func fail(_ message: String) {
        var report = TrialReport()
        report.error = message
        report.stopped = !capture.session.isRunning
        complete(report)
    }

    func complete(_ report: TrialReport) {
        guard !completed else { return }
        completed = true
        print(report.summary)
        if let key = CommandLine.arguments.firstIndex(of: "--result"),
            CommandLine.arguments.indices.contains(key + 1)
        {
            let url = URL(fileURLWithPath: CommandLine.arguments[key + 1])
            do {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                try encoder.encode(report).write(to: url, options: .atomic)
            } catch { NSLog("Could not write numeric results: %@", error.localizedDescription) }
        } else {
            let alert = NSAlert()
            alert.messageText = report.fullPass ? "Camera check passed" : "Review camera results"
            alert.informativeText = report.summary
            alert.runModal()
        }
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
let check = Check()
app.setActivationPolicy(.regular)
app.delegate = check
app.run()
