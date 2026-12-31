package dev.fitface.android.ble

import android.content.Context
import dev.fitface.android.auth.KeystoreAuthStore
import dev.fitface.android.auth.XiaomiAuthCoordinator
import dev.fitface.android.diagnostics.DiagnosticLogger
import dev.fitface.android.model.BleConnectionState
import dev.fitface.android.model.ConnectedWatchTelemetry
import dev.fitface.android.model.DiagnosticLogEntry
import dev.fitface.android.model.DiscoveredWatchDevice
import dev.fitface.android.model.InstalledWatchFaceSummary
import dev.fitface.android.model.RedmiWatch3ActiveSpec
import dev.fitface.android.model.WatchDeviceProfile
import dev.fitface.android.model.WatchFaceRecord
import dev.fitface.android.model.WatchFaceTransferState
import dev.fitface.android.model.WatchProfileCatalog
import dev.fitface.android.nav.NavNotificationListenerService
import dev.fitface.android.protocol.WatchProtocolAdapter
import dev.fitface.android.protocol.WatchProtocolAdapterRegistry
import dev.fitface.android.protocol.XiaomiChannelV1
import dev.fitface.android.protocol.XiaomiProtobuf
import dev.fitface.android.storage.WatchFaceLibraryStore
import dev.fitface.android.transfer.WatchFaceTransferEngine
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import java.util.concurrent.atomic.AtomicInteger

class WatchDeviceManager(
    private val context: Context,
    val logger: DiagnosticLogger,
    val library: WatchFaceLibraryStore,
    val authStore: KeystoreAuthStore
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    val transport = AndroidBleTransport(context, logger, scope)
    val transferEngine = WatchFaceTransferEngine(logger, scope)
    private val authCoordinator = XiaomiAuthCoordinator(logger, scope)

    private val channelRead = XiaomiChannelV1("0x0051", isEncryptedChannel = true, incrementNonce = true)
    private val channelWrite = XiaomiChannelV1("0x0052", isEncryptedChannel = true, incrementNonce = true)
    private val channelUpload = XiaomiChannelV1("0x0055", isEncryptedChannel = true, incrementNonce = false)

    private val _connectionState = MutableStateFlow(BleConnectionState.IDLE)
    val connectionState: StateFlow<BleConnectionState> = _connectionState.asStateFlow()

    private val _telemetry = MutableStateFlow(ConnectedWatchTelemetry())
    val telemetry: StateFlow<ConnectedWatchTelemetry> = _telemetry.asStateFlow()

    private val _selectedProfile = MutableStateFlow(
        WatchProfileCatalog.byId(authStore.loadSelectedProfileId(WatchProfileCatalog.redmiWatch3Active.id))
    )
    val selectedProfile: StateFlow<WatchDeviceProfile> = _selectedProfile.asStateFlow()

    private val _lastError = MutableStateFlow<String?>(null)
    val lastError: StateFlow<String?> = _lastError.asStateFlow()

    private val _wakeScreenEnabled = MutableStateFlow<Boolean?>(null)
    val wakeScreenEnabled: StateFlow<Boolean?> = _wakeScreenEnabled.asStateFlow()

    val discoveredDevices: StateFlow<List<DiscoveredWatchDevice>> = transport.discoveredDevices
    val isScanning: StateFlow<Boolean> = transport.isScanning
    val transferState: StateFlow<WatchFaceTransferState> = transferEngine.state

    private val notifCounter = AtomicInteger(1000)
    @Volatile
    private var lastNavNotifId: Int? = null
    @Volatile
    private var pendingFaceListDeferred: CompletableDeferred<List<InstalledWatchFaceSummary>>? = null

    val activeAdapter: WatchProtocolAdapter
        get() = WatchProtocolAdapterRegistry.adapterFor(_selectedProfile.value)

    val activeAuthScope: String?
        get() = _telemetry.value.advertisedMac
            ?: _telemetry.value.deviceAddress
            ?: authStore.loadLastDeviceAddress()

    init {
        _telemetry.value = _telemetry.value.copy(activeProfileId = _selectedProfile.value.id)
        wireSubsystems()
        logger.info(
            DiagnosticLogEntry.Category.SYS,
            "FitFace Multi-Watch Android siap. Profil aktif: ${_selectedProfile.value.marketingName} (${_selectedProfile.value.primaryModelCode})."
        )
    }

    fun selectProfile(profileId: String) {
        val profile = WatchProfileCatalog.byId(profileId)
        _selectedProfile.value = profile
        authStore.saveSelectedProfileId(profile.id)
        _telemetry.value = _telemetry.value.copy(activeProfileId = profile.id)
    }

    fun startScan() {
        _lastError.value = null
        if (!transport.isBluetoothEnabled) {
            _connectionState.value = BleConnectionState.BLUETOOTH_UNAVAILABLE
            _lastError.value = "Nyalakan Bluetooth perangkat Android terlebih dahulu."
            return
        }
        if (!_connectionState.value.isConnected) _connectionState.value = BleConnectionState.SCANNING
        transport.startScan()
    }

    fun stopScan() {
        transport.stopScan()
        if (_connectionState.value == BleConnectionState.SCANNING) {
            _connectionState.value = BleConnectionState.IDLE
        }
    }

    fun connect(device: DiscoveredWatchDevice) {
        _lastError.value = null
        resetProtocolLayers()
        device.matchedProfile?.let { selectProfile(it.id) }
        authStore.saveLastDeviceAddress(device.address)
        _telemetry.value = ConnectedWatchTelemetry(
            deviceAddress = device.address,
            deviceName = device.name,
            advertisedMac = device.miBeacon?.advertisedMac,
            miBeaconProductId = device.miBeacon?.productId,
            activeProfileId = _selectedProfile.value.id
        )
        _connectionState.value = BleConnectionState.CONNECTING
        if (!transport.connect(device.address)) {
            _connectionState.value = BleConnectionState.ERROR
            _lastError.value = "Gagal memulai koneksi GATT ke ${device.name}."
        }
    }

    fun reconnectLastDevice() {
        val addr = authStore.loadLastDeviceAddress()
        if (addr.isNullOrBlank()) {
            _lastError.value = "Belum ada smartwatch tersimpan. Ketuk Pindai BLE."
            return
        }
        connect(DiscoveredWatchDevice(address = addr, name = _selectedProfile.value.marketingName, rssi = -60))
    }

    fun disconnect() {
        transferEngine.cancel()
        transport.disconnect()
        resetProtocolLayers()
        _telemetry.value = ConnectedWatchTelemetry(activeProfileId = _selectedProfile.value.id)
        _connectionState.value = if (transport.isBluetoothEnabled) BleConnectionState.IDLE else BleConnectionState.BLUETOOTH_UNAVAILABLE
    }

    fun authenticateXiaomiV1() {
        if (!_connectionState.value.isConnected) {
            _lastError.value = "Hubungkan smartwatch terlebih dahulu."
            return
        }
        val t = _telemetry.value
        if (!t.hasXiaomiV1Service || !t.hasCommandReadChar || !t.hasCommandWriteChar) {
            _lastError.value = "Layanan Xiaomi BLE V1 (0xFE95 / 0x0051 / 0x0052) tidak ditemukan."
            return
        }
        val scopeKey = activeAuthScope
        val authKeyHex = authStore.loadAuthKey(scopeKey)
        if (authKeyHex.isNullOrBlank()) {
            _lastError.value = "Xiaomi Auth Key (32 hex) belum disimpan di Settings (Keystore) untuk perangkat ini."
            return
        }
        val companionId = authStore.loadCompanionDeviceId(scopeKey)
        _lastError.value = null
        channelRead.reset()
        channelWrite.reset()
        channelUpload.reset()
        _connectionState.value = BleConnectionState.AUTHENTICATING
        authCoordinator.startHandshake(authKeyHex, companionId)
    }

    fun refreshWatchStatus() {
        val session = authCoordinator.session ?: return
        if (_connectionState.value != BleConnectionState.AUTHENTICATED_READY) return
        runCatching {
            channelWrite.enqueue("get_device_info", XiaomiProtobuf.buildGetDeviceInfoCommand(), session)
            channelWrite.enqueue("get_battery", XiaomiProtobuf.buildGetBatteryCommand(), session)
            if (!activeAdapter.isExperimentalStub || activeAdapter.profile.id == WatchProfileCatalog.redmiWatch3.id) {
                channelWrite.enqueue("list_watchfaces", XiaomiProtobuf.buildRequestWatchFaceListCommand(), session)
                channelWrite.enqueue("get_wake_screen", XiaomiProtobuf.buildGetScreenOnNotificationsCommand(), session)
            }
        }.onFailure { logger.error(DiagnosticLogEntry.Category.PROTO, it.message ?: "Refresh gagal") }
    }

    fun setNotificationWakeScreen(enabled: Boolean) {
        val session = authCoordinator.session
        if (_connectionState.value != BleConnectionState.AUTHENTICATED_READY || session == null) {
            _lastError.value = "Hubungkan & autentikasi smartwatch terlebih dahulu."
            return
        }
        try {
            val cmds = activeAdapter.buildScreenWakeCommands(enabled)
            cmds.forEachIndexed { idx, bytes ->
                channelWrite.enqueue("set_wake_screen_$idx", bytes, session)
            }
            _wakeScreenEnabled.value = enabled
            logger.success(DiagnosticLogEntry.Category.SYS, "Auto Screen Wake diatur ke ${if (enabled) "ON" else "OFF"} (CMD 7:7 + 2:15).")
        } catch (e: Exception) {
            _lastError.value = e.message
            logger.warning(DiagnosticLogEntry.Category.PROTO, e.message ?: "Wake screen tidak didukung adapter ini.")
        }
    }

    fun forwardNavigationNotification(title: String, body: String, appName: String): Boolean {
        val session = authCoordinator.session ?: return false
        if (_connectionState.value != BleConnectionState.AUTHENTICATED_READY) return false
        if (!activeAdapter.supportsBleNavNotification) return false
        return try {
            val id = notifCounter.incrementAndGet()
            val cmd = activeAdapter.buildSendNavNotificationCommand(id, title, body, appName)
            channelWrite.enqueue("nav_send_$id", cmd, session)
            lastNavNotifId = id
            logger.success(DiagnosticLogEntry.Category.NAV, "Live Nav ($appName) terkirim ke jam (CMD 7:0 id=$id): $title")
            true
        } catch (e: Exception) {
            logger.error(DiagnosticLogEntry.Category.NAV, e.message ?: "Gagal kirim notifikasi navigasi.")
            false
        }
    }

    fun dismissLastNavigationNotification() {
        val id = lastNavNotifId ?: return
        val session = authCoordinator.session ?: return
        if (_connectionState.value != BleConnectionState.AUTHENTICATED_READY) return
        if (!activeAdapter.supportsBleNavNotification) return
        lastNavNotifId = null
        runCatching {
            channelWrite.enqueue("nav_dismiss_$id", activeAdapter.buildDismissNavNotificationCommand(id), session)
        }
    }

    fun sendTestNavigationNotification(title: String = "→ 200 m", body: String = "Belok kanan\nJl. Jenderal Sudirman") {
        if (!forwardNavigationNotification(title, body, "FitFace Test")) {
            _lastError.value = "Hubungkan & autentikasi smartwatch (profil yang mendukung BLE V1) untuk mengirim Test Notification."
        }
    }

    fun installWatchFace(record: WatchFaceRecord, allowProceedWhenSlotsFull: Boolean = false) {
        _lastError.value = null
        val binaryData = runCatching { library.loadBinaryData(record) }.getOrElse {
            _lastError.value = "Gagal membaca file watch face lokal: ${it.message}"
            return
        }
        val authenticated = authCoordinator.session?.isAuthenticated == true
        if (!authenticated) {
            transferEngine.startInstall(
                record = record,
                binaryData = binaryData,
                deviceName = _telemetry.value.deviceName,
                isAuthenticated = false,
                hasMassUploadCharacteristic = _telemetry.value.hasDataUploadChar,
                profile = _selectedProfile.value
            )
            return
        }
        scope.launch {
            val freshFaces = fetchFreshWatchFaceListBeforeInstall()
            if (authCoordinator.session?.isAuthenticated != true) return@launch
            if (_connectionState.value == BleConnectionState.AUTHENTICATED_READY) {
                _connectionState.value = BleConnectionState.TRANSFERRING
            }
            transferEngine.startInstall(
                record = record,
                binaryData = binaryData,
                deviceName = _telemetry.value.deviceName,
                isAuthenticated = true,
                hasMassUploadCharacteristic = _telemetry.value.hasDataUploadChar,
                installedFaces = freshFaces,
                maxCustomSlots = _selectedProfile.value.maxCustomSlots ?: RedmiWatch3ActiveSpec.MAX_CUSTOM_WATCHFACE_SLOTS,
                allowProceedWhenSlotsFull = allowProceedWhenSlotsFull,
                profile = _selectedProfile.value
            )
            if (!transferEngine.state.value.isActive && _connectionState.value == BleConnectionState.TRANSFERRING) {
                _connectionState.value = BleConnectionState.AUTHENTICATED_READY
            }
        }
    }

    fun deleteCustomWatchFaceAndInstall(faceToDelete: InstalledWatchFaceSummary, targetRecord: WatchFaceRecord) {
        val session = authCoordinator.session
        if (_connectionState.value != BleConnectionState.AUTHENTICATED_READY || session == null) {
            _lastError.value = "Smartwatch belum terautentikasi BLE V1."
            return
        }
        if (!faceToDelete.canDelete) {
            _lastError.value = "Watch face bawaan pabrik (${faceToDelete.name}) tidak boleh dihapus (canDelete=false)."
            logger.error(DiagnosticLogEntry.Category.SAFETY, _lastError.value!!)
            return
        }
        scope.launch {
            try {
                if (faceToDelete.isActive) {
                    val fallback = _telemetry.value.installedWatchFaces.firstOrNull { !it.canDelete && it.id != faceToDelete.id }
                        ?: _telemetry.value.installedWatchFaces.firstOrNull { it.id != faceToDelete.id }
                    if (fallback != null) {
                        channelWrite.enqueue("switch_before_del", XiaomiProtobuf.buildSetWatchFaceCommand(fallback.id), session)
                        delay(700)
                    }
                }
                channelWrite.enqueue("del_custom_${faceToDelete.id}", XiaomiProtobuf.buildDeleteWatchFaceCommand(faceToDelete.id), session)
                logger.proto(DiagnosticLogEntry.Category.TRANSFER, "Menghapus 1 face custom atas konfirmasi user: ${faceToDelete.name} (${faceToDelete.id}).")
                delay(800)
                transferEngine.resetState()
                installWatchFace(targetRecord, allowProceedWhenSlotsFull = true)
            } catch (e: Exception) {
                _lastError.value = "Gagal menghapus face custom: ${e.message}"
            }
        }
    }

    fun activateWatchFaceOnWatch(id: String) {
        val session = authCoordinator.session ?: return
        if (_connectionState.value != BleConnectionState.AUTHENTICATED_READY) return
        runCatching {
            channelWrite.enqueue("set_wf_$id", activeAdapter.buildSetWatchFaceCommand(id), session)
            channelWrite.enqueue("list_after_set", activeAdapter.buildListWatchFacesCommand(), session)
        }.onFailure { _lastError.value = it.message }
    }

    fun deleteUserWatchFaceOnWatch(face: InstalledWatchFaceSummary) {
        val session = authCoordinator.session ?: return
        if (_connectionState.value != BleConnectionState.AUTHENTICATED_READY) return
        if (!face.canDelete) {
            _lastError.value = "Watch face bawaan pabrik (${face.name}) dilindungi (canDelete=false)."
            return
        }
        scope.launch {
            runCatching {
                if (face.isActive) {
                    val fallback = _telemetry.value.installedWatchFaces.firstOrNull { !it.canDelete && it.id != face.id }
                        ?: _telemetry.value.installedWatchFaces.firstOrNull { it.id != face.id }
                    if (fallback != null) {
                        channelWrite.enqueue("switch_before_del", activeAdapter.buildSetWatchFaceCommand(fallback.id), session)
                        delay(700)
                    }
                }
                channelWrite.enqueue("delete_wf_${face.id}", activeAdapter.buildDeleteWatchFaceCommand(face.id), session)
                channelWrite.enqueue("list_after_del", activeAdapter.buildListWatchFacesCommand(), session)
            }.onFailure { _lastError.value = it.message }
        }
    }

    fun cancelTransfer() {
        transferEngine.cancel()
        if (_connectionState.value == BleConnectionState.TRANSFERRING) {
            _connectionState.value = if (authCoordinator.session?.isAuthenticated == true) BleConnectionState.AUTHENTICATED_READY
            else BleConnectionState.CONNECTED_UNAUTHENTICATED
        }
    }

    fun exportDiagnosticsReport(): String = logger.buildExportReport(
        connectionState = _connectionState.value,
        telemetry = _telemetry.value,
        hasAuthKeyInKeystore = authStore.hasValidAuthKey(activeAuthScope),
        navListenerEnabled = NavNotificationListenerService.isPermissionGranted(context)
    )

    private suspend fun fetchFreshWatchFaceListBeforeInstall(): List<InstalledWatchFaceSummary> {
        val session = authCoordinator.session ?: return _telemetry.value.installedWatchFaces
        val deferred = CompletableDeferred<List<InstalledWatchFaceSummary>>()
        pendingFaceListDeferred = deferred
        runCatching {
            channelWrite.enqueue("preflight_wf_list", XiaomiProtobuf.buildRequestWatchFaceListCommand(), session)
        }.onFailure {
            pendingFaceListDeferred = null
            return _telemetry.value.installedWatchFaces
        }
        return withTimeoutOrNull(3_500L) { deferred.await() } ?: run {
            pendingFaceListDeferred = null
            _telemetry.value.installedWatchFaces
        }
    }

    private fun wireSubsystems() {
        scope.launch {
            transferEngine.state.collect { st ->
                if (!st.isActive && _connectionState.value == BleConnectionState.TRANSFERRING) {
                    _connectionState.value = if (authCoordinator.session?.isAuthenticated == true) BleConnectionState.AUTHENTICATED_READY
                    else BleConnectionState.CONNECTED_UNAUTHENTICATED
                }
            }
        }

        transport.onConnected = { addr, name, mtu ->
            _connectionState.value = BleConnectionState.DISCOVERING_SERVICES
            _telemetry.value = _telemetry.value.copy(deviceAddress = addr, deviceName = name, negotiatedWriteMtu = mtu)
            setChannelMtu(mtu)
        }

        transport.onDisconnected = { _, err ->
            transferEngine.handleDisconnect(err)
            resetProtocolLayers()
            _connectionState.value = if (transport.isBluetoothEnabled) BleConnectionState.IDLE else BleConnectionState.BLUETOOTH_UNAVAILABLE
            if (err != null) _lastError.value = "Terputus dari jam ($err)."
        }

        transport.onServicesReady = { uuids, mtu ->
            setChannelMtu(mtu)
            val hasV1 = AndroidBleTransport.CHAR_CMD_WRITE in uuids && AndroidBleTransport.CHAR_CMD_READ in uuids
            _telemetry.value = _telemetry.value.copy(
                negotiatedWriteMtu = mtu,
                hasXiaomiV1Service = hasV1,
                hasCommandReadChar = AndroidBleTransport.CHAR_CMD_READ in uuids,
                hasCommandWriteChar = AndroidBleTransport.CHAR_CMD_WRITE in uuids,
                hasDataUploadChar = AndroidBleTransport.CHAR_DATA_UPLOAD in uuids
            )
            _connectionState.value = BleConnectionState.CONNECTED_UNAUTHENTICATED
            if (hasV1 && authStore.hasValidAuthKey(activeAuthScope)) {
                logger.info(DiagnosticLogEntry.Category.AUTH, "Auth Key ditemukan di Keystore — memulai autentikasi otomatis...")
                authenticateXiaomiV1()
            }
        }

        transport.onXiaomiPacketReceived = { uuid, data ->
            val session = authCoordinator.session
            when (uuid) {
                AndroidBleTransport.CHAR_CMD_READ -> channelRead.handleIncomingPacket(data, session)
                AndroidBleTransport.CHAR_CMD_WRITE -> channelWrite.handleIncomingPacket(data, session)
                AndroidBleTransport.CHAR_DATA_UPLOAD -> channelUpload.handleIncomingPacket(data, session)
            }
        }

        transport.onStandardCharacteristicRead = { uuid, data ->
            when (uuid) {
                AndroidBleTransport.CHAR_BATTERY_LEVEL -> _telemetry.value = _telemetry.value.copy(batteryPercent = data[0].toInt() and 0xFF)
                AndroidBleTransport.CHAR_MODEL_NUMBER -> {
                    val m = data.toString(Charsets.UTF_8).trim()
                    _telemetry.value = _telemetry.value.copy(modelNumber = m)
                    WatchProfileCatalog.match(m, _telemetry.value.miBeaconProductId, _telemetry.value.deviceName)?.let { selectProfile(it.id) }
                }
                AndroidBleTransport.CHAR_FIRMWARE_REV -> _telemetry.value = _telemetry.value.copy(firmwareRevision = data.toString(Charsets.UTF_8).trim())
                AndroidBleTransport.CHAR_SERIAL_NUMBER -> _telemetry.value = _telemetry.value.copy(serialNumber = data.toString(Charsets.UTF_8).trim())
            }
        }

        channelRead.onTransmitPacket = { transport.write(it, AndroidBleTransport.CHAR_CMD_READ) }
        channelWrite.onTransmitPacket = { transport.write(it, AndroidBleTransport.CHAR_CMD_WRITE) }
        channelUpload.onTransmitPacket = { transport.write(it, AndroidBleTransport.CHAR_DATA_UPLOAD) }

        val onPlain: (ByteArray) -> Unit = { handleIncomingXiaomiCommand(it) }
        channelRead.onReceivePayload = onPlain
        channelWrite.onReceivePayload = onPlain

        val onLog: (String) -> Unit = { logger.proto(DiagnosticLogEntry.Category.PROTO, it) }
        channelRead.onLog = onLog
        channelWrite.onLog = onLog
        channelUpload.onLog = onLog

        authCoordinator.onSendCommand = { label, bytes -> channelWrite.enqueue(label, bytes, authCoordinator.session) }
        authCoordinator.onAuthenticated = {
            channelRead.reset()
            channelWrite.reset()
            channelUpload.reset()
            _connectionState.value = BleConnectionState.AUTHENTICATED_READY
            _lastError.value = null
            refreshWatchStatus()
        }
        authCoordinator.onFailed = { reason ->
            _lastError.value = reason
            _connectionState.value = if (_connectionState.value.isConnected) BleConnectionState.CONNECTED_UNAUTHENTICATED else BleConnectionState.ERROR
        }

        transferEngine.onSendCommand = { label, bytes -> channelWrite.enqueue(label, bytes, authCoordinator.session) }
        transferEngine.onSendDataPart = { label, part, cb -> channelUpload.enqueue(label, part, authCoordinator.session, cb) }
        transferEngine.onCancelPendingData = {
            channelUpload.cancelPending()
            transport.clearWrites(AndroidBleTransport.CHAR_DATA_UPLOAD)
        }
        transferEngine.onTransferFinished = { library.appendHistory(it) }
    }

    private fun handleIncomingXiaomiCommand(plain: ByteArray) {
        try {
            when (val ev = XiaomiProtobuf.parseIncomingCommand(plain)) {
                is XiaomiProtobuf.IncomingEvent.AuthWatchNonce -> authCoordinator.handleWatchNonce(ev.nonce, ev.hmac)
                is XiaomiProtobuf.IncomingEvent.AuthConfirmed -> authCoordinator.handleAuthConfirm(ev.ok)
                is XiaomiProtobuf.IncomingEvent.SystemBattery -> {
                    _telemetry.value = _telemetry.value.copy(batteryPercent = ev.level, isCharging = ev.state == 1)
                }
                is XiaomiProtobuf.IncomingEvent.SystemDeviceInfo -> {
                    _telemetry.value = _telemetry.value.copy(
                        serialNumber = ev.serial.ifEmpty { _telemetry.value.serialNumber },
                        firmwareRevision = ev.firmware.ifEmpty { _telemetry.value.firmwareRevision },
                        modelNumber = ev.model.ifEmpty { _telemetry.value.modelNumber }
                    )
                    WatchProfileCatalog.match(ev.model, _telemetry.value.miBeaconProductId, _telemetry.value.deviceName)?.let { selectProfile(it.id) }
                }
                is XiaomiProtobuf.IncomingEvent.WatchFaceList -> {
                    _telemetry.value = _telemetry.value.copy(installedWatchFaces = ev.faces)
                    pendingFaceListDeferred?.complete(ev.faces)
                    pendingFaceListDeferred = null
                    transferEngine.handleWatchFaceListReceived(ev.faces)
                }
                is XiaomiProtobuf.IncomingEvent.WatchFaceInstallAckEvent -> {
                    val summary = ev.ack.diagnosticSummary
                    _telemetry.value = _telemetry.value.copy(lastRawInstallAckDiagnostic = summary)
                    logger.proto(DiagnosticLogEntry.Category.TRANSFER, summary)
                    transferEngine.handleWatchFaceInstallAck(ev.ack)
                }
                is XiaomiProtobuf.IncomingEvent.WatchFaceSetAck -> transferEngine.handleWatchFaceSetAck(ev.ack)
                is XiaomiProtobuf.IncomingEvent.WatchFaceDeleteAck -> logger.success(DiagnosticLogEntry.Category.PROTO, "WatchfaceDelete ACK=${ev.ack}")
                is XiaomiProtobuf.IncomingEvent.DataUploadAck -> transferEngine.handleDataUploadAck(ev.errno, ev.resumePosition, ev.chunkSize)
                is XiaomiProtobuf.IncomingEvent.NotificationScreenWake -> _wakeScreenEnabled.value = ev.enabled
                is XiaomiProtobuf.IncomingEvent.Unknown -> logger.proto(DiagnosticLogEntry.Category.PROTO, "Command ${ev.type}:${ev.subtype} status=${ev.status}")
            }
        } catch (e: Exception) {
            logger.warning(DiagnosticLogEntry.Category.PROTO, "Gagal parse Protobuf masuk: ${e.message}")
        }
    }

    private fun setChannelMtu(mtu: Int) {
        channelRead.maxWriteSize = mtu
        channelWrite.maxWriteSize = mtu
        channelUpload.maxWriteSize = mtu
    }

    private fun resetProtocolLayers() {
        pendingFaceListDeferred?.complete(_telemetry.value.installedWatchFaces)
        pendingFaceListDeferred = null
        authCoordinator.reset()
        channelRead.reset()
        channelWrite.reset()
        channelUpload.reset()
    }
}
