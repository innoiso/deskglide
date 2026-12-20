import Foundation
import GlideCore
import GlideLink
import ImageIO
import XCTest

@testable import GlideHost

/// The emulator can reach a listening Mac through 10.0.2.2. The runner
/// transfers a QR image to instrumentation, never a key via argv or logs.
final class WifiPreviewTests: XCTestCase {
    func testMobileToMac() throws {
        guard let target = ProcessInfo.processInfo.environment["GLIDE_WIFI_TEST_DIR"] else {
            throw XCTSkip("Use scripts/test-wifi.sh with an isolated emulator.")
        }
        let sink = Sink()
        let host = Host(output: sink, previewOnly: true)
        let receiver = Receiver(host: host)
        let scene = ProcessInfo.processInfo.environment["GLIDE_WIFI_SCENE"] == "yes"
        let touch = ProcessInfo.processInfo.environment["GLIDE_WIFI_TOUCH"] == "yes"
        let ios = ProcessInfo.processInfo.environment["GLIDE_IOS_PREVIEW"] == "yes"
        let client = ios ? "iPhone simulator" : "Android emulator"
        for cycle in 1...((scene || ios) ? 1 : 2) {
            let url = URL(fileURLWithPath: target).appendingPathComponent("offer-\(cycle).png")
            defer { try? FileManager.default.removeItem(at: url) }
            let complete = expectation(description: "Wi-Fi preview exchange \(cycle)")
            var sent = false
            var connected = false
            var closed = false
            var actions = Set<String>()
            var total = 0
            var moved = 0.0
            var dropped = false
            var beforeMove = 0.0
            var sources: [Bool] = []
            var idleTouchSamples = 0
            var opticalIssues: [Int: Int] = [:]
            var closedWith = ""
            receiver.changed = {
                guard !closed else { return }
                if let offer = receiver.pairing, let port = receiver.listeningPort, !sent {
                    sent = true
                    let route = PairingRoute(port: port, addresses: ["10.0.2.2"])
                    let payload = offer.routed(route).code
                    let png = NSMutableData()
                    guard let qr = PairingImage.generate(payload),
                        let encoder = CGImageDestinationCreateWithData(png, "public.png" as CFString, 1, nil)
                    else {
                        XCTFail("Could not render a QR")
                        return
                    }
                    CGImageDestinationAddImage(encoder, qr, nil)
                    XCTAssertTrue(CGImageDestinationFinalize(encoder))
                    do { try (png as Data).write(to: url, options: .atomic) } catch {
                        XCTFail("QR transfer failed")
                    }
                }
                if host.connected {
                    connected = true
                    XCTAssertFalse(host.armed)
                    XCTAssertNil(receiver.pairing)
                    actions.insert(host.lastAction)
                    total = host.received
                    moved = host.moved
                    if touch && (host.trackpad || host.frames > 0) {
                        if sources.last != host.trackpad { sources.append(host.trackpad) }
                        if !host.trackpad {
                            opticalIssues[host.issue.rawValue, default: 0] += 1
                        }
                        if host.trackpad {
                            XCTAssertEqual(host.frames, 0)
                            XCTAssertEqual(host.fps, 0)
                            if host.lastAction == "Trackpad ready" && host.moved == 0 {
                                idleTouchSamples = host.received
                            }
                        }
                    }
                    if scene && !touch && !dropped && host.lastAction == "Dropped" {
                        beforeMove = host.moved
                        let trigger = url.deletingLastPathComponent().appendingPathComponent("shift.ready")
                        do { try Data([1]).write(to: trigger, options: .atomic) } catch {
                            XCTFail("Could not coordinate the virtual camera.")
                        }
                    }
                    dropped = dropped || host.lastAction == "Dropped"
                } else if connected {
                    closedWith = receiver.status
                    closed = true
                    complete.fulfill()
                }
            }
            receiver.pairPhone()
            wait(for: [complete], timeout: ios ? 110 : 36)
            receiver.changed = {}
            receiver.stop()
            XCTAssertTrue(sent && connected && closed)
            XCTAssertFalse(host.dragging || host.armed)
            XCTAssertEqual(sink.actions, [])
            XCTAssertGreaterThanOrEqual(total, 8)
            if touch {
                XCTAssertEqual(sources, ios ? [true] : [true, false, true])
                XCTAssertGreaterThanOrEqual(idleTouchSamples, 8)
                XCTAssertGreaterThan(moved, 30)
                XCTAssertTrue(actions.contains("Dropped"))
                let modes = sources.map { $0 ? "touch" : "optical" }.joined(separator: " → ")
                let name = ios ? "iPhone" : "Android"
                print(
                    "\(name) trackpad · \(idleTouchSamples) idle packets · \(modes) · \(moved) px · optical states \(opticalIssues) · \(closedWith)"
                )
            } else if scene {
                XCTAssertGreaterThan(total, 12)
                XCTAssertLessThanOrEqual(beforeMove, 3)
                XCTAssertGreaterThan(moved - beforeMove, 4)
                if connected && dropped && moved > beforeMove {
                    print(
                        "Android virtual camera · stationary path \(beforeMove) px · moving path \(moved-beforeMove) px."
                    )
                }
            } else {
                XCTAssertGreaterThan(moved, 25)
            }
            XCTAssertTrue(actions.isSuperset(of: ["Left click", "Right click", "Scroll up", "Dragging"]))
            XCTAssertEqual(dropped, cycle == 1)
            print(
                "\(client) → Mac preview \(cycle). \(total) packets, \(moved) px path, \(actions.sorted()). No system input."
            )
        }
    }
}
