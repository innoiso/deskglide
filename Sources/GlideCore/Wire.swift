import Foundation

public enum Action: String, Codable, Sendable {
    case frame, left, right, drag, up, scroll, pause
}

/// Numeric, bounded wire protocol shared with the Android app.
/// Each packet echoes a recent receiver ticket. No synchronized wall clocks.
public struct Packet: Codable, Equatable, Sendable {
    public let n, ticket: UInt64
    public let kind: Action
    public let dx, dy: Double
    public let issue, count, fps, confidence: Int

    /// Absent on optical samples and on the original 1.3 wire format.
    public let touch: Bool?

    public init(
        _ kind: Action, n: UInt64, ticket: UInt64, delta: Vector = .zero, issue: Int = 0,
        count: Int = 0, fps: Int = 0, confidence: Int = 0, touch: Bool = false
    ) {
        self.kind = kind
        self.n = n
        self.ticket = ticket
        dx = delta.x
        dy = delta.y
        self.issue = issue
        self.count = count
        self.fps = fps
        self.confidence = confidence
        self.touch = touch ? true : nil
    }

    public var valid: Bool {
        guard n > 0, ticket > 0, dx.isFinite, dy.isFinite, count >= 0, count < Int.max,
            FlowIssue(rawValue: issue) != nil, (0...240).contains(fps), (0...100).contains(confidence)
        else { return false }
        if touch == true {
            guard kind == .frame, fps == 0, confidence == 0,
                issue == 0 || issue == FlowIssue.paused.rawValue
            else { return false }
        }
        if kind == .frame {
            return count > 0 && hypot(dx, dy) <= 96.001 && (issue == 0 || (dx == 0 && dy == 0))
        }
        guard count == 0, issue == 0, confidence == 0, fps == 0, dx == 0 else { return false }
        return kind == .scroll ? abs(dy) <= 80 && dy.rounded() == dy : dy == 0
    }
}

public struct Ticket: Codable, Equatable, Sendable {
    public let ticket: UInt64
    public let armed: Bool
    public init(_ n: UInt64, armed: Bool) {
        ticket = n
        self.armed = armed
    }
}

public enum WireError: Error { case invalid, tooLarge, stale, timedOut }

public struct Lines<T: Decodable> {
    private var line = Data()
    public init() {}
    public mutating func decode(_ data: Data) throws -> [T] {
        var decoded: [T] = []
        for byte in data {
            if byte == 10 {
                guard !line.isEmpty else { throw WireError.invalid }
                decoded.append(try JSONDecoder().decode(T.self, from: line))
                line.removeAll(keepingCapacity: true)
            } else {
                guard line.count < 320 else { throw WireError.tooLarge }
                line.append(byte)
            }
        }
        return decoded
    }
}

public func encodeLine(_ value: some Encodable) throws -> Data {
    var data = try JSONEncoder().encode(value)
    guard data.count <= 320 else { throw WireError.tooLarge }
    data.append(10)
    return data
}
