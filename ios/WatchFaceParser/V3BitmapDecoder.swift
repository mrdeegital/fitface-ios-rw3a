import CoreGraphics
import Foundation
import UIKit

/// Native decoder for Redmi Watch 3 Active (`M2235W1`, Actions ATS3085L) Xiaomi Watchface V3
/// embedded RLE-RGB565_LE bitmaps.
///
/// Reverse-engineered and verified to the exact byte against compiled `TVA_Loki_TemPad_RW3A.bin`:
/// - Section 2 starts at `sec2Offset = UInt32_LE(data[89..<93])`
/// - Entry 0 at `sec2Offset`:
///   - byte +0: `itemType` (`0x01` = preview thumbnail, `0x02` = full background)
///   - u16_le +1: `x`, +3: `y`, +5: `width` (`156`), +7: `height` (`182`), +9: `frameCount` (`1`)
///   - u32_le +11: `relOffset` (relative to `sec2Offset`), +15: `blobSize`
/// - Inside `blob = data[sec2Offset + relOffset ..< sec2Offset + relOffset + blobSize]`:
///   - Bytes `0 ..< (2 * height)`: Big-Endian `UInt16` cumulative 3-byte triplet count per row
///   - Bytes `(2 * height) ..< blobSize`: `totalTriplets` tuples of `(rgb565_lo, rgb565_hi, runLength)`
///   - Exact invariant: `(2 * height) + (totalTriplets * 3) == blobSize` and sum of `runLength == width * height`.
public enum V3BitmapDecoder {
    public struct EmbeddedBitmapDescriptor: Equatable, Sendable {
        public let itemType: UInt8
        public let x: Int
        public let y: Int
        public let width: Int
        public let height: Int
        public let frameCount: Int
        public let absoluteOffset: Int
        public let byteSize: Int
    }

    /// Reads the embedded preview descriptor (`itemType == 1`) from Section 2 (`u32@89`).
    public static func readPreviewDescriptor(from data: Data) -> EmbeddedBitmapDescriptor? {
        let bytes = [UInt8](data)
        guard bytes.count >= 97 else { return nil }
        let sec2 = Int(readUInt32LE(bytes, at: 89))
        guard sec2 >= 100, sec2 + 19 <= bytes.count else { return nil }

        let itemType = bytes[sec2]
        guard itemType == 1 else { return nil }

        let x = Int(readUInt16LE(bytes, at: sec2 + 1))
        let y = Int(readUInt16LE(bytes, at: sec2 + 3))
        let width = Int(readUInt16LE(bytes, at: sec2 + 5))
        let height = Int(readUInt16LE(bytes, at: sec2 + 7))
        let frameCount = Int(readUInt16LE(bytes, at: sec2 + 9))
        let relOffset = Int(readUInt32LE(bytes, at: sec2 + 11))
        let byteSize = Int(readUInt32LE(bytes, at: sec2 + 15))
        let absOffset = sec2 + relOffset

        guard width > 0, width <= 480, height > 0, height <= 640,
              relOffset >= 19, byteSize > 2 * height,
              absOffset + byteSize <= bytes.count else {
            return nil
        }

        return EmbeddedBitmapDescriptor(
            itemType: itemType,
            x: x,
            y: y,
            width: width,
            height: height,
            frameCount: frameCount,
            absoluteOffset: absOffset,
            byteSize: byteSize
        )
    }

    /// Decodes the embedded RLE-RGB565_LE preview directly from a Xiaomi Watchface V3 `.bin` into a `CGImage`.
    public static func decodePreviewCGImage(from data: Data) -> CGImage? {
        guard let desc = readPreviewDescriptor(from: data) else { return nil }
        let blob = data.subdata(in: desc.absoluteOffset..<(desc.absoluteOffset + desc.byteSize))
        return decodeRLERGB565LE(blob: blob, width: desc.width, height: desc.height)
    }

    /// Convenience wrapper returning `UIImage` for SwiftUI views.
    public static func decodePreviewUIImage(from data: Data) -> UIImage? {
        guard let cg = decodePreviewCGImage(from: data) else { return nil }
        return UIImage(cgImage: cg)
    }

    /// Decodes a per-scanline RLE-RGB565_LE blob into an RGBA8888 `CGImage`.
    public static func decodeRLERGB565LE(blob: Data, width: Int, height: Int) -> CGImage? {
        guard width > 0, height > 0 else { return nil }
        let bytes = [UInt8](blob)
        let tableBytes = height * 2
        guard bytes.count >= tableBytes + 3 else { return nil }

        let totalTriplets = Int(readUInt16BE(bytes, at: (height - 1) * 2))
        let expectedSize = tableBytes + (totalTriplets * 3)
        guard totalTriplets > 0, expectedSize <= bytes.count else { return nil }

        let totalPixels = width * height
        var rgba = [UInt8](repeating: 0, count: totalPixels * 4)
        var pixelIndex = 0
        var pos = tableBytes

        for _ in 0..<totalTriplets {
            let b0 = bytes[pos]
            let b1 = bytes[pos + 1]
            let run = Int(bytes[pos + 2])
            pos += 3

            let rgb565 = UInt16(b0) | (UInt16(b1) << 8)
            let r = UInt8(((Int((rgb565 >> 11) & 0x1F)) * 255) / 31)
            let g = UInt8(((Int((rgb565 >> 5) & 0x3F)) * 255) / 63)
            let b = UInt8(((Int(rgb565 & 0x1F)) * 255) / 31)

            let endPixel = min(totalPixels, pixelIndex + run)
            while pixelIndex < endPixel {
                let outIdx = pixelIndex * 4
                rgba[outIdx] = r
                rgba[outIdx + 1] = g
                rgba[outIdx + 2] = b
                rgba[outIdx + 3] = 255
                pixelIndex += 1
            }
            if pixelIndex >= totalPixels { break }
        }

        guard pixelIndex == totalPixels else { return nil }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue)
        guard let provider = CGDataProvider(data: Data(rgba) as CFData) else { return nil }

        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    private static func readUInt16LE(_ b: [UInt8], at off: Int) -> UInt16 {
        UInt16(b[off]) | (UInt16(b[off + 1]) << 8)
    }

    private static func readUInt16BE(_ b: [UInt8], at off: Int) -> UInt16 {
        (UInt16(b[off]) << 8) | UInt16(b[off + 1])
    }

    private static func readUInt32LE(_ b: [UInt8], at off: Int) -> UInt32 {
        UInt32(b[off])
            | (UInt32(b[off + 1]) << 8)
            | (UInt32(b[off + 2]) << 16)
            | (UInt32(b[off + 3]) << 24)
    }
}
