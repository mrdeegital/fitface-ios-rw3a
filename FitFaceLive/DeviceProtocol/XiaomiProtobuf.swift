import Foundation

public enum XiaomiProtocolSafetyError: Error, LocalizedError, Equatable {
    case forbiddenCommand(type: UInt32, subtype: UInt32, reason: String)
    case invalidUploadType(UInt8)
    case malformedProtobuf(String)

    public var errorDescription: String? {
        switch self {
        case let .forbiddenCommand(type, subtype, reason):
            return "Safety Gate memblokir perintah BLE (\(type):\(subtype)): \(reason)"
        case let .invalidUploadType(t):
            return "Safety Gate memblokir tipe upload \(t). Hanya tipe watch face (16) yang diizinkan."
        case let .malformedProtobuf(msg):
            return "Payload Protobuf rusak: \(msg)"
        }
    }
}

/// Zero-dependency Protobuf2 wire encoder/decoder audited against Gadgetbridge primary schemas:
/// `xiaomi.proto`, `wear_account.proto`, `wear_system.proto`, `wear_watch_face.proto`, `wear_mass.proto`.
public enum XiaomiProtobuf {
    public static let wireVarint: UInt64 = 0
    public static let wireFixed64: UInt64 = 1
    public static let wireLengthDelimited: UInt64 = 2
    public static let wireFixed32: UInt64 = 5

    // Command Types & Subtypes
    public static let cmdTypeAuth: UInt32 = 1
    public static let cmdAuthNonce: UInt32 = 26
    public static let cmdAuthConfirm: UInt32 = 27

    public static let cmdTypeSystem: UInt32 = 2
    public static let cmdSystemBattery: UInt32 = 1
    public static let cmdSystemDeviceInfo: UInt32 = 2
    public static let cmdSystemMiscSettingSet: UInt32 = 15

    public static let cmdTypeWatchface: UInt32 = 4
    public static let cmdWatchfaceList: UInt32 = 0
    public static let cmdWatchfaceSet: UInt32 = 1
    public static let cmdWatchfaceDelete: UInt32 = 2
    public static let cmdWatchfaceInstall: UInt32 = 4

    public static let cmdTypeNotification: UInt32 = 7
    public static let cmdNotificationSend: UInt32 = 0
    public static let cmdNotificationDismiss: UInt32 = 1
    public static let cmdNotificationScreenWakeGet: UInt32 = 6
    public static let cmdNotificationScreenWakeSet: UInt32 = 7

    public static let cmdTypeDataUpload: UInt32 = 22
    public static let cmdDataUploadStart: UInt32 = 0

    /// Hardcoded Safety Invariant: ONLY `TYPE_WATCHFACE = 16`. Firmware (32) and RPK (64) are unreachable.
    public static let uploadTypeWatchface: UInt8 = 16

    // MARK: - Wire Primitives

    public static func encodeVarint(_ value: UInt64) -> Data {
        var v = value
        var out = Data()
        while true {
            let byte = UInt8(v & 0x7F)
            v >>= 7
            if v != 0 {
                out.append(byte | 0x80)
            } else {
                out.append(byte)
                break
            }
        }
        return out
    }

    public static func decodeVarint(_ data: Data, offset: inout Int) throws -> UInt64 {
        let bytes = [UInt8](data)
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while offset < bytes.count {
            let b = bytes[offset]
            offset += 1
            result |= UInt64(b & 0x7F) << shift
            if (b & 0x80) == 0 { return result }
            shift += 7
            if shift > 64 { throw XiaomiProtocolSafetyError.malformedProtobuf("Varint overflow") }
        }
        throw XiaomiProtocolSafetyError.malformedProtobuf("Truncated varint")
    }

    public static func fieldVarint(_ fieldNumber: UInt64, _ value: UInt64) -> Data {
        var d = encodeVarint((fieldNumber << 3) | wireVarint)
        d.append(encodeVarint(value))
        return d
    }

    public static func fieldFloat32(_ fieldNumber: UInt64, _ value: Float) -> Data {
        var d = encodeVarint((fieldNumber << 3) | wireFixed32)
        var bits = value.bitPattern.littleEndian
        withUnsafeBytes(of: &bits) { d.append(contentsOf: $0) }
        return d
    }

    public static func fieldBytes(_ fieldNumber: UInt64, _ payload: Data) -> Data {
        var d = encodeVarint((fieldNumber << 3) | wireLengthDelimited)
        d.append(encodeVarint(UInt64(payload.count)))
        d.append(payload)
        return d
    }

    public static func fieldString(_ fieldNumber: UInt64, _ text: String) -> Data {
        fieldBytes(fieldNumber, Data(text.utf8))
    }

    public enum FieldValue: Equatable {
        case varint(UInt64)
        case fixed64(UInt64)
        case bytes(Data)
        case fixed32(UInt32)

        public var uint64Value: UInt64? {
            if case let .varint(v) = self { return v }
            return nil
        }

        public var dataValue: Data? {
            if case let .bytes(d) = self { return d }
            return nil
        }

        public var stringValue: String? {
            guard case let .bytes(d) = self else { return nil }
            return String(data: d, encoding: .utf8)
        }
    }

    public static func decodeMessage(_ data: Data) throws -> [UInt64: [FieldValue]] {
        let bytes = [UInt8](data)
        var fields: [UInt64: [FieldValue]] = [:]
        var pos = 0

        while pos < bytes.count {
            let tag = try decodeVarint(data, offset: &pos)
            let fieldNumber = tag >> 3
            let wireType = tag & 0x07

            let value: FieldValue
            switch wireType {
            case wireVarint:
                value = .varint(try decodeVarint(data, offset: &pos))
            case wireFixed64:
                guard pos + 8 <= bytes.count else { throw XiaomiProtocolSafetyError.malformedProtobuf("Truncated fixed64") }
                var v: UInt64 = 0
                for i in 0..<8 { v |= UInt64(bytes[pos + i]) << (i * 8) }
                pos += 8
                value = .fixed64(v)
            case wireLengthDelimited:
                let length = Int(try decodeVarint(data, offset: &pos))
                guard length >= 0, pos + length <= bytes.count else {
                    throw XiaomiProtocolSafetyError.malformedProtobuf("Truncated length-delimited")
                }
                value = .bytes(Data(bytes[pos..<(pos + length)]))
                pos += length
            case wireFixed32:
                guard pos + 4 <= bytes.count else { throw XiaomiProtocolSafetyError.malformedProtobuf("Truncated fixed32") }
                let v = UInt32(bytes[pos])
                    | (UInt32(bytes[pos + 1]) << 8)
                    | (UInt32(bytes[pos + 2]) << 16)
                    | (UInt32(bytes[pos + 3]) << 24)
                pos += 4
                value = .fixed32(v)
            default:
                throw XiaomiProtocolSafetyError.malformedProtobuf("Unsupported wire type \(wireType)")
            }
            fields[fieldNumber, default: []].append(value)
        }
        return fields
    }

    // MARK: - Strict Command Whitelist (Zero Firmware/OTA/Factory-Reset)

    private static func enforceWhitelist(type: UInt32, subtype: UInt32) throws {
        let allowed: Set<String> = [
            "1:26", "1:27",              // Mutual Auth
            "2:1", "2:2", "2:15",        // Read-Only Battery & DeviceInfo + Non-Destructive Wake Screen Setting
            "4:0", "4:1", "4:2", "4:4",  // Watchface List, Set Active, Delete User Face, Install Start
            "7:0", "7:1", "7:6", "7:7",  // Safe Navigation Notification Send/Dismiss + Screen Wake Get/Set
            "22:0"                       // Watchface Data Upload Start (type == 16 only)
        ]
        guard allowed.contains("\(type):\(subtype)") else {
            throw XiaomiProtocolSafetyError.forbiddenCommand(
                type: type,
                subtype: subtype,
                reason: "Perintah berada di luar daftar aman (Auth, System Status/Wake, Watchface, Notification)."
            )
        }
    }

    public static func buildCommand(
        type: UInt32,
        subtype: UInt32,
        bodyFieldNumber: UInt64? = nil,
        bodyBytes: Data? = nil
    ) throws -> Data {
        try enforceWhitelist(type: type, subtype: subtype)
        var out = Data()
        out.append(fieldVarint(1, UInt64(type)))
        out.append(fieldVarint(2, UInt64(subtype)))
        if let f = bodyFieldNumber, let b = bodyBytes {
            out.append(fieldBytes(f, b))
        }
        return out
    }

    // MARK: - Auth Commands

    public static func buildAuthNonceCommand(phoneNonce: Data, deviceID: String = "") throws -> Data {
        var appVerify = fieldBytes(1, phoneNonce)
        if !deviceID.isEmpty {
            appVerify.append(fieldString(2, deviceID))
        }
        return try buildCommand(type: cmdTypeAuth, subtype: cmdAuthNonce, bodyFieldNumber: 3, bodyBytes: fieldBytes(30, appVerify))
    }

    public static func buildCompanionDeviceInfo(phoneName: String = "iPhone 12", osVersion: Float = 17.0, region: String = "ID") -> Data {
        var out = Data()
        out.append(fieldVarint(1, 0))
        out.append(fieldFloat32(2, osVersion))
        out.append(fieldString(3, phoneName))
        out.append(fieldVarint(4, 224))
        out.append(fieldString(5, String(region.prefix(2)).uppercased()))
        return out
    }

    public static func buildAuthConfirmCommand(encryptedNonces: Data, encryptedDeviceInfo: Data) throws -> Data {
        var appConfirm = fieldBytes(1, encryptedNonces)
        appConfirm.append(fieldBytes(2, encryptedDeviceInfo))
        return try buildCommand(type: cmdTypeAuth, subtype: cmdAuthConfirm, bodyFieldNumber: 3, bodyBytes: fieldBytes(32, appConfirm))
    }

    // MARK: - Read-Only System Commands

    public static func buildGetBatteryCommand() throws -> Data {
        try buildCommand(type: cmdTypeSystem, subtype: cmdSystemBattery)
    }

    public static func buildGetDeviceInfoCommand() throws -> Data {
        try buildCommand(type: cmdTypeSystem, subtype: cmdSystemDeviceInfo)
    }

    // MARK: - Safe Navigation Notification & Automatic Screen Wake Commands (wear_notification.proto & wear_system.proto)

    /// `Command{7, 0}` matching Gadgetbridge `XiaomiNotificationService.onNotification`.
    public static func buildSendNotificationCommand(
        id: UInt32,
        title: String,
        body: String,
        appName: String = "FitFace Live",
        packageName: String = "dev.fitface.ios.live"
    ) throws -> Data {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd'T'HHmmss"
        let timestamp = formatter.string(from: Date())

        var notif3 = Data()
        notif3.append(fieldString(1, packageName))
        notif3.append(fieldString(2, appName))
        notif3.append(fieldString(3, title))
        notif3.append(fieldString(4, ""))
        notif3.append(fieldString(5, body))
        notif3.append(fieldString(6, timestamp))
        notif3.append(fieldVarint(7, UInt64(id)))

        let notif2 = fieldBytes(1, notif3)
        let notif = fieldBytes(3, notif2)
        return try buildCommand(type: cmdTypeNotification, subtype: cmdNotificationSend, bodyFieldNumber: 9, bodyBytes: notif)
    }

    /// `Command{7, 1}` matching Gadgetbridge `XiaomiNotificationService.onDeleteNotification`.
    public static func buildDismissNotificationCommand(id: UInt32, packageName: String = "dev.fitface.ios.live") throws -> Data {
        var notifId = fieldVarint(1, UInt64(id))
        notifId.append(fieldString(2, packageName))
        let dismiss = fieldBytes(1, notifId)
        let notif = fieldBytes(4, dismiss)
        return try buildCommand(type: cmdTypeNotification, subtype: cmdNotificationDismiss, bodyFieldNumber: 9, bodyBytes: notif)
    }

    /// `Command{7, 6}` queries firmware `screenOnOnNotifications` setting.
    public static func buildGetScreenOnNotificationsCommand() throws -> Data {
        try buildCommand(type: cmdTypeNotification, subtype: cmdNotificationScreenWakeGet)
    }

    /// `Command{7, 7}` toggles firmware automatic screen wake on incoming notifications.
    public static func buildSetScreenOnNotificationsCommand(enabled: Bool) throws -> Data {
        let notif = fieldVarint(7, enabled ? 1 : 0)
        return try buildCommand(type: cmdTypeNotification, subtype: cmdNotificationScreenWakeSet, bodyFieldNumber: 9, bodyBytes: notif)
    }

    /// `Command{2, 15}` sets `System.miscSettingSet.miscNotificationSettings` (`wakeScreen`: 1=enable, 2=disable).
    public static func buildSetMiscNotificationWakeCommand(wakeScreen: Bool, onlyWhenPhoneLocked: Bool = false) throws -> Data {
        var miscNotif = fieldVarint(1, wakeScreen ? 1 : 2)
        miscNotif.append(fieldVarint(2, onlyWhenPhoneLocked ? 1 : 2))
        let miscSet = fieldBytes(1, miscNotif)
        let sys = fieldBytes(35, miscSet)
        return try buildCommand(type: cmdTypeSystem, subtype: cmdSystemMiscSettingSet, bodyFieldNumber: 4, bodyBytes: sys)
    }

    // MARK: - Watch Face Management & Upload Commands

    public static func buildRequestWatchFaceListCommand() throws -> Data {
        try buildCommand(type: cmdTypeWatchface, subtype: cmdWatchfaceList)
    }

    public static func buildSetWatchFaceCommand(watchfaceID: String) throws -> Data {
        try buildCommand(type: cmdTypeWatchface, subtype: cmdWatchfaceSet, bodyFieldNumber: 6, bodyBytes: fieldString(2, watchfaceID))
    }

    public static func buildDeleteWatchFaceCommand(watchfaceID: String) throws -> Data {
        try buildCommand(type: cmdTypeWatchface, subtype: cmdWatchfaceDelete, bodyFieldNumber: 6, bodyBytes: fieldString(2, watchfaceID))
    }

    public static func buildWatchFaceInstallStartCommand(watchfaceID: String, byteSize: Int) throws -> Data {
        var start = fieldString(1, watchfaceID)
        start.append(fieldVarint(2, UInt64(max(0, byteSize))))
        return try buildCommand(type: cmdTypeWatchface, subtype: cmdWatchfaceInstall, bodyFieldNumber: 6, bodyBytes: fieldBytes(6, start))
    }

    public static func buildWatchFaceDataUploadRequest(watchfaceBytes: Data) throws -> Data {
        var req = fieldVarint(1, UInt64(uploadTypeWatchface))
        req.append(fieldBytes(2, XiaomiCrypto.md5(watchfaceBytes)))
        req.append(fieldVarint(3, UInt64(watchfaceBytes.count)))
        return try buildCommand(type: cmdTypeDataUpload, subtype: cmdDataUploadStart, bodyFieldNumber: 24, bodyBytes: fieldBytes(1, req))
    }

    /// Builds Mass Data parts for `0x0055` matching `XiaomiDataUploadService.doUpload`:
    /// Envelope = `[0x00, 0x10 (TYPE_WATCHFACE), MD5(16B), sizeLE(4B), payload[resume...], CRC32LE(4B)]`.
    public static func buildMassDataUploadParts(
        watchfaceBytes: Data,
        chunkSize: Int = RedmiWatch3ActiveSpec.expectedBLEChunkSize,
        resumePosition: Int = 0
    ) -> [Data] {
        let safeResume = max(0, min(resumePosition, watchfaceBytes.count))
        let md5 = XiaomiCrypto.md5(watchfaceBytes)

        var body = Data(capacity: 2 + 16 + 4 + (watchfaceBytes.count - safeResume) + 4)
        body.append(0x00)
        body.append(uploadTypeWatchface)
        body.append(md5)
        var sizeLE = UInt32(watchfaceBytes.count).littleEndian
        withUnsafeBytes(of: &sizeLE) { body.append(contentsOf: $0) }
        body.append(watchfaceBytes.subdata(in: safeResume..<watchfaceBytes.count))

        var crcLE = XiaomiCrypto.crc32(body).littleEndian
        withUnsafeBytes(of: &crcLE) { body.append(contentsOf: $0) }

        let safeChunkSize = max(64, chunkSize)
        let partPayloadSize = safeChunkSize - 4
        let totalParts = max(1, Int(ceil(Double(body.count) / Double(partPayloadSize))))

        var parts: [Data] = []
        parts.reserveCapacity(totalParts)
        for i in 0..<totalParts {
            let start = i * partPayloadSize
            let end = min((i + 1) * partPayloadSize, body.count)
            var part = Data(capacity: 4 + (end - start))
            var tpLE = UInt16(totalParts).littleEndian
            var cpLE = UInt16(i + 1).littleEndian
            withUnsafeBytes(of: &tpLE) { part.append(contentsOf: $0) }
            withUnsafeBytes(of: &cpLE) { part.append(contentsOf: $0) }
            part.append(body.subdata(in: start..<end))
            parts.append(part)
        }
        return parts
    }

    // MARK: - Incoming Command Parser

    public enum IncomingEvent: Equatable {
        case authWatchNonce(nonce: Data, hmac: Data)
        case authConfirmed(ok: Bool)
        case systemBattery(level: Int, state: Int)
        case systemDeviceInfo(serial: String, firmware: String, model: String)
        case watchFaceList([InstalledWatchFaceSummary])
        case watchFaceInstallAck(WatchFaceInstallAck)
        case watchFaceSetAck(ack: Int)
        case watchFaceDeleteAck(ack: Int)
        case dataUploadAck(errno: Int, resumePosition: Int, chunkSize: Int)
        case notificationScreenWake(enabled: Bool)
        case unknown(type: UInt32, subtype: UInt32, status: UInt32?)
    }

    public static func parseIncomingCommand(_ raw: Data) throws -> IncomingEvent {
        let top = try decodeMessage(raw)
        let cmdType = UInt32(top[1]?.first?.uint64Value ?? 0)
        let subtype = UInt32(top[2]?.first?.uint64Value ?? 0)
        let status = top[100]?.first?.uint64Value.map { UInt32($0) }

        if cmdType == cmdTypeAuth {
            if let acctBytes = top[3]?.first?.dataValue {
                let acct = try decodeMessage(acctBytes)
                if subtype == cmdAuthNonce, let dvBytes = acct[31]?.first?.dataValue {
                    let dv = try decodeMessage(dvBytes)
                    return .authWatchNonce(
                        nonce: dv[1]?.first?.dataValue ?? Data(),
                        hmac: dv[2]?.first?.dataValue ?? Data()
                    )
                }
                if subtype == cmdAuthConfirm {
                    if let dcBytes = acct[33]?.first?.dataValue {
                        let dc = try decodeMessage(dcBytes)
                        return .authConfirmed(ok: (dc[1]?.first?.uint64Value ?? 1) != 0)
                    }
                    return .authConfirmed(ok: true)
                }
            } else if subtype == cmdAuthConfirm {
                return .authConfirmed(ok: (status ?? 0) == 0)
            }
        }

        if cmdType == cmdTypeSystem, let sysBytes = top[4]?.first?.dataValue {
            let sys = try decodeMessage(sysBytes)
            if let pwrBytes = sys[2]?.first?.dataValue {
                let pwr = try decodeMessage(pwrBytes)
                if let batBytes = pwr[1]?.first?.dataValue {
                    let bat = try decodeMessage(batBytes)
                    return .systemBattery(
                        level: Int(bat[1]?.first?.uint64Value ?? 0),
                        state: Int(bat[2]?.first?.uint64Value ?? 0)
                    )
                }
            }
            if let diBytes = sys[3]?.first?.dataValue {
                let di = try decodeMessage(diBytes)
                return .systemDeviceInfo(
                    serial: di[1]?.first?.stringValue ?? "",
                    firmware: di[2]?.first?.stringValue ?? "",
                    model: di[4]?.first?.stringValue ?? ""
                )
            }
        }

        if cmdType == cmdTypeWatchface {
            if subtype == cmdWatchfaceInstall {
                let wf = try top[6]?.first?.dataValue.map { try decodeMessage($0) } ?? [:]
                // FW 2.7.92 (RW3A) replies with watchface field 9:
                // { 1: id, 2: status (0 = accepted), 4: chunkSize }.
                // Older schema used flat field 5 installStatus; parse BOTH and keep raw hex.
                let field5Status = wf[5]?.first?.uint64Value.map { Int($0) }
                var field9ID: String?
                var field9Status: Int?
                var field9ChunkSize: Int?
                if let ackBytes = wf[9]?.first?.dataValue {
                    let ack = try decodeMessage(ackBytes)
                    field9ID = ack[1]?.first?.stringValue
                    field9Status = ack[2]?.first?.uint64Value.map { Int($0) }
                    field9ChunkSize = ack[4]?.first?.uint64Value.map { Int($0) }
                }
                let resolvedStatus = field5Status ?? field9Status
                let rawHex = raw.map { String(format: "%02x", $0) }.joined()
                return .watchFaceInstallAck(WatchFaceInstallAck(
                    status: resolvedStatus,
                    field5Status: field5Status,
                    field9WatchfaceID: field9ID,
                    field9Status: field9Status,
                    field9ChunkSize: field9ChunkSize,
                    topStatus: status,
                    rawHex: rawHex
                ))
            }
            if let wfBytes = top[6]?.first?.dataValue {
                let wf = try decodeMessage(wfBytes)
                switch subtype {
                case cmdWatchfaceList:
                    var faces: [InstalledWatchFaceSummary] = []
                    if let listBytes = wf[1]?.first?.dataValue {
                        let listMsg = try decodeMessage(listBytes)
                        for entryVal in listMsg[1] ?? [] {
                            guard let entryBytes = entryVal.dataValue else { continue }
                            let info = try decodeMessage(entryBytes)
                            faces.append(InstalledWatchFaceSummary(
                                id: info[1]?.first?.stringValue ?? "unknown",
                                name: info[2]?.first?.stringValue ?? "Watch Face",
                                isActive: (info[3]?.first?.uint64Value ?? 0) != 0,
                                canDelete: (info[4]?.first?.uint64Value ?? 0) != 0
                            ))
                        }
                    }
                    return .watchFaceList(faces)
                case cmdWatchfaceSet:
                    return .watchFaceSetAck(ack: Int(wf[4]?.first?.uint64Value ?? 0))
                case cmdWatchfaceDelete:
                    return .watchFaceDeleteAck(ack: Int(wf[4]?.first?.uint64Value ?? 0))
                default:
                    break
                }
            }
        }

        if cmdType == cmdTypeDataUpload, subtype == cmdDataUploadStart,
           let duBytes = top[24]?.first?.dataValue {
            let du = try decodeMessage(duBytes)
            if let ackBytes = du[2]?.first?.dataValue {
                let ack = try decodeMessage(ackBytes)
                return .dataUploadAck(
                    errno: Int(ack[2]?.first?.uint64Value ?? 0),
                    resumePosition: Int(ack[4]?.first?.uint64Value ?? 0),
                    chunkSize: Int(ack[5]?.first?.uint64Value ?? 2048)
                )
            }
        }

        if cmdType == cmdTypeNotification, subtype == cmdNotificationScreenWakeGet,
           let notifBytes = top[9]?.first?.dataValue {
            let notif = try decodeMessage(notifBytes)
            if let enabled = notif[7]?.first?.uint64Value {
                return .notificationScreenWake(enabled: enabled != 0)
            }
        }

        return .unknown(type: cmdType, subtype: subtype, status: status)
    }
}
