import Foundation

public struct CameraInfo: Codable, Sendable {
    public let model: String
    public let lens: Lens
    public let minimumFocusMM: Int?
    public let width, height: Int
    public let nominalFPS: Double
    public let motionAvailable: Bool
    public let flashlight: Bool
    public init(
        model: String, lens: Lens, minimumFocusMM: Int?, width: Int, height: Int,
        nominalFPS: Double, motionAvailable: Bool, flashlight: Bool = false
    ) {
        self.model = model
        self.lens = lens
        self.minimumFocusMM = minimumFocusMM
        self.width = width
        self.height = height
        self.nominalFPS = nominalFPS
        self.motionAvailable = motionAvailable
        self.flashlight = flashlight
    }
}

public struct TrialReport: Codable, Sendable {
    public var camera: CameraInfo?
    public var frames = 0, processed = 0, validStill = 0, stillFrames = 0, motionFrames = 0, validMotion = 0
    public var stillPath = 0.0, motionPath = 0.0, stillNet = Vector.zero, motionNet = Vector.zero
    public var controlError: Double?
    public var seconds = 0.0, meanProcessingMS = 0.0, meanLight = 0.0, meanDetail = 0.0
    public var issues: [String: Int] = [:]
    public var stopped = false
    public var error: String?
    public var fps: Double { seconds > 0 ? Double(max(0, frames - 1)) / seconds : 0 }
    public var liveFramesPassed: Bool { frames >= 90 && processed == frames && seconds >= 9.9 && fps >= 10 }
    public var stillPassed: Bool {
        stillFrames >= 25 && Double(validStill) >= Double(stillFrames) * 0.75 && stillPath <= 3
    }
    public var observedMovement: Bool { validMotion >= 8 && motionPath >= 4 }
    public var controlPassed: Bool { (controlError ?? .infinity) <= 0.6 }
    public var capturePassed: Bool { liveFramesPassed && stopped && error == nil }
    public var fullPass: Bool { capturePassed && stillPassed && controlPassed && observedMovement }

    public init() {}

    public var summary: String {
        let focus = camera?.minimumFocusMM.map { "\($0) mm" } ?? "unknown"
        return [
            camera.map { "\($0.model) · \($0.lens.label) · minimum focus \(focus)" } ?? "Camera unavailable",
            String(
                format: "%@  Live capture · %d frames · %.1f fps · %.2f ms/frame",
                liveFramesPassed ? "PASS" : "FAIL", frames, fps, meanProcessingMS),
            String(
                format: "%@  Still window · %d/%d valid · %.2f px path · %.2f px net",
                stillPassed ? "PASS" : "CHECK", validStill, stillFrames, stillPath, stillNet.length),
            String(
                format: "%@  Movement window · %d/%d valid · %.2f px path · %.2f px net",
                observedMovement ? "OBSERVED" : "UNVERIFIED", validMotion, motionFrames, motionPath,
                motionNet.length),
            "\(controlPassed ? "PASS" : "CHECK")  Synthetic (+7, −5) shift of live luma · "
                + (controlError.map { String(format: "%.3f px error", $0) } ?? "no usable frame"),
            "\(stopped ? "PASS" : "CHECK")  Session stopped and inputs detached",
            error ?? "",
        ].filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

/// Only aggregate numeric metrics leave this test. No image data is retained.
public struct CameraTrial {
    public private(set) var report = TrialReport()
    private var start: Double?
    public init() {}

    public static func instruction(at elapsed: Double, mac: Bool) -> String {
        if elapsed < 2 { return "Get ready · keep still" }
        if elapsed < 6 { return "Hold still" }
        if elapsed < 10 { return mac ? "Slide a printed page across the view" : "Slide right, then away" }
        return "Stopping camera…"
    }

    public mutating func add(frame: Luma, sample: TrackingSample, time: Double, processingMS: Double) {
        if start == nil { start = time }
        let elapsed = time - (start ?? time)
        report.seconds = elapsed
        report.frames += 1
        report.processed += 1
        report.issues[String(describing: sample.issue), default: 0] += 1
        let n = Double(report.frames)
        report.meanProcessingMS += (processingMS - report.meanProcessingMS) / n
        report.meanDetail += (sample.flow.detail - report.meanDetail) / n
        report.meanLight += (sample.flow.light - report.meanLight) / n
        if elapsed >= 2 && elapsed < 6 {
            report.stillFrames += 1
            if sample.valid {
                report.validStill += 1
                report.stillPath += sample.imageDelta.length
                report.stillNet = report.stillNet + sample.imageDelta
            }
        } else if elapsed >= 6 && elapsed < 10 {
            report.motionFrames += 1
            if sample.valid {
                report.validMotion += 1
                report.motionPath += sample.imageDelta.length
                report.motionNet = report.motionNet + sample.imageDelta
            }
        }
        if report.controlError == nil && elapsed > 1.5 && sample.flow.issue == .none {
            let shifted = frame.testShift(x: 7, y: -5)
            let check = frame.flow(to: shifted)
            if check.issue == .none { report.controlError = (check.shift - Vector(7, -5)).length }
        }
    }
}
