import Combine
import CoreBluetooth
import Foundation
import UIKit

/// Production CoreBluetooth manager for Redmi Watch 3 Active (`M2235W1`) on iOS.
///
/// Design Principles:
/// - Zero private APIs, zero jailbreak requirements, zero paid entitlements (SideStore-clean).
/// - Zero simulated or dummy peripherals: every device, RSSI, service, battery reading,
///   and transfer progress update originates from live `CBCentralManager` / `CBPeripheral` callbacks.
/// - Strict Safety Gate: only Xiaomi V3 watch faces (`TYPE_WATCHFACE = 16`) that pass
///   `WatchFaceValidator` can enter the BLE transfer pipeline; OTA/firmware/reset commands are impossible.
@MainActor
public final class BLEWatchManager: NSObject, ObservableObject {
    // MARK: - Standard & Xiaomi BLE V1 UUIDs (Audited from Gadgetbridge `XiaomiUuids.java`)

    public static let xiaomiServiceUUID = CBUUID(string: "FE95")
    public static let xiaomiAltServiceUUID = CBUUID(string: "FDAB")
    public static let deviceInfoServiceUUID = CBUUID(string: "180A")
    public static let batteryServiceUUID = CBUUID(string: "180F")

    public static let charCommandReadUUID = CBUUID(string: "00000051-0000-1000-8000-00805F9B34FB")
    public static let charCommandWriteUUID = CBUUID(string: "00000052-0000-1000-8000-00805F9B34FB")
    public static let charActivityDataUUID = CBUUID(string: "00000053-0000-1000-8000-00805F9B34FB")
    public static let charDataUploadUUID = CBUUID(string: "00000055-0000-1000-8000-00805F9B34FB")

    public static let charBatteryLevelUUID = CBUUID(string: "2A19")
    public static let charModelNumberUUID = CBUUID(string: "2A24")
    public static let charSerialNumberUUID = CBUUID(string: "2A25")
    public static let charFirmwareRevisionUUID = CBUUID(string: "2A26")
    public static let charHardwareRevisionUUID = CBUUID(string: "2A27")
    public static let charManufacturerNameUUID = CBUUID(string: "2A29")

    // MARK: - Published UI State

    @Published public private(set) var bluetoothState: CBManagerState = .unknown
    @Published public private(set) var connectionState: BLEConnectionState = .idle
    @Published public private(set) var discoveredDevices: [DiscoveredWatchDevice] = []
    @Published public private(set) var telemetry = ConnectedWatchTelemetry()
    @Published public private(set) var transferStage: WatchFaceTransferStage = .idle
    @Published public private(set) var logs: [DiagnosticLogEntry] = []
    @Published public private(set) var lastError: String?

    @Published public var targetMAC: String {
        didSet {
            let normalized = MiBeaconParser.normalizeMAC(targetMAC)
            UserDefaults.standard.set(normalized, forKey: Self.targetMACDefaultsKey)
        }
    }
    @Published public var autoReconnectEnabled: Bool {
        didSet {
            UserDefaults.standard.set(autoReconnectEnabled, forKey: Self.autoReconnectDefaultsKey)
        }
    }
    @Published public private(set) var savedPeripheralID: UUID?

    // MARK: - Internal CoreBluetooth & Protocol State

    private static let targetMACDefaultsKey = "fitface.target_watch_mac"
    private static let savedPeripheralIDDefaultsKey = "fitface.saved_peripheral_uuid"
    private static let autoReconnectDefaultsKey = "fitface.auto_reconnect"

    private var centralManager: CBCentralManager!
    private var peripheralsByID: [UUID: CBPeripheral] = [:]
    private var activePeripheral: CBPeripheral?

    private var charCommandRead: CBCharacteristic?
    private var charCommandWrite: CBCharacteristic?
    private var charActivityData: CBCharacteristic?
    private var charDataUpload: CBCharacteristic?

    private var cryptoSession: XiaomiBLECryptoSession?
    private let channelCommandRead = XiaomiChannelV1(name: "0x0051", isEncryptedChannel: true, incrementNonce: true)
    private let channelCommandWrite = XiaomiChannelV1(name: "0x0052", isEncryptedChannel: true, incrementNonce: true)
    private let channelDataUpload = XiaomiChannelV1(name: "0x0055", isEncryptedChannel: true, incrementNonce: false)

    // Write pacing queue for CoreBluetooth `canSendWriteWithoutResponse`
    private struct PendingBLEWrite {
        let characteristic: CBCharacteristic
        let data: Data
    }
    private var outboundWriteQueue: [PendingBLEWrite] = []
    private var isPumpingWrites = false

    // Active watchface transfer context
    private struct PendingWatchFaceUpload {
        let item: WatchFaceItem
        let binaryData: Data
        let watchfaceID: String
    }
    private var pendingUpload: PendingWatchFaceUpload?
    private var scanStopTask: Task<Void, Never>?

    public override init() {
        let savedMAC = UserDefaults.standard.string(forKey: Self.targetMACDefaultsKey)
            ?? RedmiWatch3ActiveSpec.defaultTargetMAC
        self.targetMAC = savedMAC
        self.autoReconnectEnabled = UserDefaults.standard.object(forKey: Self.autoReconnectDefaultsKey) as? Bool ?? true
        if let uuidStr = UserDefaults.standard.string(forKey: Self.savedPeripheralIDDefaultsKey),
           let uuid = UUID(uuidString: uuidStr) {
            self.savedPeripheralID = uuid
        }

        super.init()
        configureProtocolChannels()
        self.centralManager = CBCentralManager(delegate: self, queue: nil)
        appendLog(.info, category: "BLE", message: "CoreBluetooth manager diinisialisasi. Target MAC: \(savedMAC)")
    }

    // MARK: - Public Controls

    public var bluetoothStateDescription: String {
        switch bluetoothState {
        case .poweredOn: return "Bluetooth Aktif"
        case .poweredOff: return "Bluetooth Mati — Aktifkan di Control Center / Settings"
        case .unauthorized: return "Izin Bluetooth Ditolak — Aktifkan di Settings → FitFace iOS"
        case .unsupported: return "Perangkat tidak mendukung Bluetooth Low Energy"
        case .resetting: return "Bluetooth sedang reset..."
        case .unknown: return "Memeriksa status Bluetooth..."
        @unknown default: return "Status Bluetooth tidak dikenal"
        }
    }

    public func startScan(durationSeconds: TimeInterval = 18) {
        guard bluetoothState == .poweredOn else {
            lastError = bluetoothStateDescription
            connectionState = .bluetoothUnavailable
            appendLog(.warning, category: "SCAN", message: "Scan ditunda: \(bluetoothStateDescription)")
            return
        }

        lastError = nil
        discoveredDevices.removeAll()
        scanStopTask?.cancel()

        // 1. Check peripherals ALREADY connected to iOS (e.g., via Mi Fitness!)
        let connected = centralManager.retrieveConnectedPeripherals(withServices: [
            Self.xiaomiServiceUUID,
            Self.batteryServiceUUID,
            Self.deviceInfoServiceUUID
        ])
        for peripheral in connected {
            peripheralsByID[peripheral.identifier] = peripheral
            upsertDiscoveredDevice(
                peripheral: peripheral,
                rssi: 0,
                advertisementData: [:],
                isAlreadyConnectedToiOS: true
            )
            appendLog(
                .info,
                category: "SCAN",
                message: "Terdeteksi perangkat sudah terhubung ke iOS: \(peripheral.name ?? "Unnamed") (\(peripheral.identifier.uuidString.prefix(8)))"
            )
        }

        // 2. Live unfiltered BLE advertisement scan (decodes 0xFE95 MiBeacon MAC & Product ID 0x31EE)
        if !connectionState.isConnected {
            connectionState = .scanning
        }
        centralManager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
        appendLog(.info, category: "SCAN", message: "Memindai seluruh perangkat BLE sekitar (\(Int(durationSeconds)) detik)...")

        scanStopTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(durationSeconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.stopScan()
        }
    }

    public func stopScan() {
        scanStopTask?.cancel()
        scanStopTask = nil
        if centralManager.isScanning {
            centralManager.stopScan()
            appendLog(.info, category: "SCAN", message: "Pemindaian BLE dihentikan (\(discoveredDevices.count) perangkat ditemukan).")
        }
        if connectionState == .scanning {
            connectionState = .idle
        }
    }

    public func connect(to device: DiscoveredWatchDevice) {
        guard bluetoothState == .poweredOn else {
            lastError = bluetoothStateDescription
            return
        }
        guard let peripheral = peripheralsByID[device.id] else {
            lastError = "Referensi peripheral tidak ditemukan. Silakan pindai ulang."
            return
        }

        stopScan()
        lastError = nil
        resetActiveSession(keepTelemetryPeripheral: false)

        activePeripheral = peripheral
        peripheral.delegate = self

        telemetry = ConnectedWatchTelemetry(
            peripheralID: peripheral.identifier,
            peripheralName: device.name,
            advertisedMAC: device.miBeacon?.advertisedMAC,
            miBeaconProductID: device.miBeacon?.productID
        )

        savedPeripheralID = peripheral.identifier
        UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: Self.savedPeripheralIDDefaultsKey)

        connectionState = .connecting
        appendLog(.info, category: "CONN", message: "Menghubungkan ke \(device.name) [MAC iklan: \(device.displayMAC)]...")
        centralManager.connect(peripheral, options: [
            CBConnectPeripheralOptionNotifyOnDisconnectionKey: true
        ])
    }

    public func reconnectSavedDevice() {
        guard bluetoothState == .poweredOn else {
            lastError = bluetoothStateDescription
            return
        }
        guard let savedID = savedPeripheralID else {
            lastError = "Belum ada smartwatch yang pernah disetujui. Silakan pindai terlebih dahulu."
            return
        }

        let retrieved = centralManager.retrievePeripherals(withIdentifiers: [savedID])
        guard let peripheral = retrieved.first else {
            appendLog(.warning, category: "CONN", message: "Perangkat tersimpan tidak ada di cache iOS; memulai pemindaian.")
            startScan()
            return
        }

        peripheralsByID[peripheral.identifier] = peripheral
        let placeholder = DiscoveredWatchDevice(
            id: peripheral.identifier,
            name: peripheral.name ?? RedmiWatch3ActiveSpec.marketingName,
            rssi: 0,
            advertisedServiceUUIDs: [],
            miBeacon: nil,
            isAlreadyConnectedToiOS: peripheral.state == .connected,
            isLikelyRedmiWatch3Active: true,
            matchesConfiguredTargetMAC: false,
            lastSeen: Date()
        )
        connect(to: placeholder)
    }

    public func disconnect() {
        cancelTransfer()
        if let peripheral = activePeripheral {
            appendLog(.info, category: "CONN", message: "Memutuskan koneksi dari \(peripheral.name ?? "Watch")...")
            centralManager.cancelPeripheralConnection(peripheral)
        }
        resetActiveSession(keepTelemetryPeripheral: false)
        connectionState = bluetoothState == .poweredOn ? .idle : .bluetoothUnavailable
    }

    public func forgetSavedDevice() {
        disconnect()
        savedPeripheralID = nil
        UserDefaults.standard.removeObject(forKey: Self.savedPeripheralIDDefaultsKey)
        appendLog(.info, category: "CONN", message: "Identitas perangkat tersimpan dihapus dari FitFace iOS (pairing iOS / Mi Fitness tetap utuh).")
    }

    /// Initiates legitimate Xiaomi BLE V1 authentication using the user's Keychain-stored 16-byte Auth Key.
    public func authenticateXiaomiV1() {
        guard let peripheral = activePeripheral, peripheral.state == .connected else {
            lastError = "Hubungkan ke Redmi Watch 3 Active terlebih dahulu."
            return
        }
        guard telemetry.hasXiaomiV1Service, charCommandWrite != nil, charCommandRead != nil else {
            lastError = "Layanan Xiaomi BLE V1 (0xFE95 / 0x0051 / 0x0052) tidak ditemukan pada perangkat ini."
            appendLog(.error, category: "AUTH", message: lastError ?? "")
            return
        }
        guard let hexKey = KeychainStore.shared.loadAuthKeyHex(), !hexKey.isEmpty else {
            lastError = "Xiaomi Auth Key (32 hex) belum dimasukkan di tab Settings. Anda tetap dapat membaca info dasar atau memasang Photo-Dial via Mi Fitness."
            appendLog(.warning, category: "AUTH", message: "Autentikasi dibatalkan: Auth Key belum dikonfigurasi di Keychain.")
            return
        }

        do {
            let keyBytes = try XiaomiCrypto.parseAuthKey(hexString: hexKey)
            let session = try XiaomiBLECryptoSession(secretKey: keyBytes)
            self.cryptoSession = session

            channelCommandRead.reset()
            channelCommandWrite.reset()
            channelDataUpload.reset()
            updateChannelMTU(for: peripheral)

            let step1Cmd = try XiaomiProtobuf.buildAuthNonceCommand(phoneNonce: session.phoneNonce)
            connectionState = .authenticating
            lastError = nil
            appendLog(.proto, category: "AUTH", message: "Mengirim Auth Step 1 (CMD 1:26, 16-byte phone nonce) ke 0x0052...")
            channelCommandWrite.enqueue(label: "auth_step_1", payload: step1Cmd, cryptoSession: session)
        } catch {
            lastError = error.localizedDescription
            connectionState = .connectedReadOnly
            appendLog(.error, category: "AUTH", message: "Gagal memulai autentikasi: \(error.localizedDescription)")
        }
    }

    /// Requests installed watch face list (`CMD 4:0`) and system telemetry (`CMD 2:1`, `CMD 2:2`) after authentication.
    public func refreshAuthenticatedWatchInfo() {
        guard connectionState == .authenticated, let session = cryptoSession else { return }
        do {
            let infoCmd = try XiaomiProtobuf.buildGetDeviceInfoCommand()
            let batCmd = try XiaomiProtobuf.buildGetBatteryCommand()
            let listCmd = try XiaomiProtobuf.buildRequestWatchFaceListCommand()
            channelCommandWrite.enqueue(label: "get_device_info", payload: infoCmd, cryptoSession: session)
            channelCommandWrite.enqueue(label: "get_battery", payload: batCmd, cryptoSession: session)
            channelCommandWrite.enqueue(label: "list_watchfaces", payload: listCmd, cryptoSession: session)
            appendLog(.proto, category: "SYNC", message: "Meminta info perangkat, baterai, dan daftar watch face dari jam.")
        } catch {
            appendLog(.error, category: "SYNC", message: error.localizedDescription)
        }
    }

    /// Safety-gated watch face installation over Xiaomi BLE V1 (`0x0052` + `0x0055`).
    public func installWatchFace(item: WatchFaceItem, binaryData: Data) {
        guard !transferStage.isActive else {
            lastError = "Transfer watch face lain sedang berjalan."
            return
        }
        guard connectionState == .authenticated, let session = cryptoSession else {
            transferStage = .failed(reason: "Perangkat belum terautentikasi Xiaomi BLE V1. Hubungkan & autentikasi di tab Device terlebih dahulu.")
            return
        }
        guard charDataUpload != nil else {
            transferStage = .failed(reason: "Karakteristik upload data (0x0055) tidak tersedia pada perangkat ini.")
            return
        }

        // FitFace Studio Invariant: ALWAYS re-validate raw bytes right before sending!
        transferStage = .validating
        let report = WatchFaceValidator.validate(data: binaryData, fileName: item.fileName)
        guard report.isValid, report.isSafeToTransferOverBLE, report.format == .xiaomiV3Bin else {
            let reason = report.blockingIssues.first?.detail ?? report.summary
            transferStage = .failed(reason: "Diblokir Safety Gate: \(reason)")
            appendLog(.error, category: "SAFETY", message: "Transfer diblokir sebelum dikirim: \(reason)")
            return
        }

        let targetFaceID = item.watchfaceID.allSatisfy(\.isNumber) && !item.watchfaceID.isEmpty
            ? item.watchfaceID
            : (report.detectedFaceID ?? WatchFaceValidator.deriveNumericWatchFaceID(sha256Hex: report.sha256Hex))

        pendingUpload = PendingWatchFaceUpload(item: item, binaryData: binaryData, watchfaceID: targetFaceID)
        connectionState = .transferring
        transferStage = .awaitingInstallStartAck
        lastError = nil

        do {
            let startCmd = try XiaomiProtobuf.buildWatchFaceInstallStartCommand(
                watchfaceID: targetFaceID,
                byteSize: binaryData.count
            )
            appendLog(
                .proto,
                category: "INSTALL",
                message: "Memulai instalasi watch face \"\(item.title)\" (ID=\(targetFaceID), \(binaryData.count) byte, SHA256=\(report.sha256Hex.prefix(12)))..."
            )
            channelCommandWrite.enqueue(label: "wf_install_start", payload: startCmd, cryptoSession: session)
        } catch {
            pendingUpload = nil
            connectionState = .authenticated
            transferStage = .failed(reason: error.localizedDescription)
            appendLog(.error, category: "INSTALL", message: error.localizedDescription)
        }
    }

    public func cancelTransfer() {
        guard transferStage.isActive || pendingUpload != nil else { return }
        pendingUpload = nil
        channelDataUpload.cancelPending()
        outboundWriteQueue.removeAll { $0.characteristic.uuid == Self.charDataUploadUUID }
        if connectionState == .transferring {
            connectionState = (cryptoSession?.isAuthenticated == true) ? .authenticated : .connectedReadOnly
        }
        transferStage = .cancelled
        appendLog(.warning, category: "INSTALL", message: "Transfer watch face dibatalkan oleh pengguna.")
    }

    public func resetTransferBanner() {
        if !transferStage.isActive {
            transferStage = .idle
        }
    }

    public func clearLogs() {
        logs.removeAll()
        appendLog(.info, category: "LOG", message: "Log diagnostik dibersihkan.")
    }

    public func exportDiagnosticsText() -> String {
        var header: [String] = [
            "=== FitFace iOS Diagnostic Report ===",
            "Generated: \(ISO8601DateFormatter().string(from: Date()))",
            "Device: \(UIDevice.current.model) (iOS \(UIDevice.current.systemVersion))",
            "Target Watch: \(RedmiWatch3ActiveSpec.marketingName) (\(RedmiWatch3ActiveSpec.modelNumber))",
            "Target MAC: \(targetMAC)",
            "Bluetooth State: \(bluetoothStateDescription)",
            "Connection State: \(connectionState.rawValue)",
            "Connected Name: \(telemetry.peripheralName)",
            "Advertised MiBeacon MAC: \(telemetry.advertisedMAC ?? "N/A")",
            "Model / FW: \(telemetry.modelNumber ?? "N/A") / \(telemetry.firmwareRevision ?? "N/A")",
            "Battery: \(telemetry.batteryPercent.map { "\($0)%" } ?? "N/A")",
            "Xiaomi V1 Service (0xFE95): \(telemetry.hasXiaomiV1Service)",
            "Mass Upload Char (0x0055): \(telemetry.hasXiaomiMassUploadChar)",
            "Negotiated Write Size: \(telemetry.negotiatedWriteLength) bytes",
            "Keychain Auth Key Present: \(KeychainStore.shared.hasValidAuthKey)",
            "--- Log Entries (\(logs.count)) ---"
        ]
        header.append(contentsOf: logs.map(\.formattedLine))
        return header.joined(separator: "\n")
    }

    // MARK: - Protocol Channel Wiring

    private func configureProtocolChannels() {
        channelCommandRead.onTransmitPacket = { [weak self] data in
            guard let self, let char = self.charCommandRead else { return }
            self.enqueueBLEWrite(data, to: char)
        }
        channelCommandWrite.onTransmitPacket = { [weak self] data in
            guard let self, let char = self.charCommandWrite else { return }
            self.enqueueBLEWrite(data, to: char)
        }
        channelDataUpload.onTransmitPacket = { [weak self] data in
            guard let self, let char = self.charDataUpload else { return }
            self.enqueueBLEWrite(data, to: char)
        }

        let incomingHandler: (Data) -> Void = { [weak self] plainCommandBytes in
            self?.handleDecodedXiaomiCommand(plainCommandBytes)
        }
        channelCommandRead.onReceivePayload = incomingHandler
        channelCommandWrite.onReceivePayload = incomingHandler

        let logger: (String) -> Void = { [weak self] msg in
            self?.appendLog(.proto, category: "V1", message: msg)
        }
        channelCommandRead.onLog = logger
        channelCommandWrite.onLog = logger
        channelDataUpload.onLog = logger
    }

    private func handleDecodedXiaomiCommand(_ rawBytes: Data) {
        do {
            let event = try XiaomiProtobuf.parseIncomingCommand(rawBytes)
            switch event {
            case let .authWatchNonce(watchNonce, watchHMAC):
                handleAuthWatchNonce(watchNonce: watchNonce, watchHMAC: watchHMAC)

            case let .authConfirmed(ok):
                handleAuthConfirmed(ok: ok)

            case let .systemBattery(level, state):
                telemetry.batteryPercent = level
                telemetry.batteryStateLabel = (state == 1) ? "Mengisi Daya" : "Normal"
                appendLog(.success, category: "SYS", message: "Baterai jam (Xiaomi V1): \(level)% (\(telemetry.batteryStateLabel ?? ""))")

            case let .systemDeviceInfo(serial, firmware, model):
                if !serial.isEmpty { telemetry.serialNumber = serial }
                if !firmware.isEmpty { telemetry.firmwareRevision = firmware }
                if !model.isEmpty { telemetry.modelNumber = model }
                appendLog(.success, category: "SYS", message: "Info jam: model=\(model) fw=\(firmware) sn=\(serial)")

            case let .watchFaceList(faces):
                telemetry.installedWatchFaces = faces
                appendLog(.success, category: "WF", message: "Menerima daftar \(faces.count) watch face terpasang di jam.")

            case let .watchFaceInstallAck(status):
                handleWatchFaceInstallAck(status: status)

            case let .watchFaceSetAck(ack):
                appendLog(.success, category: "WF", message: "Respons aktivasi watch face (CMD 4:1): ack=\(ack)")

            case let .dataUploadAck(errno, resumePosition, chunkSize):
                handleDataUploadAck(errno: errno, resumePosition: resumePosition, chunkSize: chunkSize)

            case let .unknown(type, subtype, status):
                appendLog(.proto, category: "RX", message: "Command tidak diproses: type=\(type) subtype=\(subtype) status=\(status.map(String.init) ?? "-")")
            }
        } catch {
            appendLog(.warning, category: "RX", message: "Gagal parse Protobuf masuk: \(error.localizedDescription)")
        }
    }

    private func handleAuthWatchNonce(watchNonce: Data, watchHMAC: Data) {
        guard let session = cryptoSession else { return }
        appendLog(.proto, category: "AUTH", message: "Menerima Watch Nonce (\(watchNonce.count) B) & HMAC (\(watchHMAC.count) B). Memverifikasi...")

        do {
            let appConfirmHMAC = try session.deriveAndVerifyWatch(watchNonce: watchNonce, watchHMAC: watchHMAC)
            let osVer = Float(UIDevice.current.systemVersion.split(separator: ".").first.flatMap { Int($0) } ?? 17)
            let region = Locale.current.region?.identifier ?? "ID"
            let deviceInfoBytes = XiaomiProtobuf.buildCompanionDeviceInfo(
                phoneName: UIDevice.current.model,
                osVersion: osVer,
                region: region
            )
            let encryptedDeviceInfo = try session.encrypt(plaintext: deviceInfoBytes, counter: 0)
            let confirmCmd = try XiaomiProtobuf.buildAuthConfirmCommand(
                encryptedNonces: appConfirmHMAC,
                encryptedDeviceInfo: encryptedDeviceInfo
            )
            appendLog(.proto, category: "AUTH", message: "HMAC jam cocok! Mengirim Auth Step 2 (CMD 1:27 AppConfirm)...")
            channelCommandWrite.enqueue(label: "auth_step_2", payload: confirmCmd, cryptoSession: session)
        } catch {
            lastError = error.localizedDescription
            connectionState = .connectedReadOnly
            appendLog(.error, category: "AUTH", message: error.localizedDescription)
        }
    }

    private func handleAuthConfirmed(ok: Bool) {
        guard ok, let session = cryptoSession else {
            lastError = "Autentikasi ditolak oleh jam. Pastikan 32-hex Xiaomi Auth Key benar dan Mi Fitness tidak mengunci sesi."
            connectionState = .connectedReadOnly
            appendLog(.error, category: "AUTH", message: lastError ?? "Auth gagal")
            return
        }

        do {
            try session.markAuthenticated()
            channelCommandRead.reset()
            channelCommandWrite.reset()
            channelDataUpload.reset()
            connectionState = .authenticated
            lastError = nil
            appendLog(.success, category: "AUTH", message: "Autentikasi Xiaomi BLE V1 berhasil! Saluran AES-128-CCM aktif.")
            refreshAuthenticatedWatchInfo()
        } catch {
            lastError = error.localizedDescription
            connectionState = .connectedReadOnly
            appendLog(.error, category: "AUTH", message: error.localizedDescription)
        }
    }

    private func handleWatchFaceInstallAck(status: Int) {
        guard let upload = pendingUpload, let session = cryptoSession else { return }
        guard status == 0 else {
            let detail = status == 2
                ? "Watch face dengan ID \(upload.watchfaceID) sudah terpasang di jam (status=2)."
                : "Jam menolak permintaan instalasi watch face (installStatus=\(status))."
            pendingUpload = nil
            connectionState = .authenticated
            transferStage = .failed(reason: detail)
            appendLog(.warning, category: "INSTALL", message: detail)
            return
        }

        transferStage = .awaitingUploadAck
        appendLog(.success, category: "INSTALL", message: "Jam siap menerima watch face (installStatus=0). Mengirim DataUploadRequest (CMD 22:0, type=16)...")
        do {
            let req = try XiaomiProtobuf.buildWatchFaceDataUploadRequest(watchfaceBytes: upload.binaryData)
            channelCommandWrite.enqueue(label: "data_upload_req", payload: req, cryptoSession: session)
        } catch {
            pendingUpload = nil
            connectionState = .authenticated
            transferStage = .failed(reason: error.localizedDescription)
            appendLog(.error, category: "INSTALL", message: error.localizedDescription)
        }
    }

    private func handleDataUploadAck(errno: Int, resumePosition: Int, chunkSize: Int) {
        guard let upload = pendingUpload, let session = cryptoSession else { return }
        guard errno == 0 else {
            let msg = "Jam mengembalikan error upload (errno=\(errno)). Pastikan baterai jam cukup dan penyimpanan watch face tidak penuh."
            pendingUpload = nil
            connectionState = .authenticated
            transferStage = .failed(reason: msg)
            appendLog(.error, category: "UPLOAD", message: msg)
            return
        }

        let parts = XiaomiProtobuf.buildMassDataUploadParts(
            watchfaceBytes: upload.binaryData,
            chunkSize: chunkSize,
            resumePosition: resumePosition
        )
        let totalParts = parts.count
        appendLog(.proto, category: "UPLOAD", message: "DataUploadAck OK: chunkSize=\(chunkSize) B, resume=\(resumePosition), totalParts=\(totalParts). Mulai streaming ke 0x0055...")
        transferStage = .uploading(partsSent: 0, totalParts: totalParts, progress: 0)

        for (index, partData) in parts.enumerated() {
            let partNum = index + 1
            channelDataUpload.enqueue(
                label: "wf_part_\(partNum)_of_\(totalParts)",
                payload: partData,
                cryptoSession: session
            ) { [weak self] ok in
                guard let self else { return }
                Task { @MainActor in
                    guard self.pendingUpload != nil else { return }
                    if !ok {
                        self.appendLog(.error, category: "UPLOAD", message: "NACK diterima pada bagian \(partNum)/\(totalParts). Menghentikan transfer.")
                        self.pendingUpload = nil
                        self.channelDataUpload.cancelPending()
                        self.connectionState = .authenticated
                        self.transferStage = .failed(reason: "Jam mengirim NACK pada paket \(partNum)/\(totalParts).")
                        return
                    }

                    let progress = Double(partNum) / Double(totalParts)
                    self.transferStage = .uploading(partsSent: partNum, totalParts: totalParts, progress: progress)

                    if partNum == totalParts {
                        self.finishWatchFaceUpload(upload)
                    }
                }
            }
        }
    }

    private func finishWatchFaceUpload(_ upload: PendingWatchFaceUpload) {
        guard let session = cryptoSession else { return }
        transferStage = .activating
        appendLog(.success, category: "UPLOAD", message: "Seluruh paket watch face selesai dikirim! Mengirim perintah aktivasi (CMD 4:1)...")

        do {
            let setCmd = try XiaomiProtobuf.buildSetWatchFaceCommand(watchfaceID: upload.watchfaceID)
            channelCommandWrite.enqueue(label: "wf_set_active", payload: setCmd, cryptoSession: session)
            let listCmd = try XiaomiProtobuf.buildRequestWatchFaceListCommand()
            channelCommandWrite.enqueue(label: "wf_refresh_list", payload: listCmd, cryptoSession: session)
        } catch {
            appendLog(.warning, category: "INSTALL", message: "Gagal mengirim perintah aktivasi: \(error.localizedDescription)")
        }

        pendingUpload = nil
        connectionState = .authenticated
        transferStage = .completedWaitingWatchConfirm(faceName: upload.item.title)
    }

    // MARK: - CoreBluetooth Write Pacing & Helpers

    private func enqueueBLEWrite(_ data: Data, to characteristic: CBCharacteristic) {
        outboundWriteQueue.append(PendingBLEWrite(characteristic: characteristic, data: data))
        pumpBLEWrites()
    }

    private func pumpBLEWrites() {
        guard !isPumpingWrites else { return }
        guard let peripheral = activePeripheral, peripheral.state == .connected else {
            outboundWriteQueue.removeAll()
            return
        }

        isPumpingWrites = true
        defer { isPumpingWrites = false }

        while !outboundWriteQueue.isEmpty {
            let item = outboundWriteQueue[0]
            let supportsWithoutResponse = item.characteristic.properties.contains(.writeWithoutResponse)
            let writeType: CBCharacteristicWriteType = supportsWithoutResponse ? .withoutResponse : .withResponse

            if writeType == .withoutResponse && !peripheral.canSendWriteWithoutResponse {
                // CoreBluetooth will call `peripheralIsReady(toSendWriteWithoutResponse:)` when buffer opens
                return
            }

            outboundWriteQueue.removeFirst()
            peripheral.writeValue(item.data, for: item.characteristic, type: writeType)

            if writeType == .withResponse {
                // Wait for `didWriteValueFor` before sending next with-response packet
                return
            }
        }
    }

    private func updateChannelMTU(for peripheral: CBPeripheral) {
        let negotiated = max(20, peripheral.maximumWriteValueLength(for: .withoutResponse))
        telemetry.negotiatedWriteLength = negotiated
        channelCommandRead.maxWriteSize = negotiated
        channelCommandWrite.maxWriteSize = negotiated
        channelDataUpload.maxWriteSize = negotiated
        appendLog(.info, category: "BLE", message: "Ukuran write BLE ternegosiasi iOS: \(negotiated) byte/paket.")
    }

    private func resetActiveSession(keepTelemetryPeripheral: Bool) {
        channelCommandRead.reset()
        channelCommandWrite.reset()
        channelDataUpload.reset()
        outboundWriteQueue.removeAll()
        cryptoSession = nil
        pendingUpload = nil
        charCommandRead = nil
        charCommandWrite = nil
        charActivityData = nil
        charDataUpload = nil

        if !keepTelemetryPeripheral {
            activePeripheral = nil
            telemetry = ConnectedWatchTelemetry()
        }
    }

    private func upsertDiscoveredDevice(
        peripheral: CBPeripheral,
        rssi: Int,
        advertisementData: [String: Any],
        isAlreadyConnectedToiOS: Bool
    ) {
        let localName = (advertisementData[CBAdvertisementDataLocalNameKey] as? String)
            ?? peripheral.name
            ?? "Unnamed BLE Device"

        let advServices = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID])?.map(\.uuidString) ?? []

        var miBeacon: MiBeaconMetadata?
        if let serviceDataMap = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data],
           let fe95Data = serviceDataMap[Self.xiaomiServiceUUID] {
            miBeacon = MiBeaconParser.parse(serviceData: fe95Data)
        }

        let nameLower = localName.lowercased()
        let matchesMAC = MiBeaconParser.macMatches(miBeacon?.advertisedMAC, targetMAC)
        let isLikelyRW3A = matchesMAC
            || (miBeacon?.isRedmiWatch3Active == true)
            || nameLower.contains("redmi watch 3")
            || nameLower.contains("m2235w1")
            || nameLower.contains("117e")

        if let existingIndex = discoveredDevices.firstIndex(where: { $0.id == peripheral.identifier }) {
            var updated = discoveredDevices[existingIndex]
            if localName != "Unnamed BLE Device" { updated.name = localName }
            if rssi != 0 && rssi != 127 { updated.rssi = rssi }
            if !advServices.isEmpty { updated.advertisedServiceUUIDs = Array(Set(updated.advertisedServiceUUIDs + advServices)).sorted() }
            if let miBeacon { updated.miBeacon = miBeacon }
            updated.isAlreadyConnectedToiOS = updated.isAlreadyConnectedToiOS || isAlreadyConnectedToiOS
            updated.isLikelyRedmiWatch3Active = updated.isLikelyRedmiWatch3Active || isLikelyRW3A
            updated.matchesConfiguredTargetMAC = updated.matchesConfiguredTargetMAC || matchesMAC
            updated.lastSeen = Date()
            discoveredDevices[existingIndex] = updated
        } else {
            let entry = DiscoveredWatchDevice(
                id: peripheral.identifier,
                name: localName,
                rssi: (rssi == 127 ? -99 : rssi),
                advertisedServiceUUIDs: advServices,
                miBeacon: miBeacon,
                isAlreadyConnectedToiOS: isAlreadyConnectedToiOS,
                isLikelyRedmiWatch3Active: isLikelyRW3A,
                matchesConfiguredTargetMAC: matchesMAC,
                lastSeen: Date()
            )
            discoveredDevices.append(entry)
        }

        discoveredDevices.sort { lhs, rhs in
            if lhs.matchesConfiguredTargetMAC != rhs.matchesConfiguredTargetMAC {
                return lhs.matchesConfiguredTargetMAC
            }
            if lhs.isLikelyRedmiWatch3Active != rhs.isLikelyRedmiWatch3Active {
                return lhs.isLikelyRedmiWatch3Active
            }
            if lhs.isAlreadyConnectedToiOS != rhs.isAlreadyConnectedToiOS {
                return lhs.isAlreadyConnectedToiOS
            }
            return lhs.rssi > rhs.rssi
        }
    }

    private func appendLog(_ level: DiagnosticLogEntry.Level, category: String, message: String) {
        logs.append(DiagnosticLogEntry(level: level, category: category, message: message))
        if logs.count > 400 {
            logs.removeFirst(logs.count - 400)
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension BLEWatchManager: CBCentralManagerDelegate {
    nonisolated public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let newState = central.state
        Task { @MainActor in
            self.bluetoothState = newState
            self.appendLog(.info, category: "BLE", message: "Status Bluetooth iOS: \(self.bluetoothStateDescription)")
            if newState == .poweredOn {
                if self.connectionState == .bluetoothUnavailable {
                    self.connectionState = .idle
                }
            } else {
                self.connectionState = .bluetoothUnavailable
            }
        }
    }

    nonisolated public func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let rssiValue = RSSI.intValue
        Task { @MainActor in
            self.peripheralsByID[peripheral.identifier] = peripheral
            self.upsertDiscoveredDevice(
                peripheral: peripheral,
                rssi: rssiValue,
                advertisementData: advertisementData,
                isAlreadyConnectedToiOS: false
            )
        }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor in
            self.connectionState = .discoveringServices
            self.updateChannelMTU(for: peripheral)
            self.appendLog(.success, category: "CONN", message: "Terhubung ke \(peripheral.name ?? "Watch")! Menemukan layanan GATT...")
            peripheral.discoverServices([
                Self.xiaomiServiceUUID,
                Self.deviceInfoServiceUUID,
                Self.batteryServiceUUID
            ])
        }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let msg = error?.localizedDescription ?? "Koneksi gagal tanpa pesan error."
        Task { @MainActor in
            self.lastError = "Gagal terhubung: \(msg)"
            self.connectionState = .error
            self.appendLog(.error, category: "CONN", message: "Gagal terhubung ke \(peripheral.name ?? "Watch"): \(msg)")
        }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let errMsg = error?.localizedDescription
        Task { @MainActor in
            let wasTransferring = self.transferStage.isActive
            self.resetActiveSession(keepTelemetryPeripheral: false)
            self.connectionState = self.bluetoothState == .poweredOn ? .idle : .bluetoothUnavailable

            if wasTransferring {
                self.transferStage = .failed(reason: "Koneksi BLE terputus saat transfer (\(errMsg ?? "disconnected")).")
            }

            if let errMsg {
                self.appendLog(.warning, category: "CONN", message: "Koneksi terputus: \(errMsg)")
                if self.autoReconnectEnabled && self.savedPeripheralID == peripheral.identifier {
                    self.appendLog(.info, category: "CONN", message: "Auto-reconnect aktif — mencoba menghubungkan kembali dalam 3 detik...")
                    Task {
                        try? await Task.sleep(nanoseconds: 3_000_000_000)
                        if self.connectionState == .idle && self.autoReconnectEnabled {
                            self.reconnectSavedDevice()
                        }
                    }
                }
            } else {
                self.appendLog(.info, category: "CONN", message: "Koneksi diputus dengan bersih.")
            }
        }
    }
}

// MARK: - CBPeripheralDelegate

extension BLEWatchManager: CBPeripheralDelegate {
    nonisolated public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let errText = error?.localizedDescription
        let services = peripheral.services ?? []
        Task { @MainActor in
            if let errText {
                self.appendLog(.error, category: "GATT", message: "Error discoverServices: \(errText)")
                return
            }
            self.telemetry.discoveredServiceUUIDs = services.map(\.uuid.uuidString).sorted()
            self.appendLog(.info, category: "GATT", message: "Ditemukan \(services.count) layanan: \(self.telemetry.discoveredServiceUUIDs.joined(separator: ", "))")

            for service in services {
                if service.uuid == Self.xiaomiServiceUUID {
                    self.telemetry.hasXiaomiV1Service = true
                }
                peripheral.discoverCharacteristics(nil, for: service)
            }
            self.connectionState = .connectedReadOnly
        }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let errText = error?.localizedDescription
        let chars = service.characteristics ?? []
        Task { @MainActor in
            if let errText {
                self.appendLog(.error, category: "GATT", message: "Error discoverCharacteristics (\(service.uuid.uuidString)): \(errText)")
                return
            }

            for char in chars {
                switch char.uuid {
                case Self.charCommandReadUUID:
                    self.charCommandRead = char
                    peripheral.setNotifyValue(true, for: char)
                    self.appendLog(.info, category: "GATT", message: "Subscribe notify 0x0051 (Command Read)")

                case Self.charCommandWriteUUID:
                    self.charCommandWrite = char
                    if char.properties.contains(.notify) {
                        peripheral.setNotifyValue(true, for: char)
                    }
                    self.appendLog(.info, category: "GATT", message: "Siap 0x0052 (Command Write/Notify)")

                case Self.charActivityDataUUID:
                    self.charActivityData = char

                case Self.charDataUploadUUID:
                    self.charDataUpload = char
                    self.telemetry.hasXiaomiMassUploadChar = true
                    if char.properties.contains(.notify) {
                        peripheral.setNotifyValue(true, for: char)
                    }
                    self.appendLog(.success, category: "GATT", message: "Ditemukan 0x0055 (Xiaomi Watchface Mass Data Upload)")

                case Self.charBatteryLevelUUID:
                    peripheral.readValue(for: char)
                    if char.properties.contains(.notify) {
                        peripheral.setNotifyValue(true, for: char)
                    }

                case Self.charModelNumberUUID, Self.charSerialNumberUUID,
                     Self.charFirmwareRevisionUUID, Self.charHardwareRevisionUUID,
                     Self.charManufacturerNameUUID:
                    peripheral.readValue(for: char)

                default:
                    break
                }
            }
        }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        let errText = error?.localizedDescription
        let value = characteristic.value
        let uuid = characteristic.uuid
        Task { @MainActor in
            if let errText {
                self.appendLog(.warning, category: "GATT", message: "Error baca \(uuid.uuidString): \(errText)")
                return
            }
            guard let value, !value.isEmpty else { return }

            switch uuid {
            case Self.charCommandReadUUID:
                self.channelCommandRead.handleIncomingPacket(value, cryptoSession: self.cryptoSession)
            case Self.charCommandWriteUUID:
                self.channelCommandWrite.handleIncomingPacket(value, cryptoSession: self.cryptoSession)
            case Self.charDataUploadUUID:
                self.channelDataUpload.handleIncomingPacket(value, cryptoSession: self.cryptoSession)
            case Self.charBatteryLevelUUID:
                self.telemetry.batteryPercent = Int(value[0])
                self.appendLog(.success, category: "DIS", message: "Baterai (GATT 0x2A19): \(value[0])%")
            case Self.charModelNumberUUID:
                self.telemetry.modelNumber = String(data: value, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
            case Self.charFirmwareRevisionUUID:
                self.telemetry.firmwareRevision = String(data: value, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
            case Self.charHardwareRevisionUUID:
                self.telemetry.hardwareRevision = String(data: value, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
            case Self.charSerialNumberUUID:
                self.telemetry.serialNumber = String(data: value, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
            case Self.charManufacturerNameUUID:
                self.telemetry.manufacturerName = String(data: value, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
            default:
                break
            }
        }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        let errText = error?.localizedDescription
        Task { @MainActor in
            if let errText {
                self.appendLog(.warning, category: "GATT", message: "Error write \(characteristic.uuid.uuidString): \(errText)")
            }
            self.pumpBLEWrites()
        }
    }

    nonisolated public func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        Task { @MainActor in
            self.pumpBLEWrites()
        }
    }
}
