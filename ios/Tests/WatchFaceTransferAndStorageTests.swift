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
            targetDeviceName: "Redmi Watch 3 Active",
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
            deviceName: "Redmi Watch 3 Active",
            isAuthenticated: true,
            hasMassUploadCharacteristic: true
        )
        XCTAssertEqual(commandLabels, ["wf_install_start"])

        // Watch accepts slot via real RW3A FW 2.7.92 field-9 nested ack ({1:id, 2:0, 4:4096})
        let field9Raw = Data([
            0x08, 0x04, 0x10, 0x04, 0x32, 0x12, 0x4a, 0x10,
            0x0a, 0x09, 0x38, 0x37, 0x36, 0x37, 0x36, 0x32, 0x37, 0x34, 0x34,
            0x10, 0x00, 0x20, 0x80, 0x20
        ])
        guard case let .watchFaceInstallAck(ack) = try XiaomiProtobuf.parseIncomingCommand(field9Raw) else {
            return XCTFail("Expected parsed field-9 install ack")
        }
        engine.handleWatchFaceInstallAck(ack)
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

    func testSlotFullCheckProtectsFactoryFacesAndBlocksBlindCMD44() throws {
        let binURL = try bundledURL(named: "HelloKitty_RW3A_v1")
        let binData = try Data(contentsOf: binURL)
        let parsed = WatchFaceParser.parse(data: binData, fileName: "HelloKitty_RW3A_v1.bin")
        let targetSlotID = try XCTUnwrap(parsed.report.watchfaceID)

        let record = WatchFaceRecord(
            title: "Hello Kitty Tea Party v1",
            subtitle: "V3",
            fileName: "HelloKitty_RW3A_v1.bin",
            format: .xiaomiV3RW3A,
            origin: .bundledSample,
            watchfaceID: targetSlotID,
            fileSizeBytes: binData.count,
            sha256Hex: parsed.report.sha256Hex,
            md5Hex: parsed.report.md5Hex
        )

        let factory1 = InstalledWatchFaceSummary(id: "1001", name: "Factory Digital", isActive: false, canDelete: false)
        let factory2 = InstalledWatchFaceSummary(id: "1002", name: "Factory Analog", isActive: false, canDelete: false)
        let custom1 = InstalledWatchFaceSummary(id: "895141174", name: "TVA_Loki_TemPad", isActive: true, canDelete: true)
        let custom2 = InstalledWatchFaceSummary(id: "849078251", name: "TVA_Loki_v4", isActive: false, canDelete: true)

        // 1. Factory-only watch must NEVER offer factory faces for deletion
        let factoryOnlyEval = WatchFaceSlotAnalyzer.evaluate(
            installedFaces: [factory1, factory2],
            targetWatchfaceID: targetSlotID,
            maxCustomSlots: 2
        )
        XCTAssertEqual(factoryOnlyEval, .available(customCount: 0, maxCustomSlots: 2, totalCount: 2))

        // 2. Full custom slots (2 custom + 2 factory) must pause BEFORE CMD 4:4 and expose ONLY canDelete=true faces
        let logger = DiagnosticLogger()
        let engine = WatchFaceTransferEngine(logger: logger)
        var sentCommands: [String] = []
        engine.onSendCommand = { label, _ in sentCommands.append(label) }

        engine.startInstall(
            record: record,
            binaryData: binData,
            deviceName: "Redmi Watch 3 Active",
            isAuthenticated: true,
            hasMassUploadCharacteristic: true,
            installedFaces: [factory1, factory2, custom1, custom2],
            maxCustomSlots: 2
        )

        XCTAssertTrue(sentCommands.isEmpty, "CMD 4:4 must NOT be sent blindly when custom slots are full")
        guard case let .slotFullConfirmationRequired(_, offeredFaces, maxSlots, reason) = engine.state else {
            return XCTFail("Expected slotFullConfirmationRequired, got \(engine.state)")
        }
        XCTAssertEqual(maxSlots, 2)
        XCTAssertEqual(offeredFaces.map(\.id), [custom1.id, custom2.id])
        XCTAssertTrue(offeredFaces.allSatisfy(\.canDelete), "Factory faces (canDelete=false) must NEVER be offered for deletion")
        XCTAssertTrue(reason.contains("canDelete=false"))

        // 3. After deleting 1 custom face (1 custom left < 2), CMD 4:4 proceeds normally
        engine.resetState()
        engine.startInstall(
            record: record,
            binaryData: binData,
            deviceName: "Redmi Watch 3 Active",
            isAuthenticated: true,
            hasMassUploadCharacteristic: true,
            installedFaces: [factory1, factory2, custom1],
            maxCustomSlots: 2
        )
        XCTAssertEqual(sentCommands, ["wf_install_start"])

        // 4. If CMD 4:4 still rejects with field-9 status=255 while custom faces exist on watch,
        // engine must offer ONLY canDelete=true faces for confirmed deletion AND log raw CMD 4:4 hex!
        var f9Reject = XiaomiProtobuf.fieldString(1, targetSlotID)
        f9Reject.append(XiaomiProtobuf.fieldVarint(2, 255))
        f9Reject.append(XiaomiProtobuf.fieldVarint(4, 4096))
        var rawReject = XiaomiProtobuf.fieldVarint(1, 4)
        rawReject.append(XiaomiProtobuf.fieldVarint(2, 4))
        rawReject.append(XiaomiProtobuf.fieldBytes(6, XiaomiProtobuf.fieldBytes(9, f9Reject)))
        guard case let .watchFaceInstallAck(rejectAck) = try XiaomiProtobuf.parseIncomingCommand(rawReject) else {
            return XCTFail("Expected install ack")
        }
        engine.handleWatchFaceInstallAck(rejectAck)

        guard case let .slotFullConfirmationRequired(_, runtimeOffered, _, runtimeReason) = engine.state else {
            return XCTFail("Expected slotFullConfirmationRequired on runtime status=255 when custom faces exist, got \(engine.state)")
        }
        XCTAssertEqual(runtimeOffered.map(\.id), [custom1.id])
        XCTAssertTrue(runtimeOffered.allSatisfy(\.canDelete))
        XCTAssertTrue(runtimeReason.contains("raw=\(rejectAck.rawHex)"))
        XCTAssertTrue(runtimeReason.contains("field5=ABSENT"))
        XCTAssertTrue(runtimeReason.contains("status=255"))
        XCTAssertTrue(logger.entries.contains { $0.message.contains(rejectAck.rawHex) })

        // 5. If CMD 4:4 rejects with status=255 and watch ONLY has factory faces (canDelete=false),
        // engine fails cleanly without forcing deletion of factory faces and retains raw hex!
        engine.resetState()
        engine.startInstall(
            record: record,
            binaryData: binData,
            deviceName: "Redmi Watch 3 Active",
            isAuthenticated: true,
            hasMassUploadCharacteristic: true,
            installedFaces: [factory1, factory2],
            maxCustomSlots: 2
        )
        engine.handleWatchFaceInstallAck(rejectAck)
        guard case let .failed(step, failReason, _) = engine.state else {
            return XCTFail("Expected failed state on status=255 with factory-only faces")
        }
        XCTAssertEqual(step, .requestSlot)
        XCTAssertTrue(failReason.contains("raw=\(rejectAck.rawHex)"))
        XCTAssertTrue(failReason.contains("canDelete=false"))

        // 6. Experimental stub profile (Redmi Watch 4) must be blocked before CMD 4:4
        engine.resetState()
        let beforeCount = sentCommands.count
        engine.startInstall(
            record: record,
            binaryData: binData,
            deviceName: "Redmi Watch 4",
            isAuthenticated: true,
            hasMassUploadCharacteristic: true,
            profile: WatchProfileCatalog.redmiWatch4
        )
        XCTAssertEqual(sentCommands.count, beforeCount)
        if case let .failed(stubStep, stubReason, _) = engine.state {
            XCTAssertEqual(stubStep, .validate)
            XCTAssertTrue(stubReason.contains("stub eksperimental"))
        } else {
            XCTFail("Expected failed state for experimental stub profile")
        }
    }
}
