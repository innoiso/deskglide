import Foundation
import GlideCore
import GlideHost
import XCTest

final class PixelLinkTests: XCTestCase {
    func testPhysicalCameraOverAuthorizedADB() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["GLIDE_PIXEL_LINK"] == "1", "Requires an explicit ADB hardware run"
        )
        let sink = Sink()
        let host = Host(output: sink, previewOnly: true)
        let receiver = Receiver(host: host)
        for cycle in 1...2 {
            let done = expectation(description: "Pixel link \(cycle)")
            var actions = Set<String>()
            var accepted = false
            var maxFrames = 0
            var acceptedFrames = 0
            var travel = 0.0
            var ended = false
            receiver.changed = {
                guard !ended else { return }
                if host.connected {
                    XCTAssertFalse(host.armed)
                    if host.frames > 0 { accepted = true }
                    maxFrames = max(maxFrames, host.frames)
                    acceptedFrames = host.received
                    travel = host.moved
                    actions.insert(host.lastAction)
                } else if accepted {
                    ended = true
                    done.fulfill()
                }
            }
            receiver.failed = { message in
                if !ended {
                    XCTFail(message)
                    ended = true
                    done.fulfill()
                }
            }
            receiver.pairAndroid()
            wait(for: [done], timeout: 14)
            print(
                "Pixel preview \(cycle) · frames \(maxFrames) · packets \(acceptedFrames) · path \(travel) · actions \(actions.sorted())"
            )
            XCTAssertTrue(accepted)
            XCTAssertTrue(ended)
            XCTAssertGreaterThan(acceptedFrames, 25)
            XCTAssertFalse(host.armed)
            XCTAssertFalse(host.dragging)
            XCTAssertTrue(sink.actions.isEmpty)
            receiver.changed = {}
            receiver.failed = { _ in }
            receiver.stop()
            // Allow the instrumentation runner to close/reopen the camera,
            // and the previous tunnel to be retired, before the next link.
            let ready = expectation(description: "Clean transport")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.75) { ready.fulfill() }
            wait(for: [ready], timeout: 4)
        }
    }
}
