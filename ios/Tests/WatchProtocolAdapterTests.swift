import XCTest
@testable import FitFaceiOS

final class WatchProtocolAdapterTests: XCTestCase {
    func testProfileCatalogCoversAllSevenRedmiWatchVariantsHonesty() {
        XCTAssertEqual(WatchProfileCatalog.all.count, 7)
        XCTAssertEqual(WatchProfileCatalog.redmiWatch3Active.supportStatus, .physicallyVerified)
        XCTAssertEqual(WatchProfileCatalog.redmiWatch3Lite.supportStatus, .protocolVerified)
        XCTAssertEqual(WatchProfileCatalog.redmiWatch3.supportStatus, .experimental)
        XCTAssertEqual(WatchProfileCatalog.redmiWatch4.supportStatus, .experimental)
        XCTAssertEqual(WatchProfileCatalog.redmiWatch5.supportStatus, .unsupported)
        XCTAssertEqual(WatchProfileCatalog.redmiWatch5Active.supportStatus, .experimental)
        XCTAssertEqual(WatchProfileCatalog.redmiWatch5Lite.supportStatus, .experimental)

        XCTAssertEqual(WatchProfileCatalog.match(modelCode: "M2235W1", productID: nil, advertisedName: nil)?.id, "rw3_active")
        XCTAssertEqual(WatchProfileCatalog.match(modelCode: "M2216W1", productID: nil, advertisedName: nil)?.id, "rw3")
        XCTAssertEqual(WatchProfileCatalog.match(modelCode: "M2315W1", productID: nil, advertisedName: nil)?.id, "rw4")
        XCTAssertEqual(WatchProfileCatalog.match(modelCode: "M2427W1", productID: nil, advertisedName: nil)?.id, "rw5")
        XCTAssertEqual(WatchProfileCatalog.match(modelCode: "M2351W1", productID: nil, advertisedName: nil)?.id, "rw5_active")
        XCTAssertEqual(WatchProfileCatalog.match(modelCode: "M2352W1", productID: nil, advertisedName: nil)?.id, "rw5_lite")
        XCTAssertEqual(WatchProfileCatalog.match(modelCode: nil, productID: 0x31EE, advertisedName: nil)?.id, "rw3_active")
    }

    func testVerifiedXiaomiV1AdapterBuildsValidInstallCommands() throws {
        let adapter = WatchProtocolAdapterRegistry.adapter(for: WatchProfileCatalog.redmiWatch3Active)
        XCTAssertFalse(adapter.isExperimentalStub)
        XCTAssertTrue(adapter.supportsDirectWatchFaceInstall)
        let cmd44 = try adapter.buildInstallStartCommand(watchfaceID: "812345678", byteSize: 202_468)
        let dec = try XiaomiProtobuf.decodeMessage(cmd44)
        XCTAssertEqual(dec[1]?.first?.uint64Value, 4)
        XCTAssertEqual(dec[2]?.first?.uint64Value, 4)
    }

    func testExperimentalStubAdaptersBlockUnverifiedWatchFaceUpload() {
        let stubProfiles = [
            WatchProfileCatalog.redmiWatch3,
            WatchProfileCatalog.redmiWatch4,
            WatchProfileCatalog.redmiWatch5,
            WatchProfileCatalog.redmiWatch5Active,
            WatchProfileCatalog.redmiWatch5Lite
        ]
        for profile in stubProfiles {
            let adapter = WatchProtocolAdapterRegistry.adapter(for: profile)
            XCTAssertTrue(adapter.isExperimentalStub, "\(profile.marketingName) must be flagged experimental stub")
            XCTAssertFalse(adapter.supportsDirectWatchFaceInstall, "\(profile.marketingName) must NOT claim unverified install support")
            XCTAssertThrowsError(try adapter.buildInstallStartCommand(watchfaceID: "812345678", byteSize: 1024))
            XCTAssertThrowsError(try adapter.buildDataUploadRequest(watchfaceBytes: Data(repeating: 1, count: 64)))
        }
    }

    func testPerDeviceKeychainScopeNamingNormalizesIdentifiers() {
        let scoped = KeychainAuthStore.scopedAccountName(base: .authKeyHex, deviceScope: "aa:bb:cc:dd:ee:ff")
        XCTAssertEqual(scoped, "xiaomi_auth_key_hex::AABBCCDDEEFF")
        let fallback = KeychainAuthStore.scopedAccountName(base: .authKeyHex, deviceScope: "  ")
        XCTAssertEqual(fallback, "xiaomi_auth_key_hex")
    }
}
