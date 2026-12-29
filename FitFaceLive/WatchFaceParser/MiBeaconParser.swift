import Foundation

/// Parses Xiaomi MiBeacon (`0xFE95`) BLE Advertisement Service Data on iOS.
///
/// Verified against live over-the-air capture from Redmi Watch 3 Active 117E (`M2235W1`):
///   `12 5B EE 31 00 7E 11 E5 FD CE 8C`
///   - Frame Control (LE UInt16): `0x5B12` (bit `0x0010` => MAC present)
///   - Product ID (LE UInt16):    `0x31EE` (Redmi Watch 3 Active)
///   - Frame Counter (UInt8):     `0x00`
///   - Reversed MAC (6 bytes):    `8C:CE:FD:E5:11:7E`
public enum MiBeaconParser {
    private static let frameControlHasMACBit: UInt16 = 0x0010

    public static func parse(serviceData: Data) -> MiBeaconMetadata? {
        guard serviceData.count >= 5 else { return nil }
        let bytes = [UInt8](serviceData)
        let frameControl = UInt16(bytes[0]) | (UInt16(bytes[1]) << 8)
        let productID = UInt16(bytes[2]) | (UInt16(bytes[3]) << 8)
        let frameCounter = bytes[4]

        var macString: String?
        if (frameControl & frameControlHasMACBit) != 0 && bytes.count >= 11 {
            let reversed = (0..<6).map { bytes[10 - $0] }
            macString = reversed.map { String(format: "%02X", $0) }.joined(separator: ":")
        }

        return MiBeaconMetadata(
            frameControl: frameControl,
            productID: productID,
            frameCounter: frameCounter,
            advertisedMAC: macString,
            isRedmiWatch3Active: productID == RedmiWatch3ActiveSpec.miBeaconProductID,
            rawHex: bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
        )
    }

    public static func normalizeMAC(_ raw: String) -> String {
        let hexOnly = raw.uppercased().filter { "0123456789ABCDEF".contains($0) }
        guard hexOnly.count == 12 else {
            return raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        }
        var pairs: [String] = []
        var idx = hexOnly.startIndex
        for _ in 0..<6 {
            let next = hexOnly.index(idx, offsetBy: 2)
            pairs.append(String(hexOnly[idx..<next]))
            idx = next
        }
        return pairs.joined(separator: ":")
    }

    public static func macMatches(_ lhs: String?, _ rhs: String?) -> Bool {
        guard let lhs, let rhs, !lhs.isEmpty, !rhs.isEmpty else { return false }
        return normalizeMAC(lhs) == normalizeMAC(rhs)
    }
}
