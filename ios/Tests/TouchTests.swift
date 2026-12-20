import GlideCore
import UIKit
import XCTest

@testable import DeskGlide

@MainActor final class TouchTests: XCTestCase {
    func testOfflineTrackpadNeedsNoCameraAndBackgroundEndsDrag() {
        let model = Controller(requestAccess: { _ in XCTFail("Unexpected camera request") })
        model.trackpad()
        XCTAssertEqual(model.state, .trackpad)
        XCTAssertNil(model.capture)
        XCTAssertFalse(model.cameraOn)
        model.touch(.frame, delta: Vector(40, -18))
        XCTAssertGreaterThan(model.position.x, 0.5)
        XCTAssertLessThan(model.position.y, 0.5)
        model.touch(.right)
        XCTAssertEqual(model.action, "Right click")
        model.touch(.scroll, delta: Vector(0, 20))
        XCTAssertEqual(model.action, "Scroll 20")
        model.touch(.drag)
        XCTAssertTrue(model.dragging)
        model.inactive(background: false)
        XCTAssertEqual(model.state, .idle)
        XCTAssertFalse(model.dragging)
        XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)
        let end = model.position
        model.touch(.frame, delta: Vector(-5, 7))
        XCTAssertEqual(model.position, end)
    }

    func testScanPermissionDeniedCanReturnToTrackpad() {
        let model = Controller(requestAccess: { reply in reply(.denied) })
        model.trackpad()
        model.pairTrackpad()
        XCTAssertEqual(model.state, .idle)
        XCTAssertTrue(model.settingsNeeded)
        XCTAssertNil(model.capture)
        model.trackpad()
        XCTAssertEqual(model.state, .trackpad)
        model.switchToMouse()
        XCTAssertTrue(model.settingsNeeded)
        XCTAssertNil(model.capture)
        model.stop()
    }

    func testButtonBoundsAllSizes() {
        for room: CGFloat in [0, 45, 100, 210, 568, 880] {
            for position in [-1.0, 0, 0.65, 1, 2] {
                for height in [-9.0, 120, 299, 999] {
                    let layout = ButtonLayout(available: room, requested: height, position: position)
                    XCTAssertGreaterThanOrEqual(layout.top, 0)
                    XCTAssertLessThanOrEqual(layout.top + layout.height, room + 0.001)
                    XCTAssertGreaterThanOrEqual(layout.height, min(88, room))
                }
            }
        }
    }

    func testGuideShowsStableHeightAndSurfacesMoveTogether() {
        for name in ["glide-phone", "glide-box", "glide-lid", "glide-beam", "glide-paper", "glide-gap"] {
            XCTAssertNotNil(UIImage(named: name))
        }
        for (offset, example) in [(0.0, LiftPose.Support.box), (4.5, .lid)] {
            let first = LiftPose(seconds: offset)
            let rest = LiftPose(seconds: offset + LiftPose.stillTime)
            let moving = LiftPose(seconds: offset + 2.26)
            XCTAssertEqual(rest.support, example)
            XCTAssertEqual(moving.support, example)
            XCTAssertGreaterThan(first.lift, rest.lift)
            XCTAssertGreaterThan(first.supportOffset, 200)
            XCTAssertEqual(rest.supportOffset, 0)
            XCTAssertEqual(rest.light, 1)
            XCTAssertEqual(moving.lift, 0)
            XCTAssertEqual(moving.supportOffset, 0)
            XCTAssertEqual(moving.light, 1)
            XCTAssertGreaterThan(abs(moving.glide), 20)
        }
        XCTAssertEqual(LiftPose(seconds: 9).support, .box)
        XCTAssertEqual(LiftPose(seconds: 0).lift, LiftPose(seconds: 9).lift)
    }
}
