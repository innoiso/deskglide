import XCTest

@testable import GlideCore

func texture(seed: UInt64 = 5, cell: Int = 1) -> Luma {
    var state = seed
    let n = Luma.side
    let tiles = (0..<n * n).map { _ -> UInt8 in
        state = state &* 6_364_136_223_846_793_005 &+ 1
        return 24 + UInt8((state >> 33) % 208)
    }
    return Luma((0..<n * n).map { tiles[($0 / n / cell) * n + ($0 % n / cell)] })!
}

func fractional(_ a: Luma, dx: Double, dy: Double) -> Luma {
    let n = Luma.side
    var data = a.pixels
    for y in 0..<n {
        for x in 0..<n {
            let u = min(Double(n - 2), max(0, Double(x) - dx))
            let v = min(Double(n - 2), max(0, Double(y) - dy))
            let i = Int(v) * n + Int(u)
            let ax = u - Double(Int(u))
            let ay = v - Double(Int(v))
            let top = Double(a.pixels[i]) * (1 - ax) + Double(a.pixels[i + 1]) * ax
            let bottom = Double(a.pixels[i + n]) * (1 - ax) + Double(a.pixels[i + n + 1]) * ax
            data[y * n + x] = UInt8(top * (1 - ay) + bottom * ay)
        }
    }
    return Luma(data)!
}

final class OpticsTests: XCTestCase {
    func testTranslations() {
        for cell in [1, 3, 8, 14] {
            let frame = texture(cell: cell)
            for (x, y) in [(0, 0), (-1, 0), (1, -1), (5, -9), (16, 6), (-14, 23), (31, -28), (-32, 32)] {
                let b = frame.testShift(x: x, y: y)
                let flow = frame.flow(to: b)
                XCTAssertEqual(flow.issue, .none, "\(cell), \(x), \(y), \(flow)")
                XCTAssertEqual(flow.shift.x, Double(x), accuracy: 0.12)
                XCTAssertEqual(flow.shift.y, Double(y), accuracy: 0.12)
            }
        }
    }

    func testLowContrastGrainMovingUnderFixedFlashlight() {
        let grain = texture(seed: 143, cell: 4)
        func illuminate(_ sheet: Luma) -> Luma {
            var pixels = sheet.pixels
            for i in pixels.indices {
                let x = Double(i % 160 - 65)
                let y = Double(i / 160 - 79)
                let lamp = 107 * exp(-(x * x + y * y) / 1800.0)
                pixels[i] = UInt8(32 + lamp + Double(pixels[i]) * 0.13)
            }
            return Luma(pixels)!
        }
        let first = illuminate(grain)
        for (dx, dy) in [(0, 0), (-6, 9), (10, -8), (-18, 12)] {
            let next = illuminate(grain.testShift(x: dx, y: dy))
            let result = first.flow(to: next)
            XCTAssertEqual(result.issue, .none)
            XCTAssertEqual(result.shift.x, Double(dx), accuracy: 0.25)
            XCTAssertEqual(result.shift.y, Double(dy), accuracy: 0.25)
        }
    }

    func testFractionalTranslationAndExposure() {
        let frame = texture(cell: 4)
        let moved = fractional(frame, dx: -2.4, dy: 1.7)
        let changed = Luma(moved.pixels.map { UInt8(Double($0) * 0.7 + 20) })!
        let flow = frame.flow(to: changed)
        XCTAssertEqual(flow.issue, .none)
        XCTAssertEqual(flow.shift.x, -2.4, accuracy: 0.20)
        XCTAssertEqual(flow.shift.y, 1.7, accuracy: 0.20)
    }

    func testAmbiguousAndUnusableFrames() {
        let frame = texture()
        for (v, issue) in [(0, FlowIssue.dark), (255, .bright), (128, .flat)] {
            let flat = Luma([UInt8](repeating: UInt8(v), count: Luma.side * Luma.side))!
            XCTAssertEqual(frame.flow(to: flat).issue, issue)
        }
        let lines = Luma((0..<160 * 160).map { UInt8(($0 % 160) % 11 * 20) })!
        XCTAssertEqual(lines.flow(to: lines).issue, .flat)
        let checks = Luma((0..<160 * 160).map { (($0 / 160 / 8) + ($0 % 160 / 8)) % 2 == 0 ? 40 : 230 })!
        XCTAssertNotEqual(checks.flow(to: checks).issue, .none)
        XCTAssertNotEqual(frame.flow(to: texture(seed: 101)).issue, .none)
        XCTAssertNotEqual(frame.flow(to: frame.testShift(x: 52, y: 0)).issue, .none)
        XCTAssertNil(Luma([]))
    }

    func testRealisticRowPaddingAndCrop() {
        let expected = texture()
        let rows = (0..<320 * 336).map { (i: Int) -> UInt8 in
            let x = i % 336
            return x < 320 ? expected.pixels[i / 336 / 2 * 160 + x / 2] : 0
        }
        rows.withUnsafeBufferPointer { ptr in
            XCTAssertEqual(
                Luma(plane: ptr.baseAddress!, width: 320, height: 320, stride: 336)?.pixels, expected.pixels)
            XCTAssertNil(Luma(plane: ptr.baseAddress!, width: 320, height: 320, stride: 164))
        }
    }

    func testStationaryNoiseAndLiftRecovery() {
        var tracker = Tracker()
        let a = texture(cell: 4)
        let b = a.testShift(x: 5, y: 6)
        let noisy = Luma(a.pixels.enumerated().map { UInt8(Int($1) + ($0 % 7) - 3) })!
        for i in 0..<160 {
            let sample = tracker.process(i % 2 == 0 ? a : noisy, at: Double(i) / 30)
            XCTAssertEqual(sample.imageDelta, .zero)
            if i > 25 { XCTAssertTrue(sample.valid) }
        }
        XCTAssertTrue(tracker.calibrated)
        XCTAssertGreaterThan(tracker.process(b, at: 160.0 / 30).imageDelta.length, 7)
        let lift = Motion(gravityZ: -1, verticalAcceleration: 0.3, rotation: 0)
        XCTAssertEqual(tracker.process(a, at: 161.0 / 30, motion: lift).issue, .lifted)
        for i in 162...170 {
            XCTAssertEqual(tracker.process(b, at: Double(i) / 30).imageDelta, .zero)
        }
        XCTAssertEqual(tracker.process(a, at: 171.0 / 30, paused: true).issue, .paused)
        XCTAssertEqual(tracker.process(b, at: 8).issue, .settling)
        tracker.reset()
        XCTAssertFalse(tracker.calibrated)
    }

    func testSmallMotionAccumulatesWithoutTail() {
        var tracker = Tracker()
        let a = texture(cell: 4)
        for i in 0..<30 { _ = tracker.process(a, at: Double(i) / 30) }
        var total = 0.0
        for i in 1...12 {
            let b = fractional(a, dx: Double(i) * 0.12, dy: 0)
            total += tracker.process(b, at: 1 + Double(i) / 30).imageDelta.x
        }
        XCTAssertGreaterThan(total, 0.65)
        XCTAssertLessThan(total, 2.2)
    }

    func testCalibrationTransformsRotatedAndMirroredAxes() {
        var m = PointerMapping(lens: .rear)
        XCTAssertEqual(m.pointer(Vector(-2, -3)), Vector(12, 18))
        XCTAssertTrue(m.learn(right: Vector(0, 65), away: Vector(65, 0)))
        XCTAssertEqual(m.pointer(Vector(0, 4)).x, 40, accuracy: 0.01)
        XCTAssertEqual(m.pointer(Vector(6, 0)).y, -60, accuracy: 0.01)
        XCTAssertFalse(m.learn(right: Vector(20, 0), away: Vector(20, 1)))
        XCTAssertFalse(m.learn(right: .zero, away: .zero))
        XCTAssertLessThanOrEqual(m.pointer(Vector(1000, 1000)).length, 96.0001)
    }

    func testTrialRejectsStationaryBlankAndMissingShutdown() {
        var trial = CameraTrial()
        var tracker = Tracker()
        let frame = Luma([UInt8](repeating: 120, count: 160 * 160))!
        for i in 0...300 {
            let t = Double(i) / 30
            trial.add(frame: frame, sample: tracker.process(frame, at: t), time: t, processingMS: 1)
        }
        XCTAssertTrue(trial.report.liveFramesPassed)
        XCTAssertFalse(trial.report.stillPassed)
        XCTAssertFalse(trial.report.observedMovement)
        XCTAssertFalse(trial.report.capturePassed)
        XCTAssertFalse(trial.report.fullPass)
    }
}
