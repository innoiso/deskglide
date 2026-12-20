import Foundation
import GlideCore
import GlideHost
import XCTest

final class TrackpadTests: XCTestCase {
    func testTapTwoFingerTapAndFingerHandoff() {
        var pad = Trackpad()
        XCTAssertNil(pad.update(1, center: Vector(150, 200), at: 0))
        XCTAssertNil(pad.update(1, center: Vector(152, 199), at: 45))
        XCTAssertEqual(pad.update(0, at: 80)?.0, .left)
        XCTAssertNil(pad.update(1, center: Vector(40, 150), at: 120))
        XCTAssertNil(pad.update(2, center: Vector(120, 80), at: 145))
        XCTAssertNil(pad.update(1, center: Vector(170, 10), at: 160))
        XCTAssertNil(pad.update(1, center: Vector(10, 200), at: 173))
        XCTAssertEqual(pad.update(0, at: 205)?.0, .right)
        XCTAssertNil(pad.update(0, at: 206))
    }

    func testRelativeMotionScrollAndNoTapAfterMotion() throws {
        var pad = Trackpad()
        XCTAssertNil(pad.update(1, center: Vector(90, 380), at: 0))
        let move = try XCTUnwrap(pad.update(1, center: Vector(115, 350), at: 20))
        XCTAssertEqual(move.0, .frame)
        XCTAssertGreaterThan(move.1.x, 0)
        XCTAssertLessThan(move.1.y, 0)
        XCTAssertLessThanOrEqual(move.1.length, 96.001)
        XCTAssertNil(pad.update(2, center: Vector(40, 150), at: 60))
        let scroll = try XCTUnwrap(pad.update(2, center: Vector(40, 80), at: 80))
        XCTAssertEqual(scroll.0, .scroll)
        XCTAssertEqual(scroll.1, Vector(0, 80))
        XCTAssertNil(pad.update(1, center: Vector(170, 10), at: 140))
        XCTAssertNil(pad.update(0, at: 180))
    }

    func testHoldReleaseThirdFingerAndCancel() {
        var pad = Trackpad()
        for end in [0, -1, 2, 3] {
            XCTAssertNil(pad.update(1, at: 0))
            XCTAssertNil(pad.update(1, at: 338))
            XCTAssertEqual(pad.update(1, at: 342)?.0, .drag)
            XCTAssertEqual(pad.update(1, center: Vector(-4, 10), at: 360)?.0, .frame)
            XCTAssertEqual(pad.update(end, at: 400)?.0, .up)
            XCTAssertNil(pad.update(0, at: 420))
        }
        XCTAssertNil(pad.update(1, at: 0))
        XCTAssertNil(pad.update(3, at: 12))
        XCTAssertNil(pad.update(0, at: 14))
    }

    func testFastDisplayStaysBelowReceiverLimit() {
        var pad = Trackpad()
        var count = 0
        for i in 0..<1000 {
            if let (_, delta) = pad.update(1, center: Vector(Double(i), 0), at: Int64(i)) {
                count += 1
                XCTAssertLessThanOrEqual(delta.length, 96.001)
            }
        }
        XCTAssertTrue((90...112).contains(count))
    }

    func testTouchWireIsOptionalAndCannotFakeOpticalMetrics() throws {
        let original = Packet(.frame, n: 1, ticket: 1, count: 1, fps: 30)
        let data = try JSONEncoder().encode(original)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("touch"))
        XCTAssertNil(try JSONDecoder().decode(Packet.self, from: data).touch)
        XCTAssertFalse(Packet(.left, n: 1, ticket: 1, touch: true).valid)
        XCTAssertFalse(Packet(.frame, n: 1, ticket: 1, count: 1, fps: 1, touch: true).valid)
        XCTAssertFalse(Packet(.frame, n: 1, ticket: 1, issue: 1, count: 1, touch: true).valid)
        XCTAssertTrue(Packet(.frame, n: 1, ticket: 1, count: 1, touch: true).valid)
    }

    func testIdleTouchArmDragAndModeChangeReturnToPreview() throws {
        let sink = Sink()
        let now = 1.0
        let host = Host(output: sink)
        host.connect(at: now)
        for i in 1...20 {
            let time = now + Double(i) / 10
            let ticket = try host.tick(at: time)
            try host.receive(Packet(.frame, n: UInt64(i), ticket: ticket.ticket, count: i, touch: true), at: time)
        }
        XCTAssertTrue(host.trackpad)
        XCTAssertEqual(host.frames, 0)
        XCTAssertEqual(host.moved, 0)
        XCTAssertTrue(sink.actions.isEmpty)
        XCTAssertTrue(host.arm(at: 3.01))
        let token = try host.tick(at: 3.02).ticket
        try host.receive(Packet(.drag, n: 21, ticket: token), at: 3.04)
        try host.receive(
            Packet(.frame, n: 22, ticket: token, delta: Vector(6, 2), count: 21, touch: true), at: 3.06)
        try host.receive(Packet(.frame, n: 23, ticket: token, delta: Vector(20, 4), count: 22, fps: 30), at: 3.08)
        XCTAssertEqual(sink.actions, ["down", "drag", "up"])
        XCTAssertFalse(host.trackpad || host.armed || host.dragging)
        XCTAssertEqual(host.frames, 1)
        XCTAssertThrowsError(try host.tick(at: 3.7))
        XCTAssertFalse(host.connected)
    }
}
