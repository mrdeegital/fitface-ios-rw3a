import XCTest
@testable import FitFaceiOS

final class WatchFaceValidatorTests: XCTestCase {
    func testValidatesBundledProject1TVALokiV3Binary() throws {
        let appBundle = Bundle(for: BLEWatchManager.self)
        let url = appBundle.url(forResource: "TVA_Loki_TemPad_RW3A", withExtension: "bin", subdirectory: "BundledWatchFaces")
            ?? appBundle.url(forResource: "TVA_Loki_TemPad_RW3A", withExtension: "bin")
            ?? Bundle.main.url(forResource: "TVA_Loki_TemPad_RW3A", withExtension: "bin", subdirectory: "BundledWatchFaces")
            ?? Bundle.main.url(forResource: "TVA_Loki_TemPad_RW3A", withExtension: "bin")

        let fileURL = try XCTUnwrap(url, "Bundled Project 1 TVA_Loki_TemPad_RW3A.bin must exist in app bundle")
        let data = try Data(contentsOf: fileURL)
        let report = WatchFaceValidator.validate(data: data, fileName: "TVA_Loki_TemPad_RW3A.bin")

        XCTAssertTrue(report.isValid)
        XCTAssertTrue(report.isSafeToTransferOverBLE)
        XCTAssertEqual(report.format, .xiaomiV3Bin)
        XCTAssertEqual(report.detectedName, "TVA_Loki_TemPad")
        XCTAssertEqual(report.previewWidth, 156)
        XCTAssertEqual(report.previewHeight, 182)
        XCTAssertEqual(report.fileSizeBytes, 407_088)
        XCTAssertEqual(
            report.sha256Hex,
            "107f1078aa32512897f565490b31f59d2a12aa2243a105b5b1006b29f50f3b6e"
        )
    }

    func testRejectsXiaomiFirmwareOTABinary() {
        var fakeOTA = Data(repeating: 0x00, count: 256)
        fakeOTA[0] = 0x60
        fakeOTA[1] = 0x5A
        fakeOTA[2] = 0x5A
        fakeOTA[4] = 0x7E

        let report = WatchFaceValidator.validate(data: fakeOTA, fileName: "firmware_ota.bin")
        XCTAssertFalse(report.isValid)
        XCTAssertFalse(report.isSafeToTransferOverBLE)
        XCTAssertEqual(report.format, .unsupported)
    }

    func testRejectsZipRpkArchive() {
        var zipBytes = Data([0x50, 0x4B, 0x03, 0x04])
        zipBytes.append(Data(repeating: 0x11, count: 200))

        let report = WatchFaceValidator.validate(data: zipBytes, fileName: "app.rpk")
        XCTAssertFalse(report.isValid)
        XCTAssertFalse(report.isSafeToTransferOverBLE)
    }

    func testRejectsLegacyXiaomiV2BinaryForRW3A() {
        var v2 = Data(repeating: 0x00, count: 256)
        v2[0] = 0x5A
        v2[1] = 0xA5
        let idBytes = Array("123456789".utf8)
        v2.replaceSubrange(0x28..<(0x28 + idBytes.count), with: idBytes)

        let report = WatchFaceValidator.validate(data: v2, fileName: "legacy_band7.bin")
        XCTAssertFalse(report.isValid)
        XCTAssertFalse(report.isSafeToTransferOverBLE)
        XCTAssertEqual(report.format, .xiaomiV2Bin)
    }

    func testValidates240x280PNGPhotoDial() {
        // Minimal PNG header + IHDR with 240x280 big-endian dimensions
        var png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        png.append(contentsOf: [0x00, 0x00, 0x00, 0x0D]) // IHDR length
        png.append(contentsOf: [0x49, 0x48, 0x44, 0x52]) // "IHDR"
        png.append(contentsOf: [0x00, 0x00, 0x00, 0xF0]) // width = 240
        png.append(contentsOf: [0x00, 0x00, 0x01, 0x18]) // height = 280
        png.append(Data(repeating: 0x00, count: 24))

        let report = WatchFaceValidator.validate(data: png, fileName: "tva_photo_dial.png")
        XCTAssertTrue(report.isValid)
        XCTAssertTrue(report.isSafeForMiFitnessPhotoDial)
        XCTAssertFalse(report.isSafeToTransferOverBLE)
        XCTAssertEqual(report.format, .miFitnessPhotoDial)
        XCTAssertEqual(report.imageWidth, 240)
        XCTAssertEqual(report.imageHeight, 280)
    }
}
