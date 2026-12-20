import GlideCore
import GlideHost
import XCTest

final class RecordingTests: XCTestCase {
    func testLocalRecordingToPreview() throws {
        guard let source = ProcessInfo.processInfo.environment["GLIDE_REPLAY_LUMA"] else {
            throw XCTSkip("Use scripts/test-replay.sh with an explicitly selected local test clip.")
        }
        let bytes = try Data(contentsOf: URL(fileURLWithPath: source), options: .mappedIfSafe)
        let size = Luma.side * Luma.side
        let count = bytes.count / size
        guard bytes.count % size == 0 && (90...1200).contains(count) else {
            XCTFail("Expected a DeskGlide test clip.")
            return
        }
        let sink = Sink()
        let host = Host(output: sink, previewOnly: true)
        var tracker = Tracker()
        let map = PointerMapping(lens: .rear)
        host.connect(at: 0)
        var samples = 0
        var accepted = 0
        var stationary = 0
        var terminal = 0
        var path = 0.0
        var rest = 0.0
        for i in 0..<count {
            let now = Double(i) * 10.0 / Double(count - 1)
            let frame = try XCTUnwrap(Luma(Array(bytes[i * size..<(i + 1) * size])))
            let reading = tracker.process(frame, at: now)
            let ticket = try host.tick(at: now)
            XCTAssertFalse(ticket.armed)
            let packet = Packet(
                .frame, n: UInt64(i + 1), ticket: ticket.ticket,
                delta: map.pointer(reading.imageDelta), issue: reading.issue.rawValue, count: i + 1)
            try host.receive(packet, at: now)
            if now >= 2 && now < 6 {
                stationary += 1
                if reading.valid {
                    accepted += 1
                    rest += reading.imageDelta.length
                }
            }
            if now >= 6 {
                samples += 1
                if reading.valid {
                    terminal += 1
                    path += reading.imageDelta.length
                }
            }
        }
        XCTAssertEqual(host.received, count)
        XCTAssertEqual(host.frames, count)
        XCTAssertTrue(sink.actions.isEmpty)
        XCTAssertFalse(host.arm(at: 10))
        print("REPLAY only · no camera or IMU · \(count) frames processed")
        print("2–6 s · \(accepted)/\(stationary) usable, image travel \(rest) px. Real stillness unknown.")
        print("6–10 s · \(terminal)/\(samples) usable, image travel \(path) px.")
        print("Mac preview · \(host.moved) mapped px path. No system input.")
        if ProcessInfo.processInfo.environment["GLIDE_EXPECT_MOTION"] == "1" {
            XCTAssertGreaterThanOrEqual(terminal, 8)
            XCTAssertGreaterThan(path, 4)
            XCTAssertGreaterThan(host.moved, 0)
        }
        host.disconnect()
        XCTAssertFalse(host.dragging)
    }
}
