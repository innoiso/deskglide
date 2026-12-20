import GlideCamera
import GlideCore
import XCTest

@testable import DeskGlide

@MainActor final class ControllerTests: XCTestCase {
    func testPreviewAndRelease() {
        let model = Controller()
        XCTAssertEqual(model.state, .idle)
        XCTAssertFalse(model.armed)
        model.gesture(.left)
        XCTAssertEqual(model.action, "Left click")
        model.gesture(.right)
        XCTAssertEqual(model.action, "Right click")
        model.gesture(.drag)
        XCTAssertTrue(model.dragging)
        model.lift(true)
        XCTAssertFalse(model.dragging)
        model.stop()
        XCTAssertFalse(model.paired)
        XCTAssertFalse(model.armed)
    }
    func testDeniedAccessAndStoppedPermissionPrompt() {
        let denied = Controller(requestAccess: { reply in reply(.denied) })
        denied.begin(.scan)
        XCTAssertEqual(denied.state, .idle)
        XCTAssertTrue(denied.settingsNeeded)
        XCTAssertNil(denied.capture)
        var pending: ((Access) -> Void)?
        let model = Controller(requestAccess: { pending = $0 })
        model.begin(.tracking(.rear))
        model.inactive(background: true)
        pending?(.granted)
        model.active()
        XCTAssertEqual(model.state, .idle)
        XCTAssertNil(model.capture)
        XCTAssertFalse(model.armed)
    }

    func testLensSettingsSurviveRestart() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let a = Controller(defaults: defaults)
        a.speed = 2.3
        a.flipX = true
        a.lens = .overhead
        XCTAssertFalse(a.flipX)
        a.flipY = true
        let b = Controller(defaults: defaults)
        XCTAssertEqual(b.lens, .overhead)
        XCTAssertTrue(b.flipY)
        XCTAssertEqual(b.speed, 2.3)
        b.clearAxes()
        XCTAssertFalse(b.flipY)
        b.lens = .rear
        XCTAssertTrue(b.flipX)
    }

    func testSimulatorCaptureEndsWithoutFrames() async throws {
        #if targetEnvironment(simulator)
            let capture = Capture(.scan)
            let done = expectation(description: "Camera unavailable")
            capture.started = { _ in XCTFail("Unexpected camera on simulator") }
            capture.finished = { report in
                XCTAssertTrue(report.stopped)
                XCTAssertNotNil(report.error)
                done.fulfill()
            }
            capture.start()
            await fulfillment(of: [done], timeout: 5)
            XCTAssertFalse(capture.session.isRunning)
        #else
            throw XCTSkip("Simulator only")
        #endif
    }
}
