import Combine
import CoreBluetooth
import Foundation
import UIKit

/// High-level standalone smartwatch device coordinator orchestrating:
/// `CoreBluetoothTransport` + `XiaomiChannelV1` + `XiaomiAuthCoordinator` + `WatchFaceTransferEngine`
/// + `WatchFaceLibraryStore` + `DiagnosticLogger`.
@MainActor
public final class WatchDeviceManager: ObservableObject {
    @Published public private(set) var connectionState: BLEConnectionState = .idle
    @Published public private(set) var telemetry = ConnectedWatchTelemetry()
    @Published public private(set) var discoveredDevices: [DiscoveredWatchDevice] = []
    @Published public private(set) var transferState: WatchFaceTransferState = .idle
    @Published public private(set) var lastError: String?
    @Published public private(set) var wakeScreenOnNotifications: Bool?
    private var nextNotificationID: UInt32 = 1000

    @Published public var selectedProfileID: String {
        didSet {
            UserDefaults.standard.set(selectedProfileID, forKey: Self.selectedProfileKey)
            telemetry.activeProfileID = selectedProfileID
        }
    }

    public var selectedWatchProfile: WatchDeviceProfile {
        WatchProfileCatalog.profile(byID: selectedProfileID)
    }

    public var activeProtocolAdapter: WatchProtocolAdapter {
        WatchProtocolAdapterRegistry.adapter(for: selectedWatchProfile)
    }

    /// Stable per-device scope identifier for Keychain Auth Key storage (normalized MAC or peripheral UUID).
    public var activeAuthDeviceScope: String? {
        if let mac = telemetry.advertisedMAC, !mac.isEmpty {
            return MiBeaconParser.normalizeMAC(mac)
        }
        let configured = MiBeaconParser.normalizeMAC(targetMAC)
        if !configured.isEmpty {
            return configured
        }
        if let pid = telemetry.peripheralID ?? KeychainAuthStore.shared.savedPeripheralID {
            return pid.uuidString
        }
        return nil
    }

    @Published public var targetMAC: String {
        didSet {
            let norm = MiBeaconParser.normalizeMAC(targetMAC)
            UserDefaults.standard.set(norm, forKey: Self.targetMACKey)
            transport.targetMAC = norm
        }
    }

    @Published public var autoReconnectEnabled: Bool {
        didSet { UserDefaults.standard.set(autoReconnectEnabled, forKey: Self.autoReconnectKey) }
    }

    @Published public var transferTimeoutSeconds: Double {
        didSet {
            UserDefaults.standard.set(transferTimeoutSeconds, forKey: Self.timeoutKey)
            transferEngine.stageTimeoutSeconds = transferTimeoutSeconds
        }
    }

    @Published public var maxTransferRetries: Int {
        didSet {
            UserDefaults.standard.set(maxTransferRetries, forKey: Self.retriesKey)
            transferEngine.maxPartRetries = maxTransferRetries
        }
    }

    public let logger: DiagnosticLogger
    public let library: WatchFaceLibraryStore
    public let transport: CoreBluetoothTransport
    public let transferEngine: WatchFaceTransferEngine

    private let authCoordinator: XiaomiAuthCoordinator
    private let channelRead = XiaomiChannelV1(name: "0x0051", isEncryptedChannel: true, incrementNonce: true)
    private let channelWrite = XiaomiChannelV1(name: "0x0052", isEncryptedChannel: true, incrementNonce: true)
    private let channelUpload = XiaomiChannelV1(name: "0x0055", isEncryptedChannel: true, incrementNonce: false)
    private var cancellables: Set<AnyCancellable> = []
    private var pendingWatchFaceListWaiters: [UUID: CheckedContinuation<[InstalledWatchFaceSummary], Never>] = [:]

    private static let selectedProfileKey = "fitface.standalone.selected_profile_id"
    private static let targetMACKey = "fitface.standalone.target_mac"
    private static let autoReconnectKey = "fitface.standalone.auto_reconnect"
    private static let timeoutKey = "fitface.standalone.transfer_timeout"
    private static let retriesKey = "fitface.standalone.transfer_retries"

    public init(logger: DiagnosticLogger, library: WatchFaceLibraryStore) {
        self.logger = logger
        self.library = library
        self.transport = CoreBluetoothTransport(logger: logger)
        self.authCoordinator = XiaomiAuthCoordinator(logger: logger)
        self.transferEngine = WatchFaceTransferEngine(logger: logger)

        let savedProfile = UserDefaults.standard.string(forKey: Self.selectedProfileKey) ?? WatchProfileCatalog.redmiWatch3Active.id
        self.selectedProfileID = savedProfile
        let savedMAC = UserDefaults.standard.string(forKey: Self.targetMACKey) ?? RedmiWatch3ActiveSpec.defaultTargetMAC
        self.targetMAC = savedMAC
        self.autoReconnectEnabled = UserDefaults.standard.object(forKey: Self.autoReconnectKey) as? Bool ?? true
        let savedTimeout = UserDefaults.standard.object(forKey: Self.timeoutKey) as? Double ?? 15.0
        self.transferTimeoutSeconds = savedTimeout
        let savedRetries = UserDefaults.standard.object(forKey: Self.retriesKey) as? Int ?? 3
        self.maxTransferRetries = savedRetries

        transport.targetMAC = savedMAC
        transferEngine.stageTimeoutSeconds = savedTimeout
        transferEngine.maxPartRetries = savedRetries

        telemetry.activeProfileID = savedProfile
        wireSubsystems()
        logger.info(.system, "FitFace Multi-Watch siap. Profil aktif: \(selectedWatchProfile.marketingName) (\(selectedWatchProfile.primaryModelCode)).")
    }

    public var bluetoothAdapterDescription: String {
        transport.adapterStateDescription
    }

    public var isBluetoothPoweredOn: Bool {
        transport.adapterState == .poweredOn
    }

    public var hasSavedPeripheral: Bool {
        KeychainAuthStore.shared.savedPeripheralID != nil
    }

    // MARK: - Public User Actions

    public func startScan() {
        lastError = nil
        if !connectionState.isConnected {
            connectionState = transport.adapterState == .poweredOn ? .scanning : .bluetoothUnavailable
        }
        transport.startScan()
    }

    public func stopScan() {
        transport.stopScan()
        if connectionState == .scanning {
            connectionState = .idle
        }
    }

    public func connect(to device: DiscoveredWatchDevice) {
        lastError = nil
        resetProtocolLayers()
        telemetry = ConnectedWatchTelemetry(
            peripheralID: device.id,
            peripheralName: device.name,
            advertisedMAC: device.miBeacon?.advertisedMAC,
            miBeaconProductID: device.miBeacon?.productID
        )
        if let matched = WatchProfileCatalog.match(
            modelCode: nil,
            productID: device.miBeacon?.productID,
            advertisedName: device.name
        ) {
            selectedProfileID = matched.id
            telemetry.activeProfileID = matched.id
        }
        KeychainAuthStore.shared.savePeripheralID(device.id)
        connectionState = .connecting
        if !transport.connect(peripheralID: device.id) {
            connectionState = .error
            lastError = "Tidak dapat memulai koneksi ke \(device.name)."
        }
    }

    public func reconnectSavedDevice() {
        guard let savedID = KeychainAuthStore.shared.savedPeripheralID else {
            lastError = "Belum ada smartwatch tersimpan. Ketuk Pindai BLE untuk memilih perangkat."
            return
        }
        lastError = nil
        resetProtocolLayers()
        telemetry = ConnectedWatchTelemetry(
            peripheralID: savedID,
            peripheralName: RedmiWatch3ActiveSpec.marketingName
        )
        connectionState = .connecting
        if !transport.connect(peripheralID: savedID) {
            logger.info(.ble, "Perangkat belum di cache iOS; menjalankan scan BLE...")
            startScan()
        }
    }

    public func disconnect() {
        transferEngine.cancel()
        transport.disconnect()
        resetProtocolLayers()
        telemetry = ConnectedWatchTelemetry()
        connectionState = isBluetoothPoweredOn ? .idle : .bluetoothUnavailable
    }

    public func forgetSavedDevice() {
        disconnect()
        KeychainAuthStore.shared.savePeripheralID(nil)
        logger.info(.ble, "Identitas perangkat di FitFace dihapus (pairing sistem iOS tetap utuh).")
    }

    public func authenticateXiaomiV1() {
        guard connectionState.isConnected else {
            lastError = "Hubungkan ke Redmi Watch 3 Active terlebih dahulu."
            return
        }
        guard telemetry.hasXiaomiV1Service, telemetry.hasCommandWriteChar, telemetry.hasCommandReadChar else {
            lastError = "Layanan Xiaomi BLE V1 (0xFE95 / 0x0051 / 0x0052) tidak ditemukan pada perangkat ini."
            return
        }
        let scope = activeAuthDeviceScope
        guard let keyHex = KeychainAuthStore.shared.load(.authKeyHex, deviceScope: scope), !keyHex.isEmpty else {
            lastError = "Xiaomi Auth Key (32 hex) belum disimpan di tab Settings (Keychain) untuk perangkat ini."
            return
        }

        let companionID = KeychainAuthStore.shared.load(.deviceID, deviceScope: scope) ?? ""
        lastError = nil
        channelRead.reset()
        channelWrite.reset()
        channelUpload.reset()
        connectionState = .authenticating
        authCoordinator.startHandshake(authKeyHex: keyHex, companionDeviceID: companionID)
    }

    public func refreshWatchStatus() {
        guard connectionState == .authenticatedReady, let session = authCoordinator.session else { return }
        do {
            channelWrite.enqueue(label: "get_device_info", payload: try XiaomiProtobuf.buildGetDeviceInfoCommand(), cryptoSession: session)
            channelWrite.enqueue(label: "get_battery", payload: try XiaomiProtobuf.buildGetBatteryCommand(), cryptoSession: session)
            channelWrite.enqueue(label: "list_watchfaces", payload: try XiaomiProtobuf.buildRequestWatchFaceListCommand(), cryptoSession: session)
            channelWrite.enqueue(label: "get_wake_screen", payload: try XiaomiProtobuf.buildGetScreenOnNotificationsCommand(), cryptoSession: session)
            logger.proto(.proto, "Menyegarkan info perangkat, baterai, daftar watch face, dan status wake screen.")
        } catch {
            logger.error(.proto, error.localizedDescription)
        }
    }

    /// Toggles automatic screen wake on incoming notifications (CMD 7:7 + CMD 2:15).
    public func setNotificationWakeScreen(_ enabled: Bool) {
        guard connectionState == .authenticatedReady, let session = authCoordinator.session else {
            lastError = "Hubungkan smartwatch di tab Home terlebih dahulu untuk mengubah wake screen firmware."
            return
        }
        do {
            let cmd77 = try XiaomiProtobuf.buildSetScreenOnNotificationsCommand(enabled: enabled)
            let cmd215 = try XiaomiProtobuf.buildSetMiscNotificationWakeCommand(wakeScreen: enabled, onlyWhenPhoneLocked: false)
            channelWrite.enqueue(label: "set_wake_screen_7_7", payload: cmd77, cryptoSession: session)
            channelWrite.enqueue(label: "set_wake_screen_2_15", payload: cmd215, cryptoSession: session)
            wakeScreenOnNotifications = enabled
            logger.success(.system, "Auto Screen Wake on Notifications diatur ke \(enabled ? "ON" : "OFF") (CMD 7:7 + 2:15).")
            triggerHaptic(.light)
        } catch {
            logger.error(.proto, error.localizedDescription)
        }
    }

    /// Sends a harmless navigation test alert over FitFace's encrypted BLE V1 channel (CMD 7:0 + optional CMD 7:1 dismiss).
    public func sendNavigationTestNotification(title: String, body: String, autoDismissAfter: TimeInterval = 0) {
        guard connectionState == .authenticatedReady, let session = authCoordinator.session else {
            lastError = "Smartwatch belum terautentikasi BLE V1."
            return
        }
        nextNotificationID &+= 1
        let uid = nextNotificationID
        do {
            let cmd = try XiaomiProtobuf.buildSendNotificationCommand(id: uid, title: title, body: body)
            channelWrite.enqueue(label: "nav_test_\(uid)", payload: cmd, cryptoSession: session)
            logger.success(.proto, "Notifikasi navigasi terkirim via BLE V1 (CMD 7:0, id=\(uid)): \(title)")
            triggerHaptic(.medium)

            if autoDismissAfter > 0 {
                Task { [weak self] in
                    try? await Task.sleep(nanoseconds: UInt64(autoDismissAfter * 1_000_000_000))
                    guard let self, self.connectionState == .authenticatedReady, let s = self.authCoordinator.session else { return }
                    if let dismiss = try? XiaomiProtobuf.buildDismissNotificationCommand(id: uid) {
                        self.channelWrite.enqueue(label: "nav_dismiss_\(uid)", payload: dismiss, cryptoSession: s)
                    }
                }
            }
        } catch {
            logger.error(.proto, error.localizedDescription)
        }
    }

    /// Direct BLE Watch Face installation (Primary Feature — Independent of Mi Fitness).
    /// Reads a fresh watch face list (CMD 4:0) before CMD 4:4 so custom slot limits are handled explicitly.
    public func installWatchFace(_ record: WatchFaceRecord, allowProceedWhenSlotsFull: Bool = false) {
        lastError = nil
        let binaryData: Data
        do {
            binaryData = try library.loadBinaryData(for: record)
        } catch {
            lastError = "Gagal membaca file watch face dari penyimpanan lokal: \(error.localizedDescription)"
            logger.error(.storage, lastError ?? "")
            return
        }

        guard authCoordinator.session?.isAuthenticated == true else {
            transferEngine.startInstall(
                record: record,
                binaryData: binaryData,
                deviceName: telemetry.peripheralName,
                isAuthenticated: false,
                hasMassUploadCharacteristic: telemetry.hasDataUploadChar
            )
            return
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            let faces = await self.fetchFreshWatchFaceListBeforeInstall()
            guard self.authCoordinator.session?.isAuthenticated == true else { return }
            self.connectionState = (self.connectionState == .authenticatedReady) ? .transferring : self.connectionState
            self.transferEngine.startInstall(
                record: record,
                binaryData: binaryData,
                deviceName: self.telemetry.peripheralName,
                isAuthenticated: true,
                hasMassUploadCharacteristic: self.telemetry.hasDataUploadChar,
                installedFaces: faces,
                maxCustomSlots: self.selectedWatchProfile.maxCustomSlots ?? RedmiWatch3ActiveSpec.maxCustomWatchFaceSlots,
                allowProceedWhenSlotsFull: allowProceedWhenSlotsFull,
                profile: self.selectedWatchProfile
            )
            if !self.transferEngine.state.isActive && self.connectionState == .transferring {
                self.connectionState = (self.authCoordinator.session?.isAuthenticated == true) ? .authenticatedReady : .connectedUnauthenticated
            }
        }
    }

    /// Deletes ONE user-confirmed custom watch face (`canDelete == true`) and immediately continues installation.
    /// Factory faces (`canDelete == false`) are strictly blocked and never deleted.
    public func deleteCustomWatchFaceAndInstall(
        faceToDelete: InstalledWatchFaceSummary,
        targetRecord: WatchFaceRecord
    ) {
        guard connectionState == .authenticatedReady, let session = authCoordinator.session else {
            lastError = "Smartwatch belum terautentikasi BLE V1."
            return
        }
        guard faceToDelete.canDelete else {
            lastError = "Watch face bawaan pabrik (\(faceToDelete.name)) tidak boleh dihapus (canDelete=false)."
            logger.error(.safety, "Penghapusan face bawaan pabrik diblokir: id=\(faceToDelete.id) name=\(faceToDelete.name) canDelete=false")
            return
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                if faceToDelete.isActive {
                    guard let fallback = self.telemetry.installedWatchFaces.first(where: { !$0.canDelete && $0.id != faceToDelete.id })
                        ?? self.telemetry.installedWatchFaces.first(where: { $0.id != faceToDelete.id }) else {
                        self.lastError = "Tidak ada watch face lain di jam untuk menonaktifkan \"\(faceToDelete.name)\" sebelum dihapus."
                        self.logger.warning(.safety, self.lastError ?? "")
                        return
                    }
                    let setCmd = try XiaomiProtobuf.buildSetWatchFaceCommand(watchfaceID: fallback.id)
                    self.channelWrite.enqueue(label: "switch_fallback_before_delete", payload: setCmd, cryptoSession: session)
                    self.logger.proto(.transfer, "Face custom \"\(faceToDelete.name)\" sedang aktif; mengalihkan sementara ke \"\(fallback.name)\" (CMD 4:1) sebelum hapus.")
                    try? await Task.sleep(nanoseconds: 700_000_000)
                }

                guard self.authCoordinator.session?.isAuthenticated == true, let activeSession = self.authCoordinator.session else { return }
                let delCmd = try XiaomiProtobuf.buildDeleteWatchFaceCommand(watchfaceID: faceToDelete.id)
                self.channelWrite.enqueue(label: "delete_custom_for_install_\(faceToDelete.id)", payload: delCmd, cryptoSession: activeSession)
                self.logger.proto(.transfer, "Menghapus 1 watch face custom atas konfirmasi user: \(faceToDelete.name) (ID=\(faceToDelete.id), canDelete=true).")
                self.triggerHaptic(.medium)

                try? await Task.sleep(nanoseconds: 800_000_000)
                self.transferEngine.resetState()
                self.installWatchFace(targetRecord, allowProceedWhenSlotsFull: true)
            } catch {
                self.lastError = "Gagal menghapus face custom sebelum install: \(error.localizedDescription)"
                self.logger.error(.transfer, self.lastError ?? "")
            }
        }
    }

    public func cancelTransfer() {
        transferEngine.cancel()
        if connectionState == .transferring {
            connectionState = (authCoordinator.session?.isAuthenticated == true) ? .authenticatedReady : .connectedUnauthenticated
        }
    }

    public func activateWatchFaceOnWatch(id: String) {
        guard connectionState == .authenticatedReady, let session = authCoordinator.session else { return }
        do {
            let cmd = try XiaomiProtobuf.buildSetWatchFaceCommand(watchfaceID: id)
            channelWrite.enqueue(label: "set_watchface_\(id)", payload: cmd, cryptoSession: session)
            let listCmd = try XiaomiProtobuf.buildRequestWatchFaceListCommand()
            channelWrite.enqueue(label: "refresh_after_set", payload: listCmd, cryptoSession: session)
            logger.proto(.proto, "Mengirim perintah aktifkan watch face ID=\(id) (CMD 4:1).")
            triggerHaptic(.light)
        } catch {
            logger.error(.proto, error.localizedDescription)
        }
    }

    public func deleteUserWatchFaceOnWatch(_ face: InstalledWatchFaceSummary) {
        guard connectionState == .authenticatedReady, let session = authCoordinator.session else { return }
        guard face.canDelete else {
            lastError = "Watch face bawaan pabrik (\(face.name)) tidak boleh dihapus (canDelete=false)."
            logger.warning(.safety, "Penghapusan face bawaan pabrik ditolak: id=\(face.id) active=\(face.isActive) canDelete=\(face.canDelete)")
            return
        }
        if face.isActive {
            guard let fallback = telemetry.installedWatchFaces.first(where: { !$0.canDelete && $0.id != face.id })
                ?? telemetry.installedWatchFaces.first(where: { $0.id != face.id }) else {
                lastError = "Watch face yang sedang aktif tidak boleh dihapus tanpa pengganti."
                logger.warning(.safety, "Penghapusan ditolak: tidak ada face pengganti untuk id=\(face.id)")
                return
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    let setCmd = try XiaomiProtobuf.buildSetWatchFaceCommand(watchfaceID: fallback.id)
                    self.channelWrite.enqueue(label: "switch_before_delete_\(fallback.id)", payload: setCmd, cryptoSession: session)
                    self.logger.proto(.proto, "Mengalihkan ke \"\(fallback.name)\" (CMD 4:1) sebelum menghapus custom face aktif \"\(face.name)\".")
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    guard self.connectionState == .authenticatedReady, let activeSession = self.authCoordinator.session else { return }
                    let delCmd = try XiaomiProtobuf.buildDeleteWatchFaceCommand(watchfaceID: face.id)
                    self.channelWrite.enqueue(label: "delete_watchface_\(face.id)", payload: delCmd, cryptoSession: activeSession)
                    let listCmd = try XiaomiProtobuf.buildRequestWatchFaceListCommand()
                    self.channelWrite.enqueue(label: "refresh_after_delete", payload: listCmd, cryptoSession: activeSession)
                    self.logger.proto(.proto, "Menghapus watch face pengguna di jam: \(face.name) (ID=\(face.id)).")
                } catch {
                    self.logger.error(.proto, error.localizedDescription)
                }
            }
            return
        }
        do {
            let cmd = try XiaomiProtobuf.buildDeleteWatchFaceCommand(watchfaceID: face.id)
            channelWrite.enqueue(label: "delete_watchface_\(face.id)", payload: cmd, cryptoSession: session)
            let listCmd = try XiaomiProtobuf.buildRequestWatchFaceListCommand()
            channelWrite.enqueue(label: "refresh_after_delete", payload: listCmd, cryptoSession: session)
            logger.proto(.proto, "Menghapus watch face pengguna di jam: \(face.name) (ID=\(face.id)).")
        } catch {
            logger.error(.proto, error.localizedDescription)
        }
    }

    public func exportDiagnosticsReport() -> String {
        logger.buildExportReport(
            targetMAC: targetMAC,
            bluetoothStateText: transport.adapterStateDescription,
            connectionState: connectionState,
            telemetry: telemetry,
            hasAuthKeyInKeychain: KeychainAuthStore.shared.hasValidAuthKey(forDevice: activeAuthDeviceScope)
        )
    }

    // MARK: - Internal Subsystem Wiring

    private func wireSubsystems() {
        transport.$discoveredDevices
            .receive(on: RunLoop.main)
            .assign(to: &$discoveredDevices)

        transport.$isScanning
            .receive(on: RunLoop.main)
            .sink { [weak self] scanning in
                guard let self else { return }
                if !scanning && self.connectionState == .scanning {
                    self.connectionState = .idle
                }
            }
            .store(in: &cancellables)

        transferEngine.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] st in
                guard let self else { return }
                self.transferState = st
                switch st {
                case .completed:
                    if self.connectionState == .transferring {
                        self.connectionState = .authenticatedReady
                    }
                    self.triggerNotificationHaptic(.success)
                case .failed:
                    if self.connectionState == .transferring {
                        self.connectionState = (self.authCoordinator.session?.isAuthenticated == true) ? .authenticatedReady : .connectedUnauthenticated
                    }
                    self.triggerNotificationHaptic(.error)
                case .slotFullConfirmationRequired:
                    if self.connectionState == .transferring {
                        self.connectionState = (self.authCoordinator.session?.isAuthenticated == true) ? .authenticatedReady : .connectedUnauthenticated
                    }
                    self.triggerNotificationHaptic(.warning)
                case .cancelled:
                    if self.connectionState == .transferring {
                        self.connectionState = (self.authCoordinator.session?.isAuthenticated == true) ? .authenticatedReady : .connectedUnauthenticated
                    }
                default:
                    break
                }
            }
            .store(in: &cancellables)

        // CoreBluetooth -> Channels & Telemetry
        transport.onAdapterStateChanged = { [weak self] st in
            guard let self else { return }
            if st == .poweredOn {
                if self.connectionState == .bluetoothUnavailable { self.connectionState = .idle }
            } else {
                self.connectionState = .bluetoothUnavailable
            }
        }

        transport.onConnected = { [weak self] peripheral, mtu in
            guard let self else { return }
            self.connectionState = .discoveringServices
            self.telemetry.peripheralID = peripheral.identifier
            if let pName = peripheral.name, !pName.isEmpty { self.telemetry.peripheralName = pName }
            self.telemetry.negotiatedWriteMTU = mtu
            self.channelRead.maxWriteSize = mtu
            self.channelWrite.maxWriteSize = mtu
            self.channelUpload.maxWriteSize = mtu
            self.triggerHaptic(.medium)
        }

        transport.onFailedToConnect = { [weak self] msg in
            guard let self else { return }
            self.lastError = msg
            self.connectionState = .error
            self.triggerNotificationHaptic(.error)
        }

        transport.onDisconnected = { [weak self] pid, errMsg in
            guard let self else { return }
            self.transferEngine.handleDisconnect(reason: errMsg)
            self.resetProtocolLayers()
            self.connectionState = self.isBluetoothPoweredOn ? .idle : .bluetoothUnavailable

            if let errMsg {
                self.logger.warning(.ble, "Terputus dari jam: \(errMsg)")
                if self.autoReconnectEnabled && KeychainAuthStore.shared.savedPeripheralID == pid {
                    self.logger.info(.ble, "Auto-reconnect aktif — mencoba sambung ulang dalam 3 detik...")
                    Task {
                        try? await Task.sleep(nanoseconds: 3_000_000_000)
                        if self.connectionState == .idle && self.autoReconnectEnabled {
                            self.reconnectSavedDevice()
                        }
                    }
                }
            } else {
                self.logger.info(.ble, "Koneksi diputus dengan bersih.")
            }
        }

        transport.onServicesDiscovered = { [weak self] uuids in
            guard let self else { return }
            self.telemetry.discoveredServiceUUIDs = uuids
            self.telemetry.hasXiaomiV1Service = uuids.contains("FE95")
            self.connectionState = .connectedUnauthenticated
        }

        transport.onCharacteristicsUpdated = { [weak self] chars in
            guard let self else { return }
            self.telemetry.discoveredCharacteristicUUIDs = chars.map(\.uuidString).sorted()
            self.telemetry.hasCommandReadChar = chars.contains(CoreBluetoothTransport.charCommandReadUUID)
            self.telemetry.hasCommandWriteChar = chars.contains(CoreBluetoothTransport.charCommandWriteUUID)
            self.telemetry.hasDataUploadChar = chars.contains(CoreBluetoothTransport.charDataUploadUUID)

            // Automatically start legitimate Xiaomi V1 Auth if Keychain already holds a valid 32-hex key
            if self.connectionState == .connectedUnauthenticated &&
               self.telemetry.hasXiaomiV1Service &&
               self.telemetry.hasCommandReadChar &&
               self.telemetry.hasCommandWriteChar &&
               KeychainAuthStore.shared.hasValidAuthKey(forDevice: self.activeAuthDeviceScope) {
                self.logger.info(.auth, "Auth Key ditemukan di Keychain — memulai autentikasi Xiaomi V1 otomatis...")
                self.authenticateXiaomiV1()
            }
        }

        transport.onXiaomiPacketReceived = { [weak self] uuid, data in
            guard let self else { return }
            let session = self.authCoordinator.session
            switch uuid {
            case CoreBluetoothTransport.charCommandReadUUID:
                self.channelRead.handleIncomingPacket(data, cryptoSession: session)
            case CoreBluetoothTransport.charCommandWriteUUID:
                self.channelWrite.handleIncomingPacket(data, cryptoSession: session)
            case CoreBluetoothTransport.charDataUploadUUID:
                self.channelUpload.handleIncomingPacket(data, cryptoSession: session)
            default:
                break
            }
        }

        transport.onStandardCharacteristicRead = { [weak self] uuid, data in
            guard let self else { return }
            switch uuid {
            case CoreBluetoothTransport.charBatteryLevelUUID:
                self.telemetry.batteryPercent = Int(data[0])
                self.logger.success(.ble, "Baterai (GATT 0x2A19): \(data[0])%")
            case CoreBluetoothTransport.charModelNumberUUID:
                self.telemetry.modelNumber = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
            case CoreBluetoothTransport.charFirmwareRevisionUUID:
                self.telemetry.firmwareRevision = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
            case CoreBluetoothTransport.charHardwareRevisionUUID:
                self.telemetry.hardwareRevision = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
            case CoreBluetoothTransport.charSerialNumberUUID:
                self.telemetry.serialNumber = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
            case CoreBluetoothTransport.charManufacturerNameUUID:
                self.telemetry.manufacturerName = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
            default:
                break
            }
        }

        // Channel V1 -> CoreBluetooth writes
        channelRead.onTransmitPacket = { [weak self] pkt in
            self?.transport.write(pkt, to: CoreBluetoothTransport.charCommandReadUUID)
        }
        channelWrite.onTransmitPacket = { [weak self] pkt in
            self?.transport.write(pkt, to: CoreBluetoothTransport.charCommandWriteUUID)
        }
        channelUpload.onTransmitPacket = { [weak self] pkt in
            self?.transport.write(pkt, to: CoreBluetoothTransport.charDataUploadUUID)
        }

        let cmdHandler: (Data) -> Void = { [weak self] plain in
            self?.handleIncomingXiaomiCommand(plain)
        }
        channelRead.onReceivePayload = cmdHandler
        channelWrite.onReceivePayload = cmdHandler

        let chLog: (String) -> Void = { [weak self] msg in
            self?.logger.proto(.proto, msg)
        }
        channelRead.onLog = chLog
        channelWrite.onLog = chLog
        channelUpload.onLog = chLog

        // AuthCoordinator callbacks
        authCoordinator.onSendCommand = { [weak self] label, bytes in
            guard let self else { return }
            self.channelWrite.enqueue(label: label, payload: bytes, cryptoSession: self.authCoordinator.session)
        }
        authCoordinator.onAuthenticated = { [weak self] _ in
            guard let self else { return }
            self.channelRead.reset()
            self.channelWrite.reset()
            self.channelUpload.reset()
            self.connectionState = .authenticatedReady
            self.lastError = nil
            self.triggerNotificationHaptic(.success)
            self.refreshWatchStatus()
        }
        authCoordinator.onFailed = { [weak self] reason in
            guard let self else { return }
            self.lastError = reason
            self.connectionState = self.connectionState.isConnected ? .connectedUnauthenticated : .error
            self.triggerNotificationHaptic(.error)
        }

        // WatchFaceTransferEngine callbacks
        transferEngine.onSendCommand = { [weak self] label, bytes in
            guard let self else { return }
            self.channelWrite.enqueue(label: label, payload: bytes, cryptoSession: self.authCoordinator.session)
        }
        transferEngine.onSendDataPart = { [weak self] label, partData, completion in
            guard let self else { return }
            self.channelUpload.enqueue(label: label, payload: partData, cryptoSession: self.authCoordinator.session, onComplete: completion)
        }
        transferEngine.onCancelPendingData = { [weak self] in
            self?.channelUpload.cancelPending()
            self?.transport.clearWrites(for: CoreBluetoothTransport.charDataUploadUUID)
        }
        transferEngine.onTransferFinished = { [weak self] entry in
            self?.library.appendHistory(entry)
        }
    }

    private func handleIncomingXiaomiCommand(_ plain: Data) {
        do {
            let event = try XiaomiProtobuf.parseIncomingCommand(plain)
            switch event {
            case let .authWatchNonce(nonce, hmac):
                authCoordinator.handleWatchNonce(watchNonce: nonce, watchHMAC: hmac)
            case let .authConfirmed(ok):
                authCoordinator.handleAuthConfirm(ok: ok)
            case let .systemBattery(level, state):
                telemetry.batteryPercent = level
                telemetry.isCharging = (state == 1)
                logger.success(.system, "Baterai (Xiaomi V1): \(level)% (\(state == 1 ? "Charging" : "Normal"))")
            case let .systemDeviceInfo(serial, fw, model):
                if !serial.isEmpty { telemetry.serialNumber = serial }
                if !fw.isEmpty { telemetry.firmwareRevision = fw }
                if !model.isEmpty {
                    telemetry.modelNumber = model
                    if let matched = WatchProfileCatalog.match(modelCode: model, productID: telemetry.miBeaconProductID, advertisedName: telemetry.peripheralName) {
                        selectedProfileID = matched.id
                        telemetry.activeProfileID = matched.id
                    }
                }
                logger.success(.system, "DeviceInfo: model=\(model), fw=\(fw), sn=\(serial), profile=\(selectedWatchProfile.marketingName)")
            case let .watchFaceList(faces):
                telemetry.installedWatchFaces = faces
                telemetry.watchFaceListLastUpdated = Date()
                let customCount = faces.filter(\.canDelete).count
                let factoryCount = faces.count - customCount
                let faceSummary = faces.map { "\($0.id)|\($0.name)|active=\($0.isActive)|canDelete=\($0.canDelete)" }.joined(separator: "; ")
                logger.success(.proto, "Daftar watch face jam diperbarui (\(faces.count) item; custom=\(customCount), bawaan=\(factoryCount)): \(faceSummary)")
                transferEngine.handleWatchFaceListReceived(faces)
                resumePendingWatchFaceListWaiters(with: faces)
            case let .watchFaceInstallAck(ack):
                let summary = ack.diagnosticSummary
                telemetry.lastRawInstallAckDiagnostic = summary
                logger.proto(.transfer, summary)
                transferEngine.handleWatchFaceInstallAck(ack)
            case let .watchFaceSetAck(ack):
                logger.success(.proto, "WatchfaceSet ACK=\(ack)")
                transferEngine.handleWatchFaceSetAck(ack: ack)
            case let .watchFaceDeleteAck(ack):
                logger.success(.proto, "WatchfaceDelete ACK=\(ack)")
            case let .dataUploadAck(errno, resume, chunk):
                transferEngine.handleDataUploadAck(errno: errno, resumePosition: resume, chunkSize: chunk)
            case let .notificationScreenWake(enabled):
                wakeScreenOnNotifications = enabled
                logger.success(.system, "Status Wake Screen on Notification firmware: \(enabled ? "ON" : "OFF")")
            case let .unknown(t, s, st):
                logger.proto(.proto, "Command lain: type=\(t) subtype=\(s) status=\(st.map(String.init) ?? "-")")
            }
        } catch {
            logger.warning(.proto, "Gagal parse Protobuf masuk: \(error.localizedDescription)")
        }
    }

    private func fetchFreshWatchFaceListBeforeInstall(timeoutSeconds: TimeInterval = 3.5) async -> [InstalledWatchFaceSummary] {
        guard connectionState == .authenticatedReady, let session = authCoordinator.session else {
            return telemetry.installedWatchFaces
        }
        do {
            let listCmd = try XiaomiProtobuf.buildRequestWatchFaceListCommand()
            channelWrite.enqueue(label: "preflight_list_watchfaces", payload: listCmd, cryptoSession: session)
            logger.proto(.transfer, "Pre-flight: membaca daftar watch face dari jam (CMD 4:0) sebelum CMD 4:4...")
        } catch {
            logger.error(.proto, error.localizedDescription)
            return telemetry.installedWatchFaces
        }

        let waiterID = UUID()
        return await withCheckedContinuation { continuation in
            pendingWatchFaceListWaiters[waiterID] = continuation
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeoutSeconds * 1_000_000_000))
                guard let self, let pending = self.pendingWatchFaceListWaiters.removeValue(forKey: waiterID) else {
                    return
                }
                self.logger.warning(.transfer, "Timeout membaca daftar watch face segar; menggunakan cache terakhir (\(self.telemetry.installedWatchFaces.count) item).")
                pending.resume(returning: self.telemetry.installedWatchFaces)
            }
        }
    }

    private func resumePendingWatchFaceListWaiters(with faces: [InstalledWatchFaceSummary]) {
        let waiters = pendingWatchFaceListWaiters
        pendingWatchFaceListWaiters.removeAll()
        for (_, continuation) in waiters {
            continuation.resume(returning: faces)
        }
    }

    private func resetProtocolLayers() {
        resumePendingWatchFaceListWaiters(with: telemetry.installedWatchFaces)
        authCoordinator.reset()
        channelRead.reset()
        channelWrite.reset()
        channelUpload.reset()
    }

    private func triggerHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        let gen = UIImpactFeedbackGenerator(style: style)
        gen.impactOccurred()
    }

    private func triggerNotificationHaptic(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        let gen = UINotificationFeedbackGenerator()
        gen.notificationOccurred(type)
    }
}
