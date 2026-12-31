package dev.fitface.android

import dev.fitface.android.diagnostics.DiagnosticLogger
import dev.fitface.android.model.InstalledWatchFaceSummary
import dev.fitface.android.model.WatchFaceFormat
import dev.fitface.android.model.WatchFaceOrigin
import dev.fitface.android.model.WatchFaceRecord
import dev.fitface.android.model.WatchFaceSlotAnalyzer
import dev.fitface.android.model.WatchFaceSlotStatus
import dev.fitface.android.model.WatchFaceTransferState
import dev.fitface.android.model.WatchFaceTransferStep
import dev.fitface.android.model.WatchProfileCatalog
import dev.fitface.android.parser.WatchFaceParser
import dev.fitface.android.protocol.XiaomiProtobuf
import dev.fitface.android.transfer.WatchFaceTransferEngine
import kotlinx.coroutines.test.TestScope
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.io.File

class WatchFaceSlotAndTransferTest {

    private fun loadBundledSample(): Pair<ByteArray, WatchFaceRecord> {
        val file = listOf(
            File("src/main/assets/bundled_watchfaces/TVA_Loki_TemPad_RW3A_v5.bin"),
            File("app/src/main/assets/bundled_watchfaces/TVA_Loki_TemPad_RW3A_v5.bin")
        ).first { it.isFile }
        val data = file.readBytes()
        val report = WatchFaceParser.parse(data, file.name)
        assertTrue(report.isValid)
        val record = WatchFaceRecord(
            title = "TVA Loki TemPad v5",
            subtitle = "V3",
            fileName = file.name,
            format = WatchFaceFormat.XIAOMI_V3_RW3A,
            origin = WatchFaceOrigin.BUNDLED_TVA,
            watchfaceId = report.watchfaceId!!,
            fileSizeBytes = data.size,
            sha256Hex = report.sha256Hex,
            md5Hex = report.md5Hex
        )
        return data to record
    }

    @Test
    fun slotFullPreFlightAndRuntime255ProtectFactoryFacesAndLogRawBytes() {
        val (binData, record) = loadBundledSample()
        val factory1 = InstalledWatchFaceSummary("1001", "Factory Digital", isActive = false, canDelete = false)
        val factory2 = InstalledWatchFaceSummary("1002", "Factory Analog", isActive = false, canDelete = false)
        val custom1 = InstalledWatchFaceSummary("800000001", "TVA_Loki_v4", isActive = true, canDelete = true)
        val custom2 = InstalledWatchFaceSummary("800000002", "HelloKitty", isActive = false, canDelete = true)

        // 1. Factory-only watch must never suggest deleting factory faces
        val factoryEval = WatchFaceSlotAnalyzer.evaluate(listOf(factory1, factory2), record.watchfaceId, maxCustomSlots = 2)
        assertEquals(WatchFaceSlotStatus.Available(0, 2, 2), factoryEval)

        // 2. Full custom slots pause before CMD 4:4 and expose ONLY canDelete=true faces
        val logger = DiagnosticLogger()
        val engine = WatchFaceTransferEngine(logger, TestScope())
        val sent = mutableListOf<String>()
        engine.onSendCommand = { label, _ -> sent.add(label) }

        engine.startInstall(
            record = record,
            binaryData = binData,
            deviceName = "Redmi Watch 3 Active",
            isAuthenticated = true,
            hasMassUploadCharacteristic = true,
            installedFaces = listOf(factory1, factory2, custom1, custom2),
            maxCustomSlots = 2
        )
        assertTrue("CMD 4:4 must not be sent blindly when slots are full", sent.isEmpty())
        val stFull = engine.state.value as WatchFaceTransferState.SlotFullConfirmationRequired
        assertEquals(listOf(custom1.id, custom2.id), stFull.customFaces.map { it.id })
        assertTrue(stFull.customFaces.all { it.canDelete })
        assertEquals(4, stFull.allFacesOnWatch.size)

        // 3. With 1 custom face (< 2), CMD 4:4 proceeds; if watch replies installStatus=255,
        // engine must log raw bytes and transition to SlotFullConfirmationRequired with ONLY custom faces!
        engine.resetState()
        engine.startInstall(
            record = record,
            binaryData = binData,
            deviceName = "Redmi Watch 3 Active",
            isAuthenticated = true,
            hasMassUploadCharacteristic = true,
            installedFaces = listOf(factory1, factory2, custom1),
            maxCustomSlots = 2
        )
        assertEquals(listOf("wf_install_start"), sent)

        val f9 = ByteArrayOutputStream().apply {
            write(XiaomiProtobuf.fieldString(1, record.watchfaceId))
            write(XiaomiProtobuf.fieldVarint(2, 255))
            write(XiaomiProtobuf.fieldVarint(4, 4096))
        }.toByteArray()
        val rawReject = ByteArrayOutputStream().apply {
            write(XiaomiProtobuf.fieldVarint(1, 4))
            write(XiaomiProtobuf.fieldVarint(2, 4))
            write(XiaomiProtobuf.fieldBytes(6, XiaomiProtobuf.fieldBytes(9, f9)))
        }.toByteArray()
        val rejectAck = (XiaomiProtobuf.parseIncomingCommand(rawReject) as XiaomiProtobuf.IncomingEvent.WatchFaceInstallAckEvent).ack
        engine.handleWatchFaceInstallAck(rejectAck)

        val runtimeSt = engine.state.value as WatchFaceTransferState.SlotFullConfirmationRequired
        assertEquals(listOf(custom1.id), runtimeSt.customFaces.map { it.id })
        assertTrue(runtimeSt.reason.contains("raw=${rejectAck.rawHex}"))
        assertTrue(logger.entries.value.any { it.message.contains(rejectAck.rawHex) })

        // 4. If installStatus=255 occurs with ONLY factory faces, fail cleanly without forcing factory deletion
        engine.resetState()
        engine.startInstall(
            record = record,
            binaryData = binData,
            deviceName = "Redmi Watch 3 Active",
            isAuthenticated = true,
            hasMassUploadCharacteristic = true,
            installedFaces = listOf(factory1, factory2),
            maxCustomSlots = 2
        )
        engine.handleWatchFaceInstallAck(rejectAck)
        val failSt = engine.state.value as WatchFaceTransferState.Failed
        assertEquals(WatchFaceTransferStep.REQUEST_SLOT, failSt.step)
        assertTrue(failSt.reason.contains("canDelete=false"))
        assertTrue(failSt.reason.contains("raw=${rejectAck.rawHex}"))

        // 5. Experimental stub profile (Redmi Watch 4) blocked before CMD 4:4
        engine.resetState()
        val prevCount = sent.size
        engine.startInstall(
            record = record,
            binaryData = binData,
            deviceName = "Redmi Watch 4",
            isAuthenticated = true,
            hasMassUploadCharacteristic = true,
            profile = WatchProfileCatalog.redmiWatch4
        )
        assertEquals(prevCount, sent.size)
        val stubFail = engine.state.value as WatchFaceTransferState.Failed
        assertEquals(WatchFaceTransferStep.VALIDATE, stubFail.step)
        assertTrue(stubFail.reason.contains("stub eksperimental"))
    }

    @Test
    fun transferPipelineCompletesWithField9AckNackRetryAndVerification() {
        val (binData, record) = loadBundledSample()
        val logger = DiagnosticLogger()
        val engine = WatchFaceTransferEngine(logger, TestScope())
        engine.maxPartRetries = 2

        val labels = mutableListOf<String>()
        var simulatedFirstNack = false
        var partsDelivered = 0

        engine.onSendCommand = { label, _ -> labels.add(label) }
        engine.onSendDataPart = { _, _, cb ->
            if (!simulatedFirstNack) {
                simulatedFirstNack = true
                cb(false)
            } else {
                partsDelivered++
                cb(true)
            }
        }

        engine.startInstall(
            record = record,
            binaryData = binData,
            deviceName = "Redmi Watch 3 Active",
            isAuthenticated = true,
            hasMassUploadCharacteristic = true
        )
        assertEquals(listOf("wf_install_start"), labels)

        val field9Ok = byteArrayOf(
            0x08, 0x04, 0x10, 0x04, 0x32, 0x12, 0x4a, 0x10,
            0x0a, 0x09, 0x38, 0x37, 0x36, 0x37, 0x36, 0x32, 0x37, 0x34, 0x34,
            0x10, 0x00, 0x20, 0x80.toByte(), 0x20
        )
        val ack = (XiaomiProtobuf.parseIncomingCommand(field9Ok) as XiaomiProtobuf.IncomingEvent.WatchFaceInstallAckEvent).ack
        engine.handleWatchFaceInstallAck(ack)
        assertEquals("data_upload_req", labels.last())

        engine.handleDataUploadAck(errno = 0, resumePosition = 0, chunkSize = 4096)
        assertTrue(partsDelivered >= binData.size / 4096)
        assertTrue(labels.contains("wf_set_active"))
        assertTrue(labels.contains("wf_verify_list"))

        engine.handleWatchFaceListReceived(
            listOf(InstalledWatchFaceSummary(record.watchfaceId, "TVA_Loki_TemPad", isActive = true, canDelete = true))
        )
        val completed = engine.state.value as WatchFaceTransferState.Completed
        assertEquals(record.watchfaceId, completed.watchfaceId)
        assertTrue(completed.verifiedInWatchList)
    }
}
