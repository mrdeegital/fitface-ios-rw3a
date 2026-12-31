import Combine
import CoreBluetooth
import Foundation

/// Dedicated low-level CoreBluetooth GATT transport for Redmi Watch 3 Active (`M2235W1`).
///
/// Strictly uses documented Apple CoreBluetooth APIs — zero private frameworks, zero fake peripherals.
@MainActor
public final class CoreBluetoothTransport: NSObject, ObservableObject {
    public static let xiaomiServiceUUID = CBUUID(string: "FE95")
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

    @Published public private(set) var adapterState: CBManagerState = .unknown
    @Published public private(set) var isScanning: Bool = false
    @Published public private(set) var discoveredDevices: [DiscoveredWatchDevice] = []
    @Published public private(set) var activePeripheralID: UUID?

    public var targetMAC: String = RedmiWatch3ActiveSpec.defaultTargetMAC

    // Callbacks wired by WatchDeviceManager
    public var onAdapterStateChanged: ((CBManagerState) -> Void)?
    public var onConnected: ((CBPeripheral, Int) -> Void)?
    public var onFailedToConnect: ((String) -> Void)?
    public var onDisconnected: ((UUID, String?) -> Void)?
    public var onServicesDiscovered: (([String]) -> Void)?
    public var onCharacteristicsUpdated: ((Set<CBUUID>) -> Void)?
    public var onXiaomiPacketReceived: ((CBUUID, Data) -> Void)?
    public var onStandardCharacteristicRead: ((CBUUID, Data) -> Void)?

    private let logger: DiagnosticLogger
    private var centralManager: CBCentralManager!
    private var peripheralsByID: [UUID: CBPeripheral] = [:]
    private var activePeripheral: CBPeripheral?
    private var characteristicsByUUID: [CBUUID: CBCharacteristic] = [:]

    private struct QueuedWrite {
        let uuid: CBUUID
        let data: Data
    }
    private var writeQueue: [QueuedWrite] = []
    private var isPumpingWrites = false
    private var scanStopTask: Task<Void, Never>?

    public init(logger: DiagnosticLogger) {
        self.logger = logger
        super.init()
        self.centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    public var adapterStateDescription: String {
        switch adapterState {
        case .poweredOn: return "Bluetooth Aktif (BLE Siap)"
        case .poweredOff: return "Bluetooth Nonaktif — nyalakan Bluetooth iPhone 12"
        case .unauthorized: return "Izin Bluetooth Ditolak — buka Settings → FitFace iOS"
        case .unsupported: return "BLE tidak didukung perangkat ini"
        case .resetting: return "Adaptor Bluetooth sedang reset..."
        case .unknown: return "Menginisialisasi CoreBluetooth..."
        @unknown default: return "Status Bluetooth tidak dikenal"
        }
    }

    public func startScan(durationSeconds: TimeInterval = 20) {
        guard adapterState == .poweredOn else {
            logger.warning(.scan, "Scan ditunda: \(adapterStateDescription)")
            return
        }

        discoveredDevices.removeAll()
        scanStopTask?.cancel()

        // 1. Detect peripherals already connected to iOS (e.g. active pairing / Mi Fitness)
        let connected = centralManager.retrieveConnectedPeripherals(withServices: [
            Self.xiaomiServiceUUID,
            Self.batteryServiceUUID,
            Self.deviceInfoServiceUUID
        ])
        for peripheral in connected {
            peripheralsByID[peripheral.identifier] = peripheral
            upsertDevice(peripheral: peripheral, rssi: 0, adv: [:], alreadyConnected: true)
            logger.info(.scan, "Perangkat sudah terhubung di iOS: \(peripheral.name ?? "Unnamed") (\(peripheral.identifier.uuidString.prefix(8)))")
        }

        // 2. Live unfiltered BLE scan (captures MiBeacon 0xFE95 MAC & Product ID 0x31EE)
        isScanning = true
        centralManager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
        logger.info(.scan, "Memindai seluruh perangkat BLE sekitar (\(Int(durationSeconds)) detik)...")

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
            logger.info(.scan, "Scan selesai (\(discoveredDevices.count) perangkat terdeteksi).")
        }
        isScanning = false
    }

    public func connect(peripheralID: UUID) -> Bool {
        guard adapterState == .poweredOn else { return false }
        let peripheral: CBPeripheral?
        if let cached = peripheralsByID[peripheralID] {
            peripheral = cached
        } else {
            peripheral = centralManager.retrievePeripherals(withIdentifiers: [peripheralID]).first
            if let p = peripheral { peripheralsByID[p.identifier] = p }
        }

        guard let target = peripheral else {
            logger.warning(.ble, "Peripheral \(peripheralID.uuidString.prefix(8)) tidak ditemukan di cache iOS.")
            return false
        }

        stopScan()
        clearActiveGATT()
        activePeripheral = target
        activePeripheralID = target.identifier
        target.delegate = self

        logger.info(.ble, "Menghubungkan ke \(target.name ?? "Smartwatch") (\(target.identifier.uuidString.prefix(8)))...")
        centralManager.connect(target, options: [
            CBConnectPeripheralOptionNotifyOnDisconnectionKey: true
        ])
        return true
    }

    public func disconnect() {
        if let peripheral = activePeripheral {
            logger.info(.ble, "Memutuskan koneksi dari \(peripheral.name ?? "Smartwatch")...")
            centralManager.cancelPeripheralConnection(peripheral)
        }
        clearActiveGATT()
    }

    public func clearWrites(for uuid: CBUUID) {
        writeQueue.removeAll { $0.uuid == uuid }
    }

    public func write(_ data: Data, to characteristicUUID: CBUUID) {
        writeQueue.append(QueuedWrite(uuid: characteristicUUID, data: data))
        pumpWriteQueue()
    }

    public func readCharacteristic(_ uuid: CBUUID) {
        guard let peripheral = activePeripheral, let char = characteristicsByUUID[uuid] else { return }
        peripheral.readValue(for: char)
    }

    private func pumpWriteQueue() {
        guard !isPumpingWrites else { return }
        guard let peripheral = activePeripheral, peripheral.state == .connected else {
            writeQueue.removeAll()
            return
        }

        isPumpingWrites = true
        defer { isPumpingWrites = false }

        while !writeQueue.isEmpty {
            let next = writeQueue[0]
            guard let char = characteristicsByUUID[next.uuid] else {
                writeQueue.removeFirst()
                logger.warning(.ble, "Karakteristik \(next.uuid.uuidString) tidak ditemukan saat write.")
                continue
            }

            let canWriteWithoutResp = char.properties.contains(.writeWithoutResponse)
            let writeType: CBCharacteristicWriteType = canWriteWithoutResp ? .withoutResponse : .withResponse

            if writeType == .withoutResponse && !peripheral.canSendWriteWithoutResponse {
                // CoreBluetooth signals backpressure; resume in `peripheralIsReady(toSendWriteWithoutResponse:)`
                return
            }

            writeQueue.removeFirst()
            peripheral.writeValue(next.data, for: char, type: writeType)

            if writeType == .withResponse {
                return
            }
        }
    }

    private func clearActiveGATT() {
        writeQueue.removeAll()
        characteristicsByUUID.removeAll()
        activePeripheral = nil
        activePeripheralID = nil
    }

    private func upsertDevice(
        peripheral: CBPeripheral,
        rssi: Int,
        adv: [String: Any],
        alreadyConnected: Bool
    ) {
        let localName = (adv[CBAdvertisementDataLocalNameKey] as? String)
            ?? peripheral.name
            ?? "Unnamed BLE Device"
        let advUUIDs = (adv[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID])?.map(\.uuidString) ?? []

        var miBeacon: MiBeaconMetadata?
        if let serviceData = adv[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data],
           let fe95 = serviceData[Self.xiaomiServiceUUID] {
            miBeacon = MiBeaconParser.parse(serviceData: fe95)
        }

        let nameLower = localName.lowercased()
        let matchesMAC = MiBeaconParser.macMatches(miBeacon?.advertisedMAC, targetMAC)
        let isLikelyRW3A = matchesMAC
            || (miBeacon?.isRedmiWatch3Active == true)
            || WatchProfileCatalog.match(modelCode: nil, productID: miBeacon?.productID, advertisedName: localName) != nil
            || nameLower.contains("redmi watch")

        if let idx = discoveredDevices.firstIndex(where: { $0.id == peripheral.identifier }) {
            var item = discoveredDevices[idx]
            if localName != "Unnamed BLE Device" { item.name = localName }
            if rssi != 0 && rssi != 127 { item.rssi = rssi }
            if !advUUIDs.isEmpty { item.advertisedServiceUUIDs = Array(Set(item.advertisedServiceUUIDs + advUUIDs)).sorted() }
            if let miBeacon { item.miBeacon = miBeacon }
            item.isAlreadyConnectedToiOS = item.isAlreadyConnectedToiOS || alreadyConnected
            item.isLikelyRedmiWatch3Active = item.isLikelyRedmiWatch3Active || isLikelyRW3A
            item.matchesTargetMAC = item.matchesTargetMAC || matchesMAC
            item.lastSeen = Date()
            discoveredDevices[idx] = item
        } else {
            discoveredDevices.append(DiscoveredWatchDevice(
                id: peripheral.identifier,
                name: localName,
                rssi: rssi == 127 ? -99 : rssi,
                advertisedServiceUUIDs: advUUIDs,
                miBeacon: miBeacon,
                isAlreadyConnectedToiOS: alreadyConnected,
                isLikelyRedmiWatch3Active: isLikelyRW3A,
                matchesTargetMAC: matchesMAC,
                lastSeen: Date()
            ))
        }

        discoveredDevices.sort { a, b in
            if a.matchesTargetMAC != b.matchesTargetMAC { return a.matchesTargetMAC }
            if a.isLikelyRedmiWatch3Active != b.isLikelyRedmiWatch3Active { return a.isLikelyRedmiWatch3Active }
            if a.isAlreadyConnectedToiOS != b.isAlreadyConnectedToiOS { return a.isAlreadyConnectedToiOS }
            return a.rssi > b.rssi
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension CoreBluetoothTransport: CBCentralManagerDelegate {
    nonisolated public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let st = central.state
        Task { @MainActor in
            self.adapterState = st
            self.logger.info(.ble, "Adapter iOS: \(self.adapterStateDescription)")
            self.onAdapterStateChanged?(st)
        }
    }

    nonisolated public func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let rssiVal = RSSI.intValue
        Task { @MainActor in
            self.peripheralsByID[peripheral.identifier] = peripheral
            self.upsertDevice(peripheral: peripheral, rssi: rssiVal, adv: advertisementData, alreadyConnected: false)
        }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor in
            let mtu = max(20, peripheral.maximumWriteValueLength(for: .withoutResponse))
            self.logger.success(.ble, "Terhubung ke \(peripheral.name ?? "Smartwatch") (maxWrite=\(mtu) B). Menemukan layanan GATT...")
            self.onConnected?(peripheral, mtu)
            peripheral.discoverServices([
                Self.xiaomiServiceUUID,
                Self.deviceInfoServiceUUID,
                Self.batteryServiceUUID
            ])
        }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let msg = error?.localizedDescription ?? "Koneksi gagal."
        Task { @MainActor in
            self.clearActiveGATT()
            self.logger.error(.ble, "Gagal terhubung: \(msg)")
            self.onFailedToConnect?(msg)
        }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let errText = error?.localizedDescription
        let pid = peripheral.identifier
        Task { @MainActor in
            self.clearActiveGATT()
            self.onDisconnected?(pid, errText)
        }
    }
}

// MARK: - CBPeripheralDelegate

extension CoreBluetoothTransport: CBPeripheralDelegate {
    nonisolated public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let errText = error?.localizedDescription
        let services = peripheral.services ?? []
        Task { @MainActor in
            if let errText {
                self.logger.error(.ble, "discoverServices error: \(errText)")
                return
            }
            let uuids = services.map(\.uuid.uuidString).sorted()
            self.logger.info(.ble, "GATT Services (\(services.count)): \(uuids.joined(separator: ", "))")
            self.onServicesDiscovered?(uuids)

            for service in services {
                peripheral.discoverCharacteristics(nil, for: service)
            }
        }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let errText = error?.localizedDescription
        let chars = service.characteristics ?? []
        Task { @MainActor in
            if let errText {
                self.logger.error(.ble, "discoverCharacteristics (\(service.uuid.uuidString)) error: \(errText)")
                return
            }

            for char in chars {
                self.characteristicsByUUID[char.uuid] = char
                switch char.uuid {
                case Self.charCommandReadUUID:
                    peripheral.setNotifyValue(true, for: char)
                    self.logger.info(.ble, "Notify aktif: 0x0051 (Command Read)")
                case Self.charCommandWriteUUID:
                    if char.properties.contains(.notify) { peripheral.setNotifyValue(true, for: char) }
                    self.logger.info(.ble, "Siap: 0x0052 (Command Write/Notify)")
                case Self.charDataUploadUUID:
                    if char.properties.contains(.notify) { peripheral.setNotifyValue(true, for: char) }
                    self.logger.success(.ble, "Siap: 0x0055 (Watch Face Mass Data Upload)")
                case Self.charBatteryLevelUUID:
                    peripheral.readValue(for: char)
                    if char.properties.contains(.notify) { peripheral.setNotifyValue(true, for: char) }
                case Self.charModelNumberUUID, Self.charSerialNumberUUID,
                     Self.charFirmwareRevisionUUID, Self.charHardwareRevisionUUID,
                     Self.charManufacturerNameUUID:
                    peripheral.readValue(for: char)
                default:
                    break
                }
            }
            self.onCharacteristicsUpdated?(Set(self.characteristicsByUUID.keys))
        }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        let errText = error?.localizedDescription
        let data = characteristic.value
        let uuid = characteristic.uuid
        Task { @MainActor in
            if let errText {
                self.logger.warning(.ble, "Read error (\(uuid.uuidString)): \(errText)")
                return
            }
            guard let data, !data.isEmpty else { return }

            switch uuid {
            case Self.charCommandReadUUID, Self.charCommandWriteUUID, Self.charDataUploadUUID:
                self.onXiaomiPacketReceived?(uuid, data)
            default:
                self.onStandardCharacteristicRead?(uuid, data)
            }
        }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        let errText = error?.localizedDescription
        Task { @MainActor in
            if let errText {
                self.logger.warning(.ble, "Write error (\(characteristic.uuid.uuidString)): \(errText)")
            }
            self.pumpWriteQueue()
        }
    }

    nonisolated public func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        Task { @MainActor in
            self.pumpWriteQueue()
        }
    }
}
