import Foundation

/// Use inertial data to veto a lift or twist, never integrate it into cursor position.
public struct Motion: Sendable {
    public let gravityX, gravityY, gravityZ, verticalAcceleration, rotation: Double
    public init(
        gravityZ: Double, verticalAcceleration: Double, rotation: Double, gravityX: Double = 0,
        gravityY: Double = 0
    ) {
        self.gravityX = gravityX
        self.gravityY = gravityY
        self.gravityZ = gravityZ
        self.verticalAcceleration = verticalAcceleration
        self.rotation = rotation
    }
    public var lifting: Bool {
        abs(verticalAcceleration) > 0.12 || rotation > 0.85
    }
}

public enum Lens: String, Codable, CaseIterable, Sendable {
    case rear, overhead, mac
    public var label: String {
        switch self {
        case .rear: return "Rear · desk"
        case .overhead: return "Front · overhead"
        case .mac: return "Built-in Mac camera"
        }
    }
}

public struct AxisMap: Equatable, Sendable {
    let x, y: Vector

    public init(lens: Lens) {
        // Upright portrait, no AVFoundation mirroring. The front camera
        // looking up reverses the horizontal axis relative to the rear.
        x = Vector(lens == .overhead ? 1 : -1, 0)
        y = Vector(0, -1)
    }

    /// Invert the two measured directions. Each sweep is a nominal 50 mm.
    public init?(right a: Vector, away b: Vector) {
        let determinant = a.x * b.y - a.y * b.x
        guard (6...1000).contains(a.length), (6...1000).contains(b.length),
            abs(determinant) > 0.75 * a.length * b.length,
            (0.45...2.2).contains(a.length / b.length)
        else { return nil }
        x = Vector(b.y, -b.x) * (1 / determinant)
        y = Vector(a.y, -a.x) * (1 / determinant)
    }

    public func apply(_ v: Vector) -> Vector {
        Vector(v.x * x.x + v.y * x.y, v.x * y.x + v.y * y.y)
    }
}

public struct TrackingSample: Sendable {
    public let flow: Flow
    public let issue: FlowIssue
    public let imageDelta: Vector
    public let progress: Double
    public let noiseFloor: Double
    public var valid: Bool { issue == .none }
}

public struct Tracker {
    private var anchor: Luma?
    private var anchorTime = 0.0
    private var lastTime: Double?
    private var settleUntil = 0.0
    private var restingAngle: Motion?
    private var movedAt: Double?
    private var lastShock = 0.0

    private mutating func lifted(_ motion: Motion?, at time: Double) -> Bool {
        guard let m = motion else { return false }
        if m.lifting {
            lastShock = time
            return true
        }
        guard calibrated, let g = restingAngle else {
            restingAngle = m
            return false
        }
        let angle = hypot(hypot(g.gravityX - m.gravityX, g.gravityY - m.gravityY), g.gravityZ - m.gravityZ)
        if angle <= 0.21 {
            movedAt = nil
            return false
        }
        if movedAt == nil { movedAt = time }
        if let t = movedAt, time - t > 1, time - lastShock > 1 {
            restingAngle = m
            movedAt = nil
            return false
        }
        return true
    }
    private var goodFrames = 0
    private var noise: [Double] = []
    public private(set) var calibrated = false
    public private(set) var floor = 0.30
    public static let required = 18

    public init() {}

    public mutating func reset() { self = Self() }

    public mutating func reposition(at time: Double) {
        anchor = nil
        settleUntil = time + 0.18
        goodFrames = 0
        noise.removeAll(keepingCapacity: true)
    }

    public mutating func process(
        _ frame: Luma, at time: Double, motion: Motion? = nil,
        paused: Bool = false
    ) -> TrackingSample {
        let gap = lastTime.map { time - $0 } ?? 0
        lastTime = time
        if gap > 0.20 || gap < 0 { reposition(at: time) }
        let flow = (anchor ?? frame).flow(to: frame)
        let result = { (issue: FlowIssue, delta: Vector, floor: Double, progress: Double) in
            TrackingSample(flow: flow, issue: issue, imageDelta: delta, progress: progress, noiseFloor: floor)
        }
        let progress = calibrated ? 1 : Double(noise.count) / Double(Self.required)
        if paused || lifted(motion, at: time) {
            reposition(at: time)
            return result(paused ? .paused : .lifted, .zero, floor, calibrated ? 1 : 0)
        }
        if flow.issue != .none {
            anchor = frame
            anchorTime = time
            goodFrames = 0
            noise.removeAll(keepingCapacity: true)
            return result(flow.issue, .zero, floor, calibrated ? 1 : 0)
        }
        goodFrames += 1
        if time < settleUntil || anchor == nil || goodFrames < 3 {
            anchor = frame
            anchorTime = time
            return result(.settling, .zero, floor, progress)
        }
        if !calibrated {
            anchor = frame
            anchorTime = time
            if flow.shift.length > 0.55 {
                noise.removeAll(keepingCapacity: true)
            } else {
                noise.append(flow.shift.length)
            }
            if noise.count >= Self.required {
                let p90 = noise.sorted()[Int(Double(Self.required) * 0.9)]
                floor = min(0.75, max(0.28, p90 * 2.5))
                calibrated = true
            }
            return result(.calibrating, .zero, floor, Double(noise.count) / Double(Self.required))
        }
        // Accumulate sub-pixel motion against a fixed reference. Expire it
        // periodically so exposure drift cannot build up indefinitely.
        if flow.shift.length < floor {
            if time - anchorTime > 0.25 {
                anchor = frame
                anchorTime = time
            }
            return result(.none, .zero, floor, 1)
        }
        anchor = frame
        anchorTime = time
        return result(.none, flow.shift, floor, 1)
    }
}

public struct PointerMapping {
    public private(set) var axes: AxisMap
    public private(set) var gain: Double
    public var sensitivity = 1.0
    public var reverseX = false
    public var reverseY = false

    public init(lens: Lens) {
        axes = AxisMap(lens: lens)
        gain = lens == .overhead ? 20 : 6
    }

    @discardableResult
    public mutating func learn(right: Vector, away: Vector) -> Bool {
        guard let map = AxisMap(right: right, away: away) else { return false }
        axes = map
        gain = 650
        reverseX = false
        reverseY = false
        return true
    }

    public func pointer(_ delta: Vector) -> Vector {
        let v = axes.apply(delta) * (gain * min(4, max(0.1, sensitivity)))
        return Vector(reverseX ? -v.x : v.x, reverseY ? -v.y : v.y).limited(to: 96)
    }
}
