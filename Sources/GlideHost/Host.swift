import Foundation
import GlideCore

/// This is the only route from wire commands to OS input.
public protocol PointerOutput: AnyObject {
    var permitted: Bool { get }
    func move(_ delta: Vector, dragging: Bool)
    func click(right: Bool)
    func hold(_ pressed: Bool)
    func scroll(_ pixels: Int)
}

public final class Host {
    private let output: PointerOutput
    private let previewOnly: Bool
    private var issued: [(UInt64, Double)] = []
    private var number: UInt64 = 0
    private var sequence: UInt64 = 0
    private var connectedAt = 0.0
    private var lastFrame: Double?
    private var heldSince: Double?
    private var recentClicks: [Double] = []
    private var recentPackets: [Double] = []
    public private(set) var connected = false
    public private(set) var armed = false
    public private(set) var trackpad = false
    private var sampleNumber = 0
    public private(set) var dragging = false
    public private(set) var issue = FlowIssue.settling
    public private(set) var frames = 0, fps = 0, confidence = 0, scroll = 0
    public private(set) var position = Vector(500, 300)
    public private(set) var lastAction = "Waiting for phone"
    public private(set) var received = 0
    public private(set) var moved = 0.0

    public init(output: PointerOutput, previewOnly: Bool = false) {
        self.output = output
        self.previewOnly = previewOnly
    }

    public func connect(at now: Double) {
        disconnect()
        connected = true
        connectedAt = now
        sequence = 0
        position = Vector(500, 300)
        sampleNumber = 0
        trackpad = false
        frames = 0
        fps = 0
        confidence = 0
        scroll = 0
        received = 0
        moved = 0
        lastAction = "Waiting for phone"
        recentClicks = []
        recentPackets = []
    }

    public func disconnect() {
        disarm()
        connected = false
        trackpad = false
        lastFrame = nil
        issue = .settling
        lastAction = "Disconnected"
    }

    public func canArm(at time: Double) -> Bool {
        guard connected, !previewOnly, !dragging, !armed, issue == .none, let lastFrame else { return false }
        return time >= lastFrame && time - lastFrame <= 0.25
    }

    @discardableResult public func arm(at time: Double) -> Bool {
        guard canArm(at: time), output.permitted else { return false }
        issued.removeAll()
        armed = true
        lastAction = "Mac control enabled"
        return true
    }

    public func disarm() {
        release()
        armed = false
        issued.removeAll()
        lastAction = "Preview only"
    }

    public func center() { position = Vector(500, 300) }

    public func tick(at now: Double) throws -> Ticket {
        guard connected else { throw WireError.invalid }
        let fresh = lastFrame.map { now - $0 <= 0.55 } ?? (now - connectedAt <= 6)
        guard fresh, now >= connectedAt else {
            disconnect()
            throw WireError.timedOut
        }
        if (armed && !output.permitted) || heldSince.map({ now - $0 > 20 }) == true { disarm() }
        number += 1
        issued.removeAll { now - $0.1 > 0.4 }
        issued.append((number, now))
        return Ticket(number, armed: armed)
    }

    public func receive(_ packet: Packet, at now: Double) throws {
        guard connected, packet.valid, packet.n == sequence + 1 else {
            disconnect()
            throw WireError.invalid
        }
        sequence = packet.n
        recentPackets.removeAll { now - $0 >= 1 }
        guard recentPackets.count < 180 else {
            disconnect()
            throw WireError.invalid
        }
        recentPackets.append(now)
        if let lastFrame, now - lastFrame > 0.55 {
            disconnect()
            throw WireError.timedOut
        }
        if packet.kind == .up || packet.kind == .pause { release() }
        // Older preview tickets may still be in flight after enabling or disabling.
        guard let grant = issued.first(where: { $0.0 == packet.ticket }),
            now >= grant.1, now - grant.1 <= 0.4
        else {
            if packet.ticket > number {
                disconnect()
                throw WireError.invalid
            }
            return
        }
        if armed && !output.permitted {
            disarm()
            return
        }
        received += 1
        if packet.kind == .frame {
            guard packet.count > sampleNumber, let quality = FlowIssue(rawValue: packet.issue) else {
                disconnect()
                throw WireError.stale
            }
            let touch = packet.touch == true
            let changed = sampleNumber > 0 && trackpad != touch
            if changed {
                // A held button or an authorization must not cross input sources.
                if armed { disarm() } else { release() }
                frames = 0
                lastAction = "Preview only"
            }
            if !touch { frames += changed ? 1 : packet.count - sampleNumber }
            if sampleNumber == 0 && touch { lastAction = "Trackpad ready" }
            sampleNumber = packet.count
            trackpad = touch
            fps = packet.fps
            confidence = packet.confidence
            lastFrame = now
            issue = quality
            if quality != .none {
                release()
                return
            }
            let delta = Vector(packet.dx, packet.dy)
            if delta == .zero { return }
            moved += delta.length
            position = Vector(
                min(1000, max(0, position.x + delta.x * 0.45)),
                min(600, max(0, position.y + delta.y * 0.45)))
            if armed { output.move(delta, dragging: dragging) }
            return
        }
        if packet.kind == .pause {
            issue = .paused
            return
        }
        guard let lastFrame, now - lastFrame <= 0.25, issue == .none else {
            release()
            return
        }
        switch packet.kind {
        case .left, .right, .drag:
            guard !dragging else { return }
            recentClicks.removeAll { now - $0 >= 1 }
            guard recentClicks.count < 12 else {
                disconnect()
                throw WireError.invalid
            }
            recentClicks.append(now)
            if packet.kind == .drag {
                if armed { output.hold(true) }
                dragging = true
                heldSince = now
                lastAction = "Dragging"
            } else {
                if armed { output.click(right: packet.kind == .right) }
                lastAction = packet.kind == .right ? "Right click" : "Left click"
            }
        case .scroll:
            if dragging { return }
            scroll += Int(packet.dy)
            if armed { output.scroll(Int(packet.dy)) }
            lastAction = packet.dy > 0 ? "Scroll up" : "Scroll down"
        case .up: lastAction = "Dropped"
        case .pause, .frame: break
        }
    }

    private func release() {
        if armed && dragging { output.hold(false) }
        if dragging { lastAction = "Released" }
        dragging = false
        heldSince = nil
    }
}
