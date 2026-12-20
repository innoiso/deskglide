import CoreImage
import GlideCore
import GlideLink
import Network
import UIKit
import XCTest

@testable import DeskGlide

#if targetEnvironment(simulator)
    /// scripts/test-ios-link.sh delivers a fresh QR only to the simulator's app container.
    /// The simulator shares the Mac loopback interface. No camera or system input is used.
    @MainActor final class LinkTests: XCTestCase {
        func testMacTrackpad() async throws {
            let fixture = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("glide-test-offer.png")
            guard FileManager.default.fileExists(atPath: fixture.path) else {
                throw XCTSkip("Use scripts/test-ios-link.sh for the simulator-to-Mac test.")
            }
            let png = try Data(contentsOf: fixture)
            try FileManager.default.removeItem(at: fixture)
            // The simulator has no rear camera. Decode the rendered pixels on CPU.
            let image = try XCTUnwrap(CIImage(data: png))
            let reader = try XCTUnwrap(
                CIDetector(
                    ofType: CIDetectorTypeQRCode,
                    context: CIContext(options: [.useSoftwareRenderer: true]),
                    options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
            let code = try XCTUnwrap((reader.features(in: image).first as? CIQRCodeFeature)?.messageString)
            let offer = try XCTUnwrap(Pairing(code: code))
            let port = try XCTUnwrap(offer.route.flatMap { NWEndpoint.Port(rawValue: $0.port) })
            let model = Controller(requestAccess: { _ in XCTFail("Camera requested in simulator") })
            model.state = .pairing
            model.openLink(
                NWConnection(host: .ipv4(.loopback), port: port, using: offer.parameters()), touch: true)
            defer { model.stop() }
            for _ in 0..<100 {
                if model.state == .trackpad || model.state == .idle { break }
                try await Task.sleep(nanoseconds: 50_000_000)
            }
            XCTAssertEqual(model.state, .trackpad, model.hint)
            XCTAssertTrue(model.paired)
            XCTAssertFalse(model.armed || model.cameraOn)
            XCTAssertNil(model.capture)
            try await Task.sleep(nanoseconds: 1_300_000_000)
            XCTAssertTrue(model.paired)
            var pad = Trackpad()
            func contact(_ count: Int, _ ms: Int64, _ x: Double = 50, _ y: Double = 75) {
                if let event = pad.update(count, center: Vector(x, y), at: ms) {
                    model.touch(event.0, delta: event.1)
                }
            }
            contact(1, 0)
            contact(1, 50, 70, 63)
            contact(0, 70)
            contact(1, 100)
            contact(0, 165)
            contact(2, 250)
            contact(0, 310)
            contact(2, 390)
            contact(2, 430, 50, 47)
            contact(0, 450)
            contact(1, 600)
            contact(1, 950)
            XCTAssertTrue(model.dragging)
            contact(1, 1000, 68, 91)
            contact(0, 1100)
            XCTAssertFalse(model.dragging)
            try await Task.sleep(nanoseconds: 300_000_000)
            XCTAssertTrue(model.paired)
            model.inactive(background: true)
            XCTAssertFalse(model.armed || model.paired || model.dragging)
            XCTAssertEqual(model.state, .idle)
        }
    }
#endif
