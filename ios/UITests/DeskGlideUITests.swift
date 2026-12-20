import XCTest

final class DeskGlideUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        #if !targetEnvironment(simulator)
            throw XCTSkip("Isolated simulator fixture only")
        #endif
        continueAfterFailure = false
    }

    private func launch(_ flags: String...) {
        app.launchArguments = flags
        app.launch()
    }

    private func button(_ identifier: String) -> XCUIElement {
        let b = app.buttons[identifier]
        XCTAssertTrue(b.waitForExistence(timeout: 6), identifier)
        XCTAssertTrue(b.isHittable, identifier)
        return b
    }

    private func picture(_ label: String) {
        let note = XCTAttachment(screenshot: app.screenshot())
        note.name = label
        note.lifetime = .keepAlways
        add(note)
    }

    private func includes(_ value: String) -> Bool {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", value)).firstMatch.exists
    }

    func testGuideAndTrackpad() {
        launch("--reset-layout")
        _ = button("home.trackpad")
        picture("ios-home")
        button("home.mouse").tap()
        button("guide.play").tap()
        _ = button("guide.cancel")
        XCTAssertTrue(includes("anything stable that slides easily"))
        picture("ios-guide")
        button("guide.play").tap()
        button("guide.cancel").tap()
        button("home.trackpad").tap()
        let pad = app.descendants(matching: .any)["trackpad.surface"]
        XCTAssertTrue(pad.waitForExistence(timeout: 5))
        XCTAssertTrue(includes("Camera off"))
        picture("ios-trackpad")
        pad.tap()
        XCTAssertTrue(includes("Left click"))
        pad.twoFingerTap()
        XCTAssertTrue(includes("Right click"))
        pad.swipeRight()
        pad.press(forDuration: 0.52)
        XCTAssertTrue(includes("Released"))
        button("trackpad.stop").tap()
        button("setup.guide").tap()
        button("guide.done").tap()
        _ = button("home.pair")
        app.terminate()
    }

    func testMoveAndResizeKeysPersist() {
        launch("--layout-fixture", "--reset-layout")
        button("home.mouse").tap()
        button("guide.done").tap()
        let key = button("mouse.left")
        let initial = key.frame
        XCTAssertFalse(includes("CURSOR PREVIEW"))
        picture("ios-mouse-fixture")
        button("mouse.adjust").tap()
        let position = app.sliders["mouse.position"]
        let height = app.sliders["mouse.height"]
        XCTAssertTrue(height.waitForExistence(timeout: 4))
        height.adjust(toNormalizedSliderPosition: 0.75)
        position.adjust(toNormalizedSliderPosition: 0.6)
        picture("ios-adjust-fixture")
        button("mouse.done").tap()
        XCTAssertGreaterThan(key.frame.height, initial.height + 45)
        XCTAssertGreaterThan(key.frame.minY, initial.minY + 35)
        let saved = key.frame
        app.terminate()
        launch("--layout-fixture")
        button("home.mouse").tap()
        let restored = button("mouse.left")
        XCTAssertFalse(app.buttons["guide.done"].exists)
        XCTAssertEqual(restored.frame.minY, saved.minY, accuracy: 2)
        XCTAssertEqual(restored.frame.height, saved.height, accuracy: 2)
        button("mouse.adjust").tap()
        button("Reset").tap()
        button("mouse.done").tap()
        XCTAssertEqual(restored.frame.height, initial.height, accuracy: 2)
        button("mouse.trackpad").tap()
        button("trackpad.stop").tap()
    }
}
