import GlideCore
import GlideHost
import GlideLink
import XCTest

final class Sink: PointerOutput {
    var permitted = true
    var actions: [String] = []
    var delta = Vector.zero
    func move(_ delta: Vector, dragging: Bool) {
        actions.append(dragging ? "drag" : "move")
        self.delta = delta
    }
    func click(right: Bool) { actions.append(right ? "right" : "left") }
    func hold(_ pressed: Bool) { actions.append(pressed ? "down" : "up") }
    func scroll(_ pixels: Int) { actions.append("scroll \(pixels)") }
}

final class SafetyTests: XCTestCase {
    let sink = Sink()
    lazy var host = Host(output: sink)
    var n: UInt64 = 0
    var ticket: UInt64 = 0
    var index = 0
    var time = 20.0

    private func tick() throws { ticket = try host.tick(at: time).ticket }

    private func send(_ kind: Action, _ delta: Vector = .zero, issue: FlowIssue = .none) throws {
        n += 1
        if kind == .frame { index += 1 }
        let p = Packet(
            kind, n: n, ticket: ticket, delta: delta, issue: issue.rawValue, count: kind == .frame ? index : 0)
        try host.receive(p, at: time)
    }

    private func connect() throws {
        host.connect(at: time)
        n = 0
        index = 0
        try tick()
        try send(.frame)
    }
    private func arm() throws {
        try connect()
        XCTAssertTrue(host.arm(at: time))
        try tick()
        try send(.frame)
    }

    func testPreviewDefaultAndNoRemoteActivation() throws {
        try connect()
        try send(.frame, Vector(10, 5))
        try send(.left)
        try send(.drag)
        try send(.up)
        XCTAssertEqual(sink.actions, [])
        XCTAssertGreaterThan(host.position.x, 500)
        XCTAssertFalse(host.armed)
        XCTAssertTrue(host.arm(at: time))
        try send(.left)  // still echoing an old preview ticket
        XCTAssertEqual(sink.actions, [])
        try tick()
        try send(.frame)
        try send(.left)
        try send(.right)
        try send(.scroll, Vector(0, -10))
        try send(.drag)
        try send(.frame, Vector(3, 4))
        try send(.up)
        XCTAssertEqual(sink.actions, ["left", "right", "scroll -10", "down", "drag", "up"])
        host.disarm()
        try send(.right)
        XCTAssertEqual(sink.actions.last, "up")
    }

    func testLiftStallDisconnectAndReconnectReleaseExactlyOnce() throws {
        try arm()
        try send(.drag)
        try send(.frame, issue: .lifted)
        try send(.drag)
        XCTAssertEqual(sink.actions, ["down", "up"])
        try send(.frame)
        try send(.drag)
        time += 0.6
        XCTAssertThrowsError(try tick())
        host.disconnect()
        XCTAssertEqual(sink.actions, ["down", "up", "down", "up"])
        try connect()
        XCTAssertFalse(host.armed)
        try send(.left)
        try send(.frame, Vector(2, 2))
        XCTAssertEqual(sink.actions.count, 4)
    }

    func testDeniedCameraAndAccessibilityFailClosed() throws {
        XCTAssertEqual(Access.denied.action, .showSettings)
        XCTAssertEqual(Access.restricted.action, .blocked)
        XCTAssertEqual(Access.notDetermined.action, .ask)
        XCTAssertEqual(Access.granted.action, .begin)
        try connect()
        sink.permitted = false
        XCTAssertFalse(host.arm(at: time))
        sink.permitted = true
        try send(.frame, issue: .dark)
        XCTAssertFalse(host.arm(at: time))
        try send(.frame)
        XCTAssertTrue(host.arm(at: time))
        try tick()
        try send(.drag)
        sink.permitted = false
        try tick()
        XCTAssertFalse(host.armed)
        XCTAssertEqual(sink.actions, ["down", "up"])
    }

    func testBadFramesAndReplayStopImmediately() throws {
        try arm()
        try send(.drag)
        XCTAssertThrowsError(try send(.frame, Vector(97, 0)))
        XCTAssertFalse(host.connected)
        XCTAssertEqual(sink.actions, ["down", "up"])
        try arm()
        XCTAssertThrowsError(try host.receive(Packet(.left, n: n, ticket: ticket), at: time))
        XCTAssertFalse(host.armed)
        XCTAssertFalse(Packet(.frame, n: 1, ticket: 2, delta: Vector(.infinity, 0), count: 1).valid)
        XCTAssertFalse(Packet(.frame, n: 1, ticket: 2, delta: Vector(1, 0), issue: 3, count: 1).valid)
        XCTAssertFalse(Packet(.scroll, n: 1, ticket: 2, delta: Vector(0, 100)).valid)
        XCTAssertFalse(Packet(.frame, n: 1, ticket: 2, issue: 99, count: 1).valid)
    }

    func testStaleTicketCannotInjectOrExtendDeadline() throws {
        try arm()
        time += 0.43
        try send(.frame, Vector(1, 1))
        try send(.left)
        XCTAssertTrue(sink.actions.isEmpty)
        time += 0.15
        XCTAssertThrowsError(try send(.frame))
        XCTAssertFalse(host.connected)
    }

    func testMalformedLinesAndChunkBoundaries() throws {
        var parser = Lines<Packet>()
        let p = Packet(.frame, n: 3, ticket: 1, delta: Vector(2, 3), count: 7)
        let encoded = try encodeLine(p)
        XCTAssertEqual(try parser.decode(encoded.prefix(8)), [])
        XCTAssertEqual(try parser.decode(encoded.dropFirst(8) + encoded), [p, p])
        var bad = Lines<Packet>()
        XCTAssertThrowsError(try bad.decode(Data(repeating: 65, count: 321)))
        var unknown = Lines<Packet>()
        XCTAssertThrowsError(try unknown.decode(Data("{\"kind\":\"enable\"}\n".utf8)))
        XCTAssertNil(Pairing(code: "DG1.other.bad"))
        let pairing = Pairing()
        XCTAssertEqual(Pairing(code: pairing.code)?.code, pairing.code)
    }

    func testEmergencyStopDuringDragAndForcedPreview() throws {
        try arm()
        try send(.drag)
        host.disconnect()
        host.disconnect()
        XCTAssertEqual(sink.actions, ["down", "up"])
        host = Host(output: sink, previewOnly: true)
        try connect()
        XCTAssertFalse(host.arm(at: time))
    }

    func testImageToPreviewToBoundedSink() throws {
        try connect()
        var tracker = Tracker()
        let frame = texture(cell: 3)
        let map = PointerMapping(lens: .rear)
        for i in 0..<28 { _ = tracker.process(frame, at: Double(i) / 30) }
        let one = frame.testShift(x: -5, y: 3)
        let first = tracker.process(one, at: 1)
        try send(.frame, map.pointer(first.imageDelta), issue: first.issue)
        XCTAssertGreaterThan(host.position.x, 509)
        XCTAssertLessThan(host.position.y, 296)
        XCTAssertTrue(sink.actions.isEmpty)
        XCTAssertTrue(host.arm(at: time))
        try tick()
        let next = tracker.process(frame, at: 1.04)
        try send(.frame, map.pointer(next.imageDelta), issue: next.issue)
        XCTAssertEqual(sink.delta.x, -30, accuracy: 0.4)
        XCTAssertEqual(sink.delta.y, 18, accuracy: 0.4)
    }
}
