import Foundation

/// Safety error raised if any code attempts to construct a forbidden BLE command (e.g., OTA firmware).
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
            return "Data Protobuf tidak valid: \(msg)"
        }
    }
}

/// Zero-dependency Protobuf2 wire encoder/decoder matching Gadgetbridge's primary-source schemas:
/// - `xiaomi.proto`
/// - `wear_account.proto`
/// - `wear_system.proto`
/// - `wear_watch_face.proto`
/// - `wear_mass.proto`
///
/// Why Protobuf2 explicit wire serialization matters:
/// Xiaomi wearable firmware expects explicit zero/default field serialization (e.g., `CompanionDevice.unknown1 = 0`).
public enum XiaomiProtobuf {
    public static let wireVarint: UInt64 = 0
    public static let wireFixed64: UInt64 = 1
    public static let wireLengthDelimited: UInt64 = 2
    public static let wireFixed32: UInt64 = 5

    // MARK: - Command Type & Subtype Constants (Verified from Gadgetbridge)
    public static let cmdTypeAuth: UInt32 = 1
    public static let cmdAuthNonce: UInt32 = 26
    public static let cmdAuthConfirm: UInt32 = 27

    public static let cmdTypeSystem: UInt32 = 2
    public static let cmdSystemBattery: UInt32 = 1
    public static let cmdSystemDeviceInfo: UInt32 = 2

    public static let cmdTypeWatchface: UInt32 = 4
    public static let cmdWatchfaceList: UInt32 = 0
    public static let cmdWatchfaceSet: UInt32 = 1
    public static let cmdWatchfaceInstall: UInt32 = 4

    public static let cmdTypeDataUpload: UInt32 = 22
    public static let cmdDataUploadStart: UInt32 = 0

    /// Strictly enforced upload type: ONLY watch face (`16`). Firmware (`32`) and RPK (`64`) are permanently blocked.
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
            if (b & 0x80) == 0 {
                return result
            }
            shift += 7
            if shift > 64 {
                throw XiaomiProtocolSafetyError.malformedProtobuf("Varint overflow")
            }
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
                guard pos + 8 <= bytes.count else {
                    throw XiaomiProtocolSafetyError.malformedProtobuf("Truncated fixed64")
                }
                var v: UInt64 = 0
                for i in 0..<8 { v |= UInt64(bytes[pos + i]) << (i * 8) }
                pos += 8
                value = .fixed64(v)
            case wireLengthDelimited:
                let length = Int(try decodeVarint(data, offset: &pos))
                guard length >= 0, pos + length <= bytes.count else {
                    throw XiaomiProtocolSafetyError.malformedProtobuf("Truncated length-delimited field")
                }
                value = .bytes(Data(bytes[pos..<(pos + length)]))
                pos += length
            case wireFixed32:
                guard pos + 4 <= bytes.count else {
                    throw XiaomiProtocolSafetyError.malformedProtobuf("Truncated fixed32")
                }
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

    // MARK: - Command Envelope with Whitelist Safety Gate

    private static func checkAllowedOutgoingCommand(type: UInt32, subtype: UInt32) throws {
        // Explicit whitelist: ONLY Auth, Read-Only System Telemetry, Watchface Management, and Watchface DataUpload.
        // Firmware OTA (type 17 / system reset / factory reset / RPK type 20) are strictly blocked.
        let allowed: Set<String> = [
            "1:26", "1:27",        // Auth handshake
            "2:1", "2:2",          // Read-only Battery & DeviceInfo
            "4:0", "4:1", "4:4",   // Watchface list, set active, install start
            "22:0"                 // Data upload start (additionally checked for type == 16)
        ]
        let key = "\(type):\(subtype)"
        guard allowed.contains(key) else {
            throw XiaomiProtocolSafetyError.forbiddenCommand(
                type: type,
                subtype: subtype,
                reason: "Hanya perintah Auth, Read-Only Info, dan Watch Face (bukan OTA/Reset) yang diizinkan."
            )
        }
    }

    public static func buildCommand(
        type: UInt32,
        subtype: UInt32,
        bodyFieldNumber: UInt64? = nil,
        bodyBytes: Data? = nil
    ) throws -> Data {
        try checkAllowedOutgoingCommand(type: type, subtype: subtype)
        var out = Data()
        out.append(fieldVarint(1, UInt64(type)))
        out.append(fieldVarint(2, UInt64(subtype)))
        if let fieldNum = bodyFieldNumber, let body = bodyBytes {
            out.append(fieldBytes(fieldNum, body))
        }
        return out
    }

    // MARK: - Auth Builders (Type 1)

    /// Auth Step 1 (`Command(1, 26)` -> `Account.appVerify(nonce)`).
    public static func buildAuthNonceCommand(phoneNonce: Data, deviceID: String = "") throws -> Data {
        var appVerify = fieldBytes(1, phoneNonce)
        if !deviceID.isEmpty {
            appVerify.append(fieldString(2, deviceID))
        }
        let account = fieldBytes(30, appVerify)
        return try buildCommand(type: cmdTypeAuth, subtype: cmdAuthNonce, bodyFieldNumber: 3, bodyBytes: account)
    }

    /// `CompanionDevice` serialized explicitly with Protobuf2 defaults (`unknown1 = 0`, `unknown3 = 224`).
    public static func buildCompanionDeviceInfo(
        phoneName: String = "iPhone 12",
        osVersion: Float = 17.0,
        region: String = "ID"
    ) -> Data {
        var out = Data()
        out.append(fieldVarint(1, 0))
        out.append(fieldFloat32(2, osVersion))
        out.append(fieldString(3, phoneName))
        out.append(fieldVarint(4, 224))
        out.append(fieldString(5, String(region.prefix(2)).uppercased()))
        return out
    }

    /// Auth Step 2 (`Command(1, 27)` -> `Account.appConfirm(encryptedNonces, encryptedDeviceInfo)`).
    public static func buildAuthConfirmCommand(encryptedNonces: Data, encryptedDeviceInfo: Data) throws -> Data {
        var appConfirm = Data()
        appConfirm.append(fieldBytes(1, encryptedNonces))
        appConfirm.append(fieldBytes(2, encryptedDeviceInfo))
        let account = fieldBytes(32, appConfirm)
        return try buildCommand(type: cmdTypeAuth, subtype: cmdAuthConfirm, bodyFieldNumber: 3, bodyBytes: account)
    }

    // MARK: - System Read-Only Builders (Type 2)

    public static func buildGetBatteryCommand() throws -> Data {
        try buildCommand(type: cmdTypeSystem, subtype: cmdSystemBattery)
    }

    public static func buildGetDeviceInfoCommand() throws -> Data {
        try buildCommand(type: cmdTypeSystem, subtype: cmdSystemDeviceInfo)
    }

    // MARK: - Watch Face Builders (Type 4 & Type 22)

    public static func buildRequestWatchFaceListCommand() throws -> Data {
        try buildCommand(type: cmdTypeWatchface, subtype: cmdWatchfaceList)
    }

    public static func buildSetWatchFaceCommand(watchfaceID: String) throws -> Data {
        let wf = fieldString(2, watchfaceID)
        return try buildCommand(type: cmdTypeWatchface, subtype: cmdWatchfaceSet, bodyFieldNumber: 6, bodyBytes: wf)
    }

    /// `Command(4, 4)` -> `Watchface.watchfaceInstallStart(id, size)`.
    public static func buildWatchFaceInstallStartCommand(watchfaceID: String, byteSize: Int) throws -> Data {
        var start = Data()
        start.append(fieldString(1, watchfaceID))
        start.append(fieldVarint(2, UInt64(max(0, byteSize))))
        let wf = fieldBytes(6, start)
        return try buildCommand(type: cmdTypeWatchface, subtype: cmdWatchfaceInstall, bodyFieldNumber: 6, bodyBytes: wf)
    }

    /// `Command(22, 0)` -> `DataUpload.dataUploadRequest(type=16, md5sum, size)`.
    public static func buildWatchFaceDataUploadRequest(watchfaceBytes: Data) throws -> Data {
        let md5 = XiaomiCrypto.md5(watchfaceBytes)
        var req = Data()
        req.append(fieldVarint(1, UInt64(uploadTypeWatchface))) // Hardcoded 16 (TYPE_WATCHFACE)
        req.append(fieldBytes(2, md5))
        req.append(fieldVarint(3, UInt64(watchfaceBytes.count)))
        let upload = fieldBytes(1, req)
        return try buildCommand(type: cmdTypeDataUpload, subtype: cmdDataUploadStart, bodyFieldNumber: 24, bodyBytes: upload)
    }

    /// Builds Mass Data parts for characteristic `0x0055`, matching `XiaomiDataUploadService.doUpload`:
    /// Outer payload = `[0x00, 0x10 (TYPE_WATCHFACE), md5(16B), totalSizeLE(4B), bytes[resume...], crc32LE(4B)]`
    /// Each part = `[totalPartsLE(2B), currentPart1BasedLE(2B), slice(chunkSize - 4)]`.
    public static func buildMassDataUploadParts(
        watchfaceBytes: Data,
        chunkSize: Int = RedmiWatch3ActiveSpec.expectedBLEChunkSize,
        resumePosition: Int = 0
    ) -> [Data] {
        let safeResume = max(0, min(resumePosition, watchfaceBytes.count))
        let md5 = XiaomiCrypto.md5(watchfaceBytes)

        var body = Data(capacity: 2 + 16 + 4 + (watchfaceBytes.count - safeResume) + 4)
        body.append(0x00)
        body.append(uploadTypeWatchface) // 16 = TYPE_WATCHFACE ONLY
        body.append(md5)
        var totalSizeLE = UInt32(watchfaceBytes.count).littleEndian
        withUnsafeBytes(of: &totalSizeLE) { body.append(contentsOf: $0) }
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
        case watchFaceInstallAck(status: Int)
        case watchFaceSetAck(ack: Int)
        case dataUploadAck(errno: Int, resumePosition: Int, chunkSize: Int)
        case unknown(type: UInt32, subtype: UInt32, status: UInt32?)
    }

    public static func parseIncomingCommand(_ raw: Data) throws -> IncomingEvent {
        let top = try decodeMessage(raw)
        let cmdType = UInt32(top[1]?.first?.uint64Value ?? 0)
        let subtype = UInt32(top[2]?.first?.uint64Value ?? 0)
        let status = top[100]?.first?.uint64Value.map { UInt32($0) }

        // Auth (type 1)
        if cmdType == cmdTypeAuth {
            if let acctBytes = top[3]?.first?.dataValue {
                let acct = try decodeMessage(acctBytes)
                if subtype == cmdAuthNonce, let dvBytes = acct[31]?.first?.dataValue {
                    let dv = try decodeMessage(dvBytes)
                    let nonce = dv[1]?.first?.dataValue ?? Data()
                    let hmac = dv[2]?.first?.dataValue ?? Data()
                    return .authWatchNonce(nonce: nonce, hmac: hmac)
                }
                if subtype == cmdAuthConfirm {
                    if let dcBytes = acct[33]?.first?.dataValue {
                        let dc = try decodeMessage(dcBytes)
                        let ok = (dc[1]?.first?.uint64Value ?? 1) != 0
                        return .authConfirmed(ok: ok)
                    }
                    return .authConfirmed(ok: true)
                }
            } else if subtype == cmdAuthConfirm {
                return .authConfirmed(ok: (status ?? 0) == 0)
            }
        }

        // System (type 2)
        if cmdType == cmdTypeSystem, let sysBytes = top[4]?.first?.dataValue {
            let sys = try decodeMessage(sysBytes)
            if let pwrBytes = sys[2]?.first?.dataValue {
                let pwr = try decodeMessage(pwrBytes)
                if let batBytes = pwr[1]?.first?.dataValue {
                    let bat = try decodeMessage(batBytes)
                    let level = Int(bat[1]?.first?.uint64Value ?? 0)
                    let state = Int(bat[2]?.first?.uint64Value ?? 0)
                    return .systemBattery(level: level, state: state)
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

        // Watchface (type 4)
        if cmdType == cmdTypeWatchface, let wfBytes = top[6]?.first?.dataValue {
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
            case cmdWatchfaceInstall:
                let installStatus = Int(wf[5]?.first?.uint64Value ?? 255)
                return .watchFaceInstallAck(status: installStatus)
            case cmdWatchfaceSet:
                let ack = Int(wf[4]?.first?.uint64Value ?? 0)
                return .watchFaceSetAck(ack: ack)
            default:
                break
            }
        }

        // Data Upload (type 22)
        if cmdType == cmdTypeDataUpload, subtype == cmdDataUploadStart,
           let duBytes = top[24]?.first?.dataValue {
            let du = try decodeMessage(duBytes)
            if let ackBytes = du[2]?.first?.dataValue {
                let ack = try decodeMessage(ackBytes)
                let errno = Int(ack[2]?.first?.uint64Value ?? 0)
                let resume = Int(ack[4]?.first?.uint64Value ?? 0)
                let chunkSize = Int(ack[5]?.first?.uint64Value ?? 2048)
                return .dataUploadAck(errno: errno, resumePosition: resume, chunkSize: chunkSize)
            }
        }

        return .unknown(type: cmdType, subtype: subtype, status: status)
    }
}
