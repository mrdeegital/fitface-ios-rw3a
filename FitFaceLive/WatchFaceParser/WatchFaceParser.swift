import CryptoKit
import Foundation
import UIKit

/// Strict binary parser, preview extractor, and Safety Gate validator for Redmi Watch 3 Active (`M2235W1`).
///
/// Only genuine **Xiaomi Watchface V3 (`00 00 06 07 00 02 00 01`)** containers matching
/// Redmi Watch 3 Active specifications pass `isSafeToInstallViaBLE`.
/// Firmware OTA images, ZIP/RPK/APK archives, Xiaomi V2 (`5A A5`), Samsung Galaxy Fit3 containers,
/// and corrupt/oversized binaries are explicitly blocked before transfer.
public enum WatchFaceParser {
    public static let xiaomiV3Magic: [UInt8] = [0x00, 0x00, 0x06, 0x07, 0x00, 0x02, 0x00, 0x01]
    public static let xiaomiV2Magic: [UInt8] = [0x5A, 0xA5]
    public static let zipMagic: [UInt8] = [0x50, 0x4B, 0x03, 0x04]
    public static let samsungFit3Magic: [UInt8] = [0x57, 0x46, 0x43, 0x46] // "WFCF" / Fit3 container heuristic

    public struct ParsedWatchFace {
        public let report: WatchFaceValidationReport
        public let embeddedPreviewImage: UIImage?
    }

    public static func parse(data: Data, fileName: String) -> ParsedWatchFace {
        let sha256Hex = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let md5Hex = Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let bytes = [UInt8](data)

        // 1. Block ZIP / RPK / APK archives
        if bytes.count >= 4 && Array(bytes[0..<4]) == zipMagic {
            return ParsedWatchFace(
                report: makeBlocked(
                    format: .archiveBlocked,
                    size: bytes.count,
                    sha256: sha256Hex,
                    md5: md5Hex,
                    title: "Safety Gate: Tolak Arsip ZIP/RPK/APK",
                    reason: "File ini adalah arsip ZIP/RPK/APK, bukan binary watch face V3 Redmi Watch 3 Active. Diblokir demi keamanan."
                ),
                embeddedPreviewImage: nil
            )
        }

        // 2. Block Xiaomi OTA Firmware header (`60 5A 5A .. 7E`)
        if bytes.count >= 16 && bytes[0] == 0x60 && bytes[1] == 0x5A && bytes[2] == 0x5A && bytes[4] == 0x7E {
            return ParsedWatchFace(
                report: makeBlocked(
                    format: .firmwareOTABlocked,
                    size: bytes.count,
                    sha256: sha256Hex,
                    md5: md5Hex,
                    title: "Safety Gate: Anti-Firmware OTA",
                    reason: "Header terdeteksi sebagai paket FIRMWARE OTA Xiaomi! FitFace iOS memblokir permanen flashing firmware untuk mencegah bootloop/brick."
                ),
                embeddedPreviewImage: nil
            )
        }

        // 3. Block ELF / PE executables
        if bytes.count >= 4 && (Array(bytes[0..<4]) == [0x7F, 0x45, 0x4C, 0x46] || Array(bytes[0..<2]) == [0x4D, 0x5A]) {
            return ParsedWatchFace(
                report: makeBlocked(
                    format: .unsupported,
                    size: bytes.count,
                    sha256: sha256Hex,
                    md5: md5Hex,
                    title: "Safety Gate: Tolak Executable",
                    reason: "File merupakan executable (ELF/PE), bukan watch face smartwatch."
                ),
                embeddedPreviewImage: nil
            )
        }

        // 4. Parse native Xiaomi Watchface V3 (Redmi Watch 3 Active `M2235W1`)
        if bytes.count >= 100 && Array(bytes[0..<8]) == xiaomiV3Magic {
            return parseXiaomiV3(bytes: bytes, data: data, fileName: fileName, sha256: sha256Hex, md5: md5Hex)
        }

        // 5. Detect legacy Xiaomi Watchface V2 (`5A A5`) — incompatible with RW3A V3 firmware
        if bytes.count >= 0x80 && Array(bytes[0..<2]) == xiaomiV2Magic {
            return ParsedWatchFace(
                report: makeBlocked(
                    format: .xiaomiV2Legacy,
                    size: bytes.count,
                    sha256: sha256Hex,
                    md5: md5Hex,
                    title: "Format Xiaomi V2 (5A A5) Tidak Cocok untuk RW3A",
                    reason: "Binary ini memakai format V2 (biasanya Mi Band 7/8/S1). Redmi Watch 3 Active membutuhkan format Xiaomi Watchface V3 (00 00 06 07 00 02 00 01)."
                ),
                embeddedPreviewImage: nil
            )
        }

        // 6. Detect Samsung Galaxy Fit3 containers (from upstream FitFace Studio)
        if bytes.count >= 16 && (
            Array(bytes[0..<4]) == samsungFit3Magic ||
            fileName.lowercased().contains("fit3") ||
            fileName.lowercased().contains("sm-r390")
        ) {
            return ParsedWatchFace(
                report: makeBlocked(
                    format: .samsungFit3Unsupported,
                    size: bytes.count,
                    sha256: sha256Hex,
                    md5: md5Hex,
                    title: "Format Samsung Galaxy Fit3 (SM-R390)",
                    reason: "File watch face Samsung Galaxy Fit3 (256×402) tidak kompatibel dengan Redmi Watch 3 Active (240×280 Actions ATS3085L V3)."
                ),
                embeddedPreviewImage: nil
            )
        }

        let headHex = bytes.prefix(8).map { String(format: "%02X", $0) }.joined(separator: " ")
        return ParsedWatchFace(
            report: makeBlocked(
                format: .unsupported,
                size: bytes.count,
                sha256: sha256Hex,
                md5: md5Hex,
                title: "Header Binary Tidak Didukung",
                reason: "Header [\(headHex)] bukan container Xiaomi Watchface V3 Redmi Watch 3 Active (`00 00 06 07 00 02 00 01`). Ekspor watch face menggunakan target DeviceType=12 (240×280)."
            ),
            embeddedPreviewImage: nil
        )
    }

    private static func parseXiaomiV3(
        bytes: [UInt8],
        data: Data,
        fileName: String,
        sha256: String,
        md5: String
    ) -> ParsedWatchFace {
        var checks: [WatchFaceValidationCheck] = []

        checks.append(WatchFaceValidationCheck(
            id: "v3_magic",
            title: "Header Xiaomi Watchface V3",
            passed: true,
            detail: "Magic 00 00 06 07 00 02 00 01 cocok dengan format native Redmi Watch 3 Active (M2235W1).",
            severity: .pass
        ))

        checks.append(WatchFaceValidationCheck(
            id: "anti_ota",
            title: "Safety Gate Anti-Firmware",
            passed: true,
            detail: "Bukan firmware OTA atau RPK; aman dikirim khusus pada kanal TYPE_WATCHFACE (16).",
            severity: .pass
        ))

        let sizeOK = bytes.count >= RedmiWatch3ActiveSpec.minValidWatchFaceBytes &&
            bytes.count <= RedmiWatch3ActiveSpec.maxSafeWatchFaceBytes
        checks.append(WatchFaceValidationCheck(
            id: "size_bounds",
            title: "Batas Ukuran Flash (≤ 2 MiB)",
            passed: sizeOK,
            detail: sizeOK
                ? "Ukuran \(ByteCountFormatter.string(fromByteCount: Int64(bytes.count), countStyle: .file)) aman untuk memori flash ATS3085L."
                : "Ukuran \(bytes.count) byte melampaui batas aman (128 B – 2 MiB).",
            severity: sizeOK ? .pass : .blocker
        ))

        // Embedded face name at offset 20 (len) + 21 (UTF-8)
        let nameLen = Int(bytes[20])
        var detectedName: String?
        if nameLen > 0 && 21 + nameLen <= bytes.count {
            let decoded = String(bytes: bytes[21..<(21 + nameLen)], encoding: .utf8)?
                .trimmingCharacters(in: .controlCharacters.union(.whitespacesAndNewlines))
            if let decoded, !decoded.isEmpty {
                detectedName = decoded
            }
        }
        checks.append(WatchFaceValidationCheck(
            id: "v3_name",
            title: "Metadata Nama Watch Face",
            passed: detectedName != nil,
            detail: detectedName.map { "Terbaca di header: \"\($0)\"." }
                ?? "Nama header kosong; menggunakan nama file.",
            severity: detectedName != nil ? .pass : .warning
        ))

        // Section 2 boundary check (offset u32@89, size u32@93)
        let sec2Offset = Int(readUInt32LE(bytes, at: 89))
        let sec2Size = Int(readUInt32LE(bytes, at: 93))
        let sectionBoundsOK = sec2Offset >= 100 && sec2Size > 0 && (sec2Offset + sec2Size <= bytes.count)
        checks.append(WatchFaceValidationCheck(
            id: "v3_sections",
            title: "Integritas Struktur Section V3",
            passed: sectionBoundsOK,
            detail: sectionBoundsOK
                ? "Section resource valid (offset 0x\(String(sec2Offset, radix: 16).uppercased()), \(sec2Size) B)."
                : "Pointer section V3 di offset 0x59 tidak valid atau file terpotong.",
            severity: sectionBoundsOK ? .pass : .blocker
        ))

        // Embedded preview descriptor & native RLE-RGB565_LE decoding
        let previewDesc = V3BitmapDecoder.readPreviewDescriptor(from: data)
        let previewImage = V3BitmapDecoder.decodePreviewUIImage(from: data)

        if let desc = previewDesc {
            let exactThumb = (desc.width == RedmiWatch3ActiveSpec.thumbnailWidth &&
                              desc.height == RedmiWatch3ActiveSpec.thumbnailHeight)
            checks.append(WatchFaceValidationCheck(
                id: "v3_thumb_res",
                title: "Resolusi Thumbnail RW3A (\(desc.width)×\(desc.height))",
                passed: exactThumb,
                detail: exactThumb
                    ? "Tepat 156×182 px (skala resmi layar 240×280 Redmi Watch 3 Active)."
                    : "Dimensi thumbnail \(desc.width)×\(desc.height) bukan standar Redmi Watch 3 Active (156×182). Kemungkinan file ini untuk model Xiaomi lain (mis. Redmi Watch 3 234×270).",
                severity: exactThumb ? .pass : .blocker
            ))

            checks.append(WatchFaceValidationCheck(
                id: "v3_preview_decode",
                title: "Dekode Preview Bitmap RLE-RGB565",
                passed: previewImage != nil,
                detail: previewImage != nil
                    ? "Preview asli berhasil diekstrak langsung dari binary `.bin`."
                    : "Descriptor ditemukan tetapi bitmap RLE-RGB565 gagal didekode.",
                severity: previewImage != nil ? .pass : .warning
            ))
        } else {
            checks.append(WatchFaceValidationCheck(
                id: "v3_thumb_res",
                title: "Thumbnail Tertanam V3",
                passed: false,
                detail: "Entry thumbnail V3 (type=1) tidak ditemukan; tidak dapat memastikan resolusi 240×280.",
                severity: .blocker
            ))
        }

        let hasBlocker = checks.contains { $0.severity == .blocker && !$0.passed }
        let slotID = deriveNumericWatchFaceID(sha256Hex: sha256)

        let report = WatchFaceValidationReport(
            isValid: !hasBlocker,
            isSafeToInstallViaBLE: !hasBlocker,
            format: .xiaomiV3RW3A,
            detectedName: detectedName ?? (fileName as NSString).deletingPathExtension,
            watchfaceID: slotID,
            fileSizeBytes: bytes.count,
            sha256Hex: sha256,
            md5Hex: md5,
            screenWidth: RedmiWatch3ActiveSpec.screenWidth,
            screenHeight: RedmiWatch3ActiveSpec.screenHeight,
            previewWidth: previewDesc?.width,
            previewHeight: previewDesc?.height,
            hasDecodedEmbeddedPreview: previewImage != nil,
            checks: checks,
            summary: hasBlocker
                ? "Diblokir Safety Gate — periksa detail ketidakcocokan."
                : "Kompatibel Penuh: Xiaomi Watchface V3 Redmi Watch 3 Active (240×280)."
        )

        return ParsedWatchFace(report: report, embeddedPreviewImage: previewImage)
    }

    public static func deriveNumericWatchFaceID(sha256Hex: String) -> String {
        // Deterministic 9-digit user watch face slot ID starting with '8' (avoids stock firmware IDs)
        let prefix = String(sha256Hex.prefix(8))
        let val = UInt64(prefix, radix: 16) ?? 12345678
        return String(format: "8%08llu", val % 100_000_000)
    }

    private static func makeBlocked(
        format: WatchFaceFormat,
        size: Int,
        sha256: String,
        md5: String,
        title: String,
        reason: String
    ) -> WatchFaceValidationReport {
        WatchFaceValidationReport(
            isValid: false,
            isSafeToInstallViaBLE: false,
            format: format,
            detectedName: nil,
            watchfaceID: nil,
            fileSizeBytes: size,
            sha256Hex: sha256,
            md5Hex: md5,
            screenWidth: nil,
            screenHeight: nil,
            previewWidth: nil,
            previewHeight: nil,
            hasDecodedEmbeddedPreview: false,
            checks: [
                WatchFaceValidationCheck(
                    id: "safety_blocker",
                    title: title,
                    passed: false,
                    detail: reason,
                    severity: .blocker
                )
            ],
            summary: reason
        )
    }

    private static func readUInt32LE(_ b: [UInt8], at off: Int) -> UInt32 {
        UInt32(b[off])
            | (UInt32(b[off + 1]) << 8)
            | (UInt32(b[off + 2]) << 16)
            | (UInt32(b[off + 3]) << 24)
    }
}
