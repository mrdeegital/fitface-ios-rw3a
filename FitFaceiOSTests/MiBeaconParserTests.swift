import XCTest
@testable import FitFaceiOS

final class MiBeaconParserTests: XCTestCase {
    /// Verifies parsing of the real over-the-air BLE advertisement captured from the user's
    /// Redmi Watch 3 Active 117E (`M2235W1`, MAC `8C:CE:FD:E5:11:7E`, Product ID `0x31EE`).
    func testParsesRealCapturedRedmiWatch3ActiveMiBeacon() throws {
        // Service 0xFE95 payload: 12 5B EE 31 00 7E 11 E5 FD CE 8C
        let payload = Data([0x12, 0x5B, 0xEE, 0x31, 0x00, 0x7E, 0x11, 0xE5, 0xFD, 0xCE, 0x8C])
        let meta = try XCTUnwrap(MiBeaconParser.parse(serviceData: payload))

        XCTAssertEqual(meta.frameControl, 0x5B12)
        XCTAssertEqual(meta.productID, 0x31EE)
        XCTAssertEqual(meta.frameCounter, 0x00)
        XCTAssertEqual(meta.advertisedMAC, "8C:CE:FD:E5:11:7E")
        XCTAssertTrue(meta.isRedmiWatch3Active)
        XCTAssertTrue(MiBeaconParser.macMatches(meta.advertisedMAC, "8c-ce-fd-e5-11-7e"))
    }

    func testHandlesShortPayloadSafely() {
        XCTAssertNil(MiBeaconParser.parse(serviceData: Data([0x12, 0x5B])))
    }
}
