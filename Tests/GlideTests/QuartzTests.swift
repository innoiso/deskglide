import ApplicationServices
import GlideCore
import XCTest

@testable import GlideHost

final class QuartzTests: XCTestCase {
    func testNativeEventsWithoutPostingToDesktop() {
        var made: [CGEvent] = []
        let q = QuartzPointer(
            post: { made.append($0) }, location: { CGPoint(x: 8, y: 12) },
            trust: { true }, screens: { [CGRect(x: 0, y: 0, width: 100, height: 100)] })
        q.move(Vector(5, 3), dragging: false)
        q.click(right: false)
        q.click(right: true)
        q.hold(true)
        q.move(Vector(0, -30), dragging: true)
        q.hold(false)
        q.scroll(44)
        XCTAssertEqual(
            made.map(\.type),
            [
                .mouseMoved, .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
                .leftMouseDown, .leftMouseDragged, .leftMouseUp, .scrollWheel,
            ])
        XCTAssertEqual(made[0].location, CGPoint(x: 13, y: 15))
        XCTAssertEqual(made[6].location, CGPoint(x: 8, y: 0))
        XCTAssertEqual(made[8].getIntegerValueField(.scrollWheelEventPointDeltaAxis1), 44)
    }

    func testMultiDisplayClamping() {
        let screens = [
            CGRect(x: 0, y: 0, width: 100, height: 80), CGRect(x: -100, y: -30, width: 100, height: 80),
        ]
        XCTAssertEqual(QuartzPointer.bounded(CGPoint(x: -15, y: 8), in: screens), CGPoint(x: -15, y: 8))
        XCTAssertEqual(QuartzPointer.bounded(CGPoint(x: 102, y: 100), in: screens), CGPoint(x: 99, y: 79))
    }
}
