package dev.fitface.android.ble

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.os.Build
import android.os.ParcelUuid
import dev.fitface.android.diagnostics.DiagnosticLogger
import dev.fitface.android.model.DiagnosticLogEntry
import dev.fitface.android.model.DiscoveredWatchDevice
import dev.fitface.android.model.WatchProfileCatalog
import dev.fitface.android.protocol.MiBeaconParser
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * Low-level Android BluetoothGatt + BLE scanner transport for Xiaomi BLE V1 (0xFE95).
 * Serializes all GATT descriptor/read/write operations cleanly and NEVER unpairs or resets bonds.
 */
@SuppressLint("MissingPermission")
class AndroidBleTransport(
    private val context: Context,
    private val logger: DiagnosticLogger,
    private val scope: CoroutineScope
) {
    companion object {
        val SERVICE_XIAOMI: UUID = UUID.fromString("0000FE95-0000-1000-8000-00805F9B34FB")
        val SERVICE_DEVICE_INFO: UUID = UUID.fromString("0000180A-0000-1000-8000-00805F9B34FB")
        val SERVICE_BATTERY: UUID = UUID.fromString("0000180F-0000-1000-8000-00805F9B34FB")

        val CHAR_CMD_READ: UUID = UUID.fromString("00000051-0000-1000-8000-00805F9B34FB")
        val CHAR_CMD_WRITE: UUID = UUID.fromString("00000052-0000-1000-8000-00805F9B34FB")
        val CHAR_DATA_UPLOAD: UUID = UUID.fromString("00000055-0000-1000-8000-00805F9B34FB")

        val CHAR_BATTERY_LEVEL: UUID = UUID.fromString("00002A19-0000-1000-8000-00805F9B34FB")
        val CHAR_MODEL_NUMBER: UUID = UUID.fromString("00002A24-0000-1000-8000-00805F9B34FB")
        val CHAR_SERIAL_NUMBER: UUID = UUID.fromString("00002A25-0000-1000-8000-00805F9B34FB")
        val CHAR_FIRMWARE_REV: UUID = UUID.fromString("00002A26-0000-1000-8000-00805F9B34FB")

        val CCCD_UUID: UUID = UUID.fromString("00002902-0000-1000-8000-00805F9B34FB")
    }

    private val bluetoothManager = context.getSystemService(BluetoothManager::class.java)
    private val adapter: BluetoothAdapter? get() = bluetoothManager?.adapter

    private val _isScanning = MutableStateFlow(false)
    val isScanning: StateFlow<Boolean> = _isScanning.asStateFlow()

    private val _discoveredDevices = MutableStateFlow<List<DiscoveredWatchDevice>>(emptyList())
    val discoveredDevices: StateFlow<List<DiscoveredWatchDevice>> = _discoveredDevices.asStateFlow()

    var onConnected: ((String, String, Int) -> Unit)? = null
    var onDisconnected: ((String?, String?) -> Unit)? = null
    var onServicesReady: ((Set<UUID>, Int) -> Unit)? = null
    var onXiaomiPacketReceived: ((UUID, ByteArray) -> Unit)? = null
    var onStandardCharacteristicRead: ((UUID, ByteArray) -> Unit)? = null

    private var gatt: BluetoothGatt? = null
    private var negotiatedWriteMtu: Int = 20
    private val charMap = LinkedHashMap<UUID, BluetoothGattCharacteristic>()
    private var scanStopJob: Job? = null

    private sealed class GattOp {
        data class EnableNotify(val char: BluetoothGattCharacteristic) : GattOp()
        data class ReadChar(val char: BluetoothGattCharacteristic) : GattOp()
        data class WriteChar(val uuid: UUID, val data: ByteArray) : GattOp()
    }

    private val opQueue = ArrayDeque<GattOp>()
    private var opInFlight = false

    val isBluetoothEnabled: Boolean get() = adapter?.isEnabled == true

    fun startScan(durationMs: Long = 18_000L) {
        val btAdapter = adapter
        val scanner = btAdapter?.bluetoothLeScanner
        if (btAdapter == null || !btAdapter.isEnabled || scanner == null) {
            logger.warning(DiagnosticLogEntry.Category.SCAN, "Bluetooth tidak aktif atau BLE scanner tidak tersedia.")
            return
        }
        stopScan()
        _discoveredDevices.value = emptyList()

        // Include already-bonded Xiaomi/Redmi devices immediately (without ever calling unpair/removeBond)
        runCatching {
            btAdapter.bondedDevices.orEmpty().forEach { dev ->
                val name = dev.name ?: return@forEach
                val profile = WatchProfileCatalog.match(null, null, name)
                if (profile != null || name.contains("redmi", ignoreCase = true) || name.contains("xiaomi", ignoreCase = true)) {
                    upsertDevice(dev.address, name, -50, null)
                }
            }
        }

        val settings = ScanSettings.Builder()
            .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
            .build()
        _isScanning.value = true
        scanner.startScan(null, settings, scanCallback)
        logger.info(DiagnosticLogEntry.Category.SCAN, "Memindai perangkat BLE sekitar (${durationMs / 1000}s)...")

        scanStopJob = scope.launch {
            delay(durationMs)
            stopScan()
        }
    }

    fun stopScan() {
        scanStopJob?.cancel()
        scanStopJob = null
        if (_isScanning.value) {
            runCatching { adapter?.bluetoothLeScanner?.stopScan(scanCallback) }
            _isScanning.value = false
            logger.info(DiagnosticLogEntry.Category.SCAN, "Scan selesai (${_discoveredDevices.value.size} perangkat).")
        }
    }

    fun connect(address: String): Boolean {
        val btAdapter = adapter ?: return false
        if (!btAdapter.isEnabled) return false
        stopScan()
        disconnect()

        val device = runCatching { btAdapter.getRemoteDevice(address) }.getOrNull() ?: return false
        logger.info(DiagnosticLogEntry.Category.BLE, "Menghubungkan ke ${device.name ?: address} ($address)...")
        gatt = device.connectGatt(context, false, gattCallback, BluetoothDevice.TRANSPORT_LE)
        return gatt != null
    }

    fun disconnect() {
        synchronized(opQueue) {
            opQueue.clear()
            opInFlight = false
        }
        charMap.clear()
        gatt?.let {
            runCatching { it.disconnect() }
            runCatching { it.close() }
        }
        gatt = null
    }

    fun clearWrites(uuid: UUID) {
        synchronized(opQueue) {
            val filtered = opQueue.filterNot { it is GattOp.WriteChar && it.uuid == uuid }
            opQueue.clear()
            opQueue.addAll(filtered)
        }
    }

    fun write(data: ByteArray, uuid: UUID) {
        enqueueOp(GattOp.WriteChar(uuid, data))
    }

    private fun enqueueOp(op: GattOp) {
        synchronized(opQueue) {
            opQueue.addLast(op)
            if (!opInFlight) {
                pumpNextOpLocked()
            }
        }
    }

    private fun finishOpAndPump() {
        synchronized(opQueue) {
            opInFlight = false
            pumpNextOpLocked()
        }
    }

    private fun pumpNextOpLocked() {
        val activeGatt = gatt
        if (activeGatt == null) {
            opQueue.clear()
            opInFlight = false
            return
        }
        while (opQueue.isNotEmpty()) {
            val next = opQueue.removeFirst()
            val started = when (next) {
                is GattOp.EnableNotify -> {
                    activeGatt.setCharacteristicNotification(next.char, true)
                    val cccd = next.char.getDescriptor(CCCD_UUID)
                    if (cccd != null) {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            activeGatt.writeDescriptor(cccd, BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE) == BluetoothGatt.GATT_SUCCESS
                        } else {
                            @Suppress("DEPRECATION")
                            cccd.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                            @Suppress("DEPRECATION")
                            activeGatt.writeDescriptor(cccd)
                        }
                    } else {
                        false
                    }
                }
                is GattOp.ReadChar -> activeGatt.readCharacteristic(next.char)
                is GattOp.WriteChar -> {
                    val c = charMap[next.uuid]
                    if (c == null) {
                        logger.warning(DiagnosticLogEntry.Category.BLE, "Karakteristik ${next.uuid} tidak ditemukan saat write.")
                        false
                    } else {
                        val writeType = if ((c.properties and BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE) != 0) {
                            BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE
                        } else {
                            BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            activeGatt.writeCharacteristic(c, next.data, writeType) == BluetoothGatt.GATT_SUCCESS
                        } else {
                            @Suppress("DEPRECATION")
                            c.writeType = writeType
                            @Suppress("DEPRECATION")
                            c.value = next.data
                            @Suppress("DEPRECATION")
                            activeGatt.writeCharacteristic(c)
                        }
                    }
                }
            }
            if (started) {
                opInFlight = true
                return
            }
        }
        opInFlight = false
    }

    private val scanCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            val dev = result.device ?: return
            val name = result.scanRecord?.deviceName ?: dev.name ?: "Unnamed BLE"
            val fe95 = result.scanRecord?.getServiceData(ParcelUuid(SERVICE_XIAOMI))
            val miBeacon = fe95?.let { MiBeaconParser.parse(it) }
            upsertDevice(dev.address, name, result.rssi, miBeacon)
        }
    }

    private fun upsertDevice(address: String, name: String, rssi: Int, miBeacon: dev.fitface.android.model.MiBeaconMetadata?) {
        val matched = WatchProfileCatalog.match(null, miBeacon?.productId, name)
        val current = _discoveredDevices.value.toMutableList()
        val idx = current.indexOfFirst { it.address.equals(address, ignoreCase = true) }
        val entry = DiscoveredWatchDevice(
            address = address.uppercase(),
            name = if (name == "Unnamed BLE" && idx >= 0) current[idx].name else name,
            rssi = rssi,
            miBeacon = miBeacon ?: if (idx >= 0) current[idx].miBeacon else null,
            matchedProfile = matched ?: if (idx >= 0) current[idx].matchedProfile else null,
            lastSeenMs = System.currentTimeMillis()
        )
        if (idx >= 0) current[idx] = entry else current.add(entry)
        current.sortWith(
            compareByDescending<DiscoveredWatchDevice> { it.matchedProfile != null }
                .thenByDescending { it.miBeacon != null }
                .thenByDescending { it.rssi }
        )
        _discoveredDevices.value = current
    }

    private val gattCallback = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(g: BluetoothGatt, status: Int, newState: Int) {
            val addr = g.device?.address ?: ""
            val name = g.device?.name ?: addr
            if (newState == BluetoothProfile.STATE_CONNECTED && status == BluetoothGatt.GATT_SUCCESS) {
                negotiatedWriteMtu = 20
                logger.success(DiagnosticLogEntry.Category.BLE, "Terhubung ke $name ($addr). Meminta MTU 517...")
                onConnected?.invoke(addr, name, negotiatedWriteMtu)
                if (!g.requestMtu(517)) {
                    g.discoverServices()
                }
            } else {
                val reason = if (status != BluetoothGatt.GATT_SUCCESS) "GATT status=$status" else null
                disconnect()
                onDisconnected?.invoke(addr, reason)
            }
        }

        override fun onMtuChanged(g: BluetoothGatt, mtu: Int, status: Int) {
            negotiatedWriteMtu = if (status == BluetoothGatt.GATT_SUCCESS) maxOf(20, mtu - 3) else 20
            logger.info(DiagnosticLogEntry.Category.BLE, "Negotiated Write MTU: $negotiatedWriteMtu B. Menemukan GATT services...")
            g.discoverServices()
        }

        override fun onServicesDiscovered(g: BluetoothGatt, status: Int) {
            if (status != BluetoothGatt.GATT_SUCCESS) {
                logger.error(DiagnosticLogEntry.Category.BLE, "discoverServices gagal (status=$status)")
                return
            }
            charMap.clear()
            for (svc in g.services) {
                for (c in svc.characteristics) {
                    charMap[c.uuid] = c
                }
            }
            listOf(CHAR_CMD_READ, CHAR_CMD_WRITE, CHAR_DATA_UPLOAD, CHAR_BATTERY_LEVEL).forEach { uuid ->
                charMap[uuid]?.let { c ->
                    if ((c.properties and BluetoothGattCharacteristic.PROPERTY_NOTIFY) != 0) {
                        enqueueOp(GattOp.EnableNotify(c))
                    }
                }
            }
            listOf(CHAR_BATTERY_LEVEL, CHAR_MODEL_NUMBER, CHAR_FIRMWARE_REV, CHAR_SERIAL_NUMBER).forEach { uuid ->
                charMap[uuid]?.let { enqueueOp(GattOp.ReadChar(it)) }
            }
            logger.info(DiagnosticLogEntry.Category.BLE, "GATT siap (${charMap.size} karakteristik; 0xFE95=${charMap.containsKey(CHAR_CMD_WRITE)}).")
            onServicesReady?.invoke(charMap.keys.toSet(), negotiatedWriteMtu)
        }

        override fun onDescriptorWrite(g: BluetoothGatt, descriptor: BluetoothGattDescriptor, status: Int) {
            finishOpAndPump()
        }

        override fun onCharacteristicWrite(g: BluetoothGatt, characteristic: BluetoothGattCharacteristic, status: Int) {
            finishOpAndPump()
        }

        override fun onCharacteristicRead(g: BluetoothGatt, characteristic: BluetoothGattCharacteristic, value: ByteArray, status: Int) {
            if (status == BluetoothGatt.GATT_SUCCESS && value.isNotEmpty()) {
                onStandardCharacteristicRead?.invoke(characteristic.uuid, value)
            }
            finishOpAndPump()
        }

        @Deprecated("Deprecated in Android 13")
        override fun onCharacteristicRead(g: BluetoothGatt, characteristic: BluetoothGattCharacteristic, status: Int) {
            @Suppress("DEPRECATION")
            val value = characteristic.value
            if (status == BluetoothGatt.GATT_SUCCESS && value != null && value.isNotEmpty()) {
                onStandardCharacteristicRead?.invoke(characteristic.uuid, value)
            }
            finishOpAndPump()
        }

        override fun onCharacteristicChanged(g: BluetoothGatt, characteristic: BluetoothGattCharacteristic, value: ByteArray) {
            handleChanged(characteristic.uuid, value)
        }

        @Deprecated("Deprecated in Android 13")
        override fun onCharacteristicChanged(g: BluetoothGatt, characteristic: BluetoothGattCharacteristic) {
            @Suppress("DEPRECATION")
            val value = characteristic.value ?: return
            handleChanged(characteristic.uuid, value)
        }

        private fun handleChanged(uuid: UUID, data: ByteArray) {
            if (data.isEmpty()) return
            when (uuid) {
                CHAR_CMD_READ, CHAR_CMD_WRITE, CHAR_DATA_UPLOAD -> onXiaomiPacketReceived?.invoke(uuid, data)
                else -> onStandardCharacteristicRead?.invoke(uuid, data)
            }
        }
    }
}
