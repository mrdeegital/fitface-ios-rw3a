import CoreGraphics
import XCTest
@testable import FitFaceiOS

final class WatchFaceParserTests: XCTestCase {
    func testParsesAndDecodesRealBundledTVALokiV3BinaryPreview() throws {
        let appBundle = Bundle(for: WatchDeviceManager.self)
        let url = appBundle.url(forResource: "TVA_Loki_TemPad_RW3A", withExtension: "bin", subdirectory: "BundledWatchFaces")
            ?? appBundle.url(forResource: "TVA_Loki_TemPad_RW3A", withExtension: "bin")
            ?? Bundle.main.url(forResource: "TVA_Loki_TemPad_RW3A", withExtension: "bin", subdirectory: "BundledWatchFaces")
            ?? Bundle.main.url(forResource: "TVA_Loki_TemPad_RW3A", withExtension: "bin")

        let fileURL = try XCTUnwrap(url, "Bundled TVA_Loki_TemPad_RW3A.bin must exist in app bundle")
        let data = try Data(contentsOf: fileURL)
        let parsed = WatchFaceParser.parse(data: data, fileName: "TVA_Loki_TemPad_RW3A.bin")

        XCTAssertTrue(parsed.report.isValid)
        XCTAssertTrue(parsed.report.isSafeToInstallViaBLE)
        XCTAssertEqual(parsed.report.format, .xiaomiV3RW3A)
        XCTAssertEqual(parsed.report.detectedName, "TVA_Loki_TemPad")
        XCTAssertEqual(parsed.report.previewWidth, 156)
        XCTAssertEqual(parsed.report.previewHeight, 182)
        XCTAssertEqual(parsed.report.fileSizeBytes, 407_088)
        XCTAssertEqual(parsed.report.sha256Hex, "107f1078aa32512897f565490b31f59d2a12aa2243a105b5b1006b29f50f3b6e")
        XCTAssertTrue(parsed.report.hasDecodedEmbeddedPreview)

        // Verify the real decoded embedded 156x182 CGImage directly from the .bin!
        let cgImage = try XCTUnwrap(V3BitmapDecoder.decodePreviewCGImage(from: data))
        XCTAssertEqual(cgImage.width, 156)
        XCTAssertEqual(cgImage.height, 182)
    }

    func testBlocksOTAFirmwareZipLegacyV2AndFit3() {
        var ota = Data(repeating: 0, count: 256)
        ota[0] = 0x60; ota[1] = 0x5A; ota[2] = 0x5A; ota[4] = 0x7E
        XCTAssertFalse(WatchFaceParser.parse(data: ota, fileName: "fw.bin").report.isSafeToInstallViaBLE)
        XCTAssertEqual(WatchFaceParser.parse(data: ota, fileName: "fw.bin").report.format, .firmwareOTABlocked)

        let zip = Data([0x50, 0x4B, 0x03, 0x04]) + Data(repeating: 1, count: 128)
        XCTAssertEqual(WatchFaceParser.parse(data: zip, fileName: "app.rpk").report.format, .archiveBlocked)

        var v2 = Data(repeating: 0, count: 256)
        v2[0] = 0x5A; v2[1] = 0xA5
        XCTAssertEqual(WatchFaceParser.parse(data: v2, fileName: "band7.bin").report.format, .xiaomiV2Legacy)

        let fit3 = Data([0x57, 0x46, 0x43, 0x46]) + Data(repeating: 0, count: 128)
        XCTAssertEqual(WatchFaceParser.parse(data: fit3, fileName: "fit3_face.bin").report.format, .samsungFit3Unsupported)
    }
}
