import XCTest
@testable import FitFaceiOS

final class MiBeaconParserTests: XCTestCase {
    func testDecodesRealRedmiWatch3ActiveMiBeaconPacket() throws {
        // Synthetic MiBeacon 0xFE95 service data matching Redmi Watch 3 Active PID 0x31EE
        let serviceData = Data([0x12, 0x5B, 0xEE, 0x31, 0x00, 0xFF, 0xEE, 0xDD, 0xCC, 0xBB, 0xAA])
        let meta = try XCTUnwrap(MiBeaconParser.parse(serviceData: serviceData))
        XCTAssertEqual(meta.frameControl, 0x5B12)
        XCTAssertEqual(meta.productID, 0x31EE)
        XCTAssertEqual(meta.advertisedMAC, "AA:BB:CC:DD:EE:FF")
        XCTAssertTrue(meta.isRedmiWatch3Active)
        XCTAssertTrue(MiBeaconParser.macMatches(meta.advertisedMAC, "aa-bb-cc-dd-ee-ff"))
    }
}
