import GlideLink
import XCTest

final class RouteTests: XCTestCase {
    func testScopedLANHintsRoundTrip() throws {
        let original = Pairing()
        let hints = try XCTUnwrap(PairingRoute(port: 60001, addresses: ["192.168.1.2", "10.0.2.2", "172.28.0.1"]))
        let encoded = original.routed(hints).code
        let other = try XCTUnwrap(Pairing(code: encoded))
        XCTAssertEqual(original.name, other.name)
        XCTAssertEqual(hints, other.route)
        XCTAssertEqual(encoded, other.code)
        XCTAssertEqual(original.code, other.routed(nil).code)
        XCTAssertNil(Pairing(code: encoded + ",10.0.0.1"))
        XCTAssertNil(Pairing(code: encoded + "\n"))
    }

    func testRejectUnscopedDestinationsAndMalformedCodes() {
        let basic = Pairing().code
        let code = basic.replacingOccurrences(of: "DG1.", with: "DG2.")
        for address in [
            "", "localhost", "127.0.0.1", "example.org", "8.8.8.8", "10.0.0.1:45", "169.200.0.1",
            "172.32.0.1", "192.168.256.1", "10.0.0.01", "192.168.0.1,192.168.0.1",
        ] {
            XCTAssertNil(Pairing(code: code + ":3999:" + address))
        }
        for port in ["0", "80", "443", "65536", "08080", "+8000", "-7000"] {
            XCTAssertNil(Pairing(code: code + ":" + port + ":10.0.0.1"))
        }
        XCTAssertNil(Pairing(code: basic + ":5000:10.0.0.1"))
        XCTAssertNil(Pairing(code: code))
        XCTAssertNil(Pairing(code: basic + "=="))
    }
}
