import Foundation
import GlideFlow

public struct Vector: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double
    public init(_ x: Double = 0, _ y: Double = 0) {
        self.x = x
        self.y = y
    }
    public static let zero = Vector()
    public var length: Double { hypot(x, y) }
    public static func + (a: Self, b: Self) -> Self { Self(a.x + b.x, a.y + b.y) }
    public static func - (a: Self, b: Self) -> Self { Self(a.x - b.x, a.y - b.y) }
    public static func * (a: Self, b: Double) -> Self { Self(a.x * b, a.y * b) }
    public func limited(to cap: Double) -> Self { length > cap ? self * (cap / length) : self }
}

/// The only image representation used after sampling. No encoder or file I/O.
public struct Luma: Sendable {
    public static let side = Int(GLIDE_SIDE)
    public let pixels: [UInt8]

    public init?(_ pixels: [UInt8]) {
        guard pixels.count == Self.side * Self.side else { return nil }
        self.pixels = pixels
    }

    public init?(plane: UnsafePointer<UInt8>, width: Int, height: Int, stride: Int) {
        var output = [UInt8](repeating: 0, count: Self.side * Self.side)
        guard glide_sample(plane, Int32(width), Int32(height), Int32(stride), &output) == 1 else { return nil }
        pixels = output
    }

    public func flow(to next: Luma) -> Flow {
        let e = glide_estimate(pixels, next.pixels)
        return Flow(
            shift: Vector(e.dx, e.dy), confidence: e.confidence, light: e.brightness,
            contrast: e.contrast, detail: e.detail, margin: e.margin,
            issue: FlowIssue(rawValue: Int(e.code)) ?? .unstable)
    }

    /// A control for the optics test only. Creates a shifted copy in memory.
    public func testShift(x: Int, y: Int) -> Self {
        let n = Self.side
        var copy = pixels
        for j in 0..<n {
            for i in 0..<n {
                let sx = min(n - 1, max(0, i - x))
                let sy = min(n - 1, max(0, j - y))
                copy[j * n + i] = pixels[sy * n + sx]
            }
        }
        return Self(copy)!
    }
}

public enum FlowIssue: Int, Codable, CaseIterable, Sendable {
    case none, dark, bright, flat, ambiguous, unstable, lifted, settling, calibrating, paused

    public var advice: String {
        switch self {
        case .none: return "Tracking"
        case .dark: return "Too dark. Raise the lens and add side light."
        case .bright: return "Glare. Use matte paper or softer light."
        case .flat: return "No detail. Increase clearance or use a printed pattern."
        case .ambiguous: return "Pattern unclear. Try matte paper or change lighting."
        case .unstable: return "Surface lost. Check focus and glare."
        case .lifted: return "Lift detected. Set the phone down."
        case .settling: return "Finding the surface…"
        case .calibrating: return "Hold still to calibrate."
        case .paused: return "Paused. Reposition the phone."
        }
    }
}

public struct Flow: Sendable {
    public var shift: Vector
    public var confidence, light, contrast, detail, margin: Double
    public var issue: FlowIssue
}
