import Foundation

/// Parses Xiaomi MiBeacon (`0xFE95`) BLE Advertisement Service Data.
///
/// Even though iOS CoreBluetooth masks hardware MAC addresses behind randomized
/// per-device `CBPeripheral.identifier` UUIDs, Redmi Watch 3 Active (`M2235W1`)
/// broadcasts its MiBeacon payload inside `CBAdvertisementDataServiceDataKey["FE95"]`:
///
/// Example captured off real hardware (`Redmi Watch 3 Active 117E`):
///   Service UUID `0xFE95` -> payload `12 5B EE 31 00 7E 11 E5 FD CE 8C`
///   - Bytes 0..1 (LE): Frame Control (`0x5B12`, bit 4 = `0x0010` indicates MAC present)
///   - Bytes 2..3 (LE): Product ID (`0x31EE` = Redmi Watch 3 Active)
///   - Byte 4:          Frame Counter (`0x00`)
///   - Bytes 5..10:     Reversed 6-byte Bluetooth MAC (`8C:CE:FD:E5:11:7E`)
public enum MiBeaconParser {
    /// Bit 4 (0x0010) in Xiaomi MiBeacon Frame Control indicates a 6-byte reversed MAC follows byte 4.
    private static let frameControlHasMACBit: UInt16 = 0x0010

    public static func parse(serviceData: Data) -> MiBeaconMetadata? {
        guard serviceData.count >= 5 else {
            return nil
        }

        let bytes = [UInt8](serviceData)
        let frameControl = UInt16(bytes[0]) | (UInt16(bytes[1]) << 8)
        let productID = UInt16(bytes[2]) | (UInt16(bytes[3]) << 8)
        let frameCounter = bytes[4]

        var macString: String?
        if (frameControl & frameControlHasMACBit) != 0 && bytes.count >= 11 {
            // Reversed byte order on the wire: bytes[10] down to bytes[5]
            let macBytes = (0..<6).map { bytes[10 - $0] }
            macString = macBytes.map { String(format: "%02X", $0) }.joined(separator: ":")
        }

        let isRW3A = (productID == RedmiWatch3ActiveSpec.miBeaconProductID)
        let rawHex = bytes.map { String(format: "%02X", $0) }.joined(separator: " ")

        return MiBeaconMetadata(
            frameControl: frameControl,
            productID: productID,
            frameCounter: frameCounter,
            advertisedMAC: macString,
            isRedmiWatch3Active: isRW3A,
            rawHex: rawHex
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

    public static func macMatches(_ a: String?, _ b: String?) -> Bool {
        guard let a, let b, !a.isEmpty, !b.isEmpty else { return false }
        return normalizeMAC(a) == normalizeMAC(b)
    }
}
