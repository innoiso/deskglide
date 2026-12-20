import ApplicationServices
import CoreGraphics
import Foundation
import GlideCore

public final class QuartzPointer: PointerOutput {
    private var carry = Vector.zero
    private var lastPosition: CGPoint?
    private let post: (CGEvent) -> Void
    private let location: () -> CGPoint
    private let trust: () -> Bool
    private let screens: () -> [CGRect]
    private var lastClickTime = 0.0
    private var lastClickLocation = CGPoint.zero
    private var previousRight = false
    private var clickCount: Int64 = 0

    public convenience init() {
        self.init(
            post: { $0.post(tap: .cghidEventTap) },
            location: { CGEvent(source: nil)?.location ?? .zero },
            trust: { AXIsProcessTrusted() && CGPreflightPostEventAccess() },
            screens: {
                var count: UInt32 = 0
                CGGetActiveDisplayList(0, nil, &count)
                var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
                CGGetActiveDisplayList(count, &ids, &count)
                return ids.prefix(Int(count)).map(CGDisplayBounds)
            })
    }

    init(
        post: @escaping (CGEvent) -> Void, location: @escaping () -> CGPoint,
        trust: @escaping () -> Bool, screens: @escaping () -> [CGRect]
    ) {
        self.post = post
        self.location = location
        self.trust = trust
        self.screens = screens
    }
    public var permitted: Bool { trust() }

    public static func requestAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func bounded(_ point: CGPoint, in screens: [CGRect]) -> CGPoint {
        if screens.contains(where: { $0.contains(point) }) { return point }
        return screens.filter { !$0.isEmpty }.map { r in
            CGPoint(x: max(r.minX, min(r.maxX - 1, point.x)), y: max(r.minY, min(r.maxY - 1, point.y)))
        }.min { hypot($0.x - point.x, $0.y - point.y) < hypot($1.x - point.x, $1.y - point.y) } ?? point
    }

    public func move(_ delta: Vector, dragging: Bool) {
        let current = location()
        if let lastPosition, hypot(current.x - lastPosition.x, current.y - lastPosition.y) > 2 { carry = .zero }
        let raw = delta + carry
        let rounded = Vector(raw.x.rounded(), raw.y.rounded())
        carry = raw - rounded
        if rounded == .zero { return }
        let next = Self.bounded(CGPoint(x: current.x + rounded.x, y: current.y + rounded.y), in: screens())
        guard next != current,
            let event = CGEvent(
                mouseEventSource: nil, mouseType: dragging ? .leftMouseDragged : .mouseMoved,
                mouseCursorPosition: next, mouseButton: .left)
        else { return }
        event.setIntegerValueField(.mouseEventDeltaX, value: Int64(next.x - current.x))
        event.setIntegerValueField(.mouseEventDeltaY, value: Int64(next.y - current.y))
        lastPosition = next
        post(event)
    }

    public func click(right: Bool) {
        let p = location()
        let t = ProcessInfo.processInfo.systemUptime
        if previousRight == right && t - lastClickTime < 0.42
            && hypot(p.x - lastClickLocation.x, p.y - lastClickLocation.y) < 4
        {
            clickCount = min(3, clickCount + 1)
        } else {
            clickCount = 1
        }
        lastClickTime = t
        lastClickLocation = p
        previousRight = right
        let button: CGMouseButton = right ? .right : .left
        guard
            let down = CGEvent(
                mouseEventSource: nil, mouseType: right ? .rightMouseDown : .leftMouseDown,
                mouseCursorPosition: p, mouseButton: button),
            let up = CGEvent(
                mouseEventSource: nil, mouseType: right ? .rightMouseUp : .leftMouseUp,
                mouseCursorPosition: p, mouseButton: button)
        else { return }
        down.setIntegerValueField(.mouseEventClickState, value: clickCount)
        up.setIntegerValueField(.mouseEventClickState, value: clickCount)
        post(down)
        post(up)
    }

    public func hold(_ pressed: Bool) {
        lastClickTime = 0
        if let e = CGEvent(
            mouseEventSource: nil, mouseType: pressed ? .leftMouseDown : .leftMouseUp,
            mouseCursorPosition: location(), mouseButton: .left)
        {
            e.setIntegerValueField(.mouseEventClickState, value: 1)
            post(e)
        }
    }
    public func scroll(_ pixels: Int) {
        if let e = CGEvent(
            scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(pixels), wheel2: 0, wheel3: 0
        ) {
            post(e)
        }
    }
}
