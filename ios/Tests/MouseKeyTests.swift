import XCTest

@testable import DeskGlide

@MainActor final class MouseKeyTests: XCTestCase {
    func testTopKeysDragScrollAndLiftInPreview() {
        let model = Controller()
        let keys = KeyRow(model)
        model.usable = true
        keys.press(keys.left, y: 0)
        keys.ended(keys.left)
        XCTAssertEqual(model.action, "Left click")
        keys.press(keys.right, y: 40)
        keys.moveRight(to: 43)
        keys.ended(keys.right)
        XCTAssertEqual(model.action, "Right click")
        keys.press(keys.right, y: 50)
        keys.moveRight(to: 20)
        keys.ended(keys.right)
        XCTAssertEqual(model.action, "Scroll 30")
        keys.press(keys.left, y: 0)
        keys.timer?.fire()
        XCTAssertTrue(model.dragging)
        keys.press(keys.right, y: 0)
        XCTAssertTrue(model.paused)
        XCTAssertFalse(model.dragging)
        keys.ended(keys.left)
        XCTAssertTrue(model.paused)
        keys.ended(keys.right)
        XCTAssertFalse(model.paused)
        XCTAssertEqual(model.action, "Released")
    }

    func testEditingDuringLiftDoesNotResumeTracking() {
        let model = Controller()
        let keys = KeyRow(model)
        model.usable = true
        keys.press(keys.left, y: 10)
        keys.press(keys.right, y: 10)
        XCTAssertTrue(model.paused)
        keys.cancel(keepPaused: true)
        XCTAssertFalse(keys.leftHeld || keys.rightHeld || keys.chord || model.dragging)
        XCTAssertTrue(model.paused)
        model.lift(false)
        XCTAssertFalse(model.paused)
    }

    func testTopKeysDropStaleInputs() {
        let model = Controller()
        let keys = KeyRow(model)
        keys.press(keys.left, y: 0)
        model.usable = true
        keys.tracking(true)
        keys.ended(keys.left)
        keys.press(keys.right, y: 80)
        keys.tracking(false)
        keys.tracking(true)
        keys.moveRight(to: 40)
        keys.ended(keys.right)
        keys.press(keys.left, y: 0)
        model.armed = true
        keys.tracking(true)
        keys.timer?.fire()
        keys.ended(keys.left)
        keys.press(keys.right, y: 0)
        keys.cancel()
        XCTAssertEqual(model.action, "Preview only")
        XCTAssertFalse(model.dragging || model.paused)
        XCTAssertFalse(keys.leftHeld || keys.rightHeld)
    }
}
