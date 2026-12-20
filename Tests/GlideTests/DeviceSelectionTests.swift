import XCTest

@testable import GlideHost

final class DeviceSelectionTests: XCTestCase {
    func testDeveloperBridgeHonorsSelectedHardware() throws {
        let list = """
            List of devices attached
            emulator-5554 device model:sdk_gphone64
            one device model:Pixel
            two device model:Handset
            three unauthorized
            """
        XCTAssertThrowsError(try AndroidBridge.selectedSerial(from: list, preferred: nil))
        XCTAssertThrowsError(try AndroidBridge.selectedSerial(from: list, preferred: "three"))
        XCTAssertThrowsError(try AndroidBridge.selectedSerial(from: list, preferred: "emulator-5554"))
        XCTAssertThrowsError(try AndroidBridge.selectedSerial(from: list, preferred: "missing"))
        XCTAssertEqual(try AndroidBridge.selectedSerial(from: list, preferred: "two"), "two")
        XCTAssertEqual(try AndroidBridge.selectedSerial(from: "one device", preferred: nil), "one")
    }
}
