import CoreGraphics
import XCTest
@testable import FitFaceiOS

final class WatchFaceParserTests: XCTestCase {
    private func bundledURL(named resource: String) throws -> URL {
        let appBundle = Bundle(for: WatchDeviceManager.self)
        let url = appBundle.url(forResource: resource, withExtension: "bin", subdirectory: "BundledWatchFaces")
            ?? appBundle.url(forResource: resource, withExtension: "bin")
            ?? Bundle.main.url(forResource: resource, withExtension: "bin", subdirectory: "BundledWatchFaces")
            ?? Bundle.main.url(forResource: resource, withExtension: "bin")
        return try XCTUnwrap(url, "Bundled \(resource).bin must exist in app bundle")
    }

    func testParsesAndDecodesAllBundledRW3AV3WatchFaces() throws {
        struct ExpectedSample {
            let resource: String
            let fileName: String
            let detectedName: String
            let fileSizeBytes: Int
            let sha256Hex: String
        }

        let samples: [ExpectedSample] = [
            ExpectedSample(
                resource: "TVA_Loki_TemPad_RW3A_v5",
                fileName: "TVA_Loki_TemPad_RW3A_v5.bin",
                detectedName: "TVA_Loki_TemPad",
                fileSizeBytes: 202_468,
                sha256Hex: "0ba19e363d5e72383a5e91463074d5b8f4469aad016678f36ae9a99e0fb65016"
            ),
            ExpectedSample(
                resource: "TVA_Loki_TemPad_RW3A_v4",
                fileName: "TVA_Loki_TemPad_RW3A_v4.bin",
                detectedName: "TVA_Loki_TemPad",
                fileSizeBytes: 201_564,
                sha256Hex: "742c92eba320a4a4b0f7c8fc4744d223b62c1f113557d6b4beb537d3c0d9fac6"
            ),
            ExpectedSample(
                resource: "HelloKitty_RW3A_v1",
                fileName: "HelloKitty_RW3A_v1.bin",
                detectedName: "HelloKitty_Tea",
                fileSizeBytes: 199_900,
                sha256Hex: "ea31333d2ae96c87a0c65dc7ae2ebc036f82befe6846ea4c79a30d8ae02f363a"
            )
        ]

        var derivedSlotIDs = Set<String>()

        for sample in samples {
            let fileURL = try bundledURL(named: sample.resource)
            let data = try Data(contentsOf: fileURL)
            let parsed = WatchFaceParser.parse(data: data, fileName: sample.fileName)

            XCTAssertTrue(parsed.report.isValid, "\(sample.fileName) must be valid")
            XCTAssertTrue(parsed.report.isSafeToInstallViaBLE, "\(sample.fileName) must pass Safety Gate")
            XCTAssertEqual(parsed.report.format, .xiaomiV3RW3A)
            XCTAssertEqual(parsed.report.detectedName, sample.detectedName)
            XCTAssertEqual(parsed.report.previewWidth, 156)
            XCTAssertEqual(parsed.report.previewHeight, 182)
            XCTAssertEqual(parsed.report.fileSizeBytes, sample.fileSizeBytes)
            XCTAssertEqual(parsed.report.sha256Hex, sample.sha256Hex)
            XCTAssertTrue(parsed.report.hasDecodedEmbeddedPreview)

            let slotID = try XCTUnwrap(parsed.report.watchfaceID)
            derivedSlotIDs.insert(slotID)

            // Verify real decoded embedded 156x182 CGImage directly from the .bin
            let cgImage = try XCTUnwrap(V3BitmapDecoder.decodePreviewCGImage(from: data))
            XCTAssertEqual(cgImage.width, 156)
            XCTAssertEqual(cgImage.height, 182)
        }

        // All 3 bundled watch faces must derive distinct slot IDs
        XCTAssertEqual(derivedSlotIDs.count, samples.count)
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
