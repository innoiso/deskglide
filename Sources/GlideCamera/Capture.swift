import AVFoundation
import Foundation
import GlideCore

#if os(iOS)
    import CoreMotion
#endif

public enum CameraAccess {
    public static var current: Access {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return .granted
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        default: return .restricted
        }
    }

    /// Asks only on an explicit camera action. Callers cancel stale completions.
    public static func request(_ completion: @escaping (Access) -> Void) {
        guard current.action == .ask else {
            completion(current)
            return
        }
        AVCaptureDevice.requestAccess(for: .video) { _ in
            DispatchQueue.main.async { completion(current) }
        }
    }
}

public enum CaptureMode: Equatable {
    case scan
    case tracking(Lens)
    case trial(Lens)
    var lens: Lens {
        switch self {
        case .scan: return .rear
        case .tracking(let lens), .trial(let lens): return lens
        }
    }
    var isTrial: Bool {
        if case .trial = self { return true }
        return false
    }
}

public struct Readout {
    public let sample: TrackingSample
    public let fps: Double
    public let frames: Int
    public let seconds: Double
    public let capturedAt: Double
}

private struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

/// Single-use capture. AVFoundation configuration, sampling, the reference
/// image and teardown are serialized. Only numbers go to the UI queue.
public final class Capture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    public let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "DeskGlide.capture", qos: .userInteractive)
    private let mode: CaptureMode
    private var tracker = Tracker()
    private var trial = CameraTrial()
    private var deviceInfo: CameraInfo?
    private var frames = 0, paused = false, done = false
    private var firstTime: Double?, lastArrival: Double?, lastPTS: Double?
    private var watchdog: DispatchSourceTimer?
    private var observers: [NSObjectProtocol] = []
    private var video: AVCaptureVideoDataOutput?
    #if os(iOS)
        private let motion = CMMotionManager()
        private var metadata: AVCaptureMetadataOutput?
        private var lightDevice: AVCaptureDevice?
        private var useMotion = true
        public var flashlightChanged: (Bool, String?) -> Void = { _, _ in }
        public func assist(_ enabled: Bool) {
            queue.async {
                self.useMotion = enabled
                self.tracker.reset()
            }
        }
        public func flashlight(_ enabled: Bool) {
            queue.async {
                guard !self.done, let device = self.lightDevice else { return }
                do {
                    try self.light(device, enabled: enabled)
                    self.tracker.reset()
                    DispatchQueue.main.async { self.flashlightChanged(device.torchMode == .on, nil) }
                } catch {
                    DispatchQueue.main.async {
                        self.flashlightChanged(device.torchMode == .on, "Flashlight unavailable.")
                    }
                }
            }
        }
        private func light(_ device: AVCaptureDevice, enabled: Bool) throws {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if enabled { try device.setTorchModeOn(level: 0.12) } else { device.torchMode = .off }
        }
    #endif

    public var started: (CameraInfo) -> Void = { _ in }
    public var sampled: (Readout) -> Void = { _ in }
    public var scanned: (String) -> Bool = { _ in false }
    public var finished: (TrialReport) -> Void = { _ in }
    public init(_ mode: CaptureMode) {
        self.mode = mode
        super.init()
    }

    public func start() {
        queue.async { [self] in
            guard !done, deviceInfo == nil else { return }
            guard CameraAccess.current == .granted else {
                finish("Camera permission is required.")
                return
            }
            do {
                let info = try configure()
                deviceInfo = info
                monitor()
                session.startRunning()
                guard session.isRunning else {
                    finish("The camera could not start.")
                    return
                }
                DispatchQueue.main.async { self.started(info) }
            } catch { finish(error.localizedDescription) }
        }
    }

    public func stop() { queue.async { self.finish(nil) } }
    public func recalibrate() { queue.async { self.tracker.reset() } }
    public func clutch(_ active: Bool) {
        queue.async {
            self.paused = active
            self.tracker.reposition(at: self.lastPTS ?? 0)
        }
    }

    private func camera() throws -> AVCaptureDevice {
        #if os(iOS)
            let position: AVCaptureDevice.Position = mode.lens == .overhead ? .front : .back
            var types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera]
            if mode != .scan && position == .back { types.append(.builtInUltraWideCamera) }
            let list = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: position)
                .devices
            // Prefer the shortest known focus distance, with a wide-angle fallback.
            guard
                let selected = list.min(by: {
                    let d0 = $0.minimumFocusDistance
                    let d1 = $1.minimumFocusDistance
                    return (d0 > 0 ? d0 : Int.max) < (d1 > 0 ? d1 : Int.max)
                })
            else { throw Failure("This camera is unavailable. Use a physical iPhone.") }
            return selected
        #else
            let list = AVCaptureDevice.DiscoverySession(
                deviceTypes: [.builtInWideAngleCamera],
                mediaType: .video, position: .unspecified
            ).devices
            guard let selected = list.first else {
                throw Failure("No built-in Mac camera. Virtual cameras are excluded.")
            }
            guard !selected.isInUseByAnotherApplication else {
                throw Failure("Mac camera in use. Close the other camera app first.")
            }
            return selected
        #endif
    }

    private func configure() throws -> CameraInfo {
        let device = try camera()
        let input = try AVCaptureDeviceInput(device: device)
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        guard session.canAddInput(input) else { throw Failure("Cannot attach camera input.") }
        session.addInput(input)
        #if os(iOS)
            let preset: AVCaptureSession.Preset = mode == .scan ? .hd1280x720 : .vga640x480
        #else
            let preset: AVCaptureSession.Preset = .high
        #endif
        if session.canSetSessionPreset(preset) { session.sessionPreset = preset }
        var focus: Int?
        var hasMotion = false
        var torchAvailable = false
        #if os(iOS)
            if mode.lens == .rear && mode != .scan && device.hasTorch && device.isTorchModeSupported(.on) {
                lightDevice = device
                torchAvailable = true
            }
            if device.minimumFocusDistance > 0 { focus = device.minimumFocusDistance }
            if mode == .scan {
                let reader = AVCaptureMetadataOutput()
                guard session.canAddOutput(reader) else { throw Failure("QR scanning is unavailable.") }
                session.addOutput(reader)
                guard reader.availableMetadataObjectTypes.contains(.qr) else {
                    throw Failure("QR codes are unsupported.")
                }
                reader.metadataObjectTypes = [.qr]
                reader.setMetadataObjectsDelegate(self, queue: .main)
                metadata = reader
            } else {
                hasMotion = motion.isDeviceMotionAvailable
                if hasMotion {
                    motion.deviceMotionUpdateInterval = 1 / 100.0
                    motion.startDeviceMotionUpdates()
                }
            }
        #endif
        if mode != .scan {
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            guard session.canAddOutput(output) else { throw Failure("Cannot attach video output.") }
            session.addOutput(output)
            let formats = output.availableVideoPixelFormatTypes
            guard
                let format = [
                    kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                    kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                ].first(where: formats.contains)
            else {
                throw Failure("This device does not expose a supported luma plane.")
            }
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: format]
            output.setSampleBufferDelegate(self, queue: queue)
            video = output
            #if os(iOS)
                guard let connection = output.connection(with: .video),
                    connection.isVideoRotationAngleSupported(90)
                else {
                    throw Failure("Upright video is unavailable on this camera.")
                }
                connection.videoRotationAngle = 90
                if connection.isVideoMirroringSupported {
                    connection.automaticallyAdjustsVideoMirroring = false
                    connection.isVideoMirrored = false
                }
                if connection.isVideoStabilizationSupported { connection.preferredVideoStabilizationMode = .off }
            #endif
        }
        #if os(iOS)
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            if device.isAutoFocusRangeRestrictionSupported && mode != .scan {
                device.autoFocusRangeRestriction = .near
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            let rates = device.activeFormat.videoSupportedFrameRateRanges
            if mode != .scan,
                let fps = [60, 30].first(where: { speed in
                    rates.contains { $0.minFrameRate <= Double(speed) && $0.maxFrameRate >= Double(speed) }
                })
            {
                let duration = CMTime(value: 1, timescale: Int32(fps))
                device.activeVideoMinFrameDuration = duration
                device.activeVideoMaxFrameDuration = duration
            }
        #endif
        let size = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
        let duration = device.activeVideoMinFrameDuration.seconds
        return CameraInfo(
            model: device.localizedName, lens: mode.lens, minimumFocusMM: focus,
            width: Int(size.width), height: Int(size.height),
            nominalFPS: duration.isFinite && duration > 0 ? 1 / duration : 0, motionAvailable: hasMotion,
            flashlight: torchAvailable)
    }

    private func monitor() {
        for name in [AVCaptureSession.runtimeErrorNotification, AVCaptureSession.wasInterruptedNotification] {
            let observer = NotificationCenter.default.addObserver(forName: name, object: session, queue: nil) {
                [weak self] _ in
                self?.interrupted()
            }
            observers.append(observer)
        }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        let begin = ProcessInfo.processInfo.systemUptime
        timer.schedule(deadline: .now() + 0.25, repeating: 0.25)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let now = ProcessInfo.processInfo.systemUptime
            if self.mode == .scan {
                if now - begin > 60 { self.finish("Scan timed out. Request a new code.") }
            } else if now - (self.lastArrival ?? begin) > (self.lastArrival == nil ? 5 : 1.25) {
                self.finish("No new camera frames. Check permissions and try again.")
            } else if self.mode.isTrial && now - begin > 18 {
                self.finish("Camera test timed out.")
            }
        }
        timer.resume()
        watchdog = timer
    }

    private func interrupted() { queue.async { self.finish("Camera interrupted. Restart when ready.") } }

    private func finish(_ error: String?) {
        guard !done else { return }
        done = true
        watchdog?.cancel()
        watchdog = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        #if os(iOS)
            if let device = lightDevice, device.torchMode != .off { try? light(device, enabled: false) }
            lightDevice = nil
            motion.stopDeviceMotionUpdates()
            metadata?.setMetadataObjectsDelegate(nil, queue: nil)
            metadata = nil
        #endif
        video?.setSampleBufferDelegate(nil, queue: nil)
        video = nil
        if session.isRunning { session.stopRunning() }
        session.beginConfiguration()
        session.outputs.forEach(session.removeOutput)
        session.inputs.forEach(session.removeInput)
        session.commitConfiguration()
        tracker.reset()
        var report = trial.report
        report.camera = deviceInfo
        report.error = error
        report.stopped = !session.isRunning && session.inputs.isEmpty && session.outputs.isEmpty
        let finalReport = report
        DispatchQueue.main.async { self.finished(finalReport) }
    }

    private func currentMotion() -> Motion? {
        #if os(iOS)
            if useMotion, let value = motion.deviceMotion {
                let r = value.rotationRate
                return Motion(
                    gravityZ: value.gravity.z, verticalAcceleration: value.userAcceleration.z,
                    rotation: sqrt(r.x * r.x + r.y * r.y + r.z * r.z), gravityX: value.gravity.x,
                    gravityY: value.gravity.y)
            }
        #endif
        return nil
    }

    private func sample(_ image: CVPixelBuffer) -> Luma? {
        guard CVPixelBufferGetPlaneCount(image) > 0,
            CVPixelBufferLockBaseAddress(image, .readOnly) == kCVReturnSuccess
        else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(image, 0) else { return nil }
        return Luma(
            plane: base.assumingMemoryBound(to: UInt8.self),
            width: CVPixelBufferGetWidthOfPlane(image, 0), height: CVPixelBufferGetHeightOfPlane(image, 0),
            stride: CVPixelBufferGetBytesPerRowOfPlane(image, 0))
    }

    public func captureOutput(
        _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard !done, let image = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        guard pts.isFinite, pts > (lastPTS ?? -.infinity), let luma = sample(image) else { return }
        lastArrival = now
        lastPTS = pts
        if firstTime == nil { firstTime = pts }
        frames += 1
        let sample = tracker.process(luma, at: pts, motion: currentMotion(), paused: paused)
        let seconds = pts - (firstTime ?? pts)
        let readout = Readout(
            sample: sample, fps: seconds > 0 ? Double(frames - 1) / seconds : 0,
            frames: frames, seconds: seconds, capturedAt: now)
        if mode.isTrial {
            let ms = (ProcessInfo.processInfo.systemUptime - now) * 1000
            trial.add(frame: luma, sample: sample, time: pts, processingMS: ms)
        }
        DispatchQueue.main.async { self.sampled(readout) }
        if mode.isTrial && seconds >= 10 { finish(nil) }
    }
}

#if os(iOS)
    extension Capture: AVCaptureMetadataOutputObjectsDelegate {
        public func metadataOutput(
            _ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject],
            from connection: AVCaptureConnection
        ) {
            for case let code as AVMetadataMachineReadableCodeObject in metadataObjects {
                if let value = code.stringValue, scanned(value) {
                    stop()
                    return
                }
            }
        }
    }
#endif
