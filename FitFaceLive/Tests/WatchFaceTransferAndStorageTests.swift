import XCTest
@testable import FitFaceiOS

@MainActor
final class WatchFaceTransferAndStorageTests: XCTestCase {
    private func bundledURL(named resource: String) throws -> URL {
        let appBundle = Bundle(for: WatchDeviceManager.self)
        return try XCTUnwrap(
            appBundle.url(forResource: resource, withExtension: "bin", subdirectory: "BundledWatchFaces")
            ?? appBundle.url(forResource: resource, withExtension: "bin")
            ?? Bundle.main.url(forResource: resource, withExtension: "bin", subdirectory: "BundledWatchFaces")
            ?? Bundle.main.url(forResource: resource, withExtension: "bin")
        )
    }

    func testCoreDataLibraryImportFavoriteHistoryAndDelete() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let logger = DiagnosticLogger()
        let stack = CoreDataStack(inMemory: true)
        let store = WatchFaceLibraryStore(stack: stack, customDirectory: tempDir, logger: logger)

        // Store auto-seeds all 3 bundled hardware-verified RW3A watch faces
        XCTAssertGreaterThanOrEqual(store.watchFaces.count, 3)

        let binURL = try bundledURL(named: "TVA_Loki_TemPad_RW3A_v5")
        let binData = try Data(contentsOf: binURL)

        let imported = try store.importWatchFace(
            data: binData,
            originalFileName: "TVA_Loki_TemPad_RW3A_v5.bin",
            origin: .importedFiles,
            customTitle: "TVA v5 Unit Test"
        )
        XCTAssertEqual(imported.format, .xiaomiV3RW3A)
        XCTAssertFalse(store.watchFaces.isEmpty)

        // Verify Hello Kitty sample is also seeded and decodable
        let hkURL = try bundledURL(named: "HelloKitty_RW3A_v1")
        let hkData = try Data(contentsOf: hkURL)
        let hkImported = try store.importWatchFace(
            data: hkData,
            originalFileName: "HelloKitty_RW3A_v1.bin",
            origin: .bundledSample,
            customTitle: "Hello Kitty Tea Party v1"
        )
        XCTAssertNotNil(store.previewImage(for: hkImported))

        let initialFav = imported.isFavorite
        store.toggleFavorite(imported)
        let toggled = try XCTUnwrap(store.watchFaces.first(where: { $0.id == imported.id }))
        XCTAssertEqual(toggled.isFavorite, !initialFav)

        store.appendHistory(InstallHistoryRecord(
            watchFaceRecordID: imported.id,
            watchFaceTitle: imported.title,
            watchfaceSlotID: imported.watchfaceID,
            targetDeviceName: "Redmi Watch 3 Active 117E",
            succeeded: true,
            verifiedOnWatch: true,
            bytesTransferred: binData.count,
            durationSeconds: 8.2,
            detailMessage: "Unit test verification"
        ))
        XCTAssertEqual(store.installHistory.count, 1)
        XCTAssertNotNil(store.watchFaces.first(where: { $0.id == imported.id })?.lastInstalledAt)

        store.delete(imported)
        XCTAssertNil(store.watchFaces.first(where: { $0.id == imported.id }))
    }

    func testTransferEngineStateMachineWithNackRetryAndVerification() async throws {
        let binURL = try bundledURL(named: "TVA_Loki_TemPad_RW3A_v5")
        let binData = try Data(contentsOf: binURL)
        let parsed = WatchFaceParser.parse(data: binData, fileName: "TVA_Loki_TemPad_RW3A_v5.bin")
        let slotID = try XCTUnwrap(parsed.report.watchfaceID)

        let record = WatchFaceRecord(
            title: "TVA Loki TemPad v5 (Animated)",
            subtitle: "V3",
            fileName: "TVA_Loki_TemPad_RW3A_v5.bin",
            format: .xiaomiV3RW3A,
            origin: .bundledTVA,
            watchfaceID: slotID,
            fileSizeBytes: binData.count,
            sha256Hex: parsed.report.sha256Hex,
            md5Hex: parsed.report.md5Hex
        )

        let logger = DiagnosticLogger()
        let engine = WatchFaceTransferEngine(logger: logger)
        engine.maxPartRetries = 2

        var commandLabels: [String] = []
        var simulatedFirstNack = false
        var partsDelivered = 0
        var recordedHistory: InstallHistoryRecord?

        engine.onSendCommand = { label, _ in
            commandLabels.append(label)
        }
        engine.onSendDataPart = { _, _, completion in
            if !simulatedFirstNack {
                simulatedFirstNack = true
                completion(false) // Trigger bounded retry on part 1!
            } else {
                partsDelivered += 1
                completion(true)
            }
        }
        engine.onTransferFinished = { hist in
            recordedHistory = hist
        }

        engine.startInstall(
            record: record,
            binaryData: binData,
            deviceName: "Redmi Watch 3 Active 117E",
            isAuthenticated: true,
            hasMassUploadCharacteristic: true
        )
        XCTAssertEqual(commandLabels, ["wf_install_start"])

        // Watch accepts slot (status = 0)
        engine.handleWatchFaceInstallAck(status: 0)
        XCTAssertEqual(commandLabels.last, "data_upload_req")

        // Watch accepts Mass Data upload with chunkSize = 4096
        engine.handleDataUploadAck(errno: 0, resumePosition: 0, chunkSize: 4096)

        // Wait briefly for async MainActor part completions
        for _ in 0..<40 {
            if commandLabels.contains("wf_set_active") { break }
            try await Task.sleep(nanoseconds: 25_000_000)
        }

        let expectedMinParts = max(1, binData.count / 4096)
        XCTAssertGreaterThanOrEqual(partsDelivered, expectedMinParts) // 202 KB / 4092 B = 50 parts
        XCTAssertTrue(commandLabels.contains("wf_set_active"))
        XCTAssertTrue(commandLabels.contains("wf_verify_list"))

        // Watch returns list confirming the newly installed face ID is active
        engine.handleWatchFaceListReceived([
            InstalledWatchFaceSummary(id: slotID, name: "TVA_Loki_TemPad", isActive: true, canDelete: true)
        ])

        if case let .completed(_, wfID, verified, _) = engine.state {
            XCTAssertEqual(wfID, slotID)
            XCTAssertTrue(verified)
        } else {
            XCTFail("Expected completed transfer state, got \(engine.state)")
        }
        XCTAssertEqual(recordedHistory?.succeeded, true)
        XCTAssertEqual(recordedHistory?.verifiedOnWatch, true)
    }
}
