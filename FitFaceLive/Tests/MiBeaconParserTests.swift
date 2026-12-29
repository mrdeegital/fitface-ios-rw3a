import XCTest
@testable import FitFaceiOS

final class MiBeaconParserTests: XCTestCase {
    func testDecodesRealRedmiWatch3ActiveMiBeaconPacket() throws {
        // Real over-the-air 0xFE95 service data captured from Redmi Watch 3 Active 117E
        let serviceData = Data([0x12, 0x5B, 0xEE, 0x31, 0x00, 0x7E, 0x11, 0xE5, 0xFD, 0xCE, 0x8C])
        let meta = try XCTUnwrap(MiBeaconParser.parse(serviceData: serviceData))
        XCTAssertEqual(meta.frameControl, 0x5B12)
        XCTAssertEqual(meta.productID, 0x31EE)
        XCTAssertEqual(meta.advertisedMAC, "8C:CE:FD:E5:11:7E")
        XCTAssertTrue(meta.isRedmiWatch3Active)
        XCTAssertTrue(MiBeaconParser.macMatches(meta.advertisedMAC, "8c-ce-fd-e5-11-7e"))
    }
}
